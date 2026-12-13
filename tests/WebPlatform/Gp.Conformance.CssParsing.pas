{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

unit Gp.Conformance.CssParsing;

// Adapter for SimonSapin/css-parsing-tests (CC0, @ 203ce36; step 30.a).
// Test-support only: converts Gp.Css tokens to the suite's component-value
// JSON form and walks the CSS Syntax algorithms (component value list,
// declaration list, block contents, one rule, rule list, stylesheet,
// stylesheet bytes, An+B) over those tokens. Comparison is by canonical
// dump text on both sides, so serialization-format differences in the
// *expected* JSON (spacing) do not matter, but token values do.

{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}

interface

uses
  System.SysUtils, System.Classes, System.Generics.Collections, System.JSON,
  Gp.Conformance, Gp.Css, Gp.TextEncoding;

procedure GpCssParsingRunSuite(AConf: TGpConformance; const ARoot: string);

implementation

uses
  System.IOUtils;

function JsonStr(const S: string): string;
var
  O: TJSONString;
begin
  O := TJSONString.Create(S);
  try
    Result := O.ToJSON;
  finally
    O.Free;
  end;
end;

function NumCanon(const D: Double): string;
begin
  if (D = Trunc(D)) and (Abs(D) < 1e15) then
    Result := IntToStr(Round(D))
  else
  begin
    var FS: TFormatSettings;
    FS := TFormatSettings.Create('en-US');
    Result := FloatToStr(D, FS);
  end;
end;

function CanonValue(const V: TJSONValue): string;
var
  Parts: TArray<string>;
  El: TJSONValue;
begin
  if V = nil then
    Exit('null');
  if V is TJSONArray then
  begin
    Parts := nil;
    for El in TJSONArray(V) do
    begin
      SetLength(Parts, Length(Parts) + 1);
      Parts[High(Parts)] := CanonValue(El);
    end;
    Exit('[' + string.Join(',', Parts) + ']');
  end;
  if V is TJSONString then
    Exit(JsonStr(TJSONString(V).Value));
  if V is TJSONNumber then
  begin
    var FS: TFormatSettings;
    FS := TFormatSettings.Create('en-US');
    Exit(NumCanon(StrToFloatDef(TJSONNumber(V).Value, 0, FS)));
  end;
  if V is TJSONBool then
  begin
    if TJSONBool(V).AsBoolean then
      Exit('true');
    Exit('false');
  end;
  Exit('null');
end;

function IsIntegerToken(const T: TGpCssToken): Boolean;
begin
  Result := (Pos('.', T.Repr) = 0) and (Pos('e', T.Repr) = 0) and (Pos('E', T.Repr) = 0) and
    (T.Number = Trunc(T.Number));
end;

function NumTypeName(const T: TGpCssToken): string;
begin
  if IsIntegerToken(T) then
    Result := 'integer'
  else
    Result := 'number';
end;

type
  TCompParser = class
  private
    FToks: TGpCssTokenList;
    FPos: Integer;
    function PeekKind: TGpCssTokenKind;
  public
    constructor Create(const AToks: TGpCssTokenList);
    function AtEof: Boolean;
    function ParseComponents(const AStop: array of TGpCssTokenKind): TArray<string>;
    function ParseOneMain: string;
    function ParseOneParts: TArray<string>;
    property Pos: Integer read FPos write FPos;
    property Toks: TGpCssTokenList read FToks;
  end;

function IffJoined(const Parts: TArray<string>): string; forward;

constructor TCompParser.Create(const AToks: TGpCssTokenList);
var
  T: TGpCssToken;
begin
  inherited Create;
  FToks := nil;
  for T in AToks do
    if T.Kind <> gpCssEof then
    begin
      SetLength(FToks, Length(FToks) + 1);
      FToks[High(FToks)] := T;
    end;
  FPos := 0;
end;

function TCompParser.AtEof: Boolean;
begin
  Result := FPos >= Length(FToks);
end;

function TCompParser.PeekKind: TGpCssTokenKind;
begin
  if AtEof then
    Result := gpCssEof
  else
    Result := FToks[FPos].Kind;
end;

function TCompParser.ParseOneMain: string;
var
  T: TGpCssToken;
  Inner: TArray<string>;
  Next: TGpCssToken;
begin
  T := FToks[FPos];
  Inc(FPos);
  case T.Kind of
    gpCssIdent:
      Result := '["ident",' + JsonStr(T.Value) + ']';
    gpCssAtKeyword:
      Result := '["at-keyword",' + JsonStr(T.Value) + ']';
    gpCssHash:
      Result := '["hash",' + JsonStr(T.Value) + ',' + JsonStr(T.Flag) + ']';
    gpCssString:
      Result := '["string",' + JsonStr(T.Value) + ']';
    gpCssBadString:
      Result := '["error","bad-string"]';
    gpCssUrl:
      Result := '["url",' + JsonStr(T.Value) + ']';
    gpCssBadUrl:
      Result := '["error","bad-url"]';
    gpCssNumber:
      Result := '["number",' + JsonStr(T.Repr) + ',' + NumCanon(T.Number) + ',' + JsonStr(NumTypeName(T)) + ']';
    gpCssPercentage:
      Result := '["percentage",' + JsonStr(T.Repr) + ',' + NumCanon(T.Number) + ',' + JsonStr(NumTypeName(T)) + ']';
    gpCssDimension:
      Result := '["dimension",' + JsonStr(T.Repr) + ',' + NumCanon(T.Number) + ',' +
        JsonStr(NumTypeName(T)) + ',' + JsonStr(T.UnitName) + ']';
    gpCssUnicodeRange:
      Result := '["unicode-range",' + NumCanon(T.RangeStart) + ',' + NumCanon(T.RangeEnd) + ']';
    gpCssWhitespace:
      Result := JsonStr(' ');
    gpCssCdo:
      Result := JsonStr('<!--');
    gpCssCdc:
      Result := JsonStr('-->');
    gpCssColon:
      Result := JsonStr(':');
    gpCssSemicolon:
      Result := JsonStr(';');
    gpCssComma:
      Result := JsonStr(',');
    gpCssOpenBrace:
      begin
        Inner := ParseComponents([gpCssCloseBrace]);
        if PeekKind = gpCssCloseBrace then
          Inc(FPos);
        Result := '["{}"' + IffJoined(Inner) + ']';
      end;
    gpCssOpenSquare:
      begin
        Inner := ParseComponents([gpCssCloseSquare]);
        if PeekKind = gpCssCloseSquare then
          Inc(FPos);
        Result := '["[]"' + IffJoined(Inner) + ']';
      end;
    gpCssOpenParen:
      begin
        Inner := ParseComponents([gpCssCloseParen]);
        if PeekKind = gpCssCloseParen then
          Inc(FPos);
        Result := '["()"' + IffJoined(Inner) + ']';
      end;
    gpCssFunction:
      begin
        Inner := ParseComponents([gpCssCloseParen]);
        if PeekKind = gpCssCloseParen then
          Inc(FPos);
        Result := '["function",' + JsonStr(T.Value) + IffJoined(Inner) + ']';
      end;
    gpCssCloseBrace:
      Result := '["error","}"]';
    gpCssCloseSquare:
      Result := '["error","]"]';
    gpCssCloseParen:
      Result := '["error",")"]';
    gpCssDelim:
      begin
        Result := JsonStr(T.Value);
        // two-character delim representations: ~= |= ^= $= *= ||
        if not AtEof then
        begin
          Next := FToks[FPos];
          if (Next.Kind = gpCssDelim) and (Next.StartPos = T.EndPos) then
          begin
            if ((T.Value = '~') or (T.Value = '|') or (T.Value = '^') or
                (T.Value = '$') or (T.Value = '*')) and (Next.Value = '=') then
            begin
              Result := JsonStr(T.Value + '=');
              Inc(FPos);
            end
            else if (T.Value = '|') and (Next.Value = '|') then
            begin
              Result := JsonStr('||');
              Inc(FPos);
            end;
          end;
        end;
      end;
  else
    Result := JsonStr('?');
  end;
end;

function TCompParser.ParseOneParts: TArray<string>;
var
  FirstKind: TGpCssTokenKind;
  FirstFlag: string;
  Main: string;
begin
  FirstKind := FToks[FPos].Kind;
  FirstFlag := FToks[FPos].Flag;
  Main := ParseOneMain;
  Result := nil;
  SetLength(Result, 1);
  Result[0] := Main;
  if FirstFlag = 'eof' then
  begin
    SetLength(Result, 2);
    if FirstKind = gpCssString then
      Result[1] := '["error","eof-in-string"]'
    else if FirstKind = gpCssUrl then
      Result[1] := '["error","eof-in-url"]';
  end;
end;

function IffJoined(const Parts: TArray<string>): string;
begin
  if Length(Parts) = 0 then
    Result := ''
  else
    Result := ',' + string.Join(',', Parts);
end;

function TCompParser.ParseComponents(const AStop: array of TGpCssTokenKind): TArray<string>;
var
  K: TGpCssTokenKind;
  Stop: Boolean;
  I: Integer;
begin
  Result := nil;
  while not AtEof do
  begin
    K := PeekKind;
    Stop := False;
    for I := Low(AStop) to High(AStop) do
      if AStop[I] = K then
        Stop := True;
    if Stop then
      Break;
    for var Part in ParseOneParts do
    begin
      SetLength(Result, Length(Result) + 1);
      Result[High(Result)] := Part;
    end;
  end;
end;

function ComponentsDump(const AToks: TGpCssTokenList): string;
var
  P: TCompParser;
  Parts: TArray<string>;
begin
  P := TCompParser.Create(AToks);
  try
    Parts := P.ParseComponents([]);
    Result := '[' + string.Join(',', Parts) + ']';
  finally
    P.Free;
  end;
end;

function SliceToks(const AToks: TGpCssTokenList; AFrom, AToExclusive: Integer): TGpCssTokenList;
begin
  if AFrom >= AToExclusive then
    Result := nil
  else
    Result := Copy(AToks, AFrom, AToExclusive - AFrom);
end;

// ---------- spec walkers over a token list ----------

type
  TWalker = class
  private
    FToks: TGpCssTokenList;
    FPos: Integer;
    procedure SkipWs;
    procedure SkipWsAndSemis;
    function ScanToBraceOrSemi: Integer; // abs index of '{' or -1; stops also at semi/eof
    function CollectBlockSlice: TGpCssTokenList; // assumes current token is '{'
    function ParseAtRuleDump: string;
    function ParseQualifiedDump: string; // assumes '{' ahead in segment
    function TryDeclarationSlice(out AName: string; out AValueToks: TGpCssTokenList; out AImportant: Boolean): Boolean;
    function DeclarationDump(const AName: string; const AValueToks: TGpCssTokenList; AImportant: Boolean): string;
    function DetectImportant(var AToks: TGpCssTokenList): Boolean;
    procedure RecoverToSemicolon;
  public
    constructor Create(const AToks: TGpCssTokenList);
    function ParseDeclList(ABlocksMode: Boolean): TArray<string>;
    function ParseRuleListDump(AStylesheetMode: Boolean): TArray<string>;
    function ParseOneRule: string;
    function ParseOneDeclaration: string;
  end;

constructor TWalker.Create(const AToks: TGpCssTokenList);
var
  T: TGpCssToken;
begin
  inherited Create;
  FToks := nil;
  for T in AToks do
    if T.Kind <> gpCssEof then
    begin
      SetLength(FToks, Length(FToks) + 1);
      FToks[High(FToks)] := T;
    end;
  FPos := 0;
end;

procedure TWalker.SkipWs;
begin
  while (FPos < Length(FToks)) and (FToks[FPos].Kind = gpCssWhitespace) do
    Inc(FPos);
end;

procedure TWalker.SkipWsAndSemis;
begin
  while FPos < Length(FToks) do
  begin
    if FToks[FPos].Kind = gpCssWhitespace then
      Inc(FPos)
    else if FToks[FPos].Kind = gpCssSemicolon then
      Inc(FPos)
    else
      Break;
  end;
end;

function TWalker.ScanToBraceOrSemi: Integer;
var
  Depth, I: Integer;
  K: TGpCssTokenKind;
begin
  Result := -1;
  Depth := 0;
  I := FPos;
  while I < Length(FToks) do
  begin
    K := FToks[I].Kind;
    if Depth = 0 then
    begin
      if K = gpCssOpenBrace then
        Exit(I);
      if (K = gpCssSemicolon) or (K = gpCssCloseBrace) then
        Exit(-1);
    end;
    if (K = gpCssOpenParen) or (K = gpCssOpenSquare) or (K = gpCssFunction) then
      Inc(Depth)
    else if (K = gpCssCloseParen) or (K = gpCssCloseSquare) then
    begin
      if Depth > 0 then
        Dec(Depth)
      else
        Exit(-1);
    end
    else if K = gpCssOpenBrace then
      Inc(Depth)
    else if K = gpCssCloseBrace then
    begin
      if Depth > 0 then
        Dec(Depth)
      else
        Exit(-1);
    end;
    Inc(I);
  end;
end;

function TWalker.CollectBlockSlice: TGpCssTokenList;
var
  Depth: Integer;
begin
  Result := nil;
  // current token is '{'
  Inc(FPos);
  Depth := 1;
  while FPos < Length(FToks) do
  begin
    if FToks[FPos].Kind = gpCssOpenBrace then
      Inc(Depth)
    else if FToks[FPos].Kind = gpCssCloseBrace then
    begin
      Dec(Depth);
      if Depth = 0 then
      begin
        Inc(FPos);
        Break;
      end;
    end;
    SetLength(Result, Length(Result) + 1);
    Result[High(Result)] := FToks[FPos];
    Inc(FPos);
  end;
end;

function TWalker.DetectImportant(var AToks: TGpCssTokenList): Boolean;
var
  N, BangPos: Integer;
begin
  Result := False;
  N := Length(AToks);
  while (N > 0) and (AToks[N - 1].Kind = gpCssWhitespace) do
    Dec(N);
  if N < 2 then
    Exit;
  if not ((AToks[N - 1].Kind = gpCssIdent) and SameText(AToks[N - 1].Value, 'important')) then
    Exit;
  BangPos := N - 2;
  while (BangPos >= 0) and (AToks[BangPos].Kind = gpCssWhitespace) do
    Dec(BangPos);
  if (BangPos < 0) or (AToks[BangPos].Kind <> gpCssDelim) or (AToks[BangPos].Value <> '!') then
    Exit;
  SetLength(AToks, BangPos);
  Result := True;
end;

function TWalker.DeclarationDump(const AName: string; const AValueToks: TGpCssTokenList; AImportant: Boolean): string;
begin
  if AImportant then
    Result := '["declaration",' + JsonStr(AName) + ',' + ComponentsDump(AValueToks) + ',true]'
  else
    Result := '["declaration",' + JsonStr(AName) + ',' + ComponentsDump(AValueToks) + ',false]';
end;

function TWalker.TryDeclarationSlice(out AName: string; out AValueToks: TGpCssTokenList; out AImportant: Boolean): Boolean;
var
  SavePos, I, Depth: Integer;
begin
  Result := False;
  AName := '';
  AValueToks := nil;
  AImportant := False;
  SavePos := FPos;
  if (FPos >= Length(FToks)) or (FToks[FPos].Kind <> gpCssIdent) then
    Exit;
  AName := FToks[FPos].Value;
  Inc(FPos);
  while (FPos < Length(FToks)) and (FToks[FPos].Kind = gpCssWhitespace) do
    Inc(FPos);
  if (FPos >= Length(FToks)) or (FToks[FPos].Kind <> gpCssColon) then
  begin
    FPos := SavePos;
    Exit;
  end;
  Inc(FPos);
  // value: tokens until top-level ';' (consumed) or EOF
  Depth := 0;
  I := FPos;
  while I < Length(FToks) do
  begin
    var K := FToks[I].Kind;
    if (Depth = 0) and (K = gpCssSemicolon) then
      Break;
    if (K = gpCssOpenParen) or (K = gpCssOpenSquare) or (K = gpCssOpenBrace) or (K = gpCssFunction) then
      Inc(Depth)
    else if (K = gpCssCloseParen) or (K = gpCssCloseSquare) or (K = gpCssCloseBrace) then
    begin
      if Depth > 0 then
        Dec(Depth)
      else
        Break;
    end;
    Inc(I);
  end;
  AValueToks := SliceToks(FToks, FPos, I);
  AImportant := DetectImportant(AValueToks);
  FPos := I;
  if (FPos < Length(FToks)) and (FToks[FPos].Kind = gpCssSemicolon) then
    Inc(FPos);
  Result := True;
end;

procedure TWalker.RecoverToSemicolon;
var
  Depth: Integer;
  K: TGpCssTokenKind;
begin
  Depth := 0;
  while FPos < Length(FToks) do
  begin
    K := FToks[FPos].Kind;
    if (Depth = 0) and (K = gpCssSemicolon) then
    begin
      Inc(FPos);
      Break;
    end;
    if (K = gpCssOpenParen) or (K = gpCssOpenSquare) or (K = gpCssOpenBrace) or (K = gpCssFunction) then
      Inc(Depth)
    else if (K = gpCssCloseParen) or (K = gpCssCloseSquare) or (K = gpCssCloseBrace) then
    begin
      if Depth > 0 then
        Dec(Depth)
      else
        Break;
    end;
    Inc(FPos);
  end;
end;

function TWalker.ParseAtRuleDump: string;
var
  Name: string;
  PreludeToks, BlockToks: TGpCssTokenList;
  Depth: Integer;
  K: TGpCssTokenKind;
begin
  Name := FToks[FPos].Value;
  Inc(FPos);
  PreludeToks := nil;
  Depth := 0;
  while FPos < Length(FToks) do
  begin
    K := FToks[FPos].Kind;
    if Depth = 0 then
    begin
      if K = gpCssSemicolon then
      begin
        Inc(FPos);
        Break;
      end;
      if K = gpCssOpenBrace then
        Break;
    end;
    if (K = gpCssOpenParen) or (K = gpCssOpenSquare) or (K = gpCssFunction) then
      Inc(Depth)
    else if (K = gpCssCloseParen) or (K = gpCssCloseSquare) then
    begin
      if Depth > 0 then
        Dec(Depth);
    end;
    SetLength(PreludeToks, Length(PreludeToks) + 1);
    PreludeToks[High(PreludeToks)] := FToks[FPos];
    Inc(FPos);
  end;
  if (FPos < Length(FToks)) and (FToks[FPos].Kind = gpCssOpenBrace) then
  begin
    BlockToks := CollectBlockSlice;
    Result := '["at-rule",' + JsonStr(Name) + ',' + ComponentsDump(PreludeToks) + ',' +
      ComponentsDump(BlockToks) + ']';
  end
  else
    Result := '["at-rule",' + JsonStr(Name) + ',' + ComponentsDump(PreludeToks) + ',null]';
end;

function TWalker.ParseQualifiedDump: string;
var
  PreludeToks, BlockToks: TGpCssTokenList;
  BracePos: Integer;
begin
  BracePos := ScanToBraceOrSemi;
  PreludeToks := SliceToks(FToks, FPos, BracePos);
  FPos := BracePos;
  BlockToks := CollectBlockSlice;
  Result := '["qualified rule",' + ComponentsDump(PreludeToks) + ',' + ComponentsDump(BlockToks) + ']';
end;

function TWalker.ParseDeclList(ABlocksMode: Boolean): TArray<string>;
var
  Name: string;
  ValueToks: TGpCssTokenList;
  Important, IsCustom: Boolean;
  BracePos: Integer;
begin
  Result := nil;
  while True do
  begin
    SkipWsAndSemis;
    if FPos >= Length(FToks) then
      Break;
    if FToks[FPos].Kind = gpCssAtKeyword then
    begin
      SetLength(Result, Length(Result) + 1);
      Result[High(Result)] := ParseAtRuleDump;
      Continue;
    end;
    BracePos := ScanToBraceOrSemi;
    IsCustom := (FToks[FPos].Kind = gpCssIdent) and (Length(FToks[FPos].Value) >= 2) and
      (FToks[FPos].Value[1] = '-') and (FToks[FPos].Value[2] = '-');
    if ABlocksMode and (BracePos >= 0) and not IsCustom then
    begin
      SetLength(Result, Length(Result) + 1);
      Result[High(Result)] := ParseQualifiedDump;
      Continue;
    end;
    if TryDeclarationSlice(Name, ValueToks, Important) then
    begin
      SetLength(Result, Length(Result) + 1);
      Result[High(Result)] := DeclarationDump(Name, ValueToks, Important);
    end
    else
    begin
      SetLength(Result, Length(Result) + 1);
      Result[High(Result)] := '["error","invalid"]';
      RecoverToSemicolon;
    end;
  end;
end;

function TWalker.ParseRuleListDump(AStylesheetMode: Boolean): TArray<string>;
var
  BracePos: Integer;
begin
  Result := nil;
  while True do
  begin
    SkipWsAndSemis;
    if AStylesheetMode then
      while (FPos < Length(FToks)) and ((FToks[FPos].Kind = gpCssCdo) or (FToks[FPos].Kind = gpCssCdc)) do
      begin
        Inc(FPos);
        SkipWsAndSemis;
      end;
    if FPos >= Length(FToks) then
      Break;
    if FToks[FPos].Kind = gpCssAtKeyword then
    begin
      SetLength(Result, Length(Result) + 1);
      Result[High(Result)] := ParseAtRuleDump;
      Continue;
    end;
    BracePos := ScanToBraceOrSemi;
    if BracePos >= 0 then
    begin
      SetLength(Result, Length(Result) + 1);
      Result[High(Result)] := ParseQualifiedDump;
    end
    else
    begin
      SetLength(Result, Length(Result) + 1);
      Result[High(Result)] := '["error","invalid"]';
      RecoverToSemicolon;
    end;
  end;
end;

function TWalker.ParseOneRule: string;
var
  BracePos: Integer;
begin
  SkipWs;
  if FPos >= Length(FToks) then
    Exit('["error","empty"]');
  if FToks[FPos].Kind = gpCssAtKeyword then
    Result := ParseAtRuleDump
  else
  begin
    BracePos := ScanToBraceOrSemi;
    if BracePos < 0 then
      Exit('["error","invalid"]');
    Result := ParseQualifiedDump;
  end;
  SkipWs;
  if FPos < Length(FToks) then
    Result := '["error","extra-input"]';
end;

function TWalker.ParseOneDeclaration: string;
var
  Name: string;
  ValueToks: TGpCssTokenList;
  Important: Boolean;
  SavePos: Integer;
begin
  SkipWs;
  if FPos >= Length(FToks) then
    Exit('["error","empty"]');
  if FToks[FPos].Kind <> gpCssIdent then
    Exit('["error","invalid"]');
  SavePos := FPos;
  Name := FToks[FPos].Value;
  Inc(FPos);
  SkipWs;
  if (FPos >= Length(FToks)) or (FToks[FPos].Kind <> gpCssColon) then
    Exit('["error","invalid"]');
  Inc(FPos);
  // value consumes the rest of the input as component values
  ValueToks := SliceToks(FToks, FPos, Length(FToks));
  Important := DetectImportant(ValueToks);
  FPos := SavePos;
  Result := DeclarationDump(Name, ValueToks, Important);
end;

function JoinItems(const Items: TArray<string>): string;
begin
  Result := '[' + string.Join(',', Items) + ']';
end;

function TokenizeText(const S: string): TGpCssTokenList;
begin
  Result := TGpCss.Tokenize(S);
end;

procedure AddCase(AConf: TGpConformance; const AKey, ADesc, AExpectedCanon, AActual: string);
begin
  if AActual = AExpectedCanon then
    AConf.AddResult(AKey, ADesc, gpConfPass)
  else
    AConf.AddResult(AKey, ADesc, gpConfFail, 'want ' + AExpectedCanon + ' got ' + AActual);
end;

procedure RunPairsFile(AConf: TGpConformance; const AFile, APrefix: string; const AKind: string);

  function InputString(const V: TJSONValue): string;
  begin
    if V is TJSONString then
      Result := TJSONString(V).Value
    else
      Result := '';
  end;

var
  Root: TJSONValue;
  Arr: TJSONArray;
  I, CaseNo: Integer;
  Input: string;
  Expected: TJSONValue;
  Actual: string;
  Walker: TWalker;
  Comp: TCompParser;
  Parts: TArray<string>;
  A2, B2: Integer;
begin
  Root := TJSONObject.ParseJSONValue(TGpConformance.ReadUtf8File(AFile));
  try
    if not (Root is TJSONArray) then
      Exit;
    Arr := TJSONArray(Root);
    CaseNo := 0;
    I := 0;
    while I + 1 < Arr.Count do
    begin
      Inc(CaseNo);
      Input := InputString(Arr[I]);
      Expected := Arr[I + 1];
      Actual := '';
      if AKind = 'component_value_list' then
      begin
        Comp := TCompParser.Create(TokenizeText(Input));
        try
          Parts := Comp.ParseComponents([]);
          Actual := JoinItems(Parts);
        finally Comp.Free; end;
      end
      else if AKind = 'one_component_value' then
      begin
        Comp := TCompParser.Create(TokenizeText(Input));
        try
          while (not Comp.AtEof) and (Comp.Toks[Comp.Pos].Kind = gpCssWhitespace) do
            Comp.Pos := Comp.Pos + 1;
          if Comp.AtEof then
            Actual := '["error","empty"]'
          else
          begin
            Actual := string.Join(',', Comp.ParseOneParts);
            var SaveP := Comp.Pos;
            while (SaveP < Length(Comp.Toks)) and (Comp.Toks[SaveP].Kind = gpCssWhitespace) do
              Inc(SaveP);
            if SaveP < Length(Comp.Toks) then
              Actual := '["error","extra-input"]';
          end;
        finally Comp.Free; end;
      end
      else if AKind = 'one_declaration' then
      begin
        Walker := TWalker.Create(TokenizeText(Input));
        try Actual := Walker.ParseOneDeclaration; finally Walker.Free; end;
      end
      else if AKind = 'one_rule' then
      begin
        Walker := TWalker.Create(TokenizeText(Input));
        try Actual := Walker.ParseOneRule; finally Walker.Free; end;
      end
      else if AKind = 'declaration_list' then
      begin
        Walker := TWalker.Create(TokenizeText(Input));
        try Actual := JoinItems(Walker.ParseDeclList(False)); finally Walker.Free; end;
      end
      else if AKind = 'blocks_contents' then
      begin
        Walker := TWalker.Create(TokenizeText(Input));
        try Actual := JoinItems(Walker.ParseDeclList(True)); finally Walker.Free; end;
      end
      else if AKind = 'rule_list' then
      begin
        Walker := TWalker.Create(TokenizeText(Input));
        try Actual := JoinItems(Walker.ParseRuleListDump(False)); finally Walker.Free; end;
      end
      else if AKind = 'stylesheet' then
      begin
        Walker := TWalker.Create(TokenizeText(Input));
        try Actual := JoinItems(Walker.ParseRuleListDump(True)); finally Walker.Free; end;
      end
      else if AKind = 'An+B' then
      begin
        if TGpCss.TryParseAnPlusB(Input, A2, B2) then
          Actual := '[' + IntToStr(A2) + ',' + IntToStr(B2) + ']'
        else
          Actual := 'null';
      end;
      AddCase(AConf, APrefix + '#' + IntToStr(CaseNo), Input, CanonValue(Expected), Actual);
      Inc(I, 2);
    end;
  finally
    Root.Free;
  end;
end;

procedure RunBytesFile(AConf: TGpConformance; const AFile, APrefix: string);
var
  Root: TJSONValue;
  Arr: TJSONArray;
  I, CaseNo, J: Integer;
  Obj: TJSONObject;
  BytesStr, EncName: string;
  Bytes: TBytes;
  Enc: TGpTextEncoding;
  Ok: Boolean;
  BomLen: Integer;
  Text: string;
  Walker: TWalker;
  Actual, Expected: string;
  V: TJSONValue;
begin
  Root := TJSONObject.ParseJSONValue(TGpConformance.ReadUtf8File(AFile));
  try
    if not (Root is TJSONArray) then
      Exit;
    Arr := TJSONArray(Root);
    CaseNo := 0;
    I := 0;
    while I + 1 < Arr.Count do
    begin
      Inc(CaseNo);
      Obj := Arr[I] as TJSONObject;
      Expected := CanonValue(Arr[I + 1]);
      BytesStr := '';
      V := Obj.GetValue('css_bytes');
      if V is TJSONString then
        BytesStr := TJSONString(V).Value;
      SetLength(Bytes, Length(BytesStr));
      for J := 1 to Length(BytesStr) do
        Bytes[J - 1] := Byte(Ord(BytesStr[J]) and $FF);
      // encoding determination: BOM > protocol > @charset prescan > environment > utf-8
      Ok := TGpTextEncoding.DetectBom(Bytes, Enc, BomLen);
      if Ok then
        Bytes := Copy(Bytes, BomLen, Length(Bytes) - BomLen)
      else
      begin
        var EncLabel: string := '';
        V := Obj.GetValue('protocol_encoding');
        if (V is TJSONString) and (TJSONString(V).Value <> '') then
          EncLabel := TJSONString(V).Value;
        if (EncLabel <> '') and TGpTextEncoding.FromNameWhatwg(EncLabel, Enc) then
          Ok := True
        else if (Length(Bytes) >= 10) and
          (Bytes[0] = Ord('@')) and (Bytes[1] = Ord('c')) and (Bytes[2] = Ord('h')) and
          (Bytes[3] = Ord('a')) and (Bytes[4] = Ord('r')) and (Bytes[5] = Ord('s')) and
          (Bytes[6] = Ord('e')) and (Bytes[7] = Ord('t')) and (Bytes[8] = Ord(' ')) and
          (Bytes[9] = Ord('"')) then
        begin
          var K := 10;
          var Lab: string := '';
          while (K < Length(Bytes)) and (Bytes[K] <> Ord('"')) do
          begin
            Lab := Lab + Chr(Bytes[K]);
            Inc(K);
          end;
          // prescan requires the exact `@charset "<label>";` byte pattern
          if (K < Length(Bytes)) and (K + 1 < Length(Bytes)) and (Bytes[K + 1] = Ord(';')) and
             TGpTextEncoding.FromNameWhatwg(Lab, Enc) then
          begin
            Ok := True;
            // UTF-16 labels in a @charset prescan map to UTF-8 (spec)
            if (Enc.Kind = gpEncodingUtf16LE) or (Enc.Kind = gpEncodingUtf16BE) then
              Enc := TGpTextEncoding.Utf8;
          end;
        end;
        if not Ok then
        begin
          V := Obj.GetValue('environment_encoding');
          if (V is TJSONString) and (TJSONString(V).Value <> '') and
             TGpTextEncoding.FromNameWhatwg(TJSONString(V).Value, Enc) then
            Ok := True;
        end;
        if not Ok then
          Enc := TGpTextEncoding.Utf8;
      end;
      EncName := LowerCase(Enc.EncodingName);
      if not Enc.TryDecode(Bytes, Text, gpDecodeReplacement) then
        Text := '';
      Walker := TWalker.Create(TokenizeText(Text));
      try
        Actual := '[' + JoinItems(Walker.ParseRuleListDump(True)) + ',' + JsonStr(EncName) + ']';
      finally
        Walker.Free;
      end;
      AddCase(AConf, APrefix + '#' + IntToStr(CaseNo), BytesStr, Expected, Actual);
      Inc(I, 2);
    end;
  finally
    Root.Free;
  end;
end;

procedure GpCssParsingRunSuite(AConf: TGpConformance; const ARoot: string);
var
  Dir: string;
  Kinds: array[0..8] of string;
  I: Integer;
begin
  Dir := TPath.Combine(TPath.Combine(ARoot, 'data'), 'css-parsing');
  Kinds[0] := 'component_value_list';
  Kinds[1] := 'one_component_value';
  Kinds[2] := 'declaration_list';
  Kinds[3] := 'blocks_contents';
  Kinds[4] := 'one_declaration';
  Kinds[5] := 'one_rule';
  Kinds[6] := 'rule_list';
  Kinds[7] := 'stylesheet';
  Kinds[8] := 'An+B';
  for I := 0 to High(Kinds) do
    RunPairsFile(AConf, TPath.Combine(Dir, Kinds[I] + '.json'), Kinds[I], Kinds[I]);
  RunBytesFile(AConf, TPath.Combine(Dir, 'stylesheet_bytes.json'), 'stylesheet_bytes');
end;

end.
