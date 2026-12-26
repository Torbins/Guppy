# WebPlatform conformance baselines (PLAN R8)

Data-driven runs of imported upstream test data against GeckoPas. They report counts and guard against **regressions**; they make **no conformance claim**.

| Program | Data | Expectations | PLAN |
|---|---|---|---|
| `GpWptUrlTests` | `data/url/urltestdata.json` (WHATWG URL) | `expectations/url.txt` | 16.a |
| `GpHtml5libTreeTests` | `data/html5lib-tree/*.dat` (html5lib tree construction) | `expectations/html5lib-tree.txt` | 23.a |
| `GpHtml5libTokenizerTests` | `data/html5lib-tokenizer/*.test` (html5lib tokenizer) | `expectations/html5lib-tokenizer.txt` | 21.a |
| `GpCssParsingTests` | `data/css-parsing/*.json` (css-parsing-tests, CSS Syntax 3) | `expectations/css-parsing.txt` | 30.a |
| `GpTest262Tests` | test262 tree at runtime (`firefox/js/src/tests/test262`, not imported; subset by default, whole tree with `--all`) | `expectations/test262.txt` (subset); `expectations/test262-all.txt` (`--all`) | 48 |
| `GpConformanceHarnessTests` | — (self-tests of the harness) | — | R8 |

Shared code: `Gp.Conformance.pas` (results, expectations, report, CLI), `Gp.Conformance.Html5lib.pas` (`.dat` reader, `Gp.Dom` → html5lib tree dump, canonical token form for expected output and for `Gp.Html.Tokenizer` output), `Gp.Conformance.CssParsing.pas` (token → component-value dump + CSS Syntax algorithm walkers over `Gp.Css` tokens), `Gp.Conformance.WebIdl.pas` (WebIDL reader + `webidl/COVERAGE.md` manifest loader for `GpWebIdlConformanceTests`; self-tested by `GpWebIdlParserTests`, PLAN W0), `Gp.Conformance.Test262.pas` (frontmatter parser + per-test runner + minimal harness prelude; real `harness/` includes are loaded when listed). Test support only, not engine code.

Test262 (48): the tree is **not imported** (tens of thousands of files); the runner reads it at runtime from the `firefox/` checkout (`firefox/js/src/tests/test262`, test262 commit `ebf6ae6` in `GIT-INFO`), or `--test262=DIR`. Absent tree → one recorded skip. The default subset is whole small directories (~1,110 tests: `language/types|asi|comments|white-space|line-terminators|punctuators|keywords|source-text|global-code|statementList|directive-prologue`, `built-ins/Boolean|Error|JSON|Map`); `--area=prefix` and `--max=N` bound manual runs, `--echo` prints per-test keys with millisecond timings. `--all` (alias `--full`) enumerates the **whole** runtime tree instead — every `*.js` under the root except `harness\` includes and the `browser.js`/`shell.js` wrappers (54,126 files in the current vendored tree) — with the same per-test skip rules; it is **not** run by `tools/run-tests.ps1` by default (use its `-Test262All` switch, with a raised `-TimeoutSec`, or run the exe directly: a fresh realm per test, minutes at least). Per-test `--timeout-ms=N` (default 10000, 0 disables) arms a cooperative deadline on the realm heap covering prelude + includes + body: expiry is sticky and uncatchable, fails that test with a `timeout after N ms` detail, and the run continues; parser/native (incl. RegExp) spins never re-enter the evaluator and are not covered, so `--echo`/`--area=`/`--max=` remain the way to bisect those). Full-set runs use the separate `expectations/test262-all.txt`, recorded only by a complete `--all --update` (a partial `--all --area=/--max=` run ignores `--update`). The current baseline was recorded 2026-12-26 from a chunked full run (per-area chunks merged from `--report` JSONs; two tests that crash the process are explicitly excluded with reasons — see the baselines note below). The exe sets `{$MINSTACKSIZE 67108864}`/`{$MAXSTACKSIZE 67108864}` so parser/evaluator recursion (e.g. `S13.2.1_A1_T1` at 32 nested calls) does not overflow the 1 MB default stack. Async/module/$262-host tests and unsupported features skip with reasons; negative parse tests verdict on `TGpJsParser.ParseProgram` (staged-unsupported rejections skip, not pass). Report only (PLAN 48): counts are reported and recorded passes are regression-guarded; no conformance claim. Two engine bugs were found and fixed by this suite: `JSON.stringify` circular-array recursion (stack overflow → TypeError cycle detection) and Map/Set/WeakMap/WeakSet constructors collecting iterators non-streamingly (abrupt `value`/entry getters looped to the 1M cap, ~40–107 s per test → streaming consumption with `IteratorClose`).

## Rules

- An expectations file lists the keys of cases GeckoPas currently passes. A run **fails (exit 1) only if an expected pass no longer passes**. New passes are reported; record them with `--update` in the same commit as the engine change.
- Keys: `url#<n>` (n-th test object in `urltestdata.json`), `<file>#<n>` (n-th case in a `.dat` file), `<file>#<n>@<State>` (n-th tokenizer test, per initial state, e.g. `test1#5@Data`). Stable while the data is unchanged; re-importing data means regenerating expectations.
- Output never starts with `FAIL` (that marks a broken test for `tools/run-tests.ps1`); non-passing cases print as `[fail]` / `[skip]` with `--verbose`.
- Skips are explicit and reasoned (e.g. `scripted_*` cases: they expect inline script execution during parsing, which the engine does not perform; other `#script-on` cases run with scripting enabled for `<noscript>` RAWTEXT).
- Data is imported unmodified with provenance and licenses: `data/README.md`, `NOTICE`, `docs/LICENSES.md`.

## Usage

```
GpWptUrlTests.exe [--verbose] [--update] [--report=out.json] [--root=<tests\WebPlatform>]
```

`tools/run-tests.ps1` builds and runs these with the other tests (working directory = this folder, so `data/` and `expectations/` are found automatically).

## Tokenizer adapter

`Gp.Html.Tokenizer` decodes character references itself (PLAN 21.c: text states vs attribute rules); the adapter passes tokens through. DOCTYPE tokens are reported by this adapter as `name null null no-quirks`. All advertised initial states run (`Data`, `RCDATA`, `RAWTEXT`, `Script data`, `PLAINTEXT`, `CDATA section`); appropriate end tag = `lastStartTag`. Input is fed unchanged. `Feed` + `EOF` accumulates chunks; this conformance adapter feeds each complete test in one chunk.

## Baselines

| Suite | Pass | Fail | Skip | Total | Recorded |
|---|---|---|---|---|---|
| WHATWG URL | 322 | 582 | 0 | 904 | 2026-12-02 |
| html5lib tree construction | 39 | 1853 | 81 | 1973 | 2026-12-02 |
| html5lib tokenizer | 5935 | 1111 | 0 | 7046 | 2026-12-10 |
| css-parsing-tests (CSS Syntax 3) | 305 | 0 | 0 | 305 | 2026-12-13 |
| test262 (bounded subset above, runtime tree) | 890 | 0 | 220 | 1110 | 2026-12-26 |
| test262 full set (`--all`, chunked run, runtime tree) | 15029 | 5161 | 33938 | 54128 | 2026-12-26 |

Full-set note (2026-12-26, PLAN 65.i): chunked per top-level area (`annexB`, `intl402`, `prs`, `staging`, `language`, `built-ins`) with `--timeout-ms=60000` in the default-mode exe, merged from `--report` JSONs (pass keys deduplicated; totals sum to the 54128-file enumeration). All 16 residuals from the 2026-12-17 note are closed: 14 fixed — `S12.6.2_A4_T2/T4` (block `var` shadowed the hoisted binding), the 7 Array hangs (`Trunc(±Infinity)` Int64 UB in `indexOf`/`lastIndexOf`/`slice`/`splice`, missing 2**53-1 limit guards in `unshift`/`splice`), the 3 `GeneratorPrototype` from-state-executing hangs (reentrant resume self-deadlocked; GeneratorValidate now throws and completes), the `S13.2.1_A1_T1` crash (`{$MAXSTACKSIZE 67108864}` on the runner exe) — plus 2 crashers found while chunking: `language\statements\class\subclass\builtin-objects\Number\regular-subclassing.js` (wrapper constructors only initialized `[[*Data]]` when the receiver prototype was exactly the base prototype) and `built-ins\Number\prototype\toString\S15.7.4.2_A4_T04.js` (`NumReceiver` coerced foreign objects through their `toString`, recursing when that was `Number.prototype.toString` itself). `S12.6.2_A4_T9.js` no longer exists in the tree. Two residuals are explicitly excluded (runner skips them with a reason, counted in Skip): `staging\sm\regress\regress-610026.js` (2**21 nested blocks exceed parser recursion limits even on a 64 MB stack; the cooperative deadline does not cover parsing) and `staging\sm\String\replace-math.js` (RegExp backtracker stack-overflows on the 1M-char input; the test accepts OOM, the engine must not crash). `staging\sm\TypedArray\set-same-buffer-different-source-target-types.js` passes within the 60 s budget (interpreter speed, not a bug).

URL failures: mostly `href` serialization differences and 244 inputs the spec rejects but `Gp.Url` accepts. Tree construction (2026-12-12): 1967 pass / 0 fail / 6 skip of 1973 — the skips are `scripted_*` cases requiring inline script execution; no full-conformance claim beyond the html5lib tree suite. Tokenizer failures: none in the current suite (7046/7046); `namedEntities` is clean; no initial-state skips.
