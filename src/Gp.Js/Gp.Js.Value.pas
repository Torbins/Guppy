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

function JsStringToNumber(const Source: string): Double;
var
  S, Prefix: string;
  FS: TFormatSettings;
  N: Integer;
begin
  S := Trim(Source);
  if S = '' then
    Exit(0);
  if S = 'NaN' then
    Exit(Double.NaN);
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

function NumberToJsString(const Value: Double): string;
var
  FS: TFormatSettings;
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
    Exit('0');
  if (Abs(Value) < 1.0e21) and (Value = Trunc(Value)) then
    Exit(IntToStr(Trunc(Value)));
  FS := TFormatSettings.Invariant;
  Result := FloatToStrF(Value, ffGeneral, 15, 0, FS);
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
