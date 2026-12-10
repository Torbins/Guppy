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

  TGpHtmlTokenizer = record
  private
    FSource: string;
    FState: TGpHtmlTokenizerState;
    FAppropriateEndTag: string;
  public
    class operator Initialize(out Dest: TGpHtmlTokenizer);
    class function Tokenize(const ASource: string): TArray<TGpHtmlToken>; static;
    { Chunk-safe input + explicit content-model selection. Feed accumulates
      complete chunks; EOF emits the accumulated source and the EOF token. }
    procedure Reset;
    procedure SetState(const AState: TGpHtmlTokenizerState);
    procedure SetAppropriateEndTag(const ATagName: string);
    function Feed(const AChunk: string): TArray<TGpHtmlToken>;
    function EOF: TArray<TGpHtmlToken>;
    property State: TGpHtmlTokenizerState read FState;
    property AppropriateEndTag: string read FAppropriateEndTag;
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

procedure ParseDoctype(const AData: string; out AName, APublicId, ASystemId: string; out AForceQuirks: Boolean);
var
  S: string;
  P, N, Start: Integer;

  procedure SkipSpace;
  begin
    while (P <= N) and IsSpace(S[P]) do
      Inc(P);
  end;

  function ReadQuotedOrWord: string;
  var
    Q: Char;
    QStart: Integer;
  begin
    SkipSpace;
    if P > N then
      Exit('');
    if (S[P] = '''') or (S[P] = '"') then
    begin
      Q := S[P];
      Inc(P);
      QStart := P;
      while (P <= N) and (S[P] <> Q) do
        Inc(P);
      Result := Copy(S, QStart, P - QStart);
      if P <= N then
        Inc(P);
    end
    else
    begin
      QStart := P;
      while (P <= N) and not IsSpace(S[P]) do
        Inc(P);
      Result := Copy(S, QStart, P - QStart);
    end;
  end;

begin
  S := AData;
  N := Length(S);
  P := 1;
  AName := '';
  APublicId := '';
  ASystemId := '';
  AForceQuirks := False;

  SkipSpace;
  Start := P;
  while (P <= N) and not IsSpace(S[P]) do
    Inc(P);
  AName := LowerCase(Copy(S, Start, P - Start));
  if AName = '' then
    AForceQuirks := True;

  SkipSpace;
  if P <= N then
  begin
    var KWStart := P;
    while (P <= N) and not IsSpace(S[P]) do
      Inc(P);
    var KW := Copy(S, KWStart, P - KWStart);
    if SameText(KW, 'PUBLIC') then
    begin
      APublicId := ReadQuotedOrWord;
      if APublicId = '' then
        AForceQuirks := True;
      // system id optional after public id
      SkipSpace;
      if (P <= N) and ((S[P] = '''') or (S[P] = '"')) then
      begin
        ASystemId := ReadQuotedOrWord;
        if ASystemId = '' then
          AForceQuirks := True;
      end;
    end
    else if SameText(KW, 'SYSTEM') then
    begin
      ASystemId := ReadQuotedOrWord;
      if ASystemId = '' then
        AForceQuirks := True;
    end
    else
      AForceQuirks := True;   // unexpected keyword
  end;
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
end;

function NormalizeInput(const S: string): string; inline;
begin
  Result := StringReplace(S, #0, #$FFFD, [rfReplaceAll]);   // WHATWG input preprocessing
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
    Result := (Pos > L) or IsSpace(S[Pos]) or (S[Pos] = '/') or (S[Pos] = '>');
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

function TokenizeInitialState(const ASource: string; const AInitialState: TGpHtmlTokenizerState;
  const AAppropriateEndTag: string): TArray<TGpHtmlToken>;
var
  S, Content, Remainder, AppropriateEndTag: string;
  L, MatchingStart, GtPos: Integer;
  MatchingComplete: Boolean;
  Token: TGpHtmlToken;
begin
  Result := nil;
  if (AInitialState = gpHtmlStateRcdata) or (AInitialState = gpHtmlStateRawText) or
     (AInitialState = gpHtmlStateScriptData) or (AInitialState = gpHtmlStatePlaintext) then
    S := NormalizeInput(ASource)
  else
    S := ASource;
  if AInitialState = gpHtmlStateData then
  begin
    Result := TGpHtmlTokenizer.Tokenize(S);
    Exit;
  end;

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

function ReadName(const S: string; var I: Integer; const L: Integer): string;
var
  Start: Integer;
begin
  Start := I;
  while (I <= L) and IsNameChar(S[I]) do
    Inc(I);
  Result := LowerCase(Copy(S, Start, I - Start));
end;

function ParseAttributes(const S: string; var I: Integer; const L: Integer; out SelfClosing: Boolean): TArray<TGpHtmlAttribute>;
var
  AttrName, AttrValue, Quote: string;
  HasValue: Boolean;
begin
  Result := nil;
  SelfClosing := False;
  while I <= L do
  begin
    while (I <= L) and IsSpace(S[I]) do
      Inc(I);
    if I > L then
      Break;
    if S[I] = '>' then
    begin
      Inc(I);
      Break;
    end;
    if (S[I] = '/') and (I + 1 <= L) and (S[I + 1] = '>') then
    begin
      SelfClosing := True;
      Inc(I, 2);
      Break;
    end;
    if S[I] = '/' then
    begin
      Inc(I);
      Continue;
    end;
    AttrName := ReadName(S, I, L);
    if AttrName = '' then
    begin
      Inc(I);
      Continue;
    end;
    while (I <= L) and IsSpace(S[I]) do
      Inc(I);
    HasValue := False;
    AttrValue := '';
    if (I <= L) and (S[I] = '=') then
    begin
      HasValue := True;
      Inc(I);
      while (I <= L) and IsSpace(S[I]) do
        Inc(I);
      if I <= L then
      begin
        if (S[I] = '''') or (S[I] = '"') then
        begin
          Quote := S[I];
          Inc(I);
          var ValueStart := I;
          while (I <= L) and (S[I] <> Quote[1]) do
            Inc(I);
          AttrValue := Copy(S, ValueStart, I - ValueStart);
          if I <= L then
            Inc(I);
        end
        else
        begin
          var ValueStart := I;
          while (I <= L) and not IsSpace(S[I]) and (S[I] <> '>') and not ((S[I] = '/') and (I + 1 <= L) and (S[I + 1] = '>')) do
            Inc(I);
          AttrValue := Copy(S, ValueStart, I - ValueStart);
        end;
      end;
    end;
    // character references in attribute values (WHATWG attribute context rules)
    AddAttribute(Result, AttrName, TGpHtmlEntities.DecodeAttribute(AttrValue), HasValue);
  end;
end;

class function TGpHtmlTokenizer.Tokenize(const ASource: string): TArray<TGpHtmlToken>;
var
  S: string;
  L, I, StartPos, ClosePos, NameStart, ForeignDepth: Integer;
  Name, Data: string;
  SelfClosing: Boolean;
  Attrs: TArray<TGpHtmlAttribute>;
  Token: TGpHtmlToken;
begin
  Result := nil;
  S := ASource;
  L := Length(S);
  I := 1;
  ForeignDepth := 0;
  while I <= L do
  begin
    if S[I] <> '<' then
    begin
      StartPos := I;
      while (I <= L) and (S[I] <> '<') do
        Inc(I);
      AddText(Result, S, StartPos, I);
      Continue;
    end;

    if StartsWith(S, '<!--', I) then
    begin
      if (I + 4 <= L) and (S[I + 4] = '>') then
      begin
        Token.Kind := gpHtmlComment;
        Token.Data := '';
        Token.Source := Copy(S, I, 5);
        AddToken(Result, Token);
        I := I + 5;
        Continue;
      end;
      if (I + 5 <= L) and (S[I + 4] = '-') and (S[I + 5] = '>') then
      begin
        Token.Kind := gpHtmlComment;
        Token.Data := '';
        Token.Source := Copy(S, I, 6);
        AddToken(Result, Token);
        I := I + 6;
        Continue;
      end;
      StartPos := I + 4;
      ClosePos := Pos('-->', S, StartPos);
      if ClosePos = 0 then
        ClosePos := L + 1;
      Token := TGpHtmlToken.Text('');
      Token.Kind := gpHtmlComment;
      Token.Data := Copy(S, StartPos, ClosePos - StartPos);
      Token.Source := Copy(S, I, (ClosePos + 3) - I);
      AddToken(Result, Token);
      I := ClosePos + 3;
      Continue;
    end;

    if StartsWith(S, '<![CDATA[', I) then
    begin
      StartPos := I + 9;
      ClosePos := Pos(']]>', S, StartPos);
      if ClosePos = 0 then
        ClosePos := L + 1;
      Token.Kind := gpHtmlCData;
      Token.Data := Copy(S, StartPos, ClosePos - StartPos);
      Token.Source := Copy(S, I, (ClosePos + 3) - I);
      AddToken(Result, Token);
      I := ClosePos + 3;
      Continue;
    end;

    if StartsWith(S, '<!DOCTYPE', I) or StartsWith(S, '<!doctype', I) then
    begin
      StartPos := I;
      ClosePos := Pos('>', S, I + 9);
      if ClosePos = 0 then
        ClosePos := L;
      Data := Copy(S, I + 9, ClosePos - (I + 9));
      Token.Kind := gpHtmlDoctype;
      Token.Data := Trim(Data);
      ParseDoctype(Data, Name, Token.PublicId, Token.SystemId, Token.ForceQuirks);
      Token.Name := Name;   // lowercased
      Token.Source := Copy(S, I, ClosePos - I + 1);
      AddToken(Result, Token);
      I := ClosePos + 1;
      Continue;
    end;

    if StartsWith(S, '<!', I) then
    begin
      ClosePos := Pos('>', S, I + 2);
      if ClosePos = 0 then
        ClosePos := L;
      Token.Kind := gpHtmlComment;   // bogus comment (not doctype/CDATA/markup declaration)
      Token.Data := Copy(S, I + 2, ClosePos - (I + 2));
      Token.Source := Copy(S, I, ClosePos - I + 1);
      AddToken(Result, Token);
      I := ClosePos + 1;
      Continue;
    end;

    if StartsWith(S, '<?', I) then
    begin
      ClosePos := Pos('>', S, I + 2);
      if ClosePos = 0 then
        ClosePos := L;
      Token.Kind := gpHtmlProcessingInstruction;
      Token.Data := Copy(S, I + 2, ClosePos - (I + 2));
      Token.Source := Copy(S, I, ClosePos - I + 1);
      AddToken(Result, Token);
      I := ClosePos + 1;
      Continue;
    end;

    if (I + 2 <= L) and StartsWith(S, '</', I) and (S[I + 2] = '>') then
    begin
      I := I + 3;   // </> produces no token
      Continue;
    end;

    if StartsWith(S, '</', I) then
    begin
      NameStart := I + 2;
      while (NameStart <= L) and IsSpace(S[NameStart]) do
        Inc(NameStart);
      var NamePos := NameStart;
      Name := ReadName(S, NamePos, L);
      ClosePos := Pos('>', S, NamePos);
      if ClosePos = 0 then
        ClosePos := L + 1;
      Token.Kind := gpHtmlEndTag;
      Token.Name := Name;
      Token.Source := Copy(S, I, ClosePos - I + 1);
      AddToken(Result, Token);
      I := ClosePos + 1;
      if (ForeignDepth > 0) and ((Name = 'svg') or (Name = 'math')) then
        Dec(ForeignDepth);
      Continue;
    end;

    if (I + 1 <= L) and IsNameStart(S[I + 1]) then
    begin
      var NamePos := I + 1;
      Name := ReadName(S, NamePos, L);
      Attrs := ParseAttributes(S, NamePos, L, SelfClosing);
      Token.Kind := gpHtmlStartTag;
      Token.Name := Name;
      Token.Attributes := Attrs;
      Token.SelfClosing := SelfClosing;
      Token.Source := '';
      AddToken(Result, Token);
      I := NamePos;
      if not SelfClosing and ((Name = 'svg') or (Name = 'math')) then
        Inc(ForeignDepth);

      // HTML5 content-model states: raw text / script / plaintext
      if not SelfClosing then
      begin
        if SameText(Name, 'plaintext') then
        begin
          // everything to EOF is character data
          Token.Kind := gpHtmlText;
          Token.Name := '';
          Token.Data := Copy(S, I, L - I + 1);
          Token.Attributes := nil;
          Token.SelfClosing := False;
          Token.Source := '';
          AddToken(Result, Token);
          I := L + 1;
          Continue;
        end;

        if SameText(Name, 'script') then
        begin
          // script data (+ escaped/double-escaped) until matching </script>
          var CloseAt := FindScriptEnd(S, I, L);
          Token.Kind := gpHtmlText;
          Token.Name := '';
          Token.Data := Copy(S, I, CloseAt - I);
          Token.Attributes := nil;
          Token.SelfClosing := False;
          Token.Source := '';
          AddToken(Result, Token);
          I := CloseAt;
          Continue;
        end;

        if IsRawTextName(Name) or ((ForeignDepth = 0) and IsRcdataName(Name)) then
        begin
          var CloseAt := FindClosingTag(S, I, L, Name);
          Token.Kind := gpHtmlText;
          Token.Name := '';
          if IsRcdataName(Name) then
            Token.Data := TGpHtmlEntities.DecodeText(Copy(S, I, CloseAt - I))   // RCDATA: character refs
          else
            Token.Data := Copy(S, I, CloseAt - I);   // RAWTEXT: no character refs
          Token.Attributes := nil;
          Token.SelfClosing := False;
          Token.Source := '';
          AddToken(Result, Token);
          I := CloseAt;
          Continue;
        end;
      end;

      Continue;
    end;

    AddText(Result, S, I, I + 1);
    Inc(I);
  end;

  Token.Kind := gpHtmlEOF;
  Token.Name := '';
  Token.Data := '';
  Token.Attributes := nil;
  Token.SelfClosing := False;
  Token.Source := '';
  AddToken(Result, Token);
end;

procedure TGpHtmlTokenizer.Reset;
begin
  FSource := '';
  FState := gpHtmlStateData;
  FAppropriateEndTag := '';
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
  Result := TokenizeInitialState(FSource, FState, FAppropriateEndTag);
end;

end.

