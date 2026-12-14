# Optional LLVM 24 JIT backend

Status: **approved design; not implemented in `Gp.Js`.** See `docs/adr/0004-llvm-24-optional-jit-backend.md`.

## Rule

LLVM is optional native **JIT codegen**, not a JavaScript engine replacement.

```text
Pascal Gp.Js
  lexer/parser/AST/bytecode/own IR + ECMAScript semantics + GC + DOM bindings
  -> pure-Pascal interpreter (always correctness fallback)
  -> optional TGpJsLlvmJit
       -> LLVM-C C API
       -> LLVM 24 ORC LLJIT
       -> native code calling stable cdecl Pascal runtime helpers
```

No SpiderMonkey, V8, JavaScriptCore, Gecko, `JSContext`, `jsval`, XPCOM, `nsXPConnect`, `xul.dll`, `mozglue.dll`, `nss3.dll`, or C++ shim. No external JS DLL. No C++ JavaScript engine. No `.cpp`/`.h` added to GeckoPas.

`llvm-project/` is a separate ignored upstream LLVM source checkout. Do not edit it. `firefox/` is Gecko source-only reference. Do not edit or link it. Build LLVM separately; do not commit build artifacts.

## Required LLVM version

**LLVM 24, compiled from source.** Do not substitute prebuilt LLVM 18 or another version.

Currently verified local source checkout:

```text
C:\dev\GeckoPas\llvm-project
commit f9964246a15b175726dff0bbab1345215430de86
git describe llvmorg-24-init-23664-gf9964246a15b
source-reported version 24.0.0
```

The checkout is **24.0.0git**, not proof of tagged `llvmorg-24.0.0`. Pin exact commit/tag for reproducibility. `LLVMGetVersion` must return major `24` before enabling JIT. Keep version-specific Pascal bindings; `llvm-c/LLJIT.h` marks ORC LLJIT experimental and not stable.

## Win64 source build verified

Observed on Embarcadero Delphi `dcc64` 37.0, Windows x64, MSVC 19.51.36263.0, CMake 4.3.1, Visual Studio Community 2026 18.11.4, Windows SDK 10.0.26100.0.

```powershell
cmake -S C:\dev\GeckoPas\llvm-project\llvm `
  -B C:\dev\GeckoPas-llvm24-build `
  -G "Visual Studio 18 2026" `
  -A x64 `
  -DCMAKE_BUILD_TYPE=Release `
  -DLLVM_TARGETS_TO_BUILD=X86 `
  -DLLVM_INCLUDE_TESTS=OFF `
  -DLLVM_INCLUDE_EXAMPLES=OFF `
  -DLLVM_INCLUDE_BENCHMARKS=OFF `
  -DLLVM_BUILD_DOCS=OFF `
  -DLLVM_ENABLE_BINDINGS=OFF `
  -DLLVM_BUILD_LLVM_C_DYLIB=ON `
  -DPython3_EXECUTABLE=<path-to-python.exe>

cmake --build C:\dev\GeckoPas-llvm24-build `
  --config Release `
  --target LLVM-C
```

Output:

```text
<build>\Release\bin\LLVM-C.dll
<build>\Release\lib\LLVM-C.lib
```

Use a build directory **outside** `llvm-project/`, `firefox/`, and this repo. Build `LLVM-C`, not a C++ GeckoPas shim. `LLVM_BUILD_LLVM_C_DYLIB` is LLVM’s own C API DLL, not `GeckoPasShim`.

## LLVM-C API surface used by verification

Pascal declarations are `cdecl external 'LLVM-C.dll' name '...'`.

Verified minimal ORC path:

- `LLVMGetVersion`
- `LLVMContextCreate`
- `LLVMModuleCreateWithNameInContext`
- `LLVMInt32TypeInContext`
- `LLVMFunctionType`
- `LLVMAddFunction`
- `LLVMAppendBasicBlock`
- `LLVMCreateBuilderInContext`
- `LLVMPositionBuilderAtEnd`
- `LLVMGetParam`
- `LLVMConstInt`
- `LLVMBuildAdd`
- `LLVMBuildRet`
- `LLVMDisposeBuilder`
- `LLVMOrcCreateNewThreadSafeContextFromLLVMContext`
- `LLVMOrcCreateNewThreadSafeModule`
- `LLVMOrcDisposeThreadSafeContext`
- `LLVMOrcCreateLLJIT`
- `LLVMOrcLLJITGetMainJITDylib`
- `LLVMOrcLLJITAddLLVMIRModule`
- `LLVMOrcLLJITLookup`
- `LLVMOrcDisposeLLJIT`
- `LLVMGetErrorMessage`
- `LLVMDisposeErrorMessage`
- `LLVMDisposeMessage`
- `LLVMInitializeX86TargetInfo`
- `LLVMInitializeX86Target`
- `LLVMInitializeX86TargetMC`
- `LLVMInitializeX86AsmPrinter`

`LLVMInitializeNativeTarget` and `LLVMInitializeNativeAsmPrinter` are header-inline helpers in LLVM-C, not assumed DLL exports. On Win64 X86 call actual `LLVMInitializeX86*` exports.

Relevant headers in source checkout `llvm-project/llvm/include/llvm-c/`: `Core.h`, `IRReader.h`, `Target.h`, `TargetMachine.h`, `ExecutionEngine.h`, `LLJIT.h`, `Orc.h`, `Error.h`, `Types.h`, `Visibility.h`, `ExternC.h`. `LLVM-C.dll` has C symbols; no C++ name mangling/shim.

## Delphi ABI and ownership

- `LLVMBool` = `Integer`; `LLVMBool` success/failure semantics are API-specific; `LLVMErrorRef` success is `nil`; `LLVMOrcExecutorAddress` = `UInt64`.
- `size_t` = `NativeUInt`; `uint64_t` = `UInt64`; opaque `LLVM*Ref` = `Pointer`.
- `char*` = `PAnsiChar`; `char**` outputs = `PAnsiChar` out slots; free according to API.
- Strings passed to LLVM are UTF-8 `PAnsiChar`, no silent ANSI/UTF-16 casts. Use `UTF8String`/`RawByteString`, explicit conversions, length for memory ranges. JavaScript strings stay UTF-16 in `Gp.Js`.
- `LLVMGetErrorMessage` consumes `LLVMErrorRef`; returned string is freed with `LLVMDisposeErrorMessage`. `LLVMParseIRInContext*` messages use `LLVMDisposeMessage`. Dispose `LLVMMemoryBuffer`, `LLVMBuilder`, `LLVMModule`, `LLVMContext`, `LLVMOrcThreadSafeContext`, `LLVMOrcThreadSafeModule`, and `LLVMOrcLLJIT` according to `llvm-c`; note `LLVMOrcThreadSafeModule` ownership transfer to `LLJIT`, `LLVMOrcCreateNewThreadSafeContextFromLLVMContext` ownership transfer, `LLVMParseIRInContext` vs `LLVMParseIRInContext2` buffer ownership differences, `LLVMOrcLLJITAddLLVMIRModule` ownership transfer, `LLVMOrcDisposeLLJIT` error result, and no generated-code use after disposal.
- LLVM 24 `LLVM-C` uses `LLVMParseIRInContext2` where non-consuming buffer behavior is needed; `LLVMParseIRInContext` is deprecated. Verified no-parser probe used direct IRBuilder C API instead.
- Catch everything at Delphi/native boundary. No Delphi exception crosses `LLVM-C`, JIT-generated code, Pascal callback, worker thread, async boundary, or UI boundary. Use `TGpResult`, `TGpStatus`, `TGpOption`, not `TValue`/`variant` for engine boundary. No raw managed memory, no `[unsafe]` without proof, no `FillChar` on managed records, no `FreeOnTerminate`.
- Native Pascal callbacks registered with LLVM are `cdecl`, stable addresses, no exceptions, no hidden `this`, no managed `string`. Pass opaque JS engine handles; return status codes.

## JIT architecture constraints

- Baseline first; no speculation. Keep pure-Pascal interpreter as oracle/fallback.
- Emit explicit JS runtime calls. Do not assume LLVM `add`, `icmp`, `fcmp`, loads/stores implement JS `+`, `==`, `===`, `ToPrimitive`, `ToNumber`, `ToString`, property lookup, prototype semantics, `this`, etc.
- Preserve evaluation order, exceptions, side effects, reentrancy, `NaN`, `-0`, `undefined`, `null`, BigInt, Symbol, strings, object shapes, and async ordering.
- JavaScript `throw`/`try`/`catch`/`finally` is not automatically LLVM native EH. Simplest GeckoPas model is explicit status + control flow; no throwing across native boundaries. LLVM native EH is separate and must not leak Delphi exceptions.
- JS GC is not LLVM GC. `Gp.Js` must define roots, handles, safe points, stack maps if used, write barriers, object invalidation, pinning/stable storage, reentrancy, generated-code invalidation, and shutdown order. `LLVMOrcThreadSafeContext` does not make JS/DOM thread-safe.
- Core is single-threaded first; DOM only on DOM thread; workers never mutate DOM. JIT compilation concurrency, if added, uses LLVM 24 `ThreadSafeContext`, explicit ownership, no exceptions across threads, and safe activation. `TGpResult`, no `FreeOnTerminate`.
- Generated code memory is owned by `LLJIT`; do not `VirtualFree`; dispose only after no generated function can be called. `LLVMOrcDisposeLLJIT` returns `LLVMErrorRef`.
- Runtime symbol registration is explicit. No Gecko XPCOM/SpiderMonkey symbol table. `LLVMAddGlobalMapping`/MCJIT applies only if MCJIT is used; ORC uses `JITDylib` definition generators. Prefer ORC LLJIT for new work.
- No security claim. Native JIT increases attack surface; pure-Pascal interpreter remains simpler. Sandboxing, CFI, executable memory policy, generated-code cache policy, debug info, profiling, and untrusted-web-JS hardening are separate work.

## Packaging and license

Ship `LLVM-C.dll` app-local or document dependency. Ship required LLVM notices/license and matching MSVC runtime; run `dumpbin /dependents`. LLVM 24 is **Apache-2.0 WITH LLVM-exception**, separate from GeckoPas MPL-2.0. Third-party LLVM components can have separate licenses. No LLVM source/artifact is copied or committed here. `NOTICE` records optional external LLVM; no third-party LLVM material is attributed as incorporated. Re-verify and update `NOTICE`, `docs/LICENSES`, `docs/DEPENDENCIES` for exact shipped artifacts before shipping runtime. This is not legal advice.

## Verification required before implementation claims

- `dcc64 -B` probe against source-built LLVM 24 passed already for trivial `add1`.
- Re-verified 2026-12-14 (step 42 audit): the probe is now reproducible in-tree as `tests/Gp.Js/GpJsLlvmProbeTests.dpr` (dynamically loaded `LLVM-C.dll`; SKIP + exit 0 when absent or major version is not 24, strict ORC `add1` otherwise). `LLVM-C` was rebuilt from the pinned checkout out-of-tree per the recipe above and the probe printed `LLVM 24.0.0`, `add1(41) = 42`, `add1(-1) = 0`; `dumpbin /dependents` imports match `DEPENDENCIES.md`. To re-run locally: build `LLVM-C`, then run the probe exe with `<build>\Release\bin` first on PATH.
- No `Gp.Js` LLVM backend exists yet; no ECMAScript conformance, GC, exception, reentrancy, shutdown, security, packaging, or performance tests have been run.
- Future small step: add `Gp.LlvmC` bindings + one `Gp.Js.Llvm` baseline test; compare output with pure-Pascal interpreter; no Gecko; no external JS engine; no C++ shim.
