{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpLayout37bTests;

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
  Gp.Svg.Paint in '..\..\src\Gp.Render\Gp.Svg.Paint.pas',
  Gp.Svg.Filter in '..\..\src\Gp.Render\Gp.Svg.Filter.pas',
  Gp.Render in '..\..\src\Gp.Render\Gp.Render.pas',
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

function LayoutDoc(const AHtml, ACss: string; const AViewportH: Double = -1;
  const AX: Double = 0; const AY: Double = 0): TGpBox;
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
    TGpLayout.LayoutBlock(Result, 800, AX, AY, AViewportH);
  finally
    Sheet.Free;
    Doc.Free;
  end;
end;

function RenderDoc(const AHtml, ACss: string; out ABox: TGpBox): TGpDisplayList;
// Builds + lays out + renders while the document is alive. Box Element
// pointers are borrowed and every layout pass dereferences them (frame/
// replaced + img checks, SVG/table attribute reads), so a document must
// outlive all layout/render passes over its box tree; afterwards only
// box-local data (Kind/Rect/Child) may be read, and the tree may be freed.
var
  Doc: TGpDocument;
  Sheet: TGpCssStyleSheet;
  Sheets: TArray<TGpCssStyleSheet>;
begin
  Doc := TGpDocument.Parse(AHtml);
  Sheet := TGpCss.ParseStyleSheet(ACss);
  Sheets := TArray<TGpCssStyleSheet>.Create(Sheet);
  try
    ABox := BuildBox(Doc.QuerySelector('#root'), Sheets);
    TGpLayout.LayoutBlock(ABox, 800, 0, 0);
    Result := TGpRender.BuildDisplayList(ABox);
  finally
    Sheet.Free;
    Doc.Free;
  end;
end;

procedure CollectByKind(const ABox: TGpBox; const AKind: TGpBoxKind; var AOut: TArray<TGpBox>);
var
  I: Integer;
begin
  if ABox.Kind = AKind then
  begin
    SetLength(AOut, Length(AOut) + 1);
    AOut[High(AOut)] := ABox;
  end;
  for I := 0 to ABox.ChildCount - 1 do
    CollectByKind(ABox.Child(I), AKind, AOut);
end;

function FindByTag(const ABox: TGpBox; const ATag: string): TGpBox;
var
  I: Integer;
begin
  Result := nil;
  if (ABox.Element <> nil) and (SameText(ABox.Element.LocalName, ATag) or SameText(ABox.Element.TagName, ATag)) then
    Exit(ABox);
  for I := 0 to ABox.ChildCount - 1 do
  begin
    Result := FindByTag(ABox.Child(I), ATag);
    if Result <> nil then
      Exit;
  end;
end;

procedure CheckMathLayout;
begin
  var Doc := TGpDocument.Parse('<div id="root"><math mathsize="24px">' +
    '<mo>(</mo><mfrac linethickness="2px" mathcolor="red"><msubsup><mi>x</mi><mn>1</mn><mn>2</mn></msubsup>' +
    '<mroot><mspace width="18px" height="14px" depth="3px"/><mn>3</mn></mroot></mfrac><mo>)</mo>' +
    '<mover><mspace width="48px" height="8px"/><mo accent="true">&#x2192;</mo></mover>' +
    '</math> tail</div>');
  var Sheet := TGpCss.ParseStyleSheet('#root {display:block} math {font-size:20px} ');
  try
    var Root := BuildBox(Doc.GetElementById('root'), [Sheet]);
    TGpLayout.LayoutBlock(Root, 400, 0, 0);
    var Math := FindByTag(Root, 'math');
    var Fraction := FindByTag(Math, 'mfrac');
    var Scripts := Fraction.Child(0);
    var Radical := Fraction.Child(1);
    Check(Fraction.ChildCount = 2, '37k fraction keeps numerator and denominator');
    CheckNear(Fraction.MathRule.Height, 2, '37k resolves explicit fraction bar thickness');
    Check((Scripts.Rect.Bottom < Fraction.MathRule.Top) and (Radical.Rect.Top > Fraction.MathRule.Bottom),
      '37k fraction puts its children on opposite sides of the bar');
    CheckNear(Scripts.Rect.Left + Scripts.Rect.Width / 2, Radical.Rect.Left + Radical.Rect.Width / 2,
      '37k fraction horizontally centers both operands');
    var Identifier := Scripts.Child(0).Child(0).TextFragment(0);
    var Subscript := Scripts.Child(1).Child(0).TextFragment(0);
    var Superscript := Scripts.Child(2).Child(0).TextFragment(0);
    var Baseline := Identifier.Rect.Top + Identifier.BaselineOffset;
    CheckNear(Identifier.FontSizePx, 20 * 0.71, '37k CSS font size overrides mathsize');
    Check(Identifier.MathItalic and (Subscript.FontSizePx < Identifier.FontSizePx) and
      (Subscript.Rect.Top + Subscript.BaselineOffset > Baseline) and
      (Superscript.Rect.Top + Superscript.BaselineOffset < Baseline), '37k measures scripts around an italic identifier');
    Check(not Radical.MathRule.IsEmpty and (Radical.MathRule.Bottom < Radical.Child(0).Rect.Top) and
      (Radical.Child(1).Child(0).TextFragment(0).FontSizePx < Subscript.FontSizePx),
      '37k indexed root draws an overbar and uses a smaller degree');
    Check(Math.Child(0).Child(0).TextFragment(0).ScaleY > 1, '37k row stretches the opening fence around the fraction');
    Check(Math.Child(2).Child(0).TextFragment(0).ScaleY > 1, '37k row stretches the closing fence around the fraction');
    var Accent := Math.Child(3).Child(1).Child(0).TextFragment(0);
    Check(Accent.ScaleX > 1, '37k stretches a horizontal operator over its base');
    var Tail := Root.Child(Root.ChildCount - 1).TextFragment(0);
    CheckNear(Tail.Rect.Top + Tail.BaselineOffset, Math.Child(3).Child(0).Rect.Bottom,
      '37k inline formula shares the surrounding text baseline');
    var List := TGpRender.BuildDisplayList(Root);
    var PaintedRule := False;
    var StretchedGlyphs := 0;
    for var Index := 0 to List.Count - 1 do
    begin
      var Item := List.Item(Index);
      PaintedRule := PaintedRule or ((Item.Kind = gpRenderBackground) and (Item.Tag = 'mfrac') and
        (Item.Rect.Top = Fraction.MathRule.Top) and (Item.Color = 'red'));
      if (Item.Kind = gpRenderSvgShape) and (Item.Tag = 'mo') and (Length(Item.SvgContours) > 0) then
        Inc(StretchedGlyphs);
    end;
    Check(PaintedRule, '37k paints a fraction rule using mathcolor');
    Check(StretchedGlyphs = 3, '37k emits vector outlines for both fences and the stretched accent');
    var Before := Fraction.MathRule;
    TGpLayout.LayoutBlock(Root, 400, 20, 30);
    CheckNear(Fraction.MathRule.Left, Before.Left + 20, '37k relayout translates the fraction rule horizontally');
    CheckNear(Fraction.MathRule.Top, Before.Top + 30, '37k relayout translates the fraction rule vertically');
  finally
    Sheet.Free;
    Doc.Free;
  end;

  var Root := LayoutDoc('<div id="root"><math display="block" dir="rtl"><mmultiscripts>' +
    '<mspace width="20px" height="20px"/><mspace width="10px" height="4px"/><none/>' +
    '<mprescripts/><none/><mspace width="8px" height="5px"/>' +
    '</mmultiscripts></math></div>', '#root {display:block}');
  var Math := Root.Child(0);
  var Tensor := Math.Child(0);
  var Base := Tensor.Child(0);
  CheckNear(Tensor.Rect.Left + Tensor.Rect.Width / 2, Math.Rect.Width / 2, '37k centers display math');
  Check((Tensor.Child(1).Rect.Right <= Base.Rect.Left) and (Tensor.Child(5).Rect.Left >= Base.Rect.Right),
    '37k puts pre- and post-scripts on the correct sides in RTL');
end;

var
  Root: TGpBox;
  DL: TGpDisplayList;
  DocG: TGpDocument;
  SheetG: TGpCssStyleSheet;
  SheetsG: TArray<TGpCssStyleSheet>;
  I, ClipCount: Integer;

begin
  ReportMemoryLeaksOnShutdown := True;

  // ---- 37.f absolute in positioned ancestor (CB = padding box) ----
  Root := LayoutDoc(
    '<div id="root"><div class="a"></div><div class="b"></div><div class="c"></div></div>',
    '#root { display: block; position: relative; width: 400px; height: 200px; margin: 0; padding: 0; border: 0; }' +
    '.a { position: absolute; left: 10px; top: 20px; width: 50px; height: 30px; margin: 0; padding: 0; border: 0; }' +
    '.b { position: absolute; right: 10px; bottom: 20px; width: 50px; height: 30px; margin: 0; padding: 0; border: 0; }' +
    '.c { position: absolute; left: 25%; top: 10px; width: 10px; height: 10px; margin: 0; padding: 0; border: 0; }');
  CheckNear(Root.Child(0).Rect.Left, 10, '37f abs left inset');
  CheckNear(Root.Child(0).Rect.Top, 20, '37f abs top inset');
  CheckNear(Root.Child(1).Rect.Left, 340, '37f abs right inset');
  CheckNear(Root.Child(1).Rect.Top, 150, '37f abs bottom inset');
  CheckNear(Root.Child(2).Rect.Left, 100, '37f abs percent left of CB');

  // ---- 37.f absolute without positioned ancestor -> initial containing block ----
  Root := LayoutDoc(
    '<div id="root"><div class="a"></div></div>',
    '#root { display: block; width: 400px; height: 100px; margin: 0; padding: 0; border: 0; }' +
    '.a { position: absolute; left: 5px; top: 6px; width: 10px; height: 10px; margin: 0; padding: 0; border: 0; }');
  CheckNear(Root.Child(0).Rect.Left, 5, '37f abs initial CB left');
  CheckNear(Root.Child(0).Rect.Top, 6, '37f abs initial CB top');
  CheckNear(Root.Rect.Height, 100, '37f abs does not grow parent');

  // ---- 37.f fixed + sticky ----
  Root := LayoutDoc(
    '<div id="root"><div class="a"></div><div class="s"></div></div>',
    '#root { display: block; position: relative; width: 400px; height: 200px; margin: 0; padding: 0; border: 0; }' +
    '.a { position: fixed; left: 7px; top: 8px; width: 10px; height: 10px; margin: 0; padding: 0; border: 0; }' +
    '.s { display: block; position: sticky; top: 5px; height: 12px; margin: 0; padding: 0; border: 0; }');
  CheckNear(Root.Child(0).Rect.Left, 7, '37f fixed left (viewport)');
  CheckNear(Root.Child(0).Rect.Top, 8, '37f fixed top (viewport)');
  CheckNear(Root.Child(1).Rect.Top, 5, '37f sticky moves to the viewport inset');

  Root := LayoutDoc(
    '<div id="root"><div class="before"></div><div class="wrap"><div class="abs">aaaa' +
    '<div class="inner"></div></div></div><div class="after"></div></div>',
    '#root { display: block; position: relative; width: 200px; height: 100px; padding: 10px; border: 4px solid;' +
    ' font-size: 20px; line-height: 20px; } .before { display: block; height: 30px; }' +
    '.wrap { display: block; margin-left: 12px; padding-top: 5px; } .after { display: block; height: 10px; }' +
    '.abs { display: block; position: absolute; }' +
    '.inner { display: block; position: absolute; right: 0; bottom: 0; width: 5px; height: 5px; }');
  CheckNear(Root.Child(1).Child(0).Rect.Left, 26, '37f static position is in the immediate flow container');
  CheckNear(Root.Child(1).Child(0).Rect.Top, 49, '37f static position follows preceding flow');
  CheckNear(Root.Child(1).Child(0).Rect.Width, 40, '37f auto-width absolute box shrinks to fit');
  CheckNear(Root.Child(1).Child(0).Child(1).Rect.Left, 61, '37f nested absolute uses final ancestor geometry');
  CheckNear(Root.Child(2).Rect.Top, 49, '37f static placeholder consumes no flow height');

  Root := LayoutDoc(
    '<div id="root">aa<span class="abs"></span>bb</div>',
    '#root { display: block; width: 120px; font-size: 20px; line-height: 20px; }' +
    '.abs { display: inline; position: absolute; width: 25px; height: 25px; }');
  CheckNear(Root.Child(1).Rect.Left, 20, '37f inline static position uses the actual line cursor');
  CheckNear(Root.Child(2).TextFragment(0).Rect.Left, 20, '37f inline placeholder leaves following text in place');
  CheckNear(Root.Rect.Height, 20, '37f inline placeholder adds no line height');

  Root := LayoutDoc(
    '<div id="root"><div class="a"></div><div class="f"></div></div>',
    '#root { display: block; width: 120px; height: 50px; }' +
    '.a { position: absolute; left: 10%; bottom: 10%; width: 50%; height: 10px; }' +
    '.f { position: fixed; right: 5%; bottom: 0; width: 20px; height: 10px; }',
    180, 10, 20);
  CheckNear(Root.Child(0).Rect.Left, 90, '37f initial CB uses supplied viewport width and origin');
  CheckNear(Root.Child(0).Rect.Top, 172, '37f initial CB percentage uses viewport height, not root height');
  CheckNear(Root.Child(0).Rect.Width, 400, '37f absolute percentage width uses the viewport');
  CheckNear(Root.Child(1).Rect.Left, 750, '37f fixed right inset uses viewport width');
  CheckNear(Root.Child(1).Rect.Top, 190, '37f fixed bottom uses viewport height and origin');

  Root := LayoutDoc(
    '<div id="root"><div class="rel"><div class="kid"></div><div class="fixed"></div></div>' +
    '<div class="after"></div></div>',
    '#root { display: block; width: 200px; height: 200px; }' +
    '.rel { display: block; position: relative; left: 10%; top: 5px; width: 80px; height: 60px;' +
    ' padding: 5px; border: 2px solid; transform: translate(0px, 0px); }' +
    '.kid { display: block; height: 10px; } .after { display: block; height: 10px; }' +
    '.fixed { position: fixed; right: 0; bottom: 0; width: 12px; height: 10px; }');
  CheckNear(Root.Child(0).Child(0).Rect.Left, 27, '37f relative shift moves the subtree');
  CheckNear(Root.Child(0).Child(0).Rect.Top, 12, '37f relative shift moves child y');
  CheckNear(Root.Child(0).Child(1).Rect.Left, 100, '37f transform establishes a fixed padding-box CB');
  CheckNear(Root.Child(0).Child(1).Rect.Top, 67, '37f transformed fixed bottom uses padding-box height');
  Check(not Root.Child(0).Child(1).StartsViewportFixed, '37f locally fixed box scrolls with its containing block');

  Root := LayoutDoc(
    '<div id="root"><div class="stretch"></div><div class="middle"></div><div class="rtl"></div></div>',
    '#root { display: block; position: relative; direction: rtl; width: 200px; height: 100px; }' +
    '.stretch { position: absolute; left: 10px; right: 20px; top: 15px; bottom: 5px; padding: 3px; }' +
    '.middle { position: absolute; inset: 0; width: 40px; height: 20px; margin: auto; }' +
    '.rtl { position: absolute; left: 10px; right: 20px; width: 40px; height: 10px; }');
  CheckNear(Root.Child(0).Rect.Width, 170, '37f opposing insets stretch auto width');
  CheckNear(Root.Child(0).Rect.Height, 80, '37f opposing insets stretch auto height');
  CheckNear(Root.Child(1).Rect.Left, 80, '37f absolute paired auto margins center horizontally');
  CheckNear(Root.Child(1).Rect.Top, 40, '37f absolute paired auto margins center vertically');
  CheckNear(Root.Child(2).Rect.Left, 140, '37f overconstrained RTL abs prefers right');

  Root := LayoutDoc(
    '<div id="root"><div class="flow"></div><div class="abs"></div></div>',
    '#root { display: grid; position: relative; width: 160px; height: 100px; padding: 5px;' +
    ' grid-template-columns: 50px 100px; grid-template-rows: 30px 60px; gap: 10px; }' +
    '.flow { display: block; grid-column: 1; grid-row: 1; }' +
    '.abs { position: absolute; grid-column: 2 / -1; grid-row: 2 / span 1; inset: 0; }');
  CheckNear(Root.Child(1).Rect.Left, 65, '37f grid area determines the absolute CB inline start');
  CheckNear(Root.Child(1).Rect.Top, 45, '37f grid area determines the absolute CB block start');
  CheckNear(Root.Child(1).Rect.Width, 100, '37f absolute stretches inside its grid area');
  CheckNear(Root.Child(1).Rect.Height, 60, '37f absolute grid area uses existing tracks only');

  Root := LayoutDoc(
    '<div id="root"><div class="scope"><div class="anchor"></div><div class="a"></div></div>' +
    '<div class="fallback"></div><div class="ancestor"></div></div>',
    '#root { display: block; position: relative; width: 400px; height: 100px; anchor-name: --host; }' +
    '.scope { display: block; position: relative; width: 200px; anchor-scope: --a; }' +
    '.anchor { display: block; anchor-name: --a; width: 100px; height: 50px; margin-left: 20px; }' +
    '.a { position: absolute; left: anchor(--a 50%); top: anchor(--a bottom);' +
    ' width: anchor-size(--a width); height: 10px; }' +
    '.fallback { position: absolute; left: anchor(--a right, 10%); top: 0; width: 10px; height: 10px; }' +
    '.ancestor { position: absolute; position-anchor: --host; right: anchor(right); bottom: anchor(bottom);' +
    ' width: 10px; height: 10px; }');
  CheckNear(Root.Child(0).Child(1).Rect.Left, 70, '37f named anchor percentage uses its border box');
  CheckNear(Root.Child(0).Child(1).Rect.Top, 50, '37f named anchor edge');
  CheckNear(Root.Child(0).Child(1).Rect.Width, 100, '37f anchor-size resolves width');
  CheckNear(Root.Child(1).Rect.Left, 40, '37f scoped anchor is invisible outside, percentage fallback uses CB');
  CheckNear(Root.Child(2).Rect.Left, 390, '37f position-anchor resolves named ancestor');
  CheckNear(Root.Child(2).Rect.Top, 90, '37f bottom anchor aligns the end edge');

  // ---- 37.f z-index stacking order in the display list ----
  DL := RenderDoc(
    '<div id="root"><div class="a"></div><div class="b"></div><div class="c"></div><div class="d"></div></div>',
    '#root { display: block; width: 400px; margin: 0; padding: 0; border: 0; }' +
    '.a { display: block; position: relative; z-index: 2; height: 40px; margin: 0; padding: 0; border: 0; }' +
    '.b { display: block; height: 10px; margin: 0; padding: 0; border: 0; }' +
    '.c { display: block; position: relative; z-index: -1; height: 20px; margin: 0; padding: 0; border: 0; }' +
    '.d { display: block; position: relative; height: 30px; margin: 0; padding: 0; border: 0; }', Root);
  // order: root, c(-1), b(normal), d(auto), a(+2) — identified by heights
  Check(DL.Count = 5, '37f display list count');
  CheckNear(DL.Item(1).Rect.Height, 20, '37f negative z first');
  CheckNear(DL.Item(2).Rect.Height, 10, '37f normal flow next');
  CheckNear(DL.Item(3).Rect.Height, 30, '37f positioned auto next');
  CheckNear(DL.Item(4).Rect.Height, 40, '37f positive z last');

  DL := RenderDoc(
    '<div id="root"><div class="clip"><div class="fixed"></div><div class="abs"></div></div></div>',
    '#root { display: block; width: 200px; }' +
    '.clip { display: block; position: relative; overflow: hidden; width: 40px; height: 30px; }' +
    '.fixed { position: fixed; left: 100px; top: 0; width: 11px; height: 10px; }' +
    '.abs { position: absolute; left: 100px; top: 0; width: 12px; height: 10px; }', Root);
  ClipCount := 0;
  var SawEscapedFixed := False;
  var SawClippedAbsolute := False;
  for I := 0 to DL.Count - 1 do
    case DL.Item(I).Kind of
      gpRenderClip: Inc(ClipCount);
      gpRenderClipEnd: Dec(ClipCount);
      gpRenderBoxRect:
        if DL.Item(I).Rect.Width = 11 then
          SawEscapedFixed := ClipCount = 0
        else if DL.Item(I).Rect.Width = 12 then
          SawClippedAbsolute := ClipCount = 1;
    end;
  Check(SawEscapedFixed and SawClippedAbsolute and (ClipCount = 0), '37f paint clips follow positioning CBs');

  // ---- 37.g % heights ----
  Root := LayoutDoc(
    '<div id="root"><div class="wrap"><div class="half"></div></div></div>',
    '#root { display: block; margin: 0; padding: 0; border: 0; }' +
    '.wrap { display: block; height: 200px; margin: 0; padding: 0; border: 0; }' +
    '.half { display: block; height: 50%; margin: 0; padding: 0; border: 0; }');
  CheckNear(Root.Child(0).Child(0).Rect.Height, 100, '37g percent height of definite parent');

  Root := LayoutDoc(
    '<div id="root"><div class="wrap"><div class="half"><div class="in"></div></div></div></div>',
    '#root { display: block; margin: 0; padding: 0; border: 0; }' +
    '.wrap { display: block; margin: 0; padding: 0; border: 0; }' +
    '.half { display: block; height: 50%; margin: 0; padding: 0; border: 0; }' +
    '.in { display: block; height: 12px; margin: 0; padding: 0; border: 0; }');
  CheckNear(Root.Child(0).Child(0).Rect.Height, 12, '37g percent height with indefinite parent is auto');

  Root := LayoutDoc(
    '<div id="root"><div class="bounded"><div class="half"></div></div>' +
    '<div class="minimum"></div><div class="last"></div></div>',
    'div { display: block; } #root { height: 200px; }' +
    '.bounded { box-sizing: border-box; height: 100%; max-height: 50%; padding: 10px 0; border: 5px solid; }' +
    '.half { height: 50%; } .minimum { min-height: 40%; max-height: 20%; } .last { height: 10px; }');
  CheckNear(Root.Child(0).Rect.Height, 100, '37g border-box percent max-height');
  CheckNear(Root.Child(0).Child(0).Rect.Height, 35, '37g clamped definite height supplies content-box basis');
  CheckNear(Root.Child(1).Rect.Height, 80, '37g percent min-height wins over max-height');
  CheckNear(Root.Child(2).Rect.Top - Root.Child(1).Rect.Top, 80, '37g empty block with percent minimum advances flow');

  Root := LayoutDoc(
    '<div id="root"><div class="auto"><div class="half"><div class="leaf"></div></div></div></div>',
    'div { display: block; } #root { height: 200px; } .auto { min-height: 50%; }' +
    '.half { height: 50%; min-height: 60%; max-height: 0%; } .leaf { height: 20px; }');
  CheckNear(Root.Child(0).Rect.Height, 100, '37g min-height grows auto block');
  CheckNear(Root.Child(0).Child(0).Rect.Height, 20, '37g constrained auto height remains indefinite for children');

  Root := LayoutDoc(
    '<div id="root"><div class="item"></div><div class="next"></div></div>',
    '#root { display: flex; flex-direction: column; height: 200px; }' +
    '.item { box-sizing: border-box; flex: 0 0 100px; min-height: 60%; padding: 5px; }' +
    '.next { height: 20px; }');
  CheckNear(Root.Child(0).Rect.Height, 120, '37g column flex percent minimum uses border-box sizing');
  CheckNear(Root.Child(1).Rect.Top - Root.Child(0).Rect.Top, 120, '37g column flex positions after the clamped size');

  Root := LayoutDoc(
    '<div id="root"><div class="item"></div></div>',
    '#root { display: grid; height: 200px; grid-template-rows: 80px; align-items: end; }' +
    '.item { height: 100%; max-height: 50%; }');
  CheckNear(Root.Child(0).Rect.Height, 40, '37g grid percent maximum uses the grid area');
  CheckNear(Root.Child(0).Rect.Top - Root.Rect.Top, 40, '37g grid aligns item using the resolved height');

  Root := LayoutDoc('<div id="root"><img width="15" height="100"></div>',
    '#root { display: block; height: 100px; } img { max-height: calc(50% - 10px); }');
  CheckNear(Root.Child(0).Rect.Height, 40, '37g inline replaced max-height resolves calc percentage');

  // ---- 37.g overflow clip + scroll offset ----
  // The document must outlive every layout pass over its box tree: each
  // layout dereferences the boxes' borrowed Element pointers (see the
  // RenderDoc comment), so the ScrollTop relayout below runs before DocG
  // is freed. Freeing it earlier is a use-after-free SafeMM flags at the
  // first `is` check (System.@IsClass reads the freed element's VMT).
  DocG := TGpDocument.Parse(
    '<div id="root"><div class="tall"></div></div>');
  SheetG := TGpCss.ParseStyleSheet(
    '#root { display: block; width: 200px; height: 100px; overflow: hidden; margin: 0; padding: 0; border: 0; }' +
    '.tall { display: block; height: 300px; margin: 0; padding: 0; border: 0; }');
  SheetsG := TArray<TGpCssStyleSheet>.Create(SheetG);
  try
    Root := BuildBox(DocG.QuerySelector('#root'), SheetsG);
    TGpLayout.LayoutBlock(Root, 800, 0, 0);
    DL := TGpRender.BuildDisplayList(Root);
    CheckNear(Root.Rect.Height, 100, '37g overflow container keeps declared height');
    CheckNear(Root.Child(0).Rect.Height, 300, '37g overflowing child extends beyond');
    ClipCount := 0;
    for I := 0 to DL.Count - 1 do
      if DL.Item(I).Kind = gpRenderClip then
        Inc(ClipCount);
    Check(ClipCount = 1, '37g clip item emitted for overflow hidden');

    Root.ScrollTop := 50;
    TGpLayout.LayoutBlock(Root, 800, 0, 0);
    CheckNear(Root.Child(0).Rect.Top, -50, '37g scrollTop shifts content up on relayout');
  finally
    SheetG.Free;
    DocG.Free;
  end;

  DL := RenderDoc('<div id="root"><div></div></div>',
    'div { display: block; } #root { width: 60px; height: 40px; overflow: clip visible; }' +
    '#root > div { width: 100px; height: 100px; }',
    Root);
  Check(Root.OverflowClipAxes = [gpScrollHorizontal], '37g clip/visible keeps the visible axis open');
  Check(Root.ScrollableAxes = [], '37g clip/visible is not a scroll container');
  Check(Pos('axes=x', TGpRender.Dump(DL)) > 0, '37g display list records horizontal clipping');

  Root := LayoutDoc('<div id="root"></div>', '#root { overflow: clip auto; }');
  Check((Root.OverflowFor(gpScrollHorizontal) = 'hidden') and
    (Root.ScrollableAxes = [gpScrollHorizontal, gpScrollVertical]), '37g clip computes to hidden alongside auto');

  DL := RenderDoc('<div id="root"></div>',
    '#root { display: block; width: 60px; height: 40px; overflow-y: scroll; }', Root);
  var SawForcedScrollbar := False;
  for I := 0 to DL.Count - 1 do
    if DL.Item(I).Kind = gpRenderScrollbar then
    begin
      SawForcedScrollbar := DL.Item(I).Tag = 'v';
      CheckNear(DL.Item(I).ThumbRect.Height, DL.Item(I).Rect.Height, '37g forced scrollbar without overflow');
    end;
  Check(SawForcedScrollbar, '37g scroll forces a bar on its axis without overflow');

  // ---- 37.h fixed table layout ----
  Root := LayoutDoc(
    '<div id="root"><div class="row"><div class="c1"></div><div class="c2"></div></div><div class="row"><div class="c3"></div></div></div>',
    '#root { display: table; table-layout: fixed; width: 300px; margin: 0; padding: 0; border: 0; }' +
    '.row { display: table-row; }' +
    '.c1 { display: table-cell; width: 100px; height: 10px; margin: 0; padding: 0; border: 0; }' +
    '.c2 { display: table-cell; height: 30px; margin: 0; padding: 0; border: 0; }' +
    '.c3 { display: table-cell; height: 5px; margin: 0; padding: 0; border: 0; }');
  Check(Root.Kind = gpBoxTableWrapper, '37h table wrapper kind');
  var TableBox := Root.TableGrid;
  Check((TableBox <> nil) and (TableBox.Kind = gpBoxTable), '37h inner table grid');
  CheckNear(TableBox.Child(0).Child(0).Rect.Width, 100, '37h fixed first column from first row');
  CheckNear(TableBox.Child(0).Child(1).Rect.Width, 200, '37h fixed remaining column gets leftover');
  CheckNear(TableBox.Child(0).Child(1).Rect.Left, 100, '37h fixed second column left');
  CheckNear(TableBox.Child(1).Rect.Top, 30, '37h row height is max cell height');
  CheckNear(Root.Rect.Height, 35, '37h table auto height sums rows');

  // ---- 37.h auto table layout (preferred widths from cell content) ----
  Root := LayoutDoc(
    '<div id="root"><div class="row"><div class="a"><div class="in50"></div></div><div class="b"><div class="in150"></div></div></div></div>',
    '#root { display: table; width: 200px; margin: 0; padding: 0; border: 0; }' +
    '.row { display: table-row; }' +
    '.a, .b { display: table-cell; margin: 0; padding: 0; border: 0; }' +
    '.in50 { display: block; width: 50px; height: 10px; } .in150 { display: block; width: 150px; height: 10px; }');
  TableBox := Root.TableGrid;
  CheckNear(TableBox.Child(0).Child(0).Rect.Width, 50, '37h auto column from preferred width');
  CheckNear(TableBox.Child(0).Child(1).Rect.Left, 50, '37h auto second column offset');
  CheckNear(TableBox.Child(0).Child(1).Rect.Width, 150, '37h auto second column width');

  Root := LayoutDoc(
    '<div id="root"><div class="row"><div class="wide" colspan="2"></div><div class="sml"></div></div></div>',
    '#root { display: table; table-layout: fixed; width: 300px; margin: 0; padding: 0; border: 0; }' +
    '.row { display: table-row; }' +
    '.wide { display: table-cell; width: 150px; height: 10px; margin: 0; padding: 0; border: 0; }' +
    '.sml { display: table-cell; height: 10px; margin: 0; padding: 0; border: 0; }');
  TableBox := Root.TableGrid;
  CheckNear(TableBox.Child(0).Child(0).Rect.Width, 150, '37h colspan cell spans two fixed columns');
  CheckNear(TableBox.Child(0).Child(1).Rect.Left, 150, '37h cell after colspan offset');
  CheckNear(TableBox.Child(0).Child(1).Rect.Width, 150, '37h remaining column gets leftover');

  Root := LayoutDoc(
    '<div id="root"><div class="cols"><div class="col" span="2"></div></div>' +
    '<div class="row"><div class="cell wide" colspan="2"></div><div class="cell"></div></div></div>',
    '#root { display:table; table-layout:fixed; width:200px; font-size:10px; border-spacing: .5em 7px; }' +
    '.cols { display:table-column-group; width:40px; } .col { display:table-column; }' +
    '.row { display:table-row; } .cell { display:table-cell; height:10px; margin:50px; }' +
    '.wide { width:150px; max-width:60px; }');
  TableBox := Root.TableGrid;
  CheckNear(TableBox.Child(0).Rect.Width, 85, '37h column group width applies to each spanned column');
  CheckNear(TableBox.Child(0).Child(0).Rect.Width, 85, '37h column box spans both tracks and spacing');
  CheckNear(TableBox.Child(1).Child(0).Rect.Width, 85, '37h fixed column hints take precedence over first-row cell widths');
  CheckNear(TableBox.Child(1).Child(1).Rect.Left, 95, '37h horizontal spacing uses computed first component');
  CheckNear(TableBox.Child(1).Child(1).Rect.Top, 7, '37h vertical spacing uses separate second component');
  CheckNear(Root.Rect.Height, 24, '37h cell margins do not affect the row');

  Root := LayoutDoc(
    '<div id="root"><div class="cell"><div class="content"></div></div>' +
    '<div class="row"><div class="block"></div><div class="cell"></div></div>' +
    '<div class="cell"><div class="content"></div></div></div>',
    '#root { display:table; table-layout:fixed; } .row{ display:table-row; } .cell{ display:table-cell; }' +
    '.block { display:block; width:70px; height:12px; } .content { display:block; width:60px; height:8px; }');
  TableBox := Root.TableGrid;
  Check(TableBox.ChildCount = 3, '37h disjoint runs of bare cells get separate anonymous rows');
  Check(TableBox.Child(0).Child(0).Kind = gpBoxTableCell, '37h anonymous row retains its bare cell');
  Check(TableBox.Child(1).Child(0).Child(0).Kind = gpBoxBlock, '37h anonymous cell preserves block content');
  CheckNear(Root.Rect.Width, 70, '37h fixed mode with auto width falls back to intrinsic auto sizing');
  CheckNear(Root.Rect.Height, 28, '37h anonymous rows keep document order and consume height');

  Root := LayoutDoc(
    '<div id="root"><div class="row"><div class="cell"><div class="small"></div></div>' +
    '<div class="cell"><div class="large"></div></div></div></div>',
    '#root { display:table; width:30px } .row { display:table-row; } .cell { display:table-cell; }' +
    '.small,.large { display:block; height:10px; } .small { width:40px; } .large { width:90px; }');
  CheckNear(Root.Rect.Width, 130, '37h table grows rather than squeezing columns below min-content');
  CheckNear(Root.TableGrid.Child(0).Child(1).Rect.Left, 40, '37h min-content width determines the next track');

  Root := LayoutDoc(
    '<div id="root"><div class="footer"><div class="row"><div class="cell foot"></div></div></div>' +
    '<div class="body"><div class="row"><div class="cell tall" rowspan="0"></div><div class="cell item"></div></div>' +
    '<div class="row"><div class="cell item"></div></div></div>' +
    '<div class="header"><div class="row"><div class="cell head"></div></div></div>' +
    '<div class="cap top"></div><div class="cap bottom"></div></div>',
    '#root { display:table; width:100px; height:60px; border:2px solid; border-spacing:0 4px; }' +
    '.header { display:table-header-group; } .body { display:table-row-group; } .footer { display:table-footer-group; }' +
    '.row { display:table-row; } .cell { display:table-cell; vertical-align:top; } .tall { height:24px; }' +
    '.item { height:8px; } .head { height:5px; } .foot { height:7px; }' +
    '.cap { display:table-caption; height:10px; } .bottom { caption-side:bottom; }');
  TableBox := Root.TableGrid;
  CheckNear(Root.Child(1).Rect.Top, 0, '37h top caption sits outside the grid border');
  CheckNear(TableBox.Rect.Top, 10, '37h grid starts below top caption');
  CheckNear(TableBox.Rect.Height, 64, '37h definite grid height distributes excess height to its rows');
  CheckNear(Root.Child(2).Rect.Top, TableBox.Rect.Bottom, '37h bottom caption follows the grid border');
  CheckNear(Root.Rect.Height, 84, '37h wrapper height includes both captions');
  Check(TableBox.Child(2).Rect.Top < TableBox.Child(1).Rect.Top, '37h header group lays out before body');
  Check(TableBox.Child(0).Rect.Top > TableBox.Child(1).Rect.Top, '37h footer group lays out after body');
  var BodyRows := TableBox.Child(1);
  CheckNear(BodyRows.Child(0).Child(0).Rect.Bottom, BodyRows.Child(1).Rect.Bottom,
    '37h rowspan zero reaches the last row in its group');
  CheckNear(BodyRows.Child(1).Child(0).Rect.Left, BodyRows.Child(0).Child(1).Rect.Left,
    '37h a row-spanning cell reserves its column in following rows');

  Root := LayoutDoc('<div id="root"><span class="cell"><b></b></span></div>',
    '#root { display:block; } .cell { display:table-cell; } b { display:block; width:31px; height:8px; }');
  Check((Root.Child(0).Kind = gpBoxTableWrapper) and (Root.Child(0).TableGrid <> nil),
    '37h orphan cell receives anonymous table and row ancestors');
  CheckNear(Root.Child(0).Rect.Width, 31, '37h anonymous table uses its intrinsic width');

  Root := LayoutDoc('<div id="root"><div class="table"><div class="row"><div class="pct"></div>' +
    '<div class="cell"><div class="content"></div></div></div></div><span>after</span></div>',
    '#root { display:block; } .table { display:inline-table; } .row { display:table-row; }' +
    '.cell,.pct { display:table-cell; height:5px; } .pct { width:50%; }' +
    '.content { display:block; width:40px; height:20px; }');
  CheckNear(Root.Child(0).Rect.Width, 80, '37h auto table accommodates percentage tracks and intrinsic content');
  CheckNear(Root.Child(0).TableGrid.Child(0).Rect.Height, 20,
    '37h cell height declaration does not reduce natural content height');
  Check(Root.Child(1).Rect.Left >= Root.Child(0).Rect.Right, '37h inline-table participates in inline flow');

  // ---- 37.j SVG layout bounds ----
  Root := LayoutDoc(
    '<div id="root"><svg width="200" height="100" viewBox="0 0 100 50"><rect x="10" y="5" width="20" height="10" fill="red"/><circle cx="25" cy="25" r="10" fill="blue"/></svg></div>',
    '#root { display: block; margin: 0; padding: 0; border: 0; } svg { display: block; }');
  Check(Root.ChildCount >= 1, '37j svg box present');
  // shapes identified by kind/order (LayoutDoc frees the document, so
  // box Element pointers must not be dereferenced here)
  var Shapes: TArray<TGpBox> := nil;
  CollectByKind(Root, gpBoxSvgShape, Shapes);
  Check(Length(Shapes) = 2, '37j two shape boxes');
  var RectBox := Shapes[0];
  CheckNear(RectBox.Rect.Left, 20, '37j rect bounds scaled x');
  CheckNear(RectBox.Rect.Top, 10, '37j rect bounds scaled y');
  CheckNear(RectBox.Rect.Width, 40, '37j rect bounds scaled w');
  CheckNear(RectBox.Rect.Height, 20, '37j rect bounds scaled h');
  var CircBox := Shapes[1];
  CheckNear(CircBox.Rect.Left, 30, '37j circle bounds left');
  CheckNear(CircBox.Rect.Top, 30, '37j circle bounds top');
  CheckNear(CircBox.Rect.Width, 40, '37j circle bounds width');

  Root := LayoutDoc(
    '<div id="root"><svg width="100" height="50" viewBox="0 0 100 50"><g transform="translate(10,5)"><rect x="0" y="0" width="10" height="10"/></g><path d="M0,0 L30,0 L30,20 Z" fill="none" stroke="black"/></svg></div>',
    '#root { display: block; margin: 0; padding: 0; border: 0; } svg { display: block; }');
  Shapes := nil;
  CollectByKind(Root, gpBoxSvgShape, Shapes);
  Check(Length(Shapes) = 3, '37j group, rect, path shape boxes');
  RectBox := Shapes[1];
  CheckNear(RectBox.Rect.Left, 10, '37j group translate applied');
  CheckNear(RectBox.Rect.Top, 5, '37j group translate y');
  var PathBox := Shapes[2];
  CheckNear(PathBox.Rect.Width, 30, '37j path bounds width');
  CheckNear(PathBox.Rect.Height, 20, '37j path bounds height');

  Root := LayoutDoc('<div id="root"><svg width="200" viewBox="0 0 100 50">' +
    '<path class="curve" d="M0 0 Q10 30 20 10"/>' +
    '<path class="curve large" d="M0 0 Q10 30 20 10"/>' +
    '<rect class="geo" x="99" width="1" height="1" transform="translate(100 0)"/>' +
    '<ellipse cx="5e0" cy="5" ry="2"/>' +
    '<path class="css-path" d="M0 0 H1"/></svg></div>',
    '#root, svg { display:block } .curve { transform:skewX(45deg) } ' +
    '.large { transform:scale(12) skewX(45deg) } ' +
    '.geo { font-size:5px; x:2em; y:0.25in; width:10mm; height:25%; ' +
    'transform-box:fill-box; transform-origin:right bottom; transform:scale(0.5) } ' +
    '.css-path { d:path("M10 10 H20 V20 Z") }');
  Shapes := nil;
  CollectByKind(Root, gpBoxSvgShape, Shapes);
  Check(Length(Shapes) = 5, '37j.1 geometry boxes');
  CheckNear(Root.Child(0).Rect.Height, 100, '37j.1 root auto height uses viewBox ratio');
  CheckNear(Shapes[0].Rect.Right, 64, '37j.1 exact transformed quadratic x extremum');
  CheckNear(Shapes[0].Rect.Bottom, 36, '37j.1 exact quadratic y extremum');
  Check(Length(Shapes[1].SvgPoints) > Length(Shapes[0].SvgPoints), '37j.1 flattening adapts to magnification');
  CheckNear(Shapes[2].Rect.Left, 20 + 96 / 2.54, '37j.1 CSS geometry and right transform origin');
  CheckNear(Shapes[2].Rect.Top, 48 + 12.5, '37j.1 CSS transform replaces presentation transform');
  CheckNear(Shapes[2].Rect.Width, 96 / 2.54, '37j.1 absolute length in millimeters');
  CheckNear(Shapes[3].Rect.Width, 8, '37j.1 auto ellipse radius uses the other radius');
  CheckNear(Shapes[3].Rect.Left, 6, '37j.1 SVG lengths accept exponents');
  CheckNear(Shapes[4].Rect.Left, 20, '37j.1 CSS d overrides path data');

  Root := LayoutDoc('<div id="root"><svg height="40" viewBox="0 0 80 40">' +
    '<g style="transform-box:fill-box;transform-origin:center;transform:rotate(180deg)">' +
    '<rect x="10" y="10" width="10" height="10" transform="translate(50)" style="transform:none"/>' +
    '<rect x="30" y="20" width="10" height="10"/></g></svg></div>',
    '#root, svg { display:block }');
  Shapes := nil;
  CollectByKind(Root, gpBoxSvgShape, Shapes);
  Check(Length(Shapes) = 3, '37j.1 transformed group and children');
  CheckNear(Root.Child(0).Rect.Width, 80, '37j.1 root auto width uses viewBox ratio');
  CheckNear(Shapes[1].Rect.Left, 30, '37j.1 group rotates around the center of child geometry');
  CheckNear(Shapes[2].Rect.Left, 10, '37j.1 CSS transform none suppresses presentation transform');

  CheckMathLayout;
  for var BuiltBox in GBoxes do
    BuiltBox.Free;
  GBoxes := nil;

  Writeln('GpLayout37bTests PASS');
end.
