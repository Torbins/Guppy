/* This Source Code Form is subject to the terms of the Mozilla Public
 * License, v. 2.0. If a copy of the MPL was not distributed with this
 * file, You can obtain one at https://mozilla.org/MPL/2.0/. */

#include <stddef.h>
#include <webgpu/wgpu.h>

#define WIDTH(T) sizeof(T)
#define FIELD(T, F) offsetof(T, F)

__declspec(dllexport) size_t __cdecl gpWgpuAbiValue(size_t index)
{
    const size_t layout[] = {
    WIDTH(WGPUInstance), WIDTH(WGPUAdapter), WIDTH(WGPUSurface), WIDTH(WGPUBool),
    WIDTH(WGPUSType), WIDTH(WGPUBackendType), WIDTH(WGPUFeatureLevel),
    WIDTH(WGPUPowerPreference), WIDTH(WGPUAdapterType), WIDTH(WGPUCallbackMode),
    WIDTH(WGPURequestAdapterStatus), WIDTH(WGPUStatus),
    WGPUBackendType_D3D12, WGPUBackendType_Metal, WGPUBackendType_Vulkan,
    WGPUPowerPreference_LowPower, WGPUAdapterType_DiscreteGPU, WGPUAdapterType_IntegratedGPU,
    WGPUCallbackMode_AllowSpontaneous, WGPURequestAdapterStatus_Success,
    WGPURequestAdapterStatus_Unavailable, WGPUStatus_Success,

    WIDTH(WGPUStringView), FIELD(WGPUStringView, data), FIELD(WGPUStringView, length),
    WIDTH(WGPUChainedStruct), FIELD(WGPUChainedStruct, next), FIELD(WGPUChainedStruct, sType),
    WIDTH(WGPUInstanceDescriptor), FIELD(WGPUInstanceDescriptor, nextInChain),
    FIELD(WGPUInstanceDescriptor, requiredFeatureCount),
    FIELD(WGPUInstanceDescriptor, requiredFeatures), FIELD(WGPUInstanceDescriptor, requiredLimits),
    WIDTH(WGPURequestAdapterOptions), FIELD(WGPURequestAdapterOptions, nextInChain),
    FIELD(WGPURequestAdapterOptions, featureLevel), FIELD(WGPURequestAdapterOptions, powerPreference),
    FIELD(WGPURequestAdapterOptions, forceFallbackAdapter), FIELD(WGPURequestAdapterOptions, backendType),
    FIELD(WGPURequestAdapterOptions, compatibleSurface),
    WIDTH(WGPURequestAdapterCallbackInfo), FIELD(WGPURequestAdapterCallbackInfo, nextInChain),
    FIELD(WGPURequestAdapterCallbackInfo, mode), FIELD(WGPURequestAdapterCallbackInfo, callback),
    FIELD(WGPURequestAdapterCallbackInfo, userdata1), FIELD(WGPURequestAdapterCallbackInfo, userdata2),
    WIDTH(WGPUFuture), FIELD(WGPUFuture, id),
    WIDTH(WGPUAdapterInfo), FIELD(WGPUAdapterInfo, nextInChain), FIELD(WGPUAdapterInfo, vendor),
    FIELD(WGPUAdapterInfo, architecture), FIELD(WGPUAdapterInfo, device),
    FIELD(WGPUAdapterInfo, description), FIELD(WGPUAdapterInfo, backendType),
    FIELD(WGPUAdapterInfo, adapterType), FIELD(WGPUAdapterInfo, vendorID), FIELD(WGPUAdapterInfo, deviceID),
    FIELD(WGPUAdapterInfo, subgroupMinSize), FIELD(WGPUAdapterInfo, subgroupMaxSize),
    WIDTH(WGPULimits), FIELD(WGPULimits, nextInChain),
    FIELD(WGPULimits, maxTextureDimension1D), FIELD(WGPULimits, maxTextureDimension2D),
    FIELD(WGPULimits, maxTextureDimension3D), FIELD(WGPULimits, maxTextureArrayLayers),
    FIELD(WGPULimits, maxBindGroups), FIELD(WGPULimits, maxBindGroupsPlusVertexBuffers),
    FIELD(WGPULimits, maxBindingsPerBindGroup), FIELD(WGPULimits, maxDynamicUniformBuffersPerPipelineLayout),
    FIELD(WGPULimits, maxDynamicStorageBuffersPerPipelineLayout), FIELD(WGPULimits, maxSampledTexturesPerShaderStage),
    FIELD(WGPULimits, maxSamplersPerShaderStage), FIELD(WGPULimits, maxStorageBuffersPerShaderStage),
    FIELD(WGPULimits, maxStorageTexturesPerShaderStage), FIELD(WGPULimits, maxUniformBuffersPerShaderStage),
    FIELD(WGPULimits, maxUniformBufferBindingSize), FIELD(WGPULimits, maxStorageBufferBindingSize),
    FIELD(WGPULimits, minUniformBufferOffsetAlignment), FIELD(WGPULimits, minStorageBufferOffsetAlignment),
    FIELD(WGPULimits, maxVertexBuffers), FIELD(WGPULimits, maxBufferSize),
    FIELD(WGPULimits, maxVertexAttributes), FIELD(WGPULimits, maxVertexBufferArrayStride),
    FIELD(WGPULimits, maxInterStageShaderVariables), FIELD(WGPULimits, maxColorAttachments),
    FIELD(WGPULimits, maxColorAttachmentBytesPerSample), FIELD(WGPULimits, maxComputeWorkgroupStorageSize),
    FIELD(WGPULimits, maxComputeInvocationsPerWorkgroup), FIELD(WGPULimits, maxComputeWorkgroupSizeX),
    FIELD(WGPULimits, maxComputeWorkgroupSizeY), FIELD(WGPULimits, maxComputeWorkgroupSizeZ),
    FIELD(WGPULimits, maxComputeWorkgroupsPerDimension), FIELD(WGPULimits, maxImmediateSize),

    WGPURequestDeviceStatus_Success, WGPUPopErrorScopeStatus_Success,
    WGPUErrorFilter_Validation, WGPUErrorFilter_OutOfMemory,
    WGPUErrorType_NoError, WGPUErrorType_Validation, WGPUMapAsyncStatus_Success, WGPUMapAsyncStatus_Aborted,
    WGPUMapMode_Read, WGPUSType_ShaderSourceWGSL, WGPUTextureAspect_All, WGPUTextureDimension_2D,
    WGPUTextureFormat_RGBA8Unorm, WGPUTextureUsage_CopySrc, WGPUTextureUsage_StorageBinding,
    WGPUBufferUsage_MapRead, WGPUBufferUsage_CopyDst,
    WGPUBufferUsage_Uniform, WGPUBufferUsage_Storage,
    WIDTH(WGPUMapMode), WIDTH(WGPUTextureUsage), WIDTH(WGPUBufferUsage),
    WIDTH(WGPURequestDeviceCallbackInfo), FIELD(WGPURequestDeviceCallbackInfo, callback),
    FIELD(WGPURequestDeviceCallbackInfo, userdata1), FIELD(WGPURequestDeviceCallbackInfo, userdata2),
    WIDTH(WGPUPopErrorScopeCallbackInfo), FIELD(WGPUPopErrorScopeCallbackInfo, callback),
    FIELD(WGPUPopErrorScopeCallbackInfo, userdata1), FIELD(WGPUPopErrorScopeCallbackInfo, userdata2),
    WIDTH(WGPUBufferMapCallbackInfo), FIELD(WGPUBufferMapCallbackInfo, callback),
    FIELD(WGPUBufferMapCallbackInfo, userdata1), FIELD(WGPUBufferMapCallbackInfo, userdata2),
    WIDTH(WGPUDeviceLostCallbackInfo), FIELD(WGPUDeviceLostCallbackInfo, callback),
    FIELD(WGPUDeviceLostCallbackInfo, userdata1),
    WIDTH(WGPUUncapturedErrorCallbackInfo), FIELD(WGPUUncapturedErrorCallbackInfo, callback),
    FIELD(WGPUUncapturedErrorCallbackInfo, userdata1),
    WIDTH(WGPUDeviceDescriptor), FIELD(WGPUDeviceDescriptor, requiredFeatureCount),
    FIELD(WGPUDeviceDescriptor, requiredLimits), FIELD(WGPUDeviceDescriptor, defaultQueue),
    FIELD(WGPUDeviceDescriptor, deviceLostCallbackInfo), FIELD(WGPUDeviceDescriptor, uncapturedErrorCallbackInfo),
    WIDTH(WGPUShaderSourceWGSL), FIELD(WGPUShaderSourceWGSL, code), WIDTH(WGPUShaderModuleDescriptor),
    WIDTH(WGPUComputePipelineDescriptor), FIELD(WGPUComputePipelineDescriptor, layout),
    FIELD(WGPUComputePipelineDescriptor, compute), WIDTH(WGPUComputeState),
    FIELD(WGPUComputeState, module), FIELD(WGPUComputeState, entryPoint),
    WIDTH(WGPUExtent3D), WIDTH(WGPUTextureDescriptor), FIELD(WGPUTextureDescriptor, usage),
    FIELD(WGPUTextureDescriptor, dimension), FIELD(WGPUTextureDescriptor, size),
    FIELD(WGPUTextureDescriptor, format), FIELD(WGPUTextureDescriptor, viewFormats),
    WIDTH(WGPUBufferDescriptor), FIELD(WGPUBufferDescriptor, usage), FIELD(WGPUBufferDescriptor, size),
    FIELD(WGPUBufferDescriptor, mappedAtCreation),
    WIDTH(WGPUBindGroupEntry), FIELD(WGPUBindGroupEntry, binding), FIELD(WGPUBindGroupEntry, textureView),
    WIDTH(WGPUBindGroupDescriptor), FIELD(WGPUBindGroupDescriptor, layout),
    FIELD(WGPUBindGroupDescriptor, entryCount), FIELD(WGPUBindGroupDescriptor, entries),
    WIDTH(WGPUTexelCopyTextureInfo), FIELD(WGPUTexelCopyTextureInfo, mipLevel),
    FIELD(WGPUTexelCopyTextureInfo, origin), FIELD(WGPUTexelCopyTextureInfo, aspect),
    WIDTH(WGPUTexelCopyBufferInfo), FIELD(WGPUTexelCopyBufferInfo, buffer),
    WIDTH(WGPUTexelCopyBufferLayout), FIELD(WGPUTexelCopyBufferLayout, bytesPerRow),
    FIELD(WGPUTexelCopyBufferLayout, rowsPerImage)
    };
    const size_t count = sizeof(layout) / sizeof(layout[0]);
    return index < count ? layout[index] : count;
}

__declspec(dllexport) size_t __cdecl gpWgpuAbiCount(void)
{
    return gpWgpuAbiValue(SIZE_MAX);
}

/* Exercise aggregate arguments and return, both userdata slots and a length-based string. */
__declspec(dllexport) WGPUFuture __cdecl gpWgpuAbiCallback(WGPURequestAdapterCallbackInfo info)
{
    const char bytes[] = { 'A', '\0', 'Z' };
    WGPUStringView message = { bytes, sizeof(bytes) };
    WGPUFuture future = { UINT64_C(0x1020304050607080) };
    if (info.nextInChain || info.mode != WGPUCallbackMode_AllowSpontaneous || !info.callback)
        future.id = 0;
    else
        info.callback(WGPURequestAdapterStatus_Unavailable, (WGPUAdapter)(uintptr_t)0x1234,
                      message, info.userdata1, info.userdata2);
    return future;
}
