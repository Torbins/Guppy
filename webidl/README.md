# WebIDL references + Pascal API notes

Do not link Gecko WebIDL output. Reference `firefox/dom/webidl`, `firefox/dom/chrome-webidl`, `firefox/dom/bindings`. Design `TGpDom`, `TGpHTMLElement`, `TGpJs*` Pascal APIs. Preserve MPL-2.0 + third-party notices if copying WebIDL data. No `nsI*`.

## Imported files (PLAN 26.a)

Selected `.webidl` files copied **unmodified** from `firefox/dom/webidl`
@ `46b47ff24af5662c33b8651a14f683c6eb03b1f6` (Firefox checkout rev, same as
the tree-construction conformance data). Each file keeps its upstream
MPL-2.0 header; attribution is recorded in `NOTICE`.

- `HTMLElement.webidl` — `TGpElement` reflected attributes (`title`/`lang`/`dir`/`hidden`)
- `HTMLAnchorElement.webidl`, `HTMLHyperlinkElementUtils.webidl` — `TGpHTMLAnchorElement.href`
- `HTMLImageElement.webidl` — `TGpHTMLImageElement.src`/`alt`
- `HTMLInputElement.webidl` — `TGpHTMLInputElement`
- `HTMLButtonElement.webidl` — `TGpHTMLButtonElement`
- `HTMLTextAreaElement.webidl` — `TGpHTMLTextAreaElement`
- `HTMLOptionElement.webidl`, `HTMLSelectElement.webidl` — option/select reflection
- `HTMLDocument.webidl` — `TGpDocument` (`title`/`head`/`body`/…)
- `HTMLBaseElement.webidl` — document base URL (`baseURI`)
- `HTMLFormElement.webidl` — reference only (no class yet)

Interface → Delphi class mapping (implemented vs staged): `MAPPING.md`.
