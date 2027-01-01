{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

unit Gp.Wgpu.Compute;

{$ALIGN 8}
{$MINENUMSIZE 4}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}

interface

uses
  System.SysUtils, System.Diagnostics, Gp.Base, Gp.Wgpu, Gp.Wgpu.Api,
  Gp.Render.Scene, Gp.Render.Tiles;

type
  TGpWgpuTileStats = record
    References, UploadBytes: Cardinal;
    PrepareUs, UploadUs, ComputeUs, ReadbackUs: Double;
  end;

  TGpWgpuPixels = record
    Width, Height, RowPitch: Integer;
    Bytes: TBytes; // RGBA8, including padding at the end of each row
  end;

  TGpWgpuReadback = class
  strict private type
    PGpRenderScene = ^TGpRenderScene;
    TState = (pending, consumed, cancelled);
    PNotice = ^TNotice;
    TNotice = record
      Called: Boolean;
      Status, ErrorType: UInt32;
      Message: TGpWgpuCallbackMessage;
    end;
    PDeviceRequest = ^TDeviceRequest;
    TDeviceRequest = record
      Notice: TNotice;
      Device: TWGPUDevice;
    end;
  strict private
    FAdapter: IGpWgpuAdapter;
    FApi: TGpWgpuApi;
    FDevice: TWGPUDevice;
    FQueue: TWGPUQueue;
    FModule: TWGPUShaderModule;
    FPipeline: TWGPUComputePipeline;
    FLayout: TWGPUBindGroupLayout;
    FGroup: TWGPUBindGroup;
    FTexture: TWGPUTexture;
    FView: TWGPUTextureView;
    FBuffer: TWGPUBuffer;
    FInputs: array[TGpTileBuffer] of TWGPUBuffer;
    FPinnedScene: TGpRenderScene;
    FInputSizes: array[TGpTileBuffer] of Cardinal;
    FLimits: TWGPULimits;
    FSpan: Integer;
    FMeasure: Boolean;
    FTimer: TStopwatch;
    FStats: TGpWgpuTileStats;
    FDispatch: TWGPUCommandBuffer;
    FEncoder: TWGPUCommandEncoder;
    FCommands: TWGPUCommandBuffer;
    FMap, FLost, FUncaptured: TNotice;
    FWidth, FHeight, FRowPitch, FByteCount: Integer;
    FState: TState;
    constructor Create(const AAdapter: IGpWgpuAdapter);
    class procedure OnDevice(AStatus: UInt32; ADevice: TWGPUDevice; AMessage: TWGPUStringView;
      AUserdata1, AUserdata2: Pointer); cdecl; static;
    class procedure OnDeviceEvent(ADevice: Pointer; ACode: UInt32; AMessage: TWGPUStringView;
      AUserdata1, AUserdata2: Pointer); cdecl; static;
    class procedure OnScope(AStatus, AErrorType: UInt32; AMessage: TWGPUStringView;
      AUserdata1, AUserdata2: Pointer); cdecl; static;
    class procedure OnMap(AStatus: UInt32; AMessage: TWGPUStringView;
      AUserdata1, AUserdata2: Pointer); cdecl; static;
    function OpenDevice(AWidth, AHeight: Integer): TGpOption<TGpWgpuError>;
    function DeviceError: TGpOption<TGpWgpuError>;
    procedure PushScopes;
    function PopScope(AIssue: TGpWgpuIssue): TGpOption<TGpWgpuError>;
    function PopScopes(const AOperationError: TGpOption<TGpWgpuError>): TGpOption<TGpWgpuError>;
    function CreatePipeline(const AShader: UTF8String): TGpOption<TGpWgpuError>;
    function Upload(const AScene: TGpRenderScene): TGpOption<TGpWgpuError>;
    class function StartJob(const AAdapter: IGpWgpuAdapter; AWidth, AHeight: Integer;
      const AShader: UTF8String; AScene: PGpRenderScene; AMeasure: Boolean):
      TGpResult<TGpWgpuReadback, TGpWgpuError>; static;
    function Encode: TGpOption<TGpWgpuError>;
    function SubmitAndMap: TGpOption<TGpWgpuError>;
  public
    destructor Destroy; override;
    // Use on one render thread. Caller frees the returned job after Finish or Cancel.
    // WGSL entry point: main, 8x8 workgroups, storage texture at group 0 binding 0.
    class function Start(const AAdapter: IGpWgpuAdapter; AWidth, AHeight: Integer;
      const AShader: UTF8String): TGpResult<TGpWgpuReadback, TGpWgpuError>; static;
    // rectangles.wgsl, tile wire v1. Measurement serializes upload and dispatch.
    class function StartRectangles(const AAdapter: IGpWgpuAdapter; const AScene: TGpRenderScene;
      const AShader: UTF8String; AMeasure: Boolean = False): TGpResult<TGpWgpuReadback, TGpWgpuError>; static;
    property TileStats: TGpWgpuTileStats read FStats;
    function Finish(ATimeoutMs: Cardinal = 5000): TGpResult<TGpWgpuPixels, TGpWgpuError>;
    procedure Cancel;
  end;

implementation

uses
  Winapi.Windows;

const
  WorkgroupSize = 8;
  RowAlignment = 256;
  MaxReadbackBytes = 64 * 1024 * 1024;

type
  TIssue = TGpOption<TGpWgpuError>;

function Failure(ACode: TGpWgpuIssue; const AMessage: string; ANativeCode: UInt32 = 0): TIssue;
begin
  Result := TIssue.Some(TGpWgpuError.Create(ACode, AMessage, ANativeCode));
end;

constructor TGpWgpuReadback.Create(const AAdapter: IGpWgpuAdapter);
begin
  inherited Create;
  FAdapter := AAdapter;
  FApi := FAdapter.Api;
end;

destructor TGpWgpuReadback.Destroy;
begin
  if FBuffer <> nil then
  begin
    // The pinned implementation aborts a pending map synchronously on destroy.
    if FState <> cancelled then
      FApi.BufferDestroy(FBuffer);
    FApi.BufferRelease(FBuffer);
  end;
  if FCommands <> nil then FApi.CommandBufferRelease(FCommands);
  if FDispatch <> nil then FApi.CommandBufferRelease(FDispatch);
  if FEncoder <> nil then FApi.CommandEncoderRelease(FEncoder);
  if FGroup <> nil then FApi.BindGroupRelease(FGroup);
  for var Kind := Low(TGpTileBuffer) to High(TGpTileBuffer) do
    if FInputs[Kind] <> nil then FApi.BufferRelease(FInputs[Kind]);
  if FView <> nil then FApi.TextureViewRelease(FView);
  if FTexture <> nil then FApi.TextureRelease(FTexture);
  if FLayout <> nil then FApi.BindGroupLayoutRelease(FLayout);
  if FPipeline <> nil then FApi.ComputePipelineRelease(FPipeline);
  if FModule <> nil then FApi.ShaderModuleRelease(FModule);
  if FQueue <> nil then FApi.QueueRelease(FQueue);
  if FDevice <> nil then
  begin
    FApi.DeviceDestroy(FDevice);
    FApi.DeviceRelease(FDevice);
  end;
  inherited;
end;

class procedure TGpWgpuReadback.OnDevice(AStatus: UInt32; ADevice: TWGPUDevice;
  AMessage: TWGPUStringView; AUserdata1, AUserdata2: Pointer);
begin
  PDeviceRequest(AUserdata1).Device := ADevice;
  OnMap(AStatus, AMessage, @PDeviceRequest(AUserdata1).Notice, nil);
end;

class procedure TGpWgpuReadback.OnDeviceEvent(ADevice: Pointer; ACode: UInt32;
  AMessage: TWGPUStringView; AUserdata1, AUserdata2: Pointer);
begin
  if not PNotice(AUserdata1).Called then
    OnMap(ACode, AMessage, AUserdata1, nil);
end;

class procedure TGpWgpuReadback.OnScope(AStatus, AErrorType: UInt32;
  AMessage: TWGPUStringView; AUserdata1, AUserdata2: Pointer);
begin
  PNotice(AUserdata1).ErrorType := AErrorType;
  OnMap(AStatus, AMessage, AUserdata1, nil);
end;

class procedure TGpWgpuReadback.OnMap(AStatus: UInt32; AMessage: TWGPUStringView;
  AUserdata1, AUserdata2: Pointer);
begin
  var Notice := PNotice(AUserdata1);
  Notice.Status := AStatus;
  Notice.Message.Capture(AMessage);
  Notice.Called := True;
end;

function TGpWgpuReadback.OpenDevice(AWidth, AHeight: Integer): TIssue;
begin
  var Desc := Default(TWGPUDeviceDescriptor);
  Desc.DeviceLostCallbackInfo.Mode := WGPUCallbackMode_AllowSpontaneous;
  Desc.DeviceLostCallbackInfo.Callback := OnDeviceEvent;
  Desc.DeviceLostCallbackInfo.Userdata1 := @FLost;
  Desc.UncapturedErrorCallbackInfo.Callback := OnDeviceEvent;
  Desc.UncapturedErrorCallbackInfo.Userdata1 := @FUncaptured;
  var Request := Default(TDeviceRequest);
  var Callback := Default(TWGPURequestDeviceCallbackInfo);
  Callback.Mode := WGPUCallbackMode_AllowSpontaneous;
  Callback.Callback := OnDevice;
  Callback.Userdata1 := @Request;
  // The pinned RequestDevice and PopErrorScope callbacks run inline.
  var Future := FApi.AdapterRequestDevice(FAdapter.Handle, @Desc, Callback);
  FDevice := Request.Device;
  if (Future.Id <> 0) or not Request.Notice.Called then
    Exit(Failure(gpWgpuDeviceFailed, 'Unexpected device callback behavior'));
  if (FDevice = nil) or (Request.Notice.Status <> WGPURequestDeviceStatus_Success) then
    Exit(Failure(gpWgpuDeviceFailed, Request.Notice.Message.Text, Request.Notice.Status));
  FQueue := FApi.DeviceGetQueue(FDevice);
  if FQueue = nil then
    Exit(Failure(gpWgpuDeviceFailed, 'wgpuDeviceGetQueue returned no queue'));

  var Limits := Default(TWGPULimits);
  var Status := FApi.DeviceGetLimits(FDevice, @Limits);
  if Status <> WGPUStatus_Success then
    Exit(Failure(gpWgpuDeviceFailed, 'wgpuDeviceGetLimits', Status));
  var Pitch := (UInt64(AWidth) * 4 + RowAlignment - 1) and not UInt64(RowAlignment - 1);
  var Size := Pitch * UInt64(AHeight);
  if (UInt32(AWidth) > Limits.MaxTextureDimension2D) or
     (UInt32(AHeight) > Limits.MaxTextureDimension2D) or
     (Limits.MaxComputeWorkgroupSizeX < WorkgroupSize) or
     (Limits.MaxComputeWorkgroupSizeY < WorkgroupSize) or
     (Limits.MaxComputeInvocationsPerWorkgroup < WorkgroupSize * WorkgroupSize) or
     ((UInt32(AWidth) + FSpan - 1) div FSpan > Limits.MaxComputeWorkgroupsPerDimension) or
     ((UInt32(AHeight) + FSpan - 1) div FSpan > Limits.MaxComputeWorkgroupsPerDimension) or
     (Size > Limits.MaxBufferSize) or (Size > MaxReadbackBytes) then
    Exit(Failure(gpWgpuInvalidTarget, 'Target exceeds device or readback limits'));
  FLimits := Limits;
  FWidth := AWidth;
  FHeight := AHeight;
  FRowPitch := Integer(Pitch);
  FByteCount := Integer(Size);
  Result := DeviceError;
end;

function TGpWgpuReadback.DeviceError: TIssue;
begin
  if FLost.Called then
    Exit(Failure(gpWgpuDeviceLost, FLost.Message.Text, FLost.Status));
  if FUncaptured.Called then
    Exit(Failure(gpWgpuUncapturedError, FUncaptured.Message.Text, FUncaptured.Status));
  Result := TIssue.None;
end;

procedure TGpWgpuReadback.PushScopes;
begin
  FApi.DevicePushErrorScope(FDevice, WGPUErrorFilter_OutOfMemory);
  FApi.DevicePushErrorScope(FDevice, WGPUErrorFilter_Validation);
end;

function TGpWgpuReadback.PopScope(AIssue: TGpWgpuIssue): TIssue;
begin
  var Notice := Default(TNotice);
  var Callback := Default(TWGPUPopErrorScopeCallbackInfo);
  Callback.Mode := WGPUCallbackMode_AllowSpontaneous;
  Callback.Callback := OnScope;
  Callback.Userdata1 := @Notice;
  var Future := FApi.DevicePopErrorScope(FDevice, Callback);
  if (Future.Id <> 0) or not Notice.Called or (Notice.Status <> WGPUPopErrorScopeStatus_Success) then
    Exit(Failure(gpWgpuComputeFailed, 'wgpuDevicePopErrorScope did not complete', Notice.Status));
  if Notice.ErrorType <> WGPUErrorType_NoError then
    Exit(Failure(AIssue, Notice.Message.Text, Notice.ErrorType));
  Result := TIssue.None;
end;

function TGpWgpuReadback.PopScopes(const AOperationError: TIssue): TIssue;
begin
  var Validation := PopScope(gpWgpuValidationFailed);
  var Memory := PopScope(gpWgpuOutOfMemory);
  Result := DeviceError;
  if Result.IsSome then Exit;
  if Memory.IsSome then Exit(Memory);
  if Validation.IsSome then Exit(Validation);
  Result := AOperationError;
end;

function TGpWgpuReadback.CreatePipeline(const AShader: UTF8String): TIssue;
const
  EntryPoint: UTF8String = 'main';
begin
  var Source := Default(TWGPUShaderSourceWGSL);
  Source.Chain.SType := WGPUSType_ShaderSourceWGSL;
  Source.Code.Data := PAnsiChar(AShader);
  Source.Code.Length := Length(AShader);
  var ShaderDesc := Default(TWGPUShaderModuleDescriptor);
  ShaderDesc.NextInChain := @Source.Chain;
  FModule := FApi.DeviceCreateShaderModule(FDevice, @ShaderDesc);
  if FModule = nil then
    Exit(Failure(gpWgpuComputeFailed, 'wgpuDeviceCreateShaderModule returned no module'));

  var PipelineDesc := Default(TWGPUComputePipelineDescriptor);
  PipelineDesc.Compute.ShaderModule := FModule;
  PipelineDesc.Compute.EntryPoint.Data := PAnsiChar(EntryPoint);
  PipelineDesc.Compute.EntryPoint.Length := Length(EntryPoint);
  FPipeline := FApi.DeviceCreateComputePipeline(FDevice, @PipelineDesc);
  if FPipeline = nil then
    Exit(Failure(gpWgpuComputeFailed, 'wgpuDeviceCreateComputePipeline returned no pipeline'));
  Result := TIssue.None;
end;

function Microseconds(const ATimer: TStopwatch): Double;
begin
  Result := ATimer.ElapsedTicks * (1000000.0 / TStopwatch.Frequency);
end;

function TGpWgpuReadback.Upload(const AScene: TGpRenderScene): TIssue;
begin
  if FLimits.MaxStorageBuffersPerShaderStage < 4 then
    Exit(Failure(gpWgpuInvalidTarget, 'Tile pipeline requires four storage buffers'));
  if FMeasure then FTimer := TStopwatch.StartNew;
  var Limits := GpDefaultTileLimits;
  if FLimits.MaxBufferSize < Limits.MaxBufferBytes then
    Limits.MaxBufferBytes := FLimits.MaxBufferSize;
  if FLimits.MaxStorageBufferBindingSize < Limits.MaxBufferBytes then
    Limits.MaxBufferBytes := FLimits.MaxStorageBufferBindingSize;
  var Built := TGpTileBatch.Build(AScene, Limits);
  if Built.IsError then
    Exit(Failure(gpWgpuInvalidTarget, Format('Tile encoding failed (issue %d)', [Ord(Built.Error)])));
  var Batch := Built.Value;
  FPinnedScene := AScene;
  FStats.References := Batch.ReferenceCount;
  if FMeasure then
  begin
    FStats.PrepareUs := Microseconds(FTimer);
    FTimer := TStopwatch.StartNew;
  end;
  for var Kind := Low(TGpTileBuffer) to High(TGpTileBuffer) do
  begin
    var Bytes := Batch.CopyBuffer(Kind);
    var Desc := Default(TWGPUBufferDescriptor);
    Desc.Size := Length(Bytes);
    if Kind = gpTileUniform then
    begin
      if Desc.Size > FLimits.MaxUniformBufferBindingSize then
        Exit(Failure(gpWgpuInvalidTarget, 'Frame exceeds uniform binding limit'));
      Desc.Usage := WGPUBufferUsage_Uniform or WGPUBufferUsage_CopyDst;
    end
    else
      Desc.Usage := WGPUBufferUsage_Storage or WGPUBufferUsage_CopyDst;
    FInputs[Kind] := FApi.DeviceCreateBuffer(FDevice, @Desc);
    if FInputs[Kind] = nil then
      Exit(Failure(gpWgpuComputeFailed, 'Could not create tile buffer'));
    FInputSizes[Kind] := Length(Bytes);
    Inc(FStats.UploadBytes, FInputSizes[Kind]);
    FApi.QueueWriteBuffer(FQueue, FInputs[Kind], 0, @Bytes[0], Length(Bytes));
  end;
  Result := TIssue.None;
end;

function TGpWgpuReadback.Encode: TIssue;
type
  TEntries = array[0..Ord(High(TGpTileBuffer)) + 1] of TWGPUBindGroupEntry;
begin
  var TextureDesc := Default(TWGPUTextureDescriptor);
  TextureDesc.Usage := WGPUTextureUsage_StorageBinding or WGPUTextureUsage_CopySrc;
  TextureDesc.Dimension := WGPUTextureDimension_2D;
  TextureDesc.Size.Width := FWidth;
  TextureDesc.Size.Height := FHeight;
  TextureDesc.Size.DepthOrArrayLayers := 1;
  TextureDesc.Format := WGPUTextureFormat_RGBA8Unorm;
  TextureDesc.MipLevelCount := 1;
  TextureDesc.SampleCount := 1;
  FTexture := FApi.DeviceCreateTexture(FDevice, @TextureDesc);
  if FTexture = nil then
    Exit(Failure(gpWgpuComputeFailed, 'wgpuDeviceCreateTexture returned no texture'));
  FView := FApi.TextureCreateView(FTexture, nil);
  FLayout := FApi.ComputePipelineGetBindGroupLayout(FPipeline, 0);
  if (FView = nil) or (FLayout = nil) then
    Exit(Failure(gpWgpuComputeFailed, 'Could not create texture view or bind group layout'));
  var Entries := Default(TEntries);
  Entries[0].TextureView := FView;
  var BindDesc := Default(TWGPUBindGroupDescriptor);
  BindDesc.Layout := FLayout;
  BindDesc.EntryCount := 1;
  BindDesc.Entries := @Entries[0];
  if FInputs[gpTileUniform] <> nil then
    for var Kind := Low(TGpTileBuffer) to High(TGpTileBuffer) do
    begin
      var Index := Ord(Kind) + 1;
      Entries[Index].Binding := Index;
      Entries[Index].Buffer := FInputs[Kind];
      Entries[Index].Size := FInputSizes[Kind];
      Inc(BindDesc.EntryCount);
    end;
  FGroup := FApi.DeviceCreateBindGroup(FDevice, @BindDesc);
  var BufferDesc := Default(TWGPUBufferDescriptor);
  BufferDesc.Usage := WGPUBufferUsage_CopyDst or WGPUBufferUsage_MapRead;
  BufferDesc.Size := FByteCount;
  FBuffer := FApi.DeviceCreateBuffer(FDevice, @BufferDesc);
  FEncoder := FApi.DeviceCreateCommandEncoder(FDevice, nil);
  if (FGroup = nil) or (FBuffer = nil) or (FEncoder = nil) then
    Exit(Failure(gpWgpuComputeFailed, 'Could not create bind group, readback buffer or command encoder'));

  var Pass := FApi.CommandEncoderBeginComputePass(FEncoder, nil);
  if Pass = nil then
    Exit(Failure(gpWgpuComputeFailed, 'wgpuCommandEncoderBeginComputePass returned no pass'));
  try
    FApi.ComputePassEncoderSetPipeline(Pass, FPipeline);
    FApi.ComputePassEncoderSetBindGroup(Pass, 0, FGroup, 0, nil);
    FApi.ComputePassEncoderDispatchWorkgroups(Pass, (FWidth + FSpan - 1) div FSpan,
      (FHeight + FSpan - 1) div FSpan, 1);
    FApi.ComputePassEncoderEnd(Pass);
  finally
    FApi.ComputePassEncoderRelease(Pass);
  end;
  if FMeasure then
  begin
    FDispatch := FApi.CommandEncoderFinish(FEncoder, nil);
    FApi.CommandEncoderRelease(FEncoder);
    FEncoder := FApi.DeviceCreateCommandEncoder(FDevice, nil);
    if (FDispatch = nil) or (FEncoder = nil) then
      Exit(Failure(gpWgpuComputeFailed, 'Could not split dispatch and copy'));
  end;
  var Source := Default(TWGPUTexelCopyTextureInfo);
  Source.Texture := FTexture;
  Source.Aspect := WGPUTextureAspect_All;
  var Dest := Default(TWGPUTexelCopyBufferInfo);
  Dest.Buffer := FBuffer;
  Dest.Layout.BytesPerRow := FRowPitch;
  Dest.Layout.RowsPerImage := FHeight;
  FApi.CommandEncoderCopyTextureToBuffer(FEncoder, @Source, @Dest, @TextureDesc.Size);
  FCommands := FApi.CommandEncoderFinish(FEncoder, nil);
  if FCommands = nil then
    Exit(Failure(gpWgpuComputeFailed, 'wgpuCommandEncoderFinish returned no commands'));
  Result := TIssue.None;
end;

function TGpWgpuReadback.SubmitAndMap: TIssue;
begin
  // Submit only after both encoding scopes are clean. The mapped destination fences the copy.
  if FMeasure then
  begin
    FTimer := TStopwatch.StartNew;
    FApi.QueueSubmit(FQueue, 1, @FDispatch);
    FApi.DevicePoll(FDevice, 1, nil);
    FStats.ComputeUs := Microseconds(FTimer);
    Result := DeviceError;
    if Result.IsSome then Exit;
    FTimer := TStopwatch.StartNew;
  end;
  FApi.QueueSubmit(FQueue, 1, @FCommands);
  var Callback := Default(TWGPUBufferMapCallbackInfo);
  Callback.Mode := WGPUCallbackMode_AllowSpontaneous;
  Callback.Callback := OnMap;
  Callback.Userdata1 := @FMap;
  FApi.BufferMapAsync(FBuffer, WGPUMapMode_Read, 0, FByteCount, Callback);
  Result := DeviceError;
end;

class function TGpWgpuReadback.Start(const AAdapter: IGpWgpuAdapter; AWidth, AHeight: Integer;
  const AShader: UTF8String): TGpResult<TGpWgpuReadback, TGpWgpuError>;
begin
  Result := StartJob(AAdapter, AWidth, AHeight, AShader, nil, False);
end;

class function TGpWgpuReadback.StartRectangles(const AAdapter: IGpWgpuAdapter;
  const AScene: TGpRenderScene; const AShader: UTF8String; AMeasure: Boolean):
  TGpResult<TGpWgpuReadback, TGpWgpuError>;
begin
  Result := StartJob(AAdapter, AScene.Width, AScene.Height, AShader, @AScene, AMeasure);
end;

class function TGpWgpuReadback.StartJob(const AAdapter: IGpWgpuAdapter; AWidth, AHeight: Integer;
  const AShader: UTF8String; AScene: PGpRenderScene; AMeasure: Boolean):
  TGpResult<TGpWgpuReadback, TGpWgpuError>;
type
  TStartResult = TGpResult<TGpWgpuReadback, TGpWgpuError>;
begin
  if AAdapter = nil then
    Exit(TStartResult.Err(TGpWgpuError.Create(gpWgpuDeviceFailed, 'An adapter is required')));
  if (AWidth <= 0) or (AHeight <= 0) then
    Exit(TStartResult.Err(TGpWgpuError.Create(gpWgpuInvalidTarget, 'Expected a positive texture size')));
  var Job := TGpWgpuReadback.Create(AAdapter);
  try
    Job.FMeasure := AMeasure;
    Job.FSpan := WorkgroupSize;
    if AScene <> nil then Job.FSpan := GpTileSize;
    var Error := Job.OpenDevice(AWidth, AHeight);
    if Error.IsSome then Exit(TStartResult.Err(Error.Value));
    Job.PushScopes;
    Error := Job.PopScopes(Job.CreatePipeline(AShader));
    if Error.IsSome then Exit(TStartResult.Err(Error.Value));
    if AScene <> nil then
    begin
      Job.PushScopes;
      Error := Job.PopScopes(Job.Upload(AScene^));
      if Error.IsSome then Exit(TStartResult.Err(Error.Value));
      if AMeasure then
      begin
        Job.FApi.QueueSubmit(Job.FQueue, 0, nil);
        Job.FApi.DevicePoll(Job.FDevice, 1, nil);
        Job.FStats.UploadUs := Microseconds(Job.FTimer);
        Error := Job.DeviceError;
        if Error.IsSome then Exit(TStartResult.Err(Error.Value));
      end;
    end;
    Job.PushScopes;
    Error := Job.PopScopes(Job.Encode);
    if Error.IsSome then Exit(TStartResult.Err(Error.Value));
    Error := Job.SubmitAndMap;
    if Error.IsSome then Exit(TStartResult.Err(Error.Value));
    Result := TStartResult.Ok(Job);
    Job := nil;
  finally
    Job.Free;
  end;
end;

function TGpWgpuReadback.Finish(ATimeoutMs: Cardinal): TGpResult<TGpWgpuPixels, TGpWgpuError>;
type
  TReadResult = TGpResult<TGpWgpuPixels, TGpWgpuError>;
begin
  if FState = cancelled then
    Exit(TReadResult.Err(TGpWgpuError.Create(gpWgpuReadbackCancelled, 'Readback cancelled', FMap.Status)));
  if FState = consumed then
    Exit(TReadResult.Err(TGpWgpuError.Create(gpWgpuReadbackClosed, 'Readback already consumed')));
  var StartTick := GetTickCount64;
  while not (FMap.Called or FLost.Called or FUncaptured.Called) do
  begin
    if GetTickCount64 - StartTick >= ATimeoutMs then
    begin
      Cancel;
      Exit(TReadResult.Err(TGpWgpuError.Create(gpWgpuReadbackTimedOut, 'Timed out waiting for readback')));
    end;
    FApi.DevicePoll(FDevice, 0, nil);
    if not (FMap.Called or FLost.Called or FUncaptured.Called) then
      Sleep(1);
  end;
  FState := consumed;
  var Error := DeviceError;
  if Error.IsSome then Exit(TReadResult.Err(Error.Value));
  if FMap.Status <> WGPUMapAsyncStatus_Success then
    Exit(TReadResult.Err(TGpWgpuError.Create(gpWgpuReadbackFailed, FMap.Message.Text, FMap.Status)));
  try
    var Data := FApi.BufferGetConstMappedRange(FBuffer, 0, FByteCount);
    if Data = nil then
      Exit(TReadResult.Err(TGpWgpuError.Create(gpWgpuReadbackFailed, 'No mapped range for readback')));
    var Pixels: TGpWgpuPixels;
    Pixels.Width := FWidth;
    Pixels.Height := FHeight;
    Pixels.RowPitch := FRowPitch;
    SetLength(Pixels.Bytes, FByteCount);
    Move(Data^, Pixels.Bytes[0], FByteCount);
    Result := TReadResult.Ok(Pixels);
  finally
    FApi.BufferUnmap(FBuffer);
    if FMeasure then FStats.ReadbackUs := Microseconds(FTimer);
  end;
end;

procedure TGpWgpuReadback.Cancel;
begin
  if FState <> pending then
    Exit;
  FState := cancelled;
  FApi.BufferDestroy(FBuffer);
end;

end.
