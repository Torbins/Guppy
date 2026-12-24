{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpJsInOperatorTests;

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
  Obj, Proto: IGpJsObject;
begin
  ReportMemoryLeaksOnShutdown := True;
  Realm := TGpJsRealm.Create;
  Env := TGpJsEnvironment.Create(Realm);
  Obj := TGpJsObject.Create;
  Proto := TGpJsObject.Create;
  try
    Obj.SetProperty('a', TGpJsValue.MakeNumber(1));
    Obj.SetProperty('0', TGpJsValue.MakeString('zero'));
    Proto.SetProperty('p', TGpJsValue.MakeBoolean(True));
    Check(Obj.TrySetPrototype(Proto), 'set prototype');
    Env.Define('o', TGpJsValue.MakeObject(Obj));

    CheckBoolean(EvalOrHalt('''a'' in o', Env), True, 'in own');
    CheckBoolean(EvalOrHalt('''zzz'' in o', Env), False, 'in missing');
    CheckBoolean(EvalOrHalt('''p'' in o', Env), True, 'in prototype chain');
    CheckBoolean(EvalOrHalt('0 in o', Env), True, 'in numeric key');
    CheckBoolean(EvalOrHalt('''0'' in o', Env), True, 'in string numeric key');
    CheckBoolean(EvalOrHalt('1 in o', Env), False, 'in missing numeric key');
    CheckBoolean(EvalOrHalt('''a'' in o, ''p'' in o', Env), True, 'in sequence');

    Check(EvalIsError('''a'' in 1', Env), 'in non-object number RHS');
    Check(EvalIsError('''a'' in null', Env), 'in null RHS');
    Check(EvalIsError('''a'' in undefined', Env), 'in undefined RHS');
    Check(EvalIsError('''a'' in ''str''', Env), 'in string RHS');
    Check(EvalIsError('''a'' in missing', Env), 'in missing RHS');

    Check(not EvalIsError('''a'' in o', Env), 'in object ok');
  finally
    Env := nil;   // releases 'o'; Obj freed here (raw prototype not touched)
    Proto := nil;
    Realm.Free;
  end;

  Writeln('GpJsInOperatorTests PASS');
end.
