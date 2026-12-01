{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

unit Gp.RendererSoft;

// Gp.RendererSoft - staged software renderer (Delphi-native; no Gecko).
// Renders a Gp.Render display list onto a pixel TGpCanvas; P6 PPM output.
// No PNG/JPEG; no GPU; no VCL/FMX; staged background fills only.

{$ALIGN 8}
{$MINENUMSIZE 4}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

interface

uses
  System.SysUtils, Gp.Types, Gp.Layout, Gp.Render;

type
  TGpCanvas = record
  private
    FWidth: Integer;
    FHeight: Integer;
    FPixels: TArray<TGpRgba>;
  public
    class function Create(const AWidth, AHeight: Integer; const AClear: TGpRgba): TGpCanvas; static;
    function Width: Integer; inline;
    function Height: Integer; inline;
    function Pixel(X, Y: Integer): TGpRgba;
    procedure SetPixel(X, Y: Integer; const AColor: TGpRgba);
    procedure FillRect(const ARect: TGpLayoutRect; const AColor: TGpRgba);
    function ToPPM: RawByteString; // P6 PPM (binary), opaque (alpha ignored)
  end;

  TGpRendererSoft = record
  public
    // render display list (staged: background-color fills only); canvas WxH; default clear white
    class function Render(const ADisplayList: TGpDisplayList; const AWidth, AHeight: Integer;
      const AClear: TGpRgba): TGpCanvas; static;
    // PPM string
    class function RenderPPM(const ADisplayList: TGpDisplayList; const AWidth, AHeight: Integer;
      const AClear: TGpRgba): RawByteString; static;
  end;

// staged CSS color: named basics + #rgb/#rrggbb + rgb(r,g,b); false if transparent/unknown
function TryParseCssColor(const AValue: string; out AColor: TGpRgba): Boolean;

implementation

function AsciiLowerLocal(const S: string): string;
var
  I: Integer;
  C: Char;
begin
  Result := S;
  for I := 1 to Length(Result) do
  begin
    C := Result[I];
    if (C >= 'A') and (C <= 'Z') then
      Result[I] := Char(Ord(C) + 32);
  end;
end;

function HexNibble(C: Char; out V: Integer): Boolean;
begin
  V := 0; Result := True;
  case C of
    '0'..'9': V := Ord(C) - Ord('0');
    'a'..'f': V := Ord(C) - Ord('a') + 10;
    'A'..'F': V := Ord(C) - Ord('A') + 10;
  else
    Result := False;
  end;
end;

function HexByte(const S: string; const Pos: Integer): Byte;
var
  Hi, Lo: Integer;
begin
  if HexNibble(S[Pos], Hi) and HexNibble(S[Pos + 1], Lo) then Result := Hi * 16 + Lo else Result := 0;
end;

function SplitCsv(const S: string): TArray<string>;
var
  I, Start, Count: Integer;
begin
  SetLength(Result, 1);
  Count := 0; Start := 1;
  for I := 1 to Length(S) do
    if S[I] = ',' then
    begin
      Result[Count] := Copy(S, Start, I - Start); Inc(Count); SetLength(Result, Count + 1); Start := I + 1;
    end;
  Result[Count] := Copy(S, Start, Length(S) - Start + 1);
end;

function ClampByte(V: Integer): Byte;
begin
  if V < 0 then Result := 0 else if V > 255 then Result := 255 else Result := V;
end;

function TryParseCssColor(const AValue: string; out AColor: TGpRgba): Boolean;
var
  V, T: string;

  R, G, B, Code: Integer;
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
  if T = 'currentcolor' then Exit(False); // staged: not resolved here
  // hex
  if (Length(V) >= 1) and (V[1] = '#') then
  begin
    if (Length(V) = 4) then
    begin
      // #rgb
      if HexNibble(V[2], R) and HexNibble(V[3], G) and HexNibble(V[4], B) then
      begin
        AColor := TGpRgba.Create(R * 17, G * 17, B * 17); Exit(True);
      end;
      Exit(False);
    end;
    if Length(V) = 7 then
    begin
      AColor := TGpRgba.Create(HexByte(V, 2), HexByte(V, 4), HexByte(V, 6)); Exit(True);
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
      AColor := TGpRgba.Create(ClampByte(R), ClampByte(G), ClampByte(B)); Exit(True);
    end;
    Exit(False);
  end;
  // plain integer 0..255 gray? staged no
  Result := False;
end;

class function TGpCanvas.Create(const AWidth, AHeight: Integer; const AClear: TGpRgba): TGpCanvas;
var
  I, N: Integer;
begin
  Result.FWidth := AWidth;
  Result.FHeight := AHeight;
  N := AWidth * AHeight;
  if N < 0 then N := 0;
  SetLength(Result.FPixels, N);
  for I := 0 to N - 1 do Result.FPixels[I] := AClear;
end;

function TGpCanvas.Width: Integer;
begin Result := FWidth; end;

function TGpCanvas.Height: Integer;
begin Result := FHeight; end;

function TGpCanvas.Pixel(X, Y: Integer): TGpRgba;
begin
  if (X < 0) or (Y < 0) or (X >= FWidth) or (Y >= FHeight) then
    Result := TGpRgba.Create(0, 0, 0, 0)
  else
    Result := FPixels[Y * FWidth + X];
end;

procedure TGpCanvas.SetPixel(X, Y: Integer; const AColor: TGpRgba);
begin
  if (X < 0) or (Y < 0) or (X >= FWidth) or (Y >= FHeight) then Exit;
  FPixels[Y * FWidth + X] := AColor;
end;

procedure TGpCanvas.FillRect(const ARect: TGpLayoutRect; const AColor: TGpRgba);
var
  X0, Y0, X1, Y1, X, Y: Integer;
begin
  X0 := Round(ARect.Left); Y0 := Round(ARect.Top);
  X1 := Round(ARect.Left + ARect.Width); Y1 := Round(ARect.Top + ARect.Height);
  if X0 < 0 then X0 := 0; if Y0 < 0 then Y0 := 0;
  if X1 > FWidth then X1 := FWidth; if Y1 > FHeight then Y1 := FHeight;
  for Y := Y0 to Y1 - 1 do
    for X := X0 to X1 - 1 do
      SetPixel(X, Y, AColor);
end;

function TGpCanvas.ToPPM: RawByteString;
var
  Header: RawByteString;
  Body: RawByteString;
  I, N: Integer;
  Px: TGpRgba;
begin
  Header := RawByteString('P6' + #10 + IntToStr(FWidth) + ' ' + IntToStr(FHeight) + #10 + '255' + #10);
  N := FWidth * FHeight;
  if N < 0 then N := 0;
  SetLength(Body, N * 3);
  for I := 0 to N - 1 do
  begin
    Px := FPixels[I];
    Body[I * 3 + 1] := AnsiChar(Px.R);
    Body[I * 3 + 2] := AnsiChar(Px.G);
    Body[I * 3 + 3] := AnsiChar(Px.B);
  end;
  Result := Header + Body;
end;

class function TGpRendererSoft.Render(const ADisplayList: TGpDisplayList; const AWidth, AHeight: Integer;
  const AClear: TGpRgba): TGpCanvas;
var
  I: Integer;
  It: TGpRenderItem;
  Col: TGpRgba;
begin
  Result := TGpCanvas.Create(AWidth, AHeight, AClear);
  // staged paint order: display-list order; background fills only
  for I := 0 to ADisplayList.Count - 1 do
  begin
    It := ADisplayList.Item(I);
    if (It.Kind = gpRenderBackground) and TryParseCssColor(It.Color, Col) then
      Result.FillRect(It.Rect, Col);
  end;
end;

class function TGpRendererSoft.RenderPPM(const ADisplayList: TGpDisplayList; const AWidth, AHeight: Integer;
  const AClear: TGpRgba): RawByteString;
begin
  Result := Render(ADisplayList, AWidth, AHeight, AClear).ToPPM;
end;

end.


