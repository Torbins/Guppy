{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

unit Gp.RendererDirect2D;

// Gp.RendererDirect2D - optional output-only Direct2D sink (Phase 5 step 41; no Gecko).
// Renders a Gp.Render display list onto a Vcl.Direct2D.TDirect2DCanvas using
// Direct2D canvas primitives; uses Gp.Color, existing VCL Direct2D bindings (Vcl.Direct2D /
// Winapi.D2D1), no hand-written D2D bindings. Output only; not engine.
// FMX already exposes Direct2D via FMX.Canvas.D2D + FMX framework backend selection.
// Staged: backgrounds/borders/decorations via fills, text via
// TextOut (glyph alpha dropped: VCL Font.Color has no alpha channel),
// images via decoded 1x1 fills (slow, staged), SVG shapes via stepped
// 1px segments and center-sampled fills (41.b).
// Linking this unit also registers a WIC image-decoder sink (39.c).

{$ALIGN 8}
{$MINENUMSIZE 4}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

interface

uses
  Gp.Color, System.SysUtils, System.Classes, System.Math, System.Types, Winapi.Windows, Winapi.D2D1, Winapi.Wincodec, Winapi.ActiveX, Vcl.Direct2D, Vcl.Graphics, Gp.Types, Gp.Layout, Gp.Render, Gp.RendererSoft, Gp.RendererVcl;

type
  TGpRendererDirect2D = record
  public
    // SVG uses native geometry/brushes. An HWND canvas can use a hardware target.
    // Returns false on failure or when Direct2D is unsupported.
    class function RenderToCanvas(const ADisplayList: TGpDisplayList; const ACanvas: Vcl.Direct2D.TDirect2DCanvas;
      const AClear: TGpRgba): Boolean; static;
    // render display list into an existing VCL bitmap via offscreen Direct2D canvas; false on failure
    class function RenderToBitmap(const ADisplayList: TGpDisplayList; const AWidth, AHeight: Integer;
      const AClear: TGpRgba; const ABitmap: Vcl.Graphics.TBitmap): Boolean; static;
    // true if Direct2D is available on this system
    class function Supported: Boolean; static;
  end;

implementation

uses
  Gp.Svg.EffectRaster;

function D2DColor(const AColor: TGpRgba): TD2D1ColorF;
begin
  Result := D2D1ColorF(AColor.R / 255.0, AColor.G / 255.0, AColor.B / 255.0, AColor.A / 255.0);
end;

function VclColor(const AColor: TGpRgba): Vcl.Graphics.TColor;
begin
  Result := Vcl.Graphics.TColor(AColor.R or (AColor.G shl 8) or (AColor.B shl 16));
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

function AlphaMulD2D(const AColor: TGpRgba; const AFactor: Double): TGpRgba;
begin
  Result := AColor;
  Result.A := Byte(Max(0, Min(255, Round(AColor.A * AFactor))));
end;

function IntersectRectGp(const A, B: TGpRectF): TGpRectF;
var
  L, T, Rr, Btm: Double;
begin
  L := Max(A.Left, B.Left);
  T := Max(A.Top, B.Top);
  Rr := Min(A.Left + A.Width, B.Left + B.Width);
  Btm := Min(A.Top + A.Height, B.Top + B.Height);
  Result := TGpRectF.Create(L, T, Max(0, Rr - L), Max(0, Btm - T));
end;

function ItemAabbD2D(const AItem: TGpRenderItem): TGpRectF;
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

// clipped fill with optional uniform corner radius (max per axis, staged);
// uses a D2D brush so the color alpha (incl. opacity groups) applies
procedure D2DFillRectC(const ACanvas: Vcl.Direct2D.TDirect2DCanvas; const ARect: TGpRectF;
  const ARadius: TArray<Double>; const ADelta: Double; const AColor: TGpRgba;
  const AClip: TGpRectF; const AHasClip: Boolean);
var
  R: TGpRectF;
  DR: TD2D1RectF;
  Brush: ID2D1SolidColorBrush;
  RX, RY: Single;
  I: Integer;
  Rounded: TD2D1RoundedRect;
begin
  DR := Default(TD2D1RectF);
  Rounded := Default(TD2D1RoundedRect);
  R := ARect;
  if AHasClip then
    R := IntersectRectGp(R, AClip);
  if (R.Width <= 0) or (R.Height <= 0) then Exit;
  DR.left := Single(R.Left); DR.top := Single(R.Top);
  DR.right := Single(R.Left + R.Width); DR.bottom := Single(R.Top + R.Height);
  RX := 0;
  RY := 0;
  for I := 0 to 3 do
  begin
    if (I * 2) < Length(ARadius) then
      RX := Max(RX, Single(ARadius[I * 2] + ADelta));
    if (I * 2 + 1) < Length(ARadius) then
      RY := Max(RY, Single(ARadius[I * 2 + 1] + ADelta));
  end;
  if Assigned(ACanvas.RenderTarget) and ((RX > 0) or (RY > 0)) then
  begin
    Rounded.rect := DR;
    Rounded.radiusX := RX;
    Rounded.radiusY := RY;
    ACanvas.RenderTarget.CreateSolidColorBrush(D2DColor(AColor), nil, Brush);
    ACanvas.RenderTarget.FillRoundedRectangle(Rounded, Brush);
  end
  else if Assigned(ACanvas.RenderTarget) then
  begin
    ACanvas.RenderTarget.CreateSolidColorBrush(D2DColor(AColor), nil, Brush);
    ACanvas.RenderTarget.FillRectangle(DR, Brush);
  end
  else
  begin
    ACanvas.Brush.Style := bsSolid;
    ACanvas.Brush.Color := VclColor(AColor);
    ACanvas.FillRectangle(DR);
  end;
end;

procedure D2DFillRect(const ACanvas: Vcl.Direct2D.TDirect2DCanvas;
  const AX, AY, AW, AH: Single; const AColor: TGpRgba);
var
  R: TD2D1RectF;
begin
  R := Default(TD2D1RectF);
  if (AW <= 0) or (AH <= 0) then Exit;
  R.left := AX; R.top := AY; R.right := AX + AW; R.bottom := AY + AH;
  ACanvas.Brush.Style := bsSolid;
  ACanvas.Brush.Color := VclColor(AColor);
  ACanvas.FillRectangle(R);
end;

procedure PaintBorderRunD2D(const ACanvas: Vcl.Direct2D.TDirect2DCanvas; const AHoriz: Boolean;
  const AX, AY, ALength, AThickness: Single; const AStyle: string; const AColor: TGpRgba;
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
        D2DFillRectC(ACanvas, TGpRectF.Create(AX + Pos, AY, System.Math.Min(DashLen, ALength - Pos), AThickness), nil, 0, AColor, AClip, AHasClip)
      else
        D2DFillRectC(ACanvas, TGpRectF.Create(AX, AY + Pos, AThickness, System.Math.Min(DashLen, ALength - Pos)), nil, 0, AColor, AClip, AHasClip);
      Pos := Pos + Step;
    end;
    Exit;
  end;
  if AHoriz then
    D2DFillRectC(ACanvas, TGpRectF.Create(AX, AY, ALength, AThickness), nil, 0, AColor, AClip, AHasClip)
  else
    D2DFillRectC(ACanvas, TGpRectF.Create(AX, AY, AThickness, ALength), nil, 0, AColor, AClip, AHasClip);
end;

procedure PaintBorderD2D(const ACanvas: Vcl.Direct2D.TDirect2DCanvas; const AItem: TGpRenderItem;
  const AClip: TGpRectF; const AHasClip: Boolean; const AAlpha: Double);
var
  R: TGpRectF;
  Col: TGpRgba;
  WT, WR, WB, WL, I: Integer;
  StyleV: string;
begin
  if Length(AItem.BorderWidths) < 4 then Exit;
  R := ItemAabbD2D(AItem); // staged: borders on the transform AABB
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
    Col := AlphaMulD2D(Col, AAlpha);
    case I of
      0:
        PaintBorderRunD2D(ACanvas, True, R.Left, R.Top, R.Width, WT, StyleV, Col, AClip, AHasClip);
      1:
        PaintBorderRunD2D(ACanvas, False, R.Left + R.Width - WR, R.Top + WT,
          R.Height - WT - WB, WR, StyleV, Col, AClip, AHasClip);
      2:
        PaintBorderRunD2D(ACanvas, True, R.Left, R.Top + R.Height - WB, R.Width, WB, StyleV, Col, AClip, AHasClip);
    else
      PaintBorderRunD2D(ACanvas, False, R.Left, R.Top + WT, R.Height - WT - WB, WL, StyleV, Col, AClip, AHasClip);
    end;
  end;
end;

procedure PaintTextD2D(const ACanvas: Vcl.Direct2D.TDirect2DCanvas; const AItem: TGpRenderItem;
  const AClip: TGpRectF; const AHasClip: Boolean; const AAlpha: Double);
var
  Col, DecoCol: TGpRgba;
  Face: string;
  Styles: Vcl.Graphics.TFontStyles;
  Baseline, Y, Thick: Single;
  Aabb: TGpRectF;
  I: Integer;
  Line: string;
begin
  if not TGpColor.TryParseCssColorRgba(AItem.Color, Col) then
    Col := TGpRgba.Create(0, 0, 0, 255);
  Face := AItem.FaceFamily;
  if Face = '' then
    Face := FirstFamilyName(AItem.FontFamily);
  Face := ResolveGenericFamily(Face);
  if Face <> '' then
    ACanvas.Font.Name := Face;
  // TDirect2DFont.Size is in points (its setter/getter convert via
  // PixelsPerInch/72 and DirectWrite receives size*PPI/72), so assigning
  // the CSS px size to Size renders at 96/72x. Height is the pixel cell
  // height on the same framework font object; use it (still no direct
  // Winapi.D2D1/DWrite font calls here).
  if AItem.FontSizePx > 0 then
    ACanvas.Font.Height := -Round(AItem.FontSizePx);
  Styles := [];
  if AItem.FontWeightInt >= 600 then
    Styles := Styles + [Vcl.Graphics.TFontStyle.fsBold];
  if (AItem.FontStyleStr = 'italic') or (AItem.FontStyleStr = 'oblique') then
    Styles := Styles + [Vcl.Graphics.TFontStyle.fsItalic];
  ACanvas.Font.Style := Styles;
  // staged (41.b): glyph alpha is dropped (VCL Font.Color has no alpha
  // channel); decoration colors below do honor the group alpha.
  ACanvas.Font.Color := VclColor(Col);
  // TDirect2DCanvas.TextOut fills the text rect with the canvas Brush
  // unless Brush.Style is bsClear (default brush is solid white), which
  // painted opaque boxes behind every text run. Text has no background
  // in CSS painting here - backgrounds are separate display items.
  ACanvas.Brush.Style := bsClear;
  Aabb := ItemAabbD2D(AItem);
  // Center the framework-measured line box in the fragment rect (like the
  // GDI sink centers its text-metric cell) instead of centering on the em
  // size, which placed the DWrite line box lower than in the other sinks.
  var TextH := ACanvas.TextHeight(AItem.Text);
  var TextY := Aabb.Top + Max(0, (Aabb.Height - TextH) / 2);
  Baseline := TextY + TextH * 0.8; // approximate ascent of the DirectWrite line box
  if AItem.HasBaseline then
  begin
    Baseline := Aabb.Top + AItem.BaselineOffset;
    TextY := Baseline - TextH * 0.8;
  end;
  ACanvas.TextOut(Round(Aabb.Left), Round(TextY), AItem.Text);
  if TGpColor.TryParseCssColorRgba(AItem.DecorationColor, DecoCol) then
    Col := DecoCol;
  Col := AlphaMulD2D(Col, AAlpha);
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
    PaintBorderRunD2D(ACanvas, True, Aabb.Left, Y, Aabb.Width, Thick,
      AItem.DecorationStyle, Col, AClip, AHasClip);
  end;
end;

procedure PaintImageD2D(const ACanvas: Vcl.Direct2D.TDirect2DCanvas; const AItem: TGpRenderItem;
  const AClip: TGpRectF; const AHasClip: Boolean; const AAlpha: Double);
var
  W, H: Integer;
  Pixels: TArray<TGpRgba>;
  X0, Y0, X1, Y1, DX, DY, SX, SY: Integer;
begin
  if Length(AItem.ImageBytes) = 0 then Exit;
  if not TGpRendererSoft.DecodeImageBytes(AItem.ImageBytes, W, H, Pixels) then Exit;
  if (W <= 0) or (H <= 0) then Exit;
  var Aabb: TGpRectF;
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
      // staged: one fill per destination pixel (slow for large images)
      D2DFillRectC(ACanvas, TGpRectF.Create(DX, DY, 1, 1), nil, 0,
        AlphaMulD2D(Pixels[SY * W + SX], AAlpha), AClip, False);
    end;
  end;
end;

// 41.b: gpRenderSvgShape parity with Gp.RendererSoft.PaintSvgShape
// (staged: 1px stepped strokes, center-sampled fills (no 4x4 AA),
// gradient rects as per-column strips, ellipse stroke band 0.85<V<=1.15).
function LerpRgbaD2D(const A, B: TGpRgba; const AT: Double): TGpRgba;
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

procedure PaintSvgSegD2D(const ACanvas: Vcl.Direct2D.TDirect2DCanvas; const AX0, AY0, AX1, AY1: Double;
  const AColor: TGpRgba; const AClip: TGpRectF; const AHasClip: Boolean);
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
    D2DFillRectC(ACanvas, TGpRectF.Create(PX, PY, 1, 1), nil, 0, AColor, AClip, AHasClip);
  end;
end;

procedure PaintSvgShapeD2D(const ACanvas: Vcl.Direct2D.TDirect2DCanvas; const AItem: TGpRenderItem;
  const AClip: TGpRectF; const AHasClip: Boolean; const AAlpha: Double);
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
      Result := LerpRgbaD2D(ColA, ColB, (AX - R.Left) / R.Width)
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
  R := ItemAabbD2D(AItem);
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
  FillCol := AlphaMulD2D(FillCol, AAlpha);
  StrokeCol := AlphaMulD2D(StrokeCol, AAlpha);
  ColA := AlphaMulD2D(ColA, AAlpha);
  ColB := AlphaMulD2D(ColB, AAlpha);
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
        D2DFillRectC(ACanvas, TGpRectF.Create(X, R.Top, 1, R.Height), nil, 0, ColorAt(X), AClip, AHasClip);
    end
    else if HasFill then
      D2DFillRectC(ACanvas, R, nil, 0, FillCol, AClip, AHasClip);
    if HasStroke then
    begin
      PaintSvgSegD2D(ACanvas, R.Left, R.Top, R.Left + R.Width, R.Top, StrokeCol, AClip, AHasClip);
      PaintSvgSegD2D(ACanvas, R.Left + R.Width, R.Top, R.Left + R.Width, R.Top + R.Height, StrokeCol, AClip, AHasClip);
      PaintSvgSegD2D(ACanvas, R.Left + R.Width, R.Top + R.Height, R.Left, R.Top + R.Height, StrokeCol, AClip, AHasClip);
      PaintSvgSegD2D(ACanvas, R.Left, R.Top + R.Height, R.Left, R.Top, StrokeCol, AClip, AHasClip);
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
          D2DFillRectC(ACanvas, TGpRectF.Create(X, Y, 1, 1), nil, 0, ColorAt(X + 0.5), AClip, AHasClip);
        if HasStroke and (V > 0.85) and (V <= 1.15) then
          D2DFillRectC(ACanvas, TGpRectF.Create(X, Y, 1, 1), nil, 0, StrokeCol, AClip, AHasClip);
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
          D2DFillRectC(ACanvas, TGpRectF.Create(X, Y, 1, 1), nil, 0, ColorAt(X + 0.5), AClip, AHasClip);
      end;
  end;
  if HasStroke or ((AItem.Tag = 'line') and (not HasFill)) then
  begin
    var SegCol := StrokeCol;
    if (AItem.Tag = 'line') and not HasStroke then
      SegCol := FillCol;
    for I := 1 to High(Pts) do
      PaintSvgSegD2D(ACanvas, Pts[I - 1].X, Pts[I - 1].Y, Pts[I].X, Pts[I].Y, SegCol, AClip, AHasClip);
    if Closed and (Length(Pts) >= 2) then
      PaintSvgSegD2D(ACanvas, Pts[High(Pts)].X, Pts[High(Pts)].Y, Pts[0].X, Pts[0].Y, SegCol, AClip, AHasClip);
  end;
end;

class function TGpRendererDirect2D.Supported: Boolean;
begin
  Result := Vcl.Direct2D.TDirect2DCanvas.Supported;
end;

function D2DSvgMatrix(const AValue: TGpMatrix): TD2D1Matrix3x2F;
begin
  Result._11 := AValue.A;
  Result._12 := AValue.B;
  Result._21 := AValue.C;
  Result._22 := AValue.D;
  Result._31 := AValue.E;
  Result._32 := AValue.F;
end;

function TrySvgBrushD2D(const ATarget: ID2D1RenderTarget; const AColor: string;
  const AGradient: TGpSvgGradient; const AUserToLayout: TGpMatrix; const AOpacity: Double;
  out ABrush: ID2D1Brush): Boolean;
var
  Color: TGpRgba;
  GradientToUser: TGpMatrix;
  Stops: TArray<TD2D1GradientStop>;
  Collection: ID2D1GradientStopCollection;
  Solid: ID2D1SolidColorBrush;
  Linear: ID2D1LinearGradientBrush;
  Radial: ID2D1RadialGradientBrush;
  LinearProps: TD2D1LinearGradientBrushProperties;
  RadialProps: TD2D1RadialGradientBrushProperties;
begin
  Result := True;
  ABrush := nil;
  if AOpacity <= 0 then
    Exit;
  if (Length(AGradient.Stops) = 0) or AGradient.TrySolidColor(Color) then
  begin
    if (Length(AGradient.Stops) = 0) and not TGpColor.TryParseCssColorRgba(AColor, Color) then
      Exit;
    if Failed(ATarget.CreateSolidColorBrush(D2DColor(Color), nil, Solid)) then
      Exit(False);
    ABrush := Solid;
  end
  else
  begin
    if not (AGradient.Inverse * AUserToLayout).TryInverse(GradientToUser) then
      Exit(False);
    var Extend: TD2D1ExtendMode := D2D1_EXTEND_MODE_CLAMP;
    if AGradient.Spread = 'repeat' then
      Extend := D2D1_EXTEND_MODE_WRAP
    else if AGradient.Spread = 'reflect' then
      Extend := D2D1_EXTEND_MODE_MIRROR;
    SetLength(Stops, Length(AGradient.Stops));
    for var I := 0 to High(Stops) do
    begin
      Stops[I].position := AGradient.Stops[I].Offset;
      Stops[I].color := D2DColor(AGradient.Stops[I].Color);
    end;
    if Failed(ATarget.CreateGradientStopCollection(@Stops[0], Length(Stops),
      D2D1_GAMMA_2_2, Extend, Collection)) then
      Exit(False);
    if AGradient.Radial then
    begin
      var Focus := AGradient.FocusOffset;
      RadialProps.center := D2D1PointF(AGradient.EndPoint.X, AGradient.EndPoint.Y);
      RadialProps.gradientOriginOffset := D2D1PointF(Focus.X, Focus.Y);
      RadialProps.radiusX := AGradient.Radius;
      RadialProps.radiusY := AGradient.Radius;
      if Failed(ATarget.CreateRadialGradientBrush(RadialProps, nil, Collection, Radial)) then
        Exit(False);
      ABrush := Radial;
    end
    else
    begin
      LinearProps.startPoint := D2D1PointF(AGradient.StartPoint.X, AGradient.StartPoint.Y);
      LinearProps.endPoint := D2D1PointF(AGradient.EndPoint.X, AGradient.EndPoint.Y);
      if Failed(ATarget.CreateLinearGradientBrush(LinearProps, nil, Collection, Linear)) then
        Exit(False);
      ABrush := Linear;
    end;
    ABrush.SetTransform(D2DSvgMatrix(GradientToUser));
  end;
  ABrush.SetOpacity(AOpacity);
end;

function TryPaintSvgPathD2D(const ATarget: ID2D1RenderTarget; const AItem: TGpRenderItem;
  const AClip: TGpRectF; const AHasClip: Boolean; const AAlpha: Double): Boolean;
var
  LayoutToUser, UserToCanvas: TGpMatrix;
  Factory: ID2D1Factory;
  Path: ID2D1PathGeometry;
  Sink: ID2D1GeometrySink;
  Fill, Stroke: ID2D1Brush;
  Previous: TD2D1Matrix3x2F;
  Clip: TD2D1RectF;
  First, Last: Integer;
  Closed: Boolean;
begin
  Result := True;
  if (AHasClip and AClip.IsEmpty) or (Length(AItem.Points) < 2) then
    Exit;
  if (Length(AItem.SvgClips) <> 0) or (AItem.SvgScene <> nil) or (Length(AItem.ImageBytes) > 0) or
    (AItem.SvgFillGradient.FocalRadius > 0) or (AItem.SvgStrokeGradient.FocalRadius > 0) or
    not AItem.TrySvgTransforms(LayoutToUser, UserToCanvas) then
    Exit(False);
  if not TrySvgBrushD2D(ATarget, AItem.Color, AItem.SvgFillGradient, AItem.SvgMatrix,
    AAlpha * AItem.SvgFillOpacity, Fill) then
    Exit(False);
  if AItem.SvgStrokeWidth > 0 then
    if not TrySvgBrushD2D(ATarget, AItem.StrokeColor, AItem.SvgStrokeGradient, AItem.SvgMatrix,
      AAlpha * AItem.SvgStrokeOpacity, Stroke) then
      Exit(False);
  if (Fill = nil) and (Stroke = nil) then
    Exit;
  ATarget.GetFactory(Factory);
  if (Factory = nil) or Failed(Factory.CreatePathGeometry(Path)) or Failed(Path.Open(Sink)) then
    Exit(False);
  if AItem.SvgEvenOdd then
    Sink.SetFillMode(D2D1_FILL_MODE_ALTERNATE)
  else
    Sink.SetFillMode(D2D1_FILL_MODE_WINDING);
  for var I := 0 to High(AItem.SvgContours) do
  begin
    AItem.SvgContourRange(I, First, Last, Closed);
    if Last <= First then
      Continue;
    var P := LayoutToUser.TransformPoint(AItem.Points[First]);
    Sink.BeginFigure(D2D1PointF(P.X, P.Y), D2D1_FIGURE_BEGIN_FILLED);
    if Closed then
      Dec(Last);
    for var J := First + 1 to Last do
    begin
      P := LayoutToUser.TransformPoint(AItem.Points[J]);
      Sink.AddLine(D2D1PointF(P.X, P.Y));
    end;
    if Closed then
      Sink.EndFigure(D2D1_FIGURE_END_CLOSED)
    else
      Sink.EndFigure(D2D1_FIGURE_END_OPEN);
  end;
  if Failed(Sink.Close) then
    Exit(False);
  ATarget.GetTransform(Previous);
  if AHasClip then
  begin
    Clip.left := AClip.Left;
    Clip.top := AClip.Top;
    Clip.right := AClip.Right;
    Clip.bottom := AClip.Bottom;
    ATarget.PushAxisAlignedClip(Clip, D2D1_ANTIALIAS_MODE_PER_PRIMITIVE);
  end;
  try
    ATarget.SetTransform(D2DSvgMatrix(UserToCanvas) * Previous);
    if Fill <> nil then
      ATarget.FillGeometry(Path, Fill);
    if Stroke <> nil then
      ATarget.DrawGeometry(Path, Stroke, AItem.SvgStrokeWidth);
  finally
    ATarget.SetTransform(Previous);
    if AHasClip then
      ATarget.PopAxisAlignedClip;
  end;
end;

class function TGpRendererDirect2D.RenderToCanvas(const ADisplayList: TGpDisplayList;
  const ACanvas: Vcl.Direct2D.TDirect2DCanvas; const AClear: TGpRgba): Boolean;
var
  I: Integer;
  It: TGpRenderItem;
  Col: TGpRgba;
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
    ACanvas.BeginDraw;
    try
      if Assigned(ACanvas.RenderTarget) then
        ACanvas.RenderTarget.Clear(D2DColor(AClear));
      ClipStack := nil;
      AlphaStack := nil;
      // staged paint order: display-list order (39.d kinds added;
      // opacity applied per-item via D2D brush alpha; text alpha staged out)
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
              D2DFillRectC(ACanvas, ItemAabbD2D(It), It.CornerRadius, 0,
                AlphaMulD2D(Col, CurAlpha), CurClip, HasClip);
          gpRenderBorder:
            PaintBorderD2D(ACanvas, It, CurClip, HasClip, CurAlpha);
          gpRenderSvgShape:
            if Length(It.SvgContours) = 0 then
              PaintSvgShapeD2D(ACanvas, It, CurClip, HasClip, CurAlpha)
             else if Assigned(ACanvas.RenderTarget) and
               not TryPaintSvgPathD2D(ACanvas.RenderTarget, It, CurClip, HasClip, CurAlpha) then
            begin
              var Size: TD2D1SizeF;
              ACanvas.RenderTarget.GetSize(Size);
              RasterSvgGeometry(It, TGpRectF.Create(0, 0, Size.Width, Size.Height),
                procedure(X, Y: Integer; const AColor: TGpRgba)
                begin
                  D2DFillRectC(ACanvas, TGpRectF.Create(X, Y, 1, 1), nil, 0,
                    AlphaMulD2D(AColor, CurAlpha), CurClip, HasClip);
                end);
            end;
          gpRenderSvgEffect:
            if Assigned(ACanvas.RenderTarget) then
            begin
              var Size: TD2D1SizeF;
              ACanvas.RenderTarget.GetSize(Size);
              var Bounds := TGpRectF.Create(0, 0, Size.Width, Size.Height);
              if HasClip then
                Bounds := Bounds.Intersect(CurClip);
              TGpSvgEffectRaster.Composite(It, Bounds,
                procedure(X, Y: Integer; const AColor: TGpRgba)
                begin
                  D2DFillRectC(ACanvas, TGpRectF.Create(X, Y, 1, 1), nil, 0,
                    AlphaMulD2D(AColor, CurAlpha), CurClip, HasClip);
                end);
            end;
          gpRenderText:
            PaintTextD2D(ACanvas, It, CurClip, HasClip, CurAlpha);
          gpRenderImage:
            PaintImageD2D(ACanvas, It, CurClip, HasClip, CurAlpha);
          gpRenderBoxShadow:
            if (not It.ShadowInset) and TGpColor.TryParseCssColorRgba(It.ShadowColor, Col) then
            begin
              ShadowRect := ItemAabbD2D(It);
              ShadowRect.Left := ShadowRect.Left - It.ShadowSpread + It.ShadowOffsetX;
              ShadowRect.Top := ShadowRect.Top - It.ShadowSpread + It.ShadowOffsetY;
              ShadowRect.Width := ShadowRect.Width + 2 * It.ShadowSpread;
              ShadowRect.Height := ShadowRect.Height + 2 * It.ShadowSpread;
              D2DFillRectC(ACanvas, ShadowRect, It.CornerRadius, It.ShadowSpread,
                AlphaMulD2D(Col, CurAlpha), CurClip, HasClip);
            end;
          gpRenderSelection, gpRenderCaret:
            if TGpColor.TryParseCssColorRgba(It.Color, Col) then
              D2DFillRectC(ACanvas, ItemAabbD2D(It), It.CornerRadius, 0,
                AlphaMulD2D(Col, CurAlpha), CurClip, HasClip);
          gpRenderScrollbar:
            begin
              if TGpColor.TryParseCssColorRgba(It.Color, Col) then
                D2DFillRectC(ACanvas, ItemAabbD2D(It), nil, 0,
                  AlphaMulD2D(Col, CurAlpha), CurClip, HasClip);
              if TGpColor.TryParseCssColorRgba(It.StrokeColor, Col) then
              begin
                var ThumbItem := It;
                ThumbItem.Rect := It.ThumbRect;
                D2DFillRectC(ACanvas, ItemAabbD2D(ThumbItem), nil, 0,
                  AlphaMulD2D(Col, CurAlpha), CurClip, HasClip);
              end;
            end;
          gpRenderClip:
            begin
               var CR := ItemAabbD2D(It);
              if It.ClipAxes <> [gpScrollHorizontal, gpScrollVertical] then
              begin
                var Size: TD2D1SizeF;
                ACanvas.RenderTarget.GetSize(Size);
                CR := It.ClipRectWithin(CR, TGpRectF.Create(0, 0, Size.Width, Size.Height));
              end;
               if HasClip then
                CR := IntersectRectGp(CR, CurClip);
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
    finally
      ACanvas.EndDraw;
    end;
  except
    Result := False; // no exceptions across boundaries
  end;
end;

class function TGpRendererDirect2D.RenderToBitmap(const ADisplayList: TGpDisplayList; const AWidth, AHeight: Integer;
  const AClear: TGpRgba; const ABitmap: Vcl.Graphics.TBitmap): Boolean;
var
  D2D: Vcl.Direct2D.TDirect2DCanvas;
  W, H: Integer;
  Sub: TRect;
begin
  Result := False;
  if ABitmap = nil then Exit;
  W := AWidth; H := AHeight;
  if W < 0 then W := 0;
  if H < 0 then H := 0;
  try
    ABitmap.PixelFormat := pf32bit;
    ABitmap.SetSize(W, H);
    Sub := TRect.Create(0, 0, W, H);
    D2D := Vcl.Direct2D.TDirect2DCanvas.Create(ABitmap.Canvas.Handle, Sub);
    try
      Result := RenderToCanvas(ADisplayList, D2D, AClear);
    finally
      D2D.Free;
    end;
  except
    Result := False; // no exceptions across boundaries
  end;
end;

// ---------- 39.c WIC image decoder sink (PNG/JPEG/GIF/WebP/BMP...) ----------
// Linking this unit registers the WIC sink as TGpImageDecoder.Sink.
// Windows Imaging Component decodes via IWICImagingFactory; pixels are
// converted to 32bpp RGBA. First frame only (animated GIF/WebP staged).

type
  TGpWicImageSink = class(TInterfacedObject, IGpImageSink)
  public
    function DecodeImage(const ABytes: TBytes; out AWidth, AHeight: Integer;
      out APixels: TArray<TGpRgba>): Boolean;
  end;

var
  // held through an interface ref only (see Gp.Image.Vcl)
  GWicImageSink: IGpImageSink;

function TGpWicImageSink.DecodeImage(const ABytes: TBytes; out AWidth, AHeight: Integer;
  out APixels: TArray<TGpRgba>): Boolean;
var
  Hr: HRESULT;
  ComInited: Boolean;
  Vendor: TGUID;
  Factory: IWICImagingFactory;
  Stream: IStream;
  Decoder: IWICBitmapDecoder;
  Frame: IWICBitmapFrameDecode;
  Converter: IWICFormatConverter;
  UW, UH: UINT;
  Raw: TBytes;
  I: Integer;
begin
  AWidth := 0;
  AHeight := 0;
  APixels := nil;
  Result := False;
  if Length(ABytes) = 0 then Exit;
  Hr := CoInitializeEx(nil, COINIT_MULTITHREADED);
  ComInited := (Hr = S_OK) or (Hr = S_FALSE);
  try
    Hr := CoCreateInstance(CLSID_WICImagingFactory, nil, CLSCTX_INPROC_SERVER,
      IID_IWICImagingFactory, Factory);
    if Hr < 0 then Exit;
    // IStream over the encoded bytes (CreateStreamOnHGlobal owns the
    // HGLOBAL once created; SHCreateMemStream lives in shlwapi, not shell32)
    var HGlobal := GlobalAlloc(GMEM_MOVEABLE, Cardinal(Length(ABytes)));
    if HGlobal = 0 then Exit;
    var Locked := GlobalLock(HGlobal);
    if Locked = nil then
    begin
      GlobalFree(HGlobal);
      Exit;
    end;
    Move(ABytes[0], Locked^, Length(ABytes));
    GlobalUnlock(HGlobal);
    Hr := CreateStreamOnHGlobal(HGlobal, True, Stream);
    if Hr < 0 then
    begin
      GlobalFree(HGlobal);
      Exit;
    end;
    Vendor := Default(TGUID);
    Hr := Factory.CreateDecoderFromStream(Stream, Vendor, WICDecodeMetadataCacheOnDemand, Decoder);
    if Hr < 0 then Exit;
    Hr := Decoder.GetFrame(0, Frame);
    if Hr < 0 then Exit;
    Hr := Factory.CreateFormatConverter(Converter);
    if Hr < 0 then Exit;
    Hr := Converter.Initialize(Frame, GUID_WICPixelFormat32bppRGBA, WICBitmapDitherTypeNone,
      nil, 0.0, WICBitmapPaletteTypeMedianCut);
    if Hr < 0 then Exit;
    Hr := Converter.GetSize(UW, UH);
    if Hr < 0 then Exit;
    if (UW = 0) or (UH = 0) then Exit;
    SetLength(Raw, Integer(UW) * Integer(UH) * 4);
    if Length(Raw) = 0 then Exit;
    Hr := Converter.CopyPixels(nil, UW * 4, Cardinal(Length(Raw)), @Raw[0]);
    if Hr < 0 then Exit;
    AWidth := Integer(UW);
    AHeight := Integer(UH);
    SetLength(APixels, AWidth * AHeight);
    for I := 0 to High(APixels) do
      APixels[I] := TGpRgba.Create(Raw[I * 4], Raw[I * 4 + 1], Raw[I * 4 + 2], Raw[I * 4 + 3]);
    Result := True;
  finally
    if ComInited then
      CoUninitialize;
  end;
end;

// VCL bitmap sink registration (see Gp.RendererVcl.TGpVclRendererKind):
// linking this unit makes gpVclDirect2D selectable, e.g. by
// TGuppyBrowser.RendererKind in Gp.Browser.Vcl.
type
  TGpDirect2DBitmapSink = class(TInterfacedObject, IGpVclBitmapSink)
  public
    function RenderToBitmap(const ADisplayList: TGpDisplayList; const AWidth, AHeight: Integer;
      const AClear: TGpRgba; const ABitmap: Vcl.Graphics.TBitmap): Boolean;
  end;

var
  GDirect2DBitmapSink: IGpVclBitmapSink;

function TGpDirect2DBitmapSink.RenderToBitmap(const ADisplayList: TGpDisplayList;
  const AWidth, AHeight: Integer; const AClear: TGpRgba;
  const ABitmap: Vcl.Graphics.TBitmap): Boolean;
begin
  Result := TGpRendererDirect2D.RenderToBitmap(ADisplayList, AWidth, AHeight, AClear, ABitmap);
end;

initialization
  GWicImageSink := TGpWicImageSink.Create;
  TGpImageDecoder.Sink := GWicImageSink;
  GDirect2DBitmapSink := TGpDirect2DBitmapSink.Create;
  TGpVclRendererSinks.Direct2D := GDirect2DBitmapSink;

finalization
  if TGpImageDecoder.Sink = GWicImageSink then
    TGpImageDecoder.Sink := nil;
  GWicImageSink := nil;
  if TGpVclRendererSinks.Direct2D = GDirect2DBitmapSink then
    TGpVclRendererSinks.Direct2D := nil;
  GDirect2DBitmapSink := nil;

end.
