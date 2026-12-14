{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

unit Gp.Js.Value;

{$ALIGN 8}
{$MINENUMSIZE 4}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

interface

const
  GpJsValueUnitVersion = 1;

type
  IGpJsValueObject = interface
    ['{4F8A6D25-8F1A-4C6B-9B7F-6B5F3A9C4E10}']
  end;

  TGpJsValueKind = (
    gpJsValueUndefined,
    gpJsValueNull,
    gpJsValueBoolean,
    gpJsValueNumber,
    gpJsValueString,
    gpJsValueObject
  );

  TGpJsValue = record
    Kind: TGpJsValueKind;
    BooleanValue: Boolean;
    Number: Double;
    StringValue: string;
    ObjectValue: IGpJsValueObject;
    class function MakeUndefined: TGpJsValue; static; inline;
    class function MakeNull: TGpJsValue; static; inline;
    class function MakeBoolean(const AValue: Boolean): TGpJsValue; static; inline;
    class function MakeNumber(const AValue: Double): TGpJsValue; static; inline;
    class function MakeString(const AValue: string): TGpJsValue; static; inline;
    class function MakeObject(const AValue: IGpJsValueObject): TGpJsValue; static; inline;
    function IsUndefined: Boolean; inline;
    function IsNull: Boolean; inline;
    function IsNullish: Boolean; inline;
    function IsBoolean: Boolean; inline;
    function IsNumber: Boolean; inline;
    function IsString: Boolean; inline;
    function IsObject: Boolean; inline;
    function ToBoolean: Boolean;
    function ToNumber: Double;
    function ToJsString: string;
  end;

implementation

uses
  System.Math,
  System.SysUtils;

function MakeValue(const Kind: TGpJsValueKind): TGpJsValue; inline;
begin
  Result.Kind := Kind;
  Result.BooleanValue := False;
  Result.Number := 0;
  Result.StringValue := '';
  Result.ObjectValue := nil;
end;

class function TGpJsValue.MakeUndefined: TGpJsValue;
begin
  Result := MakeValue(gpJsValueUndefined);
end;

class function TGpJsValue.MakeNull: TGpJsValue;
begin
  Result := MakeValue(gpJsValueNull);
end;

class function TGpJsValue.MakeBoolean(const AValue: Boolean): TGpJsValue;
begin
  Result := MakeValue(gpJsValueBoolean);
  Result.BooleanValue := AValue;
end;

class function TGpJsValue.MakeNumber(const AValue: Double): TGpJsValue;
begin
  Result := MakeValue(gpJsValueNumber);
  Result.Number := AValue;
end;

class function TGpJsValue.MakeString(const AValue: string): TGpJsValue;
begin
  Result := MakeValue(gpJsValueString);
  Result.StringValue := AValue;
end;

class function TGpJsValue.MakeObject(const AValue: IGpJsValueObject): TGpJsValue;
begin
  Result := MakeValue(gpJsValueObject);
  Result.ObjectValue := AValue;
end;

function TGpJsValue.IsUndefined: Boolean;
begin
  Result := Kind = gpJsValueUndefined;
end;

function TGpJsValue.IsNull: Boolean;
begin
  Result := Kind = gpJsValueNull;
end;

function TGpJsValue.IsNullish: Boolean;
begin
  Result := (Kind = gpJsValueUndefined) or (Kind = gpJsValueNull);
end;

function TGpJsValue.IsBoolean: Boolean;
begin
  Result := Kind = gpJsValueBoolean;
end;

function TGpJsValue.IsNumber: Boolean;
begin
  Result := Kind = gpJsValueNumber;
end;

function TGpJsValue.IsString: Boolean;
begin
  Result := Kind = gpJsValueString;
end;

function TGpJsValue.IsObject: Boolean;
begin
  Result := Kind = gpJsValueObject;
end;

function TGpJsValue.ToBoolean: Boolean;
begin
  case Kind of
    gpJsValueUndefined, gpJsValueNull:
      Result := False;
    gpJsValueBoolean:
      Result := BooleanValue;
    gpJsValueNumber:
      Result := (not IsNan(Number)) and (Number <> 0);
    gpJsValueString:
      Result := StringValue <> '';
    gpJsValueObject:
      Result := True;
  else
    Result := False;
  end;
end;

function ParseBasePrefixedInteger(const S: string; const Base: Integer; var Value: Double): Boolean;
var
  I, Digit, N: Integer;
  C: Char;
begin
  Value := 0;
  N := Length(S);
  if N = 0 then
    Exit(False);
  for I := 1 to N do
  begin
    C := S[I];
    if Base = 16 then
    begin
      if (C >= '0') and (C <= '9') then
        Digit := Ord(C) - Ord('0')
      else if (C >= 'a') and (C <= 'f') then
        Digit := Ord(C) - Ord('a') + 10
      else if (C >= 'A') and (C <= 'F') then
        Digit := Ord(C) - Ord('A') + 10
      else
        Exit(False);
    end
    else if Base = 8 then
    begin
      if not ((C >= '0') and (C <= '7')) then
        Exit(False);
      Digit := Ord(C) - Ord('0');
    end
    else
    begin
      if not ((C = '0') or (C = '1')) then
        Exit(False);
      Digit := Ord(C) - Ord('0');
    end;
    Value := Value * Base + Digit;
  end;
  Result := True;
end;

function IsJsWhitespaceChar(const C: Char): Boolean;
begin
  // ECMAScript WhiteSpace + LineTerminator code points (Trim in the RTL
  // only removes chars <= ' ', which misses NBSP/BOM/Unicode spaces).
  Result := (C = ' ') or (C = #9) or (C = #10) or (C = #11) or (C = #12) or
    (C = #13) or (C = #$00A0) or (C = #$1680) or (C = #$2028) or (C = #$2029) or
    (C = #$202F) or (C = #$205F) or (C = #$3000) or (C = #$FEFF) or
    ((C >= #$2000) and (C <= #$200A));
end;

function JsTrim(const S: string): string;
var
  First, Last: Integer;
begin
  First := 1;
  Last := Length(S);
  while (First <= Last) and IsJsWhitespaceChar(S[First]) do
    Inc(First);
  while (Last >= First) and IsJsWhitespaceChar(S[Last]) do
    Dec(Last);
  if First > Last then
    Exit('');
  Result := Copy(S, First, Last - First + 1);
end;

function IsDigitChar(const C: Char): Boolean; inline;
begin
  Result := (C >= '0') and (C <= '9');
end;

// StrDecimalLiteral (ECMA-262): [+-] (Digits [. Digits?] | . Digits) [Exp]
// Delphi TryStrToFloat is more permissive than JS (it accepts 'inf'),
// so the grammar is validated here and only then handed to the RTL.
function IsJsDecimalLiteral(const S: string): Boolean;
var
  I, N, Before, After, ExpDigits: Integer;
begin
  Result := False;
  N := Length(S);
  if N = 0 then
    Exit;
  I := 1;
  if (S[I] = '+') or (S[I] = '-') then
    Inc(I);
  Before := 0;
  while (I <= N) and IsDigitChar(S[I]) do
  begin
    Inc(Before);
    Inc(I);
  end;
  After := 0;
  if (I <= N) and (S[I] = '.') then
  begin
    Inc(I);
    while (I <= N) and IsDigitChar(S[I]) do
    begin
      Inc(After);
      Inc(I);
    end;
  end;
  if (Before = 0) and (After = 0) then
    Exit;
  if (I <= N) and ((S[I] = 'e') or (S[I] = 'E')) then
  begin
    Inc(I);
    if (I <= N) and ((S[I] = '+') or (S[I] = '-')) then
      Inc(I);
    ExpDigits := 0;
    while (I <= N) and IsDigitChar(S[I]) do
    begin
      Inc(ExpDigits);
      Inc(I);
    end;
    if ExpDigits = 0 then
      Exit;
  end;
  Result := I > N;
end;

function JsStringToNumber(const Source: string): Double;
var
  S, Prefix: string;
  FS: TFormatSettings;
  N: Integer;
begin
  S := JsTrim(Source);
  if S = '' then
    Exit(0);
  if (S = 'Infinity') or (S = '+Infinity') then
    Exit(Double.PositiveInfinity);
  if S = '-Infinity' then
    Exit(Double.NegativeInfinity);

  N := Length(S);
  if N >= 3 then
  begin
    Prefix := Copy(S, 1, 2);
    if (Prefix = '0x') or (Prefix = '0X') then
    begin
      if ParseBasePrefixedInteger(Copy(S, 3, N - 2), 16, Result) then
        Exit;
      Exit(Double.NaN);
    end;
    if (Prefix = '0b') or (Prefix = '0B') then
    begin
      if ParseBasePrefixedInteger(Copy(S, 3, N - 2), 2, Result) then
        Exit;
      Exit(Double.NaN);
    end;
    if (Prefix = '0o') or (Prefix = '0O') then
    begin
      if ParseBasePrefixedInteger(Copy(S, 3, N - 2), 8, Result) then
        Exit;
      Exit(Double.NaN);
    end;
  end;

  if not IsJsDecimalLiteral(S) then
    Exit(Double.NaN);
  FS := TFormatSettings.Invariant;
  if not TryStrToFloat(S, Result, FS) then
    Result := Double.NaN;
end;

function TGpJsValue.ToNumber: Double;
begin
  case Kind of
    gpJsValueUndefined:
      Result := Double.NaN;
    gpJsValueNull:
      Result := 0;
    gpJsValueBoolean:
      if BooleanValue then
        Result := 1
      else
        Result := 0;
    gpJsValueNumber:
      Result := Number;
    gpJsValueString:
      Result := JsStringToNumber(StringValue);
    gpJsValueObject:
      Result := Double.NaN;
  else
    Result := Double.NaN;
  end;
end;

function MulDecStr(const S: string; const Mult: Integer): string;
var
  Res: string;
  Carry, Digit, I: Integer;
begin
  Res := '';
  Carry := 0;
  for I := Length(S) downto 1 do
  begin
    Digit := (Ord(S[I]) - Ord('0')) * Mult + Carry;
    Res := Char(Ord('0') + (Digit mod 10)) + Res;
    Carry := Digit div 10;
  end;
  while Carry > 0 do
  begin
    Res := Char(Ord('0') + (Carry mod 10)) + Res;
    Carry := Carry div 10;
  end;
  Result := Res;
end;

// Exact decimal expansion of a positive finite Double as a digit string
// D such that Value = D * 10^E10 (D has no leading zero). The RTL
// formatter is not correctly rounded at 17 significant digits
// (0.1+0.2 would print ...006 instead of JS ...004), so digits are
// generated exactly from the binary64 decomposition instead.
procedure ExactDecimalDigits(const V: Double; out Digits: string; out E10: Integer);
var
  Bits: UInt64;
  Mantissa: UInt64;
  Exp2, Biased, I: Integer;
begin
  Move(V, Bits, SizeOf(Bits));
  Biased := Integer((Bits shr 52) and $7FF);
  if Biased = 0 then
  begin
    Mantissa := Bits and ((UInt64(1) shl 52) - 1);
    Exp2 := -1074;
  end
  else
  begin
    Mantissa := (Bits and ((UInt64(1) shl 52) - 1)) or (UInt64(1) shl 52);
    Exp2 := Biased - 1075;
  end;
  Digits := IntToStr(Int64(Mantissa));
  if Exp2 >= 0 then
  begin
    for I := 1 to Exp2 do
      Digits := MulDecStr(Digits, 2);
    E10 := 0;
  end
  else
  begin
    for I := 1 to -Exp2 do
      Digits := MulDecStr(Digits, 5);
    E10 := Exp2;
  end;
end;

// First Prec digits of D, rounded (half to even on the exact remainder);
// CarryOut when 999.. rounds up to 1000...
function RoundedDigits(const D: string; const Prec: Integer; var CarryOut: Boolean): string;
var
  Kept, Dropped: string;
  I, Digit: Integer;
  RoundUp, AnyNonZeroAfter: Boolean;
begin
  CarryOut := False;
  if Length(D) <= Prec then
  begin
    Result := D + StringOfChar('0', Prec - Length(D));
    Exit;
  end;
  Kept := Copy(D, 1, Prec);
  Dropped := Copy(D, Prec + 1, MaxInt);
  RoundUp := False;
  if Dropped[1] > '5' then
    RoundUp := True
  else if Dropped[1] = '5' then
  begin
    AnyNonZeroAfter := False;
    for I := 2 to Length(Dropped) do
      if Dropped[I] <> '0' then
        AnyNonZeroAfter := True;
    RoundUp := AnyNonZeroAfter or (((Ord(Kept[Prec]) - Ord('0')) mod 2) = 1);
  end;
  if RoundUp then
  begin
    I := Prec;
    while (I >= 1) and (Kept[I] = '9') do
    begin
      Kept[I] := '0';
      Dec(I);
    end;
    if I < 1 then
    begin
      Kept := '1' + StringOfChar('0', Prec - 1);
      CarryOut := True;
    end
    else
    begin
      Digit := Ord(Kept[I]) - Ord('0') + 1;
      Kept[I] := Char(Ord('0') + Digit);
    end;
  end;
  Result := Kept;
end;

function NumberToJsString(const Value: Double): string;
var
  FS: TFormatSettings;
  Exact, Digits, Sci: string;
  V, Parsed: Double;
  Neg, CarryOut: Boolean;
  Prec, E10, K, N: Integer;
begin
  if IsNan(Value) then
    Exit('NaN');
  if IsInfinite(Value) then
  begin
    if Value < 0 then
      Exit('-Infinity');
    Exit('Infinity');
  end;
  if Value = 0 then
    Exit('0'); // covers -0: String(-0) is '0'
  Neg := Value < 0;
  V := Abs(Value);
  FS := TFormatSettings.Invariant;
  // Shortest round-trip digits: smallest precision whose correctly
  // rounded decimal parses back to the identical Double.
  ExactDecimalDigits(V, Exact, E10);
  Digits := '';
  N := Length(Exact) + E10;
  for Prec := 1 to 17 do
  begin
    Digits := RoundedDigits(Exact, Prec, CarryOut);
    if CarryOut then
    begin
      Sci := Digits[1] + 'E' + IntToStr(N);
      if TryStrToFloat(Sci, Parsed, FS) and (Parsed = V) then
      begin
        Inc(N);
        Break;
      end;
    end
    else
    begin
      if Prec = 1 then
        Sci := Digits[1] + 'E' + IntToStr(N - 1)
      else
        Sci := Digits[1] + '.' + Copy(Digits, 2, MaxInt) + 'E' + IntToStr(N - 1);
      if TryStrToFloat(Sci, Parsed, FS) and (Parsed = V) then
        Break;
    end;
    Digits := '';
  end;
  if Digits = '' then
    Digits := RoundedDigits(Exact, 17, CarryOut);
  while (Length(Digits) > 1) and (Digits[Length(Digits)] = '0') do
    Digits := Copy(Digits, 1, Length(Digits) - 1);
  K := Length(Digits);
  // N is the decimal point position: value = Digits * 10^(N-K)
  // ECMAScript Number::toString layout (radix 10).
  if (K <= N) and (N <= 21) then
    Result := Digits + StringOfChar('0', N - K)
  else if (0 < N) and (N <= 21) then
    Result := Copy(Digits, 1, N) + '.' + Copy(Digits, N + 1, MaxInt)
  else if (-6 < N) and (N <= 0) then
    Result := '0.' + StringOfChar('0', -N) + Digits
  else if K = 1 then
  begin
    if N - 1 >= 0 then
      Result := Digits + 'e+' + IntToStr(N - 1)
    else
      Result := Digits + 'e' + IntToStr(N - 1);
  end
  else
  begin
    if N - 1 >= 0 then
      Result := Digits[1] + '.' + Copy(Digits, 2, MaxInt) + 'e+' + IntToStr(N - 1)
    else
      Result := Digits[1] + '.' + Copy(Digits, 2, MaxInt) + 'e' + IntToStr(N - 1);
  end;
  if Neg then
    Result := '-' + Result;
end;

function TGpJsValue.ToJsString: string;
begin
  case Kind of
    gpJsValueUndefined:
      Result := 'undefined';
    gpJsValueNull:
      Result := 'null';
    gpJsValueBoolean:
      if BooleanValue then
        Result := 'true'
      else
        Result := 'false';
    gpJsValueNumber:
      Result := NumberToJsString(Number);
    gpJsValueString:
      Result := StringValue;
    gpJsValueObject:
      Result := '[object Object]';
  else
    Result := 'undefined';
  end;
end;

end.
