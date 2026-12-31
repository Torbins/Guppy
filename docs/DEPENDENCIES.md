# Dependency inventory

## Current tracked source

- Guppy itself: MPL-2.0; no third-party source incorporated in initial skeleton.
- `firefox/`: ignored read-only Gecko reference; not linked; not distributed; not required at build time.
- `llvm-project/`: ignored upstream LLVM source checkout for optional LLVM 24 JIT; not linked as source from `firefox`; not edited; not required unless LLVM JIT is enabled. Build separately from pinned source.

## Always-required runtime baseline

- Embarcadero Delphi Win64 RTL.
- Windows OS APIs.
- No `xul.dll`, `mozglue.dll`, `nss3.dll`, `gkcodecs.dll`, `lgpllibs.dll`, `omni.ja`, XPCOM, SpiderMonkey, `JSContext`, `jsval`, Gecko runtime, C++ shim.
- No external JavaScript engine.
- No LLVM runtime for pure-Pascal `Gp.Js`; LLVM is optional.
- `System.Net.HttpClient` (Delphi RTL) — default `http:`/`https:` transport for `Gp.Net` (step 19). On Windows this is implemented on top of WinHTTP; no external DLL is required. An alternative WinHTTP (`Winapi.WinHTTP`) sink may be substituted behind `IGpHttpSink` without changing `TGpHttpClient`. Concrete `TGpHttpSinkHttpClient.ValidateServerCertificateCallback` passes through server-certificate validation; no external TLS package is added.
- Windows GDI (`Winapi.Windows` + `gdi32.dll` `AddFontMemResourceEx`/`RemoveFontMemResourceEx`) — font enumeration, glyph indices/advances, ascent/descent, and memory-font loading for `Gp.Text` (step 38). OS font shaping only; no DirectWrite/HarfBuzz/FreeType is linked by `Gp.Text`. An installed `IGpFontSink` supplies widths and can implement `IGpFontMetricsSink` for baselines. Without those interfaces, layout uses a 0.5em grapheme advance or an estimated ascent/descent, respectively.
- Image decoding (step 39.c) is behind `IGpImageSink` (`TGpImageDecoder.Sink`); framework units register a decoder on init and the core PNG decoder (System.ZLib) remains the fallback. PNG encoding is likewise headless in core since 40.b: the `TGpPngImage` base class encodes RGB8/filter-0 via `System.ZLib` deflate + CRC32 (documented choice: same zlib as the decoder, no new dependency); registered VCL/FMX backends take precedence when linked. Registered decoders: VCL `TPngImage` for opaque PNGs, `TJPEGImage` and `TGIFImage` (`Gp.Image.Vcl`, in `Guppy.Vcl`; transparent PNGs use the core decoder to retain straight alpha); FMX `TBitmap.LoadFromStream` codec manager — WIC codecs on Windows (`Gp.Image.Fmx`, in `Guppy.Fmx`); Windows Imaging Component via COM (`windowscodecs.dll`, `Gp.RendererDirect2D` WIC sink — PNG/JPEG/GIF/WebP/BMP where OS codecs exist); Skia4Delphi `TSkImage.MakeFromEncoded` (`Gp.RendererSkia`, in `Guppy.Vcl`; `System.Skia`/`Vcl.Skia` are RTL units of the shipped `Skia.Package.VCL` — no separate Skia4Delphi install needed, runtime-tested since 41.a). No image-codec DLL beyond OS/framework components is linked; no Gecko `gkcodecs`.

## Proposed optional rendering libraries

The [rendering plan](RENDERING-PLAN.md) proposes wgpu-native (WebGPU C API and native extensions) and HarfBuzz (C shaping and glyph outlines). Neither is required by the current build. Pin binaries, corresponding headers, build options, hashes and license notices in A4 and B1 before distribution. WebRender and Vello are design references only.

## Optional source-built LLVM 24 JIT

Approved by ADR-0004; **not implemented yet**. `docs/LLVM-JIT.md` has build recipe and constraints.

Runtime/package items when enabled:

- `LLVM-C.dll`: source-built **LLVM 24** Win64 C API library. Not committed. No `LLVM-C.dll` from `firefox/`.
- `LLVM-C.lib`: import library for native linking; Delphi `external` can load DLL directly. Not committed.
- Matching MSVC runtime/redistributables for exact LLVM build. Observed LLVM-C imports (re-confirmed 2026-12-14 on a fresh source build, step 42): `MSVCP140.dll`, `VCRUNTIME140.dll`, `VCRUNTIME140_1.dll`, `api-ms-win-crt-*`, `KERNEL32.dll`, `ADVAPI32.dll`, `ntdll.dll`, `SHELL32.dll`, `ole32.dll`. Run `dumpbin /dependents`. The Delphi↔LLVM-C ORC boundary probe is `tests/Gp.Js/GpJsLlvmProbeTests.dpr` (dynamic load; SKIP without the pinned DLL).
- LLVM Apache-2.0 WITH LLVM-exception notices; separately licensed LLVM third-party notices; product `NOTICE`. No LLVM source is currently incorporated.
- No C++ shim. `LLVM-C` is LLVM’s C API; `LLVM-C.dll` is internally C++ LLVM but not a C++ JS engine or `GuppyShim`.
- No SpiderMonkey/Gecko substitute. `LLVM-C.dll` does not provide `JSContext`, `jsval`, `JSAutoRealm`, XPCOM, or DOM.

## Verification checklist

- `dcc64 -B`.
- `dumpbin /dependents`.
- No `.dll`, `.lib`, `.dcp`, `.dcu`, `.exe`, `__history`, `__recovery`, build artifacts committed.
- `git -C llvm-project status --short` clean.
- `git -C firefox status --short` clean.
- `LLVMGetVersion` major `24`.
- `LLVM-C` target built from pinned LLVM 24 source.
- `docs/LICENSES`, `NOTICE`, this file updated before distributing optional LLVM runtime.
