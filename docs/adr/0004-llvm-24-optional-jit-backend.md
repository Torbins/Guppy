# ADR 0004: Optional source-built LLVM 24 JIT backend

## Status

Accepted.

This amends ADR-0001 only for optional native JIT code generation. It does **not** permit Gecko, SpiderMonkey, another JavaScript engine, or a C++ shim.

## Context

`Gp.Js` is intended to be a Pascal ECMAScript engine. A pure-Pascal interpreter is the safest first implementation, but native JIT compilation may later be useful for hot JavaScript code. LLVM is compiler infrastructure, not a JavaScript engine: it can lower LLVM IR to target machine code but does not implement ECMAScript semantics, a JavaScript object model, GC, DOM bindings, or JavaScript exception semantics.

The project has a read-only `firefox/` Gecko reference and a separate ignored `llvm-project/` LLVM source checkout. It must not link Gecko, SpiderMonkey, `xul.dll`, `mozglue.dll`, `nss3.dll`, `JSContext`, `jsval`, or `JSAutoRealm`.

## Decision

Use **LLVM 24**, compiled from pinned upstream source, as an **optional JIT backend** behind a Pascal `Gp.Js` boundary.

- `Gp.Js` remains a **Pascal ECMAScript engine**. JavaScript lexing/parsing, semantics, realm/object model, GC, exceptions, promises/jobs, DOM binding, native callbacks, and source maps remain Pascal responsibilities or are called through stable Pascal-owned runtime helpers.
- The optional backend is `TGpJsLlvmJit` (name may be finalized when implemented). It lowers already-validated Pascal bytecode/own IR to LLVM IR. It does not replace `Gp.Js`, does not call SpiderMonkey, and does not make `Gp.Js` a C++ engine.
- Use **ORC LLJIT** through LLVM’s **C API** `llvm-c/` / `LLVM-C`. On Win64 this is source-built `LLVM-C.dll`; no GeckoPas C++ shim is added. No `.cpp`/`.h` files are added to GeckoPas. `LLVM-C.dll` itself is native C++ LLVM internally.
- Pin exact LLVM source. Currently verified local source: `llvm-project`, commit `f9964246a15b175726dff0bbab1345215430de86`, `git describe` `llvmorg-24-init-23664-gf9964246a15b`, source-reported LLVM `24.0.0`. `llvm-project/` is not a tagged `llvmorg-24.0.0` release unless separately verified. Build `LLVM_TARGETS_TO_BUILD=X86`, `LLVM_BUILD_LLVM_C_DYLIB=ON`, Win64. Do not substitute prebuilt LLVM 18 or another version. Check `LLVMGetVersion` at startup.
- `LLVM-C` is pinned-version API; `llvm-c/LLJIT.h` marks LLJIT experimental/not stable. Wrap it in Pascal `Gp.LlvmC` / `Gp.Js.Llvm` units. Hand-written or generated Pascal bindings target exactly this LLVM version. No official Delphi binding is assumed.
- `llvm-c` uses `extern "C"`, C calling convention, `LLVMBool`, `size_t`, `uint64_t`, opaque pointers, `char*`, `char**`. Delphi Win64 uses `cdecl`, `PAnsiChar`, `NativeUInt`, `UInt64`, `Pointer`, `Integer` for `LLVMBool`, explicit UTF-8 `UTF8String`/`RawByteString` conversions. No silent ANSI/UTF-16 casts. `UTF8String` is used for LLVM names/IR; JavaScript strings remain UTF-16 in `Gp.Js`.
- Native calls into `Gp.Js` runtime helpers use stable `cdecl` Pascal callbacks. No `TObject`, managed `string`, managed record, interface, `TValue`, `variant`, or Delphi exception crosses native boundary. Errors are returned as `TGpResult`/`TGpStatus`; `LLVMErrorRef` is translated. `TGpResult`, no exceptions across async/UI/thread boundaries. `[unsafe]` is not used without proof; no raw core `GetMem`, no `FillChar` on managed records, no use-after-free.
- LLVM memory ownership follows `llvm-c` contracts. `LLVMOrcThreadSafeModule` ownership transfer, `LLVMContext`, `LLVMModule`, `LLVMBuilder`, `LLVMMemoryBuffer`, `LLVMErrorRef`, `LLVMGetErrorMessage`/`LLVMDisposeErrorMessage`, `LLVMDisposeMessage`, `LLVMOrcDisposeLLJIT`, and generated-code lifetime are wrapped in Pascal managed ownership. Generated code must not be called after `LLVMOrcDisposeLLJIT`. No C++ destructor runs across the C ABI.
- Start with a **non-speculative baseline LLVM tier**, not optimizing JIT. Dynamic JavaScript operations become explicit control flow plus calls to Pascal runtime helpers. Preserve JavaScript evaluation order, side effects, exceptions, `NaN`, `-0`, `undefined`, property lookup, etc. Keep pure-Pascal interpreter as correctness oracle and fallback. Add speculation/type guards, inline caches, OSR, invalidation, deoptimization, write barriers, stack maps, safe points, reentrancy, and sandbox hardening only after correctness tests.
- JavaScript GC is not LLVM GC. Root maps, safe points, stable handles, object invalidation, write barriers, reentrancy, and DOM-thread rules are `Gp.Js` responsibilities. `LLVMOrcThreadSafeContext` protects LLVM context use; it does not make JS objects, DOM, `TGpResult`, or Pascal callbacks thread-safe. Core remains single-threaded first; DOM is mutated only on DOM thread; no exceptions across threads. Generated-code shutdown order must be explicit.
- ORC symbol resolution exposes `LLVMOrcLLJITAddLLVMIRModule`, `LLVMOrcLLJITLookup`, `LLVMOrcExecutorAddress`, `LLVMOrcJITDylib`, etc. Pascal runtime symbols must be registered explicitly; no Gecko `XPCOM` or SpiderMonkey symbol table. `LLVMLinkInMCJIT` / MCJIT is not the preferred new path; ORC LLJIT is.
- Target Win64 first. X86 target initialization uses actual exported LLVM-C functions (`LLVMInitializeX86TargetInfo`, `LLVMInitializeX86Target`, `LLVMInitializeX86TargetMC`, `LLVMInitializeX86AsmPrinter`); `LLVMInitializeNativeTarget` is a header inline in LLVM-C, not assumed to be an exported DLL symbol. No `C++ shim`.
- No `firefox/` edit, no `llvm-project/` edit, no Gecko build requirement, no Gecko runtime, no SpiderMonkey, no external JS DLL, no `xul.dll`, no `JSContext`, no `jsval`, no `nsXPConnect`.
- No LLVM runtime artifact is committed. `.dll`, `.lib`, `.dcp`, `.dcu`, `.exe`, build directories are not committed. See `docs/LICENSES.md`.

## Verification already run

A temporary Win64 Delphi probe outside this repository was run. It did not modify GeckoPas or `llvm-project`.

- LLVM source configuration succeeded with CMake `Visual Studio 18 2026`, x64, `LLVM_TARGETS_TO_BUILD=X86`, `LLVM_BUILD_LLVM_C_DYLIB=ON`.
- `cmake --build ... --config Release --target LLVM-C` produced source-built `LLVM-C.dll` and `LLVM-C.lib`. Nonfatal build warnings occurred; no LLVM test suite was run.
- `dcc64` 37.0 compiled a temporary Pascal program with `cdecl external 'LLVM-C.dll'`.
- Running with source-built LLVM 24 `LLVM-C.dll` first on `PATH` printed `LLVM 24.0.0`.
- ORC LLJIT probe generated a trivial `define i32 @add1(i32 %x) { ... add i32 %x, 1 ... }`, added it to `LLJIT`, looked up `add1`, called it as Pascal `cdecl`, printed `add1(41) = 42`.
- No `Gp.Js` LLVM backend, ECMAScript conformance, GC, exception, reentrancy, shutdown, sandbox, or performance test has been run. This ADR approves design; it does not claim implementation.

## Re-verification 2026-12-14 (step 42 audit)

- The temporary probe above was replaced by a reproducible in-tree probe: `tests/Gp.Js/GpJsLlvmProbeTests.dpr`. It loads `LLVM-C.dll` dynamically (no import-table dependency, so machines without LLVM still pass the runner): absent DLL or a found DLL whose `LLVMGetVersion` major is not 24 (e.g. an older foreign LLVM on PATH, whose ORC names differ) prints SKIP and exits 0; the pinned LLVM 24 build instead runs the full ORC probe strictly.
- `LLVM-C` was rebuilt from the pinned checkout (`llvm-project` @ `f9964246a15b175726dff0bbab1345215430de86`, clean tree) out-of-tree per `docs/LLVM-JIT.md` (VS 18 2026 generator, X86 target, `LLVM_BUILD_LLVM_C_DYLIB=ON`, Release). Probe output: `LLVM 24.0.0`, `add1(41) = 42` (also `add1(-1) = 0`), exit 0.
- `dumpbin /dependents` on the rebuilt DLL matches the list in `docs/DEPENDENCIES.md` (`MSVCP140.dll`, `VCRUNTIME140.dll`, `VCRUNTIME140_1.dll`, `api-ms-win-crt-*`, `KERNEL32.dll`, `ADVAPI32.dll`, `ntdll.dll`, `SHELL32.dll`, `ole32.dll`).
- Signatures re-checked against the pinned headers: `LLVMGetVersion(unsigned*, unsigned*, unsigned*)`, `LLVMOrcCreateLLJIT(LLVMOrcLLJITRef*, LLVMOrcLLJITBuilderRef)` (nil builder = default), `LLVMOrcCreateNewThreadSafeModule(Module, TSCtx)` (module first; transfers ownership), `LLVMOrcCreateNewThreadSafeContextFromLLVMContext` takes ownership of the context, and `LLVMInitializeX86TargetInfo/Target/TargetMC/AsmPrinter` are `void` exports (the `LLVMInitializeNativeTarget` inline remains header-only).
- Still true: no `Gp.Js` LLVM backend, no ECMAScript/GC/exception/reentrancy/shutdown/sandbox/performance test exists. This re-verification proves only the Delphi↔LLVM-C ORC boundary against the pinned source build.

## Consequences

### Benefits

- Optional native JIT while preserving Delphi `Gp.Js`.
- No Gecko/SpiderMonkey runtime; no C++ shim; no C++ JavaScript engine.
- Exact LLVM 24 source build is reproducible and auditable.
- Stable Pascal boundary can keep JS semantics/GC in Pascal.
- Interpreter remains available for correctness and conformance comparison.

### Costs and risks

- Additional native runtime dependency: source-built `LLVM-C.dll`, LLVM notices, MSVC runtime, package size/build time. `LLVM-C.dll` is not a pure-Pascal engine. `dumpbin /dependents` required.
- `LLVM-C` version pinning required; ORC API experimental. LLVM 24 source checkout is `24.0.0git`, not proof of tagged release.
- LLVM does not reduce complexity of ECMAScript, GC, deoptimization, or security. A baseline no-speculation tier is simpler but still must preserve semantics.
- No LLVM source copied; `NOTICE` records optional external LLVM without incorporated third-party material. Re-verify and update `NOTICE`, `docs/LICENSES`, `docs/DEPENDENCIES` before distributing `LLVM-C.dll` or copying LLVM material.
- Must keep current no-SpiderMonkey/no-Gecko/no-C++-shim lines; optional LLVM does not violate them, but policy docs must distinguish **native C++ LLVM codegen** from **C++ JS engine** or **C++ shim**.
