{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

unit Gp.RendererSkia;

// Gp.RendererSkia - optional output-only Skia4Delphi sink (Phase 5 step 41; no Gecko).
// Renders a Gp.Render display list onto a System.Skia.ISkCanvas; uses Gp.Color, existing
// VCL Skia4Delphi bindings (Vcl.Skia / System.Skia, Skia.Package.VCL).
// FMX also provides Skia (FMX.Skia + Skia.Package.FMX + backend selection).
// Output only; not engine. Staged: backgrounds/borders/
// decorations via fills, text via DrawSimpleText, images via decoded
// 1x1 fills (slow, staged), SVG shapes via stepped 1px segments and
// center-sampled fills (41.b parity with the software sink).
// 41.a: exercised at runtime by tests/Gp.RendererSkia (dcc64 console
// program over System.Skia/Vcl.Skia from the RTL Skia packages; no IDE
// project needed) - RenderToCanvas onto a raster surface and
// RenderToBitmap via Vcl.Skia.SkiaDraw, plus the image-decoder sink.

{$ALIGN 8}
{$MINENUMSIZE 4}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

interface

uses
  Gp.Color, System.SysUtils, System.Math, System.Types, System.UITypes, System.Skia, Vcl.Skia, Vcl.Graphics,
  Gp.Types, Gp.Layout, Gp.Render, Gp.RendererSoft, Gp.RendererVcl, Gp.Text;

type
  TGpRendererSkiaDelphi = record
  public
    // SVG uses native paths/shaders, including on a caller-supplied GPU canvas.
    // Returns false on failure.
    class function RenderToCanvas(const ADisplayList: TGpDisplayList; const ACanvas: System.Skia.ISkCanvas;
      const AClear: TGpRgba): Boolean; static;
    // render display list into an existing VCL bitmap via Vcl.Skia.SkiaDraw; false on failure
    class function RenderToBitmap(const ADisplayList: TGpDisplayList; const AWidth, AHeight: Integer;
      const AClear: TGpRgba; const ABitmap: Vcl.Graphics.TBitmap): Boolean; static;
  end;

implementation

uses System.Math.Vectors, Gp.Svg.Skia, Gp.Svg.EffectRaster;

function SkColor(const AColor: TGpRgba): TAlphaColor;
begin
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

// Generic families resolve to the same concrete families in every sink
// (mirrors Gp.RendererSoft.GdiGenericFamily, the reference mapping), so
// default/generic text measures identically across renderers instead of
// falling back to each framework's own default font.
function ResolveGenericFamily(const AName: string): string;
begin
  if SameText(AName, 'serif') then
    Result := 'Times New Roman'
  else if SameText(AName, 'sans-serif') then
    Result := 'Arial'
  else if SameText(AName, 'monospace') then
    Result := 'Courier New'
  else if SameText(AName, 'cursive') then
    Result := 'Comic Sans MS'
  else if SameText(AName, 'fantasy') then
    Result := 'Impact'
  else if SameText(AName, 'system-ui') or SameText(AName, 'ui-sans-serif') or SameText(AName, 'ui-rounded') then
    Result := 'Segoe UI'
  else if SameText(AName, 'ui-monospace') then
    Result := 'Consolas'
  else
    Result := AName;
end;

function AlphaMulSkia(const AColor: TGpRgba; const AFactor: Double): TGpRgba;
begin
  Result := AColor;
  Result.A := Byte(Max(0, Min(255, Round(AColor.A * AFactor))));
end;

function IntersectRectSkia(const A, B: TGpRectF): TGpRectF;
var
  L, T, Rr, Btm: Double;
begin
  L := Max(A.Left, B.Left);
  T := Max(A.Top, B.Top);
  Rr := Min(A.Left + A.Width, B.Left + B.Width);
  Btm := Min(A.Top + A.Height, B.Top + B.Height);
  Result := TGpRectF.Create(L, T, Max(0, Rr - L), Max(0, Btm - T));
end;

function ItemAabbSkia(const AItem: TGpRenderItem): TGpRectF;
var
  Pts: array[0..3] of TPointF;
  I: Integer;
  MinX, MinY, MaxX, MaxY: Double;
  function Xf(const AX, AY: Double): TPointF;
  begin
    if AItem.HasTransform then
      Result := TPointF.Create(Single(AItem.Transform.A * AX + AItem.Transform.C * AY + AItem.Transform.E),
        Single(AItem.Transform.B * AX + AItem.Transform.D * AY + AItem.Transform.F))
    else
      Result := TPointF.Create(Single(AX), Single(AY));
  end;
begin
  Pts[0] := Xf(AItem.Rect.Left, AItem.Rect.Top);
  Pts[1] := Xf(AItem.Rect.Left + AItem.Rect.Width, AItem.Rect.Top);
  Pts[2] := Xf(AItem.Rect.Left, AItem.Rect.Top + AItem.Rect.Height);
  Pts[3] := Xf(AItem.Rect.Left + AItem.Rect.Width, AItem.Rect.Top + AItem.Rect.Height);
  MinX := Pts[0].X; MinY := Pts[0].Y; MaxX := MinX; MaxY := MinY;
  for I := 1 to 3 do
  begin
    if Pts[I].X < MinX then MinX := Pts[I].X;
    if Pts[I].Y < MinY then MinY := Pts[I].Y;
    if Pts[I].X > MaxX then MaxX := Pts[I].X;
    if Pts[I].Y > MaxY then MaxY := Pts[I].Y;
  end;
  Result := TGpRectF.Create(MinX, MinY, MaxX - MinX, MaxY - MinY);
end;

procedure SkFillRectC(const ACanvas: System.Skia.ISkCanvas; const APaint: System.Skia.ISkPaint;
  const ARect: TGpRectF; const ARadius: TArray<Double>; const ADelta: Double;
  const AColor: TGpRgba; const AClip: TGpRectF; const AHasClip: Boolean);
var
  R: TGpRectF;
  RX, RY: Single;
  I: Integer;
  TR: TRectF;
begin
  R := ARect;
  if AHasClip then
    R := IntersectRectSkia(R, AClip);
  if (R.Width <= 0) or (R.Height <= 0) then Exit;
  TR := TRectF.Create(R.Left, R.Top, R.Left + R.Width, R.Top + R.Height);
  RX := 0;
  RY := 0;
  for I := 0 to 3 do
  begin
    if (I * 2) < Length(ARadius) then
      RX := Max(RX, Single(ARadius[I * 2] + ADelta));
    if (I * 2 + 1) < Length(ARadius) then
      RY := Max(RY, Single(ARadius[I * 2 + 1] + ADelta));
  end;
  APaint.Color := SkColor(AColor);
  if (RX > 0) or (RY > 0) then
    ACanvas.DrawRoundRect(TR, RX, RY, APaint)
  else
    ACanvas.DrawRect(TR, APaint);
end;

procedure SkFillRect(const ACanvas: System.Skia.ISkCanvas; const APaint: System.Skia.ISkPaint;
  const AX, AY, AW, AH: Single; const AColor: TGpRgba);
begin
  if (AW <= 0) or (AH <= 0) then Exit;
  APaint.Color := SkColor(AColor);
  ACanvas.DrawRect(TRectF.Create(AX, AY, AX + AW, AY + AH), APaint);
end;

procedure PaintBorderRunSkia(const ACanvas: System.Skia.ISkCanvas; const APaint: System.Skia.ISkPaint;
  const AHoriz: Boolean; const AX, AY, ALength, AThickness: Single;
  const AStyle: string; const AColor: TGpRgba;
  const AClip: TGpRectF; const AHasClip: Boolean);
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
        SkFillRectC(ACanvas, APaint, TGpRectF.Create(AX + Pos, AY, System.Math.Min(DashLen, ALength - Pos), AThickness), nil, 0, AColor, AClip, AHasClip)
      else
        SkFillRectC(ACanvas, APaint, TGpRectF.Create(AX, AY + Pos, AThickness, System.Math.Min(DashLen, ALength - Pos)), nil, 0, AColor, AClip, AHasClip);
      Pos := Pos + Step;
    end;
    Exit;
  end;
  if AHoriz then
    SkFillRectC(ACanvas, APaint, TGpRectF.Create(AX, AY, ALength, AThickness), nil, 0, AColor, AClip, AHasClip)
  else
    SkFillRectC(ACanvas, APaint, TGpRectF.Create(AX, AY, AThickness, ALength), nil, 0, AColor, AClip, AHasClip);
end;

procedure PaintBorderSkia(const ACanvas: System.Skia.ISkCanvas; const APaint: System.Skia.ISkPaint;
  const AItem: TGpRenderItem; const AClip: TGpRectF; const AHasClip: Boolean; const AAlpha: Double);
var
  R: TGpRectF;
  Col: TGpRgba;
  WT, WR, WB, WL, I: Integer;
  StyleV: string;
begin
  if Length(AItem.BorderWidths) < 4 then Exit;
  R := ItemAabbSkia(AItem); // staged: borders on the transform AABB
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
    Col := AlphaMulSkia(Col, AAlpha);
    case I of
      0:
        PaintBorderRunSkia(ACanvas, APaint, True, R.Left, R.Top, R.Width, WT, StyleV, Col, AClip, AHasClip);
      1:
        PaintBorderRunSkia(ACanvas, APaint, False, R.Left + R.Width - WR, R.Top + WT,
          R.Height - WT - WB, WR, StyleV, Col, AClip, AHasClip);
      2:
        PaintBorderRunSkia(ACanvas, APaint, True, R.Left, R.Top + R.Height - WB, R.Width, WB, StyleV, Col, AClip, AHasClip);
    else
      PaintBorderRunSkia(ACanvas, APaint, False, R.Left, R.Top + WT, R.Height - WT - WB, WL, StyleV, Col, AClip, AHasClip);
    end;
  end;
end;

procedure PaintTextSkia(const ACanvas: System.Skia.ISkCanvas; const APaint: System.Skia.ISkPaint;
  const AItem: TGpRenderItem; const AClip: TGpRectF; const AHasClip: Boolean; const AAlpha: Double);
var
  Col, DecoCol: TGpRgba;
  Face: string;
  Typeface: System.Skia.ISkTypeface;
  Font: System.Skia.ISkFont;
  Weight: Integer;
  Slant: System.Skia.TSkFontSlant;
  Baseline, Y, Thick: Single;
  I: Integer;
  Line: string;
begin
  if not TGpColor.TryParseCssColorRgba(AItem.Color, Col) then
    Col := TGpRgba.Create(0, 0, 0, 255);
  Face := AItem.FaceFamily;
  if Face = '' then
    Face := FirstFamilyName(AItem.FontFamily);
  Face := ResolveGenericFamily(Face);
  if Face = '' then
    Face := 'Arial';
  Weight := AItem.FontWeightInt;
  if Weight <= 0 then
    Weight := 400;
  if (AItem.FontStyleStr = 'italic') then
    Slant := System.Skia.TSkFontSlant.Italic
  else if (AItem.FontStyleStr = 'oblique') then
    Slant := System.Skia.TSkFontSlant.Oblique
  else
    Slant := System.Skia.TSkFontSlant.Upright;
  Typeface := System.Skia.TSkTypeface.MakeFromName(Face,
    System.Skia.TSkFontStyle.Create(Weight, 5, Slant));
  Font := System.Skia.TSkFont.Create(Typeface, AItem.FontSizePx);
  Col := AlphaMulSkia(Col, AAlpha);
  APaint.Color := SkColor(Col);
  var Aabb := ItemAabbSkia(AItem);
  var Metrics: System.Skia.TSkFontMetrics;
  Font.GetMetrics(Metrics);
  var LineH := Metrics.Descent - Metrics.Ascent + Metrics.Leading;
  Baseline := Aabb.Top + Max(0, (Aabb.Height - LineH) / 2) - Metrics.Ascent;
  if AItem.HasBaseline then
    Baseline := Aabb.Top + AItem.BaselineOffset;
  // DrawSimpleText does no shaping: control chars (LF/CR/TAB from
  // whitespace fragments in the display list) become .notdef hollow
  // boxes, while GDI/DirectWrite render them blank. Normalize to space.
  var DrawText := AItem.Text;
  for I := 1 to Length(DrawText) do
    if Ord(DrawText[I]) < 32 then
      DrawText[I] := ' ';
  if AItem.RightToLeft then
  begin
    // DrawSimpleText expects glyphs in visual order.
    var Clusters := TGpTextSegmenter.GraphemeClusters(DrawText);
    for I := 0 to (Length(Clusters) div 2) - 1 do
    begin
      var Temp := Clusters[I];
      Clusters[I] := Clusters[High(Clusters) - I];
      Clusters[High(Clusters) - I] := Temp;
    end;
    DrawText := string.Join('', Clusters);
  end;
  ACanvas.DrawSimpleText(DrawText, Aabb.Left, Baseline, Font, APaint);
  if TGpColor.TryParseCssColorRgba(AItem.DecorationColor, DecoCol) then
    Col := DecoCol;
  Col := AlphaMulSkia(Col, AAlpha);
  Thick := AItem.DecorationThicknessPx;
  if Thick < 1 then
    Thick := 1;
  for I := 0 to High(AItem.DecorationLines) do
  begin
    Line := AItem.DecorationLines[I];
    if Line = 'underline' then
    begin
      if AItem.UnderlineOffsetPx > 0 then
        Y := Baseline + AItem.UnderlineOffsetPx
      else
        Y := Baseline + AItem.FontSizePx * 0.15;
    end
    else if Line = 'overline' then
      Y := Aabb.Top
    else if Line = 'line-through' then
      Y := Baseline - AItem.FontSizePx * 0.2
    else
      Continue;
    PaintBorderRunSkia(ACanvas, APaint, True, Aabb.Left, Y, Aabb.Width, Thick,
      AItem.DecorationStyle, Col, AClip, AHasClip);
  end;
end;

procedure PaintImageSkia(const ACanvas: System.Skia.ISkCanvas; const APaint: System.Skia.ISkPaint;
  const AItem: TGpRenderItem; const AClip: TGpRectF; const AHasClip: Boolean; const AAlpha: Double);
var
  W, H: Integer;
  Pixels: TArray<TGpRgba>;
  Aabb: TGpRectF;
  X0, Y0, X1, Y1, DX, DY, SX, SY: Integer;
begin
  if Length(AItem.ImageBytes) = 0 then Exit;
  if not TGpRendererSoft.DecodeImageBytes(AItem.ImageBytes, W, H, Pixels) then Exit;
  if (W <= 0) or (H <= 0) then Exit;
  var Bounds := AItem.ProjectImageRect(W, H, Aabb);
  if Bounds.IsEmpty then Exit;
  X0 := Round(Bounds.Left);
  Y0 := Round(Bounds.Top);
  X1 := Round(Bounds.Right);
  Y1 := Round(Bounds.Bottom);
  if AHasClip then
  begin
    X0 := Max(X0, Round(AClip.Left));
    Y0 := Max(Y0, Round(AClip.Top));
    X1 := Min(X1, Round(AClip.Left + AClip.Width));
    Y1 := Min(Y1, Round(AClip.Top + AClip.Height));
  end;
  if (X1 <= X0) or (Y1 <= Y0) then Exit;
  for DY := Y0 to Y1 - 1 do
  begin
    SY := Int64(DY - Round(Aabb.Top)) * H div Max(1, Round(Aabb.Bottom) - Round(Aabb.Top));
    if SY >= H then SY := H - 1;
    if SY < 0 then SY := 0;
    for DX := X0 to X1 - 1 do
    begin
      SX := Int64(DX - Round(Aabb.Left)) * W div Max(1, Round(Aabb.Right) - Round(Aabb.Left));
      if SX >= W then SX := W - 1;
      if SX < 0 then SX := 0;
      // staged: one fill per destination pixel
      SkFillRectC(ACanvas, APaint, TGpRectF.Create(DX, DY, 1, 1), nil, 0,
        AlphaMulSkia(Pixels[SY * W + SX], AAlpha), AClip, False);
    end;
  end;
end;

// 41.b: gpRenderSvgShape parity with Gp.RendererSoft.PaintSvgShape
// (staged: 1px stepped strokes, center-sampled fills (no 4x4 AA),
// gradient rects as per-column strips, ellipse stroke band 0.85<V<=1.15).
function LerpRgbaSkia(const A, B: TGpRgba; const AT: Double): TGpRgba;
var
  T: Double;
begin
  T := AT;
  if T < 0 then T := 0;
  if T > 1 then T := 1;
  Result := TGpRgba.Create(
    Round(A.R + (B.R - A.R) * T), Round(A.G + (B.G - A.G) * T),
    Round(A.B + (B.B - A.B) * T), Round(A.A + (B.A - A.A) * T));
end;

procedure PaintSvgSegSkia(const ACanvas: System.Skia.ISkCanvas; const APaint: System.Skia.ISkPaint;
  const AX0, AY0, AX1, AY1: Double; const AColor: TGpRgba;
  const AClip: TGpRectF; const AHasClip: Boolean);
var
  Steps, S: Integer;
  DX, DY: Double;
  PX, PY: Integer;
begin
  DX := AX1 - AX0;
  DY := AY1 - AY0;
  Steps := Round(Max(Abs(DX), Abs(DY)));
  if Steps < 1 then Steps := 1;
  for S := 0 to Steps do
  begin
    PX := Round(AX0 + DX * S / Steps);
    PY := Round(AY0 + DY * S / Steps);
    SkFillRectC(ACanvas, APaint, TGpRectF.Create(PX, PY, 1, 1), nil, 0, AColor, AClip, AHasClip);
  end;
end;

procedure PaintSvgShapeSkia(const ACanvas: System.Skia.ISkCanvas; const APaint: System.Skia.ISkPaint;
  const AItem: TGpRenderItem; const AClip: TGpRectF; const AHasClip: Boolean; const AAlpha: Double);
var
  FillCol, StrokeCol, ColA, ColB: TGpRgba;
  HasFill, HasStroke, IsGrad, Closed, Inside: Boolean;
  R: TGpRectF;
  Pts: TArray<TGpPointF>;
  X, Y, X0, Y0, X1, Y1, I: Integer;
  CX, CY, RX, RY, V: Double;
  MinX, MinY, MaxX, MaxY: Double;

  function ColorAt(const AX: Double): TGpRgba;
  begin
    if IsGrad and (R.Width > 0) then
      Result := LerpRgbaSkia(ColA, ColB, (AX - R.Left) / R.Width)
    else
      Result := FillCol;
  end;

  procedure ClipBounds(var AX0, AY0, AX1, AY1: Integer);
  begin
    if AHasClip then
    begin
      AX0 := Max(AX0, Round(AClip.Left));
      AY0 := Max(AY0, Round(AClip.Top));
      AX1 := Min(AX1, Round(AClip.Left + AClip.Width));
      AY1 := Min(AY1, Round(AClip.Top + AClip.Height));
    end;
  end;

begin
  R := ItemAabbSkia(AItem);
  SetLength(Pts, Length(AItem.Points));
  for I := 0 to High(AItem.Points) do
  begin
    if AItem.HasTransform then
      Pts[I] := TGpPointF.Create(
        AItem.Transform.A * AItem.Points[I].X + AItem.Transform.C * AItem.Points[I].Y + AItem.Transform.E,
        AItem.Transform.B * AItem.Points[I].X + AItem.Transform.D * AItem.Points[I].Y + AItem.Transform.F)
    else
      Pts[I] := TGpPointF.Create(AItem.Points[I].X, AItem.Points[I].Y);
  end;
  IsGrad := Copy(AItem.Color, 1, 5) = 'grad:';
  HasFill := False;
  HasStroke := False;
  FillCol := TGpRgba.Create(0, 0, 0, 255);
  StrokeCol := FillCol;
  ColA := FillCol;
  ColB := FillCol;
  if IsGrad then
  begin
    var Rest := Copy(AItem.Color, 6, MaxInt);
    var ColonP := Pos(':', Rest);
    if ColonP > 0 then
      HasFill := TGpColor.TryParseCssColorRgba(Trim(Copy(Rest, 1, ColonP - 1)), ColA) and
        TGpColor.TryParseCssColorRgba(Trim(Copy(Rest, ColonP + 1, MaxInt)), ColB);
  end
  else if (AItem.Color <> '') and (not SameText(AItem.Color, 'none')) then
    HasFill := TGpColor.TryParseCssColorRgba(AItem.Color, FillCol);
  if (AItem.StrokeColor <> '') and (not SameText(AItem.StrokeColor, 'none')) then
    HasStroke := TGpColor.TryParseCssColorRgba(AItem.StrokeColor, StrokeCol);
  FillCol := AlphaMulSkia(FillCol, AAlpha);
  StrokeCol := AlphaMulSkia(StrokeCol, AAlpha);
  ColA := AlphaMulSkia(ColA, AAlpha);
  ColB := AlphaMulSkia(ColB, AAlpha);
  if AItem.Tag = 'rect' then
  begin
    if IsGrad and HasFill then
    begin
      X0 := Round(R.Left);
      Y0 := Round(R.Top);
      X1 := Round(R.Left + R.Width);
      Y1 := Round(R.Top + R.Height);
      ClipBounds(X0, Y0, X1, Y1);
      for X := X0 to X1 - 1 do
        SkFillRectC(ACanvas, APaint, TGpRectF.Create(X, R.Top, 1, R.Height), nil, 0, ColorAt(X), AClip, AHasClip);
    end
    else if HasFill then
      SkFillRectC(ACanvas, APaint, R, nil, 0, FillCol, AClip, AHasClip);
    if HasStroke then
    begin
      PaintSvgSegSkia(ACanvas, APaint, R.Left, R.Top, R.Left + R.Width, R.Top, StrokeCol, AClip, AHasClip);
      PaintSvgSegSkia(ACanvas, APaint, R.Left + R.Width, R.Top, R.Left + R.Width, R.Top + R.Height, StrokeCol, AClip, AHasClip);
      PaintSvgSegSkia(ACanvas, APaint, R.Left + R.Width, R.Top + R.Height, R.Left, R.Top + R.Height, StrokeCol, AClip, AHasClip);
      PaintSvgSegSkia(ACanvas, APaint, R.Left, R.Top + R.Height, R.Left, R.Top, StrokeCol, AClip, AHasClip);
    end;
    Exit;
  end;
  if (AItem.Tag = 'circle') or (AItem.Tag = 'ellipse') then
  begin
    CX := R.Left + R.Width / 2;
    CY := R.Top + R.Height / 2;
    RX := R.Width / 2;
    RY := R.Height / 2;
    if (RX <= 0) or (RY <= 0) then Exit;
    X0 := Round(R.Left);
    Y0 := Round(R.Top);
    X1 := Round(R.Left + R.Width);
    Y1 := Round(R.Top + R.Height);
    ClipBounds(X0, Y0, X1, Y1);
    for Y := Y0 to Y1 - 1 do
      for X := X0 to X1 - 1 do
      begin
        V := Sqr((X + 0.5 - CX) / RX) + Sqr((Y + 0.5 - CY) / RY);
        if HasFill and (V <= 1) then
          SkFillRectC(ACanvas, APaint, TGpRectF.Create(X, Y, 1, 1), nil, 0, ColorAt(X + 0.5), AClip, AHasClip);
        if HasStroke and (V > 0.85) and (V <= 1.15) then
          SkFillRectC(ACanvas, APaint, TGpRectF.Create(X, Y, 1, 1), nil, 0, StrokeCol, AClip, AHasClip);
      end;
    Exit;
  end;
  if Length(Pts) = 0 then Exit;
  Closed := (AItem.Tag = 'polygon') or
    ((Length(Pts) >= 2) and (Abs(Pts[0].X - Pts[High(Pts)].X) < 0.001) and
     (Abs(Pts[0].Y - Pts[High(Pts)].Y) < 0.001));
  if (HasFill and (AItem.Tag = 'polygon')) or (HasFill and (AItem.Tag = 'path') and Closed) then
  begin
    MinX := Pts[0].X;
    MaxX := MinX;
    MinY := Pts[0].Y;
    MaxY := MinY;
    for I := 1 to High(Pts) do
    begin
      if Pts[I].X < MinX then MinX := Pts[I].X;
      if Pts[I].X > MaxX then MaxX := Pts[I].X;
      if Pts[I].Y < MinY then MinY := Pts[I].Y;
      if Pts[I].Y > MaxY then MaxY := Pts[I].Y;
    end;
    X0 := Round(MinX);
    Y0 := Round(MinY);
    X1 := Round(MaxX);
    Y1 := Round(MaxY);
    ClipBounds(X0, Y0, X1, Y1);
    for Y := Y0 to Y1 - 1 do
      for X := X0 to X1 - 1 do
      begin
        Inside := False;
        for I := 0 to High(Pts) - 1 do
        begin
          var Xi := Pts[I].X;
          var Yi := Pts[I].Y;
          var Xj := Pts[I + 1].X;
          var Yj := Pts[I + 1].Y;
          if ((Yi > Y + 0.5) <> (Yj > Y + 0.5)) and
             (X + 0.5 < (Xj - Xi) * (Y + 0.5 - Yi) / (Yj - Yi) + Xi) then
            Inside := not Inside;
        end;
        if Inside then
          SkFillRectC(ACanvas, APaint, TGpRectF.Create(X, Y, 1, 1), nil, 0, ColorAt(X + 0.5), AClip, AHasClip);
      end;
  end;
  if HasStroke or ((AItem.Tag = 'line') and (not HasFill)) then
  begin
    var SegCol := StrokeCol;
    if (AItem.Tag = 'line') and not HasStroke then
      SegCol := FillCol;
    for I := 1 to High(Pts) do
      PaintSvgSegSkia(ACanvas, APaint, Pts[I - 1].X, Pts[I - 1].Y, Pts[I].X, Pts[I].Y, SegCol, AClip, AHasClip);
    if Closed and (Length(Pts) >= 2) then
      PaintSvgSegSkia(ACanvas, APaint, Pts[High(Pts)].X, Pts[High(Pts)].Y, Pts[0].X, Pts[0].Y, SegCol, AClip, AHasClip);
  end;
end;

class function TGpRendererSkiaDelphi.RenderToCanvas(const ADisplayList: TGpDisplayList;
  const ACanvas: System.Skia.ISkCanvas; const AClear: TGpRgba): Boolean;
var
  I: Integer;
  It: TGpRenderItem;
  Col: TGpRgba;
  Paint: System.Skia.ISkPaint;
  ClipStack: TArray<TGpRectF>;
  AlphaStack: TArray<Double>;
  CurClip: TGpRectF;
  HasClip: Boolean;
  CurAlpha: Double;
  ShadowRect: TGpRectF;
begin
  Result := False;
  if ACanvas = nil then Exit;
  try
    ACanvas.Clear(SkColor(AClear));
    Paint := System.Skia.TSkPaint.Create;
    Paint.Style := System.Skia.TSkPaintStyle.Fill;
    Paint.AntiAlias := False;
    ClipStack := nil;
    AlphaStack := nil;
    // staged paint order: display-list order (39.d kinds added;
    // opacity applied per-item via paint alpha, not true groups)
    for I := 0 to ADisplayList.Count - 1 do
    begin
      It := ADisplayList.Item(I);
      HasClip := Length(ClipStack) > 0;
      if HasClip then
        CurClip := ClipStack[High(ClipStack)];
      CurAlpha := 1;
      var AI: Integer;
      for AI := 0 to High(AlphaStack) do
        CurAlpha := CurAlpha * AlphaStack[AI];
      case It.Kind of
        gpRenderBackground:
          if TGpColor.TryParseCssColorRgba(It.Color, Col) then
            SkFillRectC(ACanvas, Paint, ItemAabbSkia(It), It.CornerRadius, 0,
              AlphaMulSkia(Col, CurAlpha), CurClip, HasClip);
        gpRenderBorder:
          PaintBorderSkia(ACanvas, Paint, It, CurClip, HasClip, CurAlpha);
        gpRenderSvgShape:
          if Length(It.SvgContours) = 0 then
            PaintSvgShapeSkia(ACanvas, Paint, It, CurClip, HasClip, CurAlpha)
           else if not TGpSvgSkia.TryPaintSvgPathSkia(ACanvas, It, CurClip, HasClip, CurAlpha) then
          begin
            var Bounds := ACanvas.GetLocalClipBounds;
            RasterSvgGeometry(It, TGpRectF.Create(Bounds.Left, Bounds.Top, Bounds.Width, Bounds.Height),
              procedure(X, Y: Integer; const AColor: TGpRgba)
              begin
                SkFillRectC(ACanvas, Paint, TGpRectF.Create(X, Y, 1, 1), nil, 0,
                  AlphaMulSkia(AColor, CurAlpha), CurClip, HasClip);
              end);
          end;
        gpRenderSvgEffect:
          if not TGpSvgSkia.TryPaintEffect(ACanvas, It, CurClip, HasClip, CurAlpha) then
          begin
            var Bounds := ACanvas.GetLocalClipBounds;
            TGpSvgEffectRaster.Composite(It, TGpRectF.Create(Bounds.Left, Bounds.Top, Bounds.Width, Bounds.Height),
              procedure(X, Y: Integer; const AColor: TGpRgba)
              begin
                SkFillRectC(ACanvas, Paint, TGpRectF.Create(X, Y, 1, 1), nil, 0,
                  AlphaMulSkia(AColor, CurAlpha), CurClip, HasClip);
              end);
          end;
        gpRenderText:
          PaintTextSkia(ACanvas, Paint, It, CurClip, HasClip, CurAlpha);
        gpRenderImage:
          PaintImageSkia(ACanvas, Paint, It, CurClip, HasClip, CurAlpha);
        gpRenderBoxShadow:
          if (not It.ShadowInset) and TGpColor.TryParseCssColorRgba(It.ShadowColor, Col) then
          begin
            ShadowRect := ItemAabbSkia(It);
            ShadowRect.Left := ShadowRect.Left - It.ShadowSpread + It.ShadowOffsetX;
            ShadowRect.Top := ShadowRect.Top - It.ShadowSpread + It.ShadowOffsetY;
            ShadowRect.Width := ShadowRect.Width + 2 * It.ShadowSpread;
            ShadowRect.Height := ShadowRect.Height + 2 * It.ShadowSpread;
            SkFillRectC(ACanvas, Paint, ShadowRect, It.CornerRadius, It.ShadowSpread,
              AlphaMulSkia(Col, CurAlpha), CurClip, HasClip);
          end;
        gpRenderSelection, gpRenderCaret:
          if TGpColor.TryParseCssColorRgba(It.Color, Col) then
            SkFillRectC(ACanvas, Paint, ItemAabbSkia(It), It.CornerRadius, 0,
              AlphaMulSkia(Col, CurAlpha), CurClip, HasClip);
        gpRenderScrollbar:
          begin
            if TGpColor.TryParseCssColorRgba(It.Color, Col) then
              SkFillRectC(ACanvas, Paint, ItemAabbSkia(It), nil, 0,
                AlphaMulSkia(Col, CurAlpha), CurClip, HasClip);
            if TGpColor.TryParseCssColorRgba(It.StrokeColor, Col) then
            begin
              var ThumbItem := It;
              ThumbItem.Rect := It.ThumbRect;
              SkFillRectC(ACanvas, Paint, ItemAabbSkia(ThumbItem), nil, 0,
                AlphaMulSkia(Col, CurAlpha), CurClip, HasClip);
            end;
          end;
        gpRenderClip:
          begin
            var CR := ItemAabbSkia(It);
            if It.ClipAxes <> [gpScrollHorizontal, gpScrollVertical] then
            begin
              var Bounds := ACanvas.GetLocalClipBounds;
              CR := It.ClipRectWithin(CR, TGpRectF.Create(Bounds.Left, Bounds.Top, Bounds.Width, Bounds.Height));
            end;
            if HasClip then
              CR := IntersectRectSkia(CR, CurClip);
            SetLength(ClipStack, Length(ClipStack) + 1);
            ClipStack[High(ClipStack)] := CR;
          end;
        gpRenderClipEnd:
          if Length(ClipStack) > 0 then
            SetLength(ClipStack, Length(ClipStack) - 1);
        gpRenderOpacityGroup:
          begin
            SetLength(AlphaStack, Length(AlphaStack) + 1);
            AlphaStack[High(AlphaStack)] := It.Opacity;
          end;
        gpRenderOpacityEnd:
          if Length(AlphaStack) > 0 then
            SetLength(AlphaStack, Length(AlphaStack) - 1);
      end;
    end;
    Result := True;
  except
    Result := False; // no exceptions across boundaries
  end;
end;

class function TGpRendererSkiaDelphi.RenderToBitmap(const ADisplayList: TGpDisplayList; const AWidth, AHeight: Integer;
  const AClear: TGpRgba; const ABitmap: Vcl.Graphics.TBitmap): Boolean;
var
  W, H: Integer;
  DL: TGpDisplayList;
  Clr: TGpRgba;
  Drawn: Boolean;
begin
  Result := False;
  if ABitmap = nil then Exit;
  W := AWidth; H := AHeight;
  if W < 0 then W := 0;
  if H < 0 then H := 0;
  DL := ADisplayList; Clr := AClear; Drawn := False;
  try
    ABitmap.PixelFormat := pf32bit;
    ABitmap.SetSize(W, H);
    Vcl.Skia.SkiaDraw(ABitmap,
      procedure(const ACanvas: System.Skia.ISkCanvas)
      begin
        Drawn := RenderToCanvas(DL, ACanvas, Clr);
      end, True);
    Result := Drawn;
  except
    Result := False; // no exceptions across boundaries
  end;
end;

// ---------- 39.c Skia image decoder sink (PNG/JPEG/GIF/WebP...) ----------
// Linking this unit registers the Skia sink as TGpImageDecoder.Sink.
// TSkImage.MakeFromEncoded decodes via Skia codecs; pixels are read
// back as unpremultiplied RGBA8888. First frame only (staged).

type
  TGpSkiaImageSink = class(TInterfacedObject, IGpImageSink)
  public
    function DecodeImage(const ABytes: TBytes; out AWidth, AHeight: Integer;
      out APixels: TArray<TGpRgba>): Boolean;
  end;

var
  // held through an interface ref only (see Gp.Image.Vcl)
  GSkiaImageSink: IGpImageSink;

function TGpSkiaImageSink.DecodeImage(const ABytes: TBytes; out AWidth, AHeight: Integer;
  out APixels: TArray<TGpRgba>): Boolean;
var
  Img: System.Skia.ISkImage;
  Info: System.Skia.TSkImageInfo;
  Raw: TBytes;
  I: Integer;
begin
  AWidth := 0;
  AHeight := 0;
  APixels := nil;
  Result := False;
  if Length(ABytes) = 0 then Exit;
  try
    Img := System.Skia.TSkImage.MakeFromEncoded(ABytes);
  except
    Exit; // corrupt/unsupported stream: decode failure (no exception escapes)
  end;
  if Img = nil then Exit;
  if (Img.Width <= 0) or (Img.Height <= 0) then Exit;
  AWidth := Img.Width;
  AHeight := Img.Height;
  SetLength(Raw, AWidth * AHeight * 4);
  Info := System.Skia.TSkImageInfo.Create(AWidth, AHeight,
    System.Skia.TSkColorType.RGBA8888, System.Skia.TSkAlphaType.Unpremul);
  try
    if not Img.ReadPixels(Info, @Raw[0], NativeUInt(AWidth * 4)) then Exit;
  except
    Exit;
  end;
  SetLength(APixels, AWidth * AHeight);
  for I := 0 to High(APixels) do
    APixels[I] := TGpRgba.Create(Raw[I * 4], Raw[I * 4 + 1], Raw[I * 4 + 2], Raw[I * 4 + 3]);
  Result := True;
end;

// VCL bitmap sink registration (see Gp.RendererVcl.TGpVclRendererKind):
// linking this unit makes gpVclSkia selectable, e.g. by
// TGuppyBrowser.RendererKind in Gp.Browser.Vcl.
type
  TGpSkiaBitmapSink = class(TInterfacedObject, IGpVclBitmapSink)
  public
    function RenderToBitmap(const ADisplayList: TGpDisplayList; const AWidth, AHeight: Integer;
      const AClear: TGpRgba; const ABitmap: Vcl.Graphics.TBitmap): Boolean;
  end;

var
  GSkiaBitmapSink: IGpVclBitmapSink;

function TGpSkiaBitmapSink.RenderToBitmap(const ADisplayList: TGpDisplayList;
  const AWidth, AHeight: Integer; const AClear: TGpRgba;
  const ABitmap: Vcl.Graphics.TBitmap): Boolean;
begin
  Result := TGpRendererSkiaDelphi.RenderToBitmap(ADisplayList, AWidth, AHeight, AClear, ABitmap);
end;

initialization
  GSkiaImageSink := TGpSkiaImageSink.Create;
  TGpImageDecoder.Sink := GSkiaImageSink;
  GSkiaBitmapSink := TGpSkiaBitmapSink.Create;
  TGpVclRendererSinks.Skia := GSkiaBitmapSink;

finalization
  if TGpImageDecoder.Sink = GSkiaImageSink then
    TGpImageDecoder.Sink := nil;
  GSkiaImageSink := nil;
  if TGpVclRendererSinks.Skia = GSkiaBitmapSink then
    TGpVclRendererSinks.Skia := nil;
  GSkiaBitmapSink := nil;

end.
