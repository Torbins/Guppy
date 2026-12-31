/* This Source Code Form is subject to the terms of the Mozilla Public
 * License, v. 2.0. If a copy of the MPL was not distributed with this
 * file, You can obtain one at https://mozilla.org/MPL/2.0/. */

#include <stddef.h>
#include <webgpu/wgpu.h>

#define WIDTH(T) sizeof(T)
#define FIELD(T, F) offsetof(T, F)

static const size_t layout[] = {
    WIDTH(WGPUInstance), WIDTH(WGPUAdapter), WIDTH(WGPUSurface), WIDTH(WGPUBool),
    WIDTH(WGPUSType), WIDTH(WGPUBackendType), WIDTH(WGPUFeatureLevel),
    WIDTH(WGPUPowerPreference), WIDTH(WGPUAdapterType), WIDTH(WGPUCallbackMode),
    WIDTH(WGPURequestAdapterStatus), WIDTH(WGPUStatus),
    WGPUBackendType_D3D12, WGPUBackendType_Metal, WGPUBackendType_Vulkan,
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
    FIELD(WGPULimits, maxComputeWorkgroupsPerDimension), FIELD(WGPULimits, maxImmediateSize)
};

__declspec(dllexport) size_t __cdecl gpWgpuAbiCount(void)
{
    return sizeof(layout) / sizeof(layout[0]);
}

__declspec(dllexport) size_t __cdecl gpWgpuAbiValue(size_t index)
{
    return layout[index];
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
