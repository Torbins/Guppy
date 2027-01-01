# Guppy rendering architecture

**Proposal · Win64 first.** Use HarfBuzz on the CPU to position glyphs and wgpu-native to run Guppy's WGSL tile renderer. Keep scene construction, scheduling, resource policy and platform integration in Delphi. Both native libraries are optional for the existing software build. See the [implementation plan](RENDERING-PLAN.md) for rollout gates.

## Where rendering starts

Today [`TGpBrowser.BuildDisplayList`](../src/Gp.Web/Gp.Browser.pas) produces an ordered [`TGpDisplayList`](../src/Gp.Render/Gp.Render.pas). VCL and FMX request bitmaps; the browser also renders through [`TGpRendererSoft`](../src/Gp.RendererSoft/Gp.RendererSoft.pas). Its `TGpCanvas` owns CPU pixels. Putting GPU calls in `BlendPixel` would lose the opportunity to batch a frame.

```text
Font bytes + text -> HarfBuzz -> positioned runs -> layout and paint
                                                        |
Browser display list -----------------------------------+
                                                        v
Future Canvas 2D recorder -> persistent surface    Delphi scene compiler
                               |                        |
                               +-> versioned image -----+-> passes in dependency order
                                                               |
                                          ordered tile lists + resource uploads
                                                               |
                                              WGSL compute -> RGBA texture
                                                               |
                                            present pass / explicit readback
```

The two producers share draw encoding and the tile executor. Page paint describes a complete frame. Canvas commands update a bitmap over time. Keep these lifetimes separate.

## What to borrow

| Reference | Observation | Guppy decision |
| --- | --- | --- |
| WebRender `picture.rs` | Scene building groups primitives into pictures. Some fold into parents; others need intermediate surfaces. Cached slices track primitive dependencies across frames. | Isolate effects when semantics require it. Cache large regions only after full redraw works. |
| WebRender `render_task_graph.rs` | Dependencies determine when render tasks can run and which targets they need. | Schedule masks, layers and filters before their consumers. Start with a small ordered pass list. |
| Vello [compute renderer](https://github.com/linebender/vello/blob/b14c41d4efb5aa1127c8509366185559cbd08720/research/vello_research/src/render.rs) | Flattening, binning, path counting, backdrop and coarse processing prepare data for fine rasterization. | Start with CPU preparation. Move individual stages to compute only where measurements justify the extra buffers and dispatches. |
| Vello [coarse](https://github.com/linebender/vello/blob/b14c41d4efb5aa1127c8509366185559cbd08720/research/vello_shaders/shader/coarse.wgsl) and [fine](https://github.com/linebender/vello/blob/b14c41d4efb5aa1127c8509366185559cbd08720/research/vello_shaders/shader/fine.wgsl) shaders | Coarse emits commands per tile; fine interprets them locally. Dynamic command storage can overflow. | Use bounded ranges of indices into shared draws. Each pixel has one writer and sees the original paint order. |

WebRender references: local `firefox/gfx/wr/webrender/src/` at `46b47ff24af5662c33b8651a14f683c6eb03b1f6`, especially the module notes in `picture.rs`. Vello's [project overview](https://github.com/linebender/vello/blob/b14c41d4efb5aa1127c8509366185559cbd08720/README.md) distinguishes the experimental compute design from its other backends. These are design references only. Write Guppy's shaders independently; no Gecko or Vello build dependency.

## Delphi boundaries and ownership

Proposed modules, with dependencies pointing toward portable data:

* `Gp.Text` owns the positioned run contract. `Gp.Text.HarfBuzz` implements shaping and outline extraction through the C API. Layout and paint consume identical runs regardless of GPU availability.
* `Gp.Render` keeps the public display list. `Gp.Render.Scene` resolves colors, transforms, clip chains, image references and text into immutable batches. `Gp.Render.Tiles` builds tile ranges and a CPU interpreter for tests. Neither imports a GPU header.
* `Gp.RendererWgpu` owns the C bindings, adapter, device, queue, shader pipelines, caches and submission lifetime. A presenter in `Gp.Ui` supplies a native surface or receives a completed bitmap. Keep platform handles out of layout.

The browser owner thread captures `(frame ID, viewport generation, device scale, clear color, ordered items, resource versions)`. Resolve thread-affine sinks there or on their designated owner. Copy mutable arrays or transfer exclusive ownership; assigning Delphi dynamic arrays only shares their storage. Never queue a DOM node, live box, framework bitmap or mutable SVG interface for later traversal.

Preflight the whole list before submission. Return a supported snapshot, a specific fallback reason or a `TGpResult` failure. Keep enough input to repaint using software on the owner thread. Start synchronously in headless tests. For interactive use, one render worker owns wgpu; bound the queue to two submitted frames and one replaceable pending page snapshot. Apply backpressure to incremental canvas updates. Deliver completion via `TGpStatus` and generation-tagged messages; discard stale frames after resize or navigation. No Delphi exception crosses a native callback, worker or UI boundary.

## From a display list to pixels

### 1. Compile passes

Resolve CSS strings and decode image bytes through `TGpImageDecoder` before upload. Use stable resource IDs with content generations. Map viewport-relative CSS coordinates to device pixels once, retaining `Double` through clipping and origin rebasing. Reject non-finite values and unsupported transforms before narrowing to `Single`. Keep local geometry and inverse transforms for coverage. Respect already transformed SVG points and the untransformed `Rect` convention.

Walk in paint order. Resolve push/pop into immutable clip IDs, honoring axis-specific overflow. Intersect untransformed rectangular clips directly. Rounded and affine clips use parent-linked geometry; a transformed single-axis clip is a strip in its local space. Compute conservative bounds including stroke, antialiasing and filter support. A group at 50% opacity with overlapping children draws to transparent pixels first, then composites once at 50%. Applying alpha to each child changes the overlap.

At partially clipped pixels of a software opacity layer, rerender the relevant 16 × 16 region on the device sample grid. Children blend into a transparent surface at each sample before the clip selects the surviving samples and the layer resolves. Legacy GDI text contributes glyph coverage independently of the destination color. Unfiltered SVG effect sources and masks use the same device-aligned sampling at clip edges. Filtered effects evaluate their source and filter graph before testing output clips, so clipping does not remove filter inputs outside the visible region. Clipped samples at the edge of the filter raster clamp their taps to the surface so its boundary is covered once. Software filter, mask and isolation surfaces carry premultiplied float pixels through nested effects until compositing into a byte canvas. Whole opacity surfaces above 4,194,304 pixels use byte storage to bound memory; their clip-edge sample tiles still use float storage.

Each pass names an output, its origin, bounds, clear or previous content, ordered draws and input surfaces. Example: rasterize shadow mask → horizontal blur → vertical blur → page pass sampling the result behind the box. Include neighboring pixels in blur inputs even when only one tile is dirty. Reuse scratch textures after their last consumer. Reject cycles and excessive nesting. Unsupported effects initially route the entire frame to software; later allow a software-produced image only for self-contained groups with equivalent blending.

### 2. Encode a bounded batch

Tile wire format, version 6. Use explicit little-endian 32-bit words and matching WGSL layouts. No Delphi managed records, pointers, implicit enum sizes or native booleans on the wire.

| Buffer | Layout |
| --- | --- |
| Pass uniform | `vec4<u32>` width, height, tiles across, draw count; `vec4<f32>` premultiplied clear color |
| Draw storage | 80-byte stride: `vec4<u32>` opcode and resource parameters; `vec4<f32>` fractions of device edges `(x0,y0,x1,y1)`; `vec4<f32>` premultiplied color or normalized image bounds; `vec4<u32>` shape, clip, gradient and reserved words; `vec4<u32>` integer parts of device edges |
| Tile ranges | Row-major `vec2<u32>` first reference, count; offsets measured in references |
| Draw references | `vec2<u32>` draw index and optional mask offset in 16-bit texels plus one. Draws remain in paint order within each range. |
| Atlas | Packed 16-bit glyph sample pages, tightly packed RGBA8 images, inverse transforms, geometry entries, gradients, then 16 × 16 sample-mask tiles. All starts are aligned to four bytes and uploaded as `array<u32>`. |

Solid draws (opcode 1) include rectangles with optional geometry or a gradient. Glyph quads (opcode 2) advance the mask offset to the first pixel touched by the clipped bounds. Device edges are compared relative to the current integer pixel, so fractional coverage survives near the target dimension limit. Encoding checks per-buffer and total byte limits and rejects the whole batch if encoding still collapses a draw. Empty draw, reference and atlas buffers carry one zeroed element each; logical counts stay zero.

Raster image draws (opcode 3) carry an atlas word offset, width and height. Capture shares the software raster decoder, including PNG fallback, and resolves the same `object-fit` and `object-position` geometry. It intersects the destination with the element's content box and conservative clip bounds, then computes the corresponding source bounds. Scalar replay and WGSL bilinearly sample at the pixel center clamped to that visible destination, clamp both taps per axis to the image entry, and premultiply each tap before interpolation. Coverage is exact pixel-square area for rectangular intersections and joint samples for complex clips. Software uses this clipped geometry for axis-aligned images under active clips; fractional edges in its unclipped path still round to pixels (C1.1). Transformed and rounded raster images request software fallback. Missing bytes or a rejected decode produce no image draw.

Document image URLs have a stable resource ID and a content generation that advances when the stored bytes change. Each capture stores decoded bytes independently and shares an atlas entry for repeated draws of a document generation. A pending frame retains its old pixels after a same-URL replacement. Data URLs and caller-supplied display items without a version are captured by value. Capture caps retained image bytes at 64 MiB; glyph and image bytes share the tile batch's atlas buffer budget.

Nonzero shape, clip and gradient references are atlas word offsets plus one. A transform is two rows of three `f32` coefficients mapping device to local coordinates; matching inverses share an entry. A geometry entry contains a parent clip reference, transform word offset, axis bits, rounded flag, four local edges and eight elliptical radii in clockwise order. Wide targets and ill-conditioned transforms use `Double` coverage masks. The mask builder subtracts the forward-mapped local origin before applying the inverse linear transform. Singular or numerically unresolved transforms still request fallback.

Software, scalar replay and WGSL test the same 4 × 4 device sample grid for joint coverage. Software inverse-maps samples through rounded or affine clips in their local axes, and applies clip tests before accumulating SVG contours, including positioned glyphs. A glyph texel stores one bit per sample (row-major), so the tile path intersects the glyph and clip bits before counting coverage. For simple axis-only rectangle paint, all paths retain exact pixel-square intersection.

When a draw has more than eight complex clips or needs `Double` geometry, the tile builder materializes the joint shape and clip mask only for tiles the draw references. Draws with the same shape and clip IDs share that tile mask. Different leaves also reuse masks at shared clip ancestors on the same tile; only the remaining nodes contribute to their geometry-test budget. Each texel stores the original 16 sample bits, which are intersected with draw edges and any glyph bits before counting coverage. Both the shared prefixes and final masks count against the atlas byte budget, and preprocessing is limited to 134,217,728 geometry sample tests.

A two-stop SVG rectangle gradient stores three `f32` coefficients mapping the device pixel center to the stop interval, followed by two straight RGBA8 stops. Evaluation clamps to that interval, interpolates the straight channels, and premultiplies the sample for compositing. Square borders and supported text decorations compile to ordered rectangles, as do selections, carets and scrollbar tracks/thumbs. See the [rendering plan](RENDERING-PLAN.md#c-browser-paint-coverage) for variants that still fall back.

### 3. Bin in Delphi

Start with **16 × 16 device-pixel tiles**. Intersect half-open bounds with the target; skip empty intersections. Tile interval per axis is `[floor(min/16), ceil(max/16))`, calculated from the encoded integer edges and fractions. Count references per tile, exclusive-scan counts to offsets, then scatter references by iterating draws in original order with a cursor per tile. For a 32 × 16 surface, full-width draw A, left-only B and full-width C produce `[A,B,C]` and `[A,C]`. Sorting by texture would break translucent overlaps.

Cost is proportional to tiles plus draws plus references and any mask preprocessing. At 3840 × 2160 a full-screen draw adds 32,400 references (~253 KiB); 100 such draws add ~24.7 MiB before geometry. Cap total references and work per tile. A reference costs one work unit plus 16 for each sampled shape or clip node; a precomputed mask counts as one node during replay. Split into disjoint tile bands if that fits; otherwise fall back before dispatch. If GPU binning is added, require stable ordering, bounded writes and an overflow flag. Atomic append order alone is insufficient.

### 4. Rasterize and composite

Dispatch one `@workgroup_size(8,8,1)` group per tile. Each lane owns four pixels at offsets `(0,0), (8,0), (0,8), (8,8)` from its local coordinate. For each valid pixel:

```text
dst = pass clear color or previous surface pixel
for i in tile range, in order:
    src = premultiplied paint(draw[i], pixel) * joint shape/clip coverage
    dst = src + dst * (1 - src.a)
store dst once
```

Use exact pixel-square intersection area for axis-aligned fills. Guard partial edge tiles; if staging draws in workgroup memory later, every lane must reach each barrier. Keep accumulation in `f32`. Start with premultiplied sRGB-encoded components in `rgba8unorm` storage, sampled as unorm. Premultiply decoded texels before interpolation. Convert explicitly at presentation/readback for channel order, transfer function and alpha convention; avoid double sRGB conversion. Test against software rounding and declare tolerances. Effects requiring other color spaces need explicit conversions or fallback.

For paths, flatten curves to a device-space error bound, expand strokes with correct joins/caps and preserve winding and fill rule. An interior tile can have **no local edges**. Carry winding at the left boundary per sample row plus local crossings, or use a precomputed mask. Use consistent half-open edge rules. Compare with Vello's [backdrop scan](https://github.com/linebender/vello/blob/b14c41d4efb5aa1127c8509366185559cbd08720/research/vello_shaders/shader/backdrop.wgsl). Begin with CPU masks for difficult paths and glyphs; measure before implementing GPU edge processing.

## Text is shared with layout

[`TGpBrowser`](../src/Gp.Web/Gp.Browser.pas) uses HarfBuzz 12.3.2 when `harfbuzz.dll` is installed beside the application executable. The DLL and its required exports are validated at browser construction. `TextShaping` reports the effective browser policy and `TextShapingFallbackReason` explains a DLL failure. Pass `gpTextGdi` to the browser constructor to select GDI explicitly. The VCL and FMX constructors that accept a loader also accept this option.

The browser resolves installed families through DirectWrite and caches the opened HarfBuzz faces. Inline layout itemizes bidi spans by Unicode 17 primary script and inherited language. It tries the next requested family for a missing grapheme or outline, then uses GDI for the remaining unsupported text. When a line wraps at a legal but unsafe HarfBuzz boundary, layout reshapes both sides with context clipped at the break.

The HarfBuzz path discovers active stylesheet `@font-face` rules during layout and fetches their sources on a worker. Relative URLs use the stylesheet URL or the document base for inline CSS. Faces are document-scoped, including in frames. Cross-origin HTTP(S) loads require CORS approval and omit cookies. The browser also supports data URLs and file URLs for local documents under the loader's file policy. DirectWrite unpacks WOFF and WOFF2 before HarfBuzz opens the font; an unavailable decoder or rejected font lets the loader try the next source.

Completed faces update layout and paint. The document FontFaceSet exposes stylesheet status, `ready`, `check()` and `load()` to Pascal and JavaScript. `font-display` uses a 3-second block for `auto` and `block`, a 100 ms block for `fallback` and `optional`, and immediate fallback for `swap`. `fallback` allows a further 3-second swap window; `optional` keeps fallback after its block expires. Matching `unicode-range` subsets can contribute separate shaped runs within one family. Design notes and follow-ups are in the [rendering plan](RENDERING-PLAN.md#b-text-and-fonts).

SVG text resolves per-character `x`, `y`, `dx`, `dy`, and `rotate` on the normalized text stream. Position changes at grapheme boundaries can split a ligature, while uninterrupted text keeps the shaped cluster. Bidi visual order spans `tspan` boundaries in the same text chunk. DOM caret hits use the placed glyph geometry, including the tangent and rotation on a `textPath`, and return UTF-16 offsets in the original text node. Carets inside a ligature are interpolated at grapheme boundaries. HTML text hits use the same CSS transform as paint and map a displayed collapsed space to its source span.

The browser's shaping policy is independent of the renderer. [`IGpFontSink.ShapeGlyphs` and `TGpGlyphRun`](../src/Gp.Text/Gp.Text.pas) supply the GDI path with `Word` glyph IDs and staged UTF-16 advances. Standalone layout can still supply its own lookup with `TGpTextEngine.Shared.PositionedFonts`. Call `TGpTextEngine.NotifyFontsChanged` on the layout thread when that lookup gains a font so the next viewport layout or geometry read rebuilds the runs.

1. Resolve bidi levels, script, language, font fallback and style in Guppy. Obtain immutable font bytes plus collection face index from a memory font or a Windows font provider. A family name alone cannot identify the face. Keep bytes alive for the HarfBuzz blob lifetime.
2. Set OpenType font functions, variations and scale (initially 64 units per CSS pixel). Feed a UTF-16 slice with context using `hb_buffer_add_utf16`; set direction, script, language and features, then `hb_shape`. Convert to CSS pixels and invert upward Y offsets for the screen coordinate system.
3. Identify the font instance by the retained face, effective size and variations. Preserve 32-bit glyph IDs, absolute UTF-16 clusters, X/Y advances and offsets, unsafe-to-break flags and visual glyph order. The logical cluster map links UTF-16 intervals to visual glyph ranges and pen bounds. Layout slices runs at safe grapheme boundaries and reuses their positions. Reshaping at legal but unsafe breaks is tracked in B3.2.
4. Use the same advances for width, caret hits, selection and pen placement. SVG places outlined clusters with their glyph offsets on the baseline or text path. HTML display items carry the run and baseline origin alongside reusable contour geometry. The software and native renderers consume this same display list.
5. Use `hb_font_draw_glyph_or_fail` with the same face, size and variation settings. The software path rasterizes the contours into coverage with the antialiased path rasterizer, and native renderers use the same geometry. A caller-owned atlas rasterizes positioned outlines at 4 × 4 samples per pixel. It keys by retained face identity, variations, glyph ID, CSS size, uniform device scale and origin phase. Unclipped or integer rectangular clips use eighth-pixel origin phases; fractional or complex clips retain the original phase for joint coverage. Store bearings separately and leave one zero pixel on each side of each slot. Capture seals the pages it filled; later captures reuse matching slots or allocate a new page, evicting the least recently used unpinned page at the limit. Snapshots and submitted jobs retain their page generations. The current headless pipeline uploads referenced pages per job.

   B4 accepts solid monochrome inline text under translations and positive uniform scaling. Color-capable faces, SVG text placement, fractional clip edges through a mask, and glyph quads that overlap within one run request whole-frame software fallback. Separate glyph compositing would change coverage in overlapping pixels. GPU submission and fallback consume the existing display list and do not change layout or shaping.

API references: HarfBuzz [buffers](https://github.com/harfbuzz/harfbuzz/blob/main/src/hb-buffer.h), [shaping](https://github.com/harfbuzz/harfbuzz/blob/main/src/hb-shape.h) and [font functions](https://github.com/harfbuzz/harfbuzz/blob/main/src/hb-font.h).

## Presentation, retention and recovery

Use [wgpu-native](https://github.com/gfx-rs/wgpu-native) through the matching `ffi/webgpu-headers/webgpu.h` and [native extensions](https://github.com/gfx-rs/wgpu-native/blob/trunk/ffi/wgpu.h). Pin a release and its exact header revision together. Probe DX12 first on Win64, then Vulkan where available. Validate compute limits, texture usages and surface capabilities. Load DLLs from trusted application paths. Drive callbacks and polling according to the pinned ABI; retire uploads, atlas slots and textures only after queue completion.

* **Headless / bitmap bridge:** copy the output into a staging buffer with rows padded to 256 bytes, map asynchronously, strip padding and convert to the consumer's pixel format. Keep synchronous export off the interactive frame path.
* **Interactive:** draw a full-screen triangle sampling the offscreen result into a supported surface format. Start with a dedicated VCL child HWND. Reconfigure on resize or outdated surface, skip zero-size windows and retry transient timeouts. FMX keeps the bitmap bridge until native surface ownership and overlay composition are verified.
* **Retention:** first redraw every pixel. Later compare ordered dependencies for larger cache regions (trial: 256 × 256 pixels) covering many compute tiles. Include geometry, paint, clip, transform, scale, resource versions and pass inputs. Damage old and new bounds, including removals and filter outsets. Redraw dirty regions from clear with all intersecting draws. Preserve clean pixels in a persistent texture; acquired surface contents are disposable. Reuse scroll pixels only for proven integral translations of independent layers.
* **Canvas 2D:** record resolved state and ordered commands into a persistent surface. Flush on sampling, readback or presentation. Sample a distinct old texture and write a new one, preserving untouched pixels. Snapshot self-copies before writing. Publish a new image generation on completion. Resize resets state and pixels. Keep origin-clean checks in the browser before readback. Bound replay history with CPU checkpoints or retain a CPU backing store until recovery is proven.
* **Failure:** track device epochs and memory budgets. Evict unpinned caches first. On device loss invalidate GPU handles and pending results, repaint from CPU inputs, restore canvas checkpoints plus subsequent commands and retry device creation with bounded backoff. Report irrecoverable canvas loss explicitly. Never present partial batches or silently skip a draw.
