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
    { Parse CSS color subset: named basics, #rgb/#rrggbb, rgb(r,g,b). }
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

class function TGpColor.TryParseCssColorRgba(const AValue: string; out AColor: TGpRgba): Boolean;
var
  V, T: string;
  R, G, B, Code, HexVal: Integer;
  Parts: TArray<string>;
  Splitted: string;
begin
  AColor := TGpRgba.Create(0, 0, 0, 0);
  V := Trim(AValue);
  if V = '' then Exit(False);
  T := AsciiLowerLocal(V);
  // named basics (staged)
  if T = 'transparent' then Exit(False);
  if T = 'black' then begin AColor := TGpRgba.Create(0, 0, 0); Exit(True); end;
  if T = 'white' then begin AColor := TGpRgba.Create(255, 255, 255); Exit(True); end;
  if T = 'red' then begin AColor := TGpRgba.Create(255, 0, 0); Exit(True); end;
  if T = 'green' then begin AColor := TGpRgba.Create(0, 128, 0); Exit(True); end;
  if T = 'blue' then begin AColor := TGpRgba.Create(0, 0, 255); Exit(True); end;
  if T = 'yellow' then begin AColor := TGpRgba.Create(255, 255, 0); Exit(True); end;
  if T = 'currentcolor' then Exit(False);   // staged: not resolved here
  // hex
  if (Length(V) >= 1) and (V[1] = '#') then
  begin
    if Length(V) = 4 then
    begin
      // #rgb
      var NibR, NibG, NibB: Integer;
      if HexNibble(V[2], NibR) and HexNibble(V[3], NibG) and HexNibble(V[4], NibB) then
      begin
        AColor := TGpRgba.Create(NibR * 17, NibG * 17, NibB * 17);
        Exit(True);
      end;
      Exit(False);
    end;
    if Length(V) = 7 then
    begin
      if not (HexByte(V, 2, R) and HexByte(V, 4, G) and HexByte(V, 6, B)) then
        Exit(False);
      AColor := TGpRgba.Create(R, G, B);
      Exit(True);
    end;
    Exit(False);
  end;
  // rgb(r,g,b)
  if (Copy(T, 1, 4) = 'rgb(') and (V[Length(V)] = ')') then
  begin
    Splitted := Copy(V, 5, Length(V) - 5);
    Parts := SplitCsv(Splitted);
    if Length(Parts) = 3 then
    begin
      Val(Trim(Parts[0]), R, Code); if Code <> 0 then Exit(False);
      Val(Trim(Parts[1]), G, Code); if Code <> 0 then Exit(False);
      Val(Trim(Parts[2]), B, Code); if Code <> 0 then Exit(False);
      AColor := TGpRgba.Create(ClampByte(R), ClampByte(G), ClampByte(B));
      Exit(True);
    end;
    Exit(False);
  end;
  // plain integer 0..255 gray? staged no
  Result := False;
end;

end.
