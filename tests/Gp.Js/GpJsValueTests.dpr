{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpJsValueTests;

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

uses
  System.Math,
  System.SysUtils,
  Gp.Js.Value in '..\..\src\Gp.Js\Gp.Js.Value.pas';

procedure Check(Condition: Boolean; const Name: string);
begin
  if not Condition then
  begin
    Writeln('FAIL ', Name);
    Halt(1);
  end;
end;

procedure CheckClose(const A, B: Double; const Name: string);
begin
  if not SameValue(A, B, 1.0e-9) then
  begin
    Writeln('FAIL ', Name, ': ', A, ' <> ', B);
    Halt(1);
  end;
end;

var
  U, N, B, Num, S: TGpJsValue;
begin
  ReportMemoryLeaksOnShutdown := True;
  U := TGpJsValue.MakeUndefined;
  Check(U.Kind = gpJsValueUndefined, 'undefined kind');
  Check(U.IsUndefined, 'IsUndefined');
  Check(U.IsNullish, 'undefined nullish');
  Check(not U.IsNull, 'undefined not null');
  Check(not U.ToBoolean, 'undefined false');
  Check(IsNan(U.ToNumber), 'undefined NaN');
  Check(U.ToJsString = 'undefined', 'undefined string');

  N := TGpJsValue.MakeNull;
  Check(N.Kind = gpJsValueNull, 'null kind');
  Check(N.IsNull, 'IsNull');
  Check(N.IsNullish, 'null nullish');
  Check(not N.ToBoolean, 'null false');
  CheckClose(N.ToNumber, 0, 'null number');
  Check(N.ToJsString = 'null', 'null string');

  B := TGpJsValue.MakeBoolean(True);
  Check(B.Kind = gpJsValueBoolean, 'boolean kind');
  Check(B.IsBoolean, 'IsBoolean');
  Check(B.ToBoolean, 'true boolean');
  CheckClose(B.ToNumber, 1, 'true number');
  Check(B.ToJsString = 'true', 'true string');

  B := TGpJsValue.MakeBoolean(False);
  Check(not B.ToBoolean, 'false boolean');
  CheckClose(B.ToNumber, 0, 'false number');
  Check(B.ToJsString = 'false', 'false string');

  Num := TGpJsValue.MakeNumber(0);
  Check(Num.Kind = gpJsValueNumber, 'number kind');
  Check(Num.IsNumber, 'IsNumber');
  Check(not Num.ToBoolean, 'zero false');
  Check(Num.ToJsString = '0', 'zero string');

  Num := TGpJsValue.MakeNumber(-0.0);
  Check(not Num.ToBoolean, 'negative zero false');
  Check(Num.ToJsString = '0', 'negative zero string');

  Num := TGpJsValue.MakeNumber(Double.NaN);
  Check(not Num.ToBoolean, 'NaN false');
  Check(IsNan(Num.ToNumber), 'NaN number');
  Check(Num.ToJsString = 'NaN', 'NaN string');

  Num := TGpJsValue.MakeNumber(Double.PositiveInfinity);
  Check(Num.ToBoolean, 'Infinity true');
  Check(IsInfinite(Num.ToNumber), 'Infinity number');
  Check(Num.ToJsString = 'Infinity', 'Infinity string');

  Num := TGpJsValue.MakeNumber(Double.NegativeInfinity);
  Check(Num.ToBoolean, '-Infinity true');
  Check(Num.ToJsString = '-Infinity', '-Infinity string');

  Num := TGpJsValue.MakeNumber(1.25);
  Check(Num.ToBoolean, 'number true');
  CheckClose(Num.ToNumber, 1.25, 'number roundtrip');
  Check(Num.ToJsString = '1.25', 'number string');

  Num := TGpJsValue.MakeNumber(42);
  Check(Num.ToJsString = '42', 'integer string');

  S := TGpJsValue.MakeString('');
  Check(S.Kind = gpJsValueString, 'string kind');
  Check(S.IsString, 'IsString');
  Check(not S.ToBoolean, 'empty string false');
  CheckClose(S.ToNumber, 0, 'empty string number');
  Check(S.ToJsString = '', 'empty string string');

  S := TGpJsValue.MakeString('hello');
  Check(S.ToBoolean, 'non-empty string true');
  Check(IsNan(S.ToNumber), 'nonnumeric string NaN');
  Check(S.ToJsString = 'hello', 'string roundtrip');

  S := TGpJsValue.MakeString('  ');
  Check(S.ToBoolean, 'whitespace string true');
  CheckClose(S.ToNumber, 0, 'whitespace string number');

  S := TGpJsValue.MakeString('42');
  CheckClose(S.ToNumber, 42, 'numeric string number');
  S := TGpJsValue.MakeString(' 1.5e2 ');
  CheckClose(S.ToNumber, 150, 'exponent string number');
  S := TGpJsValue.MakeString('0x1F');
  CheckClose(S.ToNumber, 31, 'hex string number');
  S := TGpJsValue.MakeString('0b101');
  CheckClose(S.ToNumber, 5, 'binary string number');
  S := TGpJsValue.MakeString('0o17');
  CheckClose(S.ToNumber, 15, 'octal string number');
  S := TGpJsValue.MakeString('Infinity');
  Check(IsInfinite(S.ToNumber), 'Infinity string number');
  S := TGpJsValue.MakeString('NaN');
  Check(IsNan(S.ToNumber), 'NaN string number');
  S := TGpJsValue.MakeString('1x');
  Check(IsNan(S.ToNumber), 'invalid string NaN');

  Writeln('GpJsValueTests PASS');
end.
