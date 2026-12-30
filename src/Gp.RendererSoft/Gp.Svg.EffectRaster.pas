{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

unit Gp.Svg.EffectRaster;

{$ALIGN 8}
{$MINENUMSIZE 4}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}

interface

uses
  Gp.Types, Gp.Render, Gp.RendererSoft, Gp.Svg.Filter;

type
  TGpSvgEffectImage = record
    Pixels: TArray<TGpRgba>;
    Width, Height: Integer;
    ToCanvas: TGpMatrix;
  end;

  TGpSvgFilterAccelerator = reference to function(const AGraph: TGpSvgFilterGraph;
    const ASource: TArray<TGpRgba>; AWidth, AHeight: Integer; const AMap: TGpMatrix;
    out AOutput: TArray<TGpRgba>): Boolean;

  TGpSvgEffectRaster = class sealed
  public
    class function TryRender(const AItem: TGpRenderItem; const AVisible: TGpRectF;
      out AImage: TGpSvgEffectImage; const AAccelerator: TGpSvgFilterAccelerator = nil): Boolean; static;
    class procedure Composite(const AItem: TGpRenderItem; const AVisible: TGpRectF;
      const APixel: TGpSvgPixelSink); static;
  end;

implementation

uses
  System.Math, Gp.Layout, Gp.Svg.FilterRaster;

function PixelsOf(const Canvas: TGpCanvas): TArray<TGpRgba>;
begin
  SetLength(Result, Canvas.Width * Canvas.Height);
  for var Y := 0 to Canvas.Height - 1 do
    for var X := 0 to Canvas.Width - 1 do
      Result[Y * Canvas.Width + X] := Canvas.Pixel(X, Y);
end;

function MaskAlpha(const Pixel: TGpRgba; const Config: TGpSvgEffectData): Double;
begin
  if not Config.LuminanceMask or (Pixel.A = 0) then
    Exit(Pixel.A / 255);
  var R := Pixel.R / 255;
  var G := Pixel.G / 255;
  var B := Pixel.B / 255;
  if Config.LinearMask then
  begin
    R := TGpSvgFilterRaster.SrgbToLinear(R);
    G := TGpSvgFilterRaster.SrgbToLinear(G);
    B := TGpSvgFilterRaster.SrgbToLinear(B);
  end;
  Result := (0.2125 * R + 0.7154 * G + 0.0721 * B) * Pixel.A / 255;
end;

class function TGpSvgEffectRaster.TryRender(const AItem: TGpRenderItem; const AVisible: TGpRectF;
  out AImage: TGpSvgEffectImage; const AAccelerator: TGpSvgFilterAccelerator): Boolean;
var
  Config: TGpSvgEffectData;
  ToPaint, PaintToPixels, PixelToPaint: TGpMatrix;
  Mask: TGpCanvas;

  function InEffects(const PaintPoint: TGpPointF): Boolean;
  begin
    if Config.HasMask and not Config.MaskRegion.ContainsPoint(Config.PaintToMask.TransformPoint(PaintPoint)) then
      Exit(False);
    var LayoutPoint := Config.PaintToLayout.TransformPoint(PaintPoint);
    if (Config.Clip <> nil) and not Config.Clip.Contains(LayoutPoint) then
      Exit(False);
    for var Clip in Config.ViewportClips do
      if not Clip.Contains(LayoutPoint) then
        Exit(False);
    Result := True;
  end;

begin
  Result := False;
  AImage := Default(TGpSvgEffectImage);
  if AItem.SvgEffect = nil then
    Exit;
  Config := AItem.SvgEffect.Data;
  ToPaint := Config.ToPaint;
  var ToCanvas := ToPaint;
  if AItem.HasTransform then
    ToCanvas := AItem.Transform * ToPaint;
  var Bounds := AItem.Rect;
  if Bounds.TransformBounds(ToCanvas).Intersect(AVisible).IsEmpty or
    not ToPaint.TryInverse(PaintToPixels) then
    Exit;
  var Sx := Hypot(ToCanvas.A, ToCanvas.B);
  var Sy := Hypot(ToCanvas.C, ToCanvas.D);
  if IsNan(Sx) or IsInfinite(Sx) or IsNan(Sy) or IsInfinite(Sy) or (Sx <= 0) or (Sy <= 0) or
    IsNan(Bounds.Width) or IsInfinite(Bounds.Width) or IsNan(Bounds.Height) or IsInfinite(Bounds.Height) then
    Exit;
  var GraphSize := Length(Config.Filter.Primitives);
  if GraphSize = 0 then
  begin
    var ToEffect: TGpMatrix;
    if not ToCanvas.TryInverse(ToEffect) then
      Exit;
    Bounds := Bounds.Intersect(AVisible.TransformBounds(ToEffect).Inflate(1 / Sx, 1 / Sy));
  end;
  if Bounds.IsEmpty then
    Exit;
  // Bound both the surface size and the number of pixels a graph can hold simultaneously.
  Sx := Min(Sx, 2046 / Bounds.Width);
  Sy := Min(Sy, 2046 / Bounds.Height);
  var Budget := 1048576.0 / Max(1, (GraphSize + 3) / 8);
  var Scale := Min(1, Sqrt(Budget / ((Bounds.Width * Sx + 2) * (Bounds.Height * Sy + 2))));
  Sx := Sx * Scale;
  Sy := Sy * Scale;
  var X := Bounds.Left * Sx;
  var Y := Bounds.Top * Sy;
  if IsNan(X) or IsNan(Y) or (Abs(X) > 1E9) or (Abs(Y) > 1E9) then
    Exit;
  var X0 := Floor(X);
  var Y0 := Floor(Y);
  AImage.Width := Ceil(X + Bounds.Width * Sx) - X0;
  AImage.Height := Ceil(Y + Bounds.Height * Sy) - Y0;
  if (AImage.Width <= 0) or (AImage.Height <= 0) then
    Exit;
  var UserToPixels := TGpMatrix.Translation(-X0, -Y0) * TGpMatrix.Scaling(Sx, Sy);
  var PixelsToUser: TGpMatrix;
  if not UserToPixels.TryInverse(PixelsToUser) then
    Exit;
  PixelToPaint := ToPaint * PixelsToUser;
  AImage.ToCanvas := ToCanvas * PixelsToUser;
  PaintToPixels := UserToPixels * PaintToPixels;
  var Clear := TGpRgba.Create(0, 0, 0, 0);
  var Source := TGpRendererSoft.Render(TGpRender.TransformDisplayList(AItem.SvgEffect.Source, PaintToPixels),
    AImage.Width, AImage.Height, Clear);
  var Pixels := PixelsOf(Source);
  if (GraphSize = 0) or not Assigned(AAccelerator) or
    not AAccelerator(Config.Filter, Pixels, AImage.Width, AImage.Height, UserToPixels, AImage.Pixels) then
    AImage.Pixels := TGpSvgFilterRaster.Apply(Config.Filter, Pixels, AImage.Width, AImage.Height, UserToPixels);
  if Config.HasMask then
    Mask := TGpRendererSoft.Render(TGpRender.TransformDisplayList(AItem.SvgEffect.Mask, PaintToPixels),
      AImage.Width, AImage.Height, Clear);
  var HasCoverage := Config.HasMask or (Config.Clip <> nil) or (Length(Config.ViewportClips) > 0);
  for var PY := 0 to AImage.Height - 1 do
    for var PX := 0 to AImage.Width - 1 do
    begin
      var Index := PY * AImage.Width + PX;
      var Color := AImage.Pixels[Index];
      if Color.A = 0 then
        Continue;
      var Opacity := Config.Opacity;
      if Config.HasMask then
        Opacity := Opacity * MaskAlpha(Mask.Pixel(PX, PY), Config);
      if HasCoverage and (Opacity > 0) then
      begin
        var Covered := 0;
        for var SampleY := 0 to 3 do
          for var SampleX := 0 to 3 do
            if InEffects(PixelToPaint.TransformPoint(
              TGpPointF.Create(PX + (SampleX + 0.5) / 4, PY + (SampleY + 0.5) / 4))) then
              Inc(Covered);
        Opacity := Opacity * Covered / 16;
      end;
      AImage.Pixels[Index].A := Round(Color.A * Opacity);
    end;
  Result := True;
end;

function Sample(const Image: TGpSvgEffectImage; const P: TGpPointF): TGpRgba;
begin
  var X := P.X - 0.5;
  var Y := P.Y - 0.5;
  if (X <= -1) or (Y <= -1) or (X >= Image.Width) or (Y >= Image.Height) or IsNan(X) or IsNan(Y) then
    Exit(Default(TGpRgba));
  var Left := Floor(X);
  var Top := Floor(Y);
  var R := 0.0;
  var G := 0.0;
  var B := 0.0;
  var Alpha := 0.0;
  for var J := Max(0, Top) to Min(Image.Height - 1, Top + 1) do
    for var I := Max(0, Left) to Min(Image.Width - 1, Left + 1) do
    begin
      var Pixel := Image.Pixels[J * Image.Width + I];
      var Weight := (1 - Abs(I - X)) * (1 - Abs(J - Y)) * Pixel.A;
      R := R + Pixel.R * Weight;
      G := G + Pixel.G * Weight;
      B := B + Pixel.B * Weight;
      Alpha := Alpha + Weight;
    end;
  if Alpha <= 0 then
    Exit(Default(TGpRgba));
  Result := TGpRgba.Create(Round(R / Alpha), Round(G / Alpha), Round(B / Alpha), Round(Alpha));
end;

class procedure TGpSvgEffectRaster.Composite(const AItem: TGpRenderItem; const AVisible: TGpRectF;
  const APixel: TGpSvgPixelSink);
begin
  var Image: TGpSvgEffectImage;
  if not TryRender(AItem, AVisible, Image) then
    Exit;
  var ToImage: TGpMatrix;
  if not Image.ToCanvas.TryInverse(ToImage) then
    Exit;
  var Bounds := TGpRectF.Create(0, 0, Image.Width, Image.Height).TransformBounds(Image.ToCanvas).Intersect(AVisible);
  for var Y := Floor(Bounds.Top) to Ceil(Bounds.Bottom) - 1 do
    for var X := Floor(Bounds.Left) to Ceil(Bounds.Right) - 1 do
    begin
      var Pixel := Sample(Image, ToImage.TransformPoint(TGpPointF.Create(X + 0.5, Y + 0.5)));
      if Pixel.A > 0 then
        APixel(X, Y, Pixel);
    end;
end;

end.
