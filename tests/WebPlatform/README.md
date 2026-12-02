# WebPlatform conformance baselines (PLAN R8)

Data-driven runs of imported upstream test data against GeckoPas. They report counts and guard against **regressions**; they make **no conformance claim**.

| Program | Data | Expectations | PLAN |
|---|---|---|---|
| `GpWptUrlTests` | `data/url/urltestdata.json` (WHATWG URL) | `expectations/url.txt` | 16.a |
| `GpHtml5libTreeTests` | `data/html5lib-tree/*.dat` (html5lib tree construction) | `expectations/html5lib-tree.txt` | 23.a |
| `GpConformanceHarnessTests` | — (self-tests of the harness) | — | R8 |

Shared code: `Gp.Conformance.pas` (results, expectations, report, CLI), `Gp.Conformance.Html5lib.pas` (`.dat` reader, `Gp.Dom` → html5lib tree dump). Test support only, not engine code.

## Rules

- An expectations file lists the keys of cases GeckoPas currently passes. A run **fails (exit 1) only if an expected pass no longer passes**. New passes are reported; record them with `--update` in the same commit as the engine change.
- Keys: `url#<n>` (n-th test object in `urltestdata.json`), `<file>#<n>` (n-th case in a `.dat` file). Stable while the data is unchanged; re-importing data means regenerating expectations.
- Output never starts with `FAIL` (that marks a broken test for `tools/run-tests.ps1`); non-passing cases print as `[fail]` / `[skip]` with `--verbose`.
- Skips are explicit and reasoned (e.g. `#script-on`: no scripting; SVG/MathML fragment contexts: no namespaces).
- Data is imported unmodified with provenance and licenses: `data/README.md`, `NOTICE`, `docs/LICENSES.md`.

## Usage

```
GpWptUrlTests.exe [--verbose] [--update] [--report=out.json] [--root=<tests\WebPlatform>]
```

`tools/run-tests.ps1` builds and runs these with the other tests (working directory = this folder, so `data/` and `expectations/` are found automatically).

## Baseline 2026-12-02

| Suite | Pass | Fail | Skip | Total |
|---|---|---|---|---|
| WHATWG URL | 322 | 582 | 0 | 904 |
| html5lib tree construction | 39 | 1853 | 81 | 1973 |

URL failures: mostly `href` serialization differences and 244 inputs the spec rejects but `Gp.Url` accepts. Tree failures: mostly the missing implied `<html>`/`<head>`/`<body>` (PLAN 23.b). html5lib **tokenizer** tests (PLAN 21.a) are not imported: the data is not in the `firefox/` checkout.
