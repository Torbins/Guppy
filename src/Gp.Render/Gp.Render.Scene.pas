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
  Gp.Base, Gp.Types, Gp.Render, Gp.Render.GlyphAtlas;

type
  TGpSceneIssue = (gpSceneNoIssue, gpSceneUnsupportedItem, gpSceneUnsupportedTransform,
    gpSceneUnsupportedRadius, gpSceneUnsupportedColor, gpSceneInvalidTarget,
    gpSceneInvalidGeometry, gpSceneUnexpectedEnd, gpSceneMismatchedEnd,
    gpSceneUnclosedScope, gpSceneUnsupportedColorGlyph, gpSceneUnsupportedGlyph,
    gpSceneGlyphAtlasLimit);

  TGpSceneDiagnostic = record
    Code: TGpSceneIssue;
    ItemIndex: Integer; // zero-based, -1 for a target error
    ItemKind: TGpRenderItemKind; // only meaningful when ItemIndex >= 0
    function RequiresSoftwareFallback: Boolean; inline;
  end;

  TGpSceneDraw = record
    Bounds: TGpRectF; // half-open device bounds, clipped to the target and active clips
    Color: TGpRgba;   // straight sRGB RGBA; premultiply when encoding the batch
    MaskPage: Integer; // 1-based; zero is a solid rectangle
    MaskX, MaskY: Integer;
  end;

  TGpRenderScene = record
  strict private
    FWidth, FHeight: Integer;
    FClearColor: TGpRgba;
    FDraws: TArray<TGpSceneDraw>;
    FPages: TArray<IGpGlyphAtlasPage>;
  public
    // Synchronous owner-thread capture at device scale 1. No source data is retained.
    class function Capture(const AList: TGpDisplayList; AWidth, AHeight: Integer;
      const AClearColor: TGpRgba; AAtlas: TGpGlyphAtlas = nil; AScale: Double = 1):
      TGpResult<TGpRenderScene, TGpSceneDiagnostic>; static;
    function DrawCount: Integer; inline;
    function DrawAt(AIndex: Integer): TGpSceneDraw; inline;
    function PageCount: Integer; inline;
    function PageAt(AIndex: Integer): IGpGlyphAtlasPage; inline;
    property Width: Integer read FWidth;
    property Height: Integer read FHeight;
    property ClearColor: TGpRgba read FClearColor;
  end;

implementation

uses
  System.Math, System.SysUtils, System.Generics.Collections, Gp.Color, Gp.Text;

type
  TGpSceneScope = record
    EndKind: TGpRenderItemKind;
    ItemIndex: Integer;
    PreviousClip: TGpRectF;
  end;

function TGpSceneDiagnostic.RequiresSoftwareFallback: Boolean;
begin
  Result := Code in [gpSceneUnsupportedItem, gpSceneUnsupportedTransform,
    gpSceneUnsupportedRadius, gpSceneUnsupportedColor, gpSceneUnsupportedColorGlyph,
    gpSceneUnsupportedGlyph, gpSceneGlyphAtlasLimit];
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

function ClassifyPaint(const AItem: TGpRenderItem; const ATarget: TGpRectF;
  out ADraw: TGpSceneDraw): TGpSceneIssue;
begin
  if not (AItem.Kind in [gpRenderBackground, gpRenderClip]) then
    Exit(gpSceneUnsupportedItem);
  if AItem.HasTransform then
    Exit(gpSceneUnsupportedTransform);
  for var Radius in AItem.CornerRadius do
    if IsNan(Radius) or (Radius <> 0) then
      Exit(gpSceneUnsupportedRadius);

  ADraw.Bounds := AItem.Rect;
  if AItem.Kind = gpRenderClip then
    ADraw.Bounds := AItem.ClipRectWithin(ADraw.Bounds, ATarget);
  if not (FiniteSpan(ADraw.Bounds.Left, ADraw.Bounds.Width) and
          FiniteSpan(ADraw.Bounds.Top, ADraw.Bounds.Height)) then
    Exit(gpSceneInvalidGeometry);
  if AItem.Kind = gpRenderBackground then
    try
      if not TGpColor.TryParseCssColorRgba(AItem.Color, ADraw.Color) then
        Exit(gpSceneUnsupportedColor);
    except
      // The CSS parser can raise on extreme numeric components with FP traps enabled.
      on E: EMathError do
        Exit(gpSceneUnsupportedColor);
    end;
  Result := gpSceneNoIssue;
end;

function AddGlyphDraws(const AItem: TGpRenderItem; const AClip: TGpRectF; AScale: Double;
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
  var Draw: TGpSceneDraw;
  try
    if not TGpColor.TryParseCssColorRgba(AItem.Color, Draw.Color) then Exit(gpSceneUnsupportedColor);
  except
    on E: EMathError do Exit(gpSceneUnsupportedColor);
  end;
  if (Draw.Color.A = 0) or AClip.IsEmpty then Exit(gpSceneNoIssue);
  var FirstDraw := ADraws.Count;
  for var I := 0 to High(Run.Glyphs) do
  begin
    var Glyph := Run.Glyphs[I];
    var Origin := Matrix.TransformPoint(AItem.TextOrigin + AItem.GlyphOrigins[I]);
    if Length(AItem.GlyphOutlines[I]) = 0 then Continue;
    if not ((Abs(Origin.X) <= MaxOrigin / AScale) and (Abs(Origin.Y) <= MaxOrigin / AScale)) then
      Exit(gpSceneInvalidGeometry);
    var X := Round(Origin.X * AScale * PhaseSteps) / PhaseSteps;
    var Y := Round(Origin.Y * AScale * PhaseSteps) / PhaseSteps;
    var IX := Floor(X);
    var IY := Floor(Y);
    var Mask: TGpGlyphMask;
    if not AAtlas.TryMask(Run, Glyph.Id, AItem.GlyphOutlines[I], DeviceScale,
      TGpPointF.Create(X - IX, Y - IY), Mask) then Exit(gpSceneGlyphAtlasLimit);
    if Mask.Page = nil then Continue;
    var Quad := TGpRectF.Create(IX + Mask.LeftBearing, IY + Mask.TopBearing, Mask.Width, Mask.Height);
    Draw.Bounds := IntersectBounds(Quad, AClip);
    if Draw.Bounds.IsEmpty then Continue;
    if (Frac(Draw.Bounds.Left) <> 0) or (Frac(Draw.Bounds.Top) <> 0) or
      (Frac(Draw.Bounds.Right) <> 0) or (Frac(Draw.Bounds.Bottom) <> 0) then Exit(gpSceneUnsupportedGlyph);
    // Software fills the run's contours together. Separate draws can change
    // coverage when more than one glyph in that run contributes to a pixel.
    for var J := FirstDraw to ADraws.Count - 1 do
      if not IntersectBounds(Draw.Bounds, ADraws[J].Bounds).IsEmpty then Exit(gpSceneUnsupportedGlyph);
    Draw.MaskX := Mask.X + Trunc(Draw.Bounds.Left - Quad.Left);
    Draw.MaskY := Mask.Y + Trunc(Draw.Bounds.Top - Quad.Top);
    var PageIndex := 0;
    while (PageIndex < Length(APages)) and (APages[PageIndex] <> Mask.Page) do Inc(PageIndex);
    if PageIndex = Length(APages) then APages := APages + [Mask.Page];
    Draw.MaskPage := PageIndex + 1;
    ADraws.Add(Draw);
  end;
  Result := gpSceneNoIssue;
end;

class function TGpRenderScene.Capture(const AList: TGpDisplayList; AWidth, AHeight: Integer;
  const AClearColor: TGpRgba; AAtlas: TGpGlyphAtlas; AScale: Double):
  TGpResult<TGpRenderScene, TGpSceneDiagnostic>;
type
  TCaptureResult = TGpResult<TGpRenderScene, TGpSceneDiagnostic>;
var
  Scene: TGpRenderScene;
  Scope: TGpSceneScope;
  Draw: TGpSceneDraw;
  FirstIssue: TGpSceneDiagnostic;
begin
  if (AWidth <= 0) or (AHeight <= 0) or not ((AScale >= 1 / 64) and (AScale <= 64)) then
    Exit(TCaptureResult.Err(Diagnostic(gpSceneInvalidTarget, -1, gpRenderBoxRect)));
  Scene.FWidth := AWidth;
  Scene.FHeight := AHeight;
  Scene.FClearColor := AClearColor;
  var Target := TGpRectF.Create(0, 0, AWidth, AHeight);
  var CssTarget := TGpRectF.Create(0, 0, AWidth / AScale, AHeight / AScale);
  var Clip := Target;
  FirstIssue.Code := gpSceneNoIssue;
  var Scopes := TList<TGpSceneScope>.Create;
  try
    var Draws := TList<TGpSceneDraw>.Create;
    try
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
        if (AAtlas <> nil) and (Item.Kind = gpRenderSvgShape) and (Item.PositionedRun.Face <> nil) then
        begin
          var GlyphIssue := AddGlyphDraws(Item, Clip, AScale, AAtlas, Draws, Scene.FPages);
          if GlyphIssue <> gpSceneNoIssue then FirstIssue := Diagnostic(GlyphIssue, Index, Item.Kind);
          Continue;
        end;
        Draw := Default(TGpSceneDraw);
        var Code := ClassifyPaint(Item, CssTarget, Draw);
        if Code <> gpSceneNoIssue then
        begin
          FirstIssue := Diagnostic(Code, Index, Item.Kind);
          Continue;
        end;
        Draw.Bounds := IntersectBounds(Draw.Bounds, CssTarget);
        Draw.Bounds := IntersectBounds(TGpRectF.Create(Draw.Bounds.Left * AScale,
          Draw.Bounds.Top * AScale, Draw.Bounds.Width * AScale, Draw.Bounds.Height * AScale), Clip);
        if Item.Kind = gpRenderClip then
          Clip := Draw.Bounds
        else if not Draw.Bounds.IsEmpty and (Draw.Color.A <> 0) then
          Draws.Add(Draw);
      end;
      if Scopes.Count <> 0 then
      begin
        var Index := Scopes.Last.ItemIndex;
        Exit(TCaptureResult.Err(Diagnostic(gpSceneUnclosedScope, Index, AList.Item(Index).Kind)));
      end;
      if FirstIssue.Code <> gpSceneNoIssue then
        Exit(TCaptureResult.Err(FirstIssue));
      Scene.FDraws := Draws.ToArray;
      Result := TCaptureResult.Ok(Scene);
    finally
      Draws.Free;
    end;
  finally
    Scopes.Free;
    if AAtlas <> nil then AAtlas.Seal;
  end;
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
