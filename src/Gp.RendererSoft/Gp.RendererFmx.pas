{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

unit Gp.RendererFmx;

// Gp.RendererFmx - optional output-only FMX sink (Phase 5 step 41; no Gecko).
// Renders a Gp.Render display list onto a FMX.Graphics.TCanvas using FMX canvas
// primitives (Clear + FillRect; BeginScene/EndScene); the FMX framework chooses
// the actual rendering technology (Direct2D / GPU / Skia / software). No engine
// pixel copying. Staged: backgrounds/borders/decorations via
// fills, text via FillText, images via decoded 1x1 fills (slow, staged),
// SVG paths use native FMX or Skia draws where supported.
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
    // render display list onto an FMX canvas; framework picks rendering backend; false on failure.
    // ADoClear=False skips the full-canvas Clear (for controls painting
    // inside a framework frame - clearing would erase siblings).
    class function RenderToCanvas(const ADisplayList: TGpDisplayList; const ACanvas: FMX.Graphics.TCanvas;
      const AWidth, AHeight: Integer; const AClear: TGpRgba; const ADoClear: Boolean = True): Boolean; static;
    // render display list into an existing FMX bitmap (its canvas); width/height set; false on failure
    class function RenderToBitmap(const ADisplayList: TGpDisplayList; const AWidth, AHeight: Integer;
      const AClear: TGpRgba; const ABitmap: FMX.Graphics.TBitmap): Boolean; static;
    // render display list into a newly created FMX bitmap; nil on failure (caller owns; Free)
    class function CreateBitmap(const ADisplayList: TGpDisplayList; const AWidth, AHeight: Integer;
      const AClear: TGpRgba): FMX.Graphics.TBitmap; static;
  end;

implementation

uses
  System.Math.Vectors, System.Skia, FMX.Skia, FMX.Skia.Canvas, Gp.Layout, Gp.Svg.Skia, Gp.Svg.EffectRaster
  {$IFDEF MSWINDOWS}, FMX.Canvas.D2D{$ENDIF};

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

function AlphaMul(const AColor: TGpRgba; const AFactor: Double): TGpRgba;
begin
  Result := AColor;
  Result.A := Byte(Max(0, Min(255, Round(AColor.A * AFactor))));
end;

function IntersectRectF(const A, B: TRectF): TRectF;
begin
  Result := Default(TRectF);
  Result.Left := Max(A.Left, B.Left);
  Result.Top := Max(A.Top, B.Top);
  Result.Right := Min(A.Right, B.Right);
  Result.Bottom := Min(A.Bottom, B.Bottom);
  if Result.Right < Result.Left then Result.Right := Result.Left;
  if Result.Bottom < Result.Top then Result.Bottom := Result.Top;
end;

function ItemAabbFmx(const AItem: TGpRenderItem): TRectF;
var
  Pts: array[0..3] of TPointF;
  I: Integer;
  MinX, MinY, MaxX, MaxY: Single;
  function Xf(const AX, AY: Single): TPointF;
  begin
    if AItem.HasTransform then
      Result := TPointF.Create(AItem.Transform.A * AX + AItem.Transform.C * AY + AItem.Transform.E,
        AItem.Transform.B * AX + AItem.Transform.D * AY + AItem.Transform.F)
    else
      Result := TPointF.Create(AX, AY);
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
  Result := RectF(MinX, MinY, MaxX, MaxY);
end;

procedure FmxFillRectC(const ACanvas: FMX.Graphics.TCanvas; const ARect: TRectF;
  const AColor: TGpRgba; const AClip: TRectF; const AHasClip: Boolean);
var
  R: TRectF;
begin
  R := ARect;
  if AHasClip then
    R := IntersectRectF(R, AClip);
  if (R.Right <= R.Left) or (R.Bottom <= R.Top) then Exit;
  ACanvas.Fill.Kind := TBrushKind.Solid;
  ACanvas.Fill.Color := FmxColor(AColor);
  ACanvas.FillRect(R, 1.0);
end;

procedure FmxFillRect(const ACanvas: FMX.Graphics.TCanvas; const AX, AY, AW, AH: Single;
  const AColor: TGpRgba);
begin
  if (AW <= 0) or (AH <= 0) then Exit;
  ACanvas.Fill.Kind := TBrushKind.Solid;
  ACanvas.Fill.Color := FmxColor(AColor);
  ACanvas.FillRect(RectF(AX, AY, AX + AW, AY + AH), 1.0);
end;

procedure FmxFillRounded(const ACanvas: FMX.Graphics.TCanvas; const ARect: TRectF;
  const ARadius: TArray<Double>; const ADelta: Double; const AColor: TGpRgba;
  const AClip: TRectF; const AHasClip: Boolean);
var
  R: TRectF;
  RX, RY: Single;
  Corners: TCorners;
  I: Integer;
begin
  R := ARect;
  if AHasClip then
    R := IntersectRectF(R, AClip);
  if (R.Right <= R.Left) or (R.Bottom <= R.Top) then Exit;
  RX := 0;
  RY := 0;
  Corners := [];
  for I := 0 to 3 do
  begin
    if (I * 2) < Length(ARadius) then
      RX := Max(RX, ARadius[I * 2] + ADelta);
    if (I * 2 + 1) < Length(ARadius) then
      RY := Max(RY, ARadius[I * 2 + 1] + ADelta);
    if ((I * 2) < Length(ARadius)) and ((ARadius[I * 2] + ADelta) > 0) then
      Corners := Corners + [TCorner(I)];
  end;
  if RX <= 0 then RX := 0.001;
  if RY <= 0 then RY := 0.001;
  ACanvas.Fill.Kind := TBrushKind.Solid;
  ACanvas.Fill.Color := FmxColor(AColor);
  // staged: uniform ellipse radii (max per axis), per-corner presence
  ACanvas.FillRect(R, RX, RY, Corners, 1.0);
end;

procedure PaintBorderRunFmx(const ACanvas: FMX.Graphics.TCanvas; const AHoriz: Boolean;
  const AX, AY, ALength, AThickness: Single; const AStyle: string; const AColor: TGpRgba;
  const AClip: TRectF; const AHasClip: Boolean);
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
        FmxFillRectC(ACanvas, RectF(AX + Pos, AY, AX + Pos + System.Math.Min(DashLen, ALength - Pos), AY + AThickness), AColor, AClip, AHasClip)
      else
        FmxFillRectC(ACanvas, RectF(AX, AY + Pos, AX + AThickness, AY + Pos + System.Math.Min(DashLen, ALength - Pos)), AColor, AClip, AHasClip);
      Pos := Pos + Step;
    end;
    Exit;
  end;
  if AHoriz then
    FmxFillRectC(ACanvas, RectF(AX, AY, AX + ALength, AY + AThickness), AColor, AClip, AHasClip)
  else
    FmxFillRectC(ACanvas, RectF(AX, AY, AX + AThickness, AY + ALength), AColor, AClip, AHasClip);
end;

procedure PaintBorderFmx(const ACanvas: FMX.Graphics.TCanvas; const AItem: TGpRenderItem;
  const AClip: TRectF; const AHasClip: Boolean; const AAlpha: Double);
var
  R: TGpRectF;
  Col: TGpRgba;
  WT, WR, WB, WL, I: Integer;
  StyleV: string;
begin
  if Length(AItem.BorderWidths) < 4 then Exit;
  var Aabb := ItemAabbFmx(AItem); // staged: borders on the transform AABB
  R := TGpRectF.Create(Aabb.Left, Aabb.Top, Aabb.Right - Aabb.Left, Aabb.Bottom - Aabb.Top);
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
    Col := AlphaMul(Col, AAlpha);
    case I of
      0:
        PaintBorderRunFmx(ACanvas, True, R.Left, R.Top, R.Width, WT, StyleV, Col, AClip, AHasClip);
      1:
        PaintBorderRunFmx(ACanvas, False, R.Left + R.Width - WR, R.Top + WT,
          R.Height - WT - WB, WR, StyleV, Col, AClip, AHasClip);
      2:
        PaintBorderRunFmx(ACanvas, True, R.Left, R.Top + R.Height - WB, R.Width, WB, StyleV, Col, AClip, AHasClip);
    else
      PaintBorderRunFmx(ACanvas, False, R.Left, R.Top + WT, R.Height - WT - WB, WL, StyleV, Col, AClip, AHasClip);
    end;
  end;
end;

procedure PaintDecorationFmx(const ACanvas: FMX.Graphics.TCanvas; const AItem: TGpRenderItem;
  const AColor: TGpRgba; const ALine: string; const AClip: TRectF; const AHasClip: Boolean);
var
  Thick, Y: Single;
  Baseline: Single;
  Aabb: TRectF;
begin
  Thick := AItem.DecorationThicknessPx;
  if Thick < 1 then
    Thick := 1;
  Aabb := ItemAabbFmx(AItem);
  // Baseline follows the centered glyph line box (canvas font is still
  // set from PaintTextFmx): approx. ascent+leading/2 as 0.8 of line height.
  var LineH := ACanvas.TextHeight(AItem.Text);
  Baseline := Aabb.Top + Max(0, (Aabb.Height - LineH) / 2) + LineH * 0.8;
  if AItem.HasBaseline then
    Baseline := Aabb.Top + AItem.BaselineOffset;
  if ALine = 'underline' then
  begin
    if AItem.UnderlineOffsetPx > 0 then
      Y := Baseline + AItem.UnderlineOffsetPx
    else
      Y := Baseline + AItem.FontSizePx * 0.15;
  end
  else if ALine = 'overline' then
    Y := Aabb.Top
  else if ALine = 'line-through' then
    Y := Baseline - AItem.FontSizePx * 0.2
  else
    Exit;
  PaintBorderRunFmx(ACanvas, True, Aabb.Left, Y, Aabb.Right - Aabb.Left, Thick,
    AItem.DecorationStyle, AColor, AClip, AHasClip);
end;

// 41.b: gpRenderSvgShape parity with Gp.RendererSoft.PaintSvgShape
// (staged: 1px stepped strokes, center-sampled fills (no 4x4 AA),
// gradient rects as per-column strips, ellipse stroke band 0.85<V<=1.15).
function LerpRgbaFmx(const A, B: TGpRgba; const AT: Double): TGpRgba;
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

procedure PaintSvgSegFmx(const ACanvas: FMX.Graphics.TCanvas; const AX0, AY0, AX1, AY1: Double;
  const AColor: TGpRgba; const AClip: TRectF; const AHasClip: Boolean);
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
    FmxFillRectC(ACanvas, RectF(PX, PY, PX + 1, PY + 1), AColor, AClip, AHasClip);
  end;
end;

procedure PaintSvgShapeFmx(const ACanvas: FMX.Graphics.TCanvas; const AItem: TGpRenderItem;
  const AClip: TRectF; const AHasClip: Boolean; const AAlpha: Double);
var
  FillCol, StrokeCol, ColA, ColB: TGpRgba;
  HasFill, HasStroke, IsGrad, Closed, Inside: Boolean;
  R: TRectF;
  Pts: TArray<TPointF>;
  X, Y, X0, Y0, X1, Y1, I: Integer;
  CX, CY, RX, RY, V: Double;
  MinX, MinY, MaxX, MaxY: Double;

  function ColorAt(const AX: Double): TGpRgba;
  begin
    if IsGrad and (R.Right > R.Left) then
      Result := LerpRgbaFmx(ColA, ColB, (AX - R.Left) / (R.Right - R.Left))
    else
      Result := FillCol;
  end;

  procedure ClipBounds(var AX0, AY0, AX1, AY1: Integer);
  begin
    if AHasClip then
    begin
      AX0 := Max(AX0, Round(AClip.Left));
      AY0 := Max(AY0, Round(AClip.Top));
      AX1 := Min(AX1, Round(AClip.Right));
      AY1 := Min(AY1, Round(AClip.Bottom));
    end;
  end;

begin
  R := ItemAabbFmx(AItem);
  SetLength(Pts, Length(AItem.Points));
  for I := 0 to High(AItem.Points) do
  begin
    if AItem.HasTransform then
      Pts[I] := TPointF.Create(
        AItem.Transform.A * AItem.Points[I].X + AItem.Transform.C * AItem.Points[I].Y + AItem.Transform.E,
        AItem.Transform.B * AItem.Points[I].X + AItem.Transform.D * AItem.Points[I].Y + AItem.Transform.F)
    else
      Pts[I] := TPointF.Create(AItem.Points[I].X, AItem.Points[I].Y);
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
  FillCol := AlphaMul(FillCol, AAlpha);
  StrokeCol := AlphaMul(StrokeCol, AAlpha);
  ColA := AlphaMul(ColA, AAlpha);
  ColB := AlphaMul(ColB, AAlpha);
  if AItem.Tag = 'rect' then
  begin
    if IsGrad and HasFill then
    begin
      X0 := Round(R.Left);
      Y0 := Round(R.Top);
      X1 := Round(R.Right);
      Y1 := Round(R.Bottom);
      ClipBounds(X0, Y0, X1, Y1);
      for X := X0 to X1 - 1 do
        FmxFillRectC(ACanvas, RectF(X, R.Top, X + 1, R.Bottom), ColorAt(X), AClip, AHasClip);
    end
    else if HasFill then
      FmxFillRectC(ACanvas, R, FillCol, AClip, AHasClip);
    if HasStroke then
    begin
      PaintSvgSegFmx(ACanvas, R.Left, R.Top, R.Right, R.Top, StrokeCol, AClip, AHasClip);
      PaintSvgSegFmx(ACanvas, R.Right, R.Top, R.Right, R.Bottom, StrokeCol, AClip, AHasClip);
      PaintSvgSegFmx(ACanvas, R.Right, R.Bottom, R.Left, R.Bottom, StrokeCol, AClip, AHasClip);
      PaintSvgSegFmx(ACanvas, R.Left, R.Bottom, R.Left, R.Top, StrokeCol, AClip, AHasClip);
    end;
    Exit;
  end;
  if (AItem.Tag = 'circle') or (AItem.Tag = 'ellipse') then
  begin
    CX := (R.Left + R.Right) / 2;
    CY := (R.Top + R.Bottom) / 2;
    RX := (R.Right - R.Left) / 2;
    RY := (R.Bottom - R.Top) / 2;
    if (RX <= 0) or (RY <= 0) then Exit;
    X0 := Round(R.Left);
    Y0 := Round(R.Top);
    X1 := Round(R.Right);
    Y1 := Round(R.Bottom);
    ClipBounds(X0, Y0, X1, Y1);
    for Y := Y0 to Y1 - 1 do
      for X := X0 to X1 - 1 do
      begin
        V := Sqr((X + 0.5 - CX) / RX) + Sqr((Y + 0.5 - CY) / RY);
        if HasFill and (V <= 1) then
          FmxFillRectC(ACanvas, RectF(X, Y, X + 1, Y + 1), ColorAt(X + 0.5), AClip, AHasClip);
        if HasStroke and (V > 0.85) and (V <= 1.15) then
          FmxFillRectC(ACanvas, RectF(X, Y, X + 1, Y + 1), StrokeCol, AClip, AHasClip);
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
          FmxFillRectC(ACanvas, RectF(X, Y, X + 1, Y + 1), ColorAt(X + 0.5), AClip, AHasClip);
      end;
  end;
  if HasStroke or ((AItem.Tag = 'line') and (not HasFill)) then
  begin
    var SegCol := StrokeCol;
    if (AItem.Tag = 'line') and not HasStroke then
      SegCol := FillCol;
    for I := 1 to High(Pts) do
      PaintSvgSegFmx(ACanvas, Pts[I - 1].X, Pts[I - 1].Y, Pts[I].X, Pts[I].Y, SegCol, AClip, AHasClip);
    if Closed and (Length(Pts) >= 2) then
      PaintSvgSegFmx(ACanvas, Pts[High(Pts)].X, Pts[High(Pts)].Y, Pts[0].X, Pts[0].Y, SegCol, AClip, AHasClip);
  end;
end;

procedure PaintTextFmx(const ACanvas: FMX.Graphics.TCanvas; const AItem: TGpRenderItem;
  const AClip: TRectF; const AHasClip: Boolean; const AAlpha: Double);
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
  Face := ResolveGenericFamily(Face);
  Styles := [];
  if AItem.FontWeightInt >= 600 then
    Styles := Styles + [TFontStyle.fsBold];
  if (AItem.FontStyleStr = 'italic') or (AItem.FontStyleStr = 'oblique') then
    Styles := Styles + [TFontStyle.fsItalic];
  if Face <> '' then
    ACanvas.Font.Family := Face;
  // FMX Font.Size is in canvas units (DIP, i.e. CSS px at 96 DPI on the
  // D2D/GDIP backends), unlike VCL point sizes: assign the px size as-is.
  if AItem.FontSizePx > 0 then
    ACanvas.Font.Size := AItem.FontSizePx;
  ACanvas.Font.Style := Styles;
  Col := AlphaMul(Col, AAlpha);
  ACanvas.Fill.Kind := TBrushKind.Solid;
  ACanvas.Fill.Color := FmxColor(Col);
  var TextRect := ItemAabbFmx(AItem);
  // FillText clips glyphs to its rect, but the fragment rect is measured
  // by the framework-free engine (0.5em fallback with no font sink), so
  // it can be narrower/shorter than the real glyph run. Grow the rect to
  // the FMX-measured run (anchor: fragment top-left); only an explicit
  // clip may shrink it.
  var MeasuredW := ACanvas.TextWidth(AItem.Text);
  if MeasuredW > TextRect.Width then
    TextRect.Right := TextRect.Left + MeasuredW;
  var MeasuredH := ACanvas.TextHeight(AItem.Text);
  if AItem.HasBaseline then
  begin
    TextRect.Top := TextRect.Top + AItem.BaselineOffset - MeasuredH * 0.8;
    TextRect.Bottom := TextRect.Top + MeasuredH;
  end
  else if MeasuredH > TextRect.Height then
    TextRect.Bottom := TextRect.Top + MeasuredH;
  if AHasClip then
    TextRect := IntersectRectF(TextRect, AClip);
  // Vertically centered in the fragment rect (like the GDI sink centering
  // its text-metric cell), not top-aligned: same line box placement in
  // every renderer. When the rect was grown above, center == top.
  var Flags: TFillTextFlags := [];
  var Alignment := TTextAlign.Leading;
  if AItem.RightToLeft then
  begin
    Include(Flags, TFillTextFlag.RightToLeft);
    Alignment := TTextAlign.Trailing;
  end;
  ACanvas.FillText(TextRect, AItem.Text, False, 1.0, Flags, Alignment, TTextAlign.Center);
  if TGpColor.TryParseCssColorRgba(AItem.DecorationColor, DecoCol) then
    Col := DecoCol;
  Col := AlphaMul(Col, AAlpha);
  for I := 0 to High(AItem.DecorationLines) do
    PaintDecorationFmx(ACanvas, AItem, Col, AItem.DecorationLines[I], AClip, AHasClip);
end;

procedure PaintImageFmx(const ACanvas: FMX.Graphics.TCanvas; const AItem: TGpRenderItem;
  const AClip: TRectF; const AHasClip: Boolean; const AAlpha: Double);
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
    X1 := Min(X1, Round(AClip.Right));
    Y1 := Min(Y1, Round(AClip.Bottom));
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
      // staged: one fill per destination pixel (slow for large images)
      FmxFillRect(ACanvas, DX, DY, 1, 1, AlphaMul(Pixels[SY * W + SX], AAlpha));
    end;
  end;
end;

function TrySvgBrushFmx(const ABrush: TBrush; const AColor: string; const AGradient: TGpSvgGradient;
  const AUserToLayout: TGpMatrix; const ABounds: TRectF; const AOpacity: Double;
  const ADirect2D: Boolean): Boolean;
var
  Color: TGpRgba;
begin
  Result := True;
  if AOpacity <= 0 then
    Exit;
  if Length(AGradient.Stops) = 0 then
  begin
    if not TGpColor.TryParseCssColorRgba(AColor, Color) then
      Exit;
  end
  else if not AGradient.TrySolidColor(Color) then
  begin
    if not ADirect2D or AGradient.Radial or (AGradient.Spread = 'repeat') or
      (AGradient.Spread = 'reflect') or (ABounds.Width <= 0) or (ABounds.Height <= 0) then
      Exit(False);
    // Project the SVG gradient parameter into path space. Mapping just the
    // endpoints would change the gradient under a shear or nonuniform scale.
    var UserToGradient := AGradient.Inverse * AUserToLayout;
    var DX := AGradient.EndPoint.X - AGradient.StartPoint.X;
    var DY := AGradient.EndPoint.Y - AGradient.StartPoint.Y;
    var GX := UserToGradient.A * DX + UserToGradient.B * DY;
    var GY := UserToGradient.C * DX + UserToGradient.D * DY;
    var Norm := Sqr(GX) + Sqr(GY);
    if Norm <= 0 then
      Exit(False);
    var Start := UserToGradient.TransformPoint(TGpPointF.Create(ABounds.Left, ABounds.Top));
    var Offset := ((AGradient.StartPoint.X - Start.X) * DX +
      (AGradient.StartPoint.Y - Start.Y) * DY) / Norm;
    var Extent := Offset + (Sqr(DX) + Sqr(DY)) / Norm;
    ABrush.Kind := TBrushKind.Gradient;
    ABrush.Gradient.Style := TGradientStyle.Linear;
    ABrush.Gradient.StartPosition.Point := PointF(GX * Offset / ABounds.Width, GY * Offset / ABounds.Height);
    ABrush.Gradient.StopPosition.Point := PointF(GX * Extent / ABounds.Width, GY * Extent / ABounds.Height);
    ABrush.Gradient.Points.Clear;
    for var Stop in AGradient.Stops do
    begin
      var Point := TGradientPoint(ABrush.Gradient.Points.Add);
      Point.Offset := Stop.Offset;
      Point.Color := FmxColor(AlphaMul(Stop.Color, AOpacity));
    end;
    Exit;
  end;
  ABrush.Kind := TBrushKind.Solid;
  ABrush.Color := FmxColor(AlphaMul(Color, AOpacity));
end;

function TryPaintSvgPathFmx(const ACanvas: TCanvas; const AItem: TGpRenderItem;
  const AClip: TRectF; const AHasClip: Boolean; const AAlpha: Double): Boolean;
var
  LayoutToUser, UserToCanvas: TGpMatrix;
  First, Last: Integer;
  Closed: Boolean;
begin
  if (AHasClip and AClip.IsEmpty) or (Length(AItem.Points) < 2) or (AAlpha <= 0) then
    Exit(True);
  if ACanvas is TSkCanvasCustom then
  begin
    var Skia := TSkCanvasCustom(ACanvas);
    if Skia.Canvas = nil then
      Exit(False);
    Exit(TGpSvgSkia.TryPaintSvgPathSkia(Skia.Canvas, AItem,
      TGpRectF.Create(AClip.Left, AClip.Top, AClip.Width, AClip.Height),
      AHasClip, AAlpha, (Skia as IModulateCanvas).ModulateColor));
  end;
  if (Length(AItem.SvgClips) <> 0) or (AItem.SvgScene <> nil) or (Length(AItem.ImageBytes) > 0) or
    (AItem.SvgFillGradient.FocalRadius > 0) or (AItem.SvgStrokeGradient.FocalRadius > 0) or
    not AItem.TrySvgTransforms(LayoutToUser, UserToCanvas) then
    Exit(False);
  var Direct2D := {$IFDEF MSWINDOWS}ACanvas is TCustomCanvasD2D{$ELSE}False{$ENDIF};
  var Path := TPathData.Create;
  var Fill: TBrush := nil;
  var Stroke: TStrokeBrush := nil;
  try
    var AllClosed := True;
    for var I := 0 to High(AItem.SvgContours) do
    begin
      AItem.SvgContourRange(I, First, Last, Closed);
      if Last <= First then
        Continue;
      var P := LayoutToUser.TransformPoint(AItem.Points[First]);
      Path.MoveTo(PointF(P.X, P.Y));
      if Closed then
        Dec(Last);
      for var J := First + 1 to Last do
      begin
        P := LayoutToUser.TransformPoint(AItem.Points[J]);
        Path.LineTo(PointF(P.X, P.Y));
      end;
      if Closed then
        Path.ClosePath
      else
        AllClosed := False;
    end;
    if Path.Count < 2 then
      Exit(True);
    var Bounds := Path.GetBounds;
    Fill := TBrush.Create(TBrushKind.None, 0);
    if not TrySvgBrushFmx(Fill, AItem.Color, AItem.SvgFillGradient, AItem.SvgMatrix,
      Bounds, AAlpha * AItem.SvgFillOpacity, Direct2D) then
      Exit(False);
    // FMX cannot select the fill rule. Basic convex shapes agree under both rules.
    if (Fill.Kind <> TBrushKind.None) and not (AItem.SvgEvenOdd and Direct2D) and
      ((Length(AItem.SvgContours) <> 1) or
      ((AItem.Tag <> 'rect') and (AItem.Tag <> 'circle') and (AItem.Tag <> 'ellipse'))) then
      Exit(False);
    if AItem.SvgStrokeWidth > 0 then
    begin
      Stroke := TStrokeBrush.Create(TBrushKind.None, 0);
      if not TrySvgBrushFmx(Stroke, AItem.StrokeColor, AItem.SvgStrokeGradient, AItem.SvgMatrix,
        Bounds, AAlpha * AItem.SvgStrokeOpacity, Direct2D) then
        Exit(False);
      // FMX's flat cap maps to a square cap on Direct2D.
      if (Stroke.Kind <> TBrushKind.None) and not AllClosed then
        Exit(False);
      Stroke.Thickness := AItem.SvgStrokeWidth;
      Stroke.Join := TStrokeJoin.Miter;
    end;
    var State := ACanvas.SaveState;
    try
      if AHasClip then
        ACanvas.IntersectClipRect(AClip);
      ACanvas.SetMatrix(TGpSvgSkia.SvgCanvasMatrix(UserToCanvas) * ACanvas.Matrix);
      if Fill.Kind <> TBrushKind.None then
        ACanvas.FillPath(Path, 1, Fill);
      if (Stroke <> nil) and (Stroke.Kind <> TBrushKind.None) then
        ACanvas.DrawPath(Path, 1, Stroke);
    finally
      ACanvas.RestoreState(State);
    end;
    Result := True;
  finally
    Stroke.Free;
    Fill.Free;
    Path.Free;
  end;
end;

class function TGpRendererFmx.RenderToCanvas(const ADisplayList: TGpDisplayList; const ACanvas: FMX.Graphics.TCanvas;
  const AWidth, AHeight: Integer; const AClear: TGpRgba; const ADoClear: Boolean): Boolean;
var
  I: Integer;
  It: TGpRenderItem;
  Col: TGpRgba;
  R: TRectF;
  ClipStack: TArray<TRectF>;
  AlphaStack: TArray<Double>;
  CurClip: TRectF;
  HasClip: Boolean;
  CurAlpha: Double;
  ShadowRect: TRectF;
begin
  Result := False;
  if ACanvas = nil then Exit;
  try
    if not ACanvas.BeginScene then Exit;
    try
      if ADoClear then
        ACanvas.Clear(FmxColor(AClear));
      ClipStack := nil;
      AlphaStack := nil;
      // staged paint order: display-list order (39.d kinds added;
      // opacity applied as per-item alpha, not true groups)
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
            begin
              Col := AlphaMul(Col, CurAlpha);
              R := ItemAabbFmx(It);
              if Length(It.CornerRadius) > 0 then
                FmxFillRounded(ACanvas, R, It.CornerRadius, 0, Col, CurClip, HasClip)
              else
                FmxFillRectC(ACanvas, R, Col, CurClip, HasClip);
            end;
          gpRenderBorder:
            PaintBorderFmx(ACanvas, It, CurClip, HasClip, CurAlpha);
          gpRenderSvgShape:
            if Length(It.SvgContours) = 0 then
              PaintSvgShapeFmx(ACanvas, It, CurClip, HasClip, CurAlpha)
            else if not TryPaintSvgPathFmx(ACanvas, It, CurClip, HasClip, CurAlpha) then
              RasterSvgGeometry(It, TGpRectF.Create(0, 0, AWidth, AHeight),
                procedure(X, Y: Integer; const AColor: TGpRgba)
                begin
                  FmxFillRectC(ACanvas, RectF(X, Y, X + 1, Y + 1),
                    AlphaMul(AColor, CurAlpha), CurClip, HasClip);
                end);
          gpRenderSvgEffect:
            begin
              var Clip := TGpRectF.Create(CurClip.Left, CurClip.Top, CurClip.Width, CurClip.Height);
              if not (ACanvas is TSkCanvasCustom) or
                not TGpSvgSkia.TryPaintEffect(TSkCanvasCustom(ACanvas).Canvas, It, Clip, HasClip, CurAlpha,
                  (TSkCanvasCustom(ACanvas) as IModulateCanvas).ModulateColor) then
                TGpSvgEffectRaster.Composite(It, TGpRectF.Create(0, 0, AWidth, AHeight),
                  procedure(X, Y: Integer; const AColor: TGpRgba)
                  begin
                    FmxFillRectC(ACanvas, RectF(X, Y, X + 1, Y + 1),
                      AlphaMul(AColor, CurAlpha), CurClip, HasClip);
                  end);
            end;
          gpRenderText:
            PaintTextFmx(ACanvas, It, CurClip, HasClip, CurAlpha);
          gpRenderImage:
            PaintImageFmx(ACanvas, It, CurClip, HasClip, CurAlpha);
          gpRenderBoxShadow:
            if (not It.ShadowInset) and TGpColor.TryParseCssColorRgba(It.ShadowColor, Col) then
            begin
              ShadowRect := ItemAabbFmx(It);
              ShadowRect.Left := ShadowRect.Left - It.ShadowSpread + It.ShadowOffsetX;
              ShadowRect.Top := ShadowRect.Top - It.ShadowSpread + It.ShadowOffsetY;
              ShadowRect.Right := ShadowRect.Right + It.ShadowSpread + It.ShadowOffsetX;
              ShadowRect.Bottom := ShadowRect.Bottom + It.ShadowSpread + It.ShadowOffsetY;
              FmxFillRounded(ACanvas, ShadowRect, It.CornerRadius, It.ShadowSpread,
                AlphaMul(Col, CurAlpha), CurClip, HasClip);
            end;
          gpRenderSelection, gpRenderCaret:
            if TGpColor.TryParseCssColorRgba(It.Color, Col) then
            begin
              Col := AlphaMul(Col, CurAlpha);
              R := ItemAabbFmx(It);
              if Length(It.CornerRadius) > 0 then
                FmxFillRounded(ACanvas, R, It.CornerRadius, 0, Col, CurClip, HasClip)
              else
                FmxFillRectC(ACanvas, R, Col, CurClip, HasClip);
            end;
          gpRenderScrollbar:
            begin
              if TGpColor.TryParseCssColorRgba(It.Color, Col) then
                FmxFillRectC(ACanvas, ItemAabbFmx(It), AlphaMul(Col, CurAlpha), CurClip, HasClip);
              if TGpColor.TryParseCssColorRgba(It.StrokeColor, Col) then
              begin
                var ThumbItem := It;
                ThumbItem.Rect := It.ThumbRect;
                FmxFillRectC(ACanvas, ItemAabbFmx(ThumbItem), AlphaMul(Col, CurAlpha), CurClip, HasClip);
              end;
            end;
          gpRenderClip:
            begin
              R := ItemAabbFmx(It);
              var CR := It.ClipRectWithin(TGpRectF.Create(R.Left, R.Top, R.Width, R.Height),
                TGpRectF.Create(0, 0, AWidth, AHeight));
              R := RectF(CR.Left, CR.Top, CR.Right, CR.Bottom);
              if HasClip then
                R := IntersectRectF(R, CurClip);
              SetLength(ClipStack, Length(ClipStack) + 1);
              ClipStack[High(ClipStack)] := R;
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
