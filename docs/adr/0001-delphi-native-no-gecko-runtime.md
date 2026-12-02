# ADR 0001: Delphi-native engine; Gecko source-only

## Status

Accepted. Amended by ADR-0004 for optional source-built LLVM 24 `LLVM-C` JIT code generation; no Gecko/SpiderMonkey/C++ shim is added.

## Context

User wants a **web engine written almost entirely in Delphi**, can borrow tests/algorithms/architecture from Firefox Gecko, but **must not use actual Gecko**. Previous embedding plan is superseded.

## Decision

Build `GeckoPas` in Pascal. `firefox/` is read-only reference. No `xul.dll`, no XPCOM, no SpiderMonkey, no C++ shim, no Gecko runtime. Allowed external boundaries: OS APIs + optional Delphi rendering/TLS, documented; ADR-0004 adds optional source-built LLVM 24 `LLVM-C` native JIT codegen only. `Gp.Js` is a Pascal JS engine, staged; LLVM does not replace Pascal semantics/GC/DOM. Renderer is `TGpRenderer`, software first, VCL/FMX sinks.

## Consequences

- No binary compatibility with Gecko. No private APIs. 
- Need own `TGpUrl`, `TGpDom`, `TGpCss`, `TGpLayout`, `TGpRender`, `TGpJs`.
- Conformance via copied **data/tests**, not running Gecko.
- License burden: preserve MPL-2.0 + third-party notices.
- Huge scope; MVP first; no conformance claims.
