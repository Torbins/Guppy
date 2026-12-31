# Guppy GPU rendering implementation plan

Status: **A1 implemented; first-pixels milestone in progress**. The [architecture](RENDERING.md) defines the data formats, rendering semantics and ownership rules. The first milestone is a Win64 headless test that takes real browser paint, renders overlapping translucent rectangles across tile boundaries with WGSL, and checks the pixels against two CPU paths.

## Execution rules

* Follow [the main plan](PLAN.md): one artifact and its test per change. Split each row further when needed. Build cleanly with `tools/run-tests.ps1 -Filter '*Render*'` for renderer tests, `-Filter '*Text*'` for text, then the full script at each milestone. Add new units explicitly to test projects and applicable packages.
* Keep portable tests runnable without native DLLs. Run native suites in an explicit required mode on a provisioned Win64 machine; a missing adapter or DLL in that mode fails the run. Record adapter, driver, backend, limits, DLL hashes and shader version. Report skips separately elsewhere.
* Place fixtures under `tests/`, WGSL and Delphi units under `src/`. Use synthetic scenes and redistributable pinned fonts. Record source and license for imported fixtures. Preserve MPL notices where applicable. Keep generated binaries out of Git.
* Maintain separate switches for shaping and rendering. Keep software as default until the release gates below pass. A fallback test must assert the reason; a GPU correctness test must assert that GPU execution actually occurred.

## A. First pixels

| Step | Deliverable | Required evidence |
| --- | --- | --- |
| A1 (implemented) | [`tests/RenderTiles`](../tests/RenderTiles/README.md): capture a small HTML fixture through `TGpBrowser.BuildDisplayList` plus hand-built lists. Record software pixels and timings. | Assert the actual item sequence. Cover clear-only, fractional edges, negative origin, empty clips, overlapping alpha and 1, 15, 16, 17 and 33 pixel dimensions. |
| A1.1 | Resolve the SVG codec findings that block a clean renderer verification run: FMX `TGpSvgBitmapCodec.SaveToFile` and `SaveToStream`, and VCL `TGpSvgGraphic.GetSupportsPartialTransparency`. Check each override against the codec contract and baseline intentional constant returns. | `tools/run-tests.ps1 -Filter '*Render*'` exits 0 with repository checks enabled. A1 verification passed all 30 renderer runs and four package builds; `check-stubs.ps1` flagged these three existing overrides. |
| A2 | `Gp.Render.Scene`: immutable snapshot, supported-item classifier, solid fills and rectangular clips. | Mutate source arrays after capture. Replay must be unchanged. Unsupported items select whole-frame fallback; malformed stacks return a diagnostic. |
| A3 | `Gp.Render.Tiles`: checked count/scan/scatter and scalar interpretation of the encoded batch. | Compare every tile's ordered indices to brute-force intersection on seeded random scenes. Compare pixels to direct CPU replay. Force an allocation cap and verify no truncation. |
| A4 | Pin a wgpu-native Win64 release, matching WebGPU headers and build options. Document provenance, licenses, redistribution, hashes and minimum driver assumptions in [dependencies](DEPENDENCIES.md). Add a dynamic loader and a minimal Delphi C binding. | Check record sizes, field offsets, enum widths, callbacks and calling conventions against the pinned headers with a test-only C probe. Missing DLL/export and failed adapter creation leave software usable. |
| A5 | Create device/queue and a headless compute pipeline writing a known pattern to an RGBA texture. Implement completion, map, error reporting and teardown. | Verify bytes for a 17 × 19 target including padded rows. Exercise invalid WGSL, callback lifetime, cancellation and repeated create/destroy under validation. |
| A6 | Upload A3 buffers, run the rectangle kernel, read back and compare. | Exact for clear and opaque integral fills. For fractional/alpha fixtures require at most one 8-bit step per premultiplied channel versus the scalar interpreter. Inspect and document any software differences from intermediate quantization. Reverse draw order to prove the fixture detects a change. |

A4–A5 can proceed alongside A1–A3. A6 needs both. **Stop here for a design review:** report CPU preparation, reference counts, upload bytes, compute and readback separately. This milestone establishes correctness; bitmap readback timings do not predict direct presentation performance.

## B. Text and fonts

Start B1 independently. B4 integrates with A6 and the sampled image support in C1.

| Step | Deliverable | Required evidence |
| --- | --- | --- |
| B1 | Pin HarfBuzz with OpenType and drawing APIs enabled. Bind the C subset, retain memory-font bytes and resolve installed font bytes and collection indices. | Verify ABI as in A4, resource release and missing-library fallback. Shape a pinned memory font after the caller has released its input. Test an invalid face index. |
| B2 | Add an optional positioned-run interface to `Gp.Text`. Store clusters, offsets, advances, direction, metrics and face identity. | Compare glyph IDs and positions with `hb-shape` from the same build, normalizing scale and cluster units. Include `ffi`, combining accents, Arabic, Devanagari, supplementary characters and a missing glyph. |
| B3 | Migrate measurement, breaking, hit testing, SVG text and display-list construction to final runs. Add outline callbacks and a CPU mask painter. | Assert identical line breaks, baselines, cluster selections and pen origins across CPU and GPU input. Check mixed RTL/LTR, marks, fallback fonts, text on paths and late font loading. Run existing GDI tests unchanged. |
| B4 | Upload grayscale glyph masks into a padded atlas. Emit positioned quads with pinned page generations. | Compare GPU and CPU using identical masks. Exercise fractional origins, zoom, eviction during flight, font replacement and unsupported color glyphs. Verify a forced GPU failure preserves measured widths. |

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
