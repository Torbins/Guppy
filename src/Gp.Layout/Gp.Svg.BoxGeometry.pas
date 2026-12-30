{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

unit Gp.Svg.BoxGeometry;

{$ALIGN 8}
{$MINENUMSIZE 4}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

interface

uses
  Gp.Types, Gp.Layout;

type
  TGpSvgBoxGeometry = class sealed
  private
    class function SvgTransform(const Box: TGpBox; const Reference: TGpLayoutRect): TGpMatrix; static;
    class function SvgOrigin(const Box: TGpBox; const R: TGpLayoutRect): TGpPointF; static;
  public
    class function ContainsPoint(const ABox: TGpBox; const P: TGpPointF): Boolean; static;
    class procedure Offset(const ABox: TGpBox; const AX, AY: Double;
      const ARebaseForeignObject: Boolean); static;
    class function SvgLength(const ABox: TGpBox; const AValue: string; ADefault, ABasis: Double): Double; static;
    class function SvgElementTransform(const Box: TGpBox; const Reference: TGpLayoutRect): TGpMatrix; static;
    class function SvgBoxReference(const Box: TGpBox; out IncludeStroke: Boolean): Boolean; static;
    class function SvgIntrinsicRatio(const Box: TGpBox): Double; static;
    class function SvgAutoWidth(const Box: TGpBox; AHeightBasis: Double; AHeightEdges: Double = 0): Double; static;
    class procedure BuildSvgStroke(const ABox: TGpBox; const APoints: TArray<TGpPointF>;
      const AClosed: TArray<Boolean>; const AWidth, ABasis: Double); static;
  end;

implementation

uses
  System.SysUtils, System.Math, System.Generics.Collections, Gp.Style, Gp.Svg.Geometry;

class function TGpSvgBoxGeometry.ContainsPoint(const ABox: TGpBox; const P: TGpPointF): Boolean;
begin
  var Style := ABox.Style;
  var Events := LowerCase(Trim(Style.GetPropertyValue('pointer-events')));
  if Events = 'none' then
    Exit(False);
  if (Events = '') or (Events = 'auto') then
    Events := 'visiblepainted';
  if Events.StartsWith('visible') and not SameText(Style.GetPropertyValue('visibility'), 'visible') then
    Exit(False);
  var Geometry := ABox.SvgGeometry;
  if Events = 'bounding-box' then
    Exit(Geometry^.HitBounds.Contains(P.X, P.Y));
  if Length(Geometry^.Contours) = 0 then
    Exit(False);
  var Painted := (Events = 'painted') or (Events = 'visiblepainted');
  var Fill := (Events <> 'stroke') and (Events <> 'visiblestroke') and
    (not Painted or not SameText(Style.GetPropertyValue('fill'), 'none'));
  var Stroke := (Events <> 'fill') and (Events <> 'visiblefill') and
    (not Painted or not SameText(Style.GetPropertyValue('stroke'), 'none'));
  Result := (Fill and TGpSvgGeometry.SvgContainsPoint(Geometry^.Points, Geometry^.Contours, P,
    SameText(Style.GetPropertyValue('fill-rule'), 'evenodd'))) or
    (Stroke and TGpSvgGeometry.SvgContainsPoint(Geometry^.StrokePoints, Geometry^.StrokeContours, P, False));
end;

class procedure TGpSvgBoxGeometry.Offset(const ABox: TGpBox; const AX, AY: Double;
  const ARebaseForeignObject: Boolean);
begin
  var Geometry := ABox.SvgGeometry;
  Geometry^.HitBounds := Geometry^.HitBounds.Offset(AX, AY);
  var ForeignObject := SameText(TGpSvgGeometry.ElemTagLower(ABox.Element), 'foreignobject');
  if TGpSvgGeometry.IsSvgViewportElement(ABox.Element) or ABox.SvgUseViewport or
    ABox.IsSvgMarkerInstance or ForeignObject then
  begin
    Geometry^.ClipRect := Geometry^.ClipRect.Offset(AX, AY);
    Geometry^.Clip.ToLocal := Geometry^.Clip.ToLocal * TGpMatrix.Translation(-AX, -AY);
  end;
  if Geometry^.OuterViewport then
    Geometry^.BoxTransform := TGpMatrix.Translation(AX, AY) * Geometry^.BoxTransform *
      TGpMatrix.Translation(-AX, -AY);
  if (Length(Geometry^.Points) > 0) or TGpSvgGeometry.IsSvgTextContainer(ABox.Element) then
    Geometry^.Matrix := TGpMatrix.Translation(AX, AY) * Geometry^.Matrix;
  if ForeignObject and ARebaseForeignObject then
  begin
    Geometry^.LocalBounds := Geometry^.LocalBounds.Offset(AX, AY);
    Geometry^.Clip.Rect := Geometry^.Clip.Rect.Offset(AX, AY);
    Geometry^.Clip.ToLocal := TGpMatrix.Translation(AX, AY) * Geometry^.Clip.ToLocal;
    Geometry^.Matrix := Geometry^.Matrix * TGpMatrix.Translation(-AX, -AY);
  end;
  var Delta := TGpPointF.Create(AX, AY);
  for var I := 0 to High(Geometry^.Points) do
    Geometry^.Points[I] := Geometry^.Points[I] + Delta;
  for var I := 0 to High(Geometry^.StrokePoints) do
    Geometry^.StrokePoints[I] := Geometry^.StrokePoints[I] + Delta;
end;

class function TGpSvgBoxGeometry.SvgLength(const ABox: TGpBox; const AValue: string; ADefault, ABasis: Double): Double;
begin
  if AValue = '' then
    Exit(ADefault);
  var Font := PxVal(ABox.Style, 'font-size', 16);
  var Root := ABox;
  while Root.ParentBox <> nil do
    Root := Root.ParentBox;
  if not TGpStyle.TryResolveSvgLength(AValue, ABasis, Font, PxVal(Root.Style, 'font-size', 16),
    ABox.SvgMediaSize.X, ABox.SvgMediaSize.Y, Result) then
    Result := ADefault;
end;

class function TGpSvgBoxGeometry.SvgTransform(const Box: TGpBox; const Reference: TGpLayoutRect): TGpMatrix;
begin
  var Text := Trim(Box.Style.GetPropertyValue('transform'));
  if Box.Style.SvgPresentationTransform then
    Exit(TGpSvgGeometry.ParseSvgTransform(Text));
  Result := TGpMatrix.Identity;
  while (Text <> '') and not SameText(Text, 'none') do
  begin
    var Open := Pos('(', Text);
    if Open = 0 then
      Break;
    var Close := Open + 1;
    var Depth := 1;
    while (Close <= Length(Text)) and (Depth > 0) do
    begin
      if Text[Close] = '(' then Inc(Depth);
      if Text[Close] = ')' then Dec(Depth);
      Inc(Close);
    end;
    if Depth <> 0 then
      Break;
    var Name := LowerCase(Trim(Copy(Text, 1, Open - 1)));
    var Args := TGpSvgGeometry.SvgTokens(Copy(Text, Open + 1, Close - Open - 2));
    Text := Trim(Copy(Text, Close, MaxInt));
    if Length(Args) = 0 then
      Break;
    var Next := TGpMatrix.Identity;
    if Name = 'translate' then
    begin
      var Y := 0.0;
      if Length(Args) > 1 then Y := SvgLength(Box, Args[1], 0, Reference.Height);
      Next := TGpMatrix.Translation(SvgLength(Box, Args[0], 0, Reference.Width), Y);
    end
    else if Name = 'translatex' then
      Next := TGpMatrix.Translation(SvgLength(Box, Args[0], 0, Reference.Width), 0)
    else if Name = 'translatey' then
      Next := TGpMatrix.Translation(0, SvgLength(Box, Args[0], 0, Reference.Height))
    else if (Name = 'rotate') or (Name = 'rotatez') then
      Next := TGpMatrix.Rotation(TGpSvgGeometry.SvgAngle(Args[0]))
    else if (Name = 'skew') or (Name = 'skewx') or (Name = 'skewy') then
    begin
      if Name = 'skewy' then
        Next.B := Tan(TGpSvgGeometry.SvgAngle(Args[0]))
      else
      begin
        Next.C := Tan(TGpSvgGeometry.SvgAngle(Args[0]));
        if (Name = 'skew') and (Length(Args) > 1) then
          Next.B := Tan(TGpSvgGeometry.SvgAngle(Args[1]));
      end;
    end
    else if Name = 'scalex' then
      Next := TGpMatrix.Scaling(SvgLength(Box, Args[0], 1, 1), 1)
    else if Name = 'scaley' then
      Next := TGpMatrix.Scaling(1, SvgLength(Box, Args[0], 1, 1))
    else if Name = 'scale' then
    begin
      var X := SvgLength(Box, Args[0], 1, 1);
      var Y := X;
      if Length(Args) > 1 then Y := SvgLength(Box, Args[1], 1, 1);
      Next := TGpMatrix.Scaling(X, Y);
    end
    else if Name = 'matrix' then
      Next := TGpSvgGeometry.ParseSvgTransform('matrix(' + string.Join(',', Args) + ')');
    Result := Result * Next;
  end;
end;

class function TGpSvgBoxGeometry.SvgOrigin(const Box: TGpBox; const R: TGpLayoutRect): TGpPointF;
begin
  var Tokens := TGpSvgGeometry.SvgTokens(LowerCase(Box.Style.GetPropertyValue('transform-origin')));
  if Length(Tokens) = 0 then
    Exit(TGpPointF.Create(R.Left, R.Top));
  var X := Tokens[0];
  var Y := 'center';
  if Length(Tokens) > 1 then
    Y := Tokens[1];
  if (X = 'top') or (X = 'bottom') or (Y = 'left') or (Y = 'right') then
  begin
    var Swap := X;
    X := Y;
    Y := Swap;
  end;
  Result := TGpPointF.Create(R.Left, R.Top);
  if X = 'center' then Result.X := Result.X + R.Width / 2
  else if X = 'right' then Result.X := Result.X + R.Width
  else if X <> 'left' then Result.X := Result.X + SvgLength(Box, X, 0, R.Width);
  if Y = 'center' then Result.Y := Result.Y + R.Height / 2
  else if Y = 'bottom' then Result.Y := Result.Y + R.Height
  else if Y <> 'top' then Result.Y := Result.Y + SvgLength(Box, Y, 0, R.Height);
end;

class function TGpSvgBoxGeometry.SvgElementTransform(const Box: TGpBox; const Reference: TGpLayoutRect): TGpMatrix;
begin
  Result := SvgTransform(Box, Reference);
  if Box.Style.SvgPresentationTransform and not Box.Style.SvgDeclaredTransformOrigin then
    Exit;
  var Origin := SvgOrigin(Box, Reference);
  Result := TGpMatrix.Translation(Origin.X, Origin.Y) * Result * TGpMatrix.Translation(-Origin.X, -Origin.Y);
end;

class function TGpSvgBoxGeometry.SvgBoxReference(const Box: TGpBox; out IncludeStroke: Boolean): Boolean;
begin
  var Kind := LowerCase(Box.Style.GetPropertyValue('transform-box'));
  IncludeStroke := (Kind = 'stroke-box') or (Kind = 'border-box');
  Result := IncludeStroke or (Kind = 'fill-box') or (Kind = 'content-box');
end;

class function TGpSvgBoxGeometry.SvgIntrinsicRatio(const Box: TGpBox): Double;
begin
  var Natural := 0.0;
  var Width := SvgLength(Box, Box.Element.GetAttributeOrDefault('width', ''), -1, -1);
  var Height := SvgLength(Box, Box.Element.GetAttributeOrDefault('height', ''), -1, -1);
  if (Width > 0) and (Height > 0) then
    Natural := Width / Height
  else
  begin
    var R: TGpLayoutRect;
    if TGpSvgGeometry.SvgViewBox(Box.Element, R) and (R.Width > 0) and (R.Height > 0) then
      Natural := R.Width / R.Height;
  end;
  var Text := LowerCase(Box.Style.GetPropertyValue('aspect-ratio'));
  if Text.Contains('auto') and (Natural > 0) then
    Exit(Natural);
  var Parts := Text.Replace('auto', '').Split(['/']);
  if (Length(Parts) = 1) or (Length(Parts) = 2) then
  begin
    var W := SvgLength(Box, Trim(Parts[0]), 0, -1);
    var H := 1.0;
    if Length(Parts) = 2 then H := SvgLength(Box, Trim(Parts[1]), 0, -1);
    if (W > 0) and (H > 0) then
      Exit(W / H);
  end;
  Result := Natural;
end;

class function TGpSvgBoxGeometry.SvgAutoWidth(const Box: TGpBox; AHeightBasis: Double; AHeightEdges: Double = 0): Double;
begin
  var Ratio := SvgIntrinsicRatio(Box);
  if Ratio <= 0 then
    Exit(300);
  var H := SvgLength(Box, Box.Style.GetPropertyValue('height'), -1, AHeightBasis);
  if H >= 0 then
    Exit(Max(0, H - AHeightEdges) * Ratio);
  Result := Min(300, 150 * Ratio);
end;

class procedure TGpSvgBoxGeometry.BuildSvgStroke(const ABox: TGpBox; const APoints: TArray<TGpPointF>;
  const AClosed: TArray<Boolean>; const AWidth, ABasis: Double);
var
  Ink: TList<TGpPointF>;
  Contours: TList<Integer>;
  Runs: TList<TArray<TGpPointF>>;
  Run: TList<TGpPointF>;
  ToWorld: TGpMatrix;
  Radius, Scale, MiterLimit: Double;
  Cap, Join: string;

  function Times(const P: TGpPointF; S: Double): TGpPointF; inline;
  begin
    Result := TGpPointF.Create(P.X * S, P.Y * S);
  end;

  function Cross(const A, B: TGpPointF): Double; inline;
  begin
    Result := A.X * B.Y - A.Y * B.X;
  end;

  function UnitDirection(const A, B: TGpPointF): TGpPointF;
  begin
    var D := B - A;
    Result := Times(D, 1 / Hypot(D.X, D.Y));
  end;

  function Normal(const D: TGpPointF): TGpPointF;
  begin
    Result := TGpPointF.Create(-D.Y * Radius, D.X * Radius);
  end;

  procedure Polygon(const Points: array of TGpPointF);
  begin
    var Area := 0.0;
    for var I := 1 to High(Points) - 1 do
      Area := Area + Cross(Points[I] - Points[0], Points[I + 1] - Points[0]);
    if Area = 0 then
      Exit;
    // Consistent winding makes overlapping stroke pieces a union in every sink.
    Contours.Add(Ink.Count);
    if Area > 0 then
    begin
      for var I := 0 to High(Points) do
        Ink.Add(ToWorld.TransformPoint(Points[I]));
      Ink.Add(ToWorld.TransformPoint(Points[0]));
    end
    else
    begin
      for var I := High(Points) downto 0 do
        Ink.Add(ToWorld.TransformPoint(Points[I]));
      Ink.Add(ToWorld.TransformPoint(Points[High(Points)]));
    end;
  end;

  procedure Disk(const Center: TGpPointF);
  begin
    var Count := Max(8, TGpSvgGeometry.SvgArcSteps(Radius * Scale, 2 * Pi));
    var Points: TArray<TGpPointF>;
    SetLength(Points, Count);
    for var I := 0 to Count - 1 do
    begin
      var Angle := I * (2 * Pi / Count);
      Points[I] := Center + TGpPointF.Create(Radius * Cos(Angle), Radius * Sin(Angle));
    end;
    Polygon(Points);
  end;

  procedure CapAt(const P, Direction: TGpPointF);
  begin
    if Cap = 'round' then
      Disk(P)
    else if Cap = 'square' then
    begin
      var N := Normal(Direction);
      var EndPoint := P + Times(Direction, Radius);
      Polygon([P + N, P - N, EndPoint - N, EndPoint + N]);
    end;
  end;

  procedure JoinAt(const P, Incoming, Outgoing: TGpPointF);
  begin
    var Turn := Cross(Incoming, Outgoing);
    if (Join = 'round') and ((Abs(Turn) > 1E-12) or
      (Incoming.X * Outgoing.X + Incoming.Y * Outgoing.Y < 0)) then
      Disk(P);
    if (Join = 'round') or (Abs(Turn) <= 1E-12) then
      Exit;
    var Side := 1.0;
    if Turn > 0 then
      Side := -1;
    var A := P + Times(Normal(Incoming), Side);
    var B := P + Times(Normal(Outgoing), Side);
    if (Join = 'miter') or (Join = 'miter-clip') then
    begin
      var Tip := A + Times(Incoming, Cross(B - A, Outgoing) / Turn);
      var LengthOfMiter := Hypot(Tip.X - P.X, Tip.Y - P.Y);
      var Limit := MiterLimit * Radius;
      if LengthOfMiter <= Limit then
      begin
        Polygon([P, A, Tip, B]);
        Exit;
      end;
      if Join = 'miter-clip' then
      begin
        var Axis := Times(Tip - P, 1 / LengthOfMiter);
        var Start := A - P;
        var Projection := Start.X * Axis.X + Start.Y * Axis.Y;
        var T := (Limit - Projection) / (LengthOfMiter - Projection);
        Polygon([P, A, A + Times(Tip - A, T), B + Times(Tip - B, T), B]);
        Exit;
      end;
    end;
    Polygon([P, A, B]);
  end;

  procedure StrokeRun(const Points: TArray<TGpPointF>; Closed: Boolean);
  begin
    if Length(Points) = 1 then
    begin
      if Cap = 'round' then
        Disk(Points[0])
      else if Cap = 'square' then
      begin
        CapAt(Points[0], TGpPointF.Create(1, 0));
        CapAt(Points[0], TGpPointF.Create(-1, 0));
      end;
      Exit;
    end;
    var FirstDirection := UnitDirection(Points[0], Points[1]);
    var Previous := FirstDirection;
    for var I := 1 to High(Points) do
    begin
      var A := Points[I - 1];
      var B := Points[I];
      var D := UnitDirection(A, B);
      var N := Normal(D);
      Polygon([A + N, A - N, B - N, B + N]);
      if I > 1 then
        JoinAt(A, Previous, D);
      Previous := D;
    end;
    if Closed then
      JoinAt(Points[0], Previous, FirstDirection)
    else
    begin
      CapAt(Points[0], Times(FirstDirection, -1));
      CapAt(Points[High(Points)], Previous);
    end;
  end;

  procedure AddRunPoint(const P: TGpPointF);
  begin
    if (Run.Count = 0) or (Run.Last <> P) then
      Run.Add(P);
  end;

  procedure EndRun;
  begin
    if Run.Count = 0 then
      Exit;
    Runs.Add(Run.ToArray);
    Run.Clear;
  end;

begin
  ABox.SvgGeometry^.StrokePoints := nil;
  ABox.SvgGeometry^.StrokeContours := nil;
  if AWidth <= 0 then
    Exit;
  var Events := LowerCase(Trim(ABox.Style.GetPropertyValue('pointer-events')));
  if SameText(ABox.Style.GetPropertyValue('stroke'), 'none') and
    ((Events = '') or (Events = 'auto') or (Events = 'visiblepainted') or
     (Events = 'painted') or (Events = 'none') or (Events = 'fill') or (Events = 'visiblefill')) then
    Exit;
  ToWorld := ABox.SvgGeometry^.Matrix;
  var Points := APoints;
  if SameText(ABox.Style.GetPropertyValue('vector-effect'), 'non-scaling-stroke') then
  begin
    Points := ABox.SvgGeometry^.Points;
    ToWorld := TGpMatrix.Identity;
  end;
  Scale := Hypot(Hypot(ToWorld.A, ToWorld.B), Hypot(ToWorld.C, ToWorld.D));
  Radius := AWidth / 2;
  Cap := LowerCase(ABox.Style.GetPropertyValue('stroke-linecap'));
  Join := LowerCase(ABox.Style.GetPropertyValue('stroke-linejoin'));
  MiterLimit := Max(1, SvgLength(ABox, ABox.Style.GetPropertyValue('stroke-miterlimit'), 4, -1));
  var Dashes: TArray<Double> := nil;
  var Period := 0.0;
  var DashText := ABox.Style.GetPropertyValue('stroke-dasharray');
  for var Token in TGpSvgGeometry.SvgTokens(DashText) do
  begin
    var Value := SvgLength(ABox, Token, -1, ABasis);
    if Value < 0 then
    begin
      Period := 0;
      Break;
    end;
    Period := Period + Value;
    Dashes := Dashes + [Value];
  end;
  if Odd(Length(Dashes)) then
  begin
    Dashes := Dashes + Dashes;
    Period := Period * 2;
  end;
  var Offset := 0.0;
  if Period > 0 then
  begin
    Offset := SvgLength(ABox, ABox.Style.GetPropertyValue('stroke-dashoffset'), 0, ABasis);
    var PathLength := SvgLength(ABox, ABox.Element.GetAttributeOrDefault('pathLength', ''), -1, -1);
    if PathLength > 0 then
    begin
      var ActualLength := 0.0;
      var Contour := 1;
      for var Index := 1 to High(Points) do
        if (Contour <= High(ABox.SvgGeometry^.Contours)) and (Index = ABox.SvgGeometry^.Contours[Contour]) then
          Inc(Contour)
        else
          ActualLength := ActualLength + Hypot(Points[Index].X - Points[Index - 1].X,
            Points[Index].Y - Points[Index - 1].Y);
      if ActualLength > 0 then
      begin
        var Ratio := ActualLength / PathLength;
        for var I := 0 to High(Dashes) do
          Dashes[I] := Dashes[I] * Ratio;
        Period := Period * Ratio;
        Offset := Offset * Ratio;
      end;
    end;
    if IsInfinite(Period) or IsNan(Period) or IsInfinite(Offset) or IsNan(Offset) then
      Period := 0;
    if Period > 0 then
    begin
      Offset := Period * Frac(Offset / Period);
      if Offset < 0 then
        Offset := Offset + Period;
    end;
  end;
  Ink := TList<TGpPointF>.Create;
  Contours := TList<Integer>.Create;
  Runs := TList<TArray<TGpPointF>>.Create;
  Run := TList<TGpPointF>.Create;
  try
    for var Contour := 0 to High(ABox.SvgGeometry^.Contours) do
    begin
      var First := ABox.SvgGeometry^.Contours[Contour];
      var Last := High(Points);
      if Contour < High(ABox.SvgGeometry^.Contours) then
        Last := ABox.SvgGeometry^.Contours[Contour + 1] - 1;
      var Closed := AClosed[Contour];
      if First = Last then
        Continue;
      if Period <= 0 then
      begin
        for var Index := First to Last do
          AddRunPoint(Points[Index]);
        StrokeRun(Run.ToArray, Closed);
        Run.Clear;
        Continue;
      end;

      var Dash := 0;
      var Left := Offset;
      while (Left > 0) and (Left >= Dashes[Dash]) do
      begin
        Left := Left - Dashes[Dash];
        Dash := (Dash + 1) mod Length(Dashes);
      end;
      var Remaining := Dashes[Dash] - Left;
      var Budget := 100000;
      var HadDistance := False;
      for var Index := First + 1 to Last do
      begin
        var A := Points[Index - 1];
        var B := Points[Index];
        var LengthOfEdge := Hypot(B.X - A.X, B.Y - A.Y);
        HadDistance := HadDistance or (LengthOfEdge > 0);
        var Distance := 0.0;
        while (Distance < LengthOfEdge) and (Budget > 0) do
        begin
          var Step := Min(Remaining, LengthOfEdge - Distance);
          var EndDistance := Distance + Step;
          if not Odd(Dash) then
          begin
            var Start := A + Times(B - A, Distance / LengthOfEdge);
            if (Remaining = 0) and (Run.Count = 0) then
            begin
              if Cap = 'round' then
                Disk(Start)
              else if Cap = 'square' then
              begin
                var Direction := UnitDirection(A, B);
                CapAt(Start, Direction);
                CapAt(Start, Times(Direction, -1));
              end;
            end
            else
            begin
              AddRunPoint(Start);
              if EndDistance >= LengthOfEdge then
                AddRunPoint(B)
              else
                AddRunPoint(A + Times(B - A, EndDistance / LengthOfEdge));
            end;
          end;
          Distance := EndDistance;
          Remaining := Remaining - Step;
          if Remaining <= 0 then
          begin
            if not Odd(Dash) then
              EndRun;
            Dash := (Dash + 1) mod Length(Dashes);
            Remaining := Dashes[Dash];
            Dec(Budget);
          end;
        end;
      end;
      if not HadDistance and not Odd(Dash) then
        StrokeRun([Points[First]], False);
      EndRun;
      if Closed and (Runs.Count > 0) and (Runs[0][0] = Points[First]) and
        (Runs.Last[High(Runs.Last)] = Points[First]) then
      begin
        if Runs.Count = 1 then
        begin
          StrokeRun(Runs[0], True);
          Runs.Clear;
        end
        else
        begin
          var Tail := Runs.Last;
          Runs[0] := Tail + Copy(Runs[0], 1);
          Runs.Delete(Runs.Count - 1);
        end;
      end;
      for var PointsInRun in Runs do
        StrokeRun(PointsInRun, False);
      Runs.Clear;
    end;
    ABox.SvgGeometry^.StrokePoints := Ink.ToArray;
    ABox.SvgGeometry^.StrokeContours := Contours.ToArray;
  finally
    Run.Free;
    Runs.Free;
    Contours.Free;
    Ink.Free;
  end;
end;

end.
