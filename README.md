# Guppy

<p align="center"><img src="Guppy.png" alt="Guppy logo" width="256"></p>

**Guppy** is a plan for a **Delphi-native web engine**.

The engine is intended to be written almost entirely in modern Object Pascal. Firefox Gecko in `firefox/` is kept as a **source-only reference** for algorithms, architecture, data tables, and tests. **No Gecko runtime is used.**

## Status

**Phase 0 + initial Phase 1 executed.** `LICENSE` = **MPL-2.0**, `NOTICE`, `Guppy.dpk`, `Gp.Base` (`TGpResult`, `TGpOption`, `TGpStatus`, `TGpError`), **`Gp.Utf8`, `Gp.Utf16`, `Gp.TextEncoding`, `Gp.Types`, `Gp.Collections`, `Gp.Url`**, `tests/CompilerFeatures`, `tests/Gp.Base`. **Win64 dcc64 37.0 verified:** package compiles; `CompilerFeatures PASS`; `GpBaseTests PASS`; `GpTextEncodingTests PASS`; `GpCollectionsTests PASS`; `GpUrlTests PASS`; `GpHtmlTokenizerTests PASS`; `GpHtmlEntitiesTests PASS`; `GpHtmlTreeBuilderTests PASS`; `GpDomTests PASS`; `GpDomMutationObserverTests PASS`; `GpAbortControllerTests PASS`; `GpCssTests PASS`; `GpStyleTests PASS`. **Gp.Html.Tokenizer**, **Gp.Html.Entities**, **Gp.Html.TreeBuilder**, **Gp.Dom**, **Gp.Css**, **Gp.Style** included (CSS Syntax 3 tokenizer + stylesheet parser + selector matching + staged `getComputedStyle` subset + `Gp.Style` computed style). **No web-engine rendering/networking/full CSS cascade/layout/JS yet**, no Gecko runtime linked, no Gecko component ported.

## Non-goals

- No `xul.dll`, `mozglue.dll`, `nss3.dll`, `gkcodecs.dll`, or `omni.ja`.
- No XPCOM / `nsISupports` / `XRE_main` / `XPCOMGlueStartup`.
- No SpiderMonkey / `JSContext` / `jsval`.
- No C++ shim.
- No C++ JavaScript engine. Optional source-built **LLVM 24** `LLVM-C` native JIT backend for `Gp.Js` is approved (`docs/adr/0004-llvm-24-optional-jit-backend.md`, `docs/LLVM-JIT.md`); it does not replace Pascal `Gp.Js`, does not link Gecko/SpiderMonkey, and pure-Pascal interpreter remains correctness fallback.
- No requirement to build the Firefox tree in `firefox/`.
- `firefox/` is upstream source reference and is ignored by this repo (`.gitignore`).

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
└─ firefox/         upstream Gecko source checkout (ignored)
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
