{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

unit Gp.RendererDirect2D;

// Gp.RendererDirect2D - optional output-only Direct2D sink (Phase 5 step 41; no Gecko).
// Renders a Gp.Render display list onto a Vcl.Direct2D.TDirect2DCanvas using
// Direct2D canvas primitives; uses Gp.Color, existing VCL Direct2D bindings (Vcl.Direct2D /
// Winapi.D2D1), no hand-written D2D bindings. Output only; not engine.
// FMX already exposes Direct2D via FMX.Canvas.D2D + FMX framework backend selection.
// Staged (39.a-c): backgrounds/borders/decorations via fills, text via
// TextOut, images via decoded 1x1 fills (slow, staged; alpha ignored).
// Linking this unit also registers a WIC image-decoder sink (39.c).

{$ALIGN 8}
{$MINENUMSIZE 4}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

interface

uses
  Gp.Color, System.SysUtils, System.Classes, System.Math, System.Types, Winapi.Windows, Winapi.D2D1, Winapi.Wincodec, Winapi.ActiveX, Vcl.Direct2D, Vcl.Graphics, Gp.Types, Gp.Render, Gp.RendererSoft;

type
  TGpRendererDirect2D = record
  public
    // render display list onto an existing TDirect2DCanvas; false on failure / D2D unsupported
    class function RenderToCanvas(const ADisplayList: TGpDisplayList; const ACanvas: Vcl.Direct2D.TDirect2DCanvas;
      const AClear: TGpRgba): Boolean; static;
    // render display list into an existing VCL bitmap via offscreen Direct2D canvas; false on failure
    class function RenderToBitmap(const ADisplayList: TGpDisplayList; const AWidth, AHeight: Integer;
      const AClear: TGpRgba; const ABitmap: Vcl.Graphics.TBitmap): Boolean; static;
    // true if Direct2D is available on this system
    class function Supported: Boolean; static;
  end;

implementation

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
  const AClip: TGpRectF; const AHasClip: Boolean);
var
  Col, DecoCol: TGpRgba;
  Face: string;
  Styles: Vcl.Graphics.TFontStyles;
  Baseline, Y, Thick: Single;
  I: Integer;
  Line: string;
begin
  if not TGpColor.TryParseCssColorRgba(AItem.Color, Col) then
    Col := TGpRgba.Create(0, 0, 0, 255);
  Face := AItem.FaceFamily;
  if Face = '' then
    Face := FirstFamilyName(AItem.FontFamily);
  if Face <> '' then
    ACanvas.Font.Name := Face;
  if AItem.FontSizePx > 0 then
    ACanvas.Font.Size := Round(AItem.FontSizePx);
  Styles := [];
  if AItem.FontWeightInt >= 600 then
    Styles := Styles + [Vcl.Graphics.TFontStyle.fsBold];
  if (AItem.FontStyleStr = 'italic') or (AItem.FontStyleStr = 'oblique') then
    Styles := Styles + [Vcl.Graphics.TFontStyle.fsItalic];
  ACanvas.Font.Style := Styles;
  ACanvas.Font.Color := VclColor(Col);
  ACanvas.TextOut(Round(AItem.Rect.Left),
    Round(AItem.Rect.Top + Max(0, (AItem.Rect.Height - AItem.FontSizePx) / 2)),
    AItem.Text);
  if TGpColor.TryParseCssColorRgba(AItem.DecorationColor, DecoCol) then
    Col := DecoCol;
  Thick := AItem.DecorationThicknessPx;
  if Thick < 1 then
    Thick := 1;
  Baseline := AItem.Rect.Top + AItem.FontSizePx * 0.8;
  for I := 0 to High(AItem.DecorationLines) do
  begin
    Line := AItem.DecorationLines[I];
    Y := Baseline;
    if Line = 'underline' then
    begin
      if AItem.UnderlineOffsetPx > 0 then
        Y := Baseline + AItem.UnderlineOffsetPx
      else
        Y := Baseline + AItem.FontSizePx * 0.15;
    end
    else if Line = 'overline' then
      Y := AItem.Rect.Top
    else if Line = 'line-through' then
      Y := Baseline - AItem.FontSizePx * 0.2
    else
      Continue;
    PaintBorderRunD2D(ACanvas, True, AItem.Rect.Left, Y, AItem.Rect.Width, Thick,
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
  var Aabb := ItemAabbD2D(AItem); // staged: transformed images use the AABB
  X0 := Round(Aabb.Left);
  Y0 := Round(Aabb.Top);
  X1 := Round(Aabb.Left + Aabb.Width);
  Y1 := Round(Aabb.Top + Aabb.Height);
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
    SY := (DY - Round(Aabb.Top)) * H div Max(1, Round(Aabb.Height));
    if SY >= H then SY := H - 1;
    if SY < 0 then SY := 0;
    for DX := X0 to X1 - 1 do
    begin
      SX := (DX - Round(Aabb.Left)) * W div Max(1, Round(Aabb.Width));
      if SX >= W then SX := W - 1;
      if SX < 0 then SX := 0;
      // staged: one fill per destination pixel (slow for large images)
      D2DFillRectC(ACanvas, TGpRectF.Create(DX, DY, 1, 1), nil, 0,
        AlphaMulD2D(Pixels[SY * W + SX], AAlpha), AClip, False);
    end;
  end;
end;

class function TGpRendererDirect2D.Supported: Boolean;
begin
  Result := Vcl.Direct2D.TDirect2DCanvas.Supported;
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
          gpRenderText:
            PaintTextD2D(ACanvas, It, CurClip, HasClip);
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
        // gpRenderSvgShape: staged out in this sink (39.d)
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

initialization
  GWicImageSink := TGpWicImageSink.Create;
  TGpImageDecoder.Sink := GWicImageSink;

finalization
  if TGpImageDecoder.Sink is TGpWicImageSink then
    TGpImageDecoder.Sink := nil;
  GWicImageSink := nil;

end.
