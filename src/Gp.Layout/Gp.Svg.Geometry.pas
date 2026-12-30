{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

unit Gp.Svg.Geometry;

{$ALIGN 8}
{$MINENUMSIZE 4}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

interface

uses
  System.Generics.Collections, Gp.Types, Gp.Dom;

type
  TGpSvgVertex = record
    Point, Incoming, Outgoing: TGpPointF;
    Move: Boolean;
  end;

  TGpSvgGeometry = class sealed
  private
    class function ReadSvgNumber(const S: string; var I: Integer; out N: Double): Boolean; static;
    class procedure SvgAddCut(var Cuts: TArray<Double>; T: Double); static;
    class function SvgVector(const M: TGpMatrix; const P: TGpPointF): TGpPointF; static;
  public
    class function ParseSvgNumberList(const S: string; const AMax: Integer): TArray<Double>; static;
    class function ElemTagLower(const AElement: TGpElement): string; static;
    class function IsSvgTextContainer(const AElement: TGpElement): Boolean; static;
    class function IsSvgViewportElement(const AElement: TGpElement): Boolean; static;
    class function SvgContainsPoint(const APoints: TArray<TGpPointF>; const AContours: TArray<Integer>;
      const P: TGpPointF; const AEvenOdd: Boolean): Boolean; static;
    class function SvgTokens(const Text: string): TArray<string>; static;
    class function SvgAngle(const Text: string): Double; static;
    class function SvgArcSteps(const ARadius, AAngle: Double): Integer; static;
    class function SvgEllipseArc(const M: TGpMatrix; const Center, U, V: TGpPointF;
      const Start, Sweep: Double): TArray<TGpPointF>; static;
    class function ParseSvgTransform(const S: string): TGpMatrix; static;
    class function SvgViewBox(const El: TGpElement; out R: TGpRectF): Boolean; static;
    class function SvgViewBoxMapping(const PAR: string; const R: TGpRectF; W, H: Double): TGpMatrix; static;
    class procedure AppendSvgSampledPath(const AD: string; const AMatrix: TGpMatrix;
      var APoints: TArray<TGpPointF>; var AContours: TArray<Integer>; var AClosed: TArray<Boolean>;
      const AVertices: TList<TGpSvgVertex>); static;
    class function BoundsOf(const APoints: TArray<TGpPointF>): TGpRectF; static;
    class function SvgRectOutline(const M: TGpMatrix; X, Y, W, H, RX, RY: Double): TArray<TGpPointF>; static;
    class function SvgPolygonOutline(const Text: string; Closed: Boolean): TArray<TGpPointF>; static;
    class function SvgPathData(const Value: string): string; static;
  end;

implementation

uses
  System.SysUtils, System.Math, System.StrUtils;

class function TGpSvgGeometry.ElemTagLower(const AElement: TGpElement): string;
begin
  Result := '';
  if AElement = nil then
    Exit;
  Result := LowerCase(Trim(AElement.LocalName));
  if Result = '' then
    Result := LowerCase(Trim(AElement.TagName));
end;

class function TGpSvgGeometry.IsSvgTextContainer(const AElement: TGpElement): Boolean;
begin
  Result := (AElement <> nil) and (AElement.NamespaceURI = 'http://www.w3.org/2000/svg') and
    MatchText(AElement.LocalName, ['text', 'tspan', 'textPath']);
end;

class function TGpSvgGeometry.IsSvgViewportElement(const AElement: TGpElement): Boolean;
begin
  Result := (AElement <> nil) and (AElement.NamespaceURI = 'http://www.w3.org/2000/svg') and
    (ElemTagLower(AElement) = 'svg');
end;

class function TGpSvgGeometry.SvgContainsPoint(const APoints: TArray<TGpPointF>; const AContours: TArray<Integer>;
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

class function TGpSvgGeometry.SvgTokens(const Text: string): TArray<string>;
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

class function TGpSvgGeometry.SvgAngle(const Text: string): Double;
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

class function TGpSvgGeometry.SvgArcSteps(const ARadius, AAngle: Double): Integer;
begin
  // Bound the sagitta in CSS pixels, including when the viewport magnifies the curve.
  Result := Max(1, Ceil(Min(4096, Abs(AAngle) /
    (2 * ArcSin(Sqrt(Min(0.5, 0.0625 / Max(0.125, ARadius))))))));
end;

class procedure TGpSvgGeometry.SvgAddCut(var Cuts: TArray<Double>; T: Double);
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

class function TGpSvgGeometry.SvgVector(const M: TGpMatrix; const P: TGpPointF): TGpPointF;
begin
  Result := TGpPointF.Create(M.A * P.X + M.C * P.Y, M.B * P.X + M.D * P.Y);
end;

class function TGpSvgGeometry.SvgEllipseArc(const M: TGpMatrix; const Center, U, V: TGpPointF;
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

class function TGpSvgGeometry.ReadSvgNumber(const S: string; var I: Integer; out N: Double): Boolean;
begin
  Result := False;
  if I > Length(S) then
    Exit;
  var Start := I;
  if CharInSet(S[I], ['+', '-']) then
    Inc(I);
  while (I <= Length(S)) and CharInSet(S[I], ['0'..'9']) do
    Inc(I);
  if (I <= Length(S)) and (S[I] = '.') then
  begin
    Inc(I);
    while (I <= Length(S)) and CharInSet(S[I], ['0'..'9']) do
      Inc(I);
  end;
  if (I <= Length(S)) and CharInSet(S[I], ['e', 'E']) then
  begin
    Inc(I);
    if (I <= Length(S)) and CharInSet(S[I], ['+', '-']) then
      Inc(I);
    while (I <= Length(S)) and CharInSet(S[I], ['0'..'9']) do
      Inc(I);
  end;
  var Code: Integer;
  Val(Copy(S, Start, I - Start), N, Code);
  Result := (I > Start) and (Code = 0) and not IsNan(N) and not IsInfinite(N);
end;

class function TGpSvgGeometry.ParseSvgNumberList(const S: string; const AMax: Integer): TArray<Double>;
begin
  Result := nil;
  var I := 1;
  var Count := 0;
  while Count < AMax do
  begin
    while (I <= Length(S)) and CharInSet(S[I], [' ', #9, #10, #13, ',']) do
      Inc(I);
    var N: Double;
    if not ReadSvgNumber(S, I, N) then
      Break;
    if Count = Length(Result) then
      SetLength(Result, Min(AMax, Max(8, Count * 2)));
    Result[Count] := N;
    Inc(Count);
  end;
  SetLength(Result, Count);
end;

class function TGpSvgGeometry.ParseSvgTransform(const S: string): TGpMatrix;
// translate/scale/rotate/skewX/skewY/matrix (37.j staged subset)
var
  Rest, Name, ArgStr: string;
  I, ArgsEnd: Integer;
  Nums: TArray<Double>;
  M: TGpMatrix;
  AngleRad: Double;
begin
  Result := TGpMatrix.Identity;
  Rest := Trim(S);
  while Rest <> '' do
  begin
    I := Pos('(', Rest);
    if I = 0 then
      Break;
    Name := LowerCase(Trim(Copy(Rest, 1, I - 1)));
    ArgsEnd := Pos(')', Copy(Rest, I, MaxInt));
    if ArgsEnd = 0 then
      Break;
    ArgStr := Copy(Rest, I + 1, ArgsEnd - 2);
    Nums := ParseSvgNumberList(ArgStr, 7);
    M := TGpMatrix.Identity;
    if Name = 'translate' then
    begin
      if Length(Nums) = 1 then
        M := TGpMatrix.Translation(Nums[0], 0);
      if Length(Nums) = 2 then
        M := TGpMatrix.Translation(Nums[0], Nums[1]);
    end
    else if Name = 'scale' then
    begin
      if Length(Nums) = 2 then
        M := TGpMatrix.Scaling(Nums[0], Nums[1])
      else if Length(Nums) = 1 then
        M := TGpMatrix.Scaling(Nums[0]);
    end
    else if Name = 'rotate' then
    begin
      if Length(Nums) in [1, 3] then
      begin
        AngleRad := Nums[0] * Pi / 180;
        if Length(Nums) = 3 then
          M := TGpMatrix.Translation(Nums[1], Nums[2]) * TGpMatrix.Rotation(AngleRad) *
            TGpMatrix.Translation(-Nums[1], -Nums[2])
        else
          M := TGpMatrix.Rotation(AngleRad);
      end;
    end
    else if Name = 'skewx' then
    begin
      if Length(Nums) = 1 then
      begin
        M := TGpMatrix.Identity;
        M.C := Tan(Nums[0] * Pi / 180);
      end;
    end
    else if Name = 'skewy' then
    begin
      if Length(Nums) = 1 then
      begin
        M := TGpMatrix.Identity;
        M.B := Tan(Nums[0] * Pi / 180);
      end;
    end
    else if Name = 'matrix' then
    begin
      if Length(Nums) = 6 then
        M := TGpMatrix.Create(Nums[0], Nums[1], Nums[2], Nums[3], Nums[4], Nums[5]);
    end;
    Result := Result * M;
    Rest := Trim(Copy(Rest, I + ArgsEnd, MaxInt));
    if Rest.StartsWith(',') then
      Rest := Trim(Copy(Rest, 2, MaxInt));
  end;
end;

class function TGpSvgGeometry.SvgViewBox(const El: TGpElement; out R: TGpRectF): Boolean;
begin
  var Values := ParseSvgNumberList(El.GetAttributeOrDefault('viewBox', ''), 5);
  Result := (Length(Values) = 4) and (Values[2] >= 0) and (Values[3] >= 0);
  if Result then
    R := TGpRectF.Create(Values[0], Values[1], Values[2], Values[3]);
end;

class function TGpSvgGeometry.SvgViewBoxMapping(const PAR: string; const R: TGpRectF; W, H: Double): TGpMatrix;
begin
  var SX := W / R.Width;
  var SY := H / R.Height;
  var AlignmentText := LowerCase(Trim(PAR));
  if AlignmentText.StartsWith('defer ') then
    AlignmentText := Trim(Copy(AlignmentText, 7, MaxInt));
  var X := 0.0;
  var Y := 0.0;
  if not AlignmentText.StartsWith('none') then
  begin
    if AlignmentText.EndsWith('slice') then
      SX := Max(SX, SY)
    else
      SX := Min(SX, SY);
    SY := SX;
    var Alignment := AlignmentText.Split([' ', #9, #10, #13], TStringSplitOptions.ExcludeEmpty);
    var Align := 'xmidymid';
    if (Length(Alignment) > 0) and (Length(Alignment[0]) = 8) then
      Align := Alignment[0];
    if Align.StartsWith('xmax') then X := W - R.Width * SX
    else if not Align.StartsWith('xmin') then X := (W - R.Width * SX) / 2;
    if Align.EndsWith('ymax') then Y := H - R.Height * SY
    else if not Align.EndsWith('ymin') then Y := (H - R.Height * SY) / 2;
  end;
  Result := TGpMatrix.Translation(X, Y) * TGpMatrix.Scaling(SX, SY) * TGpMatrix.Translation(-R.Left, -R.Top);
end;

class procedure TGpSvgGeometry.AppendSvgSampledPath(const AD: string; const AMatrix: TGpMatrix;
  var APoints: TArray<TGpPointF>; var AContours: TArray<Integer>; var AClosed: TArray<Boolean>;
  const AVertices: TList<TGpSvgVertex>);
var
  PointCount, ContourCount: Integer;
  Outgoing, Incoming: TGpPointF;

  procedure AddPt(const AX, AY: Double);
  begin
    if PointCount = Length(APoints) then
      SetLength(APoints, Max(32, PointCount * 2));
    APoints[PointCount] := TGpPointF.Create(AX, AY);
    Inc(PointCount);
  end;

  function Mix(const A, B: TGpPointF; T: Double): TGpPointF;
  begin
    Result := TGpPointF.Create(A.X + (B.X - A.X) * T, A.Y + (B.Y - A.Y) * T);
  end;

  procedure Extrema(var Cuts: TArray<Double>; P0, P1, P2, P3: Double);
  begin
    var A := (P3 - P2) - 2 * (P2 - P1) + (P1 - P0);
    var B := 2 * ((P2 - P1) - (P1 - P0));
    var C := P1 - P0;
    if A = 0 then
    begin
      if B <> 0 then
        SvgAddCut(Cuts, -C / B);
      Exit;
    end;
    var Discriminant := Sqr(B) - 4 * A * C;
    if Discriminant < 0 then
      Exit;
    var D := Sqrt(Discriminant);
    if B < 0 then
      D := -D;
    var Q := -(B + D) / 2;
    SvgAddCut(Cuts, Q / A);
    if Q <> 0 then
      SvgAddCut(Cuts, C / Q);
  end;

  procedure Split(const P0, P1, P2, P3: TGpPointF; T: Double;
    out L1, L2, Mid, R1, R2: TGpPointF);
  begin
    L1 := Mix(P0, P1, T);
    var Center := Mix(P1, P2, T);
    R2 := Mix(P2, P3, T);
    L2 := Mix(L1, Center, T);
    R1 := Mix(Center, R2, T);
    Mid := Mix(L2, R1, T);
  end;

  procedure Flatten(const P0, P1, P2, P3: TGpPointF; Depth: Integer);
  begin
    var Error1 := SvgVector(AMatrix, P1 - Mix(P0, P3, 1 / 3));
    var Error2 := SvgVector(AMatrix, P2 - Mix(P0, P3, 2 / 3));
    if (Depth >= 16) or ((Hypot(Error1.X, Error1.Y) <= 0.125) and
      (Hypot(Error2.X, Error2.Y) <= 0.125)) then
    begin
      AddPt(P3.X, P3.Y);
      Exit;
    end;
    var L1, L2, Mid, R1, R2: TGpPointF;
    Split(P0, P1, P2, P3, 0.5, L1, L2, Mid, R1, R2);
    Flatten(P0, L1, L2, Mid, Depth + 1);
    Flatten(Mid, R1, R2, P3, Depth + 1);
  end;

  procedure SampleBezier(P0, P1, P2: TGpPointF; const P3: TGpPointF);
  begin
    Outgoing := P1 - P0;
    if P1 = P0 then Outgoing := P2 - P0;
    if (P1 = P0) and (P2 = P0) then Outgoing := P3 - P0;
    Incoming := P3 - P2;
    if P2 = P3 then Incoming := P3 - P1;
    if (P2 = P3) and (P1 = P3) then Incoming := P3 - P0;
    var Cuts: TArray<Double> := [1];
    Extrema(Cuts, P0.X, P1.X, P2.X, P3.X);
    Extrema(Cuts, P0.Y, P1.Y, P2.Y, P3.Y);
    var W0 := SvgVector(AMatrix, P0);
    var W1 := SvgVector(AMatrix, P1);
    var W2 := SvgVector(AMatrix, P2);
    var W3 := SvgVector(AMatrix, P3);
    Extrema(Cuts, W0.X, W1.X, W2.X, W3.X);
    Extrema(Cuts, W0.Y, W1.Y, W2.Y, W3.Y);
    var Previous := 0.0;
    for var T in Cuts do
    begin
      if T = 1 then
        Flatten(P0, P1, P2, P3, 0)
      else
      begin
        var L1, L2, Mid, R1, R2: TGpPointF;
        Split(P0, P1, P2, P3, (T - Previous) / (1 - Previous), L1, L2, Mid, R1, R2);
        Flatten(P0, L1, L2, Mid, 0);
        P0 := Mid;
        P1 := R1;
        P2 := R2;
      end;
      Previous := T;
    end;
  end;

  procedure SampleCubic(const X1, Y1, X2, Y2, X3, Y3: Double; var CX, CY: Double);
  begin
    SampleBezier(TGpPointF.Create(CX, CY), TGpPointF.Create(X1, Y1), TGpPointF.Create(X2, Y2),
      TGpPointF.Create(X3, Y3));
    CX := X3;
    CY := Y3;
  end;

  procedure SampleQuad(const X1, Y1, X2, Y2: Double; var CX, CY: Double);
  begin
    var Start := TGpPointF.Create(CX, CY);
    var Control := TGpPointF.Create(X1, Y1);
    var Finish := TGpPointF.Create(X2, Y2);
    SampleBezier(Start, Mix(Start, Control, 2 / 3), Mix(Finish, Control, 2 / 3), Finish);
    CX := X2;
    CY := Y2;
  end;

  procedure SampleArc(const X0, Y0, X1, Y1, ARX, ARY, Rotation: Double;
    const LargeArc, Sweep: Boolean);
  begin
    Outgoing := TGpPointF.Create(X1 - X0, Y1 - Y0);
    Incoming := Outgoing;
    if (X0 = X1) and (Y0 = Y1) then
      Exit;
    var RX := Abs(ARX);
    var RY := Abs(ARY);
    if (RX > 0) and (RY > 0) then
    begin
      // Convert endpoint parameters to an ellipse center in the rotated frame.
      var Phi := DegToRad(Rotation);
      var C := Cos(Phi);
      var S := Sin(Phi);
      var DX := (X0 - X1) / 2;
      var DY := (Y0 - Y1) / 2;
      var U := (C * DX + S * DY) / RX;
      var V := (-S * DX + C * DY) / RY;
      var Norm := Hypot(U, V);
      if Norm > 1 then
      begin
        RX := RX * Norm;
        RY := RY * Norm;
        U := U / Norm;
        V := V / Norm;
        Norm := 1;
      end;
      if Norm > 0 then
      begin
        var Factor := Sqrt(Max(0, 1 - Sqr(Norm))) / Norm;
        if LargeArc = Sweep then
          Factor := -Factor;
        var CenterU := Factor * V;
        var CenterV := -Factor * U;
        var CenterX := (X0 + X1) / 2 + C * RX * CenterU - S * RY * CenterV;
        var CenterY := (Y0 + Y1) / 2 + S * RX * CenterU + C * RY * CenterV;
        var First := ArcTan2(V - CenterV, U - CenterU);
        var Delta := ArcTan2(-V - CenterV, -U - CenterU) - First;
        if Sweep and (Delta < 0) then
          Delta := Delta + 2 * Pi
        else if not Sweep and (Delta > 0) then
          Delta := Delta - 2 * Pi;
        if Delta = 0 then
        begin
          AddPt(X1, Y1);
          Exit;
        end;
        var Direction := Sign(Delta);
        Outgoing := TGpPointF.Create(Direction * (-C * RX * Sin(First) - S * RY * Cos(First)),
          Direction * (-S * RX * Sin(First) + C * RY * Cos(First)));
        var Finish := First + Delta;
        Incoming := TGpPointF.Create(Direction * (-C * RX * Sin(Finish) - S * RY * Cos(Finish)),
          Direction * (-S * RX * Sin(Finish) + C * RY * Cos(Finish)));
        var Points := SvgEllipseArc(AMatrix, TGpPointF.Create(CenterX, CenterY),
          TGpPointF.Create(C * RX, S * RX), TGpPointF.Create(-S * RY, C * RY), First, Delta);
        for var K := 1 to High(Points) - 1 do
          AddPt(Points[K].X, Points[K].Y);
      end;
    end;
    AddPt(X1, Y1);
  end;

var
  I: Integer;
  Cmd: Char;
  Rel: Boolean;
  CX, CY, StartX, StartY: Double;
  PrevCtrlX, PrevCtrlY: Double;
  HasPrevCtrlCubic, HasPrevCtrlQuad: Boolean;
  Nums: array[0..6] of Double;
  X1, Y1, X2, Y2, X3, Y3: Double;

  function ReadNums(const ACount: Integer; const AArc: Boolean = False): Boolean;
  begin
    Result := False;
    for var Argument := 0 to ACount - 1 do
    begin
      while (I <= Length(AD)) and CharInSet(AD[I], [' ', #9, #10, #13, ',']) do
        Inc(I);
      if I > Length(AD) then
        Exit;
      if AArc and (Argument in [3, 4]) then
      begin
        if not CharInSet(AD[I], ['0', '1']) then
          Exit;
        Nums[Argument] := Ord(AD[I]) - Ord('0');
        Inc(I);
      end
      else if not ReadSvgNumber(AD, I, Nums[Argument]) then
        Exit;
    end;
    Result := True;
  end;

  procedure AbsPt(var AX, AY: Double);
  begin
    if Rel then
    begin
      AX := CX + AX;
      AY := CY + AY;
    end;
  end;

  procedure StartContour;
  begin
    if ContourCount = Length(AContours) then
    begin
      SetLength(AContours, Max(8, ContourCount * 2));
      SetLength(AClosed, Length(AContours));
    end;
    AContours[ContourCount] := PointCount;
    AClosed[ContourCount] := False;
    Inc(ContourCount);
    AddPt(CX, CY);
    if AVertices <> nil then
    begin
      var Vertex := Default(TGpSvgVertex);
      Vertex.Move := True;
      Vertex.Point := TGpPointF.Create(CX, CY);
      AVertices.Add(Vertex);
    end;
  end;

  procedure EndSegment;
  begin
    if AVertices = nil then
      Exit;
    var Vertex := AVertices.Last;
    Vertex.Outgoing := Outgoing;
    AVertices[AVertices.Count - 1] := Vertex;
    Vertex := Default(TGpSvgVertex);
    Vertex.Point := TGpPointF.Create(CX, CY);
    Vertex.Incoming := Incoming;
    AVertices.Add(Vertex);
  end;

begin
  PointCount := 0;
  ContourCount := 0;
  I := 1;
  CX := 0;
  CY := 0;
  StartX := 0;
  StartY := 0;
  Cmd := #0;
  Rel := False;
  HasPrevCtrlCubic := False;
  HasPrevCtrlQuad := False;
  PrevCtrlX := 0;
  PrevCtrlY := 0;
  while I <= Length(AD) do
  begin
    while (I <= Length(AD)) and CharInSet(AD[I], [' ', #9, #10, #13, ',']) do
      Inc(I);
    if I > Length(AD) then
      Break;
    if CharInSet(AD[I], ['A'..'Z', 'a'..'z']) then
    begin
      Cmd := AD[I];
      if (PointCount = 0) and not CharInSet(Cmd, ['M', 'm']) then
        Break;
      Rel := CharInSet(Cmd, ['a'..'z']);
      Inc(I);
      if (Cmd = 'Z') or (Cmd = 'z') then
      begin
        if not AClosed[ContourCount - 1] then
        begin
          if (CX <> StartX) or (CY <> StartY) or (PointCount = AContours[ContourCount - 1] + 1) then
            AddPt(StartX, StartY);
          Outgoing := TGpPointF.Create(StartX - CX, StartY - CY);
          Incoming := Outgoing;
          CX := StartX;
          CY := StartY;
          EndSegment;
          AClosed[ContourCount - 1] := True;
        end;
        CX := StartX;
        CY := StartY;
        HasPrevCtrlCubic := False;
        HasPrevCtrlQuad := False;
        Cmd := #0;
        Continue;
      end;
    end;
    if (ContourCount > 0) and AClosed[ContourCount - 1] and
      not CharInSet(Cmd, ['m', 'M', #0]) then
      StartContour;
    var Previous := TGpPointF.Create(CX, CY);
    var Segment := True;
    case Cmd of
      'm','M':
        begin
          if not ReadNums(2) then Break;
          AbsPt(Nums[0], Nums[1]);
          CX := Nums[0];
          CY := Nums[1];
          StartX := CX;
          StartY := CY;
          StartContour;
          Segment := False;
          if Rel then
            Cmd := 'l'
          else
            Cmd := 'L';
          HasPrevCtrlCubic := False;
          HasPrevCtrlQuad := False;
        end;
      'l','L':
        begin
          if not ReadNums(2) then Break;
          AbsPt(Nums[0], Nums[1]);
          CX := Nums[0];
          CY := Nums[1];
          AddPt(CX, CY);
          HasPrevCtrlCubic := False;
          HasPrevCtrlQuad := False;
        end;
      'h','H':
        begin
          if not ReadNums(1) then Break;
          if Rel then
            CX := CX + Nums[0]
          else
            CX := Nums[0];
          AddPt(CX, CY);
          HasPrevCtrlCubic := False;
          HasPrevCtrlQuad := False;
        end;
      'v','V':
        begin
          if not ReadNums(1) then Break;
          if Rel then
            CY := CY + Nums[0]
          else
            CY := Nums[0];
          AddPt(CX, CY);
          HasPrevCtrlCubic := False;
          HasPrevCtrlQuad := False;
        end;
      'c','C':
        begin
          if not ReadNums(6) then Break;
          X1 := Nums[0]; Y1 := Nums[1];
          X2 := Nums[2]; Y2 := Nums[3];
          X3 := Nums[4]; Y3 := Nums[5];
          if Rel then
          begin
            X1 := CX + X1; Y1 := CY + Y1;
            X2 := CX + X2; Y2 := CY + Y2;
            X3 := CX + X3; Y3 := CY + Y3;
          end;
          SampleCubic(X1, Y1, X2, Y2, X3, Y3, CX, CY);
          PrevCtrlX := X2;
          PrevCtrlY := Y2;
          HasPrevCtrlCubic := True;
          HasPrevCtrlQuad := False;
        end;
      's','S':
        begin
          if not ReadNums(4) then Break;
          X2 := Nums[0]; Y2 := Nums[1];
          X3 := Nums[2]; Y3 := Nums[3];
          if Rel then
          begin
            X2 := CX + X2; Y2 := CY + Y2;
            X3 := CX + X3; Y3 := CY + Y3;
          end;
          if HasPrevCtrlCubic then
            X1 := 2 * CX - PrevCtrlX
          else
            X1 := CX;
          if HasPrevCtrlCubic then
            Y1 := 2 * CY - PrevCtrlY
          else
            Y1 := CY;
          SampleCubic(X1, Y1, X2, Y2, X3, Y3, CX, CY);
          PrevCtrlX := X2;
          PrevCtrlY := Y2;
          HasPrevCtrlCubic := True;
          HasPrevCtrlQuad := False;
        end;
      'q','Q':
        begin
          if not ReadNums(4) then Break;
          X1 := Nums[0]; Y1 := Nums[1];
          X2 := Nums[2]; Y2 := Nums[3];
          if Rel then
          begin
            X1 := CX + X1; Y1 := CY + Y1;
            X2 := CX + X2; Y2 := CY + Y2;
          end;
          SampleQuad(X1, Y1, X2, Y2, CX, CY);
          PrevCtrlX := X1;
          PrevCtrlY := Y1;
          HasPrevCtrlQuad := True;
          HasPrevCtrlCubic := False;
        end;
      't','T':
        begin
          if not ReadNums(2) then Break;
          X2 := Nums[0]; Y2 := Nums[1];
          if Rel then
          begin
            X2 := CX + X2;
            Y2 := CY + Y2;
          end;
          if HasPrevCtrlQuad then
            X1 := 2 * CX - PrevCtrlX
          else
            X1 := CX;
          if HasPrevCtrlQuad then
            Y1 := 2 * CY - PrevCtrlY
          else
            Y1 := CY;
          SampleQuad(X1, Y1, X2, Y2, CX, CY);
          PrevCtrlX := X1;
          PrevCtrlY := Y1;
          HasPrevCtrlQuad := True;
          HasPrevCtrlCubic := False;
        end;
      'a','A':
        begin
          if not ReadNums(7, True) then Break;
          X1 := Nums[5];
          Y1 := Nums[6];
          AbsPt(X1, Y1);
          SampleArc(CX, CY, X1, Y1, Nums[0], Nums[1], Nums[2], Nums[3] = 1, Nums[4] = 1);
          CX := X1;
          CY := Y1;
          HasPrevCtrlCubic := False;
          HasPrevCtrlQuad := False;
        end;
    else
      Break;
    end;
    if Segment then
    begin
      if CharInSet(Cmd, ['L','l','H','h','V','v']) then
      begin
        Outgoing := TGpPointF.Create(CX - Previous.X, CY - Previous.Y);
        Incoming := Outgoing;
      end;
      EndSegment;
    end;
  end;
  SetLength(APoints, PointCount);
  SetLength(AContours, ContourCount);
  SetLength(AClosed, ContourCount);
end;

class function TGpSvgGeometry.BoundsOf(const APoints: TArray<TGpPointF>): TGpRectF;
begin
  var MinX := APoints[0].X;
  var MaxX := MinX;
  var MinY := APoints[0].Y;
  var MaxY := MinY;
  for var P in APoints do
  begin
    MinX := Min(MinX, P.X);
    MaxX := Max(MaxX, P.X);
    MinY := Min(MinY, P.Y);
    MaxY := Max(MaxY, P.Y);
  end;
  Result := TGpRectF.Create(MinX, MinY, MaxX - MinX, MaxY - MinY);
end;

class function TGpSvgGeometry.SvgRectOutline(const M: TGpMatrix; X, Y, W, H, RX, RY: Double): TArray<TGpPointF>;
begin
  Result := nil;
  if (W <= 0) or (H <= 0) then
    Exit;
  if RX < 0 then RX := Max(0, RY);
  if RY < 0 then RY := RX;
  RX := Min(RX, W / 2);
  RY := Min(RY, H / 2);
  if (RX > 0) and (RY > 0) then
  begin
    var U := TGpPointF.Create(RX, 0);
    var V := TGpPointF.Create(0, RY);
    Result := SvgEllipseArc(M, TGpPointF.Create(X + W - RX, Y + RY), U, V, -Pi / 2, Pi / 2) +
      SvgEllipseArc(M, TGpPointF.Create(X + W - RX, Y + H - RY), U, V, 0, Pi / 2) +
      SvgEllipseArc(M, TGpPointF.Create(X + RX, Y + H - RY), U, V, Pi / 2, Pi / 2) +
      SvgEllipseArc(M, TGpPointF.Create(X + RX, Y + RY), U, V, Pi, Pi / 2);
  end
  else
    Result := [TGpPointF.Create(X, Y), TGpPointF.Create(X + W, Y),
      TGpPointF.Create(X + W, Y + H), TGpPointF.Create(X, Y + H)];
  Result := Result + [Result[0]];
end;

class function TGpSvgGeometry.SvgPolygonOutline(const Text: string; Closed: Boolean): TArray<TGpPointF>;
begin
  var Nums := ParseSvgNumberList(Text, 100000);
  SetLength(Result, Length(Nums) div 2);
  for var I := 0 to High(Result) do
    Result[I] := TGpPointF.Create(Nums[I * 2], Nums[I * 2 + 1]);
  if Closed and (Length(Result) > 1) then
    Result := Result + [Result[0]];
end;

class function TGpSvgGeometry.SvgPathData(const Value: string): string;
begin
  Result := Trim(Value);
  if Result.StartsWith('path(') and Result.EndsWith(')') then
  begin
    Result := Trim(Copy(Result, 6, Length(Result) - 6));
    if (Length(Result) >= 2) and CharInSet(Result[1], ['"', '''']) then
      Result := Result.DeQuotedString(Result[1]);
  end;
end;

end.
