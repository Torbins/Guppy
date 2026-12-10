{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpHtml21bTests;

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
  Gp.Html.Entities in '..\..\src\Gp.Html\Gp.Html.Entities.pas';

procedure Check(Condition: Boolean; const Name: string);
begin
  if not Condition then
  begin
    Writeln('FAIL ', Name);
    Halt(1);
  end;
end;

function TextBetween(const ASource: string): string;
var
  T: TGpHtmlToken;
begin
  Result := '';
  for T in TGpHtmlTokenizer.Tokenize(ASource) do
    if T.Kind = gpHtmlText then
      Result := Result + T.Data;
end;

function NoBogusStartInside(const ASource, AInside: string): Boolean;
var
  T: TGpHtmlToken;
  Depth: Integer;
begin
  // no start tag with name AInside should appear as separate token
  Result := True;
  Depth := 0;
  for T in TGpHtmlTokenizer.Tokenize(ASource) do
  begin
    if (T.Kind = gpHtmlStartTag) and (T.Name = AInside) then
    begin
      Inc(Depth);
      if Depth > 1 then
        Exit(False);
    end;
  end;
end;

var
  Toks: TArray<TGpHtmlToken>;
  StartCount, EndCount: Integer;
  T: TGpHtmlToken;

begin
  ReportMemoryLeaksOnShutdown := True;

  // RAWTEXT-ish: <script>if (a<b)</script> -- '<b' is NOT a start tag
  Toks := TGpHtmlTokenizer.Tokenize('<script>if (a<b)</script>');
  StartCount := 0;
  EndCount := 0;
  var ScriptText := '';
  for T in Toks do
  begin
    if T.Kind = gpHtmlStartTag then
      Inc(StartCount);
    if (T.Kind = gpHtmlEndTag) and SameText(T.Name, 'script') then
      Inc(EndCount);
    if (T.Kind = gpHtmlText) then
      ScriptText := ScriptText + T.Data;
  end;
  Check(StartCount = 1, 'script only one start tag');
  Check(ScriptText = 'if (a<b)', 'script raw text');
  Check(EndCount = 1, 'script end tag');

  // no bogus tags inside raw text
  Check(NoBogusStartInside('<script>if (a<b) foo()</script>', 'b'), 'no tag inside script');
  Check(NoBogusStartInside('<style>a<b {color:red}</style>', 'b'), 'no tag inside style');

  // RAWTEXT <style>
  Check(TextBetween('<style>a < b { }</style>') = 'a < b { }', 'style rawtext');
  // RAWTEXT xmp / iframe / noembed / noframes
  Check(TextBetween('<xmp>1<2</xmp>') = '1<2', 'xmp rawtext');
  Check(TextBetween('<iframe><b>x</b></iframe>') = '<b>x</b>', 'iframe rawtext');
  Check(TextBetween('<noembed><b></noembed>') = '<b>', 'noembed rawtext');
  Check(TextBetween('<noframes><b></noframes>') = '<b>', 'noframes rawtext');

  // RAWTEXT: no character references
  Check(TextBetween('<style>&amp;</style>') = '&amp;', 'style no entity decode');

  // RCDATA <title> / <textarea>
  Check(TextBetween('<title>a<b &amp; c</title>') = 'a<b & c', 'title rcdata + entity');
  Check(TextBetween('<textarea>x < y &amp; z</textarea>') = 'x < y & z', 'textarea rcdata');
  Check(NoBogusStartInside('<title>a<b</title>', 'b'), 'no tag inside title');

  // script data with escaped sections + inner <script> (double-escaped) handled as raw text
  Check(TextBetween('<script><!-- <b>x</b> --></script>') = '<!-- <b>x</b> -->', 'script escaped comment raw');
  Check(TextBetween('<script>a<!--<script>--></script></script>').Length > 0, 'script double-escaped content');
  // `</script>` inside a JS string still closes (HTML has no JS string tracking)
  Check(TextBetween('<script>var s="<b>";</script>') = 'var s="<b>";', 'script string raw');

  // PLAN 21.b: WHATWG script data escaped + double escaped states
  // `<!--` enters escaped; `-->` returns to script data; in escaped, `</script>` closes
  Check(TextBetween('<script>a<!-- b --></script>') = 'a<!-- b -->', 'script escaped --> closes region not script');
  Check(TextBetween('<script>a<!-- b </script>') = 'a<!-- b ', 'script escaped </script> closes');
  // `<script>` inside escaped enters double escaped; first `</script>` only exits double escaped
  Check(TextBetween('<script>a<!--<script>x</script>y--></script>tail') = 'a<!--<script>x</script>y-->tail', 'script double escaped inner');
  Check(TextBetween('<script><!--<script></script></script>') = '<!--<script></script>', 'script double escaped inner close');
  // `</scriptx>` is not an appropriate end tag
  Check(TextBetween('<script>a</scriptx>b</script>') = 'a</scriptx>b', 'script appropriate end tag boundary');
  // `<script>` in escaped enters double escaped; matching `</script>` exits it.
  Check(TextBetween('<script><!--<script>x</script>y--></script>') = '<!--<script>x</script>y-->', 'script double escaped inner');

  // PLAINTEXT: rest of input is text
  Check(TextBetween('<plaintext><b>not a tag') = '<b>not a tag', 'plaintext raw');
  Toks := TGpHtmlTokenizer.Tokenize('<plaintext><b>x</b>');
  StartCount := 0;
  for T in Toks do
    if T.Kind = gpHtmlStartTag then
      Inc(StartCount);
  Check(StartCount = 1, 'plaintext no more tags');

  // self-closing script not treated as raw
  Check(TextBetween('<script/>x</script>') = 'x', 'self-closing script');

  // ---- resumable Feed + explicitly switchable content-model state ----
  var Stream: TGpHtmlTokenizer;

  Stream.Reset;
  Check(Stream.State = gpHtmlStateData, 'stream reset state');
  Check(Stream.AppropriateEndTag = '', 'stream reset appropriate end tag');
  Stream.SetState(gpHtmlStateRawText);
  Check(Stream.State = gpHtmlStateRawText, 'SetState raw text');
  Stream.SetAppropriateEndTag('xmp');
  Check(Stream.AppropriateEndTag = 'xmp', 'SetAppropriateEndTag');
  Stream.Feed('a&amp;<b>x</xm');
  Stream.Feed('p></baz>');
  Toks := Stream.EOF;
  var RawText := '';
  var SawXmpEnd := False;
  var SawBazEnd := False;
  for T in Toks do
  begin
    if T.Kind = gpHtmlText then RawText := RawText + T.Data;
    if (T.Kind = gpHtmlEndTag) and SameText(T.Name, 'xmp') then SawXmpEnd := True;
    if (T.Kind = gpHtmlEndTag) and SameText(T.Name, 'baz') then SawBazEnd := True;
    if (T.Kind = gpHtmlStartTag) and SameText(T.Name, 'b') then
      Check(False, 'stream raw text no bogus b start');
  end;
  Check(RawText = 'a&amp;<b>x', 'stream raw text content');
  Check(SawXmpEnd, 'stream raw text matching end tag across chunks');
  Check(SawBazEnd, 'stream raw text remainder tokenized');
  Check((Length(Toks) > 0) and (Toks[High(Toks)].Kind = gpHtmlEOF), 'stream EOF');

  Stream.Reset;
  Stream.SetState(gpHtmlStateRcdata);
  Stream.SetAppropriateEndTag('title');
  Stream.Feed('&am'); Stream.Feed('p;<b>x</ti'); Stream.Feed('tle>after');
  Toks := Stream.EOF;
  Check(Length(Toks) >= 4, 'RCDATA stream token count');
  Check((Toks[0].Kind = gpHtmlText) and (Toks[0].Data = '&<b>x'), 'RCDATA stream entity + raw tag');
  Check((Toks[1].Kind = gpHtmlEndTag) and SameText(Toks[1].Name, 'title'), 'RCDATA matching end tag');
  Check((Toks[2].Kind = gpHtmlText) and (Toks[2].Data = 'after'), 'RCDATA remainder');

  Stream.Reset;
  Stream.SetState(gpHtmlStateScriptData);
  Stream.SetAppropriateEndTag('script');
  Stream.Feed('a<!--<scr'); Stream.Feed('ipt>x</scr'); Stream.Feed('ipt>y--></script>tail');
  Toks := Stream.EOF;
  Check(TextBetween('<script>a<!--<script>x</script>y--></script>tail') =
    'a<!--<script>x</script>y-->tail', 'existing script double escaped regression');
  ScriptText := '';
  for T in Toks do
    if T.Kind = gpHtmlText then ScriptText := ScriptText + T.Data;
  Check(ScriptText = 'a<!--<script>x</script>y-->tail', 'Script data stream chunks');

  Stream.Reset;
  Stream.SetState(gpHtmlStatePlaintext);
  Stream.Feed('<b>x'); Stream.Feed('</b>&amp;');
  Toks := Stream.EOF;
  Check(Length(Toks) = 2, 'PLAINTEXT stream token count');
  Check((Toks[0].Kind = gpHtmlText) and (Toks[0].Data = '<b>x</b>&amp;'), 'PLAINTEXT stream raw');

  Stream.Reset;
  Stream.SetState(gpHtmlStateCDataSection);
  Stream.Feed('a<b>&amp;]]'); Stream.Feed('><c>x</c>');
  Toks := Stream.EOF;
  Check(Length(Toks) >= 3, 'CDATA stream token count');
  Check((Toks[0].Kind = gpHtmlText) and (Toks[0].Data = 'a<b>&amp;'), 'CDATA section raw');
  Check((Toks[1].Kind = gpHtmlStartTag) and SameText(Toks[1].Name, 'c'), 'CDATA remainder start');

  // Chunk boundaries inside markup, attributes, and character references are transparent.
  Stream.Reset;
  Stream.SetState(gpHtmlStateData);
  Stream.Feed('<a href="x&am'); Stream.Feed('p;y">z&am'); Stream.Feed('p;');
  Toks := Stream.EOF;
  var SawAttr := False;
  var SawText := False;
  for T in Toks do
  begin
    if T.Kind = gpHtmlStartTag then
    begin
      for var A in T.Attributes do
        if (A.Name = 'href') and (A.Value = 'x&y') then SawAttr := True;
    end;
    if (T.Kind = gpHtmlText) and (T.Data = 'z&') then SawText := True;
  end;
  Check(SawAttr, 'Feed chunks inside attribute entity');
  Check(SawText, 'Feed chunks inside text entity');

  Writeln('PASS');
end.
