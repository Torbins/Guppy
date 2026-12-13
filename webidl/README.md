# WebIDL references + Pascal API notes

Do not link Gecko WebIDL output. Reference `firefox/dom/webidl`, `firefox/dom/chrome-webidl`, `firefox/dom/bindings`. Design `TGpDom`, `TGpHTMLElement`, `TGpJs*` Pascal APIs. Preserve MPL-2.0 + third-party notices if copying WebIDL data. No `nsI*`.

## Imported files (PLAN 26.a/26.d, W1)

All HTML element `.webidl` files copied **unmodified** from
`firefox/dom/webidl` @ `46b47ff24af5662c33b8651a14f683c6eb03b1f6`
(Firefox checkout rev, same as the tree-construction conformance data):
every `HTML*Element.webidl` plus `HTMLMediaElement.webidl`,
`HTMLHyperlinkElementUtils.webidl`, and `HTMLDocument.webidl` (73 files).
Collection interfaces were not part of step 26; W1 imported them together
with the other 38 DOM core files (Node, Element, Document, …), and W2 the
12 DOM extension files (ARIA, Sanitizer, DOMParser, …), and W3 the 41
event files, unmodified
from the same revision — the full list is the Imported section of
`COVERAGE.md`. Each file keeps its
upstream MPL-2.0 header; attribution is recorded in `NOTICE`.

Interface → Delphi class mapping (implemented vs staged per attribute):
`MAPPING.md`. Classes live in `src/Gp.Dom/Gp.Dom.HtmlElements.pas`
(unit `Gp.Dom.HtmlElements`); `TGpElement`/`TGpDocument` stay in
`src/Gp.Dom/Gp.Dom.pas`.

## Coverage of the remaining upstream files (PLAN Phase W)

`COVERAGE.md` classifies all 849 upstream `firefox/dom/webidl` files exactly
once: imported (above), assigned to a Phase W step, deferred, or excluded as
Gecko-internal. Files listed outside `Imported` are **not** imported yet;
each W step imports its own group. Since W0 the file is a machine-checked
manifest read by `GpWebIdlConformanceTests` (format and rules in the file).
