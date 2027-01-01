{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

unit Gp.Svg.Raster;

{$ALIGN 8}
{$MINENUMSIZE 4}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

interface

uses
  Gp.Types, Gp.Render, Gp.RendererSoft;

type
  TGpSvgCoverageSink = reference to procedure(X, Y: Integer; const AColor: TGpRgba; ACoverage: Double);

  TGpSvgRasterizer = class sealed
  private
    class procedure PaintSvgSegment(var ACanvas: TGpCanvas; const AX0, AY0, AX1, AY1: Double; const AColor: TGpRgba); static;
    class function LerpRgba(const A, B: TGpRgba; const AT: Double): TGpRgba; static;
    class function SvgGradientColor(const AGradient: TGpSvgGradient; const APoint: TGpPointF): TGpRgba; static;
  public
    class procedure RasterSvgGeometry(const AItem: TGpRenderItem; const ABounds: TGpRectF;
      const APixel: TGpSvgPixelSink; const AClip: TGpSvgSampleClip = nil; ASamples: Integer = 4;
      const ACoveredPixel: TGpSvgCoverageSink = nil); static;
    class procedure PaintSvgShape(var ACanvas: TGpCanvas; const AItem: TGpRenderItem); static;
  end;

implementation

uses
  System.SysUtils, System.Math, Gp.Color, Gp.Layout, Gp.Svg.Geometry;

class procedure TGpSvgRasterizer.PaintSvgSegment(var ACanvas: TGpCanvas; const AX0, AY0, AX1, AY1: Double; const AColor: TGpRgba);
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

class function TGpSvgRasterizer.LerpRgba(const A, B: TGpRgba; const AT: Double): TGpRgba;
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

class function TGpSvgRasterizer.SvgGradientColor(const AGradient: TGpSvgGradient; const APoint: TGpPointF): TGpRgba;
begin
  var P := AGradient.Inverse.TransformPoint(APoint);
  var T: Double;
  var Start := AGradient.StartPoint;
  var Finish := AGradient.EndPoint;
  if AGradient.Radial then
  begin
    if AGradient.Radius <= AGradient.FocalRadius then
      Exit(AGradient.Stops[High(AGradient.Stops)].Color);
    var Focus := AGradient.FocusOffset;
    var FX := Focus.X;
    var FY := Focus.Y;
    var DX := P.X - Finish.X - FX;
    var DY := P.Y - Finish.Y - FY;
    var RadiusDelta := AGradient.Radius - AGradient.FocalRadius;
    var A := Sqr(RadiusDelta) - Sqr(FX) - Sqr(FY);
    var B := AGradient.FocalRadius * RadiusDelta - FX * DX - FY * DY;
    var C := Sqr(DX) + Sqr(DY) - Sqr(AGradient.FocalRadius);
    var Root := Sqrt(Max(0, Sqr(B) + A * C));
    if (B > 0) and (Root + B > 0) then
      T := C / (Root + B)
    else
      T := (Root - B) / A;
  end
  else
  begin
    var DX := Finish.X - Start.X;
    var DY := Finish.Y - Start.Y;
    var LengthSquared := Sqr(DX) + Sqr(DY);
    if LengthSquared <= 0 then
      Exit(AGradient.Stops[High(AGradient.Stops)].Color);
    T := ((P.X - Start.X) * DX + (P.Y - Start.Y) * DY) / LengthSquared;
  end;
  if AGradient.Spread = 'repeat' then
  begin
    T := Frac(T);
    if T < 0 then T := T + 1;
  end
  else if AGradient.Spread = 'reflect' then
    T := 1 - Abs(1 - 2 * Abs(Frac(T / 2)));
  var Stops := AGradient.Stops;
  Result := Stops[0].Color;
  for var I := 1 to High(Stops) do
  begin
    if T < Stops[I].Offset then
    begin
      if T <= Stops[I - 1].Offset then
        Exit(Stops[I - 1].Color);
      Exit(LerpRgba(Stops[I - 1].Color, Stops[I].Color,
        (T - Stops[I - 1].Offset) / (Stops[I].Offset - Stops[I - 1].Offset)));
    end;
    Result := Stops[I].Color;
  end;
end;

class procedure TGpSvgRasterizer.RasterSvgGeometry(const AItem: TGpRenderItem; const ABounds: TGpRectF;
  const APixel: TGpSvgPixelSink; const AClip: TGpSvgSampleClip; ASamples: Integer;
  const ACoveredPixel: TGpSvgCoverageSink);
var
  ToLayout, InverseLayout, Matrix, InverseUser: TGpMatrix;
  Points: TArray<TGpPointF>;
  FillCol, StrokeCol: TGpRgba;
  HasFill, HasStroke: Boolean;
  HalfStroke: Double;
  Tile: TGpCanvas;
  ImagePixels: TArray<TGpRgba>;
  ImageW, ImageH: Integer;
  ImageInverse: TGpMatrix;

  function TextureColor(const P: TGpPointF): TGpRgba;
  begin
    var UV := AItem.SvgTextureInverse.TransformPoint(P);
    if AItem.SvgRepeatTexture then
    begin
      UV.X := Frac(UV.X);
      UV.Y := Frac(UV.Y);
      if UV.X < 0 then UV.X := UV.X + 1;
      if UV.Y < 0 then UV.Y := UV.Y + 1;
    end;
    if AItem.SvgScene <> nil then
    begin
      Result := Tile.Pixel(EnsureRange(Floor(UV.X * Tile.Width), 0, Tile.Width - 1),
        EnsureRange(Floor(UV.Y * Tile.Height), 0, Tile.Height - 1));
      Exit;
    end;
    UV := ImageInverse.TransformPoint(UV);
    if (UV.X < 0) or (UV.Y < 0) or (UV.X >= ImageW) or (UV.Y >= ImageH) then
      Exit(Default(TGpRgba));
    Result := TGpRendererSoft.BilinearSample(ImagePixels, ImageW, ImageH, UV.X - 0.5, UV.Y - 0.5);
  end;

  procedure Sample(const P: TGpPointF; out Filled, Stroked: Boolean);
  begin
    Filled := HasFill and TGpSvgGeometry.SvgContainsPoint(Points, AItem.SvgContours, P, AItem.SvgEvenOdd);
    Stroked := False;
    if not HasStroke then
      Exit;
    for var Contour := 0 to High(AItem.SvgContours) do
    begin
      var First := AItem.SvgContours[Contour];
      var Last := High(Points);
      if Contour < High(AItem.SvgContours) then
        Last := AItem.SvgContours[Contour + 1] - 1;
      for var Index := First to Last - 1 do
      begin
        var A := Points[Index];
        var B := Points[Index + 1];
        var DX := B.X - A.X;
        var DY := B.Y - A.Y;
        var PX := P.X - A.X;
        var PY := P.Y - A.Y;
        var Cross := DX * PY - DY * PX;
        var LengthSquared := Sqr(DX) + Sqr(DY);
        var Along := PX * DX + PY * DY;
        Stroked := (LengthSquared > 0) and (Along >= 0) and (Along <= LengthSquared) and
          (Sqr(Cross) <= Sqr(HalfStroke) * LengthSquared);
        if Stroked then
          Exit;
      end;
    end;
  end;

  function InClips(const P: TGpPointF): Boolean;
  begin
    if Length(AItem.SvgClips) = 0 then
      Exit(True);
    var Local := InverseLayout.TransformPoint(P);
    for var Clip in AItem.SvgClips do
      if not Clip.Contains(Local) then
        Exit(False);
    Result := True;
  end;

  procedure PaintSampled(X, Y, Coverage: Integer; AColor: TGpRgba; const AOpacity: Double;
    const AGradient: TGpSvgGradient; ATexture: Boolean = False);
  begin
    if Coverage = 0 then
      Exit;
    if ATexture then
      AColor := TextureColor(InverseLayout.TransformPoint(TGpPointF.Create(X + 0.5, Y + 0.5)))
    else if Length(AGradient.Stops) > 0 then
      AColor := SvgGradientColor(AGradient, InverseLayout.TransformPoint(TGpPointF.Create(X + 0.5, Y + 0.5)));
    var Weight := AOpacity * Coverage / (ASamples * ASamples);
    if Assigned(ACoveredPixel) then
    begin
      ACoveredPixel(X, Y, AColor, Weight);
      Exit;
    end;
    AColor.A := Round(AColor.A * Weight);
    if AColor.A <> 0 then
      APixel(X, Y, AColor);
  end;

begin
  FillCol := Default(TGpRgba);
  StrokeCol := Default(TGpRgba);
  var HasTexture := (AItem.SvgScene <> nil) or (Length(AItem.ImageBytes) > 0);
  if AItem.SvgScene <> nil then
    Tile := TGpRendererSoft.Render(AItem.SvgScene.DisplayList, AItem.SvgScene.Width, AItem.SvgScene.Height,
      TGpRgba.Create(0, 0, 0, 0))
  else if HasTexture then
  begin
    if not TGpRendererSoft.DecodeImageBytes(AItem.ImageBytes, ImageW, ImageH, ImagePixels) then
      Exit;
    var Size := AItem.SvgTextureSize;
    if (Size.X <= 0) or (Size.Y <= 0) or (ImageW <= 0) or (ImageH <= 0) then
      Exit;
    var Mapping := TGpMatrix.Scaling(1 / Size.X, 1 / Size.Y) *
      TGpSvgGeometry.SvgViewBoxMapping(AItem.ObjectFit, TGpRectF.Create(0, 0, ImageW, ImageH), Size.X, Size.Y);
    if not Mapping.TryInverse(ImageInverse) then
      Exit;
  end;
  HasFill := (AItem.SvgFillOpacity > 0) and ((Length(AItem.SvgFillGradient.Stops) > 0) or
    HasTexture or TGpColor.TryParseCssColorRgba(AItem.Color, FillCol));
  HasStroke := (AItem.SvgStrokeWidth > 0) and (AItem.SvgStrokeOpacity > 0) and
    ((Length(AItem.SvgStrokeGradient.Stops) > 0) or TGpColor.TryParseCssColorRgba(AItem.StrokeColor, StrokeCol));
  if not (HasFill or HasStroke) or (Length(AItem.Points) < 2) then
    Exit;
  ToLayout := TGpMatrix.Identity;
  if AItem.HasTransform then
    ToLayout := AItem.Transform;
  Matrix := ToLayout * AItem.SvgMatrix;
  if not ToLayout.TryInverse(InverseLayout) or not Matrix.TryInverse(InverseUser) then
    Exit;
  SetLength(Points, Length(AItem.Points));
  var ToUser := InverseUser * ToLayout;
  var First := ToLayout.TransformPoint(AItem.Points[0]);
  var Left := First.X;
  var Right := Left;
  var Top := First.Y;
  var Bottom := Top;
  for var I := 0 to High(Points) do
  begin
    Points[I] := ToUser.TransformPoint(AItem.Points[I]);
    var P := ToLayout.TransformPoint(AItem.Points[I]);
    Left := Min(Left, P.X);
    Right := Max(Right, P.X);
    Top := Min(Top, P.Y);
    Bottom := Max(Bottom, P.Y);
  end;
  HalfStroke := AItem.SvgStrokeWidth / 2;
  if HasStroke then
  begin
    var PadX := HalfStroke * Hypot(Matrix.A, Matrix.C);
    var PadY := HalfStroke * Hypot(Matrix.B, Matrix.D);
    Left := Left - PadX;
    Top := Top - PadY;
    Right := Right + PadX;
    Bottom := Bottom + PadY;
  end;
  Left := Max(ABounds.Left, Left);
  Top := Max(ABounds.Top, Top);
  Right := Min(ABounds.Right, Right);
  Bottom := Min(ABounds.Bottom, Bottom);
  if (Left >= Right) or (Top >= Bottom) then
    Exit;
  for var Y := Floor(Top) to Ceil(Bottom) - 1 do
    for var X := Floor(Left) to Ceil(Right) - 1 do
    begin
      var FillCoverage := 0;
      var StrokeCoverage := 0;
      for var SY := 0 to ASamples - 1 do
        for var SX := 0 to ASamples - 1 do
        begin
          var Filled, Stroked: Boolean;
           var P := TGpPointF.Create(X + (SX + 0.5) / ASamples, Y + (SY + 0.5) / ASamples);
           if (Assigned(AClip) and not AClip(P)) or not InClips(P) then
            Continue;
          Sample(InverseUser.TransformPoint(P), Filled, Stroked);
          if Filled then Inc(FillCoverage);
          if Stroked then Inc(StrokeCoverage);
        end;
      if HasFill then
        PaintSampled(X, Y, FillCoverage, FillCol, AItem.SvgFillOpacity, AItem.SvgFillGradient, HasTexture);
      if HasStroke then
        PaintSampled(X, Y, StrokeCoverage, StrokeCol, AItem.SvgStrokeOpacity, AItem.SvgStrokeGradient);
    end;
end;

function TryFillAxisRect(var ACanvas: TGpCanvas; const AItem: TGpRenderItem): Boolean;
begin
  Result := False;
  if (AItem.Tag <> 'rect') or (Length(AItem.SvgContours) <> 1) or (AItem.SvgContours[0] <> 0) or
     (Length(AItem.Points) <> 5) or (AItem.Points[0] <> AItem.Points[4]) or
     (Length(AItem.SvgFillGradient.Stops) <> 0) or
     (Length(AItem.ImageBytes) <> 0) or (AItem.SvgScene <> nil) then Exit;
  var Stroke: TGpRgba;
  if (AItem.SvgStrokeWidth > 0) and (AItem.SvgStrokeOpacity > 0) and
     ((Length(AItem.SvgStrokeGradient.Stops) <> 0) or
       TGpColor.TryParseCssColorRgba(AItem.StrokeColor, Stroke)) then Exit;
  var ToCanvas := TGpMatrix.Identity;
  if AItem.HasTransform then ToCanvas := AItem.Transform;
  var Points: array[0..3] of TGpPointF;
  for var I := 0 to 3 do Points[I] := ToCanvas.TransformPoint(AItem.Points[I]);
  var Horizontal := Points[0].Y = Points[1].Y;
  for var I := 0 to 3 do
  begin
    var A := Points[I];
    var B := Points[(I + 1) mod 4];
    if Horizontal then
    begin
      if (A.Y <> B.Y) or (A.X = B.X) then Exit;
    end
    else if (A.X <> B.X) or (A.Y = B.Y) then Exit;
    Horizontal := not Horizontal;
  end;
  var Bounds := TGpRectF.Create(Min(Points[0].X, Points[2].X), Min(Points[0].Y, Points[2].Y),
    Abs(Points[2].X - Points[0].X), Abs(Points[2].Y - Points[0].Y));
  for var Clip in AItem.SvgClips do
  begin
    var FromLocal: TGpMatrix;
    if Clip.Rect.IsEmpty or not Clip.ToLocal.TryInverse(FromLocal) then Exit;
    FromLocal := ToCanvas * FromLocal;
    if (FromLocal.B <> 0) or (FromLocal.C <> 0) then Exit;
    var Active := Clip.Rect.TransformBounds(FromLocal);
    var Axes := TGpRenderItem.CreateClip(Active, Clip.Axes);
    Bounds := Bounds.Intersect(Axes.ClipRectWithin(Active, Bounds));
  end;
  var Fill: TGpRgba;
  if TGpColor.TryParseCssColorRgba(AItem.Color, Fill) then
    ACanvas.FillRect(Bounds, Fill, EnsureRange(AItem.SvgFillOpacity, 0.0, 1.0));
  Result := True;
end;

class procedure TGpSvgRasterizer.PaintSvgShape(var ACanvas: TGpCanvas; const AItem: TGpRenderItem);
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
  if TryFillAxisRect(ACanvas, AItem) then Exit;
  if Length(AItem.SvgContours) <> 0 then
  begin
    var Canvas: ^TGpCanvas := @ACanvas;
    RasterSvgGeometry(AItem, TGpRectF.Create(0, 0, ACanvas.Width, ACanvas.Height), nil,
      function(const P: TGpPointF): Boolean
      begin
        Result := Canvas^.ClipAllowsSample(P);
      end, ACanvas.SampleGrid,
      procedure(X, Y: Integer; const AColor: TGpRgba; ACoverage: Double)
      begin
        Canvas^.BlendCoveredPixel(X, Y, AColor, ACoverage);
      end);
    Exit;
  end;
  // 41.b: honor the stamped transform (was ignored, unlike every other
  // kind): repaint a copy with transformed rect/points, staged as the
  // axis-aligned bounds of the transformed rect (shapes are sampled).
  if AItem.HasTransform then
  begin
    var TItem := AItem;
    var Pts: array[0..3] of TGpPointF;
    Pts[0] := AItem.Transform.TransformPoint(TGpPointF.Create(AItem.Rect.Left, AItem.Rect.Top));
    Pts[1] := AItem.Transform.TransformPoint(TGpPointF.Create(AItem.Rect.Left + AItem.Rect.Width, AItem.Rect.Top));
    Pts[2] := AItem.Transform.TransformPoint(TGpPointF.Create(AItem.Rect.Left, AItem.Rect.Top + AItem.Rect.Height));
    Pts[3] := AItem.Transform.TransformPoint(TGpPointF.Create(AItem.Rect.Left + AItem.Rect.Width, AItem.Rect.Top + AItem.Rect.Height));
    var TMinX := Pts[0].X;
    var TMinY := Pts[0].Y;
    var TMaxX := Pts[0].X;
    var TMaxY := Pts[0].Y;
    for var PI := 1 to 3 do
    begin
      if Pts[PI].X < TMinX then TMinX := Pts[PI].X;
      if Pts[PI].Y < TMinY then TMinY := Pts[PI].Y;
      if Pts[PI].X > TMaxX then TMaxX := Pts[PI].X;
      if Pts[PI].Y > TMaxY then TMaxY := Pts[PI].Y;
    end;
    TItem.Rect := TGpLayoutRect.Create(TMinX, TMinY, TMaxX - TMinX, TMaxY - TMinY);
    TItem.Points := Copy(AItem.Points);
    for I := 0 to High(TItem.Points) do
      TItem.Points[I] := AItem.Transform.TransformPoint(TItem.Points[I]);
    TItem.Transform := TGpMatrix.Identity;
    TItem.HasTransform := False;
    PaintSvgShape(ACanvas, TItem);
    Exit;
  end;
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
        // 40.a: 4x4 supersampled coverage for the polygon fill
        var CovCount := 0;
        for var SJ := 0 to 3 do
          for var SI := 0 to 3 do
          begin
            var SXp := X + (SI + 0.5) / 4;
            var SYp := Y + (SJ + 0.5) / 4;
            Inside := False;
            for I := 0 to High(AItem.Points) - 1 do
            begin
              var Xi := AItem.Points[I].X;
              var Yi := AItem.Points[I].Y;
              var Xj := AItem.Points[I + 1].X;
              var Yj := AItem.Points[I + 1].Y;
              if ((Yi > SYp) <> (Yj > SYp)) and (SXp < (Xj - Xi) * (SYp - Yi) / (Yj - Yi) + Xi) then
                Inside := not Inside;
            end;
            if Inside then
              Inc(CovCount);
          end;
        if CovCount > 0 then
        begin
          var FillCol2 := ColorAt(X + 0.5);
          if CovCount >= 16 then
            ACanvas.SetPixel(X, Y, FillCol2)
          else
          begin
            FillCol2.A := Byte(Round(FillCol2.A * CovCount / 16));
            ACanvas.BlendPixel(X, Y, FillCol2);
          end;
        end;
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

end.
