{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpJsLlvmProbeTests;

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

{ Step 42 LLVM probe, made reproducible in-tree (ADR-0004, docs/LLVM-JIT.md).
  The ADR probe was a temporary program outside the repo; this is the same
  probe kept as a runner test. LLVM-C.dll is loaded dynamically: when the
  optional source-built LLVM 24 DLL is absent (or a foreign LLVM-C.dll
  with a different major version is found first on PATH) the test prints
  SKIP and exits 0 (pure-Pascal Gp.Js is the required engine; LLVM stays
  optional and unshipped). When the pinned build is present it verifies
  LLVMGetVersion major = 24,
  JIT-compiles add1(i32) = x + 1 through ORC LLJIT, and calls it:
  add1(41) = 42. Signatures verified against the pinned llvm-project
  headers (llvm/include/llvm-c/Core.h, LLJIT.h, Orc.h, Target.h, Error.h
  @ f9964246a15b175726dff0bbab1345215430de86). No Gp.Js LLVM backend is
  implemented by this probe; it only proves the Delphi/LLVM-C boundary. }

uses
  System.SysUtils,
  Winapi.Windows;

type
  // LLVM*Ref opaque handles and LLVMBool, per llvm-c (Core.h/Types.h).
  TLlvmBool = Integer;
  TLlvmErrorRef = Pointer;
  TGetVersionProc = procedure(Major, Minor, Patch: PCardinal); cdecl;
  TContextCreateProc = function: Pointer; cdecl;
  TModuleCreateProc = function(ModuleID: PAnsiChar; Ctx: Pointer): Pointer; cdecl;
  TInt32TypeProc = function(Ctx: Pointer): Pointer; cdecl;
  TFunctionTypeProc = function(ReturnType: Pointer; ParamTypes: PPointer;
    ParamCount: Cardinal; IsVarArg: TLlvmBool): Pointer; cdecl;
  TAddFunctionProc = function(Module: Pointer; Name: PAnsiChar; Typ: Pointer): Pointer; cdecl;
  TAppendBasicBlockProc = function(Ctx: Pointer; Fn: Pointer; Name: PAnsiChar): Pointer; cdecl;
  TCreateBuilderProc = function(Ctx: Pointer): Pointer; cdecl;
  TPositionBuilderProc = procedure(Builder: Pointer; Block: Pointer); cdecl;
  TDisposeBuilderProc = procedure(Builder: Pointer); cdecl;
  TGetParamProc = function(Fn: Pointer; Index: Cardinal): Pointer; cdecl;
  TConstIntProc = function(Typ: Pointer; N: UInt64; SignExtend: TLlvmBool): Pointer; cdecl;
  TBuildAddProc = function(Builder: Pointer; LHS: Pointer; RHS: Pointer; Name: PAnsiChar): Pointer; cdecl;
  TBuildRetProc = function(Builder: Pointer; Val: Pointer): Pointer; cdecl;
  TNewThreadSafeContextProc = function(Ctx: Pointer): Pointer; cdecl;
  TDisposeThreadSafeContextProc = procedure(TSCtx: Pointer); cdecl;
  TNewThreadSafeModuleProc = function(Module: Pointer; TSCtx: Pointer): Pointer; cdecl;
  TDisposeThreadSafeModuleProc = procedure(TSM: Pointer); cdecl;
  TCreateLLJITProc = function(Result: PPointer; Builder: Pointer): TLlvmErrorRef; cdecl;
  TDisposeLLJITProc = function(JIT: Pointer): TLlvmErrorRef; cdecl;
  TGetMainJITDylibProc = function(JIT: Pointer): Pointer; cdecl;
  TAddLLVMIRModuleProc = function(JIT: Pointer; JD: Pointer; TSM: Pointer): TLlvmErrorRef; cdecl;
  TLookupProc = function(JIT: Pointer; Result: PUInt64; Name: PAnsiChar): TLlvmErrorRef; cdecl;
  TGetErrorMessageProc = function(Err: TLlvmErrorRef): PAnsiChar; cdecl;
  TDisposeErrorMessageProc = procedure(Msg: PAnsiChar); cdecl;
  TInitTargetProc = procedure; cdecl;
  TAdd1Func = function(X: Integer): Integer; cdecl;

var
  Lib: HMODULE = 0;
  GetVersion: TGetVersionProc;
  ContextCreate: TContextCreateProc;
  ModuleCreateWithNameInContext: TModuleCreateProc;
  Int32TypeInContext: TInt32TypeProc;
  FunctionType: TFunctionTypeProc;
  AddFunction: TAddFunctionProc;
  AppendBasicBlockInContext: TAppendBasicBlockProc;
  CreateBuilderInContext: TCreateBuilderProc;
  PositionBuilderAtEnd: TPositionBuilderProc;
  DisposeBuilder: TDisposeBuilderProc;
  GetParam: TGetParamProc;
  ConstInt: TConstIntProc;
  BuildAdd: TBuildAddProc;
  BuildRet: TBuildRetProc;
  OrcCreateNewThreadSafeContextFromLLVMContext: TNewThreadSafeContextProc;
  OrcDisposeThreadSafeContext: TDisposeThreadSafeContextProc;
  OrcCreateNewThreadSafeModule: TNewThreadSafeModuleProc;
  OrcDisposeThreadSafeModule: TDisposeThreadSafeModuleProc;
  OrcCreateLLJIT: TCreateLLJITProc;
  OrcDisposeLLJIT: TDisposeLLJITProc;
  OrcLLJITGetMainJITDylib: TGetMainJITDylibProc;
  OrcLLJITAddLLVMIRModule: TAddLLVMIRModuleProc;
  OrcLLJITLookup: TLookupProc;
  GetErrorMessage: TGetErrorMessageProc;
  DisposeErrorMessage: TDisposeErrorMessageProc;
  InitX86TargetInfo: TInitTargetProc;
  InitX86Target: TInitTargetProc;
  InitX86TargetMC: TInitTargetProc;
  InitX86AsmPrinter: TInitTargetProc;

procedure Check(Condition: Boolean; const Name: string);
begin
  if not Condition then
  begin
    Writeln('FAIL ', Name);
    Halt(1);
  end;
end;

procedure CheckErr(const Err: TLlvmErrorRef; const Name: string);
var
  Msg: PAnsiChar;
  Text: UTF8String;
begin
  if Err = nil then
    Exit;
  Msg := GetErrorMessage(Err);
  Text := '';
  if Msg <> nil then
  begin
    Text := UTF8String(Msg);
    DisposeErrorMessage(Msg);
  end;
  Writeln('FAIL ', Name, ': ', string(Text));
  Halt(1);
end;

function Resolve(const AName: PAnsiChar): Pointer;
begin
  Result := GetProcAddress(Lib, AName);
  Check(Result <> nil, 'export present: ' + string(UTF8String(AName)));
end;

procedure ResolveAll;
begin
  // GetVersion is resolved separately in main: it gates the pinned
  // LLVM 24 build before any other export is required, so a foreign
  // LLVM-C.dll on PATH (older ORC names) skips instead of failing.
  ContextCreate := TContextCreateProc(Resolve('LLVMContextCreate'));
  ModuleCreateWithNameInContext := TModuleCreateProc(Resolve('LLVMModuleCreateWithNameInContext'));
  Int32TypeInContext := TInt32TypeProc(Resolve('LLVMInt32TypeInContext'));
  FunctionType := TFunctionTypeProc(Resolve('LLVMFunctionType'));
  AddFunction := TAddFunctionProc(Resolve('LLVMAddFunction'));
  AppendBasicBlockInContext := TAppendBasicBlockProc(Resolve('LLVMAppendBasicBlockInContext'));
  CreateBuilderInContext := TCreateBuilderProc(Resolve('LLVMCreateBuilderInContext'));
  PositionBuilderAtEnd := TPositionBuilderProc(Resolve('LLVMPositionBuilderAtEnd'));
  DisposeBuilder := TDisposeBuilderProc(Resolve('LLVMDisposeBuilder'));
  GetParam := TGetParamProc(Resolve('LLVMGetParam'));
  ConstInt := TConstIntProc(Resolve('LLVMConstInt'));
  BuildAdd := TBuildAddProc(Resolve('LLVMBuildAdd'));
  BuildRet := TBuildRetProc(Resolve('LLVMBuildRet'));
  OrcCreateNewThreadSafeContextFromLLVMContext :=
    TNewThreadSafeContextProc(Resolve('LLVMOrcCreateNewThreadSafeContextFromLLVMContext'));
  OrcDisposeThreadSafeContext := TDisposeThreadSafeContextProc(Resolve('LLVMOrcDisposeThreadSafeContext'));
  OrcCreateNewThreadSafeModule := TNewThreadSafeModuleProc(Resolve('LLVMOrcCreateNewThreadSafeModule'));
  OrcDisposeThreadSafeModule := TDisposeThreadSafeModuleProc(Resolve('LLVMOrcDisposeThreadSafeModule'));
  OrcCreateLLJIT := TCreateLLJITProc(Resolve('LLVMOrcCreateLLJIT'));
  OrcDisposeLLJIT := TDisposeLLJITProc(Resolve('LLVMOrcDisposeLLJIT'));
  OrcLLJITGetMainJITDylib := TGetMainJITDylibProc(Resolve('LLVMOrcLLJITGetMainJITDylib'));
  OrcLLJITAddLLVMIRModule := TAddLLVMIRModuleProc(Resolve('LLVMOrcLLJITAddLLVMIRModule'));
  OrcLLJITLookup := TLookupProc(Resolve('LLVMOrcLLJITLookup'));
  GetErrorMessage := TGetErrorMessageProc(Resolve('LLVMGetErrorMessage'));
  DisposeErrorMessage := TDisposeErrorMessageProc(Resolve('LLVMDisposeErrorMessage'));
  // Header-inline in LLVM-C (Target.h macros): the X86 exports are void().
  InitX86TargetInfo := TInitTargetProc(Resolve('LLVMInitializeX86TargetInfo'));
  InitX86Target := TInitTargetProc(Resolve('LLVMInitializeX86Target'));
  InitX86TargetMC := TInitTargetProc(Resolve('LLVMInitializeX86TargetMC'));
  InitX86AsmPrinter := TInitTargetProc(Resolve('LLVMInitializeX86AsmPrinter'));
end;

var
  Major, Minor, Patch: Cardinal;
  Ctx, Module, Int32Ty, FnTy, Fn, Block, Builder, Param0: Pointer;
  ParamTypes: array[0..0] of Pointer;
  TSCtx, TSM, JIT, MainDylib: Pointer;
  Addr: UInt64 = 0;
  Add1: TAdd1Func;

begin
  ReportMemoryLeaksOnShutdown := True;
  try
    Lib := LoadLibraryW(PChar('LLVM-C.dll'));
    if Lib = 0 then
    begin
      Writeln('SKIP LLVM-C.dll not found (optional source-built LLVM 24; see docs/LLVM-JIT.md)');
      Halt(0);
    end;
    try
      GetVersion := TGetVersionProc(GetProcAddress(Lib, PAnsiChar(UTF8String('LLVMGetVersion'))));
      if not Assigned(GetVersion) then
      begin
        Writeln('SKIP LLVM-C.dll without LLVMGetVersion (not an LLVM-C build)');
        FreeLibrary(Lib);
        Halt(0);
      end;
      GetVersion(@Major, @Minor, @Patch);
      Writeln('LLVM ', Major, '.', Minor, '.', Patch);
      if Major <> 24 then
      begin
        Writeln('SKIP LLVM-C.dll is not the pinned LLVM 24 source build');
        FreeLibrary(Lib);
        Halt(0);
      end;
      ResolveAll;

      InitX86TargetInfo;
      InitX86Target;
      InitX86TargetMC;
      InitX86AsmPrinter;

      Ctx := ContextCreate;
      Check(Ctx <> nil, 'LLVMContextCreate');
      Module := ModuleCreateWithNameInContext(PAnsiChar(UTF8String('gppasprobe')), Ctx);
      Check(Module <> nil, 'LLVMModuleCreateWithNameInContext');
      Int32Ty := Int32TypeInContext(Ctx);
      ParamTypes[0] := Int32Ty;
      FnTy := FunctionType(Int32Ty, @ParamTypes[0], 1, 0);
      Check(FnTy <> nil, 'LLVMFunctionType');
      Fn := AddFunction(Module, PAnsiChar(UTF8String('add1')), FnTy);
      Check(Fn <> nil, 'LLVMAddFunction');
      Block := AppendBasicBlockInContext(Ctx, Fn, PAnsiChar(UTF8String('entry')));
      Builder := CreateBuilderInContext(Ctx);
      PositionBuilderAtEnd(Builder, Block);
      Param0 := GetParam(Fn, 0);
      BuildRet(Builder, BuildAdd(Builder, Param0, ConstInt(Int32Ty, 1, 0), PAnsiChar(UTF8String(''))));
      DisposeBuilder(Builder);

      // ThreadSafeContext takes ownership of Ctx; ThreadSafeModule takes
      // ownership of Module; LLJIT takes ownership of the ThreadSafeModule.
      TSCtx := OrcCreateNewThreadSafeContextFromLLVMContext(Ctx);
      Check(TSCtx <> nil, 'LLVMOrcCreateNewThreadSafeContextFromLLVMContext');
      TSM := OrcCreateNewThreadSafeModule(Module, TSCtx);
      Check(TSM <> nil, 'LLVMOrcCreateNewThreadSafeModule');
      JIT := nil;
      CheckErr(OrcCreateLLJIT(@JIT, nil), 'LLVMOrcCreateLLJIT');
      Check(JIT <> nil, 'LLJIT created');
      MainDylib := OrcLLJITGetMainJITDylib(JIT);
      CheckErr(OrcLLJITAddLLVMIRModule(JIT, MainDylib, TSM), 'LLVMOrcLLJITAddLLVMIRModule');
      TSM := nil; // ownership transferred to LLJIT
      CheckErr(OrcLLJITLookup(JIT, @Addr, PAnsiChar(UTF8String('add1'))), 'LLVMOrcLLJITLookup');
      Check(Addr <> 0, 'add1 address resolved');

      Add1 := TAdd1Func(Addr);
      Check(Add1(41) = 42, 'add1(41) = 42');
      Check(Add1(-1) = 0, 'add1(-1) = 0');
      Writeln('add1(41) = 42');

      CheckErr(OrcDisposeLLJIT(JIT), 'LLVMOrcDisposeLLJIT');
      OrcDisposeThreadSafeContext(TSCtx);
    finally
      FreeLibrary(Lib);
    end;
  except
    on E: Exception do
    begin
      Writeln('FAIL probe exception: ', E.Message);
      Halt(1);
    end;
  end;
  Writeln('GpJsLlvmProbeTests PASS');
end.
