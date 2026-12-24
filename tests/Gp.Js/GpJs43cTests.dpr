{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpJs43cTests;

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

{ 43.c: object/array literals, computed keys, shorthand, methods,
  getters/setters, spread (object/array/call), new. Staged: arrays are
  array-like ordinary objects (length + indexed properties, true
  Array exotic object is 44.f), spread uses the staged iterable
  collector (strings + array-likes), prototype fallback for new is a
  plain empty object when .prototype is missing/non-object. }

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
  V: TGpJsValue;
  R: TGpJsEvalResult;
  P: TGpJsParseResult;
  Prop: TGpJsProperty;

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

function EvalOk(const Source: string): TGpJsValue;
begin
  R := TGpJsEvaluator.EvalSource(Source, Env);
  if not R.IsOk then
  begin
    Writeln('FAIL eval ', Source, ': ', R.Error.Message);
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
    // ---- parse shapes ----
    P := TGpJsParser.ParseExpression('{a: 1, b: 2}');
    Check(P.IsOk and (P.Value.Kind = gpJsNodeObjectLiteral) and (Length(P.Value.Children) = 2), 'object literal AST');
    P := TGpJsParser.ParseExpression('[1, 2, 3]');
    Check(P.IsOk and (P.Value.Kind = gpJsNodeArrayLiteral) and (Length(P.Value.Children) = 3), 'array literal AST');
    P := TGpJsParser.ParseExpression('new Foo(1)');
    Check(P.IsOk and (P.Value.Kind = gpJsNodeNew) and (Length(P.Value.Children) = 2), 'new AST');
    P := TGpJsParser.ParseExpression('{ get x() { return 1; } }');
    Check(P.IsOk and (P.Value.Children[0].Text = 'get'), 'getter marker');

    // ---- object literals ----
    CheckExecNum('var o = {a: 1, ''b'': 2, 3: ''three'', c: 4}; o.a + o.b + o.c', 7, 'object literal props');
    Check(TGpJsEvaluator.EvalSource('o[3]', Env).Value.StringValue = 'three', 'numeric key via computed access');
    CheckExecNum('var x = 7; var o2 = {x}; o2.x', 7, 'shorthand property');
    CheckExecNum('var k = ''dyn''; var o3 = {[k]: 5}; o3.dyn', 5, 'computed key from variable');
    CheckExecNum('var o4 = {[''a'' + ''b'']: 1}; o4.ab', 1, 'computed key expression');
    CheckExecNum('var o5 = {v: 10, getV() { return this.v; }}; o5.getV()', 10, 'method shorthand + this');
    CheckExecNum('var o6 = {list: [1, 2]}; o6.list[1]', 2, 'nested array in object');

    // ---- getters/setters ----
    CheckExecNum(
      'var o = {_x: 1, get x() { return this._x; }, set x(v) { this._x = v * 2; }}; o.x = 21; o.x',
      42, 'getter/setter pair');
    CheckExecNum('var og = {get y() { return 3; }}; og.y = 5; og.y', 3,
      'getter-only write is ignored (sloppy)');
    CheckExecNum('var os = {_v: 0, set v(n) { this._v = n; }}; os.v = 8; os._v', 8,
      'setter-only accessor');
    V := EvalOk('og');
    Check(V.IsObject and (V.ObjectValue as TGpJsObject).TryGetOwn('y', Prop) and
      Prop.IsAccessor, 'accessor descriptor stored');

    // ---- spread ----
    CheckExecNum('var src = {a: 1, b: 2}; var o7 = {...src, b: 9, c: 3}; o7.a + o7.b + o7.c', 13,
      'object spread with override');
    CheckExecStr('var o8 = {...''ab''}; o8[0] + o8[1]', 'ab', 'string spread into object keys');
    CheckExecNum('var o9 = {...null, a: 1}; o9.a', 1, 'spread null is no-op');
    CheckExecNum('var src2 = {get g() { return 5; }}; var o10 = {...src2}; o10.g', 5,
      'spread reads through getter');

    // ---- array literals ----
    CheckExecNum('var a = [1, 2, 3]; a.length', 3, 'array length');
    CheckExecNum('var a2 = [1, 2, 3]; a2[1]', 2, 'array index');
    CheckExecNum('var ah = [1, , 3]; ah.length', 3, 'hole advances length');
    Check(EvalOk('ah[1]').IsUndefined, 'hole reads undefined');
    CheckExecNum('var at = [1, 2, ]; at.length', 2, 'trailing comma adds no hole');
    CheckExecNum('var asp = [0, ...[1, 2], 3]; asp.length', 4, 'array spread length');
    CheckExecNum('var asp2 = [0, ...[1, 2], 3]; asp2[2]', 2, 'array spread element');
    CheckExecStr('var asp3 = [...''ab'']; asp3[0] + asp3[1]', 'ab', 'string spread into array');
    CheckExecNum('var ssum = 0; for (var v of [10, 20, 12]) ssum = ssum + v; ssum', 42,
      'for-of over array literal');
    // Streaming for-of: break closes an unbounded iterator once.
    CheckExecNum(
      'var rcB = 0; var itB = {}; itB[Symbol.iterator] = function() { return { ' +
      'next: function() { return {done: false, value: null}; }, ' +
      'return: function() { rcB = rcB + 1; return {}; } }; }; ' +
      'for (var xB of itB) { break; } rcB', 1, 'for-of break closes iterator');
    // Throw in body closes; a throwing return getter is suppressed.
    CheckExecStr(
      'var itT = {}; itT[Symbol.iterator] = function() { return { ' +
      'next: function() { return {done: false, value: null}; }, ' +
      'get return() { throw ''inner''; } }; }; ' +
      'var caughtT = ''''; try { for (var xT of itT) { throw ''orig''; } } catch (e) { caughtT = e; } caughtT',
      'orig', 'for-of throw closes, close error suppressed');
    // IteratorValue abrupt in for-of propagates without closing.
    CheckExecNum(
      'var rcV = 0; var itV = {}; itV[Symbol.iterator] = function() { return { ' +
      'next: function() { return {done: false, get value() { throw ''poison''; }}; }, ' +
      'return: function() { rcV = rcV + 1; return {}; } }; }; ' +
      'var caughtV = ''''; try { for (var xV of itV) { } } catch (e) { caughtV = e; } ' +
      '(caughtV === ''poison'' && rcV === 0) ? 1 : 0', 1,
      'for-of value abrupt propagates unclosed');
    // Spread: throwing value getter abrupts instead of looping.
    CheckExecStr(
      'var itS = {}; itS[Symbol.iterator] = function() { return { ' +
      'next: function() { return Object.defineProperty({}, ''value'', ' +
      '{get: function() { throw ''poison''; }}); } }; }; ' +
      'var caughtS = ''''; try { var arrS = [...itS]; } catch (e) { caughtS = e; } caughtS',
      'poison', 'spread value abrupt propagates');
    // Destructuring: default throw closes iterator, close getter
    // error suppressed in favour of the binding abrupt.
    CheckExecStr(
      'var rgD = 0; var itD = {}; itD[Symbol.iterator] = function() { return this; }; ' +
      'itD.next = function() { return {done: false}; }; ' +
      'Object.defineProperty(itD, ''return'', {get: function() { rgD = rgD + 1; throw ''bad''; }}); ' +
      'var caughtD = ''''; try { var aD; ([aD = (function() { throw ''mine''; })()] = itD); } ' +
      'catch (e) { caughtD = e; } caughtD + '':'' + rgD',
      'mine:1', 'destructuring binding abrupt closes iterator');

    // ---- spread in calls ----
    CheckExecNum('function sub(a, b) { return a - b; } var rr = sub(...[10, 3]); rr', 7,
      'call spread arguments');

    // ---- new ----
    CheckExecNum(
      'function Point(x, y) { this.x = x; this.y = y; } ' +
      'Point.prototype.sum = function() { return this.x + this.y; }; ' +
      'var p = new Point(3, 4); p.sum()',
      7, 'new + prototype method');
    Check(EvalOk('p instanceof Point').BooleanValue, 'instanceof after new');
    CheckExecNum('var p2 = new Point(1, 2); p2.x + p2.y', 3, 'new with member target vars');
    CheckExecNum('function Weird() { this.a = 1; return {b: 2}; } var w = new Weird(); w.b', 2,
      'constructor returned object wins');
    Check(EvalOk('w.a').IsUndefined, 'returned object replaces this');
    CheckExecNum('function P2() { this.a = 5; return 42; } var p3 = new P2(); p3.a', 5,
      'primitive return ignored');
    CheckExecNum('function Q() { this.z = 8; } var q = new Q; q.z', 8, 'new without parens');
    CheckExecNum('var holder = {C: function() { this.v = 6; }}; var inst = new holder.C(); inst.v', 6,
      'new on member expression');
    CheckExecError('var A = () => 1; var aa = new A();', 'new on arrow is error');
    CheckExecError('var om = {m() { return 1; }}; var mm = new om.m();', 'new on method is error');

    // ordinary functions carry a prototype object; arrows/methods do not
    Check(EvalOk('typeof Point.prototype').StringValue = 'object', 'Point.prototype exists');
    ExecOk('var af = () => 1;');
    var AfMarker: IGpJsThisIsFunction;
    Check(Env.TryGet('af', V) and Supports(V.ObjectValue, IGpJsThisIsFunction, AfMarker) and
      (V.ObjectValue as TGpJsFunction).IsArrow and
      (not (V.ObjectValue as TGpJsFunction).HasOwn('prototype')),
      'arrow has no prototype property');
  finally
    Env := nil;
    Realm.Free;
  end;

  Writeln('GpJs43cTests PASS');
end.
