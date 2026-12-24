{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpJs43dTests;

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

{ 43.d: compound assignment, ++/--, logical assignment, optional
  chaining (delete/typeof/void/?? landed earlier). Staged: member
  compound assignment reads the current value through the ordinary
  [[Get]] (getters run) and writes through [[Set]]; parentheses do
  not break `this` binding in member calls (AST has no paren node);
  undeclared identifiers throw ReferenceError on read (so
  ++/compound on them fails at the read). }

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

procedure CheckExecStr(const Source: string; const Expected, Name: string);
var
  Res: TGpJsValue;
begin
  Res := ExecOk(Source);
  if (Res.Kind <> gpJsValueString) or (Res.StringValue <> Expected) then
  begin
    Writeln('FAIL ', Name, ': got ', Res.ToJsString);
    Halt(1);
  end;
end;

procedure CheckExecError(const Source: string; const Name: string);
begin
  Check(not TGpJsEvaluator.ExecSource(Source, Env).IsOk, Name);
end;

begin
  ReportMemoryLeaksOnShutdown := True;
  Realm := TGpJsRealm.Create;
  Env := TGpJsEnvironment.Create(Realm);
  try
    // ---- compound assignment (identifier) ----
    CheckExecNum('var x = 10; x += 5; x', 15, '+= identifier');
    CheckExecNum('var x = 10; x -= 4; x', 6, '-= identifier');
    CheckExecNum('var x = 3; x *= 4; x', 12, '*= identifier');
    CheckExecNum('var x = 20; x /= 5; x', 4, '/= identifier');
    CheckExecNum('var x = 20; x %= 6; x', 2, '%= identifier');
    CheckExecNum('var x = 2; x **= 3; x', 8, '**= identifier');
    CheckExecNum('var x = 1; x <<= 4; x', 16, '<<= identifier');
    CheckExecNum('var x = 32; x >>= 2; x', 8, '>>= identifier');
    CheckExecNum('var x = -1; x >>>= 28; x', 15, '>>>= identifier');
    CheckExecNum('var x = -33; x >>= 2; x', -9, '>>= negative arithmetic shift');
    CheckExecNum('-8 >> 2', -2, 'binary >> negative');
    CheckExecNum('-1 >> 1', -1, 'binary >> -1');
    CheckExecNum('var x = 12; x &= 10; x', 8, '&= identifier');
    CheckExecNum('var x = 12; x |= 3; x', 15, '|= identifier');
    CheckExecNum('var x = 12; x ^= 10; x', 6, '^= identifier');
    CheckExecStr('var s = ''a''; s += ''b''; s', 'ab', '+= string identifier');

    // ---- compound assignment (member, string concat) ----
    CheckExecNum('var o = {n: 5}; o.n += 2; o.n', 7, '+= member');
    CheckExecNum('var o2 = {n: 5}; o2.n *= o2.n; o2.n', 25, '*= member self');
    CheckExecStr('var op = {s: ''a''}; op.s += ''b''; op.s', 'ab', '+= string member');

    // ---- logical assignment with side-effect counting ----
    CheckExecNum(
      'var calls = 0; function inc() { calls = calls + 1; return 9; } ' +
      'var a = 1; a ||= inc(); a', 1, '||= keeps truthy');
    CheckExecNum('calls', 0, '||= did not evaluate RHS');
    CheckExecNum('var b = 0; b ||= inc(); b', 9, '||= assigns when falsy');
    CheckExecNum('calls', 1, '||= evaluated RHS once');
    CheckExecNum('var c2 = 5; c2 &&= inc(); c2', 9, '&&= assigns when truthy');
    CheckExecNum('var d = 0; d &&= inc(); d', 0, '&&= keeps falsy');
    CheckExecNum('calls', 2, '&&= skipped RHS for falsy');
    CheckExecNum('var e = null; e ??= inc(); e', 9, '??= assigns when nullish');
    CheckExecNum('var f = 0; f ??= inc(); f', 0, '??= keeps 0 (not nullish)');
    CheckExecNum('calls', 3, '??= skipped RHS for 0');

    // ---- ++ / -- ----
    CheckExecNum('var i = 5; i++; i', 6, 'postfix ++ stores');
    CheckExecNum('var i = 5; i++', 5, 'postfix ++ yields old');
    CheckExecNum('var i = 5; ++i', 6, 'prefix ++ yields new');
    CheckExecNum('var i = 5; i--; i', 4, 'postfix -- stores');
    CheckExecNum('var i = 5; --i', 4, 'prefix -- yields new');
    CheckExecNum('var s = ''5''; s++; s', 6, '++ coerces string to number');
    CheckExecNum('var om = {n: 1}; om.n++; om.n', 2, 'postfix ++ member');
    CheckExecNum('var om2 = {n: 1}; ++om2.n', 2, 'prefix ++ member');
    CheckExecError('const cst = 1; cst++;', '++ on const is error');
    CheckExecError('++missing;', 'prefix ++ on undeclared is error');

    // ---- optional chaining ----
    CheckExecNum('var deep = {a: {b: 2}}; deep?.a?.b', 2, '?. chain reads through');
    Check(ExecOk('var nn = null; nn?.a').IsUndefined, '?. on null is undefined');
    Check(ExecOk('nn?.a.b.c').IsUndefined, '?. short-circuits rest of chain');
    Check(ExecOk('nn?.a()').IsUndefined, '?.() on nullish base is undefined');
    Check(ExecOk('deep?.missing?.()').IsUndefined, '?.() on missing method is undefined');
    CheckExecNum('var dm = {n: 4, getN() { return this.n; }}; dm?.getN()', 4,
      '?. with call keeps this');
    CheckExecNum('var dm2 = {a: {b: 3}}; dm2?.a.b', 3, '?. then plain . continues');
    CheckExecError('var nn2 = null; nn2.a;', 'plain . on null still errors');
    // arguments/keys are not evaluated when a ?. link short-circuits
    CheckExecNum(
      'var calls2 = 0; function spy() { calls2 = calls2 + 1; return ''k''; } ' +
      'var n3 = null; n3?.[spy()]; calls2',
      0, '?.[expr] skips key evaluation on nullish');
    CheckExecNum(
      'var mm = {m() { return 1; }}; var n4 = null; n4?.m(spy()); calls2',
      0, '?.() skips argument evaluation on nullish');
    // ?. followed by digit lexes as ? .5 : (conditional)
    CheckExecNum('true?.5:2', 0.5, '?. before digit is conditional + .5');

    // ---- delete / typeof / void / ?? (landed earlier, spot-checked) ----
    CheckExecNum('var od = {x: 1, y: 2}; delete od.x; od.y', 2, 'delete member statement');
    Check(ExecOk('od.x').IsUndefined, 'deleted member reads undefined');
    CheckExecStr('typeof od', 'object', 'typeof object');
    CheckExecStr('typeof missingName', 'undefined', 'typeof undeclared');
    Check(ExecOk('void (1 + 2)').IsUndefined, 'void yields undefined');
    CheckExecNum('null ?? 5', 5, '?? nullish right');
    CheckExecNum('0 ?? 5', 0, '?? keeps 0');
  finally
    Env := nil;
    Realm.Free;
  end;

  Writeln('GpJs43dTests PASS');
end.
