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
  Gp.Dom in '..\..\src\Gp.Dom\Gp.Dom.pas',
  Gp.Html.TreeBuilder in '..\..\src\Gp.Html\Gp.Html.TreeBuilder.pas',
  Gp.Html.Tokenizer in '..\..\src\Gp.Html\Gp.Html.Tokenizer.pas',
  Gp.Html.Entities in '..\..\src\Gp.Html\Gp.Html.Entities.pas',
  Gp.Utf16 in '..\..\src\Gp.Base\Gp.Utf16.pas';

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

begin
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

    // ---- plain Gp.Style still works via TGpCss.GetComputedStyle ----
    Sheet := TGpCss.ParseStyleSheet('span { color: teal; }');
    Sheets := TArray<TGpCssStyleSheet>.Create(Sheet);
    Check(Color(Sheets) = 'teal', 'plain rule still');
    Sheet.Free;
  finally Doc.Free; end;

  Writeln('GpCssCascadeTests PASS');
end.

