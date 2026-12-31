# WebPlatform conformance baselines (PLAN R8)

Data-driven runs of imported upstream test data against Guppy. They report counts and guard against **regressions**; they make **no conformance claim**.

| Program | Data | Expectations | PLAN |
|---|---|---|---|
| `GpWptUrlTests` | `data/url/urltestdata.json` (WHATWG URL) | `expectations/url.txt` | 16.a |
| `GpHtml5libTreeTests` | `data/html5lib-tree/*.dat` (html5lib tree construction) | `expectations/html5lib-tree.txt` | 23.a |
| `GpHtml5libTokenizerTests` | `data/html5lib-tokenizer/*.test` (html5lib tokenizer) | `expectations/html5lib-tokenizer.txt` | 21.a |
| `GpCssParsingTests` | `data/css-parsing/*.json` (css-parsing-tests, CSS Syntax 3) | `expectations/css-parsing.txt` | 30.a |
| `GpReftestTests` (SVG cases) | `data/svg-reftests/` (web-platform-tests) | 12 reference pairs and 2 crash fixtures | 37.j.5, 56 |
| `GpTest262Tests` | test262 tree at runtime (`firefox/js/src/tests/test262`, not imported; subset by default, whole tree with `--all`) | `expectations/test262.txt` (subset); `expectations/test262-all.txt` (`--all`) | 48 |
| `GpConformanceHarnessTests` | — (self-tests of the harness) | — | R8 |

Shared code: `Gp.Conformance.pas` (results, expectations, report, CLI), `Gp.Conformance.Html5lib.pas` (`.dat` reader, `Gp.Dom` → html5lib tree dump, canonical token form for expected output and for `Gp.Html.Tokenizer` output), `Gp.Conformance.CssParsing.pas` (token → component-value dump + CSS Syntax algorithm walkers over `Gp.Css` tokens), `Gp.Conformance.WebIdl.pas` (WebIDL reader + `webidl/COVERAGE.md` manifest loader for `GpWebIdlConformanceTests`; self-tested by `GpWebIdlParserTests`, PLAN W0), `Gp.Conformance.Test262.pas` (frontmatter parser + per-test runner + minimal harness prelude; real `harness/` includes are loaded when listed). Test support only, not engine code.

Test262 (48): the runner reads the upstream tree at runtime from
`firefox/js/src/tests/test262` (revision `ebf6ae6` in `GIT-INFO`), or
`--test262=DIR`. An absent tree yields one skip. The default selection is
1,856 cases: the existing language, Boolean, Error, JSON and Map directories,
plus NativeErrors, Object.is, MapIteratorPrototype, Set, SetIteratorPrototype,
WeakMap and WeakSet. See the [skip register](../../docs/TEST262-SKIPS.md) for
remaining blockers and the rationale for expanding the runtime selection.

`--all` (alias `--full`) reads the entire runtime tree, excluding `harness/`
and `browser.js`/`shell.js` wrappers, and uses `expectations/test262-all.txt`.
Use `--area=prefix` and `--max=N` to narrow a run. `--echo` prints each
file before execution and its elapsed time afterward.
Partial runs do not update expectations.

`tools/run-tests.ps1` runs the subset with the default allocator and reports
the two SafeMM passes as skipped. To run just Test262 in all three allocator
modes, use:

```powershell
powershell -File tools/run-tests.ps1 -Filter GpTest262Tests -SkipPackages -Test262SafeMM
```

`-Test262All` runs the full tree in all three modes. The default process
limits are 900 s for the default allocator and 3600 s for each SafeMM pass.
Use `-TimeoutSec` to override these limits, especially for full-tree runs.

The runner loads requested helpers from generated Firefox `shell.js` sections
or standalone `harness/` files. Async tests must signal `$DONE`. The per-test
heap deadline (`--timeout-ms=N`, executable default 10000, 0 disables) covers
JS execution, including harness code and async driving. The PowerShell runner
passes 60000 ms per case because the exhaustive Unicode comment checks can
exceed the interactive budget under SafeMM. Parser and native operations that
never re-enter the evaluator are outside that deadline. Full-tree runs also
have a hard per-file wall timeout:
120 s or 30 s beyond the cooperative deadline, whichever is greater.
`--wall-timeout-ms=N` overrides it; zero disables it. A wall timeout names
the stuck file and exits with code 124 without writing expectations or a
partial report. `-Test262All` enables `--echo` and prints the progress log
path for each memory-manager mode. The executable uses a 64 MB stack for
recursive parser/evaluator cases.

## Rules

- An expectations file lists the keys of cases Guppy currently passes. A run **fails (exit 1) only if an expected pass no longer passes**. New passes are reported; record them with `--update` in the same commit as the engine change.
- Keys: `url#<n>` (n-th test object in `urltestdata.json`), `<file>#<n>` (n-th case in a `.dat` file), `<file>#<n>@<State>` (n-th tokenizer test, per initial state, e.g. `test1#5@Data`). Stable while the data is unchanged; re-importing data means regenerating expectations.
- Output never starts with `FAIL` (that marks a broken test for `tools/run-tests.ps1`); non-passing cases print as `[fail]` / `[skip]` with `--verbose`.
- Skips are explicit and reasoned (e.g. `scripted_*` cases: they expect inline script execution during parsing, which the engine does not perform; other `#script-on` cases run with scripting enabled for `<noscript>` RAWTEXT).
- Data is imported unmodified with provenance and licenses: `data/README.md`, `NOTICE`, `docs/LICENSES.md`.

## Usage

```
GpWptUrlTests.exe [--verbose] [--update] [--report=out.json] [--root=<tests\WebPlatform>]
```

`tools/run-tests.ps1` builds and runs these with the other tests (working directory = this folder, so `data/` and `expectations/` are found automatically).

The SVG adapter in `tests/Gp.Render/GpReftestTests.dpr` renders the selected
static reftests with the software sink. It embeds standalone SVG fixtures in
the HTML document pipeline and supplies viewport dimensions when the SVG omits
them. The marker-cycle crash fixture's layout flush is performed by the
adapter. The gradient pair uses WPT's one-channel-unit tolerance. The two
filter pairs allow up to 600 differing pixels with a 32-unit channel delta for
fractional-edge sampling in the software sink; all other pairs compare exactly.

## Tokenizer adapter

`Gp.Html.Tokenizer` decodes character references itself (PLAN 21.c: text states vs attribute rules); the adapter passes tokens through. DOCTYPE tokens are reported by this adapter as `name null null no-quirks`. All advertised initial states run (`Data`, `RCDATA`, `RAWTEXT`, `Script data`, `PLAINTEXT`, `CDATA section`); appropriate end tag = `lastStartTag`. Input is fed unchanged. `Feed` + `EOF` accumulates chunks; this conformance adapter feeds each complete test in one chunk.

## Baselines

| Suite | Pass | Fail | Skip | Total | Recorded |
|---|---|---|---|---|---|
| WHATWG URL | 322 | 582 | 0 | 904 | 2026-12-02 |
| html5lib tree construction | 39 | 1853 | 81 | 1973 | 2026-12-02 |
| html5lib tokenizer | 5935 | 1111 | 0 | 7046 | 2026-12-10 |
| css-parsing-tests (CSS Syntax 3) | 305 | 0 | 0 | 305 | 2026-12-13 |
| test262 (bounded subset above, runtime tree) | 1396 | 0 | 460 | 1856 | 2026-12-27 |
| test262 full set (`--all`, chunked run, runtime tree) | 15029 | 5161 | 33938 | 54128 | 2026-12-26 |

Full-set note (2026-12-26, PLAN 65.i): chunked per top-level area (`annexB`, `intl402`, `prs`, `staging`, `language`, `built-ins`) with `--timeout-ms=60000` in the default-mode exe, merged from `--report` JSONs (pass keys deduplicated; totals sum to the 54128-file enumeration). All 16 residuals from the 2026-12-17 note are closed: 14 fixed — `S12.6.2_A4_T2/T4` (block `var` shadowed the hoisted binding), the 7 Array hangs (`Trunc(±Infinity)` Int64 UB in `indexOf`/`lastIndexOf`/`slice`/`splice`, missing 2**53-1 limit guards in `unshift`/`splice`), the 3 `GeneratorPrototype` from-state-executing hangs (reentrant resume self-deadlocked; GeneratorValidate now throws and completes), the `S13.2.1_A1_T1` crash (`{$MAXSTACKSIZE 67108864}` on the runner exe) — plus 2 crashers found while chunking: `language\statements\class\subclass\builtin-objects\Number\regular-subclassing.js` (wrapper constructors only initialized `[[*Data]]` when the receiver prototype was exactly the base prototype) and `built-ins\Number\prototype\toString\S15.7.4.2_A4_T04.js` (`NumReceiver` coerced foreign objects through their `toString`, recursing when that was `Number.prototype.toString` itself). `S12.6.2_A4_T9.js` no longer exists in the tree. Two residuals are explicitly excluded (runner skips them with a reason, counted in Skip): `staging\sm\regress\regress-610026.js` (2**21 nested blocks exceed parser recursion limits even on a 64 MB stack; the cooperative deadline does not cover parsing) and `staging\sm\String\replace-math.js` (RegExp backtracker stack-overflows on the 1M-char input; the test accepts OOM, the engine must not crash). `staging\sm\TypedArray\set-same-buffer-different-source-target-types.js` passes within the 60 s budget (interpreter speed, not a bug).

URL failures: mostly `href` serialization differences and 244 inputs the spec rejects but `Gp.Url` accepts. Tree construction (2026-12-12): 1967 pass / 0 fail / 6 skip of 1973 — the skips are `scripted_*` cases requiring inline script execution; no full-conformance claim beyond the html5lib tree suite. Tokenizer failures: none in the current suite (7046/7046); `namedEntities` is clean; no initial-state skips.
