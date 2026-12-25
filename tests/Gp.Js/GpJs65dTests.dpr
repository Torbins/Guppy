{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpJs65dTests;

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

{ PLAN 65.d: JSON.stringify/parse conformance - replacer list
  dedupe and boxed entries, function-replacer post-toJSON values,
  space coercion through ToNumber/ToString, correctly rounded
  decimal numbers, BigInt toJSON ordering, boxed value unwrapping,
  abrupt-completion propagation, reviver CreateDataProperty
  semantics, lowercase \u escapes, and Array.prototype.reverse. }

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

{ Run JS that assigns a fresh `caughtName` to the error name thrown
  by the snippet (or 'none'), then read it back. }
function ThrownName(const Snippet: string): string;
begin
  ExecOk('var caughtName = ''none''; try { ' + Snippet +
    ' } catch (e) { caughtName = (e && e.constructor) ? e.constructor.name : ''?''; }');
  Result := TGpJsEvaluator.ExecSource('caughtName', Env).Value.StringValue;
end;

begin
  ReportMemoryLeaksOnShutdown := True;
  Realm := TGpJsRealm.Create;
  Env := TGpJsEnvironment.Create(Realm);

  // ---- numbers: correctly rounded decimal -> binary64 ----
  CheckExecStr('JSON.stringify(999999999999999900000)',
    '999999999999999900000', 'integer below 1e21 stays decimal');
  CheckExecStr('JSON.stringify(100000000000000000000)',
    '100000000000000000000', '1e20 stays decimal');
  CheckExecStr('JSON.stringify(9007199254740992)',
    '9007199254740992', '2^53');
  CheckExecStr('JSON.stringify(1e21)', '1e+21', '1e21 exponential');
  CheckExecStr('JSON.stringify(1e-7)', '1e-7', 'small exponential');
  CheckExecStr('JSON.stringify(0.1 + 0.2)', '0.30000000000000004',
    'shortest round-trip digits');
  CheckExecStr('JSON.stringify(5e-324)', '5e-324', 'min subnormal');
  CheckExecStr('JSON.stringify(-0)', '0', 'negative zero');
  CheckExecBool('(999999999999999900000 === 1e21) === false',
    True, 'literal is not rounded to 1e21');
  CheckExecBool('Number(''999999999999999900000'') === 999999999999999900000',
    True, 'string to number correctly rounded');
  CheckExecStr('JSON.stringify(JSON.parse(''999999999999999900000''))',
    '999999999999999900000', 'JSON.parse number round-trip');
  CheckExecStr('(999999999999999900000).toString()',
    '999999999999999900000', 'Number.prototype.toString');

  // ---- replacer array: dedupe, boxed entries, order ----
  CheckExecBool(
    'var gc65d = 0; var v65d = {get key() { gc65d += 1; return true; }};' +
    ' JSON.stringify(v65d, [''key'', ''key'']) === ''{"key":true}'' && gc65d === 1',
    True, 'replacer array deduped, getter read once');
  CheckExecBool(
    'var num65d = new Number(10); var numCalled = false;' +
    ' num65d.toString = function() { return ''toString''; };' +
    ' num65d.valueOf = function() { numCalled = true; return 99; };' +
    ' JSON.stringify({10: 1, toString: 2, valueOf: 3}, [num65d]) === ''{"toString":2}'' && !numCalled',
    True, 'replacer array Number object via ToString');
  CheckExecBool(
    'var str65d = new String(''str''); var strCalled = false;' +
    ' str65d.toString = function() { return ''toString''; };' +
    ' str65d.valueOf = function() { strCalled = true; return ''x''; };' +
    ' JSON.stringify({str: 1, toString: 2, valueOf: 3}, [str65d]) === ''{"toString":2}'' && !strCalled',
    True, 'replacer array String object via ToString');
  CheckExecStr('JSON.stringify({1: ''a'', 2: ''b''}, [2, 1])',
    '{"2":"b","1":"a"}', 'replacer array number entries in list order');
  CheckExecStr('JSON.stringify({true: 1, a: 2}, [true, ''a''])',
    '{"true":1,"a":2}', 'replacer array boolean entry');
  CheckExecStr('JSON.stringify({a: 1}, [null, undefined, ''a''])',
    '{"a":1}', 'replacer array null/undefined entries ignored');

  // ---- function replacer: post-toJSON value, deleted keys ----
  CheckExecStr(
    'JSON.stringify({toJSON: function() { return ''toJSON''; }},' +
    ' function(_k, v) { return v + ''|replacer''; })',
    '"toJSON|replacer"', 'replacer sees toJSON result');
  CheckExecStr(
    'JSON.stringify({toJSON: function() { return {calls: ''toJSON''}; }},' +
    ' function(_k, v) { if (v && v.calls) v.calls += ''|replacer''; return v; })',
    '{"calls":"toJSON|replacer"}', 'replacer mutates post-toJSON object');
  CheckExecBool(
    'var calls65d = []; var b1 = [1, 2]; var b2 = {c1: true, c2: false};' +
    ' var a1 = {b1: b1, b2: {toJSON: function() { return b2; }}};' +
    ' var obj65d = {a1: a1, a2: ''a2''};' +
    ' var rep65d = function(k, v) { if (k !== '''') calls65d.push([this, k, v]); return v; };' +
    ' var s1 = JSON.stringify(obj65d, rep65d); var s2 = JSON.stringify(obj65d);' +
    ' s1 === s2 && calls65d.length === 8 && calls65d[0][0] === obj65d &&' +
    ' calls65d[0][1] === ''a1'' && calls65d[0][2] === a1 &&' +
    ' calls65d[1][0] === a1 && calls65d[1][1] === ''b1'' && calls65d[1][2] === b1 &&' +
    ' calls65d[2][0] === b1 && calls65d[2][1] === ''0'' && calls65d[2][2] === 1 &&' +
    ' calls65d[3][0] === b1 && calls65d[3][1] === ''1'' && calls65d[3][2] === 2 &&' +
    ' calls65d[4][0] === a1 && calls65d[4][1] === ''b2'' && calls65d[4][2] === b2 &&' +
    ' calls65d[5][0] === b2 && calls65d[5][1] === ''c1'' && calls65d[5][2] === true &&' +
    ' calls65d[6][0] === b2 && calls65d[6][1] === ''c2'' && calls65d[6][2] === false &&' +
    ' calls65d[7][0] === obj65d && calls65d[7][1] === ''a2'' && calls65d[7][2] === ''a2''',
    True, 'replacer arguments, this and toJSON order');
  CheckExecStr(
    'var objDel = {get a() { delete this.b; return 1; }, b: 2};' +
    ' JSON.stringify(objDel, function(k, v) {' +
    '   if (k === ''b'') { if (v !== undefined) return ''BAD''; return ''<replaced>''; }' +
    '   return v; })',
    '{"a":1,"b":"<replaced>"}', 'deleted key reaches replacer as undefined');

  // ---- space coercion ----
  CheckExecBool(
    'var spObj = {a1: {b1: [1, 2], b2: {c1: 1, c2: 2}}, a2: ''a2''};' +
    ' JSON.stringify(spObj, null, new Number(1)) === JSON.stringify(spObj, null, 1)',
    True, 'space Number object via ToNumber');
  CheckExecBool(
    'var spNum = new Number(1); var spNumTs = false;' +
    ' spNum.toString = function() { spNumTs = true; throw new Error(''no''); };' +
    ' spNum.valueOf = function() { return 3; };' +
    ' JSON.stringify({a: {b: 1}}, null, spNum) === JSON.stringify({a: {b: 1}}, null, 3) && !spNumTs',
    True, 'space Number wrapper valueOf wins over toString');
  CheckExecBool(
    'var spStr = new String(''xxx''); var spStrVo = false;' +
    ' spStr.toString = function() { return ''---''; };' +
    ' spStr.valueOf = function() { spStrVo = true; throw new Error(''no''); };' +
    ' JSON.stringify({a: {b: 1}}, null, spStr) === JSON.stringify({a: {b: 1}}, null, ''---'') && !spStrVo',
    True, 'space String wrapper toString wins over valueOf');
  Check(ThrownName('var abruptN = new Number(4);' +
    ' abruptN.toString = function() { throw new Error(''x''); };' +
    ' abruptN.valueOf = function() { throw new Error(''x''); };' +
    ' JSON.stringify({a: 1}, null, abruptN);') = 'Error',
    'space Number wrapper abrupt propagates');
  Check(ThrownName('var abruptS = new String(''xxx'');' +
    ' abruptS.toString = function() { throw new Error(''x''); };' +
    ' abruptS.valueOf = function() { throw new Error(''x''); };' +
    ' JSON.stringify({a: 1}, null, abruptS);') = 'Error',
    'space String wrapper abrupt propagates');
  CheckExecBool(
    'var spObj2 = {a1: {b1: [1], b2: {c1: 1}}, a2: ''a2''};' +
    ' var compact = JSON.stringify(spObj2);' +
    ' compact === JSON.stringify(spObj2, null, null) &&' +
    ' compact === JSON.stringify(spObj2, null, true) &&' +
    ' compact === JSON.stringify(spObj2, null, new Boolean(false)) &&' +
    ' compact === JSON.stringify(spObj2, null, Symbol()) &&' +
    ' compact === JSON.stringify(spObj2, null, {})',
    True, 'space wrong types silently ignored');

  // ---- boxed value objects ----
  CheckExecStr('JSON.stringify(new Number(8.5))', '8.5', 'Number object');
  CheckExecStr('JSON.stringify(new String(''str''))', '"str"', 'String object');
  CheckExecStr('JSON.stringify(new Boolean(false))', 'false', 'Boolean object');
  CheckExecStr('JSON.stringify([new Boolean(true)])', '[true]',
    'Boolean object in array');
  CheckExecBool(
    'var numRep = function(_k, v) { if (v === ''str'') {' +
    '   var num = new Number(42);' +
    '   num.toString = function() { throw new Error(''no''); };' +
    '   num.valueOf = function() { return 2; }; return num; } return v; };' +
    ' JSON.stringify([''str''], numRep) === ''[2]''',
    True, 'replacer Number wrapper via ToNumber');
  CheckExecBool(
    'var strToJ = function() { var str = new String(''str'');' +
    '   str.toString = function() { return ''toString''; };' +
    '   str.valueOf = function() { throw new Error(''no''); }; return str; };' +
    ' JSON.stringify({key: {toJSON: strToJ}}) === ''{"key":"toString"}''',
    True, 'toJSON String wrapper via ToString');
  Check(ThrownName('var strRep = function(_k, v) { if (v === true) {' +
    '   var str = new String(''str'');' +
    '   str.toString = function() { throw new Error(''x''); };' +
    '   str.valueOf = function() { throw new Error(''x''); }; return str; }' +
    '   return v; }; JSON.stringify([true], strRep);') = 'Error',
    'replacer String wrapper abrupt propagates');

  // ---- BigInt ----
  Check(ThrownName('JSON.stringify(1n);') = 'TypeError', 'BigInt throws TypeError');
  Check(ThrownName('JSON.stringify(Object(1n));') = 'TypeError',
    'BigInt object throws TypeError');
  CheckExecBool(
    'BigInt.prototype.toJSON = function() { return this.toString(); };' +
    ' var bi65d = JSON.stringify(0n); delete BigInt.prototype.toJSON;' +
    ' bi65d === ''"0"''',
    True, 'BigInt toJSON called');
  CheckExecBool(
    'Object.defineProperty(BigInt.prototype, ''toJSON'', {configurable: true, get() {' +
    '   ''use strict''; return () => typeof this; }});' +
    ' var biR = JSON.stringify(1n); delete BigInt.prototype.toJSON;' +
    ' biR === ''"bigint"''',
    True, 'BigInt toJSON receiver is the BigInt primitive');
  CheckExecBool(
    'var step65d = 0; var threw65d = false;' +
    ' BigInt.prototype.toJSON = function() { step65d += 1; return 1n; };' +
    ' try { JSON.stringify(0n, function(_k, v) {' +
    '   if (step65d !== 1 || v !== 1n) throw new Error(''order'');' +
    '   step65d += 1; return 2n; }); } catch (e) { threw65d = e instanceof TypeError; }' +
    ' delete BigInt.prototype.toJSON;' +
    ' threw65d && step65d === 2',
    True, 'BigInt toJSON before replacer, TypeError after');
  CheckExecStr(
    'JSON.stringify(0n, function(_k, v) {' +
    '   return typeof v === ''bigint'' ? ''bigint'' : v; })',
    '"bigint"', 'replacer converts BigInt');

  // ---- Symbol.toStringTag ----
  CheckExecBool('JSON[Symbol.toStringTag] === ''JSON''', True,
    'JSON @@toStringTag value');
  CheckExecBool(
    'var tagDesc = Object.getOwnPropertyDescriptor(JSON, Symbol.toStringTag);' +
    ' tagDesc && tagDesc.value === ''JSON'' && tagDesc.writable === false &&' +
    ' tagDesc.enumerable === false && tagDesc.configurable === true',
    True, 'JSON @@toStringTag descriptor');
  CheckExecBool(
    'var mathDesc = Object.getOwnPropertyDescriptor(Math, Symbol.toStringTag);' +
    ' mathDesc && mathDesc.writable === false && mathDesc.enumerable === false &&' +
    ' mathDesc.configurable === true',
    True, 'Math @@toStringTag descriptor');

  // ---- abrupt completions ----
  Check(ThrownName('JSON.stringify({get key() { throw new Error(''x''); }});') =
    'Error', 'getter abrupt propagates');
  Check(ThrownName('JSON.stringify({get toJSON() { throw new Error(''x''); }});') =
    'Error', 'toJSON getter abrupt propagates');
  Check(ThrownName('JSON.stringify({toJSON() { throw new Error(''x''); }});') =
    'Error', 'toJSON call abrupt propagates');
  Check(ThrownName('JSON.stringify({a: 1}, function() { throw new Error(''x''); });') =
    'Error', 'replacer call abrupt propagates');
  Check(ThrownName('var circ = {}; circ.self = circ; JSON.stringify(circ);') =
    'TypeError', 'circular object TypeError');
  Check(ThrownName('var circA = []; circA.push(circA); JSON.stringify(circA);') =
    'TypeError', 'circular array TypeError');

  // ---- reviver: CreateDataProperty / Get abrupt ----
  CheckExecBool(
    'var obj65r = JSON.parse(''{"a": 1, "b": 2}'', function(key, value) {' +
    '   if (key === ''a'') Object.defineProperty(this, ''b'', {configurable: false});' +
    '   if (key === ''b'') return 22; return value; });' +
    ' obj65r.a === 1 && obj65r.b === 2',
    True, 'reviver non-configurable object property keeps value');
  CheckExecBool(
    'var arr65r = JSON.parse(''[1, 2]'', function(key, value) {' +
    '   if (key === ''0'') Object.defineProperty(this, ''1'', {configurable: false});' +
    '   if (key === ''1'') return 22; return value; });' +
    ' arr65r[0] === 1 && arr65r[1] === 2',
    True, 'reviver non-configurable array property keeps value');
  Check(ThrownName('JSON.parse(''[0,0]'', function() {' +
    '   Object.defineProperty(this, ''1'', {' +
    '     get: function() { throw new Error(''x''); } });' +
    ' });') = 'Error', 'reviver holder Get abrupt propagates');
  CheckExecBool(
    'var revDel = JSON.parse(''{"a": 1, "b": 2}'',' +
    '   function(k, v) { return k === ''a'' ? undefined : v; });' +
    ' !(''a'' in revDel) && revDel.b === 2',
    True, 'reviver undefined deletes property');

  // ---- String(Symbol): explicit conversion is allowed ----
  CheckExecStr('String(Symbol(''desc''))', 'Symbol(desc)',
    'String(Symbol) explicit conversion');
  CheckExecBool('String(Symbol()) === ''Symbol()''', True,
    'String of undescribed Symbol');

  // ---- escapes + Array.prototype.reverse ----
  CheckExecStr('JSON.stringify(String.fromCharCode(31))', '"\u001f"',
    'control char lowercase hex escape');
  CheckExecStr('JSON.stringify(String.fromCharCode(0) + String.fromCharCode(1))',
    '"\u0000\u0001"', 'control chars escaped');
  CheckExecBool('[3, 1, 2].reverse().join('','') === ''2,1,3''',
    True, 'Array.prototype.reverse');
  CheckExecBool(
    'var revArr = [1, 2, 3]; var revRet = revArr.reverse();' +
    ' revRet === revArr && revArr.join('','') === ''3,2,1''',
    True, 'reverse returns the same array, in place');
  CheckExecBool('Object.keys({b: 1, a: 2}).reverse().join('','') === ''a,b''',
    True, 'reverse on Object.keys result');

  Env := nil;
  Realm.Free;

  Writeln('GpJs65dTests PASS');
end.
