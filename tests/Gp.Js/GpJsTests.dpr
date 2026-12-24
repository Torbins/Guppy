{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpJsTests;

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

uses
  System.SysUtils,
  Gp.Base in '..\..\src\Gp.Base\Gp.Base.pas',
  Gp.Unicode in '..\..\src\Gp.Base\Gp.Unicode.pas',
  Gp.UnicodeTables in '..\..\src\Gp.Base\Gp.UnicodeTables.pas',
  Gp.Js in '..\..\src\Gp.Js\Gp.Js.pas',
  Gp.Js.Value in '..\..\src\Gp.Js\Gp.Js.Value.pas';

procedure Check(Condition: Boolean; const Name: string);
begin
  if not Condition then
  begin
    Writeln('FAIL ', Name);
    Halt(1);
  end;
end;

procedure CheckOk(const R: TGpJsLexResult; const Name: string);
begin
  if not R.IsOk then
  begin
    Writeln('FAIL ', Name, ': ', R.Error.Message);
    Halt(1);
  end;
end;

procedure CheckErr(const R: TGpJsLexResult; const Code: TGpJsErrorCode; const Name: string);
begin
  if not R.IsError then
  begin
    Writeln('FAIL ', Name, ': expected error');
    Halt(1);
  end;
  if R.Error.Code <> Code then
  begin
    Writeln('FAIL ', Name, ': wrong error code');
    Halt(1);
  end;
end;

var
  R: TGpJsLexResult;
  T: TArray<TGpJsToken>;
begin
  ReportMemoryLeaksOnShutdown := True;
  R := TGpJsLexer.Tokenize('const answer = 42; // comment');
  CheckOk(R, 'keyword number punctuation');
  T := R.Value;
  Check(Length(T) = 6, 'keyword number punctuation count');
  Check(T[0].Kind = gpJsTokenKeyword, 'keyword kind');
  Check(T[0].Text = 'const', 'keyword text');
  Check(T[1].Kind = gpJsTokenIdentifier, 'identifier kind');
  Check(T[1].Text = 'answer', 'identifier text');
  Check(T[2].Kind = gpJsTokenPunctuator, 'equals kind');
  Check(T[2].Text = '=', 'equals text');
  Check(T[3].Kind = gpJsTokenNumber, 'number kind');
  Check(T[3].Text = '42', 'number text');
  Check(T[3].Number = 42, 'number value');
  Check(T[4].Kind = gpJsTokenPunctuator, 'semicolon kind');
  Check(T[4].Text = ';', 'semicolon text');
  Check(T[5].Kind = gpJsTokenEof, 'eof kind');
  Check(T[1].Line = 1, 'identifier line');
  Check(T[1].Column = 7, 'identifier column');

  R := TGpJsLexer.Tokenize('let x = 0x1F + 0b101 + 0o17 + 1.5e2;');
  CheckOk(R, 'numeric bases');
  T := R.Value;
  Check(T[3].Kind = gpJsTokenNumber, 'hex kind');
  Check(T[3].Number = 31, 'hex value');
  Check(T[5].Kind = gpJsTokenNumber, 'binary kind');
  Check(T[5].Number = 5, 'binary value');
  Check(T[7].Kind = gpJsTokenNumber, 'octal kind');
  Check(T[7].Number = 15, 'octal value');
  Check(T[9].Kind = gpJsTokenNumber, 'exponent kind');
  Check(T[9].Number = 150, 'exponent value');

  R := TGpJsLexer.Tokenize('a === b !== c >>>= d &&= e ||= f ??= g ... h => i?.j');
  CheckOk(R, 'punctuators');
  T := R.Value;
  Check(T[1].Text = '===', 'triple equals');
  Check(T[3].Text = '!==', 'triple not equals');
  Check(T[5].Text = '>>>=', 'unsigned shift assign');
  Check(T[7].Text = '&&=', 'and assign');
  Check(T[9].Text = '||=', 'or assign');
  Check(T[11].Text = '??=', 'nullish assign');
  Check(T[13].Text = '...', 'spread');
  Check(T[15].Text = '=>', 'arrow');
  Check(T[17].Text = '?.', 'optional chaining');

  R := TGpJsLexer.Tokenize(#39 + 'a\nB\x43\u0044\u{1F600}\' + #39 + #39 + '"z"');
  CheckOk(R, 'string escapes');
  T := R.Value;
  Check(T[0].Kind = gpJsTokenString, 'string kind');
  Check(T[0].StringValue = 'a'#10'BCD'#$D83D#$DE00 + #39, 'single string value');
  Check(T[1].Kind = gpJsTokenString, 'second string kind');
  Check(T[1].StringValue = 'z', 'double string value');
  Check(T[1].Text = '"z"', 'double string raw');

  R := TGpJsLexer.Tokenize('/* a /* b */ c');
  CheckOk(R, 'block comments');
  T := R.Value;
  Check(Length(T) = 2, 'block comment count');
  Check(T[0].Text = 'c', 'block comment content');
  Check(T[0].Line = 1, 'block comment line');

  R := TGpJsLexer.Tokenize('a'#13#10'b');
  CheckOk(R, 'crlf lines');
  T := R.Value;
  Check(T[1].Line = 2, 'crlf line');
  Check(T[1].Column = 1, 'crlf column');

  CheckErr(TGpJsLexer.Tokenize('''unterminated'), gpJsErrorUnterminatedString, 'unterminated string');
  CheckErr(TGpJsLexer.Tokenize('/* unterminated'), gpJsErrorUnterminatedComment, 'unterminated comment');
  CheckErr(TGpJsLexer.Tokenize('''\x1'''), gpJsErrorInvalidEscape, 'invalid hex escape');
  CheckErr(TGpJsLexer.Tokenize('''\u12'''), gpJsErrorInvalidEscape, 'invalid unicode escape');
  CheckErr(TGpJsLexer.Tokenize('0x'), gpJsErrorInvalidNumber, 'invalid hex');
  CheckErr(TGpJsLexer.Tokenize('1e'), gpJsErrorInvalidNumber, 'invalid exponent');
  CheckOk(TGpJsLexer.Tokenize('1n'), 'bigint tokenizes (44.a)');
  T := TGpJsLexer.Tokenize('1n').Value;
  Check(T[0].Kind = gpJsTokenBigInt, 'bigint token kind');
  Check(T[0].Text = '1', 'bigint token text');
  CheckErr(TGpJsLexer.Tokenize('1.5n'), gpJsErrorInvalidNumber, 'fraction bigint invalid');
  CheckOk(TGpJsLexer.Tokenize('`x`'), 'template tokenizes');
  T := TGpJsLexer.Tokenize('`x`').Value;
  Check(T[0].Kind = gpJsTokenTemplateNoSub, 'template token kind');
  Check(T[0].StringValue = 'x', 'template cooked value');
  CheckErr(TGpJsLexer.Tokenize('`unterminated'), gpJsErrorUnterminatedString, 'unterminated template');
  CheckOk(TGpJsLexer.Tokenize('#x'), 'hash tokenizes (private names rejected by parser)');
  T := TGpJsLexer.Tokenize('#x').Value;
  Check(T[0].Kind = gpJsTokenPunctuator, 'hash is punctuator token');
  CheckErr(TGpJsLexer.Tokenize('@'), gpJsErrorInvalidCharacter, 'invalid character');
  // 43.g unicode identifiers
  CheckOk(TGpJsLexer.Tokenize('caf' + Char($00E9)), 'unicode identifier tokenizes');
  T := TGpJsLexer.Tokenize('caf' + Char($00E9)).Value;
  Check(T[0].Kind = gpJsTokenIdentifier, 'unicode identifier kind');
  Check(T[0].Text = 'caf' + Char($00E9), 'unicode identifier text');
  CheckOk(TGpJsLexer.Tokenize('\u0061bc'), 'escaped identifier tokenizes');
  T := TGpJsLexer.Tokenize('\u0061bc').Value;
  Check(T[0].Text = 'abc', 'escaped identifier decodes');
  T := TGpJsLexer.Tokenize('v\u0061r').Value;
  Check(T[0].Kind = gpJsTokenIdentifier, 'escaped keyword spelling is identifier, not keyword');
  Check(T[0].Text = 'var', 'escaped keyword spelling decodes to var');
  Check(not TGpJsLexer.Tokenize(Char($D83D) + Char($DE00)).IsOk, 'emoji is not an identifier start');
  Check(not TGpJsLexer.Tokenize('1' + Char($00E9)).IsOk, 'unicode letter after number rejected');

  Writeln('GpJsTests PASS');
end.
