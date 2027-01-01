{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

unit Gp.Svg.FilterRaster;

{$ALIGN 8}
{$MINENUMSIZE 4}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}

interface

uses
  Gp.Types, Gp.Svg.Filter;

type
  TGpSvgFilterRaster = class sealed
  public
    class function SrgbToLinear(AValue: Double): Double; static;
    class function Apply(const AGraph: TGpSvgFilterGraph; const ASource: TArray<TGpRgba>;
      AWidth, AHeight: Integer; const AUserToPixels: TGpMatrix): TArray<TGpRgba>; static;
    class function ApplyPremul(const AGraph: TGpSvgFilterGraph; const ASource: TArray<TGpPremulPixel>;
      AWidth, AHeight: Integer; const AUserToPixels: TGpMatrix): TArray<TGpPremulPixel>; static;
  end;

implementation

uses
  System.Math, System.SysUtils;

type
  // Filter math works in premultiplied float; conversion and quantization happen at the edges.
  TGpFilterPixel = TGpPremulPixel;
  TGpFilterPixels = TArray<TGpPremulPixel>;

  TGpFilterSurface = record
    Pixels: TGpFilterPixels;
    Linear: Boolean;
  end;

  TGpFilterPass = record
    Width, Height: Integer;
    Map: TGpMatrix;
    function At(const A: TGpFilterPixels; X, Y: Integer): TGpFilterPixel;
    function Sample(const A: TGpFilterPixels; X, Y: Double): TGpFilterPixel;
    function Crop(const R: TGpRectF): TGpRectF;
    function Blur(const A: TGpFilterPixels; const Radius: TGpPointF; const Region: TGpRectF;
      const Edge: string): TGpFilterPixels;
    function Morphology(const A: TGpFilterPixels; const Radius: TGpPointF;
      Dilate: Boolean): TGpFilterPixels;
    function Evaluate(const P: TGpSvgFilterPrimitive; const A, B: TGpFilterPixels;
      const AMerged: TGpFilterPixels): TGpFilterPixels;
  end;

function Clamp(AValue: Double): Double; inline;
begin
  if IsNan(AValue) then
    Exit(0);
  Result := EnsureRange(AValue, 0, 1);
end;

class function TGpSvgFilterRaster.SrgbToLinear(AValue: Double): Double;
begin
  if AValue <= 0.04045 then
    Result := AValue / 12.92
  else
    Result := Power((AValue + 0.055) / 1.055, 2.4);
end;

function LinearToSrgb(AValue: Double): Double;
begin
  if AValue <= 0.0031308 then
    Result := AValue * 12.92
  else
    Result := 1.055 * Power(AValue, 1 / 2.4) - 0.055;
end;

function Straight(const P: TGpFilterPixel): TGpFilterPixel; inline;
begin
  Result := P;
  if P[3] > 0 then
    for var C := 0 to 2 do
      Result[C] := Clamp(P[C] / P[3]);
end;

function Premul(const P: TGpFilterPixel): TGpFilterPixel; inline;
begin
  Result[3] := Clamp(P[3]);
  for var C := 0 to 2 do
    Result[C] := Clamp(P[C]) * Result[3];
end;

function FromColor(const Color: TGpRgba; Linear: Boolean): TGpFilterPixel;
begin
  Result[0] := Color.R / 255;
  Result[1] := Color.G / 255;
  Result[2] := Color.B / 255;
  Result[3] := Color.A / 255;
  if Linear then
    for var C := 0 to 2 do
      Result[C] := TGpSvgFilterRaster.SrgbToLinear(Result[C]);
  Result := Premul(Result);
end;

function InSpace(const A: TGpFilterSurface; Linear: Boolean): TGpFilterPixels;
begin
  Result := A.Pixels;
  if (A.Linear = Linear) or (Length(Result) = 0) then
    Exit;
  Result := Copy(Result);
  for var I := 0 to High(Result) do
  begin
    if Result[I][3] = 0 then
      Continue;
    var Pixel := Straight(Result[I]);
    for var C := 0 to 2 do
      if Linear then
        Pixel[C] := TGpSvgFilterRaster.SrgbToLinear(Pixel[C])
      else
        Pixel[C] := LinearToSrgb(Pixel[C]);
    Result[I] := Premul(Pixel);
  end;
end;

function Over(const A, B: TGpFilterPixel): TGpFilterPixel; inline;
begin
  var Inv := 1 - A[3];
  for var C := 0 to 3 do
    Result[C] := A[C] + B[C] * Inv;
end;

function Composite(const A, B: TGpFilterPixel; const P: TGpSvgFilterPrimitive): TGpFilterPixel;
begin
  var SA := 1.0;
  var SB := 1 - A[3];
  if P.Mode = 'arithmetic' then
  begin
    Result[3] := Clamp(P.Values[0] * A[3] * B[3] + P.Values[1] * A[3] + P.Values[2] * B[3] + P.Values[3]);
    for var C := 0 to 2 do
      Result[C] := Min(Result[3], Clamp(P.Values[0] * A[C] * B[C] + P.Values[1] * A[C] +
        P.Values[2] * B[C] + P.Values[3]));
    Exit;
  end;
  if P.Mode = 'in' then
  begin
    SA := B[3];
    SB := 0;
  end
  else if P.Mode = 'out' then
  begin
    SA := 1 - B[3];
    SB := 0;
  end
  else if P.Mode = 'atop' then
    SA := B[3]
  else if P.Mode = 'xor' then
    SA := 1 - B[3]
  else if P.Mode = 'lighter' then
    SB := 1;
  for var C := 0 to 3 do
    Result[C] := Clamp(A[C] * SA + B[C] * SB);
end;

function BlendChannel(S, D: Double; const Mode: string): Double;
begin
  if Mode = 'multiply' then Exit(S * D);
  if Mode = 'screen' then Exit(S + D - S * D);
  if Mode = 'darken' then Exit(Min(S, D));
  if Mode = 'lighten' then Exit(Max(S, D));
  if Mode = 'difference' then Exit(Abs(S - D));
  if Mode = 'exclusion' then Exit(S + D - 2 * S * D);
  if Mode = 'color-dodge' then
  begin
    if D = 0 then Exit(0);
    if S >= 1 then Exit(1);
    Exit(Min(1, D / (1 - S)));
  end;
  if Mode = 'color-burn' then
  begin
    if D >= 1 then Exit(1);
    if S = 0 then Exit(0);
    Exit(1 - Min(1, (1 - D) / S));
  end;
  if Mode = 'overlay' then
  begin
    if D <= 0.5 then Exit(2 * S * D);
    Exit(1 - 2 * (1 - S) * (1 - D));
  end;
  if Mode = 'hard-light' then
  begin
    if S <= 0.5 then Exit(2 * S * D);
    Exit(1 - 2 * (1 - S) * (1 - D));
  end;
  if Mode = 'soft-light' then
  begin
    if S <= 0.5 then Exit(D - (1 - 2 * S) * D * (1 - D));
    var F := Sqrt(D);
    if D <= 0.25 then
      F := ((16 * D - 12) * D + 4) * D;
    Exit(D + (2 * S - 1) * (F - D));
  end;
  Result := S;
end;

function Lum(const C: TGpFilterPixel): Double;
begin
  Result := 0.3 * C[0] + 0.59 * C[1] + 0.11 * C[2];
end;

function Sat(const C: TGpFilterPixel): Double;
begin
  Result := Max(C[0], Max(C[1], C[2])) - Min(C[0], Min(C[1], C[2]));
end;

function WithLum(C: TGpFilterPixel; L: Double): TGpFilterPixel;
begin
  var Delta := L - Lum(C);
  for var I := 0 to 2 do
    C[I] := C[I] + Delta;
  var Low := Min(C[0], Min(C[1], C[2]));
  var High := Max(C[0], Max(C[1], C[2]));
  if Low < 0 then
    for var I := 0 to 2 do
      C[I] := L + (C[I] - L) * L / (L - Low);
  if High > 1 then
    for var I := 0 to 2 do
      C[I] := L + (C[I] - L) * (1 - L) / (High - L);
  Result := C;
end;

function WithSat(const C: TGpFilterPixel; S: Double): TGpFilterPixel;
begin
  Result := Default(TGpFilterPixel);
  var Low := Min(C[0], Min(C[1], C[2]));
  var Range := Sat(C);
  if Range > 0 then
    for var I := 0 to 2 do
      Result[I] := S * (C[I] - Low) / Range;
end;

function Blend(const A, B: TGpFilterPixel; const Mode: string): TGpFilterPixel;
begin
  if (Mode = 'normal') or (A[3] = 0) or (B[3] = 0) then
    Exit(Over(A, B));
  var S := Straight(A);
  var D := Straight(B);
  var C: TGpFilterPixel;
  if Mode = 'hue' then C := WithLum(WithSat(S, Sat(D)), Lum(D))
  else if Mode = 'saturation' then C := WithLum(WithSat(D, Sat(S)), Lum(D))
  else if Mode = 'color' then C := WithLum(S, Lum(D))
  else if Mode = 'luminosity' then C := WithLum(D, Lum(S))
  else
    for var I := 0 to 2 do
      C[I] := BlendChannel(S[I], D[I], Mode);
  Result[3] := A[3] + B[3] - A[3] * B[3];
  for var I := 0 to 2 do
    Result[I] := Clamp(A[I] * (1 - B[3]) + B[I] * (1 - A[3]) + C[I] * A[3] * B[3]);
end;

function MatrixFor(const P: TGpSvgFilterPrimitive): TArray<Double>;
begin
  Result := nil;
  if (P.Mode = 'matrix') and (Length(P.Values) = 20) then
    Exit(P.Values);
  if P.Mode = 'luminancetoalpha' then
  begin
    Result := [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0.2125, 0.7154, 0.0721, 0, 0];
    Exit;
  end;
  if Length(P.Values) <> 1 then
    Exit;
  var S := P.Values[0];
  if P.Mode = 'saturate' then
    Result := [0.213 + 0.787*S, 0.715 - 0.715*S, 0.072 - 0.072*S, 0, 0,
               0.213 - 0.213*S, 0.715 + 0.285*S, 0.072 - 0.072*S, 0, 0,
               0.213 - 0.213*S, 0.715 - 0.715*S, 0.072 + 0.928*S, 0, 0, 0,0,0,1,0]
  else if P.Mode = 'huerotate' then
  begin
    var C := Cos(DegToRad(S));
    S := Sin(DegToRad(S));
    Result := [0.213 + 0.787*C - 0.213*S, 0.715 - 0.715*C - 0.715*S, 0.072 - 0.072*C + 0.928*S, 0, 0,
               0.213 - 0.213*C + 0.143*S, 0.715 + 0.285*C + 0.140*S, 0.072 - 0.072*C - 0.283*S, 0, 0,
               0.213 - 0.213*C - 0.787*S, 0.715 - 0.715*C + 0.715*S, 0.072 + 0.928*C + 0.072*S, 0, 0, 0,0,0,1,0];
  end;
end;

function Transfer(V: Double; const F: TGpSvgTransfer): Double;
begin
  Result := V;
  if F.Mode = 'linear' then
    Result := F.Slope * V + F.Intercept
  else if F.Mode = 'gamma' then
  begin
    if (V = 0) and (F.Exponent < 0) then
      Exit(Clamp(F.Amplitude));
    Result := F.Amplitude * Power(V, EnsureRange(F.Exponent, -32, 32)) + F.Offset;
  end
  else if Length(F.Values) > 0 then
  begin
    if F.Mode = 'discrete' then
      Result := F.Values[Min(High(F.Values), Floor(V * Length(F.Values)))]
    else if F.Mode = 'table' then
    begin
      var At := V * High(F.Values);
      var I := Floor(At);
      var N := Min(I + 1, High(F.Values));
      Result := F.Values[I] + (F.Values[N] - F.Values[I]) * Frac(At);
    end;
  end;
  Result := Clamp(Result);
end;

function TGpFilterPass.At(const A: TGpFilterPixels; X, Y: Integer): TGpFilterPixel;
begin
  if (Length(A) = 0) or (X < 0) or (X >= Width) or (Y < 0) or (Y >= Height) then
    Exit(Default(TGpFilterPixel));
  Result := A[Y * Width + X];
end;

function TGpFilterPass.Sample(const A: TGpFilterPixels; X, Y: Double): TGpFilterPixel;
begin
  if (X <= -1) or (X >= Width) or (Y <= -1) or (Y >= Height) or IsNan(X) or IsNan(Y) then
    Exit(Default(TGpFilterPixel));
  var IX := Floor(X);
  var IY := Floor(Y);
  var TX := X - IX;
  var TY := Y - IY;
  var P := At(A, IX, IY);
  var Q := At(A, IX + 1, IY);
  var R := At(A, IX, IY + 1);
  var S := At(A, IX + 1, IY + 1);
  for var C := 0 to 3 do
    Result[C] := (P[C] * (1 - TX) + Q[C] * TX) * (1 - TY) + (R[C] * (1 - TX) + S[C] * TX) * TY;
end;

function TGpFilterPass.Crop(const R: TGpRectF): TGpRectF;
begin
  Result := R.TransformBounds(Map).Intersect(TGpRectF.Create(0, 0, Width, Height));
end;

function Wrap(AValue, AOrigin, ASize: Integer): Integer; inline;
begin
  Result := (AValue - AOrigin) mod ASize;
  if Result < 0 then
    Inc(Result, ASize);
  Inc(Result, AOrigin);
end;

function TGpFilterPass.Blur(const A: TGpFilterPixels; const Radius: TGpPointF;
  const Region: TGpRectF; const Edge: string): TGpFilterPixels;
var
  R: TGpRectF;

  function Tap(const Pixels: TGpFilterPixels; X, Y: Integer; Horizontal: Boolean): TGpFilterPixel;
  begin
    if (Edge = 'duplicate') or (Edge = 'wrap') then
    begin
      var First := Floor(R.Top);
      var Last := Ceil(R.Bottom) - 1;
      if Horizontal then
      begin
        First := Floor(R.Left);
        Last := Ceil(R.Right) - 1;
        if Edge = 'wrap' then X := Wrap(X, First, Last - First + 1)
        else X := EnsureRange(X, First, Last);
      end
      else if Edge = 'wrap' then Y := Wrap(Y, First, Last - First + 1)
      else Y := EnsureRange(Y, First, Last);
    end;
    Result := At(Pixels, X, Y);
  end;

  function Axis(const Pixels: TGpFilterPixels; Sigma: Double; Horizontal: Boolean): TGpFilterPixels;
  begin
    if Sigma < 0.05 then
      Exit(Pixels);
    SetLength(Result, Width * Height);
    var DX := Ord(Horizontal);
    var DY := Ord(not Horizontal);
    if Sigma <= 5 then
    begin
      var Extent := Ceil(3 * Sigma);
      var Weights: TArray<Double>;
      SetLength(Weights, Extent + 1);
      var Total := 1.0;
      Weights[0] := 1;
      for var I := 1 to Extent do
      begin
        Weights[I] := Exp(-0.5 * Sqr(I / Sigma));
        Total := Total + 2 * Weights[I];
      end;
      for var Y := 0 to Height - 1 do
        for var X := 0 to Width - 1 do
        begin
          var Acc := Default(TGpFilterPixel);
          for var J := -Extent to Extent do
          begin
            var P := Tap(Pixels, X + J * DX, Y + J * DY, Horizontal);
            for var C := 0 to 3 do
              Acc[C] := Acc[C] + P[C] * Weights[Abs(J)];
          end;
          for var C := 0 to 3 do
            Result[Y * Width + X][C] := Acc[C] / Total;
        end;
      Exit;
    end;
    // A sliding box kernel is independent of radius; three passes approximate a Gaussian.
    var Extent := Min(2048, Round(Min(2048, Sigma)));
    var Lines := Height;
    var LineLength := Width;
    if not Horizontal then
    begin
      Lines := Width;
      LineLength := Height;
    end;
    var Input := Pixels;
    for var Pass := 1 to 3 do
    begin
      if Pass > 1 then
      begin
        Input := Result;
        Result := nil;
        SetLength(Result, Width * Height);
      end;
      for var Line := 0 to Lines - 1 do
      begin
        var Acc := Default(TGpFilterPixel);
        var X := Line * DY;
        var Y := Line * DX;
        for var J := -Extent to Extent do
        begin
          var P := Tap(Input, X + J * DX, Y + J * DY, Horizontal);
          for var C := 0 to 3 do
            Acc[C] := Acc[C] + P[C];
        end;
        for var I := 0 to LineLength - 1 do
        begin
          for var C := 0 to 3 do
            Result[Y * Width + X][C] := Max(0, Acc[C] / (2 * Extent + 1));
          var First := Tap(Input, X - Extent * DX, Y - Extent * DY, Horizontal);
          var Last := Tap(Input, X + (Extent + 1) * DX, Y + (Extent + 1) * DY, Horizontal);
          for var C := 0 to 3 do
            Acc[C] := Acc[C] + Last[C] - First[C];
          Inc(X, DX);
          Inc(Y, DY);
        end;
      end;
    end;
  end;

begin
  R := Crop(Region);
  if (Length(A) = 0) or R.IsEmpty then
    Exit(nil);
  Result := Axis(A, Radius.X * Map.A, True);
  Result := Axis(Result, Radius.Y * Map.D, False);
end;

function TGpFilterPass.Morphology(const A: TGpFilterPixels; const Radius: TGpPointF;
  Dilate: Boolean): TGpFilterPixels;

  function Axis(const Input: TGpFilterPixels; Extent: Integer; Horizontal: Boolean): TGpFilterPixels;
  begin
    if (Extent <= 0) or (Length(Input) = 0) then
      Exit(Input);
    SetLength(Result, Width * Height);
    var DX := Ord(Horizontal);
    var DY := Ord(not Horizontal);
    var LengthOfLine := DX * Width + DY * Height;
    var Lines := DX * Height + DY * Width;
    var Queue: TArray<Integer>;
    SetLength(Queue, LengthOfLine + 2 * Extent);
    for var Line := 0 to Lines - 1 do
      for var C := 0 to 3 do
      begin
        var Start := Line * (DX * Width + DY);
        var Stride := DX + DY * Width;
        var Head := 0;
        var Tail := 0;
        for var I := -Extent to LengthOfLine - 1 + Extent do
        begin
          var Value := Input[Start + EnsureRange(I, 0, LengthOfLine - 1) * Stride][C];
          if (Head < Tail) and (Queue[Head] < I - 2 * Extent) then
            Inc(Head);
          while Head < Tail do
          begin
            var Previous := Input[Start + EnsureRange(Queue[Tail - 1], 0, LengthOfLine - 1) * Stride][C];
            if (Dilate and (Previous > Value)) or (not Dilate and (Previous < Value)) then
              Break;
            Dec(Tail);
          end;
          Queue[Tail] := I;
          Inc(Tail);
          if I >= Extent then
            Result[Start + (I - Extent) * Stride][C] :=
              Input[Start + EnsureRange(Queue[Head], 0, LengthOfLine - 1) * Stride][C];
        end;
      end;
  end;

begin
  Result := Axis(A, Floor(Min(Width, Radius.X * Map.A)), True);
  Result := Axis(Result, Floor(Min(Height, Radius.Y * Map.D)), False);
end;

function TGpFilterPass.Evaluate(const P: TGpSvgFilterPrimitive; const A, B: TGpFilterPixels;
  const AMerged: TGpFilterPixels): TGpFilterPixels;
var
  Matrix: TArray<Double>;
  Filtered: TGpFilterPixels;
  Tile: TGpRectF;
  DX, DY: Double;

  function Convolve(X, Y: Integer; const Input: TGpFilterPixel): TGpFilterPixel;
  begin
    if (Length(P.Values) = 0) or Tile.IsEmpty then
      Exit(Input);
    Result := Default(TGpFilterPixel);
    var Left := Floor(Tile.Left);
    var Top := Floor(Tile.Top);
    var Right := Ceil(Tile.Right) - 1;
    var Bottom := Ceil(Tile.Bottom) - 1;
    for var J := 0 to P.OrderY - 1 do
      for var I := 0 to P.OrderX - 1 do
      begin
        var TX := X + I - P.TargetX;
        var TY := Y + J - P.TargetY;
        if P.Mode = 'duplicate' then
        begin
          TX := EnsureRange(TX, Left, Right);
          TY := EnsureRange(TY, Top, Bottom);
        end
        else if P.Mode = 'wrap' then
        begin
          TX := Wrap(TX, Left, Right - Left + 1);
          TY := Wrap(TY, Top, Bottom - Top + 1);
        end
        else if (TX < Left) or (TX > Right) or (TY < Top) or (TY > Bottom) then
          Continue;
        var Pixel := At(A, TX, TY);
        if P.PreserveAlpha then
          Pixel := Straight(Pixel);
        var Weight := P.Values[(P.OrderY - 1 - J) * P.OrderX + P.OrderX - 1 - I] / P.Divisor;
        for var C := 0 to 3 do
          Result[C] := Result[C] + Pixel[C] * Weight;
      end;
    if P.PreserveAlpha then
    begin
      Result[3] := Input[3];
      for var C := 0 to 2 do
        Result[C] := Clamp(Result[C] + P.Bias) * Result[3];
    end
    else
    begin
      Result[3] := Clamp(Result[3] + P.Bias);
      for var C := 0 to 2 do
        Result[C] := Min(Result[3], Clamp(Result[C] + P.Bias));
    end;
  end;

begin
  Result := nil;
  var R := Crop(P.Region);
  if R.IsEmpty then
    Exit;
  Tile := Crop(P.TileRegion);
  DX := P.Delta.X * Map.A;
  DY := P.Delta.Y * Map.D;
  if P.Kind = gpFilterColorMatrix then
    Matrix := MatrixFor(P);
  if P.Kind in [gpFilterBlur, gpFilterDropShadow] then
    Filtered := Blur(A, P.Radius, P.TileRegion, P.Mode)
  else if P.Kind = gpFilterMorphology then
    Filtered := Morphology(A, P.Radius, P.Mode = 'dilate');
  var Color := FromColor(P.Color, P.LinearRGB);
  SetLength(Result, Width * Height);
  for var Y := Floor(R.Top) to Ceil(R.Bottom) - 1 do
    for var X := Floor(R.Left) to Ceil(R.Right) - 1 do
    begin
      var Pixel := At(A, X, Y);
      case P.Kind of
        gpFilterBlur, gpFilterMorphology: Pixel := At(Filtered, X, Y);
        gpFilterOffset: Pixel := Sample(A, X - DX, Y - DY);
        gpFilterFlood: Pixel := Color;
        gpFilterColorMatrix:
          if Length(Matrix) = 20 then
          begin
            var V := Straight(Pixel);
            for var C := 0 to 3 do
            begin
              Pixel[C] := Matrix[C * 5 + 4];
              for var J := 0 to 3 do
                Pixel[C] := Pixel[C] + V[J] * Matrix[C * 5 + J];
            end;
            Pixel := Premul(Pixel);
          end;
        gpFilterComponentTransfer:
          begin
            Pixel := Straight(Pixel);
            for var C := 0 to 3 do
              Pixel[C] := Transfer(Pixel[C], P.Transfer[C]);
            Pixel := Premul(Pixel);
          end;
        gpFilterBlend: Pixel := Blend(Pixel, At(B, X, Y), P.Mode);
        gpFilterComposite: Pixel := Composite(Pixel, At(B, X, Y), P);
        gpFilterMerge: Pixel := At(AMerged, X, Y);
        gpFilterDropShadow:
          begin
            var Shadow := Sample(Filtered, X - DX, Y - DY);
            for var C := 0 to 3 do
              Shadow[C] := Shadow[3] * Color[C];
            Pixel := Over(Pixel, Shadow);
          end;
        gpFilterTile:
          if not Tile.IsEmpty then
            Pixel := At(A, Wrap(X, Floor(Tile.Left), Ceil(Tile.Right) - Floor(Tile.Left)),
              Wrap(Y, Floor(Tile.Top), Ceil(Tile.Bottom) - Floor(Tile.Top)))
          else
            Pixel := Default(TGpFilterPixel);
        gpFilterDisplacement:
          begin
            var Dist := Straight(At(B, X, Y));
            Pixel := Sample(A, X + DX * (Dist[P.ChannelX] - 0.5), Y + DY * (Dist[P.ChannelY] - 0.5));
          end;
        gpFilterConvolve: Pixel := Convolve(X, Y, Pixel);
      end;
      var Coverage := (Min(X + 1, R.Right) - Max(X, R.Left)) * (Min(Y + 1, R.Bottom) - Max(Y, R.Top));
      if Coverage < 1 then
        for var C := 0 to 3 do
          Pixel[C] := Pixel[C] * Coverage;
      Result[Y * Width + X] := Pixel;
    end;
end;

class function TGpSvgFilterRaster.Apply(const AGraph: TGpSvgFilterGraph; const ASource: TArray<TGpRgba>;
  AWidth, AHeight: Integer; const AUserToPixels: TGpMatrix): TArray<TGpRgba>;
begin
  if Length(AGraph.Primitives) = 0 then Exit(ASource);
  var Pixels: TGpFilterPixels;
  SetLength(Pixels, Length(ASource));
  for var I := 0 to High(ASource) do Pixels[I] := ASource[I].ToPremul;
  Pixels := ApplyPremul(AGraph, Pixels, AWidth, AHeight, AUserToPixels);
  SetLength(Result, Length(Pixels));
  for var I := 0 to High(Pixels) do Result[I] := TGpRgba.FromPremul(Pixels[I]);
end;

class function TGpSvgFilterRaster.ApplyPremul(const AGraph: TGpSvgFilterGraph;
  const ASource: TArray<TGpPremulPixel>; AWidth, AHeight: Integer;
  const AUserToPixels: TGpMatrix): TArray<TGpPremulPixel>;
var
  Source: TGpFilterSurface;
  Outputs: TArray<TGpFilterSurface>;
  LastUse: TArray<Integer>;

  function Resolve(AIndex: Integer; Linear: Boolean): TGpFilterPixels;
  begin
    if AIndex >= 0 then
      Exit(InSpace(Outputs[AIndex], Linear));
    if AIndex = GpFilterSourceGraphic then
      Exit(InSpace(Source, Linear));
    if AIndex = GpFilterTransparent then
      Exit(nil);
    SetLength(Result, Length(ASource));
    if AIndex = GpFilterSourceAlpha then
      for var I := 0 to High(ASource) do
        Result[I][3] := Source.Pixels[I][3]
    else
    begin
      var Color := AGraph.FillPaint;
      if AIndex = GpFilterStrokePaint then
        Color := AGraph.StrokePaint;
      var Pixel := FromColor(Color, Linear);
      for var I := 0 to High(Result) do
        Result[I] := Pixel;
    end;
  end;

begin
  if Length(AGraph.Primitives) = 0 then
    Exit(ASource);
  Source.Pixels := ASource;
  Source.Linear := False;
  SetLength(Outputs, Length(AGraph.Primitives));
  SetLength(LastUse, Length(Outputs));
  for var I := 0 to High(LastUse) do
    LastUse[I] := I;
  for var I := 0 to High(Outputs) do
  begin
    var P := AGraph.Primitives[I];
    if P.Input >= 0 then LastUse[P.Input] := I;
    if P.Input2 >= 0 then LastUse[P.Input2] := I;
    for var Index in P.Inputs do
      if Index >= 0 then LastUse[Index] := I;
  end;
  var Pass: TGpFilterPass;
  Pass.Width := AWidth;
  Pass.Height := AHeight;
  Pass.Map := AUserToPixels;
  for var I := 0 to High(Outputs) do
  begin
    var P := AGraph.Primitives[I];
    var Merged: TGpFilterPixels := nil;
    if Length(P.Inputs) > 0 then
    begin
      SetLength(Merged, Length(ASource));
      for var Input in P.Inputs do
      begin
        var Node := Resolve(Input, P.LinearRGB);
        for var J := 0 to High(Node) do
          Merged[J] := Over(Node[J], Merged[J]);
      end;
    end;
    Outputs[I].Pixels := Pass.Evaluate(P, Resolve(P.Input, P.LinearRGB), Resolve(P.Input2, P.LinearRGB), Merged);
    Outputs[I].Linear := P.LinearRGB;
    for var J := 0 to I - 1 do
      if LastUse[J] = I then
        Outputs[J].Pixels := nil;
    if (I < High(Outputs)) and (LastUse[I] = I) then
      Outputs[I].Pixels := nil;
  end;
  Result := InSpace(Outputs[High(Outputs)], False);
end;

end.
