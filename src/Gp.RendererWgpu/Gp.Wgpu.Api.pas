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
  TWGPUDevice = type Pointer;
  TWGPUQueue = type Pointer;
  TWGPUShaderModule = type Pointer;
  TWGPUComputePipeline = type Pointer;
  TWGPUBindGroupLayout = type Pointer;
  TWGPUBindGroup = type Pointer;
  TWGPUTexture = type Pointer;
  TWGPUTextureView = type Pointer;
  TWGPUBuffer = type Pointer;
  TWGPUCommandEncoder = type Pointer;
  TWGPUComputePassEncoder = type Pointer;
  TWGPUCommandBuffer = type Pointer;

const
  GpWgpuNativeVersion = $1D000101;
  WGPUBackendType_D3D12 = TWGPUBackendType(4);
  WGPUBackendType_Metal = TWGPUBackendType(5);
  WGPUBackendType_Vulkan = TWGPUBackendType(6);
  WGPUPowerPreference_LowPower = TWGPUPowerPreference(1);
  WGPUAdapterType_DiscreteGPU = TWGPUAdapterType(1);
  WGPUAdapterType_IntegratedGPU = TWGPUAdapterType(2);
  WGPUCallbackMode_AllowSpontaneous = TWGPUCallbackMode(3);
  WGPURequestAdapterStatus_Success = TWGPURequestAdapterStatus(1);
  WGPURequestAdapterStatus_Unavailable = TWGPURequestAdapterStatus(3);
  WGPUStatus_Success = TWGPUStatus(1);
  WGPURequestDeviceStatus_Success = UInt32(1);
  WGPUPopErrorScopeStatus_Success = UInt32(1);
  WGPUErrorFilter_Validation = UInt32(1);
  WGPUErrorFilter_OutOfMemory = UInt32(2);
  WGPUErrorType_NoError = UInt32(1);
  WGPUErrorType_Validation = UInt32(2);
  WGPUMapAsyncStatus_Success = UInt32(1);
  WGPUMapAsyncStatus_Aborted = UInt32(4);
  WGPUMapMode_Read = UInt64(1);
  WGPUSType_ShaderSourceWGSL = TWGPUSType(2);
  WGPUTextureAspect_All = UInt32(1);
  WGPUTextureDimension_2D = UInt32(2);
  WGPUTextureFormat_RGBA8Unorm = UInt32($16);
  WGPUTextureUsage_CopySrc = UInt64(1);
  WGPUTextureUsage_StorageBinding = UInt64(8);
  WGPUBufferUsage_MapRead = UInt64(1);
  WGPUBufferUsage_CopyDst = UInt64(8);
  WGPUBufferUsage_Uniform = UInt64(64);
  WGPUBufferUsage_Storage = UInt64(128);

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

  TWGPURequestDeviceCallback = procedure(AStatus: UInt32; ADevice: TWGPUDevice;
    AMessage: TWGPUStringView; AUserdata1, AUserdata2: Pointer); cdecl;
  TWGPUDeviceEventCallback = procedure(ADevice: Pointer; ACode: UInt32;
    AMessage: TWGPUStringView; AUserdata1, AUserdata2: Pointer); cdecl;
  TWGPUPopErrorScopeCallback = procedure(AStatus, AErrorType: UInt32;
    AMessage: TWGPUStringView; AUserdata1, AUserdata2: Pointer); cdecl;
  TWGPUBufferMapCallback = procedure(AStatus: UInt32; AMessage: TWGPUStringView;
    AUserdata1, AUserdata2: Pointer); cdecl;

  TWGPURequestDeviceCallbackInfo = record
    NextInChain: PWGPUChainedStruct;
    Mode: TWGPUCallbackMode;
    Callback: TWGPURequestDeviceCallback;
    Userdata1, Userdata2: Pointer;
  end;

  TWGPUDeviceLostCallbackInfo = record
    NextInChain: PWGPUChainedStruct;
    Mode: TWGPUCallbackMode;
    Callback: TWGPUDeviceEventCallback;
    Userdata1, Userdata2: Pointer;
  end;

  TWGPUUncapturedErrorCallbackInfo = record
    NextInChain: PWGPUChainedStruct;
    Callback: TWGPUDeviceEventCallback;
    Userdata1, Userdata2: Pointer;
  end;

  TWGPUPopErrorScopeCallbackInfo = record
    NextInChain: PWGPUChainedStruct;
    Mode: TWGPUCallbackMode;
    Callback: TWGPUPopErrorScopeCallback;
    Userdata1, Userdata2: Pointer;
  end;

  TWGPUBufferMapCallbackInfo = record
    NextInChain: PWGPUChainedStruct;
    Mode: TWGPUCallbackMode;
    Callback: TWGPUBufferMapCallback;
    Userdata1, Userdata2: Pointer;
  end;

  TWGPUQueueDescriptor = record
    NextInChain: PWGPUChainedStruct;
    LabelView: TWGPUStringView;
  end;

  PWGPUDeviceDescriptor = ^TWGPUDeviceDescriptor;
  TWGPUDeviceDescriptor = record
    NextInChain: PWGPUChainedStruct;
    LabelView: TWGPUStringView;
    RequiredFeatureCount: NativeUInt;
    RequiredFeatures: PUInt32;
    RequiredLimits: PWGPULimits;
    DefaultQueue: TWGPUQueueDescriptor;
    DeviceLostCallbackInfo: TWGPUDeviceLostCallbackInfo;
    UncapturedErrorCallbackInfo: TWGPUUncapturedErrorCallbackInfo;
  end;

  TWGPUShaderSourceWGSL = record
    Chain: TWGPUChainedStruct;
    Code: TWGPUStringView;
  end;

  PWGPUShaderModuleDescriptor = ^TWGPUShaderModuleDescriptor;
  TWGPUShaderModuleDescriptor = record
    NextInChain: PWGPUChainedStruct;
    LabelView: TWGPUStringView;
  end;

  TWGPUComputeState = record
    NextInChain: PWGPUChainedStruct;
    ShaderModule: TWGPUShaderModule;
    EntryPoint: TWGPUStringView;
    ConstantCount: NativeUInt;
    Constants: Pointer;
  end;

  PWGPUComputePipelineDescriptor = ^TWGPUComputePipelineDescriptor;
  TWGPUComputePipelineDescriptor = record
    NextInChain: PWGPUChainedStruct;
    LabelView: TWGPUStringView;
    Layout: Pointer;
    Compute: TWGPUComputeState;
  end;

  PWGPUExtent3D = ^TWGPUExtent3D;
  TWGPUExtent3D = record
    Width, Height, DepthOrArrayLayers: UInt32;
  end;

  PWGPUTextureDescriptor = ^TWGPUTextureDescriptor;
  TWGPUTextureDescriptor = record
    NextInChain: PWGPUChainedStruct;
    LabelView: TWGPUStringView;
    Usage: UInt64;
    Dimension: UInt32;
    Size: TWGPUExtent3D;
    Format, MipLevelCount, SampleCount: UInt32;
    ViewFormatCount: NativeUInt;
    ViewFormats: PUInt32;
  end;

  PWGPUBufferDescriptor = ^TWGPUBufferDescriptor;
  TWGPUBufferDescriptor = record
    NextInChain: PWGPUChainedStruct;
    LabelView: TWGPUStringView;
    Usage, Size: UInt64;
    MappedAtCreation: TWGPUBool;
  end;

  PWGPUBindGroupEntry = ^TWGPUBindGroupEntry;
  TWGPUBindGroupEntry = record
    NextInChain: PWGPUChainedStruct;
    Binding: UInt32;
    Buffer: TWGPUBuffer;
    Offset, Size: UInt64;
    Sampler: Pointer;
    TextureView: TWGPUTextureView;
  end;

  PWGPUBindGroupDescriptor = ^TWGPUBindGroupDescriptor;
  TWGPUBindGroupDescriptor = record
    NextInChain: PWGPUChainedStruct;
    LabelView: TWGPUStringView;
    Layout: TWGPUBindGroupLayout;
    EntryCount: NativeUInt;
    Entries: PWGPUBindGroupEntry;
  end;

  TWGPUOrigin3D = record
    X, Y, Z: UInt32;
  end;

  PWGPUTexelCopyTextureInfo = ^TWGPUTexelCopyTextureInfo;
  TWGPUTexelCopyTextureInfo = record
    Texture: TWGPUTexture;
    MipLevel: UInt32;
    Origin: TWGPUOrigin3D;
    Aspect: UInt32;
  end;

  TWGPUTexelCopyBufferLayout = record
    Offset: UInt64;
    BytesPerRow, RowsPerImage: UInt32;
  end;

  PWGPUTexelCopyBufferInfo = ^TWGPUTexelCopyBufferInfo;
  TWGPUTexelCopyBufferInfo = record
    Layout: TWGPUTexelCopyBufferLayout;
    Buffer: TWGPUBuffer;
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
    AdapterRequestDevice: function(AAdapter: TWGPUAdapter; ADescriptor: PWGPUDeviceDescriptor;
      ACallback: TWGPURequestDeviceCallbackInfo): TWGPUFuture; cdecl;
    DeviceGetLimits: function(ADevice: TWGPUDevice; ALimits: PWGPULimits): TWGPUStatus; cdecl;
    DeviceGetQueue: function(ADevice: TWGPUDevice): TWGPUQueue; cdecl;
    DevicePushErrorScope: procedure(ADevice: TWGPUDevice; AFilter: UInt32); cdecl;
    DevicePopErrorScope: function(ADevice: TWGPUDevice;
      ACallback: TWGPUPopErrorScopeCallbackInfo): TWGPUFuture; cdecl;
    DevicePoll: function(ADevice: TWGPUDevice; AWait: TWGPUBool; ASubmissionIndex: PUInt64): TWGPUBool; cdecl;
    DeviceDestroy: procedure(ADevice: TWGPUDevice); cdecl;
    DeviceRelease: procedure(ADevice: TWGPUDevice); cdecl;
    QueueSubmit: procedure(AQueue: TWGPUQueue; ACount: NativeUInt; ACommands: Pointer); cdecl;
    QueueWriteBuffer: procedure(AQueue: TWGPUQueue; ABuffer: TWGPUBuffer;
      AOffset: UInt64; AData: Pointer; ASize: NativeUInt); cdecl;
    QueueRelease: procedure(AQueue: TWGPUQueue); cdecl;
    DeviceCreateShaderModule: function(ADevice: TWGPUDevice;
      ADescriptor: PWGPUShaderModuleDescriptor): TWGPUShaderModule; cdecl;
    ShaderModuleRelease: procedure(AModule: TWGPUShaderModule); cdecl;
    DeviceCreateComputePipeline: function(ADevice: TWGPUDevice;
      ADescriptor: PWGPUComputePipelineDescriptor): TWGPUComputePipeline; cdecl;
    ComputePipelineGetBindGroupLayout: function(APipeline: TWGPUComputePipeline;
      AGroupIndex: UInt32): TWGPUBindGroupLayout; cdecl;
    ComputePipelineRelease: procedure(APipeline: TWGPUComputePipeline); cdecl;
    BindGroupLayoutRelease: procedure(ALayout: TWGPUBindGroupLayout); cdecl;
    DeviceCreateBindGroup: function(ADevice: TWGPUDevice;
      ADescriptor: PWGPUBindGroupDescriptor): TWGPUBindGroup; cdecl;
    BindGroupRelease: procedure(AGroup: TWGPUBindGroup); cdecl;
    DeviceCreateTexture: function(ADevice: TWGPUDevice; ADescriptor: PWGPUTextureDescriptor): TWGPUTexture; cdecl;
    TextureCreateView: function(ATexture: TWGPUTexture; ADescriptor: Pointer): TWGPUTextureView; cdecl;
    TextureViewRelease: procedure(AView: TWGPUTextureView); cdecl;
    TextureRelease: procedure(ATexture: TWGPUTexture); cdecl;
    DeviceCreateBuffer: function(ADevice: TWGPUDevice; ADescriptor: PWGPUBufferDescriptor): TWGPUBuffer; cdecl;
    BufferMapAsync: function(ABuffer: TWGPUBuffer; AMode: UInt64; AOffset, ASize: NativeUInt;
      ACallback: TWGPUBufferMapCallbackInfo): TWGPUFuture; cdecl;
    BufferGetConstMappedRange: function(ABuffer: TWGPUBuffer; AOffset, ASize: NativeUInt): Pointer; cdecl;
    BufferUnmap: procedure(ABuffer: TWGPUBuffer); cdecl;
    BufferDestroy: procedure(ABuffer: TWGPUBuffer); cdecl;
    BufferRelease: procedure(ABuffer: TWGPUBuffer); cdecl;
    DeviceCreateCommandEncoder: function(ADevice: TWGPUDevice; ADescriptor: Pointer): TWGPUCommandEncoder; cdecl;
    CommandEncoderBeginComputePass: function(AEncoder: TWGPUCommandEncoder;
      ADescriptor: Pointer): TWGPUComputePassEncoder; cdecl;
    ComputePassEncoderSetPipeline: procedure(APass: TWGPUComputePassEncoder; APipeline: TWGPUComputePipeline); cdecl;
    ComputePassEncoderSetBindGroup: procedure(APass: TWGPUComputePassEncoder; AIndex: UInt32;
      AGroup: TWGPUBindGroup; ACount: NativeUInt; AOffsets: PUInt32); cdecl;
    ComputePassEncoderDispatchWorkgroups: procedure(APass: TWGPUComputePassEncoder;
      AX, AY, AZ: UInt32); cdecl;
    ComputePassEncoderEnd: procedure(APass: TWGPUComputePassEncoder); cdecl;
    ComputePassEncoderRelease: procedure(APass: TWGPUComputePassEncoder); cdecl;
    CommandEncoderCopyTextureToBuffer: procedure(AEncoder: TWGPUCommandEncoder;
      ASource: PWGPUTexelCopyTextureInfo; ADest: PWGPUTexelCopyBufferInfo; ASize: PWGPUExtent3D); cdecl;
    CommandEncoderFinish: function(AEncoder: TWGPUCommandEncoder; ADescriptor: Pointer): TWGPUCommandBuffer; cdecl;
    CommandEncoderRelease: procedure(AEncoder: TWGPUCommandEncoder); cdecl;
    CommandBufferRelease: procedure(ACommands: TWGPUCommandBuffer); cdecl;
  end;

implementation

end.
