{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

unit Gp.Render.GlyphAtlas;

{$ALIGN 8}
{$MINENUMSIZE 4}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}

interface

uses
  System.SysUtils, Gp.Types, Gp.Text;

type
  IGpGlyphAtlasPage = interface
    ['{60AC8E89-4BD5-42D8-A111-B1F05519F684}']
    function Generation: UInt64;
    function Side: Integer;
    function CopyPixels: TBytes;
    function CopySamples: TArray<Word>;
  end;

  TGpGlyphMask = record
    Page: IGpGlyphAtlasPage;
    X, Y, Width, Height: Integer;
    LeftBearing, TopBearing: Integer;
  end;

  TGpGlyphAtlas = class
  strict private
    type
      TPageRef = record
        Keep: IGpGlyphAtlasPage;
        Instance: TObject;
      end;
    var
      FPages: TArray<TPageRef>;
      FOpenPage: TObject;
      FNextGeneration, FUse: UInt64;
      FSide, FMaxPages: Integer;
    function OpenPage: Boolean;
  public
    // Capture and packing run on one owner thread. Sealed pages are immutable.
    constructor Create(APageSide: Integer = 256; AMaxPages: Integer = 8);
    procedure Seal;
    function TryMask(const ARun: TGpPositionedGlyphRun; AGlyph: UInt32;
      const AOutline: TGpGlyphOutline; AScale: Double; const APhase: TGpPointF;
      out AMask: TGpGlyphMask): Boolean;
  end;

implementation

uses
  System.Math, System.Generics.Collections, Gp.Svg.Text, Gp.Svg.Geometry;

type
  TSlot = record
    Face: IGpPositionedFontFace; // prevents identity reuse while the page is cached
    X, Y, Width, Height, LeftBearing, TopBearing: Integer;
  end;

  TPage = class(TInterfacedObject, IGpGlyphAtlasPage)
  public
    Id, LastUse: UInt64;
    Size, NextX, NextY, RowHeight: Integer;
    Samples: TArray<Word>;
    Slots: TDictionary<string, TSlot>;
    constructor Create(AId: UInt64; ASize: Integer);
    destructor Destroy; override;
    function Generation: UInt64;
    function Side: Integer;
    function CopyPixels: TBytes;
    function CopySamples: TArray<Word>;
    function Pack(var ASlot: TSlot; const ASamples: TArray<Word>): Boolean;
  end;

constructor TPage.Create(AId: UInt64; ASize: Integer);
begin
  inherited Create;
  Id := AId;
  Size := ASize;
  SetLength(Samples, ASize * ASize);
  Slots := TDictionary<string, TSlot>.Create;
end;

destructor TPage.Destroy;
begin
  Slots.Free;
  inherited;
end;

function TPage.Generation: UInt64;
begin
  Result := Id;
end;

function TPage.Side: Integer;
begin
  Result := Size;
end;

function TPage.CopyPixels: TBytes;
begin
  SetLength(Result, Length(Samples));
  for var I := 0 to High(Samples) do
  begin
    var Bits := Samples[I];
    var Hits := 0;
    while Bits <> 0 do
    begin
      Inc(Hits);
      Bits := Bits and (Bits - 1);
    end;
    Result[I] := Round(Hits * (255 / 16));
  end;
end;

function TPage.CopySamples: TArray<Word>;
begin
  Result := Copy(Samples);
end;

function TPage.Pack(var ASlot: TSlot; const ASamples: TArray<Word>): Boolean;
begin
  var W := ASlot.Width + 2;
  var H := ASlot.Height + 2;
  var X := NextX;
  var Y := NextY;
  if X + W > Size then
  begin
    X := 0;
    Inc(Y, RowHeight);
  end;
  if Y + H > Size then Exit(False);
  if Y <> NextY then RowHeight := 0;
  NextX := X + W;
  NextY := Y;
  RowHeight := Max(RowHeight, H);
  ASlot.X := X + 1;
  ASlot.Y := Y + 1;
  for var Row := 0 to ASlot.Height - 1 do
    Move(ASamples[Row * ASlot.Width],
      Samples[(ASlot.Y + Row) * Size + ASlot.X], ASlot.Width * SizeOf(Word));
  Result := True;
end;

constructor TGpGlyphAtlas.Create(APageSide, AMaxPages: Integer);
begin
  inherited Create;
  FSide := EnsureRange(APageSide, 16, 1024);
  FMaxPages := EnsureRange(AMaxPages, 1, 32);
end;

procedure TGpGlyphAtlas.Seal;
begin
  FOpenPage := nil;
end;

function TGpGlyphAtlas.OpenPage: Boolean;
begin
  var Index := Length(FPages);
  if Index = FMaxPages then
  begin
    Index := -1;
    for var I := 0 to High(FPages) do
    begin
      var Page := TPage(FPages[I].Instance);
      if (Page.RefCount = 1) and
        ((Index < 0) or (Page.LastUse < TPage(FPages[Index].Instance).LastUse)) then
        Index := I;
    end;
    if Index < 0 then Exit(False);
  end;
  Inc(FNextGeneration);
  var Page := TPage.Create(FNextGeneration, FSide);
  var Keep: IGpGlyphAtlasPage := Page;
  if Index = Length(FPages) then SetLength(FPages, Index + 1);
  FPages[Index].Keep := Keep;
  FPages[Index].Instance := Page;
  FOpenPage := Page;
  Result := True;
end;

function Bits(AValue: Double): string;
begin
  var Value: UInt64;
  Move(AValue, Value, SizeOf(Value));
  Result := IntToHex(Value, 16);
end;

function MakeKey(const ARun: TGpPositionedGlyphRun; AGlyph: UInt32;
  AScale: Double; const APhase: TGpPointF): string;
begin
  Result := IntToHex(NativeUInt(Pointer(ARun.Face)), SizeOf(Pointer) * 2) +
    IntToHex(AGlyph, 8) + Bits(ARun.SizePx) + Bits(AScale) + Bits(APhase.X) + Bits(APhase.Y);
  for var Axis in ARun.Variations do
    Result := Result + IntToHex(Axis.Tag, 8) + Bits(Axis.Value);
end;

function Rasterize(const AOutline: TGpGlyphOutline; AScale: Double; const APhase: TGpPointF;
  AMaxSide: Integer; out ASlot: TSlot; out AMasks: TArray<Word>): Boolean;
const
  Samples = 4;
begin
  Result := False;
  var Matrix := TGpMatrix.Translation(APhase.X, APhase.Y) * TGpMatrix.Scaling(AScale, AScale);
  // Bound all control points before flattening so bad input cannot grow a mask.
  var Segments: Integer := 0;
  for var Contour in AOutline do
  begin
    if Length(Contour.Segments) >= 4096 - Segments then Exit;
    Inc(Segments, 1 + Length(Contour.Segments));
    var P := Matrix.TransformPoint(Contour.Start);
    if not ((Abs(P.X) <= AMaxSide * 2) and (Abs(P.Y) <= AMaxSide * 2)) then Exit;
    for var Segment in Contour.Segments do
    begin
      P := Matrix.TransformPoint(Segment.Finish);
      if not ((Abs(P.X) <= AMaxSide * 2) and (Abs(P.Y) <= AMaxSide * 2)) then Exit;
      if Segment.Cubic then
      begin
        P := Matrix.TransformPoint(Segment.Control1);
        if not ((Abs(P.X) <= AMaxSide * 2) and (Abs(P.Y) <= AMaxSide * 2)) then Exit;
        P := Matrix.TransformPoint(Segment.Control2);
        if not ((Abs(P.X) <= AMaxSide * 2) and (Abs(P.Y) <= AMaxSide * 2)) then Exit;
      end;
    end;
  end;
  var Points := TList<TGpPointF>.Create;
  try
    var Contours := TList<Integer>.Create;
    try
      AppendGlyphOutline(AOutline, Matrix, TGpMatrix.Identity, Points, Contours);
      if Points.Count = 0 then Exit(True);
      var Path := Points.ToArray;
      var Starts := Contours.ToArray;
      var Bounds := TGpSvgGeometry.BoundsOf(Path);
      ASlot.LeftBearing := Floor(Bounds.Left);
      ASlot.TopBearing := Floor(Bounds.Top);
      ASlot.Width := Ceil(Bounds.Right) - ASlot.LeftBearing;
      ASlot.Height := Ceil(Bounds.Bottom) - ASlot.TopBearing;
      if (ASlot.Width > AMaxSide - 2) or (ASlot.Height > AMaxSide - 2) then Exit;
      if UInt64(ASlot.Width) * UInt64(ASlot.Height) * UInt64(Points.Count) > 4000000 then Exit;
       SetLength(AMasks, ASlot.Width * ASlot.Height);
      for var Y := 0 to ASlot.Height - 1 do
        for var X := 0 to ASlot.Width - 1 do
        begin
           var Mask: Word := 0;
          for var SY := 0 to Samples - 1 do
            for var SX := 0 to Samples - 1 do
            begin
              var Sample := TGpPointF.Create(ASlot.LeftBearing + X + (SX + 0.5) / Samples,
                ASlot.TopBearing + Y + (SY + 0.5) / Samples);
               if TGpSvgGeometry.SvgContainsPoint(Path, Starts, Sample, False) then
                 Mask := Mask or (1 shl (SY * Samples + SX));
            end;
           AMasks[Y * ASlot.Width + X] := Mask;
        end;
      Result := True;
    finally
      Contours.Free;
    end;
  finally
    Points.Free;
  end;
end;

function TGpGlyphAtlas.TryMask(const ARun: TGpPositionedGlyphRun; AGlyph: UInt32;
  const AOutline: TGpGlyphOutline; AScale: Double; const APhase: TGpPointF;
  out AMask: TGpGlyphMask): Boolean;
var
  Slot: TSlot;
  Page: TPage;
begin
  AMask := Default(TGpGlyphMask);
  if (ARun.Face = nil) or not ((AScale > 0) and (AScale <= 4096)) or
    not ((APhase.X >= 0) and (APhase.X < 1) and (APhase.Y >= 0) and (APhase.Y < 1)) then
    Exit(False);
  if Length(AOutline) = 0 then Exit(True);
  var Key := MakeKey(ARun, AGlyph, AScale, APhase);
  Page := nil;
  for var I := 0 to High(FPages) do
    if TPage(FPages[I].Instance).Slots.TryGetValue(Key, Slot) then
    begin
      Page := TPage(FPages[I].Instance);
      Break;
    end;
  if Page = nil then
  begin
    Slot := Default(TSlot);
    var Samples: TArray<Word>;
    if not Rasterize(AOutline, AScale, APhase, FSide, Slot, Samples) then Exit(False);
    if Length(Samples) = 0 then Exit(True);
    if FOpenPage = nil then
      if not OpenPage then Exit(False);
    Page := TPage(FOpenPage);
    if not Page.Pack(Slot, Samples) then
    begin
      if not OpenPage then Exit(False);
      Page := TPage(FOpenPage);
      if not Page.Pack(Slot, Samples) then Exit(False);
    end;
    Slot.Face := ARun.Face;
    Page.Slots.Add(Key, Slot);
  end;
  Inc(FUse);
  Page.LastUse := FUse;
  AMask.Page := Page;
  AMask.X := Slot.X;
  AMask.Y := Slot.Y;
  AMask.Width := Slot.Width;
  AMask.Height := Slot.Height;
  AMask.LeftBearing := Slot.LeftBearing;
  AMask.TopBearing := Slot.TopBearing;
  Result := True;
end;

end.
