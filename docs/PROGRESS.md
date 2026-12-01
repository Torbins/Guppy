# Current progress

## Completed

- **Phase 0:** Delphi-native scope, no actual Gecko runtime, source-only borrowing, Win64 dcc64 37.0 baseline, `GeckoPas.dpk`, `Gp.*` modules, MPL-2.0 `LICENSE`, `NOTICE`, docs/ADRs, empty dirs.
- **Phase 1 `Gp.Base`:** `Gp.Base` `TGpResult`, `TGpOption`, `TGpStatus`, `TGpError`; `Gp.Utf8`, `Gp.Utf16`, `Gp.TextEncoding`; `Gp.Types`; `Gp.Collections`; `tests/CompilerFeatures`; `GpBaseTests`, `GpTextEncodingTests`, `GpCollectionsTests`.
- **Phase 2 `Gp.Url`:** `Gp.Url` `TGpUrl`, `TGpUrlParts`, `TGpUrlOrigin`, `TGpPercent`, `TGpDataUrl`, `TGpUrlSchemeKind`, `TryParse`, `TryParseAbsolute`, `TryParseReference`, `Parse`, `TryResolve`, `Resolve`, `Origin`, `Serialize`, `RemoveDotSegments`, `DefaultPort`, `SchemeKindFor`, `PercentEncode`, `PercentDecode`, `TryDecodeData`, `data:`/`about:`/`file:`/`mailto:`/`javascript:`/`http(s):`/`ftp:`/`ws(s):`/`blob:`/custom; `GpUrlTests`.
- **`Gp.Html.Tokenizer`:** `Gp.Html.Tokenizer` `TGpHtmlTokenizer`, `TGpHtmlToken`, `TGpHtmlAttribute`, `TGpHtmlTokenKind`, managed records, `for-in`, start/end tags, text, comments, doctype, CDATA, processing instructions, EOF, attribute parsing; `GpHtmlTokenizerTests`.
- **`Gp.Html.Entities`:** `Gp.Html.Entities` `TGpHtmlEntities`, `TGpHtmlEntity`, `TGpHtmlEntityContext`, common named entities, numeric decimal/hex, no-semicolon + attribute rules, `U+FFFD`, Windows-1252 numeric remapping; `GpHtmlEntitiesTests`.
- **`Gp.Html.TreeBuilder`:** `Gp.Html.TreeBuilder` `TGpHtmlTreeBuilder`, `TGpHtmlNode`, `TGpHtmlNodeKind`, `TGpHtmlNodeEnumerator`, simple tree building, void elements, self-closing, mismatched-tag tolerance, entity decoding, attribute preservation, `for-in`, `TextContent`, `AppendChild`, `RemoveChild`, `Clear`, `FindAttribute`, `HasAttribute`, `FirstChild`, `LastChild`, `Child[]`; `GpHtmlTreeBuilderTests`.
- **`Gp.Dom`:** `Gp.Dom` `TGpDom`, `TGpDocument`, `TGpElement`, `TGpText`, `TGpComment`, `TGpDocumentType`, `TGpDocumentFragment`, `TGpNode`, `TGpAttr`, `TGpNodeList`, `TGpElementList`, `TGpNodeListEnumerator`; `TGpDocument.Parse/FromHtml/FromNode`, `GetElementById`, `QuerySelector`, `QuerySelectorAll`, `GetElementsByTagName`, `GetElementsByClassName`, `Matches`, `CreateElement`, `CreateTextNode`, `CreateComment`, `CreateDocumentFragment`, `GetAttribute`, `SetAttribute`, `RemoveAttribute`, `ClassList`, `HasClass`, `Clone`, `for-in`; selector subset `*`, tag, `#id`, `.class`, `[attr]`, `[attr=value]`, `~=`, `|=`, `^=`, `$=`, `*=`, `A B`, `A > B`, `A,B`; `GpDomTests`.
- **`Gp.Css`:** `Gp.Css` `TGpCss`, `TGpCssTokenizer`, `TGpCssToken`, `TGpCssTokenKind`, `TGpCssParser`, `TGpCssStyleSheet`, `TGpCssRule`, `TGpCssStyleRule`, `TGpCssAtRule`, `TGpCssRuleList`, `TGpCssDeclaration`, `TGpCssDeclarationList`, `TGpCssSpecificity`, `TGpCssCombinator`, `TGpCssSimpleSelectorKind`, `TGpCssAttrOp`, `TGpCssSimpleSelector`, `TGpCssCompoundSelector`, `TGpCssComplexSelector`, `TGpCssSelectorList`, `TGpCssComputedStyle`; CSS Syntax Level 3 tokenizer (escapes, strings, urls, numbers, comments, CDO/CDC, EOF, input preprocessing, error recovery); stylesheet parsing (style rules, `@`-rules incl. nested rules + declarations, `!important`, custom props, garbage recovery); selector parsing + matching against `Gp.Dom` (type/universal/id/class/attr ops + case flag, combinators ` ` `>` `+` `~`, comma groups, structural pseudo-classes `:root :empty :first/last/only-child :first/last/only-of-type :nth-*(An+B)`, `:not/:is/:where`, invalid→no match; pseudo-elements + dynamic pseudo-classes not staged); `TGpCssSpecificity` + ordering; `TGpCss.GetComputedStyle` staged cascade subset (author sheets + inline `style`, `!important`, specificity, source order, inline precedence; no inheritance/initial-unset-inherit-revert/`var()`/layers/origins-reversal/UA sheet/at-rule-context/name normalization); `GpCssTests`.

- **`Gp.Style`:** `Gp.Style` `TGpStyle`, `TGpComputedStyle`, `TGpStyledProperty`, `TGpStylePropInfo`; computed style on top of `Gp.Css`; staged property subset (inherited vs not); initial values; inheritance; `inherit`/`initial`/`unset`/`revert`; `var(--x, fallback)` custom-property resolution (chained, depth-capped, custom props inherited, invalid→fallback/unset); unknown props passthrough; `GpStyleTests`. Not full CSS; `revert` staged→`unset`, no `revert-layer`, no `@media`/`@supports` in cascade, no shorthand expansion/normalization, no `@scope`, no origin/layer reversal.

- **`Gp.Events`:** `Gp.Events` `TGpEvent`, `TGpCustomEvent`, `TGpEventTarget`, `TGpEventListener`, `TGpEventPhase`, `AddEventListener`/`RemoveEventListener`/`DispatchEvent`; dispatch capture→at-target→bubble; `once`, `capture`, `passive`, `preventDefault`, `stopPropagation`, `stopImmediatePropagation`, `CustomEvent`; listeners non-owning `reference to procedure`, no exception across dispatch, duplicate ignore; `TGpNode` inherits `TGpEventTarget`, `ParentEventTarget`→`Parent`. `GpDomEventTests`. `signal`/`AbortController` staged: `TGpAbortController`, `TGpAbortSignal`, `AddEventListener(..., ASignal)`; abort removes listener + fires `abort`; already-aborted not added; `GpAbortControllerTests`. `passive` enforcement staged (passive `preventDefault` ignored). Not staged: `composedPath`, shadow DOM, `relatedTarget`. Added `Gp.Events` to `GeckoPas.dpk`.
- **`Gp.Dom` mutation:** `InsertBefore`, `ReplaceChild`, `Remove`, `ReplaceWith`, `Append`, `Prepend`, `InsertAdjacentHTML`, `TextContent` setter, `InnerHTML` get/set, `OuterHTML`, `Data` setter, re-parenting, void-element HTML serialization + escaping; `for-in` snapshot. `GpDomMutationTests`.

- **`Gp.Dom` mutation observation (Phase 3 step 27):** `TGpMutationObserver`, `TGpMutationRecord`, `TGpMutationObserverInit`, `TGpMutationType`, `TGpMutationCallback`; observe/disconnect; `childList`, `attributes`, `characterData`, `subtree`, `attributeFilter`, `attributeOldValue`, `characterDataOldValue`; hooks on `AppendChild`/`InsertBefore`/`RemoveChild`/`ReplaceChild`, `SetAttribute`/`RemoveAttribute`, `Data` setter; re-parenting emits removal+insertion; freed observed targets unregister. **Staged:** synchronous delivery per primitive mutation (no microtask/batching); `Clear` not instrumented (frees children); removal records reference detached not-freed nodes; no `takeRecords`. `GpDomMutationObserverTests`.

- **`Gp.Css` `@supports` + `@media`:** `TGpCss.Supports`, `IsSupportedProperty`, `TGpMediaContext`, `TGpCss.MediaMatches`. `@supports` conditions (`(prop:value)`, `not`, `and`, `or`, `selector(...)`, nested groups, known-property list + custom `--x`, staged non-empty-value); `@media` (media type, `all`,`screen`,`print`, `not`, `only`, `and`, comma list, `(min/max-width)`, `(min/max-height)`, `(width)`, `(height)`, `(orientation)`, `(color-scheme)`/`(prefers-color-scheme)`, `(prefers-reduced-motion)`, `(hover)`, `(pointer)`, px/em/rem lengths); garbage→no-match. **Staged subset:** no full value grammar, no `@layer`, no `CSS.supports` DOM hook, `@media`/`@supports` not yet fed into `Gp.Style` cascade. `GpCssAtRuleTests`.

- **`@supports`/`@media`/`@layer`-in-cascade:** `TGpCss.GetComputedStyle` now `TGpCss.GetComputedStyleCtx(E, sheets, mediaContext)` (2-arg keeps default `screen` 1024×768 landscape/light); nested style rules inside `@supports` (when `Supports(prelude)`), `@media` (when `MediaMatches(prelude, ctx)`), and `@layer` (nested included in order) are flattened into the cascade preserving source order; other at-rules not evaluated. **No `@layer` priority** staged. `GpCssCascadeTests`.

## Verified

- **Win64 dcc64 37.0.**
- Package `GeckoPas.dpk` builds.
- `CompilerFeatures PASS`, `GpBaseTests PASS`, `GpTextEncodingTests PASS`, `GpCollectionsTests PASS`, `GpUrlTests PASS`, `GpHtmlTokenizerTests PASS`, `GpHtmlEntitiesTests PASS`, `GpHtmlTreeBuilderTests PASS`, `GpDomTests PASS`, `GpDomMutationTests PASS`, `GpDomEventTests PASS`, `GpAbortControllerTests PASS`, `GpPassiveTests PASS`, `GpDomMutationObserverTests PASS`, `GpCssTests PASS`, `GpCssAtRuleTests PASS`, `GpCssCascadeTests PASS`, `GpStyleTests PASS`.
- No `xul.dll`, no XPCOM, no SpiderMonkey, no C++ shim, no `firefox/` modification, no Gecko linkage.

## Not yet done

- `Gp.Html.TreeBuilder` is not full HTML5 tree construction; no raw-text `<script>`/`<style>`, no `<template>`, no implied `<html>`/`<head>`/`<body>`, no table foster parenting, no full formatting reconstruction, no foreign content.
- No full `Gp.Dom` mutation/events; no layout, no paint, no `Gp.Render`, no `Gp.Js`, no `Gp.Net`, no `Gp.Web`, no `TGeckoPasBrowser`.
- `Gp.Css` is tokenizer/parser + selector matching + a **staged** `getComputedStyle` subset; `Gp.Style` adds a staged property subset + inheritance + `inherit`/`initial`/`unset`/`revert` + `var()` on top; not full CSS: no origin/layer reversal, UA stylesheet, CSS nesting, dynamic pseudo-classes (`:hover` etc.), `:has`, pseudo-elements, namespaces, shorthand expansion, property normalization, CSSOM mutation, `revert-layer`, `@scope`.
- No WPT/reftest run; no standards conformance claim.

## Continue from here

1. `git pull` not needed; use this repo state.
2. Build package: `dcc64 -B GeckoPas.dpk` in `packages/`.
3. Next small step (after `Gp.Css` + `Gp.Style`): complete `Gp.Dom` mutation/events, or `@media`/`@supports` + full selectors in `Gp.Css`, or fuller cascade (origins/layers/`revert-layer`/`@scope`) + shorthand expansion in `Gp.Style`, or start `Gp.Layout`.
4. Add tests under `tests/`, commit one step.
5. Keep `firefox/` read-only reference only.

See `docs/PLAN.md`; `docs/BORROWING.md`.

