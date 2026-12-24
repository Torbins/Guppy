{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpJs44eTests;

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

{ 44.e: abstract operations — ToPrimitive (hint-ordered valueOf/toString
  and @@toPrimitive), ToNumeric, ToPropertyKey (proper string/symbol
  property keys), full ==/=== and relational semantics, typeof.
  Staged: @@toPrimitive is reachable from Pascal (well-known symbol)
  until the Symbol builtin exposes it to JS (44.f); the synthesized
  default toString is '[object Object]' (Function/Array prototype
  toString are 44.f); member access on primitives still has no wrapper
  prototypes (44.f). }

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

procedure CheckExecBool(const Source: string; const Expected: Boolean; const Name: string);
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

procedure CheckExecNum(const Source: string; const Expected: Double; const Name: string);
var
  Res: TGpJsValue;
begin
  Res := ExecOk(Source);
  if (Res.Kind <> gpJsValueNumber) or (Res.Number <> Expected) then
  begin
    Writeln('FAIL ', Name, ': got ', Res.ToJsString);
    Halt(1);
  end;
end;

procedure CheckExecNaN(const Source: string; const Name: string);
var
  Res: TGpJsValue;
begin
  Res := ExecOk(Source);
  if (Res.Kind <> gpJsValueNumber) or (not IsNan(Res.Number)) then
  begin
    Writeln('FAIL ', Name, ': got ', Res.ToJsString);
    Halt(1);
  end;
end;

procedure CheckExecBigInt(const Source: string; const Expected, Name: string);
var
  Res: TGpJsValue;
begin
  Res := ExecOk(Source);
  if (not Res.IsBigInt) or (Res.BigIntToString <> Expected) then
  begin
    Writeln('FAIL ', Name, ': got ', Res.ToJsString);
    Halt(1);
  end;
end;

procedure CheckExecError(const Source: string; const Name: string);
begin
  Check(not TGpJsEvaluator.ExecSource(Source, Env).IsOk, Name);
end;

var
  SymA, SymB, V, W: TGpJsValue;
  Obj: IGpJsObject;
  Prop: TGpJsProperty;
  SeenHint: string;

begin
  ReportMemoryLeaksOnShutdown := True;

  Realm := TGpJsRealm.Create;
  Env := TGpJsEnvironment.Create(Realm);
  try
    SymA := TGpJsValue.MakeSymbol('a');
    SymB := TGpJsValue.MakeSymbol('a');
    Env.Define('symA', SymA);
    Env.Define('symB', SymB);

    // ---- typeof (44.e: callables are 'function') ----
    CheckExecStr('typeof (function() {})', 'function', 'typeof function');
    CheckExecStr('typeof (() => 0)', 'function', 'typeof arrow');
    CheckExecStr('typeof (function*() {})', 'function', 'typeof generator function');
    CheckExecStr('var C44 = class {}; typeof C44', 'function', 'typeof class');
    CheckExecStr('typeof {}', 'object', 'typeof object');
    CheckExecStr('typeof []', 'object', 'typeof array-like');
    CheckExecStr('typeof null', 'object', 'typeof null');
    CheckExecStr('typeof 1', 'number', 'typeof number');
    CheckExecStr('typeof "s"', 'string', 'typeof string');
    CheckExecStr('typeof true', 'boolean', 'typeof boolean');
    CheckExecStr('typeof undefined', 'undefined', 'typeof undefined keyword');
    CheckExecStr('typeof 1n', 'bigint', 'typeof bigint');
    CheckExecStr('typeof symA', 'symbol', 'typeof symbol');
    CheckExecStr('function gf() {}; typeof gf', 'function', 'typeof declared function');

    // ---- ToPrimitive: hint order and defaults ----
    CheckExecNum('({valueOf: function() { return 5; }}) + 1', 6, 'valueOf numeric add');
    CheckExecStr('({toString: function() { return "x"; }}) + 1', 'x1', 'toString string concat');
    CheckExecNum('({valueOf: function() { return 5; }, toString: function() { return "9"; }}) - 1',
      4, 'number hint prefers valueOf');
    CheckExecStr('({valueOf: function() { return 5; }, toString: function() { return "9"; }}) + ""',
      '5', 'default hint prefers valueOf');
    CheckExecStr('({valueOf: function() { return 5; }, toString: function() { return "9"; }}) + "!"',
      '5!', 'default hint plus string');
    CheckExecStr('`v=${({valueOf: function() { return 5; }, toString: function() { return "9"; }})}`',
      'v=9', 'template string hint prefers toString');
    CheckExecStr('({valueOf: 42, toString: function() { return "y"; }}) + ""',
      'y', 'non-callable valueOf skipped');
    CheckExecStr('({valueOf: function() { return {}; }, toString: function() { return "z"; }}) + ""',
      'z', 'object valueOf falls through to toString');
    CheckExecStr('({}) + ""', '[object Object]', 'plain object default toString');
    CheckExecStr('"" + ({})', '[object Object]', 'plain object default toString right');
    CheckExecNaN('({}) - 1', 'plain object numeric is NaN');
    CheckExecError('({valueOf: function() { return {}; }, toString: function() { return {}; }}) + 1',
      'both methods return object throws');
    CheckExecError('({valueOf: function() { return {}; }, toString: function() { return {}; }}) - 1',
      'both methods return object numeric throws');
    CheckExecError('({valueOf: function() { throw "boom"; }}) + 1', 'valueOf throw propagates');
    CheckExecError('({get valueOf() { throw "boom"; }}) + 1', 'valueOf getter throw propagates');
    CheckExecStr('var log2 = ""; var oo2 = {valueOf: function() { log2 += "v"; return 1; }, toString: function() { log2 += "t"; return "1"; }}; oo2 - 0; log2',
      'v', 'number hint calls valueOf only');
    CheckExecStr('var log3 = ""; var oo3 = {valueOf: function() { log3 += "v"; return {}; }, toString: function() { log3 += "t"; return "1"; }}; oo3 - 0; log3',
      'vt', 'number hint falls through on object result');
    CheckExecStr('var log4 = ""; var oo4 = {valueOf: function() { log4 += "v"; return 1; }, toString: function() { log4 += "t"; return "1"; }}; "" + oo4; log4',
      'v', 'default hint calls valueOf only');
    // relational prim-conversion order: '>' and '<=' convert right first
    CheckExecStr('var log5 = ""; var oa = {valueOf: function() { log5 += "a"; return 1; }}; var ob = {valueOf: function() { log5 += "b"; return 2; }}; oa > ob; log5',
      'ba', 'greater-than converts right operand first');
    CheckExecStr('var log6 = ""; var oc = {valueOf: function() { log6 += "c"; return 1; }}; var od = {valueOf: function() { log6 += "d"; return 2; }}; oc < od; log6',
      'cd', 'less-than converts left operand first');

    // ---- ToNumeric through arithmetic / unary / update ----
    CheckExecNaN('undefined + 1', 'undefined plus number is NaN');
    CheckExecNaN('1 + undefined', 'number plus undefined is NaN');
    CheckExecNaN('undefined - 1', 'undefined minus number is NaN');
    CheckExecStr('"x" + undefined', 'xundefined', 'string plus undefined concatenates');
    CheckExecNum('null + 1', 1, 'null plus number is one');
    CheckExecNum('({valueOf: function() { return 5; }}) * "2"', 10, 'object times string-number');
    CheckExecNum('+({valueOf: function() { return "3"; }})', 3, 'unary plus object string');
    CheckExecNum('-({toString: function() { return "4"; }})', -4, 'unary minus object toString');
    CheckExecNum('~({valueOf: function() { return 5; }})', -6, 'bitnot object');
    CheckExecError('+({valueOf: function() { return 1n; }})', 'unary plus object bigint throws');
    CheckExecBigInt('({valueOf: function() { return 2n; }}) + 1n', '3', 'object bigint add');
    CheckExecError('({valueOf: function() { return 2n; }}) - 1', 'object bigint minus number throws');
    CheckExecNum('var xo = {valueOf: function() { return 5; }}; var old1 = xo++; old1', 5,
      'postfix on object value returns old number');
    CheckExecStr('var xo3 = {valueOf: function() { return 5; }}; xo3++; typeof xo3', 'number',
      'postfix on object stores number');
    CheckExecNum('var xo4 = {valueOf: function() { return 5; }}; ++xo4', 6, 'prefix on object value');
    CheckExecNum('var mo = {n: {valueOf: function() { return 10; }}}; mo.n++; mo.n', 11,
      'member postfix on object value');
    CheckExecNum('var co = {valueOf: function() { return 5; }}; co += 1; co', 6,
      'compound assignment on object value');

    // ---- equality: full ==/=== with objects ----
    CheckExecBool('({valueOf: function() { return 5; }}) == 5', True, 'object valueOf loose number');
    CheckExecBool('({valueOf: function() { return 5; }}) === 5', False, 'object strict vs number');
    CheckExecBool('({toString: function() { return "5"; }}) == 5', True, 'object toString loose number');
    CheckExecBool('({}) == "[object Object]"', True, 'plain object loose default string');
    CheckExecBool('var oid = {}; oid == oid', True, 'object identity loose');
    CheckExecBool('var oid2 = {}; oid2 == {}', False, 'distinct objects loose');
    CheckExecBool('null == undefined', True, 'null loose undefined');
    CheckExecBool('null == 0', False, 'null not loose zero');
    CheckExecBool('undefined == false', False, 'undefined not loose false');
    CheckExecBool('"" == 0', True, 'empty string loose zero');
    CheckExecBool('"0" == false', True, 'string zero loose false');
    CheckExecBool('(0/0) == (0/0)', False, 'NaN loose unequal');
    CheckExecBool('(0/0) === (0/0)', False, 'NaN strict unequal');
    CheckExecBool('+0 === -0', True, 'signed zeros strict equal');
    CheckExecBool('+0 == -0', True, 'signed zeros loose equal');
    CheckExecBool('1 == true', True, 'number loose boolean');
    CheckExecBool('"1" == true', True, 'string loose boolean');
    CheckExecBool('({valueOf: function() { return 1n; }}) == 1', True, 'object bigint loose number');
    CheckExecBool('({valueOf: function() { return 1n; }}) == "1"', True, 'object bigint loose string');
    CheckExecBool('({valueOf: function() { return symA; }}) == symA', True, 'object symbol loose symbol');
    CheckExecBool('symA == symB', False, 'distinct symbols loose');
    CheckExecBool('symA == "Symbol(a)"', False, 'symbol vs its string form loose');
    CheckExecBool('"" == symA', False, 'string vs symbol loose');
    CheckExecError('({valueOf: function() { throw 1; }}) == 5', 'loose equality throw propagates');
    CheckExecError('({valueOf: function() { return symA; }}) + ""', 'object returning symbol concat throws');
    CheckExecError('({valueOf: function() { return symA; }}) - 1', 'object returning symbol numeric throws');
    CheckExecStr('`x${({valueOf: function() { return symA; }})}`', 'x[object Object]',
      'string hint template prefers inherited toString over valueOf symbol');
    CheckExecError('`x${({toString: function() { return symA; }})}`', 'object returning symbol template throws');

    // ---- relational with objects ----
    CheckExecBool('({valueOf: function() { return 2; }}) > 1', True, 'object greater number');
    CheckExecBool('1 < ({valueOf: function() { return 2; }})', True, 'number less object');
    CheckExecBool('({toString: function() { return "b"; }}) > "a"', True, 'object string relational');
    CheckExecBool('({valueOf: function() { return "10"; }}) > 2', True, 'object string-number relational');
    CheckExecBool('({valueOf: function() { return 2n; }}) > 1.5', True, 'object bigint greater fraction');
    CheckExecBool('({valueOf: function() { return 1n; }}) < "x"', False, 'object bigint less unparseable string');
    CheckExecBool('({valueOf: function() { return 1n; }}) < "1.5"', False, 'object bigint vs fraction string');
    CheckExecError('({valueOf: function() { return symA; }}) < 1', 'object returning symbol relational throws');
    CheckExecBool('"a" < "b"', True, 'string relational baseline');
    CheckExecBool('null < 1', True, 'null relational zero');
    CheckExecBool('undefined < 1', False, 'undefined relational NaN false');
    CheckExecBool('undefined >= 1', False, 'undefined relational ge false');

    // ---- ToPropertyKey: computed keys ----
    CheckExecNum('var k1 = {toString: function() { return "x"; }}; var o1 = {}; o1[k1] = 7; o1.x', 7,
      'computed object key via toString');
    CheckExecNum('var k2 = {valueOf: function() { return 3; }, toString: function() { return "y"; }}; var o2 = {}; o2[k2] = 8; o2.y', 8,
      'property key string hint prefers toString');
    CheckExecNum('var o3 = {}; o3[1] = "a" === "a" ? 11 : 0; o3["1"]', 11, 'numeric key canonical');
    CheckExecStr('var o4 = {}; o4[1n] = "b"; o4["1"]', 'b', 'bigint key is decimal string');
    CheckExecNum('var o5 = {}; o5[true] = 12; o5["true"]', 12, 'boolean key');
    CheckExecNum('var o5b = {}; o5b[null] = 13; o5b["null"]', 13, 'null key');
    CheckExecNum('var o5c = {}; o5c[undefined] = 14; o5c["undefined"]', 14, 'undefined key');
    CheckExecStr('var o6 = {}; o6[-0] = "z"; o6[0]', 'z', 'negative zero key is 0');
    CheckExecNum('var o7 = {}; o7[symA] = 21; o7[symA]', 21, 'symbol key roundtrip');
    CheckExecStr('var o8 = {}; o8[symA] = 21; typeof o8[symB]', 'undefined', 'distinct symbol same description absent');
    CheckExecStr('var o9 = {}; o9[symA] = 21; typeof o9["Symbol(a)"]', 'undefined',
      'string form is not the symbol key');
    CheckExecNum('var oa10 = {}; oa10["Symbol(a)"] = 22; oa10["Symbol(a)"]', 22,
      'string Symbol(a) key independent');
    CheckExecBool('var o11 = {}; o11[symA] = 1; symA in o11', True, 'symbol in operator');
    CheckExecBool('var o12 = {}; o12.x = 1; ({toString: function() { return "x"; }}) in o12', True,
      'computed object key in operator');
    CheckExecNum('var o13 = {[symA]: 31}; o13[symA]', 31, 'object literal symbol key');
    CheckExecStr('var o14 = {}; o14[symA] = 31; delete o14[symA]; typeof o14[symA]', 'undefined',
      'delete symbol key');
    CheckExecBool('var o15 = {[symA]: 5, s: 6}; "s" in o15', True, 'mixed literal string key present');
    // for-in enumerates string keys only (spec), symbols excluded
    CheckExecStr('var o16 = {a: 1}; o16[symA] = 2; var seen16 = ""; for (var kk in o16) seen16 += kk; seen16',
      'a', 'for-in excludes symbol keys');
    // spread copies symbol keys
    CheckExecNum('var src17 = {}; src17[symA] = 41; var dst17 = {...src17}; dst17[symA]', 41,
      'spread copies symbol key');
    // destructuring with computed symbol key
    CheckExecNum('var src18 = {}; src18[symA] = 42; var { [symA]: dv18 } = src18; dv18', 42,
      'destructuring computed symbol key');

    // ---- @@toPrimitive via Pascal (well-known symbol until 44.f) ----
    SeenHint := '';
    Obj := TGpJsObject.Create;
    Obj.DefineOwnByKey(GpJsSymbolToPrimitive,
      TGpJsValue.MakeObject(TGpJsNativeFunction.Create('tp',
        function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
          out AResult: TGpJsValue): Boolean
        begin
          if Length(AArgs) > 0 then
            SeenHint := AArgs[0].StringValue;
          AResult := TGpJsValue.MakeNumber(7);
          Result := True;
        end, 1)), True, True, True);
    Obj.DefineOwnProperty('valueOf',
      TGpJsValue.MakeObject(TGpJsNativeFunction.Create('vo',
        function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
          out AResult: TGpJsValue): Boolean
        begin
          AResult := TGpJsValue.MakeNumber(99);
          Result := True;
        end, 0)), True, True, True);
    Env.Define('tpobj', TGpJsValue.MakeObject(Obj));
    Obj := nil;
    CheckExecNum('tpobj + 1', 8, '@@toPrimitive wins over valueOf');
    Check(SeenHint = 'default', '@@toPrimitive default hint');
    CheckExecNum('tpobj - 1', 6, '@@toPrimitive numeric');
    Check(SeenHint = 'number', '@@toPrimitive number hint');

    // ---- Pascal-level symbol storage ----
    Obj := TGpJsObject.Create;
    try
      Obj.SetByKey(SymA, TGpJsValue.MakeNumber(5));
      Obj.SetProperty('plain', TGpJsValue.MakeNumber(6));
      Check(Obj.TryGetByKey(SymA, V) and (V.Number = 5), 'Pascal symbol set/get');
      Check(not Obj.TryGetByKey(SymB, V), 'Pascal distinct symbol absent');
      Check(not Obj.TryGet('Symbol(a)', V), 'string form is not the symbol key Pascal-side');
      Check(Obj.HasByKey(SymA) and (not Obj.HasByKey(SymB)), 'Pascal HasByKey');
      Check(Length(Obj.OwnSymbolKeys) = 1, 'OwnSymbolKeys count');
      Check(Length(Obj.PropertyNames) = 1, 'PropertyNames excludes symbols');
      Check(Obj.OwnPropertyCount = 2, 'OwnPropertyCount counts symbols');
      Check(Obj.TryGetOwnByKey(SymA, Prop) and (Prop.Value.Number = 5), 'TryGetOwnByKey symbol');
      Check(Obj.DeleteByKey(SymA), 'DeleteByKey symbol');
      Check(not Obj.HasByKey(SymA), 'symbol deleted');
    finally
      Obj := nil;
    end;
    W := TGpJsValue.MakeUndefined;
    Check(W.IsUndefined, 'value record sanity');
  finally
    Env := nil;
    Realm.Free;
  end;

  Writeln('GpJs44eTests PASS');
end.
