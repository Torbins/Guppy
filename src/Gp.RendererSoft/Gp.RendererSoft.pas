{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

unit Gp.RendererSoft;

// Gp.RendererSoft - staged software renderer (Delphi-native; no Gecko).
// Renders a Gp.Render display list onto a pixel TGpCanvas; P6 PPM output.
// PNG output via Gp.PngImage proxy (backend e.g. Gp.PngImage.Vcl/TPngImage); no GPU.
// Paints backgrounds, SVG shapes, borders (39.a), WinGDI text +
// decorations (39.b) and images via sink/PNG decode (39.c).

{$ALIGN 8}
{$MINENUMSIZE 4}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

interface

uses
  System.SysUtils, System.Math, System.Classes, System.ZLib, Winapi.Windows, Gp.Types, Gp.Color, Gp.Layout, Gp.Render, Gp.PngImage;

type
  // 39.d canvas clip entry (rect + optional corner radii, px)
  TGpClipRect = record
    Rect: TGpLayoutRect;
    CornerRadius: TArray<Double>;
  end;

  TGpCanvas = record
  private
    FWidth: Integer;
    FHeight: Integer;
    FPixels: TArray<TGpRgba>;
    FClips: TArray<TGpClipRect>; // 39.d clip stack
  public
    class function Create(const AWidth, AHeight: Integer; const AClear: TGpRgba): TGpCanvas; static;
    function Width: Integer; inline;
    function Height: Integer; inline;
    function Pixel(X, Y: Integer): TGpRgba;
    procedure SetPixel(X, Y: Integer; const AColor: TGpRgba);
    // 40.a: source-over alpha blend (clip-aware); alpha 255 = SetPixel
    procedure BlendPixel(X, Y: Integer; const AColor: TGpRgba);
    // 40.a: area-coverage anti-aliased fill (fractional edges blend)
    procedure FillRect(const ARect: TGpLayoutRect; const AColor: TGpRgba);
    // 39.d: push an intersecting clip rect (radius for rounded clips);
    // SetPixel/FillRect are clipped while pushed. PopClip on empty is a no-op.
    procedure PushClip(const ARect: TGpLayoutRect; const ARadius: TArray<Double>);
    procedure PopClip;
    function IsClipped(const AX, AY: Integer): Boolean; // True when outside the current clip
    function ToPPM: RawByteString; // P6 PPM (binary), opaque (alpha ignored)
    function ToPNG: RawByteString; // PNG RGB8, non-interlaced (Gp.PngImage proxy); '' if empty/failed
  end;

  // standalone owning RGBA bitmap (PLAN step 40); separate from render target TGpCanvas
  TGpBitmap = class
  private
    FWidth: Integer;
    FHeight: Integer;
    FPixels: TArray<TGpRgba>;
  public
    constructor Create(const AWidth, AHeight: Integer; const AClear: TGpRgba);
    constructor CreateFromCanvas(const ACanvas: TGpCanvas);
    class function FromCanvas(const ACanvas: TGpCanvas): TGpBitmap; static;
    property Width: Integer read FWidth;
    property Height: Integer read FHeight;
    function Pixel(X, Y: Integer): TGpRgba;
    procedure SetPixel(X, Y: Integer; const AColor: TGpRgba);
    procedure BlendPixel(X, Y: Integer; const AColor: TGpRgba); // 40.a
    procedure Clear(const AColor: TGpRgba);
    procedure FillRect(const ARect: TGpLayoutRect; const AColor: TGpRgba);
    procedure CopyFromCanvas(const ACanvas: TGpCanvas);
    function ToCanvas: TGpCanvas;
    function ToPPM: RawByteString; // P6 PPM (binary), opaque (alpha ignored)
    function ToPNG: RawByteString; // PNG RGB8, non-interlaced (Gp.PngImage proxy); '' if empty/failed
  end;

  // render target (PLAN step 40): renderable surface owning a TGpCanvas; render display list into it
  TGpRenderTarget = class
  private
    FWidth: Integer;
    FHeight: Integer;
    FCanvas: TGpCanvas;
    FClear: TGpRgba;
  public
    constructor Create(const AWidth, AHeight: Integer; const AClear: TGpRgba);
    property Width: Integer read FWidth;
    property Height: Integer read FHeight;
    procedure Resize(const AWidth, AHeight: Integer; const AClear: TGpRgba);
    procedure Clear(const AColor: TGpRgba);
    // render display list into this target (rebuilds canvas; clear AClear; staged backgrounds)
    procedure Render(const ADisplayList: TGpDisplayList; const AClear: TGpRgba);
    procedure FillRect(const ARect: TGpLayoutRect; const AColor: TGpRgba);
    procedure SetPixel(X, Y: Integer; const AColor: TGpRgba);
    procedure BlendPixel(X, Y: Integer; const AColor: TGpRgba); // 40.a
    function Pixel(X, Y: Integer): TGpRgba;
    function ToCanvas: TGpCanvas; // copy
    function ToBitmap: TGpBitmap; // owning copy; caller Free
    function ToPPM: RawByteString;
    function ToPNG: RawByteString;
  end;

  TGpRendererSoft = record
  public
    // render display list (staged: background-color fills only); canvas WxH; default clear white
    class function Render(const ADisplayList: TGpDisplayList; const AWidth, AHeight: Integer;
      const AClear: TGpRgba): TGpCanvas; static;
    // PPM string
    class function RenderPPM(const ADisplayList: TGpDisplayList; const AWidth, AHeight: Integer;
      const AClear: TGpRgba): RawByteString; static;
    // PNG string
    class function RenderPNG(const ADisplayList: TGpDisplayList; const AWidth, AHeight: Integer;
      const AClear: TGpRgba): RawByteString; static;
    // 39.c image decode: registered IGpImageSink (TGpImageDecoder.Sink)
    // first, then the built-in PNG decoder (core; 40.b). Other formats
    // (JPEG/GIF/WebP) need a sink — pure-Pascal decoders are step 63.
    class function DecodeImageBytes(const ABytes: TBytes; out AWidth, AHeight: Integer;
      out APixels: TArray<TGpRgba>): Boolean; static;
    class function DecodePngBytes(const ABytes: TBytes; out AWidth, AHeight: Integer;
      out APixels: TArray<TGpRgba>): Boolean; static;
    class function BilinearSample(const APixels: TArray<TGpRgba>; const AW, AH: Integer;
      AX, AY: Double): TGpRgba; static;
  end;

// CSS color parsing moved to Gp.Color.TGpColor (PLAN 14.c)

type
  TGpSvgPixelSink = reference to procedure(X, Y: Integer; const AColor: TGpRgba);

procedure RasterSvgGeometry(const AItem: TGpRenderItem; const ABounds: TGpRectF;
  const APixel: TGpSvgPixelSink);

implementation

uses
  Gp.Svg.Raster, Gp.Svg.EffectRaster;

procedure RasterSvgGeometry(const AItem: TGpRenderItem; const ABounds: TGpRectF;
  const APixel: TGpSvgPixelSink);
begin
  TGpSvgRasterizer.RasterSvgGeometry(AItem, ABounds, APixel);
end;

class function TGpCanvas.Create(const AWidth, AHeight: Integer; const AClear: TGpRgba): TGpCanvas;
var
  I, N: Integer;
begin
  Result := Default(TGpCanvas);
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

// 39.d rounded-rect point test (pixel-center coordinates)
function PointInRoundedRect(const AX, AY: Double; const ARect: TGpLayoutRect;
  const ARadius: TArray<Double>): Boolean;
var
  L, T, Rr, B: Double;
  TLh, TLv, TRh, TRv, BRh, BRv, BLh, BLv: Double;
  CX, CY, RX, RY: Double;
begin
  Result := False;
  L := ARect.Left;
  T := ARect.Top;
  Rr := L + ARect.Width;
  B := T + ARect.Height;
  if (AX < L) or (AX >= Rr) or (AY < T) or (AY >= B) then Exit;
  Result := True;
  if Length(ARadius) < 8 then Exit;
  TLh := ARadius[0]; TLv := ARadius[1];
  TRh := ARadius[2]; TRv := ARadius[3];
  BRh := ARadius[4]; BRv := ARadius[5];
  BLh := ARadius[6]; BLv := ARadius[7];
  if (AX < L + TLh) and (AY < T + TLv) then
  begin CX := L + TLh; CY := T + TLv; RX := TLh; RY := TLv; end
  else if (AX >= Rr - TRh) and (AY < T + TRv) then
  begin CX := Rr - TRh; CY := T + TRv; RX := TRh; RY := TRv; end
  else if (AX >= Rr - BRh) and (AY >= B - BRv) then
  begin CX := Rr - BRh; CY := B - BRv; RX := BRh; RY := BRv; end
  else if (AX < L + BLh) and (AY >= B - BLv) then
  begin CX := L + BLh; CY := B - BLv; RX := BLh; RY := BLv; end
  else
    Exit;
  if (RX <= 0) or (RY <= 0) then Exit;
  Result := Sqr((AX - CX) / RX) + Sqr((AY - CY) / RY) <= 1;
end;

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
  if IsClipped(X, Y) then Exit;
  FPixels[Y * FWidth + X] := AColor;
end;

procedure TGpCanvas.PushClip(const ARect: TGpLayoutRect; const ARadius: TArray<Double>);
begin
  SetLength(FClips, Length(FClips) + 1);
  FClips[High(FClips)].Rect := ARect;
  FClips[High(FClips)].CornerRadius := ARadius;
end;

procedure TGpCanvas.PopClip;
begin
  if Length(FClips) > 0 then
    SetLength(FClips, Length(FClips) - 1);
end;

function TGpCanvas.IsClipped(const AX, AY: Integer): Boolean;
begin
  for var I := High(FClips) downto 0 do
    if not PointInRoundedRect(AX + 0.5, AY + 0.5, FClips[I].Rect, FClips[I].CornerRadius) then
      Exit(True);
  Result := False;
end;

// 40.a proper source-over compositing (premultiplied math, 0..255 scale)
function BlendedOver(const ASrc, ADst: TGpRgba): TGpRgba;
var
  SA, DA, OA: Integer;
begin
  SA := ASrc.A;
  DA := ADst.A;
  if SA >= 255 then
    Exit(ASrc);
  if SA <= 0 then
    Exit(ADst);
  OA := SA + DA * (255 - SA) div 255;
  if OA <= 0 then
    Exit(TGpRgba.Create(0, 0, 0, 0));
  // Truncated output alpha can make the straight RGB quotients exceed 255.
  Result := TGpRgba.Create(
    Byte(Min(255, (ASrc.R * SA + ADst.R * DA * (255 - SA) div 255) div OA)),
    Byte(Min(255, (ASrc.G * SA + ADst.G * DA * (255 - SA) div 255) div OA)),
    Byte(Min(255, (ASrc.B * SA + ADst.B * DA * (255 - SA) div 255) div OA)),
    Byte(OA));
end;

function RectCoverage(const AX, AY: Integer; const ARect: TGpLayoutRect): Double;
var
  OW, OH: Double;
begin
  OW := Min(AX + 1.0, ARect.Left + ARect.Width) - Max(Double(AX), ARect.Left);
  OH := Min(AY + 1.0, ARect.Top + ARect.Height) - Max(Double(AY), ARect.Top);
  if (OW <= 0) or (OH <= 0) then
    Result := 0
  else
    Result := OW * OH;
end;

procedure TGpCanvas.BlendPixel(X, Y: Integer; const AColor: TGpRgba);
begin
  if (X < 0) or (Y < 0) or (X >= FWidth) or (Y >= FHeight) then Exit;
  if AColor.A = 0 then Exit;
  if IsClipped(X, Y) then Exit;
  if AColor.A >= 255 then
  begin
    FPixels[Y * FWidth + X] := AColor;
    Exit;
  end;
  FPixels[Y * FWidth + X] := BlendedOver(AColor, FPixels[Y * FWidth + X]);
end;

procedure TGpCanvas.FillRect(const ARect: TGpLayoutRect; const AColor: TGpRgba);
var
  X0, Y0, X1, Y1, X, Y, EffA: Integer;
  Cov: Double;
  Col: TGpRgba;
begin
  if (ARect.Width <= 0) or (ARect.Height <= 0) or (AColor.A = 0) then Exit;
  X0 := Floor(ARect.Left); Y0 := Floor(ARect.Top);
  X1 := Ceil(ARect.Left + ARect.Width); Y1 := Ceil(ARect.Top + ARect.Height);
  if X0 < 0 then X0 := 0; if Y0 < 0 then Y0 := 0;
  if X1 > FWidth then X1 := FWidth; if Y1 > FHeight then Y1 := FHeight;
  for Y := Y0 to Y1 - 1 do
    for X := X0 to X1 - 1 do
    begin
      Cov := RectCoverage(X, Y, ARect);
      if Cov <= 0 then Continue;
      EffA := Round(AColor.A * Cov);
      if EffA <= 0 then Continue;
      if EffA >= 255 then
        SetPixel(X, Y, AColor)
      else
      begin
        Col := AColor;
        Col.A := Byte(EffA);
        BlendPixel(X, Y, Col);
      end;
    end;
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

function TGpCanvas.ToPNG: RawByteString;
var
  Png: TGpPngImage;
  Line: PByte;
  Px: TGpRgba;
  X, Y: Integer;
begin
  Result := '';
  if (FWidth <= 0) or (FHeight <= 0) then Exit;
  try
    Png := TGpPngImage.CreateRgb8(FWidth, FHeight);
    try
      for Y := 0 to FHeight - 1 do
      begin
        Line := Png.ScanlineRgb(Y);
        for X := 0 to FWidth - 1 do
        begin
          Px := FPixels[Y * FWidth + X];
          Line[X * 3] := Px.R;
          Line[X * 3 + 1] := Px.G;
          Line[X * 3 + 2] := Px.B;
        end;
      end;
      Result := Png.SaveToRawByteString;
    finally
      Png.Free;
    end;
  except
    // no exceptions across boundaries (TGpResult convention); empty output on PNG failure
    Result := '';
  end;
end;

constructor TGpBitmap.Create(const AWidth, AHeight: Integer; const AClear: TGpRgba);
begin
  inherited Create;
  FWidth := AWidth;
  FHeight := AHeight;
  if FWidth < 0 then FWidth := 0;
  if FHeight < 0 then FHeight := 0;
  SetLength(FPixels, FWidth * FHeight);
  Clear(AClear);
end;

constructor TGpBitmap.CreateFromCanvas(const ACanvas: TGpCanvas);
begin
  inherited Create;
  CopyFromCanvas(ACanvas);
end;

class function TGpBitmap.FromCanvas(const ACanvas: TGpCanvas): TGpBitmap;
begin
  Result := TGpBitmap.CreateFromCanvas(ACanvas);
end;

function TGpBitmap.Pixel(X, Y: Integer): TGpRgba;
begin
  if (X < 0) or (Y < 0) or (X >= FWidth) or (Y >= FHeight) then
    Result := TGpRgba.Create(0, 0, 0, 0)
  else
    Result := FPixels[Y * FWidth + X];
end;

procedure TGpBitmap.SetPixel(X, Y: Integer; const AColor: TGpRgba);
begin
  if (X < 0) or (Y < 0) or (X >= FWidth) or (Y >= FHeight) then Exit;
  FPixels[Y * FWidth + X] := AColor;
end;

procedure TGpBitmap.BlendPixel(X, Y: Integer; const AColor: TGpRgba);
begin
  if (X < 0) or (Y < 0) or (X >= FWidth) or (Y >= FHeight) then Exit;
  if AColor.A = 0 then Exit;
  if AColor.A >= 255 then
  begin
    FPixels[Y * FWidth + X] := AColor;
    Exit;
  end;
  FPixels[Y * FWidth + X] := BlendedOver(AColor, FPixels[Y * FWidth + X]);
end;

procedure TGpBitmap.Clear(const AColor: TGpRgba);
var
  I: Integer;
begin
  for I := 0 to FWidth * FHeight - 1 do FPixels[I] := AColor;
end;

procedure TGpBitmap.FillRect(const ARect: TGpLayoutRect; const AColor: TGpRgba);
var
  X0, Y0, X1, Y1, X, Y, EffA: Integer;
  Cov: Double;
  Col: TGpRgba;
begin
  if (ARect.Width <= 0) or (ARect.Height <= 0) or (AColor.A = 0) then Exit;
  X0 := Floor(ARect.Left); Y0 := Floor(ARect.Top);
  X1 := Ceil(ARect.Left + ARect.Width); Y1 := Ceil(ARect.Top + ARect.Height);
  if X0 < 0 then X0 := 0; if Y0 < 0 then Y0 := 0;
  if X1 > FWidth then X1 := FWidth; if Y1 > FHeight then Y1 := FHeight;
  for Y := Y0 to Y1 - 1 do
    for X := X0 to X1 - 1 do
    begin
      Cov := RectCoverage(X, Y, ARect);
      if Cov <= 0 then Continue;
      EffA := Round(AColor.A * Cov);
      if EffA <= 0 then Continue;
      if EffA >= 255 then
        SetPixel(X, Y, AColor)
      else
      begin
        Col := AColor;
        Col.A := Byte(EffA);
        BlendPixel(X, Y, Col);
      end;
    end;
end;

procedure TGpBitmap.CopyFromCanvas(const ACanvas: TGpCanvas);
var
  X, Y: Integer;
  CW, CH: Integer;
begin
  FWidth := ACanvas.Width;
  FHeight := ACanvas.Height;
  if FWidth < 0 then FWidth := 0;
  if FHeight < 0 then FHeight := 0;
  SetLength(FPixels, FWidth * FHeight);
  CW := ACanvas.Width; CH := ACanvas.Height;
  for Y := 0 to FHeight - 1 do
    for X := 0 to FWidth - 1 do
      if (X < CW) and (Y < CH) then FPixels[Y * FWidth + X] := ACanvas.Pixel(X, Y)
      else FPixels[Y * FWidth + X] := TGpRgba.Create(0, 0, 0, 0);
end;

function TGpBitmap.ToCanvas: TGpCanvas;
var
  X, Y: Integer;
begin
  Result := TGpCanvas.Create(FWidth, FHeight, TGpRgba.Create(0, 0, 0, 0));
  for Y := 0 to FHeight - 1 do
    for X := 0 to FWidth - 1 do
      Result.SetPixel(X, Y, FPixels[Y * FWidth + X]);
end;

function TGpBitmap.ToPPM: RawByteString;
begin
  Result := ToCanvas.ToPPM;
end;

function TGpBitmap.ToPNG: RawByteString;
begin
  Result := ToCanvas.ToPNG;
end;

constructor TGpRenderTarget.Create(const AWidth, AHeight: Integer; const AClear: TGpRgba);
begin
  inherited Create;
  FWidth := AWidth; if FWidth < 0 then FWidth := 0;
  FHeight := AHeight; if FHeight < 0 then FHeight := 0;
  FClear := AClear;
  FCanvas := TGpCanvas.Create(FWidth, FHeight, AClear);
end;

procedure TGpRenderTarget.Resize(const AWidth, AHeight: Integer; const AClear: TGpRgba);
begin
  FWidth := AWidth; if FWidth < 0 then FWidth := 0;
  FHeight := AHeight; if FHeight < 0 then FHeight := 0;
  FClear := AClear;
  FCanvas := TGpCanvas.Create(FWidth, FHeight, AClear);
end;

procedure TGpRenderTarget.Clear(const AColor: TGpRgba);
begin
  FClear := AColor;
  FCanvas := TGpCanvas.Create(FWidth, FHeight, AColor);
end;

procedure TGpRenderTarget.Render(const ADisplayList: TGpDisplayList; const AClear: TGpRgba);
begin
  FClear := AClear;
  FCanvas := TGpRendererSoft.Render(ADisplayList, FWidth, FHeight, AClear);
end;

procedure TGpRenderTarget.FillRect(const ARect: TGpLayoutRect; const AColor: TGpRgba);
begin
  FCanvas.FillRect(ARect, AColor);
end;

procedure TGpRenderTarget.SetPixel(X, Y: Integer; const AColor: TGpRgba);
begin
  FCanvas.SetPixel(X, Y, AColor);
end;

procedure TGpRenderTarget.BlendPixel(X, Y: Integer; const AColor: TGpRgba);
begin
  FCanvas.BlendPixel(X, Y, AColor);
end;

function TGpRenderTarget.Pixel(X, Y: Integer): TGpRgba;
begin
  Result := FCanvas.Pixel(X, Y);
end;

function TGpRenderTarget.ToCanvas: TGpCanvas;
begin
  Result := FCanvas; // record copy
end;

function TGpRenderTarget.ToBitmap: TGpBitmap;
begin
  Result := TGpBitmap.FromCanvas(FCanvas);
end;

function TGpRenderTarget.ToPPM: RawByteString;
begin
  Result := FCanvas.ToPPM;
end;

function TGpRenderTarget.ToPNG: RawByteString;
begin
  Result := FCanvas.ToPNG;
end;

// ---------- 39.c core PNG decoding ----------

function PngBe32At(const B: TBytes; const AOff: Integer): Integer;
begin
  Result := (Integer(B[AOff]) shl 24) or (Integer(B[AOff + 1]) shl 16) or
    (Integer(B[AOff + 2]) shl 8) or Integer(B[AOff + 3]);
end;

function PngChunkIs(const B: TBytes; const AOff: Integer; const AName: string): Boolean;
var
  I: Integer;
begin
  Result := True;
  for I := 1 to 4 do
    if B[AOff + I - 1] <> Byte(Ord(AName[I])) then
      Exit(False);
end;

class function TGpRendererSoft.DecodePngBytes(const ABytes: TBytes; out AWidth, AHeight: Integer;
  out APixels: TArray<TGpRgba>): Boolean;
const
  // Pass zero is non-interlaced; passes 1–7 are Adam7.
  StartX: array[0..7] of Integer = (0, 0, 4, 0, 2, 0, 1, 0);
  StartY: array[0..7] of Integer = (0, 0, 0, 4, 0, 2, 0, 1);
  StepX: array[0..7] of Integer = (1, 8, 8, 4, 4, 2, 2, 1);
  StepY: array[0..7] of Integer = (1, 8, 8, 8, 4, 4, 2, 2);
var
  W, H, Depth, ColorType, Interlace, Channels, FirstPass, LastPass: Integer;
  Palette, Trns: TBytes;
  Idat, Raw: TMemoryStream;
  Pixels: TArray<TGpRgba>;
  ExpectedSize: Int64;
  PassW, PassH, RowBytes: array[0..7] of Integer;

  function ReadChunks: Boolean;
  var
    Pos, Len: Integer;
    SeenPalette, SeenTrns, SeenIdat, EndedIdat: Boolean;
  begin
    Result := False;
    if (Length(ABytes) < 33) or (Length(ABytes) > High(Integer)) then Exit;
    if (PngBe32At(ABytes, 0) <> Integer($89504E47)) or (PngBe32At(ABytes, 4) <> $0D0A1A0A) then Exit;
    if (PngBe32At(ABytes, 8) <> 13) or not PngChunkIs(ABytes, 12, 'IHDR') then Exit;
    if crc32(0, @ABytes[12], 17) <> Cardinal(PngBe32At(ABytes, 29)) then Exit;
    W := PngBe32At(ABytes, 16);
    H := PngBe32At(ABytes, 20);
    if (W <= 0) or (H <= 0) or (Int64(W) * H > High(Integer) div SizeOf(TGpRgba)) then Exit;
    Depth := ABytes[24];
    ColorType := ABytes[25];
    Interlace := ABytes[28];
    if (ABytes[26] <> 0) or (ABytes[27] <> 0) or (Interlace > 1) then Exit;
    case ColorType of
      0: Channels := 1;
      2: Channels := 3;
      3: Channels := 1;
      4: Channels := 2;
      6: Channels := 4;
    else
      Exit;
    end;
    if not (Depth in [1, 2, 4, 8, 16]) or ((ColorType in [2, 4, 6]) and (Depth < 8)) or
      ((ColorType = 3) and (Depth = 16)) then Exit;

    SeenPalette := False;
    SeenTrns := False;
    SeenIdat := False;
    EndedIdat := False;
    Pos := 33;
    while Pos <= Length(ABytes) - 12 do
    begin
      Len := PngBe32At(ABytes, Pos);
      if (Len < 0) or (Len > Length(ABytes) - Pos - 12) then Exit;
      if crc32(0, @ABytes[Pos + 4], Len + 4) <> Cardinal(PngBe32At(ABytes, Pos + 8 + Len)) then Exit;
      if PngChunkIs(ABytes, Pos + 4, 'IDAT') then
      begin
        if EndedIdat or ((ColorType = 3) and not SeenPalette) then Exit;
        SeenIdat := True;
        if Len > 0 then
          Idat.WriteBuffer(ABytes[Pos + 8], Len);
      end
      else
      begin
        EndedIdat := SeenIdat;
        if PngChunkIs(ABytes, Pos + 4, 'IEND') then
          Exit((Len = 0) and (Idat.Size > 0));
        if PngChunkIs(ABytes, Pos + 4, 'PLTE') then
        begin
          if SeenPalette or SeenTrns or SeenIdat or (ColorType in [0, 4]) or
            (Len = 0) or (Len > 768) or (Len mod 3 <> 0) or
            ((ColorType = 3) and (Len div 3 > 1 shl Depth)) then Exit;
          SeenPalette := True;
          Palette := Copy(ABytes, Pos + 8, Len);
        end
        else if PngChunkIs(ABytes, Pos + 4, 'tRNS') then
        begin
          if SeenTrns or SeenIdat then Exit;
          case ColorType of
            0: if Len <> 2 then Exit;
            2: if Len <> 6 then Exit;
            3: if not SeenPalette or (Len = 0) or (Len > Length(Palette) div 3) then Exit;
          else
            Exit;
          end;
          SeenTrns := True;
          Trns := Copy(ABytes, Pos + 8, Len);
        end
        else if (ABytes[Pos + 4] and $20) = 0 then
          Exit; // unknown critical chunk (including a repeated IHDR)
      end;
      Inc(Pos, Len + 12);
    end;
  end;

  function InflateImage: Boolean;
  var
    ZS: z_stream;
    Buf: array[0..8191] of Byte;
    Status, Count: Integer;
  begin
    ZS := Default(z_stream);
    if inflateInit(ZS) <> Z_OK then Exit(False);
    try
      ZS.next_in := Idat.Memory;
      ZS.avail_in := Idat.Size;
      repeat
        ZS.next_out := @Buf[0];
        ZS.avail_out := SizeOf(Buf);
        Status := inflate(ZS, Z_NO_FLUSH);
        if (Status <> Z_OK) and (Status <> Z_STREAM_END) then Exit(False);
        Count := SizeOf(Buf) - Integer(ZS.avail_out);
        if Count > ExpectedSize - Raw.Size then Exit(False);
        Raw.WriteBuffer(Buf, Count);
      until Status = Z_STREAM_END;
      Result := Raw.Size = ExpectedSize;
    finally
      inflateEnd(ZS);
    end;
  end;

  function DecodePass(const APass: Integer): Boolean;
  var
    PrevRow, CurRow: TBytes;
    X, Y, Bpp: Integer;
    Filter: Byte;

    function Sample(const AChannel: Integer): Integer;
    begin
      var BitPos := (Int64(X) * Channels + AChannel) * Depth;
      var BytePos := Integer(BitPos div 8);
      if Depth = 16 then
        Exit((Integer(CurRow[BytePos]) shl 8) or CurRow[BytePos + 1]);
      Result := (CurRow[BytePos] shr (8 - Depth - Integer(BitPos mod 8))) and ((1 shl Depth) - 1);
    end;

    function ToByte(const AValue: Integer): Byte;
    begin
      if Depth = 16 then
        Exit(Byte(AValue shr 8));
      if Depth = 8 then
        Exit(Byte(AValue));
      Result := Byte(AValue * 255 div ((1 shl Depth) - 1));
    end;

    function TransparentSample(const AOffset: Integer): Integer;
    begin
      Result := (Integer(Trns[AOffset]) shl 8) or Trns[AOffset + 1];
    end;

    function Paeth(const ALeft, AUp, AUpperLeft: Integer): Integer;
    begin
      var Pred := ALeft + AUp - AUpperLeft;
      var LeftError := Abs(Pred - ALeft);
      var UpError := Abs(Pred - AUp);
      var UpperLeftError := Abs(Pred - AUpperLeft);
      if (LeftError <= UpError) and (LeftError <= UpperLeftError) then
        Exit(ALeft);
      if UpError <= UpperLeftError then
        Exit(AUp);
      Result := AUpperLeft;
    end;

  begin
    if (PassW[APass] = 0) or (PassH[APass] = 0) then Exit(True);
    Bpp := (Channels * Depth + 7) div 8;
    SetLength(PrevRow, RowBytes[APass]);
    SetLength(CurRow, RowBytes[APass]);
    for Y := 0 to PassH[APass] - 1 do
    begin
      Raw.ReadBuffer(Filter, 1);
      if Filter > 4 then Exit(False);
      Raw.ReadBuffer(CurRow[0], RowBytes[APass]);
      if Filter <> 0 then
        for var I := 0 to High(CurRow) do
        begin
          var LeftByte := 0;
          var UpperLeft := 0;
          var Up := Integer(PrevRow[I]);
          if I >= Bpp then
          begin
            LeftByte := CurRow[I - Bpp];
            UpperLeft := PrevRow[I - Bpp];
          end;
          var Predictor: Integer;
          case Filter of
            1: Predictor := LeftByte;
            2: Predictor := Up;
            3: Predictor := (LeftByte + Up) div 2;
          else
            Predictor := Paeth(LeftByte, Up, UpperLeft);
          end;
          CurRow[I] := (CurRow[I] + Predictor) and $FF;
        end;
      for X := 0 to PassW[APass] - 1 do
      begin
        var Pixel: TGpRgba;
        var A: Byte := 255;
        case ColorType of
          0, 4:
            begin
              var Gray := Sample(0);
              if ColorType = 4 then
                A := ToByte(Sample(1))
              else if (Length(Trns) <> 0) and (Gray = TransparentSample(0)) then
                A := 0;
              var G := ToByte(Gray);
              Pixel := TGpRgba.Create(G, G, G, A);
            end;
          3:
            begin
              var Index := Sample(0);
              if Index * 3 + 2 >= Length(Palette) then Exit(False);
              if Index < Length(Trns) then
                A := Trns[Index];
              Pixel := TGpRgba.Create(Palette[Index * 3], Palette[Index * 3 + 1], Palette[Index * 3 + 2], A);
            end;
        else
          begin
            var R := Sample(0);
            var G := Sample(1);
            var B := Sample(2);
            if ColorType = 6 then
              A := ToByte(Sample(3))
            else if (Length(Trns) <> 0) and (R = TransparentSample(0)) and
              (G = TransparentSample(2)) and (B = TransparentSample(4)) then
              A := 0;
            Pixel := TGpRgba.Create(ToByte(R), ToByte(G), ToByte(B), A);
          end;
        end;
        Pixels[(StartY[APass] + Y * StepY[APass]) * W + StartX[APass] + X * StepX[APass]] := Pixel;
      end;
      var Swap := PrevRow;
      PrevRow := CurRow;
      CurRow := Swap;
    end;
    Result := True;
  end;

begin
  AWidth := 0;
  AHeight := 0;
  APixels := nil;
  Result := False;
  Raw := nil;
  Idat := TMemoryStream.Create;
  try
    if not ReadChunks then Exit;
    FirstPass := 0;
    LastPass := 0;
    if Interlace = 1 then
    begin
      FirstPass := 1;
      LastPass := 7;
    end;
    ExpectedSize := 0;
    for var Pass := FirstPass to LastPass do
    begin
      PassW[Pass] := (Max(0, W - StartX[Pass]) + StepX[Pass] - 1) div StepX[Pass];
      PassH[Pass] := (Max(0, H - StartY[Pass]) + StepY[Pass] - 1) div StepY[Pass];
      if (PassW[Pass] = 0) or (PassH[Pass] = 0) then Continue;
      var PackedBytes := (Int64(PassW[Pass]) * Channels * Depth + 7) div 8;
      Inc(ExpectedSize, (PackedBytes + 1) * PassH[Pass]);
      if ExpectedSize > High(Integer) then Exit;
      RowBytes[Pass] := Integer(PackedBytes);
    end;
    Raw := TMemoryStream.Create;
    if not InflateImage then Exit;
    Raw.Position := 0;
    SetLength(Pixels, W * H);
    for var Pass := FirstPass to LastPass do
      if not DecodePass(Pass) then Exit;
    AWidth := W;
    AHeight := H;
    APixels := Pixels;
    Result := True;
  finally
    Raw.Free;
    Idat.Free;
  end;
end;

class function TGpRendererSoft.DecodeImageBytes(const ABytes: TBytes; out AWidth, AHeight: Integer;
  out APixels: TArray<TGpRgba>): Boolean;
begin
  Result := TGpImageDecoder.TryDecode(ABytes, AWidth, AHeight, APixels);
  if not Result then
    Result := DecodePngBytes(ABytes, AWidth, AHeight, APixels);
end;

// ---------- 39.a/39.d border painting (segments, arcs, transforms) ----------

procedure PaintSegmentRun(var ACanvas: TGpCanvas; const AX0, AY0, AX1, AY1: Double;
  const AThickness: Integer; const AStyle: string; const AColor: TGpRgba);
var
  DX, DY, Len, Len2, PX, PY, Dist, Proj, Period, Dash: Double;
  X0, Y0, X1, Y1, X, Y: Integer;
begin
  if AThickness <= 0 then Exit;
  DX := AX1 - AX0;
  DY := AY1 - AY0;
  Len2 := DX * DX + DY * DY;
  Len := Sqrt(Len2);
  X0 := Floor(Min(AX0, AX1) - AThickness);
  Y0 := Floor(Min(AY0, AY1) - AThickness);
  X1 := Ceil(Max(AX0, AX1) + AThickness);
  Y1 := Ceil(Max(AY0, AY1) + AThickness);
  if (AStyle = 'dotted') then
  begin
    Dash := AThickness;
    Period := 2 * AThickness;
  end
  else if (AStyle = 'dashed') then
  begin
    Dash := 3 * AThickness;
    Period := 5 * AThickness;
  end
  else
  begin
    Dash := 0;
    Period := 0;
  end;
  for Y := Y0 to Y1 do
    for X := X0 to X1 do
    begin
      PX := X + 0.5;
      PY := Y + 0.5;
      if Len2 > 0 then
        Proj := ((PX - AX0) * DX + (PY - AY0) * DY) / Len
      else
        Proj := 0;
      if Len2 > 0 then
      begin
        // butt caps: pixels projecting outside the segment are skipped
        var TT := ((PX - AX0) * DX + (PY - AY0) * DY) / Len2;
        if (TT < 0) or (TT > 1) then Continue;
        Dist := Sqrt(Sqr(PX - (AX0 + DX * TT)) + Sqr(PY - (AY0 + DY * TT)));
        Proj := TT * Len;
      end
      else
        Dist := Sqrt(Sqr(PX - AX0) + Sqr(PY - AY0));
      if Dist > AThickness / 2 + 0.5 then Continue;
      if (Period > 0) and (Frac(Proj / Period) * Period >= Dash) then Continue;
      // 40.a distance-coverage anti-aliasing at the stroke edges
      var Cov := Max(0.0, Min(1.0, AThickness / 2 + 0.5 - Dist));
      if Cov <= 0 then Continue;
      if Cov >= 1 then
        ACanvas.SetPixel(X, Y, AColor)
      else
      begin
        var Scaled := AColor;
        Scaled.A := Byte(Round(AColor.A * Cov));
        ACanvas.BlendPixel(X, Y, Scaled);
      end;
    end;
end;

function RadiusAt(const AItem: TGpRenderItem; const AIndex: Integer): Double;
begin
  Result := 0;
  if AIndex < Length(AItem.CornerRadius) then
    Result := AItem.CornerRadius[AIndex];
end;

function XformPoint(const AItem: TGpRenderItem; const AX, AY: Double): TGpPointF;
begin
  if AItem.HasTransform then
    Result := AItem.Transform.TransformPoint(TGpPointF.Create(AX, AY))
  else
    Result := TGpPointF.Create(AX, AY);
end;

function ShadeRgba(const AColor: TGpRgba; const AFactor: Double): TGpRgba;
begin
  Result := TGpRgba.Create(
    Max(0, Min(255, Round(AColor.R * AFactor))),
    Max(0, Min(255, Round(AColor.G * AFactor))),
    Max(0, Min(255, Round(AColor.B * AFactor))), AColor.A);
end;

procedure PaintBorder(var ACanvas: TGpCanvas; const AItem: TGpRenderItem);
var
  R: TGpLayoutRect;
  Col: TGpRgba;
  L, T, RT, B: Double;
  WT, WR, WB, WL: Integer;
  I: Integer;
  StyleV: string;
  SideCol: TGpRgba;
  TLh, TLv, TRh, TRv, BRh, BRv, BLh, BLv: Double;

  procedure RunLocal(const AX0, AY0, AX1, AY1: Double; const AThick: Integer;
    const AStyleStr: string; const ACol: TGpRgba);
  var
    Q0, Q1: TGpPointF;
  begin
    Q0 := XformPoint(AItem, AX0, AY0);
    Q1 := XformPoint(AItem, AX1, AY1);
    PaintSegmentRun(ACanvas, Q0.X, Q0.Y, Q1.X, Q1.Y, AThick, AStyleStr, ACol);
  end;

  procedure ArcCorner(const ACX, ACY, ARX, ARY, AA0, AA1: Double;
    const AThick: Integer; const ACol: TGpRgba);
  var
    K, N: Integer;
    Prev, Cur: TGpPointF;
    Ang2: Double;
  begin
    if (ARX <= 0) or (ARY <= 0) or (AThick <= 0) then Exit;
    N := Max(2, Ceil(Max(ARX, ARY) * Pi / 2));
    Prev := XformPoint(AItem, ACX + ARX * Cos(AA0), ACY + ARY * Sin(AA0));
    for K := 1 to N do
    begin
      Ang2 := AA0 + (AA1 - AA0) * K / N;
      Cur := XformPoint(AItem, ACX + ARX * Cos(Ang2), ACY + ARY * Sin(Ang2));
      PaintSegmentRun(ACanvas, Prev.X, Prev.Y, Cur.X, Cur.Y, AThick, 'solid', ACol);
      Prev := Cur;
    end;
  end;

  function SideStyle(const AIdx: Integer): string;
  begin
    if AIdx < Length(AItem.BorderStyles) then
      Result := AItem.BorderStyles[AIdx]
    else
      Result := 'solid';
  end;

  function SideColor(const AIdx: Integer; out AOut: TGpRgba): Boolean;
  begin
    Result := (AIdx < Length(AItem.BorderColors)) and
      TGpColor.TryParseCssColorRgba(AItem.BorderColors[AIdx], AOut);
    if Result then
    begin
      var St := SideStyle(AIdx);
      if (St = 'groove') or (St = 'inset') then
        AOut := ShadeRgba(AOut, 0.65)
      else if (St = 'ridge') or (St = 'outset') then
        AOut := ShadeRgba(AOut, 1.35);
    end;
  end;

begin
  if Length(AItem.BorderWidths) < 4 then Exit;
  R := AItem.Rect;
  L := R.Left;
  T := R.Top;
  RT := R.Left + R.Width;
  B := R.Top + R.Height;
  WT := Round(AItem.BorderWidths[0]);
  WR := Round(AItem.BorderWidths[1]);
  WB := Round(AItem.BorderWidths[2]);
  WL := Round(AItem.BorderWidths[3]);
  TLh := RadiusAt(AItem, 0); TLv := RadiusAt(AItem, 1);
  TRh := RadiusAt(AItem, 2); TRv := RadiusAt(AItem, 3);
  BRh := RadiusAt(AItem, 4); BRv := RadiusAt(AItem, 5);
  BLh := RadiusAt(AItem, 6); BLv := RadiusAt(AItem, 7);
  for I := 0 to 3 do
  begin
    if Round(AItem.BorderWidths[I]) <= 0 then Continue;
    StyleV := SideStyle(I);
    if (StyleV = 'none') or (StyleV = '') then Continue;
    if not SideColor(I, SideCol) then Continue;
    case I of
      0: // top
        if StyleV = 'double' then
        begin
          var T1 := Max(1, WT div 3);
          RunLocal(L + TLh, T + T1 / 2, RT - TRh, T + T1 / 2, T1, 'solid', SideCol);
          RunLocal(L + TLh, T + WT - T1 / 2, RT - TRh, T + WT - T1 / 2, T1, 'solid', SideCol);
        end
        else
          RunLocal(L + TLh, T + WT / 2, RT - TRh, T + WT / 2, WT, StyleV, SideCol);
      1: // right
        begin
          var Y0 := T + TRv;
          if TRv <= 0 then Y0 := T + WT;
          var Y1 := B - BRv;
          if BRv <= 0 then Y1 := B - WB;
          if StyleV = 'double' then
          begin
            var T1 := Max(1, WR div 3);
            RunLocal(RT - WR + T1 / 2, Y0, RT - WR + T1 / 2, Y1, T1, 'solid', SideCol);
            RunLocal(RT - T1 / 2, Y0, RT - T1 / 2, Y1, T1, 'solid', SideCol);
          end
          else
            RunLocal(RT - WR / 2, Y0, RT - WR / 2, Y1, WR, StyleV, SideCol);
        end;
      2: // bottom
        if StyleV = 'double' then
        begin
          var T1 := Max(1, WB div 3);
          RunLocal(L + BLh, B - WB + T1 / 2, RT - BRh, B - WB + T1 / 2, T1, 'solid', SideCol);
          RunLocal(L + BLh, B - T1 / 2, RT - BRh, B - T1 / 2, T1, 'solid', SideCol);
        end
        else
          RunLocal(L + BLh, B - WB / 2, RT - BRh, B - WB / 2, WB, StyleV, SideCol);
    else // left
      begin
        var Y0 := T + TLv;
        if TLv <= 0 then Y0 := T + WT;
        var Y1 := B - BLv;
        if BLv <= 0 then Y1 := B - WB;
        if StyleV = 'double' then
        begin
          var T1 := Max(1, WL div 3);
          RunLocal(L + T1 / 2, Y0, L + T1 / 2, Y1, T1, 'solid', SideCol);
          RunLocal(L + WL - T1 / 2, Y0, L + WL - T1 / 2, Y1, T1, 'solid', SideCol);
        end
        else
          RunLocal(L + WL / 2, Y0, L + WL / 2, Y1, WL, StyleV, SideCol);
      end;
    end;
  end;
  // 39.d corner arcs (staged: solid, thickness/color from adjacent side)
  if SideColor(0, Col) and (WT > 0) then
  begin
    ArcCorner(L + TLh, T + TLv, TLh, TLv, Pi, 3 * Pi / 2, WT, Col);
    ArcCorner(RT - TRh, T + TRv, TRh, TRv, 3 * Pi / 2, 2 * Pi, WT, Col);
  end;
  if SideColor(2, Col) and (WB > 0) then
  begin
    ArcCorner(RT - BRh, B - BRv, BRh, BRv, 0, Pi / 2, WB, Col);
    ArcCorner(L + BLh, B - BLv, BLh, BLv, Pi / 2, Pi, WB, Col);
  end;
end;

// ---------- 39.d filled-rect / shadow / selection painting ----------

procedure BlendPixel(var ACanvas: TGpCanvas; const AX, AY: Integer; const ASrc: TGpRgba);
begin
  ACanvas.BlendPixel(AX, AY, ASrc); // 40.a: shared source-over (clip-aware)
end;

// axis-aligned bounds of a rect corners mapped through AItem.Transform
procedure TransformedBounds(const AItem: TGpRenderItem; const ARect: TGpLayoutRect;
  out AX0, AY0, AX1, AY1: Integer);
var
  Pts: array[0..3] of TGpPointF;
  I: Integer;
  MinX, MinY, MaxX, MaxY: Double;
begin
  Pts[0] := XformPoint(AItem, ARect.Left, ARect.Top);
  Pts[1] := XformPoint(AItem, ARect.Left + ARect.Width, ARect.Top);
  Pts[2] := XformPoint(AItem, ARect.Left, ARect.Top + ARect.Height);
  Pts[3] := XformPoint(AItem, ARect.Left + ARect.Width, ARect.Top + ARect.Height);
  MinX := Pts[0].X; MinY := Pts[0].Y; MaxX := MinX; MaxY := MinY;
  for I := 1 to 3 do
  begin
    if Pts[I].X < MinX then MinX := Pts[I].X;
    if Pts[I].Y < MinY then MinY := Pts[I].Y;
    if Pts[I].X > MaxX then MaxX := Pts[I].X;
    if Pts[I].Y > MaxY then MaxY := Pts[I].Y;
  end;
  AX0 := Floor(MinX);
  AY0 := Floor(MinY);
  AX1 := Ceil(MaxX);
  AY1 := Ceil(MaxY);
end;

// fill AItem.Rect honoring corner radius + transform (inverse mapping);
// 40.a: 4x4 supersampled coverage at edges blends partial pixels
procedure PaintFilledRectItem(var ACanvas: TGpCanvas; const AItem: TGpRenderItem;
  const AColor: TGpRgba; const ABlend: Boolean);
var
  Inv: TGpMatrix;
  HasInv: Boolean;
  AX0, AY0, AX1, AY1, X, Y: Integer;

  function CoverageAt(const AX, AY: Integer): Double;
  var
    I, J, N: Integer;
    Pt, Local: TGpPointF;
  begin
    N := 0;
    for J := 0 to 3 do
      for I := 0 to 3 do
      begin
        Pt := TGpPointF.Create(AX + (I + 0.5) / 4, AY + (J + 0.5) / 4);
        if AItem.HasTransform then
          Local := Inv.TransformPoint(Pt)
        else
          Local := Pt;
        if PointInRoundedRect(Local.X, Local.Y, AItem.Rect, AItem.CornerRadius) then
          Inc(N);
      end;
    Result := N / 16;
  end;

var
  Cov: Double;
  Scaled: TGpRgba;
begin
  if (AItem.Rect.Width <= 0) or (AItem.Rect.Height <= 0) then Exit;
  if (not AItem.HasTransform) and (Length(AItem.CornerRadius) = 0) then
  begin
    ACanvas.FillRect(AItem.Rect, AColor); // coverage AA built in
    Exit;
  end;
  if AItem.HasTransform then
  begin
    HasInv := AItem.Transform.TryInverse(Inv);
    if not HasInv then Exit;
    TransformedBounds(AItem, AItem.Rect, AX0, AY0, AX1, AY1);
  end
  else
  begin
    AX0 := Floor(AItem.Rect.Left);
    AY0 := Floor(AItem.Rect.Top);
    AX1 := Ceil(AItem.Rect.Left + AItem.Rect.Width);
    AY1 := Ceil(AItem.Rect.Top + AItem.Rect.Height);
  end;
  for Y := AY0 to AY1 - 1 do
    for X := AX0 to AX1 - 1 do
    begin
      Cov := CoverageAt(X, Y);
      if Cov <= 0 then Continue;
      if (Cov >= 1) and (not ABlend) and (AColor.A >= 255) then
        ACanvas.SetPixel(X, Y, AColor)
      else
      begin
        Scaled := AColor;
        Scaled.A := Byte(Round(AColor.A * Cov));
        BlendPixel(ACanvas, X, Y, Scaled);
      end;
    end;
end;

procedure PaintBoxShadow(var ACanvas: TGpCanvas; const AItem: TGpRenderItem);
var
  Col: TGpRgba;
  Base: TGpLayoutRect;
  Inv: TGpMatrix;
  HasInv: Boolean;
  Expand: Double;
  AX0, AY0, AX1, AY1, X, Y: Integer;
  Local: TGpPointF;
  OX, OY, Dist, Factor: Double;
  SrcA: Integer;
  Blurred: TGpRgba;
begin
  if AItem.ShadowInset then Exit; // staged: inset shadows not painted
  if not TGpColor.TryParseCssColorRgba(AItem.ShadowColor, Col) then
    Col := TGpRgba.Create(0, 0, 0, 255);
  Base := TGpLayoutRect.Create(
    AItem.Rect.Left - AItem.ShadowSpread + AItem.ShadowOffsetX,
    AItem.Rect.Top - AItem.ShadowSpread + AItem.ShadowOffsetY,
    AItem.Rect.Width + 2 * AItem.ShadowSpread,
    AItem.Rect.Height + 2 * AItem.ShadowSpread);
  if (Base.Width <= 0) or (Base.Height <= 0) then Exit;
  Expand := Max(0, AItem.ShadowBlur);
  HasInv := True;
  if AItem.HasTransform then
    HasInv := AItem.Transform.TryInverse(Inv);
  if not HasInv then Exit;
  // bounds: transformed base corners expanded by blur (staged padding)
  var BoundsRect: TGpLayoutRect;
  BoundsRect := Default(TGpLayoutRect);
  BoundsRect.Left := Base.Left - Expand;
  BoundsRect.Top := Base.Top - Expand;
  BoundsRect.Width := Base.Width + 2 * Expand;
  BoundsRect.Height := Base.Height + 2 * Expand;
  var FakeItem := AItem;
  TransformedBounds(FakeItem, BoundsRect, AX0, AY0, AX1, AY1);
  for Y := AY0 to AY1 - 1 do
    for X := AX0 to AX1 - 1 do
    begin
      if AItem.HasTransform then
        Local := Inv.TransformPoint(TGpPointF.Create(X + 0.5, Y + 0.5))
      else
        Local := TGpPointF.Create(X + 0.5, Y + 0.5);
      OX := Max(Base.Left - Local.X, Max(0, Local.X - (Base.Left + Base.Width)));
      OY := Max(Base.Top - Local.Y, Max(0, Local.Y - (Base.Top + Base.Height)));
      Dist := Sqrt(OX * OX + OY * OY);
      if Dist <= 0 then
        Factor := 1
      else if Expand > 0 then
        Factor := Max(0, 1 - Dist / Expand)
      else
        Continue;
      if Factor <= 0 then Continue;
      SrcA := Round(Col.A * Factor);
      if SrcA <= 0 then Continue;
      Blurred := TGpRgba.Create(Col.R, Col.G, Col.B, Byte(Min(255, SrcA)));
      BlendPixel(ACanvas, X, Y, Blurred);
    end;
end;

procedure PaintSelectionItem(var ACanvas: TGpCanvas; const AItem: TGpRenderItem);
var
  Col: TGpRgba;
begin
  if TGpColor.TryParseCssColorRgba(AItem.Color, Col) then
    PaintFilledRectItem(ACanvas, AItem, Col, False);
end;

procedure PaintCaretItem(var ACanvas: TGpCanvas; const AItem: TGpRenderItem);
var
  Col: TGpRgba;
begin
  if not TGpColor.TryParseCssColorRgba(AItem.Color, Col) then
    Col := TGpRgba.Create(0, 0, 0, 255);
  PaintFilledRectItem(ACanvas, AItem, Col, False);
end;

procedure PaintScrollbarItem(var ACanvas: TGpCanvas; const AItem: TGpRenderItem);
var
  Track, Thumb: TGpRgba;
  Fake: TGpRenderItem;
begin
  if not TGpColor.TryParseCssColorRgba(AItem.Color, Track) then
    Track := TGpRgba.Create(240, 240, 240, 255);
  if not TGpColor.TryParseCssColorRgba(AItem.StrokeColor, Thumb) then
    Thumb := TGpRgba.Create(160, 160, 160, 255);
  Fake := AItem;
  Fake.CornerRadius := nil;
  PaintFilledRectItem(ACanvas, Fake, Track, False);
  Fake.Rect := AItem.ThumbRect;
  PaintFilledRectItem(ACanvas, Fake, Thumb, False);
end;

// ---------- 39.b text painting (WinGDI glyphs + decorations) ----------

function GdiGenericFamily(const AName: string): string;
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

function FirstFamilyOf(const AValue: string): string;
var
  Comma: Integer;
  S: string;
begin
  S := Trim(AValue);
  Comma := Pos(',', S);
  if Comma > 0 then
    S := Trim(Copy(S, 1, Comma - 1));
  if (Length(S) >= 2) and ((S[1] = '"') or (S[1] = '''')) and
    (S[Length(S)] = S[1]) then
    S := Copy(S, 2, Length(S) - 2);
  Result := GdiGenericFamily(Trim(S));
end;

// Paints glyphs through a DIB copied from the canvas (staged: whole-canvas
// copy per text item). Returns text em top / baseline for decorations.
function PaintTextGlyphsGdi(var ACanvas: TGpCanvas; const AItem: TGpRenderItem;
  const AColor: TGpRgba; out ATextTopY, ABaselineY, AAscent: Integer): Boolean;
var
  OldDib, OldFont: HGDIOBJ;
  MemDC: HDC;
  Info: TBitmapInfo;
  Bits: Pointer;
  Dib: HBITMAP;
  Font: HFONT;
  LF: TLogFontW;
  TM: TTextMetricW;
  FaceName: string;
  YFudge: Integer;
  X, Y: Integer;
  Px: TGpRgba;
  P: PByte;
begin
  Result := False;
  ATextTopY := Round(AItem.Rect.Top);
  AAscent := Round(AItem.FontSizePx * 0.8);
  ABaselineY := ATextTopY + AAscent;
  if (ACanvas.Width <= 0) or (ACanvas.Height <= 0) or (AItem.Text = '') or
    (AItem.FontSizePx <= 0) then
    Exit;
  MemDC := CreateCompatibleDC(0);
  if MemDC = 0 then Exit;
  try
    Info := Default(TBitmapInfo);
    Info.bmiHeader.biSize := SizeOf(TBitmapInfoHeader);
    Info.bmiHeader.biWidth := ACanvas.Width;
    Info.bmiHeader.biHeight := -ACanvas.Height;
    Info.bmiHeader.biPlanes := 1;
    Info.bmiHeader.biBitCount := 32;
    Info.bmiHeader.biCompression := BI_RGB;
    Dib := CreateDIBSection(MemDC, Info, DIB_RGB_COLORS, Bits, 0, 0);
    if Dib = 0 then Exit;
    OldDib := SelectObject(MemDC, Dib);
    try
      P := PByte(Bits);
      for Y := 0 to ACanvas.Height - 1 do
        for X := 0 to ACanvas.Width - 1 do
        begin
          Px := ACanvas.Pixel(X, Y);
          var Off := (Y * ACanvas.Width + X) * 4;
          P[Off] := Px.B;
          P[Off + 1] := Px.G;
          P[Off + 2] := Px.R;
          P[Off + 3] := 255;
        end;
      FaceName := AItem.FaceFamily;
      if FaceName = '' then
        FaceName := FirstFamilyOf(AItem.FontFamily);
      if FaceName = '' then
        FaceName := 'Arial';
      LF := Default(TLogFontW);
      LF.lfHeight := -Round(AItem.FontSizePx);
      LF.lfWeight := AItem.FontWeightInt;
      if (AItem.FontWeightInt <= 0) then
        LF.lfWeight := 400;
      if (AItem.FontStyleStr = 'italic') or (AItem.FontStyleStr = 'oblique') then
        LF.lfItalic := 1;
      LF.lfCharSet := DEFAULT_CHARSET;
      LF.lfOutPrecision := OUT_DEFAULT_PRECIS;
      LF.lfQuality := ANTIALIASED_QUALITY;
      LF.lfPitchAndFamily := DEFAULT_PITCH;
      StrLCopy(@LF.lfFaceName[0], PWideChar(FaceName), LF_FACESIZE - 1);
      Font := CreateFontIndirectW(LF);
      if Font = 0 then Exit;
      OldFont := SelectObject(MemDC, Font);
      try
        SetBkMode(MemDC, TRANSPARENT);
        SetTextColor(MemDC, RGB(AColor.R, AColor.G, AColor.B));
        // 39.d: CSS transform via GDI world transform (local coords unchanged)
        if AItem.HasTransform then
        begin
          SetGraphicsMode(MemDC, GM_ADVANCED);
          var XF: TXform;
          XF := Default(TXform);
          XF.eM11 := AItem.Transform.A;
          XF.eM12 := AItem.Transform.B;
          XF.eM21 := AItem.Transform.C;
          XF.eM22 := AItem.Transform.D;
          XF.eDx := AItem.Transform.E;
          XF.eDy := AItem.Transform.F;
          SetWorldTransform(MemDC, XF);
        end;
        if GetTextMetricsW(MemDC, TM) then
        begin
          AAscent := TM.tmAscent;
          if AItem.HasBaseline then
            YFudge := Round(AItem.Rect.Top + AItem.BaselineOffset) - AAscent
          else
            YFudge := Round(AItem.Rect.Top + Max(0, (AItem.Rect.Height - TM.tmHeight) / 2));
        end
        else
          YFudge := Round(AItem.Rect.Top);
        ATextTopY := YFudge;
        ABaselineY := YFudge + AAscent;
        ExtTextOutW(MemDC, Round(AItem.Rect.Left), YFudge,
          Ord(AItem.RightToLeft) * ETO_RTLREADING, nil, PWideChar(AItem.Text), Length(AItem.Text), nil);
        Result := True;
      finally
        SelectObject(MemDC, OldFont);
        DeleteObject(Font);
      end;
      for Y := 0 to ACanvas.Height - 1 do
        for X := 0 to ACanvas.Width - 1 do
        begin
          var Off := (Y * ACanvas.Width + X) * 4;
          Px := ACanvas.Pixel(X, Y);
          ACanvas.SetPixel(X, Y, TGpRgba.Create(P[Off + 2], P[Off + 1], P[Off], Px.A));
        end;
    finally
      SelectObject(MemDC, OldDib);
      DeleteObject(Dib);
    end;
  finally
    DeleteDC(MemDC);
  end;
end;

procedure PaintDecorationLine(var ACanvas: TGpCanvas; const AX0, AY, AWidth,
  AThickness: Integer; const AStyle: string; const AColor: TGpRgba);
var
  X, Phase: Integer;
begin
  if AWidth <= 0 then Exit;
  if AStyle = 'dotted' then
  begin
    X := AX0;
    while X < AX0 + AWidth do
    begin
      ACanvas.FillRect(TGpLayoutRect.Create(X, AY, AThickness, AThickness), AColor);
      X := X + 2 * AThickness;
    end;
  end
  else if AStyle = 'dashed' then
  begin
    X := AX0;
    while X < AX0 + AWidth do
    begin
      ACanvas.FillRect(TGpLayoutRect.Create(X, AY, Min(3 * AThickness, AX0 + AWidth - X), AThickness), AColor);
      X := X + 5 * AThickness;
    end;
  end
  else if AStyle = 'double' then
  begin
    ACanvas.FillRect(TGpLayoutRect.Create(AX0, AY, AWidth, AThickness), AColor);
    ACanvas.FillRect(TGpLayoutRect.Create(AX0, AY + AThickness + 1, AWidth, AThickness), AColor);
  end
  else if AStyle = 'wavy' then
  begin
    for X := AX0 to AX0 + AWidth - 1 do
    begin
      Phase := (X - AX0) mod 6;
      var DY := 0;
      if Phase = 2 then DY := 1
      else if Phase = 4 then DY := -1;
      ACanvas.SetPixel(X, AY + DY, AColor);
    end;
  end
  else
    ACanvas.FillRect(TGpLayoutRect.Create(AX0, AY, AWidth, AThickness), AColor);
end;

procedure PaintTextItem(var ACanvas: TGpCanvas; const AItem: TGpRenderItem);
var
  Col, DecoCol: TGpRgba;
  TextTopY, BaselineY, Ascent, Thick, OffsetPx: Integer;
  I: Integer;
  Line: string;
begin
  if not TGpColor.TryParseCssColorRgba(AItem.Color, Col) then
    Col := TGpRgba.Create(0, 0, 0, 255);
  PaintTextGlyphsGdi(ACanvas, AItem, Col, TextTopY, BaselineY, Ascent);
  if AItem.PositionedRun.Face <> nil then
  begin
    BaselineY := Round(AItem.Rect.Top + AItem.BaselineOffset);
    Ascent := Round(AItem.PositionedRun.Metrics.Ascent);
    TextTopY := BaselineY - Ascent;
  end;
  if Length(AItem.DecorationLines) = 0 then Exit;
  if TGpColor.TryParseCssColorRgba(AItem.DecorationColor, DecoCol) then
    Col := DecoCol
  else
    DecoCol := Col;
  Thick := Round(AItem.DecorationThicknessPx);
  if Thick < 1 then
    Thick := 1;
  OffsetPx := Round(AItem.UnderlineOffsetPx);
  if OffsetPx <= 0 then
    OffsetPx := Max(1, Round(AItem.FontSizePx * 0.15));
  for I := 0 to High(AItem.DecorationLines) do
  begin
    Line := AItem.DecorationLines[I];
    var YLine: Integer;
    if Line = 'underline' then
      YLine := BaselineY + OffsetPx
    else if Line = 'overline' then
      YLine := TextTopY
    else if Line = 'line-through' then
      YLine := BaselineY - Max(1, Ascent div 4)
    else
      Continue;
    if AItem.HasTransform then
    begin
      // 39.d: decorations follow the text transform (wavy staged as solid)
      var SegStyle := AItem.DecorationStyle;
      if SegStyle = 'wavy' then
        SegStyle := 'solid';
      var P0 := XformPoint(AItem, AItem.Rect.Left, YLine);
      var P1 := XformPoint(AItem, AItem.Rect.Left + AItem.Rect.Width, YLine);
      PaintSegmentRun(ACanvas, P0.X, P0.Y, P1.X, P1.Y, Thick, SegStyle, DecoCol);
      if SegStyle = 'double' then
      begin
        P0 := XformPoint(AItem, AItem.Rect.Left, YLine + Thick + 1);
        P1 := XformPoint(AItem, AItem.Rect.Left + AItem.Rect.Width, YLine + Thick + 1);
        PaintSegmentRun(ACanvas, P0.X, P0.Y, P1.X, P1.Y, Thick, 'solid', DecoCol);
      end;
    end
    else
      PaintDecorationLine(ACanvas, Round(AItem.Rect.Left), YLine,
        Round(AItem.Rect.Width), Thick, AItem.DecorationStyle, DecoCol);
  end;
end;

// ---------- 39.c image painting (bilinear when scaled, alpha blend) ----------

// 40.a bilinear sample at fractional source coordinates (clamped edges)
class function TGpRendererSoft.BilinearSample(const APixels: TArray<TGpRgba>; const AW, AH: Integer;
  AX, AY: Double): TGpRgba;
var
  X0, Y0, X1, Y1: Integer;
  FX, FY: Double;
  C00, C10, C01, C11: TGpRgba;
begin
  if (AW <= 0) or (AH <= 0) then
    Exit(TGpRgba.Create(0, 0, 0, 0));
  AX := EnsureRange(AX, 0, AW - 1);
  AY := EnsureRange(AY, 0, AH - 1);
  X0 := Floor(AX);
  Y0 := Floor(AY);
  X1 := Min(X0 + 1, AW - 1);
  Y1 := Min(Y0 + 1, AH - 1);
  FX := AX - X0;
  FY := AY - Y0;
  C00 := APixels[Y0 * AW + X0];
  C10 := APixels[Y0 * AW + X1];
  C01 := APixels[Y1 * AW + X0];
  C11 := APixels[Y1 * AW + X1];
  // Weight RGB by alpha so hidden colors do not bleed into visible pixels.
  var W00 := (1 - FX) * (1 - FY) * C00.A;
  var W10 := FX * (1 - FY) * C10.A;
  var W01 := (1 - FX) * FY * C01.A;
  var W11 := FX * FY * C11.A;
  var Alpha := W00 + W10 + W01 + W11;
  if Round(Alpha) = 0 then
    Exit(TGpRgba.Create(0, 0, 0, 0));
  Result := TGpRgba.Create(
    Round((C00.R * W00 + C10.R * W10 + C01.R * W01 + C11.R * W11) / Alpha),
    Round((C00.G * W00 + C10.G * W10 + C01.G * W01 + C11.G * W11) / Alpha),
    Round((C00.B * W00 + C10.B * W10 + C01.B * W01 + C11.B * W11) / Alpha),
    Round(Alpha));
end;

procedure PaintImageItem(var ACanvas: TGpCanvas; const AItem: TGpRenderItem);
var
  W, H: Integer;
  Pixels: TArray<TGpRgba>;
  DX, DY: Integer;
  SrcCol: TGpRgba;
begin
  if AItem.Rect.IsEmpty or (Length(AItem.ImageBytes) = 0) then Exit;
  if not TGpRendererSoft.DecodeImageBytes(AItem.ImageBytes, W, H, Pixels) then Exit;
  if (W <= 0) or (H <= 0) then Exit;
  var Dest := AItem.ImageObjectRect(W, H);
  var Bounds := Dest.Intersect(AItem.Rect);
  if Bounds.IsEmpty then Exit;
  // 39.d: transformed images inverse-map each destination pixel
  if AItem.HasTransform then
  begin
    var Inv: TGpMatrix;
    if not AItem.Transform.TryInverse(Inv) then Exit;
    var BX0, BY0, BX1, BY1: Integer;
    TransformedBounds(AItem, Bounds, BX0, BY0, BX1, BY1);
    for DY := Max(0, BY0) to Min(ACanvas.Height, BY1) - 1 do
      for DX := Max(0, BX0) to Min(ACanvas.Width, BX1) - 1 do
      begin
        var Local := Inv.TransformPoint(TGpPointF.Create(DX + 0.5, DY + 0.5));
        if not Bounds.ContainsPoint(Local) then Continue;
        if not PointInRoundedRect(Local.X, Local.Y, AItem.Rect, AItem.CornerRadius) then Continue;
        var FX := (Local.X - Dest.Left) / Dest.Width * W - 0.5;
        var FY := (Local.Y - Dest.Top) / Dest.Height * H - 0.5;
        BlendPixel(ACanvas, DX, DY, TGpRendererSoft.BilinearSample(Pixels, W, H, FX, FY));
      end;
    Exit;
  end;
  var X0 := Round(Dest.Left);
  var Y0 := Round(Dest.Top);
  var DestW := Round(Dest.Right) - X0;
  var DestH := Round(Dest.Bottom) - Y0;
  if (DestW <= 0) or (DestH <= 0) then Exit;
  for DY := Max(0, Round(Bounds.Top)) to Min(ACanvas.Height, Round(Bounds.Bottom)) - 1 do
  begin
    for DX := Max(0, Round(Bounds.Left)) to Min(ACanvas.Width, Round(Bounds.Right)) - 1 do
    begin
      if (Length(AItem.CornerRadius) = 8) and
        (not PointInRoundedRect(DX + 0.5, DY + 0.5, AItem.Rect, AItem.CornerRadius)) then
        Continue;
      if (DestW <> W) or (DestH <> H) then
        // 40.a bilinear when scaled; nearest at 1:1 (exact pixels)
        SrcCol := TGpRendererSoft.BilinearSample(Pixels, W, H,
          (DX - X0 + 0.5) * (W / DestW) - 0.5,
          (DY - Y0 + 0.5) * (H / DestH) - 0.5)
      else
        SrcCol := Pixels[(DY - Y0) * W + DX - X0];
      ACanvas.BlendPixel(DX, DY, SrcCol);
    end;
  end;
end;

// 39.d paint loop: display-list order (39.d stacking handled in
// Gp.Render); clip stack on the canvas; opacity groups render to an
// offscreen canvas then blend with the group alpha.
procedure PaintRange(var ACanvas: TGpCanvas; const AList: TGpDisplayList;
  var AIndex: Integer; const AW, AH: Integer);

  procedure PaintOne(const AIt: TGpRenderItem);
  var
    Col: TGpRgba;
  begin
    case AIt.Kind of
      gpRenderBackground:
        if TGpColor.TryParseCssColorRgba(AIt.Color, Col) then
          PaintFilledRectItem(ACanvas, AIt, Col, False);
      gpRenderSvgShape:
        TGpSvgRasterizer.PaintSvgShape(ACanvas, AIt);
      gpRenderSvgEffect:
        begin
          var Target: ^TGpCanvas := @ACanvas;
          TGpSvgEffectRaster.Composite(AIt, TGpRectF.Create(0, 0, AW, AH),
            procedure(X, Y: Integer; const AColor: TGpRgba)
            begin
              Target^.BlendPixel(X, Y, AColor);
            end);
        end;
      gpRenderBorder:
        PaintBorder(ACanvas, AIt);
      gpRenderText:
        PaintTextItem(ACanvas, AIt);
      gpRenderImage:
        PaintImageItem(ACanvas, AIt);
      gpRenderBoxShadow:
        PaintBoxShadow(ACanvas, AIt);
      gpRenderSelection:
        PaintSelectionItem(ACanvas, AIt);
      gpRenderCaret:
        PaintCaretItem(ACanvas, AIt);
      gpRenderScrollbar:
        PaintScrollbarItem(ACanvas, AIt);
      gpRenderClip:
        begin
          var R := AIt.Rect;
          if AIt.HasTransform then
            R := R.TransformBounds(AIt.Transform);
          ACanvas.PushClip(AIt.ClipRectWithin(R, TGpLayoutRect.Create(0, 0, AW, AH)), AIt.CornerRadius);
        end;
      gpRenderClipEnd:
        ACanvas.PopClip;
    end;
  end;

var
  It: TGpRenderItem;
  Inner: TGpCanvas;
  X, Y: Integer;
  Src: TGpRgba;
  A: Integer;
begin
  while AIndex < AList.Count do
  begin
    It := AList.Item(AIndex);
    Inc(AIndex);
    if It.Kind = gpRenderOpacityEnd then
      Exit;
    if It.Kind = gpRenderOpacityGroup then
    begin
      Inner := TGpCanvas.Create(AW, AH, TGpRgba.Create(0, 0, 0, 0));
      PaintRange(Inner, AList, AIndex, AW, AH);
      for Y := 0 to AH - 1 do
        for X := 0 to AW - 1 do
        begin
          Src := Inner.Pixel(X, Y);
          A := Round(Src.A * It.Opacity);
          if A <= 0 then Continue;
          BlendPixel(ACanvas, X, Y, TGpRgba.Create(Src.R, Src.G, Src.B, Byte(Min(255, A))));
        end;
      Continue;
    end;
    PaintOne(It);
  end;
end;

class function TGpRendererSoft.Render(const ADisplayList: TGpDisplayList; const AWidth, AHeight: Integer;
  const AClear: TGpRgba): TGpCanvas;
var
  Idx: Integer;
begin
  Result := TGpCanvas.Create(AWidth, AHeight, AClear);
  Idx := 0;
  PaintRange(Result, ADisplayList, Idx, AWidth, AHeight);
end;

class function TGpRendererSoft.RenderPPM(const ADisplayList: TGpDisplayList; const AWidth, AHeight: Integer;
  const AClear: TGpRgba): RawByteString;
begin
  Result := Render(ADisplayList, AWidth, AHeight, AClear).ToPPM;
end;

class function TGpRendererSoft.RenderPNG(const ADisplayList: TGpDisplayList; const AWidth, AHeight: Integer;
  const AClear: TGpRgba): RawByteString;
begin
  Result := Render(ADisplayList, AWidth, AHeight, AClear).ToPNG;
end;

end.







