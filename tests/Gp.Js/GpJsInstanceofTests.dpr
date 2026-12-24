{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpJsInstanceofTests;

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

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

procedure CheckBoolean(const V: TGpJsValue; const Expected: Boolean; const Name: string);
begin
  if (V.Kind <> gpJsValueBoolean) or (V.BooleanValue <> Expected) then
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

var
  Realm: TGpJsRealm;
  Env: IGpJsEnvironment;
  CtorB, ProtoB, OtherCtor, OtherProto, Obj, Other: IGpJsObject;
begin
  ReportMemoryLeaksOnShutdown := True;
  Realm := TGpJsRealm.Create;
  Env := TGpJsEnvironment.Create(Realm);
  try
    ProtoB := TGpJsObject.Create;
    OtherProto := TGpJsObject.Create;
    Obj := TGpJsObject.Create;
    Other := TGpJsObject.Create;
    CtorB := TGpJsObject.Create;
    OtherCtor := TGpJsObject.Create;

    // B.prototype === ProtoB (CtorB holds an interface ref to ProtoB);
    // o.[[Prototype]] === ProtoB (non-owning raw ref; ProtoB kept alive by CtorB).
    CtorB.SetProperty('prototype', TGpJsValue.MakeObject(ProtoB));
    OtherCtor.SetProperty('prototype', TGpJsValue.MakeObject(OtherProto)); // holds OtherProto
    Check(Obj.TrySetPrototype(ProtoB), 'obj proto');
    Obj.SetProperty('a', TGpJsValue.MakeNumber(1));

    Env.Define('B', TGpJsValue.MakeObject(CtorB));       // env holds CtorB
    Env.Define('C', TGpJsValue.MakeObject(OtherCtor));   // env holds OtherCtor
    Env.Define('o', TGpJsValue.MakeObject(Obj));         // env holds Obj
    Env.Define('other', TGpJsValue.MakeObject(Other));   // env holds Other

    // true: prototype found in LHS chain
    CheckBoolean(EvalOrHalt('o instanceof B', Env), True, 'instanceof true');
    CheckBoolean(EvalOrHalt('o instanceof B, o instanceof B', Env), True, 'instanceof sequence');

    // false: valid constructor prototype not in LHS chain / non-object LHS
    CheckBoolean(EvalOrHalt('o instanceof C', Env), False, 'instanceof other ctor false');
    CheckBoolean(EvalOrHalt('other instanceof B', Env), False, 'instanceof not in chain');
    CheckBoolean(EvalOrHalt('other instanceof C', Env), False, 'instanceof other not in chain');
    CheckBoolean(EvalOrHalt('1 instanceof B', Env), False, 'instanceof number LHS');
    CheckBoolean(EvalOrHalt('null instanceof B', Env), False, 'instanceof null LHS');
    CheckBoolean(EvalOrHalt('undefined instanceof B', Env), False, 'instanceof undefined LHS');
    CheckBoolean(EvalOrHalt('''s'' instanceof B', Env), False, 'instanceof string LHS');
    CheckBoolean(EvalOrHalt('true instanceof B', Env), False, 'instanceof boolean LHS');

    // RHS not object -> error
    Check(EvalIsError('o instanceof 1', Env), 'instanceof number RHS error');
    Check(EvalIsError('o instanceof null', Env), 'instanceof null RHS error');
    Check(EvalIsError('o instanceof undefined', Env), 'instanceof undefined RHS error');
    Check(EvalIsError('o instanceof missing', Env), 'instanceof missing RHS error');

    // RHS object but B.prototype missing / not object -> error
    Check(EvalIsError('o instanceof other', Env), 'instanceof missing prototype error');
    CtorB.SetProperty('prototype', TGpJsValue.MakeNumber(5));
    Check(EvalIsError('o instanceof B', Env), 'instanceof non-object prototype error');
  finally
    Env := nil; // releases CtorB->ProtoB, OtherCtor->OtherProto, Obj, Other
    Realm.Free;
  end;

  Writeln('GpJsInstanceofTests PASS');
end.
