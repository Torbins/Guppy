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
  Gp.Base, Gp.Types, Gp.Render;

type
  TGpSceneIssue = (gpSceneNoIssue, gpSceneUnsupportedItem, gpSceneUnsupportedTransform,
    gpSceneUnsupportedRadius, gpSceneUnsupportedColor, gpSceneInvalidTarget,
    gpSceneInvalidGeometry, gpSceneUnexpectedEnd, gpSceneMismatchedEnd,
    gpSceneUnclosedScope);

  TGpSceneDiagnostic = record
    Code: TGpSceneIssue;
    ItemIndex: Integer; // zero-based, -1 for a target error
    ItemKind: TGpRenderItemKind; // only meaningful when ItemIndex >= 0
    function RequiresSoftwareFallback: Boolean; inline;
  end;

  TGpSceneDraw = record
    Bounds: TGpRectF; // half-open device bounds, clipped to the target and active clips
    Color: TGpRgba;   // straight sRGB RGBA; premultiply when encoding the batch
  end;

  TGpRenderScene = record
  strict private
    FWidth, FHeight: Integer;
    FClearColor: TGpRgba;
    FDraws: TArray<TGpSceneDraw>;
  public
    // Synchronous owner-thread capture at device scale 1. No source data is retained.
    class function Capture(const AList: TGpDisplayList; AWidth, AHeight: Integer;
      const AClearColor: TGpRgba): TGpResult<TGpRenderScene, TGpSceneDiagnostic>; static;
    function DrawCount: Integer; inline;
    function DrawAt(AIndex: Integer): TGpSceneDraw; inline;
    property Width: Integer read FWidth;
    property Height: Integer read FHeight;
    property ClearColor: TGpRgba read FClearColor;
  end;

implementation

uses
  System.Math, System.SysUtils, System.Generics.Collections, Gp.Color;

type
  TGpSceneScope = record
    EndKind: TGpRenderItemKind;
    ItemIndex: Integer;
    PreviousClip: TGpRectF;
  end;

function TGpSceneDiagnostic.RequiresSoftwareFallback: Boolean;
begin
  Result := Code in [gpSceneUnsupportedItem, gpSceneUnsupportedTransform,
    gpSceneUnsupportedRadius, gpSceneUnsupportedColor];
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

class function TGpRenderScene.Capture(const AList: TGpDisplayList; AWidth, AHeight: Integer;
  const AClearColor: TGpRgba): TGpResult<TGpRenderScene, TGpSceneDiagnostic>;
type
  TCaptureResult = TGpResult<TGpRenderScene, TGpSceneDiagnostic>;
var
  Scene: TGpRenderScene;
  Scope: TGpSceneScope;
  Draw: TGpSceneDraw;
  FirstIssue: TGpSceneDiagnostic;
begin
  if (AWidth <= 0) or (AHeight <= 0) then
    Exit(TCaptureResult.Err(Diagnostic(gpSceneInvalidTarget, -1, gpRenderBoxRect)));
  Scene.FWidth := AWidth;
  Scene.FHeight := AHeight;
  Scene.FClearColor := AClearColor;
  var Target := TGpRectF.Create(0, 0, AWidth, AHeight);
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
        var Code := ClassifyPaint(Item, Target, Draw);
        if Code <> gpSceneNoIssue then
        begin
          FirstIssue := Diagnostic(Code, Index, Item.Kind);
          Continue;
        end;
        Draw.Bounds := IntersectBounds(Draw.Bounds, Clip);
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
  end;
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
