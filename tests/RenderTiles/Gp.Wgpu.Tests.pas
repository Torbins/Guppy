{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

unit Gp.Wgpu.Tests;

{$ALIGN 8}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}

interface

uses
  System.SysUtils;

procedure CheckWgpu(const ACheckSoftware: TProc);

implementation

uses
  System.IOUtils, Winapi.Windows, Gp.Base, Gp.Wgpu, Gp.Wgpu.Api;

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
begin
  Result := [
    SizeOf(TWGPUInstance), SizeOf(TWGPUAdapter), SizeOf(TWGPUSurface), SizeOf(TWGPUBool),
    SizeOf(TWGPUSType), SizeOf(TWGPUBackendType), SizeOf(TWGPUFeatureLevel),
    SizeOf(TWGPUPowerPreference), SizeOf(TWGPUAdapterType), SizeOf(TWGPUCallbackMode),
    SizeOf(TWGPURequestAdapterStatus), SizeOf(TWGPUStatus),
    WGPUBackendType_D3D12, WGPUBackendType_Metal, WGPUBackendType_Vulkan,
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
    Offset(@Limits, @Limits.MaxComputeWorkgroupsPerDimension), Offset(@Limits, @Limits.MaxImmediateSize)];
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

procedure CheckAdapter(const ADllPath: string; const ACheckSoftware: TProc);
begin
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

  var Backend := WGPUBackendType_D3D12;
  var BackendName := 'D3D12';
  var Requested := TGpWgpu.RequestAdapter(LibraryRef, Backend);
  if Requested.IsError and (Requested.Error.Code = gpWgpuAdapterUnavailable) then
  begin
    Writeln('WGPU D3D12 unavailable: ', Requested.Error.Message);
    Backend := WGPUBackendType_Vulkan;
    BackendName := 'Vulkan';
    Requested := TGpWgpu.RequestAdapter(LibraryRef, Backend);
  end;
  if Requested.IsError then
    Require(False, Format('required %s adapter: %s (issue %d, native %d)',
      [BackendName, Requested.Error.Message, Ord(Requested.Error.Code), Requested.Error.NativeCode]));
  var Adapter := Requested.Value;
  Loaded := Default(TGpResult<IGpWgpuLibrary, TGpWgpuError>);
  LibraryRef := nil;
  Require((Adapter.Handle <> nil) and (Adapter.Instance <> nil) and
    (GetModuleHandle('wgpu_native.dll') <> 0), 'adapter retains its instance and DLL');

  var Info := Adapter.Details;
  Require((Info.Name <> '') and (Info.Backend = Backend) and
    (Info.Limits.MaxTextureDimension2D > 0) and (Info.Limits.MaxBufferSize > 0) and
    (Info.Limits.MaxComputeInvocationsPerWorkgroup > 0), 'native reports adapter and compute limits');
  Writeln('WGPU adapter: ', Info.Name, '; backend=', BackendName,
    '; vendor=', IntToHex(Info.VendorId, 4), '; device=', IntToHex(Info.DeviceId, 4));
  Writeln('WGPU driver as reported by backend: ', Info.Driver, ' ', Info.DriverDescription);
  Writeln('WGPU limits: texture2D=', Info.Limits.MaxTextureDimension2D, '; buffer=', Info.Limits.MaxBufferSize,
    '; storage binding=', Info.Limits.MaxStorageBufferBindingSize,
    '; compute invocations=', Info.Limits.MaxComputeInvocationsPerWorkgroup);
  Writeln('WGPU shader: n/a (adapter probe only)');
end;

procedure CheckWgpu(const ACheckSoftware: TProc);
begin
  CheckLoaderFailures(ACheckSoftware);
  var DllPath := GetEnvironmentVariable('GP_WGPU_A4_DLL');
  var ProbePath := GetEnvironmentVariable('GP_WGPU_A4_ABI_PROBE');
  if (DllPath = '') and (ProbePath = '') then
  begin
    Writeln('SKIP WGPU A4 native ABI and adapter (run-wgpu-a4.ps1 enables required mode)');
    Exit;
  end;
  Require((DllPath <> '') and (ProbePath <> ''), 'required WGPU A4 mode needs both DLL paths');
  CheckAbi(ProbePath);
  CheckAdapter(DllPath, ACheckSoftware);
end;

end.
