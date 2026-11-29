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
- `TProc`, `TFunc`, `reference to procedure`, `TThreadProcedure`, anonymous methods, `TThread.Queue`, global `CheckSynchronize`, `TTask.Run(TProc)`, `TInterlocked`, `TCriticalSection`.
- `System.Rtti`, `TRttiContext`, `TRttiType`, `TCustomAttribute`, `TValue`, `TypInfo`, `GetTypeName`.
- `Gp.Base` `TGpStatus`, `TGpResult`, `TGpOption`, `TGpError`; `tests/Gp.Base/GpBaseTests.dpr` `GpBaseTests PASS`.

Still verify separately before relying on: `[unsafe]`, `readonly`, `TArrayHelper`, remaining `class operator` set, generic constraints, `[weak]` cycle clearing, `TFunc`, `TMonitor`, `TThread.Synchronize`, no `Synchronize` in `Finalize`, no `FreeOnTerminate`, no `with/goto`, no raw managed `GetMem`, no `FillChar`, no `Move`. No Win32 parity claim. No Gecko build.
