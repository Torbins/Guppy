# CompilerFeatures

Win64 Embarcadero Delphi 37 probes. `CompilerFeatures.dpr`. Build + run; keep `CompilerFeatures PASS`. **No Gecko.**

Currently verified on dcc64 37.0:

- `CompilerVersion=37.00`, `RTLVersion=37.00`, `Win64`, `CPUX64`, `MSWINDOWS`.
- `inline var`, `for var`, `for-in`, custom `GetEnumerator`, `for var ... in`, inline `const`.
- multiline `'''`; **not `"""`**.
- `UTF8String`, `UnicodeString`, `AnsiString`, `AnsiString(1252)`, `AnsiString(65001)`, `RawByteString`, `WideString`, `ShortString`, `UCS4String`, `TEncoding.UTF8`, `UTF8ToString`; **no silent cast**; **no `Integer(AnsiString)`**.
- managed record + `class operator Initialize/Finalize/Assign`; assignment copy; `TArray` growth; **no `class operator Copy`**.
- `TStringHelper`, `string.IsEmpty`, `string.Join`, `string.ToInteger`, `string.Equals`, `TArray` length.
- `class`, `TInterfacedObject`, `IInterface`, `[weak]`, `[weak]` field, `class var`, `class constructor`, `class destructor`, `class operator`, `TCustomAttribute`, `[TGpProbeAttribute]`.
- `[weak]` interface cycle: no retain, incoming weak refs do not keep target alive, weak refs auto-clear on target release, raw object cycle tears down; `[unsafe]` interface field suppresses `AddRef`/`Release` and does not retain. `[weak]` object references are accepted but simple `Free` does not clear them. `[unsafe]` **not used in production without proof**; `[weak]`+`[unsafe]` not combined.
- `TProc`, `TFunc`, `reference to procedure`, `TThreadProcedure`, anonymous methods, `TThread.Queue`, global `CheckSynchronize`, `TTask.Run(TProc)`, `TInterlocked`, `TCriticalSection`.
- `Default(T)` record operator (`TestDefaultOperator`): zero-fills **every** field kind of a non-custom-operator record — string, dynamic array, nested record, `TObject`, `Pointer`, interface, `TProc` — and re-`Default` of a fully populated record finalizes the old values exactly once (no leak under FastMM/SafeMM); works as function-result initialization. Custom `class operator Initialize/Finalize/Assign` records auto-initialize at declaration (verified). **`Default()` on custom-operator records is not used project-wide**: dcc64 37.0 leaks the Initialize-created string of the `Default` temporary (scratch-probe verified: even a fresh-declaration `X := Default(TCustomOpRecord)` leaks one UnicodeString block; plain declaration/copy/function-result paths do not). Rule: records with custom Initialize/Finalize/Assign (`TGpUrl`, `TGpHtmlToken`, `TGpHtmlAttribute`, `TGpOwned`/`TGpWeak`/`TGpShared`, `TGpSubscription`) are excluded from Default-based construction; every other from-scratch record construction starts from `Default(...)`.
- Exception boundary: `TGpTry.Capture<T>` inside `TThread.Queue` / `TTask` converts a raised anonymous method to `TGpResult<T,TGpError>`; no exception escapes. `TGpTask` worker exception mapping tested separately in `GpTaskTests`.
- `System.Rtti`, `TRttiContext`, `TRttiType`, `TCustomAttribute`, `TValue`, `TypInfo`, `GetTypeName`.
- `Gp.Base` `TGpStatus`, `TGpResult`, `TGpOption`, `TGpError`; `tests/Gp.Base/GpBaseTests.dpr` `GpBaseTests PASS`.
- Real `TGpLength` `class operator` + `Gp.Types` operations tested in `tests/Gp.Base/GpLengthTests.dpr`. `CompilerFeatures` stays on `Gp.Base`; `Gp.Types` + `SysUtils.TStringHelper` interactions tested in `tests/Gp.Base/GpTypesHelpersTests.dpr` (PLAN 11.a).

**Unsupported on dcc64 37.0:** `PUREPASCAL` compiler directive (`{$PUREPASCAL}` rejected; no built-in `PUREPASCAL`; `{$DEFINE PUREPASCAL}` only defines a conditional); readonly fields (`readonly FX` rejected on records/classes; `[readonly]` is only an unknown custom attribute). Readonly properties are supported.

Verified separately: `TArrayHelper` not declared; `System.Generics.Collections.TArray` `Contains`, `IndexOf`, `LastIndexOf`, `Concat`, `Copy`, `Sort`, `BinarySearch`, `Create` (`GpTypesHelpersTests`).

Still verify separately before relying on: remaining `class operator` set, generic constraints, `TFunc`, `TMonitor`, `TThread.Synchronize`, no `Synchronize` in `Finalize`, no `FreeOnTerminate`, no `with/goto`, no raw managed `GetMem`, no `FillChar`, no `Move`. No Win32 parity claim. No Gecko build.
