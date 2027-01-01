{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

unit Gp.Types;

{$ALIGN 8}
{$MINENUMSIZE 4}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

interface

uses
  System.SysUtils, System.Math, System.Types;

type
  TGpIntegerHelper = record helper for Integer
  public
    function Clamp(const AMin, AMax: Integer): Integer; inline;
    function IsOdd: Boolean; inline;
    function IsEven: Boolean; inline;
  end;

  TGpDoubleHelper = record helper for Double
  public
    function Clamp(const AMin, AMax: Double): Double; inline;
    function IsNaN: Boolean; inline;
    function IsInfinite: Boolean; inline;
    function IsFinite: Boolean; inline;
  end;

  TGpBooleanHelper = record helper for Boolean
  public
    function ToInteger: Integer; inline;
    function ToStringInvariant: string; inline;
  end;

  TGpPointerHelper = record helper for Pointer
  public
    function IsNil: Boolean; inline;
    function IsAssigned: Boolean; inline;
  end;

  TGpGuidHelper = record helper for TGUID
  public
    function ToStringNoBraces: string; inline;
    function IsEmptyGuid: Boolean; inline;
  end;

  TGpTBytesHelper = record helper for TBytes
  public
    function IsEmpty: Boolean; inline;
    function Length: Integer; inline;
    function ToHex: string;
  end;

  TGpSize = record
    Width: Integer;
    Height: Integer;
    class function Create(const AWidth, AHeight: Integer): TGpSize; static; inline;
    class operator Add(const ALeft, ARight: TGpSize): TGpSize; inline;
    class operator Subtract(const ALeft, ARight: TGpSize): TGpSize; inline;
    class operator Multiply(const ALeft: TGpSize; const ARight: Integer): TGpSize; inline;
    class operator Divide(const ALeft: TGpSize; const ARight: Integer): TGpSize; inline;
    class operator Equal(const ALeft, ARight: TGpSize): Boolean; inline;
    class operator NotEqual(const ALeft, ARight: TGpSize): Boolean; inline;
    function IsEmpty: Boolean; inline;
  end;

  TGpPoint = record
    X: Integer;
    Y: Integer;
    class function Create(const AX, AY: Integer): TGpPoint; static; inline;
    class operator Add(const ALeft, ARight: TGpPoint): TGpPoint; inline;
    class operator Subtract(const ALeft, ARight: TGpPoint): TGpPoint; inline;
    class operator Equal(const ALeft, ARight: TGpPoint): Boolean; inline;
    class operator NotEqual(const ALeft, ARight: TGpPoint): Boolean; inline;
  end;

  TGpRect = record
    Left: Integer;
    Top: Integer;
    Width: Integer;
    Height: Integer;
    class function Create(const ALeft, ATop, AWidth, AHeight: Integer): TGpRect; static; inline;
    class operator Equal(const ALeft, ARight: TGpRect): Boolean; inline;
    class operator NotEqual(const ALeft, ARight: TGpRect): Boolean; inline;
    function Right: Integer; inline;
    function Bottom: Integer; inline;
    function IsEmpty: Boolean; inline;
    function Contains(const AX, AY: Integer): Boolean; inline;
    function Offset(const ADX, ADY: Integer): TGpRect; inline;
    function Inflate(const ADX, ADY: Integer): TGpRect; inline;
  end;

  { Double-precision point. }
  { CSS length unit. }
  TGpLengthUnit = (
    gpLenPx, gpLenEm, gpLenRem, gpLenPercent,
    gpLenVw, gpLenVh, gpLenVmin, gpLenVmax,
    gpLenPt, gpLenPc, gpLenIn, gpLenCm, gpLenMm, gpLenQ,
    gpLenCh, gpLenEx, gpLenNumber, gpLenAuto, gpLenUnknown
  );

  { Typed length: numeric value + unit (CSS); class operators. }
  TGpLength = record
    Value: Double;
    LengthUnit: TGpLengthUnit;
    class function Create(const AValue: Double; const AUnit: TGpLengthUnit): TGpLength; static; inline;
    class function Px(const AValue: Double): TGpLength; static; inline;
    class function Em(const AValue: Double): TGpLength; static; inline;
    class function Rem(const AValue: Double): TGpLength; static; inline;
    class function Percent(const AValue: Double): TGpLength; static; inline;
    class function Number(const AValue: Double): TGpLength; static; inline;
    class function Auto: TGpLength; static; inline;
    class function Zero: TGpLength; static; inline;
    class operator Add(const ALeft, ARight: TGpLength): TGpLength; inline;
    class operator Subtract(const ALeft, ARight: TGpLength): TGpLength; inline;
    class operator Multiply(const ALeft: TGpLength; const ARight: Double): TGpLength; inline;
    class operator Divide(const ALeft: TGpLength; const ARight: Double): TGpLength; inline;
    class operator Negative(const AValue: TGpLength): TGpLength; inline;
    class operator Equal(const ALeft, ARight: TGpLength): Boolean; inline;
    class operator NotEqual(const ALeft, ARight: TGpLength): Boolean; inline;
    function IsZero: Boolean; inline;
    function IsAuto: Boolean; inline;
    function IsAbsolute: Boolean; inline;   // px + absolute physical units
    function IsRelative: Boolean; inline;   // em/rem/%/vw/vh/...
  end;

  TGpPointF = record
    X: Double;
    Y: Double;
    class function Create(const AX, AY: Double): TGpPointF; static; inline;
    class operator Add(const ALeft, ARight: TGpPointF): TGpPointF; inline;
    class operator Subtract(const ALeft, ARight: TGpPointF): TGpPointF; inline;
    class operator Equal(const ALeft, ARight: TGpPointF): Boolean; inline;
    class operator NotEqual(const ALeft, ARight: TGpPointF): Boolean; inline;
  end;

  { 2D affine matrix. Points transform as:
      x' = A*x + C*y + E
      y' = B*x + D*y + F }
  TGpMatrix = record
    A, B, C, D, E, F: Double;
    class function Create(const AA, AB, AC, AD, AE, AF: Double): TGpMatrix; static; inline;
    class function Identity: TGpMatrix; static; inline;
    class function Translation(const ADX, ADY: Double): TGpMatrix; static; inline;
    class function Scaling(const ASX, ASY: Double): TGpMatrix; overload; static; inline;
    class function Scaling(const AScale: Double): TGpMatrix; overload; static; inline;
    class function Rotation(const AAngleRadians: Double): TGpMatrix; static; inline;
    class operator Multiply(const ALeft, ARight: TGpMatrix): TGpMatrix; inline;
    class operator Equal(const ALeft, ARight: TGpMatrix): Boolean; inline;
    class operator NotEqual(const ALeft, ARight: TGpMatrix): Boolean; inline;
    function TransformPoint(const APoint: TGpPointF): TGpPointF; inline;
    function TransformVector(const AVector: TGpPointF): TGpPointF; inline;
    function TryInverse(out AInverse: TGpMatrix): Boolean;
    function IsIdentity: Boolean; inline;
  end;

  { Double-precision rectangle (Left/Top origin + Width/Height). }
  TGpRectF = record
    Left: Double;
    Top: Double;
    Width: Double;
    Height: Double;
    class function Create(const ALeft, ATop, AWidth, AHeight: Double): TGpRectF; static; inline;
    class operator Equal(const ALeft, ARight: TGpRectF): Boolean; inline;
    class operator NotEqual(const ALeft, ARight: TGpRectF): Boolean; inline;
    function Right: Double; inline;
    function Bottom: Double; inline;
    function IsEmpty: Boolean; inline;
    function Contains(const AX, AY: Double): Boolean; inline;
    function ContainsPoint(const APoint: TGpPointF): Boolean; inline;
    function Offset(const ADX, ADY: Double): TGpRectF; inline;
    function Inflate(const ADX, ADY: Double): TGpRectF; inline;
    function Intersect(const AOther: TGpRectF): TGpRectF;
    function Union(const AOther: TGpRectF): TGpRectF;
    function TransformBounds(const AMatrix: TGpMatrix): TGpRectF;
  end;

  { Double-precision insets (Left/Top/Right/Bottom spacing). }
  TGpInsets = record
    Left: Double;
    Top: Double;
    Right: Double;
    Bottom: Double;
    class function Create(const ALeft, ATop, ARight, ABottom: Double): TGpInsets; static; inline;
    class function CreateSymmetric(const AHorizontal, AVertical: Double): TGpInsets; static; inline;
    class function CreateAll(const AAll: Double): TGpInsets; static; inline;
    class operator Equal(const ALeft, ARight: TGpInsets): Boolean; inline;
    class operator NotEqual(const ALeft, ARight: TGpInsets): Boolean; inline;
    function IsEmpty: Boolean; inline;
  end;

  TGpPremulPixel = array[0..3] of Single; // sRGB components and alpha in [0,1]

  TGpRgba = record
    R: Byte;
    G: Byte;
    B: Byte;
    A: Byte;
    class function Create(const AR, AG, AB: Byte; const AA: Byte = 255): TGpRgba; static; inline;
    class function FromRgb(const AR, AG, AB: Byte): TGpRgba; static; inline;
    class function FromPremul(const AValue: TGpPremulPixel): TGpRgba; static;
    function ToPremul: TGpPremulPixel; inline;
    class operator Equal(const ALeft, ARight: TGpRgba): Boolean; inline;
    class operator NotEqual(const ALeft, ARight: TGpRgba): Boolean; inline;
    class operator Implicit(const AValue: Cardinal): TGpRgba; inline;
    class operator Implicit(const AValue: TGpRgba): Cardinal; inline;
    function ToCardinal: Cardinal; inline;
  end;

function GpStringIsEmptyOrWhitespace(const S: string): Boolean; inline;
function GpStringOrDefault(const S, ADefault: string): string; inline;

implementation

function TGpIntegerHelper.Clamp(const AMin, AMax: Integer): Integer;
begin
  Result := EnsureRange(Self, AMin, AMax);
end;

function TGpIntegerHelper.IsOdd: Boolean;
begin
  Result := Odd(Self);
end;

function TGpIntegerHelper.IsEven: Boolean;
begin
  Result := not Odd(Self);
end;

function TGpDoubleHelper.Clamp(const AMin, AMax: Double): Double;
begin
  Result := EnsureRange(Self, AMin, AMax);
end;

function TGpDoubleHelper.IsNaN: Boolean;
begin
  Result := System.Math.IsNaN(Self);
end;

function TGpDoubleHelper.IsInfinite: Boolean;
begin
  Result := System.Math.IsInfinite(Self);
end;

function TGpDoubleHelper.IsFinite: Boolean;
begin
  Result := not (System.Math.IsNaN(Self) or System.Math.IsInfinite(Self));
end;

function TGpBooleanHelper.ToInteger: Integer;
begin
  if Self then
    Result := 1
  else
    Result := 0;
end;

function TGpBooleanHelper.ToStringInvariant: string;
begin
  if Self then
    Result := 'true'
  else
    Result := 'false';
end;

function TGpPointerHelper.IsNil: Boolean;
begin
  Result := Self = nil;
end;

function TGpPointerHelper.IsAssigned: Boolean;
begin
  Result := Self <> nil;
end;

function TGpGuidHelper.ToStringNoBraces: string;
begin
  Result := GUIDToString(Self);
  if (Length(Result) >= 2) and (Result[1] = '{') and (Result[Length(Result)] = '}') then
    Result := Copy(Result, 2, Length(Result) - 2);
end;

function TGpGuidHelper.IsEmptyGuid: Boolean;
begin
  Result := IsEqualGUID(Self, TGUID.Empty);
end;

function TGpTBytesHelper.IsEmpty: Boolean;
begin
  Result := System.Length(Self) = 0;
end;

function TGpTBytesHelper.Length: Integer;
begin
  Result := System.Length(Self);
end;

function TGpTBytesHelper.ToHex: string;
const
  Hex: array[0..15] of Char = ('0', '1', '2', '3', '4', '5', '6', '7', '8', '9', 'a', 'b', 'c', 'd', 'e', 'f');
var
  I: Integer;
  B: Byte;
begin
  SetLength(Result, System.Length(Self) * 2);
  for I := 0 to System.Length(Self) - 1 do
  begin
    B := Self[I];
    Result[I * 2 + 1] := Hex[B shr 4];
    Result[I * 2 + 2] := Hex[B and $0F];
  end;
end;

function GpStringIsEmptyOrWhitespace(const S: string): Boolean;
begin
  Result := Trim(S) = '';
end;

function GpStringOrDefault(const S, ADefault: string): string;
begin
  if S = '' then
    Result := ADefault
  else
    Result := S;
end;

class function TGpSize.Create(const AWidth, AHeight: Integer): TGpSize;
begin
  Result := Default(TGpSize);
  Result.Width := AWidth;
  Result.Height := AHeight;
end;

class operator TGpSize.Add(const ALeft, ARight: TGpSize): TGpSize;
begin
  Result.Width := ALeft.Width + ARight.Width;
  Result.Height := ALeft.Height + ARight.Height;
end;

class operator TGpSize.Subtract(const ALeft, ARight: TGpSize): TGpSize;
begin
  Result.Width := ALeft.Width - ARight.Width;
  Result.Height := ALeft.Height - ARight.Height;
end;

class operator TGpSize.Multiply(const ALeft: TGpSize; const ARight: Integer): TGpSize;
begin
  Result.Width := ALeft.Width * ARight;
  Result.Height := ALeft.Height * ARight;
end;

class operator TGpSize.Divide(const ALeft: TGpSize; const ARight: Integer): TGpSize;
begin
  Result.Width := ALeft.Width div ARight;
  Result.Height := ALeft.Height div ARight;
end;

class operator TGpSize.Equal(const ALeft, ARight: TGpSize): Boolean;
begin
  Result := (ALeft.Width = ARight.Width) and (ALeft.Height = ARight.Height);
end;

class operator TGpSize.NotEqual(const ALeft, ARight: TGpSize): Boolean;
begin
  Result := not (ALeft = ARight);
end;

function TGpSize.IsEmpty: Boolean;
begin
  Result := (Width <= 0) or (Height <= 0);
end;

class function TGpPoint.Create(const AX, AY: Integer): TGpPoint;
begin
  Result := Default(TGpPoint);
  Result.X := AX;
  Result.Y := AY;
end;

class operator TGpPoint.Add(const ALeft, ARight: TGpPoint): TGpPoint;
begin
  Result.X := ALeft.X + ARight.X;
  Result.Y := ALeft.Y + ARight.Y;
end;

class operator TGpPoint.Subtract(const ALeft, ARight: TGpPoint): TGpPoint;
begin
  Result.X := ALeft.X - ARight.X;
  Result.Y := ALeft.Y - ARight.Y;
end;

class operator TGpPoint.Equal(const ALeft, ARight: TGpPoint): Boolean;
begin
  Result := (ALeft.X = ARight.X) and (ALeft.Y = ARight.Y);
end;

class operator TGpPoint.NotEqual(const ALeft, ARight: TGpPoint): Boolean;
begin
  Result := not (ALeft = ARight);
end;

class function TGpRect.Create(const ALeft, ATop, AWidth, AHeight: Integer): TGpRect;
begin
  Result := Default(TGpRect);
  Result.Left := ALeft;
  Result.Top := ATop;
  Result.Width := AWidth;
  Result.Height := AHeight;
end;

class operator TGpRect.Equal(const ALeft, ARight: TGpRect): Boolean;
begin
  Result := (ALeft.Left = ARight.Left) and (ALeft.Top = ARight.Top) and (ALeft.Width = ARight.Width) and (ALeft.Height = ARight.Height);
end;

class operator TGpRect.NotEqual(const ALeft, ARight: TGpRect): Boolean;
begin
  Result := not (ALeft = ARight);
end;

function TGpRect.Right: Integer;
begin
  Result := Left + Width;
end;

function TGpRect.Bottom: Integer;
begin
  Result := Top + Height;
end;

function TGpRect.IsEmpty: Boolean;
begin
  Result := (Width <= 0) or (Height <= 0);
end;

function TGpRect.Contains(const AX, AY: Integer): Boolean;
begin
  Result := (AX >= Left) and (AY >= Top) and (AX < Right) and (AY < Bottom);
end;

function TGpRect.Offset(const ADX, ADY: Integer): TGpRect;
begin
  Result := Self;
  Inc(Result.Left, ADX);
  Inc(Result.Top, ADY);
end;

function TGpRect.Inflate(const ADX, ADY: Integer): TGpRect;
begin
  Result := Self;
  Dec(Result.Left, ADX);
  Dec(Result.Top, ADY);
  Inc(Result.Width, ADX * 2);
  Inc(Result.Height, ADY * 2);
end;

class function TGpLength.Create(const AValue: Double; const AUnit: TGpLengthUnit): TGpLength;
begin
  Result := Default(TGpLength);
  Result.Value := AValue;
  Result.LengthUnit := AUnit;
end;

class function TGpLength.Px(const AValue: Double): TGpLength;
begin
  Result := Create(AValue, gpLenPx);
end;

class function TGpLength.Em(const AValue: Double): TGpLength;
begin
  Result := Create(AValue, gpLenEm);
end;

class function TGpLength.Rem(const AValue: Double): TGpLength;
begin
  Result := Create(AValue, gpLenRem);
end;

class function TGpLength.Percent(const AValue: Double): TGpLength;
begin
  Result := Create(AValue, gpLenPercent);
end;

class function TGpLength.Number(const AValue: Double): TGpLength;
begin
  Result := Create(AValue, gpLenNumber);
end;

class function TGpLength.Auto: TGpLength;
begin
  Result := Create(0, gpLenAuto);
end;

class function TGpLength.Zero: TGpLength;
begin
  Result := Create(0, gpLenPx);
end;

class operator TGpLength.Add(const ALeft, ARight: TGpLength): TGpLength;
begin
  if ALeft.LengthUnit <> ARight.LengthUnit then
    raise EConvertError.Create('TGpLength.Add: incompatible units');
  Result := Create(ALeft.Value + ARight.Value, ALeft.LengthUnit);
end;

class operator TGpLength.Subtract(const ALeft, ARight: TGpLength): TGpLength;
begin
  if ALeft.LengthUnit <> ARight.LengthUnit then
    raise EConvertError.Create('TGpLength.Subtract: incompatible units');
  Result := Create(ALeft.Value - ARight.Value, ALeft.LengthUnit);
end;

class operator TGpLength.Multiply(const ALeft: TGpLength; const ARight: Double): TGpLength;
begin
  Result := Create(ALeft.Value * ARight, ALeft.LengthUnit);
end;

class operator TGpLength.Divide(const ALeft: TGpLength; const ARight: Double): TGpLength;
begin
  Result := Create(ALeft.Value / ARight, ALeft.LengthUnit);
end;

class operator TGpLength.Negative(const AValue: TGpLength): TGpLength;
begin
  Result := Create(-AValue.Value, AValue.LengthUnit);
end;

class operator TGpLength.Equal(const ALeft, ARight: TGpLength): Boolean;
begin
  Result := (ALeft.LengthUnit = ARight.LengthUnit) and (ALeft.Value = ARight.Value);
end;

class operator TGpLength.NotEqual(const ALeft, ARight: TGpLength): Boolean;
begin
  Result := not (ALeft = ARight);
end;

function TGpLength.IsZero: Boolean;
begin
  Result := Value = 0;
end;

function TGpLength.IsAuto: Boolean;
begin
  Result := LengthUnit = gpLenAuto;
end;

function TGpLength.IsAbsolute: Boolean;
begin
  Result := LengthUnit in [gpLenPx, gpLenPt, gpLenPc, gpLenIn, gpLenCm, gpLenMm, gpLenQ];
end;

function TGpLength.IsRelative: Boolean;
begin
  Result := LengthUnit in [gpLenEm, gpLenRem, gpLenPercent, gpLenVw, gpLenVh,
    gpLenVmin, gpLenVmax, gpLenCh, gpLenEx, gpLenNumber];
end;

class function TGpPointF.Create(const AX, AY: Double): TGpPointF;
begin
  Result := Default(TGpPointF);
  Result.X := AX;
  Result.Y := AY;
end;

class operator TGpPointF.Add(const ALeft, ARight: TGpPointF): TGpPointF;
begin
  Result.X := ALeft.X + ARight.X;
  Result.Y := ALeft.Y + ARight.Y;
end;

class operator TGpPointF.Subtract(const ALeft, ARight: TGpPointF): TGpPointF;
begin
  Result.X := ALeft.X - ARight.X;
  Result.Y := ALeft.Y - ARight.Y;
end;

class operator TGpPointF.Equal(const ALeft, ARight: TGpPointF): Boolean;
begin
  Result := (ALeft.X = ARight.X) and (ALeft.Y = ARight.Y);
end;

class operator TGpPointF.NotEqual(const ALeft, ARight: TGpPointF): Boolean;
begin
  Result := not (ALeft = ARight);
end;

class function TGpMatrix.Create(const AA, AB, AC, AD, AE, AF: Double): TGpMatrix;
begin
  Result := Default(TGpMatrix);
  Result.A := AA;
  Result.B := AB;
  Result.C := AC;
  Result.D := AD;
  Result.E := AE;
  Result.F := AF;
end;

class function TGpMatrix.Identity: TGpMatrix;
begin
  Result := Create(1, 0, 0, 1, 0, 0);
end;

class function TGpMatrix.Translation(const ADX, ADY: Double): TGpMatrix;
begin
  Result := Create(1, 0, 0, 1, ADX, ADY);
end;

class function TGpMatrix.Scaling(const ASX, ASY: Double): TGpMatrix;
begin
  Result := Create(ASX, 0, 0, ASY, 0, 0);
end;

class function TGpMatrix.Scaling(const AScale: Double): TGpMatrix;
begin
  Result := Create(AScale, 0, 0, AScale, 0, 0);
end;

class function TGpMatrix.Rotation(const AAngleRadians: Double): TGpMatrix;
var
  CosAngle, SinAngle: Double;
begin
  CosAngle := Cos(AAngleRadians);
  SinAngle := Sin(AAngleRadians);
  Result := Create(CosAngle, SinAngle, -SinAngle, CosAngle, 0, 0);
end;

class operator TGpMatrix.Multiply(const ALeft, ARight: TGpMatrix): TGpMatrix;
begin
  Result.A := ALeft.A * ARight.A + ALeft.C * ARight.B;
  Result.B := ALeft.B * ARight.A + ALeft.D * ARight.B;
  Result.C := ALeft.A * ARight.C + ALeft.C * ARight.D;
  Result.D := ALeft.B * ARight.C + ALeft.D * ARight.D;
  Result.E := ALeft.A * ARight.E + ALeft.C * ARight.F + ALeft.E;
  Result.F := ALeft.B * ARight.E + ALeft.D * ARight.F + ALeft.F;
end;

class operator TGpMatrix.Equal(const ALeft, ARight: TGpMatrix): Boolean;
begin
  Result := (ALeft.A = ARight.A) and (ALeft.B = ARight.B) and
            (ALeft.C = ARight.C) and (ALeft.D = ARight.D) and
            (ALeft.E = ARight.E) and (ALeft.F = ARight.F);
end;

class operator TGpMatrix.NotEqual(const ALeft, ARight: TGpMatrix): Boolean;
begin
  Result := not (ALeft = ARight);
end;

function TGpMatrix.TransformPoint(const APoint: TGpPointF): TGpPointF;
begin
  Result := Default(TGpPointF);
  Result.X := A * APoint.X + C * APoint.Y + E;
  Result.Y := B * APoint.X + D * APoint.Y + F;
end;

function TGpMatrix.TransformVector(const AVector: TGpPointF): TGpPointF;
begin
  Result := Default(TGpPointF);
  Result.X := A * AVector.X + C * AVector.Y;
  Result.Y := B * AVector.X + D * AVector.Y;
end;

function TGpMatrix.TryInverse(out AInverse: TGpMatrix): Boolean;
var
  Det: Double;
  InvA, InvB, InvC, InvD: Double;
begin
  Det := A * D - B * C;
  if Det = 0 then
  begin
    AInverse := Identity;
    Result := False;
    Exit;
  end;

  InvA := D / Det;
  InvB := -B / Det;
  InvC := -C / Det;
  InvD := A / Det;
  AInverse.A := InvA;
  AInverse.B := InvB;
  AInverse.C := InvC;
  AInverse.D := InvD;
  AInverse.E := (C * F - D * E) / Det;
  AInverse.F := (B * E - A * F) / Det;
  Result := True;
end;

function TGpMatrix.IsIdentity: Boolean;
begin
  Result := Self = Identity;
end;

class function TGpRectF.Create(const ALeft, ATop, AWidth, AHeight: Double): TGpRectF;
begin
  Result := Default(TGpRectF);
  Result.Left := ALeft;
  Result.Top := ATop;
  Result.Width := AWidth;
  Result.Height := AHeight;
end;

class operator TGpRectF.Equal(const ALeft, ARight: TGpRectF): Boolean;
begin
  Result := (ALeft.Left = ARight.Left) and (ALeft.Top = ARight.Top) and
            (ALeft.Width = ARight.Width) and (ALeft.Height = ARight.Height);
end;

class operator TGpRectF.NotEqual(const ALeft, ARight: TGpRectF): Boolean;
begin
  Result := not (ALeft = ARight);
end;

function TGpRectF.Right: Double;
begin
  Result := Left + Width;
end;

function TGpRectF.Bottom: Double;
begin
  Result := Top + Height;
end;

function TGpRectF.IsEmpty: Boolean;
begin
  Result := (Width <= 0) or (Height <= 0);
end;

function TGpRectF.Contains(const AX, AY: Double): Boolean;
begin
  Result := (AX >= Left) and (AY >= Top) and (AX < Right) and (AY < Bottom);
end;

function TGpRectF.ContainsPoint(const APoint: TGpPointF): Boolean;
begin
  Result := Contains(APoint.X, APoint.Y);
end;

function TGpRectF.Offset(const ADX, ADY: Double): TGpRectF;
begin
  Result := Self;
  Result.Left := Result.Left + ADX;
  Result.Top := Result.Top + ADY;
end;

function TGpRectF.Inflate(const ADX, ADY: Double): TGpRectF;
begin
  Result := Self;
  Result.Left := Result.Left - ADX;
  Result.Top := Result.Top - ADY;
  Result.Width := Result.Width + ADX * 2;
  Result.Height := Result.Height + ADY * 2;
end;

function TGpRectF.Intersect(const AOther: TGpRectF): TGpRectF;
begin
  var X := Max(Left, AOther.Left);
  var Y := Max(Top, AOther.Top);
  Result := Create(X, Y, Max(0, Min(Right, AOther.Right) - X),
    Max(0, Min(Bottom, AOther.Bottom) - Y));
end;

function TGpRectF.Union(const AOther: TGpRectF): TGpRectF;
begin
  if IsEmpty then
    Exit(AOther);
  if AOther.IsEmpty then
    Exit(Self);
  var X := Min(Left, AOther.Left);
  var Y := Min(Top, AOther.Top);
  Result := Create(X, Y, Max(Right, AOther.Right) - X, Max(Bottom, AOther.Bottom) - Y);
end;

function TGpRectF.TransformBounds(const AMatrix: TGpMatrix): TGpRectF;
begin
  if IsEmpty then
    Exit(Default(TGpRectF));
  var P := AMatrix.TransformPoint(TGpPointF.Create(Left, Top));
  var X := P.X + AMatrix.A * Width;
  var Y := P.Y + AMatrix.B * Width;
  var DX := AMatrix.C * Height;
  var DY := AMatrix.D * Height;
  Result := Create(Min(P.X, X) + Min(0, DX), Min(P.Y, Y) + Min(0, DY),
    Abs(AMatrix.A * Width) + Abs(DX), Abs(AMatrix.B * Width) + Abs(DY));
end;

class function TGpInsets.Create(const ALeft, ATop, ARight, ABottom: Double): TGpInsets;
begin
  Result := Default(TGpInsets);
  Result.Left := ALeft;
  Result.Top := ATop;
  Result.Right := ARight;
  Result.Bottom := ABottom;
end;

class function TGpInsets.CreateSymmetric(const AHorizontal, AVertical: Double): TGpInsets;
begin
  Result := Create(AHorizontal, AVertical, AHorizontal, AVertical);
end;

class function TGpInsets.CreateAll(const AAll: Double): TGpInsets;
begin
  Result := Create(AAll, AAll, AAll, AAll);
end;

class operator TGpInsets.Equal(const ALeft, ARight: TGpInsets): Boolean;
begin
  Result := (ALeft.Left = ARight.Left) and (ALeft.Top = ARight.Top) and
            (ALeft.Right = ARight.Right) and (ALeft.Bottom = ARight.Bottom);
end;

class operator TGpInsets.NotEqual(const ALeft, ARight: TGpInsets): Boolean;
begin
  Result := not (ALeft = ARight);
end;

function TGpInsets.IsEmpty: Boolean;
begin
  Result := (Left = 0) and (Top = 0) and (Right = 0) and (Bottom = 0);
end;

class function TGpRgba.Create(const AR, AG, AB: Byte; const AA: Byte): TGpRgba;
begin
  Result := Default(TGpRgba);
  Result.R := AR;
  Result.G := AG;
  Result.B := AB;
  Result.A := AA;
end;

class function TGpRgba.FromRgb(const AR, AG, AB: Byte): TGpRgba;
begin
  Result := Create(AR, AG, AB, 255);
end;

class function TGpRgba.FromPremul(const AValue: TGpPremulPixel): TGpRgba;
begin
  var Alpha := AValue[3];
  if Alpha <= 0 then Exit(Default(TGpRgba));
  Result := Create(Round(255 * EnsureRange(AValue[0] / Alpha, 0.0, 1.0)),
    Round(255 * EnsureRange(AValue[1] / Alpha, 0.0, 1.0)),
    Round(255 * EnsureRange(AValue[2] / Alpha, 0.0, 1.0)),
    Round(255 * EnsureRange(Alpha, 0.0, 1.0)));
end;

function TGpRgba.ToPremul: TGpPremulPixel;
begin
  Result[3] := A / 255;
  Result[0] := R / 255 * Result[3];
  Result[1] := G / 255 * Result[3];
  Result[2] := B / 255 * Result[3];
end;

class operator TGpRgba.Equal(const ALeft, ARight: TGpRgba): Boolean;
begin
  Result := (ALeft.R = ARight.R) and (ALeft.G = ARight.G) and (ALeft.B = ARight.B) and (ALeft.A = ARight.A);
end;

class operator TGpRgba.NotEqual(const ALeft, ARight: TGpRgba): Boolean;
begin
  Result := not (ALeft = ARight);
end;

class operator TGpRgba.Implicit(const AValue: Cardinal): TGpRgba;
begin
  Result.R := Byte(AValue shr 24);
  Result.G := Byte(AValue shr 16);
  Result.B := Byte(AValue shr 8);
  Result.A := Byte(AValue);
end;

class operator TGpRgba.Implicit(const AValue: TGpRgba): Cardinal;
begin
  Result := AValue.ToCardinal;
end;

function TGpRgba.ToCardinal: Cardinal;
begin
  Result := (Cardinal(R) shl 24) or (Cardinal(G) shl 16) or (Cardinal(B) shl 8) or Cardinal(A);
end;

end.
