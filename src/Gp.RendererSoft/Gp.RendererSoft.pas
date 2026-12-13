{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

unit Gp.RendererSoft;

// Gp.RendererSoft - staged software renderer (Delphi-native; no Gecko).
// Renders a Gp.Render display list onto a pixel TGpCanvas; P6 PPM output.
// PNG output via Gp.PngImage proxy (backend e.g. Gp.PngImage.Vcl/TPngImage); no GPU; staged background fills only.

{$ALIGN 8}
{$MINENUMSIZE 4}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

interface

uses
  System.SysUtils, System.Math, Gp.Types, Gp.Color, Gp.Layout, Gp.Render, Gp.PngImage;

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
      PaintSvgShape(Result, It);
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







