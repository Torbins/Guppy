{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

unit Gp.Render.Tiles;

{$ALIGN 8}
{$MINENUMSIZE 4}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

interface

uses
  System.SysUtils, Gp.Base, Gp.Types, Gp.Render.Scene;

const
  GpTileWireVersion = 6;
  GpTileSize = 16;

type
  TGpTileBuffer = (gpTileUniform, gpTileDraws, gpTileRanges, gpTileIndices, gpTileAtlas);
  TGpTileError = (gpTileInvalidTarget, gpTileBoundsPrecision, gpTileBufferLimit,
    gpTileWorkLimit, gpTileAllocationFailed, gpTileInvalidBatch, gpTilePixelLimit);

  TGpTileLimits = record
    MaxBatchBytes: UInt64;
    MaxBufferBytes: UInt64;
    MaxReferencesPerTile: Cardinal; // each reference plus 16 units per sampled geometry node
  end;

  TGpTileRange = record
    FirstIndex, Count: Cardinal;
  end;

const
  GpDefaultTileLimits: TGpTileLimits = (MaxBatchBytes: 64 * 1024 * 1024;
    MaxBufferBytes: 64 * 1024 * 1024; MaxReferencesPerTile: 4096);
  GpDefaultTilePixelBytes = 64 * 1024 * 1024;

type
  TGpTileBatch = record
  strict private
    FBuffers: array[TGpTileBuffer] of TBytes;
    FReferenceCount: Cardinal;
    FMaskSampleTests: UInt64;
    function GetWidth: Integer; inline;
    function GetHeight: Integer; inline;
    function GetTilesAcross: Integer; inline;
    function GetTilesDown: Integer; inline;
    function GetDrawCount: Integer; inline;
  public
    class function Build(const AScene: TGpRenderScene;
      const ALimits: TGpTileLimits): TGpResult<TGpTileBatch, TGpTileError>; static;
    // Read-only access; CopyBuffer returns independent bytes suitable for upload.
    function CopyBuffer(ABuffer: TGpTileBuffer): TBytes;
    // Coordinates and reference indices must be within the logical grid and count.
    function RangeAt(ATileX, ATileY: Integer): TGpTileRange;
    function DrawIndexAt(AIndex: Cardinal): Cardinal; inline;
    // Scalar replay of the wire buffers. Returns row-major premultiplied RGBA8.
    function Replay(AMaxPixelBytes: UInt64 = GpDefaultTilePixelBytes):
      TGpResult<TArray<TGpRgba>, TGpTileError>;
    property Width: Integer read GetWidth;
    property Height: Integer read GetHeight;
    property TilesAcross: Integer read GetTilesAcross;
    property TilesDown: Integer read GetTilesDown;
    property DrawCount: Integer read GetDrawCount;
    property ReferenceCount: Cardinal read FReferenceCount;
    property MaskSampleTests: UInt64 read FMaskSampleTests; // worst case before sample rejection
  end;

implementation

uses
  System.Math, System.Generics.Collections;

const
  WordBytes = 4;
  UniformBytes = 8 * WordBytes;
  DrawBytes = 20 * WordBytes;
  RangeBytes = 2 * WordBytes;
  IndexBytes = 2 * WordBytes;
  MaskTileBytes = GpTileSize * GpTileSize * SizeOf(Word);
  TransformBytes = 6 * WordBytes;
  GeometryBytes = 16 * WordBytes;
  GradientBytes = 5 * WordBytes;
  ComplexSamples = 16;
  MaxClipMaskWork = 128 * 1024 * 1024;
  BoundsOffset = 4 * WordBytes;
  DrawColorOffset = 8 * WordBytes;
  DrawGeometryOffset = 12 * WordBytes;
  DrawEdgeOffset = 16 * WordBytes;
  ClearColorOffset = 4 * WordBytes;
  SolidRectOpcode = 1;
  GlyphMaskOpcode = 2;
  ImageOpcode = 3;
  // Every integer pixel edge is exactly representable in binary32 up to this size.
  MaxTargetDimension = 1 shl 24;

type
  TTileBounds = record
    X0, Y0, X1, Y1: Integer;
  end;

  TDeviceBounds = record
    X0, Y0, X1, Y1: Double;
  end;

  TMaskTile = record
    Shape, Clip, Tile: Integer;
  end;

  TMaskJob = record
    Key: TMaskTile;
    Base, StopAt, Nodes: Integer;
  end;

  TDrawCoverage = record
    Mask: TMaskTile;
    Bake: Boolean;
  end;

  TClipCoverage = record
    Nodes, BaseClip: Integer;
    Consumers: Byte;
    Bake: Boolean;
  end;

  TPremultiplied = record
    R, G, B, A: Single;
  end;

procedure WriteWord(const ABuffer: TBytes; AOffset: Integer; AValue: Cardinal); inline;
begin
  ABuffer[AOffset] := Byte(AValue and $FF);
  ABuffer[AOffset + 1] := Byte((AValue shr 8) and $FF);
  ABuffer[AOffset + 2] := Byte((AValue shr 16) and $FF);
  ABuffer[AOffset + 3] := Byte(AValue shr 24);
end;

function ReadWord(const ABuffer: TBytes; AOffset: Integer): Cardinal; inline;
begin
  Result := Cardinal(ABuffer[AOffset]) or (Cardinal(ABuffer[AOffset + 1]) shl 8) or
    (Cardinal(ABuffer[AOffset + 2]) shl 16) or (Cardinal(ABuffer[AOffset + 3]) shl 24);
end;

procedure WriteFloat(const ABuffer: TBytes; AOffset: Integer; AValue: Single); inline;
var
  Bits: Cardinal;
begin
  Move(AValue, Bits, WordBytes);
  WriteWord(ABuffer, AOffset, Bits);
end;

function ReadFloat(const ABuffer: TBytes; AOffset: Integer): Single; inline;
begin
  var Bits := ReadWord(ABuffer, AOffset);
  Move(Bits, Result, WordBytes);
end;

procedure WriteColor(const ABuffer: TBytes; AOffset: Integer; const AColor: TGpRgba);
begin
  var Alpha: Single := AColor.A / 255;
  WriteFloat(ABuffer, AOffset, (AColor.R / 255) * Alpha);
  WriteFloat(ABuffer, AOffset + WordBytes, (AColor.G / 255) * Alpha);
  WriteFloat(ABuffer, AOffset + 2 * WordBytes, (AColor.B / 255) * Alpha);
  WriteFloat(ABuffer, AOffset + 3 * WordBytes, Alpha);
end;

function ReadColor(const ABuffer: TBytes; AOffset: Integer): TPremultiplied;
begin
  Result.R := ReadFloat(ABuffer, AOffset);
  Result.G := ReadFloat(ABuffer, AOffset + WordBytes);
  Result.B := ReadFloat(ABuffer, AOffset + 2 * WordBytes);
  Result.A := ReadFloat(ABuffer, AOffset + 3 * WordBytes);
end;

function ReadBounds(const ABuffer: TBytes; AOffset: Integer): TDeviceBounds;
begin
  Result.X0 := ReadFloat(ABuffer, AOffset);
  Result.Y0 := ReadFloat(ABuffer, AOffset + WordBytes);
  Result.X1 := ReadFloat(ABuffer, AOffset + 2 * WordBytes);
  Result.Y1 := ReadFloat(ABuffer, AOffset + 3 * WordBytes);
end;

function ReadDrawBounds(const ABuffer: TBytes; AOffset: Integer): TDeviceBounds;
begin
  Result := ReadBounds(ABuffer, AOffset + BoundsOffset);
  Inc(AOffset, DrawEdgeOffset);
  Result.X0 := Result.X0 + ReadWord(ABuffer, AOffset);
  Result.Y0 := Result.Y0 + ReadWord(ABuffer, AOffset + WordBytes);
  Result.X1 := Result.X1 + ReadWord(ABuffer, AOffset + 2 * WordBytes);
  Result.Y1 := Result.Y1 + ReadWord(ABuffer, AOffset + 3 * WordBytes);
end;

function EncodeEdge(const ABuffer: TBytes; AOffset, AEdge: Integer; AValue: Double): Double;
begin
  var Pixel := Trunc(AValue);
  var Fraction: Single := Min(AValue - Pixel, 1 - 1 / (1 shl 24));
  WriteWord(ABuffer, AOffset + DrawEdgeOffset + AEdge * WordBytes, Pixel);
  WriteFloat(ABuffer, AOffset + BoundsOffset + AEdge * WordBytes, Fraction);
  Result := Pixel + Double(Fraction);
end;

function GeometryRef(AStart, AId: Integer): Cardinal; inline;
begin
  if AId = 0 then Exit(0);
  Result := (AStart + (AId - 1) * GeometryBytes) div WordBytes + 1;
end;

function PlanClips(const AScene: TGpRenderScene): TArray<TClipCoverage>;
begin
  SetLength(Result, AScene.GeometryCount + 1);
  for var I := 1 to AScene.GeometryCount do
  begin
    var Node := AScene.GeometryAt(I - 1);
    Result[I].Nodes := Result[Node.Parent].Nodes + 1;
    Result[I].Bake := Result[Node.Parent].Bake or Node.Precise or not Node.MaskBounds.IsEmpty;
  end;
  for var I := 0 to AScene.DrawCount - 1 do
  begin
    var Draw := AScene.DrawAt(I);
    if (Draw.Clip <> 0) and (Result[Draw.Clip].Bake or Result[Draw.Shape].Bake) then
      Result[Draw.Clip].Consumers := Min(2, Result[Draw.Clip].Consumers + 1);
  end;
  // A shared checkpoint belongs at a fan-out, rather than at every node in a long chain.
  for var I := AScene.GeometryCount downto 1 do
    if Result[I].Consumers <> 0 then
    begin
      var Parent := AScene.GeometryAt(I - 1).Parent;
      Result[Parent].Consumers := Min(2, Result[Parent].Consumers + 1);
    end;
  for var I := 1 to AScene.GeometryCount do
  begin
    var Parent := AScene.GeometryAt(I - 1).Parent;
    Result[I].BaseClip := Result[Parent].BaseClip;
    if Result[Parent].Consumers > 1 then Result[I].BaseClip := Parent;
  end;
end;

procedure WriteMaskTile(const AScene: TGpRenderScene; const AAtlas: TBytes;
  const AJob: TMaskJob; AAcross, AMaskStart, AStart: Integer); forward;

procedure WriteGeometry(const AScene: TGpRenderScene; const AAtlas: TBytes;
  ATransforms, AGeometry: Integer);
begin
  for var I := 0 to AScene.TransformCount - 1 do
  begin
    var M := AScene.TransformAt(I);
    var Offset := ATransforms + I * TransformBytes;
    WriteFloat(AAtlas, Offset, M.A);
    WriteFloat(AAtlas, Offset + WordBytes, M.C);
    WriteFloat(AAtlas, Offset + 2 * WordBytes, M.E);
    WriteFloat(AAtlas, Offset + 3 * WordBytes, M.B);
    WriteFloat(AAtlas, Offset + 4 * WordBytes, M.D);
    WriteFloat(AAtlas, Offset + 5 * WordBytes, M.F);
  end;
  for var I := 0 to AScene.GeometryCount - 1 do
  begin
    var Shape := AScene.GeometryAt(I);
    var Offset := AGeometry + I * GeometryBytes;
    WriteWord(AAtlas, Offset, GeometryRef(AGeometry, Shape.Parent));
    WriteWord(AAtlas, Offset + WordBytes, (ATransforms + Shape.TransformIndex * TransformBytes) div WordBytes);
    WriteWord(AAtlas, Offset + 2 * WordBytes, Shape.Axes);
    WriteWord(AAtlas, Offset + 3 * WordBytes, Ord(Shape.Rounded));
    WriteFloat(AAtlas, Offset + 4 * WordBytes, Shape.Rect.Left);
    WriteFloat(AAtlas, Offset + 5 * WordBytes, Shape.Rect.Top);
    WriteFloat(AAtlas, Offset + 6 * WordBytes, Shape.Rect.Right);
    WriteFloat(AAtlas, Offset + 7 * WordBytes, Shape.Rect.Bottom);
    for var J := 0 to 7 do WriteFloat(AAtlas, Offset + (8 + J) * WordBytes, Shape.Radius[J]);
  end;
end;

procedure WriteRgba(const AAtlas: TBytes; AOffset: Integer; const AColor: TGpRgba); inline;
begin
  AAtlas[AOffset] := AColor.R;
  AAtlas[AOffset + 1] := AColor.G;
  AAtlas[AOffset + 2] := AColor.B;
  AAtlas[AOffset + 3] := AColor.A;
end;

function TileBounds(const ADraws: TBytes; ADraw: Integer): TTileBounds;
begin
  // Bin the same narrowed values that coverage will read.
  var Bounds := ReadDrawBounds(ADraws, ADraw * DrawBytes);
  Result.X0 := Floor(Double(Bounds.X0) / GpTileSize);
  Result.Y0 := Floor(Double(Bounds.Y0) / GpTileSize);
  Result.X1 := Ceil(Double(Bounds.X1) / GpTileSize);
  Result.Y1 := Ceil(Double(Bounds.Y1) / GpTileSize);
end;

function TileSpan(APixels: Integer): Integer; inline;
begin
  Result := (APixels + GpTileSize - 1) div GpTileSize;
end;

class function TGpTileBatch.Build(const AScene: TGpRenderScene;
  const ALimits: TGpTileLimits): TGpResult<TGpTileBatch, TGpTileError>;
type
  TBuildResult = TGpResult<TGpTileBatch, TGpTileError>;
var
  Batch: TGpTileBatch;
  Masks: TDictionary<TMaskTile, Integer>;
  Jobs: TList<TMaskJob>;
  Pending: TList<Integer>;
  Clips: TArray<TClipCoverage>;
  MaskLimit: UInt64;

  function TryAddJob(const AKey: TMaskTile; ABase, AStopAt, ANodes: Integer;
    out AError: TGpTileError): Boolean;
  begin
    Inc(Batch.FMaskSampleTests, UInt64(ANodes) * GpTileSize * GpTileSize * ComplexSamples);
    if Batch.FMaskSampleTests > MaxClipMaskWork then
    begin
      AError := gpTileWorkLimit;
      Exit(False);
    end;
    if UInt64(Jobs.Count) >= MaskLimit then
    begin
      AError := gpTileBufferLimit;
      Exit(False);
    end;
    var Job: TMaskJob;
    Job.Key := AKey;
    Job.Base := ABase;
    Job.StopAt := AStopAt;
    Job.Nodes := ANodes;
    Masks.Add(AKey, Jobs.Add(Job));
    Result := True;
  end;

  function TryPlanMask(const AKey: TMaskTile; out AError: TGpTileError): Boolean;
  begin
    if Masks.ContainsKey(AKey) then Exit(True);
    Pending.Clear;
    var Prefix := AKey;
    Prefix.Shape := 0;
    if (AKey.Shape <> 0) and (Clips[AKey.Clip].Consumers < 2) then
      Prefix.Clip := Clips[AKey.Clip].BaseClip;
    var Base := -1;
    while Prefix.Clip <> 0 do
    begin
      if Masks.TryGetValue(Prefix, Base) then Break;
      Base := -1;
      Pending.Add(Prefix.Clip);
      Prefix.Clip := Clips[Prefix.Clip].BaseClip;
    end;
    for var I := Pending.Count - 1 downto 0 do
    begin
      var StopAt := Prefix.Clip;
      Prefix.Clip := Pending[I];
      if not TryAddJob(Prefix, Base, StopAt, Clips[Prefix.Clip].Nodes - Clips[StopAt].Nodes, AError) then
        Exit(False);
      Base := Jobs.Count - 1;
    end;
    Result := (AKey.Shape = 0) or TryAddJob(AKey, Base, Prefix.Clip,
      1 + Clips[AKey.Clip].Nodes - Clips[Prefix.Clip].Nodes, AError);
  end;

begin
  Batch.FMaskSampleTests := 0;
  if (AScene.Width <= 0) or (AScene.Height <= 0) or
     (AScene.Width > MaxTargetDimension) or (AScene.Height > MaxTargetDimension) then
    Exit(TBuildResult.Err(gpTileInvalidTarget));
  var Across := TileSpan(AScene.Width);
  var Down := TileSpan(AScene.Height);
  var TileCount := UInt64(Across) * UInt64(Down);
  var DrawSize := UInt64(Max(AScene.DrawCount, 1)) * DrawBytes;
  var RangeSize := TileCount * RangeBytes;
  var AtlasSize: UInt64 := 0;
  for var I := 0 to AScene.PageCount - 1 do
  begin
    var Side := UInt64(AScene.PageAt(I).Side);
    AtlasSize := AtlasSize + ((2 * Side * Side + 3) and not UInt64(3));
  end;
  for var I := 0 to AScene.ImageCount - 1 do
  begin
    var Image := AScene.ImageAt(I);
    Inc(AtlasSize, UInt64(Image.Width) * UInt64(Image.Height) * WordBytes);
  end;
  Inc(AtlasSize, UInt64(AScene.TransformCount) * TransformBytes + UInt64(AScene.GeometryCount) * GeometryBytes);
  for var I := 0 to AScene.DrawCount - 1 do
    if AScene.DrawAt(I).HasGradient then Inc(AtlasSize, GradientBytes);
  AtlasSize := Max(AtlasSize, UInt64(WordBytes));
  var BaseSize := UInt64(UniformBytes) + DrawSize + RangeSize + AtlasSize;
  var BufferLimit := Min(ALimits.MaxBufferBytes, UInt64(High(Integer)));
  if (BufferLimit < UniformBytes) or (DrawSize > BufferLimit) or (RangeSize > BufferLimit) or
     (AtlasSize > BufferLimit) or
     (BaseSize + IndexBytes > ALimits.MaxBatchBytes) then
    Exit(TBuildResult.Err(gpTileBufferLimit));
  var RefLimit := Min(BufferLimit, ALimits.MaxBatchBytes - BaseSize) div IndexBytes;

  Masks := nil;
  Jobs := nil;
  Pending := nil;
  try
  try
    Masks := TDictionary<TMaskTile, Integer>.Create;
    Jobs := TList<TMaskJob>.Create;
    Pending := TList<Integer>.Create;
    var PageStarts: TArray<Integer>;
    SetLength(PageStarts, AScene.PageCount);
    SetLength(Batch.FBuffers[gpTileAtlas], Integer(AtlasSize));
    var Start := 0;
    for var I := 0 to High(PageStarts) do
    begin
      var Samples := AScene.PageAt(I).CopySamples;
      PageStarts[I] := Start div SizeOf(Word);
      var Bytes := Length(Samples) * SizeOf(Word);
      Move(Samples[0], Batch.FBuffers[gpTileAtlas][Start], Bytes);
      Inc(Start, (Bytes + 3) and not 3);
    end;
    var ImageStarts: TArray<Integer>;
    SetLength(ImageStarts, AScene.ImageCount);
    for var I := 0 to High(ImageStarts) do
    begin
      var Pixels := AScene.ImageAt(I).CopyBytes;
      ImageStarts[I] := Start div WordBytes;
      Move(Pixels[0], Batch.FBuffers[gpTileAtlas][Start], Length(Pixels));
      Inc(Start, Length(Pixels));
    end;
    var GeometryStart := Start + AScene.TransformCount * TransformBytes;
    var GradientStart := GeometryStart + AScene.GeometryCount * GeometryBytes;
    var MaskStart := GradientStart;
    for var I := 0 to AScene.DrawCount - 1 do
      if AScene.DrawAt(I).HasGradient then Inc(MaskStart, GradientBytes);
    var Atlas := Batch.FBuffers[gpTileAtlas];
    WriteGeometry(AScene, Atlas, Start, GeometryStart);
    SetLength(Batch.FBuffers[gpTileUniform], UniformBytes);
    var Uniform := Batch.FBuffers[gpTileUniform];
    WriteWord(Uniform, 0, Cardinal(AScene.Width));
    WriteWord(Uniform, WordBytes, Cardinal(AScene.Height));
    WriteWord(Uniform, 2 * WordBytes, Cardinal(Across));
    WriteWord(Uniform, 3 * WordBytes, Cardinal(AScene.DrawCount));
    WriteColor(Uniform, ClearColorOffset, AScene.ClearColor);

    SetLength(Batch.FBuffers[gpTileDraws], Integer(DrawSize));
    var Draws := Batch.FBuffers[gpTileDraws];
    var References: UInt64 := 0;
    for var I := 0 to AScene.DrawCount - 1 do
    begin
      var Draw := AScene.DrawAt(I);
      var Bounds := Draw.Bounds;
      var Offset := I * DrawBytes;
      var X0 := EncodeEdge(Draws, Offset, 0, Bounds.Left);
      var Y0 := EncodeEdge(Draws, Offset, 1, Bounds.Top);
      var X1 := EncodeEdge(Draws, Offset, 2, Min(Bounds.Right, Double(AScene.Width)));
      var Y1 := EncodeEdge(Draws, Offset, 3, Min(Bounds.Bottom, Double(AScene.Height)));
      if (X1 <= X0) or (Y1 <= Y0) then
        Exit(TBuildResult.Err(gpTileBoundsPrecision));
      WriteWord(Draws, Offset + DrawGeometryOffset, GeometryRef(GeometryStart, Draw.Shape));
      WriteWord(Draws, Offset + DrawGeometryOffset + WordBytes, GeometryRef(GeometryStart, Draw.Clip));
      if Draw.HasGradient then
      begin
        WriteWord(Draws, Offset + DrawGeometryOffset + 2 * WordBytes, GradientStart div WordBytes + 1);
        WriteFloat(Atlas, GradientStart, Draw.GradientX);
        WriteFloat(Atlas, GradientStart + WordBytes, Draw.GradientY);
        WriteFloat(Atlas, GradientStart + 2 * WordBytes, Draw.GradientBias +
          Trunc(X0) * Draw.GradientX + Trunc(Y0) * Draw.GradientY);
        WriteRgba(Atlas, GradientStart + 3 * WordBytes, Draw.Color);
        WriteRgba(Atlas, GradientStart + 4 * WordBytes, Draw.GradientEnd);
        Inc(GradientStart, GradientBytes);
      end;
      if Draw.ImageIndex <> 0 then
      begin
        // Images use the final vec4 for UV bounds instead of color.
        var ImageIndex := Draw.ImageIndex - 1;
        var Image := AScene.ImageAt(ImageIndex);
        WriteWord(Draws, Offset, ImageOpcode);
        WriteWord(Draws, Offset + WordBytes, ImageStarts[ImageIndex]);
        WriteWord(Draws, Offset + 2 * WordBytes, Image.Width);
        WriteWord(Draws, Offset + 3 * WordBytes, Image.Height);
        WriteFloat(Draws, Offset + DrawColorOffset, Draw.ImageUV.Left);
        WriteFloat(Draws, Offset + DrawColorOffset + WordBytes, Draw.ImageUV.Top);
        WriteFloat(Draws, Offset + DrawColorOffset + 2 * WordBytes, Draw.ImageUV.Right);
        WriteFloat(Draws, Offset + DrawColorOffset + 3 * WordBytes, Draw.ImageUV.Bottom);
      end
      else if Draw.MaskPage <> 0 then
      begin
        var Page := Draw.MaskPage - 1;
        var Stride := AScene.PageAt(Page).Side;
        WriteWord(Draws, Offset, GlyphMaskOpcode);
        WriteWord(Draws, Offset + WordBytes, PageStarts[Page] + Draw.MaskY * Stride + Draw.MaskX);
        WriteWord(Draws, Offset + 2 * WordBytes, Stride);
        WriteColor(Draws, Offset + DrawColorOffset, Draw.Color);
      end
      else
      begin
        WriteWord(Draws, Offset, SolidRectOpcode);
        WriteColor(Draws, Offset + DrawColorOffset, Draw.Color);
      end;
      var Tiles := TileBounds(Draws, I);
      References := References +
        UInt64(Tiles.X1 - Tiles.X0) * UInt64(Tiles.Y1 - Tiles.Y0);
      if References > RefLimit then
        Exit(TBuildResult.Err(gpTileBufferLimit));
    end;

    SetLength(Batch.FBuffers[gpTileRanges], Integer(RangeSize));
    var Ranges := Batch.FBuffers[gpTileRanges];
    var CoveragePlans: TArray<TDrawCoverage>;
    SetLength(CoveragePlans, AScene.DrawCount);
    Clips := PlanClips(AScene);
    MaskLimit := Min(BufferLimit - AtlasSize,
      ALimits.MaxBatchBytes - BaseSize - Max(References, UInt64(1)) * IndexBytes) div MaskTileBytes;
    for var I := 0 to AScene.DrawCount - 1 do
    begin
      var Tiles := TileBounds(Draws, I);
      var Draw := AScene.DrawAt(I);
      var Plan := Default(TDrawCoverage);
      Plan.Mask.Shape := Draw.Shape;
      Plan.Mask.Clip := Draw.Clip;
      Plan.Bake := Clips[Draw.Shape].Bake or Clips[Draw.Clip].Bake;
      CoveragePlans[I] := Plan;
      var Nodes := Clips[Draw.Shape].Nodes + Clips[Draw.Clip].Nodes;
      var Work: UInt64 := 1 + UInt64(Nodes) * ComplexSamples;
      if Plan.Bake then Work := 1 + ComplexSamples;
      if (Draw.MaskPage <> 0) and (Draw.Clip = 0) and
        ((Frac(Draw.Bounds.Left) <> 0) or (Frac(Draw.Bounds.Top) <> 0) or
         (Frac(Draw.Bounds.Right) <> 0) or (Frac(Draw.Bounds.Bottom) <> 0)) then Inc(Work, ComplexSamples);
      for var Y := Tiles.Y0 to Tiles.Y1 - 1 do
        for var X := Tiles.X0 to Tiles.X1 - 1 do
        begin
          // The first word holds temporary work units until the prefix scan writes the start.
          var Tile := Y * Across + X;
          var Offset := Tile * RangeBytes;
          var Used := ReadWord(Ranges, Offset);
          if UInt64(Used) + Work > ALimits.MaxReferencesPerTile then
            Exit(TBuildResult.Err(gpTileWorkLimit));
          WriteWord(Ranges, Offset, Used + Work);
          var Count := ReadWord(Ranges, Offset + WordBytes);
          WriteWord(Ranges, Offset + WordBytes, Count + 1);
          if Plan.Bake then
          begin
            Plan.Mask.Tile := Tile;
            var Error: TGpTileError;
            if not TryPlanMask(Plan.Mask, Error) then Exit(TBuildResult.Err(Error));
          end;
        end;
    end;

    // The checked reference-byte budget also bounds the entire prefix sum.
    var Next: Cardinal := 0;
    for var I := 0 to Integer(TileCount) - 1 do
    begin
      var Offset := I * RangeBytes;
      WriteWord(Ranges, Offset, Next);
      Inc(Next, ReadWord(Ranges, Offset + WordBytes));
    end;

    Batch.FReferenceCount := Next;
    // Give even an empty storage binding one element; logical count stays zero.
    SetLength(Batch.FBuffers[gpTileIndices], Integer(Max(Next, Cardinal(1)) * IndexBytes));
    var Indices := Batch.FBuffers[gpTileIndices];
    for var I := 0 to AScene.DrawCount - 1 do
    begin
      var Tiles := TileBounds(Draws, I);
      var Plan := CoveragePlans[I];
      for var Y := Tiles.Y0 to Tiles.Y1 - 1 do
        for var X := Tiles.X0 to Tiles.X1 - 1 do
        begin
          Plan.Mask.Tile := Y * Across + X;
          var Offset := Plan.Mask.Tile * RangeBytes;
          var Cursor := ReadWord(Ranges, Offset);
          WriteWord(Indices, Integer(Cursor * IndexBytes), Cardinal(I));
          if Plan.Bake then
          begin
            var MaskOffset := MaskStart + Masks[Plan.Mask] * MaskTileBytes;
            WriteWord(Indices, Integer(Cursor * IndexBytes) + WordBytes, MaskOffset div SizeOf(Word) + 1);
          end;
          WriteWord(Ranges, Offset, Cursor + 1);
        end;
    end;
    // The range starts served as scatter cursors. Restore the exclusive offsets.
    for var I := 0 to Integer(TileCount) - 1 do
    begin
      var Offset := I * RangeBytes;
      WriteWord(Ranges, Offset, ReadWord(Ranges, Offset) - ReadWord(Ranges, Offset + WordBytes));
    end;
    SetLength(Atlas, Integer(AtlasSize + UInt64(Jobs.Count) * MaskTileBytes));
    for var I := 0 to Jobs.Count - 1 do
      WriteMaskTile(AScene, Atlas, Jobs[I], Across, MaskStart, MaskStart + I * MaskTileBytes);
    Batch.FBuffers[gpTileAtlas] := Atlas;
    Result := TBuildResult.Ok(Batch);
  except
    on E: EOutOfMemory do
      Result := TBuildResult.Err(gpTileAllocationFailed);
  end;
  finally
    Pending.Free;
    Jobs.Free;
    Masks.Free;
  end;
end;

function TGpTileBatch.GetWidth: Integer;
begin
  Result := Integer(ReadWord(FBuffers[gpTileUniform], 0));
end;

function TGpTileBatch.GetHeight: Integer;
begin
  Result := Integer(ReadWord(FBuffers[gpTileUniform], WordBytes));
end;

function TGpTileBatch.GetTilesAcross: Integer;
begin
  Result := Integer(ReadWord(FBuffers[gpTileUniform], 2 * WordBytes));
end;

function TGpTileBatch.GetTilesDown: Integer;
begin
  Result := TileSpan(Height);
end;

function TGpTileBatch.GetDrawCount: Integer;
begin
  Result := Integer(ReadWord(FBuffers[gpTileUniform], 3 * WordBytes));
end;

function TGpTileBatch.CopyBuffer(ABuffer: TGpTileBuffer): TBytes;
begin
  Result := Copy(FBuffers[ABuffer]);
end;

function TGpTileBatch.RangeAt(ATileX, ATileY: Integer): TGpTileRange;
begin
  var Offset := (ATileY * TilesAcross + ATileX) * RangeBytes;
  Result.FirstIndex := ReadWord(FBuffers[gpTileRanges], Offset);
  Result.Count := ReadWord(FBuffers[gpTileRanges], Offset + WordBytes);
end;

function TGpTileBatch.DrawIndexAt(AIndex: Cardinal): Cardinal;
begin
  Result := ReadWord(FBuffers[gpTileIndices], Integer(AIndex * IndexBytes));
end;

function Coverage(X, Y: Integer; const ABounds: TDeviceBounds): Single; inline;
begin
  var W := Min(Double(X + 1), ABounds.X1) - Max(Double(X), ABounds.X0);
  var H := Min(Double(Y + 1), ABounds.Y1) - Max(Double(Y), ABounds.Y0);
  if (W <= 0) or (H <= 0) then
    Exit(0);
  Result := W * H;
end;

function GeometryContains(const AAtlas: TBytes; AOffset: Integer; X, Y: Single): Boolean;
begin
  var M := Integer(ReadWord(AAtlas, AOffset + WordBytes)) * WordBytes;
  var LocalX: Single := ReadFloat(AAtlas, M) * X + ReadFloat(AAtlas, M + WordBytes) * Y +
    ReadFloat(AAtlas, M + 2 * WordBytes);
  var LocalY: Single := ReadFloat(AAtlas, M + 3 * WordBytes) * X +
    ReadFloat(AAtlas, M + 4 * WordBytes) * Y + ReadFloat(AAtlas, M + 5 * WordBytes);
  var R := ReadBounds(AAtlas, AOffset + 4 * WordBytes);
  var Axes := ReadWord(AAtlas, AOffset + 2 * WordBytes);
  if ((Axes and 1 <> 0) and ((LocalX < R.X0) or (LocalX >= R.X1))) or
     ((Axes and 2 <> 0) and ((LocalY < R.Y0) or (LocalY >= R.Y1))) then Exit(False);
  if ReadWord(AAtlas, AOffset + 3 * WordBytes) = 0 then Exit(True);

  for var I := 0 to 3 do
  begin
    var RX := ReadFloat(AAtlas, AOffset + (8 + 2 * I) * WordBytes);
    var RY := ReadFloat(AAtlas, AOffset + (9 + 2 * I) * WordBytes);
    if (RX <= 0) or (RY <= 0) then Continue;
    var DX: Single := LocalX - R.X0;
    if I in [1, 2] then DX := R.X1 - LocalX;
    var DY: Single := LocalY - R.Y0;
    if I >= 2 then DY := R.Y1 - LocalY;
    if (DX < RX) and (DY < RY) then
      Exit(Sqr(1 - DX / RX) + Sqr(1 - DY / RY) <= 1);
  end;
  Result := True;
end;

function ReadSamples(const AAtlas: TBytes; AIndex: Cardinal): Word; inline;
begin
  Result := Word(AAtlas[2 * AIndex]) or (Word(AAtlas[2 * AIndex + 1]) shl 8);
end;

function SampleInGeometry(const AAtlas: TBytes; AShape, AClip: Cardinal; X, Y: Single): Boolean;
begin
  if (AShape <> 0) and not GeometryContains(AAtlas, Integer(AShape - 1) * WordBytes, X, Y) then
    Exit(False);
  while AClip <> 0 do
  begin
    var Offset := Integer(AClip - 1) * WordBytes;
    if not GeometryContains(AAtlas, Offset, X, Y) then Exit(False);
    AClip := ReadWord(AAtlas, Offset);
  end;
  Result := True;
end;

function CoveredSamples(const AAtlas: TBytes; AShape, AClip: Cardinal; X, Y: Integer;
  const ABounds: TDeviceBounds; ACandidates: Word): Word;
begin
  Result := 0;
  for var I := 0 to 3 do
  begin
    var SY: Double := Y + (I + 0.5) / 4;
    if (SY < ABounds.Y0) or (SY >= ABounds.Y1) then Continue;
    for var J := 0 to 3 do
    begin
      var SX: Double := X + (J + 0.5) / 4;
      var Bit := Cardinal(1) shl (I * 4 + J);
      if ((ACandidates and Bit) <> 0) and (SX >= ABounds.X0) and (SX < ABounds.X1) and
        (((AShape = 0) and (AClip = 0)) or SampleInGeometry(AAtlas, AShape, AClip, SX, SY)) then
        Result := Result or Bit;
    end;
  end;
end;

function ContainsDouble(const ANode: TGpSceneGeometry; const M: TGpMatrix; const P: TGpPointF): Boolean;
begin
  var Local := M.TransformVector(P - ANode.DeviceOrigin);
  var R := ANode.Rect;
  if ((ANode.Axes and 1 <> 0) and ((Local.X < R.Left) or (Local.X >= R.Right))) or
     ((ANode.Axes and 2 <> 0) and ((Local.Y < R.Top) or (Local.Y >= R.Bottom))) then Exit(False);
  if not ANode.Rounded then Exit(True);
  for var I := 0 to 3 do
  begin
    var RX := ANode.Radius[2 * I];
    var RY := ANode.Radius[2 * I + 1];
    if (RX <= 0) or (RY <= 0) then Continue;
    var DX := Local.X - R.Left;
    var DY := Local.Y - R.Top;
    if I in [1, 2] then DX := R.Right - Local.X;
    if I >= 2 then DY := R.Bottom - Local.Y;
    if (DX < RX) and (DY < RY) then Exit(Sqr(1 - DX / RX) + Sqr(1 - DY / RY) <= 1);
  end;
  Result := True;
end;

procedure WriteMaskTile(const AScene: TGpRenderScene; const AAtlas: TBytes;
  const AJob: TMaskJob; AAcross, AMaskStart, AStart: Integer);
type
  TNode = record
    Shape: TGpSceneGeometry;
    Inverse: TGpMatrix;
  end;
var
  Nodes: TArray<TNode>;
  Next: Integer;

  procedure Append(AId: Integer);
  begin
    Nodes[Next].Shape := AScene.GeometryAt(AId - 1);
    Nodes[Next].Inverse := AScene.TransformAt(Nodes[Next].Shape.TransformIndex);
    Inc(Next);
  end;

  function Contains(const P: TGpPointF): Boolean;
  begin
    for var Node in Nodes do
      if not ContainsDouble(Node.Shape, Node.Inverse, P) then Exit(False);
    Result := True;
  end;

begin
  var Mask := AJob.Key;
  SetLength(Nodes, AJob.Nodes);
  Next := 0;
  if Mask.Shape <> 0 then Append(Mask.Shape);
  var Link := Mask.Clip;
  while Link <> AJob.StopAt do
  begin
    Append(Link);
    Link := Nodes[Next - 1].Shape.Parent;
  end;
  var Left := (Mask.Tile mod AAcross) * GpTileSize;
  var Top := (Mask.Tile div AAcross) * GpTileSize;
  var BaseAddress := (AMaskStart + AJob.Base * MaskTileBytes) div SizeOf(Word);
  for var Y := Top to Top + GpTileSize - 1 do
    for var X := Left to Left + GpTileSize - 1 do
    begin
      var Bits: Word := 0;
      var Candidates := High(Word);
      if AJob.Base >= 0 then
      begin
        Candidates := ReadSamples(AAtlas, BaseAddress);
        Inc(BaseAddress);
      end;
      for var SY := 0 to 3 do
        for var SX := 0 to 3 do
          if ((Candidates and (1 shl (SY * 4 + SX))) <> 0) and
             Contains(TGpPointF.Create(X + (SX + 0.5) / 4, Y + (SY + 0.5) / 4)) then
            Bits := Bits or (1 shl (SY * 4 + SX));
      AAtlas[AStart] := Byte(Bits and $FF);
      AAtlas[AStart + 1] := Byte(Bits shr 8);
      Inc(AStart, SizeOf(Word));
    end;
end;

function SampleCount(ABits: Word): Integer; inline;
begin
  Result := 0;
  while ABits <> 0 do
  begin
    Inc(Result);
    ABits := ABits and (ABits - 1);
  end;
end;

function SampleGradient(const AAtlas: TBytes; ARef: Cardinal; X, Y: Integer): TPremultiplied;
begin
  var Offset := Integer(ARef - 1) * WordBytes;
  var T: Single := EnsureRange(ReadFloat(AAtlas, Offset) * (X + 0.5) +
    ReadFloat(AAtlas, Offset + WordBytes) * (Y + 0.5) +
    ReadFloat(AAtlas, Offset + 2 * WordBytes), 0.0, 1.0);
  var A := Offset + 3 * WordBytes;
  var B := A + WordBytes;
  Result.A := (AAtlas[A + 3] + (Integer(AAtlas[B + 3]) - AAtlas[A + 3]) * T) / 255;
  Result.R := (AAtlas[A] + (Integer(AAtlas[B]) - AAtlas[A]) * T) / 255 * Result.A;
  Result.G := (AAtlas[A + 1] + (Integer(AAtlas[B + 1]) - AAtlas[A + 1]) * T) / 255 * Result.A;
  Result.B := (AAtlas[A + 2] + (Integer(AAtlas[B + 2]) - AAtlas[A + 2]) * T) / 255 * Result.A;
end;

function ImageTexel(const AAtlas: TBytes; AOffset: Integer): TPremultiplied; inline;
begin
  Result.A := AAtlas[AOffset + 3] / 255;
  Result.R := (AAtlas[AOffset] / 255) * Result.A;
  Result.G := (AAtlas[AOffset + 1] / 255) * Result.A;
  Result.B := (AAtlas[AOffset + 2] / 255) * Result.A;
end;

function Mix(const A, B: TPremultiplied; T: Single): TPremultiplied; inline;
begin
  Result.R := A.R + (B.R - A.R) * T;
  Result.G := A.G + (B.G - A.G) * T;
  Result.B := A.B + (B.B - A.B) * T;
  Result.A := A.A + (B.A - A.A) * T;
end;

function SampleImage(const ADraws, AAtlas: TBytes; AOffset, X, Y: Integer;
  const ABounds: TDeviceBounds): TPremultiplied;
begin
  var Start := Integer(ReadWord(ADraws, AOffset + WordBytes));
  var Width := Integer(ReadWord(ADraws, AOffset + 2 * WordBytes));
  var Height := Integer(ReadWord(ADraws, AOffset + 3 * WordBytes));
  var UV := ReadBounds(ADraws, AOffset + DrawColorOffset);
  var PX := EnsureRange(X + 0.5, ABounds.X0, ABounds.X1);
  var PY := EnsureRange(Y + 0.5, ABounds.Y0, ABounds.Y1);
  var TX := (PX - ABounds.X0) / (ABounds.X1 - ABounds.X0);
  var TY := (PY - ABounds.Y0) / (ABounds.Y1 - ABounds.Y0);
  var SX: Single := EnsureRange((UV.X0 + (UV.X1 - UV.X0) * TX) * Width - 0.5, 0.0, Double(Width - 1));
  var SY: Single := EnsureRange((UV.Y0 + (UV.Y1 - UV.Y0) * TY) * Height - 0.5, 0.0, Double(Height - 1));
  var X0 := Trunc(SX);
  var Y0 := Trunc(SY);
  var X1 := Min(X0 + 1, Width - 1);
  var Y1 := Min(Y0 + 1, Height - 1);
  var Row0 := Start + Y0 * Width;
  var Row1 := Start + Y1 * Width;
  var Top := Mix(ImageTexel(AAtlas, (Row0 + X0) * WordBytes),
    ImageTexel(AAtlas, (Row0 + X1) * WordBytes), SX - X0);
  var Bottom := Mix(ImageTexel(AAtlas, (Row1 + X0) * WordBytes),
    ImageTexel(AAtlas, (Row1 + X1) * WordBytes), SX - X0);
  Result := Mix(Top, Bottom, SY - Y0);
end;

procedure Composite(var ADest: TPremultiplied; const ASrc: TPremultiplied;
  ACoverage: Single); inline;
begin
  var Alpha: Single := ASrc.A * ACoverage;
  var Keep: Single := 1 - Alpha;
  ADest.R := ASrc.R * ACoverage + ADest.R * Keep;
  ADest.G := ASrc.G * ACoverage + ADest.G * Keep;
  ADest.B := ASrc.B * ACoverage + ADest.B * Keep;
  ADest.A := Alpha + ADest.A * Keep;
end;

function ToByte(AValue: Single): Byte; inline;
begin
  Result := Byte(Round(EnsureRange(AValue, 0.0, 1.0) * 255));
end;

function TGpTileBatch.Replay(AMaxPixelBytes: UInt64):
  TGpResult<TArray<TGpRgba>, TGpTileError>;
type
  TReplayResult = TGpResult<TArray<TGpRgba>, TGpTileError>;
var
  Pixels: TArray<TGpRgba>;
begin
  if Length(FBuffers[gpTileUniform]) = 0 then
    Exit(TReplayResult.Err(gpTileInvalidBatch));
  var W := Width;
  var H := Height;
  var PixelCount := UInt64(W) * UInt64(H);
  var PixelBytes := PixelCount * SizeOf(TGpRgba);
  if (PixelBytes > AMaxPixelBytes) or (PixelBytes > UInt64(High(Integer))) then
    Exit(TReplayResult.Err(gpTilePixelLimit));
  try
    SetLength(Pixels, Integer(PixelCount));
  except
    on E: EOutOfMemory do
      Exit(TReplayResult.Err(gpTileAllocationFailed));
  end;
  var ClearColor := ReadColor(FBuffers[gpTileUniform], ClearColorOffset);
  var Draws := FBuffers[gpTileDraws];
  var Atlas := FBuffers[gpTileAtlas];
  for var Y := 0 to H - 1 do
    for var X := 0 to W - 1 do
    begin
      var Dest := ClearColor;
      var Range := RangeAt(X div GpTileSize, Y div GpTileSize);
      var Index := Range.FirstIndex;
      var EndIndex := Index + Range.Count;
      while Index < EndIndex do
      begin
        var Offset := Integer(DrawIndexAt(Index)) * DrawBytes;
         var Bounds := ReadDrawBounds(Draws, Offset);
        var AlphaCoverage := Coverage(X, Y, Bounds);
        if AlphaCoverage > 0 then
        begin
          var Opcode := ReadWord(Draws, Offset);
          var Shape := ReadWord(Draws, Offset + DrawGeometryOffset);
          var Clip := ReadWord(Draws, Offset + DrawGeometryOffset + WordBytes);
          var Gradient := ReadWord(Draws, Offset + DrawGeometryOffset + 2 * WordBytes);
          var Candidates := High(Word);
          var Baked := ReadWord(FBuffers[gpTileIndices], Integer(Index * IndexBytes) + WordBytes);
          if Opcode = GlyphMaskOpcode then
          begin
            var Position := ReadWord(Draws, Offset + WordBytes) +
              Cardinal(Y - Trunc(Bounds.Y0)) * ReadWord(Draws, Offset + 2 * WordBytes) +
              Cardinal(X - Trunc(Bounds.X0));
            Candidates := ReadSamples(Atlas, Position);
          end;
          if Baked <> 0 then
          begin
            Candidates := Candidates and ReadSamples(Atlas, Baked - 1 +
              Cardinal((Y mod GpTileSize) * GpTileSize + X mod GpTileSize));
            Shape := 0;
            Clip := 0;
          end;
          if (Baked <> 0) or (Shape <> 0) or (Clip <> 0) or ((Opcode = GlyphMaskOpcode) and (AlphaCoverage < 1)) then
            AlphaCoverage := SampleCount(CoveredSamples(Atlas, Shape, Clip, X, Y, Bounds,
              Candidates)) / ComplexSamples
          else if Opcode = GlyphMaskOpcode then
            AlphaCoverage := Round(SampleCount(Candidates) * (255 / ComplexSamples)) / 255;
          if AlphaCoverage > 0 then
          begin
            if Opcode = ImageOpcode then
              Composite(Dest, SampleImage(Draws, Atlas, Offset, X, Y, Bounds), AlphaCoverage)
            else if Gradient <> 0 then
              Composite(Dest, SampleGradient(Atlas, Gradient, X - Trunc(Bounds.X0), Y - Trunc(Bounds.Y0)),
                AlphaCoverage)
            else
              Composite(Dest, ReadColor(Draws, Offset + DrawColorOffset), AlphaCoverage);
          end;
        end;
        Inc(Index);
      end;
      Pixels[Y * W + X] := TGpRgba.Create(ToByte(Dest.R), ToByte(Dest.G),
        ToByte(Dest.B), ToByte(Dest.A));
    end;
  Result := TReplayResult.Ok(Pixels);
end;

end.
