{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpHtmlTokenizerTests;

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

function HasToken(const Tokens: TArray<TGpHtmlToken>; const Kind: TGpHtmlTokenKind; const Name: string): Boolean;
begin
  Result := False;
  for var T in Tokens do
    if (T.Kind = Kind) and ((Name = '') or (T.Name = Name)) then
      Exit(True);
end;

var
  Tokens: TArray<TGpHtmlToken>;

begin
  ReportMemoryLeaksOnShutdown := True;
  Tokens := TGpHtmlTokenizer.Tokenize('<!DOCTYPE html><html><body>Hello <b class="x" disabled>World</b><br/></body></html>');
  Check(Length(Tokens) > 0, 'tokens emitted');
  Check(Tokens[0].Kind = gpHtmlDoctype, 'doctype');
  Check(HasToken(Tokens, gpHtmlStartTag, 'html'), 'html start');
  Check(HasToken(Tokens, gpHtmlStartTag, 'body'), 'body start');
  Check(HasToken(Tokens, gpHtmlStartTag, 'b'), 'b start');
  Check(HasToken(Tokens, gpHtmlEndTag, 'b'), 'b end');
  Check(HasToken(Tokens, gpHtmlStartTag, 'br'), 'br start');
  Check(Tokens[High(Tokens)].Kind = gpHtmlEOF, 'EOF');

  var FoundB := False;
  for var T in Tokens do
    if (T.Kind = gpHtmlStartTag) and (T.Name = 'b') then
    begin
      FoundB := True;
      Check(Length(T.Attributes) = 2, 'attribute count');
      Check(T.Attributes[0].Name = 'class', 'attribute name');
      Check(T.Attributes[0].Value = 'x', 'attribute value');
      Check(T.Attributes[0].HasValue, 'attribute HasValue');
      Check(T.Attributes[1].Name = 'disabled', 'boolean attribute name');
      Check(not T.Attributes[1].HasValue, 'boolean attribute no value');
    end;
  Check(FoundB, 'for-in + FoundB');

  Tokens := TGpHtmlTokenizer.Tokenize('<a href=test>x</a><img src=''y''><p title="z">');
  var SawSingleQuoted := False;
  var SawUnquoted := False;
  for var T in Tokens do
    if T.Kind = gpHtmlStartTag then
      for var A in T.Attributes do
      begin
        if (A.Name = 'href') and (A.Value = 'test') then SawUnquoted := True;
        if (A.Name = 'src') and (A.Value = 'y') then SawSingleQuoted := True;
      end;
  Check(SawUnquoted, 'unquoted attribute');
  Check(SawSingleQuoted, 'single-quoted attribute');

  Tokens := TGpHtmlTokenizer.Tokenize('a<!--c-->b');
  Check(HasToken(Tokens, gpHtmlComment, ''), 'comment');
  var SawTextA := False;
  var SawTextB := False;
  for var T in Tokens do
  begin
    if (T.Kind = gpHtmlText) and (T.Data = 'a') then SawTextA := True;
    if (T.Kind = gpHtmlText) and (T.Data = 'b') then SawTextB := True;
    if T.Kind = gpHtmlComment then Check(T.Data = 'c', 'comment data');
  end;
  Check(SawTextA and SawTextB, 'text around comment');

  Tokens := TGpHtmlTokenizer.Tokenize('<!DOCTYPE html><?xml version="1.0"?><![CDATA[x<y]]>');
  Check(Tokens[0].Kind = gpHtmlDoctype, 'doctype kind');
  // WHATWG: an "xml" PI target is disallowed and becomes a bogus comment.
  Check(not HasToken(Tokens, gpHtmlProcessingInstruction, ''), 'xml target is not a PI token');
  var XmlComment := '';
  for var T in Tokens do
    if (T.Kind = gpHtmlComment) and (T.Data.StartsWith('?xml')) then
      XmlComment := T.Data;
  Check(XmlComment = '?xml version="1.0"?', 'xml target is bogus comment');
  var CDataComment := '';
  for var T in Tokens do
    if T.Kind = gpHtmlComment then
      CDataComment := T.Data;
  Check(CDataComment = '[CDATA[x<y]]', 'cdata in html content is bogus comment');
  Tokens := TGpHtmlTokenizer.Tokenize('<?foo bar?>');
  Check(HasToken(Tokens, gpHtmlProcessingInstruction, 'foo'), 'processing instruction');

  Tokens := TGpHtmlTokenizer.Tokenize('<DIV CLASS="a" data-X=1 DISABLED></DIV>');
  Check(HasToken(Tokens, gpHtmlStartTag, 'div'), 'tag lowercase');
  Check(HasToken(Tokens, gpHtmlEndTag, 'div'), 'end tag lowercase');
  for var T in Tokens do
    if (T.Kind = gpHtmlStartTag) and (T.Name = 'div') then
    begin
      Check(T.Attributes[0].Name = 'class', 'attr lowercase');
      Check(T.Attributes[1].Name = 'data-x', 'attr name lowercase');
      Check(T.Attributes[2].Name = 'disabled', 'bool attr lowercase');
    end;

  Writeln('GpHtmlTokenizerTests PASS');
end.
