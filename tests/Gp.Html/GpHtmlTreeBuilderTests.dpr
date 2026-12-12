{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpHtmlTreeBuilderTests;

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

uses
  System.SysUtils,
  Gp.Utf16 in '..\..\src\Gp.Base\Gp.Utf16.pas',
  Gp.Html.Tokenizer in '..\..\src\Gp.Html\Gp.Html.Tokenizer.pas',
  Gp.Collections in '..\..\src\Gp.Base\Gp.Collections.pas',
  Gp.Html.Entities in '..\..\src\Gp.Html\Gp.Html.Entities.pas',
  Gp.Dom in '..\..\src\Gp.Dom\Gp.Dom.pas',
  Gp.Events in '..\..\src\Gp.Events\Gp.Events.pas',
  Gp.Css in '..\..\src\Gp.Css\Gp.Css.pas',
  Gp.Html.TreeBuilder in '..\..\src\Gp.Html\Gp.Html.TreeBuilder.pas';

procedure Check(Condition: Boolean; const Name: string);
begin
  if not Condition then
  begin
    Writeln('FAIL ', Name);
    Halt(1);
  end;
end;

function FindFirst(const Root: TGpNode; const Kind: TGpNodeKind; const Name: string): TGpNode;
begin
  Result := nil;
  if Root = nil then Exit;
  if (Root.Kind = Kind) and ((Name = '') or SameText(Root.Name, Name)) then Exit(Root);
  for var C in Root do
  begin
    Result := FindFirst(C, Kind, Name);
    if Result <> nil then Exit;
  end;
end;

var
  Doc, B, BR, A, P, TextNode: TGpNode;
  Attr: string;

begin
  ReportMemoryLeaksOnShutdown := True;
  Doc := TGpHtmlTreeBuilder.Build('<!DOCTYPE html><html><body>Hello <b class="x" title="a&amp;b">World</b><br/><p>Para &amp; entity</p></body></html>');
  try
    Check(Doc.Kind = gpNodeDocument, 'document root');
    Check(FindFirst(Doc, gpNodeDocumentType, '') <> nil, 'doctype');
    Check(FindFirst(Doc, gpNodeElement, 'html') <> nil, 'html element');
    Check(FindFirst(Doc, gpNodeElement, 'body') <> nil, 'body element');

    B := FindFirst(Doc, gpNodeElement, 'b');
    Check(B <> nil, 'b element');
    Check(B.Kind = gpNodeElement, 'element kind');
    Check(B.Name = 'b', 'element name');
    Check(TGpElement(B).HasAttribute('class'), 'HasAttribute');
    Check(TGpElement(B).GetAttribute('class', Attr) and (Attr = 'x'), 'attribute value');
    Check(TGpElement(B).GetAttribute('title', Attr) and (Attr = 'a&b'), 'attribute entity decoded');
    Check(B.ChildCount = 1, 'b child count');
    Check(B.Child[0].Kind = gpNodeText, 'text child kind');
    Check(B.Child[0].Data = 'World', 'text child data');
    Check(B.TextContent = 'World', 'TextContent');
    Check(B.Parent <> nil, 'Parent');
    Check(B.FirstChild = B.Child[0], 'first child');

    BR := FindFirst(Doc, gpNodeElement, 'br');
    Check(BR <> nil, 'br void');
    Check(BR.Parent = FindFirst(Doc, gpNodeElement, 'body'), 'br parent body');
    Check(BR.ChildCount = 0, 'void no children');

    P := FindFirst(Doc, gpNodeElement, 'p');
    Check(P <> nil, 'p');
    Check(P.TextContent = 'Para & entity', 'text entity decoded');
    Check(P.Parent = FindFirst(Doc, gpNodeElement, 'body'), 'parent body');

    var SawHello := False;
    var SawB := False;
    for var C in FindFirst(Doc, gpNodeElement, 'body') do
    begin
      if (C.Kind = gpNodeText) and (C.Data.Contains('Hello')) then SawHello := True;
      if (C.Kind = gpNodeElement) and (C.Name = 'b') then SawB := True;
    end;
    Check(SawHello and SawB, 'for-in children');

    Check(Doc.FirstChild <> nil, 'FirstChild');
    Check(Doc.LastChild <> nil, 'LastChild');
    Check(Doc.Child[0].Kind = gpNodeDocumentType, 'Child[]');
  finally
    Doc.Free;
  end;

  Doc := TGpHtmlTreeBuilder.Build('<div><span>x</span></div><p>y');
  try
    Check(FindFirst(Doc, gpNodeElement, 'span').TextContent = 'x', 'nested');
    Check(FindFirst(Doc, gpNodeElement, 'p').TextContent = 'y', 'unclosed element allowed');
  finally
    Doc.Free;
  end;

  Doc := TGpHtmlTreeBuilder.Build('<p><b>bold</p>after</b>');
  try
    Check(FindFirst(Doc, gpNodeElement, 'b').TextContent = 'bold', 'mismatched nesting tolerated');
  finally
    Doc.Free;
  end;

  Doc := TGpHtmlTreeBuilder.Build('a<!--c-->b');
  try
    Check(Doc.TextContent = 'ab', 'comment no text');
    var SawComment := False;
    // PLAN 23.b: implied <html>/<head>/<body>; comment is inside <body>
    var Body := FindFirst(Doc, gpNodeElement, 'body');
    for var C in Body do
      if C.Kind = gpNodeComment then SawComment := True;
    Check(SawComment, 'comment node');
  finally
    Doc.Free;
  end;

  // <template> in head: contents go to the template element (in-template mode).
  Doc := TGpHtmlTreeBuilder.Build('<template>Hello</template>');
  try
    var Tpl := FindFirst(Doc, gpNodeElement, 'template');
    Check(Tpl <> nil, 'head template exists');
    Check(Tpl.Parent = FindFirst(Doc, gpNodeElement, 'head'), 'head template parent');
    Check(TGpTemplateElement(Tpl).Content.TextContent = 'Hello', 'head template content text');
  finally
    Doc.Free;
  end;

  // An end tag inside a template cannot close elements outside it.
  Doc := TGpHtmlTreeBuilder.Build('<div><template></div>Hello');
  try
    var Tpl2 := FindFirst(Doc, gpNodeElement, 'template');
    Check(Tpl2 <> nil, 'div template exists');
    Check(TGpTemplateElement(Tpl2).Content.TextContent = 'Hello', 'template-boundary end tag ignored');
    Check(Tpl2.Parent.Name = 'div', 'template still inside div');
  finally
    Doc.Free;
  end;

  // Frameset document: frameset replaces body, no body element remains.
  Doc := TGpHtmlTreeBuilder.Build('<frameset><frame></frameset>');
  try
    var Fs := FindFirst(Doc, gpNodeElement, 'frameset');
    Check(Fs <> nil, 'frameset element exists');
    Check(Fs.Parent = FindFirst(Doc, gpNodeElement, 'html'), 'frameset parent is html');
    Check(FindFirst(Doc, gpNodeElement, 'frame') <> nil, 'frame element exists');
    Check(FindFirst(Doc, gpNodeElement, 'body') = nil, 'no body in frameset document');
  finally
    Doc.Free;
  end;

  // Non-whitespace text makes frameset-ok false: a later <frameset> is ignored.
  Doc := TGpHtmlTreeBuilder.Build('x<frameset></frameset>');
  try
    Check(FindFirst(Doc, gpNodeElement, 'frameset') = nil, 'frameset after text ignored');
    Check(FindFirst(Doc, gpNodeElement, 'body').TextContent = 'x', 'text kept in body');
  finally
    Doc.Free;
  end;

  // Ruby annotations become siblings via implied end tags.
  Doc := TGpHtmlTreeBuilder.Build('<ruby>a<rb>b<rt>c</ruby>');
  try
    var Ruby := FindFirst(Doc, gpNodeElement, 'ruby');
    Check(Ruby <> nil, 'ruby exists');
    Check(Ruby.ChildCount = 3, 'ruby children are siblings');
    Check((Ruby.Child[0].Kind = gpNodeText) and (Ruby.Child[1].Name = 'rb') and (Ruby.Child[2].Name = 'rt'),
      'ruby rb/rt sibling order');
  finally
    Doc.Free;
  end;

  // A heading start tag pops an open heading.
  Doc := TGpHtmlTreeBuilder.Build('<h1>a<h2>b');
  try
    var BodyEl := FindFirst(Doc, gpNodeElement, 'body');
    Check((BodyEl.ChildCount = 2) and (BodyEl.Child[0].Name = 'h1') and (BodyEl.Child[1].Name = 'h2'),
      'headings are siblings');
  finally
    Doc.Free;
  end;

  // U+0000 character tokens are ignored in HTML content.
  Doc := TGpHtmlTreeBuilder.Build('<body>a' + #0 + 'b');
  try
    Check(FindFirst(Doc, gpNodeElement, 'body').TextContent = 'ab', 'nul ignored in body text');
  finally
    Doc.Free;
  end;

  Writeln('GpHtmlTreeBuilderTests PASS');
end.
