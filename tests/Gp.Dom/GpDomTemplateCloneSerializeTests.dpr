{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpDomTemplateCloneSerializeTests;

// PLAN 24.b: <template> Content cloned by Clone; Content serialized in InnerHTML/OuterHTML.

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

uses
  System.SysUtils,
  Gp.Base in '..\..\src\Gp.Base\Gp.Base.pas',
  Gp.Types in '..\..\src\Gp.Base\Gp.Types.pas',
  Gp.Utf16 in '..\..\src\Gp.Base\Gp.Utf16.pas',
  Gp.Utf8 in '..\..\src\Gp.Base\Gp.Utf8.pas',
  Gp.Events in '..\..\src\Gp.Events\Gp.Events.pas',
  Gp.Css in '..\..\src\Gp.Css\Gp.Css.pas',
  Gp.Cssom in '..\..\src\Gp.Css\Gp.Cssom.pas',
  Gp.CssTypedOM in '..\..\src\Gp.Css\Gp.CssTypedOM.pas',
  Gp.Task in '..\..\src\Gp.Base\Gp.Task.pas',
  Gp.Color in '..\..\src\Gp.Base\Gp.Color.pas',
  Gp.Html.Tokenizer in '..\..\src\Gp.Html\Gp.Html.Tokenizer.pas',
  Gp.Collections in '..\..\src\Gp.Base\Gp.Collections.pas',
  Gp.Html.Entities in '..\..\src\Gp.Html\Gp.Html.Entities.pas',
  Gp.Html.TreeBuilder in '..\..\src\Gp.Html\Gp.Html.TreeBuilder.pas',
  Gp.Dom in '..\..\src\Gp.Dom\Gp.Dom.pas',
  Gp.Geometry in '..\..\src\Gp.Layout\Gp.Geometry.pas',
  Gp.Dom.Markup in '..\..\src\Gp.Dom\Gp.Dom.Markup.pas',
  Gp.Dom.HtmlElements in '..\..\src\Gp.Dom\Gp.Dom.HtmlElements.pas',
  Gp.EventLoop in '..\..\src\Gp.Base\Gp.EventLoop.pas',
  Gp.Style in '..\..\src\Gp.Style\Gp.Style.pas',
  Gp.TextEncoding in '..\..\src\Gp.Base\Gp.TextEncoding.pas',
  Gp.Idna in '..\..\src\Gp.Base\Gp.Idna.pas',
  Gp.IdnaTables in '..\..\src\Gp.Base\Gp.IdnaTables.pas',
  Gp.Punycode in '..\..\src\Gp.Base\Gp.Punycode.pas',
  Gp.Unicode in '..\..\src\Gp.Base\Gp.Unicode.pas',
  Gp.UnicodeTables in '..\..\src\Gp.Base\Gp.UnicodeTables.pas',
  Gp.Url in '..\..\src\Gp.Url\Gp.Url.pas';

procedure Check(Condition: Boolean; const Name: string);
begin
  if not Condition then
  begin
    Writeln('FAIL ', Name);
    Halt(1);
  end;
end;

var
  Doc: TGpDocument;
  Tpl: TGpTemplateElement;
  Clone: TGpNode;

begin
  ReportMemoryLeaksOnShutdown := True;
  Doc := TGpDocument.Parse('<body><template id="t"><b>x</b><span>y</span></template></body>');
  try
    Tpl := Doc.QuerySelector('template') as TGpTemplateElement;
    Check(Tpl <> nil, 'template found');
    Check(Tpl.Content <> nil, 'content');
    Check(Tpl.Content.ChildCount = 2, 'content children not in normal tree');
    Check(Tpl.ChildCount = 0, 'template children empty');
    // serialization uses Content
    Check(Tpl.InnerHTML = '<b>x</b><span>y</span>', 'innerHTML serializes content');
    Check(Tpl.OuterHTML = '<template id="t"><b>x</b><span>y</span></template>', 'outerHTML serializes content');
    Check(Doc.QuerySelector('template').TextContent = '', 'template content not in light DOM text');
    Check(TGpDom.QuerySelector(Tpl.Content, 'b') <> nil, 'content searchable explicitly');
    // cloning clones Content
    Clone := Tpl.Clone(True);
    try
      Check(Clone is TGpTemplateElement, 'clone is template');
      Check(TGpTemplateElement(Clone).Content.ChildCount = 2, 'clone content count');
      Check(TGpTemplateElement(Clone).Content.TextContent = 'xy', 'clone content text');
      Check(TGpTemplateElement(Clone).InnerHTML = '<b>x</b><span>y</span>', 'clone innerHTML');
      // deep + independent
      TGpElement(TGpTemplateElement(Clone).Content.FirstChild).SetAttribute('class', 'z');
      Check(TGpDom.QuerySelector(Tpl.Content, '.z') = nil, 'clone independent');
    finally
      Clone.Free;
    end;
  finally
    Doc.Free;
  end;

  Writeln('GpDomTemplateCloneSerializeTests PASS');
end.
