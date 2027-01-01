# Text tests

Run `tools/run-tests.ps1 -Filter '*Text*'` for the portable suite. The Win64
installed-font check reads Segoe UI via DirectWrite. The native HarfBuzz checks
report a skip unless run in required mode.

## B1 HarfBuzz

From an x64 Visual Studio Developer PowerShell with MSVC, CMake, Ninja and
`dcc64` on `PATH`, run:

```powershell
git clone --depth 1 --branch 12.3.2 https://github.com/harfbuzz/harfbuzz.git C:\dev\harfbuzz-12.3.2
.\tests\Gp.Text\run-harfbuzz-b1.ps1 -HarfBuzzSource C:\dev\harfbuzz-12.3.2
```

The runner builds a Release DLL and a separate C ABI probe in its output
directory, then runs the Delphi test with the default allocator and both
SafeMM guard modes. Missing inputs, an unavailable DLL, or missing native
execution fail the required run. Install Segoe UI and Cambria Math from
Windows for the installed-font checks. Cambria Math exercises a nonzero face
index in the installed Cambria collection.

The memory fixture is [`TTC.ttc`](https://github.com/harfbuzz/harfbuzz/blob/b42511e071162fe76102f613a6ccc009726c99af/test/shape/data/in-house/fonts/TTC.ttc),
read directly from the pinned HarfBuzz checkout. It identifies itself as
“Test TTF”, copyright © 2015 FontTools, “No rights reserved”, and links to the
[FontTools license](https://github.com/fonttools/fonttools/blob/main/LICENSE).
The runner checks its SHA-256. The test overwrites and releases the input
before shaping face 1, checks glyph IDs, UTF-16 clusters and advances, and
draws one outline.

Verified on Win64 Windows build 26200 with Delphi 37.0 and MSVC 19.52.37032:
8/8 checks passed, including all three allocator modes. The probe checked 21
ABI values and a cubic callback; DirectWrite returned Cambria Math at face
index 1. The tested DLL SHA-256 was
`a14b40be0f42c0e9ce7c09e0edb4906f521b736b1fd981de071ae071cc44231e`.
The standard Win64 regression run passed 526/526 checks; the filtered text
and renderer runs passed 24/24 and 39/39, respectively. The standard run
skipped the opt-in native HarfBuzz checks and the two SafeMM Test262 runs.

## B2 positioned runs

For `hb-shape` comparisons, build the CLI and DLL together from the same
pinned HarfBuzz checkout as B1. In an x64 Visual Studio Developer PowerShell
with Meson, Ninja, Python, and `dcc64` on `PATH`:

```powershell
meson setup C:\dev\harfbuzz-oracle C:\dev\harfbuzz-12.3.2 --buildtype=release `
  --default-library=shared --wrap-mode=default --force-fallback-for=glib `
  -Dauto_features=disabled -Dtests=disabled -Ddocs=disabled -Dutilities=enabled `
  -Dglib=enabled -Dglib:default_library=static -Dglib:tests=false
meson compile -C C:\dev\harfbuzz-oracle hb-shape
.\tests\Gp.Text\run-harfbuzz-b2.ps1 -HarfBuzzSource C:\dev\harfbuzz-12.3.2 `
  -MesonBuild C:\dev\harfbuzz-oracle
```

The Meson wraps fetch GLib and its pinned dependencies for this test build.
The runner puts `hb-shape.exe` next to the exact DLL it passes to the Delphi
test. It converts the CLI's code-point-relative clusters to absolute UTF-16
indices, uses 64 units per CSS pixel, and reverses the CLI's Y axis. It
compares glyph IDs, clusters, advances, offsets and unsafe-to-break flags
with all three allocators. It also checks run direction, font metrics,
retained face identity and invalid UTF-16 slices.

Fonts are read directly from the pinned HarfBuzz test tree: the Roboto
ligature, mark and variable subsets; the SIL OFL Noto Nastaliq Urdu and Lohit
Devanagari fonts; Adobe's Apache-2.0 `cmap12_font1.otf`; and B1's `TTC.ttc`.
The runner lists the exact filenames. This test build and its fixtures are
separate from the distributable B1 DLL.

Verified with Delphi 37.0, MSVC 19.52.37032, and Meson 1.12.1 on Win64 Windows
build 26200. The required runner passed 8/8 checks: all 36 glyphs in ten
cases matched in every allocator mode. The shared oracle DLL SHA-256 was
`0b56ce24cd2760510db12172d1a852eaf6cf4291d46c1c5575575de43ab2c886`.
The B1 regression run also passed 8/8 with the expanded 34-value C ABI probe.
The filtered text suite passed 24/24 checks and the standard Win64 regression
suite passed 526/526. The standard run skips the opt-in native checks and
the two SafeMM Test262 runs.

## B3 layout and paint

Set the paths to the B1 Win64 Release DLL and B2 ligature fixture, then run
the render integration test in all three allocator modes:

```powershell
$env:GP_HARFBUZZ_B3_DLL = 'C:\path\to\harfbuzz.dll'
$env:GP_HARFBUZZ_B3_FONT = 'C:\dev\harfbuzz-12.3.2\test\api\fonts\Roboto-Regular.gsub.fil.ttf'
.\tools\run-tests.ps1 -Filter GpRender39Tests -SkipPackages
```

The test also requires installed Arial for fallback. It verifies a late face
change on an attached viewport, wrapping without splitting clusters, DOM range
hits on either side of an `ffi` ligature, partial ligature selection, mixed bidi
and marks, SVG text on a path, and fractional software coverage. When Direct2D
is available, the test rasterizes the same display item and compares ink
placement. The standard run leaves the opt-in DLL test disabled.

Verified on Win64 with Delphi 37.0 and HarfBuzz 12.3.2: the integration test
and Direct2D comparison passed in all three allocator modes. The viewport
regression passed 3/3, the B1 ABI and lifetime checks passed in all three
allocator modes, and the B2 oracle regression passed 8/8.
The standard Win64 regression suite passed 526/526 checks.

## B3.1 browser default

Run the browser test with the B1 Win64 Release DLL:

```powershell
.\tests\Gp.Text\run-harfbuzz-b31.ps1 -HarfBuzzDll C:\path\to\harfbuzz.dll
```

The runner builds the browser tests in all three allocator modes and runs
copies of each executable in isolated directories with a valid, missing, or
incompatible application DLL. The missing-DLL scenario keeps a valid DLL in
the working directory to verify that the browser only loads beside the
executable. The test covers the reported fallback reason, an explicit GDI
browser alongside the default one, frame text, fallback for a missing glyph,
and software/Direct2D paint from the same browser display list.

Verified on Win64 with Delphi 37.0 and HarfBuzz 12.3.2: all nine B3.1
scenario runs passed. Direct2D bitmap and hardware window targets passed in
all three allocator modes. The browser regression also passed with the
pinned DLL installed, and the B3 integration passed in all three modes.
The standard Win64 regression suite passed 526/526 checks, including all
four package builds.

## B3.2 itemization, line breaks and stylesheet fonts

The ordinary browser test covers fallback of a whole grapheme with a combining
mark, inherited language, and new contextual glyphs on both sides of a legal
unsafe line break. It uses a deterministic shaper for those checks.

Pass the B2 Roboto fixture to the B3.1 runner to also exercise the HarfBuzz
browser path in each allocator mode:

```powershell
.\tests\Gp.Text\run-harfbuzz-b31.ps1 -HarfBuzzDll C:\path\to\harfbuzz.dll `
  -FontFixture C:\dev\harfbuzz-12.3.2\test\api\fonts\Roboto-Regular.gsub.fil.ttf
```

The browser tests check distinct scripts in one bidi span, a missing
supplementary cluster, new layout geometry after adding `@font-face`, relative
URLs in linked and imported stylesheets, and document isolation.

Verified on Win64 with Delphi 37.0 and HarfBuzz 12.3.2 in all three allocator
modes. The nine B3.1 DLL scenarios and the native B3 layout and paint checks
also passed, and the B2 oracle still matched all 36 glyphs.
The standard Win64 suite passed 526/526 checks, including all four package builds.

## B3.3 SVG placement and caret geometry

Use the [B3 integration command](#b3-layout-and-paint) to run `GpRender39Tests`
with the pinned DLL and Roboto fixture. `B3.3 text caret PASS` covers SVG
positions inside `ffi`, bidi across `tspan` boundaries, SVG and HTML collapsed
whitespace offsets, a rotated CSS ancestor, and the interior caret in an
unbroken ligature on a rotated text path. The ordinary test also checks
transformed caret hits and collapsed whitespace with explicit GDI.

Verified with HarfBuzz 12.3.2 in all three Win64 allocator modes. The SVG
reftests, viewport tests, and B3.1/B3.2 browser checks also passed.
The standard Win64 suite passed 526/526 checks, including all four package builds.

## B3.4 asynchronous stylesheet fonts

The [B3.1 browser command](#b31-browser-default) also runs the B3.4 integration
case when `-FontFixture` is supplied. To include real WOFF and WOFF2 decoding,
pass `-WoffFixture` and `-Woff2Fixture`. The optional Firefox source tree has
fixtures at `testing/web-platform/tests/css/css-writing-modes/support/DejaVuSerif-webfont.woff`
and `testing/web-platform/tests/css/WOFF2/support/valid-001.woff2`.

`B3.4 PASS` exercises a delayed fetch with `swap` and `optional`, font readiness
and relayout, JavaScript `document.fonts` promises, two Unicode subsets of the
same family, malformed and cross-origin responses, a CORS-approved redirect,
and navigation during a pending load.

Verified with HarfBuzz 12.3.2 and both WOFF fixtures in all three Win64
allocator modes. The standard Win64 suite passed 526/526 checks, including
all four package builds.
