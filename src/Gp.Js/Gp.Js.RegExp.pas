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
  end;

  TGpJsRegExp = class;
  TGpJsRegExp = class
  private
    FPattern: string;
    FFlags: string;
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
    function MatchAlt(const ANode: TObject; const APos: Integer;
      const ACont: TMatchCont): Boolean;
    function MatchSeq(const ANode: TObject; const AIndex, APos: Integer;
      const ACont: TMatchCont): Boolean;
    function MatchNode(const ANode: TObject; const APos: Integer;
      const ACont: TMatchCont): Boolean;
    function MatchRepeat(const ANode: TObject; const ACount, APos: Integer;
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
  Gp.Unicode;

// The AST types are implementation-private; interface signatures
// use TObject and are cast at the implementation seam.

type
  TReNodeKind = (
    reAlt, reSeq, reChar, reAny, reClass, reGroup,
    reBackref, reAnchorStart, reAnchorEnd,
    reWordBoundary, reNotWordBoundary, reLookahead, reRepeat,
    reLookbehind, reClassUnion, reClassIntersect, reClassSubtract,
    reClassNegate);

  TReNode = class
    Kind: TReNodeKind;
    Cp: Integer;
    Child: TReNode;
    Child2: TReNode;
    PropName: string;
    Items: TArray<TReNode>;
    MinCount: Integer;
    MaxCount: Integer;
    Lazy: Boolean;
    Capture: Integer;
    BackrefName: string;
    Positive: Boolean;
    Negated: Boolean;
    Ranges: TArray<Integer>;
    SetDigit: Boolean;
    SetNotDigit: Boolean;
    SetSpace: Boolean;
    SetNotSpace: Boolean;
    SetWord: Boolean;
    SetNotWord: Boolean;
    constructor Create(const AKind: TReNodeKind);
    destructor Destroy; override;
  end;

constructor TReNode.Create(const AKind: TReNodeKind);
begin
  inherited Create;
  Kind := AKind;
  Cp := 0;
  Child := nil;
  MinCount := 0;
  MaxCount := 0;
  Lazy := False;
  Capture := 0;
  Positive := True;
  Negated := False;
  Ranges := nil;
  SetDigit := False;
  SetNotDigit := False;
  SetSpace := False;
  SetNotSpace := False;
  SetWord := False;
  SetNotWord := False;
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

function IsWordCp(const Cp: Integer): Boolean;
begin
  Result := ((Cp >= Ord('a')) and (Cp <= Ord('z'))) or
    ((Cp >= Ord('A')) and (Cp <= Ord('Z'))) or IsDigitCp(Cp) or (Cp = Ord('_'));
end;

function IsLineTerminator(const Cp: Integer): Boolean;
begin
  Result := (Cp = 10) or (Cp = 13) or (Cp = $2028) or (Cp = $2029);
end;

function FoldCp(const Cp: Integer): Integer;
begin
  // Simple case folding via the OS. Some code points (e.g. Greek iota with
  // dialytika and tonos, Hebrew Yiddish ligatures) are not folded by the OS
  // AnsiUpperCase, so handle them explicitly (see unicode_full_case_folding.js
  // in test262).
  case Cp of
    $03B0: Exit($0390); // GREEK SMALL LETTER IOTA WITH DIALYTIKA AND TONOS
    $1FD3: Exit($0390); // GREEK SMALL LETTER IOTA WITH DIALYTIKA AND TONOS (1FD3)
    $1FE3: Exit($0390); // GREEK CAPITAL LETTER UPSILON WITH DIALYTIKA AND TONOS
    $FB06: Exit($FB05); // HEBREW LIGATURE YIDDISH VAV YOD
  end;
  if (Cp >= Ord('a')) and (Cp <= Ord('z')) then
    Exit(Cp - 32);
  var S := AnsiUpperCase(TGpUnicode.CodePointToString(Cardinal(Cp)));
  if Length(S) > 0 then
    Exit(Ord(S[1]));
  Result := Cp;
end;

// ---- pattern parser ----

type
  TReParser = class
    FCps: TArray<Integer>;
    FPos: Integer;
    FGroupCount: Integer;
    FGroupNames: TStringList;
    FUnicode: Boolean;
    FSetMode: Boolean;
    constructor Create(const APattern: string; const AUnicode: Boolean;
      const ASetMode: Boolean = False);
    destructor Destroy; override;
    function Failed: Boolean;
    function ParseAlt: TReNode;
    function ParseSeq: TReNode;
    function ParseTerm: TReNode;
    function ParseAtom: TReNode;
    function ParseClass: TReNode;
    function ParseClassOperand: TReNode;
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
  FGroupNames.Add(''); // index 0 unused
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

function NormalizePropName(const AName: string): string;
var
  I: Integer;
  C: Char;
begin
  Result := '';
  for I := 1 to Length(AName) do
  begin
    C := AName[I];
    if (C = '_') or (C = '-') or (C = ' ') then
      Continue;
    if (C >= 'A') and (C <= 'Z') then
      C := Char(Ord(C) + 32);
    Result := Result + C;
  end;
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
      ACp := $10000 + ((ACp - $D800) shl 10) + (Lo - $DC00);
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

function IsKnownUnicodeProperty(const AName: string): Boolean;
var
  N: string;
begin
  N := NormalizePropName(AName);
  Result := (N = 'any') or (N = 'ascii') or (N = 'l') or
    (N = 'letter') or (N = 'alphabetic') or (N = 'alpha') or
    (N = 'nd') or (N = 'n') or (N = 'number') or
    (N = 'whitespace') or (N = 'digit');
end;

function UnicodePropMatches(const AName: string; const ACp: Integer): Boolean;
var
  N: string;
  Ch: Char;
begin
  N := NormalizePropName(AName);
  Result := False;
  if N = 'any' then
    Exit(True);
  if N = 'ascii' then
    Exit(ACp < 128);
  if ACp > $FFFF then
    Exit(False); // astral planes staged (BMP only via TChar)
  Ch := Char(ACp);
  if (N = 'l') or (N = 'letter') or (N = 'alphabetic') or (N = 'alpha') then
    Exit(Ch.IsLetter);
  if N = 'nd' then
    Exit(Ch.IsDigit);
  if (N = 'n') or (N = 'number') then
    Exit(Ch.IsNumber);
  if N = 'whitespace' then
    Exit(IsSpaceCp(ACp));
  if N = 'digit' then
    Exit(IsDigitCp(ACp));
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
    Ord('0'):
      begin
        ACp := 0;
        // \0 followed by a decimal digit is a legacy octal escape, not
        // allowed in Unicode (u) or Unicode sets (v) mode.
        if (FUnicode or FSetMode) and (Peek >= Ord('0')) and (Peek <= Ord('9')) then
        begin
          FPos := -1;
          Exit(False);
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
        if not Eat(Ord('}')) or not IsKnownUnicodeProperty(PName) then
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
        H1 := HexVal(Next);
        H2 := HexVal(Next);
        if (H1 < 0) or (H2 < 0) then
        begin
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
        if Eat(Ord('{')) then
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
          H1 := HexVal(Next); H2 := HexVal(Next);
          H3 := HexVal(Next); H4 := HexVal(Next);
          if (H1 < 0) or (H2 < 0) or (H3 < 0) or (H4 < 0) then
          begin
            FPos := -1;
            Exit(False);
          end;
          ACp := H1 * 4096 + H2 * 256 + H3 * 16 + H4;
        end;
      // Combine surrogate pair escapes: \uD834\uDF06 -> U+1D306. With the u
      // flag, two consecutive surrogate escapes form one supplementary code
      // point, matching a single decoded subject code point (DecodeRunes
      // already combines subject surrogate pairs).
      if (ACp >= $D800) and (ACp <= $DBFF) and (Peek = Ord('\')) then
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

function TReParser.ParseClassOperand: TReNode;
var
  Terms: TArray<TReNode>;
  Leaf: TReNode;
  First: Boolean;
  LoCp, HiCp, SetKind, LoSet: Integer;
  LoProp, HiProp: string;
  Nested: TReNode;
  PropLeaf: TReNode;

  procedure FlushLeaf;
  begin
    if (Length(Leaf.Ranges) > 0) or Leaf.SetDigit or Leaf.SetNotDigit or
      Leaf.SetSpace or Leaf.SetNotSpace or Leaf.SetWord or Leaf.SetNotWord or
      (Leaf.PropName <> '') then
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
  Result := nil;
  Terms := nil;
  Leaf := TReNode.Create(reClass);
  First := True;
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
    if (not First) and (AtOperator <> 0) then
      Break;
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
      First := False;
      Continue;
    end;
    First := False;
    LoProp := '';
    if Peek = Ord('\') then
    begin
      Inc(FPos);
      // \b inside a class is backspace
      if Peek = Ord('b') then
      begin
        Inc(FPos);
        LoCp := 8;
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
      LoSet := 0;
    end;
    if LoSet = 7 then
    begin
      FlushLeaf;
      PropLeaf := TReNode.Create(reClass);
      PropLeaf.PropName := LoProp;
      SetLength(Terms, Length(Terms) + 1);
      Terms[High(Terms)] := PropLeaf;
      Continue;
    end;
    if LoSet <> 0 then
    begin
      // In unicode mode, a CharacterClassEscape cannot be a range boundary:
      // \d-a (left side) is a SyntaxError. The right side ([a-\d]) is
      // rejected below in the range handler when SetKind <> 0.
      if (FUnicode or FSetMode) and (Peek = Ord('-')) and
        (FPos + 1 < Length(FCps)) and (FCps[FPos + 1] <> Ord(']')) then
      begin
        FPos := -1;
        FreeAll;
        Exit(nil);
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
      Inc(FPos); // '-'
      HiProp := '';
      if Peek = Ord('\') then
      begin
        Inc(FPos);
        if not ParseEscapeCp(HiCp, SetKind, HiProp) or (SetKind <> 0) then
        begin
          FPos := -1;
          FreeAll;
          Exit(nil);
        end;
      end
      else
        HiCp := Next;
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
  Leaf.Free;
  Result := UnionNode;
end;

function TReParser.ParseClass: TReNode;
var
  Negated: Boolean;
  Left, Right, Wrap: TReNode;
  Op: Integer;
begin
  Result := nil;
  Negated := Eat(Ord('^'));
  Left := ParseClassOperand;
  if Left = nil then
    Exit(nil);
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
    Right := ParseClassOperand;
    if Right = nil then
    begin
      Left.Free;
      Exit(nil);
    end;
    if Op = 1 then
      Wrap := TReNode.Create(reClassIntersect)
    else
      Wrap := TReNode.Create(reClassSubtract);
    Wrap.Child := Left;
    Wrap.Child2 := Right;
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
              // Read the group name, processing \uXXXX / \u{...} escapes to
              // actual code points (raw backslash escapes are kept literal).
              while (Peek >= 0) and (Peek <> Ord('>')) do
              begin
                if Peek = Ord('\') then
                begin
                  Inc(FPos); // consume backslash
                  var Esc := Peek;
                  Inc(FPos); // consume the escape character
                  if Esc = Ord('u') then
                  begin
                    var V: Integer;
                    if Eat(Ord('{')) then
                    begin
                      V := 0;
                      while (Peek >= 0) and (Peek <> Ord('}')) do
                      begin
                        var H := HexVal(Next);
                        if H < 0 then
                          Break;
                        V := V * 16 + H;
                      end;
                      Eat(Ord('}'));
                    end
                    else
                    begin
                      V := 0;
                      for var J := 0 to 3 do
                      begin
                        var H := HexVal(Next);
                        if H < 0 then
                          Break;
                        V := V * 16 + H;
                      end;
                    end;
                    if V <= $FFFF then
                      Name := Name + Char(V)
                    else
                    begin
                      var SurrogateCP := V - $10000;
                      Name := Name + Char($D800 + (SurrogateCP shr 10));
                      Name := Name + Char($DC00 + (SurrogateCP and $3FF));
                    end;
                    Continue;
                  end;
                  Name := Name + Char(Esc);
                end
                else
                  AppendCp(Name, Next);
              end;
              if not Eat(Ord('>')) or (Name = '') or
                not IsValidIdentifierName(Name) then
              begin
                FPos := -1;
                Exit;
              end;
              Inc(FGroupCount);
              Capture := FGroupCount;
              while FGroupNames.Count <= Capture do
                FGroupNames.Add('');
              FGroupNames[Capture] := Name;
            end;
          end
          else if Eat(Ord('P')) then
          begin
            FPos := -1; // (?P<name>) not JS syntax
            Exit;
          end
          else
          begin
            FPos := -1;
            Exit;
          end;
        end
        else
        begin
          Inc(FGroupCount);
          Capture := FGroupCount;
          while FGroupNames.Count <= Capture do
            FGroupNames.Add('');
        end;
        var Inner := ParseAlt;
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
        var SavePos := FPos;
        var B := Peek;
        var NextIsDigit: Boolean;
        NextIsDigit := (FPos + 1 < Length(FCps)) and
          (FCps[FPos + 1] >= Ord('0')) and (FCps[FPos + 1] <= Ord('9'));
        // LegacyOctalEscapeSequence / DecimalEscape are Annex B compatibility
        // LegacyOctalEscapeSequence / DecimalEscape are Annex B compatibility
        // extensions and are not applied in Unicode (u) or Unicode sets (v)
        // mode. \0 not followed by a decimal digit is a valid NullEscape
        // even in u mode.
        if (FUnicode or FSetMode) and (B >= Ord('0')) and (B <= Ord('9')) then
        begin
          if B = Ord('0') then
          begin
            // \0 followed by a decimal digit is a legacy octal escape.
            if NextIsDigit then
            begin
              FPos := -1;
              Exit; // SyntaxError in u/v mode
            end;
            // \0 alone is a valid NullEscape (NUL); fall through to ParseEscapeCp.
          end
          else
          begin
            // \1-\9 (and multi-digit) is a back-reference; only valid when the
            // referenced capturing group has already been defined.
            var CV: Int64 := B - Ord('0');
            var PP := FPos + 1;
            while (PP < Length(FCps)) and (FCps[PP] >= Ord('0')) and (FCps[PP] <= Ord('9')) do
            begin
              CV := CV * 10 + (FCps[PP] - Ord('0'));
              Inc(PP);
            end;
            if CV > FGroupCount then
            begin
              FPos := -1;
              Exit; // SyntaxError in u/v mode
            end;
          end;
        end;
        if (B >= Ord('1')) and (B <= Ord('9')) then
        begin
          // DecimalEscape: greedy digits; a back-reference when the value
          // denotes an existing capture group (forward references included),
          // otherwise a legacy octal/identity escape staged below.
          Inc(FPos);
          var CV := B - Ord('0');
          while (Peek >= Ord('0')) and (Peek <= Ord('9')) do
            CV := CV * 10 + (Next - Ord('0'));
          Result := TReNode.Create(reBackref);
          Result.Capture := CV;
          Exit;
        end;
        if B = Ord('k') then
        begin
          Inc(FPos);
          if not Eat(Ord('<')) then
          begin
            FPos := -1;
            Exit;
          end;
          var BN := '';
          while (Peek >= 0) and (Peek <> Ord('>')) do
            BN := BN + Char(Next);
          if not Eat(Ord('>')) then
          begin
            FPos := -1;
            Exit;
          end;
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
          Result.PropName := PropName;
        end
        else if SetKind <> 0 then
          Result := ClassNodeFromSet(SetKind)
        else
        begin
          Result := TReNode.Create(reChar);
          Result.Cp := Cp;
        end;
        SavePos := SavePos;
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
  if FUnicode and (C = Ord('{')) then
  begin
    FPos := -1;
    Exit;
  end;
  Atom := ParseAtom;
  if Atom = nil then
    Exit;
  Result := Atom;
  AtomIsAssertion := (Atom.Kind = reLookahead) or (Atom.Kind = reLookbehind);
  Quantified := False;
  while True do
  begin
    MinC := -2;
    MaxC := -2;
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
    // A lookahead/lookbehind assertion cannot be quantified in unicode mode.
    if FUnicode and AtomIsAssertion then
    begin
      FPos := -1;
      Exit;
    end;
    var Node := TReNode.Create(reRepeat);
    Node.Child := Result;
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

// ---- matcher ----

function ClassExprMatches(const Node: TReNode; const Cp: Integer;
  const ACaseI: Boolean): Boolean; forward;

function ClassMatches(const Node: TReNode; const Cp: Integer;
  const ACaseI: Boolean): Boolean;
var
  I: Integer;
  Hit, Folded, LoCp, HiCp, FoldLo, FoldHi, T: Integer;
begin
  if Node.PropName <> '' then
  begin
    if Copy(Node.PropName, 1, 4) = 'not:' then
      Exit(not UnicodePropMatches(Copy(Node.PropName, 5, MaxInt), Cp));
    Exit(UnicodePropMatches(Node.PropName, Cp));
  end;
  Hit := 0;
  Folded := Cp;
  if ACaseI then
    Folded := FoldCp(Cp);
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
      FoldLo := FoldCp(LoCp);
      FoldHi := FoldCp(HiCp);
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
  if Node.SetWord and IsWordCp(Cp) then Inc(Hit);
  if Node.SetNotWord and (not IsWordCp(Cp)) then Inc(Hit);
  Result := (Hit > 0) xor Node.Negated;
end;

function ClassExprMatches(const Node: TReNode; const Cp: Integer;
  const ACaseI: Boolean): Boolean;
var
  I: Integer;
begin
  case Node.Kind of
    reClassUnion:
      begin
        Result := False;
        for I := 0 to High(Node.Items) do
          if ClassExprMatches(Node.Items[I], Cp, ACaseI) then
            Exit(True);
      end;
    reClassIntersect:
      Result := ClassExprMatches(Node.Child, Cp, ACaseI) and
        ClassExprMatches(Node.Child2, Cp, ACaseI);
    reClassSubtract:
      Result := ClassExprMatches(Node.Child, Cp, ACaseI) and
        (not ClassExprMatches(Node.Child2, Cp, ACaseI));
    reClassNegate:
      Result := not ClassExprMatches(Node.Child, Cp, ACaseI);
  else
    Result := ClassMatches(Node, Cp, ACaseI);
  end;
end;

constructor TGpJsRegExp.Create(const APattern, AFlags: string);
begin
  inherited Create;
  FPattern := APattern;
  FFlags := AFlags;
  FRoot := nil;
  FGroupCount := 0;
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
  Norm := '';
  for I := 1 to Length('dgimsuvy') do
    if Seen[Ord('dgimsuvy'[I])] then
      Norm := Norm + 'dgimsuvy'[I];
  Parser := TReParser.Create(APattern, Pos('u', Norm) > 0,
    Pos('v', Norm) > 0);
  Root := Parser.ParseAlt;
  if (Root = nil) or (Parser.FPos < 0) or (Parser.FPos < Length(Parser.FCps)) then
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
  FCaps := ASaved;
end;

function TGpJsRegExp.MatchAlt(const ANode: TObject; const APos: Integer;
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
    if MatchSeq(Alt, 0, APos, ACont) then
      Exit(True);
    RestoreCaps(Saved);
  end;
end;

function TGpJsRegExp.MatchSeq(const ANode: TObject; const AIndex, APos: Integer;
  const ACont: TMatchCont): Boolean;
var
  Node: TReNode absolute ANode;
begin
  if AIndex > High(Node.Items) then
    Exit(ACont(APos));
  var NextIndex := AIndex + 1;
  var ThisNode := Node.Items[AIndex];
  // The continuation captures the node/index locals; Delphi
  // anonymous methods capture by reference to the frame copies.
  var SeqNode: TReNode := Node;
  Result := MatchNode(ThisNode, APos,
    function(APos2: Integer): Boolean
    begin
      Result := Self.MatchSeq(SeqNode, NextIndex, APos2, ACont);
    end);
end;

function TGpJsRegExp.MatchRepeat(const ANode: TObject;
  const ACount, APos: Integer; const ACont: TMatchCont): Boolean;
var
  Node: TReNode absolute ANode;
  Saved: TArray<Integer>;
begin
  Result := False;
  if FSteps > 4000000 then
    Exit;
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
            Result := Self.MatchRepeat(ThisNode, ThisCount + 1, ANextPos, ThisCont)
          else
            Result := False;
        end
        else
          Result := Self.MatchRepeat(ThisNode, ThisCount + 1, ANextPos, ThisCont);
      end;
    if MatchNode(Node.Child, APos, ChildCont) then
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

function TGpJsRegExp.MatchNode(const ANode: TObject; const APos: Integer;
  const ACont: TMatchCont): Boolean;
var
  Node: TReNode absolute ANode;
  Saved: TArray<Integer>;
  Cp, I, CapStart, CapEnd, GroupIdx: Integer;
  Matched: Boolean;
begin
  Result := False;
  Inc(FSteps);
  if FSteps > 4000000 then
    Exit;
  case Node.Kind of
    reChar:
      if (APos < Length(FCps)) then
      begin
        Cp := FCps[APos];
        if (Cp = Node.Cp) or (HasFlag('i') and (FoldCp(Cp) = FoldCp(Node.Cp))) then
          Result := ACont(APos + 1);
      end;
    reAny:
      if (APos < Length(FCps)) and
        (HasFlag('s') or (not IsLineTerminator(FCps[APos]))) then
        Result := ACont(APos + 1);
    reClass, reClassUnion, reClassIntersect, reClassSubtract, reClassNegate:
      if (APos < Length(FCps)) and
        ClassExprMatches(Node, FCps[APos], HasFlag('i')) then
        Result := ACont(APos + 1);
    reAnchorStart:
      if (APos = 0) or (HasFlag('m') and (APos > 0) and
        IsLineTerminator(FCps[APos - 1])) then
        Result := ACont(APos);
    reAnchorEnd:
      if (APos = Length(FCps)) or (HasFlag('m') and (APos < Length(FCps)) and
        IsLineTerminator(FCps[APos])) then
        Result := ACont(APos);
    reWordBoundary, reNotWordBoundary:
      begin
        var PrevWord := (APos > 0) and IsWordCp(FCps[APos - 1]);
        var NextWord := (APos < Length(FCps)) and IsWordCp(FCps[APos]);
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
        if APos + Len > Length(FCps) then
          Exit;
        for I := 0 to Len - 1 do
        begin
          Cp := FCps[APos + I];
          var Want := FCps[CapStart + I];
          if (Cp <> Want) and
            (not HasFlag('i') or (FoldCp(Cp) <> FoldCp(Want))) then
            Exit;
        end;
        Result := ACont(APos + Len);
      end;
    reGroup:
      begin
        if Node.Capture > 0 then
        begin
          var CapIdx := Node.Capture;
          var StartPos := APos;
          var ChildOk := False; // True only if the group's child matched
          Result := MatchAlt(Node.Child, APos,
            function(AEndPos: Integer): Boolean
            var
              OldStart, OldEnd: Integer;
            begin
              ChildOk := True;
              OldStart := Self.FCaps[(CapIdx - 1) * 2];
              OldEnd := Self.FCaps[(CapIdx - 1) * 2 + 1];
              Self.FCaps[(CapIdx - 1) * 2] := StartPos;
              Self.FCaps[(CapIdx - 1) * 2 + 1] := AEndPos;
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
          Result := MatchAlt(Node.Child, APos, ACont);
      end;
    reLookahead:
      begin
        Saved := SaveCaps;
        Matched := MatchAlt(Node.Child, APos,
          function(APos2: Integer): Boolean
          begin
            Result := True;
          end);
        if Node.Positive then
        begin
          if Matched then
            Result := ACont(APos)
          else
            RestoreCaps(Saved);
        end
        else
        begin
          RestoreCaps(Saved);
          if not Matched then
            Result := ACont(APos);
        end;
      end;
    reLookbehind:
      begin
        // Try every start position (longest match first) whose
        // child match ends exactly at APos; captures from the
        // winning attempt persist for positive lookbehind.
        Saved := SaveCaps;
        Matched := False;
        var StartPos := 0;
        var TargetPos := APos;
        while StartPos <= TargetPos do
        begin
          RestoreCaps(Saved);
          var FoundEnd := -1;
          if MatchAlt(Node.Child, StartPos,
            function(AEndPos: Integer): Boolean
            begin
              Result := AEndPos = TargetPos;
              if Result then
                FoundEnd := AEndPos;
            end) and (FoundEnd = TargetPos) then
          begin
            Matched := True;
            Break;
          end;
          Inc(StartPos);
          if FSteps > 4000000 then
            Break;
        end;
        if Node.Positive then
        begin
          if Matched then
            Result := ACont(APos)
          else
            RestoreCaps(Saved);
        end
        else
        begin
          RestoreCaps(Saved);
          if not Matched then
            Result := ACont(APos);
        end;
      end;
    reRepeat:
      Result := MatchRepeat(Node, 0, APos, ACont);
    reSeq:
      Result := MatchSeq(Node, 0, APos, ACont);
    reAlt:
      Result := MatchAlt(Node, APos, ACont);
  end;
end;

function TGpJsRegExp.Exec(const ASubject: string; const AStart: Integer;
  const ASticky: Boolean; out AMatch: TGpJsRegExpMatch): Boolean;
var
  StartAtom, Pos, I, G: Integer;
  SavedCaps: TArray<Integer>;
begin
  AMatch.Index := 0;
  AMatch.Text := '';
  AMatch.Groups := nil;
  AMatch.GroupHas := nil;
  AMatch.GroupNames := nil;
  Result := False;
  FCps := DecodeRunes(ASubject, HasFlag('u'));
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
    if HasFlag('u') and (CodePoint >= $D800) and (CodePoint <= $DBFF) and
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
    if MatchAlt(FRoot, Pos,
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
      for G := 1 to FGroupCount do
      begin
        AMatch.GroupNames[G - 1] := FGroupNames[G];
        if FCaps[(G - 1) * 2] >= 0 then
        begin
          AMatch.GroupHas[G - 1] := True;
          var GFrom := FUnitPos[FCaps[(G - 1) * 2]] + 1;
          var GTo := FUnitPos[FCaps[(G - 1) * 2 + 1]];
          AMatch.Groups[G - 1] := Copy(ASubject, GFrom, GTo - GFrom + 1);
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
