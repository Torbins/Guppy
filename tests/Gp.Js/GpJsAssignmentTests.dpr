{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpJsAssignmentTests;

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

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

procedure CheckNumber(const V: TGpJsValue; const Expected: Double; const Name: string);
begin
  if (V.Kind <> gpJsValueNumber) or (not SameValue(V.Number, Expected, 1.0e-9)) then
  begin
    Writeln('FAIL ', Name, ': got ', V.ToJsString);
    Halt(1);
  end;
end;

function EvalOrHalt(const Source: string; const Env: IGpJsEnvironment): TGpJsValue;
var
  P: TGpJsParseResult;
  R: TGpJsEvalResult;
begin
  P := TGpJsParser.ParseExpression(Source);
  if not P.IsOk then
  begin
    Writeln('FAIL parse ', Source, ': ', P.Error.Message);
    Halt(1);
  end;
  R := TGpJsEvaluator.Eval(P.Value, Env);
  if not R.IsOk then
  begin
    Writeln('FAIL eval ', Source, ': ', R.Error.Message);
    Halt(1);
  end;
  Result := R.Value;
end;

function EvalIsError(const Source: string; const Env: IGpJsEnvironment): Boolean;
var
  P: TGpJsParseResult;
  R: TGpJsEvalResult;
begin
  P := TGpJsParser.ParseExpression(Source);
  if not P.IsOk then
    Exit(True);
  R := TGpJsEvaluator.Eval(P.Value, Env);
  Result := R.IsError;
end;

function ParseIsOk(const Source: string): Boolean;
begin
  Result := TGpJsParser.ParseExpression(Source).IsOk;
end;

var
  Realm: TGpJsRealm;
  Env: IGpJsEnvironment;
  Obj: IGpJsObject;
begin
  ReportMemoryLeaksOnShutdown := True;
  Realm := TGpJsRealm.Create;
  Env := TGpJsEnvironment.Create(Realm);
  try
    Env.Define('x', TGpJsValue.MakeNumber(0));
    Env.Define('y', TGpJsValue.MakeNumber(0));
    Env.Define('a', TGpJsValue.MakeNumber(0));
    Env.Define('b', TGpJsValue.MakeNumber(0));

    // identifier assignment
    CheckNumber(EvalOrHalt('x = 5', Env), 5, 'assign returns value');
    CheckNumber(EvalOrHalt('x', Env), 5, 'assign updates binding');
    CheckNumber(EvalOrHalt('x = 1 + 2', Env), 3, 'assign expr');
    CheckNumber(EvalOrHalt('x', Env), 3, 'assign expr updates');
    CheckNumber(EvalOrHalt('x = x + 1', Env), 4, 'assign reads current');
    CheckNumber(EvalOrHalt('x', Env), 4, 'assign reads current updates');

    // right-associative chained assignment
    CheckNumber(EvalOrHalt('a = b = 1', Env), 1, 'chained assign returns');
    CheckNumber(EvalOrHalt('a', Env), 1, 'chained assign a');
    CheckNumber(EvalOrHalt('b', Env), 1, 'chained assign b');

    // assignment is lowest precedence
    CheckNumber(EvalOrHalt('x = a ? 10 : 20', Env), 10, 'assign conditional RHS');
    CheckNumber(EvalOrHalt('x', Env), 10, 'assign conditional updates');

    // assignment inside sequence / parens
    CheckNumber(EvalOrHalt('(x = 7, x + 1)', Env), 8, 'assign in sequence');
    CheckNumber(EvalOrHalt('x', Env), 7, 'assign in sequence updates');
    CheckNumber(EvalOrHalt('(x = 2)', Env), 2, 'assign in parens');

    // member assignment
    Obj := TGpJsObject.Create;
    Obj.SetProperty('k', TGpJsValue.MakeNumber(1));
    Env.Define('o', TGpJsValue.MakeObject(Obj)); // env holds Obj
    Env.Define('key', TGpJsValue.MakeString('k'));

    CheckNumber(EvalOrHalt('o.k = 5', Env), 5, 'member assign returns');
    CheckNumber(EvalOrHalt('o.k', Env), 5, 'member assign updates');
    CheckNumber(EvalOrHalt('o[''k''] = 6', Env), 6, 'member computed assign');
    CheckNumber(EvalOrHalt('o.k', Env), 6, 'member computed updates');
    CheckNumber(EvalOrHalt('o[key] = 7', Env), 7, 'member ident key assign');
    CheckNumber(EvalOrHalt('o.k', Env), 7, 'member ident key updates');
    CheckNumber(EvalOrHalt('o.k = o.k + 1', Env), 8, 'member assign reads current');
    CheckNumber(EvalOrHalt('o.k', Env), 8, 'member reads current updates');
    CheckNumber(EvalOrHalt('o.newprop = 3', Env), 3, 'member assign creates');
    CheckNumber(EvalOrHalt('o.newprop', Env), 3, 'member created readable');

    // chained member assignment `a = o.k = v`
    CheckNumber(EvalOrHalt('x = o.k = 9', Env), 9, 'chained member assign returns');
    CheckNumber(EvalOrHalt('x', Env), 9, 'chained member assign x');
    CheckNumber(EvalOrHalt('o.k', Env), 9, 'chained member assign member');

    // invalid assignment targets -> parse error
    Check(not ParseIsOk('1 = 2'), 'invalid target number');
    Check(not ParseIsOk('null = 1'), 'invalid target null');
    Check(not ParseIsOk('(x + 1) = 2'), 'invalid target expr');
    Check(not ParseIsOk('x = 1 = 2'), 'invalid nested target');

    // assignment to an undeclared name in sloppy code creates a
    // global binding (property of the global object); reading an
    // unresolvable name is a ReferenceError, `typeof` stays safe.
    CheckNumber(EvalOrHalt('zzz = 1', Env), 1, 'assign undeclared sloppy returns');
    CheckNumber(EvalOrHalt('zzz', Env), 1, 'assign undeclared sloppy readable');
    CheckNumber(EvalOrHalt('globalThis.zzz', Env), 1, 'assign undeclared lands on globalThis');
    Check(EvalIsError('missingName', Env), 'read undeclared is error');
    Check(EvalOrHalt('typeof missingName', Env).Kind = gpJsValueString, 'typeof undeclared ok');

    // 44.f: member assign on a primitive base is a sloppy no-op
    // (returns the RHS); nullish bases still error.
    CheckNumber(EvalOrHalt('(1).a = 2', Env), 2, 'member assign on number no-op returns RHS');
    Check(EvalIsError('null.a = 2', Env), 'member assign on null error');
    Check(EvalIsError('undefined.a = 2', Env), 'member assign on undefined error');
  finally
    Env := nil; // releases Obj
    Realm.Free;
  end;

  Writeln('GpJsAssignmentTests PASS');
end.
