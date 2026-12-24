{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpJsMemberTests;

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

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

procedure CheckNumber(const V: TGpJsValue; const Expected: Double; const Name: string);
begin
  if (V.Kind <> gpJsValueNumber) or (not SameValue(V.Number, Expected, 1.0e-9)) then
  begin
    Writeln('FAIL ', Name, ': got ', V.ToJsString);
    Halt(1);
  end;
end;

procedure CheckString(const V: TGpJsValue; const Expected, Name: string);
begin
  if (V.Kind <> gpJsValueString) or (V.StringValue <> Expected) then
  begin
    Writeln('FAIL ', Name, ': got ', V.ToJsString);
    Halt(1);
  end;
end;

function EvalOrHalt(const Source: string; const Env: IGpJsEnvironment): TGpJsValue;
var
  P: TGpJsParseResult;
  R: TGpJsEvalResult;
begin
  P := TGpJsParser.ParseExpression(Source);
  if not P.IsOk then
  begin
    Writeln('FAIL parse ', Source, ': ', P.Error.Message);
    Halt(1);
  end;
  R := TGpJsEvaluator.Eval(P.Value, Env);
  if not R.IsOk then
  begin
    Writeln('FAIL eval ', Source, ': ', R.Error.Message);
    Halt(1);
  end;
  Result := R.Value;
end;

function EvalIsError(const Source: string; const Env: IGpJsEnvironment): Boolean;
var
  P: TGpJsParseResult;
  R: TGpJsEvalResult;
begin
  P := TGpJsParser.ParseExpression(Source);
  if not P.IsOk then
    Exit(True);
  R := TGpJsEvaluator.Eval(P.Value, Env);
  Result := R.IsError;
end;

function ParseIsOk(const Source: string): Boolean;
begin
  Result := TGpJsParser.ParseExpression(Source).IsOk;
end;

var
  Realm: TGpJsRealm;
  Env: IGpJsEnvironment;
  Obj, Inner, Proto: IGpJsObject;
begin
  ReportMemoryLeaksOnShutdown := True;
  Realm := TGpJsRealm.Create;
  Env := TGpJsEnvironment.Create(Realm);
  try
    Inner := TGpJsObject.Create;
    Inner.SetProperty('x', TGpJsValue.MakeNumber(7));
    Proto := TGpJsObject.Create;
    Proto.SetProperty('inherited', TGpJsValue.MakeString('p'));

    Obj := TGpJsObject.Create;
    Obj.SetProperty('a', TGpJsValue.MakeNumber(1));
    Obj.SetProperty('name', TGpJsValue.MakeString('obj'));
    Obj.SetProperty('inner', TGpJsValue.MakeObject(Inner)); // Obj holds Inner
    Obj.SetProperty('in', TGpJsValue.MakeNumber(9));        // keyword member name
    Obj.SetProperty('0', TGpJsValue.MakeString('zero'));
    Check(Obj.TrySetPrototype(Proto), 'obj proto');         // raw; Proto held... hold a ref
    Proto.SetProperty('keep', TGpJsValue.MakeNumber(1));    // noop keep alive note

    Env.Define('o', TGpJsValue.MakeObject(Obj));            // env holds Obj
    Env.Define('k', TGpJsValue.MakeString('a'));
    Env.Define('protoKeep', TGpJsValue.MakeObject(Proto));  // env holds Proto (keeps raw proto target alive)

    // dot member read
    CheckNumber(EvalOrHalt('o.a', Env), 1, 'member dot');
    CheckString(EvalOrHalt('o.name', Env), 'obj', 'member string');
    // computed member read
    CheckNumber(EvalOrHalt('o[''a'']', Env), 1, 'member bracket string');
    CheckNumber(EvalOrHalt('o[k]', Env), 1, 'member bracket ident');
    CheckNumber(EvalOrHalt('o[''a'' + '''']', Env), 1, 'member computed key');
    CheckString(EvalOrHalt('o[0]', Env), 'zero', 'member numeric key');
    CheckString(EvalOrHalt('o[''0'']', Env), 'zero', 'member numeric string key');
    // missing -> undefined
    Check(EvalOrHalt('o.zzz', Env).IsUndefined, 'missing member undefined');
    Check(EvalOrHalt('o[''zzz'']', Env).IsUndefined, 'missing computed undefined');
    // keyword member name
    CheckNumber(EvalOrHalt('o.in', Env), 9, 'keyword member name');
    // nested
    CheckNumber(EvalOrHalt('o.inner.x', Env), 7, 'nested member');
    CheckNumber(EvalOrHalt('o[''inner''].x', Env), 7, 'nested computed');
    CheckNumber(EvalOrHalt('o.inner[''x'']', Env), 7, 'nested mixed');
    // prototype-chain member read
    CheckString(EvalOrHalt('o.inherited', Env), 'p', 'inherited member');
    // member in expression
    CheckNumber(EvalOrHalt('o.a + 1', Env), 2, 'member in arithmetic');
    CheckNumber(EvalOrHalt('o.a + o.inner.x', Env), 8, 'member sum');
    Check(EvalOrHalt('''a'' in o', Env).ToBoolean, 'member object in'); // sanity 'in' still works
    // parsing shape
    Check(ParseIsOk('o.a.b.c'), 'parse chain dot');
    Check(ParseIsOk('o[a][b]'), 'parse chain bracket');
    Check(ParseIsOk('o.a[b].c'), 'parse mixed');
    Check(ParseIsOk('(o).a'), 'parse paren base');
    Check(not ParseIsOk('o.'), 'parse dangling dot fails');
    Check(not ParseIsOk('o[''a'''), 'parse unclosed bracket fails');

    // 44.f primitive boxing: number/string members read through
    // the wrapper prototype (missing -> undefined); nullish bases
    // still error.
    Check(EvalOrHalt('(1).a', Env).IsUndefined, 'member on number undefined');
    Check(EvalIsError('null.a', Env), 'member on null error');
    Check(EvalIsError('undefined.a', Env), 'member on undefined error');
    Check(EvalOrHalt('''s''.a', Env).IsUndefined, 'member on string undefined');
    Check(EvalIsError('o.missing.x', Env), 'member on undefined-member error');
    Check(EvalOrHalt('o.a.x', Env).IsUndefined, 'member on number-member undefined');
  finally
    Env := nil; // releases Obj -> Inner; releases Proto (raw ref + 'protoKeep' both released)
    Realm.Free;
  end;

  Writeln('GpJsMemberTests PASS');
end.
