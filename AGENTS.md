# Guppy repository instructions

## Product goal

The product is **Guppy**, a **Delphi-native web engine**. The `Gp` unit/type prefix is retained; only the product name changed. Use Firefox Gecko in `firefox/` only as **source reference**: algorithms, architecture, data, tests. **Do not link or embed actual Gecko.** No XPCOM, no `xul.dll`, no SpiderMonkey, no C++ shim.

## Layout rules

- Keep new work outside `firefox/`.
- Do not edit `firefox/`. If upstream changes are ever required, stop and ask; also read `firefox/AGENTS.md` and relevant nested `AGENTS.md`.
- Source under `src/`, packages under `packages/`, tests under `tests/`, samples under `samples/`, docs under `docs/`.
- `firefox/` is an optional upstream submodule pinned by this repository.

## Language rules

- Modern Embarcadero Delphi, Object Pascal, **Win64 first**.
- `string`/`UnicodeString` UTF-16; `UTF8String`; `RawByteString`; `AnsiString(CodePage)`; no silent encoding casts.
- Use `TGpResult`, `TGpOption`, `TGpStatus`; no exceptions across async/UI boundaries.
- Use `[weak]` / `[unsafe]` for cycles; no `[unsafe]` without proof. Verify actual Delphi weak-reference support in `tests/CompilerFeatures`; no `TWeakReference` requirement.
- Prefer `record`, managed records, `class operator`, `inline`, generics, anonymous methods, `for-in`, inline vars, record helpers.
- No `with`, no `goto`, no raw `GetMem` in engine core, no `FillChar` on managed records, no use-after-`Free`, no `FreeOnTerminate`, no throwing across threads.
- Verify exact compiler support; never assume feature support from memory.
- Keep comments minimal; document non-obvious invariants.

## Verification

- Every step needs a test/verification; no claims without a run.
- `git status` clean target state per commit.
- Do not commit build artifacts (`.dcu`, `.dcp`, `.bpl`, `.exe`, `.dll`, `__history`, `__recovery`, local `.dproj`/`.dsk`).
- Keep MPL-2.0 notices on copied/adapted Gecko files/tests; preserve `NOTICE`.
- Document unknowns honestly; don't say “done” if not tested.
