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
    FSource: string;
    FState: TGpHtmlTokenizerState;
    FAppropriateEndTag: string;
    FErrors: TArray<TGpHtmlParseError>;
  public
    class operator Initialize(out Dest: TGpHtmlTokenizer);
    class function Tokenize(const ASource: string): TArray<TGpHtmlToken>; static;
    { Same as Tokenize but also returns the non-fatal parse errors. }
    class function TokenizeWithErrors(const ASource: string; out AErrors: TArray<TGpHtmlParseError>): TArray<TGpHtmlToken>; static;
    { Chunk-safe input + explicit content-model selection. Feed accumulates
      complete chunks; EOF emits the accumulated source and the EOF token. }
    procedure Reset;
    procedure SetState(const AState: TGpHtmlTokenizerState);
    procedure SetAppropriateEndTag(const ATagName: string);
    function Feed(const AChunk: string): TArray<TGpHtmlToken>;
    function EOF: TArray<TGpHtmlToken>;
    property State: TGpHtmlTokenizerState read FState;
    property AppropriateEndTag: string read FAppropriateEndTag;
    property Errors: TArray<TGpHtmlParseError> read FErrors;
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
end;

function NormalizeNewlines(const S: string): string; inline;
begin
  // WHATWG input stream preprocessing: CRLF and CR become LF.
  Result := StringReplace(S, #13#10, #10, [rfReplaceAll]);
  Result := StringReplace(Result, #13, #10, [rfReplaceAll]);
end;

function NormalizeInput(const S: string): string; inline;
begin
  Result := StringReplace(NormalizeNewlines(S), #0, #$FFFD, [rfReplaceAll]);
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

// WHATWG script data: find `</script` closing tag honoring script data
// escaped (`<!--` ... `-->`) and script data double escaped (`<script` ...
// `</script>`) states. Returns index of '<' of the appropriate end tag, or L+1.
// Content itself is emitted verbatim; only the end is located.
function FindScriptEnd(const S: string; const AStart, L: Integer; const ATagName: string = 'script'): Integer;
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
  Result := L + 1;
end;

procedure AppendTokenized(var Tokens: TArray<TGpHtmlToken>; const ASource: string);
var
  SubTokens: TArray<TGpHtmlToken>;
begin
  if ASource = '' then Exit;
  SubTokens := TGpHtmlTokenizer.Tokenize(ASource);
  for var T in SubTokens do
    if T.Kind <> gpHtmlEOF then
      AddToken(Tokens, T);
end;

function TokenizeData(const AInput: string; out AErrors: TArray<TGpHtmlParseError>): TArray<TGpHtmlToken>; forward;

function TokenizeInitialState(const ASource: string; const AInitialState: TGpHtmlTokenizerState;
  const AAppropriateEndTag: string; out AErrors: TArray<TGpHtmlParseError>): TArray<TGpHtmlToken>;
var
  S, Content, Remainder, AppropriateEndTag: string;
  L, MatchingStart, GtPos: Integer;
  MatchingComplete: Boolean;
  Token: TGpHtmlToken;
begin
  Result := nil;
  AErrors := nil;
  if AInitialState = gpHtmlStateData then
  begin
    Result := TokenizeData(ASource, AErrors);
    Exit;
  end;
  if AInitialState = gpHtmlStateCDataSection then
    S := NormalizeNewlines(ASource)   // CDATA emits NULL as-is
  else
    S := NormalizeInput(ASource);

  if AInitialState = gpHtmlStatePlaintext then
  begin
    if S <> '' then
    begin
      Token := TGpHtmlToken.Text(S);
      AddToken(Result, Token);
    end;
    Token.Kind := gpHtmlEOF;
    Token.Name := '';
    Token.Data := '';
    Token.Attributes := nil;
    Token.SelfClosing := False;
    Token.Source := '';
    AddToken(Result, Token);
    Exit;
  end;

  if AInitialState = gpHtmlStateCDataSection then
  begin
    MatchingStart := Pos(']]>', S, 1);
    if MatchingStart = 0 then
    begin
      Content := S;
      Remainder := '';
    end
    else
    begin
      Content := Copy(S, 1, MatchingStart - 1);
      Remainder := Copy(S, MatchingStart + 3, Length(S));
    end;
    if Content <> '' then
      AddToken(Result, TGpHtmlToken.Text(Content));
    AppendTokenized(Result, Remainder);
    Token.Kind := gpHtmlEOF;
    Token.Name := '';
    Token.Data := '';
    Token.Attributes := nil;
    Token.SelfClosing := False;
    Token.Source := '';
    AddToken(Result, Token);
    Exit;
  end;

  L := Length(S);
  AppropriateEndTag := LowerCase(AAppropriateEndTag);
  MatchingStart := L + 1;
  if (AppropriateEndTag <> '') and (L > 0) then
  begin
    if AInitialState = gpHtmlStateScriptData then
      MatchingStart := FindScriptEnd(S, 1, L, AppropriateEndTag)
    else
      MatchingStart := FindClosingTag(S, 1, L, AppropriateEndTag);
  end;

  GtPos := 0;
  MatchingComplete := MatchingStart <= L;
  if MatchingComplete then
  begin
    GtPos := Pos('>', S, MatchingStart + 2 + Length(AppropriateEndTag));
    if GtPos = 0 then
      MatchingComplete := False;
  end;
  if MatchingStart <= L then
    Content := Copy(S, 1, MatchingStart - 1)
  else
    Content := S;

  if Content <> '' then
  begin
    Token := TGpHtmlToken.Text(Content);
    if AInitialState = gpHtmlStateRcdata then
      Token.Data := TGpHtmlEntities.DecodeText(Content);   // RCDATA character refs
    AddToken(Result, Token);
  end;

  if MatchingComplete then
  begin
    Token.Kind := gpHtmlEndTag;
    Token.Name := AppropriateEndTag;
    Token.Data := '';
    Token.Attributes := nil;
    Token.SelfClosing := False;
    Token.Source := '';
    AddToken(Result, Token);
    Remainder := Copy(S, GtPos + 1, Length(S));
    AppendTokenized(Result, Remainder);
  end;

  Token.Kind := gpHtmlEOF;
  Token.Name := '';
  Token.Data := '';
  Token.Attributes := nil;
  Token.SelfClosing := False;
  Token.Source := '';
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
    FState: TDataTokenizerState;
    FTokens: TArray<TGpHtmlToken>;
    FErrors: TArray<TGpHtmlParseError>;
    FText: string;
    FToken: TGpHtmlToken;
    FAttrs: TArray<TGpHtmlAttribute>;
    FTagName, FAttrName, FAttrValue: string;
    FAttrHasValue, FAttrActive, FSelfClosing, FIsEndTag: Boolean;
    FForeignDepth: Integer;
    procedure AddError(const ACode: string; AOffset: Integer);
    procedure Emit(const AToken: TGpHtmlToken);
    procedure FlushText;
    procedure BeginTag(const AEndTag: Boolean);
    procedure BeginAttr;
    procedure CommitAttr;
    procedure EmitTag;
    procedure EmitComment;
    procedure EmitDoctype;
    procedure EmitPI;
    procedure AfterStartTag;
    function MatchesAt(const AText: string; const AOffset: Integer): Boolean;
    procedure HandleEOF;
    procedure Run;
  public
    constructor Create(const AInput: string);
    function Execute: TArray<TGpHtmlToken>;
    property Errors: TArray<TGpHtmlParseError> read FErrors;
  end;

constructor TDataTokenizer.Create(const AInput: string);
begin
  inherited Create;
  FS := NormalizeNewlines(AInput);
  FL := Length(FS);
  FI := 1;
  FState := dsData;
  FTokens := nil;
  FErrors := nil;
  FText := '';
  FToken := NewToken;
  FAttrs := nil;
  FTagName := '';
  FAttrName := '';
  FAttrValue := '';
  FAttrHasValue := False;
  FAttrActive := False;
  FSelfClosing := False;
  FIsEndTag := False;
  FForeignDepth := 0;
end;

procedure TDataTokenizer.AddError(const ACode: string; AOffset: Integer);
var
  I, Line, Col: Integer;
begin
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
  SetLength(FErrors, Length(FErrors) + 1);
  FErrors[High(FErrors)].Code := ACode;
  FErrors[High(FErrors)].Offset := AOffset;
  FErrors[High(FErrors)].Line := Line;
  FErrors[High(FErrors)].Column := Col;
end;

procedure TDataTokenizer.Emit(const AToken: TGpHtmlToken);
begin
  SetLength(FTokens, Length(FTokens) + 1);
  FTokens[High(FTokens)] := AToken;
end;

procedure TDataTokenizer.FlushText;
begin
  if FText <> '' then
  begin
    Emit(TGpHtmlToken.Text(TGpHtmlEntities.DecodeText(FText)));
    FText := '';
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
begin
  if FAttrActive then
  begin
    AddAttribute(FAttrs, FAttrName, TGpHtmlEntities.DecodeAttribute(FAttrValue), FAttrHasValue);
    FAttrActive := False;
  end;
end;

procedure TDataTokenizer.AfterStartTag;
var
  CloseAt: Integer;
  Content: string;
begin
  if SameText(FTagName, 'plaintext') then
  begin
    if FI <= FL then
      Emit(TGpHtmlToken.Text(Copy(FS, FI, FL - FI + 1)));
    FI := FL + 1;
    Exit;
  end;
  if SameText(FTagName, 'script') then
  begin
    CloseAt := FindScriptEnd(FS, FI, FL);
    if CloseAt > FI then
      Emit(TGpHtmlToken.Text(Copy(FS, FI, CloseAt - FI)));
    FI := CloseAt;
    Exit;
  end;
  if IsRawTextName(FTagName) or ((FForeignDepth = 0) and IsRcdataName(FTagName)) then
  begin
    CloseAt := FindClosingTag(FS, FI, FL, FTagName);
    if CloseAt > FI then
    begin
      Content := Copy(FS, FI, CloseAt - FI);
      if IsRcdataName(FTagName) then
        Content := TGpHtmlEntities.DecodeText(Content);
      Emit(TGpHtmlToken.Text(Content));
    end;
    FI := CloseAt;
  end;
end;

procedure TDataTokenizer.EmitTag;
begin
  CommitAttr;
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
        FText := FText + '<';
        FlushText;
      end;
    dsEndTagOpen:
      begin
        AddError('eof-before-tag-name', FI);
        FText := FText + '</';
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
      AddError('eof-in-processing-instruction', FI);
  end;
  Token := NewToken;
  Token.Kind := gpHtmlEOF;
  Emit(Token);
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
    if FI > FL then
    begin
      HandleEOF;
      Break;
    end;
    C := FS[FI];
    Reconsume := False;
    case FState of
      dsData:
        if C = '<' then
        begin
          FlushText;
          FState := dsTagOpen;
        end
        else if C = #0 then
        begin
          // Data state emits the NULL as-is (unlike RCDATA/RAWTEXT/comments).
          AddError('unexpected-null-character', FI);
          FText := FText + C;
        end
        else
          FText := FText + C;

      dsTagOpen:
        if C = '!' then
          FState := dsMarkupDeclarationOpen
        else if C = '/' then
          FState := dsEndTagOpen
        else if C = '?' then
        begin
          if (FI + 1 > FL) or IsAsciiAlpha(FS[FI + 1]) then
          begin
            FToken := NewToken;
            FState := dsPiTarget;
          end
          else
          begin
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
          AddError('invalid-first-character-of-tag-name', FI);
          FText := FText + '<';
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
          CommitAttr;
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
          FAttrName := FAttrName + C;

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
          FState := dsAttrValueDouble
        else if C = '''' then
          FState := dsAttrValueSingle
        else if C = '>' then
        begin
          AddError('missing-attribute-value', FI);
          Inc(FI);
          EmitTag;
          Continue;
        end
        else
        begin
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
            T := NewToken;
            T.Kind := gpHtmlCData;
            if ClosePos = 0 then
            begin
              T.Data := Copy(FS, FI, FL - FI + 1);
              FI := FL + 1;
            end
            else
            begin
              T.Data := Copy(FS, FI, ClosePos - FI);
              FI := ClosePos + 3;
            end;
            Emit(T);
            FState := dsData;
          end
          else
          begin
            AddError('cdata-in-html-content', FI);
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
        if IsSpace(C) then
          FState := dsPiBeforeData
        else if (C = '>') or (C = '?') then
        begin
          FState := dsPiData;
          Reconsume := True;
        end
        else if C = #0 then
        begin
          AddError('unexpected-null-character', FI);
          FToken.Name := FToken.Name + GpHtmlReplacementChar;
        end
        else
          FToken.Name := FToken.Name + C;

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
  Result := FTokens;
end;

function TokenizeData(const AInput: string; out AErrors: TArray<TGpHtmlParseError>): TArray<TGpHtmlToken>;
var
  Tokenizer: TDataTokenizer;
begin
  AErrors := nil;
  Tokenizer := TDataTokenizer.Create(AInput);
  try
    Result := Tokenizer.Execute;
    AErrors := Tokenizer.Errors;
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
end;

procedure TGpHtmlTokenizer.SetState(const AState: TGpHtmlTokenizerState);
begin
  FState := AState;
end;

procedure TGpHtmlTokenizer.SetAppropriateEndTag(const ATagName: string);
begin
  FAppropriateEndTag := LowerCase(ATagName);
end;

function TGpHtmlTokenizer.Feed(const AChunk: string): TArray<TGpHtmlToken>;
begin
  FSource := FSource + AChunk;
  Result := nil;   // output is emitted at EOF; chunk boundaries are transparent
end;

function TGpHtmlTokenizer.EOF: TArray<TGpHtmlToken>;
begin
  Result := TokenizeInitialState(FSource, FState, FAppropriateEndTag, FErrors);
end;

end.

