{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpCssSupportsTests;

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

begin
  ReportMemoryLeaksOnShutdown := True;
  // CSS.supports(conditionText)
  Check(TGpCss.Supports('(color: red)'), 'condition known prop');
  Check(TGpCss.Supports('(color: red)'), 'condition paren prop:value');
  Check(not TGpCss.Supports('(no-such-prop: red)'), 'unknown prop false');
  Check(TGpCss.Supports('not (no-such-prop: red)'), 'not unknown true');
  Check(TGpCss.Supports('(color: red) and (display: block)'), 'and');
  Check(TGpCss.Supports('(--x: 1)'), 'custom property');
  Check(TGpCss.Supports('(--x: anything here)'), 'custom property any value');

  // CSS.supports(property, value)
  Check(TGpCss.SupportsPropertyValue('color', 'red'), 'prop+value known');
  Check(not TGpCss.SupportsPropertyValue('no-such-prop', 'x'), 'prop+value unknown prop');
  Check(not TGpCss.SupportsPropertyValue('', 'x'), 'empty property false');
  Check(TGpCss.SupportsPropertyValue('display', 'block'), 'prop+value display');
  Check(TGpCss.SupportsPropertyValue('margin', '1px'), 'prop+value margin');
  Check(TGpCss.SupportsPropertyValue('--custom', '1'), 'prop+value custom');

  Writeln('GpCssSupportsTests PASS');
end.
