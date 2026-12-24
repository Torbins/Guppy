{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpJs44bTests;

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

{ 44.b: property attributes enforced (writable/configurable),
  accessors, [[DefineOwnProperty]] validation, insertion order (10.a),
  integer-index ordering. Staged: strict-mode TypeErrors on failed
  [[Set]]/[[Delete]] (sloppy silent failure, assignment still yields
  the RHS value); Object.defineProperty and other built-ins are 44.f;
  symbol property keys are still stored under their string form. }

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

function Joined(const Names: TArray<string>): string;
var
  N: string;
begin
  Result := '';
  for N in Names do
  begin
    if Result <> '' then
      Result := Result + ',';
    Result := Result + N;
  end;
end;

procedure CheckNames(const Obj: IGpJsObject; const Expected, Name: string);
var
  Got: string;
begin
  Got := Joined(Obj.PropertyNames);
  if Got <> Expected then
  begin
    Writeln('FAIL ', Name, ': got [', Got, '] expected [', Expected, ']');
    Halt(1);
  end;
end;

function Num(const V: Double): TGpJsValue;
begin
  Result := TGpJsValue.MakeNumber(V);
end;

function DataDesc(const V: TGpJsValue; const Writable, Enumerable,
  Configurable: Boolean): TGpJsPropertyDescriptor;
begin
  Result := Default(TGpJsPropertyDescriptor);
  Result.HasValue := True;
  Result.Value := V;
  Result.HasWritable := True;
  Result.Writable := Writable;
  Result.HasEnumerable := True;
  Result.Enumerable := Enumerable;
  Result.HasConfigurable := True;
  Result.Configurable := Configurable;
end;

var
  Obj, ProtoObj, Inj: IGpJsObject;
  P: TGpJsProperty;
  V: TGpJsValue;
  Idx: Cardinal;
  Realm: TGpJsRealm;
  Env: IGpJsEnvironment;
  R: TGpJsEvalResult;
  Desc: TGpJsPropertyDescriptor;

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

begin
  ReportMemoryLeaksOnShutdown := True;

  // ---- array-index predicate ----
  Check(GpJsIsArrayIndex('0', Idx) and (Idx = 0), 'index 0');
  Check(GpJsIsArrayIndex('1', Idx) and (Idx = 1), 'index 1');
  Check(GpJsIsArrayIndex('4294967294', Idx) and (Idx = Cardinal(4294967294)),
    'index 2^32-2');
  Check(not GpJsIsArrayIndex('4294967295', Idx), '2^32-1 is not an index');
  Check(not GpJsIsArrayIndex('4294967296', Idx), 'overflow is not an index');
  Check(not GpJsIsArrayIndex('01', Idx), 'leading zero is not an index');
  Check(not GpJsIsArrayIndex('00', Idx), 'double zero is not an index');
  Check(not GpJsIsArrayIndex('', Idx), 'empty is not an index');
  Check(not GpJsIsArrayIndex('-1', Idx), 'negative is not an index');
  Check(not GpJsIsArrayIndex('+1', Idx), 'plus is not an index');
  Check(not GpJsIsArrayIndex(' 1', Idx), 'space padded is not an index');
  Check(not GpJsIsArrayIndex('1.0', Idx), 'fraction is not an index');

  // ---- insertion order + integer-index ordering ----
  Obj := TGpJsObject.Create;
  try
    Obj.DefineOwnProperty('b', Num(1), True, True, True);
    Obj.DefineOwnProperty('a', Num(1), True, True, True);
    Obj.DefineOwnProperty('c', Num(1), True, True, True);
    CheckNames(Obj, 'b,a,c', 'insertion order');
    Obj.SetProperty('b', Num(9));
    CheckNames(Obj, 'b,a,c', 'update keeps position');
    Check(Obj.Delete('a'), 'delete middle');
    Obj.DefineOwnProperty('a', Num(2), True, True, True);
    CheckNames(Obj, 'b,c,a', 're-added key appends');
  finally
    Obj := nil;
  end;

  Obj := TGpJsObject.Create;
  try
    Obj.DefineOwnProperty('10', Num(1), True, True, True);
    Obj.DefineOwnProperty('b', Num(1), True, True, True);
    Obj.DefineOwnProperty('2', Num(1), True, True, True);
    Obj.DefineOwnProperty('01', Num(1), True, True, True);
    Obj.DefineOwnProperty('1', Num(1), True, True, True);
    Obj.DefineOwnProperty('4294967295', Num(1), True, True, True);
    Obj.DefineOwnProperty('a', Num(1), True, True, True);
    Obj.DefineOwnProperty('0', Num(1), True, True, True);
    Obj.DefineOwnProperty('4294967294', Num(1), True, True, True);
    CheckNames(Obj, '0,1,2,10,4294967294,b,01,4294967295,a',
      'indices ascending then insertion order');
    Obj.DefineOwnProperty('secret', Num(1), True, False, True);
    Check(Joined(Obj.EnumerablePropertyNames) =
      '0,1,2,10,4294967294,b,01,4294967295,a', 'enumerable names filter');
    CheckNames(Obj, '0,1,2,10,4294967294,b,01,4294967295,a,secret',
      'all names include non-enumerable');
  finally
    Obj := nil;
  end;

  // ---- [[DefineOwnProperty]] validation: non-configurable data ----
  Obj := TGpJsObject.Create;
  try
    Check(Obj.DefineOwnProperty('ro', Num(1), False, True, False), 'define ro');
    Check(Obj.DefineOwnProperty('ro', Num(1), False, True, False),
      'identical redefine of non-configurable is ok');
    Check(not Obj.DefineOwnProperty('ro', Num(2), False, True, False),
      'value change on non-writable non-configurable rejected');
    Check(Obj.TryGetOwnValue('ro', V) and (V.Number = 1), 'ro value unchanged');
    Check(not Obj.DefineOwnProperty('ro', Num(1), True, True, False),
      'writable false->true rejected on non-configurable');
    Check(not Obj.DefineOwnProperty('ro', Num(1), False, False, False),
      'enumerable flip rejected on non-configurable');
    Check(not Obj.DefineOwnProperty('ro', Num(1), False, True, True),
      'configurable false->true rejected');
    Check(not Obj.DefineAccessorProperty('ro', Num(1), TGpJsValue.MakeUndefined,
      True, False), 'data->accessor conversion rejected when non-configurable');
    Check(Obj.TryGetOwn('ro', P) and (not P.IsAccessor), 'ro stays data');
    Check(not Obj.Delete('ro'), 'delete non-configurable refused');
    Check(Obj.HasOwn('ro'), 'non-configurable kept after delete');
  finally
    Obj := nil;
  end;

  Obj := TGpJsObject.Create;
  try
    Check(Obj.DefineOwnProperty('rw', Num(1), True, True, False), 'define rw');
    Check(Obj.DefineOwnProperty('rw', Num(2), True, True, False),
      'value change while writable allowed');
    Check(not Obj.DefineOwnProperty('rw', Num(2), True, False, False),
      'enumerable flip rejected while writable non-configurable');
    Check(Obj.DefineOwnProperty('rw', Num(3), False, True, False),
      'writable true->false with value allowed');
    Check(Obj.TryGetOwn('rw', P) and (P.Value.Number = 3) and (not P.Writable),
      'rw now locked at 3');
    Check(not Obj.DefineOwnProperty('rw', Num(4), False, True, False),
      'value change after locking rejected');
  finally
    Obj := nil;
  end;

  // ---- [[DefineOwnProperty]] validation: SameValue edges ----
  Obj := TGpJsObject.Create;
  try
    Obj.DefineOwnProperty('nan', Num(Double.NaN), False, True, False);
    Check(Obj.DefineOwnProperty('nan', Num(Double.NaN), False, True, False),
      'NaN SameValue redefine ok');
    Check(not Obj.DefineOwnProperty('nan', Num(1), False, True, False),
      'NaN to number rejected');
    Obj.DefineOwnProperty('nz', Num(-0.0), False, True, False);
    Check(not Obj.DefineOwnProperty('nz', Num(0.0), False, True, False),
      '-0 to +0 rejected (SameValue distinguishes)');
    Check(Obj.DefineOwnProperty('nz', Num(-0.0), False, True, False),
      '-0 to -0 ok');
  finally
    Obj := nil;
  end;

  // ---- conversions and accessors ----
  Obj := TGpJsObject.Create;
  try
    Obj.DefineOwnProperty('cv', Num(1), True, True, True);
    Check(Obj.DefineAccessorProperty('cv', TGpJsValue.MakeUndefined,
      TGpJsValue.MakeUndefined, True, True), 'configurable data->accessor');
    Check(Obj.TryGetOwn('cv', P) and P.IsAccessor, 'cv became accessor');
    Check(Obj.DefineOwnProperty('cv', Num(5), True, True, True),
      'configurable accessor->data');
    Check(Obj.TryGetOwn('cv', P) and (not P.IsAccessor) and (P.Value.Number = 5),
      'cv became data 5');
    // Non-configurable accessor: no conversion, no get/set change.
    Check(Obj.DefineAccessorProperty('acc', Num(1), Num(2), True, False),
      'define locked accessor');
    Check(not Obj.DefineOwnProperty('acc', Num(9), True, True, False),
      'accessor->data rejected when non-configurable');
    Check(not Obj.DefineAccessorProperty('acc', Num(3), Num(2), True, False),
      'getter change rejected when non-configurable');
    Check(Obj.DefineAccessorProperty('acc', Num(1), Num(2), True, False),
      'identical accessor redefine ok');
    Check(Obj.TryGetOwn('acc', P) and P.IsAccessor and
      (P.Getter.Number = 1) and (P.Setter.Number = 2), 'acc unchanged');
    // Merge semantics: undefined side keeps the existing side.
    Obj.DefineOwnProperty('mg', Num(0), True, True, True);
    Obj.DefineAccessorProperty('mg', Num(7), TGpJsValue.MakeUndefined, True, True);
    Obj.DefineAccessorProperty('mg', TGpJsValue.MakeUndefined, Num(8), True, True);
    Check(Obj.TryGetOwn('mg', P) and P.IsAccessor and
      (P.Getter.Number = 7) and (P.Setter.Number = 8), 'accessor sides merge');
  finally
    Obj := nil;
  end;

  // ---- partial descriptors ----
  Obj := TGpJsObject.Create;
  try
    Obj.DefineOwnProperty('pd', Num(1), True, True, True);
    Desc := Default(TGpJsPropertyDescriptor);
    Desc.HasEnumerable := True;
    Desc.Enumerable := False;
    Check(Obj.TryDefineOwnProperty('pd', Desc), 'enumerable-only redefine');
    Check(Obj.TryGetOwn('pd', P) and (P.Value.Number = 1) and P.Writable and
      (not P.Enumerable) and P.Configurable, 'partial redefine keeps other fields');
    Desc := Default(TGpJsPropertyDescriptor);
    Desc.HasValue := True;
    Desc.Value := Num(9);
    Desc.HasGet := True;
    Desc.Getter := Num(9);
    Check(not Obj.TryDefineOwnProperty('pd', Desc), 'both-kinds descriptor rejected');
    Check(Obj.TryGetOwnValue('pd', V) and (V.Number = 1), 'pd unchanged after reject');
    Desc := Default(TGpJsPropertyDescriptor);
    Desc.HasValue := True;
    Desc.Value := Num(9);
    Check(Obj.TryDefineOwnProperty('pd', Desc), 'value-only redefine');
    Check(Obj.TryGetOwn('pd', P) and (P.Value.Number = 9) and (not P.Enumerable),
      'value-only keeps attributes');
    Desc := DataDesc(Num(9), True, True, True);
    Check(Obj.TryDefineOwnProperty('fresh', Desc), 'partial API creates fresh');
    Check(Obj.TryGetOwn('fresh', P) and (P.Value.Number = 9) and P.Enumerable,
      'fresh descriptor applied');
  finally
    Obj := nil;
  end;

  // ---- [[Set]] outcome reporting ----
  Obj := TGpJsObject.Create;
  try
    Obj.DefineOwnProperty('ro', Num(1), False, True, True);
    Check(not Obj.SetProperty('ro', Num(2)), 'set non-writable own fails');
    Check(Obj.TryGetOwnValue('ro', V) and (V.Number = 1), 'ro unchanged');
    Obj.DefineOwnProperty('hid', Num(1), True, False, True);
    Check(Obj.SetProperty('hid', Num(2)), 'set writable hidden ok');
    Check(Obj.TryGetOwn('hid', P) and (P.Value.Number = 2) and (not P.Enumerable),
      'set preserves attributes');
    Check(Obj.SetProperty('newp', Num(3)), 'set new property ok');
    Check(Obj.TryGetOwn('newp', P) and P.Writable and P.Enumerable and P.Configurable,
      'new property gets all attributes');
    ProtoObj := TGpJsObject.Create;
    try
      ProtoObj.DefineOwnProperty('pw', Num(1), True, True, True);
      ProtoObj.DefineOwnProperty('pnw', Num(1), False, True, True);
      Obj.TrySetPrototype(ProtoObj);
      Check(Obj.TryGet('pw', V) and (V.Number = 1), 'inherited read');
      Check(Obj.SetProperty('pw', Num(3)), 'set over writable proto ok');
      Check(Obj.TryGetOwnValue('pw', V) and (V.Number = 3), 'own shadows proto');
      Check(ProtoObj.TryGetOwnValue('pw', V) and (V.Number = 1), 'proto unchanged');
      Check(not Obj.SetProperty('pnw', Num(3)), 'set over non-writable proto fails');
      Check(not Obj.HasOwn('pnw'), 'no own created over non-writable proto');
    finally
      ProtoObj := nil;
    end;
  finally
    Obj := nil;
  end;

  // ---- JS execution ----
  Realm := TGpJsRealm.Create;
  Env := TGpJsEnvironment.Create(Realm);
  try
    CheckExecStr('var o = {b: 1, a: 2, 2: 3, 10: 4, 1: 5}; var s = ""; ' +
      'for (var k in o) s = s + k; s', '1210ba', 'for-in ownKeys order');
    CheckExecStr('var o2 = {b: 1, a: 2, 2: 3, 10: 4, 1: 5}; var o3 = {...o2}; ' +
      'var s3 = ""; for (var k3 in o3) s3 = s3 + k3; s3', '1210ba',
      'spread preserves order');
    CheckExecStr('var ou = {b: 1, a: 2}; ou.b = 9; ou.a = 8; var su = ""; ' +
      'for (var ku in ou) su = su + ku; su', 'ba', 'update keeps position');
    CheckExecStr('var od2 = {a: 1, b: 2, c: 3}; delete od2.b; od2.b = 9; ' +
      'var sd = ""; for (var kd in od2) sd = sd + kd; sd', 'acb',
      'delete and re-add appends');
    CheckExecStr('var om = {m() { return 1; }, x: 2}; var sm = ""; ' +
      'for (var km in om) sm = sm + km; sm', 'mx',
      'object literal methods are enumerable');
    CheckExecStr('class MA { m() { return 1; } } var ai = new MA(); ai.x = 2; ' +
      'var sm2 = ""; for (var km2 in ai) sm2 = sm2 + km2; sm2', 'x',
      'class methods are non-enumerable');
    CheckExecStr('var arr = [10, 20]; var sa = ""; ' +
      'for (var ka in arr) sa = sa + ka; sa', '01',
      'array indices enumerate, length does not');
    CheckExecStr('var keys = {2: "two", 1: "one", b: "bee"}; keys[1]', 'one',
      'integer key read by number');
    CheckExecNum('var og = {get y() { return 3; }}; og.y = 5; og.y', 3,
      'write to getter-only accessor ignored');
    Check(ExecOk('var os2 = {set w(n) {}}; os2.w').IsUndefined,
      'setter-only accessor reads undefined');
    CheckExecNum('class A { get v() { return this._v; } set v(n) { this._v = n; } } ' +
      'var a = new A(); a.v = 7; a.v', 7, 'class accessor roundtrip');
    CheckExecNum('class B { set v(n) { this._v = n; } get v() { return this._v; } } ' +
      'class D extends B {} var d = new D(); d.v = 9; d.v', 9,
      'inherited accessor keeps receiver');
    CheckExecNum('var oc = {x: 1, get x() { return 2; }}; oc.x', 2,
      'later getter replaces data in literal');
    CheckExecNum('var oc2 = {get x() { return 2; }, x: 5}; oc2.x', 5,
      'later data replaces getter in literal');
    // Literal get+set pair merges into one accessor descriptor.
    ExecOk('var oa = {get x() { return 1; }, set x(v) {}};');
    Check(Env.TryGet('oa', V) and V.IsObject, 'oa bound');
    Check((V.ObjectValue as IGpJsObject).TryGetOwn('x', P) and P.IsAccessor and
      P.Getter.IsObject and P.Setter.IsObject and P.Enumerable and P.Configurable,
      'literal get+set merged descriptor');
    // Pascal-injected locked properties enforced at JS level.
    Inj := TGpJsObject.Create;
    Inj.DefineOwnProperty('ro', Num(1), False, True, False);
    Inj.DefineOwnProperty('locked', Num(1), True, True, False);
    Env.Define('oinj', TGpJsValue.MakeObject(Inj));
    CheckExecNum('oinj.ro = 9; oinj.ro', 1, 'JS write to non-writable ignored');
    CheckExecNum('oinj.ro = 9', 9, 'failed set still yields RHS (sloppy staged)');
    CheckExecBool('delete oinj.locked', False, 'JS delete non-configurable false');
    CheckExecNum('oinj.locked', 1, 'locked value kept');
    CheckExecBool('delete oinj.ro', False, 'JS delete locked ro false');
    Env.Delete('oinj'); // drops the binding's interface ref; destroys Inj
    Inj := nil;
  finally
    Env := nil;
    Realm.Free;
  end;

  Writeln('GpJs44bTests PASS');
end.
