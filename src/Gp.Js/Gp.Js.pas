{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

unit Gp.Js;

{$ALIGN 8}
{$MINENUMSIZE 4}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

interface

uses
  Gp.Base;

const
  GpJsUnitVersion = 1;

type
  TGpJsTokenKind = (
    gpJsTokenInvalid,
    gpJsTokenEof,
    gpJsTokenIdentifier,
    gpJsTokenKeyword,
    gpJsTokenNumber,
    gpJsTokenString,
    gpJsTokenPunctuator
  );

  TGpJsErrorCode = (
    gpJsErrorInvalidCharacter,
    gpJsErrorUnterminatedString,
    gpJsErrorUnterminatedComment,
    gpJsErrorInvalidEscape,
    gpJsErrorInvalidNumber,
    gpJsErrorUnsupported,
    gpJsErrorUnexpectedToken,
    gpJsErrorUnexpectedEof
  );

  TGpJsError = record
    Code: TGpJsErrorCode;
    Message: string;
    Start: Integer;
    EndPos: Integer;
    Line: Integer;
    Column: Integer;
    class function Create(const ACode: TGpJsErrorCode; const AMessage: string;
      const AStart, AEnd, ALine, AColumn: Integer): TGpJsError; static; inline;
  end;

  TGpJsToken = record
    Kind: TGpJsTokenKind;
    Text: string;
    StringValue: string;
    Number: Double;
    Start: Integer;
    EndPos: Integer;
    Line: Integer;
    Column: Integer;
  end;

  TGpJsLexResult = TGpResult<TArray<TGpJsToken>, TGpJsError>;

  TGpJsLexer = record
    class function Tokenize(const Source: string): TGpJsLexResult; static;
  end;

implementation

uses
  System.Classes,
  System.Generics.Collections,
  System.SysUtils;

const
  Keywords: TArray<string> = [
    'await', 'break', 'case', 'catch', 'class', 'const', 'continue', 'debugger',
    'default', 'delete', 'do', 'else', 'enum', 'export', 'extends', 'false',
    'finally', 'for', 'function', 'if', 'import', 'in', 'instanceof', 'new',
    'null', 'return', 'super', 'switch', 'this', 'throw', 'true', 'try',
    'typeof', 'var', 'void', 'while', 'with', 'yield', 'let', 'static', 'async'
  ];

class function TGpJsError.Create(const ACode: TGpJsErrorCode; const AMessage: string;
  const AStart, AEnd, ALine, AColumn: Integer): TGpJsError;
begin
  Result.Code := ACode;
  Result.Message := AMessage;
  Result.Start := AStart;
  Result.EndPos := AEnd;
  Result.Line := ALine;
  Result.Column := AColumn;
end;

function IsAsciiLetter(const C: Char): Boolean; inline;
begin
  Result := ((C >= 'a') and (C <= 'z')) or ((C >= 'A') and (C <= 'Z'));
end;

function IsAsciiDigit(const C: Char): Boolean; inline;
begin
  Result := (C >= '0') and (C <= '9');
end;

function IsIdentifierStart(const C: Char): Boolean; inline;
begin
  Result := IsAsciiLetter(C) or (C = '$') or (C = '_');
end;

function IsIdentifierPart(const C: Char): Boolean; inline;
begin
  Result := IsIdentifierStart(C) or IsAsciiDigit(C);
end;

function IsHexDigit(const C: Char): Boolean; inline;
begin
  Result := IsAsciiDigit(C) or ((C >= 'a') and (C <= 'f')) or ((C >= 'A') and (C <= 'F'));
end;

function HexValue(const C: Char): Integer; inline;
begin
  if (C >= '0') and (C <= '9') then
    Result := Ord(C) - Ord('0')
  else if (C >= 'a') and (C <= 'f') then
    Result := Ord(C) - Ord('a') + 10
  else
    Result := Ord(C) - Ord('A') + 10;
end;

function IsJsWhitespace(const C: Char): Boolean; inline;
begin
  Result := (C = ' ') or (C = #9) or (C = #10) or (C = #13) or
    (C = #12) or (C = #11) or (C = #$FEFF) or (C = #$00A0) or
    (C = #$2028) or (C = #$2029);
end;

function IsLineTerminator(const C: Char): Boolean; inline;
begin
  Result := (C = #10) or (C = #13) or (C = #$2028) or (C = #$2029);
end;

function IsKeyword(const Word: string): Boolean;
var
  K: string;
begin
  for K in Keywords do
    if K = Word then
      Exit(True);
  Result := False;
end;

function MakeToken(const Kind: TGpJsTokenKind; const Text, StringValue: string;
  const Number: Double; const Start, EndPos, Line, Column: Integer): TGpJsToken; inline;
begin
  Result.Kind := Kind;
  Result.Text := Text;
  Result.StringValue := StringValue;
  Result.Number := Number;
  Result.Start := Start;
  Result.EndPos := EndPos;
  Result.Line := Line;
  Result.Column := Column;
end;

function MakeError(const Code: TGpJsErrorCode; const Message: string;
  const Start, EndPos, Line, Column: Integer): TGpJsError; inline;
begin
  Result := TGpJsError.Create(Code, Message, Start, EndPos, Line, Column);
end;

procedure AppendCodePoint(const SB: TStringBuilder; const CodePoint: Integer);
var
  CP, Hi, Lo: Integer;
begin
  if CodePoint <= $FFFF then
  begin
    SB.Append(Char(CodePoint));
    Exit;
  end;
  CP := CodePoint - $10000;
  Hi := $D800 + (CP shr 10);
  Lo := $DC00 + (CP and $3FF);
  SB.Append(Char(Hi));
  SB.Append(Char(Lo));
end;

class function TGpJsLexer.Tokenize(const Source: string): TGpJsLexResult;
var
  Tokens: TList<TGpJsToken>;
  SB: TStringBuilder;
  I, Len, Start, Line, Column, TokenLine, TokenColumn: Integer;
  C, Q: Char;
  Word, NumberText, S: string;
  NumberValue: Double;
  FS: TFormatSettings;
  CP, DigitCount, Base, Len4: Integer;
  Found: Boolean;
begin
  Tokens := nil;
  SB := nil;
  Len := Length(Source);
  Line := 1;
  Column := 1;
  try
    try
      Tokens := TList<TGpJsToken>.Create;
      I := 1;
      FS := TFormatSettings.Invariant;

      while I <= Len do
      begin
        C := Source[I];
        if IsJsWhitespace(C) then
        begin
          if C = #13 then
          begin
            Inc(I);
            if (I <= Len) and (Source[I] = #10) then
              Inc(I);
            Inc(Line);
            Column := 1;
          end
          else if (C = #10) or (C = #$2028) or (C = #$2029) then
          begin
            Inc(I);
            Inc(Line);
            Column := 1;
          end
          else
          begin
            Inc(I);
            Inc(Column);
          end;
          Continue;
        end;

        if (C = '/') and (I < Len) and (Source[I + 1] = '/') then
        begin
          Inc(I, 2);
          Inc(Column, 2);
          while (I <= Len) and (not IsLineTerminator(Source[I])) do
          begin
            Inc(I);
            Inc(Column);
          end;
          Continue;
        end;

        if (C = '/') and (I < Len) and (Source[I + 1] = '*') then
        begin
          Start := I - 1;
          Inc(I, 2);
          Inc(Column, 2);
          Found := False;
          while I < Len do
          begin
            if (Source[I] = '*') and (Source[I + 1] = '/') then
            begin
              Inc(I, 2);
              Inc(Column, 2);
              Found := True;
              Break;
            end;
            if Source[I] = #13 then
            begin
              Inc(I);
              if (I <= Len) and (Source[I] = #10) then
                Inc(I);
              Inc(Line);
              Column := 1;
            end
            else if (Source[I] = #10) or (Source[I] = #$2028) or (Source[I] = #$2029) then
            begin
              Inc(I);
              Inc(Line);
              Column := 1;
            end
            else
            begin
              Inc(I);
              Inc(Column);
            end;
          end;
          if not Found then
          begin
            Result := TGpJsLexResult.Err(MakeError(gpJsErrorUnterminatedComment,
              'Unterminated block comment', Start, I, Line, Column));
            Exit;
          end;
          Continue;
        end;

        Start := I - 1;
        TokenLine := Line;
        TokenColumn := Column;

        if IsIdentifierStart(C) then
        begin
          Inc(I);
          Inc(Column);
          while (I <= Len) and IsIdentifierPart(Source[I]) do
          begin
            Inc(I);
            Inc(Column);
          end;
          Word := Copy(Source, Start + 1, I - Start - 1);
          if IsKeyword(Word) then
            Tokens.Add(MakeToken(gpJsTokenKeyword, Word, '', 0, Start, I - 1, TokenLine, TokenColumn))
          else
            Tokens.Add(MakeToken(gpJsTokenIdentifier, Word, '', 0, Start, I - 1, TokenLine, TokenColumn));
          Continue;
        end;

        if IsAsciiDigit(C) or ((C = '.') and (I < Len) and IsAsciiDigit(Source[I + 1])) then
        begin
          NumberText := '';
          Base := 10;

          if C = '.' then
          begin
            NumberText := '.';
            Inc(I);
            Inc(Column);
            while (I <= Len) and IsAsciiDigit(Source[I]) do
            begin
              NumberText := NumberText + Source[I];
              Inc(I);
              Inc(Column);
            end;
          end
          else if (C = '0') and (I < Len) and ((Source[I + 1] = 'x') or (Source[I + 1] = 'X') or
                   (Source[I + 1] = 'o') or (Source[I + 1] = 'O') or
                   (Source[I + 1] = 'b') or (Source[I + 1] = 'B')) then
          begin
            if (Source[I + 1] = 'x') or (Source[I + 1] = 'X') then
              Base := 16
            else if (Source[I + 1] = 'o') or (Source[I + 1] = 'O') then
              Base := 8
            else
              Base := 2;
            NumberText := Copy(Source, I, 2);
            Inc(I, 2);
            Inc(Column, 2);
            NumberValue := 0;
            DigitCount := 0;
            while I <= Len do
            begin
              if Base = 16 then
              begin
                if not IsHexDigit(Source[I]) then
                  Break;
                NumberValue := NumberValue * 16 + HexValue(Source[I]);
              end
              else if Base = 8 then
              begin
                if not ((Source[I] >= '0') and (Source[I] <= '7')) then
                  Break;
                NumberValue := NumberValue * 8 + (Ord(Source[I]) - Ord('0'));
              end
              else
              begin
                if not ((Source[I] = '0') or (Source[I] = '1')) then
                  Break;
                NumberValue := NumberValue * 2 + (Ord(Source[I]) - Ord('0'));
              end;
              NumberText := NumberText + Source[I];
              Inc(DigitCount);
              Inc(I);
              Inc(Column);
            end;
            if DigitCount = 0 then
            begin
              Result := TGpJsLexResult.Err(MakeError(gpJsErrorInvalidNumber,
                'Expected digit after numeric base prefix', Start, I, TokenLine, TokenColumn));
              Exit;
            end;
            if (I <= Len) and IsIdentifierPart(Source[I]) then
            begin
              Result := TGpJsLexResult.Err(MakeError(gpJsErrorInvalidNumber,
                'Invalid character in numeric literal', Start, I, TokenLine, TokenColumn));
              Exit;
            end;
            Tokens.Add(MakeToken(gpJsTokenNumber, Copy(Source, Start + 1, I - Start - 1), '',
              NumberValue, Start, I - 1, TokenLine, TokenColumn));
            Continue;
          end
          else
          begin
            while (I <= Len) and IsAsciiDigit(Source[I]) do
            begin
              NumberText := NumberText + Source[I];
              Inc(I);
              Inc(Column);
            end;
            if (I <= Len) and (Source[I] = '.') then
            begin
              NumberText := NumberText + '.';
              Inc(I);
              Inc(Column);
              while (I <= Len) and IsAsciiDigit(Source[I]) do
              begin
                NumberText := NumberText + Source[I];
                Inc(I);
                Inc(Column);
              end;
            end;
          end;

          if (I <= Len) and ((Source[I] = 'e') or (Source[I] = 'E')) then
          begin
            NumberText := NumberText + Source[I];
            Inc(I);
            Inc(Column);
            if (I <= Len) and ((Source[I] = '+') or (Source[I] = '-')) then
            begin
              NumberText := NumberText + Source[I];
              Inc(I);
              Inc(Column);
            end;
            DigitCount := 0;
            while (I <= Len) and IsAsciiDigit(Source[I]) do
            begin
              NumberText := NumberText + Source[I];
              Inc(DigitCount);
              Inc(I);
              Inc(Column);
            end;
            if DigitCount = 0 then
            begin
              Result := TGpJsLexResult.Err(MakeError(gpJsErrorInvalidNumber,
                'Expected digit in exponent', Start, I, TokenLine, TokenColumn));
              Exit;
            end;
          end;

          if (I <= Len) and IsIdentifierPart(Source[I]) then
          begin
            Result := TGpJsLexResult.Err(MakeError(gpJsErrorInvalidNumber,
              'Invalid character in numeric literal', Start, I, TokenLine, TokenColumn));
            Exit;
          end;

          if not TryStrToFloat(NumberText, NumberValue, FS) then
          begin
            Result := TGpJsLexResult.Err(MakeError(gpJsErrorInvalidNumber,
              'Invalid numeric literal', Start, I, TokenLine, TokenColumn));
            Exit;
          end;
          Tokens.Add(MakeToken(gpJsTokenNumber, Copy(Source, Start + 1, I - Start - 1), '',
            NumberValue, Start, I - 1, TokenLine, TokenColumn));
          Continue;
        end;

        if (C = '''') or (C = '"') then
        begin
          Q := C;
          Inc(I);
          Inc(Column);
          SB := TStringBuilder.Create;
          Found := False;
          try
            while I <= Len do
            begin
              C := Source[I];
              if C = Q then
              begin
                Inc(I);
                Inc(Column);
                Tokens.Add(MakeToken(gpJsTokenString, Copy(Source, Start + 1, I - Start - 1),
                  SB.ToString, 0, Start, I - 1, TokenLine, TokenColumn));
                Found := True;
                Break;
              end;
              if IsLineTerminator(C) then
              begin
                Result := TGpJsLexResult.Err(MakeError(gpJsErrorUnterminatedString,
                  'Unterminated string literal', Start, I, Line, Column));
                Exit;
              end;
              if C = '\' then
              begin
                Inc(I);
                Inc(Column);
                if I > Len then
                begin
                  Result := TGpJsLexResult.Err(MakeError(gpJsErrorUnterminatedString,
                    'Unterminated string escape', Start, I, Line, Column));
                  Exit;
                end;
                C := Source[I];
                case C of
                  'b': SB.Append(#8);
                  'f': SB.Append(#12);
                  'n': SB.Append(#10);
                  'r': SB.Append(#13);
                  't': SB.Append(#9);
                  'v': SB.Append(#11);
                  'x':
                    begin
                      if (I + 2 > Len) or (not IsHexDigit(Source[I + 1])) or
                         (not IsHexDigit(Source[I + 2])) then
                      begin
                        Result := TGpJsLexResult.Err(MakeError(gpJsErrorInvalidEscape,
                          'Invalid \x escape', Start, I, Line, Column));
                        Exit;
                      end;
                      CP := HexValue(Source[I + 1]) * 16 + HexValue(Source[I + 2]);
                      SB.Append(Char(CP));
                      Inc(I, 2);
                      Inc(Column, 2);
                    end;
                  'u':
                    begin
                      if (I < Len) and (Source[I + 1] = '{') then
                      begin
                        Inc(I, 2);
                        Inc(Column, 2);
                        CP := 0;
                        DigitCount := 0;
                        while (I <= Len) and IsHexDigit(Source[I]) do
                        begin
                          CP := CP * 16 + HexValue(Source[I]);
                          if CP > $10FFFF then
                          begin
                            Result := TGpJsLexResult.Err(MakeError(gpJsErrorInvalidEscape,
                              'Unicode code point out of range', Start, I, Line, Column));
                            Exit;
                          end;
                          Inc(DigitCount);
                          Inc(I);
                          Inc(Column);
                        end;
                        if (DigitCount = 0) or (I > Len) or (Source[I] <> '}') then
                        begin
                          Result := TGpJsLexResult.Err(MakeError(gpJsErrorInvalidEscape,
                            'Invalid \u{...} escape', Start, I, Line, Column));
                          Exit;
                        end;
                        AppendCodePoint(SB, CP);
                        Inc(I);
                        Inc(Column);
                        // Continue applies to the string-literal scanning loop.
                        if I <= Len then
                          Continue;
                      end
                      else
                      begin
                        if (I + 4 > Len) or (not IsHexDigit(Source[I + 1])) or
                           (not IsHexDigit(Source[I + 2])) or (not IsHexDigit(Source[I + 3])) or
                           (not IsHexDigit(Source[I + 4])) then
                        begin
                          Result := TGpJsLexResult.Err(MakeError(gpJsErrorInvalidEscape,
                            'Invalid \u escape', Start, I, Line, Column));
                          Exit;
                        end;
                        CP := HexValue(Source[I + 1]) * 4096 + HexValue(Source[I + 2]) * 256 +
                              HexValue(Source[I + 3]) * 16 + HexValue(Source[I + 4]);
                        SB.Append(Char(CP));
                        Inc(I, 4);
                        Inc(Column, 4);
                      end;
                    end;
                else
                  if (C >= '0') and (C <= '7') then
                  begin
                    // Legacy octal escape (Annex B, sloppy mode; this
                    // lexer has no strict mode yet): \0 not followed by
                    // a digit is NUL; first digit 0-3 allows up to 3
                    // octal digits total, 4-7 allows up to 2.
                    CP := Ord(C) - Ord('0');
                    if CP <= 3 then
                      DigitCount := 2
                    else
                      DigitCount := 1;
                    while (DigitCount > 0) and (I < Len) and
                      (Source[I + 1] >= '0') and (Source[I + 1] <= '7') do
                    begin
                      Inc(I);
                      Inc(Column);
                      CP := CP * 8 + (Ord(Source[I]) - Ord('0'));
                      Dec(DigitCount);
                    end;
                    SB.Append(Char(CP));
                  end
                  else if IsLineTerminator(C) then
                  begin
                    if C = #13 then
                    begin
                      if (I < Len) and (Source[I + 1] = #10) then
                        Inc(I);
                      Inc(Line);
                      Column := 0;
                    end
                    else if (C = #10) or (C = #$2028) or (C = #$2029) then
                    begin
                      Inc(Line);
                      Column := 0;
                    end;
                  end
                  else
                    SB.Append(C);
                end;
                Inc(I);
                Inc(Column);
                Continue;
              end;
              SB.Append(C);
              Inc(I);
              Inc(Column);
            end;
          finally
            SB.Free;
            SB := nil;
          end;
          if not Found then
          begin
            Result := TGpJsLexResult.Err(MakeError(gpJsErrorUnterminatedString,
              'Unterminated string literal', Start, I, Line, Column));
            Exit;
          end;
          Continue;
        end;

        Len4 := Len;
        S := '';
        if I + 3 <= Len4 then
        begin
          S := Copy(Source, I, 4);
          if S = '>>>=' then
          begin
            Tokens.Add(MakeToken(gpJsTokenPunctuator, S, '', 0, Start, I + 3, TokenLine, TokenColumn));
            Inc(I, 4);
            Inc(Column, 4);
            Continue;
          end;
        end;
        if I + 2 <= Len4 then
        begin
          S := Copy(Source, I, 3);
          if (S = '===') or (S = '!==') or (S = '**=') or (S = '<<=') or
             (S = '>>=') or (S = '>>>') or (S = '&&=') or (S = '||=') or
             (S = '??=') or (S = '...') then
          begin
            Tokens.Add(MakeToken(gpJsTokenPunctuator, S, '', 0, Start, I + 2, TokenLine, TokenColumn));
            Inc(I, 3);
            Inc(Column, 3);
            Continue;
          end;
        end;
        // ?. is a single punctuator only when not followed by a decimal
        // digit (so `a?.5:b` lexes as ? .5 :).
        if (C = '?') and (I < Len4) and (Source[I + 1] = '.') and
          ((I + 2 > Len4) or (not IsAsciiDigit(Source[I + 2]))) then
        begin
          Tokens.Add(MakeToken(gpJsTokenPunctuator, '?.', '', 0, Start, I + 1, TokenLine, TokenColumn));
          Inc(I, 2);
          Inc(Column, 2);
          Continue;
        end;
        if I < Len4 then
        begin
          S := Copy(Source, I, 2);
          if (S = '=>') or (S = '==') or (S = '!=') or (S = '<=') or
             (S = '>=') or (S = '++') or (S = '--') or (S = '+=') or
             (S = '-=') or (S = '*=') or (S = '%=') or (S = '&=') or
             (S = '|=') or (S = '^=') or (S = '/=') or (S = '&&') or
             (S = '||') or (S = '??') or (S = '**') or
             (S = '<<') or (S = '>>') then
          begin
            Tokens.Add(MakeToken(gpJsTokenPunctuator, S, '', 0, Start, I + 1, TokenLine, TokenColumn));
            Inc(I, 2);
            Inc(Column, 2);
            Continue;
          end;
        end;

        case C of
          '{', '}', '(', ')', '[', ']', ';', ',', '<', '>', '+', '-', '*',
          '%', '&', '|', '^', '!', '~', '?', ':', '=', '.', '/':
            begin
              Tokens.Add(MakeToken(gpJsTokenPunctuator, C, '', 0, Start, I, TokenLine, TokenColumn));
              Inc(I);
              Inc(Column);
              Continue;
            end;
        end;

        if C = #96 then
        begin
          Result := TGpJsLexResult.Err(MakeError(gpJsErrorUnsupported,
            'Template literals are not implemented in this lexer subset', Start, I, Line, Column));
          Exit;
        end;
        if C = '#' then
        begin
          Result := TGpJsLexResult.Err(MakeError(gpJsErrorUnsupported,
            'Private identifiers are not implemented in this lexer subset', Start, I, Line, Column));
          Exit;
        end;
        if C = #0 then
        begin
          Result := TGpJsLexResult.Err(MakeError(gpJsErrorInvalidCharacter,
            'NUL character in source', Start, I, Line, Column));
          Exit;
        end;

        Result := TGpJsLexResult.Err(MakeError(gpJsErrorInvalidCharacter,
          'Invalid character: ' + C, Start, I, Line, Column));
        Exit;
      end;

      Tokens.Add(MakeToken(gpJsTokenEof, '', '', 0, Len, Len, Line, Column));
      Result := TGpJsLexResult.Ok(Tokens.ToArray);
    except
      on E: Exception do
      begin
        Result := TGpJsLexResult.Err(MakeError(gpJsErrorUnsupported,
          E.Message, 1, Len, Line, Column));
      end;
    end;
  finally
    SB.Free;
    Tokens.Free;
  end;
end;

end.
