# WebPlatform conformance baselines (PLAN R8)

Data-driven runs of imported upstream test data against GeckoPas. They report counts and guard against **regressions**; they make **no conformance claim**.

| Program | Data | Expectations | PLAN |
|---|---|---|---|
| `GpWptUrlTests` | `data/url/urltestdata.json` (WHATWG URL) | `expectations/url.txt` | 16.a |
| `GpHtml5libTreeTests` | `data/html5lib-tree/*.dat` (html5lib tree construction) | `expectations/html5lib-tree.txt` | 23.a |
| `GpHtml5libTokenizerTests` | `data/html5lib-tokenizer/*.test` (html5lib tokenizer) | `expectations/html5lib-tokenizer.txt` | 21.a |
| `GpCssParsingTests` | `data/css-parsing/*.json` (css-parsing-tests, CSS Syntax 3) | `expectations/css-parsing.txt` | 30.a |
| `GpConformanceHarnessTests` | — (self-tests of the harness) | — | R8 |

Shared code: `Gp.Conformance.pas` (results, expectations, report, CLI), `Gp.Conformance.Html5lib.pas` (`.dat` reader, `Gp.Dom` → html5lib tree dump, canonical token form for expected output and for `Gp.Html.Tokenizer` output), `Gp.Conformance.CssParsing.pas` (token → component-value dump + CSS Syntax algorithm walkers over `Gp.Css` tokens), `Gp.Conformance.WebIdl.pas` (WebIDL reader + `webidl/COVERAGE.md` manifest loader for `GpWebIdlConformanceTests`; self-tested by `GpWebIdlParserTests`, PLAN W0). Test support only, not engine code.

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

URL failures: mostly `href` serialization differences and 244 inputs the spec rejects but `Gp.Url` accepts. Tree construction (2026-12-12): 1967 pass / 0 fail / 6 skip of 1973 — the skips are `scripted_*` cases requiring inline script execution; no full-conformance claim beyond the html5lib tree suite. Tokenizer failures: none in the current suite (7046/7046); `namedEntities` is clean; no initial-state skips.
