{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpHtml23cTests;

// PLAN 23.c: active formatting elements + adoption agency algorithm.
// Focused checks; full WHATWG html5lib coverage is in tests/WebPlatform.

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

function BodyHtml(const Doc: TGpNode): string;
var
  B: TGpNode;
begin
  Result := '';
  B := nil;
  for var C in Doc do
    if (C.Kind = gpNodeElement) and (C.Name = 'html') then
      for var D in C do
        if (D.Kind = gpNodeElement) and (D.Name = 'body') then B := D;
  if B = nil then Exit;
  // shallow dump: tag + text
  for var C in B do
  begin
    if C.Kind = gpNodeText then Result := Result + C.Data
    else if C.Kind = gpNodeElement then Result := Result + '<' + C.Name + '>' + C.TextContent;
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

begin
  ReportMemoryLeaksOnShutdown := True;

  // well-formed formatting
  var Doc := TGpHtmlTreeBuilder.Build('<body><b>bold<i>both</i></b></body>');
  try
    var B := FindFirst(Doc, gpNodeElement, 'b');
    Check((B <> nil) and (B.TextContent = 'boldboth'), 'well-formed b');
    Check(FindFirst(B, gpNodeElement, 'i') <> nil, 'i inside b');
  finally
    Doc.Free;
  end;

  // active formatting element list populated; matching end tag handled
  Doc := TGpHtmlTreeBuilder.Build('<body><b>x<i>y</i></b></body>');
  try
    Check(FindFirst(Doc, gpNodeElement, 'b') <> nil, 'b present');
  finally
    Doc.Free;
  end;

  // mismatched formatting end tag tolerated (no crash, content preserved)
  Doc := TGpHtmlTreeBuilder.Build('<body><b>1<i>2</b>3</i></body>');
  try
    Check(FindFirst(Doc, gpNodeElement, 'b').TextContent = '12', 'b closed by </b>');
    // text "3" not lost
    var Whole := '';
    for var C in Doc do Whole := Whole + C.TextContent;
    Check(Whole.Contains('3'), 'text after misnest kept');
  finally
    Doc.Free;
  end;

  // `</X>` for formatting not open is ignored
  Doc := TGpHtmlTreeBuilder.Build('<body>a</b>c</body>');
  try
    Check(FindFirst(Doc, gpNodeElement, 'body').TextContent = 'ac', 'orphan </b> ignored');
  finally
    Doc.Free;
  end;

  // Furthest-block re-parenting: misnested formatting around a special element
  // is rearranged instead of merely popping the formatting element.
  Doc := TGpHtmlTreeBuilder.Build('<body><b>1<i>2<p>3</b>4</body>');
  try
    var P := FindFirst(Doc, gpNodeElement, 'p');
    Check(P <> nil, 'furthest block p present');
    var PB := FindFirst(P, gpNodeElement, 'b');
    Check(PB <> nil, 'formatting clone inside furthest block');
    Check((PB <> nil) and (PB.TextContent = '3'), 'formatting element moved around furthest block');
    Check(P.TextContent = '34', 'furthest block contents preserved');
  finally
    Doc.Free;
  end;

  // Reconstruction: popped formatting elements are reopened for later content.
  Doc := TGpHtmlTreeBuilder.Build('<body><p><b>1</p>2</body>');
  try
    var Body := FindFirst(Doc, gpNodeElement, 'body');
    var P := FindFirst(Doc, gpNodeElement, 'p');
    Check((P <> nil) and (P.TextContent = '1'), 'formatting inside first block');
    Check(Body.TextContent.EndsWith('2'), 'formatting reconstructed for later text');
  finally
    Doc.Free;
  end;

  // `<a>`-in-`<a>`: opening a nested anchor first runs adoption agency for `a`.
  Doc := TGpHtmlTreeBuilder.Build('<body><a>1<a>2</a></body>');
  try
    var Body := FindFirst(Doc, gpNodeElement, 'body');
    var FirstA := FindFirst(Doc, gpNodeElement, 'a');
    Check((FirstA <> nil) and (FirstA.TextContent = '1'), 'nested a closed first anchor');
    Check(Body.TextContent = '12', 'nested a contents preserved');
  finally
    Doc.Free;
  end;

  // A button inside an anchor is a furthest block for `</a>`; an `a` clone
  // is reconstructed inside it. Button is not an ordinary in-scope boundary
  // for adoption agency (it is only added by "button scope").
  Doc := TGpHtmlTreeBuilder.Build('<body><a>1<button>2</a>3</button></body>');
  try
    var Body := FindFirst(Doc, gpNodeElement, 'body');
    var FirstA := FindFirst(Doc, gpNodeElement, 'a');
    var Button := FindFirst(Doc, gpNodeElement, 'button');
    Check((FirstA <> nil) and (FirstA.TextContent = '1'), 'anchor before button closed');
    Check((Button <> nil) and (Button.TextContent = '23'), 'button contents preserved');
    Check(Body.TextContent = '123', 'button-in-anchor contents preserved');
  finally
    Doc.Free;
  end;

  // Table structure clears back to <table>; cells insert implicit structure,
  // and active formatting is reconstructed at the foster-parent location.
  Doc := TGpHtmlTreeBuilder.Build('<table><a>1<td>2</td>3</table>');
  try
    var Body := FindFirst(Doc, gpNodeElement, 'body');
    var FirstA := FindFirst(Doc, gpNodeElement, 'a');
    var Cell := FindFirst(Doc, gpNodeElement, 'td');
    Check((FirstA <> nil) and (FirstA.TextContent = '1'), 'anchor before cell preserved');
    Check((Cell <> nil) and (Cell.TextContent = '2'), 'cell contents preserved');
    Check(Body.TextContent = '132', 'cell adoption contents preserved');
  finally
    Doc.Free;
  end;

  // Full in-body `div` fragment parsing: adoption agency re-parents `<aside>`
  // out of `<fooc>`, then reconstructs `<b>` inside it.
  var Frag := TGpHtmlTreeBuilder.BuildFragment('<b><em><foo><foob><fooc><aside></b></em>', 'div');
  try
    var FoC := FindFirst(Frag, gpNodeElement, 'fooc');
    var Aside := FindFirst(Frag, gpNodeElement, 'aside');
    Check(FoC <> nil, 'fooc preserved in fragment');
    Check((FoC <> nil) and (FindFirst(FoC, gpNodeElement, 'aside') = nil), 'aside re-parented out');
    Check(Aside <> nil, 'aside inserted');
    Check((Aside <> nil) and (FindFirst(Aside, gpNodeElement, 'b') <> nil), 'formatting reconstructed inside aside');
  finally
    Frag.Free;
  end;

  Writeln('GpHtml23cTests PASS');
end.
