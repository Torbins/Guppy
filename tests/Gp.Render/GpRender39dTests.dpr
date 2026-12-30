{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpRender39dTests;

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

{ 39.a/39.b/39.c paint tests: borders, text (WinGDI glyphs + decorations)
  and images (core PNG decoder + IGpImageSink routing) in TGpRendererSoft. }

uses
  System.SysUtils,
  System.Classes,
  Vcl.Imaging.pngimage,
  Gp.Svg.Raster in '..\..\src\Gp.RendererSoft\Gp.Svg.Raster.pas',
  Gp.Svg.FilterRaster in '..\..\src\Gp.RendererSoft\Gp.Svg.FilterRaster.pas',
  Gp.Svg.EffectRaster in '..\..\src\Gp.RendererSoft\Gp.Svg.EffectRaster.pas',
  Gp.RendererSoft in '..\..\src\Gp.RendererSoft\Gp.RendererSoft.pas',
  Gp.Color in '..\..\src\Gp.Base\Gp.Color.pas',
  Gp.PngImage in '..\..\src\Gp.RendererSoft\Gp.PngImage.pas',
  Gp.PngImage.Vcl in '..\..\src\Gp.RendererSoft\Gp.PngImage.Vcl.pas',
  Gp.Svg.Paint in '..\..\src\Gp.Render\Gp.Svg.Paint.pas',
  Gp.Svg.Filter in '..\..\src\Gp.Render\Gp.Svg.Filter.pas',
  Gp.Render in '..\..\src\Gp.Render\Gp.Render.pas',
  Gp.Svg.Geometry in '..\..\src\Gp.Layout\Gp.Svg.Geometry.pas',
  Gp.Svg.BoxGeometry in '..\..\src\Gp.Layout\Gp.Svg.BoxGeometry.pas',
  Gp.Svg.Text in '..\..\src\Gp.Layout\Gp.Svg.Text.pas',
  Gp.Svg.Layout in '..\..\src\Gp.Layout\Gp.Svg.Layout.pas',
  Gp.Svg.Clip in '..\..\src\Gp.Layout\Gp.Svg.Clip.pas',
  Gp.Layout in '..\..\src\Gp.Layout\Gp.Layout.pas',
  Gp.Text in '..\..\src\Gp.Text\Gp.Text.pas',
  Gp.Style in '..\..\src\Gp.Style\Gp.Style.pas',
  Gp.Css in '..\..\src\Gp.Css\Gp.Css.pas',
  Gp.Cssom in '..\..\src\Gp.Css\Gp.Cssom.pas',
  Gp.CssTypedOM in '..\..\src\Gp.Css\Gp.CssTypedOM.pas',
  Gp.Task in '..\..\src\Gp.Base\Gp.Task.pas',
  Gp.Dom in '..\..\src\Gp.Dom\Gp.Dom.pas',
  Gp.Geometry in '..\..\src\Gp.Layout\Gp.Geometry.pas',
  Gp.Dom.Markup in '..\..\src\Gp.Dom\Gp.Dom.Markup.pas',
  Gp.Dom.HtmlElements in '..\..\src\Gp.Dom\Gp.Dom.HtmlElements.pas',
  Gp.EventLoop in '..\..\src\Gp.Base\Gp.EventLoop.pas',
  Gp.Events in '..\..\src\Gp.Events\Gp.Events.pas',
  Gp.Html.TreeBuilder in '..\..\src\Gp.Html\Gp.Html.TreeBuilder.pas',
  Gp.Html.Tokenizer in '..\..\src\Gp.Html\Gp.Html.Tokenizer.pas',
  Gp.Collections in '..\..\src\Gp.Base\Gp.Collections.pas',
  Gp.Html.Entities in '..\..\src\Gp.Html\Gp.Html.Entities.pas',
  Gp.Utf16 in '..\..\src\Gp.Base\Gp.Utf16.pas',
  Gp.Base in '..\..\src\Gp.Base\Gp.Base.pas',
  Gp.Types in '..\..\src\Gp.Base\Gp.Types.pas',
  Gp.TextEncoding in '..\..\src\Gp.Base\Gp.TextEncoding.pas',
  Gp.Idna in '..\..\src\Gp.Base\Gp.Idna.pas',
  Gp.IdnaTables in '..\..\src\Gp.Base\Gp.IdnaTables.pas',
  Gp.Punycode in '..\..\src\Gp.Base\Gp.Punycode.pas',
  Gp.Unicode in '..\..\src\Gp.Base\Gp.Unicode.pas',
  Gp.UnicodeTables in '..\..\src\Gp.Base\Gp.UnicodeTables.pas',
  Gp.Url in '..\..\src\Gp.Url\Gp.Url.pas',
  Gp.Utf8 in '..\..\src\Gp.Base\Gp.Utf8.pas';

type
  TFakeImageSink = class(TInterfacedObject, IGpImageSink)
  public
    function DecodeImage(const ABytes: TBytes; out AWidth, AHeight: Integer;
      out APixels: TArray<TGpRgba>): Boolean;
  end;

function TFakeImageSink.DecodeImage(const ABytes: TBytes; out AWidth, AHeight: Integer;
  out APixels: TArray<TGpRgba>): Boolean;
begin
  // 1x1 half-transparent green regardless of the (staged JPEG) bytes
  AWidth := 1;
  AHeight := 1;
  SetLength(APixels, 1);
  APixels[0] := TGpRgba.Create(0, 255, 0, 128);
  Result := Length(ABytes) > 0;
end;

procedure Check(Condition: Boolean; const Name: string);
begin
  if not Condition then begin Writeln('FAIL ', Name); Halt(1); end;
end;

function RenderHtml(const AHtml, ACss: string; const AW, AH: Integer): TGpCanvas;
var
  Doc: TGpDocument;
  Sheet: TGpCssStyleSheet;
  Sheets: TArray<TGpCssStyleSheet>;
  Styled: TGpStyledTree;
  Box: TGpBox;
begin
  Doc := TGpDocument.Parse(AHtml);
  Sheet := TGpCss.ParseStyleSheet('html { margin: 0; padding: 0; } body { margin: 0; padding: 0; } ' + ACss);
  Sheets := TGpLayout.WithUA(TArray<TGpCssStyleSheet>.Create(Sheet));
  Box := nil;
  try
    Styled := TGpStyledTree.BuildDefault(Doc.DocumentElement, Sheets);
    try
      Box := TGpBox.BuildFrom(Styled);
    finally
      Styled.Free;
    end;
    TGpLayout.LayoutBlock(Box, AW, 0, 0);
    Result := TGpRendererSoft.Render(TGpRender.BuildDisplayList(Box), AW, AH, TGpRgba.Create(255, 255, 255));
  finally
    Box.Free;
    Sheet.Free;
    Doc.Free;
  end;
end;

function Base64Encode(const ABytes: TBytes): string;
const
  Alphabet = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/';
var
  I, V: Integer;
begin
  Result := '';
  I := 0;
  while I + 3 <= Length(ABytes) do
  begin
    V := (Integer(ABytes[I]) shl 16) or (Integer(ABytes[I + 1]) shl 8) or Integer(ABytes[I + 2]);
    Result := Result + Alphabet[(V shr 18) and 63 + 1] + Alphabet[(V shr 12) and 63 + 1] +
      Alphabet[(V shr 6) and 63 + 1] + Alphabet[V and 63 + 1];
    I := I + 3;
  end;
  if I + 2 = Length(ABytes) then
  begin
    V := (Integer(ABytes[I]) shl 16) or (Integer(ABytes[I + 1]) shl 8);
    Result := Result + Alphabet[(V shr 18) and 63 + 1] + Alphabet[(V shr 12) and 63 + 1] +
      Alphabet[(V shr 6) and 63 + 1] + '=';
  end
  else if I + 1 = Length(ABytes) then
  begin
    V := Integer(ABytes[I]) shl 16;
    Result := Result + Alphabet[(V shr 18) and 63 + 1] + Alphabet[(V shr 12) and 63 + 1] + '==';
  end;
end;

function MakePng22Bytes: TBytes;
var
  Png: TGpPngImage;
  Raw: RawByteString;
begin
  Png := TGpPngImage.CreateRgb8(2, 2);
  try
    Png.SetPixelRgb(0, 0, 255, 0, 0);
    Png.SetPixelRgb(1, 0, 0, 255, 0);
    Png.SetPixelRgb(0, 1, 0, 0, 255);
    Png.SetPixelRgb(1, 1, 255, 255, 255);
    Raw := Png.SaveToRawByteString;
    SetLength(Result, Length(Raw));
    if Length(Raw) > 0 then
      Move(Raw[1], Result[0], Length(Raw));
  finally
    Png.Free;
  end;
end;

// bounding box of pixels matching AKind (0=red, 1=blue, 3=non-white);
// false when none match. Paint tests stay position-agnostic (staged
// root offsets from html/body margins are not pixel contracts).
function ColorBBox(const ACanvas: TGpCanvas; const AW, AH, AKind: Integer;
  out AMinX, AMinY, AMaxX, AMaxY: Integer): Boolean;
var
  X, Y: Integer;
  Px: TGpRgba;
  Hit: Boolean;
begin
  Result := False;
  AMinX := AW; AMinY := AH; AMaxX := -1; AMaxY := -1;
  for Y := 0 to AH - 1 do
    for X := 0 to AW - 1 do
    begin
      Px := ACanvas.Pixel(X, Y);
      case AKind of
        0: Hit := (Px.R > 200) and (Px.G < 80) and (Px.B < 80);
        1: Hit := (Px.B > 200) and (Px.R < 80) and (Px.G < 80);
      else
        Hit := (Px.R < 250) or (Px.G < 250) or (Px.B < 250);
      end;
      if Hit then
      begin
        Result := True;
        if X < AMinX then AMinX := X;
        if Y < AMinY then AMinY := Y;
        if X > AMaxX then AMaxX := X;
        if Y > AMaxY then AMaxY := Y;
      end;
    end;
end;

function CountDark(const ACanvas: TGpCanvas; const AW, AH: Integer): Integer;
var
  X, Y: Integer;
  Px: TGpRgba;
begin
  Result := 0;
  for Y := 0 to AH - 1 do
    for X := 0 to AW - 1 do
    begin
      Px := ACanvas.Pixel(X, Y);
      if (Px.R < 128) and (Px.G < 128) and (Px.B < 128) then
        Inc(Result);
    end;
end;

function CountColor(const ACanvas: TGpCanvas; const AW, AH: Integer;
  const AR, AG, AB, ATol: Integer): Integer;
var
  X, Y: Integer;
  Px: TGpRgba;
begin
  Result := 0;
  for Y := 0 to AH - 1 do
    for X := 0 to AW - 1 do
    begin
      Px := ACanvas.Pixel(X, Y);
      if (Abs(Integer(Px.R) - AR) <= ATol) and (Abs(Integer(Px.G) - AG) <= ATol) and
        (Abs(Integer(Px.B) - AB) <= ATol) then
        Inc(Result);
    end;
end;

var
  C: TGpCanvas;
  Px: TGpRgba;
  BX0, BY0, BX1, BY1: Integer;

begin
  ReportMemoryLeaksOnShutdown := True;

  // ---- 39.d border-radius cuts background corners ----
  C := RenderHtml(
    '<div id="root"><div class="a"></div></div>',
    '#root { margin: 0; padding: 0; } .a { width: 40px; height: 40px; margin: 0; padding: 0; background-color: red; border-radius: 20px; }',
    60, 60);
  Check((C.Pixel(30, 30).R > 200) and (C.Pixel(30, 30).G < 80), 'radius center red');
  var RedCount := CountColor(C, 60, 60, 255, 0, 0, 10);
  Check((RedCount > 800) and (RedCount < 1500), 'radius cuts corners (area < 1600)');

  // ---- 39.d box-shadow paints offset behind the box ----
  C := RenderHtml(
    '<div id="root"><div class="a"></div></div>',
    '#root { margin: 0; padding: 0; } .a { width: 30px; height: 30px; margin: 0; padding: 0; background-color: blue; box-shadow: 10px 10px 0 0 black; }',
    80, 80);
  Check(ColorBBox(C, 80, 80, 1, BX0, BY0, BX1, BY1), 'shadow test blue box present');
  Px := C.Pixel(BX1 + 5, (BY0 + BY1) div 2);
  Check((Px.R < 40) and (Px.G < 40) and (Px.B < 40), 'shadow visible right of box');

  // ---- 39.d opacity group blends over the clear color ----
  C := RenderHtml(
    '<div id="root"><div class="a"></div></div>',
    '#root { margin: 0; padding: 0; } .a { width: 40px; height: 40px; margin: 0; padding: 0; background-color: red; opacity: 0.5; }',
    60, 60);
  Check(ColorBBox(C, 60, 60, 3, BX0, BY0, BX1, BY1), 'opacity box present');
  Px := C.Pixel((BX0 + BX1) div 2, (BY0 + BY1) div 2);
  Check((Px.R > 240) and (Px.G > 100) and (Px.G < 160) and (Px.B > 100) and (Px.B < 160),
    'opacity 0.5 red over white is pink');

  // ---- 39.d transform translate moves the paint ----
  C := RenderHtml(
    '<div id="root"><div class="a"></div></div>',
    '#root { margin: 0; padding: 0; } .a { width: 40px; height: 20px; margin: 0; padding: 0; background-color: red; transform: translate(30px, 10px); }',
    100, 60);
  Check(ColorBBox(C, 100, 60, 0, BX0, BY0, BX1, BY1), 'translated red present');
  Check(BX0 >= 28, 'translate(30px) shifts paint right');

  // ---- 39.d transform rotate swaps the AABB ----
  C := RenderHtml(
    '<div id="root"><div class="a"></div></div>',
    '#root { margin: 0; padding: 0; } .a { width: 40px; height: 20px; margin: 10px; padding: 0; background-color: red; transform: rotate(90deg); }',
    100, 80);
  Check(CountColor(C, 100, 80, 255, 0, 0, 10) > 100, 'rotated red painted');
  Check(ColorBBox(C, 100, 80, 0, BX0, BY0, BX1, BY1), 'rotated red present');
  Check((BY1 - BY0) > (BX1 - BX0), 'rotate(90deg) swaps width/height');

  // ---- 39.d overflow clip contains descendants ----
  C := RenderHtml(
    '<div id="root"><div class="clip"><div class="in"></div></div></div>',
    '#root { margin: 0; padding: 0; } .clip { width: 40px; height: 20px; margin: 0; padding: 0; overflow: hidden; background-color: blue; } .in { width: 20px; height: 100px; margin: 0; padding: 0; background-color: red; }',
    60, 120);
  Check(ColorBBox(C, 60, 120, 1, BX0, BY0, BX1, BY1), 'clip container blue present');
  var ClipBottom := BY1;
  Check(ColorBBox(C, 60, 120, 0, BX0, BY0, BX1, BY1), 'clip inner red present');
  Check(BY1 <= ClipBottom + 1, 'red clipped to container height');

  C := RenderHtml('<div class="clip"><div class="child"></div></div>',
    '.clip { width: 20px; height: 15px; overflow: clip visible; }' +
    '.child { width: 40px; height: 40px; background: red; }', 60, 60);
  Check(ColorBBox(C, 60, 60, 0, BX0, BY0, BX1, BY1), '37g one-axis clip paints descendant');
  Check((BX1 = 19) and (BY1 = 39), '37g paint clips horizontally and leaves vertical overflow visible');

  // ---- 39.d stacking: positive z wins the overlap ----
  C := RenderHtml(
    '<div id="root"><div class="rel"><div class="lo"></div><div class="hi"></div></div></div>',
    '#root { margin: 0; padding: 0; } .rel { position: relative; width: 60px; height: 60px; margin: 0; padding: 0; }' +
    '.lo { position: absolute; left: 0; top: 0; width: 30px; height: 30px; background-color: blue; z-index: -1; }' +
    '.hi { position: absolute; left: 10px; top: 10px; width: 30px; height: 30px; background-color: red; z-index: 2; }',
    80, 80);
  Check(ColorBBox(C, 80, 80, 1, BX0, BY0, BX1, BY1), 'stacking blue present');
  Px := C.Pixel(BX0 + 15, BY0 + 15);
  Check((Px.R > 200) and (Px.G < 80), 'positive z paints over overlap');

  // ---- 39.e selection highlight over the selected word ----
  begin
    var SDoc := TGpDocument.Parse('<div id="root"><p>Hello World</p></div>');
    var SSheet := TGpCss.ParseStyleSheet(
      'html { margin: 0; padding: 0; } body { margin: 0; padding: 0; } #root { margin: 0; padding: 0; } p { margin: 0; font-size: 20px; color: black; }');
    var SSheets := TGpLayout.WithUA(TArray<TGpCssStyleSheet>.Create(SSheet));
    var PEl := SDoc.QuerySelector('p');
    var TextNode := TGpNode(PEl.Child[0]);
    SDoc.GetSelection.SetBaseAndExtent(TextNode, 0, TextNode, 5);
    var SStyled := TGpStyledTree.BuildDefault(SDoc.DocumentElement, SSheets);
    var SBox := TGpBox.BuildFrom(SStyled);
    SStyled.Free;
    TGpLayout.LayoutBlock(SBox, 120, 0, 0);
    var SDL := TGpRender.BuildDisplayList(SBox);
    var FoundSel := False;
    var FoundTxt := False;
    for var SI := 0 to SDL.Count - 1 do
    begin
      if SDL.Item(SI).Kind = gpRenderSelection then
      begin
        FoundSel := True;
        Check(SDL.Item(SI).Color = '#b3d7ff', 'selection highlight color');
        Check(SDL.Item(SI).Text = '', 'selection item carries no text');
      end;
      if SDL.Item(SI).Kind = gpRenderText then
        FoundTxt := True;
    end;
    Check(FoundTxt, 'selection case still has text items');
    Check(FoundSel, 'selection item emitted for selected word');
    C := TGpRendererSoft.Render(SDL, 120, 40, TGpRgba.Create(255, 255, 255));
    Check(CountColor(C, 120, 40, 179, 215, 255, 4) > 20, 'selection highlight painted');
    Check(CountDark(C, 120, 40) > 10, 'selected text still painted');
    SBox.Free;
    SSheet.Free;
    SDoc.Free;
  end;

  // ---- 39.e caret in a focused input ----
  begin
    var CDoc := TGpDocument.Parse('<div id="root"><input id="in" value="abc"></div>');
    var CSheet := TGpCss.ParseStyleSheet(
      'html { margin: 0; padding: 0; } body { margin: 0; padding: 0; } #root { margin: 0; padding: 0; } input { width: 100px; height: 20px; margin: 0; padding: 0; font-size: 16px; color: black; }');
    var CSheets := TGpLayout.WithUA(TArray<TGpCssStyleSheet>.Create(CSheet));
    var InEl := CDoc.QuerySelector('#in');
    InEl.SetAttribute('selectionstart', '3');
    InEl.SetAttribute('selectionend', '3');
    InEl.Focus;
    var CStyled := TGpStyledTree.BuildDefault(CDoc.DocumentElement, CSheets);
    var CBox := TGpBox.BuildFrom(CStyled);
    CStyled.Free;
    TGpLayout.LayoutBlock(CBox, 120, 0, 0);
    var CDL := TGpRender.BuildDisplayList(CBox);
    var FoundCaret := False;
    var CaretRect: TGpLayoutRect;
    for var CI := 0 to CDL.Count - 1 do
      if CDL.Item(CI).Kind = gpRenderCaret then
      begin
        FoundCaret := True;
        CaretRect := CDL.Item(CI).Rect;
      end;
    Check(FoundCaret, 'caret item emitted for focused input');
    Check(CaretRect.Width <= 3, 'caret is narrow');
    C := TGpRendererSoft.Render(CDL, 120, 40, TGpRgba.Create(255, 255, 255));
    Px := C.Pixel(Round(CaretRect.Left), Round(CaretRect.Top) + 2);
    Check((Px.R < 80) and (Px.G < 80) and (Px.B < 80), 'caret painted dark at item rect');
    CBox.Free;
    CSheet.Free;
    CDoc.Free;
  end;

  // ---- 39.e scrollbar for an overflowing scroll container ----
  begin
    var BDoc := TGpDocument.Parse('<div id="root"><div class="sc"><div class="in"></div></div></div>');
    var BSheet := TGpCss.ParseStyleSheet(
      'html { margin: 0; padding: 0; } body { margin: 0; padding: 0; } #root { margin: 0; padding: 0; }' +
      '.sc { width: 60px; height: 20px; margin: 0; padding: 0; overflow-y: auto; background-color: white; }' +
      '.in { width: 40px; height: 100px; margin: 0; padding: 0; background-color: red; }');
    var BSheets := TGpLayout.WithUA(TArray<TGpCssStyleSheet>.Create(BSheet));
    var BStyled := TGpStyledTree.BuildDefault(BDoc.DocumentElement, BSheets);
    var BBox := TGpBox.BuildFrom(BStyled);
    BStyled.Free;
    TGpLayout.LayoutBlock(BBox, 120, 0, 0);
    var BDL := TGpRender.BuildDisplayList(BBox);
    var FoundBar := False;
    var BarRect, ThumbRect: TGpLayoutRect;
    for var BI := 0 to BDL.Count - 1 do
      if BDL.Item(BI).Kind = gpRenderScrollbar then
      begin
        FoundBar := True;
        BarRect := BDL.Item(BI).Rect;
        ThumbRect := BDL.Item(BI).ThumbRect;
        Check(BDL.Item(BI).Tag = 'v', 'vertical scrollbar');
      end;
    Check(FoundBar, 'scrollbar item emitted');
    Check(ThumbRect.Height < BarRect.Height, 'thumb smaller than track');
    C := TGpRendererSoft.Render(BDL, 120, 40, TGpRgba.Create(255, 255, 255));
    Px := C.Pixel(Round(ThumbRect.Left) + 2, Round(ThumbRect.Top) + 2);
    Check((Px.R > 120) and (Px.R < 200), 'scrollbar thumb painted gray');
    BBox.Free;
    BSheet.Free;
    BDoc.Free;
  end;

  C := RenderHtml(
    '<table><caption></caption><colgroup><col class="blue"><col class="yellow"></colgroup>' +
    '<tbody><tr><td></td><td></td></tr></tbody></table>',
    'table { width:80px; border:2px solid black; border-spacing:6px 3px; background:lime; }' +
    'caption { caption-side:bottom; height:10px; background:red; } td { height:20px; padding:0; }' +
    'col.blue { background:blue; } col.yellow { background:yellow; }', 100, 60);
  Px := C.Pixel(10, 10);
  Check((Px.R = 0) and (Px.G = 0) and (Px.B = 255), '37h HTML column background under transparent cell');
  Px := C.Pixel(47, 10);
  Check((Px.R = 255) and (Px.G = 255) and (Px.B = 0), '37h second HTML column background');
  Px := C.Pixel(40, 10);
  Check((Px.R = 0) and (Px.G = 255) and (Px.B = 0), '37h spacing shows the grid background');
  Px := C.Pixel(0, 34);
  Check((Px.R = 255) and (Px.G = 0) and (Px.B = 0), '37h bottom caption paints outside the grid border');

  Writeln('GpRender39dTests PASS');
end.

