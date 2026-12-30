{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

unit Gp.Svg.Paint;

{$ALIGN 8}
{$MINENUMSIZE 4}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

interface

uses
  Gp.Types, Gp.Dom, Gp.Layout, Gp.Render;

type
  TGpSvgScene = class(TInterfacedObject, IGpSvgScene)
  private
    FList: TGpDisplayList;
    FWidth, FHeight: Integer;
  public
    constructor Create(const AItems: TArray<TGpRenderItem>; AWidth, AHeight: Integer);
    function DisplayList: TGpDisplayList;
    function Width: Integer;
    function Height: Integer;
  end;

  TGpSvgTileCollector = function(const ATile: TGpBox;
    const APaint: TGpViewportPaintInfo): TArray<TGpRenderItem>;

  TGpSvgPaint = class sealed
  private
    class function SvgNumber(const AValue: string; const ADefault, APercentBasis: Double): Double; static;
    class function FindSvgDefinitionBox(const ABox: TGpBox; const AElement: TGpElement): TGpBox; static;
    class function SvgPaintBox(const Box: TGpBox): TGpBox; static;
  public
    class function Opacity(const AValue: string): Double; static;
    class function NeedsExactSvgClip(const Box: TGpBox; const Matrix: TGpMatrix;
      const Scroll: TGpPointF): Boolean; static;
    class function ResolveSvgPaint(const ABox: TGpBox; const APaint: string;
      out AGradient: TGpSvgGradient): string; static;
    class function IsSvgShapeTag(const ATag: string): Boolean; static;
    class function SvgTextureDimension(A, B: Double): Integer; static;
    class function SvgTextureRect(const Box: TGpBox): TGpMatrix; static;
    class function ResolveSvgPattern(const Box: TGpBox; const Paint: string; const ParentPaint: TGpViewportPaintInfo;
      var Item: TGpRenderItem; ACollectTile: TGpSvgTileCollector): Boolean; static;
    class function ActiveSvgClips(const ABox: TGpBox; const Matrix: TGpMatrix;
      const Scroll: TGpPointF; AStopAt: TGpBox): TArray<TGpSvgViewportClip>; static;
  end;

implementation

uses
  System.SysUtils, System.Math, Gp.Color, Gp.Svg.Geometry;

constructor TGpSvgScene.Create(const AItems: TArray<TGpRenderItem>; AWidth, AHeight: Integer);
begin
  inherited Create;
  FList := TGpDisplayList.FromItems(AItems);
  FWidth := AWidth;
  FHeight := AHeight;
end;

function TGpSvgScene.DisplayList: TGpDisplayList;
begin
  Result := FList;
end;

function TGpSvgScene.Width: Integer;
begin
  Result := FWidth;
end;

function TGpSvgScene.Height: Integer;
begin
  Result := FHeight;
end;

class function TGpSvgPaint.Opacity(const AValue: string): Double;
begin
  Result := EnsureRange(SvgNumber(AValue, 1, 1), 0.0, 1.0);
end;

class function TGpSvgPaint.SvgNumber(const AValue: string; const ADefault, APercentBasis: Double): Double;
begin
  var S := Trim(AValue);
  var IsPercent := S.EndsWith('%');
  if IsPercent then
    SetLength(S, Length(S) - 1)
  else if S.EndsWith('px') then
    SetLength(S, Length(S) - 2);
  var Code: Integer;
  Val(S, Result, Code);
  if (Code <> 0) or IsNan(Result) or IsInfinite(Result) then
    Exit(ADefault);
  if IsPercent then
    Result := Result / 100 * APercentBasis;
end;

class function TGpSvgPaint.FindSvgDefinitionBox(const ABox: TGpBox; const AElement: TGpElement): TGpBox;
begin
  if ABox.Element = AElement then
    Exit(ABox);
  if (ABox.Element <> nil) and SameText(ABox.Element.LocalName, 'use') then
    Exit(nil);
  for var I := 0 to ABox.ChildCount - 1 do
  begin
    Result := FindSvgDefinitionBox(ABox.Child(I), AElement);
    if Result <> nil then
      Exit;
  end;
  Result := nil;
end;

class function TGpSvgPaint.SvgPaintBox(const Box: TGpBox): TGpBox;
begin
  Result := Box;
  if not Box.IsSvgTextRun then
    Exit;
  var Ancestor := Box.ParentBox;
  while Ancestor <> nil do
  begin
    if (Ancestor.Element <> nil) and (Ancestor.Element.LocalName = 'text') then
      Exit(Ancestor);
    Ancestor := Ancestor.ParentBox;
  end;
end;

class function TGpSvgPaint.ResolveSvgPaint(const ABox: TGpBox; const APaint: string;
  out AGradient: TGpSvgGradient): string;
var
  Chain: TArray<TGpElement>;
  Doc: TGpDocument;
  GradEl, StopsEl: TGpElement;
  Map: TGpMatrix;
  Basis: TGpLayoutRect;
  ObjectUnits: Boolean;

  function Attr(const Name, DefaultValue: string): string;
  begin
    for var Element in Chain do
      if Element.GetAttribute(Name, Result) then
        Exit(Trim(Result));
    Result := DefaultValue;
  end;

  function Coordinate(const Name: string; ADefault, AOrigin, ASize: Double): Double;
  begin
    var Text := Attr(Name, '');
    if Text = '' then
      Exit(AOrigin + ADefault * ASize);
    Result := SvgNumber(Text, AOrigin + ADefault * ASize, ASize);
    if Text.EndsWith('%') then
      Result := AOrigin + SvgNumber(Text, ADefault * ASize, ASize);
  end;

  function ReferencedGradient(const Href: string): TGpElement;
  begin
    Result := nil;
    if Href.StartsWith('#') and (Length(Href) > 1) then
      Result := GpSvgReference(ABox.Element, Href);
    if (Result <> nil) and ((Result.NamespaceURI <> ABox.Element.NamespaceURI) or
      not (SameText(Result.LocalName, 'linearGradient') or SameText(Result.LocalName, 'radialGradient'))) then
      Result := nil;
  end;

begin
  AGradient := Default(TGpSvgGradient);
  Result := Trim(APaint);
  if SameText(Result, 'context-stroke') or SameText(Result, 'context-fill') then
  begin
    var Ancestor := ABox.ParentBox;
    while (Ancestor <> nil) and not Ancestor.IsSvgMarkerInstance do
      Ancestor := Ancestor.ParentBox;
    if (Ancestor = nil) or (Ancestor.ParentBox = nil) then
      Exit('none');
    var Target := Ancestor.ParentBox;
    Exit(ResolveSvgPaint(Target, Target.Style.GetPropertyValue(Copy(Result, 9, MaxInt)), AGradient));
  end;
  if SameText(Result, 'currentcolor') then
    Exit(ResolveCurrentColor(ABox.Style));
  if not SameText(Copy(Result, 1, 4), 'url(') then
    Exit;
  var Close := Pos(')', Result);
  if Close = 0 then
    Exit('none');
  var Ref := Trim(Copy(Result, 5, Close - 5));
  Result := Trim(Copy(Result, Close + 1, MaxInt));
  if SameText(Result, 'currentcolor') then
    Result := ResolveCurrentColor(ABox.Style);
  if (Length(Ref) >= 2) and CharInSet(Ref[1], ['''', '"']) and (Ref[1] = Ref[Length(Ref)]) then
    Ref := Copy(Ref, 2, Length(Ref) - 2);
  Doc := ABox.Element.OwnerDocument;
  if Doc = nil then
    Exit;
  GradEl := ReferencedGradient(Ref);
  if GradEl = nil then
    Exit;
  AGradient.Radial := SameText(GradEl.LocalName, 'radialGradient');
  StopsEl := nil;
  while (GradEl <> nil) and (Length(Chain) < 32) do
  begin
    for var Seen in Chain do
      if Seen = GradEl then
        Exit;
    Chain := Chain + [GradEl];
    if StopsEl = nil then
      for var I := 0 to GradEl.ChildCount - 1 do
        if (GradEl.Child[I] is TGpElement) and
          (TGpElement(GradEl.Child[I]).NamespaceURI = GradEl.NamespaceURI) and
          SameText(TGpElement(GradEl.Child[I]).LocalName, 'stop') then
        begin
          StopsEl := GradEl;
          Break;
        end;
    if not GradEl.GetAttribute('href', Ref) then
      Ref := GradEl.GetAttributeNS('http://www.w3.org/1999/xlink', 'href');
    GradEl := ReferencedGradient(Trim(Ref));
  end;
  if StopsEl = nil then
    Exit;
  var PaintBox := SvgPaintBox(ABox);
  Map := PaintBox.SvgMatrix;
  ObjectUnits := Attr('gradientUnits', 'objectBoundingBox') <> 'userSpaceOnUse';
  if ObjectUnits then
  begin
    var Bounds := PaintBox.SvgLocalBounds;
    if Bounds.IsEmpty then
      Exit;
    Map := Map * TGpMatrix.Translation(Bounds.Left, Bounds.Top) *
      TGpMatrix.Scaling(Bounds.Width, Bounds.Height);
    Basis := TGpLayoutRect.Create(0, 0, 1, 1);
  end
  else
    Basis := PaintBox.SvgViewport;
  Map := Map * TGpSvgGeometry.ParseSvgTransform(Attr('gradientTransform', ''));
  if not Map.TryInverse(AGradient.Inverse) then
    Exit;
  AGradient.Spread := Attr('spreadMethod', 'pad');
  if AGradient.Radial then
  begin
    AGradient.EndPoint := TGpPointF.Create(Coordinate('cx', 0.5, Basis.Left, Basis.Width),
      Coordinate('cy', 0.5, Basis.Top, Basis.Height));
    AGradient.StartPoint := AGradient.EndPoint;
    if Attr('fx', '') <> '' then
      AGradient.StartPoint.X := Coordinate('fx', 0.5, Basis.Left, Basis.Width);
    if Attr('fy', '') <> '' then
      AGradient.StartPoint.Y := Coordinate('fy', 0.5, Basis.Top, Basis.Height);
    AGradient.Radius := Max(0, Coordinate('r', 0.5, 0, Hypot(Basis.Width, Basis.Height) / Sqrt(2)));
    AGradient.FocalRadius := EnsureRange(Coordinate('fr', 0, 0,
      Hypot(Basis.Width, Basis.Height) / Sqrt(2)), 0.0, AGradient.Radius);
  end
  else
  begin
    AGradient.StartPoint := TGpPointF.Create(Coordinate('x1', 0, Basis.Left, Basis.Width),
      Coordinate('y1', 0, Basis.Top, Basis.Height));
    AGradient.EndPoint := TGpPointF.Create(Coordinate('x2', 1, Basis.Left, Basis.Width),
      Coordinate('y2', 0, Basis.Top, Basis.Height));
  end;
  var Root := ABox;
  while Root.ParentBox <> nil do
    Root := Root.ParentBox;
  var LastOffset: Double := 0;
  var Count := 0;
  SetLength(AGradient.Stops, StopsEl.ChildCount);
  for var I := 0 to StopsEl.ChildCount - 1 do
  begin
    if not (StopsEl.Child[I] is TGpElement) then
      Continue;
    var El := TGpElement(StopsEl.Child[I]);
    if (El.NamespaceURI <> StopsEl.NamespaceURI) or not SameText(El.LocalName, 'stop') then
      Continue;
    var StopBox := FindSvgDefinitionBox(Root, El);
    var Color := El.GetAttributeOrDefault('stop-color', 'black');
    var Opacity := El.GetAttributeOrDefault('stop-opacity', '1');
    if StopBox <> nil then
    begin
      Color := StopBox.Style.GetPropertyValue('stop-color');
      Opacity := StopBox.Style.GetPropertyValue('stop-opacity');
      if SameText(Color, 'currentcolor') then
        Color := ResolveCurrentColor(StopBox.Style);
    end;
    var Stop: TGpSvgGradientStop;
    if not TGpColor.TryParseCssColorRgba(Color, Stop.Color) then
      Stop.Color := TGpRgba.Create(0, 0, 0);
    Stop.Color.A := Round(Stop.Color.A * EnsureRange(SvgNumber(Opacity, 1, 1), 0.0, 1.0));
    Stop.Offset := EnsureRange(SvgNumber(El.GetAttributeOrDefault('offset', ''), 0, 1), LastOffset, 1.0);
    LastOffset := Stop.Offset;
    AGradient.Stops[Count] := Stop;
    Inc(Count);
  end;
  SetLength(AGradient.Stops, Count);
  if Length(AGradient.Stops) > 0 then
    Result := '';
end;

class function TGpSvgPaint.IsSvgShapeTag(const ATag: string): Boolean;
begin
  Result := (ATag = 'rect') or (ATag = 'circle') or (ATag = 'ellipse') or (ATag = 'line') or
    (ATag = 'polyline') or (ATag = 'polygon') or (ATag = 'path');
end;

class function TGpSvgPaint.SvgTextureDimension(A, B: Double): Integer;
begin
  Result := Max(1, Ceil(Min(1024, Hypot(A, B))));
end;

class function TGpSvgPaint.SvgTextureRect(const Box: TGpBox): TGpMatrix;
begin
  var R := Box.SvgLocalBounds;
  Result := Box.SvgMatrix * TGpMatrix.Translation(R.Left, R.Top) * TGpMatrix.Scaling(R.Width, R.Height);
end;

class function TGpSvgPaint.ResolveSvgPattern(const Box: TGpBox; const Paint: string; const ParentPaint: TGpViewportPaintInfo;
  var Item: TGpRenderItem; ACollectTile: TGpSvgTileCollector): Boolean;
var
  Chain: TArray<TGpElement>;

  function Attr(const Name, DefaultValue: string): string;
  begin
    for var Element in Chain do
      if Element.GetAttribute(Name, Result) then
        Exit(Trim(Result));
    Result := DefaultValue;
  end;

begin
  Result := False;
  var Text := Trim(Paint);
  if not SameText(Copy(Text, 1, 4), 'url(') then
    Exit;
  var Close := Pos(')', Text);
  if Close < 5 then
    Exit;
  var Ref := Trim(Copy(Text, 5, Close - 5));
  if (Length(Ref) >= 2) and CharInSet(Ref[1], ['"', '''']) then
    Ref := Ref.DeQuotedString(Ref[1]);
  var Pattern := GpSvgReference(Box.Element, Ref);
  var Content: TGpElement := nil;
  var ViewBox, Basis: TGpLayoutRect;
  var HasViewBox := False;
  while (Pattern <> nil) and (Pattern.NamespaceURI = Box.Element.NamespaceURI) and
    SameText(Pattern.LocalName, 'pattern') do
  begin
    if (Length(Chain) >= 32) or (Length(ParentPaint.SvgResourceChain) >= 16) then
      Exit;
    for var Seen in Chain do
      if Seen = Pattern then
        Exit;
    for var Seen in ParentPaint.SvgResourceChain do
      if Seen = Pattern then
        Exit;
    Chain := Chain + [Pattern];
    if not HasViewBox then
      HasViewBox := TGpSvgGeometry.SvgViewBox(Pattern, ViewBox);
    if Content = nil then
      for var I := 0 to Pattern.ChildCount - 1 do
        if Pattern.Child[I] is TGpElement then
        begin
          Content := Pattern;
          Break;
        end;
    Pattern := GpSvgReference(Pattern, GpSvgHref(Pattern));
  end;
  if Content = nil then
    Exit;
  var PaintBox := SvgPaintBox(Box);
  var Bounds := PaintBox.SvgLocalBounds;
  var UnitMap := TGpMatrix.Identity;
  var ObjectUnits := not SameText(Attr('patternUnits', ''), 'userSpaceOnUse');
  Basis := PaintBox.SvgViewport;
  if ObjectUnits then
  begin
    if Bounds.IsEmpty then
      Exit;
    UnitMap := TGpMatrix.Translation(Bounds.Left, Bounds.Top) * TGpMatrix.Scaling(Bounds.Width, Bounds.Height);
    Basis := TGpLayoutRect.Create(0, 0, 1, 1);
  end;
  var XText := Attr('x', '0');
  var YText := Attr('y', '0');
  var X := SvgNumber(XText, 0, Basis.Width);
  var Y := SvgNumber(YText, 0, Basis.Height);
  if XText.EndsWith('%') then X := X + Basis.Left;
  if YText.EndsWith('%') then Y := Y + Basis.Top;
  var W := SvgNumber(Attr('width', '0'), 0, Basis.Width);
  var H := SvgNumber(Attr('height', '0'), 0, Basis.Height);
  if (W <= 0) or (H <= 0) then
    Exit;
  var Map := PaintBox.SvgMatrix * UnitMap * TGpSvgGeometry.ParseSvgTransform(Attr('patternTransform', '')) *
    TGpMatrix.Translation(X, Y) * TGpMatrix.Scaling(W, H);
  if not Map.TryInverse(Item.SvgTextureInverse) then
    Exit;
  var PixelW := SvgTextureDimension(Map.A, Map.B);
  var PixelH := SvgTextureDimension(Map.C, Map.D);
  var TileW := W;
  var TileH := H;
  if ObjectUnits then
  begin
    TileW := W * Bounds.Width;
    TileH := H * Bounds.Height;
  end;
  if (TileW <= 0) or (TileH <= 0) then
    Exit;
  var ToTile := TGpMatrix.Scaling(PixelW / TileW, PixelH / TileH);
  Basis := PaintBox.SvgViewport;
  if HasViewBox then
  begin
    if ViewBox.IsEmpty then
      Exit;
    Basis := ViewBox;
    ToTile := ToTile * TGpSvgGeometry.SvgViewBoxMapping(Attr('preserveAspectRatio', ''), Basis, TileW, TileH);
  end
  else if SameText(Attr('patternContentUnits', ''), 'objectBoundingBox') then
  begin
    if Bounds.IsEmpty then
      Exit;
    Basis := TGpLayoutRect.Create(0, 0, 1, 1);
    ToTile := ToTile * TGpMatrix.Scaling(Bounds.Width, Bounds.Height);
  end;
  var Tile := TGpLayout.BuildSvgPatternContent(Box, Content, Basis, ToTile);
  try
    var PaintInfo := Default(TGpViewportPaintInfo);
    PaintInfo.SvgResourceChain := ParentPaint.SvgResourceChain + Chain;
    Item.SvgScene := TGpSvgScene.Create(ACollectTile(Tile, PaintInfo), PixelW, PixelH);
    Item.SvgRepeatTexture := True;
    Result := True;
  finally
    Tile.Free;
  end;
end;

class function TGpSvgPaint.NeedsExactSvgClip(const Box: TGpBox; const Matrix: TGpMatrix; const Scroll: TGpPointF): Boolean;
begin
  var Clip := Box.SvgClip;
  if Clip.Axes = [] then
    Exit(False);
  if (Clip.ToLocal.B <> 0) or (Clip.ToLocal.C <> 0) or (Matrix.B <> 0) or (Matrix.C <> 0) then
    Exit(True);
  var A := Matrix.TransformPoint(TGpPointF.Create(Box.SvgClipRect.Left, Box.SvgClipRect.Top)) - Scroll;
  var B := Matrix.TransformPoint(TGpPointF.Create(Box.SvgClipRect.Right, Box.SvgClipRect.Bottom)) - Scroll;
  Result := ((gpScrollHorizontal in Clip.Axes) and ((Frac(A.X) <> 0) or (Frac(B.X) <> 0))) or
    ((gpScrollVertical in Clip.Axes) and ((Frac(A.Y) <> 0) or (Frac(B.Y) <> 0)));
end;

class function TGpSvgPaint.ActiveSvgClips(const ABox: TGpBox; const Matrix: TGpMatrix;
  const Scroll: TGpPointF; AStopAt: TGpBox): TArray<TGpSvgViewportClip>;
begin
  Result := nil;
  var Ancestor := ABox.ParentBox;
  while (Ancestor <> nil) and (Ancestor <> AStopAt) do
  begin
    if (TGpSvgGeometry.IsSvgViewportElement(Ancestor.Element) or Ancestor.SvgUseViewport or
      Ancestor.IsSvgMarkerInstance) and
      NeedsExactSvgClip(Ancestor, Matrix, Scroll) then
      Result := Result + [Ancestor.SvgClip];
    Ancestor := Ancestor.ParentBox;
  end;
end;

end.
