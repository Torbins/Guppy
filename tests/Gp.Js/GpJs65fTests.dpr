{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpJs65fTests;

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

{ PLAN 65.f: Error family - InstallErrorCause (constructor option,
  abrupt getter propagation, property order), ErrorData branding
  for Object.prototype.toString, Error.prototype.toString with
  empty name / throwing getters / Symbol values, constructor
  lengths, and trailing commas in call arguments and formal
  parameters (needed by the cause sequence test). }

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

{ Run JS that assigns `caughtName65f` to the constructor name of
  the error thrown by the snippet (or 'none' / '?'), read back. }
function ThrownName(const Snippet: string): string;
begin
  ExecOk('var caughtName65f = ''none''; try { ' + Snippet +
    ' } catch (e65f) { caughtName65f = (e65f && e65f.constructor)' +
    ' ? e65f.constructor.name : ''?''; }');
  Result := TGpJsEvaluator.ExecSource('caughtName65f', Env).Value.StringValue;
end;

begin
  ReportMemoryLeaksOnShutdown := True;
  Realm := TGpJsRealm.Create;
  Env := TGpJsEnvironment.Create(Realm);

  // ---- constructor lengths ----
  CheckExecBool('Error.length === 1 && TypeError.length === 1 &&' +
    ' RangeError.length === 1 && AggregateError.length === 2 &&' +
    ' Function.length === 1',
    True, 'Error family and Function lengths');
  CheckExecBool('var lenErr = new Error(''x'');' +
    ' lenErr.constructor.length === 1 && Error.constructor.length === 1',
    True, 'Error.constructor.length via err1 and Error');

  // ---- message property shape ----
  CheckExecBool(
    'var em65 = new Error(''my-message'');' +
    ' var md65 = Object.getOwnPropertyDescriptor(em65, ''message'');' +
    ' md65 && md65.value === ''my-message'' && md65.writable === true &&' +
    ' md65.enumerable === false && md65.configurable === true &&' +
    ' em65.message === ''my-message''',
    True, 'own message descriptor');
  CheckExecBool(
    'var en65 = new Error();' +
    ' !Object.prototype.hasOwnProperty.call(en65, ''message'') &&' +
    ' en65.message === '''' &&' +
    ' !Object.prototype.hasOwnProperty.call(new Error(undefined), ''message'')',
    True, 'no own message when argument undefined');

  // ---- InstallErrorCause ----
  CheckExecBool(
    'var cause65 = {message: ''my-cause''};' +
    ' var ec65 = new Error(''my-message'', {cause: cause65});' +
    ' var cd65 = Object.getOwnPropertyDescriptor(ec65, ''cause'');' +
    ' cd65 && cd65.value === cause65 && cd65.writable === true &&' +
    ' cd65.enumerable === false && cd65.configurable === true',
    True, 'cause own property descriptor');
  CheckExecBool(
    'var noOpts65 = new Error(''m'');' +
    ' !Object.prototype.hasOwnProperty.call(noOpts65, ''cause'') &&' +
    ' !Object.prototype.hasOwnProperty.call(new Error(''m'', {}), ''cause'') &&' +
    ' !Object.prototype.hasOwnProperty.call(new Error(''m'', 42), ''cause'') &&' +
    ' !Object.prototype.hasOwnProperty.call(new Error(''m'', ''s''), ''cause'') &&' +
    ' !Object.prototype.hasOwnProperty.call(new Error(''m'', null), ''cause'')',
    True, 'no cause without options cause');
  CheckExecBool(
    'var und65 = new Error(''m'', {cause: undefined});' +
    ' Object.prototype.hasOwnProperty.call(und65, ''cause'') &&' +
    ' und65.cause === undefined',
    True, 'cause undefined still installed');
  CheckExecBool(
    'var inhOpts = Object.create({cause: ''inherited''});' +
    ' var inhErr = new Error(''m'', inhOpts);' +
    ' Object.prototype.hasOwnProperty.call(inhErr, ''cause'') &&' +
    ' inhErr.cause === ''inherited''',
    True, 'cause inherited through options prototype installs');
  CheckExecBool(
    'var seq65 = []; var seqErr = new Error(' +
    ' {toString: function() { seq65.push(''toString''); return ''m''; }},' +
    ' {get cause() { seq65.push(''cause''); return 7; }});' +
    ' seq65.length === 2 && seq65[0] === ''toString'' && seq65[1] === ''cause'' &&' +
    ' seqErr.cause === 7 && seqErr.message === ''m''',
    True, 'message conversion precedes cause get');
  CheckExecBool(
    'var sent65 = {tag: ''boom''}; var caught65 = null;' +
    ' try { new Error(''m'', {get cause() { throw sent65; }}); }' +
    ' catch (e) { caught65 = e; }' +
    ' caught65 === sent65',
    True, 'cause getter throw propagates with identity');
  CheckExecBool(
    'var tc65 = new TypeError(''m'', {cause: ''sub''});' +
    ' tc65 instanceof TypeError && tc65.cause === ''sub'' &&' +
    ' !Object.prototype.hasOwnProperty.call(new TypeError(''m''), ''cause'')',
    True, 'NativeError subclass cause');
  CheckExecBool(
    'var ag65 = new AggregateError([new Error(''a'')], ''many'', {cause: ''agg''});' +
    ' ag65 instanceof AggregateError && ag65.message === ''many'' &&' +
    ' ag65.errors.length === 1 && ag65.cause === ''agg'' &&' +
    ' !Object.prototype.hasOwnProperty.call(new AggregateError([], ''m''), ''cause'')',
    True, 'AggregateError cause from third argument');

  CheckExecBool(
    'var cause = {v: 9}; var shErr65 = new Error(''m'', {cause});' +
    ' shErr65.cause === cause &&' +
    ' Object.prototype.hasOwnProperty.call(shErr65, ''cause'')',
    True, 'shorthand cause options');
  CheckExecBool(
    'var seq65b = []; new Error(' +
    ' {toString() { seq65b.push(''toString''); return ''m''; }},' +
    ' {get cause() { seq65b.push(''cause''); return {}; }},);' +
    ' seq65b.length === 2 && seq65b[0] === ''toString'' && seq65b[1] === ''cause''',
    True, 'constructor sequence with method shorthand and trailing commas');

  // ---- trailing commas (call arguments and formal parameters) ----
  CheckExecBool(
    'function tcFn(a, b,) { return a + b; } tcFn(20, 22,) === 42',
    True, 'trailing comma in params and call');
  CheckExecBool(
    'var tcArr = [1, 2,]; var tcObj = {x: 1,};' +
    ' tcArr.length === 2 && tcObj.x === 1',
    True, 'trailing comma in array/object literals still works');

  // ---- Error.prototype.toString ----
  CheckExecBool(
    'var et65 = new Error(''ErrorMessage''); et65.name = '''';' +
    ' et65.toString() === ''ErrorMessage''',
    True, 'toString empty name returns message');
  CheckExecBool(
    'var et66 = new Error(); et66.name = ''''; et66.toString() === ''''',
    True, 'toString empty name and message');
  CheckExecBool(
    'Error.prototype.toString.call({}) === ''Error'' &&' +
    ' Error.prototype.toString.call({message: ''42''}) === ''Error: 42'' &&' +
    ' Error.prototype.toString.call({name: ''24''}) === ''24'' &&' +
    ' Error.prototype.toString.call({name: ''24'', message: ''42''}) === ''24: 42''',
    True, 'toString undefined name/message handling');
  CheckExecBool(
    'var sent66 = {tag: ''nameboom''}; var caught66 = null;' +
    ' try { Error.prototype.toString.call({get name() { throw sent66; }}); }' +
    ' catch (e) { caught66 = e; }' +
    ' caught66 === sent66',
    True, 'toString name getter throw propagates');
  CheckExecBool(
    'var sent67 = {tag: ''msgboom''}; var caught67 = null;' +
    ' try { Error.prototype.toString.call({get message() { throw sent67; }}); }' +
    ' catch (e) { caught67 = e; }' +
    ' caught67 === sent67',
    True, 'toString message getter throw propagates');
  Check(ThrownName('Error.prototype.toString.call({name: Symbol(''x''), message: ''m''});') =
    'TypeError', 'toString Symbol name throws TypeError');
  Check(ThrownName('Error.prototype.toString.call({name: ''n'', message: Symbol(''x'')});') =
    'TypeError', 'toString Symbol message throws TypeError');
  Check(ThrownName('Error.prototype.toString.call(undefined);') =
    'TypeError', 'toString undefined receiver throws TypeError');
  Check(ThrownName('Error.prototype.toString.call(42);') =
    'TypeError', 'toString primitive receiver throws TypeError');

  CheckExecBool(
    'var tpd65 = Object.getOwnPropertyDescriptor(TypeError.prototype, ''message'');' +
    ' tpd65 && tpd65.value.length === 0 && tpd65.writable === true &&' +
    ' tpd65.enumerable === false && tpd65.configurable === true &&' +
    ' TypeError.prototype.message.length === 0',
    True, 'NativeError prototype own message');

  // ---- [[ErrorData]] branding ----
  CheckExecBool(
    'Object.prototype.toString.call(new Error(''x'')) === ''[object Error]'' &&' +
    ' Object.prototype.toString.call(new TypeError(''x'')) === ''[object Error]'' &&' +
    ' Object.prototype.toString.call(Error.prototype) === ''[object Object]'' &&' +
    ' Object.prototype.toString.call(Object.create(Error.prototype)) === ''[object Object]''',
    True, 'ErrorData brand only on instances');
  CheckExecBool(
    'var br65 = new Error(''x'');' +
    ' Object.defineProperty(br65, Symbol.toStringTag, {value: 42});' +
    ' var brOk1 = Object.prototype.toString.call(br65) === ''[object Error]'';' +
    ' var br66 = new Error(''x'');' +
    ' Object.defineProperty(br66, Symbol.toStringTag, {value: ''Custom''});' +
    ' brOk1 && Object.prototype.toString.call(br66) === ''[object Custom]''',
    True, 'non-string tag falls back to Error brand');
  CheckExecBool(
    'var sent68 = {tag: ''tagboom''}; var caught68 = null;' +
    ' var tagObj = {}; Object.defineProperty(tagObj, Symbol.toStringTag,' +
    ' {get: function() { throw sent68; }});' +
    ' try { Object.prototype.toString.call(tagObj); } catch (e) { caught68 = e; }' +
    ' caught68 === sent68',
    True, 'throwing @@toStringTag getter propagates');
  CheckExecBool(
    'var caught69 = null; try { JSON.stringify(1n); } catch (e) { caught69 = e; }' +
    ' caught69 instanceof TypeError &&' +
    ' Object.prototype.toString.call(caught69) === ''[object Error]''',
    True, 'internally created errors carry ErrorData');

  Env := nil;
  Realm.Free;

  Writeln('GpJs65fTests PASS');
end.
