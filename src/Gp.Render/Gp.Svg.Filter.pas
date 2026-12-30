{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

unit Gp.Svg.Filter;

{$ALIGN 8}
{$MINENUMSIZE 4}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}

interface

uses
  Gp.Types, Gp.Layout, Gp.Dom, Gp.Svg.Clip;

const
  GpFilterSourceGraphic = -1;
  GpFilterSourceAlpha = -2;
  GpFilterTransparent = -3;
  GpFilterFillPaint = -4;
  GpFilterStrokePaint = -5;

type
  TGpSvgFilterKind = (gpFilterBlur, gpFilterOffset, gpFilterFlood, gpFilterColorMatrix,
    gpFilterComponentTransfer, gpFilterBlend, gpFilterComposite, gpFilterMerge, gpFilterMorphology,
    gpFilterDropShadow, gpFilterTile, gpFilterDisplacement, gpFilterConvolve);

  TGpSvgTransfer = record
    Mode: string;
    Values: TArray<Double>;
    Slope, Intercept, Amplitude, Exponent, Offset: Double;
  end;

  TGpSvgFilterPrimitive = record
    Kind: TGpSvgFilterKind;
    Input, Input2: Integer;
    Inputs: TArray<Integer>;
    Region, TileRegion: TGpRectF;
    LinearRGB: Boolean;
    Mode: string;
    Delta, Radius: TGpPointF;
    Color: TGpRgba;
    Values: TArray<Double>;
    Transfer: array[0..3] of TGpSvgTransfer;
    ChannelX, ChannelY: Integer;
    OrderX, OrderY, TargetX, TargetY: Integer;
    Divisor, Bias: Double;
    PreserveAlpha: Boolean;
  end;

  TGpSvgFilterGraph = record
    Region: TGpRectF;
    Primitives: TArray<TGpSvgFilterPrimitive>;
    FillPaint, StrokePaint: TGpRgba;
  end;

  TGpSvgFilter = class sealed
  public
    class function Compile(const ABox: TGpBox; const AFilter: TGpElement;
      const ASpace: TGpSvgEffectSpace; out AGraph: TGpSvgFilterGraph): Boolean; static;
  end;

implementation

uses
  System.SysUtils, System.Math, System.StrUtils, Gp.Css, Gp.Style, Gp.Color, Gp.Svg.Geometry;

const
  PrimitiveTags: array[TGpSvgFilterKind] of string = ('feGaussianBlur', 'feOffset', 'feFlood',
    'feColorMatrix', 'feComponentTransfer', 'feBlend', 'feComposite', 'feMerge', 'feMorphology',
    'feDropShadow', 'feTile', 'feDisplacementMap', 'feConvolveMatrix');

function Number(const AValue: string; ADefault: Double): Double;
begin
  var Code: Integer;
  Val(Trim(AValue), Result, Code);
  if (Code <> 0) or IsNan(Result) or IsInfinite(Result) then
    Result := ADefault;
end;

function Alpha(const AValue: string): Double;
begin
  var Value := Trim(AValue);
  if Value.EndsWith('%') then
    Result := Number(Copy(Value, 1, Length(Value) - 1), 100) / 100
  else
    Result := Number(Value, 1);
  Result := EnsureRange(Result, 0, 1);
end;

function PaintColor(const AStyle: TGpComputedStyle; const AProperty, AOpacity: string): TGpRgba;
begin
  var Text := Trim(AStyle.GetPropertyValue(AProperty));
  if SameText(Text, 'currentcolor') then
    Text := AStyle.GetPropertyValue('color');
  if SameText(Text, 'canvastext') then
    Text := 'black';
  if not TGpColor.TryParseCssColorRgba(Text, Result) then
    Exit(Default(TGpRgba));
  Result.A := Round(Result.A * Alpha(AStyle.GetPropertyValue(AOpacity)));
end;

function Channel(const AValue: string): Integer;
begin
  Result := Pos(UpperCase(Trim(AValue)), 'RGBA') - 1;
  if (Length(Trim(AValue)) <> 1) or (Result < 0) then
    Result := 3;
end;

function NumberPair(const AValue: string; ADefault: Double): TGpPointF;
begin
  var Values := TGpSvgGeometry.ParseSvgNumberList(AValue, 3);
  Result := TGpPointF.Create(ADefault, ADefault);
  if Length(Values) = 1 then
    Result := TGpPointF.Create(Values[0], Values[0])
  else if Length(Values) = 2 then
    Result := TGpPointF.Create(Values[0], Values[1]);
end;

function ParseTransfer(const ANode: TGpElement): TGpSvgTransfer;
begin
  Result.Mode := LowerCase(ANode.GetAttributeOrDefault('type', 'identity'));
  Result.Values := TGpSvgGeometry.ParseSvgNumberList(ANode.GetAttributeOrDefault('tableValues', ''), 256);
  Result.Slope := Number(ANode.GetAttributeOrDefault('slope', ''), 1);
  Result.Intercept := Number(ANode.GetAttributeOrDefault('intercept', ''), 0);
  Result.Amplitude := Number(ANode.GetAttributeOrDefault('amplitude', ''), 1);
  Result.Exponent := Number(ANode.GetAttributeOrDefault('exponent', ''), 1);
  Result.Offset := Number(ANode.GetAttributeOrDefault('offset', ''), 0);
end;

procedure ReadConvolution(const ANode: TGpElement; var P: TGpSvgFilterPrimitive);
begin
  var Order := NumberPair(ANode.GetAttributeOrDefault('order', ''), 3);
  if (Order.X < 1) or (Order.X > 15) or (Order.Y < 1) or (Order.Y > 15) or
    (Frac(Order.X) <> 0) or (Frac(Order.Y) <> 0) then
    Exit;
  P.OrderX := Trunc(Order.X);
  P.OrderY := Trunc(Order.Y);
  var Count := P.OrderX * P.OrderY;
  P.Values := TGpSvgGeometry.ParseSvgNumberList(ANode.GetAttributeOrDefault('kernelMatrix', ''), Count + 1);
  if Length(P.Values) <> Count then
  begin
    P.Values := nil;
    Exit;
  end;
  P.TargetX := Trunc(EnsureRange(Number(ANode.GetAttributeOrDefault('targetX', ''), P.OrderX div 2), 0, P.OrderX - 1));
  P.TargetY := Trunc(EnsureRange(Number(ANode.GetAttributeOrDefault('targetY', ''), P.OrderY div 2), 0, P.OrderY - 1));
  var Sum := 0.0;
  for var Weight in P.Values do
    Sum := Sum + Weight;
  P.Divisor := Number(ANode.GetAttributeOrDefault('divisor', ''), Sum);
  if P.Divisor = 0 then
    P.Divisor := 1;
  P.Bias := Number(ANode.GetAttributeOrDefault('bias', ''), 0);
  P.Mode := LowerCase(ANode.GetAttributeOrDefault('edgeMode', 'duplicate'));
  P.PreserveAlpha := SameText(ANode.GetAttributeOrDefault('preserveAlpha', ''), 'true');
end;

class function TGpSvgFilter.Compile(const ABox: TGpBox; const AFilter: TGpElement;
  const ASpace: TGpSvgEffectSpace; out AGraph: TGpSvgFilterGraph): Boolean;
var
  Names: TArray<string>;
  PrimitiveObjectUnits: Boolean;
  PrimitiveScale: TGpPointF;
  Media: TGpMediaContext;
  FilterRegion: TGpRectF;
  Graph: TGpSvgFilterGraph;

  function InputIndex(const AName: string; ADefault: Integer): Integer;
  begin
    if AName = '' then
      Exit(ADefault);
    if AName = 'SourceGraphic' then
      Exit(GpFilterSourceGraphic);
    if AName = 'SourceAlpha' then
      Exit(GpFilterSourceAlpha);
    if AName = 'FillPaint' then
      Exit(GpFilterFillPaint);
    if AName = 'StrokePaint' then
      Exit(GpFilterStrokePaint);
    for var I := High(Names) downto 0 do
      if AName = Names[I] then
        Exit(I);
    Result := GpFilterTransparent;
  end;

  function InputRegion(AIndex: Integer): TGpRectF;
  begin
    if AIndex < 0 then
      Result := FilterRegion
    else
      Result := Graph.Primitives[AIndex].Region;
  end;

  function RegionOf(const ANode: TGpElement; const ADefault: TGpRectF): TGpRectF;
  begin
    var DefaultRegion := ADefault;
    if PrimitiveObjectUnits then
    begin
      var ToUnits: TGpMatrix;
      if not ASpace.UnitMap(True).TryInverse(ToUnits) then
        Exit(Default(TGpRectF));
      DefaultRegion := DefaultRegion.TransformBounds(ToUnits);
    end;
    Result := ASpace.Region(ABox, ANode, PrimitiveObjectUnits, DefaultRegion).Intersect(FilterRegion);
  end;

  procedure ReadPrimitive(const ANode: TGpElement; AKind: TGpSvgFilterKind);
  begin
    var P := Default(TGpSvgFilterPrimitive);
    P.Kind := AKind;
    var Previous := High(Graph.Primitives);
    P.Input := InputIndex(Trim(ANode.GetAttributeOrDefault('in', '')), Previous);
    P.Input2 := GpFilterTransparent;
    P.TileRegion := InputRegion(P.Input);
    var Region := P.TileRegion;
    var Style := TGpStyle.ComputedStyleCtx(ANode, ABox.SvgSheets, Media);
    P.LinearRGB := not SameText(Style.GetPropertyValue('color-interpolation-filters'), 'sRGB');
    case AKind of
      gpFilterBlur, gpFilterMorphology, gpFilterDropShadow:
        begin
          var Radii: TGpPointF;
          if AKind = gpFilterMorphology then
          begin
            Radii := NumberPair(ANode.GetAttributeOrDefault('radius', ''), 0);
            P.Mode := LowerCase(ANode.GetAttributeOrDefault('operator', 'erode'));
          end
          else if AKind = gpFilterDropShadow then
          begin
            Radii := NumberPair(ANode.GetAttributeOrDefault('stdDeviation', ''), 2);
            P.Delta := TGpPointF.Create(Number(ANode.GetAttributeOrDefault('dx', ''), 2) * PrimitiveScale.X,
              Number(ANode.GetAttributeOrDefault('dy', ''), 2) * PrimitiveScale.Y);
            P.Color := PaintColor(Style, 'flood-color', 'flood-opacity');
          end
          else
          begin
            Radii := NumberPair(ANode.GetAttributeOrDefault('stdDeviation', ''), 0);
            P.Mode := LowerCase(ANode.GetAttributeOrDefault('edgeMode', 'none'));
          end;
          if (Radii.X >= 0) and (Radii.Y >= 0) then
            P.Radius := TGpPointF.Create(Radii.X * PrimitiveScale.X, Radii.Y * PrimitiveScale.Y);
        end;
      gpFilterOffset:
        P.Delta := TGpPointF.Create(Number(ANode.GetAttributeOrDefault('dx', ''), 0) * PrimitiveScale.X,
          Number(ANode.GetAttributeOrDefault('dy', ''), 0) * PrimitiveScale.Y);
      gpFilterFlood:
        begin
          P.Color := PaintColor(Style, 'flood-color', 'flood-opacity');
          Region := FilterRegion;
        end;
      gpFilterColorMatrix:
        begin
          P.Mode := LowerCase(ANode.GetAttributeOrDefault('type', 'matrix'));
          P.Values := TGpSvgGeometry.ParseSvgNumberList(ANode.GetAttributeOrDefault('values', ''), 21);
        end;
      gpFilterComponentTransfer:
        for var I := 0 to ANode.ChildCount - 1 do
          if ANode.Child[I] is TGpElement then
          begin
            var Child := TGpElement(ANode.Child[I]);
            var Component := IndexText(Child.LocalName, ['feFuncR', 'feFuncG', 'feFuncB', 'feFuncA']);
            if (Component >= 0) and (Child.NamespaceURI = ANode.NamespaceURI) then
              P.Transfer[Component] := ParseTransfer(Child);
          end;
      gpFilterBlend, gpFilterComposite, gpFilterDisplacement:
        begin
          P.Input2 := InputIndex(Trim(ANode.GetAttributeOrDefault('in2', '')), GpFilterSourceGraphic);
          Region := Region.Union(InputRegion(P.Input2));
          case AKind of
            gpFilterBlend:
              P.Mode := LowerCase(ANode.GetAttributeOrDefault('mode', 'normal'));
            gpFilterComposite:
              begin
                P.Mode := LowerCase(ANode.GetAttributeOrDefault('operator', 'over'));
                if P.Mode = 'arithmetic' then
                  P.Values := [Number(ANode.GetAttributeOrDefault('k1', ''), 0),
                    Number(ANode.GetAttributeOrDefault('k2', ''), 0), Number(ANode.GetAttributeOrDefault('k3', ''), 0),
                    Number(ANode.GetAttributeOrDefault('k4', ''), 0)];
              end;
            gpFilterDisplacement:
              begin
                var Scale := Number(ANode.GetAttributeOrDefault('scale', ''), 0);
                P.Delta := TGpPointF.Create(Scale * PrimitiveScale.X, Scale * PrimitiveScale.Y);
                P.ChannelX := Channel(ANode.GetAttributeOrDefault('xChannelSelector', 'A'));
                P.ChannelY := Channel(ANode.GetAttributeOrDefault('yChannelSelector', 'A'));
              end;
          end;
        end;
      gpFilterMerge:
        begin
          Region := Default(TGpRectF);
          for var I := 0 to ANode.ChildCount - 1 do
            if ANode.Child[I] is TGpElement then
            begin
              var Child := TGpElement(ANode.Child[I]);
              if (Child.NamespaceURI <> ANode.NamespaceURI) or not SameText(Child.LocalName, 'feMergeNode') then
                Continue;
              var Input := InputIndex(Trim(Child.GetAttributeOrDefault('in', '')), Previous);
              P.Inputs := P.Inputs + [Input];
              Region := Region.Union(InputRegion(Input));
              if Length(P.Inputs) >= 64 then
                Break;
            end;
        end;
      gpFilterTile: Region := FilterRegion;
      gpFilterConvolve: ReadConvolution(ANode, P);
    end;
    P.Region := RegionOf(ANode, Region);
    Graph.Primitives := Graph.Primitives + [P];
    Names := Names + [Trim(ANode.GetAttributeOrDefault('result', ''))];
  end;

begin
  Graph := Default(TGpSvgFilterGraph);
  var ObjectUnits := not SameText(AFilter.GetAttributeOrDefault('filterUnits', ''), 'userSpaceOnUse');
  FilterRegion := ASpace.Region(ABox, AFilter, ObjectUnits, ASpace.DefaultRegion(ObjectUnits));
  Graph.Region := FilterRegion;
  PrimitiveObjectUnits := SameText(AFilter.GetAttributeOrDefault('primitiveUnits', ''), 'objectBoundingBox');
  PrimitiveScale := TGpPointF.Create(1, 1);
  if PrimitiveObjectUnits then
    PrimitiveScale := TGpPointF.Create(ASpace.ObjectBounds.Width, ASpace.ObjectBounds.Height);
  Graph.FillPaint := PaintColor(ABox.Style, 'fill', 'fill-opacity');
  Graph.StrokePaint := PaintColor(ABox.Style, 'stroke', 'stroke-opacity');
  Media := TGpCss.DefaultMediaContext;
  Media.Width := ABox.SvgMediaSize.X;
  Media.Height := ABox.SvgMediaSize.Y;
  for var I := 0 to AFilter.ChildCount - 1 do
  begin
    if not (AFilter.Child[I] is TGpElement) then
      Continue;
    var Node := TGpElement(AFilter.Child[I]);
    if Node.NamespaceURI <> AFilter.NamespaceURI then
      Continue;
    for var Kind := Low(TGpSvgFilterKind) to High(TGpSvgFilterKind) do
      if SameText(Node.LocalName, PrimitiveTags[Kind]) then
      begin
        ReadPrimitive(Node, Kind);
        Break;
      end;
    if Length(Graph.Primitives) >= 64 then
      Break;
  end;
  AGraph := Graph;
  Result := Length(Graph.Primitives) > 0;
end;

end.
