{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpJs65kTests;

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

{ PLAN 65.k: native $262 host — script-goal evalScript with
  persistent global declarations, createRealm cross-realm
  intrinsics, Reflect.construct prototype fallback, and
  ArrayBuffer detachment. }

uses
  System.SysUtils,
  System.IOUtils,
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
  Gp.Js.Modules in '..\..\src\Gp.Js\Gp.Js.Modules.pas',
  Gp.Js.Builtins in '..\..\src\Gp.Js\Gp.Js.Builtins.pas',
  Gp.Conformance in '..\WebPlatform\Gp.Conformance.pas',
  Gp.Conformance.Test262 in '..\WebPlatform\Gp.Conformance.Test262.pas';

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

procedure CheckRunner;
var
  Root, CasePath, Detail, Description: string;
  Runner: TGpTest262Runner;

  procedure CheckCase(const Source: string; Expected: TGpConfStatus;
    const ExpectedDetail: string = '');
  begin
    TFile.WriteAllText(CasePath, Source, TEncoding.UTF8);
    var Actual := Runner.RunFile(CasePath, Description, Detail);
    if (Actual <> Expected) or
      ((ExpectedDetail <> '') and not Detail.Contains(ExpectedDetail)) then
      raise Exception.CreateFmt('Runner result %d: %s (%s)',
        [Ord(Actual), Detail, Source]);
  end;

begin
  Root := TPath.Combine(TPath.GetTempPath, TPath.GetRandomFileName);
  TDirectory.CreateDirectory(Root);
  try
    CasePath := TPath.Combine(Root, 'case.js');
    Runner := TGpTest262Runner.Create(Root);
    try
      Runner.TimeoutMs := 1000;

      // ---- evalScript: script-goal declarations persist ----
      CheckCase('$262.evalScript(''var brandNew65k;'');' +
        'assert.sameValue(typeof brandNew65k, ''undefined'');' +
        'var d65k = Object.getOwnPropertyDescriptor(this, ''brandNew65k'');' +
        'assert.sameValue(d65k.writable, true);' +
        'assert.sameValue(d65k.enumerable, true);' +
        'assert.sameValue(d65k.configurable, false);',
        gpConfPass);
      CheckCase('$262.evalScript(''function brandNew65k2() { return 7; }'');' +
        'assert.sameValue(brandNew65k2(), 7);',
        gpConfPass);
      CheckCase('$262.evalScript(''let lex65k = 1; const cst65k = 2;' +
        ' class cls65k {}'');' +
        'lex65k = 3;' +
        'assert.sameValue(lex65k, 3);' +
        'assert.sameValue(cst65k, 2);' +
        'assert.sameValue(typeof cls65k, ''function'');' +
        'assert.sameValue(this.hasOwnProperty(''lex65k''), false);' +
        'assert.sameValue(this.hasOwnProperty(''cst65k''), false);' +
        'assert.throws(TypeError, function() { cst65k = 4; });',
        gpConfPass);
      // var/function on an existing global-object property is a no-op.
      CheckCase('Object.defineProperty(this, ''keep65k'', {value: 42,' +
        ' writable: false, enumerable: false, configurable: true});' +
        '$262.evalScript(''var keep65k;'');' +
        'assert.sameValue(keep65k, 42);' +
        'assert.sameValue(Object.getOwnPropertyDescriptor(this, ''keep65k'').writable, false);',
        gpConfPass);

      // ---- evalScript: instantiation is atomic ----
      CheckCase('var executed65k = false;' +
        'Object.preventExtensions(this);' +
        'assert.throws(TypeError, function() {' +
        '  $262.evalScript(''executed65k = true; var fresh65k;''); });' +
        'assert.sameValue(executed65k, false);',
        gpConfPass);
      CheckCase('var shadow65k;' +
        'assert.throws(SyntaxError, function() {' +
        '  $262.evalScript(''var x65k; let shadow65k;''); });' +
        'assert.throws(ReferenceError, function() { x65k; });',
        gpConfPass);
      CheckCase('let existing65k;' +
        'assert.throws(SyntaxError, function() {' +
        '  $262.evalScript(''var x65k2; var existing65k;''); });' +
        'assert.throws(ReferenceError, function() { x65k2; });',
        gpConfPass);
      CheckCase('Object.defineProperty(this, ''acc65k'', {' +
        ' configurable: false, enumerable: true,' +
        ' get: function() {}, set: function() {} });' +
        'assert.throws(TypeError, function() {' +
        '  $262.evalScript(''var y65k; function acc65k() {}''); });' +
        'assert.throws(ReferenceError, function() { y65k; });',
        gpConfPass);
      // Bindings introduced by non-strict direct eval are not
      // restricted globals: a later lexical declaration is legal.
      CheckCase('eval(''var evalVar65k;'');' +
        '$262.evalScript(''let evalVar65k = 9;'');' +
        'assert.sameValue(evalVar65k, 9);',
        gpConfPass);

      // Function redefinition over existing global properties
      // (test262 language/global-code/script-decl-func.js).
      CheckCase('Object.defineProperty(this, ''configurable'',' +
        ' { configurable: true, value: 0 });' +
        'Object.defineProperty(this, ''nonConfigurable'',' +
        ' { configurable: false, writable: true, enumerable: true,' +
        ' value: 0 });' +
        'Object.preventExtensions(this);' +
        '$262.evalScript(''function configurable() {}'');' +
        'assert.sameValue(typeof configurable, ''function'');' +
        'var d1 = Object.getOwnPropertyDescriptor(this, ''configurable'');' +
        'assert.sameValue(d1.writable, true);' +
        'assert.sameValue(d1.enumerable, true);' +
        'assert.sameValue(d1.configurable, false);' +
        '$262.evalScript(''function nonConfigurable() {}'');' +
        'assert.sameValue(typeof nonConfigurable, ''function'');' +
        'var d2 = Object.getOwnPropertyDescriptor(this, ''nonConfigurable'');' +
        'assert.sameValue(d2.writable, true);' +
        'assert.sameValue(d2.enumerable, true);' +
        'assert.sameValue(d2.configurable, false);',
        gpConfPass);

      // ---- createRealm: separate global, realm eval ----
      CheckCase('var other65k = $262.createRealm().global;' +
        'assert(other65k !== this);' +
        'other65k.eval(''var otherVar65k = 5;'');' +
        'assert.sameValue(other65k.otherVar65k, 5);' +
        'assert.throws(ReferenceError, function() { otherVar65k; });',
        gpConfPass);
      // Primitive boxing in the other realm uses its prototypes.
      CheckCase('var other65k = $262.createRealm().global;' +
        'other65k.Number.prototype.test262 = ''number prototype'';' +
        'other65k.value = 1;' +
        'assert.sameValue(other65k.eval(''value.test262''), ' +
          '''number prototype'');' +
        'other65k.String.prototype.test262 = ''string prototype'';' +
        'other65k.value = '''';' +
        'assert.sameValue(other65k.eval(''value.test262''), ' +
          '''string prototype'');',
        gpConfPass);
      CheckCase('var other65k = $262.createRealm().global;' +
        'assert.sameValue(other65k.eval(''1 + 2''), 3);' +
        'assert.sameValue(other65k.ArrayBuffer !== ArrayBuffer, true);',
        gpConfPass);

      // ---- Reflect.construct cross-realm prototype fallback ----
      CheckCase('var other65k = $262.createRealm().global;' +
        'var C65k = new other65k.Function();' +
        'C65k.prototype = null;' +
        'assert.sameValue(Object.getPrototypeOf(' +
        '  Reflect.construct(Map, [], C65k)), other65k.Map.prototype);' +
        'assert.sameValue(Object.getPrototypeOf(' +
        '  Reflect.construct(Boolean, [true], C65k)),' +
        '  other65k.Boolean.prototype);' +
        'assert.sameValue(Object.getPrototypeOf(' +
        '  Reflect.construct(TypeError, [], C65k)),' +
        '  other65k.TypeError.prototype);' +
        'assert.sameValue(Object.getPrototypeOf(' +
        '  Reflect.construct(WeakSet, [], C65k)),' +
        '  other65k.WeakSet.prototype);',
        gpConfPass);
      // An object prototype on newTarget is honored directly.
      CheckCase('var proto65k = { marker: 1 };' +
        'function Ctor65k() {} Ctor65k.prototype = { other: 1 };' +
        'function NT65k() {} NT65k.prototype = proto65k;' +
        'assert.sameValue(Object.getPrototypeOf(' +
        '  Reflect.construct(Ctor65k, [], NT65k)), proto65k);',
        gpConfPass);

      // Cross-realm BigInt wrapper: JSON.stringify throws without
      // toJSON, honors the other realm's prototype toJSON.
      CheckCase('var other65k = $262.createRealm().global;' +
        'var wrapped65k = other65k.Object(other65k.BigInt(100));' +
        'assert.throws(TypeError, function() {' +
        '  JSON.stringify(wrapped65k); });' +
        'other65k.BigInt.prototype.toJSON = function() {' +
        '  return this.toString(); };' +
        'assert.sameValue(JSON.stringify(wrapped65k), ' + #39 + #34 +
          '100' + #34 + #39 + ');',
        gpConfPass);

      // ---- detachArrayBuffer ----
      CheckCase('var ab65k = new ArrayBuffer(4);' +
        'var view65k = new Uint8Array(ab65k);' +
        'view65k[0] = 9;' +
        '$262.detachArrayBuffer(ab65k);' +
        'assert.sameValue(ab65k.byteLength, 0);' +
        'assert.sameValue(view65k[0], undefined);' +
        '$262.detachArrayBuffer(ab65k);' + // already detached: no-op
        'assert.throws(TypeError, function() {' +
        '  $262.detachArrayBuffer({}); });',
        gpConfPass);

      // ---- Staged host members and newly admitted Reflect operations ----
      CheckCase('$262.agent.start();', gpConfSkip, '$262.agent');
      CheckCase('/*---' + #10 + 'features: [Reflect]' + #10 + '---*/' + #10 +
        'if (Reflect.get({x: 1}, ''x'') !== 1) throw ''Reflect.get'';', gpConfPass);
      CheckCase('var count = 0; var sym = Symbol();' +
        'var p = new Proxy({x: 1, [sym]: 2}, {' +
        'ownKeys(t) { count++; return Reflect.ownKeys(t); },' +
        'get(t, k) { return Reflect.get(t, k) + 1; }});' +
        'var copy = {...p};' +
        'if (count !== 1 || copy.x !== 2 || copy[sym] !== 3) throw ''proxy spread'';',
        gpConfPass);
      CheckCase('var sentinel = {}; var caught;' +
        'var p = new Proxy({}, {ownKeys() { throw sentinel; }});' +
        'try { for (var key in p) {} } catch (e) { caught = e; }' +
        'if (caught !== sentinel) throw ''proxy for-in'';', gpConfPass);
      CheckCase('var a = new Uint8Array(2); var p = new Proxy(a, {});' +
        'if (!Reflect.set(p, ''0'', 257) || Reflect.get(p, ''0'') !== 1 ||' +
        ' !Reflect.has(p, ''0'') || Reflect.deleteProperty(p, ''0'') ||' +
        ' Reflect.ownKeys(p).join('','') !== ''0,1'' ||' +
        ' Reflect.defineProperty(p, ''0'', { configurable: false }))' +
        ' throw ''proxy typed array'';', gpConfPass);
    finally
      Runner.Free;
    end;
  finally
    TDirectory.Delete(Root, True);
  end;
end;

begin
  ReportMemoryLeaksOnShutdown := True;
  Realm := TGpJsRealm.Create;
  Env := TGpJsEnvironment.Create(Realm);

  // `var` over a restricted global (non-writable global-object
  // property) is a no-op; sloppy writes are silently ignored.
  CheckExecBool('(function() { var Infinity = 1.0; Infinity = ''asdf'';' +
    ' return Infinity === Infinity; })()',
    True, 'var Infinity is a no-op');
  CheckExecBool('(function() { var NaN = 1.0; NaN = Number.NaN;' +
    ' return Number.NaN !== Number.NaN; })()',
    True, 'var NaN is a no-op');
  CheckExecBool('Number.NaN === Number.NaN', False,
    'Number.NaN stays non-writable');
  CheckExecBool('(function() { return (new Object()).newProperty === undefined; })()',
    True, 'missing property is undefined');

  // ---- Engine level: Reflect.construct basics ----
  CheckExecBool(
    '(function() { var o = Reflect.construct(Array, [3]);' +
    ' return o.length === 3 && Array.isArray(o); })()',
    True, 'Reflect.construct builds an array');
  CheckExecBool(
    '(function() { function C() {} var o = Reflect.construct(C, []);' +
    ' return Object.getPrototypeOf(o) === C.prototype; })()',
    True, 'Reflect.construct uses the constructor prototype');
  CheckExecBool(
    '(function() { var m = Reflect.construct(Map, []);' +
    ' m.set(1, 2); return m.get(1) === 2; })()',
    True, 'Reflect.construct Map is usable');
  CheckExecBool(
    '(function() { var e = Reflect.construct(TypeError, ["x"]);' +
    ' return e.message === "x" && e instanceof TypeError; })()',
    True, 'Reflect.construct error carries the message');
  CheckExecBool(
    '(function() { var threw = false;' +
    ' try { Reflect.construct(function() {}, [], () => 1); }' +
    ' catch (e) { threw = e instanceof TypeError; } return threw; })()',
    True, 'non-constructible newTarget throws TypeError');

  Env := nil;
  Realm.Free;

  CheckRunner;
  Writeln('GpJs65kTests PASS');
end.
