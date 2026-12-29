# WebIDL → Delphi mapping (PLAN step 26.a/26.d, hand-written)

All HTML element `.webidl` files are copied **unmodified** from the Firefox
checkout `firefox/dom/webidl` @ `46b47ff24af5662c33b8651a14f683c6eb03b1f6`
(MPL-2.0 headers preserved in each file; see `NOTICE`). Collection
interfaces (`HTMLAllCollection`, `HTMLCollection`,
`HTMLFormControlsCollection`, `HTMLOptionsCollection`) are not imported —
they are not elements. The files are reference data only; nothing is
generated from them at build time (this hand-written mapping is the 26.a
deliverable; a generator can replace it later). No Gecko code is linked;
the Pascal classes below are original Guppy implementations.

**Presence completeness (26.f):** every attribute/method declared in the
imported WebIDL files exists on its Delphi class — `GpWebIdlConformanceTests`
enforces this by parsing the files at runtime and checking RTTI presence
(absence is an error; there is no implemented/staged member classification).
Where a member has no real behavior yet it is a stub returning a default
(nil/`''`/`False`/0/empty collection); the table's last column therefore
describes *behavior* gaps, not missing members. Name exceptions: WebIDL
`name` attributes are satisfied by the inherited tag-name property
(semantics staged), slot `assign` is `AssignSlotNodes`, input `getStep` is
`GetStepAsDouble`, and select/datalist `options` is the `Options()` function.

**Stub register (PLAN 64.h):** every behavior-less body in `src/` is listed
in `tools/stub-baseline.txt` with a named owner (plan step, W step, or
`COVERAGE.md` deferred group); `tools/check-stubs.ps1` fails on unowned
rows, so the "Staged" columns below are the human-readable summary of that
machine-checked register, not a second source of truth. 288 rows remain
(re-measured 2026-12-29; 280 at 64.h plus 8 intentional constant dispatch
methods from 65.l/65.o). Staged subsets without a behavior-less body are
registered in PLAN step 66 (SR rows, checked by
`tools/check-staged-register.ps1`).

**Manifest-driven since W0:** the test now reads `webidl/COVERAGE.md` and
also resolves `includes` of mixins defined inside imported files, skipping
only Gecko-specific members (rule list in `COVERAGE.md`). That surfaced 10
members 26.f had missed, now present: `TGpElement.OffsetParent`/
`OffsetTop`/`OffsetLeft`/`OffsetWidth`/`OffsetHeight` (ElementOffsetAttributes;
nil/0 until layout geometry is exposed, 37/52), `OnTouchStart`/`OnTouchEnd`/
`OnTouchMove`/`OnTouchCancel` (TouchEventHandlers; opaque staged slots until
JS bindings, 46), and `TGpHTMLSelectElement.Item(index)` (implemented: option
at index over the select's option list, nil out of range).

## Layout

- `TGpElement` and the document classes live in `src/Gp.Dom/Gp.Dom.pas`.
- Every `TGpHTML*Element` class lives in `src/Gp.Dom/Gp.Dom.HtmlElements.pas`
  (unit `Gp.Dom.HtmlElements`, interface uses `Gp.Dom`; `Gp.Dom`'s
  implementation uses it for the factory — the same cycle pattern as
  `Gp.Css`). `TGpTemplateElement` stays in `Gp.Dom` (step 24);
  `TGpHTMLTemplateElement` is a type alias for it.
- `TGpElement.CreateForTag(ATagName, ANamespaceURI)` is the single factory
  entry point, used by `TGpDocument.CreateElement`/`CreateElementNS`,
  `TGpNode.Clone`, and the HTML parser. Dispatch itself lives in
  `GpCreateHtmlElementForTag` (`Gp.Dom.HtmlElements`).

## Interface mapping

Reflected-attribute shorthand: **S** = DOMString reflection, **B** =
boolean (presence) reflection, **L** = long/integer reflection,
**U** = URL reflection (serialized URL resolved against the document base
URL, raw value on parse failure, `''` when absent), **E** = enumerated
(sanitized getter). Attributes not listed are staged (see last column).

| WebIDL interface | Delphi class | Factory tag(s) | Implemented reflections | Staged (examples) |
|---|---|---|---|---|
| `Element` (DOM spec, not imported) | `TGpElement` | fallback for foreign/other | `id` S, `className` S (as `ClassNameAttr`), attributes, selectors, shadow/slots | `getElementsByTagNameNS`, namespace validation |
| `HTMLElement` | staged onto `TGpElement` (no separate class — see below) | HTML elements without a specific interface | `title` S, `lang` S, `dir` E, `hidden` B | `translate`, `tabIndex`, `accessKey`, `contentEditable`, `draggable`, `spellcheck`, `dataset` (29.a), `innerText` |
| `HTMLAnchorElement` (+`HTMLHyperlinkElementUtils`) | `TGpHTMLAnchorElement` | `a` | `href` U, `text`, `download` S, `ping` S, `rel` S, `referrerPolicy` S | `coords`, `charset`, `name`, `rev`, `shape`, `relList`, URL components |
| `HTMLAreaElement` | `TGpHTMLAreaElement` | `area` | `href` U, `alt`/`coords`/`shape`/`download`/`ping`/`rel`/`referrerPolicy` S, `noHref` B | `target`, `relList` |
| `HTMLAudioElement` | `TGpHTMLAudioElement` (via `TGpHTMLMediaElement`) | `audio` | media set below | playback, `srcObject`, tracks |
| `HTMLBaseElement` | `TGpHTMLBaseElement` | `base` | `href` S (literal), `target` S | — |
| `HTMLBodyElement` | `TGpHTMLBodyElement` | `body` | `background`/`bgColor`/`text`/`link`/`vLink`/`aLink` S | margins |
| `HTMLBRElement` | `TGpHTMLBRElement` | `br` | `clear` S | editor padding probes |
| `HTMLButtonElement` | `TGpHTMLButtonElement` | `button` | `type` E (default `submit`), `value` S, `disabled` B, `formAction`/`formEnctype`/`formMethod`/`formTarget` S, `formNoValidate` B | `form`, `name`, validity, `labels` |
| `HTMLCanvasElement` | `TGpHTMLCanvasElement` | `canvas` | `width` L (default 300), `height` L (default 150) | 2d/webgl contexts, `toDataURL` |
| `HTMLDataElement` | `TGpHTMLDataElement` | `data` | `value` S | — |
| `HTMLDataListElement` | `TGpHTMLDataListElement` | `datalist` | `options` (live `TGpHTMLCollection` of descendant `option`s) | `HTMLOptionsCollection` type |
| `HTMLDetailsElement` | `TGpHTMLDetailsElement` | `details` | `open` B | `name` exclusivity |
| `HTMLDialogElement` | `TGpHTMLDialogElement` | `dialog` | `open` B, `returnValue` S, `closedBy` S, `show`/`showModal` (open state), `close`/`requestClose` (close + fire non-bubbling `close`) | top layer, close watcher/cancel event |
| `HTMLDirectoryElement` | `TGpHTMLDirectoryElement` | `dir` | `compact` B | — |
| `HTMLDivElement` | `TGpHTMLDivElement` | `div` | `align` S | — |
| `HTMLDListElement` | `TGpHTMLDListElement` | `dl` | `compact` B | — |
| `HTMLEmbedElement` | `TGpHTMLEmbedElement` | `embed` | `src` U, `type`/`width`/`height`/`align` S | `name` |
| `HTMLFieldSetElement` | `TGpHTMLFieldSetElement` | `fieldset` | `disabled` B | `form`, `elements`, `type`, `name` |
| `HTMLFontElement` | `TGpHTMLFontElement` | `font` | shell (Firefox WebIDL declares no attributes) | `color`/`face`/`size` content attributes read via `GetAttribute` |
| `HTMLFormElement` | `TGpHTMLFormElement` | `form` | `action` U, `method` E (default `get`), `enctype`/`encoding` E, `acceptCharset`/`autocomplete`/`target`/`rel` S, `noValidate` B | `elements`, `length`, `submit`/`reset`/`requestSubmit`, `name` |
| `HTMLFrameElement` | `TGpHTMLFrameElement` | `frame` | `src` U, `name` via attribute, `scrolling`/`frameBorder`/`longDesc`/`marginHeight`/`marginWidth` S, `noResize` B | `contentDocument`/`contentWindow` |
| `HTMLFrameSetElement` | `TGpHTMLFrameSetElement` | `frameset` | `cols`/`rows` S | — |
| `HTMLHeadElement` | `TGpHTMLHeadElement` | `head` | shell | — |
| `HTMLHeadingElement` | `TGpHTMLHeadingElement` | `h1`–`h6`, `hgroup` | `align` S | — |
| `HTMLHRElement` | `TGpHTMLHRElement` | `hr` | `align`/`color`/`size`/`width` S, `noShade` B | — |
| `HTMLHtmlElement` | `TGpHTMLHtmlElement` | `html` | `manifest` S | — |
| `HTMLIFrameElement` | `TGpHTMLIFrameElement` | `iframe` | `src` U, `srcdoc`/`name` S, `sandbox`/`allow`/`loading`/`referrerPolicy`/`align`/`scrolling`/`frameBorder`/`longDesc`/`marginHeight`/`marginWidth`/`width`/`height` S, `allowFullscreen` B | `contentDocument`/`contentWindow`, `featurePolicy` |
| `HTMLImageElement` | `TGpHTMLImageElement` | `img` | `src` U, `alt`/`srcset`/`crossOrigin`/`useMap`/`referrerPolicy`/`decoding`/`loading`/`fetchPriority`/`align`/`longDesc`/`sizes`/`lowSrc` S, `isMap` B, `width`/`height` L | `naturalWidth`, `complete`, `currentSrc`, `name` |
| `HTMLInputElement` | `TGpHTMLInputElement` | `input` | `type` E (default/invalid `text`), `value`/`defaultValue` (dirty tracking; `file` reads `''`), `checked`/`defaultChecked` (dirty), `disabled`/`readOnly`/`multiple`/`required` B, `accept`/`alt`/`autocomplete`/`dirname`/`max`/`min`/`pattern`/`placeholder`/`step`/`src`/`align`/`usemap` S, `maxLength`/`minLength` L (-1), `size` L (20), `width`/`height` L, `select`/`setRangeText` (text-like gating), `stepUp`/`stepDown` (number/range) | radio groups, full per-type value sanitization (only `number`/`file` handled), `form`, `files`, `indeterminate`, date-time stepping, validity, `name` |
| `HTMLLabelElement` | `TGpHTMLLabelElement` | `label` | `htmlFor` S (`for` attribute) | `control`, `form` |
| `HTMLLegendElement` | `TGpHTMLLegendElement` | `legend` | `align` S | `form` |
| `HTMLLIElement` | `TGpHTMLLIElement` | `li` | `value` L, `type` S | — |
| `HTMLLinkElement` | `TGpHTMLLinkElement` | `link` | `href` U, `rel`/`media`/`hreflang`/`type`/`referrerPolicy`/`imageSrcset`/`imageSizes`/`fetchPriority`/`charset`/`rev`/`target`/`integrity`/`as`/`crossOrigin` S, `disabled` B | `relList`, `blocking`, `sheet` |
| `HTMLMapElement` | `TGpHTMLMapElement` | `map` | shell (`name` conflicts with `TGpNode.Name`; use `GetAttribute`) | `areas` |
| `HTMLMarqueeElement` | `TGpHTMLMarqueeElement` | `marquee` | shell | animation attrs |
| `HTMLMediaElement` | `TGpHTMLMediaElement` (base of audio/video) | — | `src` U, `crossOrigin`/`preload` S, `loop`/`controls`/`autoplay`/`muted`/`defaultMuted` B | playback state, tracks, `srcObject` |
| `HTMLMenuElement` | `TGpHTMLMenuElement` | `menu` | `type` S, `compact` B | — |
| `HTMLMetaElement` | `TGpHTMLMetaElement` | `meta` | `httpEquiv` S (`http-equiv`), `content`/`media`/`scheme` S | `name` |
| `HTMLMeterElement` | `TGpHTMLMeterElement` | `meter` | `value`/`min`/`max`/`low`/`high`/`optimum` D (spec defaults/clamps staged-light) | `labels` |
| `HTMLModElement` | `TGpHTMLModElement` | `del`, `ins` | `cite` S (literal), `dateTime` S | — |
| `HTMLObjectElement` | `TGpHTMLObjectElement` | `object` | `data` U, `type`/`useMap`/`width`/`height`/`align`/`archive`/`code`/`standby`/`codebase`/`codetype`/`border` S, `declare` B, `hspace`/`vspace` L | `form`, `contentDocument`, validity, `name` |
| `HTMLOListElement` | `TGpHTMLOListElement` | `ol` | `reversed` B, `start` L (default 1), `type` S, `compact` B | — |
| `HTMLOptGroupElement` | `TGpHTMLOptGroupElement` | `optgroup` | `disabled` B, `label` S | `renderedLabel` |
| `HTMLOptionElement` | `TGpHTMLOptionElement` | `option` | `value` S (else text), `text`, `label` S (else text), `selected` (dirty selectedness), `defaultSelected` B, `disabled` B | `index`, `form` |
| `HTMLOutputElement` | `TGpHTMLOutputElement` | `output` | `value` (dirty, else text), `defaultValue` (text content) | `htmlFor`, `form`, `name`, `type`, validity |
| `HTMLParagraphElement` | `TGpHTMLParagraphElement` | `p` | `align` S | — |
| `HTMLParamElement` | `TGpHTMLParamElement` | `param` | `value`/`type`/`valueType` S | `name` |
| `HTMLPictureElement` | `TGpHTMLPictureElement` | `picture` | shell | — |
| `HTMLPreElement` | `TGpHTMLPreElement` | `pre` | `width` L | — |
| `HTMLProgressElement` | `TGpHTMLProgressElement` | `progress` | `value` D, `max` D (default 1), `position` (computed) | `labels` |
| `HTMLQuoteElement` | `TGpHTMLQuoteElement` | `blockquote`, `q` | `cite` S (literal) | — |
| `HTMLScriptElement` | `TGpHTMLScriptElement` | `script` | `src` U, `type`/`charset`/`crossOrigin`/`referrerPolicy`/`fetchPriority`/`event`/`htmlFor`/`integrity` S, `async`/`defer`/`noModule` B, `text` | `blocking`, execution |
| `HTMLSelectElement` | `TGpHTMLSelectElement` | `select` | `value`, `selectedIndex` (first-option default until explicitly set), `multiple`/`required`/`disabled` B, `size` L, `type` read-only (`select-one`/`select-multiple`), `autocomplete` S, `options` (live `TGpHTMLCollection`) | `form`, `selectedOptions`, `length`, validity, `name` |
| `HTMLSelectedContentElement` | `TGpHTMLSelectedContentElement` | `selectedcontent` | shell (parser mirroring from step 23) | live update |
| `HTMLSlotElement` | `TGpHTMLSlotElement` | `slot` | `name` S (as `SlotName`); assignment APIs inherited from `TGpElement` | `assign()` is `AssignSlotNodes` |
| `HTMLSourceElement` | `TGpHTMLSourceElement` | `source` | `src` U, `type`/`srcset`/`sizes`/`media` S, `width`/`height` L | — |
| `HTMLSpanElement` | `TGpHTMLSpanElement` | `span` | shell | — |
| `HTMLStyleElement` | `TGpHTMLStyleElement` | `style` | `media`/`type` S, `disabled` B | `sheet` |
| `HTMLTableElement` | `TGpHTMLTableElement` | `table` | `caption` get/set, `align`/`border`/`frame`/`rules`/`summary`/`width`/`bgColor`/`cellPadding`/`cellSpacing` S, `rows`, `tHead`/`tFoot` (first child section), `deleteCaption`/`deleteTHead`/`deleteTFoot`/`deleteRow` | `tBodies` collection, `create*`/`insertRow` factories |
| `HTMLTableCaptionElement` | `TGpHTMLTableCaptionElement` | `caption` | `align` S | — |
| `HTMLTableCellElement` | `TGpHTMLTableCellElement` | `td`, `th` | `colSpan`/`rowSpan` L (default 1), `headers`/`abbr`/`scope`/`align`/`axis`/`height`/`width`/`char`/`charoff`/`valign`/`bgcolor` S, `noWrap` B | `cellIndex` |
| `HTMLTableColElement` | `TGpHTMLTableColElement` | `col` | `span` L (default 1), `align`/`char`/`charoff`/`valign`/`width` S | — |
| `HTMLTableRowElement` | `TGpHTMLTableRowElement` | `tr` | `align`/`char`/`charoff`/`valign`/`bgcolor` S, `cells` (td/th), `rowIndex`/`sectionRowIndex`, `deleteCell` | `insertCell` |
| `HTMLTableSectionElement` | `TGpHTMLTableSectionElement` | `tbody`, `thead`, `tfoot` | `align`/`char`/`charoff`/`valign` S, `rows`, `deleteRow` | `insertRow` |
| `HTMLTemplateElement` | `TGpHTMLTemplateElement` = alias of `TGpTemplateElement` | `template` | step 24: `content`, clone/serialization | declarative shadow (25.f staged list) |
| `HTMLTextAreaElement` | `TGpHTMLTextAreaElement` | `textarea` | `value`/`defaultValue` (dirty/content), `disabled`/`readOnly`/`required` B, `cols` L (20), `rows` L (2), `maxLength`/`minLength` L (-1), `wrap` E (`soft`/`hard`), `placeholder`/`autocomplete`/`dirname` S, `select`/`setRangeText` | `form`, `name` |
| `HTMLTimeElement` | `TGpHTMLTimeElement` | `time` | `dateTime` S | — |
| `HTMLTitleElement` | `TGpHTMLTitleElement` | `title` | `text` | — |
| `HTMLTrackElement` | `TGpHTMLTrackElement` | `track` | `kind` E (default `subtitles`), `src` U, `srclang`/`label` S, `default` B | `track`, `readyState` |
| `HTMLUListElement` | `TGpHTMLUListElement` | `ul` | `type` S, `compact` B | — |
| `HTMLUnknownElement` | `TGpHTMLUnknownElement` | unknown HTML names (no `-`, not known-plain) | shell | — |
| `HTMLVideoElement` | `TGpHTMLVideoElement` (via media) | `video` | media set + `poster` U, `width`/`height` L | `videoWidth`…, playback |
| `HTMLDocument` | `TGpDocument` | document | `title`/`head`/`body`/`documentElement` (live), `readyState`, `URL`, `baseURI` | collections (`images`…), `styleSheets` (29.d), `cookie`, `domain` |

D = double reflection (invariant `.` formatting; defaults per class as
implemented). Numeric long reflections parse leniently (trim + integer or
the stated default) — spec integer-parsing rules are staged.

## Factory rules

- HTML namespace (`''` for engine-created elements, or the XHTML
  namespace) + known tag → subclass above. Foreign content (SVG/MathML)
  always yields plain `TGpElement`.
- Hyphenated names (custom-element-like) and known plain tags
  (`search`, `acronym`, `applet`, `basefont`, `bgsound`, `big`, `blink`,
  `center`, `command`, `content`, `element`, `isindex`, `keygen`,
  `listing`, `menuitem`, `multicol`, `nextid`, `nobr`, `noembed`,
  `noframes`, `plaintext`, `rb`, `rtc`, `shadow`, `spacer`, `strike`,
  `tt`, `xmp`) → plain `TGpElement` (the `HTMLElement` surrogate).
- Any other HTML name → `TGpHTMLUnknownElement` (including `image`;
  the parser rewrites `<image>` to `<img>` before the factory).
- Clone preserves the class via the same factory; per-instance form
  state (dirty value/checked/selectedness) resets to attributes.

## Why there is no `TGpHTMLElement` class

The engine has one element class (`TGpElement`) for all elements; HTML
elements without a specific interface are already `TGpElement` instances
from the parser and factory. `HTMLElement`-level reflection therefore
lives on `TGpElement` (documented staged mapping), and tag-specific
interfaces subclass `TGpElement` directly (audio/video via
`TGpHTMLMediaElement`). A separate `TGpHTMLElement` layer would force
every HTML element through a second class for no behavioral gain;
revisit if JS bindings (step 46) need the exact prototype chain.

## DOM core (PLAN W1)

The 38 W1 files (Node, Element, Document, CharacterData family, Attr,
collections, ranges, traversal, MutationObserver, DOMException, …) are
imported; `GpWebIdlConformanceTests` checks every web-exposed member,
`GpDomW1Tests` checks the behavior marked "real" below, `GpDomAttrTests`
the Attr model (ADR-0007).

| WebIDL | Delphi type | Real behavior | Staged (presence only) |
|---|---|---|---|
| `Node` | `TGpNode` | `nodeType`/`nodeName` (HTML elements uppercase; `TagName` keeps stored case), `nodeValue` get/set, `baseURI`, `isConnected`, `parentNode`, `getRootNode` (composed), `hasChildNodes`, `cloneNode`, `lookupPrefix`/`lookupNamespaceURI`/`isDefaultNamespace` | `accessibleNode` (AOM deferred) |
| `ParentNode` / `ChildNode` / `NonDocumentTypeChildNode` | `TGpNode` | element children/siblings/count, `replaceChildren`, `before`/`after` (node arrays; string arguments not accepted), existing `append`/`prepend`/`remove`/`replaceWith` | `moveBefore` = `insertBefore` (no state to preserve yet) |
| `Attr` | `TGpAttr` (class, ADR-0007) | all members | — |
| `NamedNodeMap` | `TGpNamedNodeMap` | live; all members | — |
| `CharacterData` | `TGpCharacterData` | data ops (UTF-16 offsets, one mutation record each) | IndexSizeError → no-op; live ranges not adjusted |
| `Text` | `TGpText` | `splitText`, `wholeText` | — |
| `CDATASection` | `TGpCData` | — | derives from CharacterData, not Text (keeps `is TGpText`) |
| `Element` | `TGpElement` | `className` → `ClassNameAttr`, `part`, `slot`, `getAttributeNames`, `toggleAttribute`, `hasAttributes`, Attr-node API, `webkitMatchesSelector`, `getElementsByTagNameNS`, `insertAdjacentElement`/`Text`, `checkVisibility` (connected + no `hidden` ancestor), `setHTMLUnsafe`/`getHTML`, `offsetParent`/`offsetTop`/`offsetLeft`/`offsetWidth`/`offsetHeight` + `getClientRects`/`getBoundingClientRect` (viewport geometry via the 52 hook; 0/nil when the document is not attached to a viewport) | pointer capture/lock, fullscreen, `setHTML` (no-op until the sanitizer, W2 — never the unsafe path), `computedStyleMap` (W5), `customElementRegistry` (W2) |
| `HTMLElement` extras | `TGpElement` | `autofocus`, `tabIndex` (defaults 0 for focusable kinds, else -1) | `focus`/`blur` (51), `attributeStyleMap` (W5) |
| `Document` | `TGpDocument` | `implementation`, `compatMode`, `characterSet`, `contentType`, `doctype`, `documentURI`, `domain` (get; setter stores — relaxation is 57), `dir`, `images`/`embeds`/`plugins`/`links`/`forms`/`scripts`/`anchors`/`applets`/`all` (document-owned, live), body color reflections, `scrollingElement`, `rootElement`, `activeElement` (body), `lastModified`, `getElementsByTagNameNS`, `getElementsByName`, `importNode`, `adoptNode`, `createEvent`, `parseHTMLUnsafe`, `open`/`write`/`writeln`/`close` (outside scripts), `createAttribute(NS)`, `cookie` (minimal per-document store; domain/path/expiry filtering is 57), `hasFocus`, `createTouch`/`createTouchList`, `caretPositionFromPoint`/`caretRangeFromPoint` (52 hit-test hook) | `location`/`defaultView` (W7), promises (45), handlers (46), focus/selection/editing commands (51, W13), fullscreen/pointer lock/PiP, animations/timeline (W12), `parseHTML` (nil until W2), style sheet sets (Gecko legacy, empty); `hidden`/`visibilityState` report no browsing context |
| `DocumentFragment` / `ShadowRoot` | `TGpDocumentFragment` / `TGpShadowRoot` | fragment `getElementById`/`querySelector(All)`; shadow queries scope `:host` to their host; `getHTML` can include serializable or explicitly selected roots, including closed roots; clonable roots copy with their host (25.i) | DocumentOrShadowRoot focus/sheets/elements (nil/empty) |
| `DOMImplementation` | `TGpDOMImplementation` | all members | — |
| `XMLDocument` | `TGpXMLDocument` | content type | XML parsing |
| `HTMLCollection` | `TGpHTMLCollection` | `namedItem` (id, then name on the HTML named-item kinds); predicate mode | — |
| `HTMLAllCollection` | `TGpHTMLAllCollection` | via `HTMLCollection` | legacy caller, `item(name)` overload |
| `HTMLOptionsCollection` | `TGpHTMLOptionsCollection` (`select.Options`) | `length` get/set, `selectedIndex`, `add`, `remove` | — |
| `HTMLFormControlsCollection` / `RadioNodeList` | `TGpHTMLFormControlsCollection` (`form.Elements`, form-owned) / `TGpRadioNodeList` | listed controls among descendants, `namedItem` (first), `NamedItems` (RadioNodeList), `value` get/set | form owner via the `form` attribute |
| `HyperlinkElementUtils` | anchor/area | getters for every URL part, `hreflang`/`type` | setters rebuild + re-parse instead of the per-part state-override parse; opaque URLs accept only `hash` |
| `DOMTokenList` | `TGpDOMTokenList` (any attribute) | `part` support | `supports` (False: no supported tokens defined) |
| `AbstractRange` / `StaticRange` | `TGpAbstractRange` / `TGpStaticRange` | all members | — |
| `Range` | `TGpRange` | (25.d) | `getClientRects`/`getBoundingClientRect` (nil, W6) |
| `DOMException` / `QuotaExceededError` | `TGpDOMException` / `TGpQuotaExceededError` | name/message/legacy code; quota/requested | value objects only: DOM APIs report failure as nil/False, no exceptions cross the API |
| `MutationRecord` | `TGpMutationRecord` (record) | `attributeNamespace` added; `type` → `MutationType` | — |
| `DOMStringList` | `TGpDOMStringList` | all members | — |
| `Exception` | — (Type map `-`) | Gecko legacy XPConnect interface, not a web standard | — |

Gecko vendor-prefixed `moz*` members are not required (W1 rule in
`COVERAGE.md`).

## DOM extensions (PLAN W2)

Decisions (2026-12-13): custom elements are presence-only until JS
bindings (46); the Sanitizer is implemented with the spec's safe default.
Behavior: `GpDomW2Tests`.

| WebIDL | Delphi type | Real behavior | Staged (presence only) |
|---|---|---|---|
| `Sanitizer` | `TGpSanitizer` (`Gp.Dom.Markup`) | safe default config (generated `GpSanitizerDefault.inc`), `TryCreate` (invalid config → False), `get`, all allow/remove/replace modifiers, `setComments`/`setDataAttributes`/`setJavascriptURLs`, `removeUnsafe`; sanitize core with the safe baseline (base/embed/frame/iframe/object/script, SVG script/use, `on*` attributes, javascript: navigation URLs, SVG animation of href) | duplicate-attribute normalisation in modifiers; event handlers recognised by `on` prefix (stricter than the spec's list) |
| `Element`/`ShadowRoot` `setHTML`, `setHTMLUnsafe`; `Document.parseHTML(Unsafe)` | `TGpElement`, `TGpShadowRoot`, `TGpDocument` | detached parse (target's tag as context); sanitize with the safe baseline for `setHTML`/`parseHTML`, or with the supplied configuration for an unsafe call with an explicit sanitizer. These APIs enable declarative roots; when sanitizing, template contents are sanitized before activation. Legacy `innerHTML`, `outerHTML` and `insertAdjacentHTML` leave templates inert (25.i) | scoped custom-element registries |
| `DOMParser` | `TGpDOMParser` (`Gp.Dom.Markup`) | `text/html` | XML MIME types return nil (no XML parser) |
| `XMLSerializer` | `TGpXMLSerializer` (`Gp.Dom.Markup`) | XML serialization: xmlns on namespace change, prefixed elements/attributes (xml/xlink/declared prefixes), escaping, `<br />` for empty HTML voids, `<x/>` for empty foreign elements | prefix generation for unprefixed namespaced attributes, well-formed flag |
| `ARIAMixin` | `TGpElement`, `TGpElementInternals` | 44 string reflections (`role`, `aria-*`), 8 element references via IDREF(s) in the node's tree | references to elements without an id are not stored |
| `ARIANotifyMixin` | `TGpElement`, `TGpDocument` | — | `ariaNotify` no-op (no AT bridge) |
| `ElementInternals` / `CustomStateSet` | `TGpElementInternals` / `TGpCustomStateSet` | states set; internal ARIA; form value/validity recorded; `shadowRoot` (incl. closed) | `attachInternals` returns nil (custom elements staged); form/labels/validity object (51, W13) |
| `CustomElementRegistry` | `TGpCustomElementRegistry` | — | all members (presence only — the real registry is the JS `customElements` in `Gp.Js.DomBindings` (46); not duplicated on the Pascal side) |
| `CaretPosition` | `TGpCaretPosition` | value object; `getClientRect` (bounding rect of the offset node's element); `caretPositionFromPoint`/`caretRangeFromPoint` via the 52 hit-test hook | point hits need an attached viewport (nil otherwise); caret offset staged at 0 |
| `FragmentDirective` | `TGpFragmentDirective` | — | members are chrome-only in Gecko |
| `GeometryUtils` | `TGpNode` | `getBoxQuads` (one `DOMQuad` per box rect; text nodes use the parent element's boxes), `convertRect`/`convertPoint`/`convertQuadFromNode` (translate by the node viewport-origin delta) | viewport geometry needs an attached viewport (nil/empty otherwise; 52) |
| `LinkStyle` | `TGpHTMLStyleElement`/`TGpHTMLLinkElement`/`TGpProcessingInstruction` | `<style>`.sheet while connected (`TGpDocument.SheetForElement`) | `<link>` (no loading, 17/50), xml-stylesheet PIs |
| `PopoverInvokerElement` | `TGpHTMLButtonElement`, `TGpHTMLInputElement` | `popoverTargetElement` (IDREF), `popoverTargetAction` (toggle/show/hide) | popover behaviour itself (51) |

## Events (PLAN W3)

Behavior: `GpDomW3Tests` (plus the existing `Gp.Events`/`Gp.Dom` event
tests, unchanged). Two pre-existing spec deviations in `Gp.Events` were
fixed as part of W3: listeners are identified by (type, callback, capture)
— before, a target kept only one listener per type and capture flag, and
remove/once/abort removed the first listener of that type; and at the
target, capture listeners now run before non-capture ones (a
stopPropagation between them stops the second group).

| WebIDL | Delphi type | Real behavior | Staged |
|---|---|---|---|
| `EventTarget` / `EventHandler` (GlobalEventHandlers, TouchEventHandlers, fullscreen, document handlers) | `TGpEventTarget.SetEventHandler`/`GetEventHandler`; `On*` properties on `TGpElement` (106), `TGpDocument` (110), `TGpShadowRoot.OnSlotChange` (`GpEventHandlerTypes`) | HTML event handler processing: activation adds one listener at that point in listener order; replacement keeps the position; nil removes it. Handler = `TGpEventHandler` (native callback) | content attributes (`onclick="…"`) and return-value cancellation need JS (46): handlers call PreventDefault |
| `WindowEventHandlers` + Window-reflecting body handlers | `TGpHTMLBodyElement`, `TGpHTMLFrameSetElement` | forwarded to the owner document's window event target (blur/error/focus/load/resize/scroll and the 20 window handlers) | — |
| `Event` | `TGpEvent` | `cancelBubble`, `initEvent` (ignored while dispatching) | `originalTarget`/`explicitOriginalTarget` = target (pre-retargeting target not tracked) |
| `UIEvent` / `MouseEvent` / `KeyboardEvent` / `WheelEvent` | existing classes | `which`, `pageX/Y`/`x`/`y` (= client, no scrolling), `getModifierState` (Control/Alt/Shift/Meta), `initUIEvent`/`initMouseEvent`/`initKeyboardEvent`, legacy `keyCode`/`charCode` (key table), `isComposing`, `wheelDelta*` (lines × 40) | `layerX/Y`, `offsetX/Y`, `movementX/Y`, range members, lock modifier states |
| `PointerEvent` / `InputEvent` | existing classes | pen members from `PointerEventInit` (`tangentialPressure`, `tiltX/Y`, `twist`, `altitudeAngle` π/2 default, `azimuthAngle`, `persistentDeviceId`); `getCoalescedEvents`/`getPredictedEvents` return copies of the init arrays (empty by default); `InputEvent` `data`/`dataTransfer`/`targetRanges` from `InputEventInit` (`getTargetRanges` returns a copy) | `dataTransfer`/`targetRanges` are non-owning `TObject` (StaticRange/File types pending) |
| `CustomEvent` | `TGpCustomEvent` | `initCustomEvent` | — |
| `AbortSignal` | `TGpAbortSignal` | `abort()` (static), `any()` (dependents follow, unlink on destroy), `timeout()` (timer on the shared `Gp.EventLoop` default loop; aborts with reason `'TimeoutError'`, cancelled on destroy), `onabort`, `throwIfAborted` (returns True instead of throwing) | — |
| Animation, Transition, Close, Command, Composition, ContentVisibilityAutoStateChange, Drag, Error, FormData, HashChange, Message, PageReveal, PageSwap, PopState, PromiseRejection, Storage, Text, Toggle, Track, BeforeUnload, Key events | `TGp…Event` (`Gp.Events`) with `TGp…EventInit` records | constructors + legacy `init…Event` methods; `document.createEvent` accepts the spec's legacy names for them | object members (`any`, CSSAnimation, DataTransfer, FormData, MessagePort, Storage, ViewTransition, tracks) are non-owning `TObject` until their W steps / JS values |
| `Touch` / `TouchList` / `TouchEvent` | `TGpTouch` / `TGpTouchList` / `TGpTouchEvent` | value object; list; event owns its three lists (not the touches) | — |

## CSSOM and fonts (PLAN W4/W5)

| WebIDL | Delphi type | Real behavior | Staged (presence only) |
|---|---|---|---|
| `CSS` namespace | `TGpCssGlobal` (`Gp.Cssom`) | `supports`, `supportsPropertyValue`, `escape`, `registerProperty` real; all 63 numeric factories return caller-owned `TGpCSSUnitValue` (W5, 64.h) | `highlights` nil (W13) |
| `CSSRule` | `TGpCssRule` (`Gp.Css`) | `type`, `cssText`, `parentRule`, `parentStyleSheet` | `supportsDeclarations` (chrome-only) |
| `CSSStyleRule` | `TGpCssStyleRule` (`Gp.Css`) | `selectorText`, `cssText`, `cssRules`/`insertRule`/`deleteRule` (nested), `keyText` (keyframe blocks), `styleMap` (rule-owned `TGpStylePropertyMap` populated from declarations, 64.h) | `selectorCount`/`selectorTextAt`/… (Chrome-only) |
| `CSSAtRule` variants (media/supports/container/scope/starting-style/import/font-face/keyframes/layer/namespace/page/property/…) | `TGpCssAtRule` (`Gp.Css`) | `type`, `cssText`, `conditionText`, `href`/`layerName`/`supportsText` (import), `name`/`cssRules`/`insertRule`/`deleteRule`/`appendRule`/`deleteRule(select)`/`findRule` (keyframes), descriptor-block `Style`, `selectorText` (page), `fontFamily`/`valueText` (font-feature-values), `containerName`/`containerQuery`/`Conditions` (container), `namespaceURI`/`prefix`, `syntax`/`inherits`/`initialValue` (property), `navigation`/`types` (view-transition) | `queryContainerFor`/`queryConditionMatchesElement` (Chrome-only) |
| `CSSRuleList` | `TGpCssomRuleList` (`Gp.Cssom`) | live `Length`/`Item` view over sheet or grouping-rule rules | — |
| `CSSStyleDeclaration` | `TGpCSSStyleDeclaration` (`Gp.Dom`) / `TGpCssRuleStyleDeclaration` / `TGpCssAtRuleStyleDeclaration` (`Gp.Css`) | `cssText`/`length`/`item`/`getPropertyValue`/`getPropertyPriority`/`setProperty`/`removeProperty`/`parentRule` | `parentRule` nil for element/computed-bound |
| `CSSStyleSheet` | `TGpCssStyleSheet` (`Gp.Css`) | `type`/`href`/`title`/`disabled`/`media`/`ownerRule`/`parentStyleSheet`/`ownerNode`/`cssRules`/`insertRule`/`deleteRule`/`replaceSync`/`replace` promise / `addRule`/`removeRule` | `rules`/`addRule` (WebKit alias), `parsingMode`, `ownerRule` binary name |
| `MediaList` | `TGpMediaList` (`Gp.Css`) | `mediaText`/`length`/`item`/`appendMedium`/`deleteMedium` (bound to sheet/media rule/custom-media or detached) | — |
| `MediaQueryList` | `TGpCssMediaQueryList` (`Gp.Cssom`) | `media`/`matches`/`addListener`/`removeListener`/`onchange`; `updateMatches` flips + dispatches `change` | no live viewport source (52) |
| `MediaQueryListEvent` | `TGpMediaQueryListEvent` (`Gp.Cssom`) | `media`/`matches` | — |
| `CSSPseudoElement` | `TGpCSSPseudoElement` (`Gp.Cssom`) | `type`/`element` | — |
| `FontFace` | `TGpCssFontFace` (`Gp.Css`) | descriptor attributes (`family`/`style`/`weight`/`width`/`stretch`/…), `status`, `loaded` promise, `load` (staged: data: URL / bytes only) | — |
| `FontFaceSet` | `TGpCssFontFaceSet` (`Gp.Css`) | `size`/`status` (derived: `loaded` only when every face is loaded, 64.h)/`ready`/`onloading*`/`add`/`has`/`delete`/`clear`/`entries`/`values`/`forEach`/`load`/`check` | constructor, `onloading*` attributes are `TGpEventHandler` |
| `FontFaceSetIterator` | `TGpCssFontFaceSetIterator` (`Gp.Cssom`) | `next` | — |
| `FontFaceSetLoadEvent` | `TGpCssFontFaceSetLoadEvent` (`Gp.Cssom`) | `fontfaces` | — |
| `StyleSheet` | `TGpCssStyleSheet` (`Gp.Css`) | `type`/`href`/`title`/`disabled`/`media`/`ownerRule`/`parentStyleSheet`/`ownerNode`/`cssRules`/`insertRule`/`deleteRule`/`replaceSync`/`replace` promise / `addRule`/`removeRule` | `rules`/`addRule` (WebKit alias), `parsingMode`, `ownerRule` binary name |
| `StyleSheetList` | (document-owned `TGpStyleSheetList` in `Gp.Dom`, exposed as `TObject`) | `length`/`item` | — |
| `CSSStyleValue` | `TGpCSSStyleValue` (`Gp.CssTypedOM`) | `CssText` (per-subclass override; bare base returns `''`), `Parse` (color properties → color, numeric/math text → numeric, single ident → keyword), `ParseAll` (top-level comma split) | multi-token values → `CSSUnparsedValue` (no token model) |
| `CSSNumericValue` | `TGpCSSNumericValue` (`Gp.CssTypedOM`) | `add`/`sub` (same-unit fold, else `CSSMathSum`; opaque math operands need equal `type()`), `mul`/`div` (by numbers only), `min`/`max` (same-unit fold, else `CSSMathMin`/`Max`), `equals` (absolute-unit conversion, multiset for math), `to`/`toSum` (absolute-unit tables; relative units only to themselves), `type` (exponents + `percentHint`), `Parse` (numbers/dimensions/`calc`/`min`/`max`/`clamp`) | `TArray<TObject>` operands are `CSSNumericValue` instances only (no `double` representation); invalid/inconvertible → nil, not a throw |
| `CSSUnitValue` | `TGpCSSUnitValue` (`Gp.CssTypedOM`) | `value`/`unit` constructor, `CssText` | — |
| `CSSMathValue` | `TGpCSSMathValue` (`Gp.CssTypedOM`) | `operator` | — |
| `CSSMathSum/Product/Min/Max` | `TGpCSSMathSum/Product/Min/Max` (`Gp.CssTypedOM`) | `values` (stored by constructor), `CssText` | — |
| `CSSMathNegate/Invert` | `TGpCSSMathNegate/Invert` (`Gp.CssTypedOM`) | `value` (stored by constructor), `CssText` | — |
| `CSSMathClamp` | `TGpCSSMathClamp` (`Gp.CssTypedOM`) | `lower`/`value`/`upper` (stored by constructor), `CssText` | — |
| `CSSColorValue` | `TGpCSSColorValue` (`Gp.CssTypedOM`) | `Parse` (named/hex/`rgb()` → `CSSRGB`; `hsl()` → `CSSHSL`) | `hwb`/`lab`/`lch`/`oklab`/`oklch`/`color()` parse → nil; channel objects borrowed, not owned |
| `CSSColor` | `TGpCSSColor` (`Gp.CssTypedOM`) | `colorSpace`/`channels` (converted by constructor)/`alpha`, `CssText` | — |
| `CSSRGB/HSL/HWB/Lab/LCh/OKLab/OKLCh` | `TGpCSSRGB/HSL/HWB/Lab/LCh/OKLab/OKLCh` (`Gp.CssTypedOM`) | component attributes + `alpha`, `CssText` | `CSSHWB` constructor ignores its alpha argument (stores 1.0) |
| `CSSKeywordValue` | `TGpCSSKeywordValue` (`Gp.CssTypedOM`) | `value`, `CssText` | — |
| `CSSImageValue` | `TGpCSSImageValue` (`Gp.CssTypedOM`) | — | — |
| `CSSUnparsedValue` | `TGpCSSUnparsedValue` (`Gp.CssTypedOM`) | `length`/`item`, `CssText` (style-value members only) | — |
| `CSSVariableReferenceValue` | `TGpCSSVariableReferenceValue` (`Gp.CssTypedOM`) | `variable`/`fallback` | — |
| `CSSTransformComponent` | `TGpCSSTransformComponent` (`Gp.CssTypedOM`) | `cssText` (per-subclass; bare base `''`), `is2D`, `toMatrix` (identity for bare) | — |
| `CSSTransformValue` | `TGpCSSTransformValue` (`Gp.CssTypedOM`) | `length`/`item`/`is2D`/`toMatrix` (folds components, caller-owned), `CssText` | — |
| `CSSMatrixComponent` | `TGpCSSMatrixComponent` (`Gp.CssTypedOM`) | `matrix`, `CssText`/`toMatrix` for `TGpDOMMatrix`/`TGpDOMMatrixReadOnly` | other `TObject` matrix values → nil |
| `CSSTranslate/Rotate/Scale/Skew/SkewX/SkewY/Perspective` | `TGpCSSTranslate/Rotate/Scale/Skew/SkewX/SkewY/Perspective` (`Gp.CssTypedOM`) | component attributes, `CssText`/`toMatrix` (`px`/unitless lengths, `deg`/unitless angles only; else nil) | axis-vector `rotate`, relative units in `toMatrix` (52) |
| `CSSNumericArray` | `TGpCSSNumericArray` (`Gp.CssTypedOM`) | `length`/`item` | — |
| `StylePropertyMapReadOnly` | `TGpStylePropertyMapReadOnly` (`Gp.CssTypedOM`) | `size`/`get`/`getAll`/`has` (case-insensitive keys) | — |
| `StylePropertyMap` | `TGpStylePropertyMap` (`Gp.CssTypedOM`) | `set` (replace; empty removes)/`append`/`delete`/`clear` (values borrowed) | — |
| `Element.computedStyleMap` | `TGpElement.ComputedStyleMap` (`Gp.Dom`) | element-owned `TGpStylePropertyMap` | — |
| `HTMLElement.attributeStyleMap` | `TGpElement.AttributeStyleMap` (`Gp.Dom`) | element-owned `TGpStylePropertyMap` | — |

## Geometry and viewport (PLAN W6)

| WebIDL | Delphi type | Real behavior | Staged (presence only) |
|---|---|---|---|
| `DOMRectReadOnly` / `DOMRect` | `TGpDOMRectReadOnly` / `TGpDOMRect` (`Gp.Geometry`) | x/y/width/height, top/right/bottom/left computed, constructor, `fromRect`, `toJSON` | `toJSON` serialization |
| `DOMRectList` | `TGpDOMRectList` (`Gp.Geometry`) | `length`, `item(index)` | — |
| `DOMPointReadOnly` / `DOMPoint` | `TGpDOMPointReadOnly` / `TGpDOMPoint` (`Gp.Geometry`) | x/y/z/w, constructor, `fromPoint`, `matrixTransform`, `toJSON` | `matrixTransform` (needs full DOMMatrix, 39) |
| `DOMMatrixReadOnly` / `DOMMatrix` | `TGpDOMMatrixReadOnly` / `TGpDOMMatrix` (`Gp.Geometry`) | a-f, m11-m44, is2D/isIdentity, translate/scale/rotate/multiply/inverse, `transformPoint`, `toFloat32Array`/`toFloat64Array`, `toJSON`/stringifier | 3D methods (m13/m14/m31/m32/m33/m34/m43/m44) and `setMatrixValue` |
| `DOMQuad` | `TGpDOMQuad` (`Gp.Geometry`) | p1-p4 (`DOMPoint`), constructor, `fromRect`/`fromQuad`, `getBounds`, `toJSON` | — |
| `BarProp` | `TGpBarProp` (`Gp.Viewport`) | `visible` | — |
| `Screen` | `TGpScreen` (`Gp.Viewport`) | availWidth/Height, width/height, colorDepth/pixelDepth, top/left, availTop/availLeft, `orientation` | `moz*` deprecated members, `colorGamut`/`luminance` |
| `ScreenOrientation` | `TGpScreenOrientation` (`Gp.Viewport`) | `type`/`angle`, `onchange` | `lock`/`unlock` (needs platform, W7) |
| `VisualViewport` | `TGpVisualViewport` (`Gp.Viewport`) | offsetLeft/Top, pageLeft/Top, width/height, scale, onresize/onscroll/onscrollend | pinch/scale semantics (52) |
| `ResizeObserver` | `TGpResizeObserver` (`Gp.Viewport`) | `observe`/`unobserve`/`disconnect` (registry tracked; duplicate `observe` no-op, `IsObserving`) | delivery to callbacks on layout sync (W6) |
| `IntersectionObserver` | `TGpIntersectionObserver` (`Gp.Viewport`) | `root`/`rootMargin`/`scrollMargin`/`thresholds`, `observe`/`unobserve`/`disconnect`/`takeRecords` (registry tracked; duplicate `observe` no-op, `IsObserving`) | intersection timing/delivery on layout sync (W6) |
| `Element.getClientRects()` | `TGpElement` (`Gp.Dom`) | one `DOMRectReadOnly` per layout box via the 52 geometry hook; empty list without an attached viewport (caller owns) | — |
| `Element.getBoundingClientRect()` | `TGpElement` (`Gp.Dom`) | `TGpDOMRect` = union of the element's box rects, viewport-relative (52 geometry hook) when attached, else zero rect (caller owns) | — |
| `Range.getClientRects()`/`getBoundingClientRect()` | `TGpRange` (`Gp.Dom`) | — | nil (W6) |
| `GeometryUtils.getBoxQuads()`/`convert*FromNode()` | `TGpNode` (`Gp.Dom`) | `getBoxQuads` one `DOMQuad` per box rect (text nodes use the containing element's boxes); `convertRect`/`convertPoint`/`convertQuadFromNode` translate by the node viewport-origin delta | empty/nil without an attached viewport (52); caller owns |

Rule additions: WebIDL escaped identifiers (`_any` → `any`) are unescaped
by the reader; `onmoz*` handlers are Gecko-specific (`COVERAGE.md`).

## Window, navigation, global scope (PLAN W7)

| WebIDL | Delphi type | Real behavior | Staged (presence only) |
|---|---|---|---|
| `Window` | `TGpWindow` (`Gp.Window`) | window/self/document/location/history/navigator/screen/external, alert/confirm/prompt/print, open, close (closed flag), scroll/scrollTo/scrollBy/scrollByPages/scrollByLines (flat-JSON ScrollOptions; viewport + computed-style line-height; no-arg scroll() = CSSOM-View present-else-current), matchMedia (viewport context, re-evaluated on resize), requestAnimationFrame/cancelAnimationFrame, setTimeout/clearTimeout/setInterval/clearInterval, queueMicrotask, requestIdleCallback/cancelIdleCallback (GpDefaultEventLoop; handles tracked, cancelled on dispose; TGpIdleCallback overload hands the deadline), focus/blur/stop/moveTo/moveBy/resizeTo/resizeBy (embedder window-control sink; no-ops without one), btoa/atob (atob renamed from Atox), getComputedStyle/getDefaultComputedStyle (document delegation), getSelection (document-owned), reportError (cancelable trusted 'error'), navigation/customElements/bar props/sessionStorage/localStorage/scheduler (owned), scrollX/Y + pageX/YOffset + screenX/Y aliases, devicePixelRatio, scrollMaxX/Y (viewport) | event/frames/performance, InstallTrigger/orientation/paintWorklet/cookieStore/documentPictureInPicture/speechSynthesis/indexedDB/caches/trustedTypes, fullScreen/originAgentCluster, outerWidth/Height (inner-width fallback), postMessage/captureEvents/releaseEvents/updateCommands/find/dump/setResizable/createImageBitmap/structuredClone/fetch (no-ops or nil), scheduler/task-scheduling surface, 125 `on*` handler slots (GlobalEventHandlers/WindowEventHandlers mixins) |
| `WindowProxy` | `TGpWindowProxy` (`Gp.Window`) | window reference | — |
| `Location` | `TGpLocation` (`Gp.Window`) | href/assign/replace/reload (document navigation hook), origin/protocol/host/hostname/port/pathname/search/hash getters (parse the current URL), component setters (WHATWG basic-URL parse state overrides; mutate-and-reparse, navigate via the document hook; parse failures and same-origin-domain checks are silent no-ops) | ancestorOrigins (empty), subject-principal checks staged |
| `History` | `TGpHistory` (`Gp.Window`) | length, scrollRestoration ('auto') | state, go/back/forward/pushState/replaceState (session-history integration staged, 49) |
| `Navigator` | `TGpNavigator` (`Gp.Window`) | appCodeName/appName/appVersion/platform/userAgent/product/language/languages/onLine/cookieEnabled, javaEnabled/taintEnabled (constant false per spec), pdfViewerEnabled (GpPdfViewerSupported), mimeTypes/plugins (HTML 8.10.1.6 PDF viewer registry when supported: 5 plugins / 2 mime types, case-sensitive namedItem, bounds-checked item, plugin length/item/namedItem delegate to the shared mime array; empty otherwise) | vendor/vendorSub/productSub/buildID/oscpu/doNotTrack/maxTouchPoints/hardwareConcurrency/webdriver/globalPrivacyControl/testTrialGatedAttribute, service objects (mediaCapabilities/connection/activeVRDisplays/xr/serial/mediaDevices/serviceWorker/credentials/clipboard/mediaSession/audioSession/wakeLock/login/modelContext/geolocation/locks) and methods (vibrate/getGamepads/getVRDisplays/requestVRServiceTest/requestMIDIAccess/sendBeacon/requestMediaKeySystemAccess/share/canShare/getAutoplayPolicy/registerProtocolHandler) staged; storage/permissions staged |
| `Storage` | `TGpStorage` (`Gp.Window`) | length/key/getItem/setItem/removeItem/clear (ordered entry list) | null vs '' staged, subject-principal checks staged |
| `External` | `TGpExternal` (`Gp.Window`) | — | addSearchProvider/isSearchProviderInstalled (deferred) |
| `UserActivation` | `TGpUserActivation` (`Gp.Window`) | hasBeenActive/isActive | — |
| `IdleDeadline` | `TGpIdleDeadline` (`Gp.Window`) | timeRemaining (event-loop virtual clock, ~50 ms idle period; 0 past the deadline)/didTimeout; the RequestIdleCallback TGpIdleCallback overload hands it to the callback | — |
| `CloseWatcher` | `TGpCloseWatcher` (`Gp.Window`) | constructor (optional `signal` option), requestClose/close/destroy, oncancel/onclose (cancel: cancelable trusted 'cancel' - prevented keeps the watcher active; close: non-cancelable, fired after deactivation; an aborted signal deactivates lazily, born-inactive when already aborted at construction) | — |
| `MimeType` | `TGpMimeType` (`Gp.Window`) | type/description/suffixes/enabledPlugin (registry: the generic PDF Viewer plugin; nil outside the registry) | — |
| `MimeTypeArray` | `TGpMimeTypeArray` (`Gp.Window`) | length/item (bounds-checked)/namedItem (case-sensitive exact match) — built-in registry via Navigator when GpPdfViewerSupported | — |
| `Plugin` | `TGpPlugin` (`Gp.Window`) | description/filename/name; length/item/namedItem delegate to the shared mime registry (HTML 8.10.1.6) | — |
| `PluginArray` | `TGpPluginArray` (`Gp.Window`) | length/item (bounds-checked)/namedItem (case-sensitive exact match) — built-in registry when GpPdfViewerSupported | refresh (spec no-op, W7 baseline) |
| `Navigation` | `TGpNavigation` (`Gp.Window`) | entries/currentEntry/canGoBack/canGoForward (mirrored from the owning context's session history; entry views are updated in place so handed-out references stay valid), navigate/reload/traverseTo/back/forward/updateCurrentEntry (event flow: cancelable trusted 'navigate' first, 'navigateerror' on failure; traversal adds 'currententrychange' + 'navigatesuccess'), onnavigate/onnavigatesuccess/onnavigateerror/oncurrententrychange (real via EventTarget) | transition/activation (nil), NavigationResult (nil), precommit controller, NavigateEvent signal/formData/info/downloadRequest |
| `NavigationHistoryEntry` | `TGpNavigationHistoryEntry` (`Gp.Window`) | url/key/id/index/sameDocument, getState, ondispose (real via EventTarget; view objects mirror the context snapshot on each resync, so references stay valid) | — |
| `NavigationActivation` | `TGpNavigationActivation` (`Gp.Window`) | from/entry/navigationType | — |
| `NavigationTransition` | `TGpNavigationTransition` (`Gp.Window`) | navigationType/from/to | committed/finished (staged false) |
| `NavigationDestination` | `TGpNavigationDestination` (`Gp.Window`) | url/key/id/index/sameDocument | getState (the per-event view carries no session-history state; W7) |
| `NavigationCurrentEntryChangeEvent` | `TGpNavigationCurrentEntryChangeEvent` (`Gp.Window`) | navigationType/from | — |
| `NavigationPrecommitController` | `TGpNavigationPrecommitController` (`Gp.Window`) | — | redirect/addHandler (W7 task surface) |
| `NavigateEvent` | `TGpNavigateEvent` (`Gp.Window`) | navigationType/destination/canIntercept/userInitiated/hashChange, intercept() (marks intercepted + preventDefault; no-op when not cancelable/already prevented); constructed and dispatched by TGpNavigation | signal/formData/downloadRequest/info/hasUAVisualTransition/sourceElement/scroll() (staged, W7) |
| `Scheduler` | `TGpScheduler` (`Gp.Window`) | — | postTask/yield (staged nil, W7 task surface) |
| `TaskController` | `TGpTaskController` (`Gp.Window`) | — | setPriority (staged no-op, W7 task surface) |
| `TaskSignal` | `TGpTaskSignal` (`Gp.Window`) | — | priority/onprioritychange/Any (staged, W7 task surface) |
| `TaskPriorityChangeEvent` | `TGpTaskPriorityChangeEvent` (`Gp.Window`) | — | previousPriority (staged) |
| `PromiseNativeHandler` | `TGpPromiseNativeHandler` (`Gp.Window`) | — | no members (marker) |
| `BarProp` | `TGpBarProp` (`Gp.Viewport`) | `visible` | — |
| `Screen` | `TGpScreen` (`Gp.Viewport`) | availWidth/Height, width/height, colorDepth/pixelDepth, top/left, availTop/availLeft, `orientation` | `moz*` deprecated members |
| `ScreenOrientation` | `TGpScreenOrientation` (`Gp.Viewport`) | `type`/`angle`, `onchange` | `lock`/`unlock` |
| `VisualViewport` | `TGpVisualViewport` (`Gp.Viewport`) | offsetLeft/Top, pageLeft/Top, width/height, scale, onresize/onscroll/onscrollend | pinch/scale semantics |
| `ResizeObserver` | `TGpResizeObserver` (`Gp.Viewport`) | `observe`/`unobserve`/`disconnect` (registry tracked, `IsObserving`) | delivery staged (W6) |
| `IntersectionObserver` | `TGpIntersectionObserver` (`Gp.Viewport`) | `root`/`rootMargin`/`scrollMargin`/`thresholds`, `observe`/`unobserve`/`disconnect`/`takeRecords` (registry tracked, `IsObserving`) | timing/delivery staged (W6) |
| `Function` | callback | `Function = any(any... arguments)` | — |
| `ReferrerPolicy` | enum | enum values | — |

Rule additions: WebIDL escaped identifiers (`_any` → `any`) are unescaped
by the reader; `onmoz*` handlers are Gecko-specific (`COVERAGE.md`).
