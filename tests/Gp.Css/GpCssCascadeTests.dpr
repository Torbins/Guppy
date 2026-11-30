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

    // @layer (no priority staged; nested rules included in order)
    Sheet := TGpCss.ParseStyleSheet('@layer base { span { color: red; } } span { color: blue; }');
    Sheets := TArray<TGpCssStyleSheet>.Create(Sheet);
    Check(Color(Sheets) = 'blue', '@layer no priority, order');
    Sheet.Free;

    // ---- plain Gp.Style still works via TGpCss.GetComputedStyle ----
    Sheet := TGpCss.ParseStyleSheet('span { color: teal; }');
    Sheets := TArray<TGpCssStyleSheet>.Create(Sheet);
    Check(Color(Sheets) = 'teal', 'plain rule still');
    Sheet.Free;
  finally Doc.Free; end;

  Writeln('GpCssCascadeTests PASS');
end.

