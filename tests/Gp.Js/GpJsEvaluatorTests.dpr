{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpJsEvaluatorTests;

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

procedure CheckBoolean(const V: TGpJsValue; const Expected: Boolean; const Name: string);
begin
  if (V.Kind <> gpJsValueBoolean) or (V.BooleanValue <> Expected) then
  begin
    Writeln('FAIL ', Name, ': got ', V.ToJsString);
    Halt(1);
  end;
end;

procedure CheckNaN(const V: TGpJsValue; const Name: string);
begin
  if (V.Kind <> gpJsValueNumber) or (not IsNan(V.Number)) then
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

var
  Realm: TGpJsRealm;
  Env: IGpJsEnvironment;
  P: TGpJsParseResult;
  R: TGpJsEvalResult;
begin
  ReportMemoryLeaksOnShutdown := True;
  Realm := TGpJsRealm.Create;
  Env := nil;
  try
    Env := TGpJsEnvironment.Create(Realm);
    try
      Check(EvalOrHalt('null', Env).Kind = gpJsValueNull, 'null literal');
      CheckBoolean(EvalOrHalt('true', Env), True, 'true literal');
      CheckBoolean(EvalOrHalt('false', Env), False, 'false literal');
      CheckNumber(EvalOrHalt('42', Env), 42, 'number literal');
      CheckString(EvalOrHalt('''hello''', Env), 'hello', 'string literal');
      Check(EvalOrHalt('undefined', Env).Kind = gpJsValueUndefined, 'undefined');

      CheckNumber(EvalOrHalt('1 + 2 * 3', Env), 7, 'precedence');
      CheckNumber(EvalOrHalt('2 * (3 + 4)', Env), 14, 'parentheses');
      CheckNumber(EvalOrHalt('2 ** 3 ** 2', Env), 512, 'exponent right assoc');
      CheckNumber(EvalOrHalt('1 + 2 + 3', Env), 6, 'left assoc');
      CheckNumber(EvalOrHalt('5 % 2', Env), 1, 'modulo');
      Check(EvalOrHalt('1 / 0', Env).Number = Double.PositiveInfinity, 'division infinity');
      CheckNaN(EvalOrHalt('0 / 0', Env), 'division NaN');

      CheckString(EvalOrHalt('1 + ''a''', Env), '1a', 'number string concat');
      CheckString(EvalOrHalt('''a'' + 1', Env), 'a1', 'string number concat');
      CheckNumber(EvalOrHalt('null + 1', Env), 1, 'null addition');
      CheckNaN(EvalOrHalt('undefined + 1', Env), 'undefined addition');

      CheckNumber(EvalOrHalt('+''2''', Env), 2, 'unary plus');
      CheckNumber(EvalOrHalt('-2', Env), -2, 'unary minus');
      CheckBoolean(EvalOrHalt('!false', Env), True, 'unary not');
      CheckNumber(EvalOrHalt('~1', Env), -2, 'bitwise not');
      Check(EvalOrHalt('void 1', Env).Kind = gpJsValueUndefined, 'void');
      CheckString(EvalOrHalt('typeof 1', Env), 'number', 'typeof number');
      CheckString(EvalOrHalt('typeof ''x''', Env), 'string', 'typeof string');
      CheckString(EvalOrHalt('typeof null', Env), 'object', 'typeof null');
      CheckString(EvalOrHalt('typeof undefined', Env), 'undefined', 'typeof undefined');
      CheckString(EvalOrHalt('typeof missing', Env), 'undefined', 'typeof missing');

      CheckBoolean(EvalOrHalt('1 === 1', Env), True, 'strict equal');
      CheckBoolean(EvalOrHalt('1 === ''1''', Env), False, 'strict type equal');
      CheckBoolean(EvalOrHalt('1 == ''1''', Env), True, 'loose equal');
      CheckBoolean(EvalOrHalt('1 !== ''1''', Env), True, 'strict not equal');
      CheckBoolean(EvalOrHalt('1 != ''1''', Env), False, 'loose not equal');
      CheckBoolean(EvalOrHalt('null == undefined', Env), True, 'null undefined loose');
      CheckBoolean(EvalOrHalt('null === undefined', Env), False, 'null undefined strict');
      CheckBoolean(EvalOrHalt('(0 / 0) === (0 / 0)', Env), False, 'NaN not equal');
      CheckBoolean(EvalOrHalt('0 === -0', Env), True, 'zero sign equal');
      CheckBoolean(EvalOrHalt('1 < 2', Env), True, 'less');
      CheckBoolean(EvalOrHalt('1 <= 1', Env), True, 'less equal');
      CheckBoolean(EvalOrHalt('2 > 1', Env), True, 'greater');
      CheckBoolean(EvalOrHalt('2 >= 2', Env), True, 'greater equal');
      CheckBoolean(EvalOrHalt('(0 / 0) < 1', Env), False, 'NaN compare');

      CheckNumber(EvalOrHalt('1 & 1', Env), 1, 'bitwise and');
      CheckNumber(EvalOrHalt('1 | 0', Env), 1, 'bitwise or');
      CheckNumber(EvalOrHalt('1 ^ 1', Env), 0, 'bitwise xor');
      CheckNumber(EvalOrHalt('1 << 1', Env), 2, 'shift left');
      CheckNumber(EvalOrHalt('-1 >> 1', Env), -1, 'shift right');
      CheckNumber(EvalOrHalt('-1 >>> 0', Env), 4294967295, 'unsigned shift');

      CheckBoolean(EvalOrHalt('false && (1 / 0 === 1)', Env), False, 'and short circuit value');
      CheckBoolean(EvalOrHalt('true || (1 / 0 === 1)', Env), True, 'or short circuit value');
      CheckNumber(EvalOrHalt('0 || 2', Env), 2, 'or value');
      CheckNumber(EvalOrHalt('1 && 2', Env), 2, 'and value');
      CheckNumber(EvalOrHalt('null ?? 3', Env), 3, 'nullish null');
      CheckNumber(EvalOrHalt('undefined ?? 3', Env), 3, 'nullish undefined');
      CheckNumber(EvalOrHalt('0 ?? 3', Env), 0, 'nullish zero');
      CheckBoolean(EvalOrHalt('1 ? true : false', Env), True, 'conditional true');
      CheckBoolean(EvalOrHalt('0 ? true : false', Env), False, 'conditional false');
      CheckNumber(EvalOrHalt('(1, 2, 3)', Env), 3, 'sequence');
      CheckNumber(EvalOrHalt('1 + 1, 4', Env), 4, 'sequence side effects order');

      Env.Define('x', TGpJsValue.MakeNumber(10));
      CheckNumber(EvalOrHalt('x + 1', Env), 11, 'environment binding');
      CheckNumber(EvalOrHalt('x + 1, x', Env), 10, 'sequence env');

      R := TGpJsEvaluator.EvalSource('x + 2', Env);
      Check(R.IsOk, 'EvalSource ok');
      CheckNumber(R.Value, 12, 'EvalSource value');
      R := TGpJsEvaluator.EvalSource('1 +', Env);
      Check(R.IsError, 'EvalSource parse error');

      P := TGpJsParser.ParseExpression('1 in x');
      Check(P.IsOk, 'parse in');
      R := TGpJsEvaluator.Eval(P.Value, Env);
      Check(R.IsError, 'in non-object RHS error');

      P := TGpJsParser.ParseExpression('1 instanceof x');
      Check(P.IsOk, 'parse instanceof');
      R := TGpJsEvaluator.Eval(P.Value, Env);
      Check(R.IsError, 'instanceof non-object RHS error');
    finally
      Env := nil;
    end;
  finally
    Realm.Free;
  end;

  Writeln('GpJsEvaluatorTests PASS');
end.
