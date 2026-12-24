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
  Gp.Utf16 in '..\..\src\Gp.Base\Gp.Utf16.pas',
  Gp.Css in '..\..\src\Gp.Css\Gp.Css.pas',
  Gp.Cssom in '..\..\src\Gp.Css\Gp.Cssom.pas',
  Gp.CssTypedOM in '..\..\src\Gp.Css\Gp.CssTypedOM.pas',
  Gp.Task in '..\..\src\Gp.Base\Gp.Task.pas',
  Gp.Color in '..\..\src\Gp.Base\Gp.Color.pas',
  Gp.Types in '..\..\src\Gp.Base\Gp.Types.pas';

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
    Check(E.Style.CssText = 'color: red; margin-top: 4px;', 'cssText read normalized (33.d)');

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

  // ---- 29.c: Gp.Css parser backing (important, priority, shorthand) ----
  Doc := TGpDocument.Parse('<body><p id="s" style="color: red; margin: 1px 2px">hi</p></body>');
  try
    E := Doc.GetElementById('s');
    Check(E.Style.Length = 2, '29c length');
    Check(E.Style.Item(0) = 'color', '29c item 0');
    Check(E.Style.Item(1) = 'margin', '29c item 1');
    Check(E.Style.Item(2) = '', '29c item out of range');
    Check(E.Style.GetPropertyValue('margin-top') = '1px', '29c shorthand margin-top');
    Check(E.Style.GetPropertyValue('margin-right') = '2px', '29c shorthand margin-right');
    Check(E.Style.GetPropertyValue('margin-bottom') = '1px', '29c shorthand margin-bottom');
    Check(E.Style.GetPropertyValue('margin-left') = '2px', '29c shorthand margin-left');
    Check(E.Style.GetPropertyPriority('color') = '', '29c no priority');

    E.Style.SetProperty('color', 'blue !important');
    Check(E.Style.GetPropertyValue('color') = 'blue', '29c important value stripped');
    Check(E.Style.GetPropertyPriority('color') = 'important', '29c important priority');
    Check(E.Style.CssText.Contains('!important'), '29c important serialized');
    E.Style.SetProperty('color', 'green', 'important');
    Check(E.Style.GetPropertyPriority('color') = 'important', '29c priority argument');
    E.Style.SetProperty('color', 'red');
    Check(E.Style.GetPropertyPriority('color') = '', '29c priority cleared on plain set');

    // removing a shorthand component expands the remaining sides
    Check(E.Style.RemoveProperty('margin-top') = '1px', '29c remove component returns value');
    Check(E.Style.GetPropertyValue('margin') = '', '29c shorthand gone after component remove');
    Check(E.Style.GetPropertyValue('margin-top') = '', '29c component gone');
    Check(E.Style.GetPropertyValue('margin-right') = '2px', '29c remaining side kept');
    Check(E.Style.GetPropertyValue('margin-bottom') = '1px', '29c bottom kept');

    // explicit longhand wins over shorthand component
    E.Style.SetProperty('margin', '5px');
    E.Style.SetProperty('margin-left', '9px');
    Check(E.Style.GetPropertyValue('margin-left') = '9px', '29c explicit longhand wins');
    Check(E.Style.GetPropertyValue('margin-top') = '5px', '29c shorthand still supplies others');

    // empty value removes; custom property names are case-sensitive
    E.Style.SetProperty('color', '');
    Check(E.Style.GetPropertyValue('color') = '', '29c empty set removes');
    E.Style.SetProperty('--MyColor', 'red');
    Check(E.Style.GetPropertyValue('--MyColor') = 'red', '29c custom prop exact case');
    Check(E.Style.GetPropertyValue('--mycolor') = '', '29c custom prop case-sensitive');

    // overflow shorthand components; duplicate + garbage declarations
    E.Style.SetProperty('overflow', 'hidden auto');
    Check(E.Style.GetPropertyValue('overflow-x') = 'hidden', '29c overflow x');
    Check(E.Style.GetPropertyValue('overflow-y') = 'auto', '29c overflow y');
    E.SetAttribute('style', 'color: red; bogus; color: blue; width: 1px');
    Check(E.Style.GetPropertyValue('color') = 'blue', '29c later duplicate wins');
    Check(E.Style.Length = 2, '29c duplicates normalized, garbage dropped');
    Check(E.Style.GetPropertyValue('width') = '1px', '29c after garbage');
  finally
    Doc.Free;
  end;

  Writeln('GpDomStyleTests PASS');
end.
