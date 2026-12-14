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
    function HasFlag(const C: Char): Boolean;
    // Search from AStart (UTF-16 offset); sticky anchors at AStart.
    function Exec(const ASubject: string; const AStart: Integer;
      const ASticky: Boolean; out AMatch: TGpJsRegExpMatch): Boolean;
  end;

implementation

uses
  System.Classes;

// The AST types are implementation-private; interface signatures
// use TObject and are cast at the implementation seam.

type
  TReNodeKind = (
    reAlt, reSeq, reChar, reAny, reClass, reGroup,
    reBackref, reAnchorStart, reAnchorEnd,
    reWordBoundary, reNotWordBoundary, reLookahead, reRepeat);

  TReNode = class
    Kind: TReNodeKind;
    Cp: Integer;
    Child: TReNode;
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
  if (Cp >= Ord('a')) and (Cp <= Ord('z')) then
    Exit(Cp - 32);
  if (Cp > 127) and (Cp <= $FFFF) then
  begin
    var S := UpperCase(Char(Cp));
    if Length(S) > 0 then
      Exit(Ord(S[1]));
  end;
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
    constructor Create(const APattern: string; const AUnicode: Boolean);
    destructor Destroy; override;
    function Failed: Boolean;
    function ParseAlt: TReNode;
    function ParseSeq: TReNode;
    function ParseTerm: TReNode;
    function ParseAtom: TReNode;
    function ParseClass: TReNode;
    function ParseEscapeCp(out ACp: Integer; out ASet: Integer): Boolean;
    // ASet: 0 none, 1 digit, 2 notdigit, 3 space, 4 notspace,
    // 5 word, 6 notword (only inside classes / as class atoms)
    function Peek: Integer;
    function Next: Integer;
    function Eat(const Cp: Integer): Boolean;
  end;

constructor TReParser.Create(const APattern: string; const AUnicode: Boolean);
begin
  inherited Create;
  FCps := DecodeRunes(APattern, AUnicode);
  FUnicode := AUnicode;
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

function TReParser.ParseEscapeCp(out ACp: Integer; out ASet: Integer): Boolean;
var
  C, H1, H2, H3, H4, V: Integer;
begin
  ACp := 0;
  ASet := 0;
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
    Ord('0'): ACp := 0;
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
      end;
  else
    ACp := C; // Annex B: identity escape for other characters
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

function TReParser.ParseClass: TReNode;
var
  First: Boolean;
  LoCp, HiCp, SetKind, TmpCp, TmpSet: Integer;
  LoSet: Integer;
begin
  Result := TReNode.Create(reClass);
  Result.Negated := Eat(Ord('^'));
  First := True;
  while True do
  begin
    if FPos < 0 then
      Break;
    if (Peek = Ord(']')) and (not First) then
    begin
      Inc(FPos);
      Exit;
    end;
    if Peek < 0 then
    begin
      FPos := -1;
      Break;
    end;
    First := False;
    if Peek = Ord('b') then
    begin
      // unreachable: 'b' handled through escape path below
    end;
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
      else if not ParseEscapeCp(LoCp, LoSet) then
      begin
        Result.Free;
        Exit(nil);
      end;
    end
    else
    begin
      LoCp := Next;
      LoSet := 0;
    end;
    if LoSet <> 0 then
    begin
      case LoSet of
        1: Result.SetDigit := True;
        2: Result.SetNotDigit := True;
        3: Result.SetSpace := True;
        4: Result.SetNotSpace := True;
        5: Result.SetWord := True;
        6: Result.SetNotWord := True;
      end;
      Continue;
    end;
    if (Peek = Ord('-')) and (FPos + 1 < Length(FCps)) and
      (FCps[FPos + 1] <> Ord(']')) then
    begin
      Inc(FPos); // '-'
      if Peek = Ord('\') then
      begin
        Inc(FPos);
        if not ParseEscapeCp(HiCp, SetKind) or (SetKind <> 0) then
        begin
          FPos := -1;
          Result.Free;
          Exit(nil);
        end;
      end
      else
        HiCp := Next;
      if HiCp < LoCp then
      begin
        FPos := -1;
        Result.Free;
        Exit(nil);
      end;
      SetLength(Result.Ranges, Length(Result.Ranges) + 2);
      Result.Ranges[High(Result.Ranges) - 1] := LoCp;
      Result.Ranges[High(Result.Ranges)] := HiCp;
    end
    else
    begin
      SetLength(Result.Ranges, Length(Result.Ranges) + 2);
      Result.Ranges[High(Result.Ranges) - 1] := LoCp;
      Result.Ranges[High(Result.Ranges)] := LoCp;
    end;
    TmpCp := 0;
    TmpSet := 0;
  end;
  Result.Free;
  Result := nil;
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
        var IsLook := 0; // 0 group, 1 lookahead+, 2 lookahead-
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
            if Eat(Ord('=')) or Eat(Ord('!')) then
            begin
              FPos := -1; // lookbehind: staged unsupported
              Exit;
            end;
            while (Peek >= 0) and (Peek <> Ord('>')) do
              Name := Name + Char(Next);
            if not Eat(Ord('>')) or (Name = '') then
            begin
              FPos := -1;
              Exit;
            end;
            Inc(FGroupCount);
            Capture := FGroupCount;
            while FGroupNames.Count <= Capture do
              FGroupNames.Add('');
            FGroupNames[Capture] := Name;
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
        if IsLook <> 0 then
        begin
          Result := TReNode.Create(reLookahead);
          Result.Positive := IsLook = 1;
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
        if (B >= Ord('1')) and (B <= Ord('9')) then
        begin
          Inc(FPos);
          Result := TReNode.Create(reBackref);
          Result.Capture := B - Ord('0');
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
        if not ParseEscapeCp(Cp, SetKind) then
          Exit;
        if SetKind <> 0 then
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
begin
  Result := nil;
  Atom := ParseAtom;
  if Atom = nil then
    Exit;
  Result := Atom;
  while True do
  begin
    MinC := -2;
    MaxC := -2;
    C := Peek;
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
      var N1 := 0;
      var Any1 := False;
      while IsDigitCp(Peek) do
      begin
        N1 := N1 * 10 + (Next - Ord('0'));
        Any1 := True;
      end;
      if not Any1 then
      begin
        FPos := Save;
        Break;
      end;
      if Eat(Ord('}')) then
      begin
        MinC := N1; MaxC := N1;
      end
      else if Eat(Ord(',')) then
      begin
        if Eat(Ord('}')) then
        begin
          MinC := N1; MaxC := -1;
        end
        else
        begin
          var N2 := 0;
          var Any2 := False;
          while IsDigitCp(Peek) do
          begin
            N2 := N2 * 10 + (Next - Ord('0'));
            Any2 := True;
          end;
          if Any2 and Eat(Ord('}')) and (N2 >= N1) then
          begin
            MinC := N1; MaxC := N2;
          end
          else
          begin
            FPos := Save;
            Break;
          end;
        end;
      end
      else
      begin
        FPos := Save;
        Break;
      end;
    end
    else
      Break;
    var Node := TReNode.Create(reRepeat);
    Node.Child := Result;
    Node.MinCount := MinC;
    Node.MaxCount := MaxC;
    Node.Lazy := Eat(Ord('?'));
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

function ClassMatches(const Node: TReNode; const Cp: Integer;
  const ACaseI: Boolean): Boolean;
var
  I: Integer;
  Hit, Folded: Integer;
begin
  Hit := 0;
  Folded := Cp;
  if ACaseI then
    Folded := FoldCp(Cp);
  for I := 0 to High(Node.Ranges) div 2 do
  begin
    if (Folded >= Node.Ranges[I * 2]) and (Folded <= Node.Ranges[I * 2 + 1]) then
      Inc(Hit);
    if ACaseI and (Cp <> Folded) and (Cp >= Node.Ranges[I * 2]) and
      (Cp <= Node.Ranges[I * 2 + 1]) then
      Inc(Hit);
  end;
  if Node.SetDigit and IsDigitCp(Cp) then Inc(Hit);
  if Node.SetNotDigit and (not IsDigitCp(Cp)) then Inc(Hit);
  if Node.SetSpace and IsSpaceCp(Cp) then Inc(Hit);
  if Node.SetNotSpace and (not IsSpaceCp(Cp)) then Inc(Hit);
  if Node.SetWord and IsWordCp(Cp) then Inc(Hit);
  if Node.SetNotWord and (not IsWordCp(Cp)) then Inc(Hit);
  Result := (Hit > 0) xor Node.Negated;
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
  Parser := TReParser.Create(APattern, Pos('u', Norm) > 0);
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
    reClass:
      if (APos < Length(FCps)) and ClassMatches(Node, FCps[APos], HasFlag('i')) then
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
          Exit; // uncaptured group: backreference fails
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
          Result := MatchAlt(Node.Child, APos,
            function(AEndPos: Integer): Boolean
            var
              OldStart, OldEnd: Integer;
            begin
              OldStart := Self.FCaps[(CapIdx - 1) * 2];
              OldEnd := Self.FCaps[(CapIdx - 1) * 2 + 1];
              Self.FCaps[(CapIdx - 1) * 2] := StartPos;
              Self.FCaps[(CapIdx - 1) * 2 + 1] := AEndPos;
              Result := ACont(AEndPos);
              if not Result then
              begin
                Self.FCaps[(CapIdx - 1) * 2] := OldStart;
                Self.FCaps[(CapIdx - 1) * 2 + 1] := OldEnd;
              end;
            end);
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
