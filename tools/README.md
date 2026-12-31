# Tools

Windows PowerShell 5.1 scripts; no Gecko build, no extra installs.

- `run-tests.ps1` — clean out-of-tree build of `packages/*.dpk` and every `tests/**/*.dpr`, runs each test, fails on build error / non-zero exit / `FAIL` line / memory-leak report, runs the checks below (incl. PE imports of built binaries). Options: `-Filter <name>`, `-OutDir`, `-Keep`, `-SkipPackages`, `-SkipChecks`, `-TimeoutSec`. Test262 runs with the default allocator; `-Test262SafeMM` adds the two guard modes and `-Test262All` runs the full upstream tree in all three modes. See [Test262 runner options](../tests/WebPlatform/README.md).
- `check-style.ps1` — no `with`/`goto`/`FreeOnTerminate`; no `GetMem`/`ReallocMem`/`AllocMem`/`FillChar` in `src/`; MPL-2.0 header on Pascal + tool files. Comments and strings ignored.
- `check-no-gecko.ps1` — no tracked native sources/binaries; no Gecko/XPCOM/SpiderMonkey identifiers in Pascal + include code; no Gecko DLL names in string literals; `-BinDir <dir>` scans PE import/delay-import tables (`-ListImports` prints them).
- `check-stubs.ps1` — classifies every implementation body in `src/**/*.pas` as EMPTY / COMMENT-ONLY / CONST-RETURN / EXIT-ONLY (behavior-less stubs) or REAL and compares against `tools/stub-baseline.txt` (PLAN step 64.a; the count ratchets down as stubs are fixed — 404 after 64.b). Baseline lines are `path|CLASS|name` with an optional 4th `owner` field (the step / W step / COVERAGE.md deferred group that owns the stub; `-Update` preserves existing tags). A stub not in the baseline fails (no new silent stubs); fixing a stub removes its baseline line in the same commit; scanner warnings fail too. Options: `-List` (all stubs, RHS for CONST-RETURN), `-Update` (rewrite the baseline, printing the +/- diff), `-SelfTest` (seeded fixture `stub-selftest/StubsSelfTest.pas`: all four classes + real bodies + fake stubs inside strings/comments → exactly the stubs flagged), `-NearMiss` (near-stub bodies, calibration aid).
- `gen_sanitizer_default.ps1` — regenerates `src/Gp.Dom/GpSanitizerDefault.inc` (Sanitizer API safe default configuration, PLAN W2) from the WICG JSON vendored in the Firefox checkout; not run by the build (the `.inc` is checked in).
- `GpScan.psm1` — shared helpers (Pascal comment/string splitter — hand-written single-pass scanner handling `''''` literals and dcc64 text blocks — PE import reader).

```
powershell -NoProfile -ExecutionPolicy Bypass -File tools/run-tests.ps1
```

The run shows conformance counts for `tests/WebPlatform` suites in the Detail column, and also picks up test programs not yet committed.

Planned: generated-table importers (license-preserving), scripted re-import of `tests/WebPlatform/data`, `NOTICE` checker.
