{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpJsFunction43bTests;

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

{ 43.b functions: declarations, expressions, arrows, default/rest
  parameters, closures. Invocation is through the Pascal-side
  TGpJsEvaluator.CallFunction (call syntax is 43.c; full [[Call]]
  semantics are 44.d). Staged: execution environments live in the
  evaluator registry until unit finalization (pending 44.c GC) so
  closures can outlive their creating call; rest/arguments are
  array-like objects (true Arrays arrive with 43.c); generators and
  async functions are rejected (43.f). }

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
  ObjA, ObjB: IGpJsObject;
  V, ArrowRes, InnerRes: TGpJsValue;
  P: TGpJsParseResult;
  R: TGpJsEvalResult;

function Num(const AValue: Double): TGpJsValue;
begin
  Result := TGpJsValue.MakeNumber(AValue);
end;

procedure ExecOk(const Source: string);
var
  R: TGpJsEvalResult;
begin
  R := TGpJsEvaluator.ExecSource(Source, Env);
  if not R.IsOk then
  begin
    Writeln('FAIL exec ', Source, ': ', R.Error.Message);
    Halt(1);
  end;
end;

function AsFunc(const AValue: TGpJsValue): TGpJsFunction;
var
  Marker: IGpJsThisIsFunction;
begin
  Check(AValue.IsObject and Supports(AValue.ObjectValue, IGpJsThisIsFunction, Marker),
    'value is function');
  Result := AValue.ObjectValue as TGpJsFunction;
end;

function DefinedFunction(const AName: string): TGpJsFunction;
var
  Found: TGpJsValue;
begin
  Check(Env.TryGet(AName, Found), 'defined: ' + AName);
  Result := AsFunc(Found);
end;

function CallValue(const AFunc: TGpJsFunction; const AThis: TGpJsValue;
  const AArgs: TArray<TGpJsValue>): TGpJsValue;
begin
  Check(TGpJsEvaluator.CallFunction(AFunc, AThis, AArgs, Result), 'call succeeds');
end;

function CallNum(const AFunc: TGpJsFunction; const AArgs: TArray<TGpJsValue>): Double;
var
  Res: TGpJsValue;
begin
  Res := CallValue(AFunc, TGpJsValue.MakeUndefined, AArgs);
  Check(Res.Kind = gpJsValueNumber, 'call returns number');
  Result := Res.Number;
end;

procedure CheckCall(const AFunc: TGpJsFunction; const AArgs: TArray<TGpJsValue>;
  const AExpected: Double; const AName: string);
var
  Got: Double;
begin
  Got := CallNum(AFunc, AArgs);
  if not SameValue(Got, AExpected, 1.0e-9) then
  begin
    Writeln('FAIL ', AName, ': got ', Got);
    Halt(1);
  end;
end;

begin
  ReportMemoryLeaksOnShutdown := True;
  Realm := TGpJsRealm.Create;
  Env := TGpJsEnvironment.Create(Realm);
  try
    // ---- declarations + basic calls ----
    ExecOk('function add(a, b) { return a + b; }');
    CheckCall(DefinedFunction('add'), TArray<TGpJsValue>.Create(Num(2), Num(3)), 5, 'add(2,3)');
    Check(IsNan(CallNum(DefinedFunction('add'), TArray<TGpJsValue>.Create(Num(2)))),
      'missing arg is undefined (2 + undefined = NaN)');
    Check(DefinedFunction('add').FunctionLength = 2, 'add Function.length');
    Check(DefinedFunction('add').Arity = 2, 'add Arity');

    // ---- function expressions, named recursion, name scoping ----
    ExecOk('var fact = function f(n) { if (n <= 1) { return 1; } return n * f(n - 1); };');
    CheckCall(DefinedFunction('fact'), TArray<TGpJsValue>.Create(Num(5)), 120, 'fact(5) recursion');
    Check(not Env.TryGet('f', V), 'named FE name does not leak to outer scope');

    // ---- closures ----
    ExecOk('function makeCounter() { var c = 0; return function() { c = c + 1; return c; }; }');
    V := CallValue(DefinedFunction('makeCounter'), TGpJsValue.MakeUndefined, nil);
    CheckCall(AsFunc(V), nil, 1, 'counter first call');
    CheckCall(AsFunc(V), nil, 2, 'counter second call (state persists)');
    ExecOk('function adder(x) { return function(y) { return x + y; }; }');
    V := CallValue(DefinedFunction('adder'), TGpJsValue.MakeUndefined,
      TArray<TGpJsValue>.Create(Num(10)));
    CheckCall(AsFunc(V), TArray<TGpJsValue>.Create(Num(5)), 15, 'adder closure captures param');

    // JS-side call syntax (landed with 43.b; full 43.c still pending)
    ExecOk('var rr = add(10, 5);');
    Check(Env.TryGet('rr', V) and (V.Number = 15), 'JS-side call add(10,5)');
    ExecOk('var c1 = makeCounter(); var a1 = c1(); var a2 = c1();');
    Check(Env.TryGet('a2', V) and (V.Number = 2), 'JS-side closure counter');

    // param shadows outer var; outer unchanged after call
    ExecOk('var sx = 10; function sh(sx) { return sx; }');
    CheckCall(DefinedFunction('sh'), TArray<TGpJsValue>.Create(Num(3)), 3, 'param shadows outer');
    Check(Env.TryGet('sx', V) and (V.Number = 10), 'outer var unchanged after call');

    // ---- default parameters (may reference earlier params) ----
    ExecOk('function withDef(a, b = a + 1) { return b; }');
    CheckCall(DefinedFunction('withDef'), TArray<TGpJsValue>.Create(Num(4)), 5, 'default from earlier param');
    CheckCall(DefinedFunction('withDef'), TArray<TGpJsValue>.Create(Num(4), Num(9)), 9, 'explicit arg beats default');
    Check(DefinedFunction('withDef').FunctionLength = 1, 'length stops at first default');

    // ---- rest parameters + arguments ----
    ExecOk('function restLen(first, ...rest) { return rest.length; }');
    CheckCall(DefinedFunction('restLen'), TArray<TGpJsValue>.Create(Num(1), Num(2), Num(3)), 2, 'rest length');
    Check(DefinedFunction('restLen').FunctionLength = 1, 'length stops at rest');
    Check(DefinedFunction('restLen').RestIndex = 1, 'rest index');
    ExecOk('function restSecond(...rest) { return rest[1]; }');
    CheckCall(DefinedFunction('restSecond'), TArray<TGpJsValue>.Create(Num(7), Num(8), Num(9)), 8, 'rest[1]');
    ExecOk('function argCount() { return arguments.length; }');
    CheckCall(DefinedFunction('argCount'), TArray<TGpJsValue>.Create(Num(1), Num(2), Num(3)), 3, 'arguments.length');

    // ---- arrows ----
    ExecOk('var dbl = x => x * 2;');
    CheckCall(DefinedFunction('dbl'), TArray<TGpJsValue>.Create(Num(21)), 42, 'single-param arrow');
    Check(DefinedFunction('dbl').IsArrow, 'dbl is arrow');
    ExecOk('var sum2 = (a, b) => { return a + b; };');
    CheckCall(DefinedFunction('sum2'), TArray<TGpJsValue>.Create(Num(3), Num(4)), 7, 'block arrow');
    ExecOk('var sign = x => x > 0 ? 1 : 2;');
    CheckCall(DefinedFunction('sign'), TArray<TGpJsValue>.Create(Num(-1)), 2, 'concise conditional arrow');
    ExecOk('var withDefArrow = (a, b = 5) => a + b;');
    CheckCall(DefinedFunction('withDefArrow'), TArray<TGpJsValue>.Create(Num(1)), 6, 'arrow default param');

    // arrow arguments is lexical (outer function's arguments)
    ExecOk('function outerArgs() { return () => arguments.length; }');
    ArrowRes := CallValue(DefinedFunction('outerArgs'), TGpJsValue.MakeUndefined,
      TArray<TGpJsValue>.Create(Num(1), Num(2)));
    CheckCall(AsFunc(ArrowRes), nil, 2, 'arrow sees outer arguments');

    // ---- this binding: dynamic for functions, lexical for arrows ----
    ObjA := TGpJsObject.Create;
    ObjA.SetProperty('x', Num(5));
    ObjB := TGpJsObject.Create;
    ObjB.SetProperty('x', Num(9));
    ExecOk('function getX() { return this.x; }');
    V := CallValue(DefinedFunction('getX'), TGpJsValue.MakeObject(ObjA), nil);
    Check((V.Kind = gpJsValueNumber) and (V.Number = 5), 'this from call site');
    ExecOk('function makeArrow() { return () => this.x; }');
    ArrowRes := CallValue(DefinedFunction('makeArrow'), TGpJsValue.MakeObject(ObjA), nil);
    V := CallValue(AsFunc(ArrowRes), TGpJsValue.MakeObject(ObjB), nil);
    Check((V.Kind = gpJsValueNumber) and (V.Number = 5), 'arrow this is lexical (outer)');
    ExecOk('function makeFunc() { return function() { return this.x; }; }');
    InnerRes := CallValue(DefinedFunction('makeFunc'), TGpJsValue.MakeObject(ObjA), nil);
    V := CallValue(AsFunc(InnerRes), TGpJsValue.MakeObject(ObjB), nil);
    Check((V.Kind = gpJsValueNumber) and (V.Number = 9), 'inner function this is dynamic');
    // member call binds this to the base object (JS-side)
    ExecOk('function getSelf() { return this; }');
    ObjA.SetProperty('getSelf', TGpJsValue.MakeObject(DefinedFunction('getSelf')));
    Env.Define('oA', TGpJsValue.MakeObject(ObjA));
    R := TGpJsEvaluator.EvalSource('oA.getSelf()', Env);
    Check(R.IsOk, 'member call evaluates');
    Check(R.Value.IsObject and ((R.Value.ObjectValue as IGpJsObject) = ObjA),
      'member call this is base object');
    Env.Delete('oA');

    // ---- throw/return edges through CallFunction ----
    ExecOk('function boom() { throw 1; }');
    Check(not TGpJsEvaluator.CallFunction(DefinedFunction('boom'),
      TGpJsValue.MakeUndefined, nil, V), 'throwing function call returns False');
    ExecOk('function noret() { var q = 1; } function retvoid() { return; }');
    V := CallValue(DefinedFunction('noret'), TGpJsValue.MakeUndefined, nil);
    Check(V.IsUndefined, 'falling off the end returns undefined');
    V := CallValue(DefinedFunction('retvoid'), TGpJsValue.MakeUndefined, nil);
    Check(V.IsUndefined, 'bare return is undefined');

    // ---- parse shapes and staged rejections ----
    P := TGpJsParser.ParseProgram('function f(a, b = 1, ...rest) { return a; }');
    Check(P.IsOk and (P.Value.Children[0].Kind = gpJsNodeFunctionDecl), 'decl AST kind');
    Check(P.Value.Children[0].Text = 'f', 'decl name');
    Check(Length(P.Value.Children[0].Children) = 4, 'decl body + 3 params');
    Check(P.Value.Children[0].Children[2].Operator = 'default', 'default param marker');
    Check(P.Value.Children[0].Children[3].Operator = 'rest', 'rest param marker');
    Check(TGpJsParser.ParseProgram('function* g() {}').IsOk, 'generators parse (43.f.x)');
    Check(TGpJsParser.ParseExpression('function* g() {}').IsOk, 'generator expression parses (43.f.x)');
    Check(not TGpJsParser.ParseProgram('function() {}').IsOk, 'anonymous function statement rejected');
    Check(TGpJsParser.ParseProgram('async function f() {}').IsOk, 'async functions parse (43.f)');
    Check(not TGpJsParser.ParseProgram('function f(...rest, b) {}').IsOk, 'rest must be last');
    Check(TGpJsParser.ParseExpression('(a, b) => a + b').IsOk, 'paren arrow parses as expression');
    Check(TGpJsParser.ParseExpression('x => x').IsOk, 'bare arrow parses as expression');
  finally
    Env := nil;
    Realm.Free;
  end;

  Writeln('GpJsFunction43bTests PASS');
end.
