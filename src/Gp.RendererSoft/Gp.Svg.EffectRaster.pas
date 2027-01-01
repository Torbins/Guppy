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

  TGpSvgPremulSink = reference to procedure(X, Y: Integer; const AColor: TGpPremulPixel);

  TGpSvgFilterAccelerator = reference to function(const AGraph: TGpSvgFilterGraph;
    const ASource: TArray<TGpRgba>; AWidth, AHeight: Integer; const AMap: TGpMatrix;
    out AOutput: TArray<TGpRgba>): Boolean;

  TGpSvgEffectRaster = class sealed
  public
    class function TryRender(const AItem: TGpRenderItem; const AVisible: TGpRectF;
      out AImage: TGpSvgEffectImage; const AAccelerator: TGpSvgFilterAccelerator = nil;
      ADeferClip: Boolean = False): Boolean; static;
    class procedure Composite(const AItem: TGpRenderItem; const AVisible: TGpRectF;
      const APixel: TGpSvgPixelSink; const AClip: TGpSvgSampleClip = nil; ASamples: Integer = 4;
      const AOnEdge: TGpSvgClipEdgeSink = nil); static;
    class procedure CompositePremul(const AItem: TGpRenderItem; const AVisible: TGpRectF;
      const APixel: TGpSvgPremulSink; const AClip: TGpSvgSampleClip; ASamples: Integer;
      const AOnEdge: TGpSvgClipEdgeSink); static;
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

type
  TEffectSurface = record
    Pixels: TArray<TGpPremulPixel>;
    Width, Height: Integer;
    ToCanvas: TGpMatrix;
  end;

function MaskAlpha(const Pixel: TGpPremulPixel; const Config: TGpSvgEffectData): Double;
begin
  if not Config.LuminanceMask or (Pixel[3] <= 0) then Exit(Pixel[3]);
  var R := Pixel[0] / Pixel[3];
  var G := Pixel[1] / Pixel[3];
  var B := Pixel[2] / Pixel[3];
  if Config.LinearMask then
  begin
    R := TGpSvgFilterRaster.SrgbToLinear(R);
    G := TGpSvgFilterRaster.SrgbToLinear(G);
    B := TGpSvgFilterRaster.SrgbToLinear(B);
  end;
  Result := (0.2125 * R + 0.7154 * G + 0.0721 * B) * Pixel[3];
end;

function InEffects(const Config: TGpSvgEffectData; const PaintPoint: TGpPointF): Boolean;
begin
  if Config.HasMask and not Config.MaskRegion.ContainsPoint(Config.PaintToMask.TransformPoint(PaintPoint)) then
    Exit(False);
  var LayoutPoint := Config.PaintToLayout.TransformPoint(PaintPoint);
  if (Config.Clip <> nil) and not Config.Clip.Contains(LayoutPoint) then Exit(False);
  for var Clip in Config.ViewportClips do
    if not Clip.Contains(LayoutPoint) then Exit(False);
  Result := True;
end;

function TryRenderSurface(const AItem: TGpRenderItem; const AVisible: TGpRectF;
  out AImage: TEffectSurface; const AAccelerator: TGpSvgFilterAccelerator;
  ADeferClip: Boolean): Boolean;
var
  Config: TGpSvgEffectData;
  ToPaint, PaintToPixels, PixelToPaint: TGpMatrix;
  Mask: TGpCanvas;

begin
  Result := False;
  AImage := Default(TEffectSurface);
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
    AImage.Width, AImage.Height, Clear, False, True);
  var Accelerated: TArray<TGpRgba>;
  SetLength(AImage.Pixels, AImage.Width * AImage.Height);
  if (GraphSize <> 0) and Assigned(AAccelerator) and
    AAccelerator(Config.Filter, PixelsOf(Source), AImage.Width, AImage.Height, UserToPixels, Accelerated) and
    (Length(Accelerated) = Length(AImage.Pixels)) then
  begin
    for var I := 0 to High(Accelerated) do AImage.Pixels[I] := Accelerated[I].ToPremul;
  end
  else
  begin
    for var PY := 0 to AImage.Height - 1 do
      for var PX := 0 to AImage.Width - 1 do
        AImage.Pixels[PY * AImage.Width + PX] := Source.PremulPixel(PX, PY);
    AImage.Pixels := TGpSvgFilterRaster.ApplyPremul(Config.Filter, AImage.Pixels,
      AImage.Width, AImage.Height, UserToPixels);
  end;
  if Config.HasMask then
    Mask := TGpRendererSoft.Render(TGpRender.TransformDisplayList(AItem.SvgEffect.Mask, PaintToPixels),
      AImage.Width, AImage.Height, Clear, False, True);
  var HasCoverage := not ADeferClip and
    (Config.HasMask or (Config.Clip <> nil) or (Length(Config.ViewportClips) > 0));
  for var PY := 0 to AImage.Height - 1 do
    for var PX := 0 to AImage.Width - 1 do
    begin
      var Index := PY * AImage.Width + PX;
      var Color := AImage.Pixels[Index];
       if Color[3] <= 0 then
        Continue;
      var Opacity := Config.Opacity;
      if Config.HasMask then
         Opacity := Opacity * MaskAlpha(Mask.PremulPixel(PX, PY), Config);
      if HasCoverage and (Opacity > 0) then
      begin
        var Covered := 0;
        for var SampleY := 0 to 3 do
          for var SampleX := 0 to 3 do
             if InEffects(Config, PixelToPaint.TransformPoint(
              TGpPointF.Create(PX + (SampleX + 0.5) / 4, PY + (SampleY + 0.5) / 4))) then
              Inc(Covered);
        Opacity := Opacity * Covered / 16;
      end;
       for var C := 0 to 3 do AImage.Pixels[Index][C] := Color[C] * Opacity;
    end;
  Result := True;
end;

class function TGpSvgEffectRaster.TryRender(const AItem: TGpRenderItem; const AVisible: TGpRectF;
  out AImage: TGpSvgEffectImage; const AAccelerator: TGpSvgFilterAccelerator;
  ADeferClip: Boolean): Boolean;
begin
  var Surface: TEffectSurface;
  Result := TryRenderSurface(AItem, AVisible, Surface, AAccelerator, ADeferClip);
  AImage := Default(TGpSvgEffectImage);
  if not Result then Exit;
  AImage.Width := Surface.Width;
  AImage.Height := Surface.Height;
  AImage.ToCanvas := Surface.ToCanvas;
  SetLength(AImage.Pixels, Length(Surface.Pixels));
  for var I := 0 to High(Surface.Pixels) do AImage.Pixels[I] := TGpRgba.FromPremul(Surface.Pixels[I]);
end;

function Sample(const Image: TEffectSurface; const P: TGpPointF;
  AClipOwnsEdge: Boolean = False): TGpPremulPixel;
begin
  var X := P.X - 0.5;
  var Y := P.Y - 0.5;
  if (X <= -1) or (Y <= -1) or (X >= Image.Width) or (Y >= Image.Height) or IsNan(X) or IsNan(Y) then
    Exit(Default(TGpPremulPixel));
  if AClipOwnsEdge then
  begin
    // The output sample test already covers the surface edge; do not fade it a second time.
    if (P.X < 0) or (P.Y < 0) or (P.X >= Image.Width) or (P.Y >= Image.Height) then
      Exit(Default(TGpPremulPixel));
    X := EnsureRange(X, 0.0, Double(Image.Width - 1));
    Y := EnsureRange(Y, 0.0, Double(Image.Height - 1));
  end;
  var Left := Floor(X);
  var Top := Floor(Y);
  Result := Default(TGpPremulPixel);
  for var J := Max(0, Top) to Min(Image.Height - 1, Top + 1) do
    for var I := Max(0, Left) to Min(Image.Width - 1, Left + 1) do
    begin
      var Pixel := Image.Pixels[J * Image.Width + I];
      var Weight := (1 - Abs(I - X)) * (1 - Abs(J - Y));
      for var C := 0 to 3 do Result[C] := Result[C] + Pixel[C] * Weight;
    end;
end;

class procedure TGpSvgEffectRaster.Composite(const AItem: TGpRenderItem; const AVisible: TGpRectF;
  const APixel: TGpSvgPixelSink; const AClip: TGpSvgSampleClip; ASamples: Integer;
  const AOnEdge: TGpSvgClipEdgeSink);
begin
  CompositePremul(AItem, AVisible,
    procedure(X, Y: Integer; const AColor: TGpPremulPixel)
    begin
      var Pixel := TGpRgba.FromPremul(AColor);
      if Pixel.A > 0 then APixel(X, Y, Pixel);
    end, AClip, ASamples, AOnEdge);
end;

class procedure TGpSvgEffectRaster.CompositePremul(const AItem: TGpRenderItem; const AVisible: TGpRectF;
  const APixel: TGpSvgPremulSink; const AClip: TGpSvgSampleClip; ASamples: Integer;
  const AOnEdge: TGpSvgClipEdgeSink);
const
  TileSide = 16;
var
  ToPaint, ToImage, ToCanvas: TGpMatrix;
  Config: TGpSvgEffectData;
  Image: TEffectSurface;
  Joint, Filtered: Boolean;

  function Allowed(const P: TGpPointF): Boolean;
  begin
    Result := (not Assigned(AClip) or AClip(P)) and InEffects(Config, ToPaint.TransformPoint(P));
  end;

  procedure PaintTile(X0, Y0, X1, Y1: Integer);
  var
    Source, Mask: TGpCanvas;
    Ready: Boolean;

    function SourceSample(X, Y, SX, SY: Integer): TGpPremulPixel;
    begin
      if not Ready then
      begin
        var Map := TGpMatrix.Scaling(ASamples, ASamples) * TGpMatrix.Translation(-X0, -Y0) * ToCanvas;
        Source := TGpRendererSoft.Render(TGpRender.TransformDisplayList(AItem.SvgEffect.Source, Map),
           (X1 - X0) * ASamples, (Y1 - Y0) * ASamples, Default(TGpRgba), True, True);
        if Config.HasMask then
          Mask := TGpRendererSoft.Render(TGpRender.TransformDisplayList(AItem.SvgEffect.Mask, Map),
             Source.Width, Source.Height, Default(TGpRgba), True, True);
        Ready := True;
      end;
      var PX := (X - X0) * ASamples + SX;
      var PY := (Y - Y0) * ASamples + SY;
       Result := Source.PremulPixel(PX, PY);
      var Opacity := Config.Opacity;
       if Config.HasMask then Opacity := Opacity * MaskAlpha(Mask.PremulPixel(PX, PY), Config);
       for var C := 0 to 3 do Result[C] := Result[C] * Opacity;
    end;

    procedure PaintPixel(X, Y: Integer);
    begin
      var Center := TGpPointF.Create(X + 0.5, Y + 0.5);
       var Pixel: TGpPremulPixel;
      if not Joint then Pixel := Sample(Image, ToImage.TransformPoint(Center))
      else if ASamples = 1 then
      begin
        if not Allowed(Center) then Exit;
        if Filtered then Pixel := Sample(Image, ToImage.TransformPoint(Center))
        else Pixel := SourceSample(X, Y, 0, 0);
      end
       else
      begin
        var Bits: Word := 0;
        for var SY := 0 to 3 do
          for var SX := 0 to 3 do
            if Allowed(TGpPointF.Create(X + (SX + 0.5) / 4, Y + (SY + 0.5) / 4)) then
              Bits := Bits or (1 shl (SY * 4 + SX));
        if Bits = 0 then Exit;
        if Bits = High(Word) then Pixel := Sample(Image, ToImage.TransformPoint(Center))
        else
        begin
          if Assigned(AOnEdge) then AOnEdge(X, Y);
           var Sum := Default(TGpPremulPixel);
          for var SY := 0 to 3 do
            for var SX := 0 to 3 do
            begin
              if (Bits and (1 shl (SY * 4 + SX))) = 0 then Continue;
              var P := TGpPointF.Create(X + (SX + 0.5) / 4, Y + (SY + 0.5) / 4);
              if Filtered then Pixel := Sample(Image, ToImage.TransformPoint(P), True)
              else Pixel := SourceSample(X, Y, SX, SY);
               for var C := 0 to 3 do Sum[C] := Sum[C] + Pixel[C];
            end;
           for var C := 0 to 3 do Pixel[C] := Sum[C] / 16;
        end;
      end;
       if Pixel[3] > 0 then
        APixel(X, Y, Pixel);
    end;

  begin
    Ready := False;
    for var Y := Y0 to Y1 - 1 do
      for var X := X0 to X1 - 1 do
        PaintPixel(X, Y);
  end;

begin
  if AItem.SvgEffect = nil then Exit;
  Config := AItem.SvgEffect.Data;
  Filtered := Length(Config.Filter.Primitives) <> 0;
  Joint := Assigned(AClip) or (ASamples = 1);
  ToPaint := TGpMatrix.Identity;
  ToCanvas := TGpMatrix.Identity;
  if AItem.HasTransform then
  begin
    ToCanvas := AItem.Transform;
    if Joint and not ToCanvas.TryInverse(ToPaint) then Exit;
  end;
  var Bounds: TGpRectF;
  if Filtered or (ASamples <> 1) then
  begin
     if not TryRenderSurface(AItem, AVisible, Image, nil, Joint) or not Image.ToCanvas.TryInverse(ToImage) then Exit;
    Bounds := TGpRectF.Create(0, 0, Image.Width, Image.Height).TransformBounds(Image.ToCanvas);
  end
  else
    Bounds := AItem.Rect.TransformBounds(ToCanvas * Config.ToPaint);
  Bounds := Bounds.Intersect(AVisible);
  if Bounds.IsEmpty then Exit;
  var Left := Floor(Bounds.Left);
  var Top := Floor(Bounds.Top);
  var Right := Ceil(Bounds.Right);
  var Bottom := Ceil(Bounds.Bottom);
  for var TY := 0 to (Bottom - Top - 1) div TileSide do
    for var TX := 0 to (Right - Left - 1) div TileSide do
    begin
      var X := Left + TX * TileSide;
      var Y := Top + TY * TileSide;
      PaintTile(X, Y, Min(X + TileSide, Right), Min(Y + TileSide, Bottom));
    end;
end;

end.
