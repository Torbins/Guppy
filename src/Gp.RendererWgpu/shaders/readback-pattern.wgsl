// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

@group(0) @binding(0) var output_image: texture_storage_2d<rgba8unorm, write>;

@compute @workgroup_size(8, 8)
fn main(@builtin(global_invocation_id) id: vec3<u32>) {
    if any(id.xy >= textureDimensions(output_image)) {
        return;
    }
    let rgb = vec3<u32>((17u * id.x + 3u * id.y) & 255u,
                        (29u * id.y + id.x) & 255u,
                        (id.x ^ id.y) & 255u);
    textureStore(output_image, vec2<i32>(id.xy), vec4<f32>(vec3<f32>(rgb) / 255.0, 1.0));
}
