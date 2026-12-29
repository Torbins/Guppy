{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpJs44c3Tests;

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

{ 44.c.3: immortal evaluator registries retired. Envs/scopes are
  pool-owned; executing frames (blocks, catch, switch, loop
  iterations, calls, static class parts, suspended generators) are
  refcounted GC roots only for their duration. Closures keep captured
  scopes alive through the function->scope trace edge after the
  frame pops. Collection remains boundary-only (44.c.2). }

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
  Realm: TGpJsRealm;
  Env: IGpJsEnvironment;
  R: TGpJsEvalResult;
  Before: Integer;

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

procedure CheckExecBool(const Source: string; const Expected: Boolean; const Name: string);
var
  Res: TGpJsValue;
begin
  Res := ExecOk(Source);
  if (Res.Kind <> gpJsValueBoolean) or (Res.BooleanValue <> Expected) then
  begin
    Writeln('FAIL ', Name, ': got ', Res.ToJsString);
    Halt(1);
  end;
end;

begin
  ReportMemoryLeaksOnShutdown := True;
  Realm := TGpJsRealm.Create;
  Env := TGpJsEnvironment.Create(Realm);
  Realm.Heap.Register(Env);
  Realm.Heap.Register(Env.Scope);
  Realm.Heap.AddRoot(Env);
  try
    // Block-captured scope survives collection through the closure.
    ExecOk('var f; { var x = {v: 9}; f = function() { return x; }; }');
    Realm.Heap.CollectAll;
    CheckExecNum('f().v', 9, 'block closure keeps captured object');
    CheckExecBool('f() === f()', True, 'block closure identity stable');

    // Per-iteration block bindings stay distinct after collection.
    // let (not var: var is function-scoped and would share one
    // binding across iterations, 65.i).
    ExecOk('var fns = []; for (var i = 0; i < 3; i++) { let j = i * 10; ' +
      'fns[i] = function() { return j; }; }');
    Realm.Heap.CollectAll;
    CheckExecNum('fns[0]()', 0, 'iteration 0 closure');
    CheckExecNum('fns[1]()', 10, 'iteration 1 closure');
    CheckExecNum('fns[2]()', 20, 'iteration 2 closure');

    // Catch-binding closure survives collection.
    ExecOk('var cf; try { throw {v: 3}; } catch (e) { cf = function() { return e; }; }');
    Realm.Heap.CollectAll;
    CheckExecNum('cf().v', 3, 'catch closure keeps thrown object');

    // Suspended generator frame (locals on its thread) survives
    // collections on this thread, minor and major.
    ExecOk('function* gg() { var local = {v: 5}; yield local; yield local.v; } ' +
      'var g2 = gg(); var first = g2.next().value;');
    Realm.Heap.CollectYoung;
    Realm.Heap.CollectAll;
    CheckExecNum('first.v', 5, 'yielded local intact after collections');
    CheckExecNum('g2.next().value', 5, 'suspended generator resumes with locals');
    CheckExecBool('g2.next().done', True, 'generator drained to completion');

    // Named-function-expression cycle is reclaimable now that no
    // registry roots it.
    ExecOk('var holder = (function named() { return named; })(); holder = undefined;');
    Before := Realm.Heap.RegisteredCount;
    Realm.Heap.CollectAll;
    Check(Before - Realm.Heap.RegisteredCount >= 2, 'named-FE cycle reclaimed');

    var Child := Env.CreateChild;
    Check(not Realm.Heap.IsRegistered(Child.GCSelf), 'child wrapper is reference counted');
    Check(Realm.Heap.IsRegistered(Child.Scope.GCSelf), 'child scope remains traced');
    Child := nil;

    // Dropped block-cycle garbage is reclaimed (no immortal registry
    // keeps block scopes/functions alive any more).
    ExecOk('var junk; { let jo = {}; jo.self = jo; junk = jo; }');
    var Junk := TGpJsEvaluator.EvalSource('junk', Env);
    var JunkObject: IGpJsGCObject;
    Check(Junk.IsOk and Supports(Junk.Value.ObjectValue, IGpJsGCObject, JunkObject),
      'block cycle is a GC object');
    Junk := Default(TGpJsEvalResult);
    ExecOk('junk = undefined;');
    Check(Realm.Heap.IsRegistered(JunkObject.GCSelf), 'block cycle pending reclamation');
    Realm.Heap.CollectAll;
    Check(not Realm.Heap.IsRegistered(JunkObject.GCSelf), 'block cycle garbage reclaimed');
    JunkObject := nil;
    CheckExecNum('2 + 2', 4, 'engine works at end');
  finally
    Realm.Heap.RemoveRoot(Env);
    Env := nil; // heap owns the registered env/scope now; Realm frees them
    Realm.Free;
  end;

  Writeln('GpJs44c3Tests PASS');
end.
