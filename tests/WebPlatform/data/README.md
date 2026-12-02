# Conformance test data (imported, unmodified)

Data only — never compiled or linked into GeckoPas. Files are byte-exact copies (`-text` in `.gitattributes`); do not edit them. To refresh, copy again from a newer upstream and update the commit below and the expectation files.

Imported 2026-12-02 from the local `firefox/` checkout, commit `46b47ff24af5662c33b8651a14f683c6eb03b1f6` (2026-11-29).

| Directory | Upstream path in `firefox/` | Origin | License |
|---|---|---|---|
| `url/urltestdata.json` | `testing/web-platform/tests/url/resources/urltestdata.json` | web-platform-tests (WHATWG URL) | 3-Clause BSD, `LICENSE-wpt.md` |
| `html5lib-tree/*.dat` (62 files) | `testing/web-platform/tests/html/syntax/parsing/resources/*.dat` | html5lib-tests tree-construction, via web-platform-tests | MIT, `html5lib-tree/LICENSE-html5lib.txt`; WPT packaging 3-Clause BSD, `LICENSE-wpt.md` |
| `html5lib-tree/FORMAT.md` | `testing/web-platform/tests/html/syntax/parsing/resources/README.md` | web-platform-tests | 3-Clause BSD |
| `html5lib-tree/LICENSE-html5lib.txt` | `parser/htmlparser/tests/mochitest/html5lib_tree_construction/html5lib_license.txt` | html5lib | MIT (license text) |
| `LICENSE-wpt.md` | `testing/web-platform/tests/LICENSE.md` | web-platform-tests | license text |

Not imported: html5lib **tokenizer** tests (`*.test` JSON) are not present in the `firefox/` checkout (PLAN 21.a needs them from upstream html5lib-tests).
