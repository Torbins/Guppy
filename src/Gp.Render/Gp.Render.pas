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
  System.SysUtils, System.Math, Gp.Types, Gp.Layout, Gp.Style, Gp.Dom, Gp.Text;

type
  TGpRenderItemKind = (gpRenderBoxRect, gpRenderBackground, gpRenderBorder,
    gpRenderClip,      // 37.g: clip rect of an overflow-clipping box (painters may ignore staged)
    gpRenderSvgShape,  // 37.j: SVG shape with Rect=bounds, Points=paint points
    gpRenderText,      // 39.b: Rect=placed fragment, Text/Glyphs/Advances=shaped run
    gpRenderImage);    // 39.c: Rect=content rect, ImageBytes=data: payload ('' bytes for non-data src)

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
    DecorationLines: TArray<string>; // 'underline' | 'overline' | 'line-through'
    DecorationColor: string;         // currentColor-resolved ('' = none)
    DecorationStyle: string;         // solid|double|dotted|dashed|wavy
    DecorationThicknessPx: Double;   // 0 = painter default (1px staged)
    UnderlineOffsetPx: Double;       // resolved from text-underline-offset
    // 39.c image (gpRenderImage only)
    ImageBytes: TBytes;   // decoded data: payload; nil for non-data: src
    Src: string;
    ObjectFit: string;    // computed object-fit (painters stage 'fill')
    class function CreateBoxRect(const ABoxKind: TGpBoxKind; const ARect: TGpLayoutRect;
      const ATag: string): TGpRenderItem; static;
    class function CreateBackground(const ABoxKind: TGpBoxKind; const ARect: TGpLayoutRect;
      const ATag, AColor: string): TGpRenderItem; static;
    class function CreateBorder(const ABoxKind: TGpBoxKind; const ARect: TGpLayoutRect;
      const ATag, AColor: string; const AWidths: TArray<Double>;
      const AColors, AStyles: TArray<string>): TGpRenderItem; static;
    class function CreateClip(const ARect: TGpLayoutRect): TGpRenderItem; static;
    class function CreateSvgShape(const ARect: TGpLayoutRect; const ATag, AFill, AStroke: string;
      const APoints: TArray<TGpPointF>): TGpRenderItem; static;
    class function CreateText(const ARect: TGpLayoutRect; const AText, AColor: string;
      const AFontSizePx: Double; const AFontFamily: string; const AFontWeight: Integer;
      const AFontStyle, AFaceFamily: string; const AGlyphs: TArray<Word>;
      const AAdvances: TArray<Double>; const ADecorationLines: TArray<string>;
      const ADecorationColor, ADecorationStyle: string;
      const ADecorationThicknessPx, AUnderlineOffsetPx: Double): TGpRenderItem; static;
    class function CreateImage(const ARect: TGpLayoutRect; const ASrc: string;
      const ABytes: TBytes; const AObjectFit: string): TGpRenderItem; static;
  end;

  TGpDisplayList = record
  private
    FItems: TArray<TGpRenderItem>;
  public
    function Count: Integer; inline;
    function Item(Index: Integer): TGpRenderItem; inline;
    function Items: TArray<TGpRenderItem>; inline;
  end;

  TGpRender = record
  public
    // flatten box tree (pre-order) into display list; skip gpBoxNone; no paint
    class function BuildDisplayList(const ABox: TGpBox): TGpDisplayList; static;
    class function CollectRects(const ABox: TGpBox): TArray<TGpLayoutRect>; static;
  end;

implementation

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
end;

class function TGpRenderItem.CreateClip(const ARect: TGpLayoutRect): TGpRenderItem;
begin
  Result.Kind := gpRenderClip;
  Result.BoxKind := gpBoxBlock;
  Result.Rect := ARect;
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
end;

class function TGpRenderItem.CreateSvgShape(const ARect: TGpLayoutRect; const ATag, AFill, AStroke: string;
  const APoints: TArray<TGpPointF>): TGpRenderItem;
begin
  Result.Kind := gpRenderSvgShape;
  Result.BoxKind := gpBoxSvgShape;
  Result.Rect := ARect;
  Result.Tag := ATag;
  Result.Color := AFill;
  Result.StrokeColor := AStroke;
  Result.Points := APoints;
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
end;

class function TGpRenderItem.CreateText(const ARect: TGpLayoutRect; const AText, AColor: string;
  const AFontSizePx: Double; const AFontFamily: string; const AFontWeight: Integer;
  const AFontStyle, AFaceFamily: string; const AGlyphs: TArray<Word>;
  const AAdvances: TArray<Double>; const ADecorationLines: TArray<string>;
  const ADecorationColor, ADecorationStyle: string;
  const ADecorationThicknessPx, AUnderlineOffsetPx: Double): TGpRenderItem;
begin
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
  if Result <= 0 then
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

procedure AppendTextItems(var AOut: TArray<TGpRenderItem>; const ABox: TGpBox);
var
  I: Integer;
  Frag: TGpTextFragment;
  ColorVal, Family, Face: string;
  FontSize: Double;
  Glyphs: TArray<Word>;
  Advances: TArray<Double>;
  DecoColor, DecoStyle: string;
  FStyle: string;
begin
  ColorVal := ResolveCurrentColor(ABox.Style);
  FontSize := FontSizePxOf(ABox.Style);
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
  if ABox.TextFragmentCount > 0 then
  begin
    for I := 0 to ABox.TextFragmentCount - 1 do
    begin
      Frag := ABox.TextFragment(I);
      ShapeFragmentGlyphs(ABox, Frag.Text, Face, Glyphs, Advances);
      AppendItem(AOut, TGpRenderItem.CreateText(Frag.Rect, Frag.Text, ColorVal, FontSize,
        Family, FontWeightOf(ABox.Style), FStyle, Face, Glyphs, Advances,
        DecorationLinesOf(ABox.Style), DecoColor, DecoStyle,
        LengthOrPctPx(ABox.Style, 'text-decoration-thickness', FontSize, 0),
        LengthOrPctPx(ABox.Style, 'text-underline-offset', FontSize, FontSize * 0.15)));
    end;
  end
  else if (ABox.Text <> '') and (ABox.Rect.Width > 0) and (ABox.Rect.Height > 0) then
  begin
    // marker/text box that never went through the IFC: single item fallback
    ShapeFragmentGlyphs(ABox, ABox.Text, Face, Glyphs, Advances);
    AppendItem(AOut, TGpRenderItem.CreateText(ABox.Rect, ABox.Text, ColorVal, FontSize,
      Family, FontWeightOf(ABox.Style), FStyle, Face, Glyphs, Advances,
      DecorationLinesOf(ABox.Style), DecoColor, DecoStyle,
      LengthOrPctPx(ABox.Style, 'text-decoration-thickness', FontSize, 0),
      LengthOrPctPx(ABox.Style, 'text-underline-offset', FontSize, FontSize * 0.15)));
  end;
end;

function DecodeBase64BytesLocal(const S: string): TBytes;
var
  Acc, NBits, I, V: Integer;
  Ch: Char;
begin
  Result := nil;
  Acc := 0;
  NBits := 0;
  for I := 1 to Length(S) do
  begin
    Ch := S[I];
    if Ch = '=' then
      Break;
    V := -1;
    if (Ch >= 'A') and (Ch <= 'Z') then
      V := Ord(Ch) - Ord('A')
    else if (Ch >= 'a') and (Ch <= 'z') then
      V := Ord(Ch) - Ord('a') + 26
    else if (Ch >= '0') and (Ch <= '9') then
      V := Ord(Ch) - Ord('0') + 52
    else if Ch = '+' then
      V := 62
    else if Ch = '/' then
      V := 63;
    if V < 0 then
      Continue;
    Acc := (Acc shl 6) or V;
    Inc(NBits, 6);
    if NBits >= 8 then
    begin
      Dec(NBits, 8);
      SetLength(Result, Length(Result) + 1);
      Result[High(Result)] := Byte((Acc shr NBits) and $FF);
    end;
  end;
end;

// 39.c: data: payload bytes for an <img> src (nil for staged-out sources:
// non-base64 data:, file:, http(s): — loader resolution is a later step)
function ImageBytesOf(const ABox: TGpBox): TBytes;
var
  Src, Low: string;
  CommaPos: Integer;
begin
  Result := nil;
  if (ABox.Element = nil) or (not ABox.Element.GetAttribute('src', Src)) then
    Exit;
  Low := AsciiLowerLocal(Trim(Src));
  if Copy(Low, 1, 5) <> 'data:' then
    Exit;
  CommaPos := Pos(',', Src);
  if CommaPos = 0 then
    Exit;
  if Pos(';base64', AsciiLowerLocal(Copy(Src, 1, CommaPos))) = 0 then
    Exit;
  Result := DecodeBase64BytesLocal(Copy(Src, CommaPos + 1, MaxInt));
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

function StackGroupAndZ(const ABox: TGpBox; out AZ: Integer): Integer;
// 37.f staged stacking: negative z (positioned) < normal flow <
// positioned auto/zero < positive z. z-index on non-positioned boxes
// is ignored except flex/grid items (staged: treated by position only,
// plus flex/grid parents make children z-ordered — approximated by
// always honoring z for children of flex/grid containers via AZ sign).
var
  P, ZV: string;
  Code: Integer;
  N: Double;
  IsPositioned: Boolean;
begin
  P := AsciiLowerLocal(Trim(ABox.Style.GetPropertyValue('position')));
  IsPositioned := (P = 'relative') or (P = 'absolute') or (P = 'fixed') or (P = 'sticky');
  ZV := Trim(ABox.Style.GetPropertyValue('z-index'));
  AZ := 0;
  if (ZV = '') or SameText(ZV, 'auto') then
  begin
    if IsPositioned then
      Result := 2
    else
      Result := 1;
    Exit;
  end;
  Val(ZV, N, Code);
  if Code <> 0 then
  begin
    if IsPositioned then
      Result := 2
    else
      Result := 1;
    Exit;
  end;
  AZ := Trunc(N);
  if (not IsPositioned) and ((ABox.ParentBox = nil) or
    ((ABox.ParentBox.Kind <> gpBoxFlex) and (ABox.ParentBox.Kind <> gpBoxGrid))) then
  begin
    Result := 1;
    AZ := 0;
    Exit;
  end;
  if AZ < 0 then
    Result := 0
  else if AZ > 0 then
    Result := 3
  else
    Result := 2;
end;

function OverflowClips(const ABox: TGpBox): Boolean;
var
  V: string;
begin
  V := AsciiLowerLocal(Trim(ABox.Style.GetPropertyValue('overflow')));
  Result := (V = 'hidden') or (V = 'scroll') or (V = 'auto') or (V = 'clip');
  if Result then
    Exit;
  V := AsciiLowerLocal(Trim(ABox.Style.GetPropertyValue('overflow-x')));
  Result := (V = 'hidden') or (V = 'scroll') or (V = 'auto') or (V = 'clip');
  if Result then
    Exit;
  V := AsciiLowerLocal(Trim(ABox.Style.GetPropertyValue('overflow-y')));
  Result := (V = 'hidden') or (V = 'scroll') or (V = 'auto') or (V = 'clip');
end;

function PaddingRectOf(const ABox: TGpBox): TGpLayoutRect;
var
  BL, BR, BT, BB, PW: Double;
  R: TGpLayoutRect;
begin
  R := ABox.Rect;
  BL := BorderSideWidth(ABox.Style, 'left');
  BR := BorderSideWidth(ABox.Style, 'right');
  BT := BorderSideWidth(ABox.Style, 'top');
  BB := BorderSideWidth(ABox.Style, 'bottom');
  PW := R.Width;
  if AsciiLowerLocal(Trim(ABox.Style.GetPropertyValue('box-sizing'))) = 'border-box' then
    PW := PW - BL - BR;
  if PW < 0 then
    PW := 0;
  Result := TGpLayoutRect.Create(R.Left + BL, R.Top + BT, PW, R.Height - BT - BB);
end;

function SvgPaintValue(const ABox: TGpBox; const AProp: string): string;
// style property wins over the presentation attribute (37.j staged)
begin
  Result := Trim(ABox.Style.GetPropertyValue(AProp));
  if Result <> '' then
    Exit;
  if ABox.Element <> nil then
    ABox.Element.GetAttribute(AProp, Result);
  Result := Trim(Result);
end;

function ResolveGradientFill(const ABox: TGpBox; const AFill: string): string;
// url(#id) -> 'grad:<first-stop>:<last-stop>' (37.j staged protocol
// between Gp.Render and the software painter)
var
  Doc: TGpDocument;
  GradEl, El: TGpElement;
  Id, Prefix: string;
  Stops: TArray<string>;
  I: Integer;
  StopColor: string;
begin
  Result := AFill;
  Prefix := 'url(#';
  if Copy(AsciiLowerLocal(AFill), 1, Length(Prefix)) <> Prefix then
    Exit;
  if (ABox.Element = nil) or (ABox.Element.OwnerDocument = nil) then
    Exit;
  Id := Trim(Copy(AFill, Length(Prefix) + 1, MaxInt));
  if (Length(Id) > 0) and (Id[Length(Id)] = ')') then
    Id := Trim(Copy(Id, 1, Length(Id) - 1));
  Doc := ABox.Element.OwnerDocument;
  GradEl := Doc.GetElementById(Id);
  if GradEl = nil then
    Exit;
  Stops := nil;
  for I := 0 to GradEl.ChildCount - 1 do
  begin
    if GradEl.Child[I].Kind <> gpNodeElement then
      Continue;
    El := TGpElement(GradEl.Child[I]);
    if not SameText(El.LocalName, 'stop') then
      Continue;
    StopColor := Trim(El.GetAttributeOrDefault('stop-color', ''));
    if StopColor = '' then
      StopColor := Trim(El.GetAttributeOrDefault('style', ''));
    SetLength(Stops, Length(Stops) + 1);
    Stops[High(Stops)] := StopColor;
  end;
  if Length(Stops) >= 2 then
    Result := 'grad:' + Stops[0] + ':' + Stops[High(Stops)]
  else if Length(Stops) = 1 then
    Result := 'grad:' + Stops[0] + ':' + Stops[0];
end;

function IsSvgShapeTag(const ATag: string): Boolean;
begin
  Result := (ATag = 'rect') or (ATag = 'circle') or (ATag = 'ellipse') or (ATag = 'line') or
    (ATag = 'polyline') or (ATag = 'polygon') or (ATag = 'path');
end;

procedure CollectBox(const ABox: TGpBox; var AOut: TArray<TGpRenderItem>);
var
  I, J: Integer;
  Tag, Bg, Fill, Stroke: string;
  Order: TArray<TGpBox>;
  GroupA, GroupB, ZA, ZB: Integer;
  TmpBox: TGpBox;
begin
  if ABox.Kind = gpBoxNone then Exit;
  // 39.b: inline text and markers paint as glyph-run text items
  // (per-fragment when the IFC placed atoms, else one fallback item).
  if (ABox.Kind = gpBoxInlineText) or (ABox.Kind = gpBoxMarker) then
  begin
    AppendTextItems(AOut, ABox);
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
  if (ABox.Kind = gpBoxSvgShape) and IsSvgShapeTag(Tag) then
  begin
    Fill := SvgPaintValue(ABox, 'fill');
    if Fill = '' then
      Fill := 'black';
    Fill := ResolveGradientFill(ABox, Fill);
    Stroke := SvgPaintValue(ABox, 'stroke');
    AppendItem(AOut, TGpRenderItem.CreateSvgShape(ABox.Rect, Tag, Fill, Stroke, ABox.SvgPoints));
    Exit; // shapes have no painted children (staged)
  end;
  AppendItem(AOut, TGpRenderItem.CreateBoxRect(ABox.Kind, ABox.Rect, Tag));
  // background-color: emit gpRenderBackground when set (not transparent/empty); staged, no paint order beyond
  if (ABox.Style.HasProperty('background-color')) then
  begin
    Bg := Trim(ABox.Style.GetPropertyValue('background-color'));
    if (Bg <> '') and (AsciiLowerLocal(Bg) <> 'transparent') then
      AppendItem(AOut, TGpRenderItem.CreateBackground(ABox.Kind, ABox.Rect, Tag, Bg));
  end;
  // 39.a border: emit gpRenderBorder with per-side widths/colors/styles
  // (top,right,bottom,left; currentColor resolved; Color = left color)
  if AnyBorder(ABox.Style) then
  begin
    var Widths: TArray<Double>;
    var Colors: TArray<string>;
    var Styles: TArray<string>;
    SetLength(Widths, 4);
    SetLength(Colors, 4);
    SetLength(Styles, 4);
    Widths[0] := BorderSideWidth(ABox.Style, 'top');
    Widths[1] := BorderSideWidth(ABox.Style, 'right');
    Widths[2] := BorderSideWidth(ABox.Style, 'bottom');
    Widths[3] := BorderSideWidth(ABox.Style, 'left');
    Colors[0] := BorderSideColor(ABox.Style, 'top');
    Colors[1] := BorderSideColor(ABox.Style, 'right');
    Colors[2] := BorderSideColor(ABox.Style, 'bottom');
    Colors[3] := BorderSideColor(ABox.Style, 'left');
    Styles[0] := BorderSideStyle(ABox.Style, 'top');
    Styles[1] := BorderSideStyle(ABox.Style, 'right');
    Styles[2] := BorderSideStyle(ABox.Style, 'bottom');
    Styles[3] := BorderSideStyle(ABox.Style, 'left');
    AppendItem(AOut, TGpRenderItem.CreateBorder(ABox.Kind, ABox.Rect, Tag, Colors[3], Widths, Colors, Styles));
  end;
  // 39.c image: <img> replaced boxes paint their content rect
  if (ABox.Kind = gpBoxReplaced) and (Tag = 'img') then
  begin
    var ImgSrc: string := '';
    if ABox.Element <> nil then
      ABox.Element.GetAttribute('src', ImgSrc);
    var Fit := AsciiLowerLocal(Trim(ABox.Style.GetPropertyValue('object-fit')));
    if Fit = '' then
      Fit := 'fill';
    AppendItem(AOut, TGpRenderItem.CreateImage(ContentRectOf(ABox), Trim(ImgSrc),
      ImageBytesOf(ABox), Fit));
  end;
  // 37.g: overflow clipping recorded before descendants (staged: both axes)
  if OverflowClips(ABox) then
    AppendItem(AOut, TGpRenderItem.CreateClip(PaddingRectOf(ABox)));
  // 37.f stacking order among children (stable): neg-z, normal, auto/0, pos-z
  SetLength(Order, ABox.ChildCount);
  for I := 0 to ABox.ChildCount - 1 do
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
    CollectBox(Order[I], AOut);
end;

class function TGpRender.BuildDisplayList(const ABox: TGpBox): TGpDisplayList;
begin
  Result.FItems := nil;
  CollectBox(ABox, Result.FItems);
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

end.


