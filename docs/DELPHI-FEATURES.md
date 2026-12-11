# Delphi features + compiler probes

## Toolchain facts in this environment

- `dcc32.EXE`: `C:\Program Files (x86)\Embarcadero\Studio\37.0\bin\dcc32.EXE` (present; not tested).
- `dcc64.exe`: `C:\Program Files (x86)\Embarcadero\Studio\37.0\bin\dcc64.exe`.
- **Win64 first.** Build/run `tests/CompilerFeatures` on **Win64**.
- Gecko C++/Rust toolchain is **not required** for GeckoPas core; `firefox/` is reference only.

## Verified in this workspace (not memory)

`tests/CompilerFeatures/CompilerFeatures.dpr` built with **dcc64 37.0** and ran `CompilerFeatures PASS`. `tests/Gp.Base/GpBaseTests.dpr` built with **dcc64 37.0** and ran `GpBaseTests PASS`. `tests/Gp.Base/GpTextEncodingTests.dpr` ran `GpTextEncodingTests PASS`. `tests/Gp.Base/GpCollectionsTests.dpr` ran `GpCollectionsTests PASS`. `packages/GeckoPas.dpk` built with **dcc64 37.0**.

Runtime prints:

```
CompilerVersion=37.00
RTLVersion=37.00
Target=Win64
CPU=X64
OS=Windows
```

`WIN64`, `CPUX64`, `MSWINDOWS` defined on this target. No Gecko/XPCOM/SpiderMonkey symbol requirement.

## Verified language features

- `string` = `UnicodeString` UTF-16; `UTF8String`; `UnicodeString`; `AnsiString`; `AnsiString(65001)` / `CP65001String`; `AnsiString(1252)` / `CP1252String`; `RawByteString`; `WideString`; `ShortString`; `UCS4String`.
- `TEncoding.UTF8`, `TEncoding.UTF8.GetBytes`, `GetString`, `Convert`, `GetByteCount`; `UTF8ToString`. **No silent encoding cast:** `UnicodeString := UTF8String` compiles with warning; avoid. No `Integer(AnsiString)` ordinal conversion.
- `inline var`; `var X := 1;`; `begin var S: string := ''; end;`; `for var I := 0 to N-1`; `for var X in A`; `for var X in C`; `for var A in ...GetAttributes`; **inline `const`**; scoped `const`.
- `for-in`; custom `GetEnumerator`; `TEnumerator`; `TEnumerable`; custom `TGpProbeEnumerator`. Mutation policy still must be documented/tested.
- `inline;`; `{$INLINE ON}`. **Hint only; measure.**
- **Multiline strings:** `'''` + newline + `...` + `'''` passed. **`"""..."""` rejected** on dcc64 37.0. Verify whitespace/escaping separately before using in generated code. **`docs/STYLE.md`: `'''` only.**
- **Managed records:** `record` + managed `string`; `class operator Initialize`, `Finalize`, `Assign`; `const [ref]`; `ManagedCopy := Managed`; `SetLength` growth; no leak observed in probe. **`class operator Copy` invalid** on dcc64 37.0. Readonly fields rejected; readonly properties supported.
- `overload` + `static` order: **`; overload; static;`** (`; static; overload;` rejected on dcc64 37.0). `class operator` on records. Real `TGpLength` `Add`, `Subtract`, `Multiply`, `Divide`, `Negative`, `Equal`, `NotEqual` + unit checks verified in `GpLengthTests`. Additional operators (`Implicit`, `Explicit`, `Less`, `LessThanOrEqual`, `Greater`, `GreaterThanOrEqual`, `IntDivide`, `Modulus`, `Positive`, `In`, `Inc`, `Dec`, `BitAnd`, `BitOr`, `BitXor`, `BitNot`, `LeftShift`, `RightShift`, `Round`, `Trunc`) still per-type test; none assumed.
- `generics`: `TArray<T>`, `TDictionary<K,V>`, `TObjectDictionary<K,V>`, `TGpResult<T,E>`, `TGpOption<T>`, custom generic records. Constraints (`class`, `constructor`, `record`, `interface`, `string`, `not null`) test per type; not all assumed.
- `anonymous methods`: `reference to procedure`, `reference to function`, `TProc`, `TFunc`, `TThreadProcedure`, anonymous `procedure`/`procedure` + `end`, `Self` capture risk, `[weak]`. Exception boundary/cancellation test per API.
- `[weak]` interface references. **No `TWeakReference` requirement; no `System.WeakReference` unit on dcc64 37.0.** `[weak]` interface cycle no-retain + auto-clear verified; raw object cycle teardown verified; `[unsafe]` suppresses interface `AddRef`/`Release` and does not retain. `[unsafe]` not used in production without proof. `[weak]`+`[unsafe]` not combined. No `FreeOnTerminate`.
- `class constructor`; `class var`; `class destructor`; **`class destructor` called once at unit finalization**, not on instance `Free`. No `TThread.Synchronize` inside `Finalize`, `class destructor`, `Destroy`, `Finalization`.
- `TCustomAttribute`; `System.Rtti`; `TRttiContext`; `TRttiType`; `TValue`; `TypInfo`; `GetTypeName`; `TypeInfo`; `RttiAttribute` patterns test per binding. **No `Rtti.TRttiContext` namespace assumption.**
- `TThread.Queue(AThread, AThreadProcedure)` + `System.Classes.CheckSynchronize` global; **not `TThread.CheckSynchronize`.** `TThread.Synchronize`, `TThread.CurrentThread`, `TThreadProcedure`, `TTask.Run(const Func: TProc): ITask`, `ITask.Wait`, `TInterlocked`, `TMonitor`, `TCriticalSection`, `System.SyncObjs`, `System.Threading`. `TMonitor`/`TTask` usage further tested per module. `TGpTry.Capture<T>` converts raised exceptions to `TGpResult<T,TGpError>` inside `TThread.Queue` / `TTask`. No throwing across threads. No shared mutable DOM off-thread.
- `TGpStatus`, `TGpResult`, `TGpOption`, `TGpError`. `TGpResultKind = (gpResultOk, gpResultError)`. `GpOk`, `GpFailed`, `GpStatusOk`, `GpStatusError`, `GpStatusNotImplemented`, `GpStatusInvalidArgument`. 
- `TStringHelper`, `string.IsEmpty`, `string.Join`, `string.ToInteger`, `string.Equals`. `TArray` length. **`TArrayHelper` not declared**; `System.Generics.Collections.TArray` `Contains`, `IndexOf`, `LastIndexOf`, `Concat`, `Copy`, `Sort`, `BinarySearch` verified.
- `System.SysUtils`, `System.Classes`, `System.StrUtils`, `System.Character`, `System.Math`, `System.Variants`, `System.Hash`, `System.NetEncoding`, `System.IOUtils`, `System.Zip`, `System.ZLib`, `System.RegularExpressions`, `System.DateUtils`. Wrap; not Gecko.

## Required compiler baseline

Modern Embarcadero Delphi, Win64. Keep features in `tests/CompilerFeatures`. Do not use FPC-only syntax. Do not claim `dcc32` parity. Do not claim untested operators/constraints. 

## Probe list (keep green)

1. `CompilerVersion`, `RTLVersion`, `WIN32/WIN64`, `CPUX64`, `MSWINDOWS`; `PUREPASCAL` **rejected** on dcc64 37.0.
2. Encodings + no silent cast + `TEncoding`.
3. inline var + `for var` + inline `const`.
4. multiline `'''`; whitespace/escaping; no `"""`.
5. managed record `Initialize/Finalize/Assign`; no `Copy`; no `Move/FillChar`.
6. `class operator`; `TGpLength`.
7. generics + `for-in`.
8. `[weak]`, `[unsafe]`, cycle test; `TGpSubscription`.
9. anonymous + `TProc/TFunc/TThreadProcedure`; `[weak]`; exception boundary.
10. `class constructor`/`class destructor`; `class var`; no `Synchronize` in `Finalize`.
11. `System.Rtti`, `TCustomAttribute`, `TValue`, `TypInfo`, `GetTypeName`.
12. `TThread.Queue`, `CheckSynchronize`, `TTask`, `TInterlocked`, `TCriticalSection`, shutdown.
13. no Gecko/XPCOM/SpiderMonkey; `firefox/` renamed test later.

## Feature matrix

| Feature | Compiler | Win64 | Win32 | Notes | Policy |
|---|---:|---|---|---|---|
| `inline var` / `for var` | dcc64 37.0 | **pass** | untested | output | require |
| inline `const` | dcc64 37.0 | **pass** | untested | scoped | require |
| multiline `'''` | dcc64 37.0 | **pass** | untested | `"""` rejected | require `'''` only |
| managed record `Initialize/Finalize/Assign` | dcc64 37.0 | **pass** | untested | no `Copy` | require; no `Copy` |
| `class operator Copy` | dcc64 37.0 | **rejected** | untested | E2393 | do not use |
| `[weak]` interface field | dcc64 37.0 | **pass** | untested | no `TWeakReference` | require `[weak]` |
| `[unsafe]` interface field | dcc64 37.0 | **pass; no retain** | untested | suppresses `AddRef`/`Release`; no production use | only with proof |
| custom `GetEnumerator` + `for var` | dcc64 37.0 | **pass** | untested | mutation policy TBD | require + test |
| `inline;` | dcc64 37.0 | **pass** | untested | hint | measure |
| generic `TGpResult<T,E>` / `TGpOption<T>` | dcc64 37.0 | **pass** | untested | `Gp.Base` + probes | require |
| `TProc` + `TThreadProcedure` | dcc64 37.0 | **pass** | untested | no `nil` `TThread.Queue` | require |
| `TThread.Queue` + `CheckSynchronize` | dcc64 37.0 | **pass** | untested | global `CheckSynchronize` | require; no `TThread.CheckSynchronize` |
| `TTask.Run(TProc)` | dcc64 37.0 | **pass** | untested | `TProc` variable | require |
| `TInterlocked` | dcc64 37.0 | **pass** | untested | counters | use carefully |
| `TCriticalSection` | dcc64 37.0 | **pass** | untested | `Acquire/Release` + `Free` | wrap |
| `class constructor` + `class var` | dcc64 37.0 | **pass** | untested | once | require |
| `class destructor` | dcc64 37.0 | **pass** | untested | unit finalization | no `Synchronize` |
| `System.Rtti` + `TCustomAttribute` | dcc64 37.0 | **pass** | untested | `TRttiContext` not `Rtti.TRttiContext` | optional |
| `TStringHelper` | dcc64 37.0 | **pass** | untested | `string.IsEmpty`, `Join`, `ToInteger`, `Equals` | require |
| `TArrayHelper` | dcc64 37.0 | **not declared** | untested | no claim | not available; `TArray` helpers verified |
| `TArray` static helpers | dcc64 37.0 | **pass** | untested | `Contains`, `IndexOf`, `LastIndexOf`, `Concat`, `Copy`, `Sort`, `BinarySearch`, `Create` | `System.Generics.Collections` |
| readonly fields | dcc64 37.0 | **rejected** | untested | `readonly FX` rejected; `[readonly]` unknown attribute; readonly properties supported | use readonly properties / controlled mutation |
| `AnsiString(CodePage)` syntax | dcc64 37.0 | **pass** | untested | conversion semantics separate | explicit convert |
| `UTF8String`→`UnicodeString` silent cast | dcc64 37.0 | **warns** | untested | W1057 | avoid; `UTF8ToString` |
