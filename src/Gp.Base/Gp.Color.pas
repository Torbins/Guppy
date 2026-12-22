{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

unit Gp.Color;

{$ALIGN 8}
{$MINENUMSIZE 4}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

interface

uses
  System.SysUtils, System.Math,
  Gp.Types;

type
  { One CSS named-color keyword (table generated into GpColorKeywords.inc). }
  TGpCssColorKeyword = record
    Name: string;
    R: Byte;
    G: Byte;
    B: Byte;
  end;

  { sRGB color + alpha; components 0..1. }
  TGpColor = record
    R: Double;
    G: Double;
    B: Double;
    A: Double;
    class function Create(const AR, AG, AB: Double; const AA: Double = 1.0): TGpColor; static; inline;
    class function FromRgba8(const AR, AG, AB: Byte; const AA: Byte = 255): TGpColor; static; inline;
    class function Transparent: TGpColor; static; inline;
    class function Black: TGpColor; static; inline;
    class function White: TGpColor; static; inline;
    class operator Equal(const ALeft, ARight: TGpColor): Boolean; inline;
    class operator NotEqual(const ALeft, ARight: TGpColor): Boolean; inline;
    { Parse CSS Color 4 syntaxes: named keywords, #rgb/#rgba/#rrggbb/#rrggbbaa,
      rgb()/rgba() legacy+modern, hsl()/hsla(), hwb(), lab()/lch()/oklab()/
      oklch(), color(srgb|srgb-linear|display-p3 ...), transparent.
      currentcolor and relative colors are not resolved here (False). }
    class function TryParseCssColor(const AValue: string; out AColor: TGpColor): Boolean; static;
    { Same, output byte TGpRgba (moved out of Gp.RendererSoft). }
    class function TryParseCssColorRgba(const AValue: string; out AColor: TGpRgba): Boolean; static;
    { Convert to byte TGpRgba (clamped 0..255). }
    function ToRgba: TGpRgba;
    { Serialize: rgb(r,g,b) when opaque, else rgba(r,g,b,a). }
    function ToCssString: string;
    function IsTransparent: Boolean; inline;
  end;

implementation

class function TGpColor.Create(const AR, AG, AB: Double; const AA: Double): TGpColor;
begin
  Result := Default(TGpColor);
  Result.R := AR;
  Result.G := AG;
  Result.B := AB;
  Result.A := AA;
end;

class function TGpColor.FromRgba8(const AR, AG, AB: Byte; const AA: Byte): TGpColor;
begin
  Result := Create(AR / 255.0, AG / 255.0, AB / 255.0, AA / 255.0);
end;

class function TGpColor.Transparent: TGpColor;
begin
  Result := Create(0, 0, 0, 0);
end;

class function TGpColor.Black: TGpColor;
begin
  Result := Create(0, 0, 0, 1);
end;

class function TGpColor.White: TGpColor;
begin
  Result := Create(1, 1, 1, 1);
end;

class operator TGpColor.Equal(const ALeft, ARight: TGpColor): Boolean;
begin
  Result := (ALeft.R = ARight.R) and (ALeft.G = ARight.G) and
            (ALeft.B = ARight.B) and (ALeft.A = ARight.A);
end;

class operator TGpColor.NotEqual(const ALeft, ARight: TGpColor): Boolean;
begin
  Result := not (ALeft = ARight);
end;

function TGpColor.IsTransparent: Boolean;
begin
  Result := A = 0;
end;

function TGpColor.ToRgba: TGpRgba;
  function Clamp255(V: Double): Byte;
  begin
    if V < 0 then Result := 0
    else if V > 1 then Result := 255
    else Result := Byte(Round(V * 255));
  end;
begin
  Result := TGpRgba.Create(Clamp255(R), Clamp255(G), Clamp255(B), Clamp255(A));
end;

function TGpColor.ToCssString: string;
  function B255(V: Double): Integer;
  begin
    if V < 0 then Result := 0
    else if V > 1 then Result := 255
    else Result := Round(V * 255);
  end;
begin
  if A >= 1.0 then
    Result := 'rgb(' + IntToStr(B255(R)) + ',' + IntToStr(B255(G)) + ',' + IntToStr(B255(B)) + ')'
  else
    Result := 'rgba(' + IntToStr(B255(R)) + ',' + IntToStr(B255(G)) + ',' + IntToStr(B255(B)) +
      ',' + FloatToStr(A, TFormatSettings.Invariant) + ')';
end;

function AsciiLowerLocal(const S: string): string;
var
  I: Integer;
begin
  Result := S;
  for I := 1 to Length(Result) do
    if (Result[I] >= 'A') and (Result[I] <= 'Z') then
      Result[I] := Char(Ord(Result[I]) + 32);
end;

function ClampByte(V: Integer): Byte;
begin
  if V < 0 then Result := 0
  else if V > 255 then Result := 255
  else Result := V;
end;

function HexNibble(C: Char; out V: Integer): Boolean;
begin
  Result := True;
  if (C >= '0') and (C <= '9') then V := Ord(C) - Ord('0')
  else if (C >= 'a') and (C <= 'f') then V := Ord(C) - Ord('a') + 10
  else if (C >= 'A') and (C <= 'F') then V := Ord(C) - Ord('A') + 10
  else begin V := 0; Result := False; end;
end;

function HexByte(const S: string; Index: Integer; out V: Integer): Boolean;
var
  Hi, Lo: Integer;
begin
  Result := HexNibble(S[Index], Hi) and HexNibble(S[Index + 1], Lo);
  V := Hi * 16 + Lo;
end;

function SplitCsv(const S: string): TArray<string>;
var
  Start, I, Count: Integer;
begin
  SetLength(Result, 0);
  Count := 0;
  Start := 1;
  for I := 1 to Length(S) + 1 do
  begin
    if (I > Length(S)) or (S[I] = ',') then
    begin
      SetLength(Result, Count + 1);
      Result[Count] := Copy(S, Start, I - Start);
      Inc(Count);
      Start := I + 1;
    end;
  end;
end;

class function TGpColor.TryParseCssColor(const AValue: string; out AColor: TGpColor): Boolean;
var
  Rgba: TGpRgba;
begin
  Result := TryParseCssColorRgba(AValue, Rgba);
  if Result then
    AColor := TGpColor.Create(Rgba.R / 255.0, Rgba.G / 255.0, Rgba.B / 255.0, Rgba.A / 255.0)
  else
    AColor := TGpColor.Transparent;
end;

{ generated CSS named-color keyword table (147 entries) }
{$I GpColorKeywords.inc}

function Clamp01(const V: Double): Double;
begin
  if V < 0 then Result := 0
  else if V > 1 then Result := 1
  else Result := V;
end;

function ClampByteD(const V: Double): Byte;
begin
  Result := Byte(Round(Clamp01(V) * 255));
end;

function TryCssFloat(const ATok: string; out AValue: Double): Boolean;
var
  Fmt: TFormatSettings;
begin
  Fmt := TFormatSettings.Create;
  Fmt.DecimalSeparator := '.';
  Fmt.ThousandSeparator := #0;
  Result := TryStrToFloat(Trim(ATok), AValue, Fmt);
end;

// 'none' counts as 0 in modern color syntaxes.
function ParseColorNumber(const ATok: string; out AValue: Double): Boolean;
begin
  if AsciiLowerLocal(Trim(ATok)) = 'none' then
  begin
    AValue := 0;
    Exit(True);
  end;
  Result := TryCssFloat(ATok, AValue);
end;

function ParsePercentValue(const ATok: string; out AValue: Double): Boolean;
var
  T: string;
begin
  // returns the numeric percent value (50% -> 50); plain numbers pass through
  T := Trim(ATok);
  if AsciiLowerLocal(T) = 'none' then
  begin
    AValue := 0;
    Exit(True);
  end;
  if (Length(T) > 0) and (T[High(T)] = '%') then
    T := Copy(T, 1, Length(T) - 1);
  Result := TryCssFloat(T, AValue);
end;

function ParseRgbChannel(const ATok: string; out AByte: Byte): Boolean;
var
  T: string;
  V: Double;
begin
  Result := False;
  AByte := 0;
  T := Trim(ATok);
  if AsciiLowerLocal(T) = 'none' then
  begin
    AByte := 0;
    Exit(True);
  end;
  if (Length(T) > 0) and (T[High(T)] = '%') then
  begin
    if not TryCssFloat(Copy(T, 1, Length(T) - 1), V) then
      Exit;
    AByte := ClampByteD(V / 100);
    Exit(True);
  end;
  if not TryCssFloat(T, V) then
    Exit;
  AByte := ClampByteD(V / 255);
  Result := True;
end;

function ParseAlphaValue(const ATok: string; out AAlpha: Byte): Boolean;
var
  T: string;
  V: Double;
begin
  Result := False;
  AAlpha := 255;
  T := Trim(ATok);
  if AsciiLowerLocal(T) = 'none' then
  begin
    AAlpha := 0;
    Exit(True);
  end;
  if (Length(T) > 0) and (T[High(T)] = '%') then
  begin
    if not TryCssFloat(Copy(T, 1, Length(T) - 1), V) then
      Exit;
    AAlpha := ClampByteD(V / 100);
    Exit(True);
  end;
  if not TryCssFloat(T, V) then
    Exit;
  AAlpha := ClampByteD(V);
  Result := True;
end;

function ParseHueDegrees(const ATok: string; out ADegrees: Double): Boolean;
var
  T, L: string;
  V: Double;
begin
  Result := False;
  ADegrees := 0;
  T := Trim(ATok);
  L := AsciiLowerLocal(T);
  if L = 'none' then
    Exit(True);
  if Copy(L, Length(L) - 2, 3) = 'deg' then
  begin
    if not TryCssFloat(Copy(T, 1, Length(T) - 3), V) then Exit;
    ADegrees := V;
  end
  else if Copy(L, Length(L) - 3, 4) = 'grad' then
  begin
    if not TryCssFloat(Copy(T, 1, Length(T) - 4), V) then Exit;
    ADegrees := V * 0.9;
  end
  else if Copy(L, Length(L) - 3, 4) = 'turn' then
  begin
    if not TryCssFloat(Copy(T, 1, Length(T) - 4), V) then Exit;
    ADegrees := V * 360;
  end
  else if Copy(L, Length(L) - 2, 3) = 'rad' then
  begin
    if not TryCssFloat(Copy(T, 1, Length(T) - 3), V) then Exit;
    ADegrees := V * 180 / Pi;
  end
  else if not TryCssFloat(T, V) then
    Exit
  else
    ADegrees := V;
  ADegrees := ADegrees - Floor(ADegrees / 360) * 360;
  Result := True;
end;

// Splits a color function's argument text into channel tokens plus
// optional alpha (legacy commas or modern space/slash syntax).
function SplitColorArgs(const AInner: string; out AParts: TArray<string>; out AAlpha: string; out AHasAlpha: Boolean): Boolean;
var
  S, T: string;
  I, SlashPos: Integer;
  Tokens: TArray<string>;
begin
  Result := False;
  AParts := nil;
  AAlpha := '';
  AHasAlpha := False;
  S := AInner;
  if Pos(',', S) > 0 then
  begin
    AParts := SplitCsv(S);
    if Length(AParts) = 4 then
    begin
      AAlpha := Trim(AParts[3]);
      AHasAlpha := True;
      SetLength(AParts, 3);
    end;
    Exit(Length(AParts) = 3);
  end;
  // modern: space-separated, optional "/ alpha"
  SlashPos := Pos('/', S);
  if SlashPos > 0 then
  begin
    AAlpha := Trim(Copy(S, SlashPos + 1, MaxInt));
    if (AAlpha = '') or (Pos('/', AAlpha) > 0) or (Pos(' ', Trim(AAlpha)) > 0) then
      Exit(False);
    AHasAlpha := True;
    S := Copy(S, 1, SlashPos - 1);
  end;
  T := Trim(StringReplace(S, #9, ' ', [rfReplaceAll]));
  while Pos('  ', T) > 0 do
    T := StringReplace(T, '  ', ' ', [rfReplaceAll]);
  if T = '' then
    Exit(False);
  Tokens := T.Split([' ']);
  if Length(Tokens) <> 3 then
    Exit(False);
  AParts := Tokens;
  Result := True;
end;

function SrgbToLinear(const C: Double): Double;
var
  Cc: Double;
begin
  Cc := Clamp01(C);
  if Cc <= 0.04045 then
    Result := Cc / 12.92
  else
    Result := Power((Cc + 0.055) / 1.055, 2.4);
end;

function LinearToSrgbByte(const V: Double): Byte;
var
  C: Double;
begin
  C := Clamp01(V);
  if C <= 0.0031308 then
    Result := ClampByteD(C * 12.92)
  else
    Result := ClampByteD(Power(C, 1 / 2.4) * 1.055 - 0.055);
end;

function HslToRgbBytes(const AHue, ASat, ALight: Double; out AR, AG, AB: Byte): Boolean;
var
  C, X, M: Double;
  R1, G1, B1: Double;
begin
  Result := True;
  C := (1 - Abs(2 * ALight - 1)) * ASat;
  X := C * (1 - Abs(Frac(AHue / 60) - 1));
  M := ALight - C / 2;
  if AHue < 60 then begin R1 := C; G1 := X; B1 := 0; end
  else if AHue < 120 then begin R1 := X; G1 := C; B1 := 0; end
  else if AHue < 180 then begin R1 := 0; G1 := C; B1 := X; end
  else if AHue < 240 then begin R1 := 0; G1 := X; B1 := C; end
  else if AHue < 300 then begin R1 := X; G1 := 0; B1 := C; end
  else begin R1 := C; G1 := 0; B1 := X; end;
  AR := ClampByteD(R1 + M);
  AG := ClampByteD(G1 + M);
  AB := ClampByteD(B1 + M);
end;

function LabToRgbBytes(const AL, AA, AB_: Double; out AR, AG, AB: Byte): Boolean;
var
  Fy, Fx, Fz, Xr, Yr, Zr, XYZ_X, XYZ_Y, XYZ_Z, Lr, Lg, Lb: Double;

  function InvF(const T: Double): Double;
  begin
    if T > 6 / 29 then
      Result := T * T * T
    else
      Result := 3 * (6 / 29) * (6 / 29) * (T - 4 / 29);
  end;

begin
  Result := True;
  Fy := (AL + 16) / 116;
  Fx := Fy + AA / 500;
  Fz := Fy - AB_ / 200;
  Xr := InvF(Fx) * 0.96422; // D50 white point (CSS Color 4)
  Yr := InvF(Fy);
  Zr := InvF(Fz) * 0.82521;
  // Bradford D50 -> D65, then XYZ -> linear sRGB (CSS Color 4 matrices)
  XYZ_X := 0.9555766 * Xr - 0.0230393 * Yr + 0.0631636 * Zr;
  XYZ_Y := -0.0282895 * Xr + 1.0099416 * Yr + 0.0210077 * Zr;
  XYZ_Z := 0.0122982 * Xr - 0.0204830 * Yr + 1.3299098 * Zr;
  Lr := 3.2404542 * XYZ_X - 1.5371385 * XYZ_Y - 0.4985314 * XYZ_Z;
  Lg := -0.9692660 * XYZ_X + 1.8760108 * XYZ_Y + 0.0415560 * XYZ_Z;
  Lb := 0.0556434 * XYZ_X - 0.2040259 * XYZ_Y + 1.0572252 * XYZ_Z;
  AR := LinearToSrgbByte(Lr);
  AG := LinearToSrgbByte(Lg);
  AB := LinearToSrgbByte(Lb);
end;

function OklabToRgbBytes(const AL, AA, AB_: Double; out AR, AG, AB: Byte): Boolean;
var
  L, M, S, L3, M3, S3: Double;
begin
  Result := True;
  L := AL + 0.3963377774 * AA + 0.2158037573 * AB_;
  M := AL - 0.1055613458 * AA - 0.0638541728 * AB_;
  S := AL - 0.0894841775 * AA - 1.2914855480 * AB_;
  L3 := L * L * L;
  M3 := M * M * M;
  S3 := S * S * S;
  AR := LinearToSrgbByte(4.0767416621 * L3 - 3.3077115913 * M3 + 0.2309699292 * S3);
  AG := LinearToSrgbByte(-1.2684380046 * L3 + 2.6097574011 * M3 - 0.3413193965 * S3);
  AB := LinearToSrgbByte(-0.0041960863 * L3 - 0.7034186147 * M3 + 1.7076147010 * S3);
end;

function FindColorKeyword(const ALowerName: string; out AR, AG, AB: Byte): Boolean;
var
  Lo, Hi, Mid: Integer;
  Name: string;
begin
  Result := False;
  Lo := Low(GpCssColorKeywords);
  Hi := High(GpCssColorKeywords);
  while Lo <= Hi do
  begin
    Mid := (Lo + Hi) div 2;
    Name := GpCssColorKeywords[Mid].Name;
    if Name = ALowerName then
    begin
      AR := GpCssColorKeywords[Mid].R;
      AG := GpCssColorKeywords[Mid].G;
      AB := GpCssColorKeywords[Mid].B;
      Exit(True);
    end
    else if Name < ALowerName then
      Lo := Mid + 1
    else
      Hi := Mid - 1;
  end;
end;

class function TGpColor.TryParseCssColorRgba(const AValue: string; out AColor: TGpRgba): Boolean;
var
  V, T, Inner, FuncName: string;
  R, G, B, A8: Byte;
  Parts: TArray<string>;
  AlphaTok: string;
  HasAlpha: Boolean;
  Hue, Sat, Light, Wht, Blk, Num1, Num2, Num3: Double;
  ClosePos, OpenPos: Integer;
begin
  AColor := TGpRgba.Create(0, 0, 0, 0);
  Result := False;
  V := Trim(AValue);
  if V = '' then
    Exit;
  T := AsciiLowerLocal(V);
  R := 0; G := 0; B := 0; A8 := 255;
  // keywords
  if T = 'transparent' then
  begin
    AColor := TGpRgba.Create(0, 0, 0, 0);
    Exit(True);
  end;
  if T = 'currentcolor' then
    Exit(False); // context-dependent: not resolved here
  if FindColorKeyword(T, R, G, B) then
  begin
    AColor := TGpRgba.Create(R, G, B);
    Exit(True);
  end;
  // hex: #rgb, #rgba, #rrggbb, #rrggbbaa
  if V[1] = '#' then
  begin
    var N1, N2, N3, N4: Integer;
    case Length(V) of
      4:
        if HexNibble(V[2], N1) and HexNibble(V[3], N2) and HexNibble(V[4], N3) then
        begin
          AColor := TGpRgba.Create(N1 * 17, N2 * 17, N3 * 17);
          Exit(True);
        end;
      5:
        if HexNibble(V[2], N1) and HexNibble(V[3], N2) and HexNibble(V[4], N3) and HexNibble(V[5], N4) then
        begin
          AColor := TGpRgba.Create(N1 * 17, N2 * 17, N3 * 17, N4 * 17);
          Exit(True);
        end;
      7:
        if HexByte(V, 2, N1) and HexByte(V, 4, N2) and HexByte(V, 6, N3) then
        begin
          AColor := TGpRgba.Create(N1, N2, N3);
          Exit(True);
        end;
      9:
        if HexByte(V, 2, N1) and HexByte(V, 4, N2) and HexByte(V, 6, N3) and HexByte(V, 8, N4) then
        begin
          AColor := TGpRgba.Create(N1, N2, N3, N4);
          Exit(True);
        end;
    end;
    Exit(False);
  end;
  // functional notations
  OpenPos := Pos('(', T);
  if (OpenPos <= 1) or (V[Length(V)] <> ')') then
    Exit(False);
  FuncName := Copy(T, 1, OpenPos - 1);
  Inner := Copy(V, OpenPos + 1, Length(V) - OpenPos - 1);
  ClosePos := Length(Inner);
  if ClosePos = 0 then
    Exit(False);
  if (FuncName = 'rgb') or (FuncName = 'rgba') then
  begin
    if not SplitColorArgs(Inner, Parts, AlphaTok, HasAlpha) then
      Exit;
    if not (ParseRgbChannel(Parts[0], R) and ParseRgbChannel(Parts[1], G) and ParseRgbChannel(Parts[2], B)) then
      Exit;
    if HasAlpha and not ParseAlphaValue(AlphaTok, A8) then
      Exit;
    AColor := TGpRgba.Create(R, G, B, A8);
    Exit(True);
  end;
  if (FuncName = 'hsl') or (FuncName = 'hsla') then
  begin
    if not SplitColorArgs(Inner, Parts, AlphaTok, HasAlpha) then
      Exit;
    if not ParseHueDegrees(Parts[0], Hue) then
      Exit;
    if not ParsePercentValue(Parts[1], Sat) then
      Exit;
    if not ParsePercentValue(Parts[2], Light) then
      Exit;
    if HasAlpha and not ParseAlphaValue(AlphaTok, A8) then
      Exit;
    HslToRgbBytes(Hue, Clamp01(Sat / 100), Clamp01(Light / 100), R, G, B);
    AColor := TGpRgba.Create(R, G, B, A8);
    Exit(True);
  end;
  if FuncName = 'hwb' then
  begin
    if not SplitColorArgs(Inner, Parts, AlphaTok, HasAlpha) then
      Exit;
    if not ParseHueDegrees(Parts[0], Hue) then
      Exit;
    if not ParsePercentValue(Parts[1], Wht) then
      Exit;
    if not ParsePercentValue(Parts[2], Blk) then
      Exit;
    if HasAlpha and not ParseAlphaValue(AlphaTok, A8) then
      Exit;
    Wht := Clamp01(Wht / 100);
    Blk := Clamp01(Blk / 100);
    if Wht + Blk >= 1 then
    begin
      var Gray: Byte;
      if Wht + Blk = 0 then
        Gray := 0
      else
        Gray := ClampByteD(Wht / (Wht + Blk));
      // pure gray: alpha handled below via AColor alpha
      AColor := TGpRgba.Create(Gray, Gray, Gray, A8);
    end
    else
    begin
      HslToRgbBytes(Hue, 1, 0.5, R, G, B);
      AColor := TGpRgba.Create(
        ClampByteD((R / 255) * (1 - Wht - Blk) + Wht),
        ClampByteD((G / 255) * (1 - Wht - Blk) + Wht),
        ClampByteD((B / 255) * (1 - Wht - Blk) + Wht), A8);
    end;
    Exit(True);
  end;
  if (FuncName = 'lab') or (FuncName = 'lch') or (FuncName = 'oklab') or (FuncName = 'oklch') then
  begin
    if not SplitColorArgs(Inner, Parts, AlphaTok, HasAlpha) then
      Exit;
    if HasAlpha and not ParseAlphaValue(AlphaTok, A8) then
      Exit;
    if not ParsePercentValue(Parts[0], Num1) then
      Exit;
    if FuncName = 'lab' then
    begin
      if not ParsePercentValue(Parts[1], Num2) then Exit;
      if not ParsePercentValue(Parts[2], Num3) then Exit;
      // a/b: number = absolute; percentage maps 100% -> 125 (CSS Color 4)
      if Trim(Parts[1])[High(Trim(Parts[1]))] = '%' then Num2 := Num2 * 1.25;
      if Trim(Parts[2])[High(Trim(Parts[2]))] = '%' then Num3 := Num3 * 1.25;
      if not LabToRgbBytes(Num1, Num2, Num3, R, G, B) then Exit;
    end
    else if FuncName = 'lch' then
    begin
      if not ParsePercentValue(Parts[1], Num2) then Exit;
      if Trim(Parts[1])[High(Trim(Parts[1]))] = '%' then Num2 := Num2 * 1.5;
      if not ParseHueDegrees(Parts[2], Hue) then Exit;
      if not LabToRgbBytes(Num1, Num2 * Cos(Hue * Pi / 180), Num2 * Sin(Hue * Pi / 180), R, G, B) then Exit;
    end
    else if FuncName = 'oklab' then
    begin
      if not ParsePercentValue(Parts[1], Num2) then Exit;
      if not ParsePercentValue(Parts[2], Num3) then Exit;
      if Trim(Parts[1])[High(Trim(Parts[1]))] = '%' then Num2 := Num2 * 0.004; // 100% = 0.4
      if Trim(Parts[2])[High(Trim(Parts[2]))] = '%' then Num3 := Num3 * 0.004;
      // L: percentage (50% -> 0.5) or plain number already in 0..1
      if Trim(Parts[0])[High(Trim(Parts[0]))] = '%' then
        Num1 := Num1 / 100
      else
        Num1 := Clamp01(Num1);
      if not OklabToRgbBytes(Num1, Num2, Num3, R, G, B) then Exit;
    end
    else
    begin
      if not ParsePercentValue(Parts[1], Num2) then Exit;
      if Trim(Parts[1])[High(Trim(Parts[1]))] = '%' then Num2 := Num2 * 0.004;
      if not ParseHueDegrees(Parts[2], Hue) then Exit;
      if Trim(Parts[0])[High(Trim(Parts[0]))] = '%' then
        Num1 := Num1 / 100
      else
        Num1 := Clamp01(Num1);
      if not OklabToRgbBytes(Num1, Num2 * Cos(Hue * Pi / 180), Num2 * Sin(Hue * Pi / 180), R, G, B) then Exit;
    end;
    AColor := TGpRgba.Create(R, G, B, A8);
    Exit(True);
  end;
  if FuncName = 'color' then
  begin
    // color(<space> <channels>... [/ alpha]); srgb/srgb-linear/display-p3 staged
    var Space: string;
    var RestInner: string;
    var SpPos: Integer;
    SpPos := Pos(' ', Trim(Inner));
    if SpPos = 0 then
      Exit;
    Space := AsciiLowerLocal(Trim(Copy(Trim(Inner), 1, SpPos - 1)));
    RestInner := Trim(Copy(Trim(Inner), SpPos + 1, MaxInt));
    if not SplitColorArgs(RestInner, Parts, AlphaTok, HasAlpha) then
      Exit;
    if HasAlpha and not ParseAlphaValue(AlphaTok, A8) then
      Exit;
    if Space = 'srgb' then
    begin
      // channels are 0..1 numbers or percentages
      var C1, C2, C3: Double;
      if not (ParsePercentValue(Parts[0], C1) and ParsePercentValue(Parts[1], C2) and ParsePercentValue(Parts[2], C3)) then
        Exit;
      if Trim(Parts[0])[High(Trim(Parts[0]))] <> '%' then C1 := C1 * 100;
      if Trim(Parts[1])[High(Trim(Parts[1]))] <> '%' then C2 := C2 * 100;
      if Trim(Parts[2])[High(Trim(Parts[2]))] <> '%' then C3 := C3 * 100;
      AColor := TGpRgba.Create(ClampByteD(C1 / 100), ClampByteD(C2 / 100), ClampByteD(C3 / 100), A8);
      Exit(True);
    end;
    if Space = 'srgb-linear' then
    begin
      var L1, L2, L3: Double;
      if not (ParseColorNumber(Parts[0], L1) and ParseColorNumber(Parts[1], L2) and ParseColorNumber(Parts[2], L3)) then
        Exit;
      AColor := TGpRgba.Create(LinearToSrgbByte(L1), LinearToSrgbByte(L2), LinearToSrgbByte(L3), A8);
      Exit(True);
    end;
    if Space = 'display-p3' then
    begin
      var P1, P2, P3, Sr, Sg, Sb: Double;
      if not (ParseColorNumber(Parts[0], P1) and ParseColorNumber(Parts[1], P2) and ParseColorNumber(Parts[2], P3)) then
        Exit;
      P1 := SrgbToLinear(P1);
      P2 := SrgbToLinear(P2);
      P3 := SrgbToLinear(P3);
      // linear Display-P3 -> linear sRGB (CSS Color 4 matrix)
      Sr := 1.2249402 * P1 - 0.2249402 * P2;
      Sg := -0.0420569 * P1 + 1.0420569 * P2;
      Sb := -0.0196376 * P1 - 0.0786368 * P2 + 1.0982744 * P3;
      AColor := TGpRgba.Create(LinearToSrgbByte(Sr), LinearToSrgbByte(Sg), LinearToSrgbByte(Sb), A8);
      Exit(True);
    end;
    Exit(False); // other color spaces staged out
  end;
  Result := False;
end;

end.
