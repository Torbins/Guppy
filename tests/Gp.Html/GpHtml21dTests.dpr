{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpHtml21dTests;

// PLAN 21.d: parse-error reporting (code + position), no exceptions.

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

uses
  System.SysUtils,
  Gp.Html.Tokenizer in '..\..\src\Gp.Html\Gp.Html.Tokenizer.pas',
  Gp.Collections in '..\..\src\Gp.Base\Gp.Collections.pas',
  Gp.Html.Entities in '..\..\src\Gp.Html\Gp.Html.Entities.pas',
  Gp.Utf16 in '..\..\src\Gp.Base\Gp.Utf16.pas',
  Gp.Utf8 in '..\..\src\Gp.Base\Gp.Utf8.pas',
  Gp.Base in '..\..\src\Gp.Base\Gp.Base.pas';

procedure Check(Condition: Boolean; const Name: string);
begin
  if not Condition then
  begin
    Writeln('FAIL ', Name);
    Halt(1);
  end;
end;

function HasError(const Errors: TArray<TGpHtmlParseError>; const ACode: string): Boolean;
begin
  Result := False;
  for var E in Errors do
    if E.Code = ACode then
      Exit(True);
end;

function Error(const Errors: TArray<TGpHtmlParseError>; const ACode: string): TGpHtmlParseError;
begin
  Result.Code := '';
  Result.Offset := 0;
  Result.Line := 0;
  Result.Column := 0;
  for var E in Errors do
    if E.Code = ACode then
      Exit(E);
end;

function AllText(const Tokens: TArray<TGpHtmlToken>): string;
begin
  Result := '';
  for var T in Tokens do
    if T.Kind = gpHtmlText then
      Result := Result + T.Data;
end;

function FirstOf(const Tokens: TArray<TGpHtmlToken>; const AKind: TGpHtmlTokenKind): TGpHtmlToken;
begin
  Result := Default(TGpHtmlToken);
  for var T in Tokens do
    if T.Kind = AKind then
      Exit(T);
end;

function CountOf(const Tokens: TArray<TGpHtmlToken>; const AKind: TGpHtmlTokenKind): Integer;
begin
  Result := 0;
  for var T in Tokens do
    if T.Kind = AKind then
      Inc(Result);
end;

{ One-shot instance tokenization from a non-Data initial state. }
procedure TokenizeInitial(const AInput: string; const AState: TGpHtmlTokenizerState;
  const ATag: string; out ATokens: TArray<TGpHtmlToken>; out AErrors: TArray<TGpHtmlParseError>);
var
  Tz: TGpHtmlTokenizer;
begin
  Tz.Reset;
  Tz.SetState(AState);
  Tz.SetAppropriateEndTag(ATag);
  ATokens := Tz.Feed(AInput);
  for var T in Tz.EOF do
  begin
    SetLength(ATokens, Length(ATokens) + 1);
    ATokens[High(ATokens)] := T;
  end;
  AErrors := Tz.Errors;
end;

function StreamedInitialErrors(const AInput: string; const AState: TGpHtmlTokenizerState;
  const ATag: string; const ASize: Integer): TArray<TGpHtmlParseError>;
var
  Tz: TGpHtmlTokenizer;
  P: Integer;
begin
  Tz.Reset;
  Tz.SetState(AState);
  Tz.SetAppropriateEndTag(ATag);
  if ASize <= 0 then
    Tz.Feed(AInput)
  else
  begin
    P := 1;
    while P <= Length(AInput) do
    begin
      Tz.Feed(Copy(AInput, P, ASize));
      Inc(P, ASize);
    end;
  end;
  Tz.EOF;
  Result := Tz.Errors;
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

var
  Tokens: TArray<TGpHtmlToken>;
  Errors: TArray<TGpHtmlParseError>;
  E: TGpHtmlParseError;
  D: TGpHtmlToken;
  P: TGpHtmlToken;

begin
  ReportMemoryLeaksOnShutdown := True;

  // ---- position: 1-based offset, line, column into normalized input ----
  Tokens := TGpHtmlTokenizer.TokenizeWithErrors('<a' + #0 + '>', Errors);
  Check(CountOf(Tokens, gpHtmlStartTag) = 1, 'nul in tag name: start tag');
  Check(FirstOf(Tokens, gpHtmlStartTag).Name = 'a' + GpHtmlReplacementChar, 'nul in tag name: replacement');
  E := Error(Errors, 'unexpected-null-character');
  Check(E.Code <> '', 'nul in tag name: error reported');
  Check((E.Offset = 3) and (E.Line = 1) and (E.Column = 3), 'nul in tag name: position');

  // ---- Data state keeps NULL (only RCDATA/RAWTEXT/comment/tag replace it) ----
  Tokens := TGpHtmlTokenizer.TokenizeWithErrors('a' + #0 + 'b', Errors);
  Check(AllText(Tokens) = 'a' + #0 + 'b', 'data nul raw');
  E := Error(Errors, 'unexpected-null-character');
  Check((E.Offset = 2) and (E.Column = 2), 'data nul position');

  // ---- CR / CRLF preprocessing ----
  Tokens := TGpHtmlTokenizer.TokenizeWithErrors('a' + #13#10 + 'b' + #13 + 'c', Errors);
  Check(AllText(Tokens) = 'a' + #10 + 'b' + #10 + 'c', 'cr normalization');
  Check(Length(Errors) = 0, 'cr normalization: no errors');

  // ---- EOF in tag: no token, eof-in-tag ----
  Tokens := TGpHtmlTokenizer.TokenizeWithErrors('<a', Errors);
  Check(CountOf(Tokens, gpHtmlStartTag) = 0, 'eof in tag: no tag');
  E := Error(Errors, 'eof-in-tag');
  Check((E.Offset = 3) and (E.Line = 1) and (E.Column = 3), 'eof in tag: position');

  // ---- EOF before tag name: literal '<' ----
  Tokens := TGpHtmlTokenizer.TokenizeWithErrors('<', Errors);
  Check(AllText(Tokens) = '<', 'eof before tag name: text');
  Check(HasError(Errors, 'eof-before-tag-name'), 'eof before tag name: error');

  // ---- EOF in comment / doctype / PI ----
  Tokens := TGpHtmlTokenizer.TokenizeWithErrors('<!--x', Errors);
  Check(FirstOf(Tokens, gpHtmlComment).Data = 'x', 'eof comment data');
  Check(HasError(Errors, 'eof-in-comment'), 'eof comment error');

  Tokens := TGpHtmlTokenizer.TokenizeWithErrors('<!DOCTYPE html', Errors);
  D := FirstOf(Tokens, gpHtmlDoctype);
  Check((D.Name = 'html') and D.ForceQuirks, 'eof doctype token');
  Check(HasError(Errors, 'eof-in-doctype'), 'eof doctype error');

  Tokens := TGpHtmlTokenizer.TokenizeWithErrors('<?foo', Errors);
  Check(CountOf(Tokens, gpHtmlProcessingInstruction) = 0, 'eof pi: no token');
  Check(HasError(Errors, 'eof-in-processing-instruction'), 'eof pi error');

  // ---- bogus end tag / abrupt comment ----
  Tokens := TGpHtmlTokenizer.TokenizeWithErrors('</1>', Errors);
  Check(FirstOf(Tokens, gpHtmlComment).Data = '1', 'illegal end tag: comment');
  Check(HasError(Errors, 'invalid-first-character-of-tag-name'), 'illegal end tag: error');

  Tokens := TGpHtmlTokenizer.TokenizeWithErrors('<!-->', Errors);
  Check((CountOf(Tokens, gpHtmlComment) = 1) and (FirstOf(Tokens, gpHtmlComment).Data = ''), 'abrupt comment');
  Check(HasError(Errors, 'abrupt-closing-of-empty-comment'), 'abrupt comment error');

  // ---- missing attribute value ----
  Tokens := TGpHtmlTokenizer.TokenizeWithErrors('<a b=>', Errors);
  Check(CountOf(Tokens, gpHtmlStartTag) = 1, 'missing value: tag');
  Check(FirstOf(Tokens, gpHtmlStartTag).Attributes[0].HasValue, 'missing value: HasValue');
  Check(HasError(Errors, 'missing-attribute-value'), 'missing value: error');

  // ---- DOCTYPE identifier presence + force-quirks ----
  Tokens := TGpHtmlTokenizer.TokenizeWithErrors(
    '<!DOCTYPE html PUBLIC "-//W3C//DTD HTML 4.01//EN" "http://www.w3.org/TR/html4/strict.dtd">', Errors);
  D := FirstOf(Tokens, gpHtmlDoctype);
  Check((D.Name = 'html') and not D.ForceQuirks, 'doctype name/quirks');
  Check(D.HasPublicId and (D.PublicId = '-//W3C//DTD HTML 4.01//EN'), 'doctype public id');
  Check(D.HasSystemId and (D.SystemId = 'http://www.w3.org/TR/html4/strict.dtd'), 'doctype system id');

  Tokens := TGpHtmlTokenizer.TokenizeWithErrors('<!DOCTYPE html>', Errors);
  D := FirstOf(Tokens, gpHtmlDoctype);
  Check(not D.HasPublicId and not D.HasSystemId and not D.ForceQuirks, 'doctype empty ids');

  Tokens := TGpHtmlTokenizer.TokenizeWithErrors('<!DOCTYPE html SYSTEM "x">', Errors);
  D := FirstOf(Tokens, gpHtmlDoctype);
  Check(not D.HasPublicId and D.HasSystemId and (D.SystemId = 'x'), 'doctype system only');

  Tokens := TGpHtmlTokenizer.TokenizeWithErrors('<!DOCTYPE>', Errors);
  D := FirstOf(Tokens, gpHtmlDoctype);
  Check((D.Name = '') and D.ForceQuirks, 'doctype missing name');
  Check(HasError(Errors, 'missing-doctype-name'), 'doctype missing name error');

  // ---- processing instruction target/data ----
  Tokens := TGpHtmlTokenizer.TokenizeWithErrors('<?foo bar?>', Errors);
  P := FirstOf(Tokens, gpHtmlProcessingInstruction);
  Check((P.Name = 'foo') and (P.Data = 'bar'), 'pi target/data');
  Check(Length(Errors) = 0, 'pi: no errors');

  // ---- CDATA in HTML content is a comment ----
  Tokens := TGpHtmlTokenizer.TokenizeWithErrors('<![CDATA[x]]>', Errors);
  Check(FirstOf(Tokens, gpHtmlComment).Data = '[CDATA[x]]', 'cdata comment');
  Check(HasError(Errors, 'cdata-in-html-content'), 'cdata error');
  E := Error(Errors, 'cdata-in-html-content');
  Check((E.Offset = 9) and (E.Line = 1) and (E.Column = 9), 'cdata error position');

  // ---- spaced '=' still attaches the value to its attribute ----
  Tokens := TGpHtmlTokenizer.TokenizeWithErrors('<a b = "v" c = ''w'' d = u>', Errors);
  Check(CountOf(Tokens, gpHtmlStartTag) = 1, 'spaced equals: tag');
  Check(Length(FirstOf(Tokens, gpHtmlStartTag).Attributes) = 3, 'spaced equals: attr count');
  Check((FirstOf(Tokens, gpHtmlStartTag).Attributes[0].Name = 'b') and
    (FirstOf(Tokens, gpHtmlStartTag).Attributes[0].Value = 'v') and
    FirstOf(Tokens, gpHtmlStartTag).Attributes[0].HasValue, 'spaced equals: double-quoted');
  Check(FirstOf(Tokens, gpHtmlStartTag).Attributes[1].Value = 'w', 'spaced equals: single-quoted');
  Check(FirstOf(Tokens, gpHtmlStartTag).Attributes[2].Value = 'u', 'spaced equals: unquoted');

  // ---- duplicate attribute: error at the end of the duplicate name ----
  Tokens := TGpHtmlTokenizer.TokenizeWithErrors('<h a=''b'' a=''d''>', Errors);
  E := Error(Errors, 'duplicate-attribute');
  Check((E.Offset = 11) and (E.Line = 1) and (E.Column = 11), 'duplicate attribute position');
  Check((Length(FirstOf(Tokens, gpHtmlStartTag).Attributes) = 1) and
    (FirstOf(Tokens, gpHtmlStartTag).Attributes[0].Value = 'b'), 'duplicate attribute first wins');
  Tokens := TGpHtmlTokenizer.TokenizeWithErrors('<h a a>', Errors);
  E := Error(Errors, 'duplicate-attribute');
  Check((E.Offset = 7) and (E.Column = 7), 'duplicate valueless attribute position');

  // ---- end tag with attributes / trailing solidus ----
  Tokens := TGpHtmlTokenizer.TokenizeWithErrors('</h a=''b''>', Errors);
  Check(CountOf(Tokens, gpHtmlEndTag) = 1, 'end tag with attributes: token');
  E := Error(Errors, 'end-tag-with-attributes');
  Check((E.Offset = 10) and (E.Column = 10), 'end-tag-with-attributes position');
  Tokens := TGpHtmlTokenizer.TokenizeWithErrors('</h/>', Errors);
  E := Error(Errors, 'end-tag-with-trailing-solidus');
  Check((E.Offset = 5) and (E.Column = 5), 'end-tag-with-trailing-solidus position');

  // ---- unexpected characters in attribute name ----
  Tokens := TGpHtmlTokenizer.TokenizeWithErrors('<h a"b>', Errors);
  E := Error(Errors, 'unexpected-character-in-attribute-name');
  Check((E.Offset = 5) and (E.Column = 5), 'unexpected-character-in-attribute-name position');

  // ---- character reference errors (text, attribute, RCDATA) ----
  Tokens := TGpHtmlTokenizer.TokenizeWithErrors('&#0;', Errors);
  E := Error(Errors, 'null-character-reference');
  Check((E.Offset = 5) and (E.Column = 5), 'null character reference position');
  Tokens := TGpHtmlTokenizer.TokenizeWithErrors('&#xD800;', Errors);
  Check(HasError(Errors, 'surrogate-character-reference'), 'surrogate character reference');
  Tokens := TGpHtmlTokenizer.TokenizeWithErrors('&#x110000;', Errors);
  Check(HasError(Errors, 'character-reference-outside-unicode-range'), 'outside unicode range');
  Tokens := TGpHtmlTokenizer.TokenizeWithErrors('&#xFFFE;', Errors);
  Check(HasError(Errors, 'noncharacter-character-reference'), 'noncharacter character reference');
  Tokens := TGpHtmlTokenizer.TokenizeWithErrors('&#1;', Errors);
  Check(HasError(Errors, 'control-character-reference'), 'control character reference');
  Tokens := TGpHtmlTokenizer.TokenizeWithErrors('&#13;', Errors);
  Check(HasError(Errors, 'control-character-reference'), 'cr character reference');
  Tokens := TGpHtmlTokenizer.TokenizeWithErrors('&#65', Errors);
  E := Error(Errors, 'missing-semicolon-after-character-reference');
  Check((E.Offset = 5) and (E.Column = 5), 'numeric missing semicolon position');
  Check(AllText(Tokens) = 'A', 'numeric missing semicolon still decodes');
  Tokens := TGpHtmlTokenizer.TokenizeWithErrors('&noti;', Errors);
  E := Error(Errors, 'missing-semicolon-after-character-reference');
  Check((E.Offset = 5) and (E.Column = 5), 'named missing semicolon position');
  Tokens := TGpHtmlTokenizer.TokenizeWithErrors('&bogus;', Errors);
  E := Error(Errors, 'unknown-named-character-reference');
  Check((E.Offset = 7) and (E.Column = 7), 'unknown named character reference position');
  Tokens := TGpHtmlTokenizer.TokenizeWithErrors('&#x;', Errors);
  E := Error(Errors, 'absence-of-digits-in-numeric-character-reference');
  Check((E.Offset = 4) and (E.Column = 4), 'absence of digits position');
  Tokens := TGpHtmlTokenizer.TokenizeWithErrors('&#', Errors);
  Check(HasError(Errors, 'absence-of-digits-in-numeric-character-reference'), 'absence of digits at EOF');
  Tokens := TGpHtmlTokenizer.TokenizeWithErrors('<a b="&#0;">', Errors);
  E := Error(Errors, 'null-character-reference');
  Check((E.Offset = 11) and (E.Column = 11), 'attribute character reference position');
  Tokens := TGpHtmlTokenizer.TokenizeWithErrors('<title>&#0;</title>', Errors);
  Check(HasError(Errors, 'null-character-reference'), 'RCDATA character reference error');
  Tokens := TGpHtmlTokenizer.TokenizeWithErrors('<script>&#0;</script>', Errors);
  Check(Length(Errors) = 0, 'script data has no character reference errors');
  Tokens := TGpHtmlTokenizer.TokenizeWithErrors('<a b="&noti;">', Errors);
  Check(not HasError(Errors, 'unknown-named-character-reference'), 'attribute-blocked legacy ref is not unknown');
  Tokens := TGpHtmlTokenizer.TokenizeWithErrors('<?' + #$000B, Errors);
  Check((Length(Errors) >= 2) and (Errors[0].Code = 'control-character-in-input-stream') and
    (Errors[1].Code = 'invalid-first-character-of-processing-instruction-target'), 'input-stream error precedes PI target error');
  Tokens := TGpHtmlTokenizer.TokenizeWithErrors('<?1>', Errors);
  E := Error(Errors, 'invalid-first-character-of-processing-instruction-target');
  Check((E.Offset = 3) and (E.Column = 3), 'invalid PI target position');
  Check(FirstOf(Tokens, gpHtmlComment).Data = '?1', 'invalid PI target is bogus comment');

  // ---- input-stream errors ----
  Tokens := TGpHtmlTokenizer.TokenizeWithErrors('a' + #$0001 + 'b', Errors);
  E := Error(Errors, 'control-character-in-input-stream');
  Check((E.Offset = 2) and (E.Column = 2), 'control in input stream position');
  Check(AllText(Tokens) = 'a' + #$0001 + 'b', 'control char kept in text');
  Tokens := TGpHtmlTokenizer.TokenizeWithErrors(#$FFFE, Errors);
  Check(HasError(Errors, 'noncharacter-in-input-stream'), 'noncharacter in input stream');
  Tokens := TGpHtmlTokenizer.TokenizeWithErrors(#$D83F#$DFFE, Errors);
  Check(HasError(Errors, 'noncharacter-in-input-stream'), 'astral noncharacter in input stream');
  Tokens := TGpHtmlTokenizer.TokenizeWithErrors(#$D800, Errors);
  Check(HasError(Errors, 'surrogate-in-input-stream'), 'lone surrogate in input stream');
  Tokens := TGpHtmlTokenizer.TokenizeWithErrors('<' + #$000B, Errors);
  Check((Length(Errors) >= 2) and (Errors[0].Code = 'control-character-in-input-stream') and
    (Errors[1].Code = 'invalid-first-character-of-tag-name'), 'input-stream error precedes state error at same char');

  // ---- instance Feed/EOF reports errors and Reset clears them ----
  var Stream: TGpHtmlTokenizer;
  Stream.Reset;
  Check(Length(Stream.Errors) = 0, 'reset errors');
  Stream.Feed('<a');
  Tokens := Stream.EOF;
  Check(CountOf(Tokens, gpHtmlStartTag) = 0, 'stream eof tag');
  Check(HasError(Stream.Errors, 'eof-in-tag'), 'stream errors');
  Stream.Reset;
  Check(Length(Stream.Errors) = 0, 'reset clears errors');

  // ---- non-Data initial states: EOF errors ----
  TokenizeInitial('foo', gpHtmlStateCDataSection, '', Tokens, Errors);
  Check(AllText(Tokens) = 'foo', 'cdata eof text');
  E := Error(Errors, 'eof-in-cdata');
  Check((E.Offset = 4) and (E.Line = 1) and (E.Column = 4), 'eof-in-cdata position');
  TokenizeInitial('', gpHtmlStateCDataSection, '', Tokens, Errors);
  E := Error(Errors, 'eof-in-cdata');
  Check((E.Offset = 1) and (E.Column = 1), 'eof-in-cdata empty input');
  TokenizeInitial('a' + #10 + 'b', gpHtmlStateCDataSection, '', Tokens, Errors);
  E := Error(Errors, 'eof-in-cdata');
  Check((E.Offset = 4) and (E.Line = 2) and (E.Column = 2), 'eof-in-cdata line 2');
  TokenizeInitial('foo]]>bar', gpHtmlStateCDataSection, '', Tokens, Errors);
  Check(AllText(Tokens) = 'foobar', 'cdata closed text + remainder');
  Check(Length(Errors) = 0, 'cdata closed: no eof error');
  TokenizeInitial(#$000B, gpHtmlStateCDataSection, '', Tokens, Errors);
  Check((Length(Errors) = 2) and (Errors[0].Code = 'control-character-in-input-stream') and
    (Errors[1].Code = 'eof-in-cdata'), 'cdata control then eof');
  TokenizeInitial(#0 + ']]>x', gpHtmlStateCDataSection, '', Tokens, Errors);
  Check(AllText(Tokens) = #0 + 'x', 'cdata nul kept as-is');
  Check(Length(Errors) = 0, 'cdata nul: no error');

  TokenizeInitial('foo</title ', gpHtmlStateRcdata, 'title', Tokens, Errors);
  Check(AllText(Tokens) = 'foo', 'rcdata eof-in-tag text');
  Check(CountOf(Tokens, gpHtmlEndTag) = 0, 'rcdata eof-in-tag: no end tag');
  E := Error(Errors, 'eof-in-tag');
  Check((E.Offset = 12) and (E.Column = 12), 'rcdata eof-in-tag position');
  TokenizeInitial('foo</xmp/', gpHtmlStateRawText, 'xmp', Tokens, Errors);
  E := Error(Errors, 'eof-in-tag');
  Check((E.Offset = 10) and (E.Column = 10), 'rawtext eof-in-tag position');
  Check(CountOf(Tokens, gpHtmlEndTag) = 0, 'rawtext eof-in-tag: no end tag');
  TokenizeInitial('foo</xmp', gpHtmlStateRawText, 'xmp', Tokens, Errors);
  Check(AllText(Tokens) = 'foo</xmp', 'rawtext unterminated name is text');
  Check(Length(Errors) = 0, 'rawtext unterminated name: no error');

  TokenizeInitial('<!--test', gpHtmlStateScriptData, 'script', Tokens, Errors);
  Check(AllText(Tokens) = '<!--test', 'script escaped eof text');
  E := Error(Errors, 'eof-in-script-html-comment-like-text');
  Check((E.Offset = 9) and (E.Column = 9), 'script escaped eof position');
  TokenizeInitial('<!--<script>', gpHtmlStateScriptData, 'script', Tokens, Errors);
  Check(HasError(Errors, 'eof-in-script-html-comment-like-text'), 'script double-escaped eof');
  TokenizeInitial('<!--<script>--', gpHtmlStateScriptData, 'script', Tokens, Errors);
  E := Error(Errors, 'eof-in-script-html-comment-like-text');
  Check((E.Offset = 15) and (E.Column = 15), 'script double-escaped dash-dash eof position');
  TokenizeInitial('<!--<scr', gpHtmlStateScriptData, 'script', Tokens, Errors);
  Check(HasError(Errors, 'eof-in-script-html-comment-like-text'), 'script double-escape-start eof');
  TokenizeInitial('abc', gpHtmlStateScriptData, 'script', Tokens, Errors);
  Check(Length(Errors) = 0, 'script data plain eof: no error');
  TokenizeInitial('<!-', gpHtmlStateScriptData, 'script', Tokens, Errors);
  Check(AllText(Tokens) = '<!-', 'script escape-start eof text');
  Check(Length(Errors) = 0, 'script escape-start eof: no error');

  // ---- non-Data initial states: NUL / input-stream errors ----
  TokenizeInitial(#0, gpHtmlStateRcdata, '', Tokens, Errors);
  Check(AllText(Tokens) = GpHtmlReplacementChar, 'rcdata nul replaced');
  E := Error(Errors, 'unexpected-null-character');
  Check((E.Offset = 1) and (E.Column = 1), 'rcdata nul position');
  TokenizeInitial('a' + #0 + 'b', gpHtmlStateRawText, '', Tokens, Errors);
  Check(AllText(Tokens) = 'a' + GpHtmlReplacementChar + 'b', 'rawtext nul replaced');
  Check(HasError(Errors, 'unexpected-null-character'), 'rawtext nul error');
  TokenizeInitial('<!--a' + #0 + '-->', gpHtmlStateScriptData, '', Tokens, Errors);
  Check(AllText(Tokens) = '<!--a' + GpHtmlReplacementChar + '-->', 'script nul replaced');
  E := Error(Errors, 'unexpected-null-character');
  Check((E.Offset = 6) and (E.Column = 6), 'script nul position');
  TokenizeInitial(#0, gpHtmlStatePlaintext, '', Tokens, Errors);
  Check(AllText(Tokens) = GpHtmlReplacementChar, 'plaintext nul replaced');
  Check(HasError(Errors, 'unexpected-null-character'), 'plaintext nul error');
  TokenizeInitial(#$000B, gpHtmlStateRcdata, '', Tokens, Errors);
  Check(AllText(Tokens) = #$000B, 'rcdata control kept');
  Check(HasError(Errors, 'control-character-in-input-stream'), 'rcdata control error');
  TokenizeInitial(#$000B, gpHtmlStatePlaintext, '', Tokens, Errors);
  Check(HasError(Errors, 'control-character-in-input-stream'), 'plaintext control error');
  TokenizeInitial(#$FFFE, gpHtmlStateRcdata, '', Tokens, Errors);
  Check(AllText(Tokens) = #$FFFE, 'rcdata noncharacter kept');
  Check(HasError(Errors, 'noncharacter-in-input-stream'), 'rcdata noncharacter error');
  TokenizeInitial(#$D800, gpHtmlStateRawText, '', Tokens, Errors);
  Check(HasError(Errors, 'surrogate-in-input-stream'), 'rawtext lone surrogate error');
  TokenizeInitial(#$D83F#$DFFE, gpHtmlStateScriptData, '', Tokens, Errors);
  Check((Length(Errors) = 1) and (Errors[0].Code = 'noncharacter-in-input-stream') and
    (Errors[0].Offset = 1), 'script astral noncharacter single error');

  // ---- non-Data initial states: character-reference errors (RCDATA only) ----
  TokenizeInitial('&NotEqualTild;', gpHtmlStateRcdata, '', Tokens, Errors);
  E := Error(Errors, 'unknown-named-character-reference');
  Check((E.Offset = 14) and (E.Column = 14), 'rcdata unknown named reference');
  TokenizeInitial('&#0;', gpHtmlStateRcdata, '', Tokens, Errors);
  Check(HasError(Errors, 'null-character-reference'), 'rcdata null reference');
  Check(AllText(Tokens) = GpHtmlReplacementChar, 'rcdata null reference text');
  TokenizeInitial('&bogus;', gpHtmlStateRawText, '', Tokens, Errors);
  Check((Length(Errors) = 0) and (AllText(Tokens) = '&bogus;'), 'rawtext no reference errors');
  TokenizeInitial('&#0;', gpHtmlStateScriptData, '', Tokens, Errors);
  Check(Length(Errors) = 0, 'script no reference errors');

  // ---- non-Data initial states: end-tag and remainder errors ----
  TokenizeInitial('foo<!--></xmp><!-->baz</xmp>', gpHtmlStateRcdata, 'xmp', Tokens, Errors);
  Check(CountOf(Tokens, gpHtmlEndTag) = 2, 'rcdata remainder end tags');
  E := Error(Errors, 'abrupt-closing-of-empty-comment');
  Check((E.Offset = 19) and (E.Column = 19), 'remainder abrupt comment position');
  TokenizeInitial('x</title a="b">y', gpHtmlStateRcdata, 'title', Tokens, Errors);
  Check(CountOf(Tokens, gpHtmlEndTag) = 1, 'rcdata end tag with attributes token');
  E := Error(Errors, 'end-tag-with-attributes');
  Check((E.Offset = 15) and (E.Column = 15), 'rcdata end-tag-with-attributes position');
  TokenizeInitial('x</title/>y', gpHtmlStateRcdata, 'title', Tokens, Errors);
  E := Error(Errors, 'end-tag-with-trailing-solidus');
  Check((E.Offset = 10) and (E.Column = 10), 'rcdata end-tag-with-trailing-solidus position');
  TokenizeInitial('a</xmp b=">">c', gpHtmlStateRcdata, 'xmp', Tokens, Errors);
  Check(AllText(Tokens) = 'ac', 'quoted > in end tag: text around it');
  Check(CountOf(Tokens, gpHtmlEndTag) = 1, 'quoted > in end tag: one end tag');
  E := Error(Errors, 'end-tag-with-attributes');
  Check((E.Offset = 13) and (E.Column = 13), 'quoted > in end tag: error at real >');
  TokenizeInitial('foo]]>&#0;', gpHtmlStateCDataSection, '', Tokens, Errors);
  E := Error(Errors, 'null-character-reference');
  Check((E.Offset = 11) and (E.Column = 11), 'cdata remainder reference position');

  // ---- embedded raw content in the Data state ----
  Tokens := TGpHtmlTokenizer.TokenizeWithErrors('<script><!--test', Errors);
  E := Error(Errors, 'eof-in-script-html-comment-like-text');
  Check((E.Offset = 17) and (E.Column = 17), 'embedded script escaped eof');
  Check(AllText(Tokens) = '<!--test', 'embedded script escaped eof text');
  Tokens := TGpHtmlTokenizer.TokenizeWithErrors('<title>a' + #0 + 'b</title>', Errors);
  Check(AllText(Tokens) = 'a' + GpHtmlReplacementChar + 'b', 'embedded rcdata nul replaced');
  E := Error(Errors, 'unexpected-null-character');
  Check((E.Offset = 9) and (E.Column = 9), 'embedded rcdata nul position');
  Tokens := TGpHtmlTokenizer.TokenizeWithErrors('<script>x' + #0 + 'y</script>', Errors);
  Check(AllText(Tokens) = 'x' + GpHtmlReplacementChar + 'y', 'embedded script nul replaced');
  Check(HasError(Errors, 'unexpected-null-character'), 'embedded script nul error');
  Tokens := TGpHtmlTokenizer.TokenizeWithErrors('<style>a' + #0 + 'b</style>', Errors);
  Check(AllText(Tokens) = 'a' + GpHtmlReplacementChar + 'b', 'embedded rawtext nul replaced');
  Tokens := TGpHtmlTokenizer.TokenizeWithErrors('<plaintext>a' + #0 + 'b', Errors);
  Check(AllText(Tokens) = 'a' + GpHtmlReplacementChar + 'b', 'embedded plaintext nul replaced');
  E := Error(Errors, 'unexpected-null-character');
  Check((E.Offset = 13) and (E.Column = 13), 'embedded plaintext nul position');
  Tokens := TGpHtmlTokenizer.TokenizeWithErrors('<title>foo</title ', Errors);
  Check(CountOf(Tokens, gpHtmlEndTag) = 0, 'embedded rcdata eof-in-tag: no end tag');
  E := Error(Errors, 'eof-in-tag');
  Check((E.Offset = 19) and (E.Column = 19), 'embedded rcdata eof-in-tag position');
  Tokens := TGpHtmlTokenizer.TokenizeWithErrors('<svg><![CDATA[foo', Errors);
  E := Error(Errors, 'eof-in-cdata');
  Check((E.Offset = 18) and (E.Column = 18), 'foreign cdata eof position');

  // ---- non-Data error positions survive 1-char chunking ----
  var InitialErrCorpus: TArray<TArray<string>> := [
    ['a' + #0 + '&#0;</title >x', 'title'],
    ['<!--<script>' + #0, 'script'],
    ['foo', 'cdata'],
    [#$000B + ']]>&#0;', 'cdata'],
    ['a</xmp b=">"><!-->', 'xmp']
  ];
  var InitialCorpusStates: TArray<TGpHtmlTokenizerState> := [
    gpHtmlStateRcdata, gpHtmlStateScriptData, gpHtmlStateCDataSection,
    gpHtmlStateCDataSection, gpHtmlStateRcdata];
  for var CI := 0 to High(InitialErrCorpus) do
  begin
    var Src := InitialErrCorpus[CI][0];
    var Tag := InitialErrCorpus[CI][1];
    if Tag = 'cdata' then
      Tag := '';
    Check(SameErrors(StreamedInitialErrors(Src, InitialCorpusStates[CI], Tag, 0),
      StreamedInitialErrors(Src, InitialCorpusStates[CI], Tag, 1)),
      'initial-state streamed errors equal one-shot');
  end;

  // ---- processing-instruction target rules ----
  Tokens := TGpHtmlTokenizer.TokenizeWithErrors('<?xml version="1.0">', Errors);
  Check(CountOf(Tokens, gpHtmlProcessingInstruction) = 0, 'xml target: no PI token');
  Check(FirstOf(Tokens, gpHtmlComment).Data = '?xml version="1.0"', 'xml target bogus comment');
  E := Error(Errors, 'disallowed-processing-instruction-target');
  Check((E.Offset = 6) and (E.Column = 6), 'disallowed PI target position');
  Tokens := TGpHtmlTokenizer.TokenizeWithErrors('<?xml-stylesheet?>', Errors);
  Check(FirstOf(Tokens, gpHtmlComment).Data = '?xml-stylesheet?', 'xml-stylesheet bogus comment');
  Check(HasError(Errors, 'disallowed-processing-instruction-target'), 'xml-stylesheet disallowed');
  Tokens := TGpHtmlTokenizer.TokenizeWithErrors('<?a$>', Errors);
  Check(FirstOf(Tokens, gpHtmlComment).Data = '?a$', 'invalid PI target bogus comment');
  E := Error(Errors, 'invalid-processing-instruction-target');
  Check((E.Offset = 4) and (E.Column = 4), 'invalid PI target position');
  Tokens := TGpHtmlTokenizer.TokenizeWithErrors('<?_foo bar?>', Errors);
  P := FirstOf(Tokens, gpHtmlProcessingInstruction);
  Check((P.Name = '_foo') and (P.Data = 'bar'), 'underscore PI target');
  Check(Length(Errors) = 0, 'underscore PI target no errors');

  Writeln('GpHtml21dTests PASS');
end.
