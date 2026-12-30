{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpLayoutTests;

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

uses
  System.SysUtils,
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
  Tree: TGpStyledTree;

begin
  ReportMemoryLeaksOnShutdown := True;
  Doc := TGpDocument.Parse('<body><p class="x">hi<span>s</span></p><div>d</div></body>');
  Sheet := TGpCss.ParseStyleSheet('p { color: red; } p.x { font-weight: bold; } span { color: blue; }');
  Sheets := TArray<TGpCssStyleSheet>.Create(Sheet);
  Tree := nil;
  try
    Tree := TGpStyledTree.BuildDefault(Doc.QuerySelector('body'), Sheets);
    // root
    Check(Tree.Element <> nil, 'root element');
    Check(Tree.Element.TagName = 'body', 'root tag');
    Check(Tree.ChildCount = 2, 'root children'); // <p> + <div> (no direct text under body)
    // <p class=x> styled
    Check(Tree.Child(0).Element.TagName = 'p', 'child p');
    Check(Tree.Child(0).Style.GetPropertyValue('color') = 'red', 'p color');
    Check(Tree.Child(0).Style.GetPropertyValue('font-weight') = 'bold', 'p.x font-weight');
    // nested <span> (36.a: text nodes are styled children too)
    Check(Tree.Child(0).ChildCount = 2, 'p child count'); // text 'hi' + span
    Check(Tree.Child(0).Child(0).IsText and (Tree.Child(0).Child(0).Text = 'hi'), 'p text child');
    Check(Tree.Child(0).Child(1).Element.TagName = 'span', 'nested span');
    Check(Tree.Child(0).Child(1).Style.GetPropertyValue('color') = 'blue', 'span color');
    // inherited color into span? span own color=blue wins; <div> inherits nothing set
    Check(Tree.Child(1).Element.TagName = 'div', 'child div');
    // div has only a text child
    Check(Tree.Child(1).ChildCount = 1, 'div text child');
  finally
    Tree.Free;
    Sheet.Free;
    Doc.Free;
  end;

  // ---- TGpBox: box tree from styled tree; display mapping; display:none pruning ----
  Sheet := TGpCss.ParseStyleSheet('p { display: block; } span { display: inline; } .hide { display: none; } div { display: block; }');
  Sheets := TArray<TGpCssStyleSheet>.Create(Sheet);
  Doc := TGpDocument.Parse('<body><p>hi<span>s</span></p><span class="hide">gone</span><div>d</div></body>');
  try
    var Box := BuildBoxTracked(Doc.QuerySelector('body'), Sheets);
    Check(Box.ChildCount = 2, 'box children (display:none pruned)');
    Check(Box.Child(0).Kind = gpBoxBlock, 'p block');
    Check(Box.Child(0).ChildCount = 2, 'p text + span children'); // 36.a
    Check(Box.Child(0).Child(0).Kind = gpBoxInlineText, 'p text box');
    Check(Box.Child(0).Child(1).Kind = gpBoxInline, 'span inline');
    Check(Box.Child(1).Kind = gpBoxBlock, 'div block');
    Check(Box.Child(1).ChildCount = 1, 'div text box child');
  finally
    Sheet.Free;
    Doc.Free;
  end;

  // ---- TGpLayout.LayoutBlock: normal-flow block; px; margin/padding/border; width/height ----
  Sheet := TGpCss.ParseStyleSheet('body { display: block; margin: 0; padding: 0; } p { display: block; margin: 0; padding: 0; }');
  Sheets := TArray<TGpCssStyleSheet>.Create(Sheet);
  Doc := TGpDocument.Parse('<body><p>a</p><p>b</p></body>');
  try
    var Box := BuildBoxTracked(Doc.QuerySelector('body'), Sheets);
    var R := TGpLayout.LayoutBlock(Box, 800, 0, 0);
    Check(Box.Kind = gpBoxBlock, 'root block');
    // two <p> blocks stacked; width fills containing; p has no own height
    Check(Box.ChildCount = 2, 'two p children');
    Check(Box.Child(0).Rect.Width = 800, 'child width fills');
    Check(Box.Child(1).Rect.Top >= Box.Child(0).Rect.Top + Box.Child(0).Rect.Height, 'stacked vertically');
    Check(R.Width = 800, 'root width');
  finally Sheet.Free; Doc.Free; end;

  // explicit width + margin + padding + border; px
  Sheet := TGpCss.ParseStyleSheet('div { display: block; width: 100px; margin: 10px; padding: 5px; border: 2px solid black; height: 50px; }');
  Sheets := TArray<TGpCssStyleSheet>.Create(Sheet);
  Doc := TGpDocument.Parse('<body><div>x</div></body>');
  try
    var B2 := BuildBoxTracked(Doc.QuerySelector('div'), Sheets);
    var R2 := TGpLayout.LayoutBlock(B2, 800, 0, 0);
    // left = margin 10 + border 2; top = margin 10 + border 2; width = content 100 + padding 10; height = content 50 + padding 10 + border 4
    Check(Abs(R2.Left - 12) < 0.01, 'left margin+border');
    Check(Abs(R2.Top - 12) < 0.01, 'top margin+border');
    Check(Abs(R2.Width - 110) < 0.01, 'width content+padding');
    Check(Abs(R2.Height - 64) < 0.01, 'height content+padding+border');
  finally Sheet.Free; Doc.Free; end;

  // ---- TGpLayout.UAStyleSheet / WithUA: minimal UA; author sheets win ----
  var UASheets := TGpLayout.WithUA(nil);
  begin
    Doc := TGpDocument.Parse('<body><p>x</p><h1>t</h1><span>s</span></body>');
    try
      // with UA: body block; <p> block; <h1> block; <span> inline; body margin 8
      Check(TGpStyle.ComputedStyle(Doc.QuerySelector('body'), UASheets).GetPropertyValue('display') = 'block', 'UA body block');
      Check(TGpStyle.ComputedStyle(Doc.QuerySelector('p'), UASheets).GetPropertyValue('display') = 'block', 'UA p block');
      Check(TGpStyle.ComputedStyle(Doc.QuerySelector('h1'), UASheets).GetPropertyValue('display') = 'block', 'UA h1 block');
      Check(TGpStyle.ComputedStyle(Doc.QuerySelector('span'), UASheets).GetPropertyValue('display') = 'inline', 'UA span inline');
      Check(TGpStyle.ComputedStyle(Doc.QuerySelector('body'), UASheets).GetPropertyValue('margin-top') = '8px', 'UA body margin');
      // styled tree + box tree with UA now stack blocks without manual display
      var BoxUA := BuildBoxTracked(Doc.QuerySelector('body'), UASheets);
      Check(BoxUA.Kind = gpBoxBlock, 'UA body box block');
      Check(BoxUA.ChildCount = 3, 'UA p+h1 blocks + span');
    finally Doc.Free; end;
    // author sheets appended after UA win
    Sheet := TGpCss.ParseStyleSheet('p { display: inline; } body { margin: 0; }');
    var WithAuthor := TGpLayout.WithUA(TArray<TGpCssStyleSheet>.Create(Sheet));
    Doc := TGpDocument.Parse('<body><p>x</p></body>');
    try
      Check(TGpStyle.ComputedStyle(Doc.QuerySelector('p'), WithAuthor).GetPropertyValue('display') = 'inline', 'author overrides UA');
      Check(TGpStyle.ComputedStyle(Doc.QuerySelector('body'), WithAuthor).GetPropertyValue('margin-top') = '0px', 'author margin overrides UA');
    finally Sheet.Free; Doc.Free; end;
    // UA sheet is a shared Gp.Layout-owned instance, never caller-owned
    Check(UASheets[0] = TGpLayout.UAStyleSheet, 'UA sheet shared instance');
    Check(WithAuthor[0] = TGpLayout.UAStyleSheet, 'WithUA reuses shared UA sheet');
  end;

  // ---- adjacent-sibling vertical margin collapsing (staged; non-negative; no parent collapse) ----
  // two 50px blocks, no border/padding; gap = max(prevMarginBottom, nextMarginTop), not sum
  Sheet := TGpCss.ParseStyleSheet(
    '#root { display: block; margin: 0; padding: 0; border: 0; width: 800px; }' +
    '.a { display: block; margin: 0; padding: 0; border: 0; height: 50px; margin-bottom: 20px; }' +
    '.b { display: block; margin: 0; padding: 0; border: 0; height: 50px; margin-top: 10px; }');
  Sheets := TArray<TGpCssStyleSheet>.Create(Sheet);
  Doc := TGpDocument.Parse('<div id="root"><div class="a">a</div><div class="b">b</div></div>');
  try
    var Bc := BuildBoxTracked(Doc.QuerySelector('#root'), Sheets);
    var Rc := TGpLayout.LayoutBlock(Bc, 800, 0, 0);
    Check(Bc.ChildCount = 2, 'collapse two children');
    var C0 := Bc.Child(0).Rect; var C1 := Bc.Child(1).Rect;
    // child0 height 50 at top of content; child1 starts after collapsed gap max(20,10)=20
    Check(Abs(C0.Height - 50) < 0.01, 'collapse child0 height');
    Check(Abs((C1.Top - C0.Top - C0.Height) - 20) < 0.01, 'sibling margins collapse to max'); // not sum 30
    Check(Abs(C1.Height - 50) < 0.01, 'collapse child1 height');
    // total root content height = 50 + 20 + 50 (collapsed), no parent collapse
    Check(Abs(Rc.Height - 120) < 0.01, 'collapsed root height');
  finally Sheet.Free; Doc.Free; end;

  // larger next top margin wins; and a next top margin larger than prev bottom wins
  Sheet := TGpCss.ParseStyleSheet(
    '#root { display: block; margin: 0; padding: 0; border: 0; width: 800px; }' +
    '.a { display: block; margin: 0; padding: 0; border: 0; height: 50px; margin-bottom: 10px; }' +
    '.b { display: block; margin: 0; padding: 0; border: 0; height: 50px; margin-top: 30px; }');
  Sheets := TArray<TGpCssStyleSheet>.Create(Sheet);
  Doc := TGpDocument.Parse('<div id="root"><div class="a">a</div><div class="b">b</div></div>');
  try
    var Bm := BuildBoxTracked(Doc.QuerySelector('#root'), Sheets);
    TGpLayout.LayoutBlock(Bm, 800, 0, 0);
    var M0 := Bm.Child(0).Rect; var M1 := Bm.Child(1).Rect;
    Check(Abs((M1.Top - M0.Top - M0.Height) - 30) < 0.01, 'larger next top margin wins'); // max(10,30)=30
  finally Sheet.Free; Doc.Free; end;

  // mixed positive + negative sibling margins collapse to positive + negative (CSS2.1 §8.3.1): 10 + (-5) = 5
  Sheet := TGpCss.ParseStyleSheet(
    '#root { display: block; margin: 0; padding: 0; border: 0; width: 800px; }' +
    '.a { display: block; margin: 0; padding: 0; border: 0; height: 50px; margin-bottom: 10px; }' +
    '.b { display: block; margin: 0; padding: 0; border: 0; height: 50px; margin-top: -5px; }');
  Sheets := TArray<TGpCssStyleSheet>.Create(Sheet);
  Doc := TGpDocument.Parse('<div id="root"><div class="a">a</div><div class="b">b</div></div>');
  try
    var Bn := BuildBoxTracked(Doc.QuerySelector('#root'), Sheets);
    TGpLayout.LayoutBlock(Bn, 800, 0, 0);
    var N0 := Bn.Child(0).Rect; var N1 := Bn.Child(1).Rect;
    Check(Abs((N1.Top - N0.Top - N0.Height) - 5) < 0.01, 'mixed positive+negative collapse'); // maxPos10 + minNeg-5 = 5
  finally Sheet.Free; Doc.Free; end;

  // both-negative sibling margins collapse to the MOST NEGATIVE, not summed (CSS2.1 §8.3.1): min(-5,-10) = -10
  Sheet := TGpCss.ParseStyleSheet(
    '#root { display: block; margin: 0; padding: 0; border: 0; width: 800px; }' +
    '.a { display: block; margin: 0; padding: 0; border: 0; height: 50px; margin-bottom: -5px; }' +
    '.b { display: block; margin: 0; padding: 0; border: 0; height: 50px; margin-top: -10px; }');
  Sheets := TArray<TGpCssStyleSheet>.Create(Sheet);
  Doc := TGpDocument.Parse('<div id="root"><div class="a">a</div><div class="b">b</div></div>');
  try
    var Bnn := BuildBoxTracked(Doc.QuerySelector('#root'), Sheets);
    TGpLayout.LayoutBlock(Bnn, 800, 0, 0);
    var NN0 := Bnn.Child(0).Rect; var NN1 := Bnn.Child(1).Rect;
    Check(Abs((NN1.Top - NN0.Top - NN0.Height) + 10) < 0.01, 'both-negative collapse to most negative'); // -10 not -15
  finally Sheet.Free; Doc.Free; end;

  // ---- min-width/max-width + min-height/max-height clamping (staged px; min wins; none/auto=no bound) ----
  var ClampCSS :=
    '#root { display: block; margin: 0; padding: 0; border: 0; width: 800px; }' +
    '.a { display: block; margin: 0; padding: 0; border: 0; }';
  // max-width clamps content width; max-height clamps content height
  Sheet := TGpCss.ParseStyleSheet(ClampCSS + ' .a { width: 500px; max-width: 200px; height: 500px; max-height: 100px; }');
  Sheets := TArray<TGpCssStyleSheet>.Create(Sheet);
  Doc := TGpDocument.Parse('<div id="root"><div class="a">a</div></div>');
  try
    var Bx := BuildBoxTracked(Doc.QuerySelector('#root'), Sheets);
    TGpLayout.LayoutBlock(Bx, 800, 0, 0);
    var X0 := Bx.Child(0).Rect;
    Check(Abs(X0.Width - 200) < 0.01, 'max-width clamps'); // 500 -> 200
    Check(Abs(X0.Height - 100) < 0.01, 'max-height clamps'); // 500 -> 100
  finally Sheet.Free; Doc.Free; end;

  // min-width / min-height force larger size
  Sheet := TGpCss.ParseStyleSheet(ClampCSS + ' .a { width: 50px; min-width: 200px; height: 10px; min-height: 100px; }');
  Sheets := TArray<TGpCssStyleSheet>.Create(Sheet);
  Doc := TGpDocument.Parse('<div id="root"><div class="a">a</div></div>');
  try
    var Bmn := BuildBoxTracked(Doc.QuerySelector('#root'), Sheets);
    TGpLayout.LayoutBlock(Bmn, 800, 0, 0);
    var N0 := Bmn.Child(0).Rect;
    Check(Abs(N0.Width - 200) < 0.01, 'min-width forces'); // 50 -> 200
    Check(Abs(N0.Height - 100) < 0.01, 'min-height forces'); // 10 -> 100
  finally Sheet.Free; Doc.Free; end;

  // CSS order: min wins over max when min > max
  Sheet := TGpCss.ParseStyleSheet(ClampCSS + ' .a { width: 50px; min-width: 200px; max-width: 100px; height: 50px; }');
  Sheets := TArray<TGpCssStyleSheet>.Create(Sheet);
  Doc := TGpDocument.Parse('<div id="root"><div class="a">a</div></div>');
  try
    var Bmx := BuildBoxTracked(Doc.QuerySelector('#root'), Sheets);
    TGpLayout.LayoutBlock(Bmx, 800, 0, 0);
    Check(Abs(Bmx.Child(0).Rect.Width - 200) < 0.01, 'min-width wins over max-width');
  finally Sheet.Free; Doc.Free; end;

  // no bound: max-width none / max-height none leave size unchanged
  Sheet := TGpCss.ParseStyleSheet(ClampCSS + ' .a { width: 300px; max-width: none; height: 70px; max-height: none; }');
  Sheets := TArray<TGpCssStyleSheet>.Create(Sheet);
  Doc := TGpDocument.Parse('<div id="root"><div class="a">a</div></div>');
  try
    var Bnn := BuildBoxTracked(Doc.QuerySelector('#root'), Sheets);
    TGpLayout.LayoutBlock(Bnn, 800, 0, 0);
    var NN0 := Bnn.Child(0).Rect;
    Check(Abs(NN0.Width - 300) < 0.01, 'max-width none no clamp');
    Check(Abs(NN0.Height - 70) < 0.01, 'max-height none no clamp');
  finally Sheet.Free; Doc.Free; end;

  // ---- box-sizing: content-box (default) vs border-box (staged px; min/max still on content) ----
  // 100x80 declared; padding 10; border 5. content-box -> border box 130x110; border-box -> border box 100x80
  var BSBase :=
    '#root { display: block; margin: 0; padding: 0; border: 0; width: 800px; }' +
    '.a { display: block; margin: 0; width: 100px; height: 80px; padding: 10px; border: 5px solid black; }';
  // default content-box
  Sheet := TGpCss.ParseStyleSheet(BSBase);
  Sheets := TArray<TGpCssStyleSheet>.Create(Sheet);
  Doc := TGpDocument.Parse('<div id="root"><div class="a">a</div></div>');
  try
    var Bc0 := BuildBoxTracked(Doc.QuerySelector('#root'), Sheets);
    TGpLayout.LayoutBlock(Bc0, 800, 0, 0);
    var CB0 := Bc0.Child(0).Rect;
    // repo rect semantics: width=content+padding (no border); height=content+padding+border
    Check(Abs(CB0.Width - 120) < 0.01, 'content-box width = content + padding'); // 100 + 20
    Check(Abs(CB0.Height - 110) < 0.01, 'content-box height adds padding+border'); // 80 + 20 + 10
  finally Sheet.Free; Doc.Free; end;

  // border-box
  Sheet := TGpCss.ParseStyleSheet(BSBase + ' .a { box-sizing: border-box; }');
  Sheets := TArray<TGpCssStyleSheet>.Create(Sheet);
  Doc := TGpDocument.Parse('<div id="root"><div class="a">a</div></div>');
  try
    var BbBox1 := BuildBoxTracked(Doc.QuerySelector('#root'), Sheets);
    TGpLayout.LayoutBlock(BbBox1, 800, 0, 0);
    var BbRect1 := BbBox1.Child(0).Rect;
    Check(Abs(BbRect1.Width - 100) < 0.01, 'border-box width includes padding+border'); // total 100
    Check(Abs(BbRect1.Height - 80) < 0.01, 'border-box height includes padding+border'); // total 80
  finally Sheet.Free; Doc.Free; end;

  // border-box with no explicit width still fills containing (auto) and no-op for height:auto
  Sheet := TGpCss.ParseStyleSheet(
    '#root { display: block; margin: 0; padding: 0; border: 0; width: 800px; }' +
    '.a { display: block; margin: 0; padding: 10px; border: 5px solid black; box-sizing: border-box; height: 50px; }');
  Sheets := TArray<TGpCssStyleSheet>.Create(Sheet);
  Doc := TGpDocument.Parse('<div id="root"><div class="a">a</div></div>');
  try
    var BbBox2 := BuildBoxTracked(Doc.QuerySelector('#root'), Sheets);
    TGpLayout.LayoutBlock(BbBox2, 800, 0, 0);
    var BbRect2 := BbBox2.Child(0).Rect;
    Check(Abs(BbRect2.Height - 50) < 0.01, 'border-box auto width + declared height'); // height total 50
    Check(BbRect2.Width > 700, 'auto width still fills containing');
  finally Sheet.Free; Doc.Free; end;

  // ---- horizontal auto margins (CSS2.1 §10.3.3; staged px; only when width declared) ----
  // containing 800; child width 100; no padding/border on child; AX=0
  var AutoCSS := '#root { display: block; margin: 0; padding: 0; border: 0; width: 800px; } .a { display: block; width: 100px; height: 50px; padding: 0; border: 0; }';
  // margin-left:auto + margin-right:auto -> centered
  Sheet := TGpCss.ParseStyleSheet(AutoCSS + ' .a { margin-left: auto; margin-right: auto; }');
  Sheets := TArray<TGpCssStyleSheet>.Create(Sheet);
  Doc := TGpDocument.Parse('<div id="root"><div class="a">a</div></div>');
  try
    var Bac := BuildBoxTracked(Doc.QuerySelector('#root'), Sheets);
    TGpLayout.LayoutBlock(Bac, 800, 0, 0);
    var AC := Bac.Child(0).Rect;
    Check(Abs(AC.Left - 350) < 0.01, 'both auto margins center'); // (800-100)/2
    Check(Abs(AC.Width - 100) < 0.01, 'auto margin width unchanged');
  finally Sheet.Free; Doc.Free; end;

  // margin-left:auto only -> push to right edge
  Sheet := TGpCss.ParseStyleSheet(AutoCSS + ' .a { margin-left: auto; margin-right: 0; }');
  Sheets := TArray<TGpCssStyleSheet>.Create(Sheet);
  Doc := TGpDocument.Parse('<div id="root"><div class="a">a</div></div>');
  try
    var Bal := BuildBoxTracked(Doc.QuerySelector('#root'), Sheets);
    TGpLayout.LayoutBlock(Bal, 800, 0, 0);
    Check(Abs(Bal.Child(0).Rect.Left - 700) < 0.01, 'margin-left auto pushes right'); // 800-100
  finally Sheet.Free; Doc.Free; end;

  // margin-right:auto only -> left edge (no visual shift)
  Sheet := TGpCss.ParseStyleSheet(AutoCSS + ' .a { margin-left: 0; margin-right: auto; }');
  Sheets := TArray<TGpCssStyleSheet>.Create(Sheet);
  Doc := TGpDocument.Parse('<div id="root"><div class="a">a</div></div>');
  try
    var Bar := BuildBoxTracked(Doc.QuerySelector('#root'), Sheets);
    TGpLayout.LayoutBlock(Bar, 800, 0, 0);
    Check(Abs(Bar.Child(0).Rect.Left - 0) < 0.01, 'margin-right auto pushes left / no shift');
  finally Sheet.Free; Doc.Free; end;

  // auto margins ignored when width is auto (fills containing)
  Sheet := TGpCss.ParseStyleSheet('#root { display: block; margin: 0; padding: 0; border: 0; width: 800px; } .a { display: block; height: 50px; padding: 0; border: 0; margin-left: auto; margin-right: auto; }');
  Sheets := TArray<TGpCssStyleSheet>.Create(Sheet);
  Doc := TGpDocument.Parse('<div id="root"><div class="a">a</div></div>');
  try
    var Baa := BuildBoxTracked(Doc.QuerySelector('#root'), Sheets);
    TGpLayout.LayoutBlock(Baa, 800, 0, 0);
    var AA := Baa.Child(0).Rect;
    Check(Abs(AA.Left - 0) < 0.01, 'auto margins no-op when width auto');
    Check(AA.Width >= 799, 'auto width fills containing');
  finally Sheet.Free; Doc.Free; end;

  // ---- position:relative (staged px; shift own rect; siblings/flow unaffected; no subtree shift; no %) ----
  var RelBase :=
    '#root { display: block; margin: 0; padding: 0; border: 0; width: 800px; }' +
    '.a { display: block; width: 100px; height: 50px; margin: 0; padding: 0; border: 0; }' +
    '.b { display: block; width: 100px; height: 50px; margin: 0; padding: 0; border: 0; }';
  // top/left shift; sibling after uses unshifted normal-flow position
  Sheet := TGpCss.ParseStyleSheet(RelBase + ' .a { position: relative; top: 10px; left: 5px; }');
  Sheets := TArray<TGpCssStyleSheet>.Create(Sheet);
  Doc := TGpDocument.Parse('<div id="root"><div class="a">a</div><div class="b">b</div></div>');
  try
    var Br := BuildBoxTracked(Doc.QuerySelector('#root'), Sheets);
    TGpLayout.LayoutBlock(Br, 800, 0, 0);
    var RA := Br.Child(0).Rect; var RB := Br.Child(1).Rect;
    Check(Abs(RA.Left - 5) < 0.01, 'relative left shifts own rect');
    Check(Abs(RA.Top - 10) < 0.01, 'relative top shifts own rect');
    Check(Abs(RA.Width - 100) < 0.01, 'relative width unchanged');
    Check(Abs(RB.Top - 50) < 0.01, 'sibling flow unaffected by relative'); // unshifted a bottom=50
  finally Sheet.Free; Doc.Free; end;

  // right/bottom shift opposite direction; left/top win over right/bottom; position:static no shift
  Sheet := TGpCss.ParseStyleSheet(RelBase + ' .a { position: relative; right: 5px; bottom: 10px; }');
  Sheets := TArray<TGpCssStyleSheet>.Create(Sheet);
  Doc := TGpDocument.Parse('<div id="root"><div class="a">a</div><div class="b">b</div></div>');
  try
    var Brb := BuildBoxTracked(Doc.QuerySelector('#root'), Sheets);
    TGpLayout.LayoutBlock(Brb, 800, 0, 0);
    var RB0 := Brb.Child(0).Rect;
    Check(Abs(RB0.Left + 5) < 0.01, 'relative right shifts left');
    Check(Abs(RB0.Top + 10) < 0.01, 'relative bottom shifts up');
  finally Sheet.Free; Doc.Free; end;

  Sheet := TGpCss.ParseStyleSheet(RelBase + ' .a { position: static; top: 10px; left: 5px; }');
  Sheets := TArray<TGpCssStyleSheet>.Create(Sheet);
  Doc := TGpDocument.Parse('<div id="root"><div class="a">a</div><div class="b">b</div></div>');
  try
    var Bs := BuildBoxTracked(Doc.QuerySelector('#root'), Sheets);
    TGpLayout.LayoutBlock(Bs, 800, 0, 0);
    var S0 := Bs.Child(0).Rect;
    Check(Abs(S0.Left - 0) < 0.01, 'position static no shift left');
    Check(Abs(S0.Top - 0) < 0.01, 'position static no shift top');
  finally Sheet.Free; Doc.Free; end;

  // ---- width percentage (staged; % of containing width; CSS2.1) ----
  // containing 800; child width:50% -> content 400; no padding/border
  Sheet := TGpCss.ParseStyleSheet('#root { display: block; margin: 0; padding: 0; border: 0; width: 800px; } .a { display: block; width: 50%; height: 50px; margin: 0; padding: 0; border: 0; }');
  Sheets := TArray<TGpCssStyleSheet>.Create(Sheet);
  Doc := TGpDocument.Parse('<div id="root"><div class="a">a</div></div>');
  try
    var Bp := BuildBoxTracked(Doc.QuerySelector('#root'), Sheets);
    TGpLayout.LayoutBlock(Bp, 800, 0, 0);
    Check(Abs(Bp.Child(0).Rect.Width - 400) < 0.01, 'width 50% of containing'); // 800 * 0.5
  finally Sheet.Free; Doc.Free; end;

  // width 100% + containing 800 -> 800; px still works; auto fills
  Sheet := TGpCss.ParseStyleSheet('#root { display: block; margin: 0; padding: 0; border: 0; width: 800px; } .a { display: block; width: 100%; height: 50px; margin: 0; padding: 0; border: 0; }');
  Sheets := TArray<TGpCssStyleSheet>.Create(Sheet);
  Doc := TGpDocument.Parse('<div id="root"><div class="a">a</div></div>');
  try
    var Bp1 := BuildBoxTracked(Doc.QuerySelector('#root'), Sheets);
    TGpLayout.LayoutBlock(Bp1, 800, 0, 0);
    Check(Abs(Bp1.Child(0).Rect.Width - 800) < 0.01, 'width 100% of containing');
  finally Sheet.Free; Doc.Free; end;

  for var BuiltBox in GBuiltBoxes do
    BuiltBox.Free;
  GBuiltBoxes := nil;

  Writeln('GpLayoutTests PASS');
end.

