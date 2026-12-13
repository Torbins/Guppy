{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

unit Gp.RendererFmx;

// Gp.RendererFmx - optional output-only FMX sink (Phase 5 step 41; no Gecko).
// Renders a Gp.Render display list onto a FMX.Graphics.TCanvas using FMX canvas
// primitives (Clear + FillRect; BeginScene/EndScene); the FMX framework chooses
// the actual rendering technology (Direct2D / GPU / Skia / software). No engine
// pixel copying. Staged (39.a-c): backgrounds/borders/decorations via
// fills, text via FillText, images via decoded 1x1 fills (slow, staged).
// Engine units stay framework-free; only this unit uses Gp.Color, FMX.

{$ALIGN 8}
{$MINENUMSIZE 4}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

interface

uses
  Gp.Color, System.SysUtils, System.Math, System.UITypes, System.Types, FMX.Types, FMX.Graphics, Gp.Types, Gp.Render, Gp.RendererSoft;

type
  TGpRendererFmx = record
  public
    // render display list onto an FMX canvas; framework picks rendering backend; false on failure
    class function RenderToCanvas(const ADisplayList: TGpDisplayList; const ACanvas: FMX.Graphics.TCanvas;
      const AWidth, AHeight: Integer; const AClear: TGpRgba): Boolean; static;
    // render display list into an existing FMX bitmap (its canvas); width/height set; false on failure
    class function RenderToBitmap(const ADisplayList: TGpDisplayList; const AWidth, AHeight: Integer;
      const AClear: TGpRgba; const ABitmap: FMX.Graphics.TBitmap): Boolean; static;
    // render display list into a newly created FMX bitmap; nil on failure (caller owns; Free)
    class function CreateBitmap(const ADisplayList: TGpDisplayList; const AWidth, AHeight: Integer;
      const AClear: TGpRgba): FMX.Graphics.TBitmap; static;
  end;

implementation

function FmxColor(const AColor: TGpRgba): TAlphaColor;
begin
  // TAlphaColor packs $AARRGGBB (System.UITypes named colors)
  Result := TAlphaColor((Integer(AColor.A) shl 24) or (AColor.R shl 16) or (AColor.G shl 8) or AColor.B);
end;

function FirstFamilyName(const AValue: string): string;
var
  Comma: Integer;
  S: string;
begin
  S := Trim(AValue);
  Comma := Pos(',', S);
  if Comma > 0 then
    S := Trim(Copy(S, 1, Comma - 1));
  if (Length(S) >= 2) and ((S[1] = '"') or (S[1] = '''')) and (S[Length(S)] = S[1]) then
    S := Copy(S, 2, Length(S) - 2);
  Result := Trim(S);
end;

procedure FmxFillRect(const ACanvas: FMX.Graphics.TCanvas; const AX, AY, AW, AH: Single;
  const AColor: TGpRgba);
begin
  if (AW <= 0) or (AH <= 0) then Exit;
  ACanvas.Fill.Kind := TBrushKind.Solid;
  ACanvas.Fill.Color := FmxColor(AColor);
  ACanvas.FillRect(RectF(AX, AY, AX + AW, AY + AH), 1.0);
end;

procedure PaintBorderRunFmx(const ACanvas: FMX.Graphics.TCanvas; const AHoriz: Boolean;
  const AX, AY, ALength, AThickness: Single; const AStyle: string; const AColor: TGpRgba);
var
  Pos, DashLen, Step: Single;
begin
  if (ALength <= 0) or (AThickness <= 0) then Exit;
  if (AStyle = 'dotted') or (AStyle = 'dashed') then
  begin
    if AStyle = 'dotted' then
    begin
      DashLen := AThickness;
      Step := 2 * AThickness;
    end
    else
    begin
      DashLen := 3 * AThickness;
      Step := 5 * AThickness;
    end;
    Pos := 0;
    while Pos < ALength do
    begin
      if AHoriz then
        FmxFillRect(ACanvas, AX + Pos, AY, System.Math.Min(DashLen, ALength - Pos), AThickness, AColor)
      else
        FmxFillRect(ACanvas, AX, AY + Pos, AThickness, System.Math.Min(DashLen, ALength - Pos), AColor);
      Pos := Pos + Step;
    end;
    Exit;
  end;
  if AHoriz then
    FmxFillRect(ACanvas, AX, AY, ALength, AThickness, AColor)
  else
    FmxFillRect(ACanvas, AX, AY, AThickness, ALength, AColor);
end;

procedure PaintBorderFmx(const ACanvas: FMX.Graphics.TCanvas; const AItem: TGpRenderItem);
var
  R: TGpRectF;
  Col: TGpRgba;
  WT, WR, WB, WL, I: Integer;
  StyleV: string;
begin
  if Length(AItem.BorderWidths) < 4 then Exit;
  R := AItem.Rect;
  WT := Round(AItem.BorderWidths[0]);
  WR := Round(AItem.BorderWidths[1]);
  WB := Round(AItem.BorderWidths[2]);
  WL := Round(AItem.BorderWidths[3]);
  for I := 0 to 3 do
  begin
    if Round(AItem.BorderWidths[I]) <= 0 then Continue;
    if I < Length(AItem.BorderStyles) then
      StyleV := AItem.BorderStyles[I]
    else
      StyleV := 'solid';
    if (StyleV = 'none') or (StyleV = '') then Continue;
    if (I >= Length(AItem.BorderColors)) or
      (not TGpColor.TryParseCssColorRgba(AItem.BorderColors[I], Col)) then
      Continue;
    case I of
      0:
        PaintBorderRunFmx(ACanvas, True, R.Left, R.Top, R.Width, WT, StyleV, Col);
      1:
        PaintBorderRunFmx(ACanvas, False, R.Left + R.Width - WR, R.Top + WT,
          R.Height - WT - WB, WR, StyleV, Col);
      2:
        PaintBorderRunFmx(ACanvas, True, R.Left, R.Top + R.Height - WB, R.Width, WB, StyleV, Col);
    else
      PaintBorderRunFmx(ACanvas, False, R.Left, R.Top + WT, R.Height - WT - WB, WL, StyleV, Col);
    end;
  end;
end;

procedure PaintDecorationFmx(const ACanvas: FMX.Graphics.TCanvas; const AItem: TGpRenderItem;
  const AColor: TGpRgba; const ALine: string);
var
  Thick, Y: Single;
  Baseline: Single;
begin
  Thick := AItem.DecorationThicknessPx;
  if Thick < 1 then
    Thick := 1;
  Baseline := AItem.Rect.Top + AItem.FontSizePx * 0.8;
  Y := Baseline;
  if ALine = 'underline' then
  begin
    if AItem.UnderlineOffsetPx > 0 then
      Y := Baseline + AItem.UnderlineOffsetPx
    else
      Y := Baseline + AItem.FontSizePx * 0.15;
  end
  else if ALine = 'overline' then
    Y := AItem.Rect.Top
  else if ALine = 'line-through' then
    Y := Baseline - AItem.FontSizePx * 0.2
  else
    Exit;
  PaintBorderRunFmx(ACanvas, True, AItem.Rect.Left, Y, AItem.Rect.Width, Thick,
    AItem.DecorationStyle, AColor);
end;

procedure PaintTextFmx(const ACanvas: FMX.Graphics.TCanvas; const AItem: TGpRenderItem);
var
  Col, DecoCol: TGpRgba;
  Face: string;
  Styles: TFontStyles;
  I: Integer;
begin
  if not TGpColor.TryParseCssColorRgba(AItem.Color, Col) then
    Col := TGpRgba.Create(0, 0, 0, 255);
  Face := AItem.FaceFamily;
  if Face = '' then
    Face := FirstFamilyName(AItem.FontFamily);
  Styles := [];
  if AItem.FontWeightInt >= 600 then
    Styles := Styles + [TFontStyle.fsBold];
  if (AItem.FontStyleStr = 'italic') or (AItem.FontStyleStr = 'oblique') then
    Styles := Styles + [TFontStyle.fsItalic];
  if Face <> '' then
    ACanvas.Font.Family := Face;
  if AItem.FontSizePx > 0 then
    ACanvas.Font.Size := AItem.FontSizePx;
  ACanvas.Font.Style := Styles;
  ACanvas.Fill.Kind := TBrushKind.Solid;
  ACanvas.Fill.Color := FmxColor(Col);
  ACanvas.FillText(RectF(AItem.Rect.Left, AItem.Rect.Top,
    AItem.Rect.Left + AItem.Rect.Width, AItem.Rect.Top + AItem.Rect.Height),
    AItem.Text, False, Col.A / 255.0, [], TTextAlign.Leading, TTextAlign.Leading);
  if TGpColor.TryParseCssColorRgba(AItem.DecorationColor, DecoCol) then
    Col := DecoCol;
  for I := 0 to High(AItem.DecorationLines) do
    PaintDecorationFmx(ACanvas, AItem, Col, AItem.DecorationLines[I]);
end;

procedure PaintImageFmx(const ACanvas: FMX.Graphics.TCanvas; const AItem: TGpRenderItem);
var
  W, H: Integer;
  Pixels: TArray<TGpRgba>;
  X0, Y0, X1, Y1, DX, DY, SX, SY: Integer;
begin
  if Length(AItem.ImageBytes) = 0 then Exit;
  if not TGpRendererSoft.DecodeImageBytes(AItem.ImageBytes, W, H, Pixels) then Exit;
  if (W <= 0) or (H <= 0) then Exit;
  X0 := Round(AItem.Rect.Left);
  Y0 := Round(AItem.Rect.Top);
  X1 := Round(AItem.Rect.Left + AItem.Rect.Width);
  Y1 := Round(AItem.Rect.Top + AItem.Rect.Height);
  if (X1 <= X0) or (Y1 <= Y0) then Exit;
  for DY := Y0 to Y1 - 1 do
  begin
    SY := (DY - Y0) * H div (Y1 - Y0);
    if SY >= H then SY := H - 1;
    for DX := X0 to X1 - 1 do
    begin
      SX := (DX - X0) * W div (X1 - X0);
      if SX >= W then SX := W - 1;
      // staged: one fill per destination pixel (slow for large images)
      FmxFillRect(ACanvas, DX, DY, 1, 1, Pixels[SY * W + SX]);
    end;
  end;
end;

class function TGpRendererFmx.RenderToCanvas(const ADisplayList: TGpDisplayList; const ACanvas: FMX.Graphics.TCanvas;
  const AWidth, AHeight: Integer; const AClear: TGpRgba): Boolean;
var
  I: Integer;
  It: TGpRenderItem;
  Col: TGpRgba;
  R: TRectF;
begin
  Result := False;
  if ACanvas = nil then Exit;
  try
    if not ACanvas.BeginScene then Exit;
    try
      ACanvas.Clear(FmxColor(AClear));
      // staged paint order: display-list order (39.a-c kinds added)
      for I := 0 to ADisplayList.Count - 1 do
      begin
        It := ADisplayList.Item(I);
        if (It.Kind = gpRenderBackground) and TGpColor.TryParseCssColorRgba(It.Color, Col) then
        begin
          R := RectF(It.Rect.Left, It.Rect.Top, It.Rect.Left + It.Rect.Width, It.Rect.Top + It.Rect.Height);
          ACanvas.Fill.Kind := TBrushKind.Solid;
          ACanvas.Fill.Color := FmxColor(Col);
          ACanvas.FillRect(R, 1.0);
        end
        else if It.Kind = gpRenderBorder then
          PaintBorderFmx(ACanvas, It)
        else if It.Kind = gpRenderText then
          PaintTextFmx(ACanvas, It)
        else if It.Kind = gpRenderImage then
          PaintImageFmx(ACanvas, It);
        // gpRenderSvgShape/gpRenderClip: staged out in this sink (39.d)
      end;
      Result := True;
    finally
      ACanvas.EndScene;
    end;
  except
    Result := False; // no exceptions across boundaries
  end;
end;

class function TGpRendererFmx.RenderToBitmap(const ADisplayList: TGpDisplayList; const AWidth, AHeight: Integer;
  const AClear: TGpRgba; const ABitmap: FMX.Graphics.TBitmap): Boolean;
var
  W, H: Integer;
begin
  Result := False;
  if ABitmap = nil then Exit;
  W := AWidth; H := AHeight;
  if W < 0 then W := 0;
  if H < 0 then H := 0;
  try
    ABitmap.SetSize(W, H);
    Result := RenderToCanvas(ADisplayList, ABitmap.Canvas, W, H, AClear);
  except
    Result := False; // no exceptions across boundaries
  end;
end;

class function TGpRendererFmx.CreateBitmap(const ADisplayList: TGpDisplayList; const AWidth, AHeight: Integer;
  const AClear: TGpRgba): FMX.Graphics.TBitmap;
begin
  Result := FMX.Graphics.TBitmap.Create;
  try
    if not RenderToBitmap(ADisplayList, AWidth, AHeight, AClear, Result) then
    begin
      Result.Free;
      Result := nil;
    end;
  except
    Result.Free;
    Result := nil;
  end;
end;

end.
