{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpHtml23cTests;

// PLAN 23.c (staged): active formatting elements + simplified adoption agency.
// Scope: no furthest-block re-parenting, no markers, no reconstruction.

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
  Gp.Html.Entities in '..\..\src\Gp.Html\Gp.Html.Entities.pas',
  Gp.Html.TreeBuilder in '..\..\src\Gp.Html\Gp.Html.TreeBuilder.pas';

procedure Check(Condition: Boolean; const Name: string);
begin
  if not Condition then
  begin
    Writeln('FAIL ', Name);
    Halt(1);
  end;
end;

function BodyHtml(const Doc: TGpHtmlNode): string;
var
  B: TGpHtmlNode;
begin
  Result := '';
  for var C in Doc do
    if (C.Kind = TGpHtmlNodeKind.gpHtmlElement) and (C.Name = 'html') then
      for var D in C do
        if (D.Kind = TGpHtmlNodeKind.gpHtmlElement) and (D.Name = 'body') then B := D;
  if B = nil then Exit;
  // shallow dump: tag + text
  for var C in B do
  begin
    if C.Kind = TGpHtmlNodeKind.gpHtmlText then Result := Result + C.Data
    else if C.Kind = TGpHtmlNodeKind.gpHtmlElement then Result := Result + '<' + C.Name + '>' + C.TextContent;
  end;
end;

function FindFirst(const Root: TGpHtmlNode; const Kind: TGpHtmlNodeKind; const Name: string): TGpHtmlNode;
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
    var B := FindFirst(Doc, TGpHtmlNodeKind.gpHtmlElement, 'b');
    Check((B <> nil) and (B.TextContent = 'boldboth'), 'well-formed b');
    Check(FindFirst(B, TGpHtmlNodeKind.gpHtmlElement, 'i') <> nil, 'i inside b');
  finally
    Doc.Free;
  end;

  // active formatting element list populated; matching end tag handled
  Doc := TGpHtmlTreeBuilder.Build('<body><b>x<i>y</i></b></body>');
  try
    Check(FindFirst(Doc, TGpHtmlNodeKind.gpHtmlElement, 'b') <> nil, 'b present');
  finally
    Doc.Free;
  end;

  // mismatched formatting end tag tolerated (no crash, content preserved)
  Doc := TGpHtmlTreeBuilder.Build('<body><b>1<i>2</b>3</i></body>');
  try
    Check(FindFirst(Doc, TGpHtmlNodeKind.gpHtmlElement, 'b').TextContent = '12', 'b closed by </b>');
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
    Check(FindFirst(Doc, TGpHtmlNodeKind.gpHtmlElement, 'body').TextContent = 'ac', 'orphan </b> ignored');
  finally
    Doc.Free;
  end;

  Writeln('GpHtml23cTests PASS');
end.
