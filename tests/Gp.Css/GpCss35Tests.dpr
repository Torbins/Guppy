{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpCss35Tests;

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

uses
  System.SysUtils,
  System.Math,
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

procedure CheckNear(const Actual, Expected: Double; const Name: string);
begin
  if Abs(Actual - Expected) > 0.01 then
  begin
    Writeln('FAIL ', Name, ' expected ', Expected, ' got ', Actual);
    Halt(1);
  end;
end;

var
  GBoxes: TArray<TGpBox>;
  GDocs: TArray<TGpDocument>;

function BuildBox(const AElement: TGpElement; const ASheets: TArray<TGpCssStyleSheet>): TGpBox;
var
  Styled: TGpStyledTree;
  N: Integer;
begin
  Styled := TGpStyledTree.BuildDefault(AElement, TGpLayout.WithUA(ASheets));
  try
    Result := TGpBox.BuildFrom(Styled);
  finally
    Styled.Free;
  end;
  N := Length(GBoxes);
  SetLength(GBoxes, N + 1);
  GBoxes[N] := Result;
end;

function LayoutDoc(const AHtml, ACss: string; const AContainingWidth: Double = 800): TGpBox;
var
  Doc: TGpDocument;
  Sheet: TGpCssStyleSheet;
  Sheets: TArray<TGpCssStyleSheet>;
begin
  Doc := TGpDocument.Parse(AHtml);
  SetLength(GDocs, Length(GDocs) + 1);
  GDocs[High(GDocs)] := Doc;
  Sheet := TGpCss.ParseStyleSheet(ACss);
  Sheets := TArray<TGpCssStyleSheet>.Create(Sheet);
  try
    Result := BuildBox(Doc.QuerySelector('#root'), Sheets);
    TGpLayout.LayoutBlock(Result, AContainingWidth, 0, 0);
  finally
    Sheet.Free;
  end;
end;

procedure TestFlexCompletion;
const
  Children = '<div id="root"><div class="a"></div><div class="b"></div><div class="c"></div></div>';
var
  Box: TGpBox;
begin
  Box := LayoutDoc('<div id="root">word<div><div style="width:40px">x</div></div></div>',
    '#root { display:flex; width:200px; font: 10px/10px sans-serif; }');
  CheckNear(Box.Child(0).Rect.Width, 20, '35.g anonymous flex text intrinsic basis');
  CheckNear(Box.Child(1).Rect.Width, 40, '35.g content basis from nested block');
  Check(Box.Child(0).Child(0).TextFragmentCount = 1, '35.g flex text is line-laid');

  Box := LayoutDoc('<div id="root">x<span class="flex"><b>one two</b></span>z</div>',
    '#root { font: 10px/10px sans-serif; } .flex { display:inline-flex; }');
  CheckNear(Box.Child(1).Rect.Left, 5, '35.g inline flex is placed in the line');
  CheckNear(Box.Child(1).Rect.Width, 35, '35.g inline flex shrink-to-fit');
  CheckNear(Box.Child(2).Rect.Left, 40, '35.g text follows inline flex');

  Box := LayoutDoc('<div id="root"><span class="flex"><b></b><b></b></span></div>',
    '.flex { display:inline-flex; gap:5px; } .flex > b { flex:0 0 40px; }');
  CheckNear(Box.Child(0).Rect.Width, 85, '35.g inline flex intrinsic width honors inflexible bases and gap');

  Box := LayoutDoc(Children,
    '#root { display:flex; align-items:baseline; width:200px; }' +
    '.a { height:20px; width:30px; } .b { height:40px; width:30px; }' +
    '.c { height:10px; width:30px; align-self:start; }');
  CheckNear(Box.Child(0).Rect.Top, 20, '35.g synthesized flex baseline');
  CheckNear(Box.Child(2).Rect.Top, 0, '35.g align-self overrides baseline');

  Box := LayoutDoc('<div id="root"><div class="a">x</div><div class="b">x</div></div>',
    '#root { display:flex; align-items:baseline; width:200px; }' +
    '.a { font:10px/10px sans-serif; } .b { font:20px/20px sans-serif; }');
  CheckNear(Box.Child(0).Rect.Top, 8, '35.g aligns first text baselines');

  Box := LayoutDoc(Children,
    '#root { display:flex; flex-flow:column wrap; width:200px; height:75px;' +
    ' gap:5px 10px; align-content:start; }' +
    '#root > div { height:30px; width:40px; }');
  CheckNear(Box.Child(1).Rect.Top, 35, '35.g column wrap main gap');
  CheckNear(Box.Child(2).Rect.Top, 0, '35.g wraps to top of next column');
  CheckNear(Box.Child(2).Rect.Left, 50, '35.g column wrap cross gap');

  Box := LayoutDoc(Children,
    '#root { display:flex; flex-wrap:wrap-reverse; width:100px; height:60px; align-content:start; }' +
    '#root > div { width:60px; height:10px; flex-grow:1; }');
  CheckNear(Box.Child(0).Rect.Top, 50, '35.g wrap-reverse cross start');
  CheckNear(Box.Child(2).Rect.Top, 30, '35.g wrap-reverse reverses lines');
  CheckNear(Box.Child(2).Rect.Width, 100, '35.g flex grow runs on each wrapped line');

  Box := LayoutDoc(Children,
    '#root { display:flex; position:relative; width:200px; height:80px;' +
    ' justify-content:center; align-items:center; }' +
    '.a, .c { width:20px; height:20px; }' +
    '.b { position:absolute; width:30px; height:10px; }');
  CheckNear(Box.Child(0).Rect.Left, 80, '35.g absolute child takes no flex space');
  CheckNear(Box.Child(2).Rect.Left, 100, '35.g flex siblings stay adjacent');
  CheckNear(Box.Child(1).Rect.Left, 85, '35.g absolute flex static main position');
  CheckNear(Box.Child(1).Rect.Top, 35, '35.g absolute flex static cross position');
end;

procedure TestGridCompletion;
const
  Children = '<div id="root"><div class="a"></div><div class="b"></div><div class="c"></div></div>';
var
  Box: TGpBox;
begin
  Box := LayoutDoc(Children,
    '#root { display:grid; width:160px; grid-template:"head head" 15px "side main" 25px / 60px 100px; }' +
    '.a { grid-area:main; } .b { grid-area:head; } .c { grid-area:side; }');
  CheckNear(Box.Child(0).Rect.Left, 60, '35.g named area column');
  CheckNear(Box.Child(0).Rect.Top, 15, '35.g named area row');
  CheckNear(Box.Child(1).Rect.Width, 160, '35.g named area spans two tracks');
  CheckNear(Box.Child(2).Rect.Height, 25, '35.g named area row height');

  Box := LayoutDoc(Children,
    '#root { display:grid; width:180px; grid-template-columns:40px 50px; grid-template-rows:20px 30px;' +
    ' grid-auto-flow:column; grid-auto-columns:90px; }' +
    '.b { grid-row:-2 / -1; grid-column-end:-1; }');
  CheckNear(Box.Child(1).Rect.Left, 40, '35.g negative end-only column');
  CheckNear(Box.Child(1).Rect.Top, 20, '35.g negative row lines');
  CheckNear(Box.Child(2).Rect.Top, 20, '35.g column auto flow advances down rows');
  CheckNear(Box.Child(2).Rect.Left, 0, '35.g column auto flow stays in first column');

  Box := LayoutDoc(Children,
    '#root { display:grid; width:120px; grid-template-columns:40px 40px 40px;' +
    ' grid-auto-flow:dense; grid-auto-rows:10px; } .a,.b { grid-column:span 2; }');
  CheckNear(Box.Child(1).Rect.Top, 10, '35.g span wraps to next row');
  CheckNear(Box.Child(2).Rect.Left, 80, '35.g dense backfills first row hole');
  CheckNear(Box.Child(2).Rect.Top, 0, '35.g dense backfill row');

  Box := LayoutDoc(Children,
    '#root { display:grid; width:100px; grid-template-rows:20px 20px 20px;' +
    ' grid-auto-flow:dense column; grid-auto-columns:50px; } .a,.b { grid-row:span 2; }');
  CheckNear(Box.Child(1).Rect.Left, 50, '35.g column dense wraps to implicit column');
  CheckNear(Box.Child(2).Rect.Top, 40, '35.g column dense backfills previous column');

  Box := LayoutDoc('<div id="root"><div class="a">wide</div><div class="b"></div></div>',
    '#root { display:grid; width:160px; height:100px; font:10px/10px sans-serif;' +
    ' grid-template-columns:auto 30px; grid-template-rows:20px 10px;' +
    ' justify-content:space-between; align-content:space-evenly; }' +
    '.b { grid-column:2; grid-row:2; }');
  CheckNear(Box.Child(0).Rect.Width, 20, '35.g auto track sizes to text');
  CheckNear(Box.Child(0).Rect.Top, 70 / 3, '35.g grid align-content distribution');
  CheckNear(Box.Child(1).Rect.Left, 130, '35.g grid justify-content distribution');

  Box := LayoutDoc(Children,
    '#root { display:grid; width:130px; grid-template-columns:50px 60px; grid-auto-columns:20px; }' +
    '.a { grid-column:-4 / -3; grid-row:1; } .b { grid-column:1; grid-row:1; }');
  CheckNear(Box.Child(0).Rect.Width, 20, '35.g negative line creates leading implicit track');
  CheckNear(Box.Child(1).Rect.Left, 20, '35.g explicit tracks follow leading implicit tracks');

  Box := LayoutDoc('<div id="root"><div>word word</div><div></div></div>',
    '#root { display:grid; width:60px; font:10px/10px sans-serif; grid-template-columns:auto 30px; }');
  CheckNear(Box.Child(0).Rect.Width, 30, '35.g auto track fits between intrinsic min and max');
  CheckNear(Box.Child(0).Rect.Height, 20, '35.g auto row measures content at resolved track width');

  Box := LayoutDoc('<div id="root"><span id="grid"><b></b><b></b></span></div>',
    '#grid { display:inline-grid; grid-template-columns:25px 35px; }');
  CheckNear(Box.Child(0).Rect.Width, 60, '35.g inline grid intrinsic width includes its tracks');
end;

procedure TestContainerCompletion(const ACtx: TGpMediaContext);
var
  Document: TGpDocument;
  Rules: TGpCssStyleSheet;
  Sheets: TArray<TGpCssStyleSheet>;
  Inner, Leaf: TGpElement;
  W, H: Double;
begin
  Document := TGpDocument.Parse('<div id="outer"><div id="inner"><span id="leaf">x</span></div>' +
    '<div id="typed"><span id="other">y</span></div></div>');
  Rules := TGpCss.ParseStyleSheet(
    '#outer { container:outer / size; width:600px; height:200px; --basis:210px; --theme:dark; }' +
    '#inner { width:100px; color:black; }' +
    '#typed { container:computed / inline-size; width:calc(var(--basis) + 10px); }' +
    '@container outer (min-width:500px) {' +
    ' #inner { container:inner / inline-size; width:50%; max-width:280px; } }' +
    '@container inner (width:280px) {' +
    ' #leaf { color:green; width:50cqw; height:50cqh; }' +
    ' #inner { color:red; } #inner::before { content:"self"; width:25cqw; } }' +
    '@container (min-height:190px) { #leaf { background-color:blue; } }' +
    '@container computed (width:220px) and style(--theme:dark) {' +
    ' #other { width:50cqw; font-size:10cqw; color:purple; } }');
  try
    Sheets := [Rules];
    Inner := Document.QuerySelector('#inner');
    Leaf := Document.QuerySelector('#leaf');
    var Style := TGpStyle.ComputedStyleCtx(Leaf, Sheets, ACtx);
    Check(Style.GetPropertyValue('color') = 'green', '35.g inner container from outer query cascade');
    Check(Style.GetPropertyValue('background-color') = 'blue', '35.g height skips inline-size container');
    Check(Style.GetPropertyValue('width') = '140px', '35.g cqw uses new nearest inline-size container');
    Check(Style.GetPropertyValue('height') = '100px', '35.g cqh uses nearest block-axis container');
    Check(TGpCss.ContainerSizeFor(Leaf, Sheets, ACtx, W, H), '35.g resolved container axes');
    CheckNear(W, 280, '35.g percentage size and max-width in full cascade');
    CheckNear(H, 200, '35.g size for block-axis units');
    Check(TGpCss.GetComputedStyleCtx(Inner, Sheets, ACtx).GetPropertyValue('color') = 'black',
      '35.g principal box does not query itself');
    Check(TGpCss.ContainerMatches(Inner, Sheets, ACtx, 'inner (width:280px)', True),
      '35.g query can include originating element');
    Style := TGpStyle.ComputedStyleForPseudoCtx(Inner, Sheets, ACtx, 'before');
    Check(Style.GetPropertyValue('content') = '"self"', '35.g pseudo queries its originating element');
    Check(Style.GetPropertyValue('width') = '70px', '35.g pseudo container units use originating element');
    Style := TGpStyle.ComputedStyleCtx(Document.QuerySelector('#other'), Sheets, ACtx);
    Check(Style.GetPropertyValue('color') = 'purple', '35.g query uses typed size and inherited custom property');
    Check(Style.GetPropertyValue('width') = '110px', '35.g container units use computed calc and var values');
    Check(Style.GetPropertyValue('font-size') = '22px', '35.g container units resolve in font sizes');
  finally
    Rules.Free;
    Document.Free;
  end;
end;

procedure TestMulticolCompletion;
var
  Box, Paragraph, Text: TGpBox;
  List: TGpDisplayList;
  Rules, Backgrounds: Integer;
begin
  Box := LayoutDoc('<div id="root"><p>one two six ten</p><h2>span</h2><p>red tan six ten</p></div>',
    '#root { width:80px; column-count:2; column-gap:20px; column-rule:2px dashed currentcolor;' +
    ' color:red; font:10px/10px sans-serif; }' +
    'p { margin:0; background-color:yellow; } h2 { margin:0; height:12px; column-span:all; }');
  Paragraph := Box.Child(0);
  Text := Paragraph.Child(0);
  Check(Length(Paragraph.BoxFragments) = 2, '35.g paragraph is fragmented across columns');
  Check(Text.TextFragmentCount = 4, '35.g all text fragments survive');
  CheckNear(Text.TextFragment(2).Rect.Left, 50, '35.g text flows sequentially into second column');
  CheckNear(Text.TextFragment(2).Rect.Top, 0, '35.g second column starts at set top');
  CheckNear(Box.Child(1).Rect.Width, 80, '35.g spanner uses full width');
  CheckNear(Box.Child(1).Rect.Top, 20, '35.g spanner follows balanced column set');
  CheckNear(Box.Child(2).Rect.Top, 32, '35.g new column set below spanner');
  List := TGpRender.BuildDisplayList(Box);
  Rules := 0;
  Backgrounds := 0;
  for var I := 0 to List.Count - 1 do
  begin
    var Item := List.Item(I);
    if (Item.Kind = gpRenderBorder) and (Item.Color = 'red') then
    begin
      Inc(Rules);
      CheckNear(Item.Rect.Left, 39, '35.g column rule centered in gap');
      CheckNear(Item.Rect.Width, 2, '35.g column rule thickness');
      CheckNear(Item.Rect.Height, 20, '35.g rule ends at column set boundary');
      Check(Item.BorderStyles[3] = 'dashed', '35.g rule uses border painter style');
    end;
    if (Item.Kind = gpRenderBackground) and (Item.Color = 'yellow') then
      Inc(Backgrounds);
  end;
  Check(Rules = 2, '35.g column rule per set, none through spanner');
  Check(Backgrounds = 4, '35.g each block fragment paints its background');
  TGpLayout.LayoutBlock(Box, 80, 0, 0);
  Check(Length(Text.BoxFragments) = 2, '35.g repeated layout replaces text fragment bounds');

  Box := LayoutDoc('<div id="root">one two six ten<h2>span</h2></div>',
    '#root { width:80px; column-count:2; column-gap:20px; font:10px/10px sans-serif; }' +
    'h2 { margin:0; height:12px; column-span:all; }');
  CheckNear(Box.Child(0).Child(0).TextFragment(2).Rect.Left, 50, '35.g anonymous wrapper fragments its text');
  CheckNear(Box.Child(1).Rect.Top, 20, '35.g spanner follows anonymous column set');

  Box := LayoutDoc('<div id="root"><div>one two three four</div></div>',
    '#root { width:60px; height:20px; column-count:2; column-fill:auto; gap:0;' +
    ' font:10px/10px sans-serif; }');
  Text := Box.Child(0).Child(0);
  CheckNear(Text.TextFragment(1).Rect.Top, 10, '35.g sequential fill uses definite column height');
  CheckNear(Text.TextFragment(2).Rect.Left, 30, '35.g sequential fill advances once full');

  Box := LayoutDoc('<div id="root"><div></div><div class="break"></div><div></div></div>',
    '#root { width:100px; column-count:2; column-gap:0; }' +
    '#root > div { height:10px; } .break { break-before:column; }');
  CheckNear(Box.Child(1).Rect.Left, 50, '35.g forced column break');
  CheckNear(Box.Child(2).Rect.Top, 10, '35.g sequential placement after forced break');
  TGpLayout.LayoutBlock(Box, 100, 0, 0);
  CheckNear(Box.Child(2).Rect.Top, 10, '35.g repeated layout rebuilds fragmentation');
end;

var
  Doc: TGpDocument;
  Sheet: TGpCssStyleSheet;
  Sheets: TArray<TGpCssStyleSheet>;
  Ctx: TGpMediaContext;
  Frames: TGpCssKeyframeList;
  CW, CH: Double;
  Root: TGpBox;
  V: string;

begin
  ReportMemoryLeaksOnShutdown := True;
  Ctx := TGpCss.DefaultMediaContext;

  // ---- 35.e registry/shorthand + 35.c/d property support ----
  Check(TGpCss.SupportsPropertyValue('column-count', '3'), '35 supports column-count');
  Check(TGpCss.SupportsPropertyValue('container-type', 'inline-size'), '35 supports container-type');
  Check(TGpCss.SupportsPropertyValue('anchor-name', '--x'), '35 supports anchor-name');
  Check(TGpCss.Supports('(top: anchor(bottom))'), '35 supports anchor() inset');
  Check(TGpCss.SupportsPropertyValue('grid-template-columns', '1fr 100px'), '35 supports grid tracks');

  Doc := TGpDocument.Parse('<body><div class="a">x</div><div class="b">y</div><div class="c">z</div></body>');
  try
    Sheet := TGpCss.ParseStyleSheet('.a { columns: 3; } .b { columns: 200px 2; } .c { container: sidebar / inline-size; }');
    Sheets := TArray<TGpCssStyleSheet>.Create(Sheet);
    try
      Check(TGpCss.GetComputedStyle(Doc.QuerySelector('.a'), Sheets).GetPropertyValue('column-count') = '3', '35 columns count shorthand');
      Check(TGpCss.GetComputedStyle(Doc.QuerySelector('.a'), Sheets).GetPropertyValue('column-width') = 'auto', '35 columns width reset');
      Check(TGpCss.GetComputedStyle(Doc.QuerySelector('.b'), Sheets).GetPropertyValue('column-width') = '200px', '35 columns width+count width');
      Check(TGpCss.GetComputedStyle(Doc.QuerySelector('.b'), Sheets).GetPropertyValue('column-count') = '2', '35 columns width+count count');
      Check(TGpCss.GetComputedStyle(Doc.QuerySelector('.c'), Sheets).GetPropertyValue('container-name') = 'sidebar', '35 container shorthand name');
      Check(TGpCss.GetComputedStyle(Doc.QuerySelector('.c'), Sheets).GetPropertyValue('container-type') = 'inline-size', '35 container shorthand type');
    finally
      Sheet.Free;
    end;
  finally
    Doc.Free;
  end;

  // ---- 35.f @starting-style: separated from the normal cascade ----
  Doc := TGpDocument.Parse('<body><span>x</span><div class="a">y</div></body>');
  try
    Sheet := TGpCss.ParseStyleSheet(
      'span { color: red; }' +
      '@starting-style { span { color: green; opacity: 0; } }' +
      '.a { color: red; @starting-style { color: blue; } }');
    Sheets := TArray<TGpCssStyleSheet>.Create(Sheet);
    try
      Check(TGpCss.GetComputedStyle(Doc.QuerySelector('span'), Sheets).GetPropertyValue('color') = 'red', '35 starting excluded from normal');
      Check(TGpCss.GetStartingStyleCtx(Doc.QuerySelector('span'), Sheets, Ctx).GetPropertyValue('color') = 'green', '35 starting top-level rule');
      Check(TGpCss.GetStartingStyleCtx(Doc.QuerySelector('span'), Sheets, Ctx).GetPropertyValue('opacity') = '0', '35 starting opacity');
      Check(TGpCss.GetComputedStyle(Doc.QuerySelector('.a'), Sheets).GetPropertyValue('color') = 'red', '35 starting nested excluded from normal');
      Check(TGpCss.GetStartingStyleCtx(Doc.QuerySelector('.a'), Sheets, Ctx).GetPropertyValue('color') = 'blue', '35 starting nested rule');
      Check(TGpStyle.StartingStyleCtx(Doc.QuerySelector('span'), Sheets, Ctx).GetPropertyValue('color') = 'green', '35 Gp.Style starting wrapper');
    finally
      Sheet.Free;
    end;
  finally
    Doc.Free;
  end;

  // ---- 35.c container queries in the cascade ----
  Doc := TGpDocument.Parse('<body><div class="wrap"><span id="in">x</span></div><div class="plain"><span id="out">y</span></div></body>');
  try
    Sheet := TGpCss.ParseStyleSheet(
      '.wrap { container-type: inline-size; container-name: sidebar; width: 400px; }' +
      'span { color: red; }' +
      '@container (min-width: 300px) { span { color: green; } }' +
      '@container (min-width: 500px) { span { color: purple; } }' +
      '@container sidebar (max-width: 500px) { span { background-color: blue; } }');
    Sheets := TArray<TGpCssStyleSheet>.Create(Sheet);
    try
      Check(TGpCss.GetComputedStyleCtx(Doc.QuerySelector('#in'), Sheets, Ctx).GetPropertyValue('color') = 'green', '35 container min-width applies');
      Check(TGpCss.GetComputedStyleCtx(Doc.QuerySelector('#out'), Sheets, Ctx).GetPropertyValue('color') = 'red', '35 container absent ancestor no apply');
      Check(TGpCss.GetComputedStyleCtx(Doc.QuerySelector('#in'), Sheets, Ctx).GetPropertyValue('background-color') = 'blue', '35 named container applies');
      Check(TGpCss.ContainerMatches(Doc.QuerySelector('#in'), Sheets, Ctx, '(min-width: 300px)'), '35 ContainerMatches direct');
      Check(not TGpCss.ContainerMatches(Doc.QuerySelector('#in'), Sheets, Ctx, 'other (min-width: 300px)'), '35 ContainerMatches wrong name');
      Check(TGpCss.ContainerSizeFor(Doc.QuerySelector('#in'), Sheets, Ctx, CW, CH), '35 ContainerSizeFor found');
      CheckNear(CW, 400, '35 container width 400');
    finally
      Sheet.Free;
    end;
    // style() query + container units
    Sheet := TGpCss.ParseStyleSheet(
      '.wrap { container-type: size; width: 400px; height: 200px; --theme: dark; }' +
      'span { color: red; width: 50cqw; }' +
      '@container style(--theme: dark) { span { color: teal; } }');
    Sheets := TArray<TGpCssStyleSheet>.Create(Sheet);
    try
      Check(TGpCss.ContainerMatches(Doc.QuerySelector('#in'), Sheets, Ctx, 'style(--theme: dark)'), '35 ContainerMatches style() direct');
      Check(TGpCss.GetComputedStyleCtx(Doc.QuerySelector('#in'), Sheets, Ctx).GetPropertyValue('color') = 'teal', '35 container style() query');
      Check(TGpStyle.ComputedStyleCtx(Doc.QuerySelector('#in'), Sheets, Ctx).GetPropertyValue('width') = '200px', '35 cqw resolves against container');
    finally
      Sheet.Free;
    end;
  finally
    Doc.Free;
  end;

  // ---- 35.f transitions / animations sampling ----
  Check(TGpCss.TransitionValueAt('0px', '100px', 250, 1000, 0, 'linear') = '25px', '35 transition linear length');
  Check(TGpCss.TransitionValueAt('0px', '100px', 100, 1000, 200, 'linear') = '0px', '35 transition delay holds from');
  Check(TGpCss.TransitionValueAt('0px', '100px', 5000, 1000, 0, 'linear') = '100px', '35 transition clamps at end');
  Check(TGpCss.TransitionValueAt('0', '1', 500, 1000, 0, 'ease-in-out') = '0.5', '35 transition ease-in-out midpoint');
  Check(TGpCss.TransitionValueAt('block', 'none', 100, 1000, 0, 'linear') = 'block', '35 transition discrete before midpoint');
  Check(TGpCss.TransitionValueAt('block', 'none', 600, 1000, 0, 'linear') = 'none', '35 transition discrete after midpoint');
  CheckNear(TGpCss.EasingProgress('steps(4)', 0.3), 0.25, '35 easing steps');
  CheckNear(TGpCss.EasingProgress('cubic-bezier(0, 0, 1, 1)', 0.3), 0.3, '35 easing cubic-bezier linear');
  V := '';
  Check(TGpCss.TryInterpolateCssValues('red', 'blue', 0.5, V) and (Pos('128', V) > 0), '35 interpolate color midpoint');
  Check(TGpCss.TryInterpolateCssValues('0', '10px', 0.5, V) and (V = '5px'), '35 interpolate zero adopts unit');

  Doc := TGpDocument.Parse('<body><span>x</span></body>');
  try
    Sheet := TGpCss.ParseStyleSheet('@keyframes fade { from { opacity: 0; } 50% { opacity: 0.5; } to { opacity: 1; } } span { animation: fade 1s linear; }');
    Sheets := TArray<TGpCssStyleSheet>.Create(Sheet);
    try
      Frames := TGpCss.KeyframesFor(Sheets, 'fade');
      Check(Length(Frames) = 3, '35 keyframes collected');
      Check(TGpCss.AnimationValueAt(Sheets, 'fade', 'opacity', 250, 1000) = '0.25', '35 animation first segment');
      Check(TGpCss.AnimationValueAt(Sheets, 'fade', 'opacity', 750, 1000) = '0.75', '35 animation second segment');
      Check(TGpCss.AnimationValueAt(Sheets, 'fade', 'opacity', 1000, 1000) = '1', '35 animation end clamp');
      Check(TGpCss.AnimationValueAt(Sheets, 'fade', 'missing', 500, 1000) = '', '35 animation unknown property empty');
      Check(TGpCss.AnimationValueAt(Sheets, 'fade', 'opacity', 250, 1000, 'linear', 1, 'reverse') = '0.75', '35 animation reverse direction');
    finally
      Sheet.Free;
    end;
  finally
    Doc.Free;
  end;

  // ---- 35.a flex layout ----
  Root := LayoutDoc('<div id="root"><div class="a"></div><div class="b"></div><div class="c"></div></div>',
    '#root { display: flex; width: 600px; margin: 0; padding: 0; border: 0; }' +
    '.a { flex: 0 0 100px; height: 20px; margin: 0; padding: 0; border: 0; }' +
    '.b { flex: 1; height: 30px; margin: 0; padding: 0; border: 0; }' +
    '.c { flex: 0 0 100px; height: 10px; margin: 0; padding: 0; border: 0; }');
  Check(Root.Kind = gpBoxFlex, '35 flex container kind');
  CheckNear(Root.Child(0).Rect.Width, 100, '35 flex basis width');
  CheckNear(Root.Child(1).Rect.Width, 400, '35 flex grow width');
  CheckNear(Root.Child(1).Rect.Left, 100, '35 flex grow left');
  CheckNear(Root.Child(2).Rect.Left, 500, '35 flex third left');
  CheckNear(Root.Rect.Height, 30, '35 flex cross height is max item');

  Root := LayoutDoc('<div id="root"><div class="a"></div><div class="a"></div></div>',
    '#root { display: flex; width: 300px; margin: 0; padding: 0; border: 0; }' +
    '.a { flex-basis: 200px; flex-shrink: 1; height: 10px; margin: 0; padding: 0; border: 0; }');
  CheckNear(Root.Child(0).Rect.Width, 150, '35 flex shrink first');
  CheckNear(Root.Child(1).Rect.Width, 150, '35 flex shrink second');
  CheckNear(Root.Child(1).Rect.Left, 150, '35 flex shrink left');

  Root := LayoutDoc('<div id="root"><div class="a"></div><div class="a"></div></div>',
    '#root { display: flex; flex-direction: column; justify-content: flex-end; width: 400px; height: 100px; margin: 0; padding: 0; border: 0; }' +
    '.a { width: 50px; height: 20px; margin: 0; padding: 0; border: 0; }');
  CheckNear(Root.Child(0).Rect.Top, 60, '35 flex column justify-end first top');
  CheckNear(Root.Child(1).Rect.Top, 80, '35 flex column justify-end second top');

  Root := LayoutDoc('<div id="root"><div class="a"></div><div class="a"></div><div class="a"></div></div>',
    '#root { display: flex; flex-wrap: wrap; width: 250px; margin: 0; padding: 0; border: 0; }' +
    '.a { flex-basis: 100px; height: 10px; margin: 0; padding: 0; border: 0; }');
  CheckNear(Root.Child(2).Rect.Top, 10, '35 flex wrap third on line 2');
  CheckNear(Root.Child(2).Rect.Left, 0, '35 flex wrap third left');
  CheckNear(Root.Rect.Height, 20, '35 flex wrap height two lines');

  // ---- 35.b grid layout ----
  Root := LayoutDoc('<div id="root"><div class="a"></div><div class="b"></div><div class="c"></div></div>',
    '#root { display: grid; grid-template-columns: 100px 1fr; width: 400px; margin: 0; padding: 0; border: 0; }' +
    '.a { margin: 0; padding: 0; border: 0; }' +
    '.b { height: 20px; margin: 0; padding: 0; border: 0; }' +
    '.c { height: 15px; margin: 0; padding: 0; border: 0; }');
  Check(Root.Kind = gpBoxGrid, '35 grid container kind');
  CheckNear(Root.Child(0).Rect.Width, 100, '35 grid fixed track');
  CheckNear(Root.Child(0).Rect.Height, 20, '35 grid stretch to row height');
  CheckNear(Root.Child(1).Rect.Left, 100, '35 grid fr track left');
  CheckNear(Root.Child(1).Rect.Width, 300, '35 grid fr track width');
  CheckNear(Root.Child(2).Rect.Top, 20, '35 grid second row top');

  Root := LayoutDoc('<div id="root"><div class="a"></div><div class="b"></div></div>',
    '#root { display: grid; grid-template-columns: 100px 100px 100px; width: 300px; margin: 0; padding: 0; border: 0; }' +
    '.a { grid-column: 1 / 3; height: 10px; margin: 0; padding: 0; border: 0; }' +
    '.b { height: 10px; margin: 0; padding: 0; border: 0; }');
  CheckNear(Root.Child(0).Rect.Width, 200, '35 grid column span width');
  CheckNear(Root.Child(1).Rect.Left, 200, '35 grid auto item after span');

  // ---- 35.e multi-column layout ----
  Root := LayoutDoc('<div id="root"><div class="a"></div><div class="b"></div><div class="c"></div></div>',
    '#root { display: block; column-count: 2; column-gap: 0px; width: 400px; margin: 0; padding: 0; border: 0; }' +
    '.a { display: block; height: 30px; margin: 0; padding: 0; border: 0; }' +
    '.b { display: block; height: 10px; margin: 0; padding: 0; border: 0; }' +
    '.c { display: block; height: 20px; margin: 0; padding: 0; border: 0; }');
  CheckNear(Root.Child(0).Rect.Width, 200, '35 multicol column width');
  CheckNear(Root.Child(1).Rect.Left, 200, '35 multicol second child in column 2');
  CheckNear(Root.Child(2).Rect.Top, 10, '35 multicol balancing preserves source order');
  CheckNear(Root.Rect.Height, 30, '35 multicol height is tallest column');

  // ---- 35.d anchor positioning (sibling anchor) ----
  Root := LayoutDoc('<div id="root"><div class="anchor"></div><div class="pop"></div><div class="after"></div></div>',
    '#root { display: block; width: 400px; margin: 0; padding: 0; border: 0; }' +
    '.anchor { display: block; anchor-name: --a; width: 100px; height: 50px; margin: 0 0 0 20px; padding: 0; border: 0; }' +
    '.pop { display: block; position: absolute; position-anchor: --a; top: anchor(bottom); left: anchor(right); width: 10px; height: 10px; margin: 0; padding: 0; border: 0; }' +
    '.after { display: block; height: 5px; margin: 0; padding: 0; border: 0; }');
  CheckNear(Root.Child(1).Rect.Left, 120, '35 anchor left at anchor right edge');
  CheckNear(Root.Child(1).Rect.Top, 50, '35 anchor top at anchor bottom edge');
  CheckNear(Root.Child(2).Rect.Top, 50, '35 anchored absolute is out of flow');

  TestFlexCompletion;
  TestGridCompletion;
  TestContainerCompletion(Ctx);
  TestMulticolCompletion;

  for var BuiltBox in GBoxes do
    BuiltBox.Free;
  GBoxes := nil;
  for var BuiltDoc in GDocs do
    BuiltDoc.Free;
  GDocs := nil;

  Writeln('GpCss35Tests PASS');
end.
