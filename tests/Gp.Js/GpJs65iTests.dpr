{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpJs65iTests;

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

{ PLAN 65.i: residuals of the PLAN 48 full-set baseline.
  - `var` in a block assigns to the hoisted (function/program)
    binding instead of shadowing it in the per-iteration block env
    (language/statements/while/S12.6.2_A4_T2/T4 hung).
  - ToIntegerOrInf results are clamped before Int64 conversion
    (Trunc(Infinity) was UB: indexOf/lastIndexOf/slice/splice hung
    on Infinity bounds), unshift guards the 2**53-1 new-length
    limit, deletes holes on shift and propagates getter throws,
    and splice throws when the new length exceeds 2**53-1.
  - GeneratorValidate: resuming an executing generator throws a
    TypeError and marks it completed (GeneratorPrototype
    */from-state-executing hung on a self-deadlock), and a
    completed generator's next() returns done:true.
  - NumberToJsString fast path for integers below 2**53. }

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

begin
  ReportMemoryLeaksOnShutdown := True;
  Realm := TGpJsRealm.Create;
  Env := TGpJsEnvironment.Create(Realm);

  // ---- var in a block assigns to the hoisted binding ----
  CheckExecBool(
    'var x65i; do_out65i: while(1===1){ if(x65i) break; var x65i = 1; } x65i === 1',
    True, 'var in loop block updates the hoisted binding');
  CheckExecBool(
    'function f65i(){ if(true){ var y65i = 7; } return y65i; } f65i() === 7',
    True, 'var in block visible after the block (function scope)');
  CheckExecBool(
    'var z65i = 0; if(true){ var z65i = 5; } z65i === 5',
    True, 'var in block does not shadow the outer binding');

  // ---- Infinity bounds clamp before Int64 conversion ----
  CheckExecBool(
    'var a65i = [1, 2, 3]; a65i.indexOf(2, Infinity) === -1 &&' +
    ' a65i.indexOf(2, -Infinity) === 1 &&' +
    ' a65i.indexOf(2, "Infinity") === -1 &&' +
    ' a65i.lastIndexOf(2, Infinity) === 1 &&' +
    ' a65i.lastIndexOf(2, -Infinity) === -1',
    True, 'indexOf/lastIndexOf clamp Infinity bounds');
  CheckExecBool(
    'var b65i = [1, 2, 3]; b65i.slice(Infinity).length === 0 &&' +
    ' b65i.slice(-Infinity).length === 3 &&' +
    ' b65i.slice(0, Infinity).length === 3',
    True, 'slice clamps Infinity bounds');
  CheckExecBool(
    'var c65i = [1, 2, 3]; c65i.splice(Infinity, 1, 9).length === 0 &&' +
    ' c65i.length === 4 && c65i[3] === 9',
    True, 'splice clamps an Infinity start');

  // ---- unshift / splice 2**53-1 limits ----
  CheckExecBool(
    'var threw65i = false; try { Array.prototype.unshift.call({length: 9007199254740991}, null); }' +
    ' catch(e) { threw65i = (e instanceof TypeError); } threw65i',
    True, 'unshift throws TypeError when the new length exceeds 2**53-1');
  CheckExecBool(
    'var threw65i2 = false; try { Array.prototype.splice.call({length: 9007199254740991}, 0, 0, null); }' +
    ' catch(e) { threw65i2 = (e instanceof TypeError); } threw65i2',
    True, 'splice throws TypeError when the new length exceeds 2**53-1');
  CheckExecBool(
    'var u65i = {}; u65i.length = 9007199254740992; [].unshift.call(u65i) === 9007199254740991 &&' +
    ' u65i.length === 9007199254740991',
    True, 'no-arg unshift clamps length to 2**53-1 via ToLength');
  CheckExecBool(
    'var h65i = [1, , 3]; h65i.unshift(0); h65i[0] === 0 && h65i[1] === 1 &&' +
    ' !(2 in h65i) && h65i[3] === 3 && h65i.length === 4',
    True, 'unshift deletes holes instead of filling them with undefined');
  CheckExecBool(
    'function Stop65i() {} var g65i = { get "2"() { throw new Stop65i(); }, length: 3 };' +
    ' var threw65i3 = false; try { Array.prototype.unshift.call(g65i, null); }' +
    ' catch(e) { threw65i3 = (e instanceof Stop65i); } threw65i3 && g65i.length === 3',
    True, 'unshift propagates a getter throw and leaves length unchanged');

  // ---- GeneratorValidate: executing-state reentry ----
  CheckExecBool(
    'var it65i; function* g65i() { it65i.next(); } it65i = g65i();' +
    ' var caught65i = false; try { it65i.next(); } catch(e) { caught65i = (e instanceof TypeError); }' +
    ' var r65i = it65i.next(); caught65i && r65i.done === true && r65i.value === undefined',
    True, 'reentrant next() throws TypeError; completed next() returns done');
  CheckExecBool(
    'var it65i2; function* g65i2() { it65i2.return(42); } it65i2 = g65i2();' +
    ' var caught65i2 = false; try { it65i2.next(); } catch(e) { caught65i2 = (e instanceof TypeError); }' +
    ' var r65i2 = it65i2.next(); caught65i2 && r65i2.done === true',
    True, 'reentrant return() throws TypeError');
  CheckExecBool(
    'var it65i3; function* g65i3() { it65i3.throw(42); } it65i3 = g65i3();' +
    ' var caught65i3 = false; try { it65i3.next(); } catch(e) { caught65i3 = (e instanceof TypeError); }' +
    ' var r65i3 = it65i3.next(); caught65i3 && r65i3.done === true',
    True, 'reentrant throw() throws TypeError');
  CheckExecBool(
    'function* ok65i() { yield 1; yield 2; } var it65i4 = ok65i();' +
    ' it65i4.next().value === 1 && it65i4.next().value === 2 &&' +
    ' it65i4.next().done === true && it65i4.next().done === true',
    True, 'normal generator iteration unaffected');

  // ---- NumberToJsString integer fast path ----
  CheckExecBool(
    'String(524287) === "524287" && String(-42) === "-42" &&' +
    ' String(0) === "0" && String(9007199254740991) === "9007199254740991" &&' +
    ' String(1.5) === "1.5"',
    True, 'integer decimal formatting (fast and slow paths)');

  Env := nil;
  Realm.Free;

  Writeln('GpJs65iTests PASS');
end.
