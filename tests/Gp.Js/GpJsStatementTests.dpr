{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpJsStatementTests;

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

{ 43.a statements: var/let/const, block, if, while/do/for, for-in/of,
  break/continue/labels, return, throw/try/catch/finally, switch,
  expression statements, program. Staged: var is block-scoped like
  let (no function hoisting until 43.b), semicolons required except
  before a closing brace or EOF (full ASI is 43.e), runtime errors
  thrown into catch carry a staged string message, for-of iterates
  strings and array-like objects only, top-level return yields value. }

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
  Obj, Arr: IGpJsObject;
  V: TGpJsValue;
  R: TGpJsEvalResult;
  P: TGpJsParseResult;

procedure CheckNumber(const AValue: TGpJsValue; const Expected: Double; const Name: string);
begin
  if (AValue.Kind <> gpJsValueNumber) or (not SameValue(AValue.Number, Expected, 1.0e-9)) then
  begin
    Writeln('FAIL ', Name, ': got ', AValue.ToJsString);
    Halt(1);
  end;
end;

procedure CheckString(const AValue: TGpJsValue; const Expected, Name: string);
begin
  if (AValue.Kind <> gpJsValueString) or (AValue.StringValue <> Expected) then
  begin
    Writeln('FAIL ', Name, ': got ', AValue.ToJsString);
    Halt(1);
  end;
end;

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

procedure CheckExecNumber(const Source: string; const Expected: Double; const Name: string);
begin
  CheckNumber(ExecOk(Source), Expected, Name);
end;

procedure CheckExecError(const Source: string; const Name: string);
begin
  R := TGpJsEvaluator.ExecSource(Source, Env);
  Check(not R.IsOk, Name);
end;

begin
  ReportMemoryLeaksOnShutdown := True;
  Realm := TGpJsRealm.Create;
  Env := TGpJsEnvironment.Create(Realm);
  try
    // ---- declarations and program shape ----
    CheckExecNumber('var x = 5; x + 1', 6, 'var decl then expression');
    CheckExecNumber('let y = 2; var z = y * 3; z', 6, 'let and var');
    CheckExecNumber('var a = 1, b = 2; a + b', 3, 'multiple declarators');
    CheckExecNumber('1 + 2', 3, 'expression program');
    Check(TGpJsEvaluator.ExecSource('', Env).IsOk, 'empty program ok');
    Check(TGpJsEvaluator.ExecSource('', Env).Value.IsUndefined, 'empty program undefined');
    Check(TGpJsEvaluator.ExecSource('var x = 1', Env).IsOk, 'EOF semicolon-lite');
    P := TGpJsParser.ParseProgram('var x = 1; if (x) { x = 2; }');
    Check(P.IsOk and (P.Value.Kind = gpJsNodeProgram) and (Length(P.Value.Children) = 2), 'program AST shape');
    Check(not TGpJsParser.ParseExpression('var x = 1').IsOk, 'statement is not an expression');
    Check(TGpJsParser.ParseProgram('function f() {}').IsOk, 'function declaration parses (43.b)');

    // ---- block scoping (staged: var behaves block-scoped too) ----
    // Fresh realm: an earlier snippet declared `var x` in the shared
    // Env, and a program-level `let x` after a global `var x` is a
    // SyntaxError (65.b restricted-global check).
    var FreshRealm := TGpJsRealm.Create;
    try
      var SavedEnv := Env;
      Env := TGpJsEnvironment.Create(FreshRealm);
      try
        CheckExecNumber('let x = 1; { let x = 2; } x', 1, 'let shadowed in block');
        CheckExecNumber('var x = 1; { var x = 2; } x', 2, 'var in block is function-scoped (65.i)');
      finally
        Env := SavedEnv;
      end;
    finally
      FreshRealm.Free;
    end;
    CheckExecNumber('var r = 0; { r = 5 } r', 5, 'semicolon before } optional');
    CheckExecNumber('const c = 1; { const d = 2; } c', 1, 'const in block');

    // ---- const assignment is an error ----
    CheckExecError('const c = 1; c = 2;', 'const assignment rejected');
    CheckExecError('const c = 1; { c = 2; }', 'const assignment from inner scope rejected');

    // ---- if / else ----
    CheckExecNumber('var r = 0; if (true) r = 1; else r = 2; r', 1, 'if then');
    CheckExecNumber('var r = 0; if (false) r = 1; else r = 2; r', 2, 'if else');
    CheckExecNumber('var r = 0; if (true) if (false) r = 1; else r = 2; r', 2, 'dangling else binds inner');

    // ---- loops ----
    CheckExecNumber('var i = 0; var s = 0; while (i < 5) { s = s + i; i = i + 1; } s', 10, 'while sum');
    CheckExecNumber('var i = 0; while (i < 3) i = i + 1; i', 3, 'while single statement body');
    CheckExecNumber('var i = 10; do i = i + 1; while (i < 5); i', 11, 'do-while runs once');
    CheckExecNumber('var s = 0; for (var i = 0; i < 4; i = i + 1) s = s + i; s', 6, 'classic for with var');
    CheckExecNumber('for (var i = 0; ; ) { if (i >= 3) break; i = i + 1; } i', 3, 'for empty cond with break');
    CheckExecNumber('var i = 0; for (;;) { i = i + 1; if (i >= 2) break; } i', 2, 'for empty init/update');
    CheckExecNumber('var s = 0; for (var i = 0; i < 5; i = i + 1) { if (i == 2) continue; s = s + i; } s', 8, 'continue still runs update');
    CheckExecNumber('var s = 0; for (var i = 0; i < 2; i = i + 1) { let y = i * 10; s = s + y; } s', 10, 'let in loop body block');

    // ---- labels ----
    CheckExecNumber(
      'var o = 0; outer: for (var i = 0; i < 3; i = i + 1) { for (var j = 0; j < 3; j = j + 1) { if (j == 1) break outer; o = o + 1; } } o',
      1, 'labeled break exits outer loop');
    CheckExecNumber(
      'var s = 0; outer: for (var i = 0; i < 3; i = i + 1) { for (var j = 0; j < 3; j = j + 1) { if (j == 1) continue outer; s = s + 1; } } s',
      3, 'labeled continue jumps outer loop');
    CheckExecNumber('var r = 0; lbl: { r = 5; break lbl; r = 6; } r', 5, 'labeled block break');
    CheckExecError('break;', 'break outside loop is error');

    // ---- for-in / for-of (objects built Pascal-side; no literals yet) ----
    Obj := TGpJsObject.Create;
    try
      Obj.SetProperty('a', TGpJsValue.MakeNumber(1));
      Obj.SetProperty('b', TGpJsValue.MakeNumber(2));
      Obj.DefineOwnProperty('hidden', TGpJsValue.MakeNumber(100), True, False, True);
      Env.Define('o', TGpJsValue.MakeObject(Obj));
      CheckExecNumber('var s = 0; for (var k in o) s = s + o[k]; s', 3, 'for-in sums enumerable values');
      CheckExecNumber('var k = ''''; var n = 0; for (k in o) n = n + 1; n', 2, 'for-in assignment target');
      Arr := TGpJsObject.Create;
      try
        Arr.SetProperty('length', TGpJsValue.MakeNumber(2));
        Arr.SetProperty('0', TGpJsValue.MakeString('x'));
        Arr.SetProperty('1', TGpJsValue.MakeString('y'));
        Env.Define('arr', TGpJsValue.MakeObject(Arr));
        CheckString(ExecOk('var t = ''''; for (var v of arr) t = t + v; t'), 'xy', 'for-of array-like');
      finally
        Env.Delete('arr');
      end;
    finally
      Env.Delete('o');
    end;
    CheckString(ExecOk('var s = ''''; for (var ch of ''ab'') s = s + ch; s'), 'ab', 'for-of string');
    CheckExecError('for (var v of 42) { }', 'for-of non-iterable is error');

    // ---- switch ----
    CheckExecNumber('var r = 0; switch (2) { case 1: r = 1; break; case 2: r = 2; case 3: r = r + 10; break; default: r = 99; } r', 12, 'switch fallthrough');
    CheckExecNumber('var r = 0; switch (9) { case 1: r = 1; break; default: r = 99; } r', 99, 'switch default');
    CheckExecNumber('var r = 7; switch (9) { case 1: r = 1; break; } r', 7, 'switch no match no default');
    CheckExecNumber('var r = 0; switch (''2'') { case 2: r = 1; break; default: r = 2; } r', 2, 'switch strict equality');

    // ---- throw / try / catch / finally ----
    CheckExecNumber('var r = 0; try { throw 7; } catch (e) { r = e; } r', 7, 'catch binds thrown value');
    CheckExecNumber('var r = 0; try { r = missing.x; } catch (e) { r = 1; } r', 1, 'catch runtime error');
    CheckExecNumber('var r = 0; try { throw 1; } catch (e) { r = 2; } finally { r = r + 10; } r', 12, 'catch then finally');
    CheckExecNumber('var r = 1; try { r = 2; } finally { r = 3; } r', 3, 'finally on normal path');
    CheckExecNumber('var r = 0; try { try { throw 5; } finally { r = 9; } } catch (e) { r = e; } r', 5, 'finally runs, throw propagates');
    CheckExecNumber('var r = 0; try { throw ''x''; } catch { r = 1; } r', 1, 'optional catch binding');
    R := TGpJsEvaluator.ExecSource('throw 42;', Env);
    Check((not R.IsOk) and (R.Error.Message = '42'), 'uncaught throw 42');
    R := TGpJsEvaluator.ExecSource('var q = 0; try { throw 5; } finally { q = 9; }', Env);
    Check(not R.IsOk, 'uncaught throw through finally is error');
    Check(Env.TryGet('q', V) and (V.Number = 9), 'finally ran before uncaught throw');

    // ---- return (staged top-level; consumed by functions in 43.b) ----
    CheckExecError('return 5;', 'top-level return rejected (65.b script goal)');
    CheckExecError('1; return 5; 2;', 'top-level return rejected (65.b script goal)');
  finally
    Env := nil;
    Realm.Free;
  end;

  Writeln('GpJsStatementTests PASS');
end.
