{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

unit Gp.Dom;

{$ALIGN 8}
{$MINENUMSIZE 4}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

interface

uses
  System.SysUtils, System.Classes, System.Generics.Collections, Gp.Events,
  Gp.Html.TreeBuilder;

type
  TGpNodeKind = (gpNodeDocument, gpNodeElement, gpNodeText, gpNodeComment, gpNodeDocumentType, gpNodeCData, gpNodeDocumentFragment);

  TGpNode = class;

  TGpElement = class;

  TGpDocument = class;

  TGpNodeList = TArray<TGpNode>;

  TGpElementList = TArray<TGpElement>;

  TGpHTMLCollection = TGpElementList; // CSSOM/DOM HTMLCollection (staged: snapshot array alias, not live)

  // ---------- mutation observation (Phase 3 step 27; staged) ----------
  // Synchronous delivery per primitive mutation (no microtask queue); hooks
  // live on the primitives AppendChild/InsertBefore/RemoveChild/ReplaceChild/
  // SetAttribute/RemoveAttribute/SetData. Clear is not instrumented (frees
  // children); removal records only reference detached, not freed, nodes.

  TGpMutationType = (gpMutationChildList, gpMutationAttributes, gpMutationCharacterData);

  TGpMutationRecord = record
    MutationType: TGpMutationType;
    Target: TGpNode;              // node whose children/attributes/data changed
    AddedNodes: TGpNodeList;      // childList: nodes added (single entry)
    RemovedNodes: TGpNodeList;    // childList: nodes removed (single entry)
    PreviousSibling: TGpNode;     // childList siblings at time of change
    NextSibling: TGpNode;
    AttributeName: string;        // attributes: lowercase name
    HasOldValue: Boolean;         // OldValue valid?
    OldValue: string;             // prior value; per-observer filtered
  end;

  TGpMutationObserver = class;

  TGpMutationCallback = reference to procedure(const ARecord: TGpMutationRecord; AObserver: TGpMutationObserver);

  TGpMutationObserverInit = record
    ChildList: Boolean;           // observe child insertions/removals
    Attributes: Boolean;          // observe attribute changes
    CharacterData: Boolean;       // observe text/comment data changes
    Subtree: Boolean;             // include descendants of target
    AttributeOldValue: Boolean;   // include prior attribute value
    CharacterDataOldValue: Boolean; // include prior character data
    AttributeFilter: TArray<string>; // lowercase names; empty = all
    class function Default: TGpMutationObserverInit; static;
  end;

  TGpMutationObserver = class
  private
    FCallback: TGpMutationCallback;
    FTargets: TGpNodeList;
    FInits: TArray<TGpMutationObserverInit>;
  public
    constructor Create(ACallback: TGpMutationCallback);
    destructor Destroy; override;
    procedure Observe(ATarget: TGpNode; const AOptions: TGpMutationObserverInit);
    procedure Disconnect;
  end;

  TGpAttr = record
    Name: string;
    Value: string;
    HasValue: Boolean;
  end;

  TGpNodeListEnumerator = class;

  // TGpNamedNodeMap (Phase 3 step 25, staged): snapshot of attributes; not live;
  // `name` matching case-insensitive (HTML). GetNamedItem/Item/Length + for-in.
  TGpNamedNodeMap = class
  private
    FItems: TArray<TGpAttr>;
  public
    constructor Create(const AItems: TArray<TGpAttr>);
    function Length: Integer; inline;
    function Item(Index: Integer): TGpAttr; inline;
    function GetNamedItem(const AName: string; out AValue: TGpAttr): Boolean;
    function Contains(const AName: string): Boolean;
    property Items: TArray<TGpAttr> read FItems;
  end;

  TGpNode = class(TGpEventTarget)
  private
    FKind: TGpNodeKind;
    FName: string;
    FData: string;
    FParent: TGpNode;
    FChildren: TArray<TGpNode>;
    FAttributes: TArray<TGpAttr>;
    FDestroying: Boolean;
    procedure SetData(const AValue: string);
    function GetChildCount: Integer; inline;
    function GetChild(Index: Integer): TGpNode; inline;
    function GetTextContent: string;
    procedure SetTextContent(const AValue: string);
    function GetFirstChild: TGpNode; inline;
    function GetLastChild: TGpNode; inline;
    function GetOwnerDocument: TGpDocument;
    function GetInnerHTML: string;
    function GetOuterHTML: string;
    procedure SetInnerHTML(const AValue: string);
  public
    constructor Create(const AKind: TGpNodeKind; const AName: string = ''; const AData: string = '');
    destructor Destroy; override;
    function AppendChild(ANode: TGpNode): TGpNode;
    function RemoveChild(ANode: TGpNode): TGpNode;
    procedure Clear;
    // mutation
    function InsertBefore(ANode, ARef: TGpNode): TGpNode; // ARef=nil -> append
    function ReplaceChild(ANew, AOld: TGpNode): TGpNode;  // returns AOld
    function Remove: TGpNode;                             // detach self; returns self
    procedure ReplaceWith(ANode: TGpNode);
    procedure Append(ANode: TGpNode); inline;             // alias AppendChild
    procedure Prepend(ANode: TGpNode); inline;            // insert as first child
    procedure InsertAdjacentHTML(const APosition, AHTML: string);
    function GetEnumerator: TGpNodeListEnumerator;
    function Clone(const ADeep: Boolean = True): TGpNode;
    property Kind: TGpNodeKind read FKind;
    property Name: string read FName;
    property Data: string read FData write SetData;
    property Parent: TGpNode read FParent;
    property Children: TGpNodeList read FChildren;
    property ChildCount: Integer read GetChildCount;
    property Child[Index: Integer]: TGpNode read GetChild; default;
    property FirstChild: TGpNode read GetFirstChild;
    property LastChild: TGpNode read GetLastChild;
    property TextContent: string read GetTextContent write SetTextContent;
    property InnerHTML: string read GetInnerHTML write SetInnerHTML;
    property OuterHTML: string read GetOuterHTML;
    property OwnerDocument: TGpDocument read GetOwnerDocument;
    function ParentEventTarget: TGpEventTarget; override;
  end;

  TGpNodeListEnumerator = class(TEnumerator<TGpNode>)
  private
    FNodes: TGpNodeList;
    FIndex: Integer;
  public
    constructor Create(const ANodes: TGpNodeList);
    function DoMoveNext: Boolean; override;
    function DoGetCurrent: TGpNode; override;
  end;

  TGpDocumentType = class(TGpNode)
  public
    constructor Create(const AName: string; const AData: string = '');
  end;

  // `<template>` (Phase 3 step 24, staged): parsed children live in `Content`
  // (a TGpDocumentFragment), NOT in `Children`. `querySelector` on the template
  // does not search `Content`. No `<template>`-specific insertion-mode handling
  // in Gp.Html.TreeBuilder (not full HTML5); no shadow root; Content not freed
  // from tree queries. Serialization/clone of `Content` is staged-minimal.

  TGpDocumentFragment = class(TGpNode)
  public
    constructor Create;
  end;

  TGpShadowRoot = class(TGpDocumentFragment);

  TGpText = class(TGpNode)
  public
    constructor Create(const AData: string);
  end;

  TGpComment = class(TGpNode)
  public
    constructor Create(const AData: string);
  end;

  TGpCData = class(TGpNode)
  public
    constructor Create(const AData: string);
  end;

  TGpCSSStyleDeclaration = class;

  TGpElement = class(TGpNode)
  private
    FStyleDecl: TGpCSSStyleDeclaration;
    FShadowRoot: TGpShadowRoot;
    function GetId: string;
    function GetClassName: string;
    function GetAttributes: TArray<TGpAttr>;
  public
    constructor Create(const ATagName: string);
    destructor Destroy; override;
    function HasAttribute(const AName: string): Boolean;
    function GetAttribute(const AName: string; out AValue: string): Boolean;
    function GetAttributeOrDefault(const AName, ADefault: string): string;
    procedure SetAttribute(const AName, AValue: string);
    procedure RemoveAttribute(const AName: string);
    function ClassList: TArray<string>;
    function HasClass(const AClassName: string): Boolean;
    // classList mutation (staged); operates on `class` attr; emits attribute mutation
    procedure AddClass(const AClassName: string);
    procedure RemoveClass(const AClassName: string);
    function ToggleClass(const AClassName: string): Boolean; // returns new presence
    function ReplaceClass(const AOld, ANew: string): Boolean; // False if old absent
    function Matches(const ASelector: string): Boolean;
    function QuerySelector(const ASelector: string): TGpElement;
    function QuerySelectorAll(const ASelector: string): TGpElementList;
    function GetElementsByTagName(const ATagName: string): TGpElementList;
    function GetElementsByClassName(const AClassName: string): TGpElementList;
    property TagName: string read FName;
    property Id: string read GetId;
    property ClassName: string read GetClassName;
    property Attributes: TArray<TGpAttr> read GetAttributes;
    function AttributesNamedMap: TGpNamedNodeMap; // `attributes` name taken; returns snapshot map
    property Style: TGpCSSStyleDeclaration read FStyleDecl; // CSSOM CSSStyleDeclaration (staged)
    property ShadowRoot: TGpShadowRoot read FShadowRoot; // nil unless AttachShadow
    function AttachShadow: TGpShadowRoot; // creates shadow root (staged; no slots/composed events)
  end;

  // CSSStyleDeclaration (Phase 3 step 29, staged minimal): bound to an element's
  // `style` attribute. No computed values, no shorthand expansion/normalization,
  // no cascaded-style read; reads inline `style` only. SetProperty/RemoveProperty
  // emit `attributes` mutation (via element.SetAttribute/RemoveAttribute).
  TGpCSSStyleDeclaration = class
  private
    FElement: TGpElement; // non-owning
    function GetCssText: string;
    procedure SetCssText(const AValue: string);
  public
    constructor Create(AElement: TGpElement);
    function GetPropertyValue(const AName: string): string;   // '' when absent
    procedure SetProperty(const AName, AValue: string);
    procedure RemoveProperty(const AName: string);
    property CssText: string read GetCssText write SetCssText;
  end;

  TGpTemplateElement = class(TGpElement)
  private
    FContent: TGpDocumentFragment;
  public
    constructor Create;
    destructor Destroy; override;
    property Content: TGpDocumentFragment read FContent;
  end;

  TGpDocument = class(TGpNode)
  private
    FDocumentElement: TGpElement;
    FTitle: string;
  public
    constructor Create;
    class function Parse(const AHtml: string): TGpDocument; static;
    class function FromHtml(const AHtml: string): TGpDocument; static; inline;
    class function FromNode(const ANode: TGpHtmlNode): TGpDocument; static;
    function GetElementById(const AId: string): TGpElement;
    function QuerySelector(const ASelector: string): TGpElement;
    function QuerySelectorAll(const ASelector: string): TGpElementList;
    function GetElementsByTagName(const ATagName: string): TGpElementList;
    function GetElementsByClassName(const AClassName: string): TGpElementList;
    function CreateElement(const ATagName: string): TGpElement;
    function CreateTextNode(const AData: string): TGpText;
    function CreateComment(const AData: string): TGpComment;
    function CreateCDATASection(const AData: string): TGpCData;
    function CreateDocumentFragment: TGpDocumentFragment;
    property DocumentElement: TGpElement read FDocumentElement;
    property Title: string read FTitle;
  end;

  TGpDom = record
  public
    class function Parse(const AHtml: string): TGpDocument; static; inline;
    class function Matches(const AElement: TGpElement; const ASelector: string): Boolean; static;
    class function QuerySelector(const ARoot: TGpNode; const ASelector: string): TGpElement; static;
    class function QuerySelectorAll(const ARoot: TGpNode; const ASelector: string): TGpElementList; static;
  end;

implementation

function IsSpace(C: Char): Boolean; inline;
begin
  Result := (C = ' ') or (C = #9) or (C = #10) or (C = #13) or (C = #12);
end;

// ---------- mutation observation ----------

var
  GMutationObservers: TArray<TGpMutationObserver> = nil;

class function TGpMutationObserverInit.Default: TGpMutationObserverInit;
begin
  Result.ChildList := False;
  Result.Attributes := False;
  Result.CharacterData := False;
  Result.Subtree := False;
  Result.AttributeOldValue := False;
  Result.CharacterDataOldValue := False;
  Result.AttributeFilter := nil;
end;

constructor TGpMutationObserver.Create(ACallback: TGpMutationCallback);
begin
  inherited Create;
  FCallback := ACallback;
  FTargets := nil;
  FInits := nil;
  SetLength(GMutationObservers, Length(GMutationObservers) + 1);
  GMutationObservers[High(GMutationObservers)] := Self;
end;

destructor TGpMutationObserver.Destroy;
var
  I, K: Integer;
begin
  Disconnect;
  FCallback := nil;
  for I := High(GMutationObservers) downto 0 do
    if GMutationObservers[I] = Self then
    begin
      for K := I to Length(GMutationObservers) - 2 do
        GMutationObservers[K] := GMutationObservers[K + 1];
      SetLength(GMutationObservers, Length(GMutationObservers) - 1);
    end;
  inherited Destroy;
end;

procedure TGpMutationObserver.Disconnect;
begin
  // clears all observations; observer stays registered and can Observe again
  // (DOM semantic); only Destroy removes it from the global registry
  FTargets := nil;
  FInits := nil;
end;

procedure TGpMutationObserver.Observe(ATarget: TGpNode; const AOptions: TGpMutationObserverInit);
var
  I, N: Integer;
begin
  if ATarget = nil then
    Exit;
  // re-observing a target replaces its options (DOM semantic)
  for I := 0 to Length(FTargets) - 1 do
    if FTargets[I] = ATarget then
    begin
      FInits[I] := AOptions;
      Exit;
    end;
  N := Length(FTargets);
  SetLength(FTargets, N + 1);
  SetLength(FInits, N + 1);
  FTargets[N] := ATarget;
  FInits[N] := AOptions;
end;

function IsSelfOrAncestor(ANode, AMaybeAncestor: TGpNode): Boolean;
var
  N: TGpNode;
begin
  N := ANode;
  while N <> nil do
  begin
    if N = AMaybeAncestor then
      Exit(True);
    N := N.Parent;
  end;
  Result := False;
end;

procedure UnregisterObservedTarget(ATarget: TGpNode);
var
  O: TGpMutationObserver;
  I, K: Integer;
begin
  for O in GMutationObservers do
  begin
    I := 0;
    while I < Length(O.FTargets) do
      if O.FTargets[I] = ATarget then
      begin
        for K := I to Length(O.FTargets) - 2 do
        begin
          O.FTargets[K] := O.FTargets[K + 1];
          O.FInits[K] := O.FInits[K + 1];
        end;
        SetLength(O.FTargets, Length(O.FTargets) - 1);
        SetLength(O.FInits, Length(O.FInits) - 1);
      end
      else
        Inc(I);
  end;
end;

function AttributeFilterMatch(const Filter: TArray<string>; const AName: string): Boolean;
var
  F: string;
begin
  if Length(Filter) = 0 then
    Exit(True);
  for F in Filter do
    if SameText(F, AName) then
      Exit(True);
  Result := False;
end;

procedure EmitMutation(const ARecord: TGpMutationRecord);
var
  Snapshot: TArray<TGpMutationObserver>;
  O: TGpMutationObserver;
  I: Integer;
  Init: TGpMutationObserverInit;
  Emitted: TGpMutationRecord;
  Matched: Boolean;
begin
  if Length(GMutationObservers) = 0 then
    Exit;
  // snapshot: callbacks may add/remove observers
  Snapshot := Copy(GMutationObservers);
  for O in Snapshot do
  begin
    Matched := False;
    for I := 0 to Length(O.FTargets) - 1 do
    begin
      Init := O.FInits[I];
      if not IsSelfOrAncestor(ARecord.Target, O.FTargets[I]) then
        Continue;
      if (not Init.Subtree) and (ARecord.Target <> O.FTargets[I]) then
        Continue;
      case ARecord.MutationType of
        gpMutationChildList:
          Matched := Init.ChildList;
        gpMutationCharacterData:
          Matched := Init.CharacterData;
        gpMutationAttributes:
          Matched := Init.Attributes and AttributeFilterMatch(Init.AttributeFilter, ARecord.AttributeName);
      end;
      if Matched then
        Break;
    end;
    if not Matched then
      Continue;
    Emitted := ARecord;
    // OldValue inclusion depends on this observer's options
    if ARecord.MutationType = gpMutationAttributes then
    begin
      if not Init.AttributeOldValue then
      begin
        Emitted.HasOldValue := False;
        Emitted.OldValue := '';
      end;
    end
    else if ARecord.MutationType = gpMutationCharacterData then
    begin
      if not Init.CharacterDataOldValue then
      begin
        Emitted.HasOldValue := False;
        Emitted.OldValue := '';
      end;
    end;
    if Assigned(O.FCallback) then
      O.FCallback(Emitted, O);
  end;
end;

procedure EmitChildList(const ATarget, AAdded, ARemoved, APrev, ANext: TGpNode);
var
  R: TGpMutationRecord;
begin
  if ATarget.FDestroying then
    Exit;
  R.MutationType := gpMutationChildList;
  R.Target := ATarget;
  R.AddedNodes := nil;
  R.RemovedNodes := nil;
  if AAdded <> nil then
  begin
    SetLength(R.AddedNodes, 1);
    R.AddedNodes[0] := AAdded;
  end;
  if ARemoved <> nil then
  begin
    SetLength(R.RemovedNodes, 1);
    R.RemovedNodes[0] := ARemoved;
  end;
  R.PreviousSibling := APrev;
  R.NextSibling := ANext;
  R.AttributeName := '';
  R.HasOldValue := False;
  R.OldValue := '';
  EmitMutation(R);
end;

procedure EmitAttribute(const ATarget: TGpNode; const AName, AOldValue: string; AHasOldValue: Boolean);
var
  R: TGpMutationRecord;
begin
  if ATarget.FDestroying then
    Exit;
  R.MutationType := gpMutationAttributes;
  R.Target := ATarget;
  R.AddedNodes := nil;
  R.RemovedNodes := nil;
  R.PreviousSibling := nil;
  R.NextSibling := nil;
  R.AttributeName := LowerCase(AName);
  R.HasOldValue := AHasOldValue;
  R.OldValue := AOldValue;
  EmitMutation(R);
end;

procedure EmitCharacterData(const ATarget: TGpNode; const AOldValue: string);
var
  R: TGpMutationRecord;
begin
  if ATarget.FDestroying then
    Exit;
  R.MutationType := gpMutationCharacterData;
  R.Target := ATarget;
  R.AddedNodes := nil;
  R.RemovedNodes := nil;
  R.PreviousSibling := nil;
  R.NextSibling := nil;
  R.AttributeName := '';
  R.HasOldValue := True;
  R.OldValue := AOldValue;
  EmitMutation(R);
end;

function PrevSiblingOf(ANode: TGpNode): TGpNode;
var
  Sibs: TGpNodeList;
  I: Integer;
begin
  Result := nil;
  if ANode.FParent = nil then
    Exit;
  Sibs := ANode.FParent.FChildren;
  for I := 0 to High(Sibs) do
    if Sibs[I] = ANode then
    begin
      if I > 0 then
        Result := Sibs[I - 1];
      Exit;
    end;
end;

function NextSiblingOf(N: TGpNode): TGpNode; forward;

function SplitGroups(const S: string): TArray<string>;
var
  Groups: TArray<string>;
  Cur: string;
  I, L, Depth: Integer;
begin
  Result := nil;
  Cur := '';
  I := 1;
  L := Length(S);
  Depth := 0;
  while I <= L do
  begin
    if S[I] = '[' then
      Inc(Depth);
    if S[I] = ']' then
      Dec(Depth);
    if (S[I] = ',') and (Depth = 0) then
    begin
      Cur := Trim(Cur);
      if Cur <> '' then
      begin
        SetLength(Groups, Length(Groups) + 1);
        Groups[High(Groups)] := Cur;
      end;
      Cur := '';
    end
    else
      Cur := Cur + S[I];
    Inc(I);
  end;
  Cur := Trim(Cur);
  if Cur <> '' then
  begin
    SetLength(Groups, Length(Groups) + 1);
    Groups[High(Groups)] := Cur;
  end;
  Result := Groups;
end;

function SplitSequence(const S: string): TArray<string>;
var
  Parts: TArray<string>;
  Cur: string;
  I, L, Depth: Integer;
begin
  Result := nil;
  Cur := '';
  I := 1;
  L := Length(S);
  Depth := 0;
  while I <= L do
  begin
    if S[I] = '[' then
      Inc(Depth);
    if S[I] = ']' then
      Dec(Depth);
    if (Depth = 0) and ((S[I] = '>') or IsSpace(S[I])) then
    begin
      if Trim(Cur) <> '' then
      begin
        SetLength(Parts, Length(Parts) + 1);
        Parts[High(Parts)] := Trim(Cur);
        Cur := '';
      end;
      if S[I] = '>' then
      begin
        SetLength(Parts, Length(Parts) + 1);
        Parts[High(Parts)] := '>';
      end;
    end
    else
      Cur := Cur + S[I];
    Inc(I);
  end;
  if Trim(Cur) <> '' then
  begin
    SetLength(Parts, Length(Parts) + 1);
    Parts[High(Parts)] := Trim(Cur);
  end;
  Result := Parts;
end;

function MatchSimple(const E: TGpElement; const Simple: string): Boolean;
var
  S, Tag, Rest, AttrName, AttrValue, AttrVal, Op, Body: string;
  P, Q, Eq: Integer;
  HasValue: Boolean;
  Parts: TArray<string>;
begin
  Result := False;
  if E = nil then
    Exit;
  S := Trim(Simple);
  if S = '' then
    Exit;
  if S = '*' then
    Exit(True);
  P := 1;
  while (P <= Length(S)) and not (S[P] = '#') and not (S[P] = '.') and not (S[P] = '[') do
    Inc(P);
  Tag := Copy(S, 1, P - 1);
  Rest := Copy(S, P, MaxInt);
  if (Tag <> '') and not SameText(Tag, E.TagName) then
    Exit;
  while Rest <> '' do
  begin
    if Rest.StartsWith('.') then
    begin
      Q := 2;
      while (Q <= Length(Rest)) and not (Rest[Q] = '.') and not (Rest[Q] = '#') and not (Rest[Q] = '[') do
        Inc(Q);
      if not E.HasClass(Copy(Rest, 2, Q - 2)) then
        Exit;
      Rest := Copy(Rest, Q, MaxInt);
    end
    else if Rest.StartsWith('#') then
    begin
      Q := 2;
      while (Q <= Length(Rest)) and not (Rest[Q] = '.') and not (Rest[Q] = '#') and not (Rest[Q] = '[') do
        Inc(Q);
      if not SameText(Copy(Rest, 2, Q - 2), E.Id) then
        Exit;
      Rest := Copy(Rest, Q, MaxInt);
    end
    else if Rest.StartsWith('[') then
    begin
      Q := Pos(']', Rest);
      if Q = 0 then
        Exit;
      Body := Copy(Rest, 2, Q - 2);
      Eq := Pos('=', Body);
      HasValue := Eq > 0;
      Op := '=';
      AttrValue := '';
      if HasValue then
      begin
        AttrName := Trim(Copy(Body, 1, Eq - 1));
        AttrValue := Trim(Copy(Body, Eq + 1, MaxInt));
        if AttrValue.StartsWith('~=') then
        begin
          Op := '~=';
          AttrValue := Trim(Copy(AttrValue, 3, MaxInt));
        end
        else if AttrValue.StartsWith('|=') then
        begin
          Op := '|=';
          AttrValue := Trim(Copy(AttrValue, 3, MaxInt));
        end
        else if AttrValue.StartsWith('^=') then
        begin
          Op := '^=';
          AttrValue := Trim(Copy(AttrValue, 3, MaxInt));
        end
        else if AttrValue.StartsWith('$=') then
        begin
          Op := '$=';
          AttrValue := Trim(Copy(AttrValue, 3, MaxInt));
        end
        else if AttrValue.StartsWith('*=') then
        begin
          Op := '*=';
          AttrValue := Trim(Copy(AttrValue, 3, MaxInt));
        end
        else if AttrValue.StartsWith('=') then
          AttrValue := Trim(Copy(AttrValue, 2, MaxInt));
        if (AttrValue.Length >= 2) and (((AttrValue[1] = '''') and (AttrValue[AttrValue.Length] = '''')) or ((AttrValue[1] = '"') and (AttrValue[AttrValue.Length] = '"'))) then
          AttrValue := Copy(AttrValue, 2, AttrValue.Length - 2);
      end
      else
        AttrName := Trim(Body);
      if not E.HasAttribute(AttrName) then
        Exit;
      if HasValue then
      begin
        if not E.GetAttribute(AttrName, AttrVal) then
          Exit;
        if Op = '=' then
        begin
          if AttrVal <> AttrValue then
            Exit;
        end
        else if Op = '~=' then
        begin
          Parts := AttrVal.Split([' ', #9, #10, #13]);
          var Found := False;
          for var W in Parts do
            if W = AttrValue then
              Found := True;
          if not Found then
            Exit;
        end
        else if Op = '|=' then
        begin
          if not ((AttrVal = AttrValue) or AttrVal.StartsWith(AttrValue + '-')) then
            Exit;
        end
        else if Op = '^=' then
        begin
          if not AttrVal.StartsWith(AttrValue) then
            Exit;
        end
        else if Op = '$=' then
        begin
          if not AttrVal.EndsWith(AttrValue) then
            Exit;
        end
        else if Op = '*=' then
        begin
          if not AttrVal.Contains(AttrValue) then
            Exit;
        end;
      end;
      Rest := Copy(Rest, Q + 1, MaxInt);
    end
    else
      Exit;
  end;
  Result := True;
end;

function MatchSequence(const E: TGpElement; const Parts: TArray<string>; const StartIndex: Integer): Boolean;
var
  I: Integer;
  ParentElement: TGpElement;
  Ancestor: TGpNode;
begin
  Result := False;
  if E = nil then
    Exit;
  if (StartIndex < 0) or (StartIndex >= Length(Parts)) then
    Exit;
  if not MatchSimple(E, Parts[StartIndex]) then
    Exit;
  if StartIndex = 0 then
    Exit(True);
  I := StartIndex - 1;
  if Parts[I] = '>' then
  begin
    ParentElement := nil;
    if (E.Parent <> nil) and (E.Parent.Kind = gpNodeElement) then
      ParentElement := TGpElement(E.Parent);
    if ParentElement = nil then
      Exit;
    Exit(MatchSequence(ParentElement, Parts, I - 1));
  end;
  Ancestor := E.Parent;
  while Ancestor <> nil do
  begin
    if Ancestor.Kind = gpNodeElement then
      if MatchSequence(TGpElement(Ancestor), Parts, I) then
        Exit(True);
    Ancestor := Ancestor.Parent;
  end;
end;

function ElementMatches(const E: TGpElement; const Selector: string): Boolean;
var
  Groups, Parts: TArray<string>;
begin
  Result := False;
  if E = nil then
    Exit;
  Groups := SplitGroups(Selector);
  for var G in Groups do
  begin
    Parts := SplitSequence(G);
    if Length(Parts) = 0 then
      Continue;
    if (Parts[High(Parts)] = '>') then
      SetLength(Parts, Length(Parts) - 1);
    if MatchSequence(E, Parts, High(Parts)) then
      Exit(True);
  end;
end;

procedure CollectMatches(const Root: TGpNode; const Selector: string; var Results: TGpElementList);
begin
  if Root = nil then
    Exit;
  if (Root.Kind = gpNodeElement) and ElementMatches(TGpElement(Root), Selector) then
  begin
    SetLength(Results, Length(Results) + 1);
    Results[High(Results)] := TGpElement(Root);
  end;
  for var C in Root.Children do
    CollectMatches(C, Selector, Results);
end;

function FindById(const Root: TGpNode; const AId: string): TGpElement;
begin
  Result := nil;
  if Root = nil then
    Exit;
  if (Root.Kind = gpNodeElement) and SameText(TGpElement(Root).Id, AId) then
    Exit(TGpElement(Root));
  for var C in Root.Children do
  begin
    Result := FindById(C, AId);
    if Result <> nil then
      Exit;
  end;
end;

procedure CollectByTag(const Root: TGpNode; const TagName: string; var Results: TGpElementList);
begin
  if Root = nil then
    Exit;
  if (Root.Kind = gpNodeElement) and ((TagName = '*') or SameText(Root.Name, TagName)) then
  begin
    SetLength(Results, Length(Results) + 1);
    Results[High(Results)] := TGpElement(Root);
  end;
  for var C in Root.Children do
    CollectByTag(C, TagName, Results);
end;

procedure CollectByClass(const Root: TGpNode; const ClassName: string; var Results: TGpElementList);
begin
  if Root = nil then
    Exit;
  if (Root.Kind = gpNodeElement) and TGpElement(Root).HasClass(ClassName) then
  begin
    SetLength(Results, Length(Results) + 1);
    Results[High(Results)] := TGpElement(Root);
  end;
  for var C in Root.Children do
    CollectByClass(C, ClassName, Results);
end;

constructor TGpNode.Create(const AKind: TGpNodeKind; const AName: string; const AData: string);
begin
  inherited Create;
  FKind := AKind;
  FName := AName;
  FData := AData;
  FParent := nil;
  FChildren := nil;
  FAttributes := nil;
  FDestroying := False;
end;

destructor TGpNode.Destroy;
begin
  FDestroying := True;
  UnregisterObservedTarget(Self);
  Clear;
  inherited Destroy;
end;

procedure TGpNode.Clear;
begin
  for var C in FChildren do
    C.Free;
  FChildren := nil;
end;

function TGpNode.AppendChild(ANode: TGpNode): TGpNode;
var
  Prev: TGpNode;
begin
  if ANode = nil then
    Exit(nil);
  if ANode.FParent <> nil then
    ANode.FParent.RemoveChild(ANode);
  if Length(FChildren) = 0 then
    Prev := nil
  else
    Prev := FChildren[High(FChildren)];
  SetLength(FChildren, Length(FChildren) + 1);
  FChildren[High(FChildren)] := ANode;
  ANode.FParent := Self;
  Result := ANode;
  EmitChildList(Self, ANode, nil, Prev, nil);
end;

function TGpNode.RemoveChild(ANode: TGpNode): TGpNode;
var
  I, K, N: Integer;
  Prev, Next: TGpNode;
begin
  Result := nil;
  N := Length(FChildren);
  for I := 0 to N - 1 do
    if FChildren[I] = ANode then
    begin
      Result := FChildren[I];
      if I > 0 then
        Prev := FChildren[I - 1]
      else
        Prev := nil;
      for K := I to N - 2 do
        FChildren[K] := FChildren[K + 1];
      SetLength(FChildren, N - 1);
      if I <= High(FChildren) then
        Next := FChildren[I]
      else
        Next := nil;
      if Result <> nil then
        Result.FParent := nil;
      EmitChildList(Self, nil, Result, Prev, Next);
      Exit;
    end;
end;

// ---------- mutation ----------
// Ownership: appending a node re-parents it (removing it from any previous
// parent) but does not change ownership semantics of the tree (tree owns
// children; detaching does not free). No stale caches in Gp.Dom. Mutation
// during `for-in` over `Children` is safe: enumerator snapshots the array.
// Policy: `for-in` over `Children` iterates a snapshot; reordering during
// iteration does not affect current enumeration.

function TGpNode.InsertBefore(ANode, ARef: TGpNode): TGpNode;
var
  I, K, N: Integer;
begin
  if ANode = nil then
    Exit(nil);
  if ANode = ARef then
    Exit(ANode);
  if ARef = nil then
    Exit(AppendChild(ANode));
  // find ref position
  N := Length(FChildren);
  I := -1;
  for K := 0 to N - 1 do
    if FChildren[K] = ARef then
    begin
      I := K;
      Break;
    end;
  if I < 0 then
    Exit(AppendChild(ANode)); // ref not a child -> append (DOM would raise; staged tolerant)
  // re-parent
  if ANode.FParent <> nil then
    ANode.FParent.RemoveChild(ANode);
  // recompute I after removal (removal may have shifted indices, incl. removing ANode before ARef)
  N := Length(FChildren);
  I := -1;
  for K := 0 to N - 1 do
    if FChildren[K] = ARef then
    begin
      I := K;
      Break;
    end;
  if I < 0 then
    Exit(AppendChild(ANode));
  SetLength(FChildren, N + 1);
  for K := N - 1 downto I do
    FChildren[K + 1] := FChildren[K];
  FChildren[I] := ANode;
  ANode.FParent := Self;
  Result := ANode;
  EmitChildList(Self, ANode, nil, PrevSiblingOf(ANode), NextSiblingOf(ANode));
end;

function TGpNode.ReplaceChild(ANew, AOld: TGpNode): TGpNode;
var
  I, K, N: Integer;
begin
  Result := nil;
  if (ANew = nil) or (AOld = nil) then
    Exit;
  if ANew = AOld then
    Exit(AOld);
  N := Length(FChildren);
  I := -1;
  for K := 0 to N - 1 do
    if FChildren[K] = AOld then
    begin
      I := K;
      Break;
    end;
  if I < 0 then
    Exit; // not a child
  // re-parent new node
  if ANew.FParent <> nil then
    ANew.FParent.RemoveChild(ANew);
  // recompute I after removal
  N := Length(FChildren);
  I := -1;
  for K := 0 to N - 1 do
    if FChildren[K] = AOld then
    begin
      I := K;
      Break;
    end;
  if I < 0 then
  begin
    AppendChild(ANew);
    Exit(AOld);
  end;
  // remove old
  var OldPrev: TGpNode;
  if I > 0 then
    OldPrev := FChildren[I - 1]
  else
    OldPrev := nil;
  for K := I to N - 2 do
    FChildren[K] := FChildren[K + 1];
  SetLength(FChildren, N - 1);
  var OldNext: TGpNode;
  if I <= High(FChildren) then
    OldNext := FChildren[I]
  else
    OldNext := nil;
  AOld.FParent := nil;
  EmitChildList(Self, nil, AOld, OldPrev, OldNext); // removal before insertion
  // insert new at I
  N := Length(FChildren);
  SetLength(FChildren, N + 1);
  for K := N - 1 downto I do
    FChildren[K + 1] := FChildren[K];
  FChildren[I] := ANew;
  ANew.FParent := Self;
  Result := AOld;
  EmitChildList(Self, ANew, nil, PrevSiblingOf(ANew), NextSiblingOf(ANew));
end;

function TGpNode.Remove: TGpNode;
begin
  if FParent <> nil then
    FParent.RemoveChild(Self);
  Result := Self;
end;

procedure TGpNode.ReplaceWith(ANode: TGpNode);
begin
  if FParent <> nil then
    FParent.ReplaceChild(ANode, Self);
end;

procedure TGpNode.Append(ANode: TGpNode);
begin
  AppendChild(ANode);
end;

procedure TGpNode.Prepend(ANode: TGpNode);
begin
  InsertBefore(ANode, FirstChild);
end;

procedure TGpNode.SetTextContent(const AValue: string);
begin
  if (FKind = gpNodeText) or (FKind = gpNodeCData) then
  begin
    SetData(AValue);
    Exit;
  end;
  Clear;
  if AValue <> '' then
    AppendChild(TGpText.Create(AValue));
end;

procedure TGpNode.SetData(const AValue: string);
var
  Old: string;
begin
  Old := FData;
  FData := AValue;
  if not FDestroying and (FKind in [gpNodeText, gpNodeCData, gpNodeComment]) then
    EmitCharacterData(Self, Old);
end;

// ---------- HTML serialization ----------

function EscapeTextHTML(const S: string): string;
begin
  Result := S;
  Result := StringReplace(Result, '&', '&amp;', [rfReplaceAll]);
  Result := StringReplace(Result, '<', '&lt;', [rfReplaceAll]);
  Result := StringReplace(Result, '>', '&gt;', [rfReplaceAll]);
end;

function EscapeAttrHTML(const S: string): string;
begin
  Result := S;
  Result := StringReplace(Result, '&', '&amp;', [rfReplaceAll]);
  Result := StringReplace(Result, '"', '&quot;', [rfReplaceAll]);
end;

function IsVoidElement(const TagName: string): Boolean;
const
  Voids: array[0..13] of string = ('area', 'base', 'br', 'col', 'embed', 'hr', 'img', 'input', 'link', 'meta', 'param', 'source', 'track', 'wbr');
var
  I: Integer;
begin
  for I := Low(Voids) to High(Voids) do
    if Voids[I] = LowerCase(TagName) then
      Exit(True);
  Result := False;
end;

function SerializeNodeHTML(N: TGpNode; const AChildrenOnly: Boolean): string;
var
  C: TGpNode;
  A: TGpAttr;
  ChildHTML: string;
begin
  Result := '';
  if N = nil then
    Exit;
  // children first
  ChildHTML := '';
  for C in N.FChildren do
    ChildHTML := ChildHTML + SerializeNodeHTML(C, False);
  if AChildrenOnly then
    Exit(ChildHTML);
  case N.Kind of
    gpNodeText:
      Exit(EscapeTextHTML(N.Data));
    gpNodeCData:
      Exit('<![CDATA[' + N.Data + ']]>');
    gpNodeComment:
      Exit('<!--' + N.Data + '-->');
    gpNodeDocumentType:
      Exit('<!DOCTYPE ' + N.Name + '>');
    gpNodeDocument, gpNodeDocumentFragment:
      Exit(ChildHTML); // no own tag
  end;
  // element
  Result := '<' + N.Name;
  if N.Kind = gpNodeElement then
    for A in N.FAttributes do
    begin
      Result := Result + ' ' + A.Name;
      if A.HasValue then
        Result := Result + '="' + EscapeAttrHTML(A.Value) + '"';
    end;
  Result := Result + '>';
  if IsVoidElement(N.Name) then
    Exit; // void: no end tag, no children
  Result := Result + ChildHTML + '</' + N.Name + '>';
end;

function TGpNode.GetInnerHTML: string;
begin
  Result := SerializeNodeHTML(Self, True);
end;

function TGpNode.GetOuterHTML: string;
begin
  Result := SerializeNodeHTML(Self, False);
end;

procedure TGpNode.SetInnerHTML(const AValue: string);
var
  Frag: TGpDocument;
begin
  Clear;
  Frag := TGpDocument.FromNode(TGpHtmlTreeBuilder.Build(AValue));
  try
    while Frag.FirstChild <> nil do
      AppendChild(Frag.FirstChild); // re-parent out of Frag
  finally
    Frag.Free;
  end;
end;

function NextSiblingOf(N: TGpNode): TGpNode;
var
  Sibs: TGpNodeList;
  I: Integer;
begin
  Result := nil;
  if N.FParent = nil then
    Exit;
  Sibs := N.FParent.FChildren;
  for I := 0 to High(Sibs) do
    if Sibs[I] = N then
    begin
      if I + 1 <= High(Sibs) then
        Result := Sibs[I + 1];
      Exit;
    end;
end;

procedure TGpNode.InsertAdjacentHTML(const APosition, AHTML: string);
var
  Frag: TGpDocument;
  Pos: string;

  procedure MoveFrag(ATarget: TGpNode; ARef: TGpNode);
  begin
    while Frag.FirstChild <> nil do
      ATarget.InsertBefore(Frag.FirstChild, ARef);
  end;

begin
  Frag := TGpDocument.FromNode(TGpHtmlTreeBuilder.Build(AHTML));
  try
    Pos := LowerCase(Trim(APosition));
    if Pos = 'beforebegin' then
    begin
      if FParent = nil then
        Exit;
      MoveFrag(FParent, Self);
    end
    else if Pos = 'afterbegin' then
      MoveFrag(Self, FirstChild)
    else if Pos = 'beforeend' then
      MoveFrag(Self, nil)
    else if Pos = 'afterend' then
    begin
      if FParent = nil then
        Exit;
      MoveFrag(FParent, NextSiblingOf(Self));
    end;
  finally
    Frag.Free;
  end;
end;

function TGpNode.Clone(const ADeep: Boolean): TGpNode;
begin
  case FKind of
    gpNodeElement:
      begin
        Result := TGpElement.Create(FName);
        Result.FAttributes := FAttributes;
      end;
    gpNodeText:
      Result := TGpText.Create(FData);
    gpNodeComment:
      Result := TGpComment.Create(FData);
    gpNodeDocumentType:
      Result := TGpDocumentType.Create(FName, FData);
    gpNodeCData:
      Result := TGpCData.Create(FData);
    gpNodeDocumentFragment:
      Result := TGpDocumentFragment.Create;
    gpNodeDocument:
      Result := TGpDocument.Create;
  else
    Result := TGpNode.Create(FKind, FName, FData);
  end;
  if ADeep then
    for var C in FChildren do
      Result.AppendChild(C.Clone(True));
end;

function TGpNode.GetChildCount: Integer;
begin
  Result := Length(FChildren);
end;

function TGpNode.GetChild(Index: Integer): TGpNode;
begin
  Result := FChildren[Index];
end;

function TGpNode.GetFirstChild: TGpNode;
begin
  if Length(FChildren) = 0 then
    Result := nil
  else
    Result := FChildren[0];
end;

function TGpNode.GetLastChild: TGpNode;
begin
  if Length(FChildren) = 0 then
    Result := nil
  else
    Result := FChildren[High(FChildren)];
end;

function TGpNode.GetTextContent: string;
begin
  Result := '';
  if FKind = gpNodeText then
    Exit(FData);
  if FKind = gpNodeCData then
    Exit(FData);
  for var C in FChildren do
    Result := Result + C.TextContent;
end;

function TGpNode.ParentEventTarget: TGpEventTarget;
begin
  Result := FParent;
end;

function TGpNode.GetOwnerDocument: TGpDocument;
var
  N: TGpNode;
begin
  N := Self;
  while (N <> nil) and (N.Kind <> gpNodeDocument) do
    N := N.Parent;
  if (N <> nil) and (N.Kind = gpNodeDocument) then
    Result := TGpDocument(N)
  else
    Result := nil;
end;

function TGpNode.GetEnumerator: TGpNodeListEnumerator;
begin
  Result := TGpNodeListEnumerator.Create(FChildren);
end;

constructor TGpNodeListEnumerator.Create(const ANodes: TGpNodeList);
begin
  inherited Create;
  FNodes := ANodes;
  FIndex := -1;
end;

function TGpNodeListEnumerator.DoMoveNext: Boolean;
begin
  Inc(FIndex);
  Result := FIndex < Length(FNodes);
end;

function TGpNodeListEnumerator.DoGetCurrent: TGpNode;
begin
  Result := FNodes[FIndex];
end;

constructor TGpDocumentType.Create(const AName: string; const AData: string);
begin
  inherited Create(gpNodeDocumentType, AName, AData);
end;

constructor TGpDocumentFragment.Create;
begin
  inherited Create(gpNodeDocumentFragment);
end;

constructor TGpTemplateElement.Create;
begin
  inherited Create('template');
  FContent := TGpDocumentFragment.Create;
end;

destructor TGpTemplateElement.Destroy;
begin
  FContent.Free;
  inherited Destroy;
end;

constructor TGpText.Create(const AData: string);
begin
  inherited Create(gpNodeText, '', AData);
end;

constructor TGpComment.Create(const AData: string);
begin
  inherited Create(gpNodeComment, '', AData);
end;

constructor TGpCData.Create(const AData: string);
begin
  inherited Create(gpNodeCData, '', AData);
end;

constructor TGpElement.Create(const ATagName: string);
begin
  inherited Create(gpNodeElement, LowerCase(ATagName));
  FStyleDecl := TGpCSSStyleDeclaration.Create(Self);
  FShadowRoot := nil;
end;

destructor TGpElement.Destroy;
begin
  FStyleDecl.Free;
  FShadowRoot.Free;
  inherited Destroy;
end;

function TGpElement.AttachShadow: TGpShadowRoot;
begin
  if FShadowRoot = nil then
    FShadowRoot := TGpShadowRoot.Create;
  Result := FShadowRoot;
end;

// ---------- TGpCSSStyleDeclaration (staged CSSOM) ----------

type
  TStylePair = record
    Name, Value: string;
  end;

function ParseStyleAttr(const S: string): TArray<TStylePair>;
var
  Parts: TArray<string>;
  P, C: string;
  Colon: Integer;
  N: Integer;
  Pair: TStylePair;
begin
  Result := nil;
  Parts := S.Split([';']);
  for P in Parts do
  begin
    C := Trim(P);
    if C = '' then
      Continue;
    Colon := Pos(':', C);
    if Colon = 0 then
      Continue; // no value -> skipped
    Pair.Name := LowerCase(Trim(Copy(C, 1, Colon - 1)));
    Pair.Value := Trim(Copy(C, Colon + 1, MaxInt));
    if Pair.Name = '' then
      Continue;
    // later declaration wins for same property: replace
    var Replaced := False;
    for N := 0 to High(Result) do
      if Result[N].Name = Pair.Name then
      begin
        Result[N].Value := Pair.Value;
        Replaced := True;
        Break;
      end;
    if not Replaced then
    begin
      SetLength(Result, Length(Result) + 1);
      Result[High(Result)] := Pair;
    end;
  end;
end;

function SerializeStyle(const Pairs: TArray<TStylePair>): string;
var
  P: TStylePair;
  First: Boolean;
begin
  Result := '';
  First := True;
  for P in Pairs do
  begin
    if not First then
      Result := Result + ' ';
    Result := Result + P.Name + ': ' + P.Value + ';';
    First := False;
  end;
end;

constructor TGpCSSStyleDeclaration.Create(AElement: TGpElement);
begin
  inherited Create;
  FElement := AElement;
end;

function TGpCSSStyleDeclaration.GetCssText: string;
begin
  if FElement = nil then
    Result := ''
  else
    Result := FElement.GetAttributeOrDefault('style', '');
end;

procedure TGpCSSStyleDeclaration.SetCssText(const AValue: string);
begin
  if FElement <> nil then
    FElement.SetAttribute('style', AValue);
end;

function TGpCSSStyleDeclaration.GetPropertyValue(const AName: string): string;
var
  Pairs: TArray<TStylePair>;
  P: TStylePair;
  Key: string;
begin
  Result := '';
  if FElement = nil then
    Exit;
  Key := LowerCase(Trim(AName));
  Pairs := ParseStyleAttr(GetCssText);
  for P in Pairs do
    if P.Name = Key then
      Exit(P.Value);
end;

procedure TGpCSSStyleDeclaration.SetProperty(const AName, AValue: string);
var
  Pairs: TArray<TStylePair>;
  Key: string;
  N: Integer;
  Found: Boolean;
begin
  if FElement = nil then
    Exit;
  Key := LowerCase(Trim(AName));
  if Key = '' then
    Exit;
  Pairs := ParseStyleAttr(GetCssText);
  Found := False;
  for N := 0 to High(Pairs) do
    if Pairs[N].Name = Key then
    begin
      Pairs[N].Value := Trim(AValue);
      Found := True;
      Break;
    end;
  if not Found then
  begin
    SetLength(Pairs, Length(Pairs) + 1);
    Pairs[High(Pairs)].Name := Key;
    Pairs[High(Pairs)].Value := Trim(AValue);
  end;
  FElement.SetAttribute('style', SerializeStyle(Pairs));
end;

procedure TGpCSSStyleDeclaration.RemoveProperty(const AName: string);
var
  Pairs, Out_: TArray<TStylePair>;
  P: TStylePair;
  Key: string;
begin
  if FElement = nil then
    Exit;
  Key := LowerCase(Trim(AName));
  Pairs := ParseStyleAttr(GetCssText);
  Out_ := nil;
  for P in Pairs do
    if P.Name <> Key then
    begin
      SetLength(Out_, Length(Out_) + 1);
      Out_[High(Out_)] := P;
    end;
  if Length(Out_) = 0 then
    FElement.RemoveAttribute('style')
  else
    FElement.SetAttribute('style', SerializeStyle(Out_));
end;

function TGpElement.GetId: string;
begin
  Result := GetAttributeOrDefault('id', '');
end;

function TGpElement.GetClassName: string;
begin
  Result := GetAttributeOrDefault('class', '');
end;

function TGpElement.GetAttributes: TArray<TGpAttr>;
begin
  Result := FAttributes;
end;

function TGpElement.AttributesNamedMap: TGpNamedNodeMap;
begin
  Result := TGpNamedNodeMap.Create(FAttributes);
end;

constructor TGpNamedNodeMap.Create(const AItems: TArray<TGpAttr>);
begin
  inherited Create;
  FItems := Copy(AItems);
end;

function TGpNamedNodeMap.Length: Integer;
begin
  Result := System.Length(FItems);
end;

function TGpNamedNodeMap.Item(Index: Integer): TGpAttr;
begin
  Result := FItems[Index];
end;

function TGpNamedNodeMap.GetNamedItem(const AName: string; out AValue: TGpAttr): Boolean;
begin
  AValue.Name := '';
  AValue.Value := '';
  AValue.HasValue := False;
  for var A in FItems do
    if SameText(A.Name, AName) then
    begin
      AValue := A;
      Exit(True);
    end;
  Result := False;
end;

function TGpNamedNodeMap.Contains(const AName: string): Boolean;
var
  D: TGpAttr;
begin
  Result := GetNamedItem(AName, D);
end;

function TGpElement.HasAttribute(const AName: string): Boolean;
var
  Dummy: string;
begin
  Result := GetAttribute(AName, Dummy);
end;

function TGpElement.GetAttribute(const AName: string; out AValue: string): Boolean;
begin
  AValue := '';
  for var A in FAttributes do
    if SameText(A.Name, AName) then
    begin
      AValue := A.Value;
      Exit(True);
    end;
  Result := False;
end;

function TGpElement.GetAttributeOrDefault(const AName, ADefault: string): string;
begin
  if not GetAttribute(AName, Result) then
    Result := ADefault;
end;

procedure TGpElement.SetAttribute(const AName, AValue: string);
var
  OldValue: string;
  HasOld: Boolean;
begin
  OldValue := '';
  HasOld := False;
  for var I := 0 to Length(FAttributes) - 1 do
    if SameText(FAttributes[I].Name, AName) then
    begin
      OldValue := FAttributes[I].Value;
      HasOld := True;
      FAttributes[I].Value := AValue;
      FAttributes[I].HasValue := True;
      EmitAttribute(Self, FAttributes[I].Name, OldValue, HasOld);
      Exit;
    end;
  SetLength(FAttributes, Length(FAttributes) + 1);
  FAttributes[High(FAttributes)].Name := LowerCase(AName);
  FAttributes[High(FAttributes)].Value := AValue;
  FAttributes[High(FAttributes)].HasValue := True;
  EmitAttribute(Self, FAttributes[High(FAttributes)].Name, '', HasOld);
end;

procedure TGpElement.RemoveAttribute(const AName: string);
var
  I, K: Integer;
  OldValue, OldName: string;
begin
  for I := 0 to Length(FAttributes) - 1 do
    if SameText(FAttributes[I].Name, AName) then
    begin
      OldValue := FAttributes[I].Value;
      OldName := FAttributes[I].Name;
      for K := I to Length(FAttributes) - 2 do
        FAttributes[K] := FAttributes[K + 1];
      SetLength(FAttributes, Length(FAttributes) - 1);
      EmitAttribute(Self, OldName, OldValue, True);
      Exit;
    end;
end;

function TGpElement.ClassList: TArray<string>;
var
  Parts: TArray<string>;
begin
  Parts := ClassName.Split([' ', #9, #10, #13]);
  Result := nil;
  for var P in Parts do
    if P <> '' then
    begin
      SetLength(Result, Length(Result) + 1);
      Result[High(Result)] := P;
    end;
end;

function TGpElement.HasClass(const AClassName: string): Boolean;
begin
  for var C in ClassList do
    if C = AClassName then
      Exit(True);
  Result := False;
end;

procedure TGpElement.AddClass(const AClassName: string);
var
  Cls: TArray<string>;
begin
  if AClassName = '' then
    Exit;
  if HasClass(AClassName) then
    Exit; // no change -> no mutation
  Cls := ClassList;
  SetLength(Cls, Length(Cls) + 1);
  Cls[High(Cls)] := AClassName;
  SetAttribute('class', string.Join(' ', Cls));
end;

procedure TGpElement.RemoveClass(const AClassName: string);
var
  Cls, Out_: TArray<string>;
begin
  if not HasClass(AClassName) then
    Exit; // no change -> no mutation
  Cls := ClassList;
  Out_ := nil;
  for var C in Cls do
    if C <> AClassName then
    begin
      SetLength(Out_, Length(Out_) + 1);
      Out_[High(Out_)] := C;
    end;
  if Length(Out_) = 0 then
    RemoveAttribute('class')
  else
    SetAttribute('class', string.Join(' ', Out_));
end;

function TGpElement.ToggleClass(const AClassName: string): Boolean;
begin
  if HasClass(AClassName) then
  begin
    RemoveClass(AClassName);
    Result := False;
  end
  else
  begin
    AddClass(AClassName);
    Result := HasClass(AClassName);
  end;
end;

function TGpElement.ReplaceClass(const AOld, ANew: string): Boolean;
var
  Cls: TArray<string>;
begin
  Result := False;
  if not HasClass(AOld) then
    Exit;
  Cls := ClassList;
  for var I := 0 to High(Cls) do
    if Cls[I] = AOld then
      Cls[I] := ANew;
  // drop duplicates introduced by replacement, keep first occurrence
  var Out_: TArray<string> := nil;
  for var C in Cls do
  begin
    var Dup := False;
    for var J := 0 to High(Out_) do
      if Out_[J] = C then
      begin
        Dup := True;
        Break;
      end;
    if not Dup then
    begin
      SetLength(Out_, Length(Out_) + 1);
      Out_[High(Out_)] := C;
    end;
  end;
  SetAttribute('class', string.Join(' ', Out_));
  Result := True;
end;

function TGpElement.Matches(const ASelector: string): Boolean;
begin
  Result := ElementMatches(Self, ASelector);
end;

function TGpElement.QuerySelector(const ASelector: string): TGpElement;
begin
  Result := nil;
  for var C in FChildren do
  begin
    if C.Kind = gpNodeElement then
    begin
      if TGpElement(C).Matches(ASelector) then
        Exit(TGpElement(C));
      Result := TGpElement(C).QuerySelector(ASelector);
      if Result <> nil then
        Exit;
    end;
  end;
end;

function TGpElement.QuerySelectorAll(const ASelector: string): TGpElementList;
begin
  Result := nil;
  for var C in FChildren do
    CollectMatches(C, ASelector, Result);
end;

function TGpElement.GetElementsByTagName(const ATagName: string): TGpElementList;
begin
  Result := nil;
  for var C in FChildren do
    CollectByTag(C, ATagName, Result);
end;

function TGpElement.GetElementsByClassName(const AClassName: string): TGpElementList;
begin
  Result := nil;
  for var C in FChildren do
    CollectByClass(C, AClassName, Result);
end;

constructor TGpDocument.Create;
begin
  inherited Create(gpNodeDocument);
  FDocumentElement := nil;
  FTitle := '';
end;

class function TGpDocument.Parse(const AHtml: string): TGpDocument;
begin
  Result := FromHtml(AHtml);
end;

class function TGpDocument.FromHtml(const AHtml: string): TGpDocument;
begin
  Result := FromNode(TGpHtmlTreeBuilder.Build(AHtml));
end;

class function TGpDocument.FromNode(const ANode: TGpHtmlNode): TGpDocument;
var
  Doc: TGpDocument;
  TitleEl: TGpElement;

  function Convert(N: TGpHtmlNode): TGpNode;
  begin
    case N.Kind of
      gpHtmlDocument:
        Result := Doc;
      gpHtmlElement:
        begin
          if SameText(N.Name, 'template') then
            Result := TGpTemplateElement.Create
          else
            Result := TGpElement.Create(N.Name);
          for var A in N.Attributes do
          begin
            SetLength(Result.FAttributes, Length(Result.FAttributes) + 1);
            Result.FAttributes[High(Result.FAttributes)].Name := LowerCase(A.Name);
            Result.FAttributes[High(Result.FAttributes)].Value := A.Value;
            Result.FAttributes[High(Result.FAttributes)].HasValue := A.HasValue;
          end;
        end;
      gpHtmlText:
        Result := TGpText.Create(N.Data);
      gpHtmlComment:
        Result := TGpComment.Create(N.Data);
      gpHtmlDoctype:
        Result := TGpDocumentType.Create(N.Name, N.Data);
      gpHtmlCData:
        Result := TGpCData.Create(N.Data);
      gpHtmlDocumentFragment:
        Result := TGpDocumentFragment.Create;
    else
      Result := TGpNode.Create(gpNodeElement, N.Name, N.Data);
    end;
    for var C in N.Children do
      if N.Kind = gpHtmlDocument then
        Doc.AppendChild(Convert(C))
      else if Result is TGpTemplateElement then
        TGpTemplateElement(Result).FContent.AppendChild(Convert(C))
      else
        Result.AppendChild(Convert(C));
  end;

begin
  Doc := TGpDocument.Create;
  if ANode <> nil then
  begin
    if ANode.Kind = gpHtmlDocument then
      Convert(ANode)
    else
      Doc.AppendChild(Convert(ANode));
  end;
  Doc.FDocumentElement := TGpDom.QuerySelector(Doc, 'html');
  TitleEl := TGpDom.QuerySelector(Doc, 'title');
  if TitleEl <> nil then
    Doc.FTitle := TitleEl.TextContent;
  if (ANode <> nil) and (ANode.Kind = gpHtmlDocument) then
    ANode.Free;
  Result := Doc;
end;

function TGpDocument.GetElementById(const AId: string): TGpElement;
begin
  Result := FindById(Self, AId);
end;

function TGpDocument.QuerySelector(const ASelector: string): TGpElement;
begin
  Result := TGpDom.QuerySelector(Self, ASelector);
end;

function TGpDocument.QuerySelectorAll(const ASelector: string): TGpElementList;
begin
  Result := TGpDom.QuerySelectorAll(Self, ASelector);
end;

function TGpDocument.GetElementsByTagName(const ATagName: string): TGpElementList;
begin
  Result := nil;
  CollectByTag(Self, ATagName, Result);
end;

function TGpDocument.GetElementsByClassName(const AClassName: string): TGpElementList;
begin
  Result := nil;
  CollectByClass(Self, AClassName, Result);
end;

function TGpDocument.CreateElement(const ATagName: string): TGpElement;
begin
  Result := TGpElement.Create(ATagName);
end;

function TGpDocument.CreateTextNode(const AData: string): TGpText;
begin
  Result := TGpText.Create(AData);
end;

function TGpDocument.CreateComment(const AData: string): TGpComment;
begin
  Result := TGpComment.Create(AData);
end;

function TGpDocument.CreateCDATASection(const AData: string): TGpCData;
begin
  Result := TGpCData.Create(AData);
end;

function TGpDocument.CreateDocumentFragment: TGpDocumentFragment;
begin
  Result := TGpDocumentFragment.Create;
end;

class function TGpDom.Parse(const AHtml: string): TGpDocument;
begin
  Result := TGpDocument.Parse(AHtml);
end;

class function TGpDom.Matches(const AElement: TGpElement; const ASelector: string): Boolean;
begin
  Result := ElementMatches(AElement, ASelector);
end;

class function TGpDom.QuerySelector(const ARoot: TGpNode; const ASelector: string): TGpElement;
begin
  Result := nil;
  if ARoot = nil then
    Exit;
  if (ARoot.Kind = gpNodeElement) and ElementMatches(TGpElement(ARoot), ASelector) then
    Exit(TGpElement(ARoot));
  for var C in ARoot.Children do
  begin
    Result := QuerySelector(C, ASelector);
    if Result <> nil then
      Exit;
  end;
end;

class function TGpDom.QuerySelectorAll(const ARoot: TGpNode; const ASelector: string): TGpElementList;
begin
  Result := nil;
  CollectMatches(ARoot, ASelector, Result);
end;

end.

