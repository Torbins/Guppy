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
