# RenderTiles software baseline, scene capture and tile replay (A1–A3)

From the repository root:

```powershell
powershell -File tools/run-tests.ps1 -Filter '*Render*' -Keep
```

Use `-Filter GpRenderTilesTests -SkipPackages` for just this suite. The
runner sets the working directory to `tests/RenderTiles` so the executable can
load `overlap.html`. The fixture is synthetic and has no external dependencies.

The test asserts the entire browser display-list dump, including non-painting
box items, viewport and overflow clips, and draw order. It compares all four
straight RGBA channels at every pixel to the expected regions in
`GpRenderTilesTests.dpr`. The hand-built lists cover a nonopaque clear,
fractional fill coverage, a negative origin, zero-width and disjoint nested
clips, and overlapping alpha. They exercise 1, 15, 16, 17 and 33 pixel axes.
In the overlap, 50% blue over red is `(85,0,170,191)` in software; reversing
the list changes it to `(170,0,85,191)`.

`bin/GpRenderTilesTests.out.txt` under the runner's output directory records
the timings. Each value averages 32 calls after one warm-up. Display-list
capture starts after HTML load and layout; replay includes canvas allocation,
clear and painting. The timers exclude sequence and pixel comparisons.
These are diagnostic measurements, not pass thresholds.

Example Win64 baseline (Delphi 37.0, AMD Ryzen 7 9850X3D, default allocator):

| Operation | µs/call |
| --- | ---: |
| Browser `BuildDisplayList` | 35.494 |
| Browser overlap replay, 33 × 33 | 96.159 |
| Clear-only replay, 1 × 1 | 0.169 |
| Fractional-edge replay, 33 × 33 | 0.981 |
| Negative-origin replay, 15 × 1 | 0.394 |
| Empty-clips replay, 16 × 16 | 9.575 |
| Alpha-overlap replay, 1 × 1 | 0.684 |
| Alpha-overlap replay, 15 × 17 | 10.506 |
| Alpha-overlap replay, 16 × 16 | 10.534 |
| Alpha-overlap replay, 17 × 15 | 10.447 |
| Alpha-overlap replay, 33 × 33 | 48.134 |
| Reversed alpha-overlap replay, 33 × 33 | 66.684 |

## Scene capture (A2)

The same fixtures replay the captured fills through the software painter and
check against the A1 pixels. The capture tests also mutate the display list
and its shared radius array, then replay a copy of the snapshot. They check
ordered bounds for intersecting fractional axis clips and distinguish a
whole-frame fallback from an invalid target, geometry or scope stack.

Fractional clip tests assert the intersected geometry. The snapshot keeps
fractional edges for area coverage; the legacy software clip tests pixel
centers.

## Encoded tiles (A3)

The tests compare every tile range and ordered draw index against brute-force
intersection on 64 seeded scenes. Seeded opaque integral scenes and the A1
fixtures also compare scalar pixels with direct software pixels. Clear,
integral opaque fills and the isolated fractional fill match exactly. The
translucent overlap fixtures allow one 8-bit step per premultiplied channel:
software quantizes after each draw in straight RGBA, whereas the scalar
interpreter accumulates premultiplied `f32` and quantizes once. A separate
seam test checks joint fractional fill/clip coverage with exact expected
bytes.

A byte-for-byte wire fixture checks the uniform, draws, ranges and indices.
Budget tests force whole-batch rejection and verify complete tile lists at the
exact byte budget. The suite also tests a per-tile work cap, a separate
scalar output cap and a draw that would collapse when narrowed to `f32`.

## A4/A5 Win64 WebGPU ABI, adapter and compute

The default test covers missing DLLs and exports without installing wgpu-native.
It reports the native ABI, adapter and compute checks as skipped. For required mode,
extract the [pinned release](../../docs/DEPENDENCIES.md#optional-wgpu-native-a4)
and run from an x64 Visual Studio Developer PowerShell with `dcc64` on `PATH`:

```powershell
powershell -File tests/RenderTiles/run-wgpu-a4.ps1 -WgpuRoot C:\deps\wgpu-v29.0.1.1
```

This verifies the DLL and header hashes, compiles the standalone C probe,
and runs the Delphi tests under the default allocator and both SafeMM modes.
It prints the driver inventory, selected adapter/backend and compute limits.
Missing files, ABI mismatches, or no D3D12 or Vulkan adapter fail required
mode. The negative adapter test requests Metal on Win64 and checks the
native unavailable status before painting again with software.

The Delphi compute test dispatches `readback-pattern-v1`
([WGSL](../../src/Gp.RendererWgpu/shaders/readback-pattern.wgsl)) into a
17 × 19 RGBA8 storage texture. It checks all 4,864 bytes of the copied
buffer, including zero padding in every 256-byte row. It also verifies a
native validation message for invalid WGSL, cancellation, a zero deadline,
destruction with a map pending, and four successful device re-creations.

`TGpWgpuReadback.Start`, `Finish`, `Cancel` and destruction run on one render
thread. The job holds the adapter and DLL. `Finish` polls until the map
callback completes, then copies the bytes before unmapping. `Cancel` aborts
the map; it does not retract submitted GPU work. The pinned DLL can wait for
submitted work on device release, so the `Finish` deadline does not bound
teardown. The pinned DLL also treats some native submit and poll failures
as fatal; the Delphi error results cover failures exposed through the
native callbacks and validation scopes.

## A6 rectangle compute

The required native command above also exercises `StartRectangles` with
the [tile shader](../../src/Gp.RendererWgpu/shaders/rectangles.wgsl)
(originally version 1; B4 used version 2, C1 used version 3, C2 used version 4,
C2.1 used version 5, and C2.1a uses version 6).
Each 8 × 8 workgroup paints one 16 × 16 tile. Each lane checks four pixel
positions against the frame bounds and blends the tile's ordered draws
over the clear color using pixel-square coverage. The output is premultiplied
RGBA8. Tests verify the upload byte and reference counts, padded row layout
and every visible pixel. The 64 seeded cases use normal asynchronous submission.

Two required runs passed 8/8 each, including 173 ABI entries and the callback,
with the [pinned DLL and headers](../../docs/DEPENDENCIES.md#optional-wgpu-native-a4).
Win64 D3D12: AMD Radeon RX 7900 XT (1002:744C), driver 32.0.32031.5009.
Reported limits: 16,384 texture dimension, 2,147,483,647 buffer bytes,
2,147,483,644 storage binding bytes and 1,024 invocations per workgroup.
See [A6.2](#a62-integrated-gpu-and-vulkan) for the additional configurations.

Single default-allocator samples, in microseconds except counts and bytes:

| Scene | CPU batch | References | Upload bytes | Upload | Compute | Readback |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Clear 1 × 1 | 3.9 | 0 | 92 | 533.2 | 203.3 | 4088.3 |
| Browser overlap 33 × 33 | 8.3 | 8 | 232 | 544.0 | 206.8 | 4327.0 |
| Hand-built overlap 33 × 33 | 4.2 | 12 | 248 | 482.9 | 151.0 | 9154.1 |

These are host elapsed times with separate waits after upload and dispatch.
Upload includes buffer creation and dummy storage for empty arrays. Readback
includes the copy, polling, mapping, CPU copy and unmap. Device and pipeline
creation are excluded. These small samples cannot establish warm frame rates.

Before A6.1, all three allocators gave a maximum GPU-to-scalar channel delta of zero
across 76 scenes. Reversing the 33 × 33 overlap changed pixel (0,0) from
blue-dominant to red-dominant. Software replay differed at 7,722 pixels
(maximum channel delta 156). Examples in premultiplied RGBA8:

| Scene and pixel | Software | Scalar and GPU |
| --- | --- | --- |
| Browser overlap (14,14) | (64,0,127,191) | (64,0,128,192) |
| Seeded 2 (31,12) | (4,6,0,130) | (5,6,131,131) |
| Seeded 30 (32,12) | (117,0,145,155) | (117,156,145,156) |

Software quantizes after each draw, explaining the small browser difference.
The two large differences expose overflow in `BlendedOver`: it truncates
output alpha before dividing the straight RGB numerators. In scene 2, source
alpha 6 over blue at alpha 128 gives output alpha 130 and blue quotient 256.
In scene 30, two green channels of 255 at alpha 96 give output alpha 155
and green quotient 256. Converting either quotient to `Byte` yields zero.

### A6.1 software saturation

`BlendedOver` now clamps the straight RGB quotients to 255 before converting
to bytes. Alpha, coverage and in-range channel rounding are unchanged. The
portable test renders the seeded display lists through the software painter
and checks straight RGBA `(8,11,255,130)` at scene 2 (31,12) and
`(193,255,239,155)` at scene 30 (32,12). The existing browser, translucent
overlap, and opaque fixtures keep their original expected pixels.

The required D3D12 rerun on the same adapter passed 8/8. All 76 scenes still
matched scalar replay exactly under all three allocators. In premultiplied
RGBA8, software now differs at 7,718 pixels with a maximum channel delta of
2 (previously 7,722 pixels and a maximum delta of 156). Software differences
are diagnostic; the scalar comparison enforces exact clear and opaque
integral fills and allows at most one step per channel for fractional or
translucent draws.

### A6.2 integrated GPU and Vulkan

Run from the same x64 Visual Studio developer environment with the pinned
v29.0.1.1 files:

```powershell
powershell -File tests/RenderTiles/run-wgpu-a4.ps1 -WgpuRoot C:\deps\wgpu-v29.0.1.1 -Backend D3D12 -RequireIntegrated
powershell -File tests/RenderTiles/run-wgpu-a4.ps1 -WgpuRoot C:\deps\wgpu-v29.0.1.1 -Backend Vulkan
powershell -File tests/RenderTiles/run-wgpu-a4.ps1 -WgpuRoot C:\deps\wgpu-v29.0.1.1 -Backend Vulkan -RequireIntegrated
```

An explicit backend requires a hardware GPU on that backend. `-RequireIntegrated`
requests a low-power adapter and fails unless WebGPU reports an integrated GPU.
The default `Auto` still tries D3D12 first and uses Vulkan if D3D12 is unavailable.

| Backend | Selected adapter | Driver reported by backend | Maximum buffer bytes |
| --- | --- | --- | ---: |
| D3D12 | AMD Radeon(TM) Graphics, integrated (1002:13C0) | 32.0.21043.10005 | 2,147,483,647 |
| Vulkan | AMD Radeon RX 7900 XT, discrete (1002:744C) | AMD proprietary driver 26.12.1 (LLPC) | 2,147,483,648 |
| Vulkan | AMD Radeon(TM) Graphics, integrated (1002:13C0) | AMD proprietary driver 26.5.2 (AMD proprietary shader compiler) | 2,147,483,648 |

All three reported a maximum 2D texture dimension of 16,384, storage binding
size of 2,147,483,644 bytes, and 1,024 compute invocations per workgroup.
Windows reported driver 32.0.21043.10005 for the integrated GPU and
32.0.32031.5009 for the discrete GPU.

Each run passed 8/8, including 176 ABI values and the callback. With the
same `rectangles-v1` shader and A6 tolerances, all 76 scenes matched scalar
replay exactly in all three allocator modes on each configuration. Software
differed at 7,718 pixels, with a maximum channel delta of 2. The successful
jobs reported no WebGPU validation errors, and the invalid shader test
returned the expected validation error.

Single default-allocator host samples for the browser overlap (33 × 33,
8 references, 232 upload bytes), in microseconds:

| Adapter / backend | CPU batch | Upload | Compute | Readback |
| --- | ---: | ---: | ---: | ---: |
| Integrated / D3D12 | 4.4 | 1187.8 | 485.1 | 8074.6 |
| Discrete / Vulkan | 5.4 | 351.3 | 691.9 | 16452.8 |
| Integrated / Vulkan | 4.3 | 298.1 | 601.3 | 1135.4 |

These samples use the same separate waits and timing boundaries as A6.
The runner prints the stage timings for the other measured fixtures as well.

## B4 glyph atlas

The portable renderer tests check generation reuse and retention, padding,
fractional coverage across tile boundaries, zoom, clipping into a second
atlas page, and a fallback diagnostic for a color-capable face. The native
run compares premultiplied RGBA8 readback against scalar replay from the same
mask bytes, and checks eviction after a submitted job releases its page.
The Win64 renderer suite passed 39/39 checks and the standard Win64 suite
passed 526/526, including all four package builds.

From an x64 Visual Studio Developer PowerShell, provision the optional
[HarfBuzz 12.3.2 build](../../docs/DEPENDENCIES.md#optional-harfbuzz-b1)
alongside the pinned wgpu-native files:

```powershell
powershell -File tests/RenderTiles/run-wgpu-a4.ps1 -WgpuRoot C:\deps\wgpu-v29.0.1.1 -HarfBuzzDll C:\deps\harfbuzz.dll -Backend D3D12
```

`-HarfBuzzDll` makes the browser case required. It captures positioned text
from a DOM display list, forces a GPU validation failure and checks that
the software renderer still paints the text and the browser retains its
measured width.

The required Win64 D3D12 and Vulkan runs each passed 8/8 checks on the
Radeon RX 7900 XT (1002:744C). D3D12 reported driver 32.0.32031.5009 and
a 2,147,483,647-byte buffer limit; Vulkan reported AMD proprietary driver
26.12.1 (LLPC) and a 2,147,483,648-byte buffer limit. Both reported 16,384
for 2D texture dimensions, 2,147,483,644 storage binding bytes, and 1,024
compute invocations per workgroup. Tile shader v2 matched scalar glyph
coverage exactly in all three allocator modes on both backends. The runner
verified the pinned wgpu-native hashes and recorded HarfBuzz DLL SHA-256
`EB9C1527660051B547F9A1E0AA501D2B7D488D15D9E5B7D2A3B29B51AFFCAB28`.

## C1 sampled raster images

The portable tests compare scalar replay with `TGpRendererSoft` on synthetic
PNGs and real browser display lists. The 3 × 2 PNG has 13-byte filtered
scanlines and a tight three-texel atlas stride. Transparent blue texels
beside opaque red and yellow detect straight-alpha interpolation. Two
adjacent image entries, a clip crossing a tile boundary, and draws composited
over the image exercise entry clamping, source mapping and order. Additional
fixtures cover all five `object-fit` values, edge-relative positions,
same-URL replacement, generation sharing, and a rejected decode. The browser
fixture installs bytes directly in the document for an `about:` URL.
Rounded and transformed images assert explicit fallback reasons.

The native suite compares every pixel of the eight C1 fixtures with
scalar replay (one-channel-step tolerance) and separately dispatches a
mixed glyph/image batch against the same atlas binding. Both Win64
backends matched scalar output exactly in all three allocator modes on
the Radeon RX 7900 XT (1002:744C): D3D12 (driver 32.0.32031.5009,
2,147,483,647-byte buffer limit) and Vulkan (AMD proprietary driver
26.12.1 LLPC, 2,147,483,648-byte buffer limit). Both reported a 16,384
texture dimension limit, a 2,147,483,644-byte storage binding limit, and
1,024 compute invocations per workgroup. The renderer matrix with Vulkan
required passed 39/39 checks; the portable image matrix passed 20/20.
The runs reused the [B4 HarfBuzz DLL](#b4-glyph-atlas). The pinned
wgpu-native DLL SHA-256 was
`5E26249C40DCDAC43F5ADCA3195FCF40E4EC6C67472B38510165F411FCC198E7`.
Tile shader v3 SHA-256:
`ECDB2838DCB6EE9ECDE1D51C58E2716C26BC9B98B8172E16E048F50805168ECD`.

## C2 basic paint

Fixtures cover shared affine transforms, asymmetric rounded fills, independent
axis clips, solid and double square borders, a two-stop SVG gradient from a
browser display list, selection, caret, scrollbar and positioned decorations.
The native browser fixture also captures a HarfBuzz run with a CSS underline.
The tests assert bounded clip depth, weighted tile work and shared atlas bytes,
and exercise explicit fallbacks for unsupported shapes and decoration styles.

An independent sample-grid reference checks every pixel of nested rounded and
transformed clips at device scales 1, 1.25 and 2. It clips a sampled image with
a transformed single-axis strip, then checks that a subsequent unclipped draw
survives the clip pops. The software clip stack approximated this geometry in
C2; C2.1 adds the software comparison. The other basic-paint fixtures with
corresponding software behavior compare against `TGpRendererSoft` to within
one channel step.

The Win64 `*Render*` matrix with native Vulkan required passed 39/39 checks.
All 14 C2 fixtures matched scalar replay exactly in all three allocator
modes on the Radeon RX 7900 XT (1002:744C): D3D12 (driver 32.0.32031.5009,
2,147,483,647-byte buffer limit) and Vulkan (AMD proprietary driver
26.12.1 LLPC, 2,147,483,648-byte buffer limit). Both reported limits of
16,384 for 2D textures, 2,147,483,644 storage binding bytes and 1,024
compute invocations per workgroup. The final native RenderTiles runs took
about 39 seconds per allocator mode on D3D12 and 10 seconds on Vulkan.
The portable RenderTiles run passed 8/8 and the text matrix passed 20/20.
The runs used the pinned wgpu-native and HarfBuzz DLLs recorded above.
Tile shader v4 SHA-256:
`949D0BB8E6055B417CC54F5DD8B138A90BB6E144675FD8DC75CDFF7B22CCC0E6`.

## C2.1 clip coverage

The nested rounded and affine strip fixture compares scalar replay with an
independent sample-grid reference and software at scales 1, 1.25 and 2. The
deep-chain fixture exercises two mask checkpoints, a new clip after the second
mask, and restoration after popping the chain. It also checks the atlas byte
and mask preprocessing work limits.

The glyph fixtures check that disjoint fractional glyph and clip samples
produce no ink, and that an affine rounded clip gives the same partial outline
as software. The transform fixtures check a reflected half-open edge on a
sample center with billion-unit local origins, a well-conditioned transform
with a small determinant, and software fallback for an ill-conditioned matrix.

The Win64 `*Render*` matrix with Vulkan required passed 39/39 checks,
including four package builds. On the Radeon RX 7900 XT, all eight C2.1
fixtures matched both scalar replay and `TGpRendererSoft` exactly on D3D12
and Vulkan in the default and both SafeMM allocator modes. The portable
RenderTiles run passed 8/8 checks and the text matrix passed 20/20.
Tile shader v5 SHA-256:
`F1C26A027D93338065BE0042AF912C735340FF9DD9C1396F2A81A9AF0424D7A1`.

## C2.1a sparse masks and isolated layers

Two draws inside a nine-level clip chain on a 1,024 × 1,024 target share one
512-byte tile mask. A dense draw on the same target exceeds the preprocessing
budget. Wire fixtures exercise split device edges and mask references. Scalar
replay checks half-pixel edges at device X = 8,388,608, and the native fixture checks
a half-pixel affine strip whose inverse needs `Double` coverage.

Software fixtures check overlapping children in a clipped opacity group
across a tile seam, a clip pushed inside an opacity group, disjoint SVG effect
and output clips, and an SVG offset filter whose source lies outside the output
clip. A translated filter verifies that clipping a surface edge applies
coverage once. The portable Win64 RenderTiles run passed 8/8 checks.

The native Vulkan renderer matrix passed 39/39 checks, including all four
package builds. The D3D12 RenderTiles run passed 8/8 checks. The nine C2.1 and
C2.1a fixtures matched scalar replay and `TGpRendererSoft` exactly on both
backends in all three allocator modes.

`GpBrowser53Tests` passed 8/8. The SVG reftest run passed the filter offset
and flood cases and stopped at `bad-mask-image-svg-2.html`. The same mismatch
occurs at `2533f25`: 400 differing pixels, with a maximum channel delta of 26.

Tile shader v6 SHA-256:
`C8DE145B93E46547B5AE747B1D8A28E27A71F899CFE463BB188DBB95042F1814`.

## C2.1b shared clip prefixes and nested effects

Twenty-four distinct transformed leaves share a nine-node prefix and two child
clips on one tile. The preprocessing charge is 143,360 geometry sample tests
instead of 983,040 when every leaf tests its complete geometry chain.

The software fixtures check overlapping GDI glyphs and a transformed raster
image at fractional clip edges. The nested SVG fixture combines two sub-byte
sources, an offset filter, a mask, and two opacity groups; the final red pixel
has alpha 1.

The Win64 SVG reference suite passed 8/8 checks, including
`bad-mask-image-svg-2.html`. Axis-aligned SVG fills now use the same area
coverage as the CSS reference rectangle at fractional edges.

The ten C2.1–C2.1b GPU fixtures matched scalar replay and software exactly on
D3D12 and Vulkan in all three allocator modes. `GpBrowser53Tests` passed in
all three modes as well.
