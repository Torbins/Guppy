# Guppy GPU rendering implementation plan

Status: **A1 through A6 and B1 through B4 implemented**. The [architecture](RENDERING.md) defines the data formats, rendering semantics and ownership rules. The first milestone is a Win64 headless test that takes real browser paint, renders overlapping translucent rectangles across tile boundaries with WGSL, and checks the pixels against two CPU paths.

## Execution rules

* Follow [the main plan](PLAN.md): one artifact and its test per change. Split each row further when needed. Build cleanly with `tools/run-tests.ps1 -Filter '*Render*'` for renderer tests, `-Filter '*Text*'` for text, then the full script at each milestone. Add new units explicitly to test projects and applicable packages.
* Keep portable tests runnable without native DLLs. Run native suites in an explicit required mode on a provisioned Win64 machine; a missing adapter or DLL in that mode fails the run. Record adapter, driver, backend, limits, DLL hashes and shader version. Report skips separately elsewhere.
* Place fixtures under `tests/`, WGSL and Delphi units under `src/`. Use synthetic scenes and redistributable pinned fonts. Record source and license for imported fixtures. Preserve MPL notices where applicable. Keep generated binaries out of Git.
* Maintain separate switches for shaping and rendering. Keep software rendering as default until the release gates below pass. A fallback test must assert the reason; a GPU correctness test must assert that GPU execution actually occurred.

## A. First pixels

| Step | Deliverable | Required evidence |
| --- | --- | --- |
| A1 (implemented) | [`tests/RenderTiles`](../tests/RenderTiles/README.md): capture a small HTML fixture through `TGpBrowser.BuildDisplayList` plus hand-built lists. Record software pixels and timings. | Assert the actual item sequence. Cover clear-only, fractional edges, negative origin, empty clips, overlapping alpha and 1, 15, 16, 17 and 33 pixel dimensions. |
| A1.1 (implemented) | Record three intentional SVG codec returns in the stub baseline. FMX requires both save overrides on its load-only codec; VCL advertises the partial-alpha drawing it supports. | `tools/run-tests.ps1 -Filter '*Render*'` passed 39/39 with repository checks enabled. The image codec tests passed 9/9, including FMX export rejection and VCL partial transparency. |
| A2 (implemented) | `Gp.Render.Scene`: immutable snapshot of ordered solid fills with rectangular clips applied at device scale 1. | RenderTiles compares snapshot replay with the A1 pixels, mutates shared item and radius arrays after capture, and checks whole-frame fallback reasons and malformed-stack diagnostics. |
| A3 (implemented) | `Gp.Render.Tiles`: bounded count/scan/scatter, little-endian wire buffers and scalar replay to premultiplied RGBA8. | RenderTiles checks ordered indices against brute-force intersection, verifies exact wire bytes, compares scalar and direct software pixels, and tests rejection at buffer and work caps. |
| A4 (implemented) | Pin the [Win64 wgpu-native ABI](DEPENDENCIES.md#optional-wgpu-native-a4) and add explicit dynamic loading and headless adapter selection primitives. | The required Win64 C probe compares ABI values and a by-value callback. RenderTiles checks native D3D12 adapter creation, native adapter rejection, missing DLL/export, and successful software paint after failure. |
| A5 (implemented) | `Gp.Wgpu.Compute`: headless device, queue, WGSL dispatch to an RGBA8 storage texture, mapped readback and teardown. | The required native run passed 8/8 on D3D12, including 171 ABI values and every byte of a 17 × 19 target with 256-byte rows. It exercises invalid WGSL, cancellation, timeout, pending destruction and repeated create/destroy. |
| A6 (implemented) | Upload A3 buffers, run the rectangle kernel, read back and compare. | All 76 D3D12 scenes matched scalar replay exactly. Require exact clear and opaque integral fills and at most one 8-bit step per premultiplied channel for fractional/alpha fixtures. Reversing draw order changed the dominant channel. See [measurements and software differences](../tests/RenderTiles/README.md#a6-rectangle-compute). |
| A6.1 (implemented) | Saturate software `BlendedOver` channels before byte conversion, preserving existing rounding. | Portable checks for seeded scenes 2 and 30 verify that the saturated channels survive. The D3D12 rerun still matched scalar replay exactly in all 76 scenes; the maximum software-to-GPU channel delta fell from 156 to 2. See [software saturation](../tests/RenderTiles/README.md#a61-software-saturation). |
| A6.2 (implemented) | Repeat rectangle validation on an integrated GPU and on Vulkan. | Integrated Radeon passed on D3D12 and Vulkan; discrete RX 7900 XT passed on Vulkan. All 76 scenes matched scalar replay exactly on each configuration with clean WebGPU validation. See [adapter, driver, limits and stage timings](../tests/RenderTiles/README.md#a62-integrated-gpu-and-vulkan). |
| A6.3 (implemented) | Update the stale SVG namespace assertion and make the two slow SafeMM Test262 passes opt-in. | The unchanged baseline reproduced the DOM failure in all three modes; `Halt(1)` skipped cleanup in the default-mode failure. The corrected DOM test passes in all three modes. Default Test262 still runs; [`-Test262SafeMM`](../tests/WebPlatform/README.md) adds both guard modes with a 3600-second limit per process. |

**Stop here for a design review.** The A3 layout and ordered per-tile dispatch passed on integrated and discrete GPUs. Readback dominated the small measured fixtures. Keep software as default and review the software rounding policy before changing it. Bitmap readback timings do not predict direct presentation performance.

## B. Text and fonts

HarfBuzz is the browser default for shaping when the pinned application DLL is available, with GDI as the fallback. The shaping default does not depend on GPU availability. B4 integrates with A6 and the sampled image support in C1.

| Step | Deliverable | Required evidence |
| --- | --- | --- |
| B1 (implemented) | Pin HarfBuzz 12.3.2 with OpenType and drawing APIs enabled. `Gp.Text.HarfBuzz` owns the DLL and memory faces; `Gp.Text.WinFontFiles` resolves installed font bytes and collection indices. | [Required Win64 run](../tests/Gp.Text/README.md#b1-harfbuzz) passed 8/8, including 21 C ABI values, a drawing callback, resource release, missing-library fallback, invalid face indices and shaping after the caller releases the input. |
| B2 (implemented) | `Gp.Text` defines `IGpPositionedTextShaper` and a run with clusters, offsets, advances, direction, metrics and retained face identity. | The [required Win64 run](../tests/Gp.Text/README.md#b2-positioned-runs) matched `hb-shape` for all 36 glyphs in ten cases, including `ffi`, combining accents, Arabic, Devanagari, supplementary characters and a missing glyph. |
| B3 (implemented) | Carry positioned runs through measurement, safe line breaks, DOM caret hits, selection, SVG text and display-list construction. Extract outlines from the retained font instance and paint subpixel coverage in software. | The [Win64 integration run](../tests/Gp.Text/README.md#b3-layout-and-paint) checks wrapping, ligature hits and selection, pen origins, mixed RTL/LTR, marks, fallback, text on paths and late font availability. Software and Direct2D consume the same display-item geometry; B4 covers the wgpu mask path. |
| B3.1 (implemented) | Default to the pinned HarfBuzz DLL beside the application executable. Fall back to GDI for absent or rejected DLLs and unsupported text spans. Keep explicit GDI selection per browser. | The [Win64 browser matrix](../tests/Gp.Text/README.md#b31-browser-default) passed with the pinned DLL, no application DLL, and an incompatible DLL in all three allocator modes. It verified fallback reasons, explicit GDI, frames and shared software/Direct2D paint input, including a hardware target. |
| B3.2 (implemented) | Extend inline text itemization and fallback across script, language and font boundaries. Reshape at a legal line break when HarfBuzz marks it unsafe to reuse, and wire loaded CSS font bytes to the positioned lookup. | [Win64 browser checks](../tests/Gp.Text/README.md#b32-itemization-line-breaks-and-stylesheet-fonts) passed in all three allocator modes, covering contextual forms at an unsafe break, mixed scripts in one bidi span, cluster-level font fallback and relayout after a stylesheet font loads. |
| B3.3 (implemented) | Map SVG per-character positions and DOM caret hits through normalized text, ligatures and text paths. Extend caret hit geometry to transformed and collapsed text. | [Win64 caret checks](../tests/Gp.Text/README.md#b33-svg-placement-and-caret-geometry) passed in all three allocator modes, covering per-character positioning inside a ligature, bidi across `tspan` boundaries, whitespace offsets and transformed hits. |
| B3.4 (implemented) | Load stylesheet fonts asynchronously with `font-display`, `FontFaceSet`, WOFF/WOFF2, CORS and `unicode-range`. | [Win64 browser checks](../tests/Gp.Text/README.md#b34-asynchronous-stylesheet-fonts) cover readiness and relayout, malformed fonts, cross-origin loads, and multiple subsets of a family. |
| B4 (implemented) | Capture positioned outlines as padded grayscale atlas quads and pin page generations through GPU readback. | The [Win64 glyph atlas tests](../tests/RenderTiles/README.md#b4-glyph-atlas) compare GPU and CPU using identical masks and exercise fractional origins, zoom, clipping, reusing and evicting pages, font replacement and color-face fallback. A forced GPU failure preserves measured text widths. |

B3.4 follow-ups: fetch subsets on first use rather than loading active declarations eagerly; extend the JavaScript Font Loading API with script-created faces and full shorthand matching; support web fonts in the explicit GDI backend.

## C. Browser paint coverage

Begin after A6. Maintain a table in the tests mapping every `TGpRenderItemKind` and supported option to a GPU fixture or an explicit fallback. Fail on a new unclassified kind.

| Step | Deliverable | Required evidence |
| --- | --- | --- |
| C1 | Versioned image resources, sampling, object fit/position and atlas bounds. | Compare transparent edges, scaled crops, odd strides, adjacent atlas entries and replacement with unchanged URL. Verify decode failure behavior. |
| C2 | Transform tables, rounded and axis clips, borders, gradients, selections, carets, scrollbars and decorations. | Add a fixture per feature. Test nested transformed clips, asymmetric radii, partial offscreen draws and device scales 1, 1.25 and 2. |
| C3 | Ordered offscreen passes for opacity groups, masks, shadows and supported filters. | Test overlapping children at group opacity, nested layers, blur crossing tile edges, scratch reuse and excessive graph depth. Unsupported blends must trigger fallback. |
| C4 | SVG fill/stroke and clip masks from CPU geometry; add tiled edge evaluation as a separate experiment. | Test holes, both fill rules, winding across edge-free tiles, self-intersections, joins and degenerate transforms. Compare tiled output with a whole-image mask at seams. |

## D. Interactive rendering and recovery

1. **Bitmap bridge (A6).** Add an opt-in backend selection to VCL and FMX. Compare the same page via headless, VCL and FMX paths. Verify channel order, alpha, DPI, resize and fallback with each DLL absent.
2. **Worker and budgets.** Introduce generation-tagged snapshots, bounded queueing, submission retirement and resource caps. Simulate delayed completions, navigation, closing with pending work, allocation failure and device loss. Assert no stale presentation, unbounded growth or UI callback after destruction.
3. **Direct presentation.** Use a dedicated VCL HWND and a surface-compatible adapter. Confirm normal scrolling performs zero GPU-to-CPU pixel copies. Exercise minimize/restore, monitor changes, surface loss, occlusion and overlays. Keep FMX on the bridge until its own surface tests pass.
4. **Incremental frames (B4, C1–C4).** Add cache regions and ordered dependency comparison. Replay a sequence with scrolling, fixed content, removed items, animation, font swaps, image changes and resize. Compare every incremental result with a forced full redraw. Measure dirty area and cache memory.

## E. Canvas 2D and optimization

* **Canvas producer:** after C3 and D2, add a Delphi recorder and persistent surfaces before exposing script bindings. Test save/restore, clipping, clear, incremental fills, self-copy, cross-canvas sampling, resize, flush/readback ordering and origin restrictions. Force device loss between updates and compare restored pixels with CPU replay. Never coalesce away a pending mutation.
* **Measure bottlenecks:** benchmark text-heavy pages, image grids, SVG, full-screen translucency, sparse scrolling and canvas updates. Compare software, full GPU redraw and retained GPU redraw at 1080p and 4K. Record 60 warm-up and 300 measured frames, median/p95 frame time, CPU compilation, queue wait, GPU time where timestamp queries are available, upload/readback bytes, tile occupancy, peak memory and fallback counts. Report unavailable counters explicitly.
* **Conditional GPU work:** if CPU binning or index uploads dominate, prototype stable GPU binning against A3. If path masks dominate, prototype flatten/count/backdrop/evaluate passes against C4. Force overflow and verify recovery. Keep an optimization only if pixel gates hold and the affected workload improves reproducibly without a material regression elsewhere.

## Release gates

Run clean software-only, HarfBuzz-only, wgpu-only and combined configurations. Require the full regression suite, GPU validation with no errors, reviewed pixel differences, documented coverage and loss recovery on each advertised backend. Publish results for an integrated and a discrete GPU with actual driver versions. Proposed interactive target: p95 within 16.7 ms for warm 1080p scrolling on a named reference machine, with no readbacks and no unexpected fallback. Select that machine and set memory ceilings from A6 measurements before enabling by default. Keep slower or unverified configurations opt-in.
