# GeckoPas plan — small executable steps

This plan supersedes any earlier Gecko-embedding plan. **GeckoPas is Delphi-native.** Firefox Gecko is source reference only. See `SCOPE.md`, `ARCHITECTURE.md`, `BORROWING.md`, `STYLE.md`, `DELPHI-FEATURES.md`. **MPL-2.0.** Current: Phase 0 + initial Phase 1 executed; `GeckoPas.dpk`, `Gp.Base`, `Gp.Utf8`, `Gp.Utf16`, `Gp.TextEncoding`, `Gp.Types`, `Gp.Collections`, `Gp.Url`, `Gp.Html.Tokenizer`, `Gp.Html.Entities`, `Gp.Html.TreeBuilder`, `CompilerFeatures`, `GpBaseTests`, `GpTextEncodingTests`, `GpCollectionsTests`, `GpUrlTests`, `GpHtmlTokenizerTests`, `GpHtmlEntitiesTests`, `GpHtmlTreeBuilderTests`, `Gp.Dom`, `GpDomTests`, `Gp.Css`, `GpCssTests`, `Gp.Style`, `GpStyleTests`; **Win64 dcc64 37.0 verified**. See `docs/PROGRESS.md`. `Gp.Css` = CSS Syntax 3 tokenizer + stylesheet parser + selector matching + staged `getComputedStyle` subset; `Gp.Style` = computed style on `Gp.Css` (staged property subset + inheritance + `inherit`/`initial`/`unset`/`revert` + `var()`); no full cascade/CSSOM/layout/paint/JS yet.

## Rules for every step

- **Small:** one artifact + one test.
- **Verify before next:** don't claim done without output.
- **No Gecko runtime:** no `xul.dll`, `XPCOM`, `SpiderMonkey`, C++ shim, `firefox/` linkage. Optional LLVM 24 JIT uses source-built `LLVM-C`, not Gecko and not a C++ shim.
- **No edits to `firefox/`.**
- **Modern Delphi Win64:** `docs/STYLE.md`; feature probes first.
- **License:** **MPL-2.0** (`LICENSE`, `NOTICE`, `LICENSES.md`, ADR-0003); preserve notices.
- **Honesty:** unsupported = not supported.

---

## Phase 0 — skeleton + compiler reality

1. **Create repo skeleton.** `README`, `AGENTS`, `docs/`, `src/`, `packages/`, `tests/`, `samples/`, `tools/`, `webidl/`, `resources/`, `firefox/` ignored.  
   **Verify:** empty dirs tracked via `.gitkeep`; `git status`.
2. **Pin toolchain.** `dcc64`, Delphi version, Windows SDK; Win64.  
   **Verify:** `dcc64 -V`; `docs/DELPHI-FEATURES.md`.
3. **Compiler probes.** `tests/CompilerFeatures`. inline vars, multiline strings, managed records, `[weak]`, `for-in`, `inline`, generics, anonymous, record helpers, `UTF8String`, `AnsiString(CodePage)`, `class operator`, `class constructor`, `TValue`, `TCustomAttribute`, `TThread.Queue`.  
   **Verify:** Win64 builds; feature matrix filled; **no Gecko**.
4. **Project skeleton.** `packages/GeckoPas.dpk`, `packages/GeckoPas.dproj`, `src/Gp.Base`, `tests/Gp.Base`; no code yet or trivial `Gp.Base`.  
   **Verify:** empty package compiles on Win64; no `firefox/` dependency.
5. **Style + scope lock.** `docs/STYLE.md`, `docs/SCOPE.md`, `AGENTS.md`, `.editorconfig`, `.gitattributes`, `.gitignore`.  
   **Verify:** no `with/goto`, no C++/XPCOM/SpiderMonkey references in `src/`, `packages/`, `tests/`.
6. **License policy.** `docs/LICENSES.md`; no copied code yet; no `NOTICE` falsely populated.  
   **Verify:** no unlicensed copies.

---

## Phase 1 — `Gp.Base` + modern Pascal core

7. `TGpResult<T,E>`, `TGpOption<T>`, `TGpStatus`, `TGpError`, `Gp.Try*`.  
   **Verify:** tests.
8. `TGpUtf8`, `TGpUtf16`, `TGpTextEncoding`, `TGpUnicode`, strict/replacement, UTF-8/UTF-16, `AnsiString(CodePage)`.  
   **Verify:** encoding tests; no silent casts.
9. `TGpSpan`, `TGpReadOnlySpan`, `TGpUtf8Span`, `TGpUtf16Span`, `TGpBytes`, `TGpStringSpan`.  
   **Verify:** bounds; no owning raw memory.
10. `TGpList`, `TGpHashMap`, `TGpOrderedMap`, `TGpSet`, `TGpStack`, `TGpQueue`, `TGpDeque`, `TGpRing`, `TGpTree`, `TGpArena`, `TGpPool`, `TGpEnumerator`.  
    **Verify:** `for-in`, generic tests, leak tests.
11. **Intrinsic helpers.** `Gp.Types`, `TStringHelper`, `TArrayHelper`, `TGpIntegerHelper`, `TGpDoubleHelper`, `TGpBooleanHelper`, `TGpPointerHelper`, `TGpGuidHelper`, `TGpTBytesHelper`.  
    **Verify:** pure tests; no built-in conflicts.
12. **Ownership.** `TGpOwned`, `TGpShared`, `TGpWeak`, `[weak]`, `TGpSubscription`, `TGpSignal`, `try/finally`.  
    **Verify:** cycle test; no `FreeOnTerminate`; no `Synchronize` in `Finalize`.
13. **Async.** `TGpPromise`, `TGpAsync`, `TGpTask`, `TGpCancellation`, event queues, `TThread.Queue`.  
    **Verify:** no exceptions across boundary; cancellation; shutdown.
14. **Records.** `TGpSize`, `TGpPoint`, `TGpRect`, `TGpRectF`, `TGpInsets`, `TGpLength`, `TGpMatrix`, `TGpColor`, `TGpRgba`, `TGpVector*`, `class operator`, managed.  
    **Verify:** math tests; `for-in` unaffected; no raw move.
15. **No-Gecko check.** `dumpbin /dependents`, search `xul`, `XPCOM`, `nsI`, `JSContext`, `JSObject`, `jsval`, `XRE`, `SpiderMonkey`.  
    **Verify:** none.

---

## Phase 2 — URL + bytes + networking

16. `TGpUrl` record + `TGpUrlParts`, `Parse`, `Serialize`, `Resolve`, `Origin`, `Scheme`, `Host`, `Port`, `Path`, `Query`, `Fragment`, percent rules, `data:`, `file:`, `about:`.  
    **Verify:** WHATWG URL tests as data; no `nsIURI`.
17. `TGpMimeType`, `TGpContentType`, `TGpCharset`, MIME sniffing.  
    **Verify:** tests.
18. `TGpStream`, `TGpByteReader`, `TGpByteWriter`, `TGpAsyncStream`, incremental decoding.  
    **Verify:** chunked; split UTF-8; huge.
19. `Gp.Net`: `TGpHttpClient`, `TGpRequest`, `TGpResponse`, `TGpHeaders`, `TGpCookieJar`, `TGpCache`, redirects, timeout, cancellation.  
    **Verify:** local server; `data:`; `file:`; `http`; `https`. **Not Gecko netwerk.**
20. `TGpLoader`, `TGpResource`, cancellation, error mapping, safe `file:`.  
    **Verify:** parallel; cancellation; no hangs.

---

## Phase 3 — HTML5 + DOM

21. `TGpHtmlTokenizer`, `TGpHtmlToken`, `TGpHtmlTokenKind`; `for-in`. Reference `firefox/parser/html`.  
    **Verify:** tokenizer tests.
22. `Gp.HtmlEntities`. Reference `nsHtml5NamedCharacters*`.  
    **Verify:** entity tests.
23. `TGpHtmlTreeBuilder`. Reference `nsHtml5TreeBuilder`.  
    **Verify:** html5lib/WPT data; no Gecko.
24. Fragment parsing. `innerHTML`, `outerHTML`, `insertAdjacentHTML`, `<template>`.  
    **Verify:** fragment tests.
25. DOM core. `TGpNode`, `TGpDocument`, `TGpDocumentFragment`, `TGpElement`, `TGpText`, `TGpComment`, `TGpCData`, `TGpDocumentType`, `TGpAttr`, `TGpNamedNodeMap`, `TGpNodeList`, `TGpHTMLCollection`, `TGpShadowRoot`.  
    **Verify:** tree tests; `for-in`; `querySelector`; `matches`; `closest`.
26. `TGpDom`, `TGpHTMLDocument`, `TGpHTMLElement`, `TGpHTMLInputElement`, etc. WebIDL-shaped Pascal; no `nsI*`.  
    **Verify:** compile samples; no Gecko.
27. Mutation + invalidation. `append`, `remove`, `replace`, `setAttribute`, `textContent`, `innerHTML`, `MutationObserver`, `MutationRecord`.  
    **Verify:** no stale caches; mutation during `for-in` policy.
28. `TGpEvent`, `TGpEventTarget`, `TGpEventListener`, capture/bubble, `once`, `passive`, `signal`, `AbortController`, `CustomEvent`, `MouseEvent`, `KeyboardEvent`, `InputEvent`, `PointerEvent`, `WheelEvent`, `FocusEvent`, `LoadEvent`, `ProgressEvent`, `SubmitEvent`, etc.  
    **Verify:** order; `preventDefault`; `stop*`; `[weak]`; anonymous methods; no leaks.
29. CSSOM hooks. `style`, `classList`, `dataset`, `document.styleSheets`, `CSSStyleSheet`, `CSSRuleList`, `CSSStyleDeclaration`, `getComputedStyle`.  
    **Verify:** read/write + invalidation.

---

## Phase 4 — CSS

30. `TGpCssTokenizer`, `TGpCssParser`, CSSOM; recover from garbage; `@import`, `@media`, `@supports`, `@font-face`, `@keyframes`, `@layer`, `@container`, `@property`.  
    **Verify:** CSS syntax tests. Reference `firefox/layout/style` + `firefox/servo`.
31. Selectors. type/class/id/attr/`:nth-*`/`:not`/`:is`/`:where`/`:has`/`:root`/`:empty`/`:checked`/`:hover`/`:focus`/`::before`/`::after`/etc.  
    **Verify:** selector tests; specificity; `for-in`.
32. Cascade + inheritance. origins, `!important`, layers, `unset`, `initial`, `inherit`, `revert`, `var()`, custom props, `all`, `@scope`.  
    **Verify:** computed style tests. Reference `firefox/servo/components/style`.
33. Properties subset. `display`, `position`, `float`, `clear`, `overflow`, `visibility`, `z-index`, `box-sizing`, `width/height`, `min/max`, `margin`, `padding`, `border`, `background`, `color`, `opacity`, `transform`, `contain`, `content`, `counter`, `list-style`, `vertical-align`, `line-height`, `white-space`, `word-break`, `font-*`, `text-*`, `letter-spacing`, `word-spacing`, `direction`, `writing-mode`.  
    **Verify:** parser + computed matrix; unsupported→non-support.
34. `@supports` + `@media`. `CSS.supports`.  
    **Verify:** reports actual implemented support.
35. Modern CSS staged. flex→grid→container→anchor→multi-column→nesting→`@layer`→`@starting-style`. **No pretending.**  
    **Verify:** tests; `@supports`.

---

## Phase 5 — Layout + text + render

36. `TGpStyledTree`, `TGpBox`, `TGpBlockBox`, `TGpInlineBox`, `TGpInlineText`, `TGpLineBox`, `TGpReplacedBox`, `TGpTableBox`, `TGpFlexBox`, `TGpGridBox`, `TGpAbsoluteBox`, `TGpFixedBox`, `TGpFloatBox`, `TGpRootBox`, anonymous boxes.  
    **Verify:** styled→box tests. Reference `firefox/layout`.
37. MVP layout. normal block, inline, `<br>`, `<img>`, `<a>`, `<p>`, headings, lists, basic table, `position`, `overflow`, scroll, `z-index`, `float`.  
    **Verify:** layout reftests; `firefox/layout/reftests` data; no Gecko rendering.
38. Text. Unicode, grapheme, line breaking, `TGpFont`, `TGpFontFamily`, `TGpGlyph`, `TGpGlyphRun`, `TGpTextRun`, `@font-face`, fallback. Reference `firefox/gfx/harfbuzz`, `gfx/freetype2`. **Not linked.**  
    **Verify:** font/line tests; no external shaping DLL for MVP.
39. `TGpDisplayList`, `TGpRender`, `TGpPaint`, stacking, backgrounds, borders, text, images, shadows, clips, opacity, transforms, caret, selection, scrollbars.  
    **Verify:** display-list snapshot. Reference `firefox/layout/painting` + `firefox/gfx`.
40. `TGpCanvas`, `TGpBitmap`, `TGpRendererSoft`, `TGpRenderTarget`, PNG/PPM output.  
    **Verify:** pixel tests; known screenshot; no Gecko pixels.
41. Optional sinks. `TGpRendererVCL`, `TGpRendererFMX`, `TGpRendererDirect2D`, `TGpRendererSkiaDelphi`. **Output only; not engine; not Gecko.**  
    **Verify:** same display list.

---

## Phase 6 — `Gp.Js` Pascal ECMAScript

42. No SpiderMonkey/Gecko JS. `Gp.Js`. No-JS MVP allowed but boundary stable. Optional source-built LLVM 24 `LLVM-C` JIT backend is allowed under ADR-0004; it is not an external JS engine and pure-Pascal interpreter remains fallback.
    **Verify:** no external JS DLL; no SpiderMonkey/V8/JavaScriptCore/Gecko linkage; optional `LLVM-C.dll` version/license inventory.
43. `TGpJsLexer`, `TGpJsParser`, `TGpJsAst`, `TGpJsSpan`, ASI, strict, modules, template strings, regex parse, numeric forms.  
    **Verify:** parser tests. Reference `firefox/js/src`.
44. `TGpJsValue`, `TGpJsObject`, `TGpJsFunction`, `TGpJsRealm`, `TGpJsEnvironment`, `TGpJsScope`, `undefined/null/boolean/number/string/object/symbol/bigint`.  
    **Verify:** language tests.
45. `TGpJsPromise`, `Promise`, microtasks, `async/await`, timers, `queueMicrotask`, `requestAnimationFrame`.  
    **Verify:** job ordering.
46. `TGpJsDom`, WebIDL-shaped bindings, `document`, `window`, `navigator`, `location`, `history`, `event`, `addEventListener`, `classList`, `style`, `fetch`, `FormData`, `URL`, `URLSearchParams`, `TextEncoder`, `TextDecoder`, `MutationObserver`, `customElements`.  
    **Verify:** JS→DOM→JS; no `jsval`; no `nsXPConnect`.
47. `Gp.JsNative`, `TGpJsExposed`, `TGpJsName`, Pascal→JS→Pascal, `TGpResult`, no exception crossing.  
    **Verify:** native callback + Promise.
48. Conformance staged. test262-style data; Gecko JS tests **data only**.  
    **Verify:** report; no conformance claim.

---

## Phase 7 — Browsing + VCL/FMX

49. `TGpBrowsingContext`, navigation, history, `about:blank`, `data:`, `file:`, `http(s):`, `javascript:` policy, frames/iframes, origins, `target`, `window.open`.  
    **Verify:** navigation tests.
50. Load pipeline. incremental parse; progressive paint; `DOMContentLoaded`, `load`, `readystatechange`, `pageshow`, `pagehide`, `beforeunload`, `unload`.  
    **Verify:** event order; progressive; no blank flash. Reference `nsIWebProgressListener` semantics only.
51. Forms + input. `<form>`, `<input>`, `<textarea>`, `<button>`, `<select>`, `<label>`, constraint validation, `submit`, `input`, `change`, `click`, key/pointer/focus, scroll, resize, IME, clipboard, drag-drop.  
    **Verify:** form/input tests.
52. Scrolling/resize/zoom/DPI. `TGpScroll`, `TGpViewport`, `TGpDpi`, `TGpTransform`, hit testing.  
    **Verify:** pixel tests; resize storms.
53. `TGeckoPasBrowser`. VCL `TCustomControl` + FMX sibling; `Navigate`, `LoadHTML`, `Back`, `Forward`, `Reload`, `Stop`, `EvalJS`, `OnLoad`, `OnDOMReady`, `OnLocationChange`, `OnProgress`, `OnConsole`, `OnError`, `OnNewWindow`, `OnTitleChange`, `OnLinkStatus`. **Not `nsIWebBrowser`.**  
    **Verify:** VCL sample + FMX sample; UI-thread marshaling; no `TThread.Synchronize` in destructor.
54. Optional `TGpBrowserShell`. address bar, tabs, bookmarks, history UI. Not required for engine.

---

## Phase 8 — Conformance + hardening

55. **WPT.** `firefox/testing/web-platform` data against Pascal; JSON output. **No Gecko invocation.**  
    **Verify:** pass rate; regressions.
56. **Reftests.** `firefox/layout/reftests`, `firefox/testing/reftest`.  
    **Verify:** pixel compare; no Gecko.
57. **Security.** same-origin, CORS, CSP, mixed content, safe URL, `javascript:`, `data:`, `file:`, sandbox, `noopener`, `noreferrer`, no XSS via Pascal.  
    **Verify:** security tests.
58. **Performance.** profile parser/style/layout/paint/JS; dirty flags; display cache; `inline` measured; arenas.  
    **Verify:** benchmark; no regression.
59. **Memory.** no leaks; no cycles; shutdown; huge pages; cancellation.  
    **Verify:** leak checker; stress.
60. **Packaging.** Win64; no Gecko files; own resource pack; `NOTICE`; clean-machine.  
    **Verify:** dependency report.

---

## Phase 9 — “almost entirely in Delphi” cleanup

61. **Inventory every non-Pascal dependency.** `xul`, `XPCOM`, `SpiderMonkey`, `ns*`, C++ shim, HarfBuzz, FreeType, Skia, NSS, `System.Net`, `WinINet`, `WinHTTP`, `SChannel`, OS fonts, third-party Delphi, optional source-built LLVM 24 `LLVM-C.dll`, MSVC runtime.
    **Verify:** `docs/DEPENDENCIES.md`; OS + optional Delphi + documented TLS/render sinks + optional source-built LLVM 24 JIT only.
62. **No C++ engine/shim.** no C++ JavaScript engine; no `.cpp/.h` added to GeckoPas; no `.lib/.a/.dll` from `firefox/`; no `GeckoPasShim`. Optional LLVM 24 is built separately from pinned upstream source and called through C `LLVM-C`, not a C++ shim.
    **Verify:** `dumpbin /dependents`; no `xul.dll`, `mozglue.dll`, `nss3.dll`, SpiderMonkey; optional `LLVM-C.dll` version 24 + license + runtime inventory.
63. **Pure-Pascal optional.** TLS, compression, font shaping, image decoders, JS, CSS, HTML, DOM, layout, rendering as separate `Gp.*` packages. **“Almost entirely” ≠ literal zero OS APIs.** Optional LLVM JIT does not replace Pascal `Gp.Js`; interpreter remains.
    **Verify:** ADRs; boundaries.

---

## First 10 commits

1. `docs/SCOPE.md`, `docs/ARCHITECTURE.md`, `docs/BORROWING.md`, `docs/STYLE.md`, `docs/DELPHI-FEATURES.md`, `docs/LICENSES.md`, `docs/PLAN.md`, `AGENTS.md`, `README.md`, dirs.  
2. `.gitignore`, `.gitattributes`, `.editorconfig`, no Gecko changes.  
3. `tests/CompilerFeatures` Win64 probes + results.  
4. `packages/GeckoPas.dpk`, `GeckoPas.dproj`, trivial `Gp.Base`.  
5. `TGpResult`, `TGpOption`, `TGpStatus`, `TGpError`, tests.  
6. `Gp.Utf8`, `Gp.Utf16`, `Gp.TextEncoding`, encoding tests.  
7. `TGpList`, `TGpHashMap`, `TGpEnumerator`, `for-in`, tests.  
8. `[weak]`, `TGpSubscription`, `TGpSignal`, cycle test.  
9. `TGpUrl`, URL tests.  
10. `Gp.Html` tokenizer + entity table + tests.

Each commit: tests green; no Gecko linkage; `git status` clean; honest docs.
