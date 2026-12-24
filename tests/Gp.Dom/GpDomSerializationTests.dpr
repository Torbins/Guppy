{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpDomSerializationTests;

// PLAN 24.c: HTML serialization algorithm conformance (raw-text children, attr escaping, <template>, void).

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

uses
  System.SysUtils,
  Gp.Base in '..\..\src\Gp.Base\Gp.Base.pas',
  Gp.Types in '..\..\src\Gp.Base\Gp.Types.pas',
  Gp.Utf16 in '..\..\src\Gp.Base\Gp.Utf16.pas',
  Gp.Utf8 in '..\..\src\Gp.Base\Gp.Utf8.pas',
  Gp.Events in '..\..\src\Gp.Events\Gp.Events.pas',
  Gp.Css in '..\..\src\Gp.Css\Gp.Css.pas',
  Gp.Cssom in '..\..\src\Gp.Css\Gp.Cssom.pas',
  Gp.CssTypedOM in '..\..\src\Gp.Css\Gp.CssTypedOM.pas',
  Gp.Task in '..\..\src\Gp.Base\Gp.Task.pas',
  Gp.Color in '..\..\src\Gp.Base\Gp.Color.pas',
  Gp.Html.Tokenizer in '..\..\src\Gp.Html\Gp.Html.Tokenizer.pas',
  Gp.Collections in '..\..\src\Gp.Base\Gp.Collections.pas',
  Gp.Html.Entities in '..\..\src\Gp.Html\Gp.Html.Entities.pas',
  Gp.Html.TreeBuilder in '..\..\src\Gp.Html\Gp.Html.TreeBuilder.pas',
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
  Gp.Url in '..\..\src\Gp.Url\Gp.Url.pas';

procedure Check(Condition: Boolean; const Name: string);
begin
  if not Condition then
  begin
    Writeln('FAIL ', Name);
    Halt(1);
  end;
end;

var
  Doc: TGpDocument;
  N: TGpNode;

begin
  ReportMemoryLeaksOnShutdown := True;

  // normal text escaped
  Doc := TGpDocument.Parse('<body><p>a&amp;b &lt;x&gt; &quot;q&quot;</p></body>');
  try
    N := Doc.QuerySelector('p');
    Check(N.InnerHTML = 'a&amp;b &lt;x&gt; "q"', 'text escaped');
    Check(N.TextContent = 'a&b <x> "q"', 'text raw');
  finally
    Doc.Free;
  end;

  // attribute values escaped (& and ")
  Doc := TGpDocument.Parse('<body><a title="a&amp;b&quot;c">x</a></body>');
  try
    N := Doc.QuerySelector('a');
    Check(N.OuterHTML = '<a title="a&amp;b&quot;c">x</a>', 'attr escaped');
  finally
    Doc.Free;
  end;

  // void elements: no end tag, no children
  Doc := TGpDocument.Parse('<body><br><img src="x"><hr></body>');
  try
    Check(Doc.QuerySelector('br').OuterHTML = '<br>', 'void br');
    Check(Doc.QuerySelector('img').OuterHTML = '<img src="x">', 'void img');
    Check(Doc.QuerySelector('hr').OuterHTML = '<hr>', 'void hr');
  finally
    Doc.Free;
  end;

  // raw-text children NOT escaped: <script>, <style>
  Doc := TGpDocument.Parse('<body><script>if (a<b) { x = 1 & 2; }</script><style>a::before{content:"&amp;"}</style></body>');
  try
    Check(Doc.QuerySelector('script').InnerHTML = 'if (a<b) { x = 1 & 2; }', 'script rawtext not escaped');
    Check(Doc.QuerySelector('script').OuterHTML = '<script>if (a<b) { x = 1 & 2; }</script>', 'script outer rawtext');
    Check(Pos('&amp;', Doc.QuerySelector('style').InnerHTML) > 0, 'style rawtext not escaped');
  finally
    Doc.Free;
  end;

  // <template> serialized with Content
  Doc := TGpDocument.Parse('<body><template><b>x</b></template></body>');
  try
    Check(Doc.QuerySelector('template').OuterHTML = '<template><b>x</b></template>', 'template serialized');
  finally
    Doc.Free;
  end;

  Writeln('GpDomSerializationTests PASS');
end.
