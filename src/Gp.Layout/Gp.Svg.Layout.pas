{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

unit Gp.Svg.Layout;

{$ALIGN 8}
{$MINENUMSIZE 4}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

interface

uses
  Gp.Types, Gp.Layout;

type
  PSvgTransformBounds = ^TGpLayoutRect;

  TGpSvgLayoutHost = record
    LayoutForeignObject: procedure(const ABox: TGpBox; const ARegion: TGpLayoutRect);
    MoveBox: procedure(const ABox: TGpBox; const AX, AY: Double);
    IntrinsicImageSize: function(const ABox: TGpBox; out AW, AH: Double): Boolean;
  end;

  TGpSvgViewportLayout = class sealed
  public
    class procedure Run(const AHost: TGpSvgLayoutHost;
      const ABox: TGpBox; const AContentX, AContentY, AContentW, ADefiniteH: Double;
      const AParentMatrix: TGpMatrix; const ANested: Boolean = False;
      const AScrollX: Double = 0; const AScrollY: Double = 0;
      const ATransformBounds: PSvgTransformBounds = nil; const AResourceBasis: PSvgTransformBounds = nil); static;
  end;

implementation

uses
  System.SysUtils, System.Math, System.Generics.Collections, Gp.Dom,
  Gp.Svg.Geometry, Gp.Svg.BoxGeometry, Gp.Svg.Text;

type
  TGpSvgViewportPass = record
  private
    FHost: TGpSvgLayoutHost;
    // Nested viewports and marker instances share the outer layout's budget.
    FMarkerBudget: PInteger;
    FReference: TGpLayoutRect;
    FContentOrigin: TGpPointF;
    procedure PlaceMarker(const Owner, Template: TGpBox; const P: TGpPointF; Angle, StrokeWidth: Double);
    class function MarkerAngle(const Vertices: TArray<TGpSvgVertex>; Index: Integer): Double; static;
    procedure MoveSubtree(const Box: TGpBox; const By: TGpPointF);
    class function SubtreeBounds(const Box: TGpBox; const ToLocal: TGpMatrix;
      IncludeStroke: Boolean; out R: TGpLayoutRect): Boolean; static;
    procedure Place(const ABox: TGpBox; const AContentX, AContentY, AContentW, ADefiniteH: Double;
      const AParentMatrix: TGpMatrix; const ANested: Boolean; const AScrollX, AScrollY: Double;
      const ATransformBounds, AResourceBasis: PSvgTransformBounds; const AImageAspectRatio: PString);
    class procedure LayoutViewport(const AHost: TGpSvgLayoutHost; const ABox: TGpBox;
      const AContentX, AContentY, AContentW, ADefiniteH: Double; const AParentMatrix: TGpMatrix;
      const ANested: Boolean; const AScrollX, AScrollY: Double; AMarkerBudget: PInteger;
      const ATransformBounds: PSvgTransformBounds = nil; const AResourceBasis: PSvgTransformBounds = nil;
      const AImageAspectRatio: PString = nil); static;
    procedure WalkShape(const AB: TGpBox; const AAccum: TGpMatrix);
  end;

class procedure TGpSvgViewportLayout.Run(const AHost: TGpSvgLayoutHost;
  const ABox: TGpBox; const AContentX, AContentY, AContentW, ADefiniteH: Double;
  const AParentMatrix: TGpMatrix; const ANested: Boolean;
  const AScrollX, AScrollY: Double; const ATransformBounds, AResourceBasis: PSvgTransformBounds);
begin
  var MarkerBudget := 4096;
  TGpSvgViewportPass.LayoutViewport(AHost, ABox, AContentX, AContentY, AContentW, ADefiniteH,
    AParentMatrix, ANested, AScrollX, AScrollY, @MarkerBudget, ATransformBounds, AResourceBasis);
end;

class procedure TGpSvgViewportPass.LayoutViewport(const AHost: TGpSvgLayoutHost; const ABox: TGpBox;
  const AContentX, AContentY, AContentW, ADefiniteH: Double; const AParentMatrix: TGpMatrix;
  const ANested: Boolean; const AScrollX, AScrollY: Double; AMarkerBudget: PInteger;
  const ATransformBounds, AResourceBasis: PSvgTransformBounds; const AImageAspectRatio: PString);
begin
  var Pass: TGpSvgViewportPass;
  Pass.FHost := AHost;
  Pass.FMarkerBudget := AMarkerBudget;
  Pass.Place(ABox, AContentX, AContentY, AContentW, ADefiniteH, AParentMatrix, ANested,
    AScrollX, AScrollY, ATransformBounds, AResourceBasis, AImageAspectRatio);
end;

procedure TGpSvgViewportPass.PlaceMarker(const Owner, Template: TGpBox; const P: TGpPointF; Angle, StrokeWidth: Double);
begin
  if (Template = nil) or (FMarkerBudget^ = 0) then
    Exit;
  var El := Template.Element;
  var W := TGpSvgBoxGeometry.SvgLength(Template, El.GetAttributeOrDefault('markerWidth', '3'), 3, FReference.Width);
  var H := TGpSvgBoxGeometry.SvgLength(Template, El.GetAttributeOrDefault('markerHeight', '3'), 3, FReference.Height);
  if (W <= 0) or (H <= 0) then
    Exit;
  var Scale := StrokeWidth;
  if SameText(El.GetAttributeOrDefault('markerUnits', ''), 'userSpaceOnUse') then
    Scale := 1;
  if Scale <= 0 then
    Exit;
  var Orient := LowerCase(Trim(El.GetAttributeOrDefault('orient', '0')));
  if Orient = 'auto-start-reverse' then
  begin
    if Template.SvgMarkerSlot = 1 then
      Angle := Angle + Pi;
  end
  else if Orient <> 'auto' then
    Angle := TGpSvgGeometry.SvgAngle(Orient);

  var R: TGpLayoutRect;
  var Map := TGpMatrix.Identity;
  if TGpSvgGeometry.SvgViewBox(El, R) then
  begin
    if (R.Width = 0) or (R.Height = 0) then
      Exit;
    Map := TGpSvgGeometry.SvgViewBoxMapping(El.GetAttributeOrDefault('preserveAspectRatio', ''), R, W, H);
  end
  else
    R := TGpLayoutRect.Create(0, 0, W, H);
  var X := El.GetAttributeOrDefault('refX', '0');
  var Y := El.GetAttributeOrDefault('refY', '0');
  var Ref := TGpPointF.Create(TGpSvgBoxGeometry.SvgLength(Template, X, 0, R.Width),
    TGpSvgBoxGeometry.SvgLength(Template, Y, 0, R.Height));
  if SameText(X, 'left') then Ref.X := R.Left
  else if SameText(X, 'center') then Ref.X := R.Left + R.Width / 2
  else if SameText(X, 'right') then Ref.X := R.Right
  else if X.EndsWith('%') then Ref.X := Ref.X + R.Left;
  if SameText(Y, 'top') then Ref.Y := R.Top
  else if SameText(Y, 'center') then Ref.Y := R.Top + R.Height / 2
  else if SameText(Y, 'bottom') then Ref.Y := R.Bottom
  else if Y.EndsWith('%') then Ref.Y := Ref.Y + R.Top;
  Ref := Map.TransformPoint(Ref);

  Dec(FMarkerBudget^);
  var Instance := Template.CloneSvgMarker;
  Instance.SvgMarkerSlot := -1;
  Owner.AttachSvgMarker(Instance);
  var M := Owner.SvgMatrix * TGpMatrix.Translation(P.X, P.Y) * TGpMatrix.Rotation(Angle) *
    TGpMatrix.Scaling(Scale, Scale) * TGpMatrix.Translation(-Ref.X, -Ref.Y);
  LayoutViewport(FHost, Instance, 0, 0, W, H, M, True, 0, 0, FMarkerBudget);
  Instance.SetSvgLayoutRect(Instance.SvgClipRect);
end;

class function TGpSvgViewportPass.MarkerAngle(const Vertices: TArray<TGpSvgVertex>; Index: Integer): Double;
begin
  var InDir := Vertices[Index].Incoming;
  var OutDir := Vertices[Index].Outgoing;
  var Zero := Default(TGpPointF);
  var I := Index;
  while (InDir = Zero) and (I > 0) and not Vertices[I].Move do
  begin
    Dec(I);
    InDir := Vertices[I].Incoming;
  end;
  I := Index;
  while (OutDir = Zero) and (I < High(Vertices)) and not Vertices[I + 1].Move do
  begin
    Inc(I);
    OutDir := Vertices[I].Outgoing;
  end;
  if InDir = Zero then Exit(ArcTan2(OutDir.Y, OutDir.X));
  if OutDir = Zero then Exit(ArcTan2(InDir.Y, InDir.X));
  var A := ArcTan2(InDir.Y, InDir.X);
  var Delta := ArcTan2(OutDir.Y, OutDir.X) - A;
  if Delta > Pi then Delta := Delta - 2 * Pi
  else if Delta < -Pi then Delta := Delta + 2 * Pi;
  Result := A + Delta / 2;
end;

procedure TGpSvgViewportPass.MoveSubtree(const Box: TGpBox; const By: TGpPointF);
begin
  if Box.IsSvgMarkerTemplate then
    Exit;
  FHost.MoveBox(Box, By.X, By.Y);
  for var I := 0 to Box.ChildCount - 1 do
    MoveSubtree(Box.Child(I), By);
end;

class function TGpSvgViewportPass.SubtreeBounds(const Box: TGpBox; const ToLocal: TGpMatrix;
  IncludeStroke: Boolean; out R: TGpLayoutRect): Boolean;
var
  Left, Right, Top, Bottom: Double;
  Found: Boolean;
  procedure Add(const P: TGpPointF);
  begin
    if not Found then
    begin
      Found := True;
      Left := P.X;
      Right := P.X;
      Top := P.Y;
      Bottom := P.Y;
      Exit;
    end;
    Left := Min(Left, P.X);
    Right := Max(Right, P.X);
    Top := Min(Top, P.Y);
    Bottom := Max(Bottom, P.Y);
  end;
  procedure Walk(const B: TGpBox);
  begin
    if B.IsSvgMarkerTemplate or B.IsSvgMarkerInstance then
      Exit;
    for var P in B.SvgPoints do
      Add(ToLocal.TransformPoint(P));
    if IncludeStroke and not SameText(B.Style.GetPropertyValue('stroke'), 'none') then
      for var P in B.SvgStrokePoints do
        Add(ToLocal.TransformPoint(P));
    for var I := 0 to B.ChildCount - 1 do
      Walk(B.Child(I));
  end;
begin
  Found := False;
  Walk(Box);
  if Found then
    R := TGpLayoutRect.Create(Left, Top, Right - Left, Bottom - Top);
  Result := Found;
end;

procedure TGpSvgViewportPass.WalkShape(const AB: TGpBox; const AAccum: TGpMatrix);
var
  Tag: string;
  M: TGpMatrix;
  LocalPts, WorldPts: TArray<TGpPointF>;
  I: Integer;
  X, Y, Wd, Ht, CXv, CYv, RX, RY: Double;
  DStr: string;
  Closed: TArray<Boolean>;
  Reference: TGpLayoutRect;
  ShapeClosed: Boolean;
  Markers: array[1..3] of TGpBox;
  Vertices: TArray<TGpSvgVertex>;
  LocalReference, IncludeStroke: Boolean;

  procedure AddLocal(const AX, AY: Double);
  begin
    SetLength(LocalPts, Length(LocalPts) + 1);
    LocalPts[High(LocalPts)] := TGpPointF.Create(AX, AY);
  end;

  procedure AddEllipseArc(const ACX, ACY, ARX, ARY: Double; const StartStep, EndStep: Integer);
  begin
    LocalPts := LocalPts + TGpSvgGeometry.SvgEllipseArc(M, TGpPointF.Create(ACX, ACY),
      TGpPointF.Create(ARX, 0), TGpPointF.Create(0, ARY), StartStep * Pi / 32,
      (EndStep - StartStep) * Pi / 32);
  end;

  function LengthAttr(const Name: string; ADefault: Double; Axis: Char): Double;
  begin
    var Basis := FReference.Width;
    if Axis = 'y' then
      Basis := FReference.Height
    else if Axis = 'r' then
      Basis := Hypot(FReference.Width, FReference.Height) / Sqrt(2);
    var Text := AB.Style.GetPropertyValue(Name);
    if Text = '' then
      Text := AB.Element.GetAttributeOrDefault(Name, '');
    Result := TGpSvgBoxGeometry.SvgLength(AB, Text, ADefault, Basis);
  end;

  function InstanceLength(const Name: string; Fallback, Basis: Double): Double;
  begin
    if not AB.SvgUseViewport then
      Exit(Fallback);
    var Owner := AB.ParentBox;
    Result := TGpSvgBoxGeometry.SvgLength(Owner, Owner.Style.GetPropertyValue(Name), Fallback, Basis);
  end;

begin
  if AB.IsSvgMarkerTemplate then
    Exit;
  AB.SvgGeometry^.Points := nil;
  AB.SvgGeometry^.Contours := nil;
  AB.SvgGeometry^.StrokePoints := nil;
  AB.SvgGeometry^.StrokeContours := nil;
  AB.SvgGeometry^.HitBounds := Default(TGpLayoutRect);
  AB.SetSvgLayoutRect(TGpLayoutRect.Create(FContentOrigin.X, FContentOrigin.Y, 0, 0));
  Tag := TGpSvgGeometry.ElemTagLower(AB.Element);
  if (AB.Element = nil) or (AB.Kind = gpBoxNone) then
    Exit;
  if (Tag = 'svg') or AB.SvgUseViewport then
  begin
    X := LengthAttr('x', 0, 'x');
    Y := LengthAttr('y', 0, 'y');
    LayoutViewport(FHost, AB, X, Y,
      Max(0, InstanceLength('width', LengthAttr('width', FReference.Width, 'x'), FReference.Width)),
      Max(0, InstanceLength('height', LengthAttr('height', FReference.Height, 'y'), FReference.Height)), AAccum, True,
      0, 0, FMarkerBudget);
    AB.SetSvgLayoutRect(AB.SvgGeometry^.ClipRect);
    Exit;
  end;
  if (Tag = 'defs') or (Tag = 'symbol') or (Tag = 'mask') or (Tag = 'clippath') or
    (Tag = 'filter') or (Tag = 'pattern') or (Tag = 'marker') then
    Exit;
  for var Slot := Low(Markers) to High(Markers) do
    Markers[Slot] := nil;
  var HasMarkers := False;
  for var Index := AB.ChildCount - 1 downto 0 do
  begin
    var Child := AB.Child(Index);
    if Child.IsSvgMarkerInstance then
    begin
      AB.ReleaseSvgMarker(Child);
    end
    else if Child.IsSvgMarkerTemplate then
    begin
      Markers[Child.SvgMarkerSlot] := Child;
      HasMarkers := True;
    end;
  end;
  Reference := FReference;
  M := AAccum * TGpSvgBoxGeometry.SvgElementTransform(AB, Reference);
  AB.SvgGeometry^.Viewport := Reference;
  AB.SvgGeometry^.Matrix := M;
  LocalReference := TGpSvgBoxGeometry.SvgBoxReference(AB, IncludeStroke);
  if Tag = 'text' then
  begin
    TGpSvgTextLayout.LayoutSvgText(AB, M, Reference);
    var ToLocal: TGpMatrix;
    if LocalReference and M.TryInverse(ToLocal) and SubtreeBounds(AB, ToLocal, IncludeStroke, AB.SvgGeometry^.LocalBounds) then
    begin
      var Actual := AAccum * TGpSvgBoxGeometry.SvgElementTransform(AB, AB.SvgGeometry^.LocalBounds);
      MoveSubtree(AB, TGpPointF.Create(Actual.E - M.E, Actual.F - M.F));
    end;
    Exit;
  end;
  ShapeClosed := False;
  LocalPts := nil;
  if AB.Element <> nil then
  begin
    if Tag = 'use' then
    begin
      M := M * TGpMatrix.Translation(LengthAttr('x', 0, 'x'), LengthAttr('y', 0, 'y'));
      AB.SvgGeometry^.Matrix := M;
    end;
    if (Tag = 'rect') or (Tag = 'image') or (Tag = 'foreignobject') then
    begin
      X := LengthAttr('x', 0, 'x');
      Y := LengthAttr('y', 0, 'y');
      Wd := LengthAttr('width', 0, 'x');
      Ht := LengthAttr('height', 0, 'y');
      if Tag = 'image' then
      begin
        Wd := LengthAttr('width', -1, 'x');
        Ht := LengthAttr('height', -1, 'y');
        var IW, IH: Double;
        if AB.ChildCount > 0 then
        begin
          var Source := AB.Child(0);
          IW := TGpSvgBoxGeometry.SvgLength(Source, Source.Style.GetPropertyValue('width'), TGpSvgBoxGeometry.SvgAutoWidth(Source, -1), -1);
          var Ratio := TGpSvgBoxGeometry.SvgIntrinsicRatio(Source);
          IH := 150;
          if Ratio > 0 then
            IH := IW / Ratio;
          IH := TGpSvgBoxGeometry.SvgLength(Source, Source.Style.GetPropertyValue('height'), IH, -1);
        end
        else if not FHost.IntrinsicImageSize(AB, IW, IH) then
        begin
          IW := 0;
          IH := 0;
        end;
        if (Wd < 0) and (Ht < 0) then
        begin
          Wd := IW;
          Ht := IH;
        end
        else if (IW > 0) and (IH > 0) then
        begin
          if Wd < 0 then Wd := Ht * IW / IH;
          if Ht < 0 then Ht := Wd * IH / IW;
        end;
      end;
      RX := 0;
      RY := 0;
      if Tag = 'rect' then
      begin
        RX := LengthAttr('rx', -1, 'x');
        RY := LengthAttr('ry', -1, 'y');
      end;
      LocalPts := TGpSvgGeometry.SvgRectOutline(M, X, Y, Wd, Ht, RX, RY);
      ShapeClosed := Length(LocalPts) > 0;
    end
    else if (Tag = 'circle') or (Tag = 'ellipse') then
    begin
      CXv := LengthAttr('cx', 0, 'x');
      CYv := LengthAttr('cy', 0, 'y');
      if Tag = 'circle' then
      begin
        RX := LengthAttr('r', 0, 'r');
        RY := RX;
      end
      else
      begin
        RX := LengthAttr('rx', -1, 'x');
        RY := LengthAttr('ry', -1, 'y');
        if RX < 0 then RX := Max(0, RY);
        if RY < 0 then RY := RX;
      end;
      if (RX > 0) and (RY > 0) then
      begin
        AddEllipseArc(CXv, CYv, RX, RY, 0, 64);
        LocalPts[High(LocalPts)] := LocalPts[0];
        ShapeClosed := True;
      end;
    end
    else if Tag = 'line' then
    begin
      AddLocal(LengthAttr('x1', 0, 'x'), LengthAttr('y1', 0, 'y'));
      AddLocal(LengthAttr('x2', 0, 'x'), LengthAttr('y2', 0, 'y'));
    end
    else if (Tag = 'polyline') or (Tag = 'polygon') then
    begin
      LocalPts := TGpSvgGeometry.SvgPolygonOutline(AB.Element.GetAttributeOrDefault('points', ''), Tag = 'polygon');
      ShapeClosed := (Tag = 'polygon') and (Length(LocalPts) > 1);
    end
    else if Tag = 'path' then
    begin
      DStr := TGpSvgGeometry.SvgPathData(AB.Style.GetPropertyValue('d'));
      var PathVertices: TList<TGpSvgVertex> := nil;
      if HasMarkers then
        PathVertices := TList<TGpSvgVertex>.Create;
      try
        TGpSvgGeometry.AppendSvgSampledPath(DStr, M, LocalPts, AB.SvgGeometry^.Contours, Closed, PathVertices);
        if PathVertices <> nil then
          Vertices := PathVertices.ToArray;
      finally
        PathVertices.Free;
      end;
    end;
  end;
  if Length(LocalPts) > 0 then
  begin
    if Length(AB.SvgGeometry^.Contours) = 0 then
    begin
      AB.SvgGeometry^.Contours := [0];
      Closed := [ShapeClosed];
    end;
    AB.SvgGeometry^.Viewport := Reference;
    AB.SvgGeometry^.LocalBounds := TGpSvgGeometry.BoundsOf(LocalPts);
    if LocalReference then
      M := AAccum * TGpSvgBoxGeometry.SvgElementTransform(AB, AB.SvgGeometry^.LocalBounds);
    AB.SvgGeometry^.Matrix := M;
    SetLength(WorldPts, Length(LocalPts));
    for I := 0 to High(LocalPts) do
      WorldPts[I] := M.TransformPoint(LocalPts[I]);
    AB.SvgGeometry^.Points := WorldPts;
    AB.SetSvgLayoutRect(TGpSvgGeometry.BoundsOf(WorldPts));
    if (Tag = 'foreignobject') or (Tag = 'image') then
    begin
      AB.SvgGeometry^.HitBounds := AB.Rect;
      if Tag = 'foreignobject' then
      begin
        if (AB.ChildCount > 0) and M.TryInverse(AB.SvgGeometry^.Clip.ToLocal) then
        begin
          AB.SvgGeometry^.Clip.Rect := AB.SvgGeometry^.LocalBounds;
          AB.SvgGeometry^.Clip.Axes := [gpScrollHorizontal, gpScrollVertical];
          var Region := AB.SvgGeometry^.LocalBounds;
          FHost.LayoutForeignObject(AB.Child(0), Region);
        end;
      end
      else if AB.ChildCount > 0 then
      begin
        var Region := AB.SvgGeometry^.LocalBounds;
        var Source := AB.Child(0);
        var AspectRatio := AB.Element.GetAttributeOrDefault('preserveAspectRatio', '');
        if LowerCase(Trim(AspectRatio)).StartsWith('defer ') then
          AspectRatio := Source.Element.GetAttributeOrDefault('preserveAspectRatio',
            Trim(Copy(Trim(AspectRatio), 7, MaxInt)));
        LayoutViewport(FHost, Source, 0, 0, Region.Width, Region.Height,
          M * TGpMatrix.Translation(Region.Left, Region.Top), True, 0, 0, FMarkerBudget,
          nil, nil, @AspectRatio);
        Source.SetSvgLayoutRect(Source.SvgGeometry^.ClipRect);
      end;
      Exit;
    end;
    var Basis := Hypot(FReference.Width, FReference.Height) / Sqrt(2);
    var StrokeWidth := TGpSvgBoxGeometry.SvgLength(AB, AB.Style.GetPropertyValue('stroke-width'), 1, Basis);
    TGpSvgBoxGeometry.BuildSvgStroke(AB, LocalPts, Closed, StrokeWidth, Basis);
    var ToLocal: TGpMatrix;
    var StrokeBox: TGpLayoutRect;
    if IncludeStroke and M.TryInverse(ToLocal) and SubtreeBounds(AB, ToLocal, True, StrokeBox) then
    begin
      var Actual := AAccum * TGpSvgBoxGeometry.SvgElementTransform(AB, StrokeBox);
      FHost.MoveBox(AB, Actual.E - M.E, Actual.F - M.F);
      M := Actual;
    end;
    AB.SvgGeometry^.HitBounds := AB.Rect;
    if HasMarkers then
    begin
      if (Tag <> 'path') and (Length(LocalPts) > 1) then
      begin
        SetLength(Vertices, Length(LocalPts));
        for var Index := 0 to High(LocalPts) do
        begin
          Vertices[Index].Point := LocalPts[Index];
          Vertices[Index].Move := Index = 0;
          if Index > 0 then
            Vertices[Index].Incoming := LocalPts[Index] - LocalPts[Index - 1];
          if Index < High(LocalPts) then
            Vertices[Index].Outgoing := LocalPts[Index + 1] - LocalPts[Index];
        end;
      end;
      for var Index := 0 to High(Vertices) do
      begin
        if Vertices[Index].Move and ((Index = High(Vertices)) or Vertices[Index + 1].Move) then
          Continue;
        var Slot := 2;
        if Index = 0 then Slot := 1
        else if Index = High(Vertices) then Slot := 3;
        if FMarkerBudget^ = 0 then
          Break;
        PlaceMarker(AB, Markers[Slot], Vertices[Index].Point, MarkerAngle(Vertices, Index), StrokeWidth);
      end;
    end;
  end;
  for I := 0 to AB.ChildCount - 1 do
    if not AB.Child(I).IsSvgMarkerInstance then
      WalkShape(AB.Child(I), M);
  if (Tag = 'g') or (Tag = 'a') or (Tag = 'switch') or (Tag = 'use') then
  begin
    if LocalReference then
    begin
      var ToLocal: TGpMatrix;
      var GroupTransform := AAccum * TGpSvgBoxGeometry.SvgElementTransform(AB, Reference);
      if GroupTransform.TryInverse(ToLocal) and SubtreeBounds(AB, ToLocal, IncludeStroke, AB.SvgGeometry^.LocalBounds) then
      begin
        var Actual := AAccum * TGpSvgBoxGeometry.SvgElementTransform(AB, AB.SvgGeometry^.LocalBounds);
        MoveSubtree(AB, TGpPointF.Create(Actual.E - GroupTransform.E, Actual.F - GroupTransform.F));
      end;
    end;
    if SameText(AB.Style.GetPropertyValue('pointer-events'), 'bounding-box') then
      SubtreeBounds(AB, TGpMatrix.Identity, False, AB.SvgGeometry^.HitBounds);
  end;
end;

procedure TGpSvgViewportPass.Place(const ABox: TGpBox;
  const AContentX, AContentY, AContentW, ADefiniteH: Double; const AParentMatrix: TGpMatrix;
  const ANested: Boolean; const AScrollX, AScrollY: Double;
  const ATransformBounds, AResourceBasis: PSvgTransformBounds; const AImageAspectRatio: PString);
var
  ViewBox: array[0..3] of Double;
  HasVB: Boolean;
  VBW, VBH, ContentH: Double;
  El: TGpElement;
  RootMatrix, TransformMatrix: TGpMatrix;
begin
  El := ABox.Element;
  ViewBox[0] := 0;
  ViewBox[1] := 0;
  ViewBox[2] := AContentW;
  ViewBox[3] := Max(ADefiniteH, 0);
  HasVB := False;
  if AResourceBasis <> nil then
  begin
    ViewBox[0] := AResourceBasis^.Left;
    ViewBox[1] := AResourceBasis^.Top;
    ViewBox[2] := AResourceBasis^.Width;
    ViewBox[3] := AResourceBasis^.Height;
  end
  else if El <> nil then
  begin
    var R: TGpLayoutRect;
    HasVB := TGpSvgGeometry.SvgViewBox(El, R);
    if HasVB then
    begin
      ViewBox[0] := R.Left;
      ViewBox[1] := R.Top;
      ViewBox[2] := R.Width;
      ViewBox[3] := R.Height;
    end;
  end;
  VBW := ViewBox[2];
  VBH := ViewBox[3];
  if not HasVB and (AResourceBasis = nil) then
  begin
    VBW := AContentW;
    VBH := ADefiniteH;
  end;
  if VBW <= 0 then
    VBW := 1;
  if VBH <= 0 then
    VBH := VBW;
  FReference := TGpLayoutRect.Create(ViewBox[0], ViewBox[1], VBW, VBH);
  FContentOrigin := TGpPointF.Create(AContentX, AContentY);
  ContentH := ADefiniteH;
  if ContentH < 0 then
    ContentH := VBH;
  var Reference := TGpLayoutRect.Create(0, 0, AContentW, ContentH);
  if ANested then
    Reference := TGpLayoutRect.Create(AContentX, AContentY, AContentW, ContentH)
  else if ATransformBounds <> nil then
    Reference := ATransformBounds^;
  if AResourceBasis <> nil then
    Reference := AResourceBasis^;
  TransformMatrix := AParentMatrix * TGpSvgBoxGeometry.SvgElementTransform(ABox, Reference);
  ABox.SvgGeometry^.OuterViewport := not ANested;
  ABox.SvgGeometry^.BoxTransform := TGpMatrix.Identity;
  if not ANested then
  begin
    TransformMatrix := TGpMatrix.Translation(AContentX, AContentY) * TransformMatrix *
      TGpMatrix.Translation(-AContentX, -AContentY);
    ABox.SvgGeometry^.BoxTransform := TransformMatrix;
  end;
  ABox.SvgGeometry^.Clip := Default(TGpSvgViewportClip);
  if (AContentW <= 0) or (ContentH <= 0) or
    (HasVB and ((ViewBox[2] = 0) or (ViewBox[3] = 0))) or
    not TransformMatrix.TryInverse(ABox.SvgGeometry^.Clip.ToLocal) then
  begin
    ABox.SvgGeometry^.ClipRect := Default(TGpLayoutRect);
    Exit;
  end;
  ABox.SvgGeometry^.Clip.Rect := TGpLayoutRect.Create(AContentX, AContentY, AContentW, ContentH);
  ABox.SvgGeometry^.Clip.Axes := ABox.OverflowClipAxes;
  ABox.SvgGeometry^.ClipRect := TGpSvgGeometry.BoundsOf([
    TransformMatrix.TransformPoint(TGpPointF.Create(AContentX, AContentY)),
    TransformMatrix.TransformPoint(TGpPointF.Create(AContentX + AContentW, AContentY)),
    TransformMatrix.TransformPoint(TGpPointF.Create(AContentX, AContentY + ContentH)),
    TransformMatrix.TransformPoint(TGpPointF.Create(AContentX + AContentW, AContentY + ContentH))]);
  RootMatrix := TransformMatrix * TGpMatrix.Translation(AContentX - AScrollX, AContentY - AScrollY);
  if HasVB then
  begin
    var AspectRatio := El.GetAttributeOrDefault('preserveAspectRatio', '');
    if AImageAspectRatio <> nil then
      AspectRatio := AImageAspectRatio^;
    RootMatrix := RootMatrix * TGpSvgGeometry.SvgViewBoxMapping(AspectRatio,
      FReference, AContentW, ContentH);
  end;
  ABox.SvgGeometry^.Matrix := RootMatrix;
  ABox.SvgGeometry^.Viewport := FReference;
  for var I := 0 to ABox.ChildCount - 1 do
    WalkShape(ABox.Child(I), RootMatrix);
end;

end.
