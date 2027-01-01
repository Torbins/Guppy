{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

unit Gp.Render.Scene;

{$ALIGN 8}
{$MINENUMSIZE 4}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

interface

uses
  System.SysUtils, Gp.Base, Gp.Types, Gp.Dom, Gp.Render, Gp.Render.GlyphAtlas;

type
  TGpSceneIssue = (gpSceneNoIssue, gpSceneUnsupportedItem, gpSceneUnsupportedTransform,
    gpSceneUnsupportedRadius, gpSceneUnsupportedColor, gpSceneInvalidTarget,
    gpSceneInvalidGeometry, gpSceneUnexpectedEnd, gpSceneMismatchedEnd,
    gpSceneUnclosedScope, gpSceneUnsupportedColorGlyph, gpSceneUnsupportedGlyph,
    gpSceneGlyphAtlasLimit, gpSceneImageAtlasLimit, gpSceneClipLimit);

  TGpSceneDiagnostic = record
    Code: TGpSceneIssue;
    ItemIndex: Integer; // zero-based, -1 for a target error
    ItemKind: TGpRenderItemKind; // only meaningful when ItemIndex >= 0
    function RequiresSoftwareFallback: Boolean; inline;
  end;

  TGpSceneDraw = record
    Bounds: TGpRectF; // half-open device bounds, clipped to the target and active clips
    Color: TGpRgba;   // straight sRGB RGBA; premultiply when encoding the batch
    MaskPage: Integer; // 1-based; zero means no glyph mask
    MaskX, MaskY: Integer;
    ImageIndex: Integer; // 1-based; zero means no image
    ImageUV: TGpRectF;   // normalized source bounds corresponding to the clipped draw
    Shape, Clip: Integer; // 1-based geometry IDs
    HasGradient: Boolean;
    GradientEnd: TGpRgba;
    GradientX, GradientY, GradientBias: Double; // device pixel center to gradient parameter
  end;

  TGpSceneGeometry = record
    Rect: TGpRectF;
    MaskBounds: TGpRectF; // nonempty when this node flattens its chain
    Precise: Boolean; // evaluate in Double while baking the referenced tile
    DeviceOrigin: TGpPointF; // mapped local origin, before inverting translation
    Radius: array[0..7] of Double;
    TransformIndex, Parent: Integer; // zero-based transform, 1-based parent clip
    Axes: Cardinal; // bit 0 = local X, bit 1 = local Y
    Rounded: Boolean;
  end;

  TGpSceneImage = record
  private
    FWidth, FHeight: Integer;
    FVersion: TGpImageResourceVersion;
    FBytes: TBytes;
  public
    function CopyBytes: TBytes;
    property Width: Integer read FWidth;
    property Height: Integer read FHeight;
    property Version: TGpImageResourceVersion read FVersion;
  end;

  TGpRenderScene = record
  strict private
    FWidth, FHeight: Integer;
    FClearColor: TGpRgba;
    FDraws: TArray<TGpSceneDraw>;
    FPages: TArray<IGpGlyphAtlasPage>;
    FImages: TArray<TGpSceneImage>;
    FTransforms: TArray<TGpMatrix>;
    FGeometry: TArray<TGpSceneGeometry>;
  public
    // Synchronous owner-thread capture. No mutable source data is retained.
    class function Capture(const AList: TGpDisplayList; AWidth, AHeight: Integer;
      const AClearColor: TGpRgba; AAtlas: TGpGlyphAtlas = nil; AScale: Double = 1):
      TGpResult<TGpRenderScene, TGpSceneDiagnostic>; static;
    function DrawCount: Integer; inline;
    function DrawAt(AIndex: Integer): TGpSceneDraw; inline;
    function PageCount: Integer; inline;
    function PageAt(AIndex: Integer): IGpGlyphAtlasPage; inline;
    function ImageCount: Integer; inline;
    function ImageAt(AIndex: Integer): TGpSceneImage; inline;
    function TransformCount: Integer; inline;
    function TransformAt(AIndex: Integer): TGpMatrix; inline;
    function GeometryCount: Integer; inline;
    function GeometryAt(AIndex: Integer): TGpSceneGeometry; inline;
    property Width: Integer read FWidth;
    property Height: Integer read FHeight;
    property ClearColor: TGpRgba read FClearColor;
  end;

implementation

uses
  System.Math, System.Generics.Collections, Gp.Color, Gp.Text, Gp.Layout;

type
  TGpSceneClip = record
    Bounds: TGpRectF;
    Head, Depth: Integer;
  end;

  TGpSceneScope = record
    EndKind: TGpRenderItemKind;
    ItemIndex: Integer;
    PreviousClip: TGpSceneClip;
  end;

  TGpSceneGeometryBuilder = class
  private
    FScale: Double;
    FTarget, FCssTarget: TGpRectF;
    FDraws: TList<TGpSceneDraw>;
    FTransforms: TList<TGpMatrix>;
    FTransformIds: TDictionary<TGpMatrix, Integer>;
    FGeometry: TList<TGpSceneGeometry>;
    function Prepare(const AItem: TGpRenderItem; AAxes: Cardinal;
      out AShape: TGpSceneGeometry; out AInverse: TGpMatrix; out ABounds: TGpRectF): TGpSceneIssue;
    function AddGeometry(AShape: TGpSceneGeometry; const AInverse: TGpMatrix): Integer;
    function AddRect(const AItem: TGpRenderItem; const AClip: TGpSceneClip;
      ADraw: TGpSceneDraw; AUseShape: Boolean = False): TGpSceneIssue;
    function AddBorder(const AItem: TGpRenderItem; const AClip: TGpSceneClip): TGpSceneIssue;
    function AddDecorations(const AItem: TGpRenderItem; const AClip: TGpSceneClip): TGpSceneIssue;
    function AddGradient(const AItem: TGpRenderItem; const AClip: TGpSceneClip): TGpSceneIssue;
  public
    constructor Create(AScale: Double; const ATarget: TGpRectF; ADraws: TList<TGpSceneDraw>);
    destructor Destroy; override;
    function PushClip(const AItem: TGpRenderItem; var AClip: TGpSceneClip): TGpSceneIssue;
    function AddPaint(const AItem: TGpRenderItem; const AClip: TGpSceneClip): TGpSceneIssue;
  end;

function TGpSceneDiagnostic.RequiresSoftwareFallback: Boolean;
begin
  Result := Code in [gpSceneUnsupportedItem, gpSceneUnsupportedTransform,
    gpSceneUnsupportedRadius, gpSceneUnsupportedColor, gpSceneUnsupportedColorGlyph,
    gpSceneUnsupportedGlyph, gpSceneGlyphAtlasLimit, gpSceneImageAtlasLimit, gpSceneClipLimit];
end;

function Diagnostic(ACode: TGpSceneIssue; AIndex: Integer;
  AKind: TGpRenderItemKind): TGpSceneDiagnostic;
begin
  Result.Code := ACode;
  Result.ItemIndex := AIndex;
  Result.ItemKind := AKind;
end;

function FiniteSpan(AOrigin, AExtent: Double): Boolean;
begin
  if IsNan(AOrigin) or IsInfinite(AOrigin) or IsNan(AExtent) or IsInfinite(AExtent) then
    Exit(False);
  // Only like-signed operands can overflow when forming the end coordinate.
  Result := ((AOrigin > 0) <> (AExtent > 0)) or
    (Abs(AExtent) <= MaxDouble - Abs(AOrigin));
end;

function IntersectBounds(const ARect, AClip: TGpRectF): TGpRectF;
begin
  var Left := Max(ARect.Left, AClip.Left);
  var Top := Max(ARect.Top, AClip.Top);
  var Right := Min(ARect.Right, AClip.Right);
  var Bottom := Min(ARect.Bottom, AClip.Bottom);
  // Check for disjoint bounds before subtracting potentially distant coordinates.
  if (Right <= Left) or (Bottom <= Top) then
    Exit(Default(TGpRectF));
  Result := TGpRectF.Create(Left, Top, Right - Left, Bottom - Top);
end;

function IsBounded(AValue, ALimit: Double): Boolean; inline;
begin
  Result := not (IsNan(AValue) or IsInfinite(AValue)) and (Abs(AValue) <= ALimit);
end;

function TryColor(const AValue: string; out AColor: TGpRgba): Boolean;
begin
  try
    Result := TGpColor.TryParseCssColorRgba(AValue, AColor);
  except
    on E: EMathError do Result := False;
  end;
end;

constructor TGpSceneGeometryBuilder.Create(AScale: Double; const ATarget: TGpRectF;
  ADraws: TList<TGpSceneDraw>);
begin
  inherited Create;
  FScale := AScale;
  FTarget := ATarget;
  FCssTarget := TGpRectF.Create(0, 0, ATarget.Width / AScale, ATarget.Height / AScale);
  FDraws := ADraws;
end;

destructor TGpSceneGeometryBuilder.Destroy;
begin
  FGeometry.Free;
  FTransformIds.Free;
  FTransforms.Free;
  inherited;
end;

function TGpSceneGeometryBuilder.Prepare(const AItem: TGpRenderItem; AAxes: Cardinal;
  out AShape: TGpSceneGeometry; out AInverse: TGpMatrix; out ABounds: TGpRectF): TGpSceneIssue;
const
  LocalLimit = 1 shl 16;
  RebasedLimit = 1 shl 20;
  OriginLimit = 1.0e12;
begin
  Result := gpSceneNoIssue;
  AShape := Default(TGpSceneGeometry);
  var Rect := AItem.Rect;
  if AItem.Kind = gpRenderClip then
    Rect := AItem.ClipRectWithin(Rect, FCssTarget);
  AShape.Rect := Rect;
  AShape.Axes := AAxes;
  ABounds := Default(TGpRectF);
  AInverse := TGpMatrix.Identity;
  if not (FiniteSpan(Rect.Left, Rect.Width) and FiniteSpan(Rect.Top, Rect.Height)) then
    Exit(gpSceneInvalidGeometry);
  for var I := 0 to High(AItem.CornerRadius) do
  begin
    var Radius := AItem.CornerRadius[I];
    if not IsBounded(Radius, LocalLimit) or (Radius < 0) then Exit(gpSceneUnsupportedRadius);
    if Radius = 0 then Continue;
    if (Length(AItem.CornerRadius) <> 8) or (AAxes <> 3) then Exit(gpSceneUnsupportedRadius);
    AShape.Radius[I] := Radius;
    AShape.Rounded := True;
  end;

  if not AItem.HasTransform then
  begin
    var Visible := IntersectBounds(Rect, FCssTarget);
    ABounds := TGpRectF.Create(Visible.Left * FScale, Visible.Top * FScale,
      Visible.Width * FScale, Visible.Height * FScale);
    if not AShape.Rounded then
    begin
      AInverse := TGpMatrix.Scaling(1 / FScale, 1 / FScale);
      Exit;
    end;
  end;
  var M := TGpMatrix.Identity;
  if AItem.HasTransform then M := AItem.Transform;
  if not (IsBounded(M.A, 256) and IsBounded(M.B, 256) and
          IsBounded(M.C, 256) and IsBounded(M.D, 256) and
          IsBounded(M.E, OriginLimit) and IsBounded(M.F, OriginLimit) and
          IsBounded(Rect.Left, OriginLimit) and IsBounded(Rect.Top, OriginLimit) and
          IsBounded(Rect.Width, OriginLimit) and IsBounded(Rect.Height, OriginLimit)) then
    Exit(gpSceneUnsupportedTransform);
  var Largest := Max(Max(Abs(M.A), Abs(M.B)), Max(Abs(M.C), Abs(M.D)));
  var RelativeDet := Abs(M.A * M.D - M.B * M.C) / Max(Sqr(Largest), 1e-24);
  if (Largest < 1e-10) or (RelativeDet <= 1e-12) then
    Exit(gpSceneUnsupportedTransform);
  if not M.TryInverse(AInverse) then Exit(gpSceneUnsupportedTransform);
  if (Abs(Rect.Left) > LocalLimit) or (Abs(Rect.Top) > LocalLimit) or
     (Abs(AInverse.E) > LocalLimit) or (Abs(AInverse.F) > LocalLimit) then
  begin
    // Move the local origin before inversion; the large translation cancels in Double.
    M := M * TGpMatrix.Translation(Rect.Left, Rect.Top);
    Rect.Left := 0;
    Rect.Top := 0;
    AShape.Rect := Rect;
  end;
  M := TGpMatrix.Scaling(FScale, FScale) * M;
  AShape.DeviceOrigin := TGpPointF.Create(M.E, M.F);
  if not M.TryInverse(AInverse) then Exit(gpSceneUnsupportedTransform);
  if not (IsBounded(AInverse.A, OriginLimit) and IsBounded(AInverse.B, OriginLimit) and
          IsBounded(AInverse.C, OriginLimit) and IsBounded(AInverse.D, OriginLimit) and
          IsBounded(AInverse.E, 1e16) and IsBounded(AInverse.F, 1e16)) then
    Exit(gpSceneUnsupportedTransform);
  AShape.Precise := (RelativeDet <= 1e-6) or
    not (IsBounded(AInverse.A, 4096) and IsBounded(AInverse.B, 4096) and
         IsBounded(AInverse.C, 4096) and IsBounded(AInverse.D, 4096) and
         IsBounded(AInverse.E, RebasedLimit) and IsBounded(AInverse.F, RebasedLimit) and
         IsBounded(Rect.Right, RebasedLimit) and IsBounded(Rect.Bottom, RebasedLimit));
  if AAxes = 3 then
  begin
    if not Rect.IsEmpty then
    begin
      var Projected := Rect.TransformBounds(M);
      if AItem.HasTransform then
      begin
        // A reflected local low edge can lie on the projected high edge.
        const Pad = 1 / 1024;
        if (M.A <= 0) and (M.C <= 0) then Projected.Width := Projected.Width + Pad;
        if (M.B <= 0) and (M.D <= 0) then Projected.Height := Projected.Height + Pad;
      end;
      ABounds := IntersectBounds(Projected, FTarget);
    end;
  end
  else if (((AAxes and 1) = 0) or (Rect.Width > 0)) and
          (((AAxes and 2) = 0) or (Rect.Height > 0)) then
    ABounds := FTarget; // a local single-axis clip becomes an unbounded strip
end;

function TGpSceneGeometryBuilder.AddGeometry(AShape: TGpSceneGeometry;
  const AInverse: TGpMatrix): Integer;
begin
  AShape.Precise := AShape.Precise or (Max(FTarget.Width, FTarget.Height) > (1 shl 18)) or
    (((AShape.Axes and 1) <> 0) and (Single(AShape.Rect.Right) <= Single(AShape.Rect.Left))) or
    (((AShape.Axes and 2) <> 0) and (Single(AShape.Rect.Bottom) <= Single(AShape.Rect.Top)));
  if FGeometry = nil then
  begin
    FGeometry := TList<TGpSceneGeometry>.Create;
    FTransforms := TList<TGpMatrix>.Create;
    FTransformIds := TDictionary<TGpMatrix, Integer>.Create;
  end;
  if not FTransformIds.TryGetValue(AInverse, AShape.TransformIndex) then
  begin
    AShape.TransformIndex := FTransforms.Add(AInverse);
    FTransformIds.Add(AInverse, AShape.TransformIndex);
  end;
  Result := FGeometry.Add(AShape) + 1;
end;

function TGpSceneGeometryBuilder.PushClip(const AItem: TGpRenderItem;
  var AClip: TGpSceneClip): TGpSceneIssue;
begin
  var Axes: Cardinal := 0;
  if gpScrollHorizontal in AItem.ClipAxes then Axes := Axes or 1;
  if gpScrollVertical in AItem.ClipAxes then Axes := Axes or 2;
  if Axes = 0 then Exit(gpSceneNoIssue);
  var Shape: TGpSceneGeometry;
  var Inverse: TGpMatrix;
  var Bounds: TGpRectF;
  Result := Prepare(AItem, Axes, Shape, Inverse, Bounds);
  if Result <> gpSceneNoIssue then Exit;
  AClip.Bounds := IntersectBounds(Bounds, AClip.Bounds);
  if AClip.Bounds.IsEmpty or not (AItem.HasTransform or Shape.Rounded) then Exit;
  Shape.Parent := AClip.Head;
  if AClip.Depth = 8 then
  begin
    Shape.MaskBounds := AClip.Bounds;
    AClip.Depth := 0;
  end;
  AClip.Head := AddGeometry(Shape, Inverse);
  Inc(AClip.Depth);
end;

function TGpSceneGeometryBuilder.AddRect(const AItem: TGpRenderItem; const AClip: TGpSceneClip;
  ADraw: TGpSceneDraw; AUseShape: Boolean): TGpSceneIssue;
begin
  var Shape: TGpSceneGeometry;
  var Inverse: TGpMatrix;
  Result := Prepare(AItem, 3, Shape, Inverse, ADraw.Bounds);
  if Result <> gpSceneNoIssue then Exit;
  ADraw.Bounds := IntersectBounds(ADraw.Bounds, AClip.Bounds);
  if ADraw.Bounds.IsEmpty or ((ADraw.Color.A = 0) and
    (not ADraw.HasGradient or (ADraw.GradientEnd.A = 0))) then Exit;
  ADraw.Clip := AClip.Head;
  if AItem.HasTransform or Shape.Rounded or AUseShape then ADraw.Shape := AddGeometry(Shape, Inverse);
  FDraws.Add(ADraw);
end;

function TGpSceneGeometryBuilder.AddBorder(const AItem: TGpRenderItem;
  const AClip: TGpSceneClip): TGpSceneIssue;
begin
  Result := gpSceneNoIssue;
  if Length(AItem.BorderWidths) < 4 then Exit;
  if AItem.HasTransform then Exit(gpSceneUnsupportedTransform);
  for var Radius in AItem.CornerRadius do
    if IsNan(Radius) or (Radius <> 0) then Exit(gpSceneUnsupportedRadius);
  if not (FiniteSpan(AItem.Rect.Left, AItem.Rect.Width) and
          FiniteSpan(AItem.Rect.Top, AItem.Rect.Height)) then Exit(gpSceneInvalidGeometry);
  var Widths: array[0..3] of Integer;
  for var I := 0 to 3 do
  begin
    if not IsBounded(AItem.BorderWidths[I], 1 shl 16) then Exit(gpSceneUnsupportedItem);
    Widths[I] := Max(0, Round(AItem.BorderWidths[I]));
  end;
  var R := AItem.Rect;
  if R.IsEmpty then Exit;
  if (Widths[0] + Widths[2] > R.Height) or (Widths[1] + Widths[3] > R.Width) then
    Exit(gpSceneUnsupportedItem);
  var Item := AItem;
  for var I := 0 to 3 do
  begin
    if Widths[I] = 0 then Continue;
    var DoubleRule := False;
    if I < Length(AItem.BorderStyles) then
    begin
      var Style := AItem.BorderStyles[I];
      if (Style = 'none') or (Style = '') then Continue;
      DoubleRule := Style = 'double';
      if (Style <> 'solid') and not DoubleRule then Exit(gpSceneUnsupportedItem);
    end;
    if I >= Length(AItem.BorderColors) then Continue;
    var Draw := Default(TGpSceneDraw);
    if not TryColor(AItem.BorderColors[I], Draw.Color) then Exit(gpSceneUnsupportedColor);
    if Draw.Color.A <> 255 then Exit(gpSceneUnsupportedItem);
    case I of
      0: Item.Rect := TGpRectF.Create(R.Left, R.Top, R.Width, Widths[0]);
      1: Item.Rect := TGpRectF.Create(R.Right - Widths[1], R.Top + Widths[0], Widths[1],
           R.Height - Widths[0] - Widths[2]);
      2: Item.Rect := TGpRectF.Create(R.Left, R.Bottom - Widths[2], R.Width, Widths[2]);
      3: Item.Rect := TGpRectF.Create(R.Left, R.Top + Widths[0], Widths[3],
           R.Height - Widths[0] - Widths[2]);
    end;
    if DoubleRule then
    begin
      var Thickness := Max(1, Widths[I] div 3);
      if I in [0, 2] then Item.Rect.Height := Thickness
      else Item.Rect.Width := Thickness;
    end;
    Result := AddRect(Item, AClip, Draw);
    if Result <> gpSceneNoIssue then Exit;
    if DoubleRule and (Widths[I] > 1) then
    begin
      if I in [0, 2] then Item.Rect.Top := Item.Rect.Top + Widths[I] - Item.Rect.Height
      else Item.Rect.Left := Item.Rect.Left + Widths[I] - Item.Rect.Width;
      Result := AddRect(Item, AClip, Draw);
      if Result <> gpSceneNoIssue then Exit;
    end;
  end;
end;

function TGpSceneGeometryBuilder.AddDecorations(const AItem: TGpRenderItem;
  const AClip: TGpSceneClip): TGpSceneIssue;
begin
  if (AItem.Text <> '') or (Length(AItem.Glyphs) <> 0) or not AItem.HasBaseline or
     (AItem.PositionedRun.Face = nil) or (Length(AItem.DecorationLines) > 3) then
    Exit(gpSceneUnsupportedItem);
  if AItem.HasTransform then Exit(gpSceneUnsupportedTransform);
  var Style := AItem.DecorationStyle;
  if not ((Style = '') or (Style = 'solid') or (Style = 'double') or
          (Style = 'dotted') or (Style = 'dashed')) then Exit(gpSceneUnsupportedItem);
  var AscentPx := AItem.PositionedRun.Metrics.Ascent;
  if not (IsBounded(AItem.Rect.Left, 1 shl 20) and IsBounded(AItem.Rect.Top, 1 shl 20) and
          IsBounded(AItem.Rect.Width, 1 shl 20) and IsBounded(AItem.BaselineOffset, 1 shl 20) and
          IsBounded(AItem.DecorationThicknessPx, 1 shl 16) and IsBounded(AItem.UnderlineOffsetPx, 1 shl 16) and
          IsBounded(AItem.FontSizePx, 1 shl 16) and IsBounded(AscentPx, 1 shl 16)) then
    Exit(gpSceneInvalidGeometry);
  var Draw := Default(TGpSceneDraw);
  if not TryColor(AItem.DecorationColor, Draw.Color) and not TryColor(AItem.Color, Draw.Color) then
    Draw.Color := TGpRgba.Create(0, 0, 0);
  var Baseline := Round(AItem.Rect.Top + AItem.BaselineOffset);
  var Ascent := Round(AscentPx);
  var Thickness := Max(1, Round(AItem.DecorationThicknessPx));
  var Offset := Round(AItem.UnderlineOffsetPx);
  if Offset <= 0 then Offset := Max(1, Round(AItem.FontSizePx * 0.15));
  var Left := Round(AItem.Rect.Left);
  var Width := Round(AItem.Rect.Width);
  var Step: Int64 := 0;
  var Stroke := Thickness;
  if Style = 'dotted' then Step := 2 * Thickness
  else if Style = 'dashed' then
  begin
    Step := 5 * Thickness;
    Stroke := 3 * Thickness;
  end;
  if (Step <> 0) and (Width > Step * 512) then Exit(gpSceneUnsupportedItem);
  var Item := AItem;
  Result := gpSceneNoIssue;
  for var Line in AItem.DecorationLines do
  begin
    var Y: Int64;
    if Line = 'underline' then Y := Baseline + Offset
    else if Line = 'overline' then Y := Baseline - Ascent
    else if Line = 'line-through' then Y := Baseline - Max(1, Ascent div 4)
    else Continue;
    if Step <> 0 then
    begin
      var X: Int64 := 0;
      while X < Width do
      begin
        var Run := Stroke;
        if Style = 'dashed' then Run := Min(Run, Width - X);
        Item.Rect := TGpRectF.Create(Left + X, Y, Run, Thickness);
        Result := AddRect(Item, AClip, Draw);
        if Result <> gpSceneNoIssue then Exit;
        Inc(X, Step);
      end;
      Continue;
    end;
    Item.Rect := TGpRectF.Create(Left, Y, Width, Thickness);
    Result := AddRect(Item, AClip, Draw);
    if Result <> gpSceneNoIssue then Exit;
    if Style = 'double' then
    begin
      Item.Rect.Top := Item.Rect.Top + Thickness + 1;
      Result := AddRect(Item, AClip, Draw);
      if Result <> gpSceneNoIssue then Exit;
    end;
  end;
end;

function TGpSceneGeometryBuilder.AddGradient(const AItem: TGpRenderItem;
  const AClip: TGpSceneClip): TGpSceneIssue;
begin
  var Gradient := AItem.SvgFillGradient;
  if (AItem.Tag <> 'rect') or (Length(Gradient.Stops) <> 2) or Gradient.Radial or
     ((Gradient.Spread <> '') and (Gradient.Spread <> 'pad')) or
     (AItem.SvgFillOpacity <> 1) or (AItem.SvgStrokeWidth <> 0) or
     (Length(AItem.SvgStrokeGradient.Stops) <> 0) or
     (Length(AItem.ImageBytes) <> 0) or (AItem.SvgScene <> nil) then
    Exit(gpSceneUnsupportedItem);
  var StartOffset := Gradient.Stops[0].Offset;
  var EndOffset := Gradient.Stops[1].Offset;
  if not (IsBounded(StartOffset, 1) and IsBounded(EndOffset, 1) and
          (StartOffset >= 0) and (EndOffset > StartOffset)) then Exit(gpSceneUnsupportedItem);
  if (Length(AItem.SvgContours) <> 1) or (AItem.SvgContours[0] <> 0) or
     (Length(AItem.Points) <> 5) then Exit(gpSceneUnsupportedItem);
  var R := AItem.Rect;
  if not (IsBounded(R.Left, 1 shl 16) and IsBounded(R.Top, 1 shl 16) and
          IsBounded(R.Width, 1 shl 16) and IsBounded(R.Height, 1 shl 16) and
          IsBounded(R.Right, 1 shl 16) and IsBounded(R.Bottom, 1 shl 16)) then
    Exit(gpSceneUnsupportedItem);
  var P := AItem.Points;
  if (P[0] <> TGpPointF.Create(R.Left, R.Top)) or (P[1] <> TGpPointF.Create(R.Right, R.Top)) or
     (P[2] <> TGpPointF.Create(R.Right, R.Bottom)) or
     (P[3] <> TGpPointF.Create(R.Left, R.Bottom)) or (P[4] <> P[0]) then
    Exit(gpSceneUnsupportedItem);
  var Draw := Default(TGpSceneDraw);
  Draw.Color := Gradient.Stops[0].Color;
  Draw.GradientEnd := Gradient.Stops[1].Color;
  var Clip := AClip;
  try
    var ToLayout := TGpMatrix.Identity;
    if AItem.HasTransform then ToLayout := AItem.Transform;
    var ToLocal: TGpMatrix;
    if not ToLayout.TryInverse(ToLocal) then Exit(gpSceneUnsupportedTransform);
    for var SvgClip in AItem.SvgClips do
    begin
      var ClipItem := TGpRenderItem.CreateClip(SvgClip.Rect, SvgClip.Axes);
      if not SvgClip.ToLocal.TryInverse(ClipItem.Transform) then Exit(gpSceneUnsupportedTransform);
      ClipItem.Transform := ToLayout * ClipItem.Transform;
      ClipItem.HasTransform := not ClipItem.Transform.IsIdentity;
      Result := PushClip(ClipItem, Clip);
      if Result <> gpSceneNoIssue then Exit;
    end;
    var DX := Gradient.EndPoint.X - Gradient.StartPoint.X;
    var DY := Gradient.EndPoint.Y - Gradient.StartPoint.Y;
    var Len2 := Sqr(DX) + Sqr(DY);
    if Len2 = 0 then
      Draw.Color := Draw.GradientEnd
    else
    begin
      var M := Gradient.Inverse * ToLocal;
      var Span := EndOffset - StartOffset;
      Draw.GradientX := (M.A * DX + M.B * DY) / Len2 / FScale / Span;
      Draw.GradientY := (M.C * DX + M.D * DY) / Len2 / FScale / Span;
      Draw.GradientBias := (((M.E - Gradient.StartPoint.X) * DX +
        (M.F - Gradient.StartPoint.Y) * DY) / Len2 - StartOffset) / Span;
      if not (IsBounded(Draw.GradientX, 256) and IsBounded(Draw.GradientY, 256) and
              IsBounded(Draw.GradientBias, 1 shl 16)) then Exit(gpSceneUnsupportedItem);
      Draw.HasGradient := True;
    end;
  except
    on E: EMathError do Exit(gpSceneUnsupportedItem);
  end;
  Result := AddRect(AItem, Clip, Draw, True);
end;

function TGpSceneGeometryBuilder.AddPaint(const AItem: TGpRenderItem;
  const AClip: TGpSceneClip): TGpSceneIssue;
begin
  var Draw := Default(TGpSceneDraw);
  case AItem.Kind of
    gpRenderBorder: Exit(AddBorder(AItem, AClip));
    gpRenderText: Exit(AddDecorations(AItem, AClip));
    gpRenderSvgShape: Exit(AddGradient(AItem, AClip));
    gpRenderBackground, gpRenderSelection, gpRenderCaret, gpRenderScrollbar:
      if not TryColor(AItem.Color, Draw.Color) then
        case AItem.Kind of
          gpRenderScrollbar: Draw.Color := TGpRgba.Create(240, 240, 240);
          gpRenderCaret: Draw.Color := TGpRgba.Create(0, 0, 0);
          gpRenderSelection: Exit(gpSceneNoIssue);
        else
          Exit(gpSceneUnsupportedColor);
        end;
  else
    Exit(gpSceneUnsupportedItem);
  end;
  if AItem.Kind <> gpRenderScrollbar then Exit(AddRect(AItem, AClip, Draw));
  var Item := AItem;
  Item.CornerRadius := nil;
  Result := AddRect(Item, AClip, Draw);
  if Result <> gpSceneNoIssue then Exit;
  Item.Rect := AItem.ThumbRect;
  if not TryColor(AItem.StrokeColor, Draw.Color) then Draw.Color := TGpRgba.Create(160, 160, 160);
  Result := AddRect(Item, AClip, Draw);
end;

function AddGlyphDraws(const AItem: TGpRenderItem; const AClip: TGpSceneClip; AScale: Double;
  AAtlas: TGpGlyphAtlas; ADraws: TList<TGpSceneDraw>;
  var APages: TArray<IGpGlyphAtlasPage>): TGpSceneIssue;
const
  MaxOrigin = 1 shl 25;
  PhaseSteps = 8;
begin
  var Run := AItem.PositionedRun;
  var Face: IGpGlyphMaskFace;
  if not Supports(Run.Face, IGpGlyphMaskFace, Face) then Exit(gpSceneUnsupportedGlyph);
  if not Face.CanUseGrayscaleMasks then Exit(gpSceneUnsupportedColorGlyph);
  if (Length(AItem.GlyphOutlines) <> Length(Run.Glyphs)) or
    (Length(AItem.GlyphOrigins) <> Length(Run.Glyphs)) or (Length(Run.Glyphs) > 4096) then
    Exit(gpSceneUnsupportedGlyph);
  var Matrix := TGpMatrix.Identity;
  if AItem.HasTransform then Matrix := AItem.Transform;
  if (Matrix.B <> 0) or (Matrix.C <> 0) or (Matrix.A <> Matrix.D) or
     not ((Matrix.A > 0) and (Matrix.A <= 64)) then Exit(gpSceneUnsupportedTransform);
  var DeviceScale := AScale * Matrix.A;
  if (AItem.SvgFillOpacity <> 1) or AItem.SvgEvenOdd or
    ((AItem.SvgStrokeWidth > 0) and not SameText(AItem.StrokeColor, 'none')) or
    (Length(AItem.SvgClips) <> 0) or (Length(AItem.SvgFillGradient.Stops) <> 0) or
    (Length(AItem.ImageBytes) <> 0) or (AItem.SvgScene <> nil) then Exit(gpSceneUnsupportedGlyph);
  var Draw := Default(TGpSceneDraw);
  try
    if not TGpColor.TryParseCssColorRgba(AItem.Color, Draw.Color) then Exit(gpSceneUnsupportedColor);
  except
    on E: EMathError do Exit(gpSceneUnsupportedColor);
  end;
  if (Draw.Color.A = 0) or AClip.Bounds.IsEmpty then Exit(gpSceneNoIssue);
  Draw.Clip := AClip.Head;
  var JointClip := (AClip.Head <> 0) or (Frac(AClip.Bounds.Left) <> 0) or
    (Frac(AClip.Bounds.Top) <> 0) or (Frac(AClip.Bounds.Right) <> 0) or
    (Frac(AClip.Bounds.Bottom) <> 0);
  var FirstDraw := ADraws.Count;
  for var I := 0 to High(Run.Glyphs) do
  begin
    var Glyph := Run.Glyphs[I];
    var Origin := Matrix.TransformPoint(AItem.TextOrigin + AItem.GlyphOrigins[I]);
    if Length(AItem.GlyphOutlines[I]) = 0 then Continue;
    if not ((Abs(Origin.X) <= MaxOrigin / AScale) and (Abs(Origin.Y) <= MaxOrigin / AScale)) then
      Exit(gpSceneInvalidGeometry);
    var X := Origin.X * AScale;
    var Y := Origin.Y * AScale;
    if not JointClip then
    begin
      X := Round(X * PhaseSteps) / PhaseSteps;
      Y := Round(Y * PhaseSteps) / PhaseSteps;
    end;
    var IX := Floor(X);
    var IY := Floor(Y);
    var Mask: TGpGlyphMask;
    if not AAtlas.TryMask(Run, Glyph.Id, AItem.GlyphOutlines[I], DeviceScale,
      TGpPointF.Create(X - IX, Y - IY), Mask) then Exit(gpSceneGlyphAtlasLimit);
    if Mask.Page = nil then Continue;
    var Quad := TGpRectF.Create(IX + Mask.LeftBearing, IY + Mask.TopBearing, Mask.Width, Mask.Height);
    Draw.Bounds := IntersectBounds(Quad, AClip.Bounds);
    if Draw.Bounds.IsEmpty then Continue;
    // Software fills the run's contours together. Separate draws can change
    // coverage when more than one glyph in that run contributes to a pixel.
    for var J := FirstDraw to ADraws.Count - 1 do
      if not IntersectBounds(Draw.Bounds, ADraws[J].Bounds).IsEmpty then Exit(gpSceneUnsupportedGlyph);
    Draw.MaskX := Mask.X + Floor(Draw.Bounds.Left - Quad.Left);
    Draw.MaskY := Mask.Y + Floor(Draw.Bounds.Top - Quad.Top);
    var PageIndex := 0;
    while (PageIndex < Length(APages)) and (APages[PageIndex] <> Mask.Page) do Inc(PageIndex);
    if PageIndex = Length(APages) then APages := APages + [Mask.Page];
    Draw.MaskPage := PageIndex + 1;
    ADraws.Add(Draw);
  end;
  Result := gpSceneNoIssue;
end;

function AddImageDraw(const AItem: TGpRenderItem; const AClip: TGpSceneClip; AScale: Double;
  ADraws: TList<TGpSceneDraw>; AImages: TList<TGpSceneImage>;
  AVersions: TDictionary<Int64, Integer>; var AImageBytes: Int64): TGpSceneIssue;
const
  MaxImageBytes = 64 * 1024 * 1024;
begin
  Result := gpSceneNoIssue;
  if (Length(AItem.ImageBytes) = 0) or AClip.Bounds.IsEmpty then Exit;
  if AItem.HasTransform then Exit(gpSceneUnsupportedTransform);
  for var Radius in AItem.CornerRadius do
    if IsNan(Radius) or (Radius <> 0) then Exit(gpSceneUnsupportedRadius);
  if not (FiniteSpan(AItem.Rect.Left, AItem.Rect.Width) and
          FiniteSpan(AItem.Rect.Top, AItem.Rect.Height)) then Exit(gpSceneInvalidGeometry);
  var CssClip := TGpRectF.Create(AClip.Bounds.Left / AScale, AClip.Bounds.Top / AScale,
    AClip.Bounds.Width / AScale, AClip.Bounds.Height / AScale);
  var Visible := IntersectBounds(AItem.Rect, CssClip);
  if Visible.IsEmpty then Exit;

  var Image: TGpSceneImage;
  var Pixels: TArray<TGpRgba>;
  var Index: Integer;
  var Generation := AItem.ImageVersion.Generation;
  var Known := (Generation <> 0) and AVersions.TryGetValue(Generation, Index);
  if Known then
    Image := AImages[Index]
  else
  begin
    if not TGpImageDecoder.TryDecodeRaster(AItem.ImageBytes, Image.FWidth, Image.FHeight, Pixels) then
      Exit; // The software painter also leaves missing or undecodable images unpainted.
    Image.FVersion := AItem.ImageVersion;
  end;

  var Dest: TGpRectF;
  try
    Dest := AItem.ImageObjectRect(Image.Width, Image.Height);
  except
    on E: EMathError do Exit(gpSceneInvalidGeometry);
  end;
  if not (FiniteSpan(Dest.Left, Dest.Width) and FiniteSpan(Dest.Top, Dest.Height)) then
    Exit(gpSceneInvalidGeometry);
  Visible := IntersectBounds(Dest, Visible);
  if Visible.IsEmpty then Exit;
  if not Known then
  begin
    var ByteCount := Int64(Length(Pixels)) * SizeOf(TGpRgba);
    if ByteCount > MaxImageBytes - AImageBytes then Exit(gpSceneImageAtlasLimit);
    SetLength(Image.FBytes, Integer(ByteCount));
    Move(Pixels[0], Image.FBytes[0], Integer(ByteCount));
    Inc(AImageBytes, ByteCount);
    Index := AImages.Add(Image);
    if Generation <> 0 then AVersions.Add(Generation, Index);
  end;

  var Draw := Default(TGpSceneDraw);
  Draw.Bounds := TGpRectF.Create(Visible.Left * AScale, Visible.Top * AScale,
    Visible.Width * AScale, Visible.Height * AScale);
  var U0 := EnsureRange((Visible.Left - Dest.Left) / Dest.Width, 0.0, 1.0);
  var V0 := EnsureRange((Visible.Top - Dest.Top) / Dest.Height, 0.0, 1.0);
  var U1 := EnsureRange((Visible.Right - Dest.Left) / Dest.Width, U0, 1.0);
  var V1 := EnsureRange((Visible.Bottom - Dest.Top) / Dest.Height, V0, 1.0);
  Draw.ImageUV := TGpRectF.Create(U0, V0, U1 - U0, V1 - V0);
  Draw.ImageIndex := Index + 1;
  Draw.Clip := AClip.Head;
  ADraws.Add(Draw);
end;

class function TGpRenderScene.Capture(const AList: TGpDisplayList; AWidth, AHeight: Integer;
  const AClearColor: TGpRgba; AAtlas: TGpGlyphAtlas; AScale: Double):
  TGpResult<TGpRenderScene, TGpSceneDiagnostic>;
type
  TCaptureResult = TGpResult<TGpRenderScene, TGpSceneDiagnostic>;
var
  Scene: TGpRenderScene;
  Scope: TGpSceneScope;
  FirstIssue: TGpSceneDiagnostic;
begin
  if (AWidth <= 0) or (AHeight <= 0) or not ((AScale >= 1 / 64) and (AScale <= 64)) then
    Exit(TCaptureResult.Err(Diagnostic(gpSceneInvalidTarget, -1, gpRenderBoxRect)));
  Scene.FWidth := AWidth;
  Scene.FHeight := AHeight;
  Scene.FClearColor := AClearColor;
  var Target := TGpRectF.Create(0, 0, AWidth, AHeight);
  var Clip := Default(TGpSceneClip);
  Clip.Bounds := Target;
  FirstIssue.Code := gpSceneNoIssue;
  var Scopes := TList<TGpSceneScope>.Create;
  var Draws: TList<TGpSceneDraw> := nil;
  var Geometry: TGpSceneGeometryBuilder := nil;
  var Images: TList<TGpSceneImage> := nil;
  var Versions: TDictionary<Int64, Integer> := nil;
  var ImageBytes: Int64 := 0;
  try
    try
      Draws := TList<TGpSceneDraw>.Create;
      Geometry := TGpSceneGeometryBuilder.Create(AScale, Target, Draws);
      for var Index := 0 to AList.Count - 1 do
      begin
        var Item := AList.Item(Index);
        case Item.Kind of
          gpRenderBoxRect:
            Continue; // layout metadata, never paint
          gpRenderClip, gpRenderOpacityGroup:
            begin
              if Item.Kind = gpRenderClip then
                Scope.EndKind := gpRenderClipEnd
              else
                Scope.EndKind := gpRenderOpacityEnd;
              Scope.ItemIndex := Index;
              Scope.PreviousClip := Clip;
              Scopes.Add(Scope);
            end;
          gpRenderClipEnd, gpRenderOpacityEnd:
            begin
              if Scopes.Count = 0 then
                Exit(TCaptureResult.Err(Diagnostic(gpSceneUnexpectedEnd, Index, Item.Kind)));
              Scope := Scopes.Last;
              if Item.Kind <> Scope.EndKind then
                Exit(TCaptureResult.Err(Diagnostic(gpSceneMismatchedEnd, Index, Item.Kind)));
              Clip := Scope.PreviousClip;
              Scopes.Delete(Scopes.Count - 1);
              Continue;
            end;
        end;
        // Continue checking scope syntax even when the frame cannot be compiled.
        if FirstIssue.Code <> gpSceneNoIssue then
          Continue;
        if Item.Kind = gpRenderImage then
        begin
          var ImageIssue: TGpSceneIssue;
          try
            if Images = nil then
            begin
              Images := TList<TGpSceneImage>.Create;
              Versions := TDictionary<Int64, Integer>.Create;
            end;
            ImageIssue := AddImageDraw(Item, Clip, AScale, Draws, Images, Versions, ImageBytes);
          except
            on E: EOutOfMemory do ImageIssue := gpSceneImageAtlasLimit;
          end;
          if ImageIssue <> gpSceneNoIssue then FirstIssue := Diagnostic(ImageIssue, Index, Item.Kind);
          Continue;
        end;
        if (AAtlas <> nil) and (Item.Kind = gpRenderSvgShape) and (Item.PositionedRun.Face <> nil) then
        begin
          var GlyphIssue := AddGlyphDraws(Item, Clip, AScale, AAtlas, Draws, Scene.FPages);
          if GlyphIssue <> gpSceneNoIssue then FirstIssue := Diagnostic(GlyphIssue, Index, Item.Kind);
          Continue;
        end;
        var Code: TGpSceneIssue;
        if Item.Kind = gpRenderClip then
          Code := Geometry.PushClip(Item, Clip)
        else
          Code := Geometry.AddPaint(Item, Clip);
        if Code <> gpSceneNoIssue then FirstIssue := Diagnostic(Code, Index, Item.Kind);
      end;
      if Scopes.Count <> 0 then
      begin
        var Index := Scopes.Last.ItemIndex;
        Exit(TCaptureResult.Err(Diagnostic(gpSceneUnclosedScope, Index, AList.Item(Index).Kind)));
      end;
      if FirstIssue.Code <> gpSceneNoIssue then
        Exit(TCaptureResult.Err(FirstIssue));
      Scene.FDraws := Draws.ToArray;
      if Images <> nil then Scene.FImages := Images.ToArray;
      if Geometry.FGeometry <> nil then
      begin
        Scene.FGeometry := Geometry.FGeometry.ToArray;
        Scene.FTransforms := Geometry.FTransforms.ToArray;
      end;
      Result := TCaptureResult.Ok(Scene);
    finally
      Versions.Free;
      Images.Free;
      Geometry.Free;
      Draws.Free;
    end;
  finally
    Scopes.Free;
    if AAtlas <> nil then AAtlas.Seal;
  end;
end;

function TGpSceneImage.CopyBytes: TBytes;
begin
  Result := Copy(FBytes);
end;

function TGpRenderScene.ImageCount: Integer;
begin
  Result := Length(FImages);
end;

function TGpRenderScene.ImageAt(AIndex: Integer): TGpSceneImage;
begin
  Result := FImages[AIndex];
end;

function TGpRenderScene.TransformCount: Integer;
begin
  Result := Length(FTransforms);
end;

function TGpRenderScene.TransformAt(AIndex: Integer): TGpMatrix;
begin
  Result := FTransforms[AIndex];
end;

function TGpRenderScene.GeometryCount: Integer;
begin
  Result := Length(FGeometry);
end;

function TGpRenderScene.GeometryAt(AIndex: Integer): TGpSceneGeometry;
begin
  Result := FGeometry[AIndex];
end;

function TGpRenderScene.PageCount: Integer;
begin
  Result := Length(FPages);
end;

function TGpRenderScene.PageAt(AIndex: Integer): IGpGlyphAtlasPage;
begin
  Result := FPages[AIndex];
end;

function TGpRenderScene.DrawCount: Integer;
begin
  Result := Length(FDraws);
end;

function TGpRenderScene.DrawAt(AIndex: Integer): TGpSceneDraw;
begin
  Result := FDraws[AIndex];
end;

end.
