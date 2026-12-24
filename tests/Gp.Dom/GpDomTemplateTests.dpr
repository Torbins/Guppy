{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpDomTemplateTests;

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
  T: TGpTemplateElement;
  N: TGpNode;

begin
  ReportMemoryLeaksOnShutdown := True;
  Doc := TGpDocument.Parse(
    '<body><template id="t" class="x"><span id="inner">hi</span><b>bold</b>text<!--c--></template><p>after</p></body>');
  try
    N := Doc.GetElementById('t');
    Check(N <> nil, 'template found');
    Check(N.Name = 'template', 'template name');
    Check(N is TGpTemplateElement, 'TGpTemplateElement type');

    T := TGpTemplateElement(N);
    // attribute preservation
    Check(T.Id = 't', 'template id');
    Check(T.HasClass('x'), 'template class');

    // children NOT in template.Children; they live in Content
    Check(T.ChildCount = 0, 'template has no direct children');
    Check(T.Content <> nil, 'Content fragment present');
    Check(T.Content.Kind = gpNodeDocumentFragment, 'Content is fragment');
    Check(T.Content.ChildCount = 4, 'Content has 4 children'); // span, b, text, comment
    Check(T.Content.Child[0].Name = 'span', 'Content first span');
    // text/comment
    Check(T.Content.TextContent = 'hiboldtext', 'Content text');
    Check(T.Content.Child[3].Kind = gpNodeComment, 'Content comment');

    // Content children parented to Content, not template
    Check(T.Content.Child[0].Parent = T.Content, 'content child parent');

    // querySelector on template does not search Content; content searchable via .Content
    Check(T.QuerySelector('#inner') = nil, 'querySelector does not search Content');
    Check(Length(T.QuerySelectorAll('b')) = 0, 'querySelectorAll does not search Content');
    Check(TGpDom.QuerySelector(T.Content, '#inner') <> nil, 'Content querySelector finds inside');
    Check(TGpDom.QuerySelector(T.Content, 'b') <> nil, 'Content querySelector b');

    // document-level queries don't find inside template content
    Check(Doc.GetElementById('inner') = nil, 'document does not see Content id');
    Check(Doc.QuerySelector('b') = nil, 'document querySelector does not see Content');

    // following sibling structure intact
    Check(Doc.QuerySelector('p') <> nil, 'sibling after template');

    // Content is a live fragment: can append/query
    T.Content.AppendChild(Doc.CreateElement('em'));
    Check(TGpDom.QuerySelector(T.Content, 'em') <> nil, 'Content append + query');

    // 24.a context-sensitive SetInnerHTML dispatch
    T.InnerHTML := '<tr><td>x</td></tr>';
    Check(T.ChildCount = 0, 'template has no direct children after innerHTML');
    Check(TGpDom.QuerySelector(T.Content, 'tr') <> nil, 'template in-template tr');
    Check(TGpDom.QuerySelector(T.Content, 'td') <> nil, 'template in-template td');
    Check(TGpDom.QuerySelector(T.Content, 'td').TextContent = 'x', 'template content text');

    var Tr := Doc.CreateElement('tr');
    try
      Tr.InnerHTML := '<td>x</td><td>y</td>';
      Check(Length(Tr.QuerySelectorAll('td')) = 2, 'tr innerHTML cells');
    finally
      Tr.Free;
    end;
    var SelectEl := Doc.CreateElement('select');
    try
      SelectEl.InnerHTML := '<option>1<option>2';
      Check(Length(SelectEl.QuerySelectorAll('option')) = 2, 'select innerHTML options');
    finally
      SelectEl.Free;
    end;
    var TableEl := Doc.CreateElement('table');
    try
      TableEl.InnerHTML := '<tr><td>x</td></tr>';
      Check(TableEl.QuerySelector('tbody tr td') <> nil, 'table innerHTML in-table'); // Full in-table reconstruction.
      Check(TableEl.QuerySelector('tbody') <> nil, 'table implies tbody');
    finally
      TableEl.Free;
    end;
  finally
    Doc.Free;
  end;

  Writeln('GpDomTemplateTests PASS');
end.
