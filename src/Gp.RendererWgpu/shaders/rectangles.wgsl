// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

struct Frame {
    grid: vec4u,
    clear: vec4f,
}

struct Draw {
    header: vec4u,
    bounds: vec4f,
    color: vec4f,
}

@group(0) @binding(0) var output: texture_storage_2d<rgba8unorm, write>;
@group(0) @binding(1) var<uniform> frame: Frame;
@group(0) @binding(2) var<storage, read> draws: array<Draw>;
@group(0) @binding(3) var<storage, read> ranges: array<vec2u>;
@group(0) @binding(4) var<storage, read> indices: array<u32>;
@group(0) @binding(5) var<storage, read> atlas: array<u32>;

fn paint(pixel: vec2u, span: vec2u) {
    if any(pixel >= frame.grid.xy) { return; }
    let p = vec2f(pixel);
    var dst = frame.clear;
    for (var i = 0u; i < span.y; i++) {
        let draw = draws[indices[span.x + i]];
        let extent = max(vec2f(0), min(p + vec2f(1), draw.bounds.zw) - max(p, draw.bounds.xy));
        var coverage = extent.x * extent.y;
        if draw.header.x == 2u && coverage > 0.0 {
            let offset = vec2u(p - draw.bounds.xy);
            let address = draw.header.y + offset.y * draw.header.z + offset.x;
            let packed = atlas[address / 4u];
            coverage = f32((packed >> ((address % 4u) * 8u)) & 255u) / 255.0;
        }
        let src = draw.color * coverage;
        dst = src + dst * (1.0 - src.a);
    }
    textureStore(output, pixel, dst);
}

@compute @workgroup_size(8, 8)
fn main(@builtin(workgroup_id) tile: vec3u, @builtin(local_invocation_id) lane: vec3u) {
    let span = ranges[tile.y * frame.grid.z + tile.x];
    let p = tile.xy * 16u + lane.xy;
    paint(p, span);
    paint(p + vec2u(8, 0), span);
    paint(p + vec2u(0, 8), span);
    paint(p + vec2u(8, 8), span);
}
