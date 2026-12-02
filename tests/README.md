# Tests

One console program per area (`tests/<Area>/<Name>.dpr`). Each must:

- list every `Gp.*` unit it needs (transitively) with a relative `in '..\..\src\...'` path — no reliance on search paths or stale `.dcu`;
- set `ReportMemoryLeaksOnShutdown := True` first thing, free everything it creates (detached DOM nodes are caller-owned);
- print `FAIL <name>` and `Halt(1)` on failure, `<Name> PASS` at the end.

Run all: `powershell -File tools/run-tests.ps1` (see `tools/README.md`).

No Gecko runtime; conformance data only. No network-dependent tests by default. `WebPlatform/` is reserved for the data-driven conformance harness (PLAN R8).
