{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpJs65gTests;

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

{ PLAN 65.g: native/property metadata. Wrapper prototypes carry
  their primitive internal slot (Boolean.prototype [[BooleanData]]
  false, Number.prototype 0, String.prototype '', BigInt.prototype
  0n) so prototype methods and ToPrimitive work on the prototype
  itself; program-level function declarations create a global-object
  property that is writable, enumerable and non-configurable. }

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

  // ---- Boolean.prototype internal slot (S15.6.3.1_A1, 15.6.4.2/3_A1) ----
  CheckExecBool(
    'Boolean.prototype.toString() === ''false'' &&' +
    ' Boolean.prototype.toString(true) === ''false'' &&' +
    ' Boolean.prototype.valueOf() === false &&' +
    ' Boolean.prototype.valueOf(true) === false &&' +
    ' Boolean.prototype == false &&' +
    ' Object.prototype.toString.call(Boolean.prototype) === ''[object Boolean]''',
    True, 'Boolean.prototype behaves as false');
  CheckExecBool(
    'var bp65g = Boolean.prototype; delete bp65g.toString;' +
    ' Boolean.prototype.toString() === ''[object Boolean]''',
    True, 'Boolean.prototype falls back to Object.prototype.toString');
  CheckExecBool(
    'Object.getOwnPropertyDescriptor(Boolean.prototype.toString, ''name'').value === ''toString'' &&' +
    ' Object.getOwnPropertyDescriptor(Boolean.prototype.toString, ''name'').writable === false &&' +
    ' Object.getOwnPropertyDescriptor(Boolean.prototype.toString, ''name'').enumerable === false &&' +
    ' Object.getOwnPropertyDescriptor(Boolean.prototype.toString, ''name'').configurable === true &&' +
    ' Boolean.prototype.toString.length === 0 &&' +
    ' Object.getOwnPropertyDescriptor(Boolean.prototype.valueOf, ''length'').value === 0 &&' +
    ' Object.getOwnPropertyDescriptor(Boolean.prototype.valueOf, ''name'').value === ''valueOf''',
    True, 'Boolean prototype method name/length descriptors');

  // ---- Other wrapper prototypes carry their initial primitive ----
  CheckExecBool(
    'Number.prototype.toString() === ''0'' && Number.prototype.valueOf() === 0 &&' +
    ' Number.prototype == 0 &&' +
    ' Object.prototype.toString.call(Number.prototype) === ''[object Number]''',
    True, 'Number.prototype behaves as 0');
  CheckExecBool(
    'String.prototype.toString() === '''' && String.prototype.valueOf() === '''' &&' +
    ' String.prototype.length === 0 &&' +
    ' Object.prototype.toString.call(String.prototype) === ''[object String]'' &&' +
    ' (''x'' instanceof String) === false',
    True, 'String.prototype behaves as empty string');
  CheckExecBool(
    'BigInt.prototype.toString() === ''0'' && BigInt.prototype.valueOf() === 0n &&' +
    ' Object.prototype.toString.call(BigInt.prototype) === ''[object BigInt]''',
    True, 'BigInt.prototype behaves as 0n');
  CheckExecBool(
    'var nb65g = new Number(5); var sb65g = new String(''hi'');' +
    ' var bb65g = new Boolean(true);' +
    ' nb65g.valueOf() === 5 && sb65g.valueOf() === ''hi'' &&' +
    ' bb65g.valueOf() === true',
    True, 'wrapper instances still carry their own primitive');

  // ---- Program-level function declaration binding ----
  CheckExecBool(
    'function brandNew65g() {}' +
    ' var d65g = Object.getOwnPropertyDescriptor(this, ''brandNew65g'');' +
    ' d65g && d65g.writable === true && d65g.enumerable === true &&' +
    ' d65g.configurable === false && typeof brandNew65g === ''function'' &&' +
    ' d65g.value === brandNew65g',
    True, 'top-level function declaration descriptor');
  CheckExecBool(
    'function dup65g() { return 1; } function dup65g() { return 2; }' +
    ' dup65g() === 2 &&' +
    ' Object.getOwnPropertyDescriptor(this, ''dup65g'').enumerable === true &&' +
    ' Object.getOwnPropertyDescriptor(this, ''dup65g'').configurable === false',
    True, 'duplicate function declaration: last wins, attributes kept');
  CheckExecBool(
    'function sloppy65g() { return 7; } var before65g = sloppy65g;' +
    ' sloppy65g = 42; sloppy65g === 42 && this.sloppy65g === 42',
    True, 'global function binding remains writable');

  Env := nil;
  Realm.Free;

  Writeln('GpJs65gTests PASS');
end.
