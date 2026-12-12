# WebIDL → Delphi mapping (PLAN step 26.a, hand-written)

Selected `.webidl` files are copied **unmodified** from the Firefox checkout
`firefox/dom/webidl` @ `46b47ff24af5662c33b8651a14f683c6eb03b1f6` (MPL-2.0
headers preserved in each file; see `NOTICE`). They are reference data only —
nothing is generated from them at build time (the hand-written mapping below
is the 26.a deliverable; a generator can replace it later). No Gecko code is
linked; the Pascal classes below are original GeckoPas implementations.

## Interface mapping

| WebIDL interface (imported file) | Delphi class | Factory tag(s) | Implemented now | Staged |
|---|---|---|---|---|
| `Element` (DOM spec, not imported) | `TGpElement` (`src/Gp.Dom/Gp.Dom.pas`) | all other elements | `id`, `className` (as `ClassNameAttr`, 25.h), attributes, selectors, shadow/slots | `getElementsByTagNameNS`, namespace validation |
| `HTMLElement` (`HTMLElement.webidl`) | staged onto `TGpElement` (no separate class) | HTML-namespace elements without a specific interface | reflected `title`, `lang`, `dir` (enumerated), `hidden` (boolean; the `until-found` state is not distinguished), `innerText` not mapped | `translate`, `tabIndex`, `accessKey`, `contentEditable`, `draggable`, `spellcheck`, `dataset` (29.a), `style` is `TGpCSSStyleDeclaration` (29) |
| `HTMLAnchorElement` + `HTMLHyperlinkElementUtils` | `TGpHTMLAnchorElement` | `a` | `href` (serialized URL resolved against the document base URL; raw value on parse failure; `''` when absent), `text` | `coords`, `charset`, `name`, `rev`, `shape`, `relList`, `target`, `download`, `ping`, `referrerPolicy`, URL components (`protocol`/`host`/`pathname`/…) |
| `HTMLImageElement` | `TGpHTMLImageElement` | `img` | `src` (resolved like `href`), `alt` | `crossOrigin`, `referrerPolicy`, `sizes`, `srcset`, `useMap`, `isMap`, dimensions, `complete`/`naturalWidth`… |
| `HTMLInputElement` | `TGpHTMLInputElement` | `input` | `type` (sanitized enumerator, missing/invalid → `text`), `value`/`defaultValue` (dirty-value tracking; file inputs read `''`), `checked`/`defaultChecked` (dirty-checkedness), `disabled`, `readOnly` | radio-group unchecking, full per-type value sanitization (only `number` validated), `accept`, `alt`, `autocomplete`, `form`, `files`, `formAction`…, `indeterminate`, `maxLength`/`minLength`, `multiple`, `name` (use `GetAttribute('name')` — `TGpNode.Name` is the tag name), `pattern`, `placeholder`, `size`, `step`, validity state |
| `HTMLButtonElement` | `TGpHTMLButtonElement` | `button` | `type` (missing/invalid → `submit`), `value`, `disabled` | `name`, `form`, `formAction`…, `popovertarget` |
| `HTMLTextAreaElement` | `TGpHTMLTextAreaElement` | `textarea` | `value`/`defaultValue` (content), `disabled`, `readOnly` | `cols`/`rows`, `maxLength`, `name`, `placeholder`, selection API |
| `HTMLOptionElement` | `TGpHTMLOptionElement` | `option` | `value` (attribute, else text), `text`, `label` (attribute, else text), `selected` (selectedness with dirty tracking), `disabled` | `index`, `form` |
| `HTMLSelectElement` | `TGpHTMLSelectElement` | `select` | `value`, `selectedIndex` (single-select defaults to the first option until explicitly set), `disabled`, `options` (as caller-owned `TGpHTMLCollection` of descendant `option`s) | `multiple`, `name`, `size`, `form`, `required`, named getters, `add`/`remove` |
| `HTMLFormElement` | — (reference only, no class yet) | `form` (plain `TGpElement`) | — | whole interface (later step) |
| `HTMLBaseElement` | — (no class; feeds `TGpDocument.BaseURI`) | `base` (plain) | document base URL from the first `base[href]` in tree order | `target` |
| `HTMLDocument` | `TGpDocument` | document | `title` (live; whitespace collapsed; setter creates the element in `head`, ignored when there is no head), `head`, `body` (setter replaces/appends for `body`/`frameset` values), `documentElement` (live), `readyState` (`loading` during parse, `complete` after), `URL` (default `about:blank`), `baseURI` | `images`/`links`/`forms`/`embeds` collections, `styleSheets` (29.d), `cookie`, `domain`, `doctype` (node exists), `anchors`, `applets`, `referrer`, `lastModified`, `compatMode` (derivable from `Mode`), scripting flags beyond `ScriptingEnabled` |

`TGpTemplateElement` (step 24) is the pre-existing `template` interface and
is produced by the same factory.

## Factory

`TGpElement.CreateForTag(ATagName, ANamespaceURI)` is the single dispatch
point used by `TGpDocument.CreateElement`/`CreateElementNS`, by
`TGpNode.Clone`, and by the HTML parser (`Gp.Html.TreeBuilder.NewElement`).
HTML-namespace (`''` for engine-created elements, or the XHTML namespace)
tags `a`, `img`, `input`, `button`, `textarea`, `option`, `select`,
`template` dispatch to their classes above; every other tag/namespace
yields a plain `TGpElement`. Foreign-content (SVG/MathML) elements are
never dispatched. Clone preserves the class; per-instance form state
(dirty value/checked/selectedness) resets to the attributes, matching the
spec's clone steps.

## Why there is no `TGpHTMLElement` class

The engine has one element class (`TGpElement`) for all elements; HTML
elements without a specific interface are already `TGpElement` instances
from the parser and factory. `HTMLElement`-level reflection therefore
lives on `TGpElement` (documented staged mapping), and tag-specific
interfaces subclass `TGpElement` directly. A separate `TGpHTMLElement`
layer would force every HTML element through a second class for no
behavioral gain; revisit if JS bindings (step 46) need the exact prototype
chain.
