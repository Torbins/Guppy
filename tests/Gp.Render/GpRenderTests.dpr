{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpRenderTests;

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

uses
  System.SysUtils,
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
  Gp.Types in '..\..\src\Gp.Base\Gp.Types.pas',
  Gp.Style in '..\..\src\Gp.Style\Gp.Style.pas',
  Gp.Css in '..\..\src\Gp.Css\Gp.Css.pas',
  Gp.Cssom in '..\..\src\Gp.Css\Gp.Cssom.pas',
  Gp.CssTypedOM in '..\..\src\Gp.Css\Gp.CssTypedOM.pas',
  Gp.Task in '..\..\src\Gp.Base\Gp.Task.pas',
  Gp.Color in '..\..\src\Gp.Base\Gp.Color.pas',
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
  Gp.TextEncoding in '..\..\src\Gp.Base\Gp.TextEncoding.pas',
  Gp.Idna in '..\..\src\Gp.Base\Gp.Idna.pas',
  Gp.IdnaTables in '..\..\src\Gp.Base\Gp.IdnaTables.pas',
  Gp.Punycode in '..\..\src\Gp.Base\Gp.Punycode.pas',
  Gp.Unicode in '..\..\src\Gp.Base\Gp.Unicode.pas',
  Gp.UnicodeTables in '..\..\src\Gp.Base\Gp.UnicodeTables.pas',
  Gp.Url in '..\..\src\Gp.Url\Gp.Url.pas',
  Gp.Utf8 in '..\..\src\Gp.Base\Gp.Utf8.pas';

procedure Check(Condition: Boolean; const Name: string);
begin
  if not Condition then begin Writeln('FAIL ', Name); Halt(1); end;
end;

var
  GBuiltBoxes: TArray<TGpBox>;

function BuildBoxTracked(const AElement: TGpElement; const ASheets: TArray<TGpCssStyleSheet>): TGpBox;
var
  Styled: TGpStyledTree;
  N: Integer;
begin
  Styled := TGpStyledTree.BuildDefault(AElement, ASheets);
  try
    Result := TGpBox.BuildFrom(Styled);
  finally
    Styled.Free;
  end;
  N := Length(GBuiltBoxes);
  SetLength(GBuiltBoxes, N + 1);
  GBuiltBoxes[N] := Result;
end;

var
  Doc: TGpDocument;
  Sheet: TGpCssStyleSheet;
  Sheets: TArray<TGpCssStyleSheet>;

begin
  ReportMemoryLeaksOnShutdown := True;
  Sheet := TGpCss.ParseStyleSheet(
    '#root { display: block; margin: 0; padding: 0; border: 0; width: 800px; }' +
    '.a { display: block; width: 100px; height: 50px; margin: 0; padding: 0; border: 0; }' +
    '.gone { display: none; }');
  Sheets := TArray<TGpCssStyleSheet>.Create(Sheet);
  Doc := TGpDocument.Parse('<div id="root"><div class="a">a</div><span class="gone">x</span><p>b</p></div>');
  try
    var Box := BuildBoxTracked(Doc.QuerySelector('#root'), Sheets);
    TGpLayout.LayoutBlock(Box, 800, 0, 0);

    var DL := TGpRender.BuildDisplayList(Box);
    // 39.b: root + .a + text 'a' + anonymous block wrapping inline <p> +
    // p + text 'b'; display:none pruned already by TGpBox
    Check(DL.Count = 6, 'display list count');
    Check(DL.Item(0).Kind = gpRenderBoxRect, 'item kind');
    Check(DL.Item(0).BoxKind = gpBoxBlock, 'root block');
    Check(DL.Item(0).Tag = 'div', 'root tag');
    // pre-order: root, then .a, its text, the anonymous wrapper, then p + text
    Check(DL.Item(1).Tag = 'div', 'child a tag');
    Check(DL.Item(1).BoxKind = gpBoxBlock, 'child a block');
    Check(Abs(DL.Item(1).Rect.Width - 100) < 0.01, 'child rect width');
    Check(DL.Item(2).Kind = gpRenderText, 'text a kind');
    Check(DL.Item(2).Text = 'a', 'text a content');
    Check(DL.Item(3).BoxKind = gpBoxAnonymousBlock, 'anonymous wrapper kind');
    Check(DL.Item(4).Tag = 'p', 'p tag');
    Check(DL.Item(5).Kind = gpRenderText, 'text b kind');
    Check(DL.Item(5).Text = 'b', 'text b content');
    // no display:none item
    Check(DL.Item(1).Tag <> 'span', 'no display:none');

    // CollectRects returns box rects only (text items excluded)
    var Rects := TGpRender.CollectRects(Box);
    Check(Length(Rects) = 4, 'collect rects count');
    Check(Abs(Rects[1].Width - 100) < 0.01, 'collect rect value');
    Check(Abs(Rects[1].Left - DL.Item(1).Rect.Left) < 0.01, 'collect rect matches item');

    // empty box -> empty display list
    var Empty := BuildBoxTracked(Doc.QuerySelector('#root'), nil);
    TGpLayout.LayoutBlock(Empty, 800, 0, 0);
    Check(TGpRender.BuildDisplayList(Empty).Count >= 1, 'nonempty root');
  finally
    Sheet.Free; Doc.Free;
  end;

  // ---- gpRenderBackground: background-color emission (not transparent); CollectRects unaffected ----
  Sheet := TGpCss.ParseStyleSheet(
    '#root { display: block; margin: 0; padding: 0; border: 0; width: 800px; background-color: white; }' +
    '.a { display: block; width: 100px; height: 50px; margin: 0; padding: 0; border: 0; background-color: red; }' +
    '.b { display: block; width: 50px; height: 50px; margin: 0; padding: 0; border: 0; background-color: transparent; }');
  Sheets := TArray<TGpCssStyleSheet>.Create(Sheet);
  Doc := TGpDocument.Parse('<div id="root"><div class="a">a</div><div class="b">b</div></div>');
  try
    var BgBox := BuildBoxTracked(Doc.QuerySelector('#root'), Sheets);
    TGpLayout.LayoutBlock(BgBox, 800, 0, 0);
    var BgDL := TGpRender.BuildDisplayList(BgBox);
    var FoundRed := False;
    var FoundWhite := False;
    var TransparentBg := False;
    var BgCount := 0;
    var I: Integer;
    for I := 0 to BgDL.Count - 1 do
    begin
      if BgDL.Item(I).Kind = gpRenderBackground then
      begin
        Inc(BgCount);
        if BgDL.Item(I).Color = 'red' then FoundRed := True;
        if BgDL.Item(I).Color = 'white' then FoundWhite := True;
        if (BgDL.Item(I).Tag = 'div') and (BgDL.Item(I).Color = 'transparent') then TransparentBg := True;
      end;
    end;
    Check(FoundRed, 'background-color red emitted');
    Check(FoundWhite, 'background-color white emitted'); // root
    Check(not TransparentBg, 'transparent background not emitted');
    Check(BgCount = 2, 'two backgrounds (root + red child)');
    // CollectRects still only box rects
    Check(Length(TGpRender.CollectRects(BgBox)) = 3, 'CollectRects excludes background items');
  finally Sheet.Free; Doc.Free; end;

  // ---- gpRenderBorder: border emission when any side style<>none + width>0; no paint ----
  Sheet := TGpCss.ParseStyleSheet(
    '#root { display: block; margin: 0; padding: 0; border: 0; width: 800px; }' +
    '.a { display: block; width: 100px; height: 50px; margin: 0; padding: 0; border: 2px solid red; }' +
    '.b { display: block; width: 50px; height: 50px; margin: 0; padding: 0; border: 0; }');
  Sheets := TArray<TGpCssStyleSheet>.Create(Sheet);
  Doc := TGpDocument.Parse('<div id="root"><div class="a">a</div><div class="b">b</div></div>');
  try
    var BdBox := BuildBoxTracked(Doc.QuerySelector('#root'), Sheets);
    TGpLayout.LayoutBlock(BdBox, 800, 0, 0);
    var BdDL := TGpRender.BuildDisplayList(BdBox);
    var FoundBorder := False;
    var BdCount := 0;
    var J: Integer;
    for J := 0 to BdDL.Count - 1 do
      if BdDL.Item(J).Kind = gpRenderBorder then
      begin
        Inc(BdCount);
        FoundBorder := True;
        Check(BdDL.Item(J).Color = 'red', 'border color red');
      end;
    Check(FoundBorder, 'gpRenderBorder emitted');
    Check(BdCount = 1, 'one border (2px solid red child only)');
    Check(Length(TGpRender.CollectRects(BdBox)) = 3, 'CollectRects excludes border items');
  finally Sheet.Free; Doc.Free; end;

  // ---- 39.a gpRenderBorder per-side widths/colors/styles + currentColor ----
  Sheet := TGpCss.ParseStyleSheet(
    '#root { display: block; margin: 0; padding: 0; border: 0; width: 800px; }' +
    '.a { display: block; width: 100px; height: 50px; margin: 0; padding: 0; color: purple;' +
    ' border-top: 2px solid red; border-left: 4px dashed blue;' +
    ' border-bottom: 3px dotted green; border-right: 5px solid; }' +
    '.b { display: block; width: 50px; height: 50px; margin: 0; padding: 0; border: 0;' +
    ' border-top: thin solid black; border-bottom: thick hidden red; }');
  Sheets := TArray<TGpCssStyleSheet>.Create(Sheet);
  Doc := TGpDocument.Parse('<div id="root"><div class="a"></div><div class="b"></div></div>');
  try
    var PsBox := BuildBoxTracked(Doc.QuerySelector('#root'), Sheets);
    TGpLayout.LayoutBlock(PsBox, 800, 0, 0);
    var PsDL := TGpRender.BuildDisplayList(PsBox);
    var FoundA, FoundB: Boolean;
    FoundA := False; FoundB := False;
    var K: Integer;
    for K := 0 to PsDL.Count - 1 do
      if PsDL.Item(K).Kind = gpRenderBorder then
      begin
        Check(Length(PsDL.Item(K).BorderWidths) = 4, 'border widths per side');
        Check(Length(PsDL.Item(K).BorderColors) = 4, 'border colors per side');
        Check(Length(PsDL.Item(K).BorderStyles) = 4, 'border styles per side');
        if PsDL.Item(K).BorderWidths[0] = 2 then
        begin
          FoundA := True;
          // top,right,bottom,left
          Check(Abs(PsDL.Item(K).BorderWidths[0] - 2) < 0.01, 'border top width 2');
          Check(Abs(PsDL.Item(K).BorderWidths[1] - 5) < 0.01, 'border right width 5');
          Check(Abs(PsDL.Item(K).BorderWidths[2] - 3) < 0.01, 'border bottom width 3');
          Check(Abs(PsDL.Item(K).BorderWidths[3] - 4) < 0.01, 'border left width 4');
          Check(PsDL.Item(K).BorderColors[0] = 'red', 'border top color red');
          Check(PsDL.Item(K).BorderColors[1] = 'purple', 'border right currentColor purple');
          Check(PsDL.Item(K).BorderColors[2] = 'green', 'border bottom color green');
          Check(PsDL.Item(K).BorderColors[3] = 'blue', 'border left color blue');
          Check(PsDL.Item(K).BorderStyles[0] = 'solid', 'border top style solid');
          Check(PsDL.Item(K).BorderStyles[1] = 'solid', 'border right style solid');
          Check(PsDL.Item(K).BorderStyles[2] = 'dotted', 'border bottom style dotted');
          Check(PsDL.Item(K).BorderStyles[3] = 'dashed', 'border left style dashed');
          Check(PsDL.Item(K).Color = 'blue', 'border Color is left color');
        end
        else
        begin
          FoundB := True;
          Check(Abs(PsDL.Item(K).BorderWidths[0] - 1) < 0.01, 'border thin = 1');
          Check(PsDL.Item(K).BorderWidths[1] = 0, 'border none side width 0');
          Check(PsDL.Item(K).BorderWidths[2] = 0, 'border hidden side width 0');
        end;
      end;
    Check(FoundA, 'per-side border item for .a');
    Check(FoundB, 'keyword/hidden border item for .b');
  finally Sheet.Free; Doc.Free; end;

  // ---- 39.b gpRenderText: shaping, color, font, decoration ----
  Sheet := TGpCss.ParseStyleSheet(
    '#root { display: block; margin: 0; padding: 0; border: 0; width: 800px; }' +
    'p { margin: 0; font-size: 20px; color: #123456; }' +
    '.u { text-decoration-line: underline; text-decoration-color: red; }');
  Sheets := TArray<TGpCssStyleSheet>.Create(Sheet);
  Doc := TGpDocument.Parse('<div id="root"><p>Hello <span class="u">World</span></p></div>');
  try
    var TxBox := BuildBoxTracked(Doc.QuerySelector('#root'), Sheets);
    TGpLayout.LayoutBlock(TxBox, 800, 0, 0);
    var TxDL := TGpRender.BuildDisplayList(TxBox);
    var FoundHello, FoundWorld: Boolean;
    FoundHello := False; FoundWorld := False;
    var M: Integer;
    for M := 0 to TxDL.Count - 1 do
      if TxDL.Item(M).Kind = gpRenderText then
      begin
        Check(Length(TxDL.Item(M).Glyphs) = Length(TxDL.Item(M).Text), 'glyph run per code unit');
        Check(Length(TxDL.Item(M).Advances) = Length(TxDL.Item(M).Text), 'advances per code unit');
        Check(Abs(TxDL.Item(M).FontSizePx - 20) < 0.01, 'text font-size 20px');
        Check(TxDL.Item(M).HasBaseline and (Abs(TxDL.Item(M).BaselineOffset - 18) < 0.01),
          'text display item keeps its layout baseline');
        Check(TxDL.Item(M).Color = '#123456', 'text color inherited');
        if TxDL.Item(M).Text = 'Hello' then
          FoundHello := True;
        if TxDL.Item(M).Text = 'World' then
        begin
          FoundWorld := True;
          Check(Length(TxDL.Item(M).DecorationLines) = 1, 'underline decoration present');
          Check(TxDL.Item(M).DecorationLines[0] = 'underline', 'underline line kind');
          Check(TxDL.Item(M).DecorationColor = 'red', 'decoration color red');
        end;
      end;
    Check(FoundHello, 'text fragment Hello');
    Check(FoundWorld, 'text fragment World');
  finally Sheet.Free; Doc.Free; end;

  Sheet := TGpCss.ParseStyleSheet(
    '#root { width: 25px; font-size: 20px; }' +
    'span { background-color: red; border: 1px solid blue; }');
  Sheets := TArray<TGpCssStyleSheet>.Create(Sheet);
  Doc := TGpDocument.Parse('<div id="root"><span>aa bb</span></div>');
  try
    var Box := BuildBoxTracked(Doc.QuerySelector('#root'), Sheets);
    TGpLayout.LayoutBlock(Box, 800, 0, 0);
    var List := TGpRender.BuildDisplayList(Box);
    var Backgrounds := 0;
    var Borders := 0;
    for var I := 0 to List.Count - 1 do
    begin
      var Item := List.Item(I);
      if Item.Tag <> 'span' then
        Continue;
      if Item.Kind = gpRenderBackground then
        Inc(Backgrounds)
      else if Item.Kind = gpRenderBorder then
      begin
        Check((Item.BorderWidths[0] = 1) and (Item.BorderWidths[2] = 1),
          'wrapped inline paints top and bottom borders on both lines');
        Check((Item.BorderWidths[3] = Ord(Borders = 0)) and (Item.BorderWidths[1] = Ord(Borders = 1)),
          'wrapped inline paints only the outer left and right edges');
        Inc(Borders);
      end;
    end;
    Check((Backgrounds = 2) and (Borders = 2), 'wrapped inline paints per line rather than its union bounds');
  finally
    Sheet.Free;
    Doc.Free;
  end;

  // ---- 39.c gpRenderImage: data: URI bytes carried on the item ----
  Sheet := TGpCss.ParseStyleSheet(
    '#root { display: block; margin: 0; padding: 0; border: 0; width: 800px; }' +
    'img { width: 4px; height: 4px; }');
  Sheets := TArray<TGpCssStyleSheet>.Create(Sheet);
  // base64 of the 8-byte PNG signature + 'FAKE' payload (decoder staged);
  // a real PNG decode is covered by GpRender39Tests
  Doc := TGpDocument.Parse('<div id="root"><img src="data:image/png;base64,iVBORw0KGgpGQUtF"></div>');
  try
    var ImBox := BuildBoxTracked(Doc.QuerySelector('#root'), Sheets);
    TGpLayout.LayoutBlock(ImBox, 800, 0, 0);
    var ImDL := TGpRender.BuildDisplayList(ImBox);
    var FoundImage := False;
    var N2: Integer;
    for N2 := 0 to ImDL.Count - 1 do
      if ImDL.Item(N2).Kind = gpRenderImage then
      begin
        FoundImage := True;
        Check(Length(ImDL.Item(N2).ImageBytes) = 12, 'image bytes decoded from data URI');
        Check(ImDL.Item(N2).ImageBytes[0] = $89, 'image bytes start with PNG magic');
        Check(Abs(ImDL.Item(N2).Rect.Width - 4) < 0.01, 'image rect width 4');
        Check(Abs(ImDL.Item(N2).Rect.Height - 4) < 0.01, 'image rect height 4');
      end;
    Check(FoundImage, 'gpRenderImage emitted for img');
  finally Sheet.Free; Doc.Free; end;

  for var BuiltBox in GBuiltBoxes do
    BuiltBox.Free;
  GBuiltBoxes := nil;

  Writeln('GpRenderTests PASS');
end.

