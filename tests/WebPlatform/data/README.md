# Conformance test data (imported, unmodified)

Data only — never compiled or linked into Guppy. Files are byte-exact copies (`-text` in `.gitattributes`); do not edit them. To refresh, copy again from a newer upstream and update the commit below and the expectation files.

Imported 2026-12-02 from the local `firefox/` checkout, commit `46b47ff24af5662c33b8651a14f683c6eb03b1f6` (2026-11-29).

| Directory | Upstream path in `firefox/` | Origin | License |
|---|---|---|---|
| `url/urltestdata.json` | `testing/web-platform/tests/url/resources/urltestdata.json` | web-platform-tests (WHATWG URL) | 3-Clause BSD, `LICENSE-wpt.md` |
| `html5lib-tree/*.dat` (62 files) | `testing/web-platform/tests/html/syntax/parsing/resources/*.dat` | html5lib-tests tree-construction, via web-platform-tests | MIT, `html5lib-tree/LICENSE-html5lib.txt`; WPT packaging 3-Clause BSD, `LICENSE-wpt.md` |
| `html5lib-tree/FORMAT.md` | `testing/web-platform/tests/html/syntax/parsing/resources/README.md` | web-platform-tests | 3-Clause BSD |
| `html5lib-tree/LICENSE-html5lib.txt` | `parser/htmlparser/tests/mochitest/html5lib_tree_construction/html5lib_license.txt` | html5lib | MIT (license text) |
| `LICENSE-wpt.md` | `testing/web-platform/tests/LICENSE.md` | web-platform-tests | license text |

Downloaded 2026-12-03 (approved by the project owner) from upstream html5lib-tests, `https://github.com/html5lib/html5lib-tests`, commit `c5495c539ca8a79c3c5107f5f14010bcff9a35d5` (2026-11-05):

| Directory | Upstream path | License |
|---|---|---|
| `html5lib-tokenizer/*.test` (13 files) | `tokenizer/*.test` | MIT, `html5lib-tokenizer/LICENSE-html5lib-tests.txt` |
| `html5lib-tokenizer/FORMAT.md` | `tokenizer/README.md` | MIT |
| `html5lib-tokenizer/LICENSE-html5lib-tests.txt` | `LICENSE` | license text |

Not imported: `tokenizer/xmlViolation.test` (expects XML-infoset coercion, not browser tokenization).

Downloaded 2026-12-13 from upstream css-parsing-tests, `https://github.com/SimonSapin/css-parsing-tests`, commit `203ce36bffd617db7f118c551e32794561fb273d`:

| Directory | Upstream path | License |
|---|---|---|
| `css-parsing/*.json` (10 files: syntax + `An+B`) | repo root `*.json` | CC0 public domain, `css-parsing/LICENSE-css-parsing-tests.txt` |
| `css-parsing/LICENSE-css-parsing-tests.txt` | `LICENSE` | license text |

Not imported: `color_*.json` (CSS Color syntax; tracked with step 33.b), `generate_color_json.py`.

`svg-reftests/` contains unmodified fixtures and their references from
[web-platform-tests @ `70b4854e7f37705a169be05bd59b816d4fc5aeaa`](https://github.com/web-platform-tests/wpt/tree/70b4854e7f37705a169be05bd59b816d4fc5aeaa).
Upstream paths are preserved relative to that directory. The 3-Clause BSD
license is in `svg-reftests/LICENSE.md`; `CheckUpstreamSvg` in `GpReftestTests`
lists the selected pairs and crash fixtures.

`mathml-reftests/` contains eight unmodified WPT reference pairs from the Firefox
checkout at `46b47ff24af5662c33b8651a14f683c6eb03b1f6`,
under `testing/web-platform/tests/mathml/presentation-markup/`. The 3-Clause BSD
license is in `mathml-reftests/LICENSE.md`. `CheckUpstreamMathML` in
`GpReftestTests` runs the static render comparisons; it does not execute the
feature-detection scripts or fetch external fonts.

Copied 2026-12-13 from the local `firefox/` checkout (vendored ICU4X test data):

| Directory | Upstream path in `firefox/` | Origin | License |
|---|---|---|---|
| `unicode/LineBreakTest.txt` | `third_party/rust/icu_segmenter/tests/testdata/LineBreakTest.txt` | Unicode 15.1 line-break test (untailored LB25) | Unicode License V3, `unicode/LICENSE-unicode.txt` |
| `unicode/GraphemeBreakTest.txt` | `third_party/rust/icu_segmenter/tests/testdata/GraphemeBreakTest.txt` | Unicode 17.0 grapheme-cluster-break test | Unicode License V3, `unicode/LICENSE-unicode.txt` |
| `unicode/LICENSE-unicode.txt` | `third_party/rust/icu_segmenter/LICENSE` | license text | Unicode License V3 |
