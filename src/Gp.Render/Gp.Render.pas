{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

unit Gp.Render;

// Gp.Render - staged display-list scaffolding (Delphi-native; no Gecko).
// Walks a laid-out TGpBox tree and emits a flat list of draw items:
// box rects, backgrounds, per-side borders (39.a), text runs (39.b),
// images (39.c), overflow clips (37.g) and SVG shapes (37.j).

{$ALIGN 8}
{$MINENUMSIZE 4}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

interface

uses
  System.SysUtils, System.Math, Gp.Types, Gp.Layout, Gp.Style, Gp.Dom, Gp.Text, Gp.Collections;

type
  TGpSvgGradientStop = record
    Offset: Double;
    Color: TGpRgba;
  end;

  TGpSvgGradient = record
    Stops: TArray<TGpSvgGradientStop>;
    Inverse: TGpMatrix;   // layout coordinates to gradient coordinates
    StartPoint, EndPoint: TGpPointF; // radial: focus and center
    Radius, FocalRadius: Double;
    Radial: Boolean;
    Spread: string;
    function TrySolidColor(out AColor: TGpRgba): Boolean;
    function FocusOffset: TGpPointF;
  end;

  TGpRenderItemKind = (gpRenderBoxRect, gpRenderBackground, gpRenderBorder,
    gpRenderClip,      // 37.g: overflow clip on the axes in ClipAxes
    gpRenderSvgShape,  // 37.j: SVG shape with Rect=bounds, Points=paint points
    gpRenderText,      // 39.b: Rect=placed fragment, Text/Glyphs/Advances=shaped run
    gpRenderImage,     // 39.c: Rect=content rect, ImageBytes=encoded image
    gpRenderClipEnd,   // 39.d: ends the subtree clipped by the matching gpRenderClip
    gpRenderOpacityGroup, // 39.d: begin group; Opacity field; matching gpRenderOpacityEnd
    gpRenderOpacityEnd,   // 39.d: end opacity group
    gpRenderBoxShadow, // 39.d: Rect=border box; Shadow* fields
    gpRenderSelection, // 39.e: Rect=highlight rect; Color=highlight color
    gpRenderCaret,     // 39.e: Rect=caret rect (1-2px wide); Color=caret color
    gpRenderScrollbar);// 39.e: Rect=track; ThumbRect=thumb; Tag='v'/'h'; Color=track, StrokeColor=thumb

  // 39.c image decoder hook: painters consult a registered sink first
  // (embedder/VCL/WIC JPEG/GIF/WebP...), then their built-in decoder.
  IGpImageSink = interface
    ['{7C4E1A92-3B6D-4F21-9A05-1E8D2C6B47F0}']
    function DecodeImage(const ABytes: TBytes; out AWidth, AHeight: Integer;
      out APixels: TArray<TGpRgba>): Boolean;
  end;

  TGpImageDecoder = record
  public
    class var Sink: IGpImageSink;
    class function TryDecode(const ABytes: TBytes; out AWidth, AHeight: Integer;
      out APixels: TArray<TGpRgba>): Boolean; static;
  end;

  IGpSvgScene = interface;

  TGpRenderItem = record
    Kind: TGpRenderItemKind;
    BoxKind: TGpBoxKind;
    Rect: TGpLayoutRect;
    // element tag (lowercase) when a box has an element; '' otherwise
    Tag: string;
    // background color for gpRenderBackground; fill for gpRenderSvgShape
    // ('grad:<c1>:<c2>' encodes a resolved two-stop linear gradient, 37.j);
    // '' otherwise
    Color: string;
    // stroke color for gpRenderSvgShape; '' otherwise
    StrokeColor: string;
    // transformed paint points for gpRenderSvgShape line/path shapes
    Points: TArray<TGpPointF>;
    SvgContours: TArray<Integer>;
    SvgMatrix: TGpMatrix; // user coordinates to layout coordinates
    SvgFillGradient, SvgStrokeGradient: TGpSvgGradient;
    SvgClips: TArray<TGpSvgViewportClip>;
    SvgScene: IGpSvgScene;
    SvgTextureInverse: TGpMatrix;
    SvgTextureSize: TGpPointF;
    SvgRepeatTexture: Boolean;
    SvgStrokeWidth, SvgFillOpacity, SvgStrokeOpacity: Double;
    SvgEvenOdd: Boolean;
    // 39.a per-side border (top,right,bottom,left); gpRenderBorder only.
    // Widths 0 for none/hidden sides; colors currentColor-resolved.
    BorderWidths: TArray<Double>;
    BorderColors: TArray<string>;
    BorderStyles: TArray<string>;
    // 39.b text (gpRenderText only)
    Text: string;
    FontSizePx: Double;
    FontFamily: string;   // raw font-family value (first family for painters)
    FontWeightInt: Integer;
    FontStyleStr: string; // 'normal' | 'italic' | 'oblique'
    FaceFamily: string;   // matched face family from shaping ('' = fallback)
    Glyphs: TArray<Word>;
    Advances: TArray<Double>; // px per UTF-16 code unit
    BaselineOffset: Double;
    HasBaseline, RightToLeft: Boolean;
    DecorationLines: TArray<string>; // 'underline' | 'overline' | 'line-through'
    DecorationColor: string;         // currentColor-resolved ('' = none)
    DecorationStyle: string;         // solid|double|dotted|dashed|wavy
    DecorationThicknessPx: Double;   // 0 = painter default (1px staged)
    UnderlineOffsetPx: Double;       // resolved from text-underline-offset
    // 39.c image (gpRenderImage only)
    ImageBytes: TBytes;   // encoded resource bytes; nil if unavailable
    Src: string;
    ObjectFit: string;    // computed object-fit (painters stage 'fill')
    // 39.d corner radii (TLh,TLv,TRh,TRv,BRh,BRv,BLh,BLv px, scaled to fit);
    // background/border/image/shadow/clip/selection items only
    CornerRadius: TArray<Double>;
    ClipAxes: TGpScrollAxes;
    // 39.d accumulated CSS transform (own + ancestors); identity when
    // HasTransform is False. Rect stays in untransformed layout space.
    Transform: TGpMatrix;
    HasTransform: Boolean;
    // 39.d opacity group alpha (gpRenderOpacityGroup only; 1 otherwise)
    Opacity: Double;
    // 39.d box-shadow (gpRenderBoxShadow only)
    ShadowColor: string;
    ShadowOffsetX: Double;
    ShadowOffsetY: Double;
    ShadowBlur: Double;
    ShadowSpread: Double;
    ShadowInset: Boolean;
    // 39.e scrollbar thumb (gpRenderScrollbar only)
    ThumbRect: TGpLayoutRect;
    class function CreateBoxRect(const ABoxKind: TGpBoxKind; const ARect: TGpLayoutRect;
      const ATag: string): TGpRenderItem; static;
    class function CreateBackground(const ABoxKind: TGpBoxKind; const ARect: TGpLayoutRect;
      const ATag, AColor: string): TGpRenderItem; static;
    class function CreateBorder(const ABoxKind: TGpBoxKind; const ARect: TGpLayoutRect;
      const ATag, AColor: string; const AWidths: TArray<Double>;
      const AColors, AStyles: TArray<string>): TGpRenderItem; static;
    class function CreateClip(const ARect: TGpLayoutRect;
      const AAxes: TGpScrollAxes = [gpScrollHorizontal, gpScrollVertical]): TGpRenderItem; static;
    function ClipRectWithin(const AProjectedRect, ABounds: TGpLayoutRect): TGpLayoutRect;
    class function CreateSvgShape(const ARect: TGpLayoutRect; const ATag, AFill, AStroke: string;
      const APoints: TArray<TGpPointF>): TGpRenderItem; static;
    function TrySvgTransforms(out ALayoutToUser, AUserToCanvas: TGpMatrix): Boolean;
    procedure SvgContourRange(AIndex: Integer; out AFirst, ALast: Integer; out AClosed: Boolean);
    class function CreateText(const ARect: TGpLayoutRect; const AText, AColor: string;
      const AFontSizePx: Double; const AFontFamily: string; const AFontWeight: Integer;
      const AFontStyle, AFaceFamily: string; const AGlyphs: TArray<Word>;
      const AAdvances: TArray<Double>; const ADecorationLines: TArray<string>;
      const ADecorationColor, ADecorationStyle: string;
      const ADecorationThicknessPx, AUnderlineOffsetPx: Double): TGpRenderItem; static;
    class function CreateImage(const ARect: TGpLayoutRect; const ASrc: string;
      const ABytes: TBytes; const AObjectFit: string): TGpRenderItem; static;
    class function CreateClipEnd: TGpRenderItem; static;
    class function CreateOpacityGroup(const AAlpha: Double): TGpRenderItem; static;
    class function CreateOpacityEnd: TGpRenderItem; static;
    class function CreateBoxShadow(const ARect: TGpLayoutRect; const AColor: string;
      const AOffsetX, AOffsetY, ABlur, ASpread: Double; const AInset: Boolean): TGpRenderItem; static;
    class function CreateSelection(const ARect: TGpLayoutRect; const AColor: string): TGpRenderItem; static;
    class function CreateCaret(const ARect: TGpLayoutRect; const AColor: string): TGpRenderItem; static;
    class function CreateScrollbar(const ARect, AThumbRect: TGpLayoutRect;
      const AOrientation, ATrackColor, AThumbColor: string): TGpRenderItem; static;
  end;

  TGpDisplayList = record
  private
    FItems: TArray<TGpRenderItem>;
  public
    function Count: Integer; inline;
    function Item(Index: Integer): TGpRenderItem; inline;
    function Items: TArray<TGpRenderItem>; inline;
    // 41.b: build/extend a list by hand (embedders, sink parity tests);
    // BuildDisplayList remains the box-tree producer. Value copy shares
    // the backing array until the next Append/Clear (managed-array COW
    // is not guaranteed), so append before passing the list on.
    procedure Append(const AItem: TGpRenderItem);
    procedure Clear;
  end;

  IGpSvgScene = interface
    function DisplayList: TGpDisplayList;
    function Width: Integer;
    function Height: Integer;
  end;

  TGpViewportPaintInfo = record
    Bounds: TGpLayoutRect;
    Scroll: TGpPointF;
    Root: TGpBox;
    OverflowBody: TGpElement;
    Scrollbars: array[TGpScrollAxis] of TGpScrollbarGeometry;
    SvgResourceChain: TArray<TGpElement>;
  end;

  TGpFramePaintSource = function(const ABox: TGpBox; out APaint: TGpViewportPaintInfo): TGpBox of object;

  TGpRender = record
  public
    // flatten box tree (pre-order) into display list; skip gpBoxNone; no paint
    class function BuildDisplayList(const ABox: TGpBox;
      AFrameSource: TGpFramePaintSource = nil): TGpDisplayList; static;
    class function BuildViewportDisplayList(const ABox: TGpBox; const APaint: TGpViewportPaintInfo;
      AFrameSource: TGpFramePaintSource): TGpDisplayList; static;
    class function CollectRects(const ABox: TGpBox): TArray<TGpLayoutRect>; static;
    // 39.f deterministic textual dump for snapshot tests (one line per item)
    class function Dump(const AList: TGpDisplayList): string; static;
  end;

implementation

uses Gp.Color;

type
  TGpSvgScene = class(TInterfacedObject, IGpSvgScene)
  private
    FList: TGpDisplayList;
    FWidth, FHeight: Integer;
  public
    constructor Create(const AItems: TArray<TGpRenderItem>; AWidth, AHeight: Integer);
    function DisplayList: TGpDisplayList;
    function Width: Integer;
    function Height: Integer;
  end;

constructor TGpSvgScene.Create(const AItems: TArray<TGpRenderItem>; AWidth, AHeight: Integer);
begin
  inherited Create;
  FList.FItems := AItems;
  FWidth := AWidth;
  FHeight := AHeight;
end;

function TGpSvgScene.DisplayList: TGpDisplayList;
begin
  Result := FList;
end;

function TGpSvgScene.Width: Integer;
begin
  Result := FWidth;
end;

function TGpSvgScene.Height: Integer;
begin
  Result := FHeight;
end;

function AsciiLowerLocal(const S: string): string;
var
  I: Integer;
  C: Char;
begin
  Result := S;
  for I := 1 to Length(Result) do
  begin
    C := Result[I];
    if (C >= 'A') and (C <= 'Z') then
      Result[I] := Char(Ord(C) + 32);
  end;
end;

class function TGpRenderItem.CreateBoxRect(const ABoxKind: TGpBoxKind; const ARect: TGpLayoutRect;
  const ATag: string): TGpRenderItem;
begin
  Result.Kind := gpRenderBoxRect;
  Result.BoxKind := ABoxKind;
  Result.Rect := ARect;
  Result.Tag := ATag;
  Result.Color := '';
  Result.StrokeColor := '';
  Result.Points := nil;
  Result.BorderWidths := nil;
  Result.BorderColors := nil;
  Result.BorderStyles := nil;
  Result.Text := '';
  Result.FontSizePx := 0;
  Result.FontFamily := '';
  Result.FontWeightInt := 0;
  Result.FontStyleStr := '';
  Result.FaceFamily := '';
  Result.Glyphs := nil;
  Result.Advances := nil;
  Result.DecorationLines := nil;
  Result.DecorationColor := '';
  Result.DecorationStyle := '';
  Result.DecorationThicknessPx := 0;
  Result.UnderlineOffsetPx := 0;
  Result.ImageBytes := nil;
  Result.Src := '';
  Result.ObjectFit := '';
  Result.CornerRadius := nil;
  Result.Transform := TGpMatrix.Identity;
  Result.HasTransform := False;
  Result.Opacity := 1;
  Result.ShadowColor := '';
  Result.ShadowOffsetX := 0;
  Result.ShadowOffsetY := 0;
  Result.ShadowBlur := 0;
  Result.ShadowSpread := 0;
  Result.ShadowInset := False;
  Result.ThumbRect := Default(TGpLayoutRect);
end;

class function TGpRenderItem.CreateBackground(const ABoxKind: TGpBoxKind; const ARect: TGpLayoutRect;
  const ATag, AColor: string): TGpRenderItem;
begin
  Result.Kind := gpRenderBackground;
  Result.BoxKind := ABoxKind;
  Result.Rect := ARect;
  Result.Tag := ATag;
  Result.Color := AColor;
  Result.StrokeColor := '';
  Result.Points := nil;
  Result.BorderWidths := nil;
  Result.BorderColors := nil;
  Result.BorderStyles := nil;
  Result.Text := '';
  Result.FontSizePx := 0;
  Result.FontFamily := '';
  Result.FontWeightInt := 0;
  Result.FontStyleStr := '';
  Result.FaceFamily := '';
  Result.Glyphs := nil;
  Result.Advances := nil;
  Result.DecorationLines := nil;
  Result.DecorationColor := '';
  Result.DecorationStyle := '';
  Result.DecorationThicknessPx := 0;
  Result.UnderlineOffsetPx := 0;
  Result.ImageBytes := nil;
  Result.Src := '';
  Result.ObjectFit := '';
  Result.CornerRadius := nil;
  Result.Transform := TGpMatrix.Identity;
  Result.HasTransform := False;
  Result.Opacity := 1;
  Result.ShadowColor := '';
  Result.ShadowOffsetX := 0;
  Result.ShadowOffsetY := 0;
  Result.ShadowBlur := 0;
  Result.ShadowSpread := 0;
  Result.ShadowInset := False;
  Result.ThumbRect := Default(TGpLayoutRect);
end;

class function TGpRenderItem.CreateBorder(const ABoxKind: TGpBoxKind; const ARect: TGpLayoutRect;
  const ATag, AColor: string; const AWidths: TArray<Double>;
  const AColors, AStyles: TArray<string>): TGpRenderItem;
begin
  Result.Kind := gpRenderBorder;
  Result.BoxKind := ABoxKind;
  Result.Rect := ARect;
  Result.Tag := ATag;
  Result.Color := AColor;
  Result.StrokeColor := '';
  Result.Points := nil;
  Result.BorderWidths := AWidths;
  Result.BorderColors := AColors;
  Result.BorderStyles := AStyles;
  Result.Text := '';
  Result.FontSizePx := 0;
  Result.FontFamily := '';
  Result.FontWeightInt := 0;
  Result.FontStyleStr := '';
  Result.FaceFamily := '';
  Result.Glyphs := nil;
  Result.Advances := nil;
  Result.DecorationLines := nil;
  Result.DecorationColor := '';
  Result.DecorationStyle := '';
  Result.DecorationThicknessPx := 0;
  Result.UnderlineOffsetPx := 0;
  Result.ImageBytes := nil;
  Result.Src := '';
  Result.ObjectFit := '';
  Result.CornerRadius := nil;
  Result.Transform := TGpMatrix.Identity;
  Result.HasTransform := False;
  Result.Opacity := 1;
  Result.ShadowColor := '';
  Result.ShadowOffsetX := 0;
  Result.ShadowOffsetY := 0;
  Result.ShadowBlur := 0;
  Result.ShadowSpread := 0;
  Result.ShadowInset := False;
  Result.ThumbRect := Default(TGpLayoutRect);
end;

class function TGpRenderItem.CreateClip(const ARect: TGpLayoutRect;
  const AAxes: TGpScrollAxes): TGpRenderItem;
begin
  Result := Default(TGpRenderItem);
  Result.Kind := gpRenderClip;
  Result.BoxKind := gpBoxBlock;
  Result.Rect := ARect;
  Result.ClipAxes := AAxes;
  Result.Transform := TGpMatrix.Identity;
  Result.Opacity := 1;
  Result.ThumbRect := Default(TGpLayoutRect);
end;

function TGpRenderItem.ClipRectWithin(const AProjectedRect, ABounds: TGpLayoutRect): TGpLayoutRect;
begin
  Result := AProjectedRect;
  if not (gpScrollHorizontal in ClipAxes) then
  begin
    Result.Left := ABounds.Left;
    Result.Width := ABounds.Width;
  end;
  if not (gpScrollVertical in ClipAxes) then
  begin
    Result.Top := ABounds.Top;
    Result.Height := ABounds.Height;
  end;
end;

function TGpSvgGradient.TrySolidColor(out AColor: TGpRgba): Boolean;
begin
  Result := (Length(Stops) > 0) and ((Length(Stops) = 1) or
    (Radial and (Radius <= FocalRadius)) or (not Radial and (StartPoint = EndPoint)));
  if Result then
    AColor := Stops[High(Stops)].Color;
end;

function TGpSvgGradient.FocusOffset: TGpPointF;
begin
  Result := TGpPointF.Create(StartPoint.X - EndPoint.X, StartPoint.Y - EndPoint.Y);
  var Distance := Hypot(Result.X, Result.Y);
  var Limit := Max(0, Radius - FocalRadius);
  if (Distance > 0) and (Distance >= Limit) then
  begin
    // Leave room for single-precision native brushes to keep the focus inside.
    var Scale := Limit * (1 - 1E-6) / Distance;
    Result := TGpPointF.Create(Result.X * Scale, Result.Y * Scale);
  end;
end;

function TGpRenderItem.TrySvgTransforms(out ALayoutToUser, AUserToCanvas: TGpMatrix): Boolean;
var
  Inverse: TGpMatrix;
begin
  AUserToCanvas := SvgMatrix;
  if HasTransform then
    AUserToCanvas := Transform * AUserToCanvas;
  Result := SvgMatrix.TryInverse(ALayoutToUser) and AUserToCanvas.TryInverse(Inverse);
end;

procedure TGpRenderItem.SvgContourRange(AIndex: Integer; out AFirst, ALast: Integer; out AClosed: Boolean);
begin
  AFirst := SvgContours[AIndex];
  ALast := High(Points);
  if AIndex < High(SvgContours) then
    ALast := SvgContours[AIndex + 1] - 1;
  // Layout closes a contour by repeating its first point.
  AClosed := (ALast > AFirst) and (Points[AFirst] = Points[ALast]);
end;

class function TGpRenderItem.CreateSvgShape(const ARect: TGpLayoutRect; const ATag, AFill, AStroke: string;
  const APoints: TArray<TGpPointF>): TGpRenderItem;
begin
  Result := Default(TGpRenderItem);
  Result.Kind := gpRenderSvgShape;
  Result.BoxKind := gpBoxSvgShape;
  Result.Rect := ARect;
  Result.Tag := ATag;
  Result.Color := AFill;
  Result.StrokeColor := AStroke;
  Result.Points := APoints;
  Result.Transform := TGpMatrix.Identity;
  Result.SvgMatrix := TGpMatrix.Identity;
  Result.SvgFillOpacity := 1;
  Result.SvgStrokeOpacity := 1;
  Result.SvgStrokeWidth := 1;
  Result.Opacity := 1;
end;

class function TGpRenderItem.CreateText(const ARect: TGpLayoutRect; const AText, AColor: string;
  const AFontSizePx: Double; const AFontFamily: string; const AFontWeight: Integer;
  const AFontStyle, AFaceFamily: string; const AGlyphs: TArray<Word>;
  const AAdvances: TArray<Double>; const ADecorationLines: TArray<string>;
  const ADecorationColor, ADecorationStyle: string;
  const ADecorationThicknessPx, AUnderlineOffsetPx: Double): TGpRenderItem;
begin
  Result := Default(TGpRenderItem);
  Result.Kind := gpRenderText;
  Result.BoxKind := gpBoxInlineText;
  Result.Rect := ARect;
  Result.Tag := '';
  Result.Color := AColor;
  Result.StrokeColor := '';
  Result.Points := nil;
  Result.BorderWidths := nil;
  Result.BorderColors := nil;
  Result.BorderStyles := nil;
  Result.Text := AText;
  Result.FontSizePx := AFontSizePx;
  Result.FontFamily := AFontFamily;
  Result.FontWeightInt := AFontWeight;
  Result.FontStyleStr := AFontStyle;
  Result.FaceFamily := AFaceFamily;
  Result.Glyphs := AGlyphs;
  Result.Advances := AAdvances;
  Result.DecorationLines := ADecorationLines;
  Result.DecorationColor := ADecorationColor;
  Result.DecorationStyle := ADecorationStyle;
  Result.DecorationThicknessPx := ADecorationThicknessPx;
  Result.UnderlineOffsetPx := AUnderlineOffsetPx;
  Result.ImageBytes := nil;
  Result.Src := '';
  Result.ObjectFit := '';
  Result.CornerRadius := nil;
  Result.Transform := TGpMatrix.Identity;
  Result.HasTransform := False;
  Result.Opacity := 1;
  Result.ShadowColor := '';
  Result.ShadowOffsetX := 0;
  Result.ShadowOffsetY := 0;
  Result.ShadowBlur := 0;
  Result.ShadowSpread := 0;
  Result.ShadowInset := False;
  Result.ThumbRect := Default(TGpLayoutRect);
end;

class function TGpRenderItem.CreateImage(const ARect: TGpLayoutRect; const ASrc: string;
  const ABytes: TBytes; const AObjectFit: string): TGpRenderItem;
begin
  Result.Kind := gpRenderImage;
  Result.BoxKind := gpBoxReplaced;
  Result.Rect := ARect;
  Result.Tag := 'img';
  Result.Color := '';
  Result.StrokeColor := '';
  Result.Points := nil;
  Result.BorderWidths := nil;
  Result.BorderColors := nil;
  Result.BorderStyles := nil;
  Result.Text := '';
  Result.FontSizePx := 0;
  Result.FontFamily := '';
  Result.FontWeightInt := 0;
  Result.FontStyleStr := '';
  Result.FaceFamily := '';
  Result.Glyphs := nil;
  Result.Advances := nil;
  Result.DecorationLines := nil;
  Result.DecorationColor := '';
  Result.DecorationStyle := '';
  Result.DecorationThicknessPx := 0;
  Result.UnderlineOffsetPx := 0;
  Result.ImageBytes := ABytes;
  Result.Src := ASrc;
  Result.ObjectFit := AObjectFit;
  Result.CornerRadius := nil;
  Result.Transform := TGpMatrix.Identity;
  Result.HasTransform := False;
  Result.Opacity := 1;
  Result.ShadowColor := '';
  Result.ShadowOffsetX := 0;
  Result.ShadowOffsetY := 0;
  Result.ShadowBlur := 0;
  Result.ShadowSpread := 0;
  Result.ShadowInset := False;
  Result.ThumbRect := Default(TGpLayoutRect);
end;

class function TGpRenderItem.CreateClipEnd: TGpRenderItem;
begin
  Result.Kind := gpRenderClipEnd;
  Result.BoxKind := gpBoxBlock;
  Result.Rect := Default(TGpLayoutRect);
  Result.Tag := '';
  Result.Color := '';
  Result.StrokeColor := '';
  Result.Points := nil;
  Result.BorderWidths := nil;
  Result.BorderColors := nil;
  Result.BorderStyles := nil;
  Result.Text := '';
  Result.FontSizePx := 0;
  Result.FontFamily := '';
  Result.FontWeightInt := 0;
  Result.FontStyleStr := '';
  Result.FaceFamily := '';
  Result.Glyphs := nil;
  Result.Advances := nil;
  Result.DecorationLines := nil;
  Result.DecorationColor := '';
  Result.DecorationStyle := '';
  Result.DecorationThicknessPx := 0;
  Result.UnderlineOffsetPx := 0;
  Result.ImageBytes := nil;
  Result.Src := '';
  Result.ObjectFit := '';
  Result.CornerRadius := nil;
  Result.Transform := TGpMatrix.Identity;
  Result.HasTransform := False;
  Result.Opacity := 1;
  Result.ShadowColor := '';
  Result.ShadowOffsetX := 0;
  Result.ShadowOffsetY := 0;
  Result.ShadowBlur := 0;
  Result.ShadowSpread := 0;
  Result.ShadowInset := False;
  Result.ThumbRect := Default(TGpLayoutRect);
end;

class function TGpRenderItem.CreateOpacityGroup(const AAlpha: Double): TGpRenderItem;
begin
  Result := CreateClipEnd;
  Result.Kind := gpRenderOpacityGroup;
  Result.Opacity := AAlpha;
end;

class function TGpRenderItem.CreateOpacityEnd: TGpRenderItem;
begin
  Result := CreateClipEnd;
  Result.Kind := gpRenderOpacityEnd;
end;

class function TGpRenderItem.CreateBoxShadow(const ARect: TGpLayoutRect; const AColor: string;
  const AOffsetX, AOffsetY, ABlur, ASpread: Double; const AInset: Boolean): TGpRenderItem;
begin
  Result := CreateClipEnd;
  Result.Kind := gpRenderBoxShadow;
  Result.Rect := ARect;
  Result.Color := AColor;
  Result.ShadowColor := AColor;
  Result.ShadowOffsetX := AOffsetX;
  Result.ShadowOffsetY := AOffsetY;
  Result.ShadowBlur := ABlur;
  Result.ShadowSpread := ASpread;
  Result.ShadowInset := AInset;
end;

class function TGpRenderItem.CreateSelection(const ARect: TGpLayoutRect; const AColor: string): TGpRenderItem;
begin
  Result := CreateClipEnd;
  Result.Kind := gpRenderSelection;
  Result.BoxKind := gpBoxInlineText;
  Result.Rect := ARect;
  Result.Color := AColor;
end;

class function TGpRenderItem.CreateCaret(const ARect: TGpLayoutRect; const AColor: string): TGpRenderItem;
begin
  Result := CreateClipEnd;
  Result.Kind := gpRenderCaret;
  Result.BoxKind := gpBoxReplaced;
  Result.Rect := ARect;
  Result.Color := AColor;
end;

class function TGpRenderItem.CreateScrollbar(const ARect, AThumbRect: TGpLayoutRect;
  const AOrientation, ATrackColor, AThumbColor: string): TGpRenderItem;
begin
  Result := CreateClipEnd;
  Result.Kind := gpRenderScrollbar;
  Result.BoxKind := gpBoxBlock;
  Result.Rect := ARect;
  Result.ThumbRect := AThumbRect;
  Result.Tag := AOrientation;
  Result.Color := ATrackColor;
  Result.StrokeColor := AThumbColor;
end;

class function TGpImageDecoder.TryDecode(const ABytes: TBytes; out AWidth, AHeight: Integer;
  out APixels: TArray<TGpRgba>): Boolean;
begin
  AWidth := 0;
  AHeight := 0;
  APixels := nil;
  Result := (Sink <> nil) and Sink.DecodeImage(ABytes, AWidth, AHeight, APixels);
end;

function TGpDisplayList.Count: Integer;
begin
  Result := Length(FItems);
end;

function TGpDisplayList.Item(Index: Integer): TGpRenderItem;
begin
  Result := FItems[Index];
end;

function TGpDisplayList.Items: TArray<TGpRenderItem>;
begin
  Result := FItems;
end;

procedure TGpDisplayList.Append(const AItem: TGpRenderItem);
begin
  SetLength(FItems, Length(FItems) + 1);
  FItems[High(FItems)] := AItem;
end;

procedure TGpDisplayList.Clear;
begin
  FItems := nil;
end;

procedure AppendItem(var AList: TArray<TGpRenderItem>; const AItem: TGpRenderItem);
begin
  SetLength(AList, Length(AList) + 1);
  AList[High(AList)] := AItem;
end;

// 39.a border px width: keywords thin/medium/thick = 1/3/5; none/hidden
// sides occupy no paint width; % widths staged to 0 (no intrinsic basis).
function BorderSideWidth(const S: TGpComputedStyle; const Side: string): Double;
var
  V, L: string;
  N: Double;
  Code: Integer;
  StyleV: string;
begin
  Result := 0;
  StyleV := AsciiLowerLocal(Trim(S.GetPropertyValue('border-' + Side + '-style')));
  if (StyleV = 'none') or (StyleV = 'hidden') then Exit;
  L := AsciiLowerLocal(Trim(S.GetPropertyValue('border-' + Side + '-width')));
  if L = 'thin' then Exit(1);
  if L = 'medium' then Exit(3);
  if L = 'thick' then Exit(5);
  if (L = '') or (L = 'auto') or (L = 'none') then Exit;
  V := L;
  if (Length(V) >= 2) and (Copy(V, Length(V) - 1, 2) = 'px') then V := Trim(Copy(V, 1, Length(V) - 2));
  Val(V, N, Code);
  if Code = 0 then Result := N;
end;

function AnyBorder(const S: TGpComputedStyle): Boolean;
begin
  Result := (BorderSideWidth(S, 'left') > 0) or (BorderSideWidth(S, 'right') > 0) or
            (BorderSideWidth(S, 'top') > 0) or (BorderSideWidth(S, 'bottom') > 0);
end;

// 'currentcolor' (and the registry's 'canvastext' initial for color)
// resolve to the element's color, itself staged to black.
function ResolveCurrentColor(const S: TGpComputedStyle): string;
begin
  Result := Trim(S.GetPropertyValue('color'));
  if (Result = '') or SameText(Result, 'currentcolor') or SameText(Result, 'canvastext') then
    Result := 'black';
end;

function BorderSideColor(const S: TGpComputedStyle; const Side: string): string;
begin
  Result := Trim(S.GetPropertyValue('border-' + Side + '-color'));
  if (Result = '') or SameText(Result, 'currentcolor') or SameText(Result, 'canvastext') then
    Result := ResolveCurrentColor(S);
end;

function BorderSideStyle(const S: TGpComputedStyle; const Side: string): string;
begin
  Result := AsciiLowerLocal(Trim(S.GetPropertyValue('border-' + Side + '-style')));
  if Result = '' then
    Result := 'none';
end;

// plain px length of a computed property (''/non-px -> ADefault)
function PxOf(const S: TGpComputedStyle; const AProp: string; const ADefault: Double): Double;
var
  V: string;
  N: Double;
  Code: Integer;
begin
  Result := ADefault;
  V := AsciiLowerLocal(Trim(S.GetPropertyValue(AProp)));
  if (Length(V) >= 2) and (Copy(V, Length(V) - 1, 2) = 'px') then V := Trim(Copy(V, 1, Length(V) - 2));
  if V = '' then Exit;
  Val(V, N, Code);
  if Code = 0 then Result := N;
end;

function FontSizePxOf(const S: TGpComputedStyle): Double;
var
  V: string;
begin
  V := AsciiLowerLocal(Trim(S.GetPropertyValue('font-size')));
  if V = 'xx-small' then Exit(9);
  if V = 'x-small' then Exit(10);
  if V = 'small' then Exit(13);
  if V = 'large' then Exit(18);
  if V = 'x-large' then Exit(24);
  if V = 'xx-large' then Exit(32);
  Result := PxOf(S, 'font-size', 16);
  if Result < 0 then
    Result := 16;
end;

// length that may be px or % of AFontSize (text-decoration metrics, 39.b)
function LengthOrPctPx(const S: TGpComputedStyle; const AProp: string;
  const AFontSizePx, ADefault: Double): Double;
var
  V: string;
  N: Double;
  Code: Integer;
begin
  Result := ADefault;
  V := AsciiLowerLocal(Trim(S.GetPropertyValue(AProp)));
  if V = '' then Exit;
  if (Length(V) >= 2) and (Copy(V, Length(V) - 1, 2) = 'px') then
  begin
    Val(Trim(Copy(V, 1, Length(V) - 2)), N, Code);
    if Code = 0 then
      Result := N;
    Exit;
  end;
  if Length(V) > 0 then
  begin
    if V[Length(V)] = '%' then
    begin
      Val(Copy(V, 1, Length(V) - 1), N, Code);
      if Code = 0 then
        Result := N * AFontSizePx / 100;
      Exit;
    end;
    Val(V, N, Code);
    if Code = 0 then
      Result := N;
  end;
end;

function DecorationLinesOf(const S: TGpComputedStyle): TArray<string>;
var
  V, Tok: string;

  procedure AddLine(const AName: string);
  var
    J: Integer;
  begin
    for J := 0 to High(Result) do
      if Result[J] = AName then
        Exit;
    SetLength(Result, Length(Result) + 1);
    Result[High(Result)] := AName;
  end;

  procedure Scan(const AValue: string);
  var
    Rest, T: string;
    P: Integer;
  begin
    Rest := AValue;
    while Trim(Rest) <> '' do
    begin
      P := Pos(' ', Trim(Rest));
      if P <= 0 then
        T := Trim(Rest)
      else
        T := Copy(Trim(Rest), 1, P - 1);
      Rest := Copy(Trim(Rest), Length(T) + 1, MaxInt);
      Tok := AsciiLowerLocal(Trim(T));
      if (Tok = 'underline') or (Tok = 'overline') or (Tok = 'line-through') then
        AddLine(Tok);
    end;
  end;

begin
  Result := nil;
  V := S.GetPropertyValue('text-decoration-line');
  Scan(V);
  // shorthand fallback: cascade expands it to the longhand (33.a), but
  // staged styles may carry only the shorthand text
  if Length(Result) = 0 then
    Scan(S.GetPropertyValue('text-decoration'));
end;

procedure ShapeFragmentGlyphs(const ABox: TGpBox; const AText: string;
  out AFaceFamily: string; out AGlyphs: TArray<Word>; out AAdvances: TArray<Double>);
var
  Req: TGpFontRequest;
  Run: TGpGlyphRun;
  WStr, FStyle: string;
  N: Double;
  Code: Integer;
begin
  AFaceFamily := '';
  AGlyphs := nil;
  AAdvances := nil;
  Req := TGpTextEngine.DefaultRequest;
  Req.Families := TGpTextEngine.ParseFamilyList(ABox.Style.GetPropertyValue('font-family'));
  if Length(Req.Families) = 0 then
    Req.Families := ['sans-serif'];
  Req.SizePx := FontSizePxOf(ABox.Style);
  WStr := AsciiLowerLocal(Trim(ABox.Style.GetPropertyValue('font-weight')));
  if WStr = 'bold' then
    Req.Weight := 700
  else if WStr = 'bolder' then
    Req.Weight := 700
  else if WStr = 'lighter' then
    Req.Weight := 300
  else
  begin
    Val(WStr, N, Code);
    if Code = 0 then
      Req.Weight := Trunc(N);
  end;
  FStyle := AsciiLowerLocal(Trim(ABox.Style.GetPropertyValue('font-style')));
  if Pos('italic', FStyle) = 1 then
    Req.Style := gfsItalic
  else if Pos('oblique', FStyle) = 1 then
    Req.Style := gfsOblique;
  Run := TGpTextEngine.Shared.ShapeText(Req, AText);
  AFaceFamily := Run.Face.Family;
  AGlyphs := Run.Glyphs;
  AAdvances := Run.Advances;
end;

function FontWeightOf(const S: TGpComputedStyle): Integer;
var
  V: string;
  N: Double;
  Code: Integer;
begin
  Result := 400;
  V := AsciiLowerLocal(Trim(S.GetPropertyValue('font-weight')));
  if (V = 'bold') or (V = 'bolder') then
    Result := 700
  else if V = 'lighter' then
    Result := 300
  else
  begin
    Val(V, N, Code);
    if Code = 0 then
      Result := Trunc(N);
  end;
end;

procedure AppendStamped(var AOut: TArray<TGpRenderItem>; const AItem: TGpRenderItem;
  const ATotal: TGpMatrix; const AHasTotal: Boolean; const ARadius: TArray<Double>); forward;
function SelectionRangeOf(const ABox: TGpBox): TGpRange; forward;
function FragmentSelected(const ABox: TGpBox; const AFrag: TGpTextFragment;
  const ARange: TGpRange): Boolean; forward;

procedure AppendTextItems(var AOut: TArray<TGpRenderItem>; const ABox: TGpBox;
  const ATotal: TGpMatrix; const AHasTotal: Boolean);
var
  I: Integer;
  Frag: TGpTextFragment;
  ColorVal, Family, Face: string;
  FontSize: Double;
  Glyphs: TArray<Word>;
  Advances: TArray<Double>;
  DecoColor, DecoStyle: string;
  FStyle: string;
  SelRange: TGpRange;
begin
  ColorVal := ResolveCurrentColor(ABox.Style);
  FontSize := FontSizePxOf(ABox.Style);
  if FontSize = 0 then
    Exit;
  Family := Trim(ABox.Style.GetPropertyValue('font-family'));
  FStyle := AsciiLowerLocal(Trim(ABox.Style.GetPropertyValue('font-style')));
  if (FStyle = '') or (Pos('normal', FStyle) = 1) then
    FStyle := 'normal'
  else if Pos('italic', FStyle) = 1 then
    FStyle := 'italic'
  else if Pos('oblique', FStyle) = 1 then
    FStyle := 'oblique'
  else
    FStyle := 'normal';
  DecoColor := Trim(ABox.Style.GetPropertyValue('text-decoration-color'));
  if (DecoColor = '') or SameText(DecoColor, 'currentcolor') or SameText(DecoColor, 'canvastext') then
    DecoColor := ColorVal;
  DecoStyle := AsciiLowerLocal(Trim(ABox.Style.GetPropertyValue('text-decoration-style')));
  if DecoStyle = '' then
    DecoStyle := 'solid';
  SelRange := SelectionRangeOf(ABox);
  if ABox.TextFragmentCount > 0 then
  begin
    for I := 0 to ABox.TextFragmentCount - 1 do
    begin
      Frag := ABox.TextFragment(I);
      ShapeFragmentGlyphs(ABox, Frag.Text, Face, Glyphs, Advances);
      // 39.e: selection highlight paints below the glyphs of this fragment
      if FragmentSelected(ABox, Frag, SelRange) then
        AppendStamped(AOut, TGpRenderItem.CreateSelection(Frag.Rect, '#b3d7ff'),
          ATotal, AHasTotal, nil);
      var Item := TGpRenderItem.CreateText(Frag.Rect, Frag.Text, ColorVal, FontSize,
        Family, FontWeightOf(ABox.Style), FStyle, Face, Glyphs, Advances,
        DecorationLinesOf(ABox.Style), DecoColor, DecoStyle,
        LengthOrPctPx(ABox.Style, 'text-decoration-thickness', FontSize, 0),
        LengthOrPctPx(ABox.Style, 'text-underline-offset', FontSize, FontSize * 0.15));
      Item.HasBaseline := True;
      Item.BaselineOffset := Frag.BaselineOffset;
      Item.RightToLeft := Frag.RightToLeft;
      AppendStamped(AOut, Item, ATotal, AHasTotal, nil);
    end;
  end
  else if not ABox.InlineFormatted and (ABox.Text <> '') and (ABox.Rect.Width > 0) and (ABox.Rect.Height > 0) then
  begin
    // marker/text box that never went through the IFC: single item fallback
    ShapeFragmentGlyphs(ABox, ABox.Text, Face, Glyphs, Advances);
    Frag.Rect := ABox.Rect;
    Frag.Text := ABox.Text;
    Frag.Offset := 0;
    if FragmentSelected(ABox, Frag, SelRange) then
      AppendStamped(AOut, TGpRenderItem.CreateSelection(Frag.Rect, '#b3d7ff'),
        ATotal, AHasTotal, nil);
    AppendStamped(AOut, TGpRenderItem.CreateText(ABox.Rect, ABox.Text, ColorVal, FontSize,
      Family, FontWeightOf(ABox.Style), FStyle, Face, Glyphs, Advances,
      DecorationLinesOf(ABox.Style), DecoColor, DecoStyle,
      LengthOrPctPx(ABox.Style, 'text-decoration-thickness', FontSize, 0),
      LengthOrPctPx(ABox.Style, 'text-underline-offset', FontSize, FontSize * 0.15)),
      ATotal, AHasTotal, nil);
  end;
end;

// content rect of a replaced box (border + padding inset; staged like
// PaddingRectOf: box-sizing handled for width only)
function ContentRectOf(const ABox: TGpBox): TGpLayoutRect;
var
  R: TGpLayoutRect;
  IL, IR, IT, IB: Double;
begin
  R := ABox.Rect;
  IL := BorderSideWidth(ABox.Style, 'left') + PxOf(ABox.Style, 'padding-left', 0);
  IR := BorderSideWidth(ABox.Style, 'right') + PxOf(ABox.Style, 'padding-right', 0);
  IT := BorderSideWidth(ABox.Style, 'top') + PxOf(ABox.Style, 'padding-top', 0);
  IB := BorderSideWidth(ABox.Style, 'bottom') + PxOf(ABox.Style, 'padding-bottom', 0);
  if AsciiLowerLocal(Trim(ABox.Style.GetPropertyValue('box-sizing'))) = 'border-box' then
  begin
    // Rect already excludes border in the staged geometry; padding still insets
    IL := PxOf(ABox.Style, 'padding-left', 0);
    IR := PxOf(ABox.Style, 'padding-right', 0);
    IT := PxOf(ABox.Style, 'padding-top', 0);
    IB := PxOf(ABox.Style, 'padding-bottom', 0);
  end;
  Result := TGpLayoutRect.Create(R.Left + IL, R.Top + IT,
    Max(0, R.Width - IL - IR), Max(0, R.Height - IT - IB));
end;

// ---------- 39.d helpers: transform / radius / shadow / opacity ----------

function PaddingRectOf(const ABox: TGpBox): TGpLayoutRect; forward;

function SplitTopLevel(const S: string; const ADelim: Char): TArray<string>;
var
  I, Depth, Start: Integer;
  Ch: Char;
begin
  Result := nil;
  Depth := 0;
  Start := 1;
  for I := 1 to Length(S) do
  begin
    Ch := S[I];
    if Ch = '(' then
      Inc(Depth)
    else if Ch = ')' then
      Dec(Depth)
    else if (Ch = ADelim) and (Depth = 0) then
    begin
      SetLength(Result, Length(Result) + 1);
      Result[High(Result)] := Copy(S, Start, I - Start);
      Start := I + 1;
    end;
  end;
  SetLength(Result, Length(Result) + 1);
  Result[High(Result)] := Copy(S, Start, MaxInt);
end;

function TokensOf(const S: string): TArray<string>;
var
  I, Depth, Start: Integer;
  Ch: Char;
begin
  Result := nil;
  Depth := 0;
  Start := 0;
  for I := 1 to Length(S) do
  begin
    Ch := S[I];
    if Ch = '(' then
      Inc(Depth)
    else if Ch = ')' then
      Dec(Depth)
    else if ((Ch = ' ') or (Ch = #9)) and (Depth = 0) then
    begin
      if Start > 0 then
      begin
        SetLength(Result, Length(Result) + 1);
        Result[High(Result)] := Copy(S, Start, I - Start);
        Start := 0;
      end;
      Continue;
    end;
    if Start = 0 then
      Start := I;
  end;
  if Start > 0 then
  begin
    SetLength(Result, Length(Result) + 1);
    Result[High(Result)] := Copy(S, Start, MaxInt);
  end;
end;

function ParseAngleDeg(const S: string): Double;
var
  V: string;
  N: Double;
  Code: Integer;
begin
  Result := 0;
  V := AsciiLowerLocal(Trim(S));
  if V = '' then Exit;
  if (Length(V) >= 3) and (Copy(V, Length(V) - 2, 3) = 'rad') then
  begin
    Val(Copy(V, 1, Length(V) - 3), N, Code);
    if Code = 0 then Result := N * 180 / Pi;
    Exit;
  end;
  if (Length(V) >= 4) and (Copy(V, Length(V) - 3, 4) = 'turn') then
  begin
    Val(Copy(V, 1, Length(V) - 4), N, Code);
    if Code = 0 then Result := N * 360;
    Exit;
  end;
  if (Length(V) >= 5) and (Copy(V, Length(V) - 4, 5) = 'grad') then
  begin
    Val(Copy(V, 1, Length(V) - 5), N, Code);
    if Code = 0 then Result := N * 0.9;
    Exit;
  end;
  if (Length(V) >= 3) and (Copy(V, Length(V) - 2, 3) = 'deg') then
    V := Copy(V, 1, Length(V) - 3);
  Val(V, N, Code);
  if Code = 0 then Result := N;
end;

function ParseLengthRef(const S: string; const ARef: Double): Double;
var
  V: string;
  N: Double;
  Code: Integer;
begin
  Result := 0;
  V := AsciiLowerLocal(Trim(S));
  if V = '' then Exit;
  if Length(V) > 0 then
  begin
    if V[Length(V)] = '%' then
    begin
      Val(Copy(V, 1, Length(V) - 1), N, Code);
      if Code = 0 then
        Result := N * ARef / 100;
      Exit;
    end;
    if (Length(V) >= 2) and (Copy(V, Length(V) - 1, 2) = 'px') then
      V := Trim(Copy(V, 1, Length(V) - 2));
  end;
  Val(V, N, Code);
  if Code = 0 then Result := N;
end;

function ParsePlainNumber(const S: string; const ADefault: Double): Double;
var
  N: Double;
  Code: Integer;
begin
  Result := ADefault;
  Val(Trim(S), N, Code);
  if Code = 0 then Result := N;
end;

function TransformOriginOf(const S: TGpComputedStyle; const ARect: TGpLayoutRect): TGpPointF;
var
  V: string;
  Toks: TArray<string>;
  X, Y: Double;
  I: Integer;
  Tok: string;
begin
  X := ARect.Left + ARect.Width / 2;
  Y := ARect.Top + ARect.Height / 2;
  V := Trim(S.GetPropertyValue('transform-origin'));
  // '' (initial not materialized in computed style) keeps the 50%/50% defaults above
  Toks := TokensOf(V);
  // staged two-value subset (third value = z, ignored): keywords or
  // lengths/% per axis; a single value sets x, y stays center
  for I := 0 to Min(High(Toks), 1) do
  begin
    Tok := AsciiLowerLocal(Toks[I]);
    if I = 0 then
    begin
      if Tok = 'left' then X := ARect.Left
      else if Tok = 'right' then X := ARect.Left + ARect.Width
      else if Tok = 'center' then X := ARect.Left + ARect.Width / 2
      else X := ARect.Left + ParseLengthRef(Tok, ARect.Width);
    end
    else
    begin
      if Tok = 'top' then Y := ARect.Top
      else if Tok = 'bottom' then Y := ARect.Top + ARect.Height
      else if Tok = 'center' then Y := ARect.Top + ARect.Height / 2
      else Y := ARect.Top + ParseLengthRef(Tok, ARect.Height);
    end;
  end;
  Result := TGpPointF.Create(X, Y);
end;

function ParseTransformMatrix(const S: TGpComputedStyle; const ARect: TGpLayoutRect;
  out AMatrix: TGpMatrix): Boolean;
var
  V, Rest, Name, ArgStr: string;
  P, CloseP: Integer;
  Args: TArray<string>;
  M, Next: TGpMatrix;
  Origin: TGpPointF;
  A1, A2: Double;
begin
  AMatrix := TGpMatrix.Identity;
  Result := False;
  V := Trim(S.GetPropertyValue('transform'));
  if (V = '') or SameText(V, 'none') then Exit;
  M := TGpMatrix.Identity;
  Rest := V;
  while Trim(Rest) <> '' do
  begin
    Rest := Trim(Rest);
    P := Pos('(', Rest);
    if P <= 0 then Break;
    Name := AsciiLowerLocal(Trim(Copy(Rest, 1, P - 1)));
    CloseP := Pos(')', Copy(Rest, P, MaxInt));
    if CloseP <= 0 then Break;
    ArgStr := Copy(Rest, P + 1, CloseP - 2);
    Rest := Copy(Rest, P + CloseP, MaxInt);
    Args := SplitTopLevel(ArgStr, ',');
    Next := TGpMatrix.Identity;
    if (Name = 'translate') or (Name = 'translate3d') then
    begin
      A1 := ParseLengthRef(Args[0], ARect.Width);
      A2 := 0;
      if Length(Args) > 1 then A2 := ParseLengthRef(Args[1], ARect.Height);
      Next := TGpMatrix.Translation(A1, A2);
    end
    else if Name = 'translatex' then
      Next := TGpMatrix.Translation(ParseLengthRef(Args[0], ARect.Width), 0)
    else if Name = 'translatey' then
      Next := TGpMatrix.Translation(0, ParseLengthRef(Args[0], ARect.Height))
    else if (Name = 'scale') or (Name = 'scale3d') then
    begin
      A1 := ParsePlainNumber(Args[0], 1);
      A2 := A1;
      if Length(Args) > 1 then A2 := ParsePlainNumber(Args[1], 1);
      Next := TGpMatrix.Scaling(A1, A2);
    end
    else if Name = 'scalex' then
      Next := TGpMatrix.Scaling(ParsePlainNumber(Args[0], 1), 1)
    else if Name = 'scaley' then
      Next := TGpMatrix.Scaling(1, ParsePlainNumber(Args[0], 1))
    else if (Name = 'rotate') or (Name = 'rotatez') then
      Next := TGpMatrix.Rotation(ParseAngleDeg(Args[0]) * Pi / 180)
    else if (Name = 'rotate3d') then
      Next := TGpMatrix.Identity // staged: 3d rotations ignored
    else if (Name = 'skew') then
    begin
      A1 := ParseAngleDeg(Args[0]) * Pi / 180;
      A2 := 0;
      if Length(Args) > 1 then A2 := ParseAngleDeg(Args[1]) * Pi / 180;
      Next := TGpMatrix.Create(1, Tan(A2), Tan(A1), 1, 0, 0);
    end
    else if Name = 'skewx' then
      Next := TGpMatrix.Create(1, 0, Tan(ParseAngleDeg(Args[0]) * Pi / 180), 1, 0, 0)
    else if Name = 'skewy' then
      Next := TGpMatrix.Create(1, Tan(ParseAngleDeg(Args[0]) * Pi / 180), 0, 1, 0, 0)
    else if (Name = 'matrix') and (Length(Args) >= 6) then
      Next := TGpMatrix.Create(
        ParsePlainNumber(Args[0], 1), ParsePlainNumber(Args[1], 0),
        ParsePlainNumber(Args[2], 0), ParsePlainNumber(Args[3], 1),
        ParsePlainNumber(Args[4], 0), ParsePlainNumber(Args[5], 0))
    else
      Continue; // unknown/unsupported function: staged skip
    M := M * Next;
    Result := True;
  end;
  if not Result then Exit;
  Origin := TransformOriginOf(S, ARect);
  AMatrix := TGpMatrix.Translation(Origin.X, Origin.Y) * M *
    TGpMatrix.Translation(-Origin.X, -Origin.Y);
end;

function OpacityOf(const S: TGpComputedStyle): Double;
var
  V: string;
  N: Double;
  Code: Integer;
begin
  Result := 1;
  V := Trim(S.GetPropertyValue('opacity'));
  if V = '' then Exit;
  if Length(V) > 0 then
  begin
    if V[Length(V)] = '%' then
    begin
      Val(Copy(V, 1, Length(V) - 1), N, Code);
      if Code = 0 then Result := N / 100;
      Exit;
    end;
  end;
  Val(V, N, Code);
  if Code = 0 then Result := N;
  if Result < 0 then Result := 0;
  if Result > 1 then Result := 1;
end;

function CornerRadiusOf(const S: TGpComputedStyle; const ARect: TGpLayoutRect): TArray<Double>;
var
  Corners: array[0..3] of string;
  I: Integer;
  Toks: TArray<string>;
  H, Vv, SumH, SumV, Factor: Double;
begin
  SetLength(Result, 8);
  for I := 0 to 7 do
    Result[I] := 0;
  Corners[0] := 'border-top-left-radius';
  Corners[1] := 'border-top-right-radius';
  Corners[2] := 'border-bottom-right-radius';
  Corners[3] := 'border-bottom-left-radius';
  for I := 0 to 3 do
  begin
    Toks := TokensOf(Trim(S.GetPropertyValue(Corners[I])));
    if Length(Toks) = 0 then Continue;
    H := ParseLengthRef(Toks[0], ARect.Width);
    Vv := H;
    if Length(Toks) > 1 then
      Vv := ParseLengthRef(Toks[1], ARect.Height);
    if H < 0 then H := 0;
    if Vv < 0 then Vv := 0;
    Result[I * 2] := H;
    Result[I * 2 + 1] := Vv;
  end;
  // spec scale-down so adjacent radii fit the sides (staged: global factor)
  Factor := 1;
  SumH := Result[0] + Result[2];
  if (SumH > 0) and (ARect.Width > 0) and (SumH > ARect.Width) then
    Factor := Min(Factor, ARect.Width / SumH);
  SumH := Result[6] + Result[4];
  if (SumH > 0) and (ARect.Width > 0) and (SumH > ARect.Width) then
    Factor := Min(Factor, ARect.Width / SumH);
  SumV := Result[1] + Result[7];
  if (SumV > 0) and (ARect.Height > 0) and (SumV > ARect.Height) then
    Factor := Min(Factor, ARect.Height / SumV);
  SumV := Result[3] + Result[5];
  if (SumV > 0) and (ARect.Height > 0) and (SumV > ARect.Height) then
    Factor := Min(Factor, ARect.Height / SumV);
  if Factor < 1 then
    for I := 0 to 7 do
      Result[I] := Result[I] * Factor;
end;

function TryParseShadowLength(const S: string; const ARef: Double;
  out ALength: Double): Boolean;
var
  V: string;
  Code: Integer;
  IsPercent: Boolean;
begin
  V := AsciiLowerLocal(Trim(S));
  if V = '0' then
  begin
    ALength := 0;
    Exit(True);
  end;
  IsPercent := V.EndsWith('%');
  if IsPercent then
    V := Copy(V, 1, Length(V) - 1)
  else if V.EndsWith('px') then
    V := Copy(V, 1, Length(V) - 2)
  else
    Exit(False);
  Val(V, ALength, Code);
  if Code <> 0 then
    Exit(False);
  if IsPercent then
    ALength := ALength * ARef / 100;
  Result := True;
end;

function ParseShadows(const S: TGpComputedStyle; const ARect: TGpLayoutRect): TArray<TGpRenderItem>;
var
  V: string;
  Parts, Toks: TArray<string>;
  I, J, NLen: Integer;
  Lens: TArray<Double>;
  ColorTok, TokLow: string;
  DX, DY, Blur, Spread, ShadowLength: Double;
  Inset: Boolean;
begin
  Result := nil;
  V := Trim(S.GetPropertyValue('box-shadow'));
  if (V = '') or SameText(V, 'none') then Exit;
  Parts := SplitTopLevel(V, ',');
  for I := 0 to High(Parts) do
  begin
    Toks := TokensOf(Trim(Parts[I]));
    Lens := nil;
    ColorTok := '';
    Inset := False;
    for J := 0 to High(Toks) do
    begin
      TokLow := AsciiLowerLocal(Toks[J]);
      if TokLow = 'inset' then
        Inset := True
      else if TryParseShadowLength(Toks[J], ARect.Width, ShadowLength) then
      begin
        SetLength(Lens, Length(Lens) + 1);
        Lens[High(Lens)] := ShadowLength;
      end
      else
      begin
        if ColorTok <> '' then
          ColorTok := ColorTok + ' ';
        ColorTok := ColorTok + Toks[J];
      end;
    end;
    if Length(Lens) < 2 then Continue;
    NLen := Length(Lens);
    DX := Lens[0];
    DY := Lens[1];
    Blur := 0;
    Spread := 0;
    if NLen > 2 then Blur := Lens[2];
    if NLen > 3 then Spread := Lens[3];
    if ColorTok = '' then
      ColorTok := ResolveCurrentColor(S);
    SetLength(Result, Length(Result) + 1);
    Result[High(Result)] := TGpRenderItem.CreateBoxShadow(ARect, ColorTok, DX, DY, Blur, Spread, Inset);
  end;
end;

procedure AppendStamped(var AOut: TArray<TGpRenderItem>; const AItem: TGpRenderItem;
  const ATotal: TGpMatrix; const AHasTotal: Boolean; const ARadius: TArray<Double>);
var
  It: TGpRenderItem;
begin
  It := AItem;
  if AHasTotal then
  begin
    It.Transform := ATotal;
    It.HasTransform := True;
  end;
  case It.Kind of
    gpRenderBackground, gpRenderBorder, gpRenderImage, gpRenderBoxShadow,
    gpRenderSelection, gpRenderClip:
      It.CornerRadius := ARadius;
  end;
  AppendItem(AOut, It);
end;

function StyleLowerOfR(const S: TGpComputedStyle; const AProp: string): string;
begin
  Result := AsciiLowerLocal(Trim(S.GetPropertyValue(AProp)));
end;

function SelectionRangeOf(const ABox: TGpBox): TGpRange;
var
  Doc: TGpDocument;
  Sel: TGpSelection;
begin
  Result := nil;
  if (ABox.SourceNode = nil) or (ABox.SourceNode.OwnerDocument = nil) then Exit;
  Doc := ABox.SourceNode.OwnerDocument;
  Sel := Doc.GetSelection;
  if (Sel = nil) or (Sel.RangeCount = 0) then Exit;
  Result := Sel.GetRangeAt(0);
  if (Result = nil) or Result.Collapsed then
    Result := nil;
end;

function FragmentSelected(const ABox: TGpBox; const AFrag: TGpTextFragment;
  const ARange: TGpRange): Boolean;
var
  Node: TGpNode;
  S, E, FirstCmp, LastCmp: Integer;
begin
  Result := False;
  if ARange = nil then Exit;
  Node := ABox.SourceNode;
  if Node = nil then Exit;
  S := AFrag.Offset;
  E := S + Length(AFrag.Text);
  if E <= S then Exit;
  FirstCmp := ARange.ComparePoint(Node, S);
  LastCmp := ARange.ComparePoint(Node, E - 1);
  Result := (FirstCmp = 0) or (LastCmp = 0) or ((FirstCmp < 0) and (LastCmp > 0));
end;

procedure AppendScrollbars(var AOut: TArray<TGpRenderItem>; const ABox: TGpBox;
  const ATotal: TGpMatrix; const AHasTotal: Boolean);
var
  Pad: TGpLayoutRect;
  OvX, OvY: string;
  ScrollableW, ScrollableH, ClientW, ClientH: Double;
  Thickness, TrackW, TrackH: Double;
  ThumbW, ThumbH, ThumbX, ThumbY: Double;
  HasV, HasH: Boolean;
begin
  if ABox.Element = nil then
    Exit;
  OvX := ABox.OverflowFor(gpScrollHorizontal);
  OvY := ABox.OverflowFor(gpScrollVertical);
  HasH := (OvX = 'scroll') or (OvX = 'auto');
  HasV := (OvY = 'scroll') or (OvY = 'auto');
  if not (HasH or HasV) then
    Exit;
  Pad := PaddingRectOf(ABox);
  var Size := ABox.ScrollSize;
  ScrollableW := Size.X;
  ScrollableH := Size.Y;
  ClientW := Pad.Width;
  ClientH := Pad.Height;
  HasV := (OvY = 'scroll') or (HasV and (ScrollableH > ClientH + 0.5));
  HasH := (OvX = 'scroll') or (HasH and (ScrollableW > ClientW + 0.5));
  Thickness := 15;
  TrackW := ClientW - Ord(HasV) * Thickness;
  TrackH := ClientH - Ord(HasH) * Thickness;
  if HasV and (TrackH > 0) then
  begin
    ThumbH := TrackH;
    ThumbY := Pad.Top;
    if ScrollableH > ClientH then
    begin
      ThumbH := Min(TrackH, Max(Thickness, TrackH * ClientH / ScrollableH));
      ThumbY := Pad.Top + EnsureRange(ABox.ScrollTop / (ScrollableH - ClientH), 0, 1) * (TrackH - ThumbH);
    end;
    AppendStamped(AOut, TGpRenderItem.CreateScrollbar(
      TGpLayoutRect.Create(Pad.Right - Thickness, Pad.Top, Thickness, TrackH),
      TGpLayoutRect.Create(Pad.Right - Thickness, ThumbY, Thickness, ThumbH),
      'v', 'rgb(240,240,240)', 'rgb(160,160,160)'), ATotal, AHasTotal, nil);
  end;
  if HasH and (TrackW > 0) then
  begin
    ThumbW := TrackW;
    ThumbX := Pad.Left;
    if ScrollableW > ClientW then
    begin
      ThumbW := Min(TrackW, Max(Thickness, TrackW * ClientW / ScrollableW));
      ThumbX := Pad.Left + EnsureRange(ABox.ScrollLeft / (ScrollableW - ClientW), 0, 1) * (TrackW - ThumbW);
    end;
    AppendStamped(AOut, TGpRenderItem.CreateScrollbar(
      TGpLayoutRect.Create(Pad.Left, Pad.Bottom - Thickness, TrackW, Thickness),
      TGpLayoutRect.Create(ThumbX, Pad.Bottom - Thickness, ThumbW, Thickness),
      'h', 'rgb(240,240,240)', 'rgb(160,160,160)'), ATotal, AHasTotal, nil);
  end;
end;

procedure AppendInputSelectionItems(var AOut: TArray<TGpRenderItem>; const ABox: TGpBox;
  const ATag: string; const ATotal: TGpMatrix; const AHasTotal: Boolean);
var
  El: TGpElement;
  Doc: TGpDocument;
  Value: string;
  SelAttr, EndAttr: string;
  SelStart, SelEnd: Integer;
  HasSelAttrs, Focused: Boolean;
  Content: TGpLayoutRect;
  FontSize, LineH: Double;
  ColorVal, Face: string;
  Glyphs: TArray<Word>;
  Advances: TArray<Double>;
  Prefix: string;
  I, Lines: Integer;
  XEnd, XStart, CaretX, CaretY: Double;
  LastNl: Integer;

  function MeasurePrefix(const AText: string): Double;
  var
    J: Integer;
  begin
    Result := 0;
    if AText = '' then Exit;
    ShapeFragmentGlyphs(ABox, AText, Face, Glyphs, Advances);
    for J := 0 to High(Advances) do
      Result := Result + Advances[J];
  end;

begin
  El := ABox.Element;
  if El = nil then Exit;
  Doc := El.OwnerDocument;
  Focused := (Doc <> nil) and (Doc.ActiveElement = El);
  if ATag = 'textarea' then
    Value := El.TextContent
  else
  begin
    if not El.GetAttribute('value', Value) then
      Value := '';
  end;
  HasSelAttrs := El.GetAttribute('selectionstart', SelAttr) and
    El.GetAttribute('selectionend', EndAttr);
  if HasSelAttrs then
  begin
    SelStart := Trunc(ParsePlainNumber(SelAttr, 0));
    SelEnd := Trunc(ParsePlainNumber(EndAttr, 0));
  end
  else
  begin
    SelStart := Length(Value);
    SelEnd := Length(Value);
  end;
  if SelStart < 0 then SelStart := 0;
  if SelEnd < SelStart then SelEnd := SelStart;
  if SelStart > Length(Value) then SelStart := Length(Value);
  if SelEnd > Length(Value) then SelEnd := Length(Value);
  if (not Focused) and (not HasSelAttrs) then Exit;
  Content := ContentRectOf(ABox);
  FontSize := FontSizePxOf(ABox.Style);
  LineH := FontSize * 1.2;
  ColorVal := ResolveCurrentColor(ABox.Style);
  // selection highlight (staged single-rect approximation for textarea)
  if SelEnd > SelStart then
  begin
    Prefix := Copy(Value, 1, SelStart);
    Lines := 0;
    LastNl := 0;
    for I := 1 to Length(Prefix) do
      if Prefix[I] = #10 then
      begin
        Inc(Lines);
        LastNl := I;
      end;
    XStart := Content.Left + MeasurePrefix(Copy(Prefix, LastNl + 1, MaxInt));
    Prefix := Copy(Value, 1, SelEnd);
    var EndLines := 0;
    var EndLastNl := 0;
    for I := 1 to Length(Prefix) do
      if Prefix[I] = #10 then
      begin
        Inc(EndLines);
        EndLastNl := I;
      end;
    XEnd := Content.Left + MeasurePrefix(Copy(Prefix, EndLastNl + 1, MaxInt));
    if EndLines = Lines then
      AppendStamped(AOut, TGpRenderItem.CreateSelection(
        TGpLayoutRect.Create(XStart, Content.Top + Lines * LineH,
          Max(0, XEnd - XStart), LineH), '#b3d7ff'), ATotal, AHasTotal, nil)
    else
      AppendStamped(AOut, TGpRenderItem.CreateSelection(
        TGpLayoutRect.Create(Content.Left, Content.Top + Lines * LineH,
          Content.Width, (EndLines - Lines + 1) * LineH), '#b3d7ff'), ATotal, AHasTotal, nil);
  end;
  // caret at selection end (focused or explicit selection attrs; staged
  // visibility - blinking is a future render-clock concern)
  Prefix := Copy(Value, 1, SelEnd);
  Lines := 0;
  LastNl := 0;
  for I := 1 to Length(Prefix) do
    if Prefix[I] = #10 then
    begin
      Inc(Lines);
      LastNl := I;
    end;
  CaretX := Content.Left + MeasurePrefix(Copy(Prefix, LastNl + 1, MaxInt));
  CaretY := Content.Top + Lines * LineH;
  AppendStamped(AOut, TGpRenderItem.CreateCaret(
    TGpLayoutRect.Create(CaretX, CaretY, 2, LineH), ColorVal), ATotal, AHasTotal, nil);
end;

function StackGroupAndZ(const ABox: TGpBox; out AZ: Integer): Integer;
// 39.d staged CSS 2.1 Appendix E category for a child box:
//   0 negative z stacking contexts (sorted by z)
//   1 in-flow block-level (non-positioned, non-float)
//   2 non-positioned floats
//   3 in-flow inline-level
//   4 positioned z-auto/0 and level-0 stacking contexts (opacity/transform)
//   5 positive z stacking contexts (sorted by z)
// Subtrees still paint contiguously (staged): true Appendix E interleaves
// descendant backgrounds across categories. z-index applies only to
// positioned boxes and flex/grid items (37.f rule retained).
var
  P, ZV: string;
  Code: Integer;
  N: Double;
  IsPositioned, IsFlexGridItem, ZAuto: Boolean;
  FloatStr: string;
begin
  AZ := 0;
  P := AsciiLowerLocal(Trim(ABox.Style.GetPropertyValue('position')));
  IsPositioned := (P = 'relative') or (P = 'absolute') or (P = 'fixed') or (P = 'sticky');
  IsFlexGridItem := False;
  if ABox.ParentBox <> nil then
  begin
    var Display := StyleLowerOfR(ABox.ParentBox.Style, 'display');
    IsFlexGridItem := (Display = 'flex') or (Display = 'inline-flex') or
      (Display = 'grid') or (Display = 'inline-grid');
  end;
  ZV := Trim(ABox.Style.GetPropertyValue('z-index'));
  ZAuto := (ZV = '') or SameText(ZV, 'auto');
  if not ZAuto then
  begin
    Val(ZV, N, Code);
    if Code = 0 then
      AZ := Trunc(N)
    else
      ZAuto := True;
  end;
  if (IsPositioned or IsFlexGridItem) and not ZAuto then
  begin
    if AZ < 0 then
      Result := 0
    else if AZ > 0 then
      Result := 5
    else
      Result := 4;
    Exit;
  end;
  AZ := 0;
  if IsPositioned then
  begin
    Result := 4;
    Exit;
  end;
  // opacity < 1 / transform form level-0 stacking contexts (staged set)
  if (OpacityOf(ABox.Style) < 1) or
    (AsciiLowerLocal(Trim(ABox.Style.GetPropertyValue('transform'))) <> 'none') and
    (Trim(ABox.Style.GetPropertyValue('transform')) <> '') then
  begin
    Result := 4;
    Exit;
  end;
  FloatStr := StyleLowerOfR(ABox.Style, 'float');
  if (FloatStr <> 'none') and (FloatStr <> '') then
  begin
    Result := 2;
    Exit;
  end;
  case ABox.Kind of
    gpBoxInline, gpBoxInlineText, gpBoxReplaced, gpBoxAnonymousInline,
    gpBoxMarker, gpBoxSvg, gpBoxSvgShape:
      Result := 3;
  else
    Result := 1;
  end;
end;

function PaddingRectOf(const ABox: TGpBox): TGpLayoutRect;
begin
  Result := ABox.ScrollportRect;
end;

function SvgNumber(const AValue: string; const ADefault, APercentBasis: Double): Double;
begin
  var S := Trim(AValue);
  var IsPercent := S.EndsWith('%');
  if IsPercent then
    SetLength(S, Length(S) - 1)
  else if S.EndsWith('px') then
    SetLength(S, Length(S) - 2);
  var Code: Integer;
  Val(S, Result, Code);
  if (Code <> 0) or IsNan(Result) or IsInfinite(Result) then
    Exit(ADefault);
  if IsPercent then
    Result := Result / 100 * APercentBasis;
end;

function FindSvgDefinitionBox(const ABox: TGpBox; const AElement: TGpElement): TGpBox;
begin
  if ABox.Element = AElement then
    Exit(ABox);
  if (ABox.Element <> nil) and SameText(ABox.Element.LocalName, 'use') then
    Exit(nil);
  for var I := 0 to ABox.ChildCount - 1 do
  begin
    Result := FindSvgDefinitionBox(ABox.Child(I), AElement);
    if Result <> nil then
      Exit;
  end;
  Result := nil;
end;

function SvgPaintBox(const Box: TGpBox): TGpBox;
begin
  Result := Box;
  if not Box.IsSvgTextRun then
    Exit;
  var Ancestor := Box.ParentBox;
  while Ancestor <> nil do
  begin
    if (Ancestor.Element <> nil) and (Ancestor.Element.LocalName = 'text') then
      Exit(Ancestor);
    Ancestor := Ancestor.ParentBox;
  end;
end;

function ResolveSvgPaint(const ABox: TGpBox; const APaint: string;
  out AGradient: TGpSvgGradient): string;
var
  Chain: TArray<TGpElement>;
  Doc: TGpDocument;
  GradEl, StopsEl: TGpElement;
  Map: TGpMatrix;
  Basis: TGpLayoutRect;
  ObjectUnits: Boolean;

  function Attr(const Name, DefaultValue: string): string;
  begin
    for var Element in Chain do
      if Element.GetAttribute(Name, Result) then
        Exit(Trim(Result));
    Result := DefaultValue;
  end;

  function Coordinate(const Name: string; ADefault, AOrigin, ASize: Double): Double;
  begin
    var Text := Attr(Name, '');
    if Text = '' then
      Exit(AOrigin + ADefault * ASize);
    Result := SvgNumber(Text, AOrigin + ADefault * ASize, ASize);
    if Text.EndsWith('%') then
      Result := AOrigin + SvgNumber(Text, ADefault * ASize, ASize);
  end;

  function ReferencedGradient(const Href: string): TGpElement;
  begin
    Result := nil;
    if Href.StartsWith('#') and (Length(Href) > 1) then
      Result := GpSvgReference(ABox.Element, Href);
    if (Result <> nil) and ((Result.NamespaceURI <> ABox.Element.NamespaceURI) or
      not (SameText(Result.LocalName, 'linearGradient') or SameText(Result.LocalName, 'radialGradient'))) then
      Result := nil;
  end;

begin
  AGradient := Default(TGpSvgGradient);
  Result := Trim(APaint);
  if SameText(Result, 'context-stroke') or SameText(Result, 'context-fill') then
  begin
    var Ancestor := ABox.ParentBox;
    while (Ancestor <> nil) and not Ancestor.IsSvgMarkerInstance do
      Ancestor := Ancestor.ParentBox;
    if (Ancestor = nil) or (Ancestor.ParentBox = nil) then
      Exit('none');
    var Target := Ancestor.ParentBox;
    Exit(ResolveSvgPaint(Target, Target.Style.GetPropertyValue(Copy(Result, 9, MaxInt)), AGradient));
  end;
  if SameText(Result, 'currentcolor') then
    Exit(ResolveCurrentColor(ABox.Style));
  if not SameText(Copy(Result, 1, 4), 'url(') then
    Exit;
  var Close := Pos(')', Result);
  if Close = 0 then
    Exit('none');
  var Ref := Trim(Copy(Result, 5, Close - 5));
  Result := Trim(Copy(Result, Close + 1, MaxInt));
  if SameText(Result, 'currentcolor') then
    Result := ResolveCurrentColor(ABox.Style);
  if (Length(Ref) >= 2) and CharInSet(Ref[1], ['''', '"']) and (Ref[1] = Ref[Length(Ref)]) then
    Ref := Copy(Ref, 2, Length(Ref) - 2);
  Doc := ABox.Element.OwnerDocument;
  if Doc = nil then
    Exit;
  GradEl := ReferencedGradient(Ref);
  if GradEl = nil then
    Exit;
  AGradient.Radial := SameText(GradEl.LocalName, 'radialGradient');
  StopsEl := nil;
  while (GradEl <> nil) and (Length(Chain) < 32) do
  begin
    for var Seen in Chain do
      if Seen = GradEl then
        Exit;
    Chain := Chain + [GradEl];
    if StopsEl = nil then
      for var I := 0 to GradEl.ChildCount - 1 do
        if (GradEl.Child[I] is TGpElement) and
          (TGpElement(GradEl.Child[I]).NamespaceURI = GradEl.NamespaceURI) and
          SameText(TGpElement(GradEl.Child[I]).LocalName, 'stop') then
        begin
          StopsEl := GradEl;
          Break;
        end;
    if not GradEl.GetAttribute('href', Ref) then
      Ref := GradEl.GetAttributeNS('http://www.w3.org/1999/xlink', 'href');
    GradEl := ReferencedGradient(Trim(Ref));
  end;
  if StopsEl = nil then
    Exit;
  var PaintBox := SvgPaintBox(ABox);
  Map := PaintBox.SvgMatrix;
  ObjectUnits := Attr('gradientUnits', 'objectBoundingBox') <> 'userSpaceOnUse';
  if ObjectUnits then
  begin
    var Bounds := PaintBox.SvgLocalBounds;
    if Bounds.IsEmpty then
      Exit;
    Map := Map * TGpMatrix.Translation(Bounds.Left, Bounds.Top) *
      TGpMatrix.Scaling(Bounds.Width, Bounds.Height);
    Basis := TGpLayoutRect.Create(0, 0, 1, 1);
  end
  else
    Basis := PaintBox.SvgViewport;
  Map := Map * ParseSvgTransform(Attr('gradientTransform', ''));
  if not Map.TryInverse(AGradient.Inverse) then
    Exit;
  AGradient.Spread := Attr('spreadMethod', 'pad');
  if AGradient.Radial then
  begin
    AGradient.EndPoint := TGpPointF.Create(Coordinate('cx', 0.5, Basis.Left, Basis.Width),
      Coordinate('cy', 0.5, Basis.Top, Basis.Height));
    AGradient.StartPoint := AGradient.EndPoint;
    if Attr('fx', '') <> '' then
      AGradient.StartPoint.X := Coordinate('fx', 0.5, Basis.Left, Basis.Width);
    if Attr('fy', '') <> '' then
      AGradient.StartPoint.Y := Coordinate('fy', 0.5, Basis.Top, Basis.Height);
    AGradient.Radius := Max(0, Coordinate('r', 0.5, 0, Hypot(Basis.Width, Basis.Height) / Sqrt(2)));
    AGradient.FocalRadius := EnsureRange(Coordinate('fr', 0, 0,
      Hypot(Basis.Width, Basis.Height) / Sqrt(2)), 0.0, AGradient.Radius);
  end
  else
  begin
    AGradient.StartPoint := TGpPointF.Create(Coordinate('x1', 0, Basis.Left, Basis.Width),
      Coordinate('y1', 0, Basis.Top, Basis.Height));
    AGradient.EndPoint := TGpPointF.Create(Coordinate('x2', 1, Basis.Left, Basis.Width),
      Coordinate('y2', 0, Basis.Top, Basis.Height));
  end;
  var Root := ABox;
  while Root.ParentBox <> nil do
    Root := Root.ParentBox;
  var LastOffset: Double := 0;
  var Count := 0;
  SetLength(AGradient.Stops, StopsEl.ChildCount);
  for var I := 0 to StopsEl.ChildCount - 1 do
  begin
    if not (StopsEl.Child[I] is TGpElement) then
      Continue;
    var El := TGpElement(StopsEl.Child[I]);
    if (El.NamespaceURI <> StopsEl.NamespaceURI) or not SameText(El.LocalName, 'stop') then
      Continue;
    var StopBox := FindSvgDefinitionBox(Root, El);
    var Color := El.GetAttributeOrDefault('stop-color', 'black');
    var Opacity := El.GetAttributeOrDefault('stop-opacity', '1');
    if StopBox <> nil then
    begin
      Color := StopBox.Style.GetPropertyValue('stop-color');
      Opacity := StopBox.Style.GetPropertyValue('stop-opacity');
      if SameText(Color, 'currentcolor') then
        Color := ResolveCurrentColor(StopBox.Style);
    end;
    var Stop: TGpSvgGradientStop;
    if not TGpColor.TryParseCssColorRgba(Color, Stop.Color) then
      Stop.Color := TGpRgba.Create(0, 0, 0);
    Stop.Color.A := Round(Stop.Color.A * EnsureRange(SvgNumber(Opacity, 1, 1), 0.0, 1.0));
    Stop.Offset := EnsureRange(SvgNumber(El.GetAttributeOrDefault('offset', ''), 0, 1), LastOffset, 1.0);
    LastOffset := Stop.Offset;
    AGradient.Stops[Count] := Stop;
    Inc(Count);
  end;
  SetLength(AGradient.Stops, Count);
  if Length(AGradient.Stops) > 0 then
    Result := '';
end;

function IsSvgShapeTag(const ATag: string): Boolean;
begin
  Result := (ATag = 'rect') or (ATag = 'circle') or (ATag = 'ellipse') or (ATag = 'line') or
    (ATag = 'polyline') or (ATag = 'polygon') or (ATag = 'path');
end;

type
  TGpActiveClip = record
    Box: TGpBox;
    Item: TGpRenderItem;
  end;

procedure CollectBox(const ABox: TGpBox; var AOut: TArray<TGpRenderItem>;
  const AParentM: TGpMatrix; const AHasParentM: Boolean;
  const APaint: TGpViewportPaintInfo; AFrameSource: TGpFramePaintSource;
  const AClips: TArray<TGpActiveClip> = nil); forward;

function SvgTextureDimension(A, B: Double): Integer;
begin
  Result := Max(1, Ceil(Min(1024, Hypot(A, B))));
end;

function SvgTextureRect(const Box: TGpBox): TGpMatrix;
begin
  var R := Box.SvgLocalBounds;
  Result := Box.SvgMatrix * TGpMatrix.Translation(R.Left, R.Top) * TGpMatrix.Scaling(R.Width, R.Height);
end;

function ResolveSvgPattern(const Box: TGpBox; const Paint: string; const ParentPaint: TGpViewportPaintInfo;
  var Item: TGpRenderItem): Boolean;
var
  Chain: TArray<TGpElement>;

  function Attr(const Name, DefaultValue: string): string;
  begin
    for var Element in Chain do
      if Element.GetAttribute(Name, Result) then
        Exit(Trim(Result));
    Result := DefaultValue;
  end;

begin
  Result := False;
  var Text := Trim(Paint);
  if not SameText(Copy(Text, 1, 4), 'url(') then
    Exit;
  var Close := Pos(')', Text);
  if Close < 5 then
    Exit;
  var Ref := Trim(Copy(Text, 5, Close - 5));
  if (Length(Ref) >= 2) and CharInSet(Ref[1], ['"', '''']) then
    Ref := Ref.DeQuotedString(Ref[1]);
  var Pattern := GpSvgReference(Box.Element, Ref);
  var Content: TGpElement := nil;
  var ViewBox, Basis: TGpLayoutRect;
  var HasViewBox := False;
  while (Pattern <> nil) and (Pattern.NamespaceURI = Box.Element.NamespaceURI) and
    SameText(Pattern.LocalName, 'pattern') do
  begin
    if (Length(Chain) >= 32) or (Length(ParentPaint.SvgResourceChain) >= 16) then
      Exit;
    for var Seen in Chain do
      if Seen = Pattern then
        Exit;
    for var Seen in ParentPaint.SvgResourceChain do
      if Seen = Pattern then
        Exit;
    Chain := Chain + [Pattern];
    if not HasViewBox then
      HasViewBox := SvgViewBox(Pattern, ViewBox);
    if Content = nil then
      for var I := 0 to Pattern.ChildCount - 1 do
        if Pattern.Child[I] is TGpElement then
        begin
          Content := Pattern;
          Break;
        end;
    Pattern := GpSvgReference(Pattern, GpSvgHref(Pattern));
  end;
  if Content = nil then
    Exit;
  var PaintBox := SvgPaintBox(Box);
  var Bounds := PaintBox.SvgLocalBounds;
  var UnitMap := TGpMatrix.Identity;
  var ObjectUnits := not SameText(Attr('patternUnits', ''), 'userSpaceOnUse');
  Basis := PaintBox.SvgViewport;
  if ObjectUnits then
  begin
    if Bounds.IsEmpty then
      Exit;
    UnitMap := TGpMatrix.Translation(Bounds.Left, Bounds.Top) * TGpMatrix.Scaling(Bounds.Width, Bounds.Height);
    Basis := TGpLayoutRect.Create(0, 0, 1, 1);
  end;
  var XText := Attr('x', '0');
  var YText := Attr('y', '0');
  var X := SvgNumber(XText, 0, Basis.Width);
  var Y := SvgNumber(YText, 0, Basis.Height);
  if XText.EndsWith('%') then X := X + Basis.Left;
  if YText.EndsWith('%') then Y := Y + Basis.Top;
  var W := SvgNumber(Attr('width', '0'), 0, Basis.Width);
  var H := SvgNumber(Attr('height', '0'), 0, Basis.Height);
  if (W <= 0) or (H <= 0) then
    Exit;
  var Map := PaintBox.SvgMatrix * UnitMap * ParseSvgTransform(Attr('patternTransform', '')) *
    TGpMatrix.Translation(X, Y) * TGpMatrix.Scaling(W, H);
  if not Map.TryInverse(Item.SvgTextureInverse) then
    Exit;
  var PixelW := SvgTextureDimension(Map.A, Map.B);
  var PixelH := SvgTextureDimension(Map.C, Map.D);
  var TileW := W;
  var TileH := H;
  if ObjectUnits then
  begin
    TileW := W * Bounds.Width;
    TileH := H * Bounds.Height;
  end;
  if (TileW <= 0) or (TileH <= 0) then
    Exit;
  var ToTile := TGpMatrix.Scaling(PixelW / TileW, PixelH / TileH);
  Basis := PaintBox.SvgViewport;
  if HasViewBox then
  begin
    if ViewBox.IsEmpty then
      Exit;
    Basis := ViewBox;
    ToTile := ToTile * SvgViewBoxMapping(Attr('preserveAspectRatio', ''), Basis, TileW, TileH);
  end
  else if SameText(Attr('patternContentUnits', ''), 'objectBoundingBox') then
  begin
    if Bounds.IsEmpty then
      Exit;
    Basis := TGpLayoutRect.Create(0, 0, 1, 1);
    ToTile := ToTile * TGpMatrix.Scaling(Bounds.Width, Bounds.Height);
  end;
  var Tile := TGpLayout.BuildSvgPatternContent(Box, Content, Basis, ToTile);
  try
    var Items: TArray<TGpRenderItem>;
    var PaintInfo := Default(TGpViewportPaintInfo);
    PaintInfo.SvgResourceChain := ParentPaint.SvgResourceChain + Chain;
    for var I := 0 to Tile.ChildCount - 1 do
      CollectBox(Tile.Child(I), Items, TGpMatrix.Identity, False, PaintInfo, nil);
    Item.SvgScene := TGpSvgScene.Create(Items, PixelW, PixelH);
    Item.SvgRepeatTexture := True;
    Result := True;
  finally
    Tile.Free;
  end;
end;

function NeedsExactSvgClip(const Box: TGpBox; const Matrix: TGpMatrix; const Scroll: TGpPointF): Boolean;
begin
  var Clip := Box.SvgClip;
  if Clip.Axes = [] then
    Exit(False);
  if (Clip.ToLocal.B <> 0) or (Clip.ToLocal.C <> 0) or (Matrix.B <> 0) or (Matrix.C <> 0) then
    Exit(True);
  var A := Matrix.TransformPoint(TGpPointF.Create(Box.SvgClipRect.Left, Box.SvgClipRect.Top)) - Scroll;
  var B := Matrix.TransformPoint(TGpPointF.Create(Box.SvgClipRect.Right, Box.SvgClipRect.Bottom)) - Scroll;
  Result := ((gpScrollHorizontal in Clip.Axes) and ((Frac(A.X) <> 0) or (Frac(B.X) <> 0))) or
    ((gpScrollVertical in Clip.Axes) and ((Frac(A.Y) <> 0) or (Frac(B.Y) <> 0)));
end;

function ActiveSvgClips(const ABox: TGpBox; const Matrix: TGpMatrix;
  const Scroll: TGpPointF): TArray<TGpSvgViewportClip>;
begin
  Result := nil;
  var Ancestor := ABox.ParentBox;
  while Ancestor <> nil do
  begin
    if (IsSvgViewportElement(Ancestor.Element) or Ancestor.SvgUseViewport or Ancestor.IsSvgMarkerInstance) and
      NeedsExactSvgClip(Ancestor, Matrix, Scroll) then
      Result := Result + [Ancestor.SvgClip];
    Ancestor := Ancestor.ParentBox;
  end;
end;

procedure OffsetPaintItems(var AOut: TArray<TGpRenderItem>; AFirst: Integer;
  DX, DY: Double; const AParentM: TGpMatrix; AHasParentM: Boolean);
var
  ToParent, ToChild: TGpMatrix;
begin
  if (DX = 0) and (DY = 0) and not AHasParentM then
    Exit;
  ToParent := TGpMatrix.Translation(DX, DY);
  ToChild := TGpMatrix.Translation(-DX, -DY);
  for var I := AFirst to High(AOut) do
  begin
    var Item := AOut[I];
    // Clips and text use their actual item coordinates on all renderer sinks.
    Item.Rect := Item.Rect.Offset(DX, DY);
    if Item.Kind = gpRenderScrollbar then
      Item.ThumbRect := Item.ThumbRect.Offset(DX, DY);
    if Length(Item.Points) <> 0 then
    begin
      Item.Points := Copy(Item.Points);
      for var J := 0 to High(Item.Points) do
        Item.Points[J] := TGpPointF.Create(Item.Points[J].X + DX, Item.Points[J].Y + DY);
    end;
    if (Item.Kind = gpRenderSvgShape) and (Length(Item.SvgContours) <> 0) then
    begin
      Item.SvgMatrix := ToParent * Item.SvgMatrix;
      if (Item.SvgScene <> nil) or (Length(Item.ImageBytes) > 0) then
        Item.SvgTextureInverse := Item.SvgTextureInverse * ToChild;
      if Length(Item.SvgClips) <> 0 then
      begin
        Item.SvgClips := Copy(Item.SvgClips);
        for var J := 0 to High(Item.SvgClips) do
          Item.SvgClips[J].ToLocal := Item.SvgClips[J].ToLocal * ToChild;
      end;
      if Length(Item.SvgFillGradient.Stops) <> 0 then
        Item.SvgFillGradient.Inverse := Item.SvgFillGradient.Inverse * ToChild;
      if Length(Item.SvgStrokeGradient.Stops) <> 0 then
        Item.SvgStrokeGradient.Inverse := Item.SvgStrokeGradient.Inverse * ToChild;
    end;
    if Item.HasTransform then
      Item.Transform := ToParent * Item.Transform * ToChild;
    if AHasParentM then
    begin
      if Item.HasTransform then
        Item.Transform := AParentM * Item.Transform
      else
        Item.Transform := AParentM;
      Item.HasTransform := True;
    end;
    AOut[I] := Item;
  end;
end;

procedure CollectViewport(const ABox: TGpBox; var AOut: TArray<TGpRenderItem>;
  const APaint: TGpViewportPaintInfo; AFrameSource: TGpFramePaintSource);
const
  AxisTag: array[TGpScrollAxis] of string = ('h', 'v');
begin
  if (ABox = nil) or (APaint.Bounds.Width <= 0) or (APaint.Bounds.Height <= 0) then
    Exit;
  AppendItem(AOut, TGpRenderItem.CreateClip(APaint.Bounds));
  var First := Length(AOut);
  CollectBox(ABox, AOut, TGpMatrix.Identity, False, APaint, AFrameSource);
  OffsetPaintItems(AOut, First, -APaint.Scroll.X, -APaint.Scroll.Y, TGpMatrix.Identity, False);
  for var Axis := Low(TGpScrollAxis) to High(TGpScrollAxis) do
  begin
    var Bar := APaint.Scrollbars[Axis];
    if (Bar.Track.Width > 0) and (Bar.Track.Height > 0) then
      AppendItem(AOut, TGpRenderItem.CreateScrollbar(Bar.Track, Bar.Thumb, AxisTag[Axis],
        'rgb(240,240,240)', 'rgb(160,160,160)'));
  end;
  AppendItem(AOut, TGpRenderItem.CreateClipEnd);
end;

procedure CollectFrame(const ABox: TGpBox; var AOut: TArray<TGpRenderItem>;
  const AParentM: TGpMatrix; const AHasParentM: Boolean;
  AFrameSource: TGpFramePaintSource);
var
  Paint: TGpViewportPaintInfo;
begin
  var Bounds := ABox.FrameRect;
  if (Bounds.Width <= 0) or (Bounds.Height <= 0) then
    Exit;
  var Child := AFrameSource(ABox, Paint);
  if Child = nil then
    Exit;
  var First := Length(AOut);
  CollectViewport(Child, AOut, Paint, AFrameSource);
  OffsetPaintItems(AOut, First, Bounds.Left, Bounds.Top, AParentM, AHasParentM);
end;

procedure CollectBox(const ABox: TGpBox; var AOut: TArray<TGpRenderItem>;
  const AParentM: TGpMatrix; const AHasParentM: Boolean;
  const APaint: TGpViewportPaintInfo; AFrameSource: TGpFramePaintSource;
  const AClips: TArray<TGpActiveClip>);
var
  I, J: Integer;
  Tag, Bg, Fill, Stroke: string;
  Order: TArray<TGpBox>;
  GroupA, GroupB, ZA, ZB: Integer;
  TmpBox: TGpBox;
  OwnM, TotalM: TGpMatrix;
  HasOwn, HasTotal, Grouped, Clipped, UsesViewportOverflow: Boolean;
  Alpha: Double;
  Radius: TArray<Double>;
  Shadows: TArray<TGpRenderItem>;
  ChildClips: TArray<TGpActiveClip>;
begin
  if (ABox = nil) or (ABox.Kind = gpBoxNone) or ABox.IsSvgMarkerTemplate then Exit;
  if (Length(AClips) > 0) and (ABox.Kind in [gpBoxAbsolute, gpBoxFixed]) then
  begin
    var Count := Length(AClips);
    while (Count > 0) and not ABox.IsClippedBy(AClips[Count - 1].Box) do
      Dec(Count);
    if Count < Length(AClips) then
    begin
      for I := Count to High(AClips) do
        AppendItem(AOut, TGpRenderItem.CreateClipEnd);
      CollectBox(ABox, AOut, AParentM, AHasParentM, APaint, AFrameSource, Copy(AClips, 0, Count));
      for I := Count to High(AClips) do
        AppendItem(AOut, AClips[I].Item);
      Exit;
    end;
  end;
  if ABox.StartsViewportFixed and ((APaint.Scroll.X <> 0) or (APaint.Scroll.Y <> 0)) then
  begin
    var First := Length(AOut);
    var FixedPaint := APaint;
    FixedPaint.Scroll := Default(TGpPointF);
    CollectBox(ABox, AOut, AParentM, AHasParentM, FixedPaint, AFrameSource, AClips);
    OffsetPaintItems(AOut, First, APaint.Scroll.X, APaint.Scroll.Y, TGpMatrix.Identity, False);
    Exit;
  end;
  // 39.d: accumulated CSS transform (own transform over ancestors)
  OwnM := TGpMatrix.Identity;
  HasOwn := (ABox.Kind <> gpBoxSvgShape) and not IsSvgViewportElement(ABox.Element) and
    ParseTransformMatrix(ABox.Style, ABox.Rect, OwnM);
  if AHasParentM and HasOwn then
  begin
    TotalM := AParentM * OwnM;
    HasTotal := True;
  end
  else if AHasParentM then
  begin
    TotalM := AParentM;
    HasTotal := True;
  end
  else
  begin
    TotalM := OwnM;
    HasTotal := HasOwn;
  end;
  // 39.b: inline text and markers paint as glyph-run text items
  // (per-fragment when the IFC placed atoms, else one fallback item).
  if (ABox.Kind = gpBoxInlineText) or (ABox.Kind = gpBoxMarker) then
  begin
    AppendTextItems(AOut, ABox, TotalM, HasTotal);
    Exit;
  end;
  if ABox.Element <> nil then
  begin
    Tag := AsciiLowerLocal(ABox.Element.LocalName);
    if Tag = '' then
      Tag := AsciiLowerLocal(ABox.Element.TagName);
  end
  else
    Tag := '';
  if (ABox.Kind = gpBoxSvgShape) and ((Tag = 'image') or (Tag = 'foreignobject')) then
  begin
    if Length(ABox.SvgContours) = 0 then
      Exit;
    Alpha := OpacityOf(ABox.Style);
    if Tag = 'image' then
      if not SameText(ABox.Style.GetPropertyValue('visibility'), 'visible') then
        Exit;
    if (Tag = 'image') and (ABox.ChildCount > 0) then
    begin
      if Alpha < 1 then
        AppendStamped(AOut, TGpRenderItem.CreateOpacityGroup(Alpha), TotalM, HasTotal, nil);
      CollectBox(ABox.Child(0), AOut, TotalM, HasTotal, APaint, AFrameSource, AClips);
      if Alpha < 1 then
        AppendStamped(AOut, TGpRenderItem.CreateOpacityEnd, TotalM, HasTotal, nil);
      Exit;
    end;
    var Item := TGpRenderItem.CreateSvgShape(ABox.Rect, Tag, '', 'none', ABox.SvgPoints);
    Item.SvgContours := ABox.SvgContours;
    Item.SvgMatrix := ABox.SvgMatrix;
    Item.SvgStrokeWidth := 0;
    Item.SvgFillOpacity := Alpha;
    Item.SvgClips := ActiveSvgClips(ABox, TotalM, APaint.Scroll);
    var Texture := SvgTextureRect(ABox);
    if not Texture.TryInverse(Item.SvgTextureInverse) then
      Exit;
    var Local := ABox.SvgLocalBounds;
    Item.SvgTextureSize := TGpPointF.Create(Local.Width, Local.Height);
    if Tag = 'image' then
    begin
      if Length(ABox.ImageBytes) = 0 then
        Exit;
      Item.ImageBytes := ABox.ImageBytes;
      Item.ObjectFit := ABox.Element.GetAttributeOrDefault('preserveAspectRatio', '');
    end
    else if ABox.ChildCount > 0 then
    begin
      var W := SvgTextureDimension(Texture.A, Texture.B);
      var H := SvgTextureDimension(Texture.C, Texture.D);
      var ToTile := TGpMatrix.Scaling(W / Local.Width, H / Local.Height) *
        TGpMatrix.Translation(-Local.Left, -Local.Top);
      var Items: TArray<TGpRenderItem>;
      var PaintInfo := Default(TGpViewportPaintInfo);
      PaintInfo.SvgResourceChain := APaint.SvgResourceChain;
      CollectBox(ABox.Child(0), Items, ToTile, True, PaintInfo, AFrameSource, nil);
      Item.SvgScene := TGpSvgScene.Create(Items, W, H);
    end;
    AppendStamped(AOut, Item, TotalM, HasTotal, nil);
    Exit;
  end;
  if (ABox.Kind = gpBoxSvgShape) and (IsSvgShapeTag(Tag) or ABox.IsSvgTextRun) then
  begin
    if (Length(ABox.SvgContours) = 0) or SameText(ABox.Style.GetPropertyValue('visibility'), 'hidden') or
      SameText(ABox.Style.GetPropertyValue('visibility'), 'collapse') then
      Exit;
    Fill := ABox.Style.GetPropertyValue('fill');
    if Fill = '' then
      Fill := 'black';
    Stroke := ABox.Style.GetPropertyValue('stroke');
    var Item := TGpRenderItem.CreateSvgShape(ABox.Rect, Tag, Fill, Stroke, ABox.SvgPoints);
    if Tag <> 'line' then
      Item.Color := ResolveSvgPaint(ABox, Fill, Item.SvgFillGradient)
    else
      Item.Color := 'none';
    Item.StrokeColor := ResolveSvgPaint(ABox, Stroke, Item.SvgStrokeGradient);
    Item.SvgContours := ABox.SvgContours;
    Item.SvgMatrix := ABox.SvgMatrix;
    Item.SvgEvenOdd := SameText(ABox.Style.GetPropertyValue('fill-rule'), 'evenodd');
    Item.SvgFillOpacity := EnsureRange(SvgNumber(ABox.Style.GetPropertyValue('fill-opacity'), 1, 1), 0.0, 1.0);
    Item.SvgStrokeOpacity := EnsureRange(SvgNumber(ABox.Style.GetPropertyValue('stroke-opacity'), 1, 1), 0.0, 1.0);
    Item.SvgStrokeWidth := 0;
    Item.SvgClips := ActiveSvgClips(ABox, TotalM, APaint.Scroll);
    Alpha := 1;
    if not ABox.IsSvgTextRun then
      Alpha := OpacityOf(ABox.Style);
    if Alpha < 1 then
      AppendStamped(AOut, TGpRenderItem.CreateOpacityGroup(Alpha), TotalM, HasTotal, nil);
    var FillItem := Item;
    if ResolveSvgPattern(ABox, Fill, APaint, FillItem) or
      (Item.Color <> 'none') or (Length(Item.SvgFillGradient.Stops) > 0) then
    begin
      FillItem.StrokeColor := 'none';
      FillItem.SvgStrokeGradient := Default(TGpSvgGradient);
      AppendStamped(AOut, FillItem, TotalM, HasTotal, nil);
    end;
    if (Length(ABox.SvgStrokeContours) > 0) and
      (ResolveSvgPattern(ABox, Stroke, APaint, Item) or (Item.StrokeColor <> 'none') or
       (Length(Item.SvgStrokeGradient.Stops) > 0)) then
    begin
      Item.Points := ABox.SvgStrokePoints;
      Item.SvgContours := ABox.SvgStrokeContours;
      Item.SvgEvenOdd := False;
      Item.Color := Item.StrokeColor;
      Item.SvgFillOpacity := Item.SvgStrokeOpacity;
      Item.SvgFillGradient := Item.SvgStrokeGradient;
      Item.StrokeColor := 'none';
      Item.SvgStrokeGradient := Default(TGpSvgGradient);
      AppendStamped(AOut, Item, TotalM, HasTotal, nil);
    end;
    for var Index := 0 to ABox.ChildCount - 1 do
      if ABox.Child(Index).IsSvgMarkerInstance then
        CollectBox(ABox.Child(Index), AOut, TotalM, HasTotal, APaint, AFrameSource, AClips);
    if Alpha < 1 then
      AppendStamped(AOut, TGpRenderItem.CreateOpacityEnd, TotalM, HasTotal, nil);
    Exit;
  end;
  if (ABox.Kind = gpBoxSvgShape) and IsSvgTextContainer(ABox.Element) then
  begin
    Alpha := OpacityOf(ABox.Style);
    if Alpha < 1 then
      AppendStamped(AOut, TGpRenderItem.CreateOpacityGroup(Alpha), TotalM, HasTotal, nil);
    for var Index := 0 to ABox.ChildCount - 1 do
      CollectBox(ABox.Child(Index), AOut, TotalM, HasTotal, APaint, AFrameSource, AClips);
    if Alpha < 1 then
      AppendStamped(AOut, TGpRenderItem.CreateOpacityEnd, TotalM, HasTotal, nil);
    Exit;
  end;
  if (ABox.Kind = gpBoxSvgShape) and not ABox.IsSvgMarkerInstance and not ABox.SvgUseViewport and
    (Tag <> 'g') and (Tag <> 'a') and (Tag <> 'use') and
    (Tag <> 'switch') then
    Exit;
  Alpha := OpacityOf(ABox.Style);
  Grouped := Alpha < 1;
  if Grouped then
    AppendStamped(AOut, TGpRenderItem.CreateOpacityGroup(Alpha), TotalM, HasTotal, nil);
  var ChildMatrix := TotalM;
  var ChildHasMatrix := HasTotal;
  if ABox.SvgOuterViewport and not ABox.SvgBoxTransform.IsIdentity then
  begin
    TotalM := TotalM * ABox.SvgBoxTransform;
    HasTotal := True;
  end;
  var Fragments := ABox.BoxFragments;
  if Length(Fragments) = 0 then
  begin
    SetLength(Fragments, 1);
    Fragments[0].Rect := ABox.Rect;
    Fragments[0].BlockStart := True;
    Fragments[0].BlockEnd := True;
  end;
  Bg := Trim(ABox.Style.GetPropertyValue('background-color'));
  for var Fragment in Fragments do
  begin
    var R := Fragment.Rect;
    Radius := CornerRadiusOf(ABox.Style, R);
    var CutLeft := False;
    var CutRight := False;
    if Fragment.IsInline then
    begin
      CutLeft := not Fragment.InlineStart;
      CutRight := not Fragment.InlineEnd;
      if SameText(ABox.Style.GetPropertyValue('direction'), 'rtl') then
      begin
        CutLeft := not Fragment.InlineEnd;
        CutRight := not Fragment.InlineStart;
      end;
    end;
    if Length(Radius) = 4 then
    begin
      if CutLeft or not Fragment.BlockStart then Radius[0] := 0;
      if CutRight or not Fragment.BlockStart then Radius[1] := 0;
      if CutRight or not Fragment.BlockEnd then Radius[2] := 0;
      if CutLeft or not Fragment.BlockEnd then Radius[3] := 0;
    end;
    AppendStamped(AOut, TGpRenderItem.CreateBoxRect(ABox.Kind, R, Tag), TotalM, HasTotal, nil);
    // The wrapper includes captions; the inner grid owns the table decoration.
    if ABox.TableGrid <> nil then
      Continue;
    Shadows := ParseShadows(ABox.Style, R);
    for I := 0 to High(Shadows) do
      AppendStamped(AOut, Shadows[I], TotalM, HasTotal, Radius);
    if (Bg <> '') and (AsciiLowerLocal(Bg) <> 'transparent') then
      AppendStamped(AOut, TGpRenderItem.CreateBackground(ABox.Kind, R, Tag, Bg), TotalM, HasTotal, Radius);
    if AnyBorder(ABox.Style) and not (ABox.Kind in [gpBoxTableColumn, gpBoxTableColumnGroup]) then
    begin
      var Widths: TArray<Double> := [BorderSideWidth(ABox.Style, 'top'), BorderSideWidth(ABox.Style, 'right'),
        BorderSideWidth(ABox.Style, 'bottom'), BorderSideWidth(ABox.Style, 'left')];
      if not Fragment.BlockStart then Widths[0] := 0;
      if not Fragment.BlockEnd then Widths[2] := 0;
      if CutLeft then Widths[3] := 0;
      if CutRight then Widths[1] := 0;
      var Colors: TArray<string> := [BorderSideColor(ABox.Style, 'top'), BorderSideColor(ABox.Style, 'right'),
        BorderSideColor(ABox.Style, 'bottom'), BorderSideColor(ABox.Style, 'left')];
      var Styles: TArray<string> := [BorderSideStyle(ABox.Style, 'top'), BorderSideStyle(ABox.Style, 'right'),
        BorderSideStyle(ABox.Style, 'bottom'), BorderSideStyle(ABox.Style, 'left')];
      AppendStamped(AOut, TGpRenderItem.CreateBorder(ABox.Kind, R, Tag, Colors[3], Widths, Colors, Styles),
        TotalM, HasTotal, Radius);
    end;
  end;
  Radius := CornerRadiusOf(ABox.Style, ABox.Rect);
  // 39.c image: <img> replaced boxes paint their content rect
  if Tag = 'img' then
  begin
    var ImgSrc: string := '';
    if ABox.Element <> nil then
      ABox.Element.GetAttribute('src', ImgSrc);
    var Fit := AsciiLowerLocal(Trim(ABox.Style.GetPropertyValue('object-fit')));
    if Fit = '' then
      Fit := 'fill';
    AppendStamped(AOut, TGpRenderItem.CreateImage(ContentRectOf(ABox), Trim(ImgSrc),
      ABox.ImageBytes, Fit), TotalM, HasTotal, Radius);
  end;
  // 39.e input/textarea selection highlight + caret (inside any clip)
  if (ABox.Kind = gpBoxReplaced) and ((Tag = 'input') or (Tag = 'textarea')) then
    AppendInputSelectionItems(AOut, ABox, Tag, TotalM, HasTotal);
  TotalM := ChildMatrix;
  HasTotal := ChildHasMatrix;
  // 37.g/39.d: overflow clipping wraps descendants (both axes staged)
  UsesViewportOverflow := (ABox = APaint.Root) or
    ((APaint.OverflowBody <> nil) and (ABox.Element = APaint.OverflowBody));
  var ClipAxes := ABox.OverflowClipAxes;
  var SvgViewport := IsSvgViewportElement(ABox.Element) or ABox.IsSvgMarkerInstance or ABox.SvgUseViewport;
  Clipped := (SvgViewport or not UsesViewportOverflow) and (ClipAxes <> []);
  if SvgViewport and NeedsExactSvgClip(ABox, TotalM, APaint.Scroll) then
    Clipped := False;
  ChildClips := AClips;
  if Clipped then
  begin
    var ClipRadius: TArray<Double>;
    if ClipAxes = [gpScrollHorizontal, gpScrollVertical] then
      ClipRadius := Radius;
    var Bounds := PaddingRectOf(ABox);
    if SvgViewport then
      Bounds := ABox.SvgClipRect;
    AppendStamped(AOut, TGpRenderItem.CreateClip(Bounds, ClipAxes), TotalM, HasTotal, ClipRadius);
    var Clip: TGpActiveClip;
    Clip.Box := ABox;
    Clip.Item := AOut[High(AOut)];
    ChildClips := AClips + [Clip];
  end;
  if Length(ABox.ColumnRules) > 0 then
  begin
    var Style := AsciiLowerLocal(Trim(ABox.Style.GetPropertyValue('column-rule-style')));
    var Color := Trim(ABox.Style.GetPropertyValue('column-rule-color'));
    if (Color = '') or SameText(Color, 'currentcolor') or SameText(Color, 'canvastext') then
      Color := ResolveCurrentColor(ABox.Style);
    for var Rule in ABox.ColumnRules do
      AppendStamped(AOut, TGpRenderItem.CreateBorder(ABox.Kind, Rule, Tag, Color,
        [0, 0, 0, Rule.Width], ['', '', '', Color], ['', '', '', Style]), TotalM, HasTotal, nil);
  end;
  if Assigned(AFrameSource) and ((Tag = 'iframe') or (Tag = 'frame')) then
    CollectFrame(ABox, AOut, TotalM, HasTotal, AFrameSource);
  // 39.d stacking categories among children (stable): neg-z, block, float,
  // inline, level-0, pos-z (37.f rule generalized to Appendix E stages)
  if not SvgViewport or not ABox.SvgClipRect.IsEmpty then
    SetLength(Order, ABox.ChildCount);
  for I := 0 to High(Order) do
    Order[I] := ABox.Child(I);
  for I := 1 to High(Order) do
    for J := High(Order) downto I do
    begin
      GroupA := StackGroupAndZ(Order[J - 1], ZA);
      GroupB := StackGroupAndZ(Order[J], ZB);
      if (GroupB < GroupA) or ((GroupB = GroupA) and (ZB < ZA)) then
      begin
        TmpBox := Order[J - 1];
        Order[J - 1] := Order[J];
        Order[J] := TmpBox;
      end;
    end;
  for I := 0 to High(Order) do
    CollectBox(Order[I], AOut, TotalM, HasTotal, APaint, AFrameSource, ChildClips);
  if Clipped then
    AppendStamped(AOut, TGpRenderItem.CreateClipEnd, TotalM, HasTotal, nil);
  // 39.e scrollbars paint over the content (outside the clip)
  if not UsesViewportOverflow then
    AppendScrollbars(AOut, ABox, TotalM, HasTotal);
  if Grouped then
    AppendStamped(AOut, TGpRenderItem.CreateOpacityEnd, TotalM, HasTotal, nil);
end;

class function TGpRender.BuildDisplayList(const ABox: TGpBox;
  AFrameSource: TGpFramePaintSource): TGpDisplayList;
begin
  Result.FItems := nil;
  CollectBox(ABox, Result.FItems, TGpMatrix.Identity, False, Default(TGpViewportPaintInfo), AFrameSource);
end;

class function TGpRender.BuildViewportDisplayList(const ABox: TGpBox;
  const APaint: TGpViewportPaintInfo; AFrameSource: TGpFramePaintSource): TGpDisplayList;
begin
  Result.FItems := nil;
  CollectViewport(ABox, Result.FItems, APaint, AFrameSource);
end;

class function TGpRender.CollectRects(const ABox: TGpBox): TArray<TGpLayoutRect>;
var
  L: TGpDisplayList;
  I: Integer;
  N: Integer;
begin
  L := BuildDisplayList(ABox);
  SetLength(Result, L.Count);
  N := 0;
  for I := 0 to L.Count - 1 do
    if L.Item(I).Kind = gpRenderBoxRect then
    begin
      Result[N] := L.Item(I).Rect;
      Inc(N);
    end;
  SetLength(Result, N);
end;

// ---------- 39.f textual dump (snapshot tests) ----------

function DumpNum(const V: Double): string;
begin
  if Abs(V - Round(V)) < 0.0005 then
    Result := IntToStr(Round(V))
  else
  begin
    Result := FormatFloat('0.###', V);
    if FormatSettings.DecimalSeparator <> '.' then
      Result := StringReplace(Result, FormatSettings.DecimalSeparator, '.', [rfReplaceAll]);
  end;
end;

function DumpRect(const R: TGpLayoutRect): string;
begin
  Result := DumpNum(R.Left) + ',' + DumpNum(R.Top) + ',' + DumpNum(R.Width) + ',' + DumpNum(R.Height);
end;

function DumpKindName(const AKind: TGpRenderItemKind): string;
begin
  case AKind of
    gpRenderBoxRect: Result := 'boxrect';
    gpRenderBackground: Result := 'background';
    gpRenderBorder: Result := 'border';
    gpRenderClip: Result := 'clip';
    gpRenderSvgShape: Result := 'svgshape';
    gpRenderText: Result := 'text';
    gpRenderImage: Result := 'image';
    gpRenderClipEnd: Result := 'clip-end';
    gpRenderOpacityGroup: Result := 'opacity-group';
    gpRenderOpacityEnd: Result := 'opacity-end';
    gpRenderBoxShadow: Result := 'box-shadow';
    gpRenderSelection: Result := 'selection';
    gpRenderCaret: Result := 'caret';
    gpRenderScrollbar: Result := 'scrollbar';
  else
    Result := 'unknown';
  end;
end;

function DumpJoinDoubles(const AValues: TArray<Double>): string;
var
  I: Integer;
begin
  Result := '';
  for I := 0 to High(AValues) do
  begin
    if I > 0 then
      Result := Result + ',';
    Result := Result + DumpNum(AValues[I]);
  end;
end;

function DumpJoinStrings(const AValues: TArray<string>): string;
var
  I: Integer;
begin
  Result := '';
  for I := 0 to High(AValues) do
  begin
    if I > 0 then
      Result := Result + ',';
    Result := Result + AValues[I];
  end;
end;

class function TGpRender.Dump(const AList: TGpDisplayList): string;
var
  I: Integer;
  It: TGpRenderItem;
  Line: string;
  K: Integer;
  HasRadius: Boolean;
begin
  Result := '';
  for I := 0 to AList.Count - 1 do
  begin
    It := AList.Item(I);
    Line := DumpKindName(It.Kind);
    if It.Tag <> '' then
      Line := Line + ' ' + It.Tag;
    case It.Kind of
      gpRenderBoxRect:
        Line := Line + ' ' + DumpRect(It.Rect);
      gpRenderBackground:
        Line := Line + ' ' + DumpRect(It.Rect) + ' ' + It.Color;
      gpRenderBorder:
        begin
          Line := Line + ' ' + DumpRect(It.Rect) +
            ' w[' + DumpJoinDoubles(It.BorderWidths) + ']' +
            ' s[' + DumpJoinStrings(It.BorderStyles) + ']' +
            ' c[' + DumpJoinStrings(It.BorderColors) + ']';
        end;
      gpRenderClip:
        begin
          Line := Line + ' ' + DumpRect(It.Rect);
          if It.ClipAxes = [gpScrollHorizontal] then
            Line := Line + ' axes=x'
          else if It.ClipAxes = [gpScrollVertical] then
            Line := Line + ' axes=y';
        end;
      gpRenderSvgShape:
        Line := Line + ' ' + DumpRect(It.Rect) + ' fill=' + It.Color + ' stroke=' + It.StrokeColor;
      gpRenderText:
        begin
          Line := Line + ' ' + DumpRect(It.Rect) + ' "' + It.Text + '"' +
            ' size=' + DumpNum(It.FontSizePx) + ' color=' + It.Color +
            ' glyphs=' + IntToStr(Length(It.Glyphs));
          if Length(It.DecorationLines) > 0 then
            Line := Line + ' deco=' + DumpJoinStrings(It.DecorationLines);
        end;
      gpRenderImage:
        Line := Line + ' ' + DumpRect(It.Rect) + ' bytes=' + IntToStr(Length(It.ImageBytes)) +
          ' fit=' + It.ObjectFit + ' src=' + It.Src;
      gpRenderOpacityGroup:
        Line := Line + ' opacity=' + DumpNum(It.Opacity);
      gpRenderBoxShadow:
        Line := Line + ' ' + DumpRect(It.Rect) +
          ' dx=' + DumpNum(It.ShadowOffsetX) + ' dy=' + DumpNum(It.ShadowOffsetY) +
          ' blur=' + DumpNum(It.ShadowBlur) + ' spread=' + DumpNum(It.ShadowSpread) +
          ' color=' + It.ShadowColor + ' inset=' + IntToStr(Ord(It.ShadowInset));
      gpRenderSelection:
        Line := Line + ' ' + DumpRect(It.Rect) + ' ' + It.Color;
      gpRenderCaret:
        Line := Line + ' ' + DumpRect(It.Rect) + ' ' + It.Color;
      gpRenderScrollbar:
        Line := Line + ' ' + DumpRect(It.Rect) + ' thumb=' + DumpRect(It.ThumbRect);
    else
      begin
        // clip-end / opacity-end: kind name only
      end;
    end;
    HasRadius := False;
    for K := 0 to High(It.CornerRadius) do
      if It.CornerRadius[K] > 0 then
        HasRadius := True;
    if HasRadius then
      Line := Line + ' radius[' + DumpJoinDoubles(It.CornerRadius) + ']';
    if It.HasTransform then
      Line := Line + ' transform[' + DumpNum(It.Transform.A) + ',' + DumpNum(It.Transform.B) + ',' +
        DumpNum(It.Transform.C) + ',' + DumpNum(It.Transform.D) + ',' +
        DumpNum(It.Transform.E) + ',' + DumpNum(It.Transform.F) + ']';
    if I > 0 then
      Result := Result + #10;
    Result := Result + Line;
  end;
end;

end.


