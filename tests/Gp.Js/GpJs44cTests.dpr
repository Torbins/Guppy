{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpJs44cTests;

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

{ 44.c.1: GC heap + stop-the-world CollectAll (ADR-0008). Cycles that
  leak under plain refcounting (object self-reference, closure<->scope)
  are reclaimed once unreachable from roots. Staged: no automatic
  triggers or generations yet (44.c.2); evaluator registries are still
  GC roots (44.c.3); unregistered objects keep legacy lifetime. }

uses
  System.Math,
  System.SysUtils,
  Gp.Base in '..\..\src\Gp.Base\Gp.Base.pas',
  Gp.Unicode in '..\..\src\Gp.Base\Gp.Unicode.pas',
  Gp.UnicodeTables in '..\..\src\Gp.Base\Gp.UnicodeTables.pas',
  Gp.Js in '..\..\src\Gp.Js\Gp.Js.pas',
  Gp.Js.Value in '..\..\src\Gp.Js\Gp.Js.Value.pas',
  Gp.Js.Parser in '..\..\src\Gp.Js\Gp.Js.Parser.pas',
  Gp.Collections in '..\..\src\Gp.Base\Gp.Collections.pas',
  Gp.Js.GC in '..\..\src\Gp.Js\Gp.Js.GC.pas',
  Gp.Js.Objects in '..\..\src\Gp.Js\Gp.Js.Objects.pas',
  Gp.Js.Scope in '..\..\src\Gp.Js\Gp.Js.Scope.pas',
  Gp.Js.Realm in '..\..\src\Gp.Js\Gp.Js.Realm.pas',
  Gp.EventLoop in '..\..\src\Gp.Base\Gp.EventLoop.pas',
  Gp.Js.Promise in '..\..\src\Gp.Js\Gp.Js.Promise.pas',
  Gp.Js.Environment in '..\..\src\Gp.Js\Gp.Js.Environment.pas',
  Gp.Js.Functions in '..\..\src\Gp.Js\Gp.Js.Functions.pas',
  Gp.Js.Evaluator in '..\..\src\Gp.Js\Gp.Js.Evaluator.pas',
  Gp.Js.RegExp in '..\..\src\Gp.Js\Gp.Js.RegExp.pas',
  Gp.Js.Builtins in '..\..\src\Gp.Js\Gp.Js.Builtins.pas';

procedure Check(Condition: Boolean; const Name: string);
begin
  if not Condition then
  begin
    Writeln('FAIL ', Name);
    Halt(1);
  end;
end;

var
  Heap: TGpJsGCHeap;
  PrevHeap: TGpJsGCHeap;
  Root, Child, A, B, CObj: TGpJsObject;
  RootScope, Scope1: TGpJsScope;
  Func1, RootFunc: TGpJsFunction;
  V: TGpJsValue;
  Before, Reclaimed: Integer;
  Realm: TGpJsRealm;
  Env: IGpJsEnvironment;
  R: TGpJsEvalResult;

function ExecOk(const Source: string): TGpJsValue;
begin
  R := TGpJsEvaluator.ExecSource(Source, Env);
  if not R.IsOk then
  begin
    Writeln('FAIL exec ', Source, ': ', R.Error.Message);
    Halt(1);
  end;
  Result := R.Value;
end;

procedure CheckExecNum(const Source: string; const Expected: Double; const Name: string);
var
  Res: TGpJsValue;
begin
  Res := ExecOk(Source);
  if (Res.Kind <> gpJsValueNumber) or (not SameValue(Res.Number, Expected, 1.0e-9)) then
  begin
    Writeln('FAIL ', Name, ': got ', Res.ToJsString);
    Halt(1);
  end;
end;

begin
  ReportMemoryLeaksOnShutdown := True;

  // ---- Pascal level: object cycles ----
  Heap := TGpJsGCHeap.Create;
  PrevHeap := GpJsPushGCHeap(Heap);
  try
    Root := TGpJsObject.Create;
    Child := TGpJsObject.Create;
    Root.SetProperty('child', TGpJsValue.MakeObject(Child));
    A := TGpJsObject.Create;
    B := TGpJsObject.Create;
    A.SetProperty('peer', TGpJsValue.MakeObject(B));
    B.SetProperty('peer', TGpJsValue.MakeObject(A));
    CObj := TGpJsObject.Create;
    CObj.SetProperty('self', TGpJsValue.MakeObject(CObj));
    Heap.AddRoot(Root);
    Before := Heap.RegisteredCount;
    Check(Before = 5, 'five objects registered');
    Reclaimed := Heap.CollectAll;
    Check(Reclaimed = 3, 'orphan cycle + self-cycle reclaimed');
    Check(Heap.RegisteredCount = 2, 'rooted pair remains');
    Check(Heap.IsRegistered(Root) and Heap.IsRegistered(Child), 'rooted pair kept');
    Check(Root.TryGet('child', V) and V.IsObject and
      ((V.ObjectValue as TGpJsObject) = Child), 'rooted child still readable');
    Heap.RemoveRoot(Root);
    Reclaimed := Heap.CollectAll;
    Check(Reclaimed = 2, 'unrooted pair reclaimed');
    Check(Heap.RegisteredCount = 0, 'heap empty after sweep');
  finally
    GpJsPopGCHeap(PrevHeap);
    Heap.Free;
  end;

  // ---- Pascal level: closure <-> scope cycle ----
  Heap := TGpJsGCHeap.Create;
  PrevHeap := GpJsPushGCHeap(Heap);
  try
    Scope1 := TGpJsScope.Create(nil);
    Func1 := TGpJsFunction.Create('f', nil, Default(TGpJsAst), Scope1);
    Scope1.Define('f', TGpJsValue.MakeObject(Func1));
    RootScope := TGpJsScope.Create(nil);
    RootFunc := TGpJsFunction.Create('g', nil, Default(TGpJsAst), RootScope);
    RootScope.Define('g', TGpJsValue.MakeObject(RootFunc));
    // 64.g: IsNative is state set by TGpJsNativeFunction.Create, not a
    // hardcoded constant on the base class.
    Check(not Func1.IsNative and not RootFunc.IsNative, 'ordinary functions are not native');
    // Heap-registered like the other functions; the first CollectAll
    // below sweeps it, so it must not be freed manually here.
    var NativeFn := TGpJsNativeFunction.Create('n', nil, 0);
    Check(NativeFn.IsNative, 'native function is native');
    Check(not NativeFn.IsConstructor, 'native function is not a constructor by default');
    var ImplResult: TGpJsValue;
    Check(not NativeFn.InvokeNative(TGpJsValue.MakeUndefined, nil, ImplResult),
      'native with no impl does not invoke');
    Heap.AddRoot(RootScope);
    Before := Heap.RegisteredCount;
    Check(Before = 5, 'scope+function pairs registered');
    Reclaimed := Heap.CollectAll;
    Check(Reclaimed = 3, 'closure/scope cycle reclaimed');
    Check(Heap.IsRegistered(RootFunc), 'rooted closure kept');
    Heap.RemoveRoot(RootScope);
    Reclaimed := Heap.CollectAll;
    Check(Reclaimed = 2, 'rooted closure reclaimed after unroot');
    Check(Heap.RegisteredCount = 0, 'heap empty after closure sweep');
  finally
    GpJsPopGCHeap(PrevHeap);
    Heap.Free;
  end;

  // ---- JS level: cycles through the evaluator, with R3 cleanliness ----
  Realm := TGpJsRealm.Create;
  Env := TGpJsEnvironment.Create(Realm);
  // Register the root environment explicitly so its bindings are
  // traced as roots (evaluator-created envs register themselves).
  Realm.Heap.Register(Env);
  Realm.Heap.Register(Env.Scope);
  Realm.Heap.AddRoot(Env);
  try
    ExecOk('var o = {}; var p = {}; o.other = p; p.other = o; ' +
      'o = undefined; p = undefined;');
    Before := Realm.Heap.RegisteredCount;
    Reclaimed := Realm.Heap.CollectAll;
    Check(Reclaimed >= 2, 'JS object cycle reclaimed');
    Check(Realm.Heap.RegisteredCount < Before, 'heap shrank');
    CheckExecNum('1 + 2', 3, 'engine works after collect');
    ExecOk('var keep = {x: 41};');
    Realm.Heap.CollectAll;
    CheckExecNum('keep.x + 1', 42, 'reachable object survives collect');
    // Generator objects survive a collection while suspended.
    ExecOk('function* gen() { yield 1; yield 2; } var g = gen();');
    CheckExecNum('g.next().value', 1, 'generator first yield');
    Realm.Heap.CollectAll;
    CheckExecNum('g.next().value', 2, 'suspended generator survives collect');
    // 44.c.3: the named-function-expression scope cycle is no longer
    // registry-rooted and is reclaimed once holder is dropped.
    ExecOk('var holder = (function named() { return named; })(); holder = undefined;');
    Before := Realm.Heap.RegisteredCount;
    Realm.Heap.CollectAll;
    Check(Before - Realm.Heap.RegisteredCount >= 2,
      'named-FE scope cycle reclaimed');
    CheckExecNum('2 + 2', 4, 'engine works after named-FE collect');
  finally
    Realm.Heap.RemoveRoot(Env);
    Env := nil; // heap owns the registered env/scope now; Realm frees them
    Realm.Free;
  end;

  Writeln('GpJs44cTests PASS');
end.
