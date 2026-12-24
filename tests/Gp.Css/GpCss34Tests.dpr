{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpCss34Tests;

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
  Gp.Events in '..\..\src\Gp.Events\Gp.Events.pas',
  Gp.Html.TreeBuilder in '..\..\src\Gp.Html\Gp.Html.TreeBuilder.pas',
  Gp.Html.Tokenizer in '..\..\src\Gp.Html\Gp.Html.Tokenizer.pas',
  Gp.Collections in '..\..\src\Gp.Base\Gp.Collections.pas',
  Gp.Html.Entities in '..\..\src\Gp.Html\Gp.Html.Entities.pas',
  Gp.Utf16 in '..\..\src\Gp.Base\Gp.Utf16.pas';

procedure Check(Condition: Boolean; const Name: string);
begin
  if not Condition then begin Writeln('FAIL ', Name); Halt(1); end;
end;

var
  Ctx: TGpMediaContext;
  Doc: TGpDocument;
  Sheet: TGpCssStyleSheet;
  Sheets: TArray<TGpCssStyleSheet>;
  MQL: TGpMediaQueryList;

begin
  ReportMemoryLeaksOnShutdown := True;

  // ---- 34.a: @supports / CSS.supports answer from registry + values ----
  Check(TGpCss.Supports('(color: red)'), '34a known prop valid value');
  Check(not TGpCss.Supports('(width: banana)'), '34a known prop invalid length');
  Check(not TGpCss.Supports('(display: banana)'), '34a known prop invalid keyword');
  Check(not TGpCss.Supports('(color: #12)'), '34a known prop invalid hex');
  Check(TGpCss.SupportsPropertyValue('width', '10px'), '34a supports width length');
  Check(not TGpCss.SupportsPropertyValue('width', 'banana'), '34a supports width rejects banana');
  Check(not TGpCss.SupportsPropertyValue('display', 'banana'), '34a supports display rejects banana');
  Check(not TGpCss.Supports('(made-up-prop: 1)'), '34a unimplemented prop false');
  Check(not TGpCss.SupportsPropertyValue('made-up-prop', '1'), '34a unimplemented prop+value false');
  Check(not TGpCss.IsSupportedProperty('made-up-prop'), '34a IsSupportedProperty unimplemented false');
  Check(TGpCss.IsSupportedProperty('display'), '34a IsSupportedProperty implemented true');
  Check(not TGpCss.SupportsPropertyValue('-webkit-made-up', 'x'), '34a unknown vendor prop false');
  Check(not TGpCss.Supports('(color:)'), '34a empty value false');
  Check(not TGpCss.SupportsPropertyValue('color', ''), '34a empty value prop+value false');
  Check(TGpCss.Supports('(--x: anything)'), '34a custom prop true');
  Check(TGpCss.SupportsPropertyValue('--custom', '1'), '34a custom prop+value true');
  Check(TGpCss.Supports('(color: var(--c))'), '34a var() value staged true');
  Check(not TGpCss.Supports('(color: red) and (width: banana)'), '34a and with invalid false overall');
  Check(TGpCss.Supports('(width: banana) or (color: red)'), '34a or with valid true');

  // @supports value validation in the cascade (34.a threaded via Supports)
  Doc := TGpDocument.Parse('<body><span>x</span></body>');
  try
    Sheet := TGpCss.ParseStyleSheet(
      'span { color: red; }' +
      '@supports (width: banana) { span { color: purple; } }' +
      '@supports (width: 10px) { span { color: green; } }');
    Sheets := TArray<TGpCssStyleSheet>.Create(Sheet);
    try
      Check(TGpCss.GetComputedStyle(Doc.QuerySelector('span'), Sheets).GetPropertyValue('color') = 'green', '34a cascade invalid-value @supports skipped');
    finally
      Sheet.Free;
    end;

    // ---- 34.b: media features ----
    Ctx := TGpCss.DefaultMediaContext;
    Check(Ctx.MediaType = 'screen', '34b default media type');
    Check(Ctx.ResolutionDpi = 96, '34b default resolution 96dpi');
    Check(Ctx.PrefersContrast = 'no-preference', '34b default contrast');
    Check(Ctx.ForcedColors = 'none', '34b default forced-colors');
    Ctx.Width := 1024; Ctx.Height := 768;
    Ctx.ResolutionDpi := 192;
    Ctx.PrefersContrast := 'more';
    Ctx.Pointer := 'coarse';
    Ctx.AnyPointer := 'fine';

    // resolution
    Check(TGpCss.MediaMatches('(resolution: 192dpi)', Ctx), '34b resolution dpi');
    Check(TGpCss.MediaMatches('(resolution: 2dppx)', Ctx), '34b resolution dppx');
    Check(TGpCss.MediaMatches('(resolution: 2x)', Ctx), '34b resolution x');
    Check(TGpCss.MediaMatches('(min-resolution: 100dpi)', Ctx), '34b min-resolution');
    Check(not TGpCss.MediaMatches('(min-resolution: 3dppx)', Ctx), '34b min-resolution no');
    Check(not TGpCss.MediaMatches('(max-resolution: 191dpi)', Ctx), '34b max-resolution no');
    Check(TGpCss.MediaMatches('(resolution)', Ctx), '34b resolution boolean');
    Check(TGpCss.MediaMatches('(resolution >= 2dppx)', Ctx), '34b resolution range');

    // aspect-ratio (1024x768 = 4/3)
    Check(TGpCss.MediaMatches('(aspect-ratio: 4/3)', Ctx), '34b aspect-ratio');
    Check(TGpCss.MediaMatches('(aspect-ratio: 16/12)', Ctx), '34b aspect-ratio reduced');
    Check(TGpCss.MediaMatches('(max-aspect-ratio: 16/9)', Ctx), '34b max-aspect-ratio');
    Check(not TGpCss.MediaMatches('(min-aspect-ratio: 16/9)', Ctx), '34b min-aspect-ratio no');
    Check(TGpCss.MediaMatches('(aspect-ratio >= 4/3)', Ctx), '34b aspect-ratio range');
    Check(TGpCss.MediaMatches('(aspect-ratio)', Ctx), '34b aspect-ratio boolean');
    Check(not TGpCss.MediaMatches('(aspect-ratio: banana)', Ctx), '34b aspect-ratio invalid');

    // prefers-contrast / forced-colors
    Check(TGpCss.MediaMatches('(prefers-contrast: more)', Ctx), '34b prefers-contrast more');
    Check(not TGpCss.MediaMatches('(prefers-contrast: no-preference)', Ctx), '34b prefers-contrast no-preference no');
    Check(TGpCss.MediaMatches('(prefers-contrast)', Ctx), '34b prefers-contrast boolean when more');
    Check(not TGpCss.MediaMatches('(prefers-contrast: banana)', Ctx), '34b prefers-contrast invalid');
    Ctx.PrefersContrast := 'no-preference';
    Check(not TGpCss.MediaMatches('(prefers-contrast)', Ctx), '34b prefers-contrast boolean when no-preference');
    Check(TGpCss.MediaMatches('(prefers-contrast: no-preference)', Ctx), '34b prefers-contrast no-preference');
    Check(TGpCss.MediaMatches('(forced-colors: none)', Ctx), '34b forced-colors none');
    Check(not TGpCss.MediaMatches('(forced-colors: active)', Ctx), '34b forced-colors active no');
    Check(not TGpCss.MediaMatches('(forced-colors)', Ctx), '34b forced-colors boolean when none');
    Ctx.ForcedColors := 'active';
    Check(TGpCss.MediaMatches('(forced-colors: active)', Ctx), '34b forced-colors active');
    Check(TGpCss.MediaMatches('(forced-colors)', Ctx), '34b forced-colors boolean when active');
    Ctx.ForcedColors := 'none';

    // hover / any-hover / pointer / any-pointer (primary coarse, any fine)
    Check(TGpCss.MediaMatches('(hover: hover)', Ctx), '34b hover hover');
    Check(TGpCss.MediaMatches('(any-hover: hover)', Ctx), '34b any-hover hover');
    Check(not TGpCss.MediaMatches('(any-hover: none)', Ctx), '34b any-hover none no');
    Check(TGpCss.MediaMatches('(any-hover)', Ctx), '34b any-hover boolean');
    Check(TGpCss.MediaMatches('(pointer: coarse)', Ctx), '34b pointer coarse primary');
    Check(not TGpCss.MediaMatches('(pointer: fine)', Ctx), '34b pointer fine no');
    Check(TGpCss.MediaMatches('(any-pointer: fine)', Ctx), '34b any-pointer fine');
    Check(not TGpCss.MediaMatches('(any-pointer: coarse)', Ctx), '34b any-pointer coarse no');
    Check(TGpCss.MediaMatches('(pointer)', Ctx), '34b pointer boolean not none');
    Ctx.AnyHover := 'none';
    Check(not TGpCss.MediaMatches('(any-hover: hover)', Ctx), '34b any-hover none ctx no');
    Check(TGpCss.MediaMatches('(any-hover: none)', Ctx), '34b any-hover none ctx');
    Ctx.AnyHover := 'hover';

    // range syntax
    Check(TGpCss.MediaMatches('(width >= 600px)', Ctx), '34b range width >=');
    Check(TGpCss.MediaMatches('(width>=600px)', Ctx), '34b range glued');
    Check(not TGpCss.MediaMatches('(width < 600px)', Ctx), '34b range width < no');
    Check(TGpCss.MediaMatches('(600px <= width <= 1200px)', Ctx), '34b range between');
    Check(not TGpCss.MediaMatches('(1200px <= width)', Ctx), '34b range reversed no');
    Check(TGpCss.MediaMatches('(height > 700px)', Ctx), '34b range height >');
    Check(TGpCss.MediaMatches('screen and (width >= 600px) and (width <= 1200px)', Ctx), '34b range in query');
    Check(not TGpCss.MediaMatches('(width >= banana)', Ctx), '34b range invalid value');
    Check(not TGpCss.MediaMatches('(unknown-feature: 1)', Ctx), '34b unknown feature');

    // matchMedia hook (34.b for 46): snapshot of media + matches
    MQL := TGpCss.MatchMedia('(min-width: 600px)', Ctx);
    Check(MQL.Media = '(min-width: 600px)', '34b matchMedia media text');
    Check(MQL.Matches, '34b matchMedia matches true');
    MQL := TGpCss.MatchMedia('(min-width: 6000px)', Ctx);
    Check(not MQL.Matches, '34b matchMedia matches false');

    // @media with new features threaded through the cascade context
    Sheet := TGpCss.ParseStyleSheet(
      'span { color: red; }' +
      '@media (resolution >= 2dppx) { span { color: green; } }' +
      '@media (width >= 2000px) { span { color: purple; } }');
    Sheets := TArray<TGpCssStyleSheet>.Create(Sheet);
    try
      Check(TGpCss.GetComputedStyleCtx(Doc.QuerySelector('span'), Sheets, Ctx).GetPropertyValue('color') = 'green', '34b cascade range media applies');
      Check(TGpStyle.ComputedStyleCtx(Doc.QuerySelector('span'), Sheets, Ctx).GetPropertyValue('color') = 'green', '34b Gp.Style ctx threading');
    finally
      Sheet.Free;
    end;
  finally
    Doc.Free;
  end;

  Writeln('GpCss34Tests PASS');
end.
