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
