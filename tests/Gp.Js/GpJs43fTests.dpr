{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpJs43fTests;

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

{ 43.f: classes (ctor/methods/statics/fields/get-set, extends+super,
  static blocks), destructuring (declaration/assignment/for-of,
  defaults, rest, holes), async/await syntax (execution is step 45:
  calls return promises, covered in GpJs45Tests), module syntax
  (import/export parse; linking staged), generators (43.f.x). }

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

function TryAsFunction(const AValue: TGpJsValue; out AFunc: TGpJsFunction): Boolean;
var
  Marker: IGpJsThisIsFunction;
begin
  AFunc := nil;
  Result := AValue.IsObject and Supports(AValue.ObjectValue, IGpJsThisIsFunction, Marker);
  if Result then
    AFunc := AValue.ObjectValue as TGpJsFunction;
end;

function DefinedFunction(const AName: string): TGpJsFunction;
begin
  Check(Env.TryGet(AName, V), 'defined: ' + AName);
  Check(TryAsFunction(V, Result), 'is function: ' + AName);
end;

begin
  ReportMemoryLeaksOnShutdown := True;
  Realm := TGpJsRealm.Create;
  Env := TGpJsEnvironment.Create(Realm);
  try
    // ---- classes: base ----
    CheckExecNum(
      'class Point { constructor(x, y) { this.x = x; this.y = y; } sum() { return this.x + this.y; } } ' +
      'var p = new Point(3, 4); p.sum()',
      7, 'class ctor + prototype method');
    CheckExecNum('var p2 = new Point(1, 2); p2.x + p2.y', 3, 'instance fields from ctor');
    CheckExecNum('var np = 0; for (var k in p) np = np + 1; np', 2,
      'methods are non-enumerable (only x,y enumerate)');
    CheckExecNum(
      'class WithFields { a = 1; b = this.a + 1; constructor() { this.c = this.b + 1; } } ' +
      'var wf = new WithFields(); wf.c',
      3, 'instance fields run before ctor body, in order');
    CheckExecNum(
      'class S1 { static cnt = 0; static inc() { S1.cnt = S1.cnt + 1; return S1.cnt; } } S1.inc()',
      1, 'static field + static method');
    CheckExecNum(
      'class G1 { _v = 2; get v() { return this._v; } set v(n) { this._v = n * 2; } } ' +
      'var g1 = new G1(); g1.v = 21; g1.v',
      42, 'class accessors on prototype');
    CheckExecNum('class SB { static x = 1; static { SB.x = SB.x + 41; } } SB.x', 42,
      'static block runs at definition');
    CheckExecNum('var CC = class { constructor() { this.z = 9; } }; var cc = new CC(); cc.z', 9,
      'class expression');
    Check(ExecOk('class Node1 { make() { return new Node1(); } } var n1 = new Node1(); n1.make() instanceof Node1').BooleanValue,
      'class name visible inside methods');
    CheckExecError('p.nope()', 'calling missing method is error');

    // ---- classes: extends / super ----
    CheckExecStr(
      'class Base { constructor(v) { this.v = v; } describe() { return ''B'' + this.v; } } ' +
      'class Child extends Base { constructor(v, w) { super(v); this.w = w; } ' +
      'describe() { return super.describe() + ''C'' + this.w; } } ' +
      'var ch = new Child(2, 3); ch.describe()',
      'B2C3', 'extends + super ctor + super method');
    Check(EvalOk('ch instanceof Child').BooleanValue, 'derived instanceof Child');
    Check(EvalOk('ch instanceof Base').BooleanValue, 'derived instanceof Base');
    CheckExecNum('class B2 { static hi() { return 1; } } class C2 extends B2 { } C2.hi()', 1,
      'static inheritance + synthesized derived ctor');
    CheckExecNum(
      'class FBase { x = 10; } class FChild extends FBase { y = this.x + 1; } var fc = new FChild(); fc.y',
      11, 'derived fields initialise after super()');
    Check(TGpJsParser.ParseProgram('class CPrv { #x = 1; }').IsOk,
      'private names parse (65.m)');

    // ---- destructuring: declarations ----
    CheckExecNum('var {a, b: renamed, c = 9} = {a: 1, b: 2}; a + renamed + c', 12,
      'object pattern rename + default');
    CheckExecNum('var {a: a2 = 5} = {a: 0}; a2', 0, 'default only for undefined');
    CheckExecNum('var {p: {q}} = {p: {q: 7}}; q', 7, 'nested object pattern');
    CheckExecNum('var [x1, , y1, ...rest1] = [1, 2, 3, 4, 5]; x1 + y1 + rest1.length', 6,
      'array pattern hole + rest');
    CheckExecNum('var [x2] = [9]; x2', 9, 'array pattern single');
    CheckExecStr('var [ch1, ch2] = ''hi''; ch1 + ch2', 'hi', 'string destructuring');
    CheckExecNum('var {b2, ...rest2} = {b2: 1, c2: 2, d2: 3}; rest2.c2 + rest2.d2', 5,
      'object rest copies remainder');
    Check(EvalOk('typeof rest2.b2').StringValue = 'undefined', 'object rest excludes handled keys');

    // ---- destructuring: assignment ----
    CheckExecNum('var aa = 0; var bb = 0; ({aa, bb} = {aa: 5, bb: 6}); aa + bb', 11,
      'assignment object pattern');
    CheckExecNum('var sx = 1; var sy = 2; [sx, sy] = [sy, sx]; sx * 10 + sy', 21,
      'swap via array pattern');
    CheckExecNum('var om = {}; var so = {v: 3}; ({v: om.deep} = so); om.deep', 3,
      'member target in pattern');
    CheckExecError('const {ca} = {ca: 1}; ca = 2;', 'const pattern binding rejects assignment');
    CheckExecNum('var tot = 0; for (const {v} of [{v: 1}, {v: 2}]) tot = tot + v; tot', 3,
      'for-of pattern declaration');

    // ---- async/await (45: calls return promises) ----
    ExecOk('async function af() { return 5; }');
    Check(DefinedFunction('af').IsAsync, 'async function flag');
    Check(EvalOk('af() instanceof Promise').BooleanValue,
      'async call returns a Promise (45)');
    ExecOk('var afv = 0; af().then(function(v) { afv = v; });');
    CheckExecNum('afv', 5, 'async return value resolves the promise');
    ExecOk('async function aw() { var v = await 41; return v + 1; }' +
      ' var awv = 0; aw().then(function(v) { awv = v; });');
    CheckExecNum('awv', 42, 'await resumes with the resolved value (45)');
    ExecOk('var aaf = async (x) => x + 1; var aav = 0;' +
      ' aaf(1).then(function(v) { aav = v; });');
    Check(DefinedFunction('aaf').IsAsync and DefinedFunction('aaf').IsArrow, 'async arrow flags');
    CheckExecNum('aav', 2, 'async arrow call resolves its promise');
    Check(not TGpJsParser.ParseProgram('var q = await 1;').IsOk, 'await outside async rejected');

    // ---- generators (43.f.x execution) ----
    Check(TGpJsParser.ParseProgram('function* gg() { yield 1; }').IsOk,
      'generator declaration parses');
    CheckExecNum('function* gen1() { yield 1; yield 2; return 3; } var it1 = gen1(); it1.next().value',
      1, 'generator first next');
    Check(EvalOk('it1.next().done').BooleanValue = False, 'second yield not done');
    CheckExecNum('var last1 = it1.next(); last1.value', 3, 'generator return value');
    Check(EvalOk('last1.done').BooleanValue, 'generator done after return');
    Check(EvalOk('it1.next().value').IsUndefined, 'completed generator returns undefined');
    Check(DefinedFunction('gen1').IsGenerator, 'generator flag set');
    // send values flow back into yield expressions
    CheckExecStr('function* echo1() { var v = yield ''ready''; yield v; } var e1 = echo1(); e1.next().value',
      'ready', 'echo first yield');
    CheckExecNum('e1.next(42).value', 42, 'echo receives sent value');
    // throw() into a caught yield point
    CheckExecNum(
      'function* guarded() { try { yield 1; } catch (e) { yield 99; } yield 2; } ' +
      'var g2 = guarded(); g2.next(); g2.throw(''boom'').value',
      99, 'throw into generator caught inside');
    CheckExecNum('g2.next().value', 2, 'generator continues after catch');
    // uncaught throw() propagates as an error and completes the generator
    Check(not TGpJsEvaluator.EvalSource('g2.throw(7)', Env).IsOk,
      'uncaught throw into generator is an error');
    // return() runs finally blocks and reports done with the return value
    CheckExecNum('var fin = 0; function* fr() { try { yield 1; } finally { fin = 10; } yield 2; } ' +
      'var g4 = fr(); g4.next(); g4.return(77).value', 77, 'return() value');
    CheckExecNum('fin', 10, 'finally ran during return()');
    // yield* delegates (staged snapshot semantics)
    CheckExecNum(
      'function* inner1() { yield 1; yield 2; } function* outer1() { yield* inner1(); yield 3; } ' +
      'var og = outer1(); og.next().value + og.next().value * 10 + og.next().value * 100',
      321, 'yield* sequence');
    // yield* forwards throw() into the inner iterator; a non-done
    // inner result is yielded without reading its value.
    CheckExecNum(
      'var spyN = 0; var spyObj = Object.defineProperty({done: false}, ''value'', ' +
      '{get: function() { spyN = spyN + 1; return 9; }}); ' +
      'var badIt = {}; badIt[Symbol.iterator] = function() { return { ' +
      'next: function() { return {done: false, value: 1}; }, ' +
      'throw: function() { return spyObj; } }; }; ' +
      'var delegDone = false; function* gg() { yield* badIt; delegDone = true; } ' +
      'var git = gg(); git.next(); git.throw(); var midOk = (spyN === 0) && !delegDone; ' +
      'spyObj.done = true; git.throw(); (midOk && spyN === 1 && delegDone) ? 1 : 0',
      1, 'yield* forwards throw, value untouched while not done');
    // yield* forwards return(); inner done completes as return.
    CheckExecNum(
      'var spyN2 = 0; var spyObj2 = Object.defineProperty({done: false}, ''value'', ' +
      '{get: function() { spyN2 = spyN2 + 1; return 7; }}); ' +
      'var badIt2 = {}; badIt2[Symbol.iterator] = function() { return { ' +
      'next: function() { return {done: false}; }, ' +
      'return: function() { return spyObj2; } }; }; ' +
      'var fin2 = false; var norm2 = false; ' +
      'function* gg2() { try { yield* badIt2; norm2 = true; } finally { fin2 = true; } } ' +
      'var git2 = gg2(); git2.next(); git2.return(); var midOk2 = (spyN2 === 0) && !fin2; ' +
      'spyObj2.done = true; git2.return(); (midOk2 && fin2 && !norm2 && spyN2 === 1) ? 1 : 0',
      1, 'yield* forwards return, forced return on inner done');
    // Inner return() returning a non-object throws TypeError inside
    // the generator (real TypeError identity on the body thread).
    CheckExecNum(
      'var badIt3 = {}; badIt3[Symbol.iterator] = function() { return { ' +
      'next: function() { return {done: false}; }, ' +
      'return: function() { return 23; } }; }; ' +
      'var caughtC = null; function* gg3() { try { yield* badIt3; } catch (e) { caughtC = e; } } ' +
      'var git3 = gg3(); git3.next(); var rr3 = git3.return(); ' +
      '(rr3.done === true && caughtC !== null && caughtC.constructor === TypeError) ? 1 : 0',
      1, 'yield* inner return non-object is TypeError');
    Check(TGpJsParser.ParseProgram('async function* ag() { yield 1; }').IsOk,
      'async generator parses (execution staged as generator)');
    Check(not TGpJsParser.ParseProgram('function gy() { yield 1; }').IsOk,
      'yield outside generator rejected');

    // ---- modules syntax (linking staged) ----
    P := TGpJsParser.ParseModule('import def, {a as b} from ''mod'';');
    Check(P.IsOk and (P.Value.Children[0].Kind = gpJsNodeImport) and
      (P.Value.Children[0].Text = 'mod') and (Length(P.Value.Children[0].Children) = 2),
      'import declaration AST');
    Check(TGpJsParser.ParseModule('import * as ns from ''m'';').IsOk, 'namespace import parses');
    Check(TGpJsParser.ParseModule('import ''side'';').IsOk, 'side-effect import parses');
    CheckExecError('import x from ''m'';', 'import rejected in a script');
    Check(TGpJsParser.ParseModule('let a; export {a as b};').IsOk, 'export list parses');
    Check(TGpJsParser.ParseModule('export * from ''m'';').IsOk, 'export-all parses');
    Check(TGpJsParser.ParseModule('export default 42;').IsOk, 'export default parses');
    CheckExecError('export default 42;', 'export default rejected in a script');
    Check(TGpJsParser.ParseModule('export var exv = 3;').IsOk, 'export var parses as a module');
    CheckExecError('export var exv = 3;', 'export declaration rejected in a script');

    // ---- 43.g unicode identifiers (execution) ----
    CheckExecNum('var caf' + Char($00E9) + ' = 7; caf' + Char($00E9), 7, 'accented identifier');
    CheckExecNum('var ' + Char($03B1) + Char($03B2) + ' = 3; ' + Char($03B1) + Char($03B2), 3,
      'greek identifier');
    CheckExecNum('var ' + Char($D835) + Char($DD18) + 'x = 4; ' + Char($D835) + Char($DD18) + 'x', 4,
      'astral identifier (surrogate pair)');
    CheckExecNum('var \' + 'u0061bc = 11; abc', 11, 'escaped identifier binds decoded name');
    CheckExecNum('var a' + Char($200C) + 'b = 6; a' + Char($200C) + 'b', 6,
      'ZWNJ inside identifier');
  finally
    Env := nil;
    Realm.Free;
  end;

  Writeln('GpJs43fTests PASS');
end.
