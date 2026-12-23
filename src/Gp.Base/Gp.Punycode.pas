{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

unit Gp.Punycode;

{$ALIGN 8}
{$MINENUMSIZE 4}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

interface

uses
  System.SysUtils;

type
  TGpPunycodeError = (ppeNone, ppeOverflow, ppeInvalidInput);

  { Punycode encoding (RFC 3492). Encodes a sequence of Unicode code points
    into an ASCII string. Output does not include the "xn--" ACE prefix. }
  function PunycodeEncode(const ACodePoints: TArray<Cardinal>;
    out AError: TGpPunycodeError): string;

  { Punycode decoding (RFC 3492). Decodes an ASCII punycode string into
    Unicode code points. }
  function PunycodeDecode(const APunycode: string;
    out ACodePoints: TArray<Cardinal>): TGpPunycodeError;

implementation

const
  BASE: UInt32 = 36;
  T_MIN: UInt32 = 1;
  T_MAX: UInt32 = 26;
  SKEW: UInt32 = 38;
  DAMP: UInt32 = 700;
  INITIAL_BIAS: UInt32 = 72;
  INITIAL_N: UInt32 = $80;

function Adapt(const Delta: UInt32; const NumPoints: UInt32;
  const FirstTime: Boolean): UInt32;
var
  Delta2: UInt32;
  K: UInt32;
begin
  Delta2 := Delta;
  if FirstTime then
    Delta2 := Delta2 div DAMP
  else
    Delta2 := Delta2 div 2;
  Delta2 := Delta2 + (Delta2 div NumPoints);
  K := 0;
  while Delta2 > ((BASE - T_MIN) * T_MAX) div 2 do
  begin
    Delta2 := Delta2 div (BASE - T_MIN);
    Inc(K, BASE);
  end;
  Result := K + (((BASE - T_MIN + 1) * Delta2) div (Delta2 + SKEW));
end;

function DigitToValue(const D: Char): UInt32;
begin
  case D of
    'a'..'z': Result := Ord(D) - Ord('a');
    '0'..'9': Result := Ord(D) - Ord('0') + 26;
    else Result := $FFFFFFFF;
  end;
end;

function ValueToDigit(const V: UInt32): Char;
begin
  if V < 26 then
    Result := Char(Ord('a') + V)
  else
    Result := Char(Ord('0') + V - 26);
end;

function PunycodeEncode(const ACodePoints: TArray<Cardinal>;
  out AError: TGpPunycodeError): string;
var
  InputLength, BasicLength, Processed: UInt32;
  CodePoint, MinCodePoint, Delta, Bias: UInt32;
  C: Cardinal;
  I, OutLen: Integer;
  Output: TArray<Char>;
  Q, K, T, Value: UInt32;
begin
  AError := ppeNone;
  Output := nil;
  OutLen := 0;

  InputLength := UInt32(Length(ACodePoints));
  BasicLength := 0;

  { Copy basic (ASCII) code points to output. }
  for C in ACodePoints do
  begin
    if C <= $7F then
    begin
      Inc(OutLen);
      SetLength(Output, OutLen);
      Output[OutLen - 1] := Char(C);
      Inc(BasicLength);
    end;
  end;

  Processed := BasicLength;

  if BasicLength > 0 then
  begin
    Inc(OutLen);
    SetLength(Output, OutLen);
    Output[OutLen - 1] := '-';
  end;

  CodePoint := INITIAL_N;
  Delta := 0;
  Bias := INITIAL_BIAS;

  while Processed < InputLength do
  begin
    { Find the smallest code point >= CodePoint. }
    MinCodePoint := $FFFFFFFF;
    for C in ACodePoints do
    begin
      if (C >= CodePoint) and (C < MinCodePoint) then
        MinCodePoint := C;
    end;

    Delta := Delta + ((MinCodePoint - CodePoint) * (Processed + 1));
    CodePoint := MinCodePoint;

    for C in ACodePoints do
    begin
      if C < CodePoint then
        Inc(Delta);
      if C = CodePoint then
      begin
        { Represent Delta as a generalized variable-length integer. }
        Q := Delta;
        K := BASE;
        while True do
        begin
          if K <= Bias then
            T := T_MIN
          else if K >= Bias + T_MAX then
            T := T_MAX
          else
            T := K - Bias;
          if Q < T then
            Break;
          Value := T + ((Q - T) mod (BASE - T));
          Inc(OutLen);
          SetLength(Output, OutLen);
          Output[OutLen - 1] := ValueToDigit(Value);
          Q := (Q - T) div (BASE - T);
          Inc(K, BASE);
        end;
        Inc(OutLen);
        SetLength(Output, OutLen);
        Output[OutLen - 1] := ValueToDigit(Q);
        Bias := Adapt(Delta, Processed + 1, Processed = BasicLength);
        Delta := 0;
        Inc(Processed);
      end;
    end;
    Inc(Delta);
    Inc(CodePoint);
  end;

  SetLength(Result, OutLen);
  for I := 0 to OutLen - 1 do
    Result[I + 1] := Output[I];
end;

function PunycodeDecode(const APunycode: string;
  out ACodePoints: TArray<Cardinal>): TGpPunycodeError;
var
  InputLength, Pos: Integer;
  OutLen: Integer;
  Output: TArray<Cardinal>;
  CodePoint, Bias: UInt32;
  I: Integer;
  Delta: UInt32;
  Weight: UInt32;
  K: UInt32;
  Digit: UInt32;
  T: UInt32;
  OldDelta: UInt32;
begin
  ACodePoints := nil;
  Result := ppeNone;

  InputLength := Length(APunycode);
  Pos := 1;
  OutLen := 0;
  Delta := 0;

  { Copy all code points before the last delimiter (the basic code points). }
  while Pos <= InputLength do
  begin
    if APunycode[Pos] = '-' then
      Break;
    if Ord(APunycode[Pos]) > $7F then
    begin
      Result := ppeInvalidInput;
      Exit;
    end;
    Inc(OutLen);
    SetLength(Output, OutLen);
    Output[OutLen - 1] := Ord(APunycode[Pos]);
    Inc(Pos);
  end;

  CodePoint := INITIAL_N;
  Bias := INITIAL_BIAS;

  if Pos > 1 then
    Inc(Pos);  { Skip the delimiter. }

  while Pos <= InputLength do
  begin
    OldDelta := Delta;
    Weight := 1;
    K := BASE;
    while True do
    begin
      if Pos > InputLength then
      begin
        Result := ppeInvalidInput;
        Exit;
      end;
      Digit := DigitToValue(APunycode[Pos]);
      if Digit = $FFFFFFFF then
      begin
        Result := ppeInvalidInput;
        Exit;
      end;
      Delta := Delta + (Digit * Weight);
      if K <= Bias then
        T := T_MIN
      else if K >= Bias + T_MAX then
        T := T_MAX
      else
        T := K - Bias;
      if Digit < T then
        Break;
      Weight := Weight * (BASE - T);
      Inc(K, BASE);
      Inc(Pos);
    end;

    Bias := Adapt(Delta - OldDelta, OutLen + 1, OldDelta = 0);
    CodePoint := CodePoint + (Delta div (UInt32(OutLen) + 1));
    Delta := Delta mod (UInt32(OutLen) + 1);

    { Insert CodePoint at position Delta in the output. }
    if Integer(Delta) > OutLen then
    begin
      Result := ppeInvalidInput;
      Exit;
    end;

    Inc(OutLen);
    SetLength(Output, OutLen);
    for I := OutLen - 1 downto Integer(Delta) + 1 do
      Output[I] := Output[I - 1];
    Output[Integer(Delta)] := CodePoint;
    Inc(Pos);
    Inc(Delta);
  end;

  ACodePoints := Output;
end;

end.