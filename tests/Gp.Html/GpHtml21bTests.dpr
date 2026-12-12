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

procedure AppendTokens(var Dest: TArray<TGpHtmlToken>; const Src: TArray<TGpHtmlToken>);
var
  N: Integer;
begin
  N := Length(Dest);
  SetLength(Dest, N + Length(Src));
  for var T in Src do
  begin
    Dest[N] := T;
    Inc(N);
  end;
end;

function SameToken(const A, B: TGpHtmlToken): Boolean;
begin
  Result := (A.Kind = B.Kind) and (A.Name = B.Name) and (A.Data = B.Data) and
    (A.SelfClosing = B.SelfClosing) and (A.PublicId = B.PublicId) and
    (A.SystemId = B.SystemId) and (A.HasPublicId = B.HasPublicId) and
    (A.HasSystemId = B.HasSystemId) and (A.ForceQuirks = B.ForceQuirks) and
    (Length(A.Attributes) = Length(B.Attributes));
  if not Result then
    Exit;
  for var I := 0 to High(A.Attributes) do
    if (A.Attributes[I].Name <> B.Attributes[I].Name) or
       (A.Attributes[I].Value <> B.Attributes[I].Value) or
       (A.Attributes[I].HasValue <> B.Attributes[I].HasValue) then
      Exit(False);
end;

function SameTokens(const A, B: TArray<TGpHtmlToken>): Boolean;
begin
  Result := Length(A) = Length(B);
  if not Result then
    Exit;
  for var I := 0 to High(A) do
    if not SameToken(A[I], B[I]) then
      Exit(False);
end;

function Streamed(const AChunks: TArray<string>; const AState: TGpHtmlTokenizerState;
  const ATag: string): TArray<TGpHtmlToken>;
var
  Stream: TGpHtmlTokenizer;
begin
  Result := nil;
  Stream.Reset;
  Stream.SetState(AState);
  Stream.SetAppropriateEndTag(ATag);
  for var Chunk in AChunks do
    AppendTokens(Result, Stream.Feed(Chunk));
  AppendTokens(Result, Stream.EOF);
end;

function StreamedBySize(const ASource: string; const AState: TGpHtmlTokenizerState;
  const ATag: string; const ASize: Integer): TArray<TGpHtmlToken>;
var
  Chunks: TArray<string>;
  P: Integer;
begin
  Chunks := nil;
  if ASize <= 0 then
    Chunks := [ASource]
  else
  begin
    P := 1;
    while P <= Length(ASource) do
    begin
      Chunks := Chunks + [Copy(ASource, P, ASize)];
      Inc(P, ASize);
    end;
    if Length(Chunks) = 0 then
      Chunks := [''];
  end;
  Result := Streamed(Chunks, AState, ATag);
end;

function StreamedErrors(const ASource: string; const ASize: Integer): TArray<TGpHtmlParseError>;
var
  Stream: TGpHtmlTokenizer;
  P: Integer;
begin
  Stream.Reset;
  P := 1;
  if ASize <= 0 then
    Stream.Feed(ASource)
  else
    while P <= Length(ASource) do
    begin
      Stream.Feed(Copy(ASource, P, ASize));
      Inc(P, ASize);
    end;
  Stream.EOF;
  Result := Stream.Errors;
end;

function SameErrors(const A, B: TArray<TGpHtmlParseError>): Boolean;
begin
  Result := Length(A) = Length(B);
  if not Result then
    Exit;
  for var I := 0 to High(A) do
    if (A[I].Code <> B[I].Code) or (A[I].Offset <> B[I].Offset) or
       (A[I].Line <> B[I].Line) or (A[I].Column <> B[I].Column) then
      Exit(False);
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
  Toks := nil;
  AppendTokens(Toks, Stream.Feed('a&amp;<b>x</xm'));
  AppendTokens(Toks, Stream.Feed('p></baz>'));
  AppendTokens(Toks, Stream.EOF);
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
  Toks := nil;
  AppendTokens(Toks, Stream.Feed('&am')); AppendTokens(Toks, Stream.Feed('p;<b>x</ti')); AppendTokens(Toks, Stream.Feed('tle>after'));
  AppendTokens(Toks, Stream.EOF);
  Check(Length(Toks) >= 4, 'RCDATA stream token count');
  Check((Toks[0].Kind = gpHtmlText) and (Toks[0].Data = '&<b>x'), 'RCDATA stream entity + raw tag');
  Check((Toks[1].Kind = gpHtmlEndTag) and SameText(Toks[1].Name, 'title'), 'RCDATA matching end tag');
  Check((Toks[2].Kind = gpHtmlText) and (Toks[2].Data = 'after'), 'RCDATA remainder');

  Stream.Reset;
  Stream.SetState(gpHtmlStateScriptData);
  Stream.SetAppropriateEndTag('script');
  Toks := nil;
  AppendTokens(Toks, Stream.Feed('a<!--<scr')); AppendTokens(Toks, Stream.Feed('ipt>x</scr')); AppendTokens(Toks, Stream.Feed('ipt>y--></script>tail'));
  AppendTokens(Toks, Stream.EOF);
  Check(TextBetween('<script>a<!--<script>x</script>y--></script>tail') =
    'a<!--<script>x</script>y-->tail', 'existing script double escaped regression');
  ScriptText := '';
  for T in Toks do
    if T.Kind = gpHtmlText then ScriptText := ScriptText + T.Data;
  Check(ScriptText = 'a<!--<script>x</script>y-->tail', 'Script data stream chunks');

  Stream.Reset;
  Stream.SetState(gpHtmlStatePlaintext);
  Toks := nil;
  AppendTokens(Toks, Stream.Feed('<b>x')); AppendTokens(Toks, Stream.Feed('</b>&amp;'));
  AppendTokens(Toks, Stream.EOF);
  Check(Length(Toks) = 2, 'PLAINTEXT stream token count');
  Check((Toks[0].Kind = gpHtmlText) and (Toks[0].Data = '<b>x</b>&amp;'), 'PLAINTEXT stream raw');

  Stream.Reset;
  Stream.SetState(gpHtmlStateCDataSection);
  Toks := nil;
  AppendTokens(Toks, Stream.Feed('a<b>&amp;]]')); AppendTokens(Toks, Stream.Feed('><c>x</c>'));
  AppendTokens(Toks, Stream.EOF);
  Check(Length(Toks) >= 3, 'CDATA stream token count');
  Check((Toks[0].Kind = gpHtmlText) and (Toks[0].Data = 'a<b>&amp;'), 'CDATA section raw');
  Check((Toks[1].Kind = gpHtmlStartTag) and SameText(Toks[1].Name, 'c'), 'CDATA remainder start');

  // Chunk boundaries inside markup, attributes, and character references are transparent.
  Stream.Reset;
  Stream.SetState(gpHtmlStateData);
  Toks := nil;
  AppendTokens(Toks, Stream.Feed('<a href="x&am')); AppendTokens(Toks, Stream.Feed('p;y">z&am')); AppendTokens(Toks, Stream.Feed('p;'));
  AppendTokens(Toks, Stream.EOF);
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

  // ---- per-chunk output (PLAN 21.b remaining): tokens are returned by
  // Feed as soon as they are complete; concatenating Feed* + EOF equals
  // one-shot tokenization for every chunk split. ----
  var F1: TArray<TGpHtmlToken>;
  Stream.Reset;
  F1 := Stream.Feed('<a href="x">');
  Check((Length(F1) = 1) and (F1[0].Kind = gpHtmlStartTag) and (F1[0].Name = 'a'), 'Feed emits completed start tag');
  Check(Length(Stream.Feed('')) = 0, 'Feed empty chunk emits nothing');
  Stream.Reset;
  Check(Length(Stream.Feed('<a href="x')) = 0, 'Feed holds partial tag');
  F1 := Stream.Feed('">');
  Check((Length(F1) = 1) and (F1[0].Kind = gpHtmlStartTag), 'Feed completes tag in later chunk');
  Stream.Reset;
  Check(Length(Stream.Feed('hello')) = 0, 'Feed holds trailing text run');
  F1 := Stream.Feed('<b>');
  Check((Length(F1) = 2) and (F1[0].Kind = gpHtmlText) and (F1[0].Data = 'hello') and
    (F1[1].Kind = gpHtmlStartTag), 'Feed emits text before completed tag');
  Stream.Reset;
  Check(Length(Stream.Feed('<!--x')) = 0, 'Feed holds partial comment');
  F1 := Stream.Feed('-->');
  Check((Length(F1) = 1) and (F1[0].Kind = gpHtmlComment) and (F1[0].Data = 'x'), 'Feed completes comment in later chunk');
  Stream.Reset;
  Check(Length(Stream.Feed('<!DOCTYPE html')) = 0, 'Feed holds partial doctype');
  F1 := Stream.Feed('>');
  Check((Length(F1) = 1) and (F1[0].Kind = gpHtmlDoctype) and (F1[0].Name = 'html'), 'Feed completes doctype in later chunk');
  Stream.Reset;
  Check(Length(Stream.Feed('<title>x')) = 0, 'Feed holds RCDATA element in Data');
  F1 := Stream.Feed('</title>');
  Check((Length(F1) = 3) and (F1[0].Kind = gpHtmlStartTag) and (F1[1].Data = 'x') and
    (F1[2].Kind = gpHtmlEndTag), 'Feed emits RCDATA element at end tag');
  Stream.Reset;
  Check(Length(Stream.Feed('<script>if(a<b)')) = 0, 'Feed holds script element in Data');
  F1 := Stream.Feed('</script>');
  Check((Length(F1) = 3) and (F1[1].Data = 'if(a<b)'), 'Feed emits script element at end tag');
  Stream.Reset;
  Stream.SetState(gpHtmlStateRcdata);
  Stream.SetAppropriateEndTag('title');
  Check(Length(Stream.Feed('x</title')) = 0, 'Feed holds partial RCDATA end tag');
  F1 := Stream.Feed('>');
  Check((Length(F1) = 2) and (F1[0].Data = 'x') and (F1[1].Kind = gpHtmlEndTag), 'Feed emits RCDATA at completed end tag');
  Stream.Reset;
  Stream.SetState(gpHtmlStateCDataSection);
  Check(Length(Stream.Feed('ab]]')) = 0, 'Feed holds partial CDATA terminator');
  F1 := Stream.Feed('>');
  Check((Length(F1) = 1) and (F1[0].Kind = gpHtmlText) and (F1[0].Data = 'ab'), 'Feed emits CDATA section text at terminator');
  // EOF is terminal; Reset makes the instance reusable.
  Stream.EOF;
  Check(Length(Stream.Feed('x')) = 0, 'Feed after EOF emits nothing');
  Toks := Stream.EOF;
  Check((Length(Toks) = 1) and (Toks[0].Kind = gpHtmlEOF), 'second EOF returns only EOF token');
  Stream.Reset;
  Toks := nil;
  AppendTokens(Toks, Stream.Feed('<p>x</p>'));
  Check(Length(Toks) = 3, 'Reset reuses tokenizer after EOF');

  // Every two-chunk split (and 1/2/3-char chunking) equals one-shot.
  var Corpus: TArray<string> := [
    '<a href="x&amp;y" disabled>z&amp;w</a>',
    '<!-- a -- b --><p>x</p>',
    '<!DOCTYPE html PUBLIC "-//X//EN" "sys"><html></html>',
    '<?xml version="1.0"?>tail',
    '<script><!--<script>a</script>b--></script>tail',
    '<title>a<b &amp; c</title>after',
    '<style>a<b{}</style>x',
    '<plaintext><b>x',
    '<svg><![CDATA[a<b]]></svg>after',
    'a</>b<1>c&amp',
    '<a b="1"c=2 d>e</a>',
    '<![CDATA[x]]>y',
    'plain text',
    '<a',
    '<!--x',
    'a' + #13#10 + 'b' + #13 + 'c<d>e',
    '<a title="&ampx">t</a>',
    'x' + #$D83D#$DE00 + '<b>y</b>'
  ];
  for var Src in Corpus do
  begin
    var Want := TGpHtmlTokenizer.Tokenize(Src);
    for var Split := 0 to Length(Src) do
      Check(SameTokens(Want, Streamed([Copy(Src, 1, Split), Copy(Src, Split + 1, Length(Src))],
        gpHtmlStateData, '')), 'Data 2-split at ' + IntToStr(Split) + ' of ' + Src);
    for var Size := 1 to 3 do
      Check(SameTokens(Want, StreamedBySize(Src, gpHtmlStateData, '', Size)),
        'Data chunk size ' + IntToStr(Size) + ' of ' + Src);
  end;

  // Content-model states: any split equals the single-chunk result.
  var StateCases: TArray<TArray<string>> := [
    ['a<b &amp; x</title>after', 'title'],
    ['a<b>x</xmp></baz>', 'xmp'],
    ['a<!--<script>x</script>y--></script>tail', 'script']
  ];
  var StateKinds: TArray<TGpHtmlTokenizerState> := [gpHtmlStateRcdata, gpHtmlStateRawText, gpHtmlStateScriptData];
  for var CI := 0 to High(StateCases) do
  begin
    var Src := StateCases[CI][0];
    var Want := StreamedBySize(Src, StateKinds[CI], StateCases[CI][1], 0);
    for var Split := 0 to Length(Src) do
      Check(SameTokens(Want, Streamed([Copy(Src, 1, Split), Copy(Src, Split + 1, Length(Src))],
        StateKinds[CI], StateCases[CI][1])), 'content state 2-split at ' + IntToStr(Split));
    Check(SameTokens(Want, StreamedBySize(Src, StateKinds[CI], StateCases[CI][1], 1)),
      'content state 1-char chunks');
  end;
  var PtWant := StreamedBySize('a<b>&amp;', gpHtmlStatePlaintext, '', 0);
  Check(SameTokens(PtWant, StreamedBySize('a<b>&amp;', gpHtmlStatePlaintext, '', 1)), 'plaintext 1-char chunks');
  var CdWant := StreamedBySize('a<b>&amp;]]><c>x</c>', gpHtmlStateCDataSection, '', 0);
  for var Split := 0 to Length('a<b>&amp;]]><c>x</c>') do
    Check(SameTokens(CdWant, Streamed([Copy('a<b>&amp;]]><c>x</c>', 1, Split),
      Copy('a<b>&amp;]]><c>x</c>', Split + 1, Length('a<b>&amp;]]><c>x</c>'))],
      gpHtmlStateCDataSection, '')), 'CDATA section 2-split at ' + IntToStr(Split));

  // Parse-error positions survive chunking (1-char chunks vs one-shot).
  var ErrCorpus: TArray<string> := [
    '<a' + #0 + '>',
    'a' + #0 + 'b',
    '<!--x',
    '<a',
    '<?foo',
    'ab' + #10 + '<a' + #0 + '>',
    'a' + #13#10 + 'b' + #13 + '<x' + #0 + '>',
    '<a b=>',
    '<![CDATA[x]]>',
    '&#0;&noti;&#x;',
    '<a b="&#0;">&bogus;</a>',
    'a' + #$0001 + '<b>x</b>',
    '<title>&#0;</title>'
  ];
  for var Src in ErrCorpus do
  begin
    var WantErr: TArray<TGpHtmlParseError>;
    TGpHtmlTokenizer.TokenizeWithErrors(Src, WantErr);
    Check(SameErrors(WantErr, StreamedErrors(Src, 1)), 'streamed errors equal one-shot for chunked input');
  end;

  Writeln('PASS');
end.
