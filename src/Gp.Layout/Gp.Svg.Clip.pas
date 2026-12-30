{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

unit Gp.Svg.Clip;

{$ALIGN 8}
{$MINENUMSIZE 4}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}

interface

uses
  Gp.Types, Gp.Dom, Gp.Layout;

type
  TGpSvgEffectSpace = record
    ToLayout: TGpMatrix;
    Viewport, ObjectBounds: TGpRectF;
    class function ForBox(const ABox: TGpBox): TGpSvgEffectSpace; static;
    function UnitMap(AObjectUnits: Boolean): TGpMatrix;
    function DefaultRegion(AObjectUnits: Boolean): TGpRectF;
    function Region(const ABox: TGpBox; const AElement: TGpElement; AObjectUnits: Boolean;
      const ADefault: TGpRectF): TGpRectF;
  end;

  IGpSvgClipPath = interface
    function Bounds: TGpRectF;
    function Contains(const APoint: TGpPointF): Boolean;
  end;

  TGpSvgClipping = class sealed
  public
    class function Resource(const AElement: TGpElement; const AValue, ATag: string): TGpElement; static;
    class function Resolve(const ABox: TGpBox): IGpSvgClipPath; static;
  end;

implementation

uses
  System.SysUtils, System.Math, System.StrUtils, Gp.Svg.Geometry, Gp.Svg.BoxGeometry;

const
  SvgNamespace = 'http://www.w3.org/2000/svg';

type
  TGpSvgClipNode = class(TInterfacedObject, IGpSvgClipPath)
  private
    FBounds: TGpRectF;
    FPoints: TArray<TGpPointF>;
    FContours: TArray<Integer>;
    FChildren: TArray<IGpSvgClipPath>;
    FClip: IGpSvgClipPath;
    FViewport: TGpSvgViewportClip;
    FEvenOdd: Boolean;
  public
    function Bounds: TGpRectF;
    function Contains(const APoint: TGpPointF): Boolean;
  end;

function TGpSvgClipNode.Bounds: TGpRectF;
begin
  Result := FBounds;
end;

function TGpSvgClipNode.Contains(const APoint: TGpPointF): Boolean;
begin
  if not FBounds.ContainsPoint(APoint) or
    ((FViewport.Axes <> []) and not FViewport.Contains(APoint)) or
    ((FClip <> nil) and not FClip.Contains(APoint)) then
    Exit(False);
  if (Length(FContours) > 0) and TGpSvgGeometry.SvgContainsPoint(FPoints, FContours, APoint, FEvenOdd) then
    Exit(True);
  for var Child in FChildren do
    if Child.Contains(APoint) then
      Exit(True);
  Result := False;
end;

class function TGpSvgEffectSpace.ForBox(const ABox: TGpBox): TGpSvgEffectSpace;
var
  ToUser: TGpMatrix;
  Left, Right, Top, Bottom: Double;
  Found: Boolean;

  procedure Walk(const AChild: TGpBox);
  begin
    if (AChild.Kind = gpBoxNone) or AChild.IsSvgMarkerTemplate or AChild.IsSvgMarkerInstance then
      Exit;
    for var World in AChild.SvgPoints do
    begin
      var P := ToUser.TransformPoint(World);
      if not Found then
      begin
        Left := P.X;
        Right := P.X;
        Top := P.Y;
        Bottom := P.Y;
        Found := True;
      end
      else
      begin
        Left := Min(Left, P.X);
        Right := Max(Right, P.X);
        Top := Min(Top, P.Y);
        Bottom := Max(Bottom, P.Y);
      end;
    end;
    if (AChild.Element <> nil) and MatchText(AChild.Element.LocalName, ['image', 'foreignObject']) then
      Exit;
    for var I := 0 to AChild.ChildCount - 1 do
      Walk(AChild.Child(I));
  end;

begin
  Result := Default(TGpSvgEffectSpace);
  Result.ToLayout := ABox.SvgMatrix;
  Result.Viewport := ABox.SvgViewport;
  if Length(ABox.SvgPoints) > 0 then
    Result.ObjectBounds := ABox.SvgLocalBounds
  else if Result.ToLayout.TryInverse(ToUser) then
  begin
    Found := False;
    Walk(ABox);
    if Found then
      Result.ObjectBounds := TGpRectF.Create(Left, Top, Right - Left, Bottom - Top);
  end;
end;

function TGpSvgEffectSpace.UnitMap(AObjectUnits: Boolean): TGpMatrix;
begin
  Result := TGpMatrix.Identity;
  if AObjectUnits then
    Result := TGpMatrix.Translation(ObjectBounds.Left, ObjectBounds.Top) *
      TGpMatrix.Scaling(ObjectBounds.Width, ObjectBounds.Height);
end;

function TGpSvgEffectSpace.DefaultRegion(AObjectUnits: Boolean): TGpRectF;
begin
  if AObjectUnits then
    Exit(TGpRectF.Create(-0.1, -0.1, 1.2, 1.2));
  Result := Viewport.Inflate(Viewport.Width * 0.1, Viewport.Height * 0.1);
end;

function TGpSvgEffectSpace.Region(const ABox: TGpBox; const AElement: TGpElement; AObjectUnits: Boolean;
  const ADefault: TGpRectF): TGpRectF;
var
  Basis: TGpRectF;

  function LengthOf(const AName: string; AFallback, AExtent, AOrigin: Double): Double;
  begin
    var Value: string;
    if not AElement.GetAttribute(AName, Value) then
      Exit(AFallback);
    Value := Trim(Value);
    if Value.EndsWith('%') then
      Exit(AOrigin + TGpSvgBoxGeometry.SvgLength(ABox, Value, AFallback - AOrigin, AExtent));
    Result := TGpSvgBoxGeometry.SvgLength(ABox, Value, AFallback, AExtent);
  end;

begin
  Basis := Viewport;
  if AObjectUnits then
    Basis := TGpRectF.Create(0, 0, 1, 1);
  Result := TGpRectF.Create(LengthOf('x', ADefault.Left, Basis.Width, Basis.Left),
    LengthOf('y', ADefault.Top, Basis.Height, Basis.Top), LengthOf('width', ADefault.Width, Basis.Width, 0),
    LengthOf('height', ADefault.Height, Basis.Height, 0));
  if not Result.IsEmpty then
    Result := Result.TransformBounds(UnitMap(AObjectUnits));
end;

class function TGpSvgClipping.Resource(const AElement: TGpElement; const AValue, ATag: string): TGpElement;
begin
  Result := nil;
  if (AElement = nil) or (AElement.NamespaceURI <> SvgNamespace) then
    Exit;
  var Text := Trim(AValue);
  if not SameText(Copy(Text, 1, 4), 'url(') then
    Exit;
  var Close := LastDelimiter(')', Text);
  if (Close <= 5) or (Close <> Length(Text)) then
    Exit;
  var Ref := Trim(Copy(Text, 5, Close - 5));
  if (Length(Ref) >= 2) and CharInSet(Ref[1], ['"', '''']) then
    Ref := Ref.DeQuotedString(Ref[1]);
  var Target := GpSvgReference(AElement, Ref);
  if (Target <> nil) and (Target.NamespaceURI = SvgNamespace) and SameText(Target.LocalName, ATag) then
    Result := Target;
end;

function ResolveClip(const ABox: TGpBox; const AChain: TArray<TGpElement>): IGpSvgClipPath; forward;

function ClipNode(const ABox: TGpBox; const AChain: TArray<TGpElement>; ARoot: Boolean): IGpSvgClipPath;
begin
  Result := nil;
  if (ABox.Kind = gpBoxNone) or ABox.IsSvgMarkerInstance or ABox.IsSvgMarkerTemplate then
    Exit;
  var Tag := TGpSvgGeometry.ElemTagLower(ABox.Element);
  if not ARoot and not (ABox.IsSvgTextRun or ABox.SvgUseViewport or
    MatchText(Tag, ['rect', 'circle', 'ellipse', 'line', 'path', 'polygon', 'polyline',
      'use', 'text', 'tspan', 'textpath', 'g', 'a', 'switch', 'svg'])) then
    Exit;
  var Node := TGpSvgClipNode.Create;
  Result := Node;
  if ABox.SvgUseViewport or IsSvgViewportElement(ABox.Element) then
    Node.FViewport := ABox.SvgClip;
  if (Length(ABox.SvgContours) > 0) and SameText(ABox.Style.GetPropertyValue('visibility'), 'visible') then
  begin
    Node.FPoints := ABox.SvgPoints;
    Node.FContours := ABox.SvgContours;
    Node.FEvenOdd := SameText(ABox.Style.GetPropertyValue('clip-rule'), 'evenodd');
    Node.FBounds := TGpSvgGeometry.BoundsOf(Node.FPoints);
  end;
  for var I := 0 to ABox.ChildCount - 1 do
  begin
    var Child := ClipNode(ABox.Child(I), AChain, False);
    if Child = nil then
      Continue;
    Node.FChildren := Node.FChildren + [Child];
    Node.FBounds := Node.FBounds.Union(Child.Bounds);
  end;
  if not ABox.IsSvgTextRun then
  begin
    Node.FClip := ResolveClip(ABox, AChain);
    if Node.FClip <> nil then
      Node.FBounds := Node.FBounds.Intersect(Node.FClip.Bounds);
  end;
end;

function ResolveClip(const ABox: TGpBox; const AChain: TArray<TGpElement>): IGpSvgClipPath;
begin
  Result := nil;
  var Definition := TGpSvgClipping.Resource(ABox.Element, ABox.Style.GetPropertyValue('clip-path'), 'clipPath');
  if Definition = nil then
    Exit;
  if Length(AChain) >= 16 then
    Exit(TGpSvgClipNode.Create);
  for var Seen in AChain do
    if Seen = Definition then
      Exit(TGpSvgClipNode.Create);
  var Space := TGpSvgEffectSpace.ForBox(ABox);
  var ObjectUnits := SameText(Definition.GetAttributeOrDefault('clipPathUnits', ''), 'objectBoundingBox');
  if ObjectUnits and Space.ObjectBounds.IsEmpty then
    Exit(TGpSvgClipNode.Create);
  var Basis := Space.Viewport;
  if ObjectUnits then
    Basis := TGpRectF.Create(0, 0, 1, 1);
  var Content := TGpLayout.BuildSvgResourceContent(ABox, Definition, Basis,
    Space.ToLayout * Space.UnitMap(ObjectUnits));
  try
    Result := ClipNode(Content, AChain + [Definition], True);
    if Result = nil then
      Result := TGpSvgClipNode.Create;
  finally
    Content.Free;
  end;
end;

class function TGpSvgClipping.Resolve(const ABox: TGpBox): IGpSvgClipPath;
begin
  Result := ResolveClip(ABox, nil);
end;

end.
