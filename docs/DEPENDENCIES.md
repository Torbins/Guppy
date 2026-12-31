# Dependency inventory

## Current tracked source

- Guppy itself: MPL-2.0; no third-party source incorporated in initial skeleton.
- `firefox/`: optional read-only Gecko source submodule pinned to a public revision in [Mozilla's GitHub mirror](https://github.com/mozilla-firefox/firefox); not linked, distributed with Guppy, or required at build time.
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

## Optional wgpu-native (A4)

The Win64 pin is the official [v29.0.1.1 MSVC release archive](https://github.com/gfx-rs/wgpu-native/releases/download/v29.0.1.1/wgpu-windows-x86_64-msvc-release.zip): source [`6aed50955d934ac36049ba8d002034841633ae02`](https://github.com/gfx-rs/wgpu-native/tree/6aed50955d934ac36049ba8d002034841633ae02), with [`webgpu-headers` at `673658bc2bd70ec39fc55ebe6bb0173cf6d0a603`](https://github.com/webgpu-native/webgpu-headers/tree/673658bc2bd70ec39fc55ebe6bb0173cf6d0a603). Use both headers from the same archive as the DLL.

| Artifact | SHA-256 |
| --- | --- |
| `wgpu-windows-x86_64-msvc-release.zip` | `7e67d7445c42aeb85e30f88930fd8d7d83ee769e3390aeb1ada75ebf3cf78132` |
| `lib/wgpu_native.dll` | `5e26249c40dcdac43f5adca3195fcf40e4ec6c67472b38510165f411fcc198e7` |
| `include/webgpu/webgpu.h` | `2516cf5a7bec4385bf76ecc550d45015c1e3df77962211f3cef3f57507b2f2c8` |
| `include/webgpu/wgpu.h` | `873faa1c1b63d48e4d866000fc51a163e85d0f7c6c01425c687d3f12d073ff74` |

- **Build:** the pinned [release workflow](https://github.com/gfx-rs/wgpu-native/blob/6aed50955d934ac36049ba8d002034841633ae02/.github/workflows/cd.yml) uses Rust 1.91 and `make package`; the selected library comes from `cargo build --release --target x86_64-pc-windows-msvc` with default features. These include DX12, Vulkan, GLES and WGSL on Windows. Guppy's headless probe tries D3D12 first and Vulkan if D3D12 has no adapter.
- **Provisioning:** assume x64 Windows 10/11, the x64 Visual C++ v14 runtime (`VCRUNTIME140.dll`) and the OS Universal CRT, plus a vendor D3D12 driver or Vulkan 1.1+ driver and loader as a provisioning baseline. This is not a qualification of the oldest OS or driver. A4 verified adapter creation and A5 verified device creation, WGSL dispatch and readback on Windows 11 build 26200 with AMD Radeon RX 7900 XT, D3D12, driver `32.0.32031.5009`.
- **Loading:** `Gp.Wgpu` accepts an absolute path in a trusted local directory supplied by the embedder. It resolves the required exports and checks `wgpuGetVersion = $1D000101`. Dependencies are searched beside the selected DLL and in System32. Verify the published digest during provisioning; the [required native test](../tests/RenderTiles/README.md#a4a5-win64-webgpu-abi-adapter-and-compute) enforces the three extracted file hashes. Adapter and device requests and error scope pops rely on the pinned build's synchronous callbacks and null futures. Software has no wgpu-native import or runtime requirement.
- **Redistribution:** wgpu-native is dual-licensed [MIT](https://github.com/gfx-rs/wgpu-native/blob/6aed50955d934ac36049ba8d002034841633ae02/LICENSE.MIT) or [Apache-2.0](https://github.com/gfx-rs/wgpu-native/blob/6aed50955d934ac36049ba8d002034841633ae02/LICENSE.APACHE). `webgpu.h` is [BSD-3-Clause](https://github.com/webgpu-native/webgpu-headers/blob/673658bc2bd70ec39fc55ebe6bb0173cf6d0a603/LICENSE); `wgpu.h` is part of wgpu-native. A distribution shipping the DLL must include the applicable upstream license texts, copyright and required notices for the DLL and its compiled dependencies (use the pinned [Cargo.lock](https://github.com/gfx-rs/wgpu-native/blob/6aed50955d934ac36049ba8d002034841633ae02/Cargo.lock) as the inventory input). If shipping headers, include their applicable notices. Obtain the VC++ runtime through Microsoft's supported redistributable. No upstream binary, header, or import library is committed.

## Optional HarfBuzz (B1)

- **Win64 pin:** HarfBuzz [12.3.2](https://github.com/harfbuzz/harfbuzz/releases/tag/12.3.2), source [`b42511e071162fe76102f613a6ccc009726c99af`](https://github.com/harfbuzz/harfbuzz/tree/b42511e071162fe76102f613a6ccc009726c99af). Build `harfbuzz.dll` with MSVC, CMake and Ninja using `BUILD_SHARED_LIBS=ON`, `HB_BUILD_SUBSET=OFF`, `HB_BUILD_UTILS=OFF`. Use default OpenType shaping, OpenType font functions and drawing (no `HB_NO_OT*` or `HB_NO_DRAW` defines). Leave optional FreeType, ICU, Graphite, GDI, DirectWrite and Uniscribe HarfBuzz integrations off. `Gp.Text.WinFontFiles` calls Windows DirectWrite separately to read installed font files.
- **Loading:** `Gp.Text.HarfBuzz` accepts a trusted absolute local DLL path and checks the required exports and the exact version from `hb_version`. Dependencies are searched beside that DLL and in System32. There is no static HarfBuzz import. The MSVC build requires the x64 Visual C++ v14 runtime and Windows Universal CRT.
- **Verification:** The [required Win64 test](../tests/Gp.Text/README.md#b1-harfbuzz) builds the DLL and probe from the same pinned checkout, hashes the DLL and fixture, and checks Delphi record layouts, C callbacks, installed and memory collection members, missing-library fallback, and cleanup. B1 exposes the font and DLL boundary; browser activation is tracked in the [rendering plan](RENDERING-PLAN.md#b-text-and-fonts).
- **Redistribution:** HarfBuzz uses the [Old MIT license](https://github.com/harfbuzz/harfbuzz/blob/b42511e071162fe76102f613a6ccc009726c99af/COPYING). Ship `COPYING` and applicable per-file notices for the chosen build if distributing its DLL. Obtain the VC++ runtime through Microsoft's supported redistributable. The DLL, upstream headers and test fixture are not bundled.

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
