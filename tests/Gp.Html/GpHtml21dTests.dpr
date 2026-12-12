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

  Writeln('GpHtml21dTests PASS');
end.
