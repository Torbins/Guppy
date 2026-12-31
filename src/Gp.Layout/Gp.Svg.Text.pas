{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

unit Gp.Svg.Text;

{$ALIGN 8}
{$MINENUMSIZE 4}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

interface

uses
  System.Generics.Collections, Gp.Types, Gp.Layout, Gp.Text;

procedure AppendGlyphOutline(const AOutline: TGpGlyphOutline; const APlace, AToWorld: TGpMatrix;
  const APoints: TList<TGpPointF>; const AContours: TList<Integer>);

type
  TGpSvgTextLayout = class sealed
  public
    class procedure LayoutSvgText(const Root: TGpBox; const Matrix: TGpMatrix; const Viewport: TGpLayoutRect); static;
  end;

implementation

uses
  System.SysUtils, System.Math, System.StrUtils,
  Gp.Dom, Gp.Css, Gp.Style, Gp.Svg.Geometry, Gp.Svg.BoxGeometry;

procedure AppendGlyphOutline(const AOutline: TGpGlyphOutline; const APlace, AToWorld: TGpMatrix;
  const APoints: TList<TGpPointF>; const AContours: TList<Integer>);

  procedure Flatten(const A, B, C, D: TGpPointF; Depth: Integer);
  begin
    var Error1 := AToWorld.TransformVector(TGpPointF.Create(B.X - (2 * A.X + D.X) / 3,
      B.Y - (2 * A.Y + D.Y) / 3));
    var Error2 := AToWorld.TransformVector(TGpPointF.Create(C.X - (A.X + 2 * D.X) / 3,
      C.Y - (A.Y + 2 * D.Y) / 3));
    if (Depth >= 12) or ((Hypot(Error1.X, Error1.Y) <= 0.125) and (Hypot(Error2.X, Error2.Y) <= 0.125)) then
    begin
      APoints.Add(D);
      Exit;
    end;
    var AB := TGpPointF.Create((A.X + B.X) / 2, (A.Y + B.Y) / 2);
    var BC := TGpPointF.Create((B.X + C.X) / 2, (B.Y + C.Y) / 2);
    var CD := TGpPointF.Create((C.X + D.X) / 2, (C.Y + D.Y) / 2);
    var L := TGpPointF.Create((AB.X + BC.X) / 2, (AB.Y + BC.Y) / 2);
    var R := TGpPointF.Create((BC.X + CD.X) / 2, (BC.Y + CD.Y) / 2);
    var Middle := TGpPointF.Create((L.X + R.X) / 2, (L.Y + R.Y) / 2);
    Flatten(A, AB, L, Middle, Depth + 1);
    Flatten(Middle, R, CD, D, Depth + 1);
  end;

begin
  for var Contour in AOutline do
  begin
    if Length(Contour.Segments) = 0 then
      Continue;
    AContours.Add(APoints.Count);
    var Start := APlace.TransformPoint(Contour.Start);
    var Previous := Start;
    APoints.Add(Start);
    for var Segment in Contour.Segments do
    begin
      var Finish := APlace.TransformPoint(Segment.Finish);
      if Segment.Cubic then
        Flatten(Previous, APlace.TransformPoint(Segment.Control1), APlace.TransformPoint(Segment.Control2), Finish, 0)
      else
        APoints.Add(Finish);
      Previous := Finish;
    end;
    if Previous <> Start then
      APoints.Add(Start);
  end;
end;

type
  TGpSvgTextPosition = (stX, stY, stDX, stDY, stRotate);
  TGpSvgTextScope = record
    Box: TGpBox;
    Index: Integer;
    Values: array[TGpSvgTextPosition] of TArray<string>;
  end;

  TGpSvgTextSegment = record
    FromPoint, ToPoint: TGpPointF;
    StartDistance, EndDistance: Double;
  end;

  TGpSvgTextPath = record
    Segments: TArray<TGpSvgTextSegment>;
    Length, Offset: Double;
    Closed: Boolean;
    function Locate(Distance: Double; out Point: TGpPointF; out Angle: Double): Boolean;
  end;

  TGpSvgTextGlyph = record
    Box, LengthOwner: TGpBox;
    Outline: TGpGlyphOutline;
    Positioned: TGpPositionedText;
    Cluster: TGpTextCluster;
    Path, Level: Integer;
    X, Y, DX, DY, Rotation, Baseline: Double;
    Advance, GlyphAdvance, Scale: Double;
    HasX, HasY: Boolean;
  end;

function TGpSvgTextPath.Locate(Distance: Double; out Point: TGpPointF; out Angle: Double): Boolean;
begin
  Result := (System.Length(Segments) > 0) and (Distance >= 0) and (Distance <= Length);
  if not Result then
    Exit;
  var First := 0;
  var Last := High(Segments);
  while First < Last do
  begin
    var Middle := First + (Last - First) div 2;
    if Distance > Segments[Middle].EndDistance then
      First := Middle + 1
    else
      Last := Middle;
  end;
  var Segment := Segments[First];
  var Delta := Segment.ToPoint - Segment.FromPoint;
  var T := (Distance - Segment.StartDistance) / (Segment.EndDistance - Segment.StartDistance);
  Point := TGpPointF.Create(Segment.FromPoint.X + Delta.X * T, Segment.FromPoint.Y + Delta.Y * T);
  Angle := ArcTan2(Delta.Y, Delta.X);
end;

function BuildSvgTextPath(const Box: TGpBox; const Matrix: TGpMatrix;
  const Viewport: TGpLayoutRect): TGpSvgTextPath;
var
  SourceStyle: TGpComputedStyle;
  Source: TGpElement;

  function SourceLength(const Name: string; Axis: Char; Fallback: Double = 0): Double;
  begin
    var Basis := Viewport.Width;
    if Axis = 'y' then
      Basis := Viewport.Height
    else if Axis = 'r' then
      Basis := Hypot(Viewport.Width, Viewport.Height) / Sqrt(2);
    var Font := FontSizeOf(SourceStyle);
    var Value := SourceStyle.GetPropertyValue(Name);
    if Value = '' then
      Value := Source.GetAttributeOrDefault(Name, '');
    if not TGpStyle.TryResolveSvgLength(Value, Basis, Font, Font,
      Box.SvgMediaSize.X, Box.SvgMediaSize.Y, Result) then
      Result := Fallback;
  end;

begin
  Result := Default(TGpSvgTextPath);
  var Data := Box.Element.GetAttributeOrDefault('path', '');
  Source := Box.Element;
  var PathTransform := TGpMatrix.Identity;
  var Points: TArray<TGpPointF>;
  var Contours: TArray<Integer>;
  var Closed: TArray<Boolean>;
  if Data = '' then
  begin
    Source := GpSvgReference(Box.Element, GpSvgHref(Box.Element));
    if (Source = nil) or (Source.NamespaceURI <> Box.Element.NamespaceURI) then
      Exit;
    var Media := TGpCss.DefaultMediaContext;
    Media.Width := Box.SvgMediaSize.X;
    Media.Height := Box.SvgMediaSize.Y;
    SourceStyle := TGpStyle.ComputedStyleCtx(Source, Box.SvgSheets, Media);
    var Tag := Source.LocalName;
    PathTransform := TGpSvgGeometry.ParseSvgTransform(Source.GetAttributeOrDefault('transform', ''));
    var ToWorld := Matrix * PathTransform;
    if Tag = 'path' then
      Data := TGpSvgGeometry.SvgPathData(SourceStyle.GetPropertyValue('d'))
    else if Tag = 'rect' then
      Points := TGpSvgGeometry.SvgRectOutline(ToWorld, SourceLength('x', 'x'), SourceLength('y', 'y'),
        SourceLength('width', 'x'), SourceLength('height', 'y'), SourceLength('rx', 'x', -1),
        SourceLength('ry', 'y', -1))
    else if (Tag = 'circle') or (Tag = 'ellipse') then
    begin
      var RX := SourceLength('r', 'r');
      var RY := RX;
      if Tag = 'ellipse' then
      begin
        RX := SourceLength('rx', 'x', -1);
        RY := SourceLength('ry', 'y', -1);
        if RX < 0 then RX := RY;
        if RY < 0 then RY := RX;
      end;
      if (RX > 0) and (RY > 0) then
      begin
        Points := TGpSvgGeometry.SvgEllipseArc(ToWorld, TGpPointF.Create(SourceLength('cx', 'x'), SourceLength('cy', 'y')),
          TGpPointF.Create(RX, 0), TGpPointF.Create(0, RY), 0, 2 * Pi);
        Points[High(Points)] := Points[0];
      end;
    end
    else if Tag = 'line' then
      Points := [TGpPointF.Create(SourceLength('x1', 'x'), SourceLength('y1', 'y')),
        TGpPointF.Create(SourceLength('x2', 'x'), SourceLength('y2', 'y'))]
    else if (Tag = 'polyline') or (Tag = 'polygon') then
      Points := TGpSvgGeometry.SvgPolygonOutline(Source.GetAttributeOrDefault('points', ''), Tag = 'polygon');
    if System.Length(Points) > 0 then
    begin
      Contours := [0];
      Closed := [MatchText(Tag, ['rect', 'circle', 'ellipse', 'polygon'])];
    end;
  end;
  if Data <> '' then
    TGpSvgGeometry.AppendSvgSampledPath(Data, Matrix * PathTransform, Points, Contours, Closed, nil);
  if System.Length(Points) < 2 then
    Exit;
  SetLength(Result.Segments, System.Length(Points) - 1);
  var Count := 0;
  var Reverse := Box.Element.GetAttributeOrDefault('side', '') = 'right';
  for var K := 0 to High(Contours) do
  begin
    var C := K;
    if Reverse then C := High(Contours) - K;
    var First := Contours[C];
    var Last := High(Points);
    if C < High(Contours) then
      Last := Contours[C + 1] - 1;
    for var I := First to Last - 1 do
    begin
      var A := I;
      var B := I + 1;
      if Reverse then
      begin
        A := Last - (I - First);
        B := A - 1;
      end;
      var P := PathTransform.TransformPoint(Points[A]);
      var Q := PathTransform.TransformPoint(Points[B]);
      var Distance := Hypot(Q.X - P.X, Q.Y - P.Y);
      if Distance <= 0 then
        Continue;
      Result.Segments[Count].FromPoint := P;
      Result.Segments[Count].ToPoint := Q;
      Result.Segments[Count].StartDistance := Result.Length;
      Result.Length := Result.Length + Distance;
      Result.Segments[Count].EndDistance := Result.Length;
      Inc(Count);
    end;
  end;
  SetLength(Result.Segments, Count);
  Result.Closed := (System.Length(Closed) = 1) and Closed[0];
  var DeclaredLength := TGpSvgBoxGeometry.SvgLength(Box, Source.GetAttributeOrDefault('pathLength', ''), -1, -1);
  var OffsetText := Trim(Box.Element.GetAttributeOrDefault('startOffset', ''));
  Result.Offset := TGpSvgBoxGeometry.SvgLength(Box, OffsetText, 0, Result.Length);
  if (DeclaredLength > 0) and not OffsetText.EndsWith('%') then
    Result.Offset := Result.Offset * (Result.Length / DeclaredLength);
end;

class procedure TGpSvgTextLayout.LayoutSvgText(const Root: TGpBox; const Matrix: TGpMatrix; const Viewport: TGpLayoutRect);
const
  Names: array[TGpSvgTextPosition] of string = ('x', 'y', 'dx', 'dy', 'rotate');
var
  Engine: TGpTextEngine;
  Outliner: IGpFontOutlineSink;
  Glyphs: TList<TGpSvgTextGlyph>;
  Paths: TList<TGpSvgTextPath>;
  Scopes: TList<TGpSvgTextScope>;
  Points: TList<TGpPointF>;
  Contours: TList<Integer>;
  HasText, PendingSpace: Boolean;
  Basis: Double;
  ToRoot: TGpMatrix;
  RootLeft, RootTop, RootRight, RootBottom: Double;
  HasBounds, InvertibleRoot: Boolean;

  function Normalize(const Raw: string; Preserve: Boolean): string;
  begin
    SetLength(Result, Length(Raw) + 1);
    var Count := 0;
    for var Character in Raw do
    begin
      var Ch := Character;
      if CharInSet(Ch, [' ', #9, #10, #12, #13]) then
      begin
        if not Preserve then
        begin
          PendingSpace := HasText;
          Continue;
        end;
        Ch := ' ';
      end;
      if PendingSpace then
      begin
        Inc(Count);
        Result[Count] := ' ';
        PendingSpace := False;
      end;
      Inc(Count);
      Result[Count] := Ch;
      HasText := True;
    end;
    SetLength(Result, Count);
  end;

  procedure ReadPositions(var Glyph: TGpSvgTextGlyph; ACharacters: Integer = 1);
  var
    Assigned: set of TGpSvgTextPosition;
  begin
    Assigned := [];
    for var I := Scopes.Count - 1 downto 0 do
    begin
      var Scope := Scopes[I];
      for var Part := Low(TGpSvgTextPosition) to High(TGpSvgTextPosition) do
      begin
        if (Part in Assigned) or (Length(Scope.Values[Part]) = 0) then
          Continue;
        var Offset := Scope.Index;
        if Part = stRotate then
          Offset := Min(Offset, High(Scope.Values[Part]));
        if Offset > High(Scope.Values[Part]) then
          Continue;
        var Value := Scope.Values[Part][Offset];
        Include(Assigned, Part);
        case Part of
          stX: Glyph.X := TGpSvgBoxGeometry.SvgLength(Scope.Box, Value, 0, Viewport.Width);
          stY: Glyph.Y := TGpSvgBoxGeometry.SvgLength(Scope.Box, Value, 0, Viewport.Height);
          stDX: Glyph.DX := TGpSvgBoxGeometry.SvgLength(Scope.Box, Value, 0, Viewport.Width);
          stDY: Glyph.DY := TGpSvgBoxGeometry.SvgLength(Scope.Box, Value, 0, Viewport.Height);
          stRotate: Glyph.Rotation := TGpSvgGeometry.SvgAngle(Value);
        end;
      end;
      Inc(Scope.Index, ACharacters);
      Scopes[I] := Scope;
    end;
    Glyph.HasX := stX in Assigned;
    Glyph.HasY := stY in Assigned;
  end;

  function BaselineOffset(const Box: TGpBox; const Request: TGpFontRequest;
    const Positioned: TGpPositionedText): Double;
  begin
    var Baseline := StyleLowerOf(Box.Style, 'alignment-baseline');
    if (Baseline = '') or (Baseline = 'baseline') then
      Baseline := StyleLowerOf(Box.Style, 'dominant-baseline');
    Result := 0;
    if MatchText(Baseline, ['', 'auto', 'baseline', 'alphabetic']) then
      Exit;
    var Ascent, Descent: Double;
    if Positioned.Run.Face <> nil then
    begin
      Ascent := Positioned.Run.Metrics.Ascent;
      Descent := Positioned.Run.Metrics.Descent;
    end
    else
      Engine.FontMetrics(Request, Ascent, Descent);
    if MatchText(Baseline, ['text-before-edge', 'before-edge', 'text-top']) then
      Result := Ascent
    else if MatchText(Baseline, ['text-after-edge', 'after-edge', 'text-bottom', 'ideographic']) then
      Result := -Descent
    else if Baseline = 'central' then
      Result := (Ascent - Descent) / 2
    else if Baseline = 'middle' then
      Result := Request.SizePx / 4
    else if Baseline = 'hanging' then
      Result := Ascent * 0.8
    else if Baseline = 'mathematical' then
      Result := Ascent / 2;
  end;

  procedure ShapeRun(const Box: TGpBox; const ToWorld: TGpMatrix; Path: Integer;
    Preserve: Boolean; BaselineShift: Double);

    procedure ReorderChunk(First, After: Integer);
    begin
      var Anchor := Glyphs[First];
      var Highest := 0;
      for var I := First to After - 1 do
        Highest := Max(Highest, Glyphs[I].Level);
      var Entry := Anchor;
      Entry.HasX := False;
      Entry.HasY := False;
      Glyphs[First] := Entry;
      // UAX #9 L2 operates on clusters; glyphs inside each cluster stay in visual order.
      for var Level := Highest downto 1 do
      begin
        var I := First;
        while I < After do
        begin
          if Glyphs[I].Level < Level then
          begin
            Inc(I);
            Continue;
          end;
          var Start := I;
          while (I < After) and (Glyphs[I].Level >= Level) do Inc(I);
          for var J := 0 to (I - Start) div 2 - 1 do
            Glyphs.Exchange(Start + J, I - 1 - J);
        end;
      end;
      Entry := Glyphs[First];
      Entry.HasX := Anchor.HasX;
      Entry.HasY := Anchor.HasY;
      Entry.X := Anchor.X;
      Entry.Y := Anchor.Y;
      Glyphs[First] := Entry;
    end;

    function TryPositioned(const Request: TGpFontRequest; const Text: string;
      LetterSpacing, WordSpacing: Double): Boolean;
    begin
      var Shaper := TGpTextEngine.Shared;
      if not Assigned(Shaper.PositionedFonts) then
        Exit(False);
      var Levels := TGpBidi.Utf16Levels(Text, StyleLowerOf(Box.Style, 'direction'));
      var Breaks := TGpTextSegmenter.GraphemeBreaks(Text) + [Length(Text)];
      var Start := 0;
      var Pending := TList<TGpSvgTextGlyph>.Create;
      try
        for var After in Breaks do
        begin
          if (After < Length(Text)) and (Levels[After] = Levels[Start]) then
            Continue;
          var Direction := gtdLeftToRight;
          if Odd(Levels[Start]) then Direction := gtdRightToLeft;
          var Positioned: TGpPositionedText;
          if not Shaper.TryLayoutPositioned(Request, Copy(Text, Start + 1, After - Start), Direction, Positioned) then
            Exit(False);
          var Baseline := BaselineOffset(Box, Request, Positioned) - BaselineShift;
          for var Cluster in Positioned.Clusters do
          begin
            var Glyph := Default(TGpSvgTextGlyph);
            Glyph.Box := Box;
            Glyph.Path := Path;
            Glyph.Level := Levels[Start];
            Glyph.Baseline := Baseline;
            Glyph.Scale := 1;
            Glyph.Positioned := Positioned;
            Glyph.Cluster := Cluster;
            Glyph.GlyphAdvance := Cluster.Right - Cluster.Left;
            Glyph.Advance := Glyph.GlyphAdvance + LetterSpacing;
            if Text[Start + Cluster.Start + 1] = ' ' then
              Glyph.Advance := Glyph.Advance + WordSpacing;
            Pending.Add(Glyph);
          end;
          Start := After;
        end;
        var First := Glyphs.Count;
        for var Glyph in Pending do
        begin
          var Entry := Glyph;
          var Characters := 0;
          for var I := Entry.Cluster.Start + 1 to Entry.Cluster.Finish do
            if (Ord(Entry.Positioned.Run.Text[I]) < $DC00) or (Ord(Entry.Positioned.Run.Text[I]) > $DFFF) then
              Inc(Characters);
          ReadPositions(Entry, Characters);
          Glyphs.Add(Entry);
        end;
        Start := First;
        for var I := First + 1 to Glyphs.Count do
          if (I = Glyphs.Count) or Glyphs[I].HasX or Glyphs[I].HasY then
          begin
            ReorderChunk(Start, I);
            Start := I;
          end;
        Result := True;
      finally
        Pending.Free;
      end;
    end;

  begin
    Box.SvgGeometry^.Points := nil;
    Box.SvgGeometry^.Contours := nil;
    Box.SvgGeometry^.StrokePoints := nil;
    Box.SvgGeometry^.StrokeContours := nil;
    Box.SetSvgLayoutRect(Default(TGpLayoutRect));
    Box.SvgGeometry^.HitBounds := Box.Rect;
    Box.SvgGeometry^.Matrix := ToWorld;
    Box.SvgGeometry^.Viewport := Viewport;
    var Text := Normalize(Box.Text, Preserve);
    if Text = '' then
      Exit;
    var Request := InlineFontRequest(Box.Style);
    if Request.SizePx <= 0 then
      Exit;
    var LetterSpacing := TGpSvgBoxGeometry.SvgLength(Box, Box.Style.GetPropertyValue('letter-spacing'), 0, Request.SizePx);
    var WordSpacing := TGpSvgBoxGeometry.SvgLength(Box, Box.Style.GetPropertyValue('word-spacing'), 0, Request.SizePx);
    if TryPositioned(Request, Text, LetterSpacing, WordSpacing) then
      Exit;
    var Shaped := Engine.ShapeText(Request, Text);
    var Outlines := Outliner.Outlines(Shaped);
    var Baseline := BaselineOffset(Box, Request, Default(TGpPositionedText)) - BaselineShift;
    var Utf16Glyphs := Length(Shaped.Advances) = Length(Text);
    var Offset := 1;
    var Index := 0;
    while (Offset <= Length(Text)) and (Index < Length(Shaped.Advances)) do
    begin
      var Glyph := Default(TGpSvgTextGlyph);
      Glyph.Box := Box;
      Glyph.Path := Path;
      Glyph.Baseline := Baseline;
      Glyph.Scale := 1;
      Glyph.Advance := Shaped.Advances[Index];
      if Index < Length(Outlines) then
        Glyph.Outline := Outlines[Index];
      if Text[Offset] = ' ' then
        Glyph.Advance := Glyph.Advance + WordSpacing;
      if (Offset < Length(Text)) and (Ord(Text[Offset]) >= $D800) and (Ord(Text[Offset]) <= $DBFF) and
        (Ord(Text[Offset + 1]) >= $DC00) and (Ord(Text[Offset + 1]) <= $DFFF) then
      begin
        Inc(Offset);
        if Utf16Glyphs and (Index < High(Shaped.Advances)) then
        begin
          Inc(Index);
          Glyph.Advance := Glyph.Advance + Shaped.Advances[Index];
        end;
      end;
      Glyph.GlyphAdvance := Glyph.Advance;
      Glyph.Advance := Glyph.Advance + LetterSpacing;
      ReadPositions(Glyph);
      Glyphs.Add(Glyph);
      Inc(Offset);
      Inc(Index);
    end;
  end;

  procedure AdjustLength(const Box: TGpBox; First: Integer);

    function CanAdjustGap(const Previous, Next: TGpSvgTextGlyph): Boolean;
    begin
      Result := not (Next.HasX or Next.HasY) and (Next.Path = Previous.Path) and
        ((Next.LengthOwner = nil) or (Next.LengthOwner <> Previous.LengthOwner));
    end;

  begin
    var Target := TGpSvgBoxGeometry.SvgLength(Box, Box.Element.GetAttributeOrDefault('textLength', ''), -1, Viewport.Width);
    if (Target < 0) or (First >= Glyphs.Count) then
      Exit;
    var Natural := 0.0;
    var Gaps := 0;
    for var I := First to Glyphs.Count - 1 do
    begin
      var G := Glyphs[I];
      Natural := Natural + G.Advance;
      if (I > First) and not (G.HasX or G.HasY) and (G.Path = Glyphs[I - 1].Path) then
      begin
        Natural := Natural + G.DX;
        if CanAdjustGap(Glyphs[I - 1], G) then
          Inc(Gaps);
      end;
    end;
    if Box.Element.GetAttributeOrDefault('lengthAdjust', '') = 'spacingAndGlyphs' then
    begin
      if Natural <= 0 then
        Exit;
      var Factor := Target / Natural;
      for var I := First to Glyphs.Count - 1 do
      begin
        var G := Glyphs[I];
        G.Scale := G.Scale * Factor;
        G.Advance := G.Advance * Factor;
        G.GlyphAdvance := G.GlyphAdvance * Factor;
        if (I > First) and not G.HasX then
          G.DX := G.DX * Factor;
        G.LengthOwner := Box;
        Glyphs[I] := G;
      end;
    end
    else if Gaps > 0 then
    begin
      var Extra := (Target - Natural) / Gaps;
      for var I := First + 1 to Glyphs.Count - 1 do
      begin
        var Next := Glyphs[I];
        var G := Glyphs[I - 1];
        if not CanAdjustGap(G, Next) then
          Continue;
        G.Advance := G.Advance + Extra;
        Glyphs[I - 1] := G;
      end;
      for var I := First to Glyphs.Count - 1 do
      begin
        var G := Glyphs[I];
        G.LengthOwner := Box;
        Glyphs[I] := G;
      end;
    end;
  end;

  procedure Collect(const Box: TGpBox; const ToWorld: TGpMatrix; Path: Integer;
    XmlPreserve: Boolean; BaselineShift: Double);
  begin
    if Box.Kind = gpBoxNone then
      Exit;
    var Parent := Box = Root;
    if not Parent and not TGpSvgGeometry.IsSvgTextContainer(Box.Element) and (TGpSvgGeometry.ElemTagLower(Box.Element) <> 'a') then
      Exit;
    var Local := ToWorld;
    if not Parent then
      Local := Local * TGpSvgBoxGeometry.SvgElementTransform(Box, Viewport);
    Box.SvgGeometry^.Matrix := Local;
    Box.SvgGeometry^.Viewport := Viewport;
    var Space := Box.Element.GetAttributeNS('http://www.w3.org/XML/1998/namespace', 'space');
    if Space <> '' then
      XmlPreserve := Space = 'preserve';
    var Preserve := XmlPreserve or MatchText(StyleLowerOf(Box.Style, 'white-space'), ['pre', 'pre-wrap', 'break-spaces']);
    var Shift := StyleLowerOf(Box.Style, 'baseline-shift');
    var FontSize := FontSizeOf(Box.Style);
    if Shift = 'super' then
      BaselineShift := BaselineShift + FontSize * 0.4
    else if Shift = 'sub' then
      BaselineShift := BaselineShift - FontSize * 0.2
    else
      BaselineShift := BaselineShift + TGpSvgBoxGeometry.SvgLength(Box, Shift, 0, FontSize);
    if TGpSvgGeometry.ElemTagLower(Box.Element) = 'textpath' then
    begin
      Path := Paths.Count;
      Paths.Add(BuildSvgTextPath(Box, Local, Viewport));
    end;
    var Scope := Default(TGpSvgTextScope);
    Scope.Box := Box;
    for var Part := Low(TGpSvgTextPosition) to High(TGpSvgTextPosition) do
      Scope.Values[Part] := TGpSvgGeometry.SvgTokens(Box.Element.GetAttributeOrDefault(Names[Part], ''));
    Scopes.Add(Scope);
    var First := Glyphs.Count;
    for var I := 0 to Box.ChildCount - 1 do
    begin
      var Child := Box.Child(I);
      if Child.IsSvgTextRun then
        ShapeRun(Child, Local, Path, Preserve, BaselineShift)
      else
        Collect(Child, Local, Path, XmlPreserve, BaselineShift);
    end;
    AdjustLength(Box, First);
    Scopes.Delete(Scopes.Count - 1);
  end;

  procedure AddOutline(const Glyph: TGpSvgTextGlyph; const At: TGpPointF; Angle: Double);
  begin
    if Glyph.Scale <= 0 then
      Exit;
    var Place := TGpMatrix.Translation(At.X, At.Y) * TGpMatrix.Rotation(Angle) *
      TGpMatrix.Scaling(Glyph.Scale, 1);
    if Glyph.Positioned.Run.Face <> nil then
    begin
      for var I := Glyph.Cluster.FirstGlyph to Glyph.Cluster.FirstGlyph + Glyph.Cluster.GlyphCount - 1 do
      begin
        var Origin := Glyph.Positioned.Origins[I];
        AppendGlyphOutline(Glyph.Positioned.Outlines[I],
          Place * TGpMatrix.Translation(Origin.X - Glyph.Cluster.Left, Origin.Y),
          Glyph.Box.SvgMatrix, Points, Contours);
      end;
    end
    else
      AppendGlyphOutline(Glyph.Outline, Place, Glyph.Box.SvgMatrix, Points, Contours);
  end;

  procedure FinishRun(const Box: TGpBox);
  begin
    if (Box <> nil) and (Points.Count > 0) then
    begin
      var Local := Points.ToArray;
      Box.SvgGeometry^.LocalBounds := TGpSvgGeometry.BoundsOf(Local);
      Box.SvgGeometry^.Contours := Contours.ToArray;
      SetLength(Box.SvgGeometry^.Points, Length(Local));
      for var I := 0 to High(Local) do
      begin
        Box.SvgGeometry^.Points[I] := Box.SvgMatrix.TransformPoint(Local[I]);
        if not InvertibleRoot then
          Continue;
        var P := ToRoot.TransformPoint(Box.SvgGeometry^.Points[I]);
        if not HasBounds then
        begin
          RootLeft := P.X;
          RootRight := P.X;
          RootTop := P.Y;
          RootBottom := P.Y;
          HasBounds := True;
        end
        else
        begin
          RootLeft := Min(RootLeft, P.X);
          RootRight := Max(RootRight, P.X);
          RootTop := Min(RootTop, P.Y);
          RootBottom := Max(RootBottom, P.Y);
        end;
      end;
      Box.SetSvgLayoutRect(TGpSvgGeometry.BoundsOf(Box.SvgGeometry^.Points));
      Box.SvgGeometry^.HitBounds := Box.Rect;
      var Closed: TArray<Boolean>;
      SetLength(Closed, Contours.Count);
      for var I := 0 to High(Closed) do
        Closed[I] := True;
      TGpSvgBoxGeometry.BuildSvgStroke(Box, Local, Closed, TGpSvgBoxGeometry.SvgLength(Box, Box.Style.GetPropertyValue('stroke-width'), 1, Basis), Basis);
    end;
    Points.Clear;
    Contours.Clear;
  end;

  procedure PlaceGlyphs;
  begin
    var Current: TGpBox := nil;
    var Cursor := Default(TGpPointF);
    var ChunkOffset := 0.0;
    var CircuitStart := 0.0;
    var ChunkEnd := 0;
    var PathIndex := -1;
    var Path := Default(TGpSvgTextPath);
    for var I := 0 to Glyphs.Count - 1 do
    begin
      var G := Glyphs[I];
      if G.Box <> Current then
      begin
        FinishRun(Current);
        Current := G.Box;
      end;
      if G.Path <> PathIndex then
      begin
        PathIndex := G.Path;
        if PathIndex >= 0 then
        begin
          Path := Paths[PathIndex];
          Cursor := TGpPointF.Create(Path.Offset, 0);
        end
        else if Length(Path.Segments) > 0 then
          Cursor := Path.Segments[High(Path.Segments)].ToPoint;
      end;
      if G.HasX then
      begin
        Cursor.X := G.X;
        if PathIndex >= 0 then
          Cursor.X := Path.Offset + G.X;
      end;
      if G.HasY then Cursor.Y := G.Y;
      Cursor.X := Cursor.X + G.DX;
      Cursor.Y := Cursor.Y + G.DY;
      if I = ChunkEnd then
      begin
        ChunkEnd := I + 1;
        var Width := G.Advance;
        while ChunkEnd < Glyphs.Count do
        begin
          var Next := Glyphs[ChunkEnd];
          if Next.HasX or Next.HasY or (Next.Path <> PathIndex) then
            Break;
          Width := Width + Next.DX + Next.Advance;
          Inc(ChunkEnd);
        end;
        var Anchor := StyleLowerOf(G.Box.Style, 'text-anchor');
        var RTL := StyleLowerOf(G.Box.Style, 'direction') = 'rtl';
        ChunkOffset := 0;
        CircuitStart := Path.Offset;
        if Anchor = 'middle' then
        begin
          ChunkOffset := -Width / 2;
          CircuitStart := CircuitStart - Path.Length / 2;
        end
        else if (Anchor = 'end') xor RTL then
        begin
          ChunkOffset := -Width;
          CircuitStart := CircuitStart - Path.Length;
        end;
      end;
      var Position := TGpPointF.Create(Cursor.X + ChunkOffset, Cursor.Y + G.Baseline);
      if PathIndex < 0 then
        AddOutline(G, Position, G.Rotation)
      else
      begin
        var Angle: Double;
        var Center: TGpPointF;
        var Distance := Position.X + G.GlyphAdvance / 2;
        var OnCircuit := True;
        if Path.Closed and (Path.Length > 0) then
        begin
          OnCircuit := (Distance >= CircuitStart) and (Distance <= CircuitStart + Path.Length);
          Distance := Frac(Distance / Path.Length) * Path.Length;
          if Distance < 0 then Distance := Distance + Path.Length;
        end;
        if OnCircuit and Path.Locate(Distance, Center, Angle) then
        begin
          var Anchor := TGpMatrix.Translation(Center.X, Center.Y) * TGpMatrix.Rotation(Angle);
          Position := Anchor.TransformPoint(TGpPointF.Create(-G.GlyphAdvance / 2, Position.Y));
          AddOutline(G, Position, Angle + G.Rotation);
        end;
      end;
      Cursor.X := Cursor.X + G.Advance;
    end;
    FinishRun(Current);
  end;

  procedure UpdateBounds(const Box: TGpBox);
  begin
    if Box.IsSvgTextRun or (Box.Kind = gpBoxNone) then
      Exit;
    Box.SetSvgLayoutRect(Default(TGpLayoutRect));
    for var I := 0 to Box.ChildCount - 1 do
    begin
      var Child := Box.Child(I);
      UpdateBounds(Child);
      var R := Child.Rect;
      if R.IsEmpty then
        Continue;
      if Box.Rect.IsEmpty then
        Box.SetSvgLayoutRect(R)
      else
      begin
        var Left := Min(Box.Rect.Left, R.Left);
        var Top := Min(Box.Rect.Top, R.Top);
        Box.SetSvgLayoutRect(TGpLayoutRect.Create(Left, Top,
          Max(Box.Rect.Right, R.Right) - Left, Max(Box.Rect.Bottom, R.Bottom) - Top));
      end;
    end;
    Box.SvgGeometry^.HitBounds := Box.Rect;
  end;

begin
  Engine := TGpTextEngine.ForOutlines;
  if not Supports(Engine.Sink, IGpFontOutlineSink, Outliner) then
    Exit;
  Glyphs := TList<TGpSvgTextGlyph>.Create;
  Paths := TList<TGpSvgTextPath>.Create;
  Scopes := TList<TGpSvgTextScope>.Create;
  Points := TList<TGpPointF>.Create;
  Contours := TList<Integer>.Create;
  try
    HasText := False;
    PendingSpace := False;
    HasBounds := False;
    InvertibleRoot := Matrix.TryInverse(ToRoot);
    Basis := Hypot(Viewport.Width, Viewport.Height) / Sqrt(2);
    Root.SvgGeometry^.Viewport := Viewport;
    Root.SvgGeometry^.LocalBounds := Default(TGpLayoutRect);
    var Preserve := False;
    var Ancestor := Root.Element.ParentElement;
    while Ancestor <> nil do
    begin
      var Space := Ancestor.GetAttributeNS('http://www.w3.org/XML/1998/namespace', 'space');
      if Space <> '' then
      begin
        Preserve := Space = 'preserve';
        Break;
      end;
      Ancestor := Ancestor.ParentElement;
    end;
    Collect(Root, Matrix, -1, Preserve, 0);
    PlaceGlyphs;
    UpdateBounds(Root);
    if HasBounds then
      Root.SvgGeometry^.LocalBounds := TGpLayoutRect.Create(RootLeft, RootTop, RootRight - RootLeft, RootBottom - RootTop);
  finally
    Contours.Free;
    Points.Free;
    Scopes.Free;
    Paths.Free;
    Glyphs.Free;
  end;
end;

end.
