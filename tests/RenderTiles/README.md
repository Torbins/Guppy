# RenderTiles software baseline (A1)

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
