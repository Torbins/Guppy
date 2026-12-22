{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

unit Gp.Html.Tokenizer;

{$ALIGN 8}
{$MINENUMSIZE 4}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

interface

uses
  System.SysUtils, System.Types, Gp.Html.Entities, Gp.Collections;

type
  TGpHtmlTokenKind = (gpHtmlText, gpHtmlStartTag, gpHtmlEndTag, gpHtmlComment, gpHtmlDoctype, gpHtmlCData, gpHtmlProcessingInstruction, gpHtmlError, gpHtmlEOF);

  TGpHtmlAttribute = record
    Name: string;
    Value: string;
    HasValue: Boolean;
    NamespaceURI: string;
    Prefix: string;
    LocalName: string;
    class operator Initialize(out Dest: TGpHtmlAttribute);
    class operator Finalize(var Dest: TGpHtmlAttribute);
    class operator Assign(var Dest: TGpHtmlAttribute; const [ref] Src: TGpHtmlAttribute);
  end;

  TGpHtmlToken = record
    Kind: TGpHtmlTokenKind;
    Name: string;
    Data: string;
    Attributes: TArray<TGpHtmlAttribute>;
    SelfClosing: Boolean;
    Source: string;
    PublicId: string;      // gpHtmlDoctype: PUBLIC identifier
    SystemId: string;      // gpHtmlDoctype: SYSTEM identifier
    HasPublicId: Boolean;  // gpHtmlDoctype: PUBLIC identifier was present
    HasSystemId: Boolean;  // gpHtmlDoctype: SYSTEM identifier was present
    ForceQuirks: Boolean;  // gpHtmlDoctype: force-quirks flag
    class operator Initialize(out Dest: TGpHtmlToken);
    class operator Finalize(var Dest: TGpHtmlToken);
    class operator Assign(var Dest: TGpHtmlToken; const [ref] Src: TGpHtmlToken);
    class function Text(const AText: string): TGpHtmlToken; static; inline;
    class function StartTag(const AName: string; const AAttributes: TArray<TGpHtmlAttribute>; const ASelfClosing: Boolean): TGpHtmlToken; static; inline;
    class function EndTag(const AName: string): TGpHtmlToken; static; inline;
  end;

  { Tokenizer content model states (HTML5); switchable. }
  TGpHtmlTokenizerState = (
    gpHtmlStateData, gpHtmlStateRcdata, gpHtmlStateRawText, gpHtmlStateScriptData,
    gpHtmlStatePlaintext, gpHtmlStateCDataSection
  );

  { Non-fatal parse error (PLAN 21.d). Offset is 1-based into the normalized
    input (CRLF/CR already folded to LF); Line/Column are 1-based. }
  TGpHtmlParseError = record
    Code: string;
    Offset: Integer;
    Line: Integer;
    Column: Integer;
  end;

  TGpHtmlTokenizer = record
  private
    FSource: string;   { buffered input not yet emitted as tokens }
    FState: TGpHtmlTokenizerState;
    FAppropriateEndTag: string;
    FErrors: TArray<TGpHtmlParseError>;
    FForeignDepth: Integer;   { svg/math nesting for buffered Data input }
    FScriptingEnabled: Boolean; { scripting on: <noscript> is RAWTEXT }
    FBaseOffset: Integer;     { normalized chars emitted before FSource }
    FBaseLine: Integer;       { 1-based line of the first buffered char }
    FBaseColumn: Integer;     { 1-based column of the first buffered char }
    FEofSeen: Boolean;
    procedure AppendErrorsAdjusted(const AErrors: TArray<TGpHtmlParseError>);
    procedure AdvanceBase(const ARawPrefix: string);
    function ExtractDataPartial: TArray<TGpHtmlToken>;
    { RCDATA/RAWTEXT/script-data/CDATA-section: emits through the matching
      end tag (or ]]>), then switches the remainder to the Data state. }
    function ExtractContentPartial: TArray<TGpHtmlToken>;
  public
    class operator Initialize(out Dest: TGpHtmlTokenizer);
    class function Tokenize(const ASource: string): TArray<TGpHtmlToken>; static;
    { Same as Tokenize but also returns the non-fatal parse errors. }
    class function TokenizeWithErrors(const ASource: string; out AErrors: TArray<TGpHtmlParseError>): TArray<TGpHtmlToken>; static;
    { Chunk-safe input + explicit content-model selection (PLAN 21.b).
      Feed returns every token completed by the chunk so far: a token is
      emitted only once no later chunk can change it, so a trailing text
      run or partial tag/comment/doctype is held in the buffer. EOF flushes
      the held remainder plus the EOF token. Concatenating all Feed results
      and the EOF result yields exactly Tokenize of the whole input for
      the current state. Feed after EOF returns nil; call Reset to reuse.
      Errors accumulates across Feed/EOF with global positions. }
    procedure Reset;
    procedure SetScriptingEnabled(const AValue: Boolean);
    procedure SetState(const AState: TGpHtmlTokenizerState);
    procedure SetAppropriateEndTag(const ATagName: string);
    function Feed(const AChunk: string): TArray<TGpHtmlToken>;
    function EOF: TArray<TGpHtmlToken>;
    property State: TGpHtmlTokenizerState read FState;
    property AppropriateEndTag: string read FAppropriateEndTag;
    property Errors: TArray<TGpHtmlParseError> read FErrors;
    property ScriptingEnabled: Boolean read FScriptingEnabled write SetScriptingEnabled;
  end;

implementation

function IsSpace(C: Char): Boolean; inline;
begin
  Result := (C = ' ') or (C = #9) or (C = #10) or (C = #13) or (C = #12);
end;

function IsNameStart(C: Char): Boolean; inline;
begin
  Result := ((C >= 'A') and (C <= 'Z')) or ((C >= 'a') and (C <= 'z')) or (C = '_') or (C = ':') or (Ord(C) >= $80);
end;

function IsNameChar(C: Char): Boolean; inline;
begin
  Result := IsNameStart(C) or ((C >= '0') and (C <= '9')) or (C = '-') or (C = '.');
end;

class operator TGpHtmlAttribute.Initialize(out Dest: TGpHtmlAttribute);
begin
  Dest.Name := '';
  Dest.Value := '';
  Dest.HasValue := False;
  Dest.NamespaceURI := '';
  Dest.Prefix := '';
  Dest.LocalName := '';
end;

class operator TGpHtmlAttribute.Finalize(var Dest: TGpHtmlAttribute);
begin
end;

class operator TGpHtmlAttribute.Assign(var Dest: TGpHtmlAttribute; const [ref] Src: TGpHtmlAttribute);
begin
  Dest.Name := Src.Name;
  Dest.Value := Src.Value;
  Dest.HasValue := Src.HasValue;
  Dest.NamespaceURI := Src.NamespaceURI;
  Dest.Prefix := Src.Prefix;
  Dest.LocalName := Src.LocalName;
end;

class operator TGpHtmlToken.Initialize(out Dest: TGpHtmlToken);
begin
  Dest.Kind := gpHtmlText;
  Dest.Name := '';
  Dest.Data := '';
  Dest.Attributes := nil;
  Dest.SelfClosing := False;
  Dest.Source := '';
  Dest.PublicId := '';
  Dest.SystemId := '';
  Dest.HasPublicId := False;
  Dest.HasSystemId := False;
  Dest.ForceQuirks := False;
end;

class operator TGpHtmlToken.Finalize(var Dest: TGpHtmlToken);
begin
end;

class operator TGpHtmlToken.Assign(var Dest: TGpHtmlToken; const [ref] Src: TGpHtmlToken);
begin
  Dest.Kind := Src.Kind;
  Dest.Name := Src.Name;
  Dest.Data := Src.Data;
  Dest.Attributes := Src.Attributes;
  Dest.SelfClosing := Src.SelfClosing;
  Dest.Source := Src.Source;
  Dest.PublicId := Src.PublicId;
  Dest.SystemId := Src.SystemId;
  Dest.HasPublicId := Src.HasPublicId;
  Dest.HasSystemId := Src.HasSystemId;
  Dest.ForceQuirks := Src.ForceQuirks;
end;

class function TGpHtmlToken.Text(const AText: string): TGpHtmlToken;
begin
  Result.Kind := gpHtmlText;
  Result.Data := AText;
end;

class function TGpHtmlToken.StartTag(const AName: string; const AAttributes: TArray<TGpHtmlAttribute>; const ASelfClosing: Boolean): TGpHtmlToken;
begin
  Result.Kind := gpHtmlStartTag;
  Result.Name := AName;
  Result.Attributes := AAttributes;
  Result.SelfClosing := ASelfClosing;
end;

class function TGpHtmlToken.EndTag(const AName: string): TGpHtmlToken;
begin
  Result.Kind := gpHtmlEndTag;
  Result.Name := AName;
end;

function NewToken: TGpHtmlToken;
begin
  Result.Kind := gpHtmlText;
  Result.Name := '';
  Result.Data := '';
  Result.Attributes := nil;
  Result.SelfClosing := False;
  Result.Source := '';
  Result.PublicId := '';
  Result.SystemId := '';
  Result.HasPublicId := False;
  Result.HasSystemId := False;
  Result.ForceQuirks := False;
end;

function StartsWith(const S: string; const Prefix: string; Pos: Integer): Boolean; inline;
var
  Span: TGpStringSpan;
  PrefixLen: Integer;
begin
  PrefixLen := Length(Prefix);
  if (Pos < 1) or (Pos + PrefixLen - 1 > Length(S)) then
    Exit(False);
  Span := TGpStringSpan.Create(S, Pos - 1, PrefixLen);
  Result := Span.EqualsText(Prefix);
end;

class operator TGpHtmlTokenizer.Initialize(out Dest: TGpHtmlTokenizer);
begin
  Dest.FSource := '';
  Dest.FState := gpHtmlStateData;
  Dest.FAppropriateEndTag := '';
  Dest.FErrors := nil;
  Dest.FForeignDepth := 0;
  Dest.FScriptingEnabled := False;
  Dest.FBaseOffset := 0;
  Dest.FBaseLine := 1;
  Dest.FBaseColumn := 1;
  Dest.FEofSeen := False;
end;

function NormalizeNewlines(const S: string): string; inline;
begin
  // WHATWG input stream preprocessing: CRLF and CR become LF.
  Result := StringReplace(S, #13#10, #10, [rfReplaceAll]);
  Result := StringReplace(Result, #13, #10, [rfReplaceAll]);
end;

function ReplaceNullChars(const S: string): string; inline;
begin
  Result := StringReplace(S, #0, GpHtmlReplacementChar, [rfReplaceAll]);
end;

{ WHATWG input-stream / character-reference error classifications. }
function HtmlIsNoncharacterCp(Cp: Cardinal): Boolean; inline;
begin
  Result := ((Cp >= $FDD0) and (Cp <= $FDEF)) or ((Cp and $FFFE) = $FFFE);
end;

function HtmlIsInputControlCp(Cp: Cardinal): Boolean; inline;
begin
  { Control other than ASCII whitespace and U+0000 (states report NULL). }
  Result := (Cp <> 0) and ((Cp <= $1F) or ((Cp >= $7F) and (Cp <= $9F))) and
    (Cp <> $09) and (Cp <> $0A) and (Cp <> $0C) and (Cp <> $0D);
end;

function MakeParseErrorFor(const S: string; const ACode: string; AOffset: Integer): TGpHtmlParseError;
var
  I, Line, Col: Integer;
begin
  Result := Default(TGpHtmlParseError);
  if AOffset < 1 then
    AOffset := 1;
  if AOffset > Length(S) + 1 then
    AOffset := Length(S) + 1;
  Line := 1;
  Col := 1;
  for I := 1 to AOffset - 1 do
    if S[I] = #10 then
    begin
      Inc(Line);
      Col := 1;
    end
    else
      Inc(Col);
  Result.Code := ACode;
  Result.Offset := AOffset;
  Result.Line := Line;
  Result.Column := Col;
end;

procedure AddParseErrorTo(var AErrors: TArray<TGpHtmlParseError>; const S: string;
  const ACode: string; AOffset: Integer);
begin
  SetLength(AErrors, Length(AErrors) + 1);
  AErrors[High(AErrors)] := MakeParseErrorFor(S, ACode, AOffset);
end;

{ Input-stream errors (and, for the content-model states, NUL) over
  S[AFrom..ATo], surrogate-pair aware, in position order. CDATA passes
  AReportNull=False: the CDATA section state emits NULL as-is. }
procedure ScanContentErrors(const S: string; AFrom, ATo: Integer; AReportNull: Boolean;
  var AErrors: TArray<TGpHtmlParseError>);
var
  P: Integer;
  C: Char;
  Cp: Cardinal;
begin
  P := AFrom;
  while P <= ATo do
  begin
    C := S[P];
    if AReportNull and (C = #0) then
      AddParseErrorTo(AErrors, S, 'unexpected-null-character', P)
    else if (Ord(C) >= $D800) and (Ord(C) <= $DBFF) then
    begin
      if (P < ATo) and (Ord(S[P + 1]) >= $DC00) and (Ord(S[P + 1]) <= $DFFF) then
      begin
        Cp := $10000 + ((Cardinal(Ord(C) - $D800) shl 10) + Cardinal(Ord(S[P + 1]) - $DC00));
        if HtmlIsNoncharacterCp(Cp) then
          AddParseErrorTo(AErrors, S, 'noncharacter-in-input-stream', P);
        Inc(P, 2);
        Continue;
      end;
      AddParseErrorTo(AErrors, S, 'surrogate-in-input-stream', P);
    end
    else if (Ord(C) >= $DC00) and (Ord(C) <= $DFFF) then
      AddParseErrorTo(AErrors, S, 'surrogate-in-input-stream', P)
    else
    begin
      Cp := Cardinal(Ord(C));
      if HtmlIsNoncharacterCp(Cp) then
        AddParseErrorTo(AErrors, S, 'noncharacter-in-input-stream', P)
      else if HtmlIsInputControlCp(Cp) then
        AddParseErrorTo(AErrors, S, 'control-character-in-input-stream', P);
    end;
    Inc(P);
  end;
end;

{ Stable merge of two offset-sorted error lists; AFirst wins ties (the
  input was checked before the state processed the character). }
function MergeParseErrors(const AFirst, ASecond: TArray<TGpHtmlParseError>): TArray<TGpHtmlParseError>;
var
  I, J, N: Integer;
begin
  SetLength(Result, Length(AFirst) + Length(ASecond));
  I := 0;
  J := 0;
  N := 0;
  while (I < Length(AFirst)) or (J < Length(ASecond)) do
  begin
    if (J >= Length(ASecond)) or ((I < Length(AFirst)) and (AFirst[I].Offset <= ASecond[J].Offset)) then
    begin
      Result[N] := AFirst[I];
      Inc(I);
    end
    else
    begin
      Result[N] := ASecond[J];
      Inc(J);
    end;
    Inc(N);
  end;
  SetLength(Result, N);
end;


procedure AddToken(var Tokens: TArray<TGpHtmlToken>; const Token: TGpHtmlToken);
begin
  SetLength(Tokens, Length(Tokens) + 1);
  Tokens[High(Tokens)] := Token;
end;

procedure AddAttribute(var Attributes: TArray<TGpHtmlAttribute>; const Name, Value: string; const HasValue: Boolean);
var
  LName: string;
begin
  LName := LowerCase(Name);
  for var Existing in Attributes do
    if Existing.Name = LName then
      Exit;   // duplicate attribute: first wins
  SetLength(Attributes, Length(Attributes) + 1);
  Attributes[High(Attributes)].Name := LName;
  Attributes[High(Attributes)].Value := Value;
  Attributes[High(Attributes)].HasValue := HasValue;
  Attributes[High(Attributes)].NamespaceURI := '';
  Attributes[High(Attributes)].Prefix := '';
  Attributes[High(Attributes)].LocalName := LName;
end;

procedure AddText(var Tokens: TArray<TGpHtmlToken>; const S: string; StartPos, EndPos: Integer);
begin
  if EndPos > StartPos then
    AddToken(Tokens, TGpHtmlToken.Text(TGpHtmlEntities.DecodeText(Copy(S, StartPos, EndPos - StartPos))));
end;

function IsRcdataName(const AName: string): Boolean;
begin
  Result := SameText(AName, 'title') or SameText(AName, 'textarea');
end;

function IsRawTextName(const AName: string): Boolean;
begin
  Result := SameText(AName, 'style') or SameText(AName, 'xmp') or SameText(AName, 'iframe') or
    SameText(AName, 'noembed') or SameText(AName, 'noframes');
end;

{ Index of '<' of `</ATagName` (case-insens, boundary), or L+1. }
function FindClosingTag(const S: string; const AStart, L: Integer; const ATagName: string): Integer;
var
  P, Q, TL: Integer;
begin
  TL := Length(ATagName);
  P := AStart;
  while P <= L do
  begin
    if (S[P] = '<') and (P + 1 <= L) and (S[P + 1] = '/') and (P + 1 + TL <= L) and
      SameText(Copy(S, P + 2, TL), ATagName) then
    begin
      Q := P + 2 + TL;
      if (Q <= L) and ((S[Q] = '>') or (S[Q] = '/') or IsSpace(S[Q])) then
        Exit(P);
    end;
    Inc(P);
  end;
  Result := L + 1;
end;

{ Index of the '>' that closes the tag starting at AStart ('<'), following
  the WHATWG tag states so a '>' inside a quoted attribute value does not
  end the tag. ANameLen is the length of the end-tag name already matched
  at AStart+2. Returns 0 when the input ends before the tag closes. }
function FindTagEnd(const S: string; const AStart, ANameLen, L: Integer): Integer;
type
  TTagScanState = (
    tsBeforeAttrName, tsAttrName, tsAfterAttrName, tsBeforeAttrValue,
    tsAttrValueDouble, tsAttrValueSingle, tsAttrValueUnquoted,
    tsAfterAttrValueQuoted, tsSelfClosingStartTag);
var
  P: Integer;
  State: TTagScanState;
  C: Char;
  Reconsume: Boolean;
begin
  Result := 0;
  State := tsBeforeAttrName;
  P := AStart + 2 + ANameLen;
  while P <= L do
  begin
    C := S[P];
    Reconsume := False;
    case State of
      tsBeforeAttrName:
        if IsSpace(C) then
          // skip
        else if C = '/' then
          State := tsSelfClosingStartTag
        else if C = '>' then
          Exit(P)
        else
          State := tsAttrName;
      tsAttrName:
        if IsSpace(C) then
          State := tsAfterAttrName
        else if C = '/' then
          State := tsSelfClosingStartTag
        else if C = '>' then
          Exit(P)
        else if C = '=' then
          State := tsBeforeAttrValue;
      tsAfterAttrName:
        if IsSpace(C) then
          // skip
        else if C = '/' then
          State := tsSelfClosingStartTag
        else if C = '=' then
          State := tsBeforeAttrValue
        else if C = '>' then
          Exit(P)
        else
          State := tsAttrName;
      tsBeforeAttrValue:
        if IsSpace(C) then
          // skip
        else if C = '"' then
          State := tsAttrValueDouble
        else if C = '''' then
          State := tsAttrValueSingle
        else if C = '>' then
          Exit(P)
        else
          State := tsAttrValueUnquoted;
      tsAttrValueDouble:
        if C = '"' then
          State := tsAfterAttrValueQuoted;
      tsAttrValueSingle:
        if C = '''' then
          State := tsAfterAttrValueQuoted;
      tsAttrValueUnquoted:
        if IsSpace(C) then
          State := tsBeforeAttrName
        else if C = '>' then
          Exit(P);
      tsAfterAttrValueQuoted:
        if IsSpace(C) then
          State := tsBeforeAttrName
        else if C = '/' then
          State := tsSelfClosingStartTag
        else if C = '>' then
          Exit(P)
        else
        begin
          State := tsBeforeAttrName;
          Reconsume := True;
        end;
      tsSelfClosingStartTag:
        if C = '>' then
          Exit(P)
        else
        begin
          State := tsBeforeAttrName;
          Reconsume := True;
        end;
    end;
    if not Reconsume then
      Inc(P);
  end;
end;

// WHATWG script data: find `</script` closing tag honoring script data
// escaped (`<!--` ... `-->`) and script data double escaped (`<script` ...
// `</script>`) states. Returns index of '<' of the appropriate end tag, or L+1.
// Content itself is emitted verbatim; only the end is located.
function FindScriptEndCore(const S: string; const AStart, L: Integer; const ATagName: string;
  out AEofEscaped: Boolean): Integer;
type
  TScriptState = (
    ssData, ssLt, ssEndTagOpen, ssEscStart, ssEscStartDash, ssEscaped,
    ssEscDash, ssEscDashDash, ssEscLt, ssEscEndTagOpen,
    ssDoubleEscStart, ssDoubleEscaped, ssDoubleEscDash, ssDoubleEscDashDash,
    ssDoubleEscLt, ssDoubleEscEnd);
var
  P: Integer;
  State: TScriptState;
  Temp: string;
  C: Char;
  Reconsume: Boolean;

  function IsAlpha(Ch: Char): Boolean; inline;
  begin
    Result := ((Ch >= 'A') and (Ch <= 'Z')) or ((Ch >= 'a') and (Ch <= 'z'));
  end;

  function IsAlnum(Ch: Char): Boolean; inline;
  begin
    Result := IsAlpha(Ch) or ((Ch >= '0') and (Ch <= '9'));
  end;

  function IsDelim(Pos: Integer): Boolean;
  begin
    // A name ending exactly at EOF is not an appropriate end tag: the
    // `</script` sequence is then ordinary script text (WHATWG EOF rule).
    Result := (Pos <= L) and (IsSpace(S[Pos]) or (S[Pos] = '/') or (S[Pos] = '>'));
  end;

  function ScriptEndAt(APos: Integer): Boolean;
  var
    NameLen: Integer;
  begin
    // S[APos]='<', S[APos+1]='/', appropriate tag, appropriate-end-tag delim
    NameLen := Length(ATagName);
    Result := (ATagName <> '') and (APos + 1 <= L) and (S[APos + 1] = '/') and
      (APos + 1 + NameLen <= L) and SameText(Copy(S, APos + 2, NameLen), ATagName) and
      IsDelim(APos + 2 + NameLen);
  end;

begin
  AEofEscaped := False;
  P := AStart;
  State := ssData;
  Temp := '';
  while P <= L do
  begin
    C := S[P];
    Reconsume := False;
    case State of
      ssData:
        if C = '<' then
        begin
          if ScriptEndAt(P) then
            Exit(P);
          State := ssLt;
        end;
      ssLt:
        if C = '!' then
          State := ssEscStart
        else if C = '/' then
          State := ssEndTagOpen
        else if C = '<' then
        begin
          // reconsume '<' in script data state
          if ScriptEndAt(P) then Exit(P);
          State := ssData;
          Reconsume := True;
        end
        else
          State := ssData;
      ssEndTagOpen:
        // appropriate end tag `</script>` checked at '<'; anything else -> data
        State := ssData;
      ssEscStart:
        if C = '-' then
          State := ssEscStartDash
        else
        begin
          State := ssData;
          Reconsume := True;   // reconsume in script data state
        end;
      ssEscStartDash:
        if C = '-' then
          State := ssEscDashDash
        else
        begin
          State := ssData;
          Reconsume := True;
        end;
      ssEscaped:
        if C = '-' then
          State := ssEscDash
        else if C = '<' then
        begin
          if ScriptEndAt(P) then Exit(P);
          State := ssEscLt;
        end;
      ssEscDash:
        if C = '-' then
          State := ssEscDashDash
        else if C = '<' then
        begin
          if ScriptEndAt(P) then Exit(P);
          State := ssEscLt;
        end
        else
          State := ssEscaped;
      ssEscDashDash:
        if C = '-' then
          // stay in ssEscDashDash
        else if C = '<' then
        begin
          if ScriptEndAt(P) then Exit(P);
          State := ssEscLt;
        end
        else if C = '>' then
          State := ssData
        else
          State := ssEscaped;
      ssEscLt:
        if C = '/' then
          State := ssEscEndTagOpen
        else if IsAlpha(C) then
        begin
          Temp := '';
          State := ssDoubleEscStart;
          Reconsume := True;   // reprocess letter in ssDoubleEscStart
        end
        else
        begin
          State := ssEscaped;
          Reconsume := True;   // reconsume in ssEscaped
        end;
      ssEscEndTagOpen:
        // appropriate end tag `</script>` in escaped checked at '<'; else escaped
        State := ssEscaped;
      ssDoubleEscStart:
        if IsAlnum(C) then
          Temp := Temp + LowerCase(C)
        else if IsDelim(P) then
        begin
          if Temp = 'script' then
            State := ssDoubleEscaped
          else
            State := ssEscaped;
          Reconsume := True;   // reprocess delim
        end
        else
        begin
          State := ssEscaped;
          Reconsume := True;   // reprocess in script data escaped
        end;
      ssDoubleEscaped:
        if C = '-' then
          State := ssDoubleEscDash
        else if C = '<' then
          State := ssDoubleEscLt;
      ssDoubleEscDash:
        if C = '-' then
          State := ssDoubleEscDashDash
        else if C = '<' then
          State := ssDoubleEscLt
        else
          State := ssDoubleEscaped;
      ssDoubleEscDashDash:
        if C = '-' then
          // stay
        else if C = '<' then
          State := ssDoubleEscLt
        else if C = '>' then
          State := ssData          // `-->` leaves the double-escaped state
        else
          State := ssDoubleEscaped;
      ssDoubleEscLt:
        if C = '/' then
        begin
          Temp := '';
          State := ssDoubleEscEnd;
        end
        else
        begin
          State := ssDoubleEscaped;
          Reconsume := True;   // reconsume in ssDoubleEscaped
        end;
      ssDoubleEscEnd:
        if IsAlnum(C) then
          Temp := Temp + LowerCase(C)
        else if IsDelim(P) then
        begin
          if Temp = 'script' then
            State := ssEscaped
          else
            State := ssDoubleEscaped;
          Reconsume := True;   // reprocess delim
        end
        else
        begin
          State := ssDoubleEscaped;
          Reconsume := True;   // reprocess in script data double escaped
        end;
    end;
    if not Reconsume then
      Inc(P);
  end;
  { EOF in the escaped states is eof-in-script-html-comment-like-text.
    The transient less-than / end-tag-open / double-escape-start states
    reconsume EOF in their parent escaped state, so they count too; the
    escape-start states reconsume in the plain script data state. }
  AEofEscaped := State in [ssEscaped, ssEscDash, ssEscDashDash, ssEscLt,
    ssEscEndTagOpen, ssDoubleEscStart, ssDoubleEscaped, ssDoubleEscDash,
    ssDoubleEscDashDash, ssDoubleEscLt, ssDoubleEscEnd];
  Result := L + 1;
end;

function FindScriptEnd(const S: string; const AStart, L: Integer; const ATagName: string = 'script'): Integer;
var
  Ignored: Boolean;
begin
  Result := FindScriptEndCore(S, AStart, L, ATagName, Ignored);
end;

function TokenizeData(const AInput: string; out AErrors: TArray<TGpHtmlParseError>;
  const AForeignDepth: Integer = 0; const AScriptingEnabled: Boolean = False): TArray<TGpHtmlToken>; forward;

{ Tokenize S[ASegmentStart..] from the Data state (an appropriate end tag
  and/or the remainder after a content state), appending its non-EOF
  tokens and its errors re-based onto S positions. }
procedure AppendDataSegment(var Tokens: TArray<TGpHtmlToken>;
  var AErrors: TArray<TGpHtmlParseError>; const S: string; const ASegmentStart: Integer);
var
  SubTokens: TArray<TGpHtmlToken>;
  SegErrors: TArray<TGpHtmlParseError>;
begin
  if ASegmentStart > Length(S) then
    Exit;
  SubTokens := TokenizeData(Copy(S, ASegmentStart, Length(S)), SegErrors, 0);
  for var E in SegErrors do
    AddParseErrorTo(AErrors, S, E.Code, ASegmentStart - 1 + E.Offset);
  for var T in SubTokens do
    if T.Kind <> gpHtmlEOF then
      AddToken(Tokens, T);
end;

function TokenizeInitialState(const ASource: string; const AInitialState: TGpHtmlTokenizerState;
  const AAppropriateEndTag: string; const AForeignDepth: Integer; out AErrors: TArray<TGpHtmlParseError>): TArray<TGpHtmlToken>;
var
  S, Content, AppropriateEndTag: string;
  L, MatchingStart, ContentEnd: Integer;
  Token: TGpHtmlToken;
  ScanErrs, CharErrs: TArray<TGpHtmlParseError>;
  ScriptEofEscaped: Boolean;
begin
  Result := nil;
  AErrors := nil;
  if AInitialState = gpHtmlStateData then
  begin
    Result := TokenizeData(ASource, AErrors, AForeignDepth);
    Exit;
  end;
  { Newline normalization only: NULL is handled per state below (replaced
    with U+FFFD + unexpected-null-character outside CDATA), so error
    offsets keep pointing at the original NULL positions. }
  S := NormalizeNewlines(ASource);
  L := Length(S);

  if AInitialState = gpHtmlStatePlaintext then
  begin
    ScanContentErrors(S, 1, L, True, AErrors);
    if S <> '' then
      AddToken(Result, TGpHtmlToken.Text(ReplaceNullChars(S)));
    Token := NewToken;
    Token.Kind := gpHtmlEOF;
    AddToken(Result, Token);
    Exit;
  end;

  if AInitialState = gpHtmlStateCDataSection then
  begin
    MatchingStart := Pos(']]>', S, 1);
    if MatchingStart = 0 then
    begin
      Content := S;
      ScanContentErrors(S, 1, L, False, AErrors);
      AddParseErrorTo(AErrors, S, 'eof-in-cdata', L + 1);
    end
    else
    begin
      Content := Copy(S, 1, MatchingStart - 1);
      ScanContentErrors(S, 1, MatchingStart - 1, False, AErrors);
    end;
    if Content <> '' then
      AddToken(Result, TGpHtmlToken.Text(Content));
    if MatchingStart > 0 then
      AppendDataSegment(Result, AErrors, S, MatchingStart + 3);
    Token := NewToken;
    Token.Kind := gpHtmlEOF;
    AddToken(Result, Token);
    Exit;
  end;

  AppropriateEndTag := LowerCase(AAppropriateEndTag);
  MatchingStart := L + 1;
  ScriptEofEscaped := False;
  if L > 0 then
  begin
    if AInitialState = gpHtmlStateScriptData then
      MatchingStart := FindScriptEndCore(S, 1, L, AppropriateEndTag, ScriptEofEscaped)
    else if AppropriateEndTag <> '' then
      MatchingStart := FindClosingTag(S, 1, L, AppropriateEndTag);
  end;

  if MatchingStart <= L then
    ContentEnd := MatchingStart - 1
  else
    ContentEnd := L;
  Content := Copy(S, 1, ContentEnd);

  ScanErrs := nil;
  if ContentEnd >= 1 then
    ScanContentErrors(S, 1, ContentEnd, True, ScanErrs);
  if (AInitialState = gpHtmlStateRcdata) and (Content <> '') then
  begin
    CharErrs := nil;
    Content := TGpHtmlEntities.DecodeWithErrors(Content, gpHtmlEntityText,
      procedure(const ACode: string; const AOffset: Integer)
      begin
        SetLength(CharErrs, Length(CharErrs) + 1);
        CharErrs[High(CharErrs)] := MakeParseErrorFor(S, ACode, AOffset);
      end);
    AErrors := MergeParseErrors(ScanErrs, CharErrs);
  end
  else
    AErrors := ScanErrs;

  if Copy(S, 1, ContentEnd) <> '' then
    AddToken(Result, TGpHtmlToken.Text(ReplaceNullChars(Content)));

  if MatchingStart <= L then
    { The Data tokenizer parses the appropriate end tag (including its
      attributes, a trailing solidus, and an unterminated eof-in-tag)
      and the remainder, with errors. }
    AppendDataSegment(Result, AErrors, S, MatchingStart)
  else if (AInitialState = gpHtmlStateScriptData) and ScriptEofEscaped then
    AddParseErrorTo(AErrors, S, 'eof-in-script-html-comment-like-text', L + 1);

  Token := NewToken;
  Token.Kind := gpHtmlEOF;
  AddToken(Result, Token);
end;

function IsAsciiAlpha(C: Char): Boolean; inline;
begin
  Result := ((C >= 'A') and (C <= 'Z')) or ((C >= 'a') and (C <= 'z'));
end;

type
  TDataTokenizerState = (
    dsData, dsTagOpen, dsEndTagOpen, dsTagName, dsBeforeAttrName, dsAttrName,
    dsAfterAttrName, dsBeforeAttrValue, dsAttrValueDouble, dsAttrValueSingle,
    dsAttrValueUnquoted, dsAfterAttrValueQuoted, dsSelfClosingStartTag,
    dsMarkupDeclarationOpen, dsBogusComment,
    dsCommentStart, dsCommentStartDash, dsComment, dsCommentLessThan,
    dsCommentLessThanBang, dsCommentLessThanBangDash, dsCommentLessThanBangDashDash,
    dsCommentEndDash, dsCommentEnd, dsCommentEndBang,
    dsDoctype, dsBeforeDoctypeName, dsDoctypeName, dsAfterDoctypeName,
    dsAfterDoctypePublicKeyword, dsBeforeDoctypePublicId, dsDoctypePublicIdDouble,
    dsDoctypePublicIdSingle, dsAfterDoctypePublicId, dsBetweenDoctypePublicAndSystemIds,
    dsAfterDoctypeSystemKeyword, dsBeforeDoctypeSystemId, dsDoctypeSystemIdDouble,
    dsDoctypeSystemIdSingle, dsAfterDoctypeSystemId, dsBogusDoctype,
    dsPiTarget, dsPiBeforeData, dsPiData
  );

  { WHATWG tokenizer state machine for the Data content model. Content-model
    states (RCDATA/RAWTEXT/script/PLAINTEXT) stay in TokenizeInitialState. }
  TDataTokenizer = class
  private
    FS: string;
    FL, FI: Integer;
    FLraw: Integer;
    FNormToRaw: TArray<Integer>;   { normalized pos (1-based) -> raw pos }
    FState: TDataTokenizerState;
    FTokens: TArray<TGpHtmlToken>;
    FErrors: TArray<TGpHtmlParseError>;
    FText: TStringBuilder;         { pending text run (amortized appends) }
    FTextErrCount: Integer;        { error count when the pending text run began }
    FToken: TGpHtmlToken;
    FAttrs: TArray<TGpHtmlAttribute>;
    FTagName, FAttrName, FAttrValue: string;
    FAttrHasValue, FAttrActive, FSelfClosing, FIsEndTag: Boolean;
    FAttrValueStart: Integer;      { normalized pos of FAttrValue[1] }
    FAttrErrCount: Integer;        { error count when the attr value began }
    FCheckedPos: Integer;          { last position input-checked }
    FForeignDepth: Integer;
    FScriptingEnabled: Boolean;
    FStreaming: Boolean;
    FIncomplete: Boolean;          { raw segment / CDATA needs more input }
    FConstructNormStart: Integer;  { '<' of the token under construction }
    FConstructTokenCount: Integer;
    FConstructErrCount: Integer;
    FPiErrOffset: Integer;         { first space after PI target (EOF error pos) }
    FRetainedNormStart: Integer;   { normalized pos to re-tokenize from }
    function MakeError(const ACode: string; AOffset: Integer): TGpHtmlParseError;
    procedure AddError(const ACode: string; AOffset: Integer);
    procedure CheckInputChar(const APos: Integer);
    procedure ReportInputRange(const AFrom, ATo: Integer; const AReportNull: Boolean = False);
    { Merge collected errors into FErrors from AFrom, ordered by offset. }
    procedure MergeCollectedErrors(const AFrom: Integer; const ANew: TArray<TGpHtmlParseError>);
    procedure Emit(const AToken: TGpHtmlToken);
    procedure FlushText;
    procedure BeginTag(const AEndTag: Boolean);
    procedure BeginAttr;
    procedure CommitAttr;
    function IsDuplicateAttr: Boolean;
    procedure EmitTag;
    procedure EmitComment;
    procedure EmitDoctype;
    procedure EmitPI;
    procedure AfterStartTag;
    function MatchesAt(const AText: string; const AOffset: Integer): Boolean;
    procedure HandleEOF;
    procedure FinishPartial;
    procedure Run;
  public
    constructor Create(const AInput: string; const AForeignDepth: Integer = 0;
      const AStreaming: Boolean = False; const AScriptingEnabled: Boolean = False);
    destructor Destroy; override;
    function Execute: TArray<TGpHtmlToken>;
    property Errors: TArray<TGpHtmlParseError> read FErrors;
    property ForeignDepth: Integer read FForeignDepth;
    { 1-based raw position where re-tokenization must resume (streaming). }
    function RetainedRawStart: Integer;
  end;

constructor TDataTokenizer.Create(const AInput: string; const AForeignDepth: Integer = 0;
  const AStreaming: Boolean = False; const AScriptingEnabled: Boolean = False);
var
  I, NormLen, NormPos: Integer;
  C: Char;
begin
  inherited Create;
  { Normalize CRLF/CR to LF in one pre-sized pass, remembering the raw
    position of each normalized character so a streaming cut maps back
    to raw input. }
  FLraw := Length(AInput);
  NormLen := 0;
  I := 1;
  while I <= FLraw do
  begin
    Inc(NormLen);
    if (AInput[I] = #13) and (I < FLraw) and (AInput[I + 1] = #10) then
      Inc(I);
    Inc(I);
  end;
  SetLength(FS, NormLen);
  if AStreaming then
    SetLength(FNormToRaw, FLraw + 2);
  NormPos := 0;
  I := 1;
  while I <= FLraw do
  begin
    C := AInput[I];
    Inc(NormPos);
    if C = #13 then
    begin
      FS[NormPos] := #10;
      if AStreaming then
        FNormToRaw[NormPos - 1] := I;
      if (I < FLraw) and (AInput[I + 1] = #10) then
        Inc(I);
    end
    else
    begin
      FS[NormPos] := C;
      if AStreaming then
        FNormToRaw[NormPos - 1] := I;
    end;
    Inc(I);
  end;
  FL := NormLen;
  FI := 1;
  FState := dsData;
  FTokens := nil;
  FErrors := nil;
  FText := TStringBuilder.Create;
  FTextErrCount := 0;
  FToken := NewToken;
  FAttrs := nil;
  FTagName := '';
  FAttrName := '';
  FAttrValue := '';
  FAttrHasValue := False;
  FAttrActive := False;
  FAttrValueStart := 0;
  FAttrErrCount := 0;
  FCheckedPos := 0;
  FSelfClosing := False;
  FIsEndTag := False;
  FForeignDepth := AForeignDepth;
  FScriptingEnabled := AScriptingEnabled;
  FStreaming := AStreaming;
  FIncomplete := False;
  FConstructNormStart := 1;
  FConstructTokenCount := 0;
  FConstructErrCount := 0;
  FPiErrOffset := 0;
  FRetainedNormStart := FL + 1;
end;

destructor TDataTokenizer.Destroy;
begin
  FText.Free;
  inherited Destroy;
end;

function TDataTokenizer.RetainedRawStart: Integer;
begin
  if FRetainedNormStart > FL then
    Result := FLraw + 1
  else
    Result := FNormToRaw[FRetainedNormStart - 1];
end;

function TDataTokenizer.MakeError(const ACode: string; AOffset: Integer): TGpHtmlParseError;
var
  I, Line, Col: Integer;
begin
  Result := Default(TGpHtmlParseError);
  if AOffset < 1 then
    AOffset := 1;
  if AOffset > FL + 1 then
    AOffset := FL + 1;
  Line := 1;
  Col := 1;
  for I := 1 to AOffset - 1 do
    if FS[I] = #10 then
    begin
      Inc(Line);
      Col := 1;
    end
    else
      Inc(Col);
  Result.Code := ACode;
  Result.Offset := AOffset;
  Result.Line := Line;
  Result.Column := Col;
end;

procedure TDataTokenizer.AddError(const ACode: string; AOffset: Integer);
begin
  SetLength(FErrors, Length(FErrors) + 1);
  FErrors[High(FErrors)] := MakeError(ACode, AOffset);
end;

procedure TDataTokenizer.CheckInputChar(const APos: Integer);
var
  C: Char;
  Cp: Cardinal;
  Code: string;
begin
  if (APos < 1) or (APos > FL) or (APos <= FCheckedPos) then
    Exit;
  C := FS[APos];
  Code := '';
  if (Ord(C) >= $D800) and (Ord(C) <= $DBFF) then
  begin
    if (APos < FL) and (Ord(FS[APos + 1]) >= $DC00) and (Ord(FS[APos + 1]) <= $DFFF) then
    begin
      Cp := $10000 + ((Cardinal(Ord(C) - $D800) shl 10) + Cardinal(Ord(FS[APos + 1]) - $DC00));
      FCheckedPos := APos + 1;
      if HtmlIsNoncharacterCp(Cp) then
        Code := 'noncharacter-in-input-stream';
    end
    else
    begin
      FCheckedPos := APos;
      Code := 'surrogate-in-input-stream';
    end;
  end
  else if (Ord(C) >= $DC00) and (Ord(C) <= $DFFF) then
  begin
    FCheckedPos := APos;
    Code := 'surrogate-in-input-stream';
  end
  else
  begin
    FCheckedPos := APos;
    Cp := Cardinal(Ord(C));
    if HtmlIsNoncharacterCp(Cp) then
      Code := 'noncharacter-in-input-stream'
    else if HtmlIsInputControlCp(Cp) then
      Code := 'control-character-in-input-stream';
  end;
  if Code <> '' then
    AddError(Code, APos);
end;

procedure TDataTokenizer.ReportInputRange(const AFrom, ATo: Integer; const AReportNull: Boolean = False);
var
  P: Integer;
begin
  for P := AFrom to ATo do
  begin
    if AReportNull and (FS[P] = #0) then
      AddError('unexpected-null-character', P);
    CheckInputChar(P);
  end;
end;

procedure TDataTokenizer.MergeCollectedErrors(const AFrom: Integer; const ANew: TArray<TGpHtmlParseError>);
var
  FromIdx, I, J, N: Integer;
  Merged: TArray<TGpHtmlParseError>;
begin
  if Length(ANew) = 0 then
    Exit;
  FromIdx := AFrom;
  if FromIdx < 0 then
    FromIdx := 0;
  if FromIdx > Length(FErrors) then
    FromIdx := Length(FErrors);
  SetLength(Merged, Length(FErrors) + Length(ANew));
  N := 0;
  for I := 0 to FromIdx - 1 do
  begin
    Merged[N] := FErrors[I];
    Inc(N);
  end;
  I := FromIdx;
  J := 0;
  while (I < Length(FErrors)) or (J < Length(ANew)) do
  begin
    if (J >= Length(ANew)) or ((I < Length(FErrors)) and (FErrors[I].Offset <= ANew[J].Offset)) then
    begin
      Merged[N] := FErrors[I];
      Inc(I);
    end
    else
    begin
      Merged[N] := ANew[J];
      Inc(J);
    end;
    Inc(N);
  end;
  SetLength(Merged, N);
  FErrors := Merged;
end;

procedure TDataTokenizer.Emit(const AToken: TGpHtmlToken);
begin
  SetLength(FTokens, Length(FTokens) + 1);
  FTokens[High(FTokens)] := AToken;
end;

procedure TDataTokenizer.FlushText;
var
  ScanErrs: TArray<TGpHtmlParseError>;
  TextStr: string;
begin
  if FText.Length > 0 then
  begin
    TextStr := FText.ToString;
    var StartPos := FI - FText.Length;
    var Decoded := TGpHtmlEntities.DecodeWithErrors(TextStr, gpHtmlEntityText,
      procedure(const ACode: string; const AOffset: Integer)
      begin
        SetLength(ScanErrs, Length(ScanErrs) + 1);
        ScanErrs[High(ScanErrs)] := MakeError(ACode, StartPos + AOffset - 1);
      end);
    MergeCollectedErrors(FTextErrCount, ScanErrs);
    Emit(TGpHtmlToken.Text(Decoded));
    FText.Clear;
  end;
end;

procedure TDataTokenizer.BeginTag(const AEndTag: Boolean);
begin
  FToken := NewToken;
  FIsEndTag := AEndTag;
  FTagName := '';
  FAttrs := nil;
  FAttrActive := False;
  FSelfClosing := False;
end;

procedure TDataTokenizer.BeginAttr;
begin
  FAttrActive := True;
  FAttrName := '';
  FAttrValue := '';
  FAttrHasValue := False;
end;

procedure TDataTokenizer.CommitAttr;
var
  ScanErrs: TArray<TGpHtmlParseError>;
  DecodedValue: string;
begin
  if FAttrActive then
  begin
    DecodedValue := FAttrValue;
    if FAttrHasValue then
    begin
      var StartPos := FAttrValueStart;
      DecodedValue := TGpHtmlEntities.DecodeWithErrors(FAttrValue, gpHtmlEntityAttribute,
        procedure(const ACode: string; const AOffset: Integer)
        begin
          SetLength(ScanErrs, Length(ScanErrs) + 1);
          ScanErrs[High(ScanErrs)] := MakeError(ACode, StartPos + AOffset - 1);
        end);
      MergeCollectedErrors(FAttrErrCount, ScanErrs);
    end;
    AddAttribute(FAttrs, FAttrName, DecodedValue, FAttrHasValue);
    FAttrActive := False;
  end;
end;

{ Spec duplicate check at the end of the attribute name state: the
  pending (not yet committed) name against committed attributes. }
function TDataTokenizer.IsDuplicateAttr: Boolean;
var
  LName: string;
begin
  Result := False;
  if not FAttrActive then
    Exit;
  LName := LowerCase(FAttrName);
  for var Existing in FAttrs do
    if Existing.Name = LName then
      Exit(True);
end;

procedure TDataTokenizer.AfterStartTag;
var
  CloseAt, ContentStart, EntryErrCount, RangeEnd: Integer;
  Content: string;
  ScanErrs: TArray<TGpHtmlParseError>;
  ScriptEofEscaped: Boolean;
begin
  if SameText(FTagName, 'plaintext') then
  begin
    { Streaming: PLAINTEXT never ends inside a run, so hold the whole
      construct (start tag included) for the EOF tokenization. }
    if FStreaming then
    begin
      FIncomplete := True;
      FI := FL + 1;
      Exit;
    end;
    ReportInputRange(FI, FL, True);
    if FI <= FL then
      Emit(TGpHtmlToken.Text(ReplaceNullChars(Copy(FS, FI, FL - FI + 1))));
    FI := FL + 1;
    Exit;
  end;
  if SameText(FTagName, 'script') then
  begin
    ContentStart := FI;
    CloseAt := FindScriptEndCore(FS, FI, FL, 'script', ScriptEofEscaped);
    if FStreaming and (CloseAt > FL) then
    begin
      FIncomplete := True;
      FI := FL + 1;
      Exit;
    end;
    RangeEnd := CloseAt - 1;
    if RangeEnd > FL then
      RangeEnd := FL;
    ReportInputRange(ContentStart, RangeEnd, True);
    if CloseAt > FI then
      Emit(TGpHtmlToken.Text(ReplaceNullChars(Copy(FS, FI, CloseAt - FI))));
    FI := CloseAt;
    if (CloseAt > FL) and ScriptEofEscaped then
      AddError('eof-in-script-html-comment-like-text', FL + 1);
    if FStreaming and (CloseAt <= FL) then
    begin
      { The end tag is fully delimited; resume the construct snapshot
        at its '<' so a partial end tag is retained, not the content. }
      FConstructNormStart := CloseAt;
      FConstructTokenCount := Length(FTokens);
      FConstructErrCount := Length(FErrors);
    end;
    Exit;
  end;
  if IsRawTextName(FTagName) or ((FForeignDepth = 0) and IsRcdataName(FTagName)) or
     (FScriptingEnabled and (FForeignDepth = 0) and SameText(FTagName, 'noscript')) then
  begin
    ContentStart := FI;
    EntryErrCount := Length(FErrors);
    CloseAt := FindClosingTag(FS, FI, FL, FTagName);
    if FStreaming and (CloseAt > FL) then
    begin
      FIncomplete := True;
      FI := FL + 1;
      Exit;
    end;
    RangeEnd := CloseAt - 1;
    if RangeEnd > FL then
      RangeEnd := FL;
    ReportInputRange(ContentStart, RangeEnd, True);
    if CloseAt > FI then
    begin
      Content := Copy(FS, FI, CloseAt - FI);
      if IsRcdataName(FTagName) then
      begin
        var StartPos := ContentStart;
        Content := TGpHtmlEntities.DecodeWithErrors(Content, gpHtmlEntityText,
          procedure(const ACode: string; const AOffset: Integer)
          begin
            SetLength(ScanErrs, Length(ScanErrs) + 1);
            ScanErrs[High(ScanErrs)] := MakeError(ACode, StartPos + AOffset - 1);
          end);
        MergeCollectedErrors(EntryErrCount, ScanErrs);
      end;
      Emit(TGpHtmlToken.Text(ReplaceNullChars(Content)));
    end;
    FI := CloseAt;
    if FStreaming and (CloseAt <= FL) then
    begin
      FConstructNormStart := CloseAt;
      FConstructTokenCount := Length(FTokens);
      FConstructErrCount := Length(FErrors);
    end;
  end;
end;

procedure TDataTokenizer.EmitTag;
begin
  CommitAttr;
  if FIsEndTag then
  begin
    { Callers Inc(FI) past '>' before EmitTag, so FI - 1 is its column. }
    if Length(FAttrs) > 0 then
      AddError('end-tag-with-attributes', FI - 1);
    if FSelfClosing then
      AddError('end-tag-with-trailing-solidus', FI - 1);
  end;
  if FIsEndTag then
  begin
    FToken.Kind := gpHtmlEndTag;
    FToken.Attributes := nil;
  end
  else
  begin
    FToken.Kind := gpHtmlStartTag;
    FToken.Attributes := FAttrs;
  end;
  FToken.Name := FTagName;
  FToken.SelfClosing := FSelfClosing;
  Emit(FToken);
  if (FTagName = 'svg') or (FTagName = 'math') then
  begin
    if FIsEndTag then
    begin
      if FForeignDepth > 0 then
        Dec(FForeignDepth);
    end
    else if not FSelfClosing then
      Inc(FForeignDepth);
  end;
  if (not FIsEndTag) and (not FSelfClosing) then
    AfterStartTag;
  FState := dsData;
end;

procedure TDataTokenizer.EmitComment;
begin
  FToken.Kind := gpHtmlComment;
  Emit(FToken);
  FState := dsData;
end;

procedure TDataTokenizer.EmitDoctype;
begin
  FToken.Kind := gpHtmlDoctype;
  Emit(FToken);
  FState := dsData;
end;

procedure TDataTokenizer.EmitPI;
begin
  FToken.Kind := gpHtmlProcessingInstruction;
  Emit(FToken);
  FState := dsData;
end;

function TDataTokenizer.MatchesAt(const AText: string; const AOffset: Integer): Boolean;
begin
  Result := (AOffset >= 1) and (AOffset + Length(AText) - 1 <= FL) and
    SameText(Copy(FS, AOffset, Length(AText)), AText);
end;

procedure TDataTokenizer.HandleEOF;
var
  Token: TGpHtmlToken;
begin
  case FState of
    dsData:
      FlushText;
    dsTagOpen:
      begin
        AddError('eof-before-tag-name', FI);
        FText.Append('<');
        FlushText;
      end;
    dsEndTagOpen:
      begin
        AddError('eof-before-tag-name', FI);
        FText.Append('</');
        FlushText;
      end;
    dsTagName, dsBeforeAttrName, dsAttrName, dsAfterAttrName, dsBeforeAttrValue,
    dsAttrValueDouble, dsAttrValueSingle, dsAttrValueUnquoted, dsAfterAttrValueQuoted,
    dsSelfClosingStartTag:
      AddError('eof-in-tag', FI);
    dsMarkupDeclarationOpen:
      begin
        AddError('incorrectly-opened-comment', FI);
        FToken := NewToken;
        FToken.Kind := gpHtmlComment;
        Emit(FToken);
      end;
    dsBogusComment:
      EmitComment;
    dsCommentStart, dsCommentStartDash, dsComment, dsCommentLessThan,
    dsCommentLessThanBang, dsCommentLessThanBangDash, dsCommentLessThanBangDashDash,
    dsCommentEndDash, dsCommentEnd, dsCommentEndBang:
      begin
        AddError('eof-in-comment', FI);
        EmitComment;
      end;
    dsDoctype, dsBeforeDoctypeName, dsDoctypeName, dsAfterDoctypeName,
    dsAfterDoctypePublicKeyword, dsBeforeDoctypePublicId, dsDoctypePublicIdDouble,
    dsDoctypePublicIdSingle, dsAfterDoctypePublicId, dsBetweenDoctypePublicAndSystemIds,
    dsAfterDoctypeSystemKeyword, dsBeforeDoctypeSystemId, dsDoctypeSystemIdDouble,
    dsDoctypeSystemIdSingle, dsAfterDoctypeSystemId:
      begin
        AddError('eof-in-doctype', FI);
        FToken.ForceQuirks := True;
        EmitDoctype;
      end;
    dsBogusDoctype:
      EmitDoctype;
    dsPiTarget, dsPiBeforeData, dsPiData:
      if FPiErrOffset > 0 then
        AddError('eof-in-processing-instruction', FPiErrOffset)
      else
        AddError('eof-in-processing-instruction', FI);
  end;
  Token := NewToken;
  Token.Kind := gpHtmlEOF;
  Emit(Token);
end;

{ Streaming end of buffer (not EOF): drop the token under construction
  and every error it produced, and remember where to resume. A pending
  text run is retained whole, so text tokens stay maximal. }
procedure TDataTokenizer.FinishPartial;
begin
  if FIncomplete then
  begin
    FRetainedNormStart := FConstructNormStart;
    SetLength(FTokens, FConstructTokenCount);
    SetLength(FErrors, FConstructErrCount);
  end
  else if FState = dsData then
  begin
    if FText.Length = 0 then
      FRetainedNormStart := FI
    else
    begin
      FRetainedNormStart := FI - FText.Length;
      SetLength(FErrors, FTextErrCount);
    end;
  end
  else
  begin
    FRetainedNormStart := FConstructNormStart;
    SetLength(FTokens, FConstructTokenCount);
    SetLength(FErrors, FConstructErrCount);
  end;
end;

procedure TDataTokenizer.Run;
var
  C: Char;
  Reconsume: Boolean;
  ClosePos: Integer;
  T: TGpHtmlToken;
begin
  while True do
  begin
    if FIncomplete then
      Break;
    if FI > FL then
    begin
      if not FStreaming then
        HandleEOF;
      Break;
    end;
    if (FState = dsData) and (FText.Length = 0) then
      FTextErrCount := Length(FErrors);
    CheckInputChar(FI);
    C := FS[FI];
    Reconsume := False;
    case FState of
      dsData:
        if C = '<' then
        begin
          FlushText;
          FConstructNormStart := FI;
          FConstructTokenCount := Length(FTokens);
          FConstructErrCount := Length(FErrors);
          FState := dsTagOpen;
        end
        else if C = #0 then
        begin
          // Data state emits the NULL as-is (unlike RCDATA/RAWTEXT/comments).
          AddError('unexpected-null-character', FI);
          FText.Append(C);
        end
        else
          FText.Append(C);

      dsTagOpen:
        if C = '!' then
          FState := dsMarkupDeclarationOpen
        else if C = '/' then
          FState := dsEndTagOpen
        else if C = '?' then
        begin
          if (FI + 1 > FL) or IsAsciiAlpha(FS[FI + 1]) or (FS[FI + 1] = '_') then
          begin
            FToken := NewToken;
            FPiErrOffset := 0;
            FState := dsPiTarget;
          end
          else
          begin
            CheckInputChar(FI + 1);
            AddError('invalid-first-character-of-processing-instruction-target', FI + 1);
            FToken := NewToken;
            FToken.Kind := gpHtmlComment;
            FToken.Data := '?';
            FState := dsBogusComment;
          end;
        end
        else if IsAsciiAlpha(C) then
        begin
          BeginTag(False);
          FState := dsTagName;
          Reconsume := True;
        end
        else
        begin
          FTextErrCount := FConstructErrCount;
          AddError('invalid-first-character-of-tag-name', FI);
          FText.Append('<');
          FState := dsData;
          Reconsume := True;
        end;

      dsEndTagOpen:
        if IsAsciiAlpha(C) then
        begin
          BeginTag(True);
          FState := dsTagName;
          Reconsume := True;
        end
        else if C = '>' then
        begin
          AddError('missing-end-tag-name', FI);
          FState := dsData;
        end
        else
        begin
          AddError('invalid-first-character-of-tag-name', FI);
          FToken := NewToken;
          FToken.Kind := gpHtmlComment;
          FState := dsBogusComment;
          Reconsume := True;
        end;

      dsTagName:
        if IsSpace(C) then
          FState := dsBeforeAttrName
        else if C = '/' then
          FState := dsSelfClosingStartTag
        else if C = '>' then
        begin
          Inc(FI);
          EmitTag;
          Continue;
        end
        else if C = #0 then
        begin
          AddError('unexpected-null-character', FI);
          FTagName := FTagName + GpHtmlReplacementChar;
        end
        else if (C >= 'A') and (C <= 'Z') then
          FTagName := FTagName + Char(Ord(C) + 32)
        else
          FTagName := FTagName + C;

      dsBeforeAttrName:
        if IsSpace(C) then
          // skip
        else if C = '/' then
          FState := dsSelfClosingStartTag
        else if C = '>' then
        begin
          Inc(FI);
          EmitTag;
          Continue;
        end
        else if C = '=' then
        begin
          AddError('unexpected-equals-sign-before-attribute-name', FI);
          CommitAttr;
          BeginAttr;
          FAttrName := '=';
          FState := dsAttrName;
        end
        else
        begin
          CommitAttr;
          BeginAttr;
          FState := dsAttrName;
          Reconsume := True;
        end;

      dsAttrName:
        if IsSpace(C) or (C = '/') or (C = '>') then
        begin
          if IsDuplicateAttr then
            AddError('duplicate-attribute', FI);
          { Do not commit yet: a following '=' in dsAfterAttrName must
            still attach its value to this attribute. Commit happens at
            the next attribute, at '/'/' shortcuts via EmitTag, or here
            indirectly when EmitTag runs for '>'. }
          if IsSpace(C) then
            FState := dsAfterAttrName
          else if C = '/' then
            FState := dsSelfClosingStartTag
          else
          begin
            Inc(FI);
            EmitTag;
            Continue;
          end;
        end
        else if C = '=' then
        begin
          if IsDuplicateAttr then
            AddError('duplicate-attribute', FI);
          FAttrHasValue := True;
          FState := dsBeforeAttrValue;
        end
        else if C = #0 then
        begin
          AddError('unexpected-null-character', FI);
          FAttrName := FAttrName + GpHtmlReplacementChar;
        end
        else if (C >= 'A') and (C <= 'Z') then
          FAttrName := FAttrName + Char(Ord(C) + 32)
        else
        begin
          if (C = '"') or (C = '''') or (C = '<') then
            AddError('unexpected-character-in-attribute-name', FI);
          FAttrName := FAttrName + C;
        end;

      dsAfterAttrName:
        if IsSpace(C) then
          // skip
        else if C = '/' then
          FState := dsSelfClosingStartTag
        else if C = '=' then
        begin
          FAttrHasValue := True;
          FState := dsBeforeAttrValue;
        end
        else if C = '>' then
        begin
          Inc(FI);
          EmitTag;
          Continue;
        end
        else
        begin
          CommitAttr;
          BeginAttr;
          FState := dsAttrName;
          Reconsume := True;
        end;

      dsBeforeAttrValue:
        if IsSpace(C) then
          // skip
        else if C = '"' then
        begin
          FAttrValueStart := FI + 1;
          FAttrErrCount := Length(FErrors);
          FState := dsAttrValueDouble
        end
        else if C = '''' then
        begin
          FAttrValueStart := FI + 1;
          FAttrErrCount := Length(FErrors);
          FState := dsAttrValueSingle
        end
        else if C = '>' then
        begin
          AddError('missing-attribute-value', FI);
          Inc(FI);
          EmitTag;
          Continue;
        end
        else
        begin
          FAttrValueStart := FI;
          FAttrErrCount := Length(FErrors);
          FState := dsAttrValueUnquoted;
          Reconsume := True;
        end;

      dsAttrValueDouble:
        if C = '"' then
          FState := dsAfterAttrValueQuoted
        else if C = #0 then
        begin
          AddError('unexpected-null-character', FI);
          FAttrValue := FAttrValue + GpHtmlReplacementChar;
        end
        else
          FAttrValue := FAttrValue + C;

      dsAttrValueSingle:
        if C = '''' then
          FState := dsAfterAttrValueQuoted
        else if C = #0 then
        begin
          AddError('unexpected-null-character', FI);
          FAttrValue := FAttrValue + GpHtmlReplacementChar;
        end
        else
          FAttrValue := FAttrValue + C;

      dsAttrValueUnquoted:
        if IsSpace(C) then
        begin
          CommitAttr;
          FState := dsBeforeAttrName;
        end
        else if C = '>' then
        begin
          Inc(FI);
          EmitTag;
          Continue;
        end
        else if C = #0 then
        begin
          AddError('unexpected-null-character', FI);
          FAttrValue := FAttrValue + GpHtmlReplacementChar;
        end
        else if (C = '"') or (C = '''') or (C = '<') or (C = '=') or (C = '`') then
        begin
          AddError('unexpected-character-in-unquoted-attribute-value', FI);
          FAttrValue := FAttrValue + C;
        end
        else
          FAttrValue := FAttrValue + C;

      dsAfterAttrValueQuoted:
        if IsSpace(C) then
          FState := dsBeforeAttrName
        else if C = '/' then
          FState := dsSelfClosingStartTag
        else if C = '>' then
        begin
          Inc(FI);
          EmitTag;
          Continue;
        end
        else
        begin
          AddError('missing-whitespace-between-attributes', FI);
          FState := dsBeforeAttrName;
          Reconsume := True;
        end;

      dsSelfClosingStartTag:
        if C = '>' then
        begin
          FSelfClosing := True;
          Inc(FI);
          EmitTag;
          Continue;
        end
        else
        begin
          AddError('unexpected-solidus-in-tag', FI);
          FState := dsBeforeAttrName;
          Reconsume := True;
        end;

      dsMarkupDeclarationOpen:
        if (FI + 1 <= FL) and (FS[FI] = '-') and (FS[FI + 1] = '-') then
        begin
          Inc(FI, 2);
          FToken := NewToken;
          FToken.Kind := gpHtmlComment;
          FState := dsCommentStart;
          Continue;
        end
        else if MatchesAt('DOCTYPE', FI) then
        begin
          Inc(FI, 7);
          FToken := NewToken;
          FToken.Kind := gpHtmlDoctype;
          FState := dsDoctype;
          Continue;
        end
        else if MatchesAt('[CDATA[', FI) then
        begin
          if FForeignDepth > 0 then
          begin
            Inc(FI, 7);
            ClosePos := Pos(']]>', FS, FI);
            if (ClosePos = 0) and FStreaming then
            begin
              FIncomplete := True;
              FI := FL + 1;
            end
            else
            begin
              if ClosePos = 0 then
                ReportInputRange(FI, FL)
              else
                ReportInputRange(FI, ClosePos - 1);
              T := NewToken;
              T.Kind := gpHtmlCData;
              if ClosePos = 0 then
              begin
                AddError('eof-in-cdata', FL + 1);
                T.Data := Copy(FS, FI, FL - FI + 1);
                FI := FL + 1;
              end
              else
              begin
                T.Data := Copy(FS, FI, ClosePos - FI);
                FI := ClosePos + 3;
              end;
              Emit(T);
            end;
            FState := dsData;
          end
          else
          begin
            AddError('cdata-in-html-content', FI + 6);
            FToken := NewToken;
            FToken.Kind := gpHtmlComment;
            FState := dsBogusComment;
          end;
          Continue;
        end
        else
        begin
          AddError('incorrectly-opened-comment', FI);
          FToken := NewToken;
          FToken.Kind := gpHtmlComment;
          FState := dsBogusComment;
          Continue;
        end;

      dsBogusComment:
        if C = '>' then
        begin
          Inc(FI);
          EmitComment;
          Continue;
        end
        else if C = #0 then
        begin
          AddError('unexpected-null-character', FI);
          FToken.Data := FToken.Data + GpHtmlReplacementChar;
        end
        else
          FToken.Data := FToken.Data + C;

      dsCommentStart:
        if C = '-' then
          FState := dsCommentStartDash
        else if C = '>' then
        begin
          AddError('abrupt-closing-of-empty-comment', FI);
          Inc(FI);
          EmitComment;
          Continue;
        end
        else
        begin
          FState := dsComment;
          Reconsume := True;
        end;

      dsCommentStartDash:
        if C = '-' then
          FState := dsCommentEnd
        else if C = '>' then
        begin
          AddError('abrupt-closing-of-empty-comment', FI);
          Inc(FI);
          EmitComment;
          Continue;
        end
        else
        begin
          FToken.Data := FToken.Data + '-';
          FState := dsComment;
          Reconsume := True;
        end;

      dsComment:
        if C = '<' then
        begin
          FToken.Data := FToken.Data + '<';
          FState := dsCommentLessThan;
        end
        else if C = '-' then
          FState := dsCommentEndDash
        else if C = #0 then
        begin
          AddError('unexpected-null-character', FI);
          FToken.Data := FToken.Data + GpHtmlReplacementChar;
        end
        else
          FToken.Data := FToken.Data + C;

      dsCommentLessThan:
        if C = '!' then
        begin
          FToken.Data := FToken.Data + '!';
          FState := dsCommentLessThanBang;
        end
        else if C = '<' then
          FToken.Data := FToken.Data + '<'
        else
        begin
          FState := dsComment;
          Reconsume := True;
        end;

      dsCommentLessThanBang:
        if C = '-' then
          FState := dsCommentLessThanBangDash
        else
        begin
          FState := dsComment;
          Reconsume := True;
        end;

      dsCommentLessThanBangDash:
        if C = '-' then
          FState := dsCommentLessThanBangDashDash
        else
        begin
          FState := dsCommentEndDash;
          Reconsume := True;
        end;

      dsCommentLessThanBangDashDash:
        if C = '>' then
        begin
          FState := dsCommentEnd;
          Reconsume := True;
        end
        else
        begin
          AddError('nested-comment', FI);
          FState := dsCommentEnd;
          Reconsume := True;
        end;

      dsCommentEndDash:
        if C = '-' then
          FState := dsCommentEnd
        else
        begin
          FToken.Data := FToken.Data + '-';
          FState := dsComment;
          Reconsume := True;
        end;

      dsCommentEnd:
        if C = '>' then
        begin
          Inc(FI);
          EmitComment;
          Continue;
        end
        else if C = '!' then
          FState := dsCommentEndBang
        else if C = '-' then
          FToken.Data := FToken.Data + '-'
        else
        begin
          FToken.Data := FToken.Data + '--';
          FState := dsComment;
          Reconsume := True;
        end;

      dsCommentEndBang:
        if C = '-' then
        begin
          FToken.Data := FToken.Data + '--!';
          FState := dsCommentEndDash;
        end
        else if C = '>' then
        begin
          AddError('incorrectly-closed-comment', FI);
          Inc(FI);
          EmitComment;
          Continue;
        end
        else
        begin
          FToken.Data := FToken.Data + '--!';
          FState := dsComment;
          Reconsume := True;
        end;

      dsDoctype:
        if IsSpace(C) then
          FState := dsBeforeDoctypeName
        else if C = '>' then
        begin
          AddError('missing-doctype-name', FI);
          FToken.ForceQuirks := True;
          Inc(FI);
          EmitDoctype;
          Continue;
        end
        else
        begin
          AddError('missing-whitespace-before-doctype-name', FI);
          FState := dsBeforeDoctypeName;
          Reconsume := True;
        end;

      dsBeforeDoctypeName:
        if IsSpace(C) then
          // skip
        else if C = '>' then
        begin
          AddError('missing-doctype-name', FI);
          FToken.ForceQuirks := True;
          Inc(FI);
          EmitDoctype;
          Continue;
        end
        else if C = #0 then
        begin
          AddError('unexpected-null-character', FI);
          FToken.Name := GpHtmlReplacementChar;
          FState := dsDoctypeName;
        end
        else
        begin
          if (C >= 'A') and (C <= 'Z') then
            FToken.Name := Char(Ord(C) + 32)
          else
            FToken.Name := C;
          FState := dsDoctypeName;
        end;

      dsDoctypeName:
        if IsSpace(C) then
          FState := dsAfterDoctypeName
        else if C = '>' then
        begin
          Inc(FI);
          EmitDoctype;
          Continue;
        end
        else if C = #0 then
        begin
          AddError('unexpected-null-character', FI);
          FToken.Name := FToken.Name + GpHtmlReplacementChar;
        end
        else if (C >= 'A') and (C <= 'Z') then
          FToken.Name := FToken.Name + Char(Ord(C) + 32)
        else
          FToken.Name := FToken.Name + C;

      dsAfterDoctypeName:
        if IsSpace(C) then
          // skip
        else if C = '>' then
        begin
          Inc(FI);
          EmitDoctype;
          Continue;
        end
        else if MatchesAt('PUBLIC', FI) then
        begin
          Inc(FI, 6);
          FState := dsAfterDoctypePublicKeyword;
          Continue;
        end
        else if MatchesAt('SYSTEM', FI) then
        begin
          Inc(FI, 6);
          FState := dsAfterDoctypeSystemKeyword;
          Continue;
        end
        else
        begin
          AddError('invalid-character-sequence-after-doctype-name', FI);
          FToken.ForceQuirks := True;
          FState := dsBogusDoctype;
          Reconsume := True;
        end;

      dsAfterDoctypePublicKeyword:
        if IsSpace(C) then
          FState := dsBeforeDoctypePublicId
        else if C = '"' then
        begin
          AddError('missing-whitespace-after-doctype-public-keyword', FI);
          FToken.HasPublicId := True;
          FState := dsDoctypePublicIdDouble;
        end
        else if C = '''' then
        begin
          AddError('missing-whitespace-after-doctype-public-keyword', FI);
          FToken.HasPublicId := True;
          FState := dsDoctypePublicIdSingle;
        end
        else if C = '>' then
        begin
          AddError('missing-doctype-public-identifier', FI);
          FToken.ForceQuirks := True;
          Inc(FI);
          EmitDoctype;
          Continue;
        end
        else
        begin
          AddError('missing-quote-before-doctype-public-identifier', FI);
          FToken.ForceQuirks := True;
          FState := dsBogusDoctype;
          Reconsume := True;
        end;

      dsBeforeDoctypePublicId:
        if IsSpace(C) then
          // skip
        else if C = '"' then
        begin
          FToken.HasPublicId := True;
          FState := dsDoctypePublicIdDouble;
        end
        else if C = '''' then
        begin
          FToken.HasPublicId := True;
          FState := dsDoctypePublicIdSingle;
        end
        else if C = '>' then
        begin
          AddError('missing-doctype-public-identifier', FI);
          FToken.ForceQuirks := True;
          Inc(FI);
          EmitDoctype;
          Continue;
        end
        else
        begin
          AddError('missing-quote-before-doctype-public-identifier', FI);
          FToken.ForceQuirks := True;
          FState := dsBogusDoctype;
          Reconsume := True;
        end;

      dsDoctypePublicIdDouble:
        if C = '"' then
          FState := dsAfterDoctypePublicId
        else if C = #0 then
        begin
          AddError('unexpected-null-character', FI);
          FToken.PublicId := FToken.PublicId + GpHtmlReplacementChar;
        end
        else if C = '>' then
        begin
          AddError('abrupt-doctype-public-identifier', FI);
          FToken.ForceQuirks := True;
          Inc(FI);
          EmitDoctype;
          Continue;
        end
        else
          FToken.PublicId := FToken.PublicId + C;

      dsDoctypePublicIdSingle:
        if C = '''' then
          FState := dsAfterDoctypePublicId
        else if C = #0 then
        begin
          AddError('unexpected-null-character', FI);
          FToken.PublicId := FToken.PublicId + GpHtmlReplacementChar;
        end
        else if C = '>' then
        begin
          AddError('abrupt-doctype-public-identifier', FI);
          FToken.ForceQuirks := True;
          Inc(FI);
          EmitDoctype;
          Continue;
        end
        else
          FToken.PublicId := FToken.PublicId + C;

      dsAfterDoctypePublicId:
        if IsSpace(C) then
          FState := dsBetweenDoctypePublicAndSystemIds
        else if C = '>' then
        begin
          Inc(FI);
          EmitDoctype;
          Continue;
        end
        else if C = '"' then
        begin
          AddError('missing-whitespace-between-doctype-public-and-system-identifiers', FI);
          FToken.HasSystemId := True;
          FState := dsDoctypeSystemIdDouble;
        end
        else if C = '''' then
        begin
          AddError('missing-whitespace-between-doctype-public-and-system-identifiers', FI);
          FToken.HasSystemId := True;
          FState := dsDoctypeSystemIdSingle;
        end
        else
        begin
          AddError('missing-quote-before-doctype-system-identifier', FI);
          FToken.ForceQuirks := True;
          FState := dsBogusDoctype;
          Reconsume := True;
        end;

      dsBetweenDoctypePublicAndSystemIds:
        if IsSpace(C) then
          // skip
        else if C = '>' then
        begin
          Inc(FI);
          EmitDoctype;
          Continue;
        end
        else if C = '"' then
        begin
          FToken.HasSystemId := True;
          FState := dsDoctypeSystemIdDouble;
        end
        else if C = '''' then
        begin
          FToken.HasSystemId := True;
          FState := dsDoctypeSystemIdSingle;
        end
        else
        begin
          AddError('missing-quote-before-doctype-system-identifier', FI);
          FToken.ForceQuirks := True;
          FState := dsBogusDoctype;
          Reconsume := True;
        end;

      dsAfterDoctypeSystemKeyword:
        if IsSpace(C) then
          FState := dsBeforeDoctypeSystemId
        else if C = '"' then
        begin
          AddError('missing-whitespace-after-doctype-system-keyword', FI);
          FToken.HasSystemId := True;
          FState := dsDoctypeSystemIdDouble;
        end
        else if C = '''' then
        begin
          AddError('missing-whitespace-after-doctype-system-keyword', FI);
          FToken.HasSystemId := True;
          FState := dsDoctypeSystemIdSingle;
        end
        else if C = '>' then
        begin
          AddError('missing-doctype-system-identifier', FI);
          FToken.ForceQuirks := True;
          Inc(FI);
          EmitDoctype;
          Continue;
        end
        else
        begin
          AddError('missing-quote-before-doctype-system-identifier', FI);
          FToken.ForceQuirks := True;
          FState := dsBogusDoctype;
          Reconsume := True;
        end;

      dsBeforeDoctypeSystemId:
        if IsSpace(C) then
          // skip
        else if C = '"' then
        begin
          FToken.HasSystemId := True;
          FState := dsDoctypeSystemIdDouble;
        end
        else if C = '''' then
        begin
          FToken.HasSystemId := True;
          FState := dsDoctypeSystemIdSingle;
        end
        else if C = '>' then
        begin
          AddError('missing-doctype-system-identifier', FI);
          FToken.ForceQuirks := True;
          Inc(FI);
          EmitDoctype;
          Continue;
        end
        else
        begin
          AddError('missing-quote-before-doctype-system-identifier', FI);
          FToken.ForceQuirks := True;
          FState := dsBogusDoctype;
          Reconsume := True;
        end;

      dsDoctypeSystemIdDouble:
        if C = '"' then
          FState := dsAfterDoctypeSystemId
        else if C = #0 then
        begin
          AddError('unexpected-null-character', FI);
          FToken.SystemId := FToken.SystemId + GpHtmlReplacementChar;
        end
        else if C = '>' then
        begin
          AddError('abrupt-doctype-system-identifier', FI);
          FToken.ForceQuirks := True;
          Inc(FI);
          EmitDoctype;
          Continue;
        end
        else
          FToken.SystemId := FToken.SystemId + C;

      dsDoctypeSystemIdSingle:
        if C = '''' then
          FState := dsAfterDoctypeSystemId
        else if C = #0 then
        begin
          AddError('unexpected-null-character', FI);
          FToken.SystemId := FToken.SystemId + GpHtmlReplacementChar;
        end
        else if C = '>' then
        begin
          AddError('abrupt-doctype-system-identifier', FI);
          FToken.ForceQuirks := True;
          Inc(FI);
          EmitDoctype;
          Continue;
        end
        else
          FToken.SystemId := FToken.SystemId + C;

      dsAfterDoctypeSystemId:
        if IsSpace(C) then
          // skip
        else if C = '>' then
        begin
          Inc(FI);
          EmitDoctype;
          Continue;
        end
        else
        begin
          AddError('unexpected-character-after-doctype-system-identifier', FI);
          FState := dsBogusDoctype;
          Reconsume := True;
        end;

      dsBogusDoctype:
        if C = '>' then
        begin
          Inc(FI);
          EmitDoctype;
          Continue;
        end
        else if C = #0 then
          AddError('unexpected-null-character', FI);

      dsPiTarget:
        if IsSpace(C) or (C = '?') or (C = '>') then
        begin
          // WHATWG PI target state: "xml"/"xml-stylesheet" targets are
          // disallowed and become a bogus comment (buffer holds '?'+target).
          if SameText(FToken.Name, 'xml') or SameText(FToken.Name, 'xml-stylesheet') then
          begin
            AddError('disallowed-processing-instruction-target', FI);
            FToken.Kind := gpHtmlComment;
            FToken.Data := '?' + FToken.Name;
            FToken.Name := '';
            FState := dsBogusComment;
            Reconsume := True;
          end
          else if IsSpace(C) then
          begin
            if FPiErrOffset = 0 then
              FPiErrOffset := FI;
            FState := dsPiBeforeData
          end
          else
          begin
            FState := dsPiData;
            Reconsume := True;
          end;
        end
        else if IsAsciiAlpha(C) or ((C >= '0') and (C <= '9')) or (C = '-') or (C = '_') then
          FToken.Name := FToken.Name + C
        else
        begin
          AddError('invalid-processing-instruction-target', FI);
          FToken.Kind := gpHtmlComment;
          FToken.Data := '?' + FToken.Name;
          FToken.Name := '';
          FState := dsBogusComment;
          Reconsume := True;
        end;

      dsPiBeforeData:
        if IsSpace(C) then
          // skip
        else
        begin
          FState := dsPiData;
          Reconsume := True;
        end;

      dsPiData:
        if (C = '?') and (FI + 1 <= FL) and (FS[FI + 1] = '>') then
        begin
          Inc(FI, 2);
          EmitPI;
          Continue;
        end
        else if C = '>' then
        begin
          Inc(FI);
          EmitPI;
          Continue;
        end
        else if C = #0 then
        begin
          AddError('unexpected-null-character', FI);
          FToken.Data := FToken.Data + GpHtmlReplacementChar;
        end
        else
          FToken.Data := FToken.Data + C;
    end;
    if not Reconsume then
      Inc(FI);
  end;
end;

function TDataTokenizer.Execute: TArray<TGpHtmlToken>;
begin
  Run;
  if FStreaming then
    FinishPartial;
  Result := FTokens;
end;

function TokenizeData(const AInput: string; out AErrors: TArray<TGpHtmlParseError>;
  const AForeignDepth: Integer = 0; const AScriptingEnabled: Boolean = False): TArray<TGpHtmlToken>;
var
  Tokenizer: TDataTokenizer;
begin
  AErrors := nil;
  Tokenizer := TDataTokenizer.Create(AInput, AForeignDepth, False, AScriptingEnabled);
  try
    Result := Tokenizer.Execute;
    AErrors := Tokenizer.Errors;
  finally
    Tokenizer.Free;
  end;
end;

{ Streaming Data tokenization: tokens completed by AInput, errors from
  those tokens only, the raw resume position, and the foreign depth at
  the resume point. }
function TokenizeDataPartial(const AInput: string; const AForeignDepth: Integer;
  out AErrors: TArray<TGpHtmlParseError>; out ARetainedRawStart: Integer;
  out AForeignDepthOut: Integer; const AScriptingEnabled: Boolean = False): TArray<TGpHtmlToken>;
var
  Tokenizer: TDataTokenizer;
begin
  AErrors := nil;
  Tokenizer := TDataTokenizer.Create(AInput, AForeignDepth, True, AScriptingEnabled);
  try
    Result := Tokenizer.Execute;
    AErrors := Tokenizer.Errors;
    ARetainedRawStart := Tokenizer.RetainedRawStart;
    AForeignDepthOut := Tokenizer.ForeignDepth;
  finally
    Tokenizer.Free;
  end;
end;

class function TGpHtmlTokenizer.Tokenize(const ASource: string): TArray<TGpHtmlToken>;
var
  Errors: TArray<TGpHtmlParseError>;
begin
  Result := TokenizeData(ASource, Errors);
end;

class function TGpHtmlTokenizer.TokenizeWithErrors(const ASource: string;
  out AErrors: TArray<TGpHtmlParseError>): TArray<TGpHtmlToken>;
begin
  Result := TokenizeData(ASource, AErrors);
end;
procedure TGpHtmlTokenizer.Reset;
begin
  FSource := '';
  FState := gpHtmlStateData;
  FAppropriateEndTag := '';
  FErrors := nil;
  FForeignDepth := 0;
  FBaseOffset := 0;
  FBaseLine := 1;
  FBaseColumn := 1;
  FEofSeen := False;
end;

procedure TGpHtmlTokenizer.SetScriptingEnabled(const AValue: Boolean);
begin
  FScriptingEnabled := AValue;
end;

procedure TGpHtmlTokenizer.SetState(const AState: TGpHtmlTokenizerState);
begin
  FState := AState;
end;

procedure TGpHtmlTokenizer.SetAppropriateEndTag(const ATagName: string);
begin
  FAppropriateEndTag := LowerCase(ATagName);
end;

procedure TGpHtmlTokenizer.AppendErrorsAdjusted(const AErrors: TArray<TGpHtmlParseError>);
var
  E: TGpHtmlParseError;
begin
  for var Item in AErrors do
  begin
    E := Item;
    Inc(E.Offset, FBaseOffset);
    if E.Line <= 1 then
    begin
      E.Line := FBaseLine;
      Inc(E.Column, FBaseColumn - 1);
    end
    else
      Inc(E.Line, FBaseLine - 1);
    SetLength(FErrors, Length(FErrors) + 1);
    FErrors[High(FErrors)] := E;
  end;
end;

procedure TGpHtmlTokenizer.AdvanceBase(const ARawPrefix: string);
var
  Normalized: string;
begin
  Normalized := NormalizeNewlines(ARawPrefix);
  Inc(FBaseOffset, Length(Normalized));
  for var C in Normalized do
    if C = #10 then
    begin
      Inc(FBaseLine);
      FBaseColumn := 1;
    end
    else
      Inc(FBaseColumn);
end;

function TGpHtmlTokenizer.ExtractDataPartial: TArray<TGpHtmlToken>;
var
  SegErrors: TArray<TGpHtmlParseError>;
  RetainedStart, NewDepth: Integer;
begin
  Result := TokenizeDataPartial(FSource, FForeignDepth, SegErrors, RetainedStart, NewDepth, FScriptingEnabled);
  AppendErrorsAdjusted(SegErrors);
  AdvanceBase(Copy(FSource, 1, RetainedStart - 1));
  FSource := Copy(FSource, RetainedStart, Length(FSource));
  FForeignDepth := NewDepth;
end;

function TGpHtmlTokenizer.ExtractContentPartial: TArray<TGpHtmlToken>;
var
  SegErrors: TArray<TGpHtmlParseError>;
  L, M, GtPos, Cut: Integer;
  Prefix: string;
begin
  Result := nil;
  L := Length(FSource);
  if L = 0 then
    Exit;
  if FState = gpHtmlStateCDataSection then
  begin
    M := Pos(']]>', FSource, 1);
    if M = 0 then
      Exit;
    Cut := M + 2;
  end
  else
  begin
    if FAppropriateEndTag = '' then
      Exit;
    if FState = gpHtmlStateScriptData then
      M := FindScriptEnd(FSource, 1, L, FAppropriateEndTag)
    else
      M := FindClosingTag(FSource, 1, L, FAppropriateEndTag);
    if M > L then
      Exit;
    GtPos := FindTagEnd(FSource, M, Length(FAppropriateEndTag), L);
    if GtPos = 0 then
      Exit;
    Cut := GtPos;
  end;
  Prefix := Copy(FSource, 1, Cut);
  Result := TokenizeInitialState(Prefix, FState, FAppropriateEndTag, 0, SegErrors);
  AppendErrorsAdjusted(SegErrors);
  if (Length(Result) > 0) and (Result[High(Result)].Kind = gpHtmlEOF) then
    SetLength(Result, Length(Result) - 1);
  AdvanceBase(Prefix);
  FSource := Copy(FSource, Cut + 1, Length(FSource));
  FState := gpHtmlStateData;
  FAppropriateEndTag := '';
  FForeignDepth := 0;
end;

function TGpHtmlTokenizer.Feed(const AChunk: string): TArray<TGpHtmlToken>;
var
  Seg: TArray<TGpHtmlToken>;
  StartLen, StartCount: Integer;
begin
  Result := nil;
  if FEofSeen then
    Exit;   { terminal; Reset to reuse }
  FSource := FSource + AChunk;
  while True do
  begin
    StartLen := Length(FSource);
    StartCount := Length(Result);
    case FState of
      gpHtmlStateData:
        Seg := ExtractDataPartial;
      gpHtmlStatePlaintext:
        Seg := nil;   { PLAINTEXT text completes only at EOF }
    else
      Seg := ExtractContentPartial;
    end;
    for var T in Seg do
    begin
      SetLength(Result, Length(Result) + 1);
      Result[High(Result)] := T;
    end;
    if (Length(FSource) = StartLen) and (Length(Result) = StartCount) then
      Break;   { nothing safe to emit yet }
    if Length(FSource) = 0 then
      Break;
    { Loop again: a content state may have handed the remainder to Data. }
  end;
end;

function TGpHtmlTokenizer.EOF: TArray<TGpHtmlToken>;
var
  SegErrors: TArray<TGpHtmlParseError>;
  Token: TGpHtmlToken;
begin
  if FEofSeen then
  begin
    Token := NewToken;
    Token.Kind := gpHtmlEOF;
    SetLength(Result, 1);
    Result[0] := Token;
    Exit;
  end;
  Result := TokenizeInitialState(FSource, FState, FAppropriateEndTag, FForeignDepth, SegErrors);
  AppendErrorsAdjusted(SegErrors);
  AdvanceBase(FSource);
  FSource := '';
  FEofSeen := True;
end;

end.

