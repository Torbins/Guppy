{ This Source Code Form is subject to the terms of the Mozilla Public
  License, v. 2.0. If a copy of the MPL was not distributed with this
  file, You can obtain one at https://mozilla.org/MPL/2.0/. }

type
  TGpSvgVertex = record
    Point, Incoming, Outgoing: TGpPointF;
    Move: Boolean;
  end;

function TGpBox.IsSvgMarkerInstance: Boolean;
begin
  Result := FSvgMarkerSlot = -1;
end;

function TGpBox.IsSvgMarkerTemplate: Boolean;
begin
  Result := FSvgMarkerSlot > 0;
end;

procedure TGpBox.AttachSvgMarker(const AChild: TGpBox);
begin
  BaseAddChild(AChild);
end;

procedure TGpBox.ReleaseSvgMarker(const AChild: TGpBox);
begin
  BaseRemoveChild(AChild);
  AChild.Free;
end;

function TGpSvgViewportClip.Contains(const P: TGpPointF): Boolean;
begin
  var Local := ToLocal.TransformPoint(P);
  Result := ((not (gpScrollHorizontal in Axes)) or
    ((Local.X >= Rect.Left) and (Local.X < Rect.Right))) and
    ((not (gpScrollVertical in Axes)) or
    ((Local.Y >= Rect.Top) and (Local.Y < Rect.Bottom)));
end;

function SvgContainsPoint(const APoints: TArray<TGpPointF>; const AContours: TArray<Integer>;
  const P: TGpPointF; const AEvenOdd: Boolean): Boolean;
begin
  var Winding := 0;
  for var Contour := 0 to High(AContours) do
  begin
    var First := AContours[Contour];
    var Last := High(APoints);
    if Contour < High(AContours) then
      Last := AContours[Contour + 1] - 1;
    var A := APoints[Last];
    for var Index := First to Last do
    begin
      var B := APoints[Index];
      if (A.Y <= P.Y) <> (B.Y <= P.Y) then
      begin
        var Cross := (B.X - A.X) * (P.Y - A.Y) - (B.Y - A.Y) * (P.X - A.X);
        if (B.Y > A.Y) and (Cross > 0) then
          Inc(Winding)
        else if (B.Y < A.Y) and (Cross < 0) then
          Dec(Winding);
      end;
      A := B;
    end;
  end;
  if AEvenOdd then
    Result := Odd(Winding)
  else
    Result := Winding <> 0;
end;

function TGpBox.SvgContains(const P: TGpPointF): Boolean;
begin
  var Events := LowerCase(Trim(Style.GetPropertyValue('pointer-events')));
  if Events = 'none' then
    Exit(False);
  if (Events = '') or (Events = 'auto') then
    Events := 'visiblepainted';
  if Events.StartsWith('visible') and not SameText(Style.GetPropertyValue('visibility'), 'visible') then
    Exit(False);
  if Events = 'bounding-box' then
    Exit(FSvgHitBounds.Contains(P.X, P.Y));
  if Length(FSvgContours) = 0 then
    Exit(False);
  var Painted := (Events = 'painted') or (Events = 'visiblepainted');
  var Fill := (Events <> 'stroke') and (Events <> 'visiblestroke') and
    (not Painted or not SameText(Style.GetPropertyValue('fill'), 'none'));
  var Stroke := (Events <> 'fill') and (Events <> 'visiblefill') and
    (not Painted or not SameText(Style.GetPropertyValue('stroke'), 'none'));
  Result := (Fill and SvgContainsPoint(FSvgPoints, FSvgContours, P,
    SameText(Style.GetPropertyValue('fill-rule'), 'evenodd'))) or
    (Stroke and SvgContainsPoint(FSvgStrokePoints, FSvgStrokeContours, P, False));
end;

function SvgLength(const ABox: TGpBox; const AValue: string; ADefault, ABasis: Double): Double;
begin
  if AValue = '' then
    Exit(ADefault);
  var Font := PxVal(ABox.Style, 'font-size', 16);
  var Root := ABox;
  while Root.ParentBox <> nil do
    Root := Root.ParentBox;
  if not TGpStyle.TryResolveSvgLength(AValue, ABasis, Font, PxVal(Root.Style, 'font-size', 16),
    ABox.FSvgMediaSize.X, ABox.FSvgMediaSize.Y, Result) then
    Result := ADefault;
end;

function SvgTokens(const Text: string): TArray<string>;
begin
  Result := nil;
  var Start := 1;
  var Depth := 0;
  for var I := 1 to Length(Text) do
  begin
    if Text[I] = '(' then Inc(Depth);
    if Text[I] = ')' then Dec(Depth);
    if (Depth = 0) and CharInSet(Text[I], [',', ' ', #9, #10, #13]) then
    begin
      if I > Start then
        Result := Result + [Copy(Text, Start, I - Start)];
      Start := I + 1;
    end;
  end;
  if Start <= Length(Text) then
    Result := Result + [Copy(Text, Start, MaxInt)];
end;

function SvgAngle(const Text: string): Double;
begin
  var S := LowerCase(Trim(Text));
  var Factor := Pi / 180;
  if S.EndsWith('grad') then
  begin
    SetLength(S, Length(S) - 4);
    Factor := Pi / 200;
  end
  else if S.EndsWith('turn') then
  begin
    SetLength(S, Length(S) - 4);
    Factor := 2 * Pi;
  end
  else if S.EndsWith('rad') then
  begin
    SetLength(S, Length(S) - 3);
    Factor := 1;
  end
  else if S.EndsWith('deg') then
    SetLength(S, Length(S) - 3);
  var Code: Integer;
  Val(S, Result, Code);
  if (Code <> 0) or IsNan(Result) or IsInfinite(Result) then
    Exit(0);
  Result := Factor * Result;
end;

function SvgArcSteps(const ARadius, AAngle: Double): Integer;
begin
  // Bound the sagitta in CSS pixels, including when the viewport magnifies the curve.
  Result := Max(1, Ceil(Min(4096, Abs(AAngle) /
    (2 * ArcSin(Sqrt(Min(0.5, 0.0625 / Max(0.125, ARadius))))))));
end;

procedure SvgAddCut(var Cuts: TArray<Double>; T: Double);
begin
  if (T <= 0) or (T >= 1) then
    Exit;
  var Index := 0;
  while (Index < Length(Cuts)) and (Cuts[Index] < T) do
    Inc(Index);
  if (Index < Length(Cuts)) and (Abs(Cuts[Index] - T) < 1E-14) then
    Exit;
  Insert(T, Cuts, Index);
end;

function SvgVector(const M: TGpMatrix; const P: TGpPointF): TGpPointF;
begin
  Result := TGpPointF.Create(M.A * P.X + M.C * P.Y, M.B * P.X + M.D * P.Y);
end;

function SvgEllipseArc(const M: TGpMatrix; const Center, U, V: TGpPointF;
  const Start, Sweep: Double): TArray<TGpPointF>;
begin
  var WU := SvgVector(M, U);
  var WV := SvgVector(M, V);
  var Cuts: TArray<Double> := [1];
  if Sweep <> 0 then
  begin
    var Angles: TArray<Double> := [ArcTan2(V.X, U.X), ArcTan2(V.Y, U.Y),
      ArcTan2(WV.X, WU.X), ArcTan2(WV.Y, WU.Y)];
    for var Angle in Angles do
      for var Turn := -4 to 4 do
        SvgAddCut(Cuts, (Angle + Turn * Pi - Start) / Sweep);
  end;
  var Radius := Hypot(Hypot(WU.X, WU.Y), Hypot(WV.X, WV.Y));
  var Count := 1;
  var Previous := 0.0;
  for var T in Cuts do
  begin
    Inc(Count, SvgArcSteps(Radius, Sweep * (T - Previous)));
    Previous := T;
  end;
  SetLength(Result, Count);
  Result[0] := TGpPointF.Create(Center.X + U.X * Cos(Start) + V.X * Sin(Start),
    Center.Y + U.Y * Cos(Start) + V.Y * Sin(Start));
  Previous := 0;
  var Index := 1;
  for var T in Cuts do
  begin
    var Steps := SvgArcSteps(Radius, Sweep * (T - Previous));
    for var Step := 1 to Steps do
    begin
      var Angle := Start + Sweep * (Previous + (T - Previous) * Step / Steps);
      Result[Index] := TGpPointF.Create(Center.X + U.X * Cos(Angle) + V.X * Sin(Angle),
        Center.Y + U.Y * Cos(Angle) + V.Y * Sin(Angle));
      Inc(Index);
    end;
    Previous := T;
  end;
end;

procedure BuildSvgStroke(const ABox: TGpBox; const APoints: TArray<TGpPointF>;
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
    var Count := Max(8, SvgArcSteps(Radius * Scale, 2 * Pi));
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
  ABox.FSvgStrokePoints := nil;
  ABox.FSvgStrokeContours := nil;
  if AWidth <= 0 then
    Exit;
  var Events := LowerCase(Trim(ABox.Style.GetPropertyValue('pointer-events')));
  if SameText(ABox.Style.GetPropertyValue('stroke'), 'none') and
    ((Events = '') or (Events = 'auto') or (Events = 'visiblepainted') or
     (Events = 'painted') or (Events = 'none') or (Events = 'fill') or (Events = 'visiblefill')) then
    Exit;
  ToWorld := ABox.FSvgMatrix;
  var Points := APoints;
  if SameText(ABox.Style.GetPropertyValue('vector-effect'), 'non-scaling-stroke') then
  begin
    Points := ABox.FSvgPoints;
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
  for var Token in SvgTokens(DashText) do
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
        if (Contour <= High(ABox.FSvgContours)) and (Index = ABox.FSvgContours[Contour]) then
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
    for var Contour := 0 to High(ABox.FSvgContours) do
    begin
      var First := ABox.FSvgContours[Contour];
      var Last := High(Points);
      if Contour < High(ABox.FSvgContours) then
        Last := ABox.FSvgContours[Contour + 1] - 1;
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
    ABox.FSvgStrokePoints := Ink.ToArray;
    ABox.FSvgStrokeContours := Contours.ToArray;
  finally
    Run.Free;
    Runs.Free;
    Contours.Free;
    Ink.Free;
  end;
end;
