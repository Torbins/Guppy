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
  Gp.Html.TreeBuilder in '..\..\src\Gp.Html\Gp.Html.TreeBuilder.pas',
  Gp.Html.Tokenizer in '..\..\src\Gp.Html\Gp.Html.Tokenizer.pas',
  Gp.Html.Entities in '..\..\src\Gp.Html\Gp.Html.Entities.pas',
  Gp.Utf16 in '..\..\src\Gp.Base\Gp.Utf16.pas',
  Gp.Events in '..\..\src\Gp.Events\Gp.Events.pas';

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
    Check(DivEl.ClassName = 'a b c', 'ClassName');
    Check(DivEl.HasClass('a'), 'HasClass a');
    Check(DivEl.HasClass('c'), 'HasClass c');
    Check(not DivEl.HasClass('z'), 'not HasClass');
    Check(Length(DivEl.ClassList) = 3, 'ClassList length');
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
    Results := Doc.GetElementsByTagName('span');
    Check((Length(Results) = 1) and (Results[0].TagName = 'span'), 'GetElementsByTagName');
    Results := Doc.GetElementsByClassName('a');
    Check(Length(Results) = 2, 'GetElementsByClassName');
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

  Writeln('GpDomTests PASS');
end.
