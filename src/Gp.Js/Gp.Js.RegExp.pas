{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the Mozilla Public }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

unit Gp.Js.RegExp;

{$ALIGN 8}
{$MINENUMSIZE 4}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

interface

uses
  System.SysUtils;

type
  TMatchCont = reference to function(APos: Integer): Boolean;

  // 44.f: one successful match (indices are UTF-16 code-unit
  // offsets into the subject; Groups are 1-based capture texts,
  // '' with GroupHas False when a group did not participate).
  TGpJsRegExpMatch = record
    Index: Integer;
    Text: string;
    Groups: TArray<string>;
    GroupHas: TArray<Boolean>;
    GroupNames: TArray<string>;
    GroupStarts: TArray<Integer>; // populated for the d flag
    HasIndices: Boolean;
  end;

  TGpJsRegExp = class;
  TGpJsRegExp = class
  private
    FPattern: string;
    FFlags: string;
    FLegacyRealm: Int64;
    FUnicodeMode, FSetMode: Boolean;
    FRoot: TObject; // TGpReNode (implementation type)
    FGroupCount: Integer;
    FGroupNames: TArray<string>;
    // matcher state (single-threaded execution, reentrant-safe
    // enough for this engine's synchronous hand-off model)
    FCps: TArray<Integer>;
    FUnitPos: TArray<Integer>;
    FCaps: TArray<Integer>;
    FSteps: Integer;
    FMatchEnd: Integer;
    function MatchAlt(const ANode: TObject; const APos, ADirection: Integer;
      const ACont: TMatchCont): Boolean;
    function MatchSeq(const ANode: TObject; const AIndex, APos, ADirection: Integer;
      const ACont: TMatchCont): Boolean;
    function MatchNode(const ANode: TObject; const APos, ADirection: Integer;
      const ACont: TMatchCont): Boolean;
    function MatchRepeat(const ANode: TObject; const ACount, APos, ADirection: Integer;
      const ACont: TMatchCont): Boolean;
    function MatchUnitRepeat(const ANode: TObject; const ACount, APos, ADirection: Integer;
      const ACont: TMatchCont): Boolean;
    function SaveCaps: TArray<Integer>;
    procedure RestoreCaps(const ASaved: TArray<Integer>);
  public
    constructor Create(const APattern, AFlags: string);
    destructor Destroy; override;
    class function TryCreate(const APattern, AFlags: string;
      out ARegExp: TGpJsRegExp): Boolean; static;
    property Pattern: string read FPattern;
    property Flags: string read FFlags;
    property LegacyRealm: Int64 read FLegacyRealm write FLegacyRealm;
    property GroupCount: Integer read FGroupCount;
    property GroupNames: TArray<string> read FGroupNames;
    function HasFlag(const C: Char): Boolean;
    // Search from AStart (UTF-16 offset); sticky anchors at AStart.
    function Exec(const ASubject: string; const AStart: Integer;
      const ASticky: Boolean; out AMatch: TGpJsRegExpMatch): Boolean;
  end;

implementation

uses
  System.Classes,
  System.Character,
  System.Generics.Collections,
  Gp.Js,
  Gp.Unicode;

// The AST types are implementation-private; interface signatures
// use TObject and are cast at the implementation seam.

type
  TEmojiProperty = (epNone, epBasic, epKeycap, epFlag, epTag, epModifier, epZWJ, epRGI);
  TEmojiSequence = record
    Offset: Integer;
    Count: Byte;
    Kind: TEmojiProperty;
  end;

  TUnicodePropertyRange = record
    First, Last: Integer;
  end;
  TUnicodePropertyAlias = record
    Name: string;
    Offset, Count: Integer;
  end;
  TUnicodeCaseEquivalent = record
    CodePoint, Offset, Count: Integer;
  end;

  TReNodeKind = (
    reAlt, reSeq, reChar, reAny, reClass, reGroup,
    reBackref, reAnchorStart, reAnchorEnd,
    reWordBoundary, reNotWordBoundary, reLookahead, reRepeat,
    reLookbehind, reClassUnion, reClassIntersect, reClassSubtract,
    reClassNegate);

  TReNode = class
    Kind: TReNodeKind;
    Modifiers: TGpJsRegExpModifiers;
    Cp: Integer;
    Child: TReNode;
    Child2: TReNode;
    PropertyOffset, PropertyCount: Integer;
    HasUnicodeProperty, PropertyNegated: Boolean;
    EmojiProperty: TEmojiProperty;
    Items: TArray<TReNode>;
    MinCount: Integer;
    MaxCount: Integer;
    Lazy: Boolean;
    Capture: Integer;
    FirstRepeatCapture, LastRepeatCapture: Integer;
    BackrefName: string;
    Positive: Boolean;
    Negated: Boolean;
    Ranges: TArray<Integer>;
    Strings: TArray<TArray<Integer>>;
    StringLengths: TArray<Integer>;
    SetDigit: Boolean;
    SetNotDigit: Boolean;
    SetSpace: Boolean;
    SetNotSpace: Boolean;
    SetWord: Boolean;
    SetNotWord: Boolean;
    constructor Create(const AKind: TReNodeKind);
    destructor Destroy; override;
  end;

{$I Gp.Js.EmojiSequences.inc}
{$I Gp.Js.UnicodeProperties.inc}

constructor TReNode.Create(const AKind: TReNodeKind);
begin
  inherited Create;
  Kind := AKind;
  Positive := True;
end;

destructor TReNode.Destroy;
var
  N: TReNode;
begin
  Child.Free;
  Child2.Free;
  for N in Items do
    N.Free;
  inherited Destroy;
end;

function DecodeRunes(const S: string; const AUnicode: Boolean): TArray<Integer>;
var
  I, Cp, Lo: Integer;
begin
  SetLength(Result, Length(S));
  I := 1;
  var Count := 0;
  while I <= Length(S) do
  begin
    Cp := Ord(S[I]);
    if AUnicode and (Cp >= $D800) and (Cp <= $DBFF) and (I < Length(S)) then
    begin
      Lo := Ord(S[I + 1]);
      if (Lo >= $DC00) and (Lo <= $DFFF) then
      begin
        Cp := $10000 + ((Cp - $D800) shl 10) + (Lo - $DC00);
        Inc(I);
      end;
    end;
    Result[Count] := Cp;
    Inc(Count);
    Inc(I);
  end;
  SetLength(Result, Count);
end;

function IsDigitCp(const Cp: Integer): Boolean;
begin
  Result := (Cp >= Ord('0')) and (Cp <= Ord('9'));
end;

function IsSpaceCp(const Cp: Integer): Boolean;
begin
  Result := (Cp = 9) or (Cp = 10) or (Cp = 11) or (Cp = 12) or (Cp = 13) or
    (Cp = $20) or (Cp = $A0) or (Cp = $1680) or
    (Cp >= $2000) and (Cp <= $200A) or
    (Cp = $2028) or (Cp = $2029) or (Cp = $202F) or (Cp = $205F) or
    (Cp = $3000) or (Cp = $FEFF);
end;

function IsWordCp(const Cp: Integer; const AUnicodeCaseI: Boolean): Boolean;
begin
  Result := ((Cp >= Ord('a')) and (Cp <= Ord('z'))) or
    ((Cp >= Ord('A')) and (Cp <= Ord('Z'))) or IsDigitCp(Cp) or (Cp = Ord('_')) or
    (AUnicodeCaseI and ((Cp = $017F) or (Cp = $212A)));
end;

function IsLineTerminator(const Cp: Integer): Boolean;
begin
  Result := (Cp = 10) or (Cp = 13) or (Cp = $2028) or (Cp = $2029);
end;

function FoldCp(const Cp: Integer; const AUnicode: Boolean): Integer;
begin
  // Simple case folding via the OS. Some code points (e.g. Greek iota with
  // dialytika and tonos, Hebrew Yiddish ligatures) are not folded by the OS
  // AnsiUpperCase, so handle them explicitly (see unicode_full_case_folding.js
  // in test262).
  if AUnicode then
    case Cp of
      $0131: Exit(Cp);
      $017F: Exit(Ord('S'));
      $212A: Exit(Ord('K'));
      $1FD3: Exit($0390);
      $1FE3: Exit($03B0);
      $FB06: Exit($FB05);
    end;
  if (Cp >= Ord('a')) and (Cp <= Ord('z')) then
    Exit(Cp - 32);
  var S := AnsiUpperCase(TGpUnicode.CodePointToString(Cardinal(Cp)));
  if Length(S) = 1 then
  begin
    if AUnicode or (Cp < 128) or (Ord(S[1]) >= 128) then
      Exit(Ord(S[1]));
  end
  else if (Length(S) = 2) and S[1].IsHighSurrogate and S[2].IsLowSurrogate then
    Exit(TGpUnicode.SurrogatePairToCodePoint(S[1], S[2]));
  Result := Cp;
end;

// ---- pattern parser ----

type
  TReParser = class
    FCps: TArray<Integer>;
    FPos: Integer;
    FGroupCount: Integer;
    FTotalCaptures: Integer;
    FHasNamedCapture: Boolean;
    FGroupNames: TStringList;
    FNamedReferences: TArray<string>;
    FUnicode: Boolean;
    FSetMode: Boolean;
    FModifiers: TGpJsRegExpModifiers;
    constructor Create(const APattern: string; const AUnicode: Boolean;
      const ASetMode: Boolean = False);
    destructor Destroy; override;
    function Failed: Boolean;
    function ParseAlt: TReNode;
    function ParseSeq: TReNode;
    function ParseTerm: TReNode;
    function ParseAtom: TReNode;
    function ParseClass: TReNode;
    function ParseClassOperand(out ASingleOperand: Boolean): TReNode;
    function ParseClassStrings: TReNode;
    function ParseGroupName(out AName: string): Boolean;
    function ParseEscapeCp(out ACp: Integer; out ASet: Integer;
      out AProp: string): Boolean;
    // ASet: 0 none, 1 digit, 2 notdigit, 3 space, 4 notspace,
    // 5 word, 6 notword, 7 Unicode property (AProp set)
    function Peek: Integer;
    function Next: Integer;
    function Eat(const Cp: Integer): Boolean;
  end;

constructor TReParser.Create(const APattern: string; const AUnicode: Boolean;
  const ASetMode: Boolean = False);
begin
  inherited Create;
  FCps := DecodeRunes(APattern, AUnicode);
  FUnicode := AUnicode;
  FSetMode := ASetMode;
  FGroupNames := TStringList.Create;
  FGroupNames.CaseSensitive := True;
  FGroupNames.Add(''); // index 0 unused
  var Depth := 0;
  var Index := 0;
  while Index < Length(FCps) do
  begin
    case FCps[Index] of
      Ord('\'): Inc(Index);
      Ord('['):
        if (Depth = 0) or FSetMode then
          Inc(Depth);
      Ord(']'):
        if Depth > 0 then
          Dec(Depth);
      Ord('('):
        if Depth = 0 then
        begin
          if (Index + 1 >= Length(FCps)) or (FCps[Index + 1] <> Ord('?')) then
            Inc(FTotalCaptures)
          else if (Index + 3 < Length(FCps)) and (FCps[Index + 2] = Ord('<')) and
            (FCps[Index + 3] <> Ord('=')) and (FCps[Index + 3] <> Ord('!')) then
          begin
            Inc(FTotalCaptures);
            FHasNamedCapture := True;
          end;
        end;
    end;
    Inc(Index);
  end;
end;

destructor TReParser.Destroy;
begin
  FGroupNames.Free;
  inherited Destroy;
end;

function TReParser.Failed: Boolean;
begin
  Result := FPos < 0;
end;

function TReParser.Peek: Integer;
begin
  if (FPos >= 0) and (FPos < Length(FCps)) then
    Result := FCps[FPos]
  else
    Result := -1;
end;

function TReParser.Next: Integer;
begin
  Result := Peek;
  if Result >= 0 then
    Inc(FPos);
end;

function TReParser.Eat(const Cp: Integer): Boolean;
begin
  Result := Peek = Cp;
  if Result then
    Inc(FPos);
end;

function HexVal(const Cp: Integer): Integer;
begin
  if (Cp >= Ord('0')) and (Cp <= Ord('9')) then
    Exit(Cp - Ord('0'));
  if (Cp >= Ord('a')) and (Cp <= Ord('f')) then
    Exit(Cp - Ord('a') + 10);
  if (Cp >= Ord('A')) and (Cp <= Ord('F')) then
    Exit(Cp - Ord('A') + 10);
  Result := -1;
end;

// Syntax characters that may be escaped with a backslash even in unicode
// mode (Annex B identity escapes are not applied there).
function IsSyntaxChar(const C: Integer): Boolean;
begin
  Result := (C = Ord('^')) or (C = Ord('$')) or (C = Ord('\')) or
    (C = Ord('.')) or (C = Ord('*')) or (C = Ord('+')) or (C = Ord('?')) or
    (C = Ord('(')) or (C = Ord(')')) or (C = Ord('[')) or (C = Ord(']')) or
    (C = Ord('{')) or (C = Ord('}')) or (C = Ord('|')) or (C = Ord('/'));
end;

// A RegExp named-capture GroupSpecifier must be an IdentifierName:
// first code point ID_Start ($, _, or Unicode ID_Start), subsequent
// code points ID_Continue (additionally $, _, U+200C, U+200D).
function IsIDStartCP(const ACp: Cardinal): Boolean; inline;
begin
  Result := (ACp = Ord('$')) or (ACp = Ord('_')) or
    TGpUnicode.IsIDStartCodePoint(ACp);
end;

function IsIDPartCP(const ACp: Cardinal): Boolean; inline;
begin
  Result := (ACp = Ord('$')) or (ACp = $200C) or (ACp = $200D) or
    TGpUnicode.IsIDContinueCodePoint(ACp);
end;

function DecodeCpAt(const S: string; var APos: Integer; out ACp: Cardinal): Boolean;
var
  Lo: Integer;
begin
  Result := False;
  ACp := 0;
  if (APos < 1) or (APos > Length(S)) then
    Exit;
  ACp := Ord(S[APos]);
  if (ACp >= $D800) and (ACp <= $DBFF) and (APos < Length(S)) then
  begin
    Lo := Ord(S[APos + 1]);
    if (Lo >= $DC00) and (Lo <= $DFFF) then
    begin
      ACp := $10000 + ((ACp - $D800) shl 10) + (Cardinal(Lo) - $DC00);
      Inc(APos);
    end;
  end;
  Result := True;
end;

function IsValidIdentifierName(const S: string): Boolean;
var
  P: Integer;
  Cp: Cardinal;
begin
  Result := False;
  if S = '' then
    Exit;
  P := 1;
  if not DecodeCpAt(S, P, Cp) then
    Exit;
  if not IsIDStartCP(Cp) then
    Exit;
  Inc(P);
  while P <= Length(S) do
  begin
    if not DecodeCpAt(S, P, Cp) then
      Exit;
    if not IsIDPartCP(Cp) then
      Exit;
    Inc(P);
  end;
  Result := True;
end;

// Append code point ACp as UTF-16 (surrogate pair for supplementary planes).
procedure AppendCp(var AName: string; const ACp: Integer); inline;
begin
  if ACp <= $FFFF then
    AName := AName + Char(ACp)
  else
  begin
    var SurrogateCP := ACp - $10000;
    AName := AName + Char($D800 + (SurrogateCP shr 10));
    AName := AName + Char($DC00 + (SurrogateCP and $3FF));
  end;
end;

function UnicodePropertyIndex(const AName: string): Integer;
begin
  var Lo := Low(UnicodePropertyAliases);
  var Hi := High(UnicodePropertyAliases);
  while Lo <= Hi do
  begin
    var Mid := (Lo + Hi) div 2;
    var Order := CompareStr(AName, UnicodePropertyAliases[Mid].Name);
    if Order = 0 then
      Exit(Mid);
    if Order < 0 then
      Hi := Mid - 1
    else
      Lo := Mid + 1;
  end;
  Result := -1;
end;

function UnicodePropMatches(const ANode: TReNode; const ACp: Integer): Boolean;
begin
  var Lo := ANode.PropertyOffset;
  var Hi := Lo + ANode.PropertyCount - 1;
  while Lo <= Hi do
  begin
    var Mid := (Lo + Hi) div 2;
    var Entry := UnicodePropertyRanges[Mid];
    if ACp < Entry.First then
      Hi := Mid - 1
    else if ACp > Entry.Last then
      Lo := Mid + 1
    else
      Exit(True);
  end;
  Result := False;
end;

function UnicodeCasePropertyMatches(const ANode: TReNode; const ACp: Integer;
  const AComplement: Boolean): Boolean;
begin
  var Lo := Low(UnicodeCaseEquivalents);
  var Hi := High(UnicodeCaseEquivalents);
  while Lo <= Hi do
  begin
    var Mid := (Lo + Hi) div 2;
    var Entry := UnicodeCaseEquivalents[Mid];
    if ACp < Entry.CodePoint then
      Hi := Mid - 1
    else if ACp > Entry.CodePoint then
      Lo := Mid + 1
    else
    begin
      for var I := Entry.Offset to Entry.Offset + Entry.Count - 1 do
        if UnicodePropMatches(ANode, UnicodeCasePoints[I]) xor AComplement then
          Exit(True);
      Break;
    end;
  end;
  Result := False;
end;

function EmojiPropertyKind(const AName: string): TEmojiProperty;
begin
  if AName = 'Basic_Emoji' then
    Exit(epBasic);
  if AName = 'Emoji_Keycap_Sequence' then
    Exit(epKeycap);
  if AName = 'RGI_Emoji_Flag_Sequence' then
    Exit(epFlag);
  if AName = 'RGI_Emoji_Tag_Sequence' then
    Exit(epTag);
  if AName = 'RGI_Emoji_Modifier_Sequence' then
    Exit(epModifier);
  if AName = 'RGI_Emoji_ZWJ_Sequence' then
    Exit(epZWJ);
  if AName = 'RGI_Emoji' then
    Exit(epRGI);
  Result := epNone;
end;

function TReParser.ParseEscapeCp(out ACp: Integer; out ASet: Integer;
  out AProp: string): Boolean;
var
  C, H1, H2, H3, H4, V: Integer;
begin
  ACp := 0;
  ASet := 0;
  AProp := '';
  Result := True;
  C := Next;
  if C < 0 then
  begin
    FPos := -1;
    Exit(False);
  end;
  case C of
    Ord('d'): ASet := 1;
    Ord('D'): ASet := 2;
    Ord('s'): ASet := 3;
    Ord('S'): ASet := 4;
    Ord('w'): ASet := 5;
    Ord('W'): ASet := 6;
    Ord('n'): ACp := 10;
    Ord('r'): ACp := 13;
    Ord('t'): ACp := 9;
    Ord('f'): ACp := 12;
    Ord('v'): ACp := 11;
    Ord('0')..Ord('7'):
      begin
        ACp := C - Ord('0');
        if FUnicode and ((C <> Ord('0')) or IsDigitCp(Peek)) then
        begin
          FPos := -1;
          Exit(False);
        end;
        if not FUnicode then
        begin
          var Remaining := 1;
          if C <= Ord('3') then
            Remaining := 2;
          while (Remaining > 0) and (Peek >= Ord('0')) and (Peek <= Ord('7')) do
          begin
            ACp := ACp * 8 + Next - Ord('0');
            Dec(Remaining);
          end;
        end;
      end;
    Ord('p'), Ord('P'):
      begin
        if not (FUnicode or FSetMode) then
        begin
          ACp := C; // Annex B identity escape outside u/v modes
          Exit;
        end;
        if not Eat(Ord('{')) then
        begin
          FPos := -1;
          Exit(False);
        end;
        var PName := '';
        while (Peek >= 0) and (Peek <> Ord('}')) do
          PName := PName + Char(Next);
        if not Eat(Ord('}')) or ((UnicodePropertyIndex(PName) < 0) and
          (not FSetMode or (C = Ord('P')) or (EmojiPropertyKind(PName) = epNone))) then
        begin
          FPos := -1;
          Exit(False);
        end;
        ASet := 7;
        AProp := PName;
        if C = Ord('P') then
          AProp := 'not:' + AProp;
      end;
    Ord('x'):
      begin
        var EscapeStart := FPos;
        H1 := HexVal(Next);
        H2 := HexVal(Next);
        if (H1 < 0) or (H2 < 0) then
        begin
          if not FUnicode then
          begin
            FPos := EscapeStart;
            ACp := Ord('x');
            Exit(True);
          end;
          FPos := -1;
          Exit(False);
        end;
        ACp := H1 * 16 + H2;
      end;
    Ord('c'):
      // \c ControlLetter: A-Z/a-z -> control char 1..26.
      // In u/v modes \c must be followed by a ControlLetter (else SyntaxError,
      // \c alone included); outside u/v (Annex B) \c<letter> -> control char,
      // \c<other> -> legacy literal 'c'.
      begin
        var Ctl := Peek;
        var IsCtl := ((Ctl >= Ord('A')) and (Ctl <= Ord('Z'))) or
          ((Ctl >= Ord('a')) and (Ctl <= Ord('z')));
        if IsCtl then
        begin
          Inc(FPos);
          ACp := Ctl and $1F; // 1..26
        end
        else if not (FUnicode or FSetMode) then
          ACp := Ord('c')    // \c<other>: legacy literal 'c' (other unconsumed)
        else
        begin
          FPos := -1;        // \c without ControlLetter in u/v: SyntaxError
          Exit(False);
        end;
      end;
    Ord('u'):
      begin
        if FUnicode and Eat(Ord('{')) then
        begin
          V := 0;
          var Any := False;
          while True do
          begin
            C := Next;
            if C = Ord('}') then
              Break;
            H1 := HexVal(C);
            if (H1 < 0) or (C < 0) then
            begin
              FPos := -1;
              Exit(False);
            end;
            V := V * 16 + H1;
            if V > $10FFFF then
            begin
              FPos := -1;
              Exit(False);
            end;
            Any := True;
          end;
          if not Any then
          begin
            FPos := -1;
            Exit(False);
          end;
          ACp := V;
        end
        else
        begin
          var EscapeStart := FPos;
          H1 := HexVal(Next); H2 := HexVal(Next);
          H3 := HexVal(Next); H4 := HexVal(Next);
          if (H1 < 0) or (H2 < 0) or (H3 < 0) or (H4 < 0) then
          begin
            if not FUnicode then
            begin
              FPos := EscapeStart;
              ACp := Ord('u');
              Exit(True);
            end;
            FPos := -1;
            Exit(False);
          end;
          ACp := H1 * 4096 + H2 * 256 + H3 * 16 + H4;
        end;
      // Combine surrogate pair escapes: \uD834\uDF06 -> U+1D306. With the u
      // flag, two consecutive surrogate escapes form one supplementary code
      // point, matching a single decoded subject code point (DecodeRunes
      // already combines subject surrogate pairs).
       if FUnicode and (ACp >= $D800) and (ACp <= $DBFF) and (Peek = Ord('\')) then
      begin
        var Tmp := FPos + 1; // char after the backslash of the next escape
        if (Tmp < Length(FCps)) and (FCps[Tmp] = Ord('u')) then
        begin
          var Tmp2 := Tmp + 1; // first hex digit
          var V2 := 0;
          var Ok := True;
          for var J := 0 to 3 do
          begin
            if Tmp2 >= Length(FCps) then begin Ok := False; Break; end;
            var H := HexVal(FCps[Tmp2]);
            if H < 0 then begin Ok := False; Break; end;
            V2 := V2 * 16 + H;
            Inc(Tmp2);
          end;
          if Ok and (V2 >= $DC00) and (V2 <= $DFFF) then
          begin
            ACp := $10000 + ((ACp - $D800) shl 10) + (V2 - $DC00);
            FPos := Tmp2; // consume the low-surrogate escape
          end;
        end;
      end;
      end;
  else
    // Annex B identity escape outside u/v modes. In unicode mode only a
    // syntax character may be escaped; any other backslash escape is a
    // legacy extension and must be a SyntaxError.
    if not (FUnicode or FSetMode) then
      ACp := C
    else if IsSyntaxChar(C) then
      ACp := C
    else
    begin
      FPos := -1;
      Exit(False);
    end;
  end;
end;

function TReParser.ParseGroupName(out AName: string): Boolean;
begin
  AName := '';
  while (Peek >= 0) and (Peek <> Ord('>')) do
  begin
    if not Eat(Ord('\')) then
    begin
      AppendCp(AName, Next);
      Continue;
    end;
    if Peek <> Ord('u') then
    begin
      FPos := -1;
      Exit(False);
    end;
    var SavedUnicode := FUnicode;
    FUnicode := True;
    var Cp, EscapeKind: Integer;
    var PropertyName: string;
    var Valid := ParseEscapeCp(Cp, EscapeKind, PropertyName);
    FUnicode := SavedUnicode;
    if not Valid then
      Exit(False);
    AppendCp(AName, Cp);
  end;
  Result := Eat(Ord('>')) and IsValidIdentifierName(AName);
  if not Result then
    FPos := -1;
end;

function ClassNodeFromSet(const ASet: Integer): TReNode;
begin
  Result := TReNode.Create(reClass);
  case ASet of
    1: Result.SetDigit := True;
    2: Result.SetNotDigit := True;
    3: Result.SetSpace := True;
    4: Result.SetNotSpace := True;
    5: Result.SetWord := True;
    6: Result.SetNotWord := True;
  end;
end;

procedure AddStringLength(const ANode: TReNode; const ALength: Integer);
begin
  if ALength = 1 then
    Exit;
  for var Len in ANode.StringLengths do
    if Len = ALength then
      Exit;
  ANode.StringLengths := ANode.StringLengths + [ALength];
end;

procedure SetClassProperty(const ANode: TReNode; const AName: string);
begin
  var Name := AName;
  ANode.PropertyNegated := Name.StartsWith('not:');
  if ANode.PropertyNegated then
    Delete(Name, 1, 4);
  var Index := UnicodePropertyIndex(Name);
  if Index >= 0 then
  begin
    ANode.HasUnicodeProperty := True;
    ANode.PropertyOffset := UnicodePropertyAliases[Index].Offset;
    ANode.PropertyCount := UnicodePropertyAliases[Index].Count;
    Exit;
  end;
  ANode.EmojiProperty := EmojiPropertyKind(Name);
  for var Len := 2 to MaxEmojiLength do
    if Len in EmojiLengths[ANode.EmojiProperty] then
      AddStringLength(ANode, Len);
end;

function IsClassSetPunctuator(const ACp: Integer): Boolean;
begin
  Result := (ACp >= 0) and (ACp < 128) and
    (Pos(Char(ACp), '!#$%&*+,.:;<=>?@^`~') <> 0);
end;

function TReParser.ParseClassStrings: TReNode;
begin
  Result := nil;
  if not Eat(Ord('{')) then
  begin
    FPos := -1;
    Exit;
  end;
  var Node := TReNode.Create(reClass);
  try
    var Text: TArray<Integer>;
    var Cp, SetKind: Integer;
    var PropName: string;
    while True do
    begin
      Cp := Next;
      if (Cp = Ord('|')) or (Cp = Ord('}')) then
      begin
        Node.Strings := Node.Strings + [Text];
        AddStringLength(Node, Length(Text));
        Text := nil;
        if Cp = Ord('}') then
          Break;
        Continue;
      end;
      if Cp = Ord('\') then
      begin
        if Eat(Ord('b')) then
          Cp := 8
        else if IsClassSetPunctuator(Peek) then
          Cp := Next
        else if not ParseEscapeCp(Cp, SetKind, PropName) or (SetKind <> 0) then
          Cp := -1;
      end
      else if ((Cp >= 0) and (Cp < 128) and (Pos(Char(Cp), '()[]{/-') <> 0)) or
        (IsClassSetPunctuator(Cp) and (Peek = Cp)) then
        Cp := -1;
      if (Cp < 0) or (Cp > $10FFFF) then
      begin
        FPos := -1;
        Exit;
      end;
      Text := Text + [Cp];
    end;
    TArray.Sort<Integer>(Node.StringLengths);
    Result := Node;
    Node := nil;
  finally
    Node.Free;
  end;
end;

function IsReservedClassSetChar(const ACp, ANext: Integer): Boolean;
begin
  Result := (ACp >= 0) and (ACp < 128) and
    ((Pos(Char(ACp), '(){}[/|-') <> 0) or
     ((ACp = ANext) and IsClassSetPunctuator(ACp)));
end;

function TReParser.ParseClassOperand(out ASingleOperand: Boolean): TReNode;
var
  Terms: TArray<TReNode>;
  Leaf: TReNode;
  OperandCount: Integer;
  HasRange: Boolean;
  LoCp, HiCp, SetKind, LoSet: Integer;
  LoProp, HiProp: string;
  Nested: TReNode;
  PropLeaf: TReNode;

  procedure FlushLeaf;
  begin
    if (Length(Leaf.Ranges) > 0) or Leaf.SetDigit or Leaf.SetNotDigit or
      Leaf.SetSpace or Leaf.SetNotSpace or Leaf.SetWord or Leaf.SetNotWord then
    begin
      SetLength(Terms, Length(Terms) + 1);
      Terms[High(Terms)] := Leaf;
      Leaf := TReNode.Create(reClass);
    end;
  end;

  procedure FreeAll;
  var
    N: TReNode;
  begin
    for N in Terms do
      N.Free;
    Leaf.Free;
  end;

  function AtOperator: Integer;
  begin
    Result := 0;
    if not FSetMode then
      Exit;
    if FPos + 1 < Length(FCps) then
    begin
      if (FCps[FPos] = Ord('&')) and (FCps[FPos + 1] = Ord('&')) then
        Result := 1
      else if (FCps[FPos] = Ord('-')) and (FCps[FPos + 1] = Ord('-')) then
        Result := 2;
    end;
  end;

var
  UnionNode: TReNode;
begin
  Terms := nil;
  Leaf := TReNode.Create(reClass);
  OperandCount := 0;
  HasRange := False;
  ASingleOperand := False;
  while True do
  begin
    if FPos < 0 then
    begin
      FreeAll;
      Exit(nil);
    end;
    // An empty class `[]` (or `[^]`) is valid: it matches nothing
    // (everything when negated). Stop at `]` even when no range was read.
    if Peek = Ord(']') then
      Break;
    if Peek < 0 then
    begin
      FPos := -1;
      FreeAll;
      Exit(nil);
    end;
    if AtOperator <> 0 then
      Break;
    Inc(OperandCount);
    if FSetMode and (Peek = Ord('[')) then
    begin
      Inc(FPos);
      FlushLeaf;
      Nested := ParseClass;
      if Nested = nil then
      begin
        FreeAll;
        Exit(nil);
      end;
      SetLength(Terms, Length(Terms) + 1);
      Terms[High(Terms)] := Nested;
      Continue;
    end;
    LoProp := '';
    if Peek = Ord('\') then
    begin
      Inc(FPos);
      if FSetMode and Eat(Ord('q')) then
      begin
        FlushLeaf;
        Nested := ParseClassStrings;
        if Nested = nil then
        begin
          FreeAll;
          Exit(nil);
        end;
        Terms := Terms + [Nested];
        Continue;
      end;
      // \b inside a class is backspace
      if Peek = Ord('b') then
      begin
        Inc(FPos);
        LoCp := 8;
        LoSet := 0;
      end
      else if FSetMode and IsClassSetPunctuator(Peek) then
      begin
        LoCp := Next;
        LoSet := 0;
      end
      else if not ParseEscapeCp(LoCp, LoSet, LoProp) then
      begin
        FreeAll;
        Exit(nil);
      end;
    end
    else
    begin
      LoCp := Next;
      if FSetMode and IsReservedClassSetChar(LoCp, Peek) then
      begin
        FPos := -1;
        FreeAll;
        Exit(nil);
      end;
      LoSet := 0;
    end;
    if LoSet <> 0 then
    begin
      // In unicode mode, a CharacterClassEscape cannot be a range boundary:
      // \d-a (left side) is a SyntaxError. The right side ([a-\d]) is
      // rejected below in the range handler when SetKind <> 0.
      if (FUnicode or FSetMode) and (Peek = Ord('-')) and
        (FPos + 1 < Length(FCps)) and (FCps[FPos + 1] <> Ord(']')) and
        (not FSetMode or (FCps[FPos + 1] <> Ord('-'))) then
      begin
        FPos := -1;
        FreeAll;
        Exit(nil);
      end;
      if LoSet = 7 then
      begin
        FlushLeaf;
        PropLeaf := TReNode.Create(reClass);
        SetClassProperty(PropLeaf, LoProp);
        Terms := Terms + [PropLeaf];
        Continue;
      end;
      case LoSet of
        1: Leaf.SetDigit := True;
        2: Leaf.SetNotDigit := True;
        3: Leaf.SetSpace := True;
        4: Leaf.SetNotSpace := True;
        5: Leaf.SetWord := True;
        6: Leaf.SetNotWord := True;
      end;
      Continue;
    end;
    // Range? In v mode '--' is subtraction, not a range dash.
    if (Peek = Ord('-')) and (FPos + 1 < Length(FCps)) and
      (FCps[FPos + 1] <> Ord(']')) and
      (not (FSetMode and (FCps[FPos + 1] = Ord('-')))) then
    begin
      HasRange := True;
      Inc(FPos); // '-'
      HiProp := '';
      if Peek = Ord('\') then
      begin
        Inc(FPos);
        if FSetMode and IsClassSetPunctuator(Peek) then
          HiCp := Next
        else if not ParseEscapeCp(HiCp, SetKind, HiProp) or (SetKind <> 0) then
        begin
          FPos := -1;
          FreeAll;
          Exit(nil);
        end;
      end
      else
      begin
        HiCp := Next;
        if FSetMode and IsReservedClassSetChar(HiCp, Peek) then
          HiCp := -1;
      end;
      if HiCp < LoCp then
      begin
        FPos := -1;
        FreeAll;
        Exit(nil);
      end;
      SetLength(Leaf.Ranges, Length(Leaf.Ranges) + 2);
      Leaf.Ranges[High(Leaf.Ranges) - 1] := LoCp;
      Leaf.Ranges[High(Leaf.Ranges)] := HiCp;
    end
    else
    begin
      SetLength(Leaf.Ranges, Length(Leaf.Ranges) + 2);
      Leaf.Ranges[High(Leaf.Ranges) - 1] := LoCp;
      Leaf.Ranges[High(Leaf.Ranges)] := LoCp;
    end;
  end;
  ASingleOperand := (OperandCount = 1) and not HasRange;
  FlushLeaf;
  if Length(Terms) = 0 then
    Exit(Leaf);
  if Length(Terms) = 1 then
  begin
    Result := Terms[0];
    Leaf.Free;
    Exit;
  end;
  UnionNode := TReNode.Create(reClassUnion);
  UnionNode.Items := Terms;
  for var Term in Terms do
    for var Len in Term.StringLengths do
      AddStringLength(UnionNode, Len);
  TArray.Sort<Integer>(UnionNode.StringLengths);
  Leaf.Free;
  Result := UnionNode;
end;

function TReParser.ParseClass: TReNode;
var
  Negated, SingleOperand: Boolean;
  Left, Right, Wrap: TReNode;
  Op, PreviousOp: Integer;
begin
  Negated := Eat(Ord('^'));
  Left := ParseClassOperand(SingleOperand);
  if Left = nil then
    Exit(nil);
  PreviousOp := 0;
  while FSetMode and (FPos >= 0) and (FPos + 1 < Length(FCps)) do
  begin
    Op := 0;
    if (FCps[FPos] = Ord('&')) and (FCps[FPos + 1] = Ord('&')) then
      Op := 1
    else if (FCps[FPos] = Ord('-')) and (FCps[FPos + 1] = Ord('-')) then
      Op := 2;
    if Op = 0 then
      Break;
    Inc(FPos, 2);
    if not SingleOperand or ((PreviousOp <> 0) and (Op <> PreviousOp)) or
      ((Op = 1) and (Peek = Ord('&'))) then
    begin
      Left.Free;
      FPos := -1;
      Exit(nil);
    end;
    Right := ParseClassOperand(SingleOperand);
    if Right = nil then
    begin
      Left.Free;
      Exit(nil);
    end;
    if not SingleOperand then
    begin
      Left.Free;
      Right.Free;
      FPos := -1;
      Exit(nil);
    end;
    PreviousOp := Op;
    if Op = 1 then
      Wrap := TReNode.Create(reClassIntersect)
    else
      Wrap := TReNode.Create(reClassSubtract);
    Wrap.Child := Left;
    Wrap.Child2 := Right;
    if (Op = 2) or (Length(Right.StringLengths) <> 0) then
      Wrap.StringLengths := Left.StringLengths;
    Left := Wrap;
  end;
  if (Peek <> Ord(']')) then
  begin
    Left.Free;
    FPos := -1;
    Exit(nil);
  end;
  Inc(FPos);
  if Negated then
  begin
    if Length(Left.StringLengths) <> 0 then
    begin
      Left.Free;
      FPos := -1;
      Exit(nil);
    end;
    Wrap := TReNode.Create(reClassNegate);
    Wrap.Child := Left;
    Result := Wrap;
  end
  else
    Result := Left;
end;
function TReParser.ParseAtom: TReNode;
var
  C, Cp, SetKind: Integer;
  Name: string;
begin
  Result := nil;
  C := Next;
  if C < 0 then
  begin
    FPos := -1;
    Exit;
  end;
  case C of
    Ord('('):
      begin
        var Capture := 0;
        var IsLook := 0; // 0 group, 1 lookahead+, 2 lookahead-, 3 lookbehind+, 4 lookbehind-
        var SavedModifiers := FModifiers;
        Name := '';
        if Eat(Ord('?')) then
        begin
          if Eat(Ord(':')) then
            Capture := 0
          else if Eat(Ord('=')) then
            IsLook := 1
          else if Eat(Ord('!')) then
            IsLook := 2
          else if Eat(Ord('<')) then
          begin
            if Eat(Ord('=')) then
              IsLook := 3
            else if Eat(Ord('!')) then
              IsLook := 4
            else
            begin
               if not ParseGroupName(Name) then
                 Exit;
              Inc(FGroupCount);
              Capture := FGroupCount;
              while FGroupNames.Count <= Capture do
                FGroupNames.Add('');
              FGroupNames[Capture] := Name;
            end;
          end
          else
          begin
            var Header := '';
            while (Peek = Ord('-')) or (Peek = Ord('i')) or
              (Peek = Ord('m')) or (Peek = Ord('s')) do
              Header := Header + Char(Next);
            var Enable, Disable: TGpJsRegExpModifiers;
            if not Eat(Ord(':')) or not GpJsParseRegExpModifiers(Header, Enable, Disable) then
            begin
              FPos := -1;
              Exit;
            end;
            FModifiers := (FModifiers + Enable) - Disable;
          end;
        end
        else
        begin
          Inc(FGroupCount);
          Capture := FGroupCount;
          while FGroupNames.Count <= Capture do
            FGroupNames.Add('');
        end;
        var Inner: TReNode;
        try
          Inner := ParseAlt;
        finally
          FModifiers := SavedModifiers;
        end;
        if Inner = nil then
          Exit;
        if not Eat(Ord(')')) then
        begin
          Inner.Free;
          FPos := -1;
          Exit;
        end;
        if IsLook = 1 then
        begin
          Result := TReNode.Create(reLookahead);
          Result.Positive := True;
          Result.Child := Inner;
        end
        else if IsLook = 2 then
        begin
          Result := TReNode.Create(reLookahead);
          Result.Positive := False;
          Result.Child := Inner;
        end
        else if IsLook <> 0 then
        begin
          Result := TReNode.Create(reLookbehind);
          Result.Positive := IsLook = 3;
          Result.Child := Inner;
        end
        else
        begin
          Result := TReNode.Create(reGroup);
          Result.Capture := Capture;
          Result.Child := Inner;
        end;
      end;
    Ord('['):
      Result := ParseClass;
    Ord('.'):
      Result := TReNode.Create(reAny);
    Ord('^'):
      Result := TReNode.Create(reAnchorStart);
    Ord('$'):
      Result := TReNode.Create(reAnchorEnd);
    Ord('\'):
      begin
        var B := Peek;
        if (B >= Ord('1')) and (B <= Ord('9')) then
        begin
          var Index := FPos;
          var CaptureIndex: Int64 := 0;
          while (Index < Length(FCps)) and IsDigitCp(FCps[Index]) and
            (CaptureIndex <= FTotalCaptures) do
          begin
            CaptureIndex := CaptureIndex * 10 + FCps[Index] - Ord('0');
            Inc(Index);
          end;
          if CaptureIndex <= FTotalCaptures then
          begin
            FPos := Index;
            Result := TReNode.Create(reBackref);
            Result.Capture := Integer(CaptureIndex);
            Exit;
          end;
          if FUnicode then
          begin
            FPos := -1;
            Exit;
          end;
        end;
        if (B = Ord('k')) and (FUnicode or FHasNamedCapture) then
        begin
          Inc(FPos);
          if not Eat(Ord('<')) then
          begin
            FPos := -1;
            Exit;
          end;
          var BN: string;
          if not ParseGroupName(BN) then
            Exit;
          FNamedReferences := FNamedReferences + [BN];
          Result := TReNode.Create(reBackref);
          Result.BackrefName := BN;
          Exit;
        end;
        if B = Ord('b') then
        begin
          Inc(FPos);
          Result := TReNode.Create(reWordBoundary);
          Exit;
        end;
        if B = Ord('B') then
        begin
          Inc(FPos);
          Result := TReNode.Create(reNotWordBoundary);
          Exit;
        end;
        var PropName: string;
        if not ParseEscapeCp(Cp, SetKind, PropName) then
          Exit;
        if SetKind = 7 then
        begin
          Result := TReNode.Create(reClass);
          SetClassProperty(Result, PropName);
        end
        else if SetKind <> 0 then
          Result := ClassNodeFromSet(SetKind)
        else
        begin
          Result := TReNode.Create(reChar);
          Result.Cp := Cp;
        end;
      end;
  else
    begin
      // In unicode mode the Annex B compatibility extensions are not applied:
      // a closing bracket/brace/paren is not a valid standalone Atom.
      if FUnicode and ((C = Ord(')')) or (C = Ord(']')) or (C = Ord('}'))) then
      begin
        FPos := -1;
        Exit;
      end;
      Result := TReNode.Create(reChar);
      Result.Cp := C;
    end;
  end;
end;

function TReParser.ParseTerm: TReNode;
var
  Atom: TReNode;
  MinC, MaxC: Integer;
  C: Integer;
  Quantified: Boolean;
  AtomIsAssertion: Boolean;
begin
  Result := nil;
  // A quantifier cannot be the first thing in a term (nothing to repeat).
  // In unicode mode the Annex B compatibility extensions are not applied, so a
  // standalone '{' is also invalid here.
  C := Peek;
  if (C = Ord('*')) or (C = Ord('+')) or (C = Ord('?')) then
  begin
    FPos := -1;
    Exit;
  end;
  if C = Ord('{') then
  begin
    var Index := FPos + 1;
    if (Index < Length(FCps)) and IsDigitCp(FCps[Index]) then
    begin
      while (Index < Length(FCps)) and IsDigitCp(FCps[Index]) do
        Inc(Index);
      if (Index < Length(FCps)) and (FCps[Index] = Ord(',')) then
      begin
        Inc(Index);
        while (Index < Length(FCps)) and IsDigitCp(FCps[Index]) do
          Inc(Index);
      end;
      if (Index < Length(FCps)) and (FCps[Index] = Ord('}')) then
      begin
        FPos := -1;
        Exit;
      end;
    end;
    if FUnicode then
    begin
      FPos := -1;
      Exit;
    end;
  end;
  var FirstCapture := FGroupCount + 1;
  Atom := ParseAtom;
  if Atom <> nil then
    Atom.Modifiers := FModifiers;
  if Atom = nil then
    Exit;
  Result := Atom;
  AtomIsAssertion := (Atom.Kind in [reLookbehind, reAnchorStart, reAnchorEnd,
    reWordBoundary, reNotWordBoundary]) or (FUnicode and (Atom.Kind = reLookahead));
  Quantified := False;
  while True do
  begin
    C := Peek;
    if Quantified then
    begin
      // Two quantifiers in a row are not allowed.
      if (C = Ord('*')) or (C = Ord('+')) or (C = Ord('?')) or (C = Ord('{')) then
      begin
        FPos := -1;
        Exit;
      end;
    end;
    if C = Ord('*') then
    begin
      Inc(FPos);
      MinC := 0; MaxC := -1;
    end
    else if C = Ord('+') then
    begin
      Inc(FPos);
      MinC := 1; MaxC := -1;
    end
    else if C = Ord('?') then
    begin
      Inc(FPos);
      MinC := 0; MaxC := 1;
    end
    else if C = Ord('{') then
    begin
      var Save := FPos;
      Inc(FPos);
      var N1: Int64 := 0;
      var Any1 := False;
      while IsDigitCp(Peek) do
      begin
        N1 := N1 * 10 + (Next - Ord('0'));
        Any1 := True;
      end;
      if N1 > High(Integer) then
        N1 := High(Integer); // clamp huge quantifiers; engines cannot iterate that far
      if not Any1 then
      begin
        // '{' that does not start a quantifier.
        if FUnicode then
        begin
          FPos := -1;
          Exit;
        end;
        FPos := Save;
        Break;
      end;
      if Eat(Ord('}')) then
      begin
        MinC := Integer(N1); MaxC := Integer(N1);
      end
      else if Eat(Ord(',')) then
      begin
        if Eat(Ord('}')) then
        begin
          MinC := Integer(N1); MaxC := -1;
        end
        else
        begin
          var N2: Int64 := 0;
          var Any2 := False;
          while IsDigitCp(Peek) do
          begin
            N2 := N2 * 10 + (Next - Ord('0'));
            Any2 := True;
          end;
          if N2 > High(Integer) then
            N2 := High(Integer);
          if Any2 and Eat(Ord('}')) then
          begin
            if N2 < N1 then
            begin
              FPos := -1;
              Exit;
            end;
            MinC := Integer(N1); MaxC := Integer(N2);
          end
          else
          begin
            // Incomplete quantifier '{n,'.
            if FUnicode then
            begin
              FPos := -1;
              Exit;
            end;
            FPos := Save;
            Break;
          end;
        end;
      end
      else
      begin
        // Incomplete quantifier '{n'.
        if FUnicode then
        begin
          FPos := -1;
          Exit;
        end;
        FPos := Save;
        Break;
      end;
    end
    else
      Break;
    if AtomIsAssertion then
    begin
      FPos := -1;
      Exit;
    end;
    var Node := TReNode.Create(reRepeat);
    Node.Child := Result;
    Node.FirstRepeatCapture := FirstCapture;
    Node.LastRepeatCapture := FGroupCount;
    Node.MinCount := MinC;
    Node.MaxCount := MaxC;
    Node.Lazy := Eat(Ord('?'));
    Quantified := True;
    Result := Node;
  end;
end;

function TReParser.ParseSeq: TReNode;
begin
  Result := TReNode.Create(reSeq);
  while (FPos >= 0) and (Peek >= 0) and (Peek <> Ord('|')) and (Peek <> Ord(')')) do
  begin
    var Term := ParseTerm;
    if Term = nil then
    begin
      Result.Free;
      Exit(nil);
    end;
    SetLength(Result.Items, Length(Result.Items) + 1);
    Result.Items[High(Result.Items)] := Term;
  end;
  if FPos < 0 then
  begin
    Result.Free;
    Exit(nil);
  end;
end;

function TReParser.ParseAlt: TReNode;
var
  Seq: TReNode;
begin
  Result := TReNode.Create(reAlt);
  while True do
  begin
    Seq := ParseSeq;
    if Seq = nil then
    begin
      Result.Free;
      Exit(nil);
    end;
    SetLength(Result.Items, Length(Result.Items) + 1);
    Result.Items[High(Result.Items)] := Seq;
    if not Eat(Ord('|')) then
      Break;
  end;
end;

// Captures in different alternatives cannot occur on the same match path.
function CapturePathCount(const ANode: TReNode; const ANames: TStringList;
  const AName: string): Integer;
begin
  Result := 0;
  case ANode.Kind of
    reAlt:
      for var Branch in ANode.Items do
      begin
        var Count := CapturePathCount(Branch, ANames, AName);
        if Count > Result then
          Result := Count;
        if Result > 1 then
          Exit;
      end;
    reSeq:
      for var Term in ANode.Items do
      begin
        Inc(Result, CapturePathCount(Term, ANames, AName));
        if Result > 1 then
          Exit;
      end;
    reGroup, reLookahead, reLookbehind, reRepeat:
      begin
        Result := CapturePathCount(ANode.Child, ANames, AName);
        if (ANode.Capture > 0) and (ANames[ANode.Capture] = AName) then
          Inc(Result);
      end;
  end;
end;

function ValidCaptureNames(const ARoot: TReNode; const ANames: TStringList): Boolean;
begin
  if ANames.Count < 3 then
    Exit(True);
  var Seen := TDictionary<string, Boolean>.Create;
  try
    for var Name in ANames do
      if Name <> '' then
      begin
        var Checked: Boolean;
        if not Seen.TryGetValue(Name, Checked) then
          Seen.Add(Name, False)
        else if not Checked then
        begin
          if CapturePathCount(ARoot, ANames, Name) > 1 then
            Exit(False);
          Seen[Name] := True;
        end;
      end;
    Result := True;
  finally
    Seen.Free;
  end;
end;

// ---- matcher ----

function ClassMatches(const Node: TReNode; const Cp: Integer;
  const ACaseI, AUnicode, ASetMode: Boolean): Boolean;
var
  I: Integer;
  Hit, Folded, LoCp, HiCp, FoldLo, FoldHi, T: Integer;
begin
  if Node.HasUnicodeProperty then
  begin
    var TestComplement := Node.PropertyNegated and not ASetMode;
    Result := UnicodePropMatches(Node, Cp) xor TestComplement;
    if ACaseI and not Result then
      Result := UnicodeCasePropertyMatches(Node, Cp, TestComplement);
    Exit(Result xor (Node.PropertyNegated and ASetMode));
  end;
  Hit := 0;
  Folded := Cp;
  if ACaseI then
    Folded := FoldCp(Cp, AUnicode);
  for I := 0 to (Length(Node.Ranges) div 2) - 1 do
  begin
    LoCp := Node.Ranges[I * 2];
    HiCp := Node.Ranges[I * 2 + 1];
    if (Cp >= LoCp) and (Cp <= HiCp) then
      Inc(Hit);
    if ACaseI then
    begin
      if (Folded >= LoCp) and (Folded <= HiCp) then
        Inc(Hit);
      FoldLo := FoldCp(LoCp, AUnicode);
      FoldHi := FoldCp(HiCp, AUnicode);
      if FoldLo > FoldHi then
      begin
        T := FoldLo; FoldLo := FoldHi; FoldHi := T;
      end;
      if (Folded >= FoldLo) and (Folded <= FoldHi) then
        Inc(Hit);
    end;
  end;
  if Node.SetDigit and IsDigitCp(Cp) then Inc(Hit);
  if Node.SetNotDigit and (not IsDigitCp(Cp)) then Inc(Hit);
  if Node.SetSpace and IsSpaceCp(Cp) then Inc(Hit);
  if Node.SetNotSpace and (not IsSpaceCp(Cp)) then Inc(Hit);
  if Node.SetWord and IsWordCp(Cp, ACaseI and AUnicode) then Inc(Hit);
  if Node.SetNotWord and (not IsWordCp(Cp, ACaseI and AUnicode)) then Inc(Hit);
  Result := (Hit > 0) xor Node.Negated;
end;

function EmojiMatches(const AKind: TEmojiProperty; const ACps: TArray<Integer>;
  const AStart, ALen: Integer): Boolean;
begin
  if (ALen > MaxEmojiLength) or not (ALen in EmojiLengths[AKind]) then
    Exit(False);
  var Lo := Low(EmojiSequences);
  var Hi := High(EmojiSequences);
  while Lo <= Hi do
  begin
    var Mid := (Lo + Hi) div 2;
    var Entry := EmojiSequences[Mid];
    var Order := ALen - Entry.Count;
    if Order = 0 then
      for var I := 0 to ALen - 1 do
      begin
        Order := ACps[AStart + I] - EmojiCodePoints[Entry.Offset + I];
        if Order <> 0 then
          Break;
      end;
    if Order = 0 then
      Exit((AKind = epRGI) or (AKind = Entry.Kind));
    if Order < 0 then
      Hi := Mid - 1
    else
      Lo := Mid + 1;
  end;
  Result := False;
end;

function ClassExprMatches(const Node: TReNode; const ACps: TArray<Integer>;
  const AStart, ALen: Integer;
  const ACaseI, AUnicode, ASetMode: Boolean): Boolean;
begin
  case Node.Kind of
    reClassUnion:
      begin
        Result := False;
        for var Item in Node.Items do
          if ClassExprMatches(Item, ACps, AStart, ALen, ACaseI, AUnicode, ASetMode) then
            Exit(True);
      end;
    reClassIntersect:
      Result := ClassExprMatches(Node.Child, ACps, AStart, ALen, ACaseI, AUnicode, ASetMode) and
        ClassExprMatches(Node.Child2, ACps, AStart, ALen, ACaseI, AUnicode, ASetMode);
    reClassSubtract:
      Result := ClassExprMatches(Node.Child, ACps, AStart, ALen, ACaseI, AUnicode, ASetMode) and
        not ClassExprMatches(Node.Child2, ACps, AStart, ALen, ACaseI, AUnicode, ASetMode);
    reClassNegate:
      Result := (ALen = 1) and
        not ClassExprMatches(Node.Child, ACps, AStart, ALen, ACaseI, AUnicode, ASetMode);
  else
    if Node.EmojiProperty <> epNone then
      Exit(EmojiMatches(Node.EmojiProperty, ACps, AStart, ALen));
    if Length(Node.Strings) = 0 then
      Exit((ALen = 1) and ClassMatches(Node, ACps[AStart], ACaseI, AUnicode, ASetMode));
    for var Text in Node.Strings do
    begin
      if Length(Text) <> ALen then
        Continue;
      var I := 0;
      while (I < ALen) and ((Text[I] = ACps[AStart + I]) or
        (ACaseI and (FoldCp(Text[I], AUnicode) = FoldCp(ACps[AStart + I], AUnicode)))) do
        Inc(I);
      if I = ALen then
        Exit(True);
    end;
    Result := False;
  end;
end;

constructor TGpJsRegExp.Create(const APattern, AFlags: string);
begin
  inherited Create;
  FPattern := APattern;
  FFlags := AFlags;
  FSetMode := Pos('v', AFlags) > 0;
  FUnicodeMode := (Pos('u', AFlags) > 0) or FSetMode;
end;

destructor TGpJsRegExp.Destroy;
begin
  FRoot.Free;
  inherited Destroy;
end;

function TGpJsRegExp.HasFlag(const C: Char): Boolean;
begin
  Result := Pos(C, FFlags) > 0;
end;

class function TGpJsRegExp.TryCreate(const APattern, AFlags: string;
  out ARegExp: TGpJsRegExp): Boolean;
var
  I: Integer;
  Seen: array[0..255] of Boolean;
  Parser: TReParser;
  Root: TReNode;
  Norm: string;
begin
  ARegExp := nil;
  Result := False;
  for I := 1 to Length(AFlags) do
    if Pos(AFlags[I], 'dgimsuvy') = 0 then
      Exit;
  for I := 0 to High(Seen) do
    Seen[I] := False;
  for I := 1 to Length(AFlags) do
  begin
    if Seen[Ord(AFlags[I])] then
      Exit; // duplicate flag
    Seen[Ord(AFlags[I])] := True;
  end;
  if Seen[Ord('u')] and Seen[Ord('v')] then
    Exit;
  Norm := '';
  for I := 1 to Length('dgimsuvy') do
    if Seen[Ord('dgimsuvy'[I])] then
      Norm := Norm + 'dgimsuvy'[I];
  Parser := TReParser.Create(APattern, Seen[Ord('u')] or Seen[Ord('v')],
    Seen[Ord('v')]);
  if Seen[Ord('i')] then Include(Parser.FModifiers, gpJsRegExpCase);
  if Seen[Ord('m')] then Include(Parser.FModifiers, gpJsRegExpMultiline);
  if Seen[Ord('s')] then Include(Parser.FModifiers, gpJsRegExpDotAll);
  Root := Parser.ParseAlt;
  for var Name in Parser.FNamedReferences do
    if Parser.FGroupNames.IndexOf(Name) < 0 then
    begin
      Parser.FPos := -1;
      Break;
    end;
  if (Root = nil) or (Parser.FPos < 0) or (Parser.FPos < Length(Parser.FCps)) or
    not ValidCaptureNames(Root, Parser.FGroupNames) then
  begin
    Root.Free;
    Parser.Free;
    Exit;
  end;
  ARegExp := TGpJsRegExp.Create(APattern, Norm);
  ARegExp.FRoot := Root;
  ARegExp.FGroupCount := Parser.FGroupCount;
  SetLength(ARegExp.FGroupNames, Parser.FGroupNames.Count);
  for I := 0 to High(ARegExp.FGroupNames) do
    ARegExp.FGroupNames[I] := Parser.FGroupNames[I];
  Parser.Free;
  Result := True;
end;

function TGpJsRegExp.SaveCaps: TArray<Integer>;
begin
  SetLength(Result, Length(FCaps));
  if Length(FCaps) > 0 then
    Move(FCaps[0], Result[0], Length(FCaps) * SizeOf(Integer));
end;

procedure TGpJsRegExp.RestoreCaps(const ASaved: TArray<Integer>);
begin
  if Length(FCaps) > 0 then
    Move(ASaved[0], FCaps[0], Length(FCaps) * SizeOf(Integer));
end;

function TGpJsRegExp.MatchAlt(const ANode: TObject; const APos, ADirection: Integer;
  const ACont: TMatchCont): Boolean;
var
  Node: TReNode absolute ANode;
  Alt: TReNode;
  Saved: TArray<Integer>;
  I: Integer;
begin
  Result := False;
  for I := 0 to High(Node.Items) do
  begin
    Alt := Node.Items[I];
    Saved := SaveCaps;
    if MatchSeq(Alt, 0, APos, ADirection, ACont) then
      Exit(True);
    RestoreCaps(Saved);
  end;
end;

function TGpJsRegExp.MatchSeq(const ANode: TObject;
  const AIndex, APos, ADirection: Integer;
  const ACont: TMatchCont): Boolean;
var
  Node: TReNode absolute ANode;
begin
  if AIndex > High(Node.Items) then
    Exit(ACont(APos));
  var NextIndex := AIndex + 1;
  // Lookbehind reverses each sequence; alternatives are still tried in source order.
  var ItemIndex := AIndex;
  if ADirection < 0 then
    ItemIndex := High(Node.Items) - AIndex;
  var ThisNode := Node.Items[ItemIndex];
  // The continuation captures the node/index locals; Delphi
  // anonymous methods capture by reference to the frame copies.
  var SeqNode: TReNode := Node;
  Result := MatchNode(ThisNode, APos, ADirection,
    function(APos2: Integer): Boolean
    begin
      Result := Self.MatchSeq(SeqNode, NextIndex, APos2, ADirection, ACont);
    end);
end;

const
  MaxMatchSteps = 4000000;

function MatchUnit(const ANode: TReNode; const ACps: TArray<Integer>;
  const AIndex: Integer; const AUnicode, ASetMode: Boolean): Boolean;
begin
  if (AIndex < 0) or (AIndex >= Length(ACps)) then
    Exit(False);
  var Cp := ACps[AIndex];
  var CaseI := gpJsRegExpCase in ANode.Modifiers;
  case ANode.Kind of
    reChar:
      Result := (Cp = ANode.Cp) or
        (CaseI and (FoldCp(Cp, AUnicode) = FoldCp(ANode.Cp, AUnicode)));
    reAny:
      Result := (gpJsRegExpDotAll in ANode.Modifiers) or not IsLineTerminator(Cp);
  else
    Result := ClassExprMatches(ANode, ACps, AIndex, 1, CaseI, AUnicode, ASetMode);
  end;
end;

function TGpJsRegExp.MatchUnitRepeat(const ANode: TObject;
  const ACount, APos, ADirection: Integer; const ACont: TMatchCont): Boolean;
var
  Node: TReNode absolute ANode;
begin
  var Count := ACount;
  var Position := APos;
  var Saved := SaveCaps;
  while FSteps <= MaxMatchSteps do
  begin
    if Node.Lazy and (Count >= Node.MinCount) then
    begin
      if ACont(Position) then
        Exit(True);
      RestoreCaps(Saved);
    end;
    if (Node.MaxCount >= 0) and (Count >= Node.MaxCount) then
      Break;
    Inc(FSteps);
    var AtomIndex := Position;
    if ADirection < 0 then
      Dec(AtomIndex);
    if not MatchUnit(Node.Child, FCps, AtomIndex, FUnicodeMode, FSetMode) then
      Break;
    Inc(Position, ADirection);
    Inc(Count);
  end;
  if not Node.Lazy then
    while (Count >= Node.MinCount) and (FSteps <= MaxMatchSteps) do
    begin
      if ACont(Position) then
        Exit(True);
      RestoreCaps(Saved);
      Inc(FSteps);
      Dec(Position, ADirection);
      Dec(Count);
    end;
  Result := False;
end;

function TGpJsRegExp.MatchRepeat(const ANode: TObject;
  const ACount, APos, ADirection: Integer; const ACont: TMatchCont): Boolean;
var
  Node: TReNode absolute ANode;
  Saved: TArray<Integer>;
begin
  Result := False;
  if FSteps > MaxMatchSteps then
    Exit;
  if (Node.Child.Kind in [reChar, reAny, reClass, reClassUnion, reClassIntersect,
    reClassSubtract, reClassNegate]) and (Length(Node.Child.StringLengths) = 0) then
    Exit(MatchUnitRepeat(ANode, ACount, APos, ADirection, ACont));
  if Node.Lazy and (ACount >= Node.MinCount) then
  begin
    Saved := SaveCaps;
    if ACont(APos) then
      Exit(True);
    RestoreCaps(Saved);
  end;
  if (Node.MaxCount < 0) or (ACount < Node.MaxCount) then
  begin
    Saved := SaveCaps;
    for var Group := Node.FirstRepeatCapture to Node.LastRepeatCapture do
    begin
      FCaps[(Group - 1) * 2] := -1;
      FCaps[(Group - 1) * 2 + 1] := -1;
    end;
    var ChildCont: TMatchCont := nil;
    var ThisNode: TReNode := Node;
    var ThisCount := ACount;
    var ThisPos := APos;
    var ThisCont: TMatchCont := ACont;
    ChildCont :=
      function(ANextPos: Integer): Boolean
      begin
        if ANextPos = ThisPos then
        begin
          // Empty iteration: count it toward the minimum once,
          // then stop repeating (avoids infinite loops).
          if ThisCount < ThisNode.MinCount then
            Result := Self.MatchRepeat(ThisNode, ThisCount + 1, ANextPos,
              ADirection, ThisCont)
          else
            Result := False;
        end
        else
          Result := Self.MatchRepeat(ThisNode, ThisCount + 1, ANextPos,
            ADirection, ThisCont);
      end;
    if MatchNode(Node.Child, APos, ADirection, ChildCont) then
      Exit(True);
    // A min=0 repeat that matched zero iterations (empty match) leaves the
    // child's capturing groups unset (reGroup cleared them). Restoring the
    // pre-iteration captures would resurrect stale values from an earlier
    // iteration of an enclosing repeat, so keep the empty-match state.
    if not ((ACount = 0) and (Node.MinCount = 0)) then
      RestoreCaps(Saved);
  end;
  if (not Node.Lazy) and (ACount >= Node.MinCount) then
    Exit(ACont(APos));
end;

function TGpJsRegExp.MatchNode(const ANode: TObject; const APos, ADirection: Integer;
  const ACont: TMatchCont): Boolean;
var
  Node: TReNode absolute ANode;
  Saved: TArray<Integer>;
  I, CapStart, CapEnd, GroupIdx: Integer;
  Matched: Boolean;

  function TryClassLength(const ALen: Integer): Boolean;
  begin
    var EndPos := APos + ADirection * ALen;
    if (EndPos < 0) or (EndPos > Length(FCps)) then
      Exit(False);
    var StartPos := APos;
    if ADirection < 0 then
      StartPos := EndPos;
    if not ClassExprMatches(Node, FCps, StartPos, ALen, gpJsRegExpCase in Node.Modifiers,
      FUnicodeMode, FSetMode) then
      Exit(False);
    if Length(Node.StringLengths) = 0 then
      Exit(ACont(EndPos));
    var PreviousCaps := SaveCaps;
    Result := ACont(EndPos);
    if not Result then
      RestoreCaps(PreviousCaps);
  end;

begin
  Result := False;
  Inc(FSteps);
  if FSteps > MaxMatchSteps then
    Exit;
  var NextPos := APos + ADirection;
  var AtomIndex := APos;
  if ADirection < 0 then
    AtomIndex := NextPos;
  var CaseI := gpJsRegExpCase in Node.Modifiers;
  case Node.Kind of
    reChar, reAny:
      if MatchUnit(Node, FCps, AtomIndex, FUnicodeMode, FSetMode) then
        Result := ACont(NextPos);
    reClass, reClassUnion, reClassIntersect, reClassSubtract, reClassNegate:
      begin
        for I := High(Node.StringLengths) downto 0 do
          if (Node.StringLengths[I] > 1) and TryClassLength(Node.StringLengths[I]) then
            Exit(True);
        Result := TryClassLength(1) or
          ((Length(Node.StringLengths) <> 0) and (Node.StringLengths[0] = 0) and TryClassLength(0));
      end;
    reAnchorStart:
      if (APos = 0) or ((gpJsRegExpMultiline in Node.Modifiers) and (APos > 0) and
        IsLineTerminator(FCps[APos - 1])) then
        Result := ACont(APos);
    reAnchorEnd:
      if (APos = Length(FCps)) or ((gpJsRegExpMultiline in Node.Modifiers) and (APos < Length(FCps)) and
        IsLineTerminator(FCps[APos])) then
        Result := ACont(APos);
    reWordBoundary, reNotWordBoundary:
      begin
        var PrevWord := (APos > 0) and IsWordCp(FCps[APos - 1], CaseI and FUnicodeMode);
        var NextWord := (APos < Length(FCps)) and IsWordCp(FCps[APos], CaseI and FUnicodeMode);
        Matched := PrevWord xor NextWord;
        if Node.Kind = reNotWordBoundary then
          Matched := not Matched;
        if Matched then
          Result := ACont(APos);
      end;
    reBackref:
      begin
        GroupIdx := Node.Capture;
        if Node.BackrefName <> '' then
        begin
          GroupIdx := -1;
          for I := 1 to FGroupCount do
            if FGroupNames[I] = Node.BackrefName then
            begin
              GroupIdx := I;
              if FCaps[(I - 1) * 2] >= 0 then
                Break;
            end;
          if GroupIdx < 0 then
            Exit;
        end;
        if (GroupIdx < 1) or (GroupIdx > FGroupCount) then
          Exit;
        CapStart := FCaps[(GroupIdx - 1) * 2];
        CapEnd := FCaps[(GroupIdx - 1) * 2 + 1];
        if CapStart < 0 then
        begin
          // Unset capture group (incl. a forward reference) matches the
          // empty string; it does not fail the match.
          Result := ACont(APos);
          Exit;
        end; // uncaptured group: backreference matches empty
        var Len := CapEnd - CapStart;
        NextPos := APos + ADirection * Len;
        if (NextPos < 0) or (NextPos > Length(FCps)) then
          Exit;
        var MatchStart := APos;
        if ADirection < 0 then
          MatchStart := NextPos;
        for I := 0 to Len - 1 do
        begin
           var Cp := FCps[MatchStart + I];
          var Want := FCps[CapStart + I];
          if (Cp <> Want) and
            (not CaseI or (FoldCp(Cp, FUnicodeMode) <> FoldCp(Want, FUnicodeMode))) then
            Exit;
        end;
        Result := ACont(NextPos);
      end;
    reGroup:
      begin
        if Node.Capture > 0 then
        begin
          var CapIdx := Node.Capture;
          var StartPos := APos;
          var ChildOk := False; // True only if the group's child matched
          Result := MatchAlt(Node.Child, APos, ADirection,
            function(AEndPos: Integer): Boolean
            var
              OldStart, OldEnd: Integer;
            begin
              ChildOk := True;
              OldStart := Self.FCaps[(CapIdx - 1) * 2];
              OldEnd := Self.FCaps[(CapIdx - 1) * 2 + 1];
              if ADirection < 0 then
              begin
                Self.FCaps[(CapIdx - 1) * 2] := AEndPos;
                Self.FCaps[(CapIdx - 1) * 2 + 1] := StartPos;
              end
              else
              begin
                Self.FCaps[(CapIdx - 1) * 2] := StartPos;
                Self.FCaps[(CapIdx - 1) * 2 + 1] := AEndPos;
              end;
              Result := ACont(AEndPos);
              if not Result then
              begin
                // Backtrack: the group tentatively took part, restore its
                // previous capture (a higher repeat restores on failure).
                Self.FCaps[(CapIdx - 1) * 2] := OldStart;
                Self.FCaps[(CapIdx - 1) * 2 + 1] := OldEnd;
              end;
            end);
          if not ChildOk then
          begin
            // The group's child did not match, so this group did not take
            // part in this attempt: its capture is undefined (-1).
            Self.FCaps[(CapIdx - 1) * 2] := -1;
            Self.FCaps[(CapIdx - 1) * 2 + 1] := -1;
          end;
        end
        else
          Result := MatchAlt(Node.Child, APos, ADirection, ACont);
      end;
    reLookahead, reLookbehind:
      begin
        Saved := SaveCaps;
        var Direction := 1;
        if Node.Kind = reLookbehind then
          Direction := -1;
        Matched := MatchAlt(Node.Child, APos, Direction,
          function(APos2: Integer): Boolean
          begin
            Result := True;
          end);
        if not Node.Positive or not Matched then
          RestoreCaps(Saved);
        if Matched = Node.Positive then
          Result := ACont(APos);
      end;
    reRepeat:
      Result := MatchRepeat(Node, 0, APos, ADirection, ACont);
    reSeq:
      Result := MatchSeq(Node, 0, APos, ADirection, ACont);
    reAlt:
      Result := MatchAlt(Node, APos, ADirection, ACont);
  end;
end;

function TGpJsRegExp.Exec(const ASubject: string; const AStart: Integer;
  const ASticky: Boolean; out AMatch: TGpJsRegExpMatch): Boolean;
var
  StartAtom, Pos, I, G: Integer;
  SavedCaps: TArray<Integer>;
begin
  AMatch := Default(TGpJsRegExpMatch);
  Result := False;
  FCps := DecodeRunes(ASubject, FUnicodeMode);
  // UTF-16 offset of each atom boundary, tracked while decoding.
  var Offsets: TArray<Integer>;
  SetLength(Offsets, Length(FCps) + 1);
  var P := 1;
  var A := 0;
  var CodePoint: Integer;
  while P <= Length(ASubject) do
  begin
    Offsets[A] := P - 1;
    CodePoint := Ord(ASubject[P]);
    Inc(P);
    if FUnicodeMode and (CodePoint >= $D800) and (CodePoint <= $DBFF) and
      (P <= Length(ASubject)) then
    begin
      var Lo := Ord(ASubject[P]);
      if (Lo >= $DC00) and (Lo <= $DFFF) then
        Inc(P);
    end;
    Inc(A);
  end;
  Offsets[A] := Length(ASubject);
  FUnitPos := Offsets;
  // Start atom for AStart (UTF-16 offset): first atom whose
  // offset >= AStart; offsets are ascending.
  StartAtom := Length(FCps);
  for I := 0 to High(FCps) do
    if FUnitPos[I] >= AStart then
    begin
      StartAtom := I;
      Break;
    end;
  if (AStart >= Length(ASubject)) then
    StartAtom := Length(FCps);
  FSteps := 0;
  Pos := StartAtom;
  while Pos <= Length(FCps) do
  begin
    SetLength(FCaps, FGroupCount * 2);
    for I := 0 to High(FCaps) do
      FCaps[I] := -1;
    FMatchEnd := -1;
    SavedCaps := SaveCaps;
    if MatchAlt(FRoot, Pos, 1,
      function(AEndPos: Integer): Boolean
      begin
        Self.FMatchEnd := AEndPos;
        Result := True;
      end) then
    begin
      AMatch.Index := FUnitPos[Pos];
      var FromU := FUnitPos[Pos] + 1;
      var ToU := FUnitPos[FMatchEnd];
      AMatch.Text := Copy(ASubject, FromU, ToU - FromU + 1);
      SetLength(AMatch.Groups, FGroupCount);
      SetLength(AMatch.GroupHas, FGroupCount);
      SetLength(AMatch.GroupNames, FGroupCount);
      AMatch.HasIndices := HasFlag('d');
      if AMatch.HasIndices then
        SetLength(AMatch.GroupStarts, FGroupCount);
      for G := 1 to FGroupCount do
      begin
        AMatch.GroupNames[G - 1] := FGroupNames[G];
        if FCaps[(G - 1) * 2] >= 0 then
        begin
          AMatch.GroupHas[G - 1] := True;
          var GFrom := FUnitPos[FCaps[(G - 1) * 2]];
          var GTo := FUnitPos[FCaps[(G - 1) * 2 + 1]];
          AMatch.Groups[G - 1] := Copy(ASubject, GFrom + 1, GTo - GFrom);
          if AMatch.HasIndices then
            AMatch.GroupStarts[G - 1] := GFrom;
        end
        else
        begin
          AMatch.GroupHas[G - 1] := False;
          AMatch.Groups[G - 1] := '';
        end;
      end;
      Result := True;
      Exit;
    end;
    FCaps := SavedCaps;
    if ASticky then
      Break;
    Inc(Pos);
    if Pos > Length(FCps) then
      Break;
  end;
end;

end.
