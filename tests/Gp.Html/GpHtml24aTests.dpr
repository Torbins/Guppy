{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpHtml24aTests;

// PLAN 24.a (staged): HTML fragment parsing algorithm with context element.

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

function FragText(const Src, Ctx: string): string;
var
  D: TGpHtmlNode;
begin
  D := TGpHtmlTreeBuilder.BuildFragment(Src, Ctx);
  try
    Result := D.TextContent;
  finally
    D.Free;
  end;
end;

function FragHas(const Src, Ctx, ChildName: string): Boolean;
var
  D, R: TGpHtmlNode;
begin
  D := TGpHtmlTreeBuilder.BuildFragment(Src, Ctx);
  try
    Result := False;
    for var C in D do
      if (C.Kind = TGpHtmlNodeKind.gpHtmlElement) and SameText(C.Name, ChildName) then Exit(True);
  finally
    D.Free;
  end;
end;

begin
  ReportMemoryLeaksOnShutdown := True;

  // no synthetic context element in output
  var D := TGpHtmlTreeBuilder.BuildFragment('<b>x</b>', 'div');
  try
    Check(D.ChildCount = 1, 'no context element in output');
    Check((D.FirstChild <> nil) and (D.FirstChild.Name = 'b'), 'context not inserted');
  finally
    D.Free;
  end;

  // default (no context) still works
  D := TGpHtmlTreeBuilder.BuildFragment('<i>y</i>');
  try
    Check(FragHas('<i>y</i>', '', 'i'), 'no-context fragment');
  finally
    D.Free;
  end;

  // template context
  Check(FragHas('<b>x</b>', 'template', 'b'), 'template context');
  Check(FragText('<b>x</b>', 'template') = 'x', 'template context text');
  // `</template>` inside fragment against context root is ignored
  Check(FragText('a</template>b', 'template') = 'ab', 'closing context ignored');

  // select context: <option> kept
  Check(FragHas('<option>1</option>', 'select', 'option'), 'select context option');
  // tr context: <td> kept
  Check(FragHas('<td>x</td>', 'tr', 'td'), 'tr context td');
  // `</tr>` against context root ignored
  Check(FragText('a<td>b', 'tr').Contains('b'), 'tr context td text');

  // Raw-text / RCDATA tokenizer initial-state adjustment for fragment context.
  Check(FragText('&amp;<b>x</b>', 'title') = '&<b>x</b>', 'title RCDATA initial state');
  Check(FragText('&lt;b&gt;<i>x</i>', 'textarea') = '<b><i>x</i>', 'textarea RCDATA initial state');
  Check(FragText('&amp;<b>x</b>', 'style') = '&amp;<b>x</b>', 'style RAWTEXT initial state');
  Check(FragText('&amp;<b>x</b>', 'xmp') = '&amp;<b>x</b>', 'xmp RAWTEXT initial state');
  Check(FragText('<b>x</b>', 'iframe') = '<b>x</b>', 'iframe RAWTEXT initial state');
  Check(FragText('<b>x</b>', 'noembed') = '<b>x</b>', 'noembed RAWTEXT initial state');
  Check(FragText('<b>x</b>', 'noframes') = '<b>x</b>', 'noframes RAWTEXT initial state');
  Check(FragText('if (a < b) x = "&amp;";', 'script') = 'if (a < b) x = "&amp;";', 'script data initial state');
  Check(FragText('a</plaintext><b>x</b>&amp;', 'plaintext') = 'a</plaintext><b>x</b>&amp;', 'plaintext initial state');
  Check(FragText('&amp;<b>x</b>', 'TITLE') = '&<b>x</b>', 'raw context case-insensitive');

  Writeln('GpHtml24aTests PASS');
end.
