{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpJs44dTests;

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

{ 44.d: callable invocation ([[Call]]/[[Construct]]), `this` binding,
  native functions. Staged: sloppy global-this substitution also
  applies in strict code (strict is parse-time only in this engine);
  function name inference for anonymous assignments; new.target;
  Function.prototype call/apply/bind and other built-ins (44.f). }

uses
  System.Math,
  System.SysUtils,
  Gp.Base in '..\..\src\Gp.Base\Gp.Base.pas',
  Gp.Unicode in '..\..\src\Gp.Base\Gp.Unicode.pas',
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
  V: TGpJsValue;
  P: TGpJsProperty;
  F: TGpJsFunction;
  NatPlain, NatCtor: TGpJsNativeFunction;
  SomeObj: TGpJsObject;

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

procedure CheckExecError(const Source: string; const Name: string);
begin
  Check(not TGpJsEvaluator.ExecSource(Source, Env).IsOk, Name);
end;

begin
  ReportMemoryLeaksOnShutdown := True;
  Realm := TGpJsRealm.Create;
  Env := TGpJsEnvironment.Create(Realm);
  try
    // ---- this binding ----
    CheckExecStr('typeof this', 'object', 'top-level this is object');
    CheckExecBool('this === globalThis', True, 'top-level this is globalThis');
    CheckExecBool('(function() { return this; })() === globalThis', True,
      'plain call this substitutes globalThis (sloppy)');
    CheckExecStr('(function() { return typeof this; })()', 'object',
      'plain call typeof this');
    CheckExecBool('''use strict''; (function() { return this; })() === globalThis', True,
      'strict plain-call substitution staged (still sloppy)');
    CheckExecNum('var o = {x: 7, m() { return this.x; }}; o.m()', 7,
      'member call this is base');
    Check(ExecOk('var o2 = {x: 7, m() { return this.x; }}; var m2 = o2.m; m2()').IsUndefined,
      'extracted method this is globalThis (x missing)');
    CheckExecNum('var o3 = {x: 3, m() { var a = () => this.x; return a(); }}; o3.m()', 3,
      'arrow this is lexical');
    CheckExecBool('var at = () => this; at() === globalThis', True,
      'top-level arrow this is globalThis');
    CheckExecNum('var o4 = {x: 5, get g() { return this.x; }}; o4.g', 5,
      'getter this is receiver');

    // ---- length / name own properties ----
    CheckExecNum('function F2(a, b) {} F2.length', 2, 'function length');
    CheckExecStr('function F3() {} F3.name', 'F3', 'function name');
    CheckExecNum('(function(a) {}).length', 1, 'anonymous function length');
    CheckExecStr('(function named() {}).name', 'named', 'named FE name');
    CheckExecNum('function FD(a, b = 1, ...r) {} FD.length', 1,
      'length stops at first default');
    CheckExecNum('var ar2 = (a, b) => a; ar2.length', 2, 'arrow length');
    CheckExecNum('class CC { constructor(a) {} } CC.length', 1, 'class length');
    CheckExecStr('class CD {} CD.name', 'CD', 'class name');
    ExecOk('function FAttr(q) {}');
    Check(Env.TryGet('FAttr', V) and V.IsObject, 'FAttr bound');
    F := V.ObjectValue as TGpJsFunction;
    Check(F.TryGetOwn('length', P) and (not P.Writable) and (not P.Enumerable) and
      P.Configurable and (P.Value.Number = 1), 'length descriptor attrs');
    Check(F.TryGetOwn('name', P) and (not P.Writable) and (not P.Enumerable) and
      P.Configurable and (P.Value.StringValue = 'FAttr'), 'name descriptor attrs');

    // ---- [[Construct]] gating ----
    CheckExecError('var ar3 = () => 1; new ar3()', 'new arrow rejected');
    CheckExecError('function* gg() { yield 1; } new gg()', 'new generator rejected');
    CheckExecError('async function af() { return 1; } new af()', 'new async rejected');
    CheckExecError('var go = (function*() { yield 1; })(); new go.next()',
      'new native (generator next) rejected');
    CheckExecError('var om2 = {m() {}}; new om2.m()', 'new method rejected');
    CheckExecError('class CE {} CE()', 'class call without new rejected');
    CheckExecError('var foo = 5; foo()', 'call non-callable rejected');
    CheckExecNum('var go2 = (function*() { yield 1; })(); go2.next.length', 1,
      'generator next native length');

    // ---- [[Construct]] successes ----
    CheckExecNum('function P() { this.x = 1; } P.prototype.marker = 5; ' +
      'var p = new P(); p.x + p.marker', 6, 'new instance + prototype chain');
    CheckExecNum('new (function() { return {y: 2}; })().y', 2,
      'returned object wins over this');
    CheckExecNum('function Q() { this.x = 1; return 5; } new Q().x', 1,
      'returned primitive ignored');
    CheckExecNum('class CS { constructor() { this.x = 11; } } new CS().x', 11,
      'class construct works');

    // ---- native functions (Pascal-side) ----
    NatPlain := TGpJsNativeFunction.Create('nat',
      function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
        out AResult: TGpJsValue): Boolean
      begin
        AResult := TGpJsValue.MakeUndefined;
        Result := True;
      end);
    Env.Define('nat', TGpJsValue.MakeObject(NatPlain));
    CheckExecError('new nat()', 'non-constructible native rejected by new');
    CheckExecNum('nat.length', 0, 'native default length 0');
    CheckExecStr('nat.name', 'nat', 'native name');
    CheckExecStr('typeof nat()', 'undefined', 'native call runs');

    NatCtor := TGpJsNativeFunction.Create('natc',
      function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
        out AResult: TGpJsValue): Boolean
      var
        ThisObj: IGpJsObject;
      begin
        if AThis.IsObject and Supports(AThis.ObjectValue, IGpJsObject, ThisObj) then
          ThisObj.SetProperty('made', TGpJsValue.MakeNumber(42));
        AResult := TGpJsValue.MakeUndefined;
        Result := True;
      end, 3);
    NatCtor.SetConstructible(True);
    Env.Define('natc', TGpJsValue.MakeObject(NatCtor));
    CheckExecNum('new natc().made', 42, 'constructible native receives fresh this');
    CheckExecNum('natc.length', 3, 'native explicit length');

    // ---- direct CallFunction: this substitution + explicit this ----
    ExecOk('function getThis2() { return this; }');
    Check(Env.TryGet('getThis2', V) and V.IsObject, 'getThis2 bound');
    F := V.ObjectValue as TGpJsFunction;
    Check(TGpJsEvaluator.CallFunction(F, TGpJsValue.MakeUndefined, nil, V),
      'direct call with undefined this succeeds');
    Check(V.IsObject and ((V.ObjectValue as TGpJsObject) = Realm.GlobalObject),
      'direct call substitutes globalThis');
    SomeObj := TGpJsObject.Create;
    try
      Check(TGpJsEvaluator.CallFunction(F, TGpJsValue.MakeObject(SomeObj), nil, V),
        'direct call with explicit this succeeds');
      Check(V.IsObject and ((V.ObjectValue as TGpJsObject) = SomeObj),
        'direct call keeps explicit this');
    finally
      SomeObj := nil; // call-env binding still references it; realm teardown frees it
    end;
  finally
    Env := nil;
    Realm.Free;
  end;

  Writeln('GpJs44dTests PASS');
end.
