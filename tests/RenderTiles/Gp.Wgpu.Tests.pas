{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

unit Gp.Wgpu.Tests;

{$ALIGN 8}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}

interface

uses
  System.SysUtils, Gp.Wgpu;

procedure CheckWgpu(const ACheckSoftware: TProc; const ACheckTiles: TProc<IGpWgpuAdapter>);

implementation

uses
  System.IOUtils, Winapi.Windows, Gp.Base, Gp.Wgpu.Api, Gp.Wgpu.Compute;

type
  TProbeCount = function: NativeUInt; cdecl;
  TProbeValue = function(AIndex: NativeUInt): NativeUInt; cdecl;
  TProbeCallback = function(ACallback: TWGPURequestAdapterCallbackInfo): TWGPUFuture; cdecl;

  PCallbackState = ^TCallbackState;
  TCallbackState = record
    Called: Boolean;
    Status: TWGPURequestAdapterStatus;
    Adapter: TWGPUAdapter;
    Userdata2: Pointer;
    Length: NativeUInt;
    Bytes: array[0..2] of AnsiChar;
  end;

procedure Require(ACondition: Boolean; const AMessage: string);
begin
  if not ACondition then
    raise Exception.Create(AMessage);
end;

function Offset(ABase, AField: Pointer): NativeUInt; inline;
begin
  Result := NativeUInt(AField) - NativeUInt(ABase);
end;

function DelphiLayout: TArray<NativeUInt>;
var
  View: TWGPUStringView;
  Chain: TWGPUChainedStruct;
  Instance: TWGPUInstanceDescriptor;
  Options: TWGPURequestAdapterOptions;
  Callback: TWGPURequestAdapterCallbackInfo;
  Future: TWGPUFuture;
  Info: TWGPUAdapterInfo;
  Limits: TWGPULimits;
  RequestDevice: TWGPURequestDeviceCallbackInfo;
  PopScope: TWGPUPopErrorScopeCallbackInfo;
  Map: TWGPUBufferMapCallbackInfo;
  Lost: TWGPUDeviceLostCallbackInfo;
  Uncaptured: TWGPUUncapturedErrorCallbackInfo;
  Device: TWGPUDeviceDescriptor;
  Source: TWGPUShaderSourceWGSL;
  Pipeline: TWGPUComputePipelineDescriptor;
  Compute: TWGPUComputeState;
  Texture: TWGPUTextureDescriptor;
  Buffer: TWGPUBufferDescriptor;
  Entry: TWGPUBindGroupEntry;
  Group: TWGPUBindGroupDescriptor;
  CopyTexture: TWGPUTexelCopyTextureInfo;
  CopyBuffer: TWGPUTexelCopyBufferInfo;
  CopyLayout: TWGPUTexelCopyBufferLayout;
begin
  Result := [
    SizeOf(TWGPUInstance), SizeOf(TWGPUAdapter), SizeOf(TWGPUSurface), SizeOf(TWGPUBool),
    SizeOf(TWGPUSType), SizeOf(TWGPUBackendType), SizeOf(TWGPUFeatureLevel),
    SizeOf(TWGPUPowerPreference), SizeOf(TWGPUAdapterType), SizeOf(TWGPUCallbackMode),
    SizeOf(TWGPURequestAdapterStatus), SizeOf(TWGPUStatus),
    WGPUBackendType_D3D12, WGPUBackendType_Metal, WGPUBackendType_Vulkan,
    WGPUPowerPreference_LowPower, WGPUAdapterType_DiscreteGPU, WGPUAdapterType_IntegratedGPU,
    WGPUCallbackMode_AllowSpontaneous, WGPURequestAdapterStatus_Success,
    WGPURequestAdapterStatus_Unavailable, WGPUStatus_Success,

    SizeOf(View), Offset(@View, @View.Data), Offset(@View, @View.Length),
    SizeOf(Chain), Offset(@Chain, @Chain.Next), Offset(@Chain, @Chain.SType),
    SizeOf(Instance), Offset(@Instance, @Instance.NextInChain),
    Offset(@Instance, @Instance.RequiredFeatureCount),
    Offset(@Instance, @Instance.RequiredFeatures), Offset(@Instance, @Instance.RequiredLimits),
    SizeOf(Options), Offset(@Options, @Options.NextInChain),
    Offset(@Options, @Options.FeatureLevel), Offset(@Options, @Options.PowerPreference),
    Offset(@Options, @Options.ForceFallbackAdapter), Offset(@Options, @Options.BackendType),
    Offset(@Options, @Options.CompatibleSurface),
    SizeOf(Callback), Offset(@Callback, @Callback.NextInChain),
    Offset(@Callback, @Callback.Mode), Offset(@Callback, @@Callback.Callback),
    Offset(@Callback, @Callback.Userdata1), Offset(@Callback, @Callback.Userdata2),
    SizeOf(Future), Offset(@Future, @Future.Id),
    SizeOf(Info), Offset(@Info, @Info.NextInChain), Offset(@Info, @Info.Vendor),
    Offset(@Info, @Info.Architecture), Offset(@Info, @Info.Device),
    Offset(@Info, @Info.Description), Offset(@Info, @Info.BackendType),
    Offset(@Info, @Info.AdapterType), Offset(@Info, @Info.VendorId), Offset(@Info, @Info.DeviceId),
    Offset(@Info, @Info.SubgroupMinSize), Offset(@Info, @Info.SubgroupMaxSize),
    SizeOf(Limits), Offset(@Limits, @Limits.NextInChain),
    Offset(@Limits, @Limits.MaxTextureDimension1D), Offset(@Limits, @Limits.MaxTextureDimension2D),
    Offset(@Limits, @Limits.MaxTextureDimension3D), Offset(@Limits, @Limits.MaxTextureArrayLayers),
    Offset(@Limits, @Limits.MaxBindGroups), Offset(@Limits, @Limits.MaxBindGroupsPlusVertexBuffers),
    Offset(@Limits, @Limits.MaxBindingsPerBindGroup),
    Offset(@Limits, @Limits.MaxDynamicUniformBuffersPerPipelineLayout),
    Offset(@Limits, @Limits.MaxDynamicStorageBuffersPerPipelineLayout),
    Offset(@Limits, @Limits.MaxSampledTexturesPerShaderStage),
    Offset(@Limits, @Limits.MaxSamplersPerShaderStage), Offset(@Limits, @Limits.MaxStorageBuffersPerShaderStage),
    Offset(@Limits, @Limits.MaxStorageTexturesPerShaderStage),
    Offset(@Limits, @Limits.MaxUniformBuffersPerShaderStage),
    Offset(@Limits, @Limits.MaxUniformBufferBindingSize), Offset(@Limits, @Limits.MaxStorageBufferBindingSize),
    Offset(@Limits, @Limits.MinUniformBufferOffsetAlignment), Offset(@Limits, @Limits.MinStorageBufferOffsetAlignment),
    Offset(@Limits, @Limits.MaxVertexBuffers), Offset(@Limits, @Limits.MaxBufferSize),
    Offset(@Limits, @Limits.MaxVertexAttributes), Offset(@Limits, @Limits.MaxVertexBufferArrayStride),
    Offset(@Limits, @Limits.MaxInterStageShaderVariables), Offset(@Limits, @Limits.MaxColorAttachments),
    Offset(@Limits, @Limits.MaxColorAttachmentBytesPerSample), Offset(@Limits, @Limits.MaxComputeWorkgroupStorageSize),
    Offset(@Limits, @Limits.MaxComputeInvocationsPerWorkgroup), Offset(@Limits, @Limits.MaxComputeWorkgroupSizeX),
    Offset(@Limits, @Limits.MaxComputeWorkgroupSizeY), Offset(@Limits, @Limits.MaxComputeWorkgroupSizeZ),
    Offset(@Limits, @Limits.MaxComputeWorkgroupsPerDimension), Offset(@Limits, @Limits.MaxImmediateSize),

    WGPURequestDeviceStatus_Success, WGPUPopErrorScopeStatus_Success,
    WGPUErrorFilter_Validation, WGPUErrorFilter_OutOfMemory,
    WGPUErrorType_NoError, WGPUErrorType_Validation, WGPUMapAsyncStatus_Success, WGPUMapAsyncStatus_Aborted,
    WGPUMapMode_Read, WGPUSType_ShaderSourceWGSL, WGPUTextureAspect_All, WGPUTextureDimension_2D,
    WGPUTextureFormat_RGBA8Unorm, WGPUTextureUsage_CopySrc, WGPUTextureUsage_StorageBinding,
    WGPUBufferUsage_MapRead, WGPUBufferUsage_CopyDst,
    WGPUBufferUsage_Uniform, WGPUBufferUsage_Storage,
    SizeOf(UInt64), SizeOf(Texture.Usage), SizeOf(Buffer.Usage),
    SizeOf(RequestDevice), Offset(@RequestDevice, @@RequestDevice.Callback),
    Offset(@RequestDevice, @RequestDevice.Userdata1), Offset(@RequestDevice, @RequestDevice.Userdata2),
    SizeOf(PopScope), Offset(@PopScope, @@PopScope.Callback),
    Offset(@PopScope, @PopScope.Userdata1), Offset(@PopScope, @PopScope.Userdata2),
    SizeOf(Map), Offset(@Map, @@Map.Callback), Offset(@Map, @Map.Userdata1), Offset(@Map, @Map.Userdata2),
    SizeOf(Lost), Offset(@Lost, @@Lost.Callback), Offset(@Lost, @Lost.Userdata1),
    SizeOf(Uncaptured), Offset(@Uncaptured, @@Uncaptured.Callback), Offset(@Uncaptured, @Uncaptured.Userdata1),
    SizeOf(Device), Offset(@Device, @Device.RequiredFeatureCount), Offset(@Device, @Device.RequiredLimits),
    Offset(@Device, @Device.DefaultQueue), Offset(@Device, @Device.DeviceLostCallbackInfo),
    Offset(@Device, @Device.UncapturedErrorCallbackInfo),
    SizeOf(Source), Offset(@Source, @Source.Code), SizeOf(TWGPUShaderModuleDescriptor),
    SizeOf(Pipeline), Offset(@Pipeline, @Pipeline.Layout), Offset(@Pipeline, @Pipeline.Compute),
    SizeOf(Compute), Offset(@Compute, @Compute.ShaderModule), Offset(@Compute, @Compute.EntryPoint),
    SizeOf(TWGPUExtent3D), SizeOf(Texture), Offset(@Texture, @Texture.Usage),
    Offset(@Texture, @Texture.Dimension), Offset(@Texture, @Texture.Size),
    Offset(@Texture, @Texture.Format), Offset(@Texture, @Texture.ViewFormats),
    SizeOf(Buffer), Offset(@Buffer, @Buffer.Usage), Offset(@Buffer, @Buffer.Size),
    Offset(@Buffer, @Buffer.MappedAtCreation),
    SizeOf(Entry), Offset(@Entry, @Entry.Binding), Offset(@Entry, @Entry.TextureView),
    SizeOf(Group), Offset(@Group, @Group.Layout), Offset(@Group, @Group.EntryCount), Offset(@Group, @Group.Entries),
    SizeOf(CopyTexture), Offset(@CopyTexture, @CopyTexture.MipLevel),
    Offset(@CopyTexture, @CopyTexture.Origin), Offset(@CopyTexture, @CopyTexture.Aspect),
    SizeOf(CopyBuffer), Offset(@CopyBuffer, @CopyBuffer.Buffer),
    SizeOf(CopyLayout), Offset(@CopyLayout, @CopyLayout.BytesPerRow), Offset(@CopyLayout, @CopyLayout.RowsPerImage)];
end;

procedure ProbeCallback(AStatus: TWGPURequestAdapterStatus; AAdapter: TWGPUAdapter;
  AMessage: TWGPUStringView; AUserdata1, AUserdata2: Pointer); cdecl;
begin
  var State := PCallbackState(AUserdata1);
  State.Called := True;
  State.Status := AStatus;
  State.Adapter := AAdapter;
  State.Userdata2 := AUserdata2;
  State.Length := AMessage.Length;
  if (AMessage.Length = Length(State.Bytes)) and (AMessage.Data <> nil) then
    Move(AMessage.Data^, State.Bytes[0], Length(State.Bytes));
end;

procedure CheckAbi(const AProbePath: string);
begin
  var Probe := LoadLibraryExW(PChar(AProbePath), 0, $00000100 or $00000800);
  Require(Probe <> 0, 'load WebGPU C probe: ' + SysErrorMessage(GetLastError));
  try
    var Count: TProbeCount;
    var Value: TProbeValue;
    var Invoke: TProbeCallback;
    @Count := GetProcAddress(Probe, 'gpWgpuAbiCount');
    @Value := GetProcAddress(Probe, 'gpWgpuAbiValue');
    @Invoke := GetProcAddress(Probe, 'gpWgpuAbiCallback');
    Require(Assigned(Count) and Assigned(Value) and Assigned(Invoke), 'C probe exports');
    var Layout := DelphiLayout;
    Require(Count() = NativeUInt(Length(Layout)), 'C and Delphi ABI entry counts');
    for var I := 0 to High(Layout) do
    begin
      var Expected := Value(NativeUInt(I));
      if Layout[I] <> Expected then
        Require(False, Format('WebGPU ABI entry %d: C %d, Delphi %d', [I, Expected, Layout[I]]));
    end;
    var State := Default(TCallbackState);
    var Callback := Default(TWGPURequestAdapterCallbackInfo);
    Callback.Mode := WGPUCallbackMode_AllowSpontaneous;
    Callback.Callback := ProbeCallback;
    Callback.Userdata1 := @State;
    Callback.Userdata2 := @Layout;
    var Future := Invoke(Callback);
    Require(Future.Id = $1020304050607080, 'C ABI returns WGPUFuture by value');
    Require(State.Called and (State.Status = WGPURequestAdapterStatus_Unavailable) and
      (State.Adapter = Pointer($1234)) and (State.Userdata2 = @Layout) and (State.Length = 3) and
      (State.Bytes[0] = 'A') and (State.Bytes[1] = #0) and (State.Bytes[2] = 'Z'),
      'C ABI calls Delphi with status, adapter, WGPUStringView and both userdata pointers');
    Writeln('WGPU ABI: ', Length(Layout), ' entries and callback PASS');
  finally
    FreeLibrary(Probe);
  end;
end;

procedure CheckLoaderFailures(const ACheckSoftware: TProc);
begin
  var Loaded := TGpWgpu.Load('wgpu_native.dll');
  Require(Loaded.IsError and (Loaded.Error.Code = gpWgpuInvalidPath), 'wgpu rejects relative paths');
  var Missing := TPath.Combine(TPath.GetTempPath, TPath.GetRandomFileName + '.dll');
  Loaded := TGpWgpu.Load(Missing);
  Require(Loaded.IsError and (Loaded.Error.Code = gpWgpuDllNotFound), 'wgpu missing DLL reason');
  var SystemPath: array[0..MAX_PATH] of Char;
  var Chars := GetSystemDirectory(@SystemPath[0], Length(SystemPath));
  Require((Chars > 0) and (Chars < Cardinal(Length(SystemPath))), 'locate the Windows system directory');
  Loaded := TGpWgpu.Load(TPath.Combine(PChar(@SystemPath[0]), 'version.dll'));
  Require(Loaded.IsError and (Loaded.Error.Code = gpWgpuMissingExport) and
    (Loaded.Error.Message = 'wgpuGetVersion'), 'wgpu missing export reason');
  ACheckSoftware();
end;

function StartReadback(const AAdapter: IGpWgpuAdapter; const AShader: UTF8String): TGpWgpuReadback;
begin
  var Started := TGpWgpuReadback.Start(AAdapter, 17, 19, AShader);
  if Started.IsError then
    Require(False, Format('wgpu compute start: %s (issue %d, native %d)',
      [Started.Error.Message, Ord(Started.Error.Code), Started.Error.NativeCode]));
  Result := Started.Value;
end;

procedure CheckPattern(const APixels: TGpWgpuPixels);
begin
  Require((APixels.Width = 17) and (APixels.Height = 19) and (APixels.RowPitch = 256) and
    (Length(APixels.Bytes) = 256 * 19), 'wgpu padded readback layout');
  for var Y := 0 to 18 do
  begin
    var Row := Y * APixels.RowPitch;
    for var X := 0 to 16 do
    begin
      var Offset := Row + 4 * X;
      if (APixels.Bytes[Offset] <> ((17 * X + 3 * Y) and $FF)) or
         (APixels.Bytes[Offset + 1] <> ((29 * Y + X) and $FF)) or
         (APixels.Bytes[Offset + 2] <> (X xor Y)) or (APixels.Bytes[Offset + 3] <> 255) then
        Require(False, Format('wgpu pattern mismatch at (%d,%d)', [X, Y]));
    end;
    for var P := 17 * 4 to APixels.RowPitch - 1 do
      if APixels.Bytes[Row + P] <> 0 then
        Require(False, Format('wgpu row %d padding byte %d was written', [Y, P]));
  end;
end;

procedure CheckCompute(var AAdapter: IGpWgpuAdapter; const ACheckSoftware: TProc);
const
  ShaderPath = '..\..\src\Gp.RendererWgpu\shaders\readback-pattern.wgsl';
begin
  var Shader := UTF8Encode(TFile.ReadAllText(ShaderPath, TEncoding.UTF8));
  var Invalid := TGpWgpuReadback.Start(AAdapter, 17, 19, '@compute fn main( {');
  if Invalid.IsOk then Invalid.Value.Free;
  Require(Invalid.IsError and (Invalid.Error.Code = gpWgpuValidationFailed) and
    (Invalid.Error.NativeCode = WGPUErrorType_Validation) and (Invalid.Error.Message <> ''),
    'invalid WGSL reports the native validation error');
  ACheckSoftware();

  var Job := StartReadback(AAdapter, Shader);
  try
    Job.Cancel;
    Job.Cancel;
    var Cancelled := Job.Finish;
    Require(Cancelled.IsError and (Cancelled.Error.Code = gpWgpuReadbackCancelled) and
      (Cancelled.Error.NativeCode = WGPUMapAsyncStatus_Aborted),
      'cancellation aborts the pending native map without returning pixels');
  finally
    Job.Free;
  end;

  Job := StartReadback(AAdapter, Shader);
  try
    var TimedOut := Job.Finish(0);
    Require(TimedOut.IsError and (TimedOut.Error.Code = gpWgpuReadbackTimedOut),
      'readback deadline cancels a pending map');
  finally
    Job.Free;
  end;

  // Destroy the owner while a callback is still registered, without Finish or Cancel.
  Job := StartReadback(AAdapter, Shader);
  Job.Free;
  for var I := 1 to 4 do
  begin
    Job := StartReadback(AAdapter, Shader);
    var Pixels: TGpWgpuPixels;
    try
      if I = 4 then
        AAdapter := nil;
      var Completed := Job.Finish;
      if Completed.IsError then
        Require(False, Format('wgpu readback: %s (issue %d, native %d)',
          [Completed.Error.Message, Ord(Completed.Error.Code), Completed.Error.NativeCode]));
      Pixels := Completed.Value;
      var Second := Job.Finish;
      Require(Second.IsError and (Second.Error.Code = gpWgpuReadbackClosed),
        'successful readback is consumed only once');
    finally
      Job.Free;
    end;
    CheckPattern(Pixels);
  end;
  Require(GetModuleHandle('wgpu_native.dll') = 0, 'last readback releases the adapter and DLL');
  Writeln('WGPU compute: readback-pattern-v1, 17x19, row pitch 256, GPU pixels and padding PASS');
  Writeln('WGPU compute: validation, cancellation, deadline, pending destruction and four re-creations PASS');
end;

procedure CheckAdapter(const ADllPath: string; const ACheckSoftware: TProc;
  const ACheckTiles: TProc<IGpWgpuAdapter>);
begin
  var Selection := GetEnvironmentVariable('GP_WGPU_TEST_BACKEND');
  var AutoBackend := (Selection = '') or SameText(Selection, 'Auto');
  var Backend := WGPUBackendType_D3D12;
  var BackendName := 'D3D12';
  if SameText(Selection, 'Vulkan') then
  begin
    Backend := WGPUBackendType_Vulkan;
    BackendName := 'Vulkan';
  end
  else
    Require(AutoBackend or SameText(Selection, 'D3D12'), 'unknown required WGPU backend: ' + Selection);

  var RequireIntegrated := GetEnvironmentVariable('GP_WGPU_TEST_INTEGRATED') = '1';
  var PowerPreference: TWGPUPowerPreference := 0;
  if RequireIntegrated then
    PowerPreference := WGPUPowerPreference_LowPower;

  var Loaded := TGpWgpu.Load(ADllPath);
  if Loaded.IsError then
    Require(False, Format('required wgpu DLL: %s (issue %d, native %d)',
      [Loaded.Error.Message, Ord(Loaded.Error.Code), Loaded.Error.NativeCode]));
  var LibraryRef := Loaded.Value;
  var Failed := TGpWgpu.RequestAdapter(LibraryRef, WGPUBackendType_Metal);
  Require(Failed.IsError and (Failed.Error.Code = gpWgpuAdapterUnavailable) and
    (Failed.Error.NativeCode = WGPURequestAdapterStatus_Unavailable) and
    (Failed.Error.Message <> ''), 'Win64 Metal adapter fails with the pinned native status and message');
  ACheckSoftware();

  var Requested := TGpWgpu.RequestAdapter(LibraryRef, Backend, PowerPreference);
  if AutoBackend and Requested.IsError and (Requested.Error.Code = gpWgpuAdapterUnavailable) then
  begin
    Writeln('WGPU D3D12 unavailable: ', Requested.Error.Message);
    Backend := WGPUBackendType_Vulkan;
    BackendName := 'Vulkan';
    Requested := TGpWgpu.RequestAdapter(LibraryRef, Backend, PowerPreference);
  end;
  if Requested.IsError then
    Require(False, Format('required %s adapter: %s (issue %d, native %d)',
      [BackendName, Requested.Error.Message, Ord(Requested.Error.Code), Requested.Error.NativeCode]));
  var Adapter := Requested.Value;
  Requested := Default(TGpResult<IGpWgpuAdapter, TGpWgpuError>);
  Loaded := Default(TGpResult<IGpWgpuLibrary, TGpWgpuError>);
  LibraryRef := nil;
  Require((Adapter.Handle <> nil) and (Adapter.Instance <> nil) and
    (GetModuleHandle('wgpu_native.dll') <> 0), 'adapter retains its instance and DLL');

  var Info := Adapter.Details;
  Require((Info.Name <> '') and (Info.Backend = Backend) and
    (Info.Limits.MaxTextureDimension2D > 0) and (Info.Limits.MaxBufferSize > 0) and
    (Info.Limits.MaxComputeInvocationsPerWorkgroup > 0), 'native reports adapter and compute limits');
  var AdapterKind: string;
  case Info.AdapterType of
    WGPUAdapterType_DiscreteGPU: AdapterKind := 'discrete';
    WGPUAdapterType_IntegratedGPU: AdapterKind := 'integrated';
  else
    AdapterKind := IntToStr(Info.AdapterType);
  end;
  Writeln('WGPU adapter: ', Info.Name, '; backend=', BackendName, '; type=', AdapterKind,
    '; vendor=', IntToHex(Info.VendorId, 4), '; device=', IntToHex(Info.DeviceId, 4));
  Writeln('WGPU driver as reported by backend: ', Info.Driver, ' ', Info.DriverDescription);
  Writeln('WGPU limits: texture2D=', Info.Limits.MaxTextureDimension2D, '; buffer=', Info.Limits.MaxBufferSize,
    '; storage binding=', Info.Limits.MaxStorageBufferBindingSize,
    '; compute invocations=', Info.Limits.MaxComputeInvocationsPerWorkgroup);
  if RequireIntegrated then
    Require(Info.AdapterType = WGPUAdapterType_IntegratedGPU, 'required integrated GPU; selected ' + AdapterKind)
  else if not AutoBackend then
    Require((Info.AdapterType = WGPUAdapterType_DiscreteGPU) or
      (Info.AdapterType = WGPUAdapterType_IntegratedGPU), 'required hardware GPU; selected ' + AdapterKind);
  ACheckTiles(Adapter);
  CheckCompute(Adapter, ACheckSoftware);
end;

procedure CheckWgpu(const ACheckSoftware: TProc; const ACheckTiles: TProc<IGpWgpuAdapter>);
begin
  CheckLoaderFailures(ACheckSoftware);
  var DllPath := GetEnvironmentVariable('GP_WGPU_A4_DLL');
  var ProbePath := GetEnvironmentVariable('GP_WGPU_A4_ABI_PROBE');
  if (DllPath = '') and (ProbePath = '') then
  begin
    Writeln('SKIP WGPU native ABI, adapter and compute (run-wgpu-a4.ps1 enables required mode)');
    Exit;
  end;
  Require((DllPath <> '') and (ProbePath <> ''), 'required WGPU mode needs both DLL paths');
  CheckAbi(ProbePath);
  CheckAdapter(DllPath, ACheckSoftware, ACheckTiles);
end;

end.
