{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpDomStyleTests;

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

uses
  System.SysUtils,
  Gp.Dom in '..\..\src\Gp.Dom\Gp.Dom.pas',
  Gp.Dom.HtmlElements in '..\..\src\Gp.Dom\Gp.Dom.HtmlElements.pas',
  Gp.EventLoop in '..\..\src\Gp.Base\Gp.EventLoop.pas',
  Gp.Base in '..\..\src\Gp.Base\Gp.Base.pas',
  Gp.Utf8 in '..\..\src\Gp.Base\Gp.Utf8.pas',
  Gp.TextEncoding in '..\..\src\Gp.Base\Gp.TextEncoding.pas',
  Gp.Idna in '..\..\src\Gp.Base\Gp.Idna.pas',
  Gp.IdnaTables in '..\..\src\Gp.Base\Gp.IdnaTables.pas',
  Gp.Punycode in '..\..\src\Gp.Base\Gp.Punycode.pas',
  Gp.Unicode in '..\..\src\Gp.Base\Gp.Unicode.pas',
  Gp.Url in '..\..\src\Gp.Url\Gp.Url.pas',
  Gp.Events in '..\..\src\Gp.Events\Gp.Events.pas',
  Gp.Html.TreeBuilder in '..\..\src\Gp.Html\Gp.Html.TreeBuilder.pas',
  Gp.Html.Tokenizer in '..\..\src\Gp.Html\Gp.Html.Tokenizer.pas',
  Gp.Collections in '..\..\src\Gp.Base\Gp.Collections.pas',
  Gp.Html.Entities in '..\..\src\Gp.Html\Gp.Html.Entities.pas',
  Gp.Utf16 in '..\..\src\Gp.Base\Gp.Utf16.pas',
  Gp.Css in '..\..\src\Gp.Css\Gp.Css.pas';

procedure Check(Condition: Boolean; const Name: string);
begin
  if not Condition then begin Writeln('FAIL ', Name); Halt(1); end;
end;

var
  Doc: TGpDocument;
  E: TGpElement;

begin
  ReportMemoryLeaksOnShutdown := True;
  Doc := TGpDocument.Parse('<body><p id="x" style="color: red; margin-top: 4px">hi</p></body>');
  try
    E := Doc.GetElementById('x');
    Check(E.Style <> nil, 'Style object');

    // read existing inline style
    Check(E.Style.GetPropertyValue('color') = 'red', 'read color');
    Check(E.Style.GetPropertyValue('margin-top') = '4px', 'read margin-top');
    Check(E.Style.GetPropertyValue('COLOR') = 'red', 'case-insensitive name');
    Check(E.Style.GetPropertyValue('missing') = '', 'absent -> empty');
    Check(E.Style.CssText = 'color: red; margin-top: 4px', 'cssText read');

    // SetProperty adds + updates
    E.Style.SetProperty('color', 'blue');
    Check(E.Style.GetPropertyValue('color') = 'blue', 'set existing');
    Check(E.Style.GetPropertyValue('margin-top') = '4px', 'other preserved');
    E.Style.SetProperty('padding', '1em');
    Check(E.Style.GetPropertyValue('padding') = '1em', 'set new');
    // attribute reflects change
    Check(E.GetAttributeOrDefault('style','').Contains('padding'), 'style attribute updated');

    // RemoveProperty
    E.Style.RemoveProperty('margin-top');
    Check(E.Style.GetPropertyValue('margin-top') = '', 'removed');
    Check(E.Style.GetPropertyValue('color') = 'blue', 'others intact');
    // removing last property removes style attribute
    E.Style.RemoveProperty('color');
    E.Style.RemoveProperty('padding');
    Check(not E.HasAttribute('style'), 'style attribute removed when empty');

    // CssText set
    E.Style.CssText := 'width: 10px; height: 20px';
    Check(E.Style.GetPropertyValue('width') = '10px', 'cssText set width');
    Check(E.Style.GetPropertyValue('height') = '20px', 'cssText set height');

    // bound to element; reflects external attribute changes
    E.SetAttribute('style', 'opacity: 0.5');
    Check(E.Style.GetPropertyValue('opacity') = '0.5', 'reflects external SetAttribute');
    Check(E.Style.GetPropertyValue('width') = '', 'cleared by external set');
  finally
    Doc.Free;
  end;

  // empty element no style
  Doc := TGpDocument.Parse('<body><b id="y">x</b></body>');
  try
    E := Doc.GetElementById('y');
    Check(E.Style.GetPropertyValue('x') = '', 'no style attr');
    E.Style.SetProperty('font-weight', 'bold');
    Check(E.Style.GetPropertyValue('font-weight') = 'bold', 'add on no-style');
  finally
    Doc.Free;
  end;

  Writeln('GpDomStyleTests PASS');
end.
