{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpCssCascadeTests;

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

uses
  System.SysUtils,
  Gp.Css in '..\..\src\Gp.Css\Gp.Css.pas',
  Gp.Cssom in '..\..\src\Gp.Css\Gp.Cssom.pas',
  Gp.CssTypedOM in '..\..\src\Gp.Css\Gp.CssTypedOM.pas',
  Gp.Task in '..\..\src\Gp.Base\Gp.Task.pas',
  Gp.Color in '..\..\src\Gp.Base\Gp.Color.pas',
  Gp.Types in '..\..\src\Gp.Base\Gp.Types.pas',
  Gp.Dom in '..\..\src\Gp.Dom\Gp.Dom.pas',
  Gp.Geometry in '..\..\src\Gp.Layout\Gp.Geometry.pas',
  Gp.Dom.Markup in '..\..\src\Gp.Dom\Gp.Dom.Markup.pas',
  Gp.Dom.HtmlElements in '..\..\src\Gp.Dom\Gp.Dom.HtmlElements.pas',
  Gp.EventLoop in '..\..\src\Gp.Base\Gp.EventLoop.pas',
  Gp.Style in '..\..\src\Gp.Style\Gp.Style.pas',
  Gp.Base in '..\..\src\Gp.Base\Gp.Base.pas',
  Gp.Utf8 in '..\..\src\Gp.Base\Gp.Utf8.pas',
  Gp.TextEncoding in '..\..\src\Gp.Base\Gp.TextEncoding.pas',
  Gp.Idna in '..\..\src\Gp.Base\Gp.Idna.pas',
  Gp.IdnaTables in '..\..\src\Gp.Base\Gp.IdnaTables.pas',
  Gp.Punycode in '..\..\src\Gp.Base\Gp.Punycode.pas',
  Gp.Unicode in '..\..\src\Gp.Base\Gp.Unicode.pas',
  Gp.UnicodeTables in '..\..\src\Gp.Base\Gp.UnicodeTables.pas',
  Gp.Url in '..\..\src\Gp.Url\Gp.Url.pas',
  Gp.Html.TreeBuilder in '..\..\src\Gp.Html\Gp.Html.TreeBuilder.pas',
  Gp.Html.Tokenizer in '..\..\src\Gp.Html\Gp.Html.Tokenizer.pas',
  Gp.Collections in '..\..\src\Gp.Base\Gp.Collections.pas',
  Gp.Html.Entities in '..\..\src\Gp.Html\Gp.Html.Entities.pas',
  Gp.Utf16 in '..\..\src\Gp.Base\Gp.Utf16.pas',
  Gp.Events in '..\..\src\Gp.Events\Gp.Events.pas';

procedure Check(Condition: Boolean; const Name: string);
begin
  if not Condition then begin Writeln('FAIL ', Name); Halt(1); end;
end;

var
  Doc: TGpDocument;
  Sheet: TGpCssStyleSheet;
  Sheets: TArray<TGpCssStyleSheet>;
  Ctx: TGpMediaContext;

function Color(const SheetsArr: TArray<TGpCssStyleSheet>): string;
begin Result := TGpCss.GetComputedStyle(Doc.QuerySelector('span'), SheetsArr).GetPropertyValue('color'); end;
function ColorCtx(const SheetsArr: TArray<TGpCssStyleSheet>; const C: TGpMediaContext): string;
begin Result := TGpCss.GetComputedStyleCtx(Doc.QuerySelector('span'), SheetsArr, C).GetPropertyValue('color'); end;

procedure CheckPreparedCascade;
begin
  var Document := TGpDocument.Parse('<body><span id="ITEM" class="CARD other">x</span>');
  var StyleSheet := TGpCss.ParseStyleSheet(
    ':is(span) { display:inline-block } .card { color:red }' +
    '.other, span { color:green } .unmatched, #item { color:blue }' +
    '@media (min-width:600px) { #item, span { color:purple } }' +
    'body > span::before { content:"generated" } #missing { opacity:0.25 }');
  try
    var Element := Document.QuerySelector('span');
    var Styles := TArray<TGpCssStyleSheet>.Create(StyleSheet);
    var Media := TGpCss.DefaultMediaContext;
    var Narrow := Media;
    Narrow.Width := 400;
    TGpCss.WithPreparedCascade(Styles, Media,
      procedure
      begin
        var Computed := TGpCss.GetComputedStyleCtx(Element, Styles, Media);
        Check(Computed.GetPropertyValue('color') = 'purple', 'prepared cascade preserves order and quirks IDs');
        Check(Computed.GetPropertyValue('display') = 'inline-block', 'prepared cascade keeps unindexed selectors');
        Check(TGpCss.GetComputedStyleCtxPseudo(Element, Styles, Media, 'before').HasProperty('content'),
          'prepared cascade keeps pseudo-element rules');
        Check(TGpCss.GetComputedStyleCtx(Element, Styles, Narrow).GetPropertyValue('color') = 'blue',
          'prepared cascade is restricted to its media context');
        TGpCssStyleRule(StyleSheet.Rules[3]).SelectorText := '#missing';
        Check(TGpCss.GetComputedStyleCtx(Element, Styles, Narrow).GetPropertyValue('color') = 'green',
          'selector changes take effect');
        TGpCssStyleRule(StyleSheet.Rules[6]).SelectorText := '#item';
        Check(TGpCss.GetComputedStyleCtx(Element, Styles, Media).GetPropertyValue('opacity') = '0.25',
          'prepared cascade is invalidated on CSSOM mutation');
      end);
  finally
    StyleSheet.Free;
    Document.Free;
  end;
end;

begin
  ReportMemoryLeaksOnShutdown := True;
  CheckPreparedCascade;
  Doc := TGpDocument.Parse('<body><span>x</span></body>');
  try
    // ---- @supports in cascade ----
    Sheet := TGpCss.ParseStyleSheet(
      'span { color: red; }' +
      '@supports (color: blue) { span { color: green; } }' +          // supported -> applies
      '@supports (not-a-real-prop: x) { span { color: purple; } }' +  // unsupported -> ignored
      '@supports not (not-a-real-prop: x) { span { background: y; } }');
    Sheets := TArray<TGpCssStyleSheet>.Create(Sheet);
    Check(Color(Sheets) = 'green', '@supports applies nested');
    Check(TGpCss.GetComputedStyle(Doc.QuerySelector('span'), Sheets).GetPropertyValue('color') <> 'purple', '@supports unknown skipped');
    Check(TGpCss.GetComputedStyle(Doc.QuerySelector('span'), Sheets).GetPropertyValue('background') = 'y', '@supports not');
    Sheet.Free;

    // @supports source order preserved
    Sheet := TGpCss.ParseStyleSheet('@supports (color:red){span{color:a}} span{color:b}');
    Sheets := TArray<TGpCssStyleSheet>.Create(Sheet);
    Check(Color(Sheets) = 'b', '@supports source order'); // later top-level wins
    Sheet.Free;

    // ---- @media in cascade ----
    Sheet := TGpCss.ParseStyleSheet('span { color: red; } @media screen and (min-width: 600px) { span { color: blue; } }');
    Sheets := TArray<TGpCssStyleSheet>.Create(Sheet);

    // default ctx (screen 1024x768)
    Check(Color(Sheets) = 'blue', '@media applies (default ctx)');

    // custom ctx too narrow
    Ctx := Default(TGpMediaContext); Ctx.MediaType := 'screen'; Ctx.Width := 400; Ctx.Height := 600; Ctx.Orientation := 'portrait';
    Check(ColorCtx(Sheets, Ctx) = 'red', '@media not applies when narrow');
    Ctx.Width := 800; Ctx.Orientation := 'landscape';
    Check(ColorCtx(Sheets, Ctx) = 'blue', '@media applies when wide');
    Ctx.MediaType := 'print';
    Check(ColorCtx(Sheets, Ctx) = 'red', '@media type screen vs print');
    Sheet.Free;

    // @media print
    Sheet := TGpCss.ParseStyleSheet('span{color:red} @media print { span { color: blue; } }');
    Sheets := TArray<TGpCssStyleSheet>.Create(Sheet);
    Ctx := Default(TGpMediaContext); Ctx.MediaType := 'print';
    Check(ColorCtx(Sheets, Ctx) = 'blue', '@media print');
    Ctx.MediaType := 'screen';
    Check(ColorCtx(Sheets, Ctx) = 'red', '@media print no on screen');
    Sheet.Free;

    // ---- @layer ordering (CSS Cascade 5) ----
    // unlayered styles take precedence over layered (normal declarations)
    Sheet := TGpCss.ParseStyleSheet('@layer base { span { color: red; } } span { color: blue; }');
    Sheets := TArray<TGpCssStyleSheet>.Create(Sheet);
    Check(Color(Sheets) = 'blue', '@layer unlayered wins over layered');
    Sheet.Free;

    // later layers take precedence over earlier (normal); source order within rules irrelevant
    Sheet := TGpCss.ParseStyleSheet('@layer a { span { color: red; } } @layer b { span { color: green; } }');
    Sheets := TArray<TGpCssStyleSheet>.Create(Sheet);
    Check(Color(Sheets) = 'green', '@layer later layer wins');
    Sheet.Free;
    Sheet := TGpCss.ParseStyleSheet('@layer b { span { color: green; } } @layer a { span { color: red; } }');
    Sheets := TArray<TGpCssStyleSheet>.Create(Sheet);
    Check(Color(Sheets) = 'red', '@layer registration order, not source order');
    Sheet.Free;

    // @layer statement form (no block) establishes order; comma lists
    Sheet := TGpCss.ParseStyleSheet('@layer a, b; @layer b { span { color: green; } } @layer a { span { color: red; } }');
    Sheets := TArray<TGpCssStyleSheet>.Create(Sheet);
    Check(Color(Sheets) = 'green', '@layer statement ordering');
    Sheet.Free;

    // layer order sorts before specificity
    Sheet := TGpCss.ParseStyleSheet('@layer a { span { color: red; } } @layer b { * { color: green; } }');
    Sheets := TArray<TGpCssStyleSheet>.Create(Sheet);
    Check(Color(Sheets) = 'green', '@layer order before specificity');
    Sheet.Free;

    // !important reverses layer order; layered !important beats unlayered !important
    Sheet := TGpCss.ParseStyleSheet('@layer a { span { color: red !important; } } @layer b { span { color: green !important; } }');
    Sheets := TArray<TGpCssStyleSheet>.Create(Sheet);
    Check(Color(Sheets) = 'red', '@layer !important reversal');
    Sheet.Free;
    Sheet := TGpCss.ParseStyleSheet('@layer a { span { color: green; } } @layer b { span { color: red; } }' +
      '@layer a { span { color: green !important; } } @layer b { span { color: red !important; } }');
    Sheets := TArray<TGpCssStyleSheet>.Create(Sheet);
    Check(Color(Sheets) = 'green', '@layer !important earlier layer wins');
    Sheet.Free;
    Sheet := TGpCss.ParseStyleSheet('@layer a { span { color: red !important; } } span { color: blue !important; }');
    Sheets := TArray<TGpCssStyleSheet>.Create(Sheet);
    Check(Color(Sheets) = 'red', '@layer !important layered beats unlayered');
    Sheet.Free;

    // anonymous layers: distinct, ordered by occurrence, never matchable by name
    Sheet := TGpCss.ParseStyleSheet('@layer { span { color: red; } } span { color: blue; }');
    Sheets := TArray<TGpCssStyleSheet>.Create(Sheet);
    Check(Color(Sheets) = 'blue', '@layer anonymous vs unlayered');
    Sheet.Free;
    Sheet := TGpCss.ParseStyleSheet('@layer { span { color: red; } } @layer { span { color: green; } }');
    Sheets := TArray<TGpCssStyleSheet>.Create(Sheet);
    Check(Color(Sheets) = 'green', '@layer anonymous ordered by occurrence');
    Sheet.Free;

    // nested layers: dotted names; nested layer ordered after parent's own styles
    Sheet := TGpCss.ParseStyleSheet('@layer a { @layer b { span { color: green; } } } @layer a { span { color: red; } }');
    Sheets := TArray<TGpCssStyleSheet>.Create(Sheet);
    Check(Color(Sheets) = 'green', '@layer nested a.b ordered after a');
    Sheet.Free;

    // @layer repeated blocks share one layer; ordered by rule order within layer
    Sheet := TGpCss.ParseStyleSheet('@layer a { span { color: red; } } @layer a { span { color: green; } }');
    Sheets := TArray<TGpCssStyleSheet>.Create(Sheet);
    Check(Color(Sheets) = 'green', '@layer repeated blocks same layer');
    Sheet.Free;

    // @layer inside @media applies when media matches
    Sheet := TGpCss.ParseStyleSheet('@layer a { span { color: red; } } @media screen { @layer b { span { color: green; } } }');
    Sheets := TArray<TGpCssStyleSheet>.Create(Sheet);
    Check(Color(Sheets) = 'green', '@layer inside @media');
    Sheet.Free;

    // ---- `revert-layer` (CSS Cascade 5; rolls back current layer for this property) ----
    // revert-layer in later layer -> earlier layer applies
    Sheet := TGpCss.ParseStyleSheet('@layer a { span { color: red; } } @layer b { span { color: revert-layer; } }');
    Sheets := TArray<TGpCssStyleSheet>.Create(Sheet);
    Check(Color(Sheets) = 'red', 'revert-layer -> earlier layer');
    Sheet.Free;

    // revert-layer removes current layer's declaration for property; unlayered revert -> layered
    Sheet := TGpCss.ParseStyleSheet('@layer a { span { color: red; } } span { color: revert-layer; }');
    Sheets := TArray<TGpCssStyleSheet>.Create(Sheet);
    Check(Color(Sheets) = 'red', 'revert-layer unlayered -> layered');
    Sheet.Free;

    // removes ALL current-layer declarations for property, not just one
    Sheet := TGpCss.ParseStyleSheet('@layer a { span { color: red; } } @layer b { span { color: green; } span { color: revert-layer; } }');
    Sheets := TArray<TGpCssStyleSheet>.Create(Sheet);
    Check(Color(Sheets) = 'red', 'revert-layer removes whole layer');
    Sheet.Free;

    // chained across layers
    Sheet := TGpCss.ParseStyleSheet('@layer a { span { color: red; } } @layer b { span { color: green; } } @layer c { span { color: revert-layer; } }');
    Sheets := TArray<TGpCssStyleSheet>.Create(Sheet);
    Check(Color(Sheets) = 'green', 'revert-layer chained');
    Sheet.Free;

    // no lower-priority declaration -> property undeclared (not raw revert-layer)
    Sheet := TGpCss.ParseStyleSheet('@layer a { span { color: revert-layer; } }');
    Sheets := TArray<TGpCssStyleSheet>.Create(Sheet);
    Check(not TGpCss.GetComputedStyle(Doc.QuerySelector('span'), Sheets).HasProperty('color'), 'revert-layer no lower -> undeclared');
    Check(Color(Sheets) <> 'revert-layer', 'revert-layer not emitted raw');
    Sheet.Free;

    // CSS-wide keyword case-insensitive
    Sheet := TGpCss.ParseStyleSheet('@layer a { span { color: red; } } @layer b { span { color: Revert-Layer; } }');
    Sheets := TArray<TGpCssStyleSheet>.Create(Sheet);
    Check(Color(Sheets) = 'red', 'revert-layer case-insensitive');
    Sheet.Free;

    // !important reversal + revert-layer: earlier layer wins important; revert-layer in it reverts to lower-priority
    Sheet := TGpCss.ParseStyleSheet('@layer a { span { color: revert-layer !important; } } @layer b { span { color: green !important; } }');
    Sheets := TArray<TGpCssStyleSheet>.Create(Sheet);
    Check(Color(Sheets) = 'green', 'revert-layer !important + reversal');
    Sheet.Free;

    // revert-layer applies to unknown/non-staged props too (Gp.Css level)
    Sheet := TGpCss.ParseStyleSheet('@layer a { span { --x: 1; } } @layer b { span { --x: revert-layer; } }');
    Sheets := TArray<TGpCssStyleSheet>.Create(Sheet);
    Check(TGpCss.GetComputedStyle(Doc.QuerySelector('span'), Sheets).GetPropertyValue('--x') = '1', 'revert-layer custom property');
    Sheet.Free;

    // inline style attribute is its own layer; inline revert-layer -> stylesheet
    Sheet := TGpCss.ParseStyleSheet('@layer a { span { color: red; } }');
    Sheets := TArray<TGpCssStyleSheet>.Create(Sheet);
    var InlineDoc := TGpDocument.Parse('<body><span style="color: revert-layer">x</span></body>');
    try
      Check(TGpCss.GetComputedStyle(InlineDoc.QuerySelector('span'), Sheets).GetPropertyValue('color') = 'red', 'revert-layer inline');
    finally InlineDoc.Free; end;
    Sheet.Free;

    // ---- plain Gp.Style still works via TGpCss.GetComputedStyle ----
    Sheet := TGpCss.ParseStyleSheet('span { color: teal; }');
    Sheets := TArray<TGpCssStyleSheet>.Create(Sheet);
    Check(Color(Sheets) = 'teal', 'plain rule still');
    Sheet.Free;
  finally Doc.Free; end;

  Writeln('GpCssCascadeTests PASS');
end.

