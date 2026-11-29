# ADR 0002: Modern Delphi contract

## Status

Accepted; exact feature support gated on `tests/CompilerFeatures`.

## Decision

Win64 Embarcadero Delphi first. Use modern Object Pascal: `UnicodeString`/`string`, `UTF8String`, `RawByteString`, `AnsiString(CodePage)`, `TEncoding`; `record`, managed records, `class operator`, `inline`, inline vars, multiline `'''` strings, `for-in`, generics, anonymous methods, `[weak]`, `[unsafe]`, record helpers for intrinsic types, `class constructor`, `class destructor`, `class var`, `TValue`, `TCustomAttribute`, `System.Rtti`, `TValue`, `TypInfo`, `TThread`, `TTask`, `TThread.Queue`, `CheckSynchronize`. No raw C-style memory in core. No `with`, no `goto`. `TGpResult`, `TGpOption`. Wrap external libs.

## Consequences

- `docs/STYLE.md`, `docs/DELPHI-FEATURES.md`, `tests/CompilerFeatures`.
- No relying on unverified syntax. 
- Engine types `TGp*`, not `ns*`/`JS*`. 
- Pascal async + DOM event model; no exception across threads.
