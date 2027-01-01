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
    geometry: vec4u,
    edges: vec4u,
}

@group(0) @binding(0) var output: texture_storage_2d<rgba8unorm, write>;
@group(0) @binding(1) var<uniform> frame: Frame;
@group(0) @binding(2) var<storage, read> draws: array<Draw>;
@group(0) @binding(3) var<storage, read> ranges: array<vec2u>;
@group(0) @binding(4) var<storage, read> indices: array<vec2u>;
@group(0) @binding(5) var<storage, read> atlas: array<u32>;

fn image_texel(address: u32) -> vec4f {
    let rgba = unpack4x8unorm(atlas[address]);
    return vec4f(rgba.rgb * rgba.a, rgba.a);
}

fn sample_image(draw: Draw, low_edge: vec2f, high_edge: vec2f) -> vec4f {
    let size = draw.header.zw;
    let center = clamp(vec2f(0.5), low_edge, high_edge);
    let t = (center - low_edge) / (high_edge - low_edge);
    let uv = draw.color.xy + (draw.color.zw - draw.color.xy) * t;
    let s = clamp(uv * vec2f(size) - vec2f(0.5), vec2f(0), vec2f(size - vec2u(1)));
    let low = vec2u(s);
    let high = min(low + vec2u(1), size - vec2u(1));
    let f = s - vec2f(low);
    let row0 = draw.header.y + low.y * size.x;
    let row1 = draw.header.y + high.y * size.x;
    let top = mix(image_texel(row0 + low.x), image_texel(row0 + high.x), f.x);
    let bottom = mix(image_texel(row1 + low.x), image_texel(row1 + high.x), f.x);
    return mix(top, bottom, f.y);
}

fn atlas_float(index: u32) -> f32 {
    return bitcast<f32>(atlas[index]);
}

fn geometry_contains(offset: u32, p: vec2f) -> bool {
    let m = atlas[offset + 1u];
    let local = vec2f(
        atlas_float(m) * p.x + atlas_float(m + 1u) * p.y + atlas_float(m + 2u),
        atlas_float(m + 3u) * p.x + atlas_float(m + 4u) * p.y + atlas_float(m + 5u));
    let axes = atlas[offset + 2u];
    let low = vec2f(atlas_float(offset + 4u), atlas_float(offset + 5u));
    let high = vec2f(atlas_float(offset + 6u), atlas_float(offset + 7u));
    if ((axes & 1u) != 0u && (local.x < low.x || local.x >= high.x)) ||
       ((axes & 2u) != 0u && (local.y < low.y || local.y >= high.y)) { return false; }
    if atlas[offset + 3u] == 0u { return true; }

    for (var i = 0u; i < 4u; i++) {
        let radius = vec2f(atlas_float(offset + 8u + i * 2u), atlas_float(offset + 9u + i * 2u));
        let delta = select(local - low, high - local, vec2<bool>(i == 1u || i == 2u, i >= 2u));
        if all(radius > vec2f(0)) && all(delta < radius) {
            let d = vec2f(1) - delta / radius;
            return dot(d, d) <= 1.0;
        }
    }
    return true;
}

fn read_samples(address: u32) -> u32 {
    return (atlas[address / 2u] >> ((address & 1u) * 16u)) & 65535u;
}

fn sample_in_geometry(shape: u32, clip: u32, p: vec2f) -> bool {
    if shape != 0u && !geometry_contains(shape - 1u, p) { return false; }
    var link = clip;
    while link != 0u {
        let offset = link - 1u;
        if !geometry_contains(offset, p) { return false; }
        link = atlas[offset];
    }
    return true;
}

fn complex_coverage(geometry: vec2u, p: vec2f, low_edge: vec2f, high_edge: vec2f,
                    candidates: u32) -> f32 {
    var hits = 0u;
    for (var y = 0u; y < 4u; y++) {
        for (var x = 0u; x < 4u; x++) {
            let bit = 1u << (y * 4u + x);
            if (candidates & bit) == 0u { continue; }
            let subpixel = (vec2f(f32(x), f32(y)) + vec2f(0.5)) / 4.0;
            if all(subpixel >= low_edge) && all(subpixel < high_edge) &&
               sample_in_geometry(geometry.x, geometry.y, p + subpixel) {
                hits++;
            }
        }
    }
    return f32(hits) / 16.0;
}

fn sample_gradient(offset: u32, p: vec2f) -> vec4f {
    let center = p + vec2f(0.5);
    let t = clamp(atlas_float(offset) * center.x + atlas_float(offset + 1u) * center.y +
                  atlas_float(offset + 2u), 0.0, 1.0);
    let a = unpack4x8unorm(atlas[offset + 3u]);
    let b = unpack4x8unorm(atlas[offset + 4u]);
    let rgba = mix(a, b, t);
    return vec4f(rgba.rgb * rgba.a, rgba.a);
}

fn paint(pixel: vec2u, span: vec2u) {
    if any(pixel >= frame.grid.xy) { return; }
    let p = vec2f(pixel);
    var dst = frame.clear;
    for (var i = 0u; i < span.y; i++) {
        let reference = indices[span.x + i];
        let draw = draws[reference.x];
        let lo = vec2f(vec2i(draw.edges.xy) - vec2i(pixel)) + draw.bounds.xy;
        let hi = vec2f(vec2i(draw.edges.zw) - vec2i(pixel)) + draw.bounds.zw;
        let extent = max(vec2f(0), min(vec2f(1), hi) - max(vec2f(0), lo));
        var coverage = extent.x * extent.y;
        if coverage <= 0.0 { continue; }
        var candidates = 65535u;
        let glyph = draw.header.x == 2u;
        if glyph {
            let offset = pixel - draw.edges.xy;
            candidates = read_samples(draw.header.y + offset.y * draw.header.z + offset.x);
        }
        var geometry = draw.geometry.xy;
        if reference.y != 0u {
            let local = pixel % vec2u(16);
            candidates &= read_samples(reference.y - 1u + local.y * 16u + local.x);
            geometry = vec2u(0);
        }
        if reference.y != 0u || any(geometry != vec2u(0)) || (glyph && coverage < 1.0) {
            coverage = complex_coverage(geometry, p, lo, hi, candidates);
            if coverage == 0.0 { continue; }
        } else if glyph {
            coverage = round(f32(countOneBits(candidates)) * (255.0 / 16.0)) / 255.0;
        }
        var color = draw.color;
        if draw.header.x == 3u {
            color = sample_image(draw, lo, hi);
        } else if draw.geometry.z != 0u {
            color = sample_gradient(draw.geometry.z - 1u, vec2f(pixel - draw.edges.xy));
        }
        let src = color * coverage;
        dst = src + dst * (1.0 - src.a);
    }
    textureStore(output, pixel, dst);
}

@compute @workgroup_size(8, 8)
fn main(@builtin(workgroup_id) tile: vec3u, @builtin(local_invocation_id) lane: vec3u) {
    let span = ranges[tile.y * frame.grid.z + tile.x];
    let p = tile.xy * 16u + lane.xy;
    for (var quadrant = 0u; quadrant < 4u; quadrant++) {
        paint(p + vec2u(quadrant & 1u, quadrant >> 1u) * 8u, span);
    }
}
