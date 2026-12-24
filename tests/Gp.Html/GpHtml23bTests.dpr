{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpHtml23bTests;

// PLAN 23.b: insertion modes + implied <html>/<head>/<body> + implied end tags
// (staged subset; no tables/frameset yet).

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

uses
  System.SysUtils,
  Gp.Base in '..\..\src\Gp.Base\Gp.Base.pas',
  Gp.Utf16 in '..\..\src\Gp.Base\Gp.Utf16.pas',
  Gp.Utf8 in '..\..\src\Gp.Base\Gp.Utf8.pas',
  Gp.Html.Tokenizer in '..\..\src\Gp.Html\Gp.Html.Tokenizer.pas',
  Gp.Collections in '..\..\src\Gp.Base\Gp.Collections.pas',
  Gp.Html.Entities in '..\..\src\Gp.Html\Gp.Html.Entities.pas',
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
  Gp.Url in '..\..\src\Gp.Url\Gp.Url.pas',
  Gp.Events in '..\..\src\Gp.Events\Gp.Events.pas',
  Gp.Css in '..\..\src\Gp.Css\Gp.Css.pas',
  Gp.Cssom in '..\..\src\Gp.Css\Gp.Cssom.pas',
  Gp.CssTypedOM in '..\..\src\Gp.Css\Gp.CssTypedOM.pas',
  Gp.Task in '..\..\src\Gp.Base\Gp.Task.pas',
  Gp.Color in '..\..\src\Gp.Base\Gp.Color.pas',
  Gp.Types in '..\..\src\Gp.Base\Gp.Types.pas',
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

function El(const Root: TGpNode; const Name: string): TGpNode;
begin
  Result := FindFirst(Root, gpNodeElement, Name);
end;

function DescendantNamed(const N: TGpNode; const Name: string): TGpNode;
begin
  Result := nil;
  if N = nil then Exit;
  for var C in N do
  begin
    if (C.Kind = gpNodeElement) and SameText(C.Name, Name) then Exit(C);
    Result := DescendantNamed(C, Name);
    if Result <> nil then Exit;
  end;
end;

function ChildElementCount(const N: TGpNode): Integer;
begin
  Result := 0;
  if N = nil then Exit;
  for var C in N do
    if C.Kind = gpNodeElement then Inc(Result);
end;

begin
  ReportMemoryLeaksOnShutdown := True;

  // ---- implied <html>/<head>/<body> ----
  var Doc := TGpHtmlTreeBuilder.Build('<p>x');
  try
    var Html := El(Doc, 'html');
    Check(Html <> nil, 'implied html');
    Check(El(Doc, 'head') <> nil, 'implied head');
    var Body := El(Doc, 'body');
    Check(Body <> nil, 'implied body');
    Check(Html.Parent = Doc, 'html parent doc');
    Check(El(Body, 'p') <> nil, 'p in body');
  finally
    Doc.Free;
  end;

  // ---- explicit skeleton, attrs merged, not duplicated ----
  Doc := TGpHtmlTreeBuilder.Build('<!DOCTYPE html><html lang="en"><head><title>T</title></head><body class="c"><p>x</p></body></html>');
  try
    Check(FindFirst(Doc, gpNodeDocumentType, '') <> nil, 'doctype');
    Check(ChildElementCount(El(Doc, 'html')) = 2, 'html has head+body only');
    var V: string;
    Check(TGpElement(El(Doc, 'html')).GetAttribute('lang', V) and (V = 'en'), 'html attr');
    Check(TGpElement(El(Doc, 'body')).GetAttribute('class', V) and (V = 'c'), 'body attr');
    Check(El(Doc, 'head').TextContent = 'T', 'title in head');
    Check(El(El(Doc, 'head'), 'title') <> nil, 'title in head elem');
    Check(El(El(Doc, 'body'), 'title') = nil, 'title not in body');
  finally
    Doc.Free;
  end;

  // ---- head content routed to <head>; body content to <body> ----
  Doc := TGpHtmlTreeBuilder.Build('<title>T</title><style>a{}</style><meta charset="utf-8"><link rel="x"><script>x</script><p>body');
  try
    var Head := El(Doc, 'head');
    Check(El(Head, 'title') <> nil, 'title->head');
    Check(El(Head, 'style') <> nil, 'style->head');
    Check(El(Head, 'meta') <> nil, 'meta->head');
    Check(El(Head, 'link') <> nil, 'link->head');
    Check(El(Head, 'script') <> nil, 'script->head');
    Check(El(Head, 'p') = nil, 'p not in head');
    Check(El(El(Doc, 'body'), 'p') <> nil, 'p->body');
  finally
    Doc.Free;
  end;

  // ---- <body> start tag never re-inserted; attrs merged ----
  Doc := TGpHtmlTreeBuilder.Build('<body><body class="k"><span>x</span></body>');
  try
    Check(ChildElementCount(El(Doc, 'html')) = 2, 'single body');
    var NoNestedBody := True;
    for var C in El(Doc, 'body') do
      if (C.Kind = gpNodeElement) and SameText(C.Name, 'body') then NoNestedBody := False;
    Check(NoNestedBody, 'no nested body');
    var V: string;
    Check(TGpElement(El(Doc, 'body')).GetAttribute('class', V) and (V = 'k'), 'body attr merged');
  finally
    Doc.Free;
  end;

  // ---- implied end tags: <p> closed by block; </p> with no p open; <li> ----
  Doc := TGpHtmlTreeBuilder.Build('<p>one<p>two<div>three</div>');
  try
    var Body := El(Doc, 'body');
    // two <p> + one <div>, not nested
    Check(DescendantNamed(El(Body, 'p'), 'p') = nil, 'p not nested');
    Check(DescendantNamed(El(Body, 'p'), 'div') = nil, 'div not inside p');
  finally
    Doc.Free;
  end;

  for var Tag in TArray<string>.Create('listing', 'summary', 'search', 'xmp') do
  begin
    Doc := TGpHtmlTreeBuilder.Build('<p>foo<' + Tag + '>bar</' + Tag + '>');
    try
      Check(El(Doc, Tag) <> nil, Tag + ' inserted');
      Check(DescendantNamed(El(Doc, 'p'), Tag) = nil, Tag + ' not inside p');
      Check(El(Doc, Tag).Parent = El(Doc, 'body'), Tag + ' closes p sibling');
    finally
      Doc.Free;
    end;
  end;

  Doc := TGpHtmlTreeBuilder.Build('a</p>b');
  try
    var P := El(Doc, 'p');
    Check((P <> nil) and (P.TextContent = ''), 'orphan </p> inserts empty p');
  finally
    Doc.Free;
  end;

  Doc := TGpHtmlTreeBuilder.Build('<ul><li>a<li>b<li>c</ul>');
  try
    var Ul := El(Doc, 'ul');
    Check(Ul <> nil, 'ul');
    Check(ChildElementCount(Ul) = 3, 'li implied close -> 3 siblings');
    Check(DescendantNamed(El(Ul, 'li'), 'li') = nil, 'li not nested');
  finally
    Doc.Free;
  end;

  // ---- mismatched-tag tolerance ----
  Doc := TGpHtmlTreeBuilder.Build('<p><b>bold</p>after</b>');
  try
    Check(El(Doc, 'b').TextContent = 'bold', 'mismatched tolerated');
  finally
    Doc.Free;
  end;

  // ---- comments / CDATA ----
  Doc := TGpHtmlTreeBuilder.Build('<body><!--c--><![CDATA[x]]></body>');
  try
    Check(FindFirst(Doc, gpNodeComment, '') <> nil, 'comment');
    // In HTML content <![CDATA[...]]> is a bogus comment, not a CDATA node.
    Check(FindFirst(Doc, gpNodeCData, '') = nil, 'cdata in html is comment');
  finally
    Doc.Free;
  end;

  Writeln('GpHtml23bTests PASS');
end.
