{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

unit Gp.Wgpu;

{$ALIGN 8}
{$MINENUMSIZE 4}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}

interface

uses
  Gp.Base, Gp.Wgpu.Api;

type
  TGpWgpuIssue = (gpWgpuInvalidPath, gpWgpuDllNotFound, gpWgpuLoadFailed,
    gpWgpuMissingExport, gpWgpuWrongVersion, gpWgpuInvalidBackend, gpWgpuInstanceFailed,
    gpWgpuAdapterUnavailable, gpWgpuAdapterFailed, gpWgpuAdapterInfoFailed,
    gpWgpuAdapterLimitsFailed, gpWgpuDeviceFailed, gpWgpuDeviceLost, gpWgpuUncapturedError,
    gpWgpuValidationFailed, gpWgpuOutOfMemory, gpWgpuInvalidTarget, gpWgpuComputeFailed,
    gpWgpuReadbackFailed, gpWgpuReadbackCancelled, gpWgpuReadbackTimedOut, gpWgpuReadbackClosed);

  TGpWgpuError = record
    Code: TGpWgpuIssue;
    NativeCode: UInt32;
    Message: string;
    class function Create(ACode: TGpWgpuIssue; const AMessage: string;
      ANativeCode: UInt32 = 0): TGpWgpuError; static;
  end;

  TGpWgpuCallbackMessage = record
  strict private
    FLength: NativeUInt;
    FBytes: array[0..1023] of AnsiChar;
  public
    procedure Capture(const AView: TWGPUStringView);
    function Text: string;
  end;

  TGpWgpuAdapterDetails = record
    Name, Driver, DriverDescription: string;
    Backend: TWGPUBackendType;
    AdapterType: TWGPUAdapterType;
    VendorId, DeviceId: UInt32;
    Limits: TWGPULimits;
  end;

  IGpWgpuLibrary = interface
    // Function pointers remain valid while a library or its adapter is retained.
    function Api: TGpWgpuApi;
  end;

  IGpWgpuAdapter = interface
    function Api: TGpWgpuApi;
    function Handle: TWGPUAdapter;
    function Instance: TWGPUInstance;
    function Details: TGpWgpuAdapterDetails;
  end;

  TGpWgpu = record
    // A trusted local absolute file path supplied by the embedder. Never searches PATH.
    class function Load(const ADllPath: string): TGpResult<IGpWgpuLibrary, TGpWgpuError>; static;
    class function RequestAdapter(const ALibrary: IGpWgpuLibrary;
      ABackend: TWGPUBackendType; APowerPreference: TWGPUPowerPreference = 0):
      TGpResult<IGpWgpuAdapter, TGpWgpuError>; static;
  end;

implementation

uses
  System.SysUtils, System.AnsiStrings, Winapi.Windows;

const
  SearchDllLoadDir = $00000100;
  SearchSystem32 = $00000800;

type
  TGpWgpuLibrary = class(TInterfacedObject, IGpWgpuLibrary)
  private
    FModule: HMODULE;
    FApi: TGpWgpuApi;
  public
    destructor Destroy; override;
    function Api: TGpWgpuApi;
  end;

  TGpWgpuAdapter = class(TInterfacedObject, IGpWgpuAdapter)
  private
    FLibrary: IGpWgpuLibrary;
    FInstance: TWGPUInstance;
    FAdapter: TWGPUAdapter;
    FDetails: TGpWgpuAdapterDetails;
  public
    destructor Destroy; override;
    function Api: TGpWgpuApi;
    function Handle: TWGPUAdapter;
    function Instance: TWGPUInstance;
    function Details: TGpWgpuAdapterDetails;
  end;

  PAdapterRequest = ^TAdapterRequest;
  TAdapterRequest = record
    Called: Boolean;
    Status: TWGPURequestAdapterStatus;
    Adapter: TWGPUAdapter;
    Message: TGpWgpuCallbackMessage;
  end;

class function TGpWgpuError.Create(ACode: TGpWgpuIssue; const AMessage: string;
  ANativeCode: UInt32): TGpWgpuError;
begin
  Result.Code := ACode;
  Result.NativeCode := ANativeCode;
  Result.Message := AMessage;
end;

function IsAbsoluteLocalPath(const APath: string): Boolean;
begin
  Result := (Length(APath) >= 4) and CharInSet(APath[1], ['A'..'Z', 'a'..'z']) and
    (APath[2] = ':') and CharInSet(APath[3], ['\', '/']) and (Pos(#0, APath) = 0);
end;

destructor TGpWgpuLibrary.Destroy;
begin
  if FModule <> 0 then
    FreeLibrary(FModule);
  inherited;
end;

function TGpWgpuLibrary.Api: TGpWgpuApi;
begin
  Result := FApi;
end;

class function TGpWgpu.Load(const ADllPath: string): TGpResult<IGpWgpuLibrary, TGpWgpuError>;
type
  TLoadResult = TGpResult<IGpWgpuLibrary, TGpWgpuError>;
var
  Module: HMODULE;
  Missing: string;

  function Resolve(const AName: UTF8String): Pointer;
  begin
    Result := GetProcAddress(Module, PAnsiChar(AName));
    if (Result = nil) and (Missing = '') then
      Missing := string(AName);
  end;

begin
  if not IsAbsoluteLocalPath(ADllPath) then
    Exit(TLoadResult.Err(TGpWgpuError.Create(gpWgpuInvalidPath, 'Expected an absolute local DLL path')));
  Module := LoadLibraryExW(PChar(ADllPath), 0, SearchDllLoadDir or SearchSystem32);
  if Module = 0 then
  begin
    var NativeCode := GetLastError;
    if ((NativeCode = ERROR_FILE_NOT_FOUND) or (NativeCode = ERROR_PATH_NOT_FOUND) or
        (NativeCode = ERROR_MOD_NOT_FOUND)) and
       not FileExists(ADllPath) then
      Exit(TLoadResult.Err(TGpWgpuError.Create(gpWgpuDllNotFound, ADllPath, NativeCode)));
    Exit(TLoadResult.Err(TGpWgpuError.Create(gpWgpuLoadFailed, ADllPath, NativeCode)));
  end;
  try
    var Api: TGpWgpuApi;
    @Api.GetVersion := Resolve('wgpuGetVersion');
    @Api.CreateInstance := Resolve('wgpuCreateInstance');
    @Api.InstanceRelease := Resolve('wgpuInstanceRelease');
    @Api.InstanceRequestAdapter := Resolve('wgpuInstanceRequestAdapter');
    @Api.AdapterRelease := Resolve('wgpuAdapterRelease');
    @Api.AdapterGetInfo := Resolve('wgpuAdapterGetInfo');
    @Api.AdapterInfoFreeMembers := Resolve('wgpuAdapterInfoFreeMembers');
    @Api.AdapterGetLimits := Resolve('wgpuAdapterGetLimits');
    @Api.AdapterRequestDevice := Resolve('wgpuAdapterRequestDevice');
    @Api.DeviceGetLimits := Resolve('wgpuDeviceGetLimits');
    @Api.DeviceGetQueue := Resolve('wgpuDeviceGetQueue');
    @Api.DevicePushErrorScope := Resolve('wgpuDevicePushErrorScope');
    @Api.DevicePopErrorScope := Resolve('wgpuDevicePopErrorScope');
    @Api.DevicePoll := Resolve('wgpuDevicePoll');
    @Api.DeviceDestroy := Resolve('wgpuDeviceDestroy');
    @Api.DeviceRelease := Resolve('wgpuDeviceRelease');
    @Api.QueueSubmit := Resolve('wgpuQueueSubmit');
    @Api.QueueWriteBuffer := Resolve('wgpuQueueWriteBuffer');
    @Api.QueueRelease := Resolve('wgpuQueueRelease');
    @Api.DeviceCreateShaderModule := Resolve('wgpuDeviceCreateShaderModule');
    @Api.ShaderModuleRelease := Resolve('wgpuShaderModuleRelease');
    @Api.DeviceCreateComputePipeline := Resolve('wgpuDeviceCreateComputePipeline');
    @Api.ComputePipelineGetBindGroupLayout := Resolve('wgpuComputePipelineGetBindGroupLayout');
    @Api.ComputePipelineRelease := Resolve('wgpuComputePipelineRelease');
    @Api.BindGroupLayoutRelease := Resolve('wgpuBindGroupLayoutRelease');
    @Api.DeviceCreateBindGroup := Resolve('wgpuDeviceCreateBindGroup');
    @Api.BindGroupRelease := Resolve('wgpuBindGroupRelease');
    @Api.DeviceCreateTexture := Resolve('wgpuDeviceCreateTexture');
    @Api.TextureCreateView := Resolve('wgpuTextureCreateView');
    @Api.TextureViewRelease := Resolve('wgpuTextureViewRelease');
    @Api.TextureRelease := Resolve('wgpuTextureRelease');
    @Api.DeviceCreateBuffer := Resolve('wgpuDeviceCreateBuffer');
    @Api.BufferMapAsync := Resolve('wgpuBufferMapAsync');
    @Api.BufferGetConstMappedRange := Resolve('wgpuBufferGetConstMappedRange');
    @Api.BufferUnmap := Resolve('wgpuBufferUnmap');
    @Api.BufferDestroy := Resolve('wgpuBufferDestroy');
    @Api.BufferRelease := Resolve('wgpuBufferRelease');
    @Api.DeviceCreateCommandEncoder := Resolve('wgpuDeviceCreateCommandEncoder');
    @Api.CommandEncoderBeginComputePass := Resolve('wgpuCommandEncoderBeginComputePass');
    @Api.ComputePassEncoderSetPipeline := Resolve('wgpuComputePassEncoderSetPipeline');
    @Api.ComputePassEncoderSetBindGroup := Resolve('wgpuComputePassEncoderSetBindGroup');
    @Api.ComputePassEncoderDispatchWorkgroups := Resolve('wgpuComputePassEncoderDispatchWorkgroups');
    @Api.ComputePassEncoderEnd := Resolve('wgpuComputePassEncoderEnd');
    @Api.ComputePassEncoderRelease := Resolve('wgpuComputePassEncoderRelease');
    @Api.CommandEncoderCopyTextureToBuffer := Resolve('wgpuCommandEncoderCopyTextureToBuffer');
    @Api.CommandEncoderFinish := Resolve('wgpuCommandEncoderFinish');
    @Api.CommandEncoderRelease := Resolve('wgpuCommandEncoderRelease');
    @Api.CommandBufferRelease := Resolve('wgpuCommandBufferRelease');
    if Missing <> '' then
      Exit(TLoadResult.Err(TGpWgpuError.Create(gpWgpuMissingExport, Missing)));
    var Version := Api.GetVersion();
    if Version <> GpWgpuNativeVersion then
      Exit(TLoadResult.Err(TGpWgpuError.Create(gpWgpuWrongVersion, 'Expected wgpu-native v29.0.1.1', Version)));

    var LibraryObject := TGpWgpuLibrary.Create;
    LibraryObject.FApi := Api;
    LibraryObject.FModule := Module;
    Module := 0;
    Result := TLoadResult.Ok(LibraryObject);
  finally
    if Module <> 0 then
      FreeLibrary(Module);
  end;
end;

destructor TGpWgpuAdapter.Destroy;
begin
  var Api := FLibrary.Api;
  Api.AdapterRelease(FAdapter);
  Api.InstanceRelease(FInstance);
  inherited;
end;

function TGpWgpuAdapter.Api: TGpWgpuApi;
begin
  Result := FLibrary.Api;
end;

function TGpWgpuAdapter.Handle: TWGPUAdapter;
begin
  Result := FAdapter;
end;

function TGpWgpuAdapter.Instance: TWGPUInstance;
begin
  Result := FInstance;
end;

function TGpWgpuAdapter.Details: TGpWgpuAdapterDetails;
begin
  Result := FDetails;
end;

procedure ReceiveAdapter(AStatus: TWGPURequestAdapterStatus; AAdapter: TWGPUAdapter;
  AMessage: TWGPUStringView; AUserdata1, AUserdata2: Pointer); cdecl;
begin
  var Request := PAdapterRequest(AUserdata1);
  Request.Called := True;
  Request.Status := AStatus;
  Request.Adapter := AAdapter;
  Request.Message.Capture(AMessage);
end;

procedure TGpWgpuCallbackMessage.Capture(const AView: TWGPUStringView);
begin
  // Callback memory is borrowed. Copy bytes without allocating or raising through C.
  FLength := 0;
  if AView.Data = nil then
    Exit;
  var Count := AView.Length;
  if Count > Length(FBytes) then
    Count := Length(FBytes);
  if AView.Length = High(NativeUInt) then
  begin
    Count := 0;
    while (Count < Length(FBytes)) and (AView.Data[Count] <> #0) do
      Inc(Count);
  end;
  if Count <> 0 then
    Move(AView.Data^, FBytes[0], Count);
  FLength := Count;
end;

function DecodeString(const AView: TWGPUStringView): string;
begin
  if AView.Data = nil then
    Exit('');
  var Utf8: UTF8String;
  if AView.Length = High(NativeUInt) then
    SetString(Utf8, AView.Data, System.AnsiStrings.StrLen(AView.Data))
  else
    SetString(Utf8, AView.Data, AView.Length);
  Result := UTF8ToString(Utf8);
end;

function TGpWgpuCallbackMessage.Text: string;
begin
  var View: TWGPUStringView;
  View.Data := @FBytes[0];
  View.Length := FLength;
  Result := DecodeString(View);
end;

class function TGpWgpu.RequestAdapter(const ALibrary: IGpWgpuLibrary;
  ABackend: TWGPUBackendType; APowerPreference: TWGPUPowerPreference):
  TGpResult<IGpWgpuAdapter, TGpWgpuError>;
type
  TAdapterResult = TGpResult<IGpWgpuAdapter, TGpWgpuError>;
var
  Request: TAdapterRequest;
  Details: TGpWgpuAdapterDetails;
begin
  if (ABackend <> WGPUBackendType_D3D12) and (ABackend <> WGPUBackendType_Vulkan) and
     (ABackend <> WGPUBackendType_Metal) then
    Exit(TAdapterResult.Err(TGpWgpuError.Create(gpWgpuInvalidBackend, 'Unsupported adapter backend', ABackend)));
  if ALibrary = nil then
    Exit(TAdapterResult.Err(TGpWgpuError.Create(gpWgpuLoadFailed, 'The wgpu-native library is not loaded')));
  var Api := ALibrary.Api;
  var Descriptor := Default(TWGPUInstanceDescriptor);
  var Instance := Api.CreateInstance(@Descriptor);
  if Instance = nil then
    Exit(TAdapterResult.Err(TGpWgpuError.Create(gpWgpuInstanceFailed, 'wgpuCreateInstance returned no instance')));
  Request := Default(TAdapterRequest);
  try
    var Options := Default(TWGPURequestAdapterOptions);
    Options.BackendType := ABackend;
    Options.PowerPreference := APowerPreference;
    var Callback := Default(TWGPURequestAdapterCallbackInfo);
    Callback.Mode := WGPUCallbackMode_AllowSpontaneous;
    Callback.Callback := ReceiveAdapter;
    Callback.Userdata1 := @Request;
    // v29.0.1.1 completes this request inline and returns a null future.
    var Future := Api.InstanceRequestAdapter(Instance, @Options, Callback);
    if (Future.Id <> 0) or not Request.Called then
      Exit(TAdapterResult.Err(TGpWgpuError.Create(gpWgpuAdapterFailed, 'Unexpected adapter callback behavior')));
    if (Request.Status <> WGPURequestAdapterStatus_Success) or (Request.Adapter = nil) then
    begin
      var Issue := gpWgpuAdapterFailed;
      if Request.Status = WGPURequestAdapterStatus_Unavailable then
        Issue := gpWgpuAdapterUnavailable;
      Exit(TAdapterResult.Err(TGpWgpuError.Create(Issue, Request.Message.Text, Request.Status)));
    end;

    var Info := Default(TWGPUAdapterInfo);
    var Status := Api.AdapterGetInfo(Request.Adapter, @Info);
    if Status <> WGPUStatus_Success then
      Exit(TAdapterResult.Err(TGpWgpuError.Create(gpWgpuAdapterInfoFailed, 'wgpuAdapterGetInfo', Status)));
    try
      Details.Name := DecodeString(Info.Device);
      Details.Driver := DecodeString(Info.Vendor);
      Details.DriverDescription := DecodeString(Info.Description);
      Details.Backend := Info.BackendType;
      Details.AdapterType := Info.AdapterType;
      Details.VendorId := Info.VendorId;
      Details.DeviceId := Info.DeviceId;
    finally
      Api.AdapterInfoFreeMembers(Info);
    end;
    Details.Limits := Default(TWGPULimits);
    Status := Api.AdapterGetLimits(Request.Adapter, @Details.Limits);
    if Status <> WGPUStatus_Success then
      Exit(TAdapterResult.Err(TGpWgpuError.Create(gpWgpuAdapterLimitsFailed, 'wgpuAdapterGetLimits', Status)));

    var AdapterObject := TGpWgpuAdapter.Create;
    AdapterObject.FLibrary := ALibrary;
    AdapterObject.FDetails := Details;
    AdapterObject.FAdapter := Request.Adapter;
    AdapterObject.FInstance := Instance;
    Request.Adapter := nil;
    Instance := nil;
    Result := TAdapterResult.Ok(AdapterObject);
  finally
    if Request.Adapter <> nil then
      Api.AdapterRelease(Request.Adapter);
    if Instance <> nil then
      Api.InstanceRelease(Instance);
  end;
end;

end.
