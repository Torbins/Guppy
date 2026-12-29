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
  Gp.Base,
  Gp.Js.Value;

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
    gpJsTokenPunctuator,
    // 43.e templates: Text = raw slice (with delimiters), StringValue = cooked part
    gpJsTokenTemplateNoSub, // `...` (whole template, no substitution)
    gpJsTokenTemplateHead,  // `...${
    gpJsTokenTemplateMiddle,// }...${
    gpJsTokenTemplateTail,  // }...`
    gpJsTokenRegExp,        // Text = pattern, StringValue = flags
    gpJsTokenBigInt         // 44.a: Text = digit text incl. base prefix, no 'n' suffix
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
    HasOctal: Boolean; // 43.e: legacy octal literal/escape (strict-mode error)
    HasEscape: Boolean; // identifier or string literal contained an escape
  end;

  TGpJsLexResult = TGpResult<TArray<TGpJsToken>, TGpJsError>;

  TGpJsLexer = record
    class function Tokenize(const Source: string): TGpJsLexResult; static;
  end;

type
  TGpJsRegExpModifier = (gpJsRegExpCase, gpJsRegExpMultiline, gpJsRegExpDotAll);
  TGpJsRegExpModifiers = set of TGpJsRegExpModifier;

function GpJsIsKeyword(const AWord: string): Boolean;
function GpJsParseRegExpModifiers(const AHeader: string;
  out AEnable, ADisable: TGpJsRegExpModifiers): Boolean;
function GpJsValidRegExpGroupPrefixes(const APattern: string; const ASetMode: Boolean): Boolean;

implementation

uses
  System.Character,
  System.Classes,
  System.Generics.Collections,
  System.SysUtils,
  Gp.Unicode;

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

// 43.g: code-point-aware identifier classification (ECMAScript
// ID_Start/ID_Continue via Gp.Unicode, plus '$', '_', ZWNJ/ZWJ parts).
function DecodeCodePointAt(const S: string; const APos: Integer;
  out ACodePoint: Cardinal; out AUnits: Integer): Boolean;
begin
  ACodePoint := 0;
  AUnits := 0;
  Result := (APos >= 1) and (APos <= Length(S));
  if not Result then
    Exit;
  if TGpUnicode.IsHighSurrogate(S[APos]) and (APos < Length(S)) and
    TGpUnicode.IsLowSurrogate(S[APos + 1]) then
  begin
    ACodePoint := TGpUnicode.SurrogatePairToCodePoint(S[APos], S[APos + 1]);
    AUnits := 2;
  end
  else
  begin
    ACodePoint := Cardinal(Ord(S[APos]));
    AUnits := 1;
  end;
end;

function IsIDStartCP(const ACodePoint: Cardinal): Boolean; inline;
begin
  Result := (ACodePoint = Ord('$')) or (ACodePoint = Ord('_')) or
    TGpUnicode.IsIDStartCodePoint(ACodePoint);
end;

function IsIDPartCP(const ACodePoint: Cardinal): Boolean; inline;
begin
  Result := (ACodePoint = Ord('$')) or (ACodePoint = $200C) or
    (ACodePoint = $200D) or TGpUnicode.IsIDContinueCodePoint(ACodePoint);
end;

function AtIDPart(const S: string; const APos: Integer): Boolean;
var
  CP: Cardinal;
  Units: Integer;
begin
  Result := DecodeCodePointAt(S, APos, CP, Units) and IsIDPartCP(CP);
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

function IsLineTerminator(const C: Char): Boolean; inline;
begin
  Result := (C = #10) or (C = #13) or (C = #$2028) or (C = #$2029);
end;

function GpJsIsKeyword(const AWord: string): Boolean;
var
  K: string;
begin
  for K in Keywords do
    if K = AWord then
      Exit(True);
  Result := False;
end;

function GpJsParseRegExpModifiers(const AHeader: string;
  out AEnable, ADisable: TGpJsRegExpModifiers): Boolean;
begin
  AEnable := [];
  ADisable := [];
  var Disabling := False;
  for var C in AHeader do
  begin
    var Modifier: TGpJsRegExpModifier;
    case C of
      'i': Modifier := gpJsRegExpCase;
      'm': Modifier := gpJsRegExpMultiline;
      's': Modifier := gpJsRegExpDotAll;
      '-':
        begin
          if Disabling then
            Exit(False);
          Disabling := True;
          Continue;
        end;
    else
      Exit(False);
    end;
    if Modifier in (AEnable + ADisable) then
      Exit(False);
    if Disabling then
      Include(ADisable, Modifier)
    else
      Include(AEnable, Modifier);
  end;
  Result := (AEnable + ADisable) <> [];
end;

function GpJsValidRegExpGroupPrefixes(const APattern: string; const ASetMode: Boolean): Boolean;
begin
  if Pos('(?', APattern) = 0 then
    Exit(True);
  var ClassDepth := 0;
  var I := 1;
  while I <= Length(APattern) do
  begin
    case APattern[I] of
      '\': Inc(I);
      '[':
        if (ClassDepth = 0) or ASetMode then
          Inc(ClassDepth);
      ']':
        if ClassDepth > 0 then
          Dec(ClassDepth);
      '(':
        if (ClassDepth = 0) and (I < Length(APattern)) and (APattern[I + 1] = '?') then
        begin
          Inc(I, 2);
          if I > Length(APattern) then
            Exit(False);
          if not CharInSet(APattern[I], [':', '<', '=', '!']) then
          begin
            var Start := I;
            while (I <= Length(APattern)) and CharInSet(APattern[I], ['i', 'm', 's', '-']) do
              Inc(I);
            var Enable, Disable: TGpJsRegExpModifiers;
            if (I > Length(APattern)) or (APattern[I] <> ':') or
              not GpJsParseRegExpModifiers(Copy(APattern, Start, I - Start), Enable, Disable) then
              Exit(False);
          end;
        end;
    end;
    Inc(I);
  end;
  Result := True;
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
  Result.HasOctal := False;
  Result.HasEscape := False;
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
  CP, DigitCount, Base, Len4: Integer;
  Found: Boolean;
  // 43.e template substitution stack: saved brace depths per nesting level
  TplDepths: TList<Integer>;
  BraceDepth: Integer;
  // Brace-context stack: True = block / function body / class body (a / after
  // the closing } starts a regex literal), False = object literal (a / after
  // the closing } is division). Used to distinguish {} blocks from {} object
  // literals, both lexed with { ... }.
  FBraceStack: TList<Boolean>;
  FParenDepth: Integer;
  FWithHeads: TList<Integer>;
  FAfterWithHead: Boolean;
  // True when the next token begins a statement (used to classify { as block
  // vs object literal).
  FAtStatementStart: Boolean;
  // True when a class keyword was seen and its class-body { is pending.
  FPendingClassBody: Boolean;
  // Remembers whether the most recently closed } was a block/body, so
  // RegexAllowedHere can decide / after }.
  FLastCloseBraceBlock: Boolean;
  CurHasOctal: Boolean;
  CurHasEscape: Boolean; // current string literal saw a backslash escape
  HasFracOrExp: Boolean; // 44.a: current numeric literal saw '.' frac/exp (not a BigInt)
  LexErr: TGpJsLexResult; // captured error slot for nested ScanTemplateChunk
  Tok: TGpJsToken;

  function IsRadixDigit(const Ch: Char; const Radix: Integer): Boolean;
  begin
    Result := IsHexDigit(Ch) and (HexValue(Ch) < Radix);
  end;

  function ScanNumericDigits(const Radix: Integer;
    const AllowSeparators: Boolean = True): Integer;
  begin
    Result := 0;
    while (I <= Len) and IsRadixDigit(Source[I], Radix) do
    begin
      NumberText := NumberText + Source[I];
      if (Radix <> 10) and (NumberValue < 9007199254740992.0) then
        NumberValue := NumberValue * Radix + HexValue(Source[I]);
      Inc(Result);
      Inc(I);
      Inc(Column);
      // Leave a misplaced separator for the numeric literal's suffix check.
      if AllowSeparators and (I < Len) and (Source[I] = '_') and
        IsRadixDigit(Source[I + 1], Radix) then
      begin
        Inc(I);
        Inc(Column);
      end;
    end;
  end;

  function RegexAllowedHere: Boolean;
  var
    PT: TGpJsToken;
  begin
    Result := True;
    if Tokens.Count = 0 then
      Exit;
    PT := Tokens[Tokens.Count - 1];
    case PT.Kind of
      gpJsTokenIdentifier, gpJsTokenNumber, gpJsTokenString, gpJsTokenBigInt,
      gpJsTokenTemplateNoSub, gpJsTokenTemplateTail, gpJsTokenRegExp:
        Result := False;
      gpJsTokenKeyword:
        Result := PT.Text <> 'this';
      gpJsTokenPunctuator:
        if PT.Text = '}' then
          Result := FLastCloseBraceBlock
        else
          Result := (FAfterWithHead and (PT.Text = ')')) or not ((PT.Text = ')') or (PT.Text = ']') or
            (PT.Text = '++') or (PT.Text = '--'));
    end;
  end;

  // Scans one template chunk starting just after the opening '`' (first)
  // or the '}' that ended a substitution. Emits a Head/Middle token and
  // pushes a brace depth on '${', or a NoSub/Tail token on '`'.
  // Returns False with Result set to the lex error on failure.
  function ScanTemplateChunk(const ATokenStart, ATokenLine, ATokenColumn: Integer;
    const AFirst: Boolean): Boolean;
  var
    TSB: TStringBuilder;
    Ch: Char;
    Ch2: Char;
    UCP, UDigits: Integer;
    TokKind: TGpJsTokenKind;
  begin
    TSB := TStringBuilder.Create;
    try
      while True do
      begin
        if I > Len then
        begin
          LexErr := TGpJsLexResult.Err(MakeError(gpJsErrorUnterminatedString,
            'Unterminated template literal', ATokenStart, I, ATokenLine, ATokenColumn));
          Exit(False);
        end;
        Ch := Source[I];
        if Ch = '`' then
        begin
          Inc(I);
          Inc(Column);
          if AFirst then
            TokKind := gpJsTokenTemplateNoSub
          else
            TokKind := gpJsTokenTemplateTail;
          Tokens.Add(MakeToken(TokKind, Copy(Source, ATokenStart + 1, I - 1 - ATokenStart),
            TSB.ToString, 0, ATokenStart, I - 1, ATokenLine, ATokenColumn));
          Exit(True);
        end;
        if (Ch = '$') and (I < Len) and (Source[I + 1] = '{') then
        begin
          Inc(I, 2);
          Inc(Column, 2);
          if AFirst then
            TokKind := gpJsTokenTemplateHead
          else
            TokKind := gpJsTokenTemplateMiddle;
          Tokens.Add(MakeToken(TokKind, Copy(Source, ATokenStart + 1, I - 1 - ATokenStart),
            TSB.ToString, 0, ATokenStart, I - 1, ATokenLine, ATokenColumn));
          TplDepths.Add(BraceDepth);
          BraceDepth := 0;
          Exit(True);
        end;
        if Ch = '\' then
        begin
          Inc(I);
          Inc(Column);
          if I > Len then
          begin
            LexErr := TGpJsLexResult.Err(MakeError(gpJsErrorUnterminatedString,
              'Unterminated template literal', ATokenStart, I, ATokenLine, ATokenColumn));
            Exit(False);
          end;
          Ch2 := Source[I];
          case Ch2 of
            'b': TSB.Append(#8);
            'f': TSB.Append(#12);
            'n': TSB.Append(#10);
            'r': TSB.Append(#13);
            't': TSB.Append(#9);
            'v': TSB.Append(#11);
            '`': TSB.Append('`');
            '$': TSB.Append('$');
            '0':
              begin
                if (I < Len) and IsAsciiDigit(Source[I + 1]) then
                begin
                  LexErr := TGpJsLexResult.Err(MakeError(gpJsErrorInvalidEscape,
                    'Octal escapes are not allowed in template literals', ATokenStart, I, ATokenLine, ATokenColumn));
                  Exit(False);
                end;
                TSB.Append(#0);
              end;
            '1'..'9':
              begin
                LexErr := TGpJsLexResult.Err(MakeError(gpJsErrorInvalidEscape,
                  'Octal escapes are not allowed in template literals', ATokenStart, I, ATokenLine, ATokenColumn));
                Exit(False);
              end;
            'x':
              begin
                if (I + 2 > Len) or (not IsHexDigit(Source[I + 1])) or
                  (not IsHexDigit(Source[I + 2])) then
                begin
                  LexErr := TGpJsLexResult.Err(MakeError(gpJsErrorInvalidEscape,
                    'Invalid \x escape', ATokenStart, I, ATokenLine, ATokenColumn));
                  Exit(False);
                end;
                UCP := HexValue(Source[I + 1]) * 16 + HexValue(Source[I + 2]);
                TSB.Append(Char(UCP));
                Inc(I, 2);
                Inc(Column, 2);
              end;
            'u':
              begin
                if (I < Len) and (Source[I + 1] = '{') then
                begin
                  Inc(I, 2);
                  Inc(Column, 2);
                  UCP := 0;
                  UDigits := 0;
                  while (I <= Len) and IsHexDigit(Source[I]) do
                  begin
                    UCP := UCP * 16 + HexValue(Source[I]);
                    if UCP > $10FFFF then
                    begin
                      LexErr := TGpJsLexResult.Err(MakeError(gpJsErrorInvalidEscape,
                        'Unicode code point out of range', ATokenStart, I, ATokenLine, ATokenColumn));
                      Exit(False);
                    end;
                    Inc(UDigits);
                    Inc(I);
                    Inc(Column);
                  end;
                  if (UDigits = 0) or (I > Len) or (Source[I] <> '}') then
                  begin
                    LexErr := TGpJsLexResult.Err(MakeError(gpJsErrorInvalidEscape,
                      'Invalid \u{...} escape', ATokenStart, I, ATokenLine, ATokenColumn));
                    Exit(False);
                  end;
                  AppendCodePoint(TSB, UCP);
                  Inc(I);
                  Inc(Column);
                  Continue;
                end;
                if (I + 4 > Len) or (not IsHexDigit(Source[I + 1])) or
                  (not IsHexDigit(Source[I + 2])) or (not IsHexDigit(Source[I + 3])) or
                  (not IsHexDigit(Source[I + 4])) then
                begin
                  LexErr := TGpJsLexResult.Err(MakeError(gpJsErrorInvalidEscape,
                    'Invalid \u escape', ATokenStart, I, ATokenLine, ATokenColumn));
                  Exit(False);
                end;
                UCP := HexValue(Source[I + 1]) * 4096 + HexValue(Source[I + 2]) * 256 +
                  HexValue(Source[I + 3]) * 16 + HexValue(Source[I + 4]);
                TSB.Append(Char(UCP));
                Inc(I, 4);
                Inc(Column, 4);
              end;
          else
            begin
              if IsLineTerminator(Ch2) then
              begin
                // Line continuation: contributes nothing; CR/LF/CRLF are
                // a single terminator. Handled by the shared tail below
                // via the K sentinel.
                Inc(Line);
                Column := 0;
                if (Ch2 = #13) and (I < Len) and (Source[I + 1] = #10) then
                  Inc(I);
              end
              else
                TSB.Append(Ch2);
            end;
          end;
          Inc(I);
          Inc(Column);
          Continue;
        end;
        if Ch = #13 then
        begin
          TSB.Append(#10); // CR/CRLF normalize to LF in cooked templates
          Inc(I);
          if (I <= Len) and (Source[I] = #10) then
            Inc(I);
          Inc(Line);
          Column := 1;
          Continue;
        end;
        if (Ch = #10) or (Ch = #$2028) or (Ch = #$2029) then
        begin
          TSB.Append(#10);
          Inc(I);
          Inc(Line);
          Column := 1;
          Continue;
        end;
        TSB.Append(Ch);
        Inc(I);
        Inc(Column);
      end;
    finally
      TSB.Free;
    end;
  end;

begin
  Tokens := nil;
  SB := nil;
  TplDepths := nil;
  FBraceStack := nil;
  FParenDepth := 0;
  FWithHeads := nil;
  FAfterWithHead := False;
  BraceDepth := 0;
  FAtStatementStart := True;
  FPendingClassBody := False;
  FLastCloseBraceBlock := False;
  CurHasOctal := False;
  Len := Length(Source);
  Line := 1;
  Column := 1;
  try
    try
      Tokens := TList<TGpJsToken>.Create;
      TplDepths := TList<Integer>.Create;
      FBraceStack := TList<Boolean>.Create;
      I := 1;

      while I <= Len do
      begin
        C := Source[I];
        if IsJsWhitespaceChar(C) then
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

        // A hashbang is a single-line comment only at the start of source.
        if (I < Len) and (((C = '/') and (Source[I + 1] = '/')) or
          ((I = 1) and (C = '#') and (Source[I + 1] = '!'))) then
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

        // 43.e: inside a template substitution, track brace depth; a
        // '}' at depth 0 resumes template scanning.
        if TplDepths.Count > 0 then
        begin
          if (C = '}') and (BraceDepth = 0) then
          begin
            var SubEndStart := I - 1;
            var SubEndLine := Line;
            var SubEndCol := Column;
            Inc(I);
            Inc(Column);
            BraceDepth := TplDepths[TplDepths.Count - 1];
            TplDepths.Delete(TplDepths.Count - 1);
            if not ScanTemplateChunk(SubEndStart, SubEndLine, SubEndCol, False) then
            begin
              Result := LexErr;
              Exit;
            end;
            Continue;
          end;
          if C = '{' then
            Inc(BraceDepth)
          else if C = '}' then
            Dec(BraceDepth);
        end;

        Start := I - 1;
        TokenLine := Line;
        TokenColumn := Column;

        if C = '`' then
        begin
          Inc(I);
          Inc(Column);
          if not ScanTemplateChunk(Start, TokenLine, TokenColumn, True) then
          begin
            Result := LexErr;
            Exit;
          end;
          Continue;
        end;

        if (C = '/') and RegexAllowedHere() then
        begin
          var InClass := False;
          var SlashPos := 0;
          var RegexFound := False;
          Inc(I);
          Inc(Column);
          while I <= Len do
          begin
            if IsLineTerminator(Source[I]) then
              Break;
            if Source[I] = '\' then
            begin
              if (I < Len) and IsLineTerminator(Source[I + 1]) then
                Break;
              Inc(I, 2);
              Inc(Column, 2);
              Continue;
            end;
            if Source[I] = '[' then
              InClass := True
            else if Source[I] = ']' then
              InClass := False
            else if (Source[I] = '/') and (not InClass) then
            begin
              SlashPos := I;
              RegexFound := True;
              Break;
            end;
            Inc(I);
            Inc(Column);
          end;
          if not RegexFound then
          begin
            Result := TGpJsLexResult.Err(MakeError(gpJsErrorUnterminatedString,
              'Unterminated regex literal', Start, I, TokenLine, TokenColumn));
            Exit;
          end;
          Inc(I);
          Inc(Column);
          var FlagsStart := I;
          while (I <= Len) and IsAsciiLetter(Source[I]) do
          begin
            Inc(I);
            Inc(Column);
          end;
          Tokens.Add(MakeToken(gpJsTokenRegExp, Copy(Source, Start + 2, SlashPos - (Start + 2)),
            Copy(Source, FlagsStart, I - FlagsStart), 0, Start, I - 1, TokenLine, TokenColumn));
          Continue;
        end;

        var IsIdentStartHere := False;
        var StartCP: Cardinal := 0;
        var StartUnits := 0;
        if (C = '\') and (I < Len) and (Source[I + 1] = 'u') then
          IsIdentStartHere := True
        else if DecodeCodePointAt(Source, I, StartCP, StartUnits) then
          IsIdentStartHere := IsIDStartCP(StartCP);
        if IsIdentStartHere then
        begin
          Word := '';
          var Escaped := False;
          var IsFirst := True;
          var ValidCP: Boolean;
          while I <= Len do
          begin
            if (Source[I] = '\') and (I < Len) and (Source[I + 1] = 'u') then
            begin
              Escaped := True;
              var EscStart := I;
              Inc(I, 2);
              if (I <= Len) and (Source[I] = '{') then
              begin
                Inc(I);
                CP := 0;
                DigitCount := 0;
                while (I <= Len) and IsHexDigit(Source[I]) do
                begin
                  CP := CP * 16 + HexValue(Source[I]);
                  if CP > $10FFFF then
                  begin
                    Result := TGpJsLexResult.Err(MakeError(gpJsErrorInvalidEscape,
                      'Unicode code point out of range', Start, I, TokenLine, TokenColumn));
                    Exit;
                  end;
                  Inc(DigitCount);
                  Inc(I);
                end;
                if (DigitCount = 0) or (I > Len) or (Source[I] <> '}') then
                begin
                  Result := TGpJsLexResult.Err(MakeError(gpJsErrorInvalidEscape,
                    'Invalid \u{...} identifier escape', Start, I, TokenLine, TokenColumn));
                  Exit;
                end;
                Inc(I);
              end
              else
              begin
                if (I + 3 > Len) or (not IsHexDigit(Source[I])) or
                  (not IsHexDigit(Source[I + 1])) or (not IsHexDigit(Source[I + 2])) or
                  (not IsHexDigit(Source[I + 3])) then
                begin
                  Result := TGpJsLexResult.Err(MakeError(gpJsErrorInvalidEscape,
                    'Invalid \u identifier escape', Start, I, TokenLine, TokenColumn));
                  Exit;
                end;
                CP := HexValue(Source[I]) * 4096 + HexValue(Source[I + 1]) * 256 +
                  HexValue(Source[I + 2]) * 16 + HexValue(Source[I + 3]);
                Inc(I, 4);
                // Paired \uDC00-\uDFFF escape completes an astral character.
                if (CP >= $D800) and (CP <= $DBFF) and (I + 5 <= Len) and
                  (Source[I] = '\') and (Source[I + 1] = 'u') and
                  IsHexDigit(Source[I + 2]) and IsHexDigit(Source[I + 3]) and
                  IsHexDigit(Source[I + 4]) and IsHexDigit(Source[I + 5]) then
                begin
                  var CP2 := HexValue(Source[I + 2]) * 4096 + HexValue(Source[I + 3]) * 256 +
                    HexValue(Source[I + 4]) * 16 + HexValue(Source[I + 5]);
                  if (CP2 >= $DC00) and (CP2 <= $DFFF) then
                  begin
                    CP := Integer(TGpUnicode.SurrogatePairToCodePoint(Char(CP), Char(CP2)));
                    Inc(I, 6);
                  end;
                end;
              end;
              if IsFirst then
                ValidCP := IsIDStartCP(Cardinal(CP))
              else
                ValidCP := IsIDPartCP(Cardinal(CP));
              if not ValidCP then
              begin
                Result := TGpJsLexResult.Err(MakeError(gpJsErrorInvalidEscape,
                  'Invalid identifier escape', Start, I, TokenLine, TokenColumn));
                Exit;
              end;
              Word := Word + TGpUnicode.CodePointToString(Cardinal(CP));
              Inc(Column, I - EscStart);
              IsFirst := False;
              Continue;
            end;
            if not DecodeCodePointAt(Source, I, StartCP, StartUnits) then
              Break;
            if IsFirst then
              ValidCP := IsIDStartCP(StartCP)
            else
              ValidCP := IsIDPartCP(StartCP);
            if not ValidCP then
              Break;
            Word := Word + Copy(Source, I, StartUnits);
            Inc(I, StartUnits);
            Inc(Column, StartUnits);
            IsFirst := False;
          end;
           if (not Escaped) and GpJsIsKeyword(Word) then
            Tokens.Add(MakeToken(gpJsTokenKeyword, Word, '', 0, Start, I - 1, TokenLine, TokenColumn))
          else
          begin
            Tok := MakeToken(gpJsTokenIdentifier, Word, '', 0, Start, I - 1, TokenLine, TokenColumn);
            Tok.HasEscape := Escaped;
            Tokens.Add(Tok);
          end;
          // Track lexical statement position so { can be classified as a block
          // (regex allowed after its closing }) or an object literal.
          if Word = 'class' then
          begin
            FAtStatementStart := True;
            FPendingClassBody := True;
          end
          else if Word = 'if' then
            FAtStatementStart := True
          else if Word = 'else' then
            FAtStatementStart := True
          else if Word = 'for' then
            FAtStatementStart := True
          else if Word = 'while' then
            FAtStatementStart := True
          else if Word = 'do' then
            FAtStatementStart := True
          else if Word = 'switch' then
            FAtStatementStart := True
          else if Word = 'with' then
            FAtStatementStart := True
          else if Word = 'try' then
            FAtStatementStart := True
          else if Word = 'catch' then
            FAtStatementStart := True
          else if Word = 'finally' then
            FAtStatementStart := True
          else
            FAtStatementStart := False;
          Continue;
        end;

        if IsAsciiDigit(C) or ((C = '.') and (I < Len) and IsAsciiDigit(Source[I + 1])) then
        begin
          NumberText := '';
          Base := 10;
          HasFracOrExp := False;

          if C = '.' then
          begin
            HasFracOrExp := True;
            NumberText := '.';
            Inc(I);
            Inc(Column);
            ScanNumericDigits(10);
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
            DigitCount := ScanNumericDigits(Base);
            if DigitCount = 0 then
            begin
              Result := TGpJsLexResult.Err(MakeError(gpJsErrorInvalidNumber,
                'Expected digit after numeric base prefix', Start, I, TokenLine, TokenColumn));
              Exit;
            end;
            // 44.a: BigInt suffix on a base-prefixed integer literal.
            if (I <= Len) and (Source[I] = 'n') then
            begin
              Inc(I);
              Inc(Column);
              if (I <= Len) and AtIDPart(Source, I) then
              begin
                Result := TGpJsLexResult.Err(MakeError(gpJsErrorInvalidNumber,
                  'Invalid character in numeric literal', Start, I, TokenLine, TokenColumn));
                Exit;
              end;
              Tokens.Add(MakeToken(gpJsTokenBigInt, NumberText, '',
                0, Start, I - 1, TokenLine, TokenColumn));
              Continue;
            end;
            if (I <= Len) and AtIDPart(Source, I) then
            begin
              Result := TGpJsLexResult.Err(MakeError(gpJsErrorInvalidNumber,
                'Invalid character in numeric literal', Start, I, TokenLine, TokenColumn));
              Exit;
            end;
            if NumberValue >= 9007199254740992.0 then
            begin
              var IntegerValue: TGpJsValue;
              if not TGpJsValue.TryMakeBigInt(NumberText, IntegerValue) then
              begin
                Result := TGpJsLexResult.Err(MakeError(gpJsErrorInvalidNumber,
                  'Invalid radix literal', Start, I, TokenLine, TokenColumn));
                Exit;
              end;
              NumberValue := IntegerValue.BigIntToNumber;
            end;
            Tokens.Add(MakeToken(gpJsTokenNumber, Copy(Source, Start + 1, I - Start - 1), '',
              NumberValue, Start, I - 1, TokenLine, TokenColumn));
            Continue;
          end
          else
          begin
            ScanNumericDigits(10, C <> '0');
            if (I <= Len) and (Source[I] = '.') then
            begin
              HasFracOrExp := True;
              NumberText := NumberText + '.';
              Inc(I);
              Inc(Column);
              ScanNumericDigits(10);
            end;
          end;

          if (I <= Len) and ((Source[I] = 'e') or (Source[I] = 'E')) then
          begin
            HasFracOrExp := True;
            NumberText := NumberText + Source[I];
            Inc(I);
            Inc(Column);
            if (I <= Len) and ((Source[I] = '+') or (Source[I] = '-')) then
            begin
              NumberText := NumberText + Source[I];
              Inc(I);
              Inc(Column);
            end;
            DigitCount := ScanNumericDigits(10);
            if DigitCount = 0 then
            begin
              Result := TGpJsLexResult.Err(MakeError(gpJsErrorInvalidNumber,
                'Expected digit in exponent', Start, I, TokenLine, TokenColumn));
              Exit;
            end;
          end;

          // 44.a: BigInt suffix on a plain decimal integer literal
          // (no fraction/exponent; leading zero allowed only for 0n).
          if (not HasFracOrExp) and (I <= Len) and (Source[I] = 'n') then
          begin
            if (Length(NumberText) > 1) and (NumberText[1] = '0') then
            begin
              Result := TGpJsLexResult.Err(MakeError(gpJsErrorInvalidNumber,
                'Leading zero is not allowed in a BigInt literal', Start, I, TokenLine, TokenColumn));
              Exit;
            end;
            Inc(I);
            Inc(Column);
            if (I <= Len) and AtIDPart(Source, I) then
            begin
              Result := TGpJsLexResult.Err(MakeError(gpJsErrorInvalidNumber,
                'Invalid character in numeric literal', Start, I, TokenLine, TokenColumn));
              Exit;
            end;
            Tokens.Add(MakeToken(gpJsTokenBigInt, NumberText, '',
              0, Start, I - 1, TokenLine, TokenColumn));
            Continue;
          end;

          if (I <= Len) and AtIDPart(Source, I) then
          begin
            Result := TGpJsLexResult.Err(MakeError(gpJsErrorInvalidNumber,
              'Invalid character in numeric literal', Start, I, TokenLine, TokenColumn));
            Exit;
          end;

          if not GpJsParseDecimal(NumberText, NumberValue) then
          begin
            Result := TGpJsLexResult.Err(MakeError(gpJsErrorInvalidNumber,
              'Invalid numeric literal', Start, I, TokenLine, TokenColumn));
            Exit;
          end;
          Tok := MakeToken(gpJsTokenNumber, Copy(Source, Start + 1, I - Start - 1), '',
            NumberValue, Start, I - 1, TokenLine, TokenColumn);
          // Legacy octal/NonOctal decimal: leading 0 followed by a digit.
          Tok.HasOctal := (Length(NumberText) >= 2) and (NumberText[1] = '0') and
            IsAsciiDigit(NumberText[2]);
          Tokens.Add(Tok);
          Continue;
        end;

        if (C = '''') or (C = '"') then
        begin
          Q := C;
          Inc(I);
          Inc(Column);
          SB := TStringBuilder.Create;
          Found := False;
          CurHasOctal := False;
          CurHasEscape := False;
          try
            while I <= Len do
            begin
              C := Source[I];
              if C = Q then
              begin
                Inc(I);
                Inc(Column);
                Tok := MakeToken(gpJsTokenString, Copy(Source, Start + 1, I - Start - 1),
                  SB.ToString, 0, Start, I - 1, TokenLine, TokenColumn);
                Tok.HasOctal := CurHasOctal;
                Tok.HasEscape := CurHasEscape;
                Tokens.Add(Tok);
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
                CurHasEscape := True;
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
                    CurHasOctal := True;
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

        // Brace/statement tracking: distinguish block/function/class-body {
        // (regex allowed after the matching }) from object-literal { (division
        // after the matching }). Also track statement position for { } ( ).
        if C = '{' then
        begin
          if FPendingClassBody then
          begin
            FPendingClassBody := False;
            FBraceStack.Add(True); // class body: regex allowed after close
          end
          else if FAtStatementStart then
            FBraceStack.Add(True) // block statement
          else
            FBraceStack.Add(False); // object literal
          FAtStatementStart := False;
          Tokens.Add(MakeToken(gpJsTokenPunctuator, C, '', 0, Start, I, TokenLine, TokenColumn));
          Inc(I);
          Inc(Column);
          Continue;
        end;
        if C = '}' then
        begin
          if FBraceStack.Count > 0 then
          begin
            FLastCloseBraceBlock := FBraceStack[FBraceStack.Count - 1];
            FBraceStack.Delete(FBraceStack.Count - 1);
            if FLastCloseBraceBlock then
              FAtStatementStart := True
            else
              FAtStatementStart := False;
          end
          else
            FLastCloseBraceBlock := False;
          Tokens.Add(MakeToken(gpJsTokenPunctuator, C, '', 0, Start, I, TokenLine, TokenColumn));
          Inc(I);
          Inc(Column);
          Continue;
        end;
        if C = '(' then
        begin
          FAtStatementStart := False;
          Inc(FParenDepth);
          if (Tokens.Count > 0) and
            (Tokens.Last.Kind = gpJsTokenKeyword) and (Tokens.Last.Text = 'with') and
            ((Tokens.Count < 2) or ((Tokens[Tokens.Count - 2].Text <> '.') and
             (Tokens[Tokens.Count - 2].Text <> '?.'))) then
          begin
            if FWithHeads = nil then
              FWithHeads := TList<Integer>.Create;
            FWithHeads.Add(FParenDepth);
          end;
          Tokens.Add(MakeToken(gpJsTokenPunctuator, C, '', 0, Start, I, TokenLine, TokenColumn));
          Inc(I);
          Inc(Column);
          Continue;
        end;
        if C = ')' then
        begin
          FAtStatementStart := True;
          FAfterWithHead := (FWithHeads <> nil) and (FWithHeads.Count > 0) and
            (FWithHeads.Last = FParenDepth);
          if FAfterWithHead then
            FWithHeads.Delete(FWithHeads.Count - 1);
          if FParenDepth > 0 then
            Dec(FParenDepth);
          Tokens.Add(MakeToken(gpJsTokenPunctuator, C, '', 0, Start, I, TokenLine, TokenColumn));
          Inc(I);
          Inc(Column);
          Continue;
        end;
        if C = ';' then
        begin
          FAtStatementStart := True;
          FPendingClassBody := False;
          Tokens.Add(MakeToken(gpJsTokenPunctuator, C, '', 0, Start, I, TokenLine, TokenColumn));
          Inc(I);
          Inc(Column);
          Continue;
        end;
        case C of
          '[', ']', ',', '<', '>', '+', '-', '*', '%', '&', '|', '^', '!',
          '~', '?', ':', '=', '.', '/', '#':
            begin
              Tokens.Add(MakeToken(gpJsTokenPunctuator, C, '', 0, Start, I, TokenLine, TokenColumn));
              Inc(I);
              Inc(Column);
              Continue;
            end;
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
    TplDepths.Free;
    FBraceStack.Free;
    FWithHeads.Free;
  end;
end;

end.
