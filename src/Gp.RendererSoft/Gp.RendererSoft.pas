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
  end;

// CSS color parsing moved to Gp.Color.TGpColor (PLAN 14.c)

implementation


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

procedure TGpBitmap.Clear(const AColor: TGpRgba);
var
  I: Integer;
begin
  for I := 0 to FWidth * FHeight - 1 do FPixels[I] := AColor;
end;

procedure TGpBitmap.FillRect(const ARect: TGpLayoutRect; const AColor: TGpRgba);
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

procedure PaintSvgSegment(var ACanvas: TGpCanvas; const AX0, AY0, AX1, AY1: Double; const AColor: TGpRgba);
var
  Steps, S: Integer;
  DX, DY: Double;
begin
  DX := AX1 - AX0;
  DY := AY1 - AY0;
  Steps := Round(Max(Abs(DX), Abs(DY)));
  if Steps < 1 then
    Steps := 1;
  for S := 0 to Steps do
    ACanvas.SetPixel(Round(AX0 + DX * S / Steps), Round(AY0 + DY * S / Steps), AColor);
end;

function LerpRgba(const A, B: TGpRgba; const AT: Double): TGpRgba;
var
  T: Double;
begin
  T := AT;
  if T < 0 then
    T := 0;
  if T > 1 then
    T := 1;
  Result := TGpRgba.Create(
    Round(A.R + (B.R - A.R) * T),
    Round(A.G + (B.G - A.G) * T),
    Round(A.B + (B.B - A.B) * T),
    Round(A.A + (B.A - A.A) * T));
end;

procedure PaintSvgShape(var ACanvas: TGpCanvas; const AItem: TGpRenderItem);
var
  FillCol, StrokeCol, ColA, ColB: TGpRgba;
  HasFill, HasStroke, IsGrad: Boolean;
  R: TGpLayoutRect;
  X, Y, X0, Y0, X1, Y1: Integer;
  CX, CY, RX, RY, V: Double;
  T: Double;
  I: Integer;
  Closed: Boolean;
  Inside: Boolean;
  MinX, MinY, MaxX, MaxY: Double;

  function ColorAt(const AX: Double): TGpRgba;
  begin
    if IsGrad and (R.Width > 0) then
      Result := LerpRgba(ColA, ColB, (AX - R.Left) / R.Width)
    else
      Result := FillCol;
  end;

begin
  R := AItem.Rect;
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
    begin
      if TGpColor.TryParseCssColorRgba(Trim(Copy(Rest, 1, ColonP - 1)), ColA) and
        TGpColor.TryParseCssColorRgba(Trim(Copy(Rest, ColonP + 1, MaxInt)), ColB) then
        HasFill := True;
    end;
  end
  else if (AItem.Color <> '') and (not SameText(AItem.Color, 'none')) then
    HasFill := TGpColor.TryParseCssColorRgba(AItem.Color, FillCol);
  if (AItem.StrokeColor <> '') and (not SameText(AItem.StrokeColor, 'none')) then
    HasStroke := TGpColor.TryParseCssColorRgba(AItem.StrokeColor, StrokeCol);
  if AItem.Tag = 'rect' then
  begin
    if IsGrad and HasFill then
    begin
      X0 := Round(R.Left);
      Y0 := Round(R.Top);
      X1 := Round(R.Left + R.Width);
      Y1 := Round(R.Top + R.Height);
      if X0 < 0 then X0 := 0;
      if Y0 < 0 then Y0 := 0;
      if X1 > ACanvas.Width then X1 := ACanvas.Width;
      if Y1 > ACanvas.Height then Y1 := ACanvas.Height;
      for Y := Y0 to Y1 - 1 do
        for X := X0 to X1 - 1 do
          ACanvas.SetPixel(X, Y, ColorAt(X));
    end
    else if HasFill then
      ACanvas.FillRect(R, FillCol);
    if HasStroke then
    begin
      PaintSvgSegment(ACanvas, R.Left, R.Top, R.Left + R.Width, R.Top, StrokeCol);
      PaintSvgSegment(ACanvas, R.Left + R.Width, R.Top, R.Left + R.Width, R.Top + R.Height, StrokeCol);
      PaintSvgSegment(ACanvas, R.Left + R.Width, R.Top + R.Height, R.Left, R.Top + R.Height, StrokeCol);
      PaintSvgSegment(ACanvas, R.Left, R.Top + R.Height, R.Left, R.Top, StrokeCol);
    end;
    Exit;
  end;
  if (AItem.Tag = 'circle') or (AItem.Tag = 'ellipse') then
  begin
    CX := R.Left + R.Width / 2;
    CY := R.Top + R.Height / 2;
    RX := R.Width / 2;
    RY := R.Height / 2;
    if (RX <= 0) or (RY <= 0) then
      Exit;
    X0 := Round(R.Left);
    Y0 := Round(R.Top);
    X1 := Round(R.Left + R.Width);
    Y1 := Round(R.Top + R.Height);
    if X0 < 0 then X0 := 0;
    if Y0 < 0 then Y0 := 0;
    if X1 > ACanvas.Width then X1 := ACanvas.Width;
    if Y1 > ACanvas.Height then Y1 := ACanvas.Height;
    for Y := Y0 to Y1 - 1 do
      for X := X0 to X1 - 1 do
      begin
        V := Sqr((X + 0.5 - CX) / RX) + Sqr((Y + 0.5 - CY) / RY);
        if HasFill and (V <= 1) then
          ACanvas.SetPixel(X, Y, ColorAt(X));
        if HasStroke and (V > 0.85) and (V <= 1.15) then
          ACanvas.SetPixel(X, Y, StrokeCol);
      end;
    Exit;
  end;
  // line / polyline / polygon / path: point-list shapes (37.j staged)
  if Length(AItem.Points) = 0 then
    Exit;
  Closed := (AItem.Tag = 'polygon') or
    ((Length(AItem.Points) >= 2) and (Abs(AItem.Points[0].X - AItem.Points[High(AItem.Points)].X) < 0.001) and
     (Abs(AItem.Points[0].Y - AItem.Points[High(AItem.Points)].Y) < 0.001));
  if (HasFill and (AItem.Tag = 'polygon')) or (HasFill and (AItem.Tag = 'path') and Closed) then
  begin
    MinX := AItem.Points[0].X;
    MaxX := MinX;
    MinY := AItem.Points[0].Y;
    MaxY := MinY;
    for I := 1 to High(AItem.Points) do
    begin
      if AItem.Points[I].X < MinX then MinX := AItem.Points[I].X;
      if AItem.Points[I].X > MaxX then MaxX := AItem.Points[I].X;
      if AItem.Points[I].Y < MinY then MinY := AItem.Points[I].Y;
      if AItem.Points[I].Y > MaxY then MaxY := AItem.Points[I].Y;
    end;
    X0 := Round(MinX);
    Y0 := Round(MinY);
    X1 := Round(MaxX);
    Y1 := Round(MaxY);
    if X0 < 0 then X0 := 0;
    if Y0 < 0 then Y0 := 0;
    if X1 > ACanvas.Width then X1 := ACanvas.Width;
    if Y1 > ACanvas.Height then Y1 := ACanvas.Height;
    for Y := Y0 to Y1 - 1 do
      for X := X0 to X1 - 1 do
      begin
        Inside := False;
        for I := 0 to High(AItem.Points) - 1 do
        begin
          var Xi := AItem.Points[I].X;
          var Yi := AItem.Points[I].Y;
          var Xj := AItem.Points[I + 1].X;
          var Yj := AItem.Points[I + 1].Y;
          if ((Yi > Y) <> (Yj > Y)) and (X < (Xj - Xi) * (Y - Yi) / (Yj - Yi) + Xi) then
            Inside := not Inside;
        end;
        if Inside then
          ACanvas.SetPixel(X, Y, ColorAt(X));
      end;
  end;
  if HasStroke or ((AItem.Tag = 'line') and (not HasFill)) then
  begin
    var SegCol := StrokeCol;
    if (AItem.Tag = 'line') and not HasStroke then
      SegCol := FillCol;
    for I := 1 to High(AItem.Points) do
      PaintSvgSegment(ACanvas, AItem.Points[I - 1].X, AItem.Points[I - 1].Y,
        AItem.Points[I].X, AItem.Points[I].Y, SegCol);
    if Closed and (Length(AItem.Points) >= 2) then
      PaintSvgSegment(ACanvas, AItem.Points[High(AItem.Points)].X, AItem.Points[High(AItem.Points)].Y,
        AItem.Points[0].X, AItem.Points[0].Y, SegCol);
  end;
  T := 0; // (kept for symmetry; gradient handled per-pixel above)
end;

// ---------- 39.c PNG decoding (core, staged subset) ----------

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

// Staged PNG decoder (39.c/40.b): color types 0/2/3/4/6, bit depths
// 1/2/4/8/16 (16 takes the high byte), no interlace, CRCs ignored.
function DecodePngBytes(const ABytes: TBytes; out AWidth, AHeight: Integer;
  out APixels: TArray<TGpRgba>): Boolean;
var
  W, H, Depth, ColorType, Interlace, Channels, Pos, Len: Integer;
  Palette, Trns, Idat, Raw: TBytes;
  MS: TStream;
  ZS: TZDecompressionStream;
  Buf: array[0..8191] of Byte;
  NRead, RowBytes, Bpp, X, Y: Integer;
  PrevRow, CurRow: TBytes;
  FType, LeftB, UpB, UpLeftB, P: Integer;
  function SampleRaw(const ARow, AChan: Integer): Integer;
  var
    BitPos, ByteIdx, Shift: Integer;
  begin
    BitPos := (X * Channels + AChan) * Depth;
    ByteIdx := BitPos div 8;
    if Depth = 16 then
      Result := (Integer(CurRow[ByteIdx]) shl 8) or Integer(CurRow[ByteIdx + 1])
    else if Depth = 8 then
      Result := CurRow[ByteIdx]
    else
    begin
      Shift := 8 - Depth - (BitPos mod 8);
      Result := (CurRow[ByteIdx] shr Shift) and ((1 shl Depth) - 1);
    end;
  end;
  function Sample8(const ARow, AChan: Integer): Integer;
  var
    V: Integer;
  begin
    V := SampleRaw(ARow, AChan);
    if Depth = 16 then
      Result := V shr 8
    else if Depth = 8 then
      Result := V
    else if Depth = 1 then
      Result := V * 255
    else
      Result := V * 255 div ((1 shl Depth) - 1);
  end;
begin
  AWidth := 0;
  AHeight := 0;
  APixels := nil;
  Result := False;
  Palette := nil;
  Trns := nil;
  Idat := nil;
  if Length(ABytes) < 8 then Exit;
  if (ABytes[0] <> $89) or (ABytes[1] <> $50) or (ABytes[2] <> $4E) or (ABytes[3] <> $47) then Exit;
  if (ABytes[4] <> $0D) or (ABytes[5] <> $0A) or (ABytes[6] <> $1A) or (ABytes[7] <> $0A) then Exit;
  W := 0; H := 0; Depth := 8; ColorType := 6; Interlace := 0;
  Pos := 8;
  while Pos + 12 <= Length(ABytes) do
  begin
    Len := PngBe32At(ABytes, Pos);
    if Len < 0 then Exit;
    if Pos + 8 + Len > Length(ABytes) then Exit;
    if PngChunkIs(ABytes, Pos + 4, 'IHDR') and (Len >= 13) then
    begin
      W := PngBe32At(ABytes, Pos + 8);
      H := PngBe32At(ABytes, Pos + 12);
      Depth := ABytes[Pos + 16];
      ColorType := ABytes[Pos + 17];
      Interlace := ABytes[Pos + 20];
    end
    else if PngChunkIs(ABytes, Pos + 4, 'PLTE') then
    begin
      SetLength(Palette, Len);
      Move(ABytes[Pos + 8], Palette[0], Len);
    end
    else if PngChunkIs(ABytes, Pos + 4, 'tRNS') then
    begin
      SetLength(Trns, Len);
      Move(ABytes[Pos + 8], Trns[0], Len);
    end
    else if PngChunkIs(ABytes, Pos + 4, 'IDAT') then
    begin
      NRead := Length(Idat);
      SetLength(Idat, NRead + Len);
      Move(ABytes[Pos + 8], Idat[NRead], Len);
    end
    else if PngChunkIs(ABytes, Pos + 4, 'IEND') then
      Break;
    Pos := Pos + 8 + Len + 4;
  end;
  if (W <= 0) or (H <= 0) or (Interlace <> 0) then Exit;
  case ColorType of
    0: Channels := 1;
    2: Channels := 3;
    3: Channels := 1;
    4: Channels := 2;
    6: Channels := 4;
  else
    Exit;
  end;
  if not (Depth in [1, 2, 4, 8, 16]) then Exit;
  if (ColorType = 3) and (Length(Palette) = 0) then Exit;
  Raw := nil;
  MS := TMemoryStream.Create;
  try
    if Length(Idat) > 0 then
      MS.WriteBuffer(Idat[0], Length(Idat));
    MS.Position := 0;
    ZS := TZDecompressionStream.Create(MS);
    try
      repeat
        NRead := ZS.Read(Buf, SizeOf(Buf));
        if NRead > 0 then
        begin
          var OldLen := Length(Raw);
          SetLength(Raw, OldLen + NRead);
          Move(Buf[0], Raw[OldLen], NRead);
        end;
      until NRead = 0;
    finally
      ZS.Free;
    end;
  except
    Exit; // corrupt zlib stream: decode failure (no exception escapes)
  end;
  MS.Free;
  RowBytes := (W * Channels * Depth + 7) div 8;
  Bpp := Max(1, (Channels * Depth + 7) div 8);
  if Length(Raw) < (RowBytes + 1) * H then Exit;
  SetLength(APixels, W * H);
  PrevRow := nil;
  SetLength(PrevRow, RowBytes);
  CurRow := nil;
  SetLength(CurRow, RowBytes);
  for Y := 0 to H - 1 do
  begin
    FType := Raw[Y * (RowBytes + 1)];
    Move(Raw[Y * (RowBytes + 1) + 1], CurRow[0], RowBytes);
    for X := 0 to RowBytes - 1 do
    begin
      LeftB := 0;
      if X >= Bpp then
        LeftB := CurRow[X - Bpp];
      UpB := PrevRow[X];
      UpLeftB := 0;
      if X >= Bpp then
        UpLeftB := PrevRow[X - Bpp];
      case FType of
        1: CurRow[X] := Byte(CurRow[X] + LeftB);
        2: CurRow[X] := Byte(CurRow[X] + UpB);
        3: CurRow[X] := Byte(CurRow[X] + ((LeftB + UpB) div 2));
        4:
          begin
            P := Abs(LeftB + UpB - UpLeftB);
            var Pa := Abs(P - LeftB);
            var Pb := Abs(P - UpB);
            var Pc := Abs(P - UpLeftB);
            var Pred: Integer;
            if (Pa <= Pb) and (Pa <= Pc) then
              Pred := LeftB
            else if Pb <= Pc then
              Pred := UpB
            else
              Pred := UpLeftB;
            CurRow[X] := Byte(CurRow[X] + Pred);
          end;
      else
        begin
          // filter 0 (none) and unknown filters staged as none
        end;
      end;
    end;
    for X := 0 to W - 1 do
    begin
      var Px: TGpRgba;
      case ColorType of
        0:
          begin
            var G := Sample8(0, 0);
            Px := TGpRgba.Create(G, G, G, 255);
          end;
        2:
          Px := TGpRgba.Create(Sample8(0, 0), Sample8(0, 1), Sample8(0, 2), 255);
        3:
          begin
            var Idx := SampleRaw(0, 0);
            var R, G, B, A: Integer;
            R := 0; G := 0; B := 0; A := 255;
            if Idx * 3 + 2 < Length(Palette) then
            begin
              R := Palette[Idx * 3];
              G := Palette[Idx * 3 + 1];
              B := Palette[Idx * 3 + 2];
            end;
            if Idx < Length(Trns) then
              A := Trns[Idx];
            Px := TGpRgba.Create(R, G, B, A);
          end;
        4:
          begin
            var G := Sample8(0, 0);
            Px := TGpRgba.Create(G, G, G, Sample8(0, 1));
          end;
      else
        Px := TGpRgba.Create(Sample8(0, 0), Sample8(0, 1), Sample8(0, 2), Sample8(0, 3));
      end;
      APixels[Y * W + X] := Px;
    end;
    Move(CurRow[0], PrevRow[0], RowBytes);
  end;
  AWidth := W;
  AHeight := H;
  Result := True;
end;

class function TGpRendererSoft.DecodeImageBytes(const ABytes: TBytes; out AWidth, AHeight: Integer;
  out APixels: TArray<TGpRgba>): Boolean;
begin
  Result := TGpImageDecoder.TryDecode(ABytes, AWidth, AHeight, APixels);
  if not Result then
    Result := DecodePngBytes(ABytes, AWidth, AHeight, APixels);
end;

// ---------- 39.a border painting ----------

procedure PaintBorderRun(var ACanvas: TGpCanvas; const AHoriz: Boolean;
  const AX, AY, ALength, AThickness: Integer; const AStyle: string; const AColor: TGpRgba);
var
  I, Step, DashLen, Pos: Integer;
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
      for I := Pos to Min(Pos + DashLen, ALength) - 1 do
        if AHoriz then
          ACanvas.FillRect(TGpLayoutRect.Create(AX + I, AY, 1, AThickness), AColor)
        else
          ACanvas.FillRect(TGpLayoutRect.Create(AX, AY + I, AThickness, 1), AColor);
      Pos := Pos + Step;
    end;
    Exit;
  end;
  if AHoriz then
    ACanvas.FillRect(TGpLayoutRect.Create(AX, AY, ALength, AThickness), AColor)
  else
    ACanvas.FillRect(TGpLayoutRect.Create(AX, AY, AThickness, ALength), AColor);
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
  L, T, RT, B, WT, WR, WB, WL: Integer;
  I: Integer;
  StyleV: string;
  SideCol: TGpRgba;
begin
  if Length(AItem.BorderWidths) < 4 then Exit;
  R := AItem.Rect;
  L := Round(R.Left);
  T := Round(R.Top);
  RT := Round(R.Left + R.Width);
  B := Round(R.Top + R.Height);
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
    if (StyleV = 'none') or (StyleV = '' ) then Continue;
    if (I >= Length(AItem.BorderColors)) or
      (not TGpColor.TryParseCssColorRgba(AItem.BorderColors[I], Col)) then
      Continue;
    SideCol := Col;
    // staged 3D styles: groove/inset darken, ridge/outset lighten inward
    if (StyleV = 'groove') or (StyleV = 'inset') then
      SideCol := ShadeRgba(Col, 0.65)
    else if (StyleV = 'ridge') or (StyleV = 'outset') then
      SideCol := ShadeRgba(Col, 1.35);
    case I of
      0: // top
        if StyleV = 'double' then
        begin
          var T1 := Max(1, WT div 3);
          PaintBorderRun(ACanvas, True, L, T, RT - L, T1, 'solid', SideCol);
          PaintBorderRun(ACanvas, True, L, T + WT - T1, RT - L, T1, 'solid', SideCol);
        end
        else
          PaintBorderRun(ACanvas, True, L, T, RT - L, WT, StyleV, SideCol);
      1: // right
        if StyleV = 'double' then
        begin
          var T1 := Max(1, WR div 3);
          PaintBorderRun(ACanvas, False, RT - WR, T + WT, B - T - WT - WB, T1, 'solid', SideCol);
          PaintBorderRun(ACanvas, False, RT - T1, T + WT, B - T - WT - WB, T1, 'solid', SideCol);
        end
        else
          PaintBorderRun(ACanvas, False, RT - WR, T + WT, B - T - WT - WB, WR, StyleV, SideCol);
      2: // bottom
        if StyleV = 'double' then
        begin
          var T1 := Max(1, WB div 3);
          PaintBorderRun(ACanvas, True, L, B - WB, RT - L, T1, 'solid', SideCol);
          PaintBorderRun(ACanvas, True, L, B - T1, RT - L, T1, 'solid', SideCol);
        end
        else
          PaintBorderRun(ACanvas, True, L, B - WB, RT - L, WB, StyleV, SideCol);
    else // left
      if StyleV = 'double' then
      begin
        var T1 := Max(1, WL div 3);
        PaintBorderRun(ACanvas, False, L, T + WT, B - T - WT - WB, T1, 'solid', SideCol);
        PaintBorderRun(ACanvas, False, L + WL - T1, T + WT, B - T - WT - WB, T1, 'solid', SideCol);
      end
      else
        PaintBorderRun(ACanvas, False, L, T + WT, B - T - WT - WB, WL, StyleV, SideCol);
    end;
  end;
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
      StrLCopy(@LF.lfFaceName[0], PWideChar(FaceName), Length(FaceName));
      Font := CreateFontIndirectW(LF);
      if Font = 0 then Exit;
      OldFont := SelectObject(MemDC, Font);
      try
        SetBkMode(MemDC, TRANSPARENT);
        SetTextColor(MemDC, RGB(AColor.R, AColor.G, AColor.B));
        if GetTextMetricsW(MemDC, TM) then
        begin
          AAscent := TM.tmAscent;
          YFudge := Round(AItem.Rect.Top + Max(0, (AItem.Rect.Height - TM.tmHeight) / 2));
        end
        else
          YFudge := Round(AItem.Rect.Top);
        ATextTopY := YFudge;
        ABaselineY := YFudge + AAscent;
        TextOutW(MemDC, Round(AItem.Rect.Left), YFudge, PWideChar(AItem.Text), Length(AItem.Text));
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
    if Line = 'underline' then
      PaintDecorationLine(ACanvas, Round(AItem.Rect.Left), BaselineY + OffsetPx,
        Round(AItem.Rect.Width), Thick, AItem.DecorationStyle, DecoCol)
    else if Line = 'overline' then
      PaintDecorationLine(ACanvas, Round(AItem.Rect.Left), TextTopY,
        Round(AItem.Rect.Width), Thick, AItem.DecorationStyle, DecoCol)
    else if Line = 'line-through' then
      PaintDecorationLine(ACanvas, Round(AItem.Rect.Left),
        BaselineY - Max(1, Ascent div 4), Round(AItem.Rect.Width), Thick,
        AItem.DecorationStyle, DecoCol);
  end;
end;

// ---------- 39.c image painting (nearest-neighbour, alpha blend) ----------

procedure PaintImageItem(var ACanvas: TGpCanvas; const AItem: TGpRenderItem);
var
  W, H: Integer;
  Pixels: TArray<TGpRgba>;
  X0, Y0, X1, Y1, DX, DY, SX, SY: Integer;
  SrcCol, DstCol: TGpRgba;
  A: Integer;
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
      SrcCol := Pixels[SY * W + SX];
      A := SrcCol.A;
      if A = 0 then Continue;
      if A = 255 then
      begin
        ACanvas.SetPixel(DX, DY, SrcCol);
        Continue;
      end;
      DstCol := ACanvas.Pixel(DX, DY);
      ACanvas.SetPixel(DX, DY, TGpRgba.Create(
        (SrcCol.R * A + DstCol.R * (255 - A)) div 255,
        (SrcCol.G * A + DstCol.G * (255 - A)) div 255,
        (SrcCol.B * A + DstCol.B * (255 - A)) div 255, 255));
    end;
  end;
end;

class function TGpRendererSoft.Render(const ADisplayList: TGpDisplayList; const AWidth, AHeight: Integer;
  const AClear: TGpRgba): TGpCanvas;
var
  I: Integer;
  It: TGpRenderItem;
  Col: TGpRgba;
begin
  Result := TGpCanvas.Create(AWidth, AHeight, AClear);
  // staged paint order: display-list order (37.f stacking handled in Gp.Render)
  for I := 0 to ADisplayList.Count - 1 do
  begin
    It := ADisplayList.Item(I);
    if (It.Kind = gpRenderBackground) and TGpColor.TryParseCssColorRgba(It.Color, Col) then
      Result.FillRect(It.Rect, Col)
    else if It.Kind = gpRenderSvgShape then
      PaintSvgShape(Result, It)
    else if It.Kind = gpRenderBorder then
      PaintBorder(Result, It)
    else if It.Kind = gpRenderText then
      PaintTextItem(Result, It)
    else if It.Kind = gpRenderImage then
      PaintImageItem(Result, It);
    // gpRenderClip: recorded in the display list; raster clipping is 39.d staged
  end;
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







