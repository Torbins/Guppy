# Packages

- `GeckoPas.dpk` — engine core; `requires rtl` only (framework-free).
- `GeckoPas.Vcl.dpk` — VCL sinks (`Gp.PngImage.Vcl`, `Gp.RendererVcl`, `Gp.RendererDirect2D`, `Gp.RendererSkia`); requires `vcl` (the Skia unit additionally links the RTL `Skia.Package.VCL` via `Vcl.Skia`, PLAN 41.a).
- `GeckoPas.Fmx.dpk` — FMX sinks (`Gp.RendererFmx`, `Gp.PngImage.Fmx`); requires `fmx`.

Win64 first. No `xul.dll`, no `XPCOM`, no `SpiderMonkey`, no C++ shim.

## Build of record

`.dpk` + `dcc64`, run by `tools/run-tests.ps1` (clean out-of-tree output). Manual build:

```
dcc64 -B -NSSystem;System.Win;Winapi;Vcl;Vcl.Imaging;FMX;Data GeckoPas.dpk
```

`.dproj` files are **not committed** (PLAN R7): the IDE generates them with machine-local paths. Open the `.dpk` in the IDE to create a local `.dproj`. Never commit `.dproj.local`, `.dsk`, `__history`, `__recovery`, `.dcu`, `.dcp`, `.bpl`.
