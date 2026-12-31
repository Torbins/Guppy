# Guppy

<p align="center"><img src="Guppy.png" alt="Guppy logo" width="256"></p>

**Guppy** is a plan for a **Delphi-native web engine**.

The engine is intended to be written almost entirely in modern Object Pascal. Firefox Gecko in `firefox/` is kept as a **source-only reference** for algorithms, architecture, data tables, and tests. **No Gecko runtime is used.**

## Status

**Guppy is an embeddable engine in active development on Win64.** The core loads pages over HTTP(S), parses HTML into a DOM, applies the CSS cascade, lays out and paints pages, and runs scripts through its Object Pascal JavaScript interpreter. The [samples](samples/README.md) include VCL and FMX browser controls and a headless PNG screenshot tool.

For standalone SVG images, include `Gp.Svg.Image.Vcl` or `Gp.Svg.Image.Fmx`
(also included in the respective Guppy runtime packages). VCL supports
`TPicture.LoadFromFile` and `TPicture.LoadFromStream`; drawing uses the target
rectangle, and assigning `Picture.Graphic` to a pre-sized `TBitmap` uses that
bitmap's dimensions. FMX supports `TBitmap.LoadFromFile` and
`LoadThumbnailFromFile`. For FMX streams, call `GpLoadSvgBitmap(Stream, Bitmap)`;
it uses the bitmap's existing dimensions if set. When no target size is
available, the codecs render at 256 × 256.

- **Latest milestone — CSS layout (step 35.g):** flex intrinsic sizing, baseline alignment, row and column wrapping, and out-of-flow positioning; grid named areas, dense auto-placement, negative lines, and content-sized tracks; cascade-aware container queries; and multicolumn fragmentation, direct `column-span: all`, and column-rule painting.
- **Win64 verification:** all 128 focused checks and builds passed, including all three Guppy packages and `GpCss35Tests` in default and both SafeMM modes. Browser tests passed 9/9 and DOM style tests passed 3/3. The unfiltered runner reached its command timeout.

Web-platform support remains partial. See [current progress](docs/PROGRESS.md) for verified capabilities and [the plan](docs/PLAN.md) for remaining work.

## Non-goals

- No `xul.dll`, `mozglue.dll`, `nss3.dll`, `gkcodecs.dll`, or `omni.ja`.
- No XPCOM / `nsISupports` / `XRE_main` / `XPCOMGlueStartup`.
- No SpiderMonkey / `JSContext` / `jsval`.
- No C++ shim.
- No C++ JavaScript engine. Optional source-built **LLVM 24** `LLVM-C` native JIT backend for `Gp.Js` is approved (`docs/adr/0004-llvm-24-optional-jit-backend.md`, `docs/LLVM-JIT.md`); it does not replace Pascal `Gp.Js`, does not link Gecko/SpiderMonkey, and pure-Pascal interpreter remains correctness fallback.
- No requirement to build the Firefox tree in `firefox/`.

## Firefox reference checkout

An ordinary Guppy clone is sufficient to build the engine. To populate the
pinned Firefox source for reference or Firefox-backed conformance tests, run
this from the Guppy repository root:

```sh
git submodule update --init --depth 1 -- firefox
```

Omit `--depth 1` on first initialization if you also need upstream history.
GitHub source archives do not include submodule contents; use a Git clone
when you need the reference checkout.

## Layout

```
Guppy/
├─ Guppy.{png,svg,ico}  project logo (PNG/SVG/Windows icon)
├─ docs/            project documentation
│  └─ adr/          architecture decision records
├─ src/             Pascal source (empty skeleton)
├─ packages/        Delphi packages/project files (empty skeleton)
├─ tests/           unit + conformance tests (empty skeleton)
│  └─ WebPlatform/  WPT-style tests imported as data
├─ samples/         VCL/FMX/headless samples (empty skeleton)
├─ tools/           Pascal/Python generators, checkers (empty skeleton)
├─ webidl/          WebIDL references / Pascal API design notes
├─ resources/       images, fonts, UA stylesheet, test pages
└─ firefox/         upstream Gecko source submodule (optional)
```

## Targets

- Compiler: modern Embarcadero Delphi, **Win64 first**.
- Primary UI integration: VCL; secondary: FMX; core is renderer-agnostic.
- No Gecko runtime dependency; no C++ JavaScript engine; optional source-built LLVM 24 `LLVM-C` JIT backend only.

## Documentation

- `docs/PLAN.md` — executable small-step plan.
- `docs/SCOPE.md` — goal, boundaries, definition of done.
- `docs/ARCHITECTURE.md` — modules, pipeline, ownership, threading.
- `docs/BORROWING.md` — what may be borrowed from Gecko and how.
- `docs/STYLE.md` — Pascal style + modern Delphi contract.
- `docs/DELPHI-FEATURES.md` — feature matrix + compiler probes.
- `docs/LICENSES.md` — license/attribution policy.
- `docs/LLVM-JIT.md` — optional source-built LLVM 24 JIT backend design.
- `docs/DEPENDENCIES.md` — non-Pascal dependency inventory.
- `docs/adr/` — architecture decisions.

## Hard lines

- Do not modify `firefox/` for Guppy work.
- Do not link Gecko or SpiderMonkey.
- Do not claim a feature works until a test proves it.
- Keep MPL-2.0 notices on any copied/adapted Gecko material.
