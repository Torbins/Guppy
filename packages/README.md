# Packages

- `Guppy.dpk` — engine core; `requires rtl` only (framework-free).
- `Guppy.Skia.dpk` — shared SVG path painting for the VCL and FMX Skia sinks; build after `Guppy.dpk` and before either UI package.
- `Guppy.Vcl.dpk` — VCL sinks (`Gp.PngImage.Vcl`, `Gp.RendererVcl`, `Gp.RendererDirect2D`, `Gp.RendererSkia`); requires `vcl` (the Skia unit additionally links the RTL `Skia.Package.VCL` via `Vcl.Skia`, PLAN 41.a).
- `Guppy.Fmx.dpk` — FMX sinks (`Gp.RendererFmx`, `Gp.PngImage.Fmx`); requires `fmx`.

Win64 first. No `xul.dll`, no `XPCOM`, no `SpiderMonkey`, no C++ shim.

## Build of record

`.dpk` + `dcc64`, run by `tools/run-tests.ps1` (clean out-of-tree output). Manual build:

```
dcc64 -B -NSSystem;System.Win;Winapi;Vcl;Vcl.Imaging;FMX;Data Guppy.dpk
```

`.dproj` files are **not committed** (PLAN R7): the IDE generates them with machine-local paths. Open the `.dpk` in the IDE to create a local `.dproj`. Never commit `.dproj.local`, `.dsk`, `__history`, `__recovery`, `.dcu`, `.dcp`, `.bpl`.
