{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpHtml21cTests;

// PLAN 21.c: character references inside the tokenizer state machine.
// Tokenizer output is already decoded (text states vs attribute rules);
// raw-text states are raw; Gp.Html.TreeBuilder does NOT re-decode.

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

function AllText(const ASource: string): string;
var
  T: TGpHtmlToken;
begin
  Result := '';
  for T in TGpHtmlTokenizer.Tokenize(ASource) do
    if T.Kind = TGpHtmlTokenKind.gpHtmlText then
      Result := Result + T.Data;
end;

function FirstAttrValue(const ASource, AAttr: string): string;
var
  T: TGpHtmlToken;
begin
  Result := '';
  for T in TGpHtmlTokenizer.Tokenize(ASource) do
    if T.Kind = TGpHtmlTokenKind.gpHtmlStartTag then
      for var A in T.Attributes do
        if A.Name = AAttr then
          Exit(A.Value);
end;

function FindFirst(const Root: TGpNode; const Kind: TGpNodeKind; const Name: string): TGpNode;
begin
  Result := nil;
  if Root = nil then Exit;
  if (Root.Kind = Kind) and ((Name = '') or SameText(Root.Name, Name)) then Exit(Root);
  // (Kind is TGpNodeKind here)
  for var C in Root do
  begin
    Result := FindFirst(C, Kind, Name);
    if Result <> nil then Exit;
  end;
end;

begin
  ReportMemoryLeaksOnShutdown := True;

  // ---- Data state: character references decoded by the tokenizer ----
  Check(AllText('a&amp;b') = 'a&b', 'data named');
  Check(AllText('&lt;tag&gt;') = '<tag>', 'data lt/gt');
  Check(AllText('&#65;&#x42;') = 'AB', 'data numeric');
  Check(AllText('&notin;') = string(#$2209), 'data longest-prefix');
  Check(AllText('&amp;amp;') = '&amp;', 'data no double decode');
  Check(AllText('&bogus;') = '&bogus;', 'data unknown raw');
  Check(AllText('&') = '&', 'data lone amp');
  Check(AllText('&amp') = '&', 'data no-semi legacy');
  // raw `<` produced by a reference does not start a tag
  Check(AllText('&lt;b>x') = '<b>x', 'decoded lt not a tag start');

  // ---- attribute values: decoded, attribute context rule ----
  Check(FirstAttrValue('<a title="a&amp;b">', 'title') = 'a&b', 'attr named');
  Check(FirstAttrValue('<a title="&amp;amp;">', 'title') = '&amp;', 'attr no double decode');
  Check(FirstAttrValue('<a title="&quot;&#39;">', 'title') = '"''', 'attr quot;/numeric');
  Check(FirstAttrValue('<a title="&ampx">', 'title') = '&ampx', 'attr no-semi alnum blocked');
  Check(FirstAttrValue('<a title="&amp=1">', 'title') = '&amp=1', 'attr no-semi equals blocked');
  Check(FirstAttrValue('<a title="&amp=1">x</a>', 'title') = '&amp=1', 'attr no-semi equals blocked 2');
  Check(FirstAttrValue('<a title="&ampx&amp;">', 'title') = '&ampx&', 'attr no-semi blocked then semi');
  Check(FirstAttrValue('<a title="&amp;=1">', 'title') = '&=1', 'attr semi before equals');
  Check(FirstAttrValue('<a title=&ampx>', 'title') = '&ampx', 'unquoted attr no-semi blocked');
  Check(FirstAttrValue('<a title=&amp;x>', 'title') = '&x', 'unquoted attr semi not blocked');
  Check(FirstAttrValue('<a title="&notanentity;">', 'title') = '&notanentity;', 'attr prefix blocked');

  // ---- RCDATA (title/textarea): refs decoded, no tags inside ----
  Check(AllText('<title>a &amp; b</title>') = 'a & b', 'rcdata title');
  Check(AllText('<textarea>&lt;x&gt;</textarea>') = '<x>', 'rcdata textarea');
  Check(AllText('<title>&amp;amp;</title>') = '&amp;', 'rcdata no double decode');

  // ---- RAWTEXT: no character references ----
  Check(AllText('<style>a&amp;b{}</style>') = 'a&amp;b{}', 'rawtext style');
  Check(AllText('<xmp>&amp;</xmp>') = '&amp;', 'rawtext xmp');
  Check(AllText('<iframe>&amp;</iframe>') = '&amp;', 'rawtext iframe');
  Check(AllText('<noembed>&amp;</noembed>') = '&amp;', 'rawtext noembed');
  Check(AllText('<noframes>&amp;</noframes>') = '&amp;', 'rawtext noframes');

  // ---- script data: raw ----
  Check(AllText('<script>var s="&amp;";</script>') = 'var s="&amp;";', 'script raw');

  // ---- PLAINTEXT: raw ----
  Check(AllText('<plaintext>&amp;</plaintext>') = '&amp;</plaintext>', 'plaintext raw');

  // ---- CDATA in HTML content is a bogus comment; the CDATA-section state is raw ----
  var CDataComment := '';
  for var T in TGpHtmlTokenizer.Tokenize('<![CDATA[&amp;]]>') do
    if T.Kind = TGpHtmlTokenKind.gpHtmlComment then
      CDataComment := T.Data;
  Check(CDataComment = '[CDATA[&amp;]]', 'cdata in html is comment');

  var CDataLevel: TGpHtmlTokenizer;
  CDataLevel.Reset;
  CDataLevel.SetState(gpHtmlStateCDataSection);
  var CDataToks := CDataLevel.Feed('&amp;]]>');
  for var T in CDataLevel.EOF do
  begin
    SetLength(CDataToks, Length(CDataToks) + 1);
    CDataToks[High(CDataToks)] := T;
  end;
  var CDataSeen := '';
  for var T in CDataToks do
    if T.Kind = TGpHtmlTokenKind.gpHtmlText then
      CDataSeen := CDataSeen + T.Data;
  Check(CDataSeen = '&amp;', 'cdata section raw');

  // ---- tree builder does not re-decode ----
  var Doc := TGpHtmlTreeBuilder.Build('<p title="&amp;amp;">&amp;amp;</p><style>a&amp;b</style><script>x&amp;y</script><title>&amp;amp;</title><plaintext>&amp;');
  try
    var P := FindFirst(Doc, gpNodeElement, 'p');
    Check(P <> nil, 'p');
    var V: string;
    Check(TGpElement(P).GetAttribute('title', V) and (V = '&amp;'), 'tree attr no re-decode');
    Check(P.TextContent = '&amp;', 'tree text no re-decode');
    var Style := FindFirst(Doc, gpNodeElement, 'style');
    Check((Style <> nil) and (Style.TextContent = 'a&amp;b'), 'tree rawtext no decode');
    var Script := FindFirst(Doc, gpNodeElement, 'script');
    Check((Script <> nil) and (Script.TextContent = 'x&amp;y'), 'tree script no decode');
    var Title := FindFirst(Doc, gpNodeElement, 'title');
    Check((Title <> nil) and (Title.TextContent = '&amp;'), 'tree rcdata once');
    var Pt := FindFirst(Doc, gpNodeElement, 'plaintext');
    Check((Pt <> nil) and (Pt.TextContent = '&amp;'), 'tree plaintext no decode');
  finally
    Doc.Free;
  end;

  Writeln('GpHtml21cTests PASS');
end.
