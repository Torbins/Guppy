# Architecture

## Principles

1. **Pascal core.** Engine logic is Object Pascal. No Gecko/SpiderMonkey/C++ runtime. Optional source-built LLVM 24 `LLVM-C` is a native JIT backend only, not a C++ engine or shim; see ADR-0004.
2. **Reference-only Gecko.** `firefox/` is read-only reference. No linkage.
3. **Renderer-agnostic core.** Layout produces a display list; renderers consume it. VCL/FMX/OS are shells.
4. **Explicit ownership.** No cycles; `[weak]` backrefs; no hidden `Free`.
5. **DOM-thread rule.** Core is single-threaded first; later workers never mutate DOM off the main thread.
6. **Async boundary.** `TGpResult`, `TGpOption`, `TGpPromise`, `TGpAsync`, cancellation; no exceptions across threads/callbacks.
7. **No pretend conformance.** Unsupported features fail `@supports`, parse fallback, or documented non-support.

## Modules

```
Gp.Base ......... strings, encodings, results, collections, spans, arena, tasks, subscriptions
Gp.Url .......... URL, origin, MIME, data URLs, IDNA later
Gp.Net .......... HTTP(S), headers, cookies, cache, streams, loader, cancellation
Gp.Loader ....... TGpLoader/TGpResource, file: policy, parallel loads, error mapping
Gp.Html ......... HTML5 tokenizer, tree builder, entities, fragments, templates
Gp.Dom .......... DOM tree, attributes, collections, query, events, mutation, CSSOM hooks
Gp.Css .......... CSS syntax, values, selectors, cascade, custom props, media/supports, animations
Gp.Style ........ styled tree, inheritance, computed/used style, invalidation
Gp.Layout ....... box tree, block/inline/table/flex/grid staged, floats, positioning, scrolling
Gp.Text ......... Unicode, bidi, line breaking, shaping, fonts, @font-face, glyph runs
Gp.Paint ........ display list, stacking, backgrounds, borders, clipping, transforms, selection
Gp.Render ....... TGpCanvas, TGpBitmap, software renderer, optional sinks
Gp.Js ........... Pascal ECMAScript engine, realm, objects, promises, jobs, DOM binding, natives; optional LLVM 24 JIT backend
Gp.Web .......... BrowsingContext, navigation, history, forms, input, timers, events, sandbox
Gp.Ui ........... VCL/FMX TGuppyBrowser, event marshaling, input, screenshot
```

## Pipeline

```
bytes → charset decode → HTML tokenizer → tree builder → DOM
DOM + CSS → selector match → cascade → computed style
DOM + style + viewport → box tree → layout
box tree + text/fonts + images → display list
display list → TGpRenderer → TGpBitmap → VCL/FMX/OS target
JS runs at documented times → mutates DOM → invalidates style/layout/paint
events → JS + Pascal listeners → anonymous methods → queued delivery
```

## Modern Delphi shape

- `record` + `class operator` for `TGpUrl`, `TGpLength`, `TGpSize`, `TGpPoint`, `TGpRect`, `TGpRectF`, `TGpMatrix`, `TGpColor`, `TGpRgba`, `TGpSpan`, `TGpResult`, `TGpOption`, `TGpCssValue`, `TGpJsValue`.
- managed records (`Initialize`, `Finalize`, `Assign`, `Copy` where supported; verify compiler).
- `TGpList<T>`, `TGpHashMap<K,V>`, `TGpOrderedMap`, `TGpSet<T>`, `TGpTree<T>`, `TGpArena<T>`, `TGpPool<T>`, `TGpResult<T,E>`, `TGpPromise<T>`, `TGpSignal`.
- `GetEnumerator` + `for-in` on DOM lists, CSS rules, token streams, render tree, attributes, class lists.
- `reference to procedure/function`, `TProc`, `TFunc`, cancellation, `[weak]`.
- `TStringHelper`, intrinsic-type helpers in `Gp.Types`, `TArray`, verified `System.Generics.Collections.TArray` static helpers.
- inline vars, `for var`, inline `const`, `inline;`, scoped helpers.
- `class constructor`, `class destructor`, `class operator`, `class var`, `strict`, `sealed`, `abstract`, `final`.
- `TCustomAttribute` + RTTI for WebIDL/JS exposure later, optional.
- `TValue` only at JS/DOM boundaries; POD records inside hot paths.
- `TThread`, `TTask`, `TThread.Queue`, `TMonitor`, `TInterlocked`, `System.SyncObjs`, `System.Threading` only after core correctness; UI marshaling explicit.

See `docs/STYLE.md` and `docs/DELPHI-FEATURES.md`.

## Rendering

The proposed [GPU rendering architecture](RENDERING.md) and [implementation plan](RENDERING-PLAN.md) cover shared HarfBuzz shaping, Delphi scene preparation and tiled WGSL compute via wgpu-native.

`TGpRenderer` interface. First renderer: **`TGpRendererSoft`** to `TGpBitmap`. VCL/FMX `TGuppyBrowser` blits output. Optional Direct2D/FMX/Skia4Delphi are **sinks**, not engine replacements. No Gecko rendering. No screenshot-comparison against Gecko inside engine tests except offline reference data.

## JavaScript

`Gp.Js` is a separate engine boundary. Start no-JS, then subset, then conformance. DOM binding is WebIDL-shaped Pascal generated/checked manually; **not** `nsXPConnect`, **not** SpiderMonkey. `Promise`, `async`, `await`, microtasks, timers, `requestAnimationFrame`, native Pascal callbacks staged.

JavaScript semantics, object model, GC, exceptions, safe points, and DOM bindings remain Pascal `Gp.Js` responsibilities. An optional `TGpJsLlvmJit` backend may lower already-validated Pascal bytecode/own IR to **source-built LLVM 24** LLVM IR and use ORC `LLJIT` through `llvm-c`/`LLVM-C.dll`; it calls stable `cdecl` Pascal runtime helpers, returns `TGpResult`, does not throw across native boundaries, and never replaces `Gp.Js`. Pure-Pascal interpreter remains available as correctness oracle/fallback. See `docs/adr/0004-llvm-24-optional-jit-backend.md`.

## Networking

`Gp.Net` abstracts `TGpHttpClient`. Initial implementation may use Delphi RTL/OS APIs; **Gecko `netwerk` is reference only**. TLS provider isolated; no `nss3.dll`. CORS/CSP/origin policy in `Gp.Web`, not in renderer.

## Firefox reference map

See `docs/BORROWING.md`. Key reference dirs in `firefox/`: `parser/html`, `parser/htmlparser`, `parser/xml`, `dom`, `layout`, `servo`, `gfx`, `netwerk`, `uriloader`, `js`, `security`, `modules`, `testing/web-platform`, `layout/reftests`.
