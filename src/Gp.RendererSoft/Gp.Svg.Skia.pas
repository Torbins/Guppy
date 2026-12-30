{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

unit Gp.Svg.Skia;

{$ALIGN 8}
{$MINENUMSIZE 4}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

interface

uses
  System.Skia, System.UITypes, System.Math.Vectors, Gp.Types, Gp.Render;

type
  TGpSvgSkia = class sealed
  private
    class function SvgSkiaColor(const AColor: TGpRgba; const AOpacity: Double): TAlphaColor; static;
    class function TrySvgPaintSkia(const AColor: string; const AGradient: TGpSvgGradient;
      const AUserToLayout: TGpMatrix; const AOpacity: Double; const AModulate: TAlphaColor;
      out APaint: ISkPaint): Boolean; static;
  public
    class function TryPaintEffect(const ACanvas: ISkCanvas; const AItem: TGpRenderItem;
      const AClip: TGpRectF; AHasClip: Boolean; AAlpha: Double;
      const AModulate: TAlphaColor = TAlphaColors.White): Boolean; static;
    class function SvgCanvasMatrix(const AValue: TGpMatrix): TMatrix; static;
    class function TryPaintSvgPathSkia(const ACanvas: ISkCanvas; const AItem: TGpRenderItem;
      const AClip: TGpRectF; const AHasClip: Boolean; const AAlpha: Double;
      const AModulate: TAlphaColor = TAlphaColors.White): Boolean; static;
  end;

implementation

uses
  System.Types, System.Math, Gp.Color, Gp.Layout, Gp.Svg.Filter, Gp.Svg.EffectRaster;

function SkiaImage(const Pixels: TArray<TGpRgba>; Width, Height: Integer): ISkImage;
begin
  Result := TSkImage.MakeRasterCopy(TSkImageInfo.Create(Width, Height, TSkColorType.RGBA8888,
    TSkAlphaType.Unpremul), @Pixels[0], NativeUInt(Width) * SizeOf(TGpRgba));
end;

function TryNativeFilter(const Canvas: ISkCanvas; const Graph: TGpSvgFilterGraph;
  const Source: TArray<TGpRgba>; Width, Height: Integer; const Map: TGpMatrix;
  out Output: TArray<TGpRgba>): Boolean;
begin
  Result := False;
  var Chain: ISkImageFilter;
  for var I := 0 to High(Graph.Primitives) do
  begin
    var P := Graph.Primitives[I];
    if P.Input <> I - 1 then
      Exit;
    var R := P.Region.TransformBounds(Map);
    if R.IsEmpty or (Frac(R.Left) <> 0) or (Frac(R.Top) <> 0) or
      (Frac(R.Right) <> 0) or (Frac(R.Bottom) <> 0) then
      Exit;
    var Region := RectF(R.Left, R.Top, R.Right, R.Bottom);
    case P.Kind of
      gpFilterOffset:
        begin
          var X := P.Delta.X * Map.A;
          var Y := P.Delta.Y * Map.D;
          if (Abs(X) > 8192) or (Abs(Y) > 8192) or (Frac(X) <> 0) or (Frac(Y) <> 0) then
            Exit;
          Chain := TSkImageFilter.MakeOffset(X, Y, Region, Chain);
        end;
      gpFilterBlur:
        begin
          var X := P.Radius.X * Map.A;
          var Y := P.Radius.Y * Map.D;
          if P.LinearRGB or ((P.Mode <> 'none') and (P.Mode <> '')) or (X > 128) or (Y > 128) then
            Exit;
          Chain := TSkImageFilter.MakeBlur(X, Y, Region, Chain, TSkTileMode.Decal);
        end;
    else
      Exit;
    end;
    if Chain = nil then
      Exit;
  end;
  var Image := SkiaImage(Source, Width, Height);
  if Image = nil then
    Exit;
  var Info := TSkImageInfo.Create(Width, Height, TSkColorType.RGBA8888, TSkAlphaType.Premul);
  var Surface := Canvas.MakeSurface(Info);
  if Surface = nil then
    Surface := TSkSurface.MakeRaster(Info);
  if Surface = nil then
    Exit;
  var Pass := Surface.Canvas;
  Pass.Clear(TAlphaColors.Null);
  var Paint: ISkPaint := TSkPaint.Create;
  Paint.ImageFilter := Chain;
  Pass.SaveLayer(Paint);
  try
    Pass.DrawImage(Image, 0, 0);
  finally
    Pass.Restore;
  end;
  SetLength(Output, Width * Height);
  Info := TSkImageInfo.Create(Width, Height, TSkColorType.RGBA8888, TSkAlphaType.Unpremul);
  Result := Surface.ReadPixels(Info, @Output[0], NativeUInt(Width) * SizeOf(TGpRgba));
end;

class function TGpSvgSkia.TryPaintEffect(const ACanvas: ISkCanvas; const AItem: TGpRenderItem;
  const AClip: TGpRectF; AHasClip: Boolean; AAlpha: Double; const AModulate: TAlphaColor): Boolean;
begin
  Result := False;
  if ACanvas = nil then
    Exit;
  if AAlpha <= 0 then
    Exit(True);
  var R := ACanvas.GetLocalClipBounds;
  var Visible := TGpRectF.Create(R.Left, R.Top, R.Width, R.Height);
  if AHasClip then
    Visible := Visible.Intersect(AClip);
  var Layer: TGpSvgEffectImage;
  if not TGpSvgEffectRaster.TryRender(AItem, Visible, Layer,
    function(const Graph: TGpSvgFilterGraph; const Source: TArray<TGpRgba>;
      Width, Height: Integer; const Map: TGpMatrix; out Output: TArray<TGpRgba>): Boolean
    begin
      Result := TryNativeFilter(ACanvas, Graph, Source, Width, Height, Map, Output);
    end) then
    Exit(True);
  var Image := SkiaImage(Layer.Pixels, Layer.Width, Layer.Height);
  if Image = nil then
    Exit;
  var Paint: ISkPaint := TSkPaint.Create;
  Paint.AlphaF := AAlpha;
  if AModulate <> TAlphaColors.White then
    Paint.ColorFilter := TSkColorFilter.MakeBlend(AModulate, TSkBlendMode.Modulate);
  ACanvas.Save;
  try
    if AHasClip then
      ACanvas.ClipRect(RectF(AClip.Left, AClip.Top, AClip.Right, AClip.Bottom));
    ACanvas.Concat(SvgCanvasMatrix(Layer.ToCanvas));
    ACanvas.DrawImage(Image, 0, 0, TSkSamplingOptions.Create(TSkFilterMode.Linear, TSkMipmapMode.None), Paint);
  finally
    ACanvas.Restore;
  end;
  Result := True;
end;

class function TGpSvgSkia.SvgCanvasMatrix(const AValue: TGpMatrix): TMatrix;
begin
  Result := TMatrix.Identity;
  Result.m11 := AValue.A;
  Result.m12 := AValue.B;
  Result.m21 := AValue.C;
  Result.m22 := AValue.D;
  Result.m31 := AValue.E;
  Result.m32 := AValue.F;
end;

class function TGpSvgSkia.SvgSkiaColor(const AColor: TGpRgba; const AOpacity: Double): TAlphaColor;
begin
  Result := (Cardinal(EnsureRange(Round(AColor.A * AOpacity), 0, 255)) shl 24) or
    (Cardinal(AColor.R) shl 16) or (Cardinal(AColor.G) shl 8) or AColor.B;
end;

class function TGpSvgSkia.TrySvgPaintSkia(const AColor: string; const AGradient: TGpSvgGradient;
  const AUserToLayout: TGpMatrix; const AOpacity: Double; const AModulate: TAlphaColor;
  out APaint: ISkPaint): Boolean;
var
  Color: TGpRgba;
  GradientToUser: TGpMatrix;
  Shader: ISkShader;
begin
  Result := True;
  APaint := nil;
  if AOpacity <= 0 then
    Exit;
  if Length(AGradient.Stops) = 0 then
  begin
    if not TGpColor.TryParseCssColorRgba(AColor, Color) then
      Exit;
  end
  else if not AGradient.TrySolidColor(Color) then
  begin
    if not (AGradient.Inverse * AUserToLayout).TryInverse(GradientToUser) then
      Exit(False);
    var Tile := TSkTileMode.Clamp;
    if AGradient.Spread = 'repeat' then
      Tile := TSkTileMode.&Repeat
    else if AGradient.Spread = 'reflect' then
      Tile := TSkTileMode.Mirror;
    var Colors: TArray<TAlphaColor>;
    var Positions: TArray<Single>;
    SetLength(Colors, Length(AGradient.Stops));
    SetLength(Positions, Length(Colors));
    for var I := 0 to High(Colors) do
    begin
      Colors[I] := SvgSkiaColor(AGradient.Stops[I].Color, AOpacity);
      Positions[I] := AGradient.Stops[I].Offset;
    end;
    var Finish := PointF(AGradient.EndPoint.X, AGradient.EndPoint.Y);
    var Matrix := SvgCanvasMatrix(GradientToUser);
    if not AGradient.Radial then
      Shader := TSkShader.MakeGradientLinear(PointF(AGradient.StartPoint.X, AGradient.StartPoint.Y), Finish,
        Colors, Matrix, Positions, Tile)
    else
    begin
      var Focus := AGradient.FocusOffset;
      if (Focus.X = 0) and (Focus.Y = 0) and (AGradient.FocalRadius = 0) then
        Shader := TSkShader.MakeGradientRadial(Finish, AGradient.Radius, Colors, Matrix, Positions, Tile)
      else
        Shader := TSkShader.MakeGradientTwoPointConical(PointF(Finish.X + Focus.X, Finish.Y + Focus.Y),
          AGradient.FocalRadius,
          Finish, AGradient.Radius, Colors, Matrix, Positions, Tile);
    end;
    if Shader = nil then
      Exit(False);
  end;
  APaint := TSkPaint.Create;
  APaint.AntiAlias := True;
  if AModulate <> TAlphaColors.White then
    APaint.ColorFilter := TSkColorFilter.MakeBlend(AModulate, TSkBlendMode.Modulate);
  if Shader <> nil then
    APaint.Shader := Shader
  else
    APaint.Color := SvgSkiaColor(Color, AOpacity);
end;

class function TGpSvgSkia.TryPaintSvgPathSkia(const ACanvas: ISkCanvas; const AItem: TGpRenderItem;
  const AClip: TGpRectF; const AHasClip: Boolean; const AAlpha: Double;
  const AModulate: TAlphaColor = TAlphaColors.White): Boolean;
var
  LayoutToUser, UserToCanvas: TGpMatrix;
  Fill, Stroke: ISkPaint;
  First, Last: Integer;
  Closed: Boolean;
begin
  Result := True;
  if (AHasClip and AClip.IsEmpty) or (Length(AItem.Points) < 2) then
    Exit;
  if (AItem.SvgScene <> nil) or (Length(AItem.ImageBytes) > 0) or
    not AItem.TrySvgTransforms(LayoutToUser, UserToCanvas) then
    Exit(False);
  if not TrySvgPaintSkia(AItem.Color, AItem.SvgFillGradient, AItem.SvgMatrix,
    AAlpha * AItem.SvgFillOpacity, AModulate, Fill) then
    Exit(False);
  if AItem.SvgStrokeWidth > 0 then
    if not TrySvgPaintSkia(AItem.StrokeColor, AItem.SvgStrokeGradient, AItem.SvgMatrix,
      AAlpha * AItem.SvgStrokeOpacity, AModulate, Stroke) then
      Exit(False);
  if (Fill = nil) and (Stroke = nil) then
    Exit;
  if (Stroke = nil) and (Length(AItem.SvgFillGradient.Stops) = 0) then
  begin
    // Solid fills and prebuilt stroke outlines are already in layout coordinates.
    LayoutToUser := TGpMatrix.Identity;
    UserToCanvas := TGpMatrix.Identity;
    if AItem.HasTransform then
      UserToCanvas := AItem.Transform;
  end;
  var Builder: ISkPathBuilder := TSkPathBuilder.Create;
  if AItem.SvgEvenOdd then
    Builder.FillType := TSkPathFillType.EvenOdd;
  for var I := 0 to High(AItem.SvgContours) do
  begin
    AItem.SvgContourRange(I, First, Last, Closed);
    if Last <= First then
      Continue;
    var P := LayoutToUser.TransformPoint(AItem.Points[First]);
    Builder.MoveTo(P.X, P.Y);
    if Closed then
      Dec(Last);
    for var J := First + 1 to Last do
    begin
      P := LayoutToUser.TransformPoint(AItem.Points[J]);
      Builder.LineTo(P.X, P.Y);
    end;
    if Closed then
      Builder.Close;
  end;
  var Path := Builder.Snapshot;
  if Path = nil then
    Exit(False);
  var NeedsSave := AHasClip or (Length(AItem.SvgClips) > 0) or not UserToCanvas.IsIdentity;
  if NeedsSave then
    ACanvas.Save;
  try
    if AHasClip then
      ACanvas.ClipRect(RectF(AClip.Left, AClip.Top, AClip.Right, AClip.Bottom));
    if Length(AItem.SvgClips) > 0 then
    begin
      var ToLayout := TGpMatrix.Identity;
      if AItem.HasTransform and not AItem.Transform.TryInverse(ToLayout) then
        Exit;
      for var Clip in AItem.SvgClips do
      begin
        var ToClip := Clip.ToLocal * ToLayout;
        var FromClip: TGpMatrix;
        if not ToClip.TryInverse(FromClip) then
          Exit;
        ACanvas.Concat(SvgCanvasMatrix(FromClip));
        var R := ACanvas.GetLocalClipBounds;
        if gpScrollHorizontal in Clip.Axes then
        begin
          R.Left := Clip.Rect.Left;
          R.Right := Clip.Rect.Right;
        end;
        if gpScrollVertical in Clip.Axes then
        begin
          R.Top := Clip.Rect.Top;
          R.Bottom := Clip.Rect.Bottom;
        end;
        ACanvas.ClipRect(R, TSkClipOp.Intersect, True);
        ACanvas.Concat(SvgCanvasMatrix(ToClip));
      end;
    end;
    if not UserToCanvas.IsIdentity then
      ACanvas.Concat(SvgCanvasMatrix(UserToCanvas));
    if Fill <> nil then
      ACanvas.DrawPath(Path, Fill);
    if Stroke <> nil then
    begin
      Stroke.Style := TSkPaintStyle.Stroke;
      Stroke.StrokeWidth := AItem.SvgStrokeWidth;
      ACanvas.DrawPath(Path, Stroke);
    end;
  finally
    if NeedsSave then
      ACanvas.Restore;
  end;
end;

end.
