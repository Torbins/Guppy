{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpDomCDataTests;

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
  CD: TGpCData;
  N: TGpNode;
  Clone: TGpNode;

begin
  ReportMemoryLeaksOnShutdown := True;
  Doc := TGpDocument.Create;
  try
    // ---- CreateCDATASection ----
    CD := Doc.CreateCDATASection('raw <b> & text');
    Check(CD <> nil, 'CreateCDATASection');
    Check(CD is TGpCData, 'TGpCData type');
    Check(CD.Kind = gpNodeCData, 'kind gpNodeCData');
    Check(CD.Data = 'raw <b> & text', 'data preserved');
    Check(CD.Name = '', 'empty name');

    // ---- attach + textContent ----
    Doc.AppendChild(CD);
    Check(Doc.TextContent = 'raw <b> & text', 'textContent includes CDATA');
    Check(CD.Parent = Doc, 'parent');

    // ---- serialization ----
    // HTML serialization: a CDATASection is a Text node (escaped), never
    // wrapped in <![CDATA[..]]> (WPT serializing-cdata-in-html-document).
    Check(CD.OuterHTML = 'raw &lt;b&gt; &amp; text', 'CDATA serialization');

    // ---- characterData-style mutation via Data setter ----
    CD.Data := 'changed';
    Check(CD.TextContent = 'changed', 'data setter');

    // ---- clone produces TGpCData ----
    Clone := CD.Clone(True);
    try
      Check(Clone is TGpCData, 'clone TGpCData');
      Check(Clone.Kind = gpNodeCData, 'clone kind');
      Check(Clone.Data = 'changed', 'clone data');
    finally
      Clone.Free;
    end;
  finally
    Doc.Free;
  end;

  // ---- CDATA in HTML content is a bogus comment (HTML has no CDATA there) ----
  Doc := TGpDocument.Parse('<body><![CDATA[some raw & data]]></body>');
  try
    N := Doc.QuerySelector('body');
    Check(N.ChildCount = 1, 'cdata-in-html child');
    Check(N.FirstChild is TGpComment, 'cdata-in-html is comment');
    Check(N.FirstChild.Kind = gpNodeComment, 'cdata-in-html kind');
    Check(N.FirstChild.Data = '[CDATA[some raw & data]]', 'cdata-in-html data');
    Check(N.TextContent = '', 'cdata-in-html textContent');
  finally
    Doc.Free;
  end;

  Writeln('GpDomCDataTests PASS');
end.
