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
        D2DFillRect(ACanvas, AX + Pos, AY, System.Math.Min(DashLen, ALength - Pos), AThickness, AColor)
      else
        D2DFillRect(ACanvas, AX, AY + Pos, AThickness, System.Math.Min(DashLen, ALength - Pos), AColor);
      Pos := Pos + Step;
    end;
    Exit;
  end;
  if AHoriz then
    D2DFillRect(ACanvas, AX, AY, ALength, AThickness, AColor)
  else
    D2DFillRect(ACanvas, AX, AY, AThickness, ALength, AColor);
end;

procedure PaintBorderD2D(const ACanvas: Vcl.Direct2D.TDirect2DCanvas; const AItem: TGpRenderItem);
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
        PaintBorderRunD2D(ACanvas, True, R.Left, R.Top, R.Width, WT, StyleV, Col);
      1:
        PaintBorderRunD2D(ACanvas, False, R.Left + R.Width - WR, R.Top + WT,
          R.Height - WT - WB, WR, StyleV, Col);
      2:
        PaintBorderRunD2D(ACanvas, True, R.Left, R.Top + R.Height - WB, R.Width, WB, StyleV, Col);
    else
      PaintBorderRunD2D(ACanvas, False, R.Left, R.Top + WT, R.Height - WT - WB, WL, StyleV, Col);
    end;
  end;
end;

procedure PaintTextD2D(const ACanvas: Vcl.Direct2D.TDirect2DCanvas; const AItem: TGpRenderItem);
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
      AItem.DecorationStyle, Col);
  end;
end;

procedure PaintImageD2D(const ACanvas: Vcl.Direct2D.TDirect2DCanvas; const AItem: TGpRenderItem);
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
      // staged: one fill per destination pixel, alpha ignored (VCL colors)
      D2DFillRect(ACanvas, DX, DY, 1, 1, Pixels[SY * W + SX]);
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
  R: TD2D1RectF;
begin
  Result := False;
  if ACanvas = nil then Exit;
  try
    ACanvas.BeginDraw;
    try
      if Assigned(ACanvas.RenderTarget) then
        ACanvas.RenderTarget.Clear(D2DColor(AClear));
      // staged paint order: display-list order (39.a-c kinds added)
      for I := 0 to ADisplayList.Count - 1 do
      begin
        It := ADisplayList.Item(I);
        if (It.Kind = gpRenderBackground) and TGpColor.TryParseCssColorRgba(It.Color, Col) then
        begin
          R.left := It.Rect.Left; R.top := It.Rect.Top;
          R.right := It.Rect.Left + It.Rect.Width; R.bottom := It.Rect.Top + It.Rect.Height;
          ACanvas.Brush.Style := bsSolid;
          ACanvas.Brush.Color := VclColor(Col);
          ACanvas.FillRectangle(R);
        end
        else if It.Kind = gpRenderBorder then
          PaintBorderD2D(ACanvas, It)
        else if It.Kind = gpRenderText then
          PaintTextD2D(ACanvas, It)
        else if It.Kind = gpRenderImage then
          PaintImageD2D(ACanvas, It);
        // gpRenderSvgShape/gpRenderClip: staged out in this sink (39.d)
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
