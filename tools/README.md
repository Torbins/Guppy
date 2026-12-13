# Tools

Windows PowerShell 5.1 scripts; no Gecko build, no extra installs.

- `run-tests.ps1` — clean out-of-tree build of `packages/*.dpk` and every `tests/**/*.dpr`, runs each test, fails on build error / non-zero exit / `FAIL` line / memory-leak report, runs the checks below (incl. PE imports of built binaries). Options: `-Filter <name>`, `-OutDir`, `-Keep`, `-SkipPackages`, `-SkipChecks`, `-TimeoutSec`.
- `check-style.ps1` — no `with`/`goto`/`FreeOnTerminate`; no `GetMem`/`ReallocMem`/`AllocMem`/`FillChar` in `src/`; MPL-2.0 header on Pascal + tool files. Comments and strings ignored.
- `check-no-gecko.ps1` — no tracked native sources/binaries; no Gecko/XPCOM/SpiderMonkey identifiers in Pascal + include code; no Gecko DLL names in string literals; `-BinDir <dir>` scans PE import/delay-import tables (`-ListImports` prints them).
- `gen_sanitizer_default.ps1` — regenerates `src/Gp.Dom/GpSanitizerDefault.inc` (Sanitizer API safe default configuration, PLAN W2) from the WICG JSON vendored in the Firefox checkout; not run by the build (the `.inc` is checked in).
- `GpScan.psm1` — shared helpers (Pascal comment/string splitter, PE import reader).

```
powershell -NoProfile -ExecutionPolicy Bypass -File tools/run-tests.ps1
```

The run shows conformance counts for `tests/WebPlatform` suites in the Detail column, and also picks up test programs not yet committed.

Planned: generated-table importers (license-preserving), scripted re-import of `tests/WebPlatform/data`, `NOTICE` checker.
