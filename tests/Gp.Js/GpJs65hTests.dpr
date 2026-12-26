{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpJs65hTests;

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

{ PLAN 65.h: types/ASI/eval remainder. Decimal-literal overflow to
  Infinity and Math.pow-chain exactness (65.d bonuses, pinned here),
  do-while same-line ASI (the terminating semicolon is optional),
  S7.4_A5 single-line comments ending at U+000A/U+000D/U+2028/U+2029
  only, eval block completion values (empty completions do not
  overwrite a previous value), isPrototypeOf through the constructor
  prototype chain (function prototypes inherit Object.prototype),
  and the [[SetPrototypeOf]] guard on non-extensible objects. }

uses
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
  Gp.Js.RegExp in '..\..\src\Gp.Js\Gp.Js.RegExp.pas',
  Gp.Js.Evaluator in '..\..\src\Gp.Js\Gp.Js.Evaluator.pas',
  Gp.Js.Builtins in '..\..\src\Gp.Js\Gp.Js.Builtins.pas';

var
  Realm: TGpJsRealm;
  Env: IGpJsEnvironment;

function ExecOk(const Source: string): TGpJsValue;
var
  R: TGpJsEvalResult;
begin
  R := TGpJsEvaluator.ExecSource(Source, Env);
  if not R.IsOk then
  begin
    Writeln('FAIL exec ', Source, ': ', R.Error.Message);
    Halt(1);
  end;
  Result := R.Value;
end;

procedure CheckExecBool(const Source: string; const Expected: Boolean;
  const Name: string);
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

procedure CheckExecUndefined(const Source: string; const Name: string);
begin
  if ExecOk(Source).Kind <> gpJsValueUndefined then
  begin
    Writeln('FAIL ', Name, ': expected undefined');
    Halt(1);
  end;
end;

begin
  ReportMemoryLeaksOnShutdown := True;
  Realm := TGpJsRealm.Create;
  Env := TGpJsEnvironment.Create(Realm);

  // ---- Decimal-literal overflow (8.5.1) and Math.pow chain (S8.5_A13_T2) ----
  CheckExecBool(
    '1.797693134862315808e+308 === Infinity &&' +
    ' 1.797693134862315708145274237317e+308 < Infinity &&' +
    ' 1e309 === Infinity && 1e308 < Infinity',
    True, 'decimal literal overflow to Infinity');
  CheckExecBool(
    '(1 * (Math.pow(2, 52)) * (Math.pow(2, 971))) === 8.98846567431158e+307 &&' +
    ' (1 * ((Math.pow(2, 53)) - 1) * (Math.pow(2, 971))) === 1.7976931348623157e+308 &&' +
    ' (-1 * (Math.pow(2, 52)) * (Math.pow(2, 971))) === -8.98846567431158e+307',
    True, 'Math.pow chain exactness');

  // ---- do-while same-line ASI (do-while-same-line.js) ----
  CheckExecBool(
    'var x65h; do break; while (0) x65h = 42; x65h === 42',
    True, 'do-while same-line: break then assignment runs');
  CheckExecBool(
    'var y65h = 0; do do do; while (y65h) while (y65h) while (y65h) y65h = 39;' +
    ' y65h === 39',
    True, 'do-while same-line: nested do-while chain');
  CheckExecBool(
    'var z65h = 0; do z65h++; while (z65h < 3); z65h === 3',
    True, 'do-while with semicolon still loops');

  // ---- S7.4_A5: only line terminators end a single-line comment ----
  ExecOk('var yy65h = 0;');
  CheckExecBool(
    'eval("//var " + String.fromCharCode(10) + "yy65h = -1"); yy65h === -1',
    True, 'line feed ends single-line comment');
  ExecOk('yy65h = 0;');
  CheckExecBool(
    'eval("//var " + String.fromCharCode(13) + "yy65h = -1"); yy65h === -1',
    True, 'carriage return ends single-line comment');
  ExecOk('yy65h = 0;');
  CheckExecBool(
    'eval("//var " + String.fromCharCode(8232) + "yy65h = -1"); yy65h === -1',
    True, 'line separator ends single-line comment');
  ExecOk('yy65h = 0;');
  CheckExecBool(
    'eval("//var " + String.fromCharCode(8233) + "yy65h = -1"); yy65h === -1',
    True, 'paragraph separator ends single-line comment');
  ExecOk('yy65h = 0;');
  CheckExecBool(
    'eval("//var " + String.fromCharCode(65) + "yy65h = -1"); yy65h === 0',
    True, 'ordinary character does not end single-line comment');

  // ---- eval block completion value (statementList) ----
  CheckExecBool('eval(''{length: 3000}{}'') === 3000',
    True, 'eval: block completion survives a following empty block');
  CheckExecBool('eval(''1;{}'') === 1',
    True, 'eval: expression completion survives a following empty block');
  CheckExecBool('eval(''{42}'') === 42',
    True, 'eval: single block completion value');
  CheckExecBool('eval(''1; var q65h = 2'') === 1',
    True, 'eval: declaration has an empty completion');
  CheckExecBool('eval(''var q65h2 = 2; 7'') === 7',
    True, 'eval: last expression completion wins');
  CheckExecUndefined('eval(''{}'')', 'eval: empty block completion is undefined');

  // ---- isPrototypeOf through the constructor prototype chain ----
  CheckExecBool(
    'var proto65h = {}; function Foo65h() {} var inst65h = new Foo65h;' +
    ' Object.prototype.isPrototypeOf(inst65h) === true &&' +
    ' Foo65h.prototype.isPrototypeOf(inst65h) === true &&' +
    ' proto65h.isPrototypeOf(inst65h) === false',
    True, 'isPrototypeOf: instance chain via function prototype');
  CheckExecBool(
    'Foo65h.prototype = proto65h; var inst65h2 = new Foo65h;' +
    ' proto65h.isPrototypeOf(inst65h2) === true &&' +
    ' Object.prototype.isPrototypeOf(inst65h2) === true &&' +
    ' proto65h.isPrototypeOf(inst65h) === false',
    True, 'isPrototypeOf: reassigned constructor prototype applies to new instances only');
  CheckExecBool(
    'Object.getPrototypeOf(Foo65h.prototype) === Object.prototype' +
    ' || Object.getPrototypeOf(new Foo65h) === proto65h',
    True, 'isPrototypeOf: prototype object is on Object.prototype chain');

  // ---- Prototype-mutation guard on non-extensible objects ----
  CheckExecBool(
    'var x65h = Object.preventExtensions({}); var y65h = {};' +
    ' try { x65h.__proto__ = y65h; } catch (e) {}' +
    ' Object.getPrototypeOf(x65h) === Object.prototype',
    True, '__proto__ assignment does not mutate a non-extensible object');
  CheckExecBool(
    'var xe65h = {}; var ye65h = {}; xe65h.__proto__ = ye65h;' +
    ' Object.getPrototypeOf(xe65h) === ye65h',
    True, '__proto__ assignment still works on an extensible object');
  CheckExecBool(
    'var xs65h = Object.preventExtensions({}); var ys65h = {}; var threw65h = false;' +
    ' try { Object.setPrototypeOf(xs65h, ys65h); } catch (e) { threw65h = true; }' +
    ' threw65h && Object.getPrototypeOf(xs65h) === Object.prototype',
    True, 'Object.setPrototypeOf throws and does not mutate a non-extensible object');

  Env := nil;
  Realm.Free;

  Writeln('GpJs65hTests PASS');
end.
