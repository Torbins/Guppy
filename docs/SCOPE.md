# Scope

## Goal

Create a **Delphi-native web engine**, called **Guppy**, written almost entirely in modern Object Pascal.

Core responsibilities, eventually, are Pascal:

- Unicode/string handling.
- URL parsing and serialization.
- HTTP(S) networking, cache, cookies, MIME, resource loading.
- HTML5 tokenizer, tree builder, error recovery, DOM, mutation, events.
- CSS tokenizer/parser, selectors, cascade, computed styles, invalidation.
- Style/layout: block, inline, table, flex/grid staged, positioning, floats, scrolling.
- Text: Unicode, line breaking, shaping, fonts, fallback.
- Paint: display list, stacking, rasterization, rendering.
- JavaScript engine in Pascal, staged from subset to ECMAScript conformance; optional source-built LLVM 24 JIT backend for native code generation only.
- Browsing contexts, navigation, history, input, forms, timers, events.
- VCL/FMX integration as output/input shells, not engine core.

## Borrowing from Firefox Gecko

`C:\dev\Guppy\firefox` is a **reference checkout**. We may borrow:

- ideas, architecture, interfaces shape.
- algorithms, reimplemented in Pascal.
- data tables, reimplemented/imported with license checks.
- tests, copied/adapted with license checks.
- conformance corpora, used as data.

We must **not** use actual Gecko:

- no linking `xul.dll`, `mozglue.dll`, `nss3.dll`, `gkcodecs.dll`, `lgpllibs.dll`.
- no `xul.dll`, `XRE_main`, `XPCOMGlueStartup`, `XRE_GetBootstrap`.
- no `nsI*`, `nsCOMPtr`, `nsAString`, `nsCString`, `nsresult` API surface.
- no SpiderMonkey, `JSContext`, `jsval`, `JSAutoRealm`.
- no `@mozilla.org/embedding/*`.
- no C++ shim around Gecko.
- no `omni.ja` requirement.
- no runtime call into `firefox/`.

## “Almost entirely in Delphi”

Allowed external boundaries, each explicitly documented:

- OS APIs: windows, message loop, files, sockets, TLS provider, fonts, clipboard, drag-drop, IME, printing.
- Optional **Delphi** libraries for rendering (e.g. FMX output, Skia4Delphi as sink) or TLS, clearly outside engine core.
- Proposed optional native rendering boundaries: wgpu-native and HarfBuzz via their C APIs, as described in the [rendering architecture](RENDERING.md).
- OS crypto/TLS provider (e.g. SChannel) initially, isolated; pure-Pascal replacement later.
- Optional **LLVM 24** `LLVM-C` source-built native JIT backend for `Gp.Js`, clearly outside engine semantics; see `docs/adr/0004-llvm-24-optional-jit-backend.md`.
- Not allowed: Gecko runtime, SpiderMonkey, C++ JavaScript engine, C++ shim, “ask Firefox to render.”

## Non-goals for early phases

- Full Firefox-compatible browser shell.
- Full web compatibility on day one.
- Private/internal Gecko APIs.
- Editing `firefox/`.
- Claiming conformance before WPT/reftest runs.
- Building stock Gecko.

## MVP definition (small-step target)

A Win64 Delphi app can:

1. Create `TGuppyBrowser`.
2. `Navigate('about:blank')`, `LoadHTML`, local `file:`, `data:`, `http(s):`.
3. Parse HTML5 into `TGpDom`.
4. Parse CSS + `<style>`, match selectors, compute styles.
5. Layout a safe subset: block, inline, lists, links, images, basic table, `position`, `overflow`, scroll.
6. Paint to `TGpBitmap` with software renderer; show in VCL/FMX.
7. `DOMContentLoaded`, `load`, resize, scroll, click, key input.
8. Evaluate a JavaScript **subset** in `Gp.Js` (no external JS engine); call Pascal; mutate DOM; run timers. Optional LLVM 24 JIT may accelerate `Gp.Js`, but Pascal interpreter remains the correctness fallback.
9. Fire `OnLoad`, `OnDOMReady`, `OnLocationChange`, `OnProgress`, `OnConsole`, `OnError`, `OnTitleChange`.
10. `EvalJS`, `GetHTML`, `SetHTML`, `InsertCSS`, `SaveScreenshot`.
11. Ship with no Gecko runtime files.

## Definition of done per feature

- Pascal unit tests + invalid-input tests.
- Conformance/reftest data where available (WPT, html5lib, CSS, test262-style, layout reftests).
- No Gecko runtime dependency.
- No memory leak / no use-after-free / no weak-reference bug.
- Honest “not implemented” / `@supports` false when unsupported.
- Docs updated; `NOTICE` updated if third-party material added.

## Current status

**MPL-2.0** chosen. Initial skeleton executed: `Guppy.dpk`, `Gp.Base`, `Gp.Url`, `tests/CompilerFeatures`, `tests/Gp.Base`, `tests/Gp.Url`, `tests/Gp.Html`. **Win64 dcc64 37.0 verified:** package compile; `CompilerFeatures PASS`; `GpBaseTests PASS`. **Gp.Html.Tokenizer**, **Gp.Html.Entities**, **Gp.Html.TreeBuilder**, **Gp.Dom** implemented; **no full DOM mutation/events, CSS/layout/paint/network/JS** implemented or conformance-tested. No Gecko runtime linked.
