{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

unit Gp.Wgpu.Api;

{$ALIGN 8}
{$MINENUMSIZE 4}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}

interface

// Win64 C ABI subset for wgpu-native v29.0.1.1; see docs/DEPENDENCIES.md.
type
  TWGPUInstance = type Pointer;
  TWGPUAdapter = type Pointer;
  TWGPUSurface = type Pointer;
  TWGPUBool = type UInt32;
  TWGPUSType = type UInt32;
  TWGPUBackendType = type UInt32;
  TWGPUFeatureLevel = type UInt32;
  TWGPUPowerPreference = type UInt32;
  TWGPUAdapterType = type UInt32;
  TWGPUCallbackMode = type UInt32;
  TWGPURequestAdapterStatus = type UInt32;
  TWGPUStatus = type UInt32;

const
  GpWgpuNativeVersion = $1D000101;
  WGPUBackendType_D3D12 = TWGPUBackendType(4);
  WGPUBackendType_Metal = TWGPUBackendType(5);
  WGPUBackendType_Vulkan = TWGPUBackendType(6);
  WGPUCallbackMode_AllowSpontaneous = TWGPUCallbackMode(3);
  WGPURequestAdapterStatus_Success = TWGPURequestAdapterStatus(1);
  WGPURequestAdapterStatus_Unavailable = TWGPURequestAdapterStatus(3);
  WGPUStatus_Success = TWGPUStatus(1);

type
  TWGPUStringView = record
    Data: PAnsiChar;
    Length: NativeUInt;
  end;

  PWGPUChainedStruct = ^TWGPUChainedStruct;
  TWGPUChainedStruct = record
    Next: PWGPUChainedStruct;
    SType: TWGPUSType;
  end;

  PWGPUInstanceDescriptor = ^TWGPUInstanceDescriptor;
  TWGPUInstanceDescriptor = record
    NextInChain: PWGPUChainedStruct;
    RequiredFeatureCount: NativeUInt;
    RequiredFeatures: PUInt32;
    RequiredLimits: Pointer;
  end;

  PWGPURequestAdapterOptions = ^TWGPURequestAdapterOptions;
  TWGPURequestAdapterOptions = record
    NextInChain: PWGPUChainedStruct;
    FeatureLevel: TWGPUFeatureLevel;
    PowerPreference: TWGPUPowerPreference;
    ForceFallbackAdapter: TWGPUBool;
    BackendType: TWGPUBackendType;
    CompatibleSurface: TWGPUSurface;
  end;

  TWGPURequestAdapterCallback = procedure(AStatus: TWGPURequestAdapterStatus;
    AAdapter: TWGPUAdapter; AMessage: TWGPUStringView; AUserdata1, AUserdata2: Pointer); cdecl;

  TWGPURequestAdapterCallbackInfo = record
    NextInChain: PWGPUChainedStruct;
    Mode: TWGPUCallbackMode;
    Callback: TWGPURequestAdapterCallback;
    Userdata1: Pointer;
    Userdata2: Pointer;
  end;

  TWGPUFuture = record
    Id: UInt64;
  end;

  PWGPUAdapterInfo = ^TWGPUAdapterInfo;
  TWGPUAdapterInfo = record
    NextInChain: PWGPUChainedStruct;
    Vendor, Architecture, Device, Description: TWGPUStringView;
    BackendType: TWGPUBackendType;
    AdapterType: TWGPUAdapterType;
    VendorId, DeviceId, SubgroupMinSize, SubgroupMaxSize: UInt32;
  end;

  PWGPULimits = ^TWGPULimits;
  TWGPULimits = record
    NextInChain: PWGPUChainedStruct;
    MaxTextureDimension1D, MaxTextureDimension2D, MaxTextureDimension3D: UInt32;
    MaxTextureArrayLayers, MaxBindGroups, MaxBindGroupsPlusVertexBuffers: UInt32;
    MaxBindingsPerBindGroup, MaxDynamicUniformBuffersPerPipelineLayout: UInt32;
    MaxDynamicStorageBuffersPerPipelineLayout, MaxSampledTexturesPerShaderStage: UInt32;
    MaxSamplersPerShaderStage, MaxStorageBuffersPerShaderStage: UInt32;
    MaxStorageTexturesPerShaderStage, MaxUniformBuffersPerShaderStage: UInt32;
    MaxUniformBufferBindingSize, MaxStorageBufferBindingSize: UInt64;
    MinUniformBufferOffsetAlignment, MinStorageBufferOffsetAlignment, MaxVertexBuffers: UInt32;
    MaxBufferSize: UInt64;
    MaxVertexAttributes, MaxVertexBufferArrayStride, MaxInterStageShaderVariables: UInt32;
    MaxColorAttachments, MaxColorAttachmentBytesPerSample, MaxComputeWorkgroupStorageSize: UInt32;
    MaxComputeInvocationsPerWorkgroup, MaxComputeWorkgroupSizeX, MaxComputeWorkgroupSizeY: UInt32;
    MaxComputeWorkgroupSizeZ, MaxComputeWorkgroupsPerDimension, MaxImmediateSize: UInt32;
  end;

  TGpWgpuApi = record
    GetVersion: function: UInt32; cdecl;
    CreateInstance: function(ADescriptor: PWGPUInstanceDescriptor): TWGPUInstance; cdecl;
    InstanceRelease: procedure(AInstance: TWGPUInstance); cdecl;
    InstanceRequestAdapter: function(AInstance: TWGPUInstance;
      AOptions: PWGPURequestAdapterOptions; ACallback: TWGPURequestAdapterCallbackInfo): TWGPUFuture; cdecl;
    AdapterRelease: procedure(AAdapter: TWGPUAdapter); cdecl;
    AdapterGetInfo: function(AAdapter: TWGPUAdapter; AInfo: PWGPUAdapterInfo): TWGPUStatus; cdecl;
    AdapterInfoFreeMembers: procedure(AInfo: TWGPUAdapterInfo); cdecl;
    AdapterGetLimits: function(AAdapter: TWGPUAdapter; ALimits: PWGPULimits): TWGPUStatus; cdecl;
  end;

implementation

end.
