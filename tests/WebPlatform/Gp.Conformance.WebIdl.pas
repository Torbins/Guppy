{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

unit Gp.Conformance.WebIdl;

// Test-support WebIDL reader (PLAN W0). Not engine code and not a binding
// generator: it extracts definitions and member names so tests can check
// presence of WebIDL-declared members on Delphi types via RTTI.
//
// Covers the WebIDL definition forms used by firefox/dom/webidl: interface
// (incl. partial, inheritance), interface mixin + includes, callback
// interface, callback, namespace, dictionary (incl. partial, inheritance,
// required fields), enum, typedef; members attribute (static/readonly/
// inherit/stringifier), operation (static, special getter/setter/deleter/
// legacycaller, named or unnamed), const, constructor, iterable/async
// iterable, maplike/setlike, bare stringifier. Gecko preprocessor lines
// (#ifdef/#endif) are skipped, so both branches are read. Extended
// attributes are kept as raw text items (e.g. 'Func="X"', 'ChromeOnly').
//
// Manifest = webidl/COVERAGE.md: '## Imported', '## W<n> ...',
// '## Deferred', '## Excluded' and '## Type map' headings; names are the
// whitespace-separated words inside ``` blocks under those headings.

{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}

interface

uses
  System.SysUtils, System.Classes;

type
  TGpIdlDefKind = (gpIdlInterface, gpIdlMixin, gpIdlCallbackInterface,
    gpIdlNamespace, gpIdlDictionary, gpIdlEnum, gpIdlCallback, gpIdlTypedef,
    gpIdlIncludes);

  TGpIdlMemberKind = (gpIdlAttribute, gpIdlOperation, gpIdlConst,
    gpIdlConstructor, gpIdlIterable, gpIdlAsyncIterable, gpIdlMaplike,
    gpIdlSetlike, gpIdlStringifier, gpIdlField, gpIdlEnumValue);

  TGpIdlMember = record
    Kind: TGpIdlMemberKind;
    Name: string; // '' for unnamed special operations and declarations
    ExtAttrs: TArray<string>;
    IsStatic: Boolean;
    IsReadonly: Boolean;
    IsSpecial: Boolean; // getter/setter/deleter/legacycaller
    IsRequired: Boolean;
  end;

  TGpIdlDefinition = record
    Kind: TGpIdlDefKind;
    Name: string;
    Inherits: string; // parent interface/dictionary; for includes: the mixin
    IsPartial: Boolean;
    ExtAttrs: TArray<string>;
    Members: TArray<TGpIdlMember>;
    SourceFile: string;
  end;

  TGpIdlParseResult = record
    Definitions: TArray<TGpIdlDefinition>;
    Errors: TArray<string>;
  end;

  TGpIdlManifestEntry = record
    Name: string;
    Value: string; // group ('imported', 'W1', 'deferred', 'excluded') or Delphi type
  end;

  TGpIdlManifest = record
    Entries: TArray<TGpIdlManifestEntry>;
    TypeMap: TArray<TGpIdlManifestEntry>;
    Errors: TArray<string>;
    function GroupOf(const AName: string): string;
    function DelphiTypeFor(const AIdlName: string): string;
    function NamesInGroup(const AGroup: string): TArray<string>;
  end;

function GpParseWebIdl(const ASource, AFileName: string): TGpIdlParseResult;
function GpParseWebIdlFile(const APath: string): TGpIdlParseResult;
function GpIdlHasExtAttr(const AExtAttrs: TArray<string>; const AName: string): Boolean;
// True for members/definitions exposed only to Gecko chrome, privileged
// callers, tests or extensions (rule list documented in webidl/COVERAGE.md).
function GpIdlIsGeckoSpecific(const AExtAttrs: TArray<string>): Boolean;
// Member-level rule: GpIdlIsGeckoSpecific on its ext attrs, or a Firefox
// vendor-prefixed name (moz*/Moz*; W1 decision).
function GpIdlIsGeckoSpecificMember(const AMember: TGpIdlMember): Boolean;
function GpLoadWebIdlManifest(const APath: string): TGpIdlManifest;

implementation

type
  TTokKind = (tkIdent, tkNumber, tkString, tkPunct);

  TTok = record
    Kind: TTokKind;
    Start: Integer;
    Len: Integer;
    Line: Integer;
  end;

  TIdlParser = record
    Src: string;
    FileName: string;
    Toks: TArray<TTok>;
    Count: Integer;
    P: Integer;
    Res: TGpIdlParseResult;
    procedure Lex;
    function Text(I: Integer): string;
    function Is_(I: Integer; const S: string): Boolean;
    function IsIdent(I: Integer): Boolean;
    procedure Error(I: Integer; const AMsg: string);
    function MatchClose(I, ALimit: Integer): Integer;
    function SkipToSemicolon(I: Integer): Integer;
    function ParseExtAttrs: TArray<string>;
    function SkipType(I, ALimit: Integer): Integer;
    procedure AddDef(const ADef: TGpIdlDefinition);
    procedure ParseBody(var ADef: TGpIdlDefinition);
    function ClassifyMember(A, B: Integer; ADefKind: TGpIdlDefKind;
      const AExt: TArray<string>; out AMember: TGpIdlMember): Boolean;
    procedure ParseEnumBody(var ADef: TGpIdlDefinition);
    procedure ParseDefinitions;
  end;

// WebIDL escaped identifiers: a leading underscore is not part of the name.
function IdlUnescape(const S: string): string;
begin
  if (S <> '') and (S[1] = '_') then
    Result := Copy(S, 2, MaxInt)
  else
    Result := S;
end;

procedure AppendStr(var AList: TArray<string>; const S: string);
begin
  SetLength(AList, Length(AList) + 1);
  AList[High(AList)] := S;
end;

{ TIdlParser }

procedure TIdlParser.Lex;
var
  I, N, Line, S: Integer;
  C: Char;
  AtLineStart: Boolean;

  procedure Push(AKind: TTokKind; AStart, ALen: Integer);
  begin
    if Count = Length(Toks) then
      SetLength(Toks, Count * 2 + 64);
    Toks[Count].Kind := AKind;
    Toks[Count].Start := AStart;
    Toks[Count].Len := ALen;
    Toks[Count].Line := Line;
    Inc(Count);
  end;

  function IsIdStart(Ch: Char): Boolean; inline;
  begin
    Result := CharInSet(Ch, ['A'..'Z', 'a'..'z', '_']);
  end;

  function IsIdChar(Ch: Char): Boolean; inline;
  begin
    Result := CharInSet(Ch, ['A'..'Z', 'a'..'z', '0'..'9', '_', '-']);
  end;

begin
  Count := 0;
  N := Length(Src);
  I := 1;
  Line := 1;
  AtLineStart := True;
  while I <= N do
  begin
    C := Src[I];
    if C = #10 then
    begin
      Inc(Line);
      AtLineStart := True;
      Inc(I);
      Continue;
    end;
    if CharInSet(C, [' ', #9, #13, #12]) then
    begin
      Inc(I);
      Continue;
    end;
    if AtLineStart and (C = '#') then
    begin
      // Gecko preprocessor directive: skip the whole line.
      while (I <= N) and (Src[I] <> #10) do
        Inc(I);
      Continue;
    end;
    AtLineStart := False;
    if (C = '/') and (I < N) and (Src[I + 1] = '/') then
    begin
      while (I <= N) and (Src[I] <> #10) do
        Inc(I);
      Continue;
    end;
    if (C = '/') and (I < N) and (Src[I + 1] = '*') then
    begin
      Inc(I, 2);
      while (I <= N) and not ((Src[I] = '*') and (I < N) and (Src[I + 1] = '/')) do
      begin
        if Src[I] = #10 then
          Inc(Line);
        Inc(I);
      end;
      Inc(I, 2);
      Continue;
    end;
    S := I;
    if IsIdStart(C) or ((C = '-') and (I < N) and IsIdStart(Src[I + 1])) then
    begin
      Inc(I);
      while (I <= N) and IsIdChar(Src[I]) do
        Inc(I);
      Push(tkIdent, S, I - S);
    end
    else if CharInSet(C, ['0'..'9']) or
      (CharInSet(C, ['-', '.']) and (I < N) and CharInSet(Src[I + 1], ['0'..'9'])) then
    begin
      Inc(I);
      while (I <= N) and (CharInSet(Src[I], ['0'..'9', 'A'..'Z', 'a'..'z', '.']) or
        (CharInSet(Src[I], ['+', '-']) and CharInSet(Src[I - 1], ['e', 'E']))) do
        Inc(I);
      Push(tkNumber, S, I - S);
    end
    else if C = '"' then
    begin
      Inc(I);
      while (I <= N) and (Src[I] <> '"') do
        Inc(I);
      Inc(I);
      Push(tkString, S, I - S);
    end
    else if (C = '.') and (I + 2 <= N) and (Src[I + 1] = '.') and (Src[I + 2] = '.') then
    begin
      Inc(I, 3);
      Push(tkPunct, S, 3);
    end
    else
    begin
      Inc(I);
      Push(tkPunct, S, 1);
    end;
  end;
end;

function TIdlParser.Text(I: Integer): string;
begin
  if (I < 0) or (I >= Count) then
    Exit('');
  Result := Copy(Src, Toks[I].Start, Toks[I].Len);
end;

function TIdlParser.Is_(I: Integer; const S: string): Boolean;
var
  K: Integer;
begin
  if (I < 0) or (I >= Count) or (Toks[I].Len <> Length(S)) then
    Exit(False);
  for K := 1 to Length(S) do
    if Src[Toks[I].Start + K - 1] <> S[K] then
      Exit(False);
  Result := True;
end;

function TIdlParser.IsIdent(I: Integer): Boolean;
begin
  Result := (I >= 0) and (I < Count) and (Toks[I].Kind = tkIdent);
end;

procedure TIdlParser.Error(I: Integer; const AMsg: string);
var
  L: Integer;
begin
  if (I >= 0) and (I < Count) then
    L := Toks[I].Line
  else if Count > 0 then
    L := Toks[Count - 1].Line
  else
    L := 0;
  AppendStr(Res.Errors, Format('%s:%d: %s (at "%s")', [FileName, L, AMsg, Text(I)]));
end;

// I is an opening bracket token; returns the index of its matching close
// (counting (), [], {} and <> nesting of the same kind only), or ALimit.
function TIdlParser.MatchClose(I, ALimit: Integer): Integer;
var
  Open, Close: string;
  Depth: Integer;
begin
  Open := Text(I);
  if Open = '(' then Close := ')'
  else if Open = '[' then Close := ']'
  else if Open = '{' then Close := '}'
  else Close := '>';
  Depth := 0;
  while I < ALimit do
  begin
    if Is_(I, Open) then
      Inc(Depth)
    else if Is_(I, Close) then
    begin
      Dec(Depth);
      if Depth = 0 then
        Exit(I);
    end;
    Inc(I);
  end;
  Result := ALimit;
end;

// Index of the next ';' at bracket depth 0 (or Count).
function TIdlParser.SkipToSemicolon(I: Integer): Integer;
var
  Depth: Integer;
begin
  Depth := 0;
  while I < Count do
  begin
    if Is_(I, '(') or Is_(I, '[') or Is_(I, '{') then
      Inc(Depth)
    else if Is_(I, ')') or Is_(I, ']') or Is_(I, '}') then
    begin
      if Depth = 0 then
        Exit(I);
      Dec(Depth);
    end
    else if Is_(I, ';') and (Depth = 0) then
      Exit(I);
    Inc(I);
  end;
  Result := Count;
end;

function TIdlParser.ParseExtAttrs: TArray<string>;
var
  E, I, Depth: Integer;
  Item: string;
begin
  Result := nil;
  while Is_(P, '[') do
  begin
    E := MatchClose(P, Count);
    Item := '';
    Depth := 0;
    for I := P + 1 to E - 1 do
    begin
      if Is_(I, '(') or Is_(I, '[') then
        Inc(Depth)
      else if Is_(I, ')') or Is_(I, ']') then
        Dec(Depth);
      if Is_(I, ',') and (Depth = 0) then
      begin
        if Item <> '' then
          AppendStr(Result, Item);
        Item := '';
      end
      else
      begin
        if (Item <> '') and IsIdent(I) and IsIdent(I - 1) then
          Item := Item + ' ';
        Item := Item + Text(I);
      end;
    end;
    if Item <> '' then
      AppendStr(Result, Item);
    P := E + 1;
  end;
end;

// Skips one WebIDL type starting at I; returns the index after it.
function TIdlParser.SkipType(I, ALimit: Integer): Integer;
var
  WasLong: Boolean;
begin
  while (I < ALimit) and Is_(I, '[') do
    I := MatchClose(I, ALimit) + 1;
  if I >= ALimit then
    Exit(I);
  if Is_(I, '(') then
    I := MatchClose(I, ALimit) + 1
  else
  begin
    if Is_(I, 'unsigned') or Is_(I, 'unrestricted') then
      Inc(I);
    WasLong := Is_(I, 'long');
    Inc(I);
    if WasLong and Is_(I, 'long') then
      Inc(I);
    if Is_(I, '<') then
      I := MatchClose(I, ALimit) + 1;
  end;
  while (I < ALimit) and Is_(I, '?') do
    Inc(I);
  Result := I;
end;

procedure TIdlParser.AddDef(const ADef: TGpIdlDefinition);
begin
  SetLength(Res.Definitions, Length(Res.Definitions) + 1);
  Res.Definitions[High(Res.Definitions)] := ADef;
end;

function TIdlParser.ClassifyMember(A, B: Integer; ADefKind: TGpIdlDefKind;
  const AExt: TArray<string>; out AMember: TGpIdlMember): Boolean;
var
  I, K, OpenParen, AfterType: Integer;
begin
  AMember := Default(TGpIdlMember);
  AMember.ExtAttrs := AExt;
  if A >= B then
    Exit(False);
  if ADefKind = gpIdlDictionary then
  begin
    AMember.Kind := gpIdlField;
    I := A;
    if Is_(I, 'required') then
    begin
      AMember.IsRequired := True;
      Inc(I);
    end;
    AfterType := SkipType(I, B);
    if not IsIdent(AfterType) then
    begin
      Error(AfterType, 'dictionary member name expected');
      Exit(False);
    end;
    AMember.Name := IdlUnescape(Text(AfterType));
    if (AfterType + 1 < B) and not Is_(AfterType + 1, '=') then
      Error(AfterType + 1, 'unexpected token after dictionary member');
    Exit(True);
  end;
  if Is_(A, 'const') then
  begin
    AMember.Kind := gpIdlConst;
    for K := A + 1 to B - 1 do
      if Is_(K, '=') then
      begin
        AMember.Name := IdlUnescape(Text(K - 1));
        Exit(True);
      end;
    Error(A, 'const without value');
    Exit(False);
  end;
  I := A;
  // modifiers
  while I < B do
  begin
    if Is_(I, 'static') then
      AMember.IsStatic := True
    else if Is_(I, 'readonly') then
      AMember.IsReadonly := True
    else if Is_(I, 'inherit') then
      // inherit attribute
    else if Is_(I, 'stringifier') then
      AMember.IsSpecial := True // unnamed stringifier operations are special
    else if Is_(I, 'getter') or Is_(I, 'setter') or Is_(I, 'deleter') or
      Is_(I, 'legacycaller') then
      AMember.IsSpecial := True
    else
      Break;
    Inc(I);
  end;
  if I >= B then
  begin
    if Is_(A, 'stringifier') and (B - A = 1) then
    begin
      AMember.Kind := gpIdlStringifier;
      Exit(True);
    end;
    Error(A, 'empty member');
    Exit(False);
  end;
  if Is_(I, 'attribute') then
  begin
    AMember.Kind := gpIdlAttribute;
    AfterType := SkipType(I + 1, B);
    if not IsIdent(AfterType) or (AfterType <> B - 1) then
    begin
      Error(AfterType, 'attribute name expected');
      Exit(False);
    end;
    AMember.Name := IdlUnescape(Text(AfterType));
    Exit(True);
  end;
  if Is_(I, 'iterable') then
  begin
    AMember.Kind := gpIdlIterable;
    Exit(True);
  end;
  if (Is_(I, 'async') and Is_(I + 1, 'iterable')) or Is_(I, 'async_iterable') then
  begin
    AMember.Kind := gpIdlAsyncIterable;
    Exit(True);
  end;
  if Is_(I, 'maplike') then
  begin
    AMember.Kind := gpIdlMaplike;
    Exit(True);
  end;
  if Is_(I, 'setlike') then
  begin
    AMember.Kind := gpIdlSetlike;
    Exit(True);
  end;
  if Is_(I, 'constructor') and Is_(I + 1, '(') then
  begin
    AMember.Kind := gpIdlConstructor;
    Exit(True);
  end;
  // operation: ReturnType [name] ( args )
  AMember.Kind := gpIdlOperation;
  if not Is_(B - 1, ')') then
  begin
    Error(B - 1, 'operation must end with ")"');
    Exit(False);
  end;
  OpenParen := -1;
  K := I;
  while K < B do
  begin
    if Is_(K, '[') or Is_(K, '<') then
      K := MatchClose(K, B) + 1
    else if Is_(K, '(') then
    begin
      if MatchClose(K, B) = B - 1 then
      begin
        OpenParen := K;
        Break;
      end;
      K := MatchClose(K, B) + 1;
    end
    else
      Inc(K);
  end;
  if OpenParen < 0 then
  begin
    Error(I, 'operation argument list not found');
    Exit(False);
  end;
  AfterType := SkipType(I, OpenParen);
  if AfterType = OpenParen then
  begin
    if not AMember.IsSpecial then
      Error(I, 'unnamed non-special operation');
    Exit(True);
  end;
  if (AfterType = OpenParen - 1) and IsIdent(AfterType) then
  begin
    AMember.Name := IdlUnescape(Text(AfterType));
    Exit(True);
  end;
  Error(AfterType, 'cannot parse operation head');
  Exit(False);
end;

procedure TIdlParser.ParseBody(var ADef: TGpIdlDefinition);
var
  Ext: TArray<string>;
  E: Integer;
  M: TGpIdlMember;
begin
  if not Is_(P, '{') then
  begin
    Error(P, '"{" expected');
    P := SkipToSemicolon(P) + 1;
    Exit;
  end;
  Inc(P);
  while (P < Count) and not Is_(P, '}') do
  begin
    Ext := ParseExtAttrs;
    E := SkipToSemicolon(P);
    if (E >= Count) or not Is_(E, ';') then
    begin
      Error(P, 'member not terminated by ";"');
      P := E;
      Break;
    end;
    if ClassifyMember(P, E, ADef.Kind, Ext, M) then
    begin
      SetLength(ADef.Members, Length(ADef.Members) + 1);
      ADef.Members[High(ADef.Members)] := M;
    end;
    P := E + 1;
  end;
  if not Is_(P, '}') then
    Error(P, '"}" expected');
  Inc(P);
  if Is_(P, ';') then
    Inc(P)
  else
    Error(P, '";" expected after definition body');
end;

procedure TIdlParser.ParseEnumBody(var ADef: TGpIdlDefinition);
var
  M: TGpIdlMember;
begin
  if not Is_(P, '{') then
  begin
    Error(P, '"{" expected after enum name');
    P := SkipToSemicolon(P) + 1;
    Exit;
  end;
  Inc(P);
  while (P < Count) and not Is_(P, '}') do
  begin
    if Toks[P].Kind = tkString then
    begin
      M := Default(TGpIdlMember);
      M.Kind := gpIdlEnumValue;
      M.Name := Copy(Src, Toks[P].Start + 1, Toks[P].Len - 2);
      SetLength(ADef.Members, Length(ADef.Members) + 1);
      ADef.Members[High(ADef.Members)] := M;
    end
    else if not Is_(P, ',') then
      Error(P, 'enum value expected');
    Inc(P);
  end;
  Inc(P);
  if Is_(P, ';') then
    Inc(P)
  else
    Error(P, '";" expected after enum');
end;

procedure TIdlParser.ParseDefinitions;
var
  Ext: TArray<string>;
  Def: TGpIdlDefinition;
  E: Integer;
begin
  P := 0;
  while P < Count do
  begin
    Ext := ParseExtAttrs;
    if P >= Count then
    begin
      Error(P, 'extended attributes without definition');
      Break;
    end;
    Def := Default(TGpIdlDefinition);
    Def.ExtAttrs := Ext;
    Def.SourceFile := FileName;
    if Is_(P, 'partial') then
    begin
      Def.IsPartial := True;
      Inc(P);
    end;
    if Is_(P, 'callback') then
    begin
      Inc(P);
      if Is_(P, 'interface') then
      begin
        Def.Kind := gpIdlCallbackInterface;
        Inc(P);
        Def.Name := IdlUnescape(Text(P));
        Inc(P);
        ParseBody(Def);
      end
      else
      begin
        Def.Kind := gpIdlCallback;
        if Is_(P, 'constructor') then // callback constructor Name = ...
          Inc(P);
        Def.Name := IdlUnescape(Text(P));
        if not Is_(P + 1, '=') then
          Error(P + 1, '"=" expected in callback');
        P := SkipToSemicolon(P) + 1;
      end;
      AddDef(Def);
    end
    else if Is_(P, 'interface') or Is_(P, 'namespace') or Is_(P, 'dictionary') then
    begin
      if Is_(P, 'namespace') then
        Def.Kind := gpIdlNamespace
      else if Is_(P, 'dictionary') then
        Def.Kind := gpIdlDictionary
      else
        Def.Kind := gpIdlInterface;
      Inc(P);
      if (Def.Kind = gpIdlInterface) and Is_(P, 'mixin') then
      begin
        Def.Kind := gpIdlMixin;
        Inc(P);
      end;
      if not IsIdent(P) then
        Error(P, 'definition name expected');
      Def.Name := IdlUnescape(Text(P));
      Inc(P);
      if (Def.Kind = gpIdlInterface) and Is_(P, ';') then
      begin
        // Gecko forward declaration "interface X;": no definition.
        Inc(P);
        Continue;
      end;
      if Is_(P, ':') then
      begin
        Def.Inherits := Text(P + 1);
        Inc(P, 2);
      end;
      ParseBody(Def);
      AddDef(Def);
    end
    else if Is_(P, 'enum') then
    begin
      Def.Kind := gpIdlEnum;
      Def.Name := IdlUnescape(Text(P + 1));
      Inc(P, 2);
      ParseEnumBody(Def);
      AddDef(Def);
    end
    else if Is_(P, 'typedef') then
    begin
      Def.Kind := gpIdlTypedef;
      E := SkipToSemicolon(P);
      Def.Name := IdlUnescape(Text(E - 1));
      P := E + 1;
      AddDef(Def);
    end
    else if IsIdent(P) and Is_(P + 1, 'includes') then
    begin
      Def.Kind := gpIdlIncludes;
      Def.Name := IdlUnescape(Text(P));
      Def.Inherits := Text(P + 2);
      if not Is_(P + 3, ';') then
        Error(P + 3, '";" expected after includes');
      Inc(P, 4);
      AddDef(Def);
    end
    else
    begin
      Error(P, 'unexpected token at top level');
      P := SkipToSemicolon(P) + 1;
    end;
  end;
end;

function GpParseWebIdl(const ASource, AFileName: string): TGpIdlParseResult;
var
  Parser: TIdlParser;
begin
  Parser := Default(TIdlParser);
  Parser.Src := ASource;
  Parser.FileName := AFileName;
  Parser.Lex;
  Parser.ParseDefinitions;
  Result := Parser.Res;
end;

function GpParseWebIdlFile(const APath: string): TGpIdlParseResult;
var
  SL: TStringList;
begin
  SL := TStringList.Create;
  try
    SL.LoadFromFile(APath, TEncoding.UTF8);
    Result := GpParseWebIdl(SL.Text, ExtractFileName(APath));
  finally
    SL.Free;
  end;
end;

function ExtAttrName(const S: string): string;
var
  I: Integer;
begin
  I := 1;
  while (I <= Length(S)) and not CharInSet(S[I], ['=', '(', ' ']) do
    Inc(I);
  Result := Copy(S, 1, I - 1);
end;

function GpIdlHasExtAttr(const AExtAttrs: TArray<string>; const AName: string): Boolean;
var
  S: string;
begin
  for S in AExtAttrs do
    if ExtAttrName(S) = AName then
      Exit(True);
  Result := False;
end;

const
  // Func="..." gate fragments that mean chrome/privileged/test/extension-only
  // exposure in Gecko (documented in webidl/COVERAGE.md, "Gecko-specific").
  GeckoFuncFragments: array[0..14] of string = (
    'Chrome', 'Privilege', 'SystemPrincipal', 'IsSystem', 'Test',
    'Extension', 'Fuzzing', 'Debugger', 'L10n', 'Glean', 'AddonManager',
    'InferenceProcess', 'CallerIsTrusted', 'WebCompatAddon', 'PDFJS');

function GpIdlIsGeckoSpecific(const AExtAttrs: TArray<string>): Boolean;
var
  S, N, Frag: string;
begin
  for S in AExtAttrs do
  begin
    N := ExtAttrName(S);
    if N = 'ChromeOnly' then
      Exit(True);
    if N = 'Func' then
      for Frag in GeckoFuncFragments do
        if Pos(Frag, S) > 0 then
          Exit(True);
    if (N = 'Pref') and (Pos('test', LowerCase(S)) > 0) then
      Exit(True);
  end;
  Result := False;
end;

function GpIdlIsGeckoSpecificMember(const AMember: TGpIdlMember): Boolean;
begin
  Result := GpIdlIsGeckoSpecific(AMember.ExtAttrs) or
    AMember.Name.StartsWith('moz') or AMember.Name.StartsWith('Moz') or
    AMember.Name.StartsWith('onmoz'); // Firefox-only event handlers (W3)
end;

{ TGpIdlManifest }

function TGpIdlManifest.GroupOf(const AName: string): string;
var
  E: TGpIdlManifestEntry;
begin
  for E in Entries do
    if E.Name = AName then
      Exit(E.Value);
  Result := '';
end;

function TGpIdlManifest.DelphiTypeFor(const AIdlName: string): string;
var
  E: TGpIdlManifestEntry;
begin
  for E in TypeMap do
    if E.Name = AIdlName then
      Exit(E.Value);
  Result := 'TGp' + AIdlName;
end;

function TGpIdlManifest.NamesInGroup(const AGroup: string): TArray<string>;
var
  E: TGpIdlManifestEntry;
begin
  Result := nil;
  for E in Entries do
    if E.Value = AGroup then
      AppendStr(Result, E.Name);
end;

function GpLoadWebIdlManifest(const APath: string): TGpIdlManifest;
var
  SL: TStringList;
  Line, Section, W: string;
  InBlock: Boolean;
  Words: TArray<string>;
  I: Integer;

  procedure AddEntry(var AList: TArray<TGpIdlManifestEntry>; const AName, AValue: string);
  begin
    SetLength(AList, Length(AList) + 1);
    AList[High(AList)].Name := AName;
    AList[High(AList)].Value := AValue;
  end;

begin
  Result := Default(TGpIdlManifest);
  SL := TStringList.Create;
  try
    SL.LoadFromFile(APath, TEncoding.UTF8);
    Section := '';
    InBlock := False;
    for I := 0 to SL.Count - 1 do
    begin
      Line := Trim(SL[I]);
      if Line.StartsWith('```') then
      begin
        InBlock := not InBlock;
        if InBlock and (Section = '') then
          AppendStr(Result.Errors, Format('line %d: code block outside a manifest section', [I + 1]));
        Continue;
      end;
      if InBlock then
      begin
        if Section = '' then
          Continue;
        Words := Line.Split([' ', #9], TStringSplitOptions.ExcludeEmpty);
        if Section = 'typemap' then
        begin
          if Length(Words) = 0 then
            Continue;
          if Length(Words) <> 2 then
            AppendStr(Result.Errors, Format('line %d: type map line must be "IdlName TGpType"', [I + 1]))
          else
            AddEntry(Result.TypeMap, Words[0], Words[1]);
          Continue;
        end;
        for W in Words do
        begin
          if Result.GroupOf(W) <> '' then
            AppendStr(Result.Errors, Format('line %d: %s classified twice (%s, %s)',
              [I + 1, W, Result.GroupOf(W), Section]))
          else
            AddEntry(Result.Entries, W, Section);
        end;
        Continue;
      end;
      if Line.StartsWith('## ') then
      begin
        W := Trim(Copy(Line, 4));
        if W.StartsWith('Imported') then
          Section := 'imported'
        else if W.StartsWith('Deferred') then
          Section := 'deferred'
        else if W.StartsWith('Excluded') then
          Section := 'excluded'
        else if W.StartsWith('Type map') then
          Section := 'typemap'
        else if (Length(W) >= 2) and (W[1] = 'W') and CharInSet(W[2], ['0'..'9']) then
        begin
          Words := W.Split([' ']);
          Section := Words[0];
        end
        else
          Section := '';
      end;
    end;
    if InBlock then
      AppendStr(Result.Errors, 'unterminated code block');
  finally
    SL.Free;
  end;
end;

end.
