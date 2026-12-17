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

Test262 (48): the tree is **not imported** (tens of thousands of files); the runner reads it at runtime from the `firefox/` checkout (`firefox/js/src/tests/test262`, test262 commit `ebf6ae6` in `GIT-INFO`), or `--test262=DIR`. Absent tree → one recorded skip. The default subset is whole small directories (~1,110 tests: `language/types|asi|comments|white-space|line-terminators|punctuators|keywords|source-text|global-code|statementList|directive-prologue`, `built-ins/Boolean|Error|JSON|Map`); `--area=prefix` and `--max=N` bound manual runs, `--echo` prints per-test keys with millisecond timings. `--all` (alias `--full`) enumerates the **whole** runtime tree instead — every `*.js` under the root except `harness\` includes and the `browser.js`/`shell.js` wrappers (54,126 files in the current vendored tree) — with the same per-test skip rules; it is **not** run by `tools/run-tests.ps1` by default (use its `-Test262All` switch, with a raised `-TimeoutSec`, or run the exe directly: a fresh realm per test, minutes at least). Per-test `--timeout-ms=N` (default 10000, 0 disables) arms a cooperative deadline on the realm heap covering prelude + includes + body: expiry is sticky and uncatchable, fails that test with a `timeout after N ms` detail, and the run continues; parser/native (incl. RegExp) spins never re-enter the evaluator and are not covered, so `--echo`/`--area=`/`--max=` remain the way to bisect those). Full-set runs use the separate `expectations/test262-all.txt`, recorded only by a complete `--all --update` (a partial `--all --area=/--max=` run ignores `--update`). The current baseline was recorded 2026-12-17 from a chunked full run (the single-process run cannot complete yet: 11 external hangs + 1 crash are excluded from it — see the baselines note below). Async/module/$262-host tests and unsupported features skip with reasons; negative parse tests verdict on `TGpJsParser.ParseProgram` (staged-unsupported rejections skip, not pass). Report only (PLAN 48): counts are reported and recorded passes are regression-guarded; no conformance claim. Two engine bugs were found and fixed by this suite: `JSON.stringify` circular-array recursion (stack overflow → TypeError cycle detection) and Map/Set/WeakMap/WeakSet constructors collecting iterators non-streamingly (abrupt `value`/entry getters looped to the 1M cap, ~40–107 s per test → streaming consumption with `IteratorClose`).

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
| test262 (bounded subset above, runtime tree) | 658 | 233 | 219 | 1110 | 2026-12-17 |
| test262 full set (`--all`, chunked run, runtime tree) | 12906 | 7300 | 33908 | 54126 | 2026-12-17 |

Full-set note (2026-12-17): of the 42 cooperative-timeout failures, 37 now pass and 5 remain timeout failures (in Fail); 10 external hangs and 1 crash are excluded from `test262-all.txt` (baseline records pass keys only): hangs are `built-ins\Array\prototype\indexOf\15.4.4.14-5-{12,16}.js`, `built-ins\Array\prototype\splice\throws-if-integer-limit-exceeded.js`, `built-ins\Array\prototype\unshift\{clamps-to-integer-limit,length-near-integer-limit,throws-if-integer-limit-exceeded}.js`, `built-ins\GeneratorPrototype\{next,return,throw}\from-state-executing.js`, `staging\sm\Array\unshift-01.js`; remaining timeout failures are `language\statements\while\S12.6.2_A4_{T2,T4,T9}.js`, `staging\sm\regress\regress-610026.js`, `staging\sm\TypedArray\set-same-buffer-different-source-target-types.js`; crash is `language\statements\function\S13.2.1_A1_T1.js` (eval heap, no deadline). Default-mode exe, `--timeout-ms=10000`; results gathered per area/subarea chunk (per-file isolation in poisoned directories), deduplicated by key, coverage verified 54110/54126 against the tree enumeration (16 residuals excluded).

URL failures: mostly `href` serialization differences and 244 inputs the spec rejects but `Gp.Url` accepts. Tree construction (2026-12-12): 1967 pass / 0 fail / 6 skip of 1973 — the skips are `scripted_*` cases requiring inline script execution; no full-conformance claim beyond the html5lib tree suite. Tokenizer failures: none in the current suite (7046/7046); `namedEntities` is clean; no initial-state skips.
