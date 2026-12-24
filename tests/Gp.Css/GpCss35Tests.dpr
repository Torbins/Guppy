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

function BuildBox(const AElement: TGpElement; const ASheets: TArray<TGpCssStyleSheet>): TGpBox;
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
  Sheet := TGpCss.ParseStyleSheet(ACss);
  Sheets := TArray<TGpCssStyleSheet>.Create(Sheet);
  try
    Result := BuildBox(Doc.QuerySelector('#root'), Sheets);
    TGpLayout.LayoutBlock(Result, AContainingWidth, 0, 0);
  finally
    Sheet.Free;
    Doc.Free;
  end;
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
  CheckNear(Root.Child(2).Rect.Top, 10, '35 multicol balancing stacks in shortest column');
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

  for var BuiltBox in GBoxes do
    BuiltBox.Free;
  GBoxes := nil;

  Writeln('GpCss35Tests PASS');
end.
