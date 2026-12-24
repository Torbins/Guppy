{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpDomTests;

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
  Gp.Html.TreeBuilder in '..\..\src\Gp.Html\Gp.Html.TreeBuilder.pas',
  Gp.Html.Tokenizer in '..\..\src\Gp.Html\Gp.Html.Tokenizer.pas',
  Gp.Collections in '..\..\src\Gp.Base\Gp.Collections.pas',
  Gp.Html.Entities in '..\..\src\Gp.Html\Gp.Html.Entities.pas',
  Gp.Utf16 in '..\..\src\Gp.Base\Gp.Utf16.pas',
  Gp.Events in '..\..\src\Gp.Events\Gp.Events.pas',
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
  DivEl, Span, P, A: TGpElement;
  TextNode: TGpText;
  Results: TGpElementList;
  Attr: string;
  Clone: TGpNode;

begin
  ReportMemoryLeaksOnShutdown := True;
  Doc := TGpDocument.Parse('<!DOCTYPE html><html><head><title>Test Title</title></head><body><div id="root" class="a b c" data-x="1"><span class="a">Span</span><p>Para <a href="/x">Link</a></p></div></body></html>');
  try
    Check(Doc.Kind = gpNodeDocument, 'document');
    Check(Doc.DocumentElement <> nil, 'DocumentElement');
    Check(Doc.DocumentElement.TagName = 'html', 'DocumentElement html');
    Check(Doc.Title = 'Test Title', 'Title');
    Check(Doc.FirstChild <> nil, 'FirstChild');
    Check(Doc.LastChild <> nil, 'LastChild');

    DivEl := Doc.GetElementById('root');
    Check(DivEl <> nil, 'GetElementById');
    Check(DivEl.TagName = 'div', 'TagName');
    Check(DivEl.Id = 'root', 'Id');
    Check(DivEl.ClassNameAttr = 'a b c', 'ClassNameAttr');
    Check(DivEl.HasClass('a'), 'HasClass a');
    Check(DivEl.HasClass('c'), 'HasClass c');
    Check(not DivEl.HasClass('z'), 'not HasClass');
    Check(DivEl.ClassList.Length = 3, 'ClassList length');
    Check(DivEl.ClassList[0] = 'a', 'ClassList first');
    Check(DivEl.HasAttribute('data-x'), 'HasAttribute');
    Check(DivEl.GetAttribute('data-x', Attr) and (Attr = '1'), 'GetAttribute');
    Check(DivEl.GetAttributeOrDefault('nope', 'd') = 'd', 'GetAttributeOrDefault');
    Check(DivEl.Parent <> nil, 'Parent');
    Check(DivEl.OwnerDocument = Doc, 'OwnerDocument');

    DivEl.SetAttribute('data-x', '2');
    Check(DivEl.GetAttribute('data-x', Attr) and (Attr = '2'), 'SetAttribute existing');
    DivEl.SetAttribute('data-y', '3');
    Check(DivEl.GetAttribute('data-y', Attr) and (Attr = '3'), 'SetAttribute new');
    DivEl.RemoveAttribute('data-y');
    Check(not DivEl.HasAttribute('data-y'), 'RemoveAttribute');

    Span := DivEl.QuerySelector('span');
    Check(Span <> nil, 'Element.QuerySelector span');
    Check(Span.TextContent = 'Span', 'span TextContent');
    P := Doc.QuerySelector('div#root p');
    Check(P <> nil, 'QuerySelector div#root p');
    Check(P.QuerySelector('a').GetAttribute('href', Attr) and (Attr = '/x'), 'nested QuerySelector');
    Check(Doc.QuerySelector('a[href="/x"]') <> nil, 'attribute selector');
    Check(Doc.QuerySelector('.a.b.c') <> nil, 'multiple classes');
    Check(Doc.QuerySelector('div > span') <> nil, 'child combinator');
    Check(Doc.QuerySelector('body span') <> nil, 'descendant combinator');
    Check(Doc.QuerySelector('div, span') <> nil, 'selector group');
    Check(Doc.QuerySelector('p').Matches('p'), 'Matches p');
    Check(Doc.QuerySelector('span').Matches('.a'), 'Matches class');
    Check(not Doc.QuerySelector('span').Matches('#root'), 'not Matches id');

    Results := Doc.QuerySelectorAll('.a');
    Check(Length(Results) = 2, 'QuerySelectorAll class count');
    Results := Doc.QuerySelectorAll('span, a');
    Check(Length(Results) = 2, 'QuerySelectorAll groups');
    var Coll := Doc.GetElementsByTagName('span');
    try
      Check((Coll.Length = 1) and (Coll[0].TagName = 'span'), 'GetElementsByTagName');
    finally
      Coll.Free;
    end;
    Coll := Doc.GetElementsByClassName('a');
    try
      Check(Coll.Length = 2, 'GetElementsByClassName');
    finally
      Coll.Free;
    end;
    Results := DivEl.QuerySelectorAll('span');
    Check(Length(Results) = 1, 'Element.QuerySelectorAll');

    A := Doc.QuerySelector('a');
    Check(A <> nil, 'a element');
    Check(A.Kind = gpNodeElement, 'element kind');
    Check(A.TextContent = 'Link', 'a TextContent');

    var SawSpan := False;
    var SawP := False;
    for var C in DivEl do
    begin
      if (C.Kind = gpNodeElement) and (C.Name = 'span') then SawSpan := True;
      if (C.Kind = gpNodeElement) and (C.Name = 'p') then SawP := True;
    end;
    Check(SawSpan and SawP, 'for-in children');

    Clone := DivEl.Clone(True);
    try
      Check(Clone.Kind = gpNodeElement, 'Clone kind');
      Check(Clone.ChildCount = DivEl.ChildCount, 'Clone deep child count');
      Check(Clone.TextContent = DivEl.TextContent, 'Clone text');
    finally
      Clone.Free;
    end;

    TextNode := Doc.CreateTextNode('x');
    Check(TextNode.Kind = gpNodeText, 'CreateTextNode');
    Check(TextNode.Data = 'x', 'text node data');
    TextNode.Free;

    var NewEl := Doc.CreateElement('span');
    Check(NewEl.TagName = 'span', 'CreateElement');
    NewEl.Free;

    var Frag := Doc.CreateDocumentFragment;
    Check(Frag.Kind = gpNodeDocumentFragment, 'CreateDocumentFragment');
    Frag.Free;

    var CommentNode := Doc.CreateComment('c');
    Check(CommentNode.Kind = gpNodeComment, 'CreateComment');
    CommentNode.Free;
  finally
    Doc.Free;
  end;

  // ---- one selector engine (Gp.Css) behind Gp.Dom queries (PLAN R5) ----
  Doc := TGpDocument.Parse('<body><ul id="l"><li id="i1" class="a">1</li><li id="i2" class="a b">2</li>' +
    '<li id="i3">3</li><li id="i4" class="a">4</li></ul></body>');
  try
    Results := Doc.QuerySelectorAll('li:nth-child(2n) + li');
    Check((Length(Results) = 1) and (Results[0].Id = 'i3'), 'nth-child + adjacent sibling');
    Results := Doc.QuerySelectorAll('#i1 ~ li');
    Check(Length(Results) = 3, 'general sibling ~');
    Results := Doc.QuerySelectorAll('li:not(.a)');
    Check((Length(Results) = 1) and (Results[0].Id = 'i3'), ':not');
    Results := Doc.QuerySelectorAll('ul:has(> li.b)');
    Check(Length(Results) = 1, ':has');
    Check(Doc.QuerySelector('li:last-child').Id = 'i4', ':last-child');
    Check(Length(Doc.QuerySelectorAll('li[')) = 0,'invalid selector -> no match');
    Check(Doc.QuerySelector('li[') = nil, 'invalid selector -> nil');

    var I3 := Doc.GetElementById('i3');
    Check(I3.Closest('.a:not(.b)') = nil, 'closest none on ancestors');
    Check(Doc.GetElementById('i4').Closest('.a:not(.b)').Id = 'i4', 'closest self');
    Check(I3.Closest('ul').Id = 'l', 'closest ancestor');
    Check(I3.Closest('body > ul') <> nil, 'closest complex');
    Check(I3.Closest('li[') = nil, 'closest invalid -> nil');

    var Ul := Doc.GetElementById('l');
    Check(Ul.QuerySelector('ul') = nil, 'element querySelector excludes self');
    Check(Length(Ul.QuerySelectorAll('li.a')) = 3, 'element querySelectorAll descendants');
    Check(Ul.QuerySelector('li + li').Id = 'i2', 'element querySelector combinator');
    Check(Doc.GetElementById('i2').Matches('ul > li.a.b:nth-of-type(2)'), 'Matches full engine');
  finally
    Doc.Free;
  end;

  Writeln('GpDomTests PASS');
end.
