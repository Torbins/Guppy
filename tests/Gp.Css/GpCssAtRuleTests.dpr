{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpCssAtRuleTests;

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

var Ctx: TGpMediaContext;

begin
  ReportMemoryLeaksOnShutdown := True;
  // ---- @supports ----
  Check(TGpCss.Supports('(color: red)'), '@supports prop');
  Check(TGpCss.Supports('(color:red)'), '@supports no space');
  Check(TGpCss.Supports('(COLOR: red)'), '@supports prop case-insensitive');
  Check(not TGpCss.Supports('(nope-unknown: x)'), '@supports unknown prop');
  Check(TGpCss.Supports('(color: red) and (display: block)'), '@supports and');
  Check(not TGpCss.Supports('(color: red) and (nope: x)'), '@supports and fail');
  Check(TGpCss.Supports('(nope: x) or (color: red)'), '@supports or');
  Check(not TGpCss.Supports('(nope: x) or (nada: y)'), '@supports or fail');
  Check(TGpCss.Supports('not (nope-unknown: x)'), '@supports not');
  Check(not TGpCss.Supports('not (color: red)'), '@supports not no');
  Check(TGpCss.Supports('(not (nope: x))'), '@supports nested not');
  Check(TGpCss.Supports('((color: red))'), '@supports nested group');
  Check(TGpCss.Supports('(--my-var: anything)'), '@supports custom prop');
  Check(TGpCss.Supports('selector(div > p)'), '@supports selector()');
  Check(not TGpCss.Supports('selector(div >)'), '@supports selector invalid');
  Check(TGpCss.IsSupportedProperty('display'), 'IsSupportedProperty display');
  Check(not TGpCss.IsSupportedProperty('not-a-prop'), 'IsSupportedProperty no');
  // garbage -> false, no exception
  Check(not TGpCss.Supports('(((('), '@supports garbage');
  Check(not TGpCss.Supports(''), '@supports empty');

  // ---- @media ----
  Ctx := Default(TGpMediaContext);
  Ctx.MediaType := 'screen'; Ctx.Width := 1024; Ctx.Height := 768; Ctx.Orientation := 'landscape'; Ctx.ColorScheme := 'light';

  Check(TGpCss.MediaMatches('', Ctx), '@media empty=all');
  Check(TGpCss.MediaMatches('all', Ctx), '@media all');
  Check(TGpCss.MediaMatches('screen', Ctx), '@media screen');
  Check(not TGpCss.MediaMatches('print', Ctx), '@media print no');
  Check(TGpCss.MediaMatches('only screen', Ctx), '@media only screen');
  Check(TGpCss.MediaMatches('(min-width: 600px)', Ctx), '@media min-width');
  Check(not TGpCss.MediaMatches('(min-width: 2000px)', Ctx), '@media min-width no');
  Check(TGpCss.MediaMatches('(max-width: 2000px)', Ctx), '@media max-width');
  Check(not TGpCss.MediaMatches('(max-width: 100px)', Ctx), '@media max-width no');
  Check(TGpCss.MediaMatches('(width: 1024px)', Ctx), '@media width');
  Check(TGpCss.MediaMatches('(min-height: 500px)', Ctx), '@media min-height');
  Check(TGpCss.MediaMatches('(orientation: landscape)', Ctx), '@media orientation');
  Check(not TGpCss.MediaMatches('(orientation: portrait)', Ctx), '@media orientation no');
  Check(TGpCss.MediaMatches('screen and (min-width: 600px)', Ctx), '@media type and feature');
  Check(not TGpCss.MediaMatches('screen and (min-width: 5000px)', Ctx), '@media type and feature no');
  Check(TGpCss.MediaMatches('(min-width: 600px), print', Ctx), '@media query list any');
  Check(TGpCss.MediaMatches('print, (min-width: 600px)', Ctx), '@media query list any 2');
  Check(not TGpCss.MediaMatches('print, (max-width: 1px)', Ctx), '@media query list none');
  Check(TGpCss.MediaMatches('not print', Ctx), '@media not print');
  Check(not TGpCss.MediaMatches('not screen', Ctx), '@media not screen no');
  Check(TGpCss.MediaMatches('(prefers-color-scheme: light)', Ctx), '@media color-scheme');
  Check(not TGpCss.MediaMatches('(prefers-color-scheme: dark)', Ctx), '@media color-scheme no');
  // print context
  Ctx.MediaType := 'print';
  Check(TGpCss.MediaMatches('print', Ctx), '@media print ctx');
  Check(not TGpCss.MediaMatches('screen', Ctx), '@media screen vs print');
  // garbage -> false-ish, no exception
  Check(not TGpCss.MediaMatches('(((', Ctx), '@media garbage');

  Writeln('GpCssAtRuleTests PASS');
end.
