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

function FragText(const Src, Ctx: string): string;
var
  D: TGpNode;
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
  D: TGpNode;
begin
  D := TGpHtmlTreeBuilder.BuildFragment(Src, Ctx);
  try
    Result := False;
    for var C in D do
      if (C.Kind = gpNodeElement) and SameText(C.Name, ChildName) then Exit(True);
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

  // 24.a in-table fragment insertion modes + foster parenting
  Check(FragHas('<tr><td>x</td></tr>', 'table', 'tbody'), 'table implies tbody');
  Check(FragHas('<td>x</td>', 'tbody', 'tr'), 'tbody implies tr');
  Check(FragHas('<a>x</a>', 'table', 'a'), 'table foster-parented output');
  Check(FragHas('<col>', 'colgroup', 'col'), 'colgroup context');
  Check(FragHas('<option>x</option>', 'caption', 'option'), 'caption context');

  // 24.a in-select fragment insertion modes
  D := TGpHtmlTreeBuilder.BuildFragment('<option>1<option>2', 'select');
  try
    Check(D.ChildCount = 2, 'in-select option count');
    Check((D.ChildCount >= 1) and (D.Child[0].Name = 'option') and (D.Child[0].TextContent = '1'), 'in-select first option');
    Check((D.ChildCount >= 2) and (D.Child[1].Name = 'option') and (D.Child[1].TextContent = '2'), 'in-select implied option close');
    Check(D.Child[0].ChildCount = 1, 'in-select no nested option');
  finally
    D.Free;
  end;
  Check(FragHas('<option>x</option>', 'select', 'option'), 'select context option full insertion mode');
  Check(FragHas('<optgroup><option>x</option></optgroup>', 'select', 'optgroup'), 'select optgroup');
  Check(FragHas('<hr><option>x</option>', 'select', 'hr'), 'select hr');
  Check(FragHas('<keygen><option>x</option>', 'select', 'keygen'), 'select keygen'); // we insert keygen rather than discarding it
  Check(FragHas('<script>x</script><option>y</option>', 'select', 'script'), 'select script');
  Check(FragHas('<option>x</option>', 'select', 'option'), 'select source matching tag');

  // 24.a in-template fragment insertion modes
  Check(FragHas('<b>x</b>', 'template', 'b'), 'template full insertion mode');
  Check(FragHas('<td>x</td>', 'template', 'td'), 'template table cell dispatch');
  Check(FragHas('<tr><td>x</td></tr>', 'template', 'tr'), 'template table row dispatch');
  Check(FragHas('<caption>x</caption>', 'template', 'caption'), 'template caption dispatch');
  Check(FragHas('<col>', 'template', 'col'), 'template column dispatch');
  Check(FragHas('<option>x</option>', 'template', 'option'), 'template select/option dispatch');
  Check(FragHas('<style>x</style><td>y</td>', 'template', 'style'), 'template style + table reprocess');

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
