{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

unit Gp.Layout;

// Gp.Layout - staged styled-tree + block/flex/grid/multi-column layout
// (Delphi-native; no Gecko). Phase 5 MVP: px geometry for block flow
// (37) plus flex (35.a), grid (35.b), multi-column (35.e) and staged
// sibling-anchor absolute positioning (35.d); no inline/text layout
// yet (38). See docs/PROGRESS for the staged limits of each pass.

{$ALIGN 8}
{$MINENUMSIZE 4}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

interface

uses
  System.SysUtils, System.Classes, System.Math, System.SyncObjs, Gp.Types, Gp.Collections, Gp.Dom, Gp.Css, Gp.Style;

type
  TGpStyledTree = class(TGpTree)
  private
    FElement: TGpElement;
    FStyle: TGpComputedStyle;
    FText: string; // text-node data when IsText (36.a)
    FIsText: Boolean;
    // retained for generated-content boxes (36.b): sheets + media context
    FSheets: TArray<TGpCssStyleSheet>;
    FMediaContext: TGpMediaContext;
    function GetSiblingIndex: Integer;
    function GetParentStyled: TGpStyledTree;
  public
    class function Build(const AElement: TGpElement; const ASheets: TArray<TGpCssStyleSheet>;
      const AMediaContext: TGpMediaContext): TGpStyledTree; static;
    class function BuildDefault(const AElement: TGpElement; const ASheets: TArray<TGpCssStyleSheet>): TGpStyledTree; static;
    property Element: TGpElement read FElement;
    property Style: TGpComputedStyle read FStyle;
    // True for text/CDATA styled nodes (Element is nil, Text is the data,
    // Style is the parent element's computed style); comments and other
    // non-element nodes never enter the styled tree.
    property IsText: Boolean read FIsText;
    property Text: string read FText;
    // styled-tree navigation for generated-content numbering (36.b)
    property SiblingIndex: Integer read GetSiblingIndex;
    property ParentStyled: TGpStyledTree read GetParentStyled;
    function ChildCount: Integer; inline;
    function Child(Index: Integer): TGpStyledTree; inline;
  end;

  TGpBoxKind = (gpBoxBlock, gpBoxInline, gpBoxAnonymousBlock, gpBoxAnonymousInline, gpBoxNone,
    gpBoxFlex, gpBoxGrid, // 35.a/35.b
    // 36.b additions (appended to keep existing ordinals stable)
    gpBoxInlineText,     // text/CDATA run (geometry is 37.b/38)
    gpBoxReplaced,       // img/input/video/... (geometry is 37.c)
    gpBoxListItem,       // display:list-item (+ gpBoxMarker child)
    gpBoxMarker,         // ::marker-equivalent generated box (staged inside the list item)
    gpBoxTableWrapper,   // display:table|inline-table (staged: stacks like block, 37.h)
    gpBoxTable,          // display:table inner table box (staged mapping, 37.h)
    gpBoxTableRowGroup,  // table-row-group/header/footer
    gpBoxTableRow,       // table-row
    gpBoxTableCell,      // table-cell (also table-caption containment target)
    gpBoxTableColumnGroup, // table-column-group
    gpBoxTableColumn,    // table-column
    gpBoxFloat,          // floated box (geometry is 37.e; stacks in flow staged)
    gpBoxAbsolute,       // position:absolute (geometry staged via 35.d anchor pass / 37.f)
    gpBoxFixed,          // position:fixed (geometry staged like absolute)
    gpBoxRoot,           // root box via TGpBox.BuildRootFrom (flex/grid/table roots keep their kind)
    gpBoxLine);          // line box (37.b): produced as rects on the containing box, see TGpBox.LineRects

  TGpLayoutRect = TGpRectF;   // PLAN 14.a: replaced by TGpRectF

  TGpBox = class(TGpTree)
  private
    FKind: TGpBoxKind;
    FElement: TGpElement;
    FStyle: TGpComputedStyle;
    FRect: TGpLayoutRect;
    FText: string; // text for inline-text/marker/generated-content boxes, '' otherwise
    FLineRects: TArray<TGpLayoutRect>; // 37.b: line boxes of this box's inline formatting contexts
    class function SplitInlineBox(const ABox: TGpBox; const APool: TGpPool<TGpBox>): TArray<TGpBox>; static;
    class procedure ApplyFixupTo(const ABox: TGpBox; const APool: TGpPool<TGpBox>); static;
    class function BuildBoxInternal(const ATree: TGpStyledTree; const APool: TGpPool<TGpBox>): TGpBox; static;
    class function MakePseudoBox(const ATree: TGpStyledTree; const APseudo: string; const APool: TGpPool<TGpBox>): TGpBox; static;
    class function MakeMarkerBox(const ATree: TGpStyledTree; const APool: TGpPool<TGpBox>): TGpBox; static;
    class function AcquireBox(const APool: TGpPool<TGpBox>): TGpBox; static;
    class procedure ReleaseBox(const APool: TGpPool<TGpBox>; const ABox: TGpBox); static;
    class procedure ResetBox(const ABox: TGpBox); static;
  public
    // Builds the box tree (36.a fix-up + 36.b kinds/generated content).
    class function BuildFrom(const ATree: TGpStyledTree): TGpBox; static;
    // As BuildFrom, but a block/inline root is retagged gpBoxRoot.
    class function BuildRootFrom(const ATree: TGpStyledTree): TGpBox; static;
    // 36.c pooled allocation: like BuildFrom but every box is Acquired
    // from APool; the caller returns the tree with ReleaseToPool instead
    // of Free (the pool may be reused for the next build; freeing the
    // pool destroys pooled boxes). APool = nil behaves as BuildFrom.
    class function BuildFromPooled(const ATree: TGpStyledTree; const APool: TGpPool<TGpBox>): TGpBox; static;
    // Detaches and resets every box in the tree back to APool (post-order).
    class procedure ReleaseToPool(const ABox: TGpBox; const APool: TGpPool<TGpBox>); static;
    property Kind: TGpBoxKind read FKind;
    property Element: TGpElement read FElement;
    property Style: TGpComputedStyle read FStyle;
    property Rect: TGpLayoutRect read FRect;
    property Text: string read FText;
    // Line boxes generated by the most recent layout of this box's
    // inline-level children (37.b staged: rects, rebuilt every pass).
    function LineCount: Integer; inline;
    function LineRect(Index: Integer): TGpLayoutRect; inline;
    function ChildCount: Integer; inline;
    function Child(Index: Integer): TGpBox; inline;
  end;

  // staged normal-flow block layout (px); no inline/float/position/scroll
  TGpLayout = record
  public
    class function LayoutBlock(var ABox: TGpBox; const AContainingWidth, AX, AY: Double): TGpLayoutRect; static;
    // Shared UA-origin stylesheet (32.a): TGpCss.UAStyleSheet (resources/ua.css
    // embedded as RCDATA), unit-owned singleton — callers must not Free it.
    class function UAStyleSheet: TGpCssStyleSheet; static;
    // sheets with the shared UA sheet prepended (UA entry is not caller-owned;
    // prepend is only for readability now — origin sorting decides)
    class function WithUA(const ASheets: TArray<TGpCssStyleSheet>): TArray<TGpCssStyleSheet>; static;
  end;

implementation

function DefaultMediaCtx: TGpMediaContext; inline;
begin
  Result := TGpCss.DefaultMediaContext;
end;

class function TGpStyledTree.Build(const AElement: TGpElement; const ASheets: TArray<TGpCssStyleSheet>;
  const AMediaContext: TGpMediaContext): TGpStyledTree;
var
  N: TGpNode;
  I: Integer;
  ChildTree: TGpStyledTree;
begin
  Result := TGpStyledTree.Create;
  Result.FElement := AElement;
  Result.FSheets := ASheets;
  Result.FMediaContext := AMediaContext;
  if AElement = nil then
  begin
    Result.FStyle := TGpComputedStyle.Create(nil);
    Exit;
  end;
  Result.FStyle := TGpStyle.ComputedStyleCtx(AElement, ASheets, AMediaContext);
  for I := 0 to AElement.ChildCount - 1 do
  begin
    N := AElement.Child[I];
    if N.Kind = gpNodeElement then
    begin
      ChildTree := TGpStyledTree.Build(TGpElement(N), ASheets, AMediaContext);
      Result.BaseAddChild(ChildTree);
    end
    else if (N.Kind = gpNodeText) or (N.Kind = gpNodeCData) then
    begin
      // 36.a: text runs enter the styled tree (comments/PI/doctype do not)
      ChildTree := TGpStyledTree.Create;
      ChildTree.FIsText := True;
      ChildTree.FText := TGpText(N).Data;
      ChildTree.FStyle := Result.FStyle;
      ChildTree.FSheets := ASheets;
      ChildTree.FMediaContext := AMediaContext;
      Result.BaseAddChild(ChildTree);
    end;
  end;
end;

class function TGpStyledTree.BuildDefault(const AElement: TGpElement; const ASheets: TArray<TGpCssStyleSheet>): TGpStyledTree;
begin
  Result := TGpStyledTree.Build(AElement, ASheets, DefaultMediaCtx);
end;

function TGpStyledTree.GetSiblingIndex: Integer;
begin
  Result := BaseSiblingIndex;
end;

function TGpStyledTree.GetParentStyled: TGpStyledTree;
begin
  Result := BaseParent as TGpStyledTree;
end;

function TGpStyledTree.ChildCount: Integer;
begin
  Result := BaseChildCount;
end;

function TGpStyledTree.Child(Index: Integer): TGpStyledTree;
begin
  Result := BaseChild(Index) as TGpStyledTree;
end;

function IsReplacedElement(const AElement: TGpElement): Boolean;
var
  Tag: string;
begin
  Result := False;
  if AElement = nil then
    Exit;
  Tag := LowerCase(Trim(AElement.LocalName));
  if Tag = '' then
    Tag := LowerCase(Trim(AElement.TagName));
  Result := (Tag = 'img') or (Tag = 'input') or (Tag = 'video') or (Tag = 'audio') or
    (Tag = 'canvas') or (Tag = 'embed') or (Tag = 'iframe') or (Tag = 'svg') or
    (Tag = 'object') or (Tag = 'select') or (Tag = 'textarea'); // 36.b staged set
end;

function BoxKindForStyle(const AStyle: TGpComputedStyle; const AElement: TGpElement): TGpBoxKind;
// 36.b display mapping. Precedence (staged): none > absolute/fixed >
// float > replaced > display-specific; '' display maps to inline as before.
var
  D, PosV, FloatV: string;
begin
  D := LowerCase(Trim(AStyle.GetPropertyValue('display')));
  if D = 'none' then
    Exit(gpBoxNone);
  PosV := LowerCase(Trim(AStyle.GetPropertyValue('position')));
  if PosV = 'absolute' then
    Exit(gpBoxAbsolute);
  if PosV = 'fixed' then
    Exit(gpBoxFixed);
  FloatV := LowerCase(Trim(AStyle.GetPropertyValue('float')));
  if (FloatV = 'left') or (FloatV = 'right') or (FloatV = 'inline-start') or (FloatV = 'inline-end') then
    Exit(gpBoxFloat);
  if IsReplacedElement(AElement) then
    Exit(gpBoxReplaced);
  if (D = '') or (D = 'inline') or (D = 'run-in') then
    Exit(gpBoxInline);
  if (D = 'flex') or (D = 'inline-flex') then
    Exit(gpBoxFlex);
  if (D = 'grid') or (D = 'inline-grid') then
    Exit(gpBoxGrid);
  if D = 'list-item' then
    Exit(gpBoxListItem);
  if (D = 'table') or (D = 'inline-table') then
    Exit(gpBoxTableWrapper);
  if D = 'table-row' then
    Exit(gpBoxTableRow);
  if (D = 'table-row-group') or (D = 'table-header-group') or (D = 'table-footer-group') then
    Exit(gpBoxTableRowGroup);
  if D = 'table-cell' then
    Exit(gpBoxTableCell);
  if D = 'table-column' then
    Exit(gpBoxTableColumn);
  if D = 'table-column-group' then
    Exit(gpBoxTableColumnGroup);
  Result := gpBoxBlock; // block/inline-block/table-caption/contents/... staged as block
end;

function IsBlockLevelBoxKind(const AKind: TGpBoxKind): Boolean;
begin
  Result := (AKind = gpBoxBlock) or (AKind = gpBoxFlex) or (AKind = gpBoxGrid) or
    (AKind = gpBoxListItem) or (AKind = gpBoxTableWrapper) or (AKind = gpBoxTable) or
    (AKind = gpBoxTableRowGroup) or (AKind = gpBoxTableRow) or (AKind = gpBoxTableCell) or
    (AKind = gpBoxAnonymousBlock) or (AKind = gpBoxFloat) or (AKind = gpBoxAbsolute) or
    (AKind = gpBoxFixed) or (AKind = gpBoxRoot);
end;

function IsInlineLevelBoxKind(const AKind: TGpBoxKind): Boolean;
begin
  Result := (AKind = gpBoxInline) or (AKind = gpBoxInlineText) or
    (AKind = gpBoxReplaced) or (AKind = gpBoxAnonymousInline) or (AKind = gpBoxMarker);
end;

function IsWhitespaceOnlyText(const S: string): Boolean;
var
  I: Integer;
begin
  Result := True;
  for I := 1 to Length(S) do
    if not CharInSet(S[I], [' ', #9, #10, #12, #13]) then
      Exit(False);
end;

class procedure TGpBox.ResetBox(const ABox: TGpBox);
begin
  if ABox = nil then
    Exit;
  ABox.FKind := gpBoxNone;
  ABox.FElement := nil;
  ABox.FStyle := TGpComputedStyle.Create(nil);
  ABox.FRect := Default(TGpLayoutRect);
  ABox.FText := '';
  ABox.FLineRects := nil;
end;

function TGpBox.LineCount: Integer;
begin
  Result := Length(FLineRects);
end;

function TGpBox.LineRect(Index: Integer): TGpLayoutRect;
begin
  Result := FLineRects[Index];
end;

class function TGpBox.AcquireBox(const APool: TGpPool<TGpBox>): TGpBox;
begin
  if APool = nil then
    Result := TGpBox.Create
  else
  begin
    Result := APool.Acquire;
    ResetBox(Result); // pooled boxes arrive reset; defensive for fresh ones too
  end;
end;

class procedure TGpBox.ReleaseBox(const APool: TGpPool<TGpBox>; const ABox: TGpBox);
begin
  if ABox = nil then
    Exit;
  if APool = nil then
    ABox.Free
  else
  begin
    ResetBox(ABox);
    APool.Release(ABox);
  end;
end;

class function TGpBox.SplitInlineBox(const ABox: TGpBox; const APool: TGpPool<TGpBox>): TArray<TGpBox>;
// 36.a split: an inline box containing block-level children is split
// around each block (CSS2.1 9.2.1.1, staged): inline fragments become
// clones of ABox (same element/style) holding the inline runs.
var
  MyChildren, Seq, Grouped, Run: TArray<TGpBox>;
  I, J: Integer;
  HadBlock: Boolean;
  Parts: TArray<TGpBox>;
  Clone: TGpBox;

  procedure FlushRunToClone;
  var
    RI: Integer;
  begin
    if Length(Run) = 0 then
      Exit;
    Clone := AcquireBox(APool);
    Clone.FKind := ABox.FKind;
    Clone.FElement := ABox.FElement;
    Clone.FStyle := ABox.FStyle;
    Clone.FText := ABox.FText;
    for RI := 0 to High(Run) do
      Clone.BaseAddChild(Run[RI]);
    Run := nil;
    SetLength(Grouped, Length(Grouped) + 1);
    Grouped[High(Grouped)] := Clone;
  end;

begin
  Result := nil;
  MyChildren := nil;
  while ABox.ChildCount > 0 do
  begin
    var C := ABox.Child(0);
    ABox.BaseRemoveChild(C);
    SetLength(MyChildren, Length(MyChildren) + 1);
    MyChildren[High(MyChildren)] := C;
  end;
  Seq := nil;
  HadBlock := False;
  for I := 0 to High(MyChildren) do
  begin
    if IsInlineLevelBoxKind(MyChildren[I].Kind) then
      Parts := SplitInlineBox(MyChildren[I], APool)
    else
    begin
      SetLength(Parts, 1);
      Parts[0] := MyChildren[I];
    end;
    for J := 0 to High(Parts) do
    begin
      if IsBlockLevelBoxKind(Parts[J].Kind) then
        HadBlock := True;
      SetLength(Seq, Length(Seq) + 1);
      Seq[High(Seq)] := Parts[J];
    end;
  end;
  if not HadBlock then
  begin
    for I := 0 to High(Seq) do
      ABox.BaseAddChild(Seq[I]);
    SetLength(Result, 1);
    Result[0] := ABox;
    Exit;
  end;
  Grouped := nil;
  Run := nil;
  for I := 0 to High(Seq) do
  begin
    if IsBlockLevelBoxKind(Seq[I].Kind) then
    begin
      FlushRunToClone;
      SetLength(Grouped, Length(Grouped) + 1);
      Grouped[High(Grouped)] := Seq[I];
    end
    else
    begin
      SetLength(Run, Length(Run) + 1);
      Run[High(Run)] := Seq[I];
    end;
  end;
  FlushRunToClone;
  ReleaseBox(APool, ABox); // original is now an empty shell
  Result := Grouped;
end;

class procedure TGpBox.ApplyFixupTo(const ABox: TGpBox; const APool: TGpPool<TGpBox>);
// 36.a fix-up for block containers: (1) split inline boxes around
// block-level children, (2) wrap maximal inline runs in anonymous
// block boxes when the container also has block-level children,
// dropping whitespace-only text at run edges (and whitespace-only runs
// between blocks). Pure-inline containers (inline formatting contexts)
// keep their children as-is; flex/grid/table containers are not wrapped.
var
  Raw, Stage1, Stage2, Run: TArray<TGpBox>;
  I, J: Integer;
  HasBlock: Boolean;
  Parts: TArray<TGpBox>;
  Anon: TGpBox;

  procedure DetachAll(const AB: TGpBox; var AOut: TArray<TGpBox>);
  begin
    AOut := nil;
    while AB.ChildCount > 0 do
    begin
      var C := AB.Child(0);
      AB.BaseRemoveChild(C);
      SetLength(AOut, Length(AOut) + 1);
      AOut[High(AOut)] := C;
    end;
  end;

  function IsWsText(const AB: TGpBox): Boolean;
  begin
    Result := (AB.Kind = gpBoxInlineText) and IsWhitespaceOnlyText(AB.FText);
  end;

  procedure FlushRunToAnon;
  var
    RI, LastNonWs: Integer;
    Kept: TArray<TGpBox>;
  begin
    // trim trailing whitespace-only text boxes (released)
    LastNonWs := -1;
    for RI := 0 to High(Run) do
      if not IsWsText(Run[RI]) then
        LastNonWs := RI;
    Kept := nil;
    for RI := 0 to High(Run) do
    begin
      if RI <= LastNonWs then
      begin
        SetLength(Kept, Length(Kept) + 1);
        Kept[High(Kept)] := Run[RI];
      end
      else
        ReleaseBox(APool, Run[RI]);
    end;
    Run := nil;
    if Length(Kept) = 0 then
      Exit;
    Anon := AcquireBox(APool);
    Anon.FKind := gpBoxAnonymousBlock;
    Anon.FElement := nil;
    Anon.FStyle := ABox.FStyle;
    for RI := 0 to High(Kept) do
      Anon.BaseAddChild(Kept[RI]);
    SetLength(Stage2, Length(Stage2) + 1);
    Stage2[High(Stage2)] := Anon;
  end;

begin
  if (ABox.Kind <> gpBoxBlock) and (ABox.Kind <> gpBoxListItem) and
    (ABox.Kind <> gpBoxTableCell) and (ABox.Kind <> gpBoxRoot) and
    (ABox.Kind <> gpBoxAnonymousBlock) then
    Exit;
  DetachAll(ABox, Raw);
  // (1) split
  Stage1 := nil;
  for I := 0 to High(Raw) do
  begin
    if IsInlineLevelBoxKind(Raw[I].Kind) then
    begin
      Parts := SplitInlineBox(Raw[I], APool);
      for J := 0 to High(Parts) do
      begin
        SetLength(Stage1, Length(Stage1) + 1);
        Stage1[High(Stage1)] := Parts[J];
      end;
    end
    else
    begin
      SetLength(Stage1, Length(Stage1) + 1);
      Stage1[High(Stage1)] := Raw[I];
    end;
  end;
  HasBlock := False;
  for I := 0 to High(Stage1) do
    if IsBlockLevelBoxKind(Stage1[I].Kind) then
      HasBlock := True;
  if not HasBlock then
  begin
    for I := 0 to High(Stage1) do
      ABox.BaseAddChild(Stage1[I]);
    Exit;
  end;
  // (2) wrap inline runs
  Stage2 := nil;
  Run := nil;
  for I := 0 to High(Stage1) do
  begin
    if IsBlockLevelBoxKind(Stage1[I].Kind) then
    begin
      FlushRunToAnon;
      SetLength(Stage2, Length(Stage2) + 1);
      Stage2[High(Stage2)] := Stage1[I];
    end
    else if IsWsText(Stage1[I]) and (Length(Run) = 0) then
      ReleaseBox(APool, Stage1[I]) // leading whitespace between blocks: dropped
    else
    begin
      SetLength(Run, Length(Run) + 1);
      Run[High(Run)] := Stage1[I];
    end;
  end;
  FlushRunToAnon;
  for I := 0 to High(Stage2) do
    ABox.BaseAddChild(Stage2[I]);
end;

function PseudoContentHasString(const AValue: string; const AElement: TGpElement; out AText: string): Boolean;
// 36.b generated-content text (staged): quoted strings and attr() only;
// counter()/url()/quote keywords contribute nothing.
var
  S: string;
  I: Integer;
  Ch: Char;
  HasString: Boolean;
begin
  AText := '';
  HasString := False;
  S := AValue;
  var HasAttr := False;
  I := 1;
  while I <= Length(S) do
  begin
    Ch := S[I];
    if (Ch = '"') or (Ch = '''') then
    begin
      var Quote := Ch;
      HasString := True;
      Inc(I);
      while (I <= Length(S)) and (S[I] <> Quote) do
      begin
        if S[I] = '\' then
        begin
          Inc(I);
          if I <= Length(S) then
          begin
            AText := AText + S[I];
            Inc(I);
          end;
        end
        else
        begin
          AText := AText + S[I];
          Inc(I);
        end;
      end;
      Inc(I); // closing quote (if any)
    end
    else if (Copy(LowerCase(S), I, 5) = 'attr(') then
    begin
      var CloseP := Pos(')', Copy(S, I, MaxInt));
      if CloseP = 0 then
        Break;
      var AttrName := Trim(Copy(S, I + 5, CloseP - 6));
      var AttrVal: string;
      HasAttr := True;
      if (AElement <> nil) and AElement.GetAttribute(AttrName, AttrVal) then
        AText := AText + AttrVal;
      I := I + CloseP;
    end
    else
      Inc(I);
  end;
  Result := HasString or HasAttr;
end;

class function TGpBox.MakePseudoBox(const ATree: TGpStyledTree; const APseudo: string; const APool: TGpPool<TGpBox>): TGpBox;
// 36.b: ::before/::after generated box from the pseudo-element computed
// style (31.b); nil when content is normal/none/empty of strings.
var
  PseudoStyle: TGpComputedStyle;
  ContentVal, Text: string;
  B: TGpBox;
begin
  Result := nil;
  if (ATree.Element = nil) or IsReplacedElement(ATree.Element) then
    Exit;
  PseudoStyle := TGpStyle.ComputedStyleForPseudoCtx(ATree.Element, ATree.FSheets, ATree.FMediaContext, APseudo);
  ContentVal := Trim(PseudoStyle.GetPropertyValue('content'));
  if (ContentVal = '') or SameText(ContentVal, 'normal') or SameText(ContentVal, 'none') then
    Exit;
  if not PseudoContentHasString(ContentVal, ATree.Element, Text) then
    Exit; // counter()/url()-only content staged out
  B := AcquireBox(APool);
  B.FKind := BoxKindForStyle(PseudoStyle, ATree.Element);
  if B.FKind = gpBoxNone then
  begin
    ReleaseBox(APool, B);
    Exit;
  end;
  B.FElement := ATree.Element;
  B.FStyle := PseudoStyle;
  B.FText := Text;
  Result := B;
end;

function ElemTagLower(const AElement: TGpElement): string;
begin
  Result := '';
  if AElement = nil then
    Exit;
  Result := LowerCase(Trim(AElement.LocalName));
  if Result = '' then
    Result := LowerCase(Trim(AElement.TagName));
end;

function FormatRoman(const AValue: Integer): string;
var
  V: Integer;
  Table: array[0..12] of Integer;
  Syms: array[0..12] of string;
  I: Integer;
begin
  Result := '';
  V := AValue;
  if (V < 1) or (V > 3999) then
    Exit(IntToStr(V));
  Table[0] := 1000; Syms[0] := 'M';
  Table[1] := 900; Syms[1] := 'CM';
  Table[2] := 500; Syms[2] := 'D';
  Table[3] := 400; Syms[3] := 'CD';
  Table[4] := 100; Syms[4] := 'C';
  Table[5] := 90; Syms[5] := 'XC';
  Table[6] := 50; Syms[6] := 'L';
  Table[7] := 40; Syms[7] := 'XL';
  Table[8] := 10; Syms[8] := 'X';
  Table[9] := 9; Syms[9] := 'IX';
  Table[10] := 5; Syms[10] := 'V';
  Table[11] := 4; Syms[11] := 'IV';
  Table[12] := 1; Syms[12] := 'I';
  for I := 0 to 12 do
    while V >= Table[I] do
    begin
      Result := Result + Syms[I];
      V := V - Table[I];
    end;
end;

function FormatAlpha(const AValue: Integer): string;
var
  V: Integer;
begin
  Result := '';
  V := AValue;
  if V <= 0 then
    Exit(IntToStr(V));
  while V > 0 do
  begin
    Dec(V);
    Result := Char(Ord('a') + (V mod 26)) + Result;
    V := V div 26;
  end;
end;

function FormatListMarker(const AType: string; const AValue: Integer): string;
var
  Digits: string;
begin
  if AType = 'decimal-leading-zero' then
  begin
    Digits := IntToStr(Abs(AValue));
    while Length(Digits) < 2 do
      Digits := '0' + Digits;
    if AValue < 0 then
      Result := '-' + Digits
    else
      Result := Digits;
  end
  else if AType = 'lower-roman' then
    Result := LowerCase(FormatRoman(AValue))
  else if AType = 'upper-roman' then
    Result := FormatRoman(AValue)
  else if (AType = 'lower-alpha') or (AType = 'lower-latin') then
    Result := FormatAlpha(AValue)
  else if (AType = 'upper-alpha') or (AType = 'upper-latin') then
    Result := UpperCase(FormatAlpha(AValue))
  else
    Result := IntToStr(AValue); // decimal and staged fallback types
end;

function ListCounterValue(const ATree: TGpStyledTree): Integer;
// 37.d staged counter: nearest ol/ul ancestor supplies start/reversed;
// li value attributes reset the counter; step is +1 (or -1 reversed).
var
  Anc: TGpStyledTree;
  ListEl, LiEl: TGpElement;
  IsReversed: Boolean;
  StartVal, Counter, Step, Total, I: Integer;
  AttrVal: string;
  Code: Integer;
  N: Double;
begin
  Result := ATree.SiblingIndex + 1;
  Anc := ATree.ParentStyled;
  ListEl := nil;
  while Anc <> nil do
  begin
    if (Anc.Element <> nil) and ((ElemTagLower(Anc.Element) = 'ol') or (ElemTagLower(Anc.Element) = 'ul')) then
    begin
      ListEl := Anc.Element;
      Break;
    end;
    Anc := Anc.ParentStyled;
  end;
  if (ListEl = nil) or (ATree.ParentStyled = nil) then
    Exit;
  IsReversed := ListEl.GetAttribute('reversed', AttrVal);
  if IsReversed then
    Step := -1
  else
    Step := 1;
  Total := 0;
  for I := 0 to ATree.ParentStyled.ChildCount - 1 do
  begin
    var Sibling := ATree.ParentStyled.Child(I);
    if (Sibling.Element <> nil) and (ElemTagLower(Sibling.Element) = 'li') then
      Inc(Total);
  end;
  StartVal := 1;
  if IsReversed then
    StartVal := Total;
  if ListEl.GetAttribute('start', AttrVal) then
  begin
    Val(Trim(AttrVal), N, Code);
    if Code = 0 then
      StartVal := Trunc(N);
  end;
  Counter := StartVal;
  for I := 0 to ATree.ParentStyled.ChildCount - 1 do
  begin
    var Sibling := ATree.ParentStyled.Child(I);
    if (Sibling.Element = nil) or (ElemTagLower(Sibling.Element) <> 'li') then
      Continue;
    LiEl := Sibling.Element;
    if LiEl.GetAttribute('value', AttrVal) then
    begin
      Val(Trim(AttrVal), N, Code);
      if Code = 0 then
        Counter := Trunc(N);
    end;
    if Sibling = ATree then
      Exit(Counter);
    Counter := Counter + Step;
  end;
end;

class function TGpBox.MakeMarkerBox(const ATree: TGpStyledTree; const APool: TGpPool<TGpBox>): TGpBox;
// 36.b/37.d ::marker: disc/circle/square bullets; numeric types use the
// staged list counter (start/reversed/value) formatted per type.
var
  LST: string;
  B: TGpBox;
begin
  Result := nil;
  LST := LowerCase(Trim(ATree.Style.GetPropertyValue('list-style-type')));
  if (LST = 'none') or (LST = '') then
  begin
    if LST = 'none' then
      Exit;
    LST := 'disc';
  end;
  B := AcquireBox(APool);
  B.FKind := gpBoxMarker;
  B.FElement := ATree.Element;
  B.FStyle := ATree.Style;
  if LST = 'circle' then
    B.FText := Char(9675)
  else if LST = 'square' then
    B.FText := Char(9726)
  else if (LST = 'disc') or (LST = 'bullet') then
    B.FText := Char(8226)
  else
    B.FText := FormatListMarker(LST, ListCounterValue(ATree));
  Result := B;
end;

class function TGpBox.BuildBoxInternal(const ATree: TGpStyledTree; const APool: TGpPool<TGpBox>): TGpBox;
var
  B, ChildBox, GenBox: TGpBox;
  I: Integer;
begin
  B := AcquireBox(APool);
  if ATree.IsText then
  begin
    B.FKind := gpBoxInlineText;
    B.FText := ATree.FText;
    B.FStyle := ATree.FStyle;
    Exit(B);
  end;
  B.FElement := ATree.Element;
  B.FStyle := ATree.Style;
  B.FKind := BoxKindForStyle(ATree.Style, ATree.Element);
  if B.FKind = gpBoxNone then
    Exit(B); // display:none -> caller prunes/releases; no children built
  GenBox := MakePseudoBox(ATree, 'before', APool);
  if GenBox <> nil then
    B.BaseAddChild(GenBox);
  if B.FKind = gpBoxListItem then
  begin
    GenBox := MakeMarkerBox(ATree, APool);
    if GenBox <> nil then
      B.BaseAddChild(GenBox);
  end;
  for I := 0 to ATree.ChildCount - 1 do
  begin
    ChildBox := BuildBoxInternal(ATree.Child(I), APool);
    if ChildBox.FKind = gpBoxNone then
    begin
      ReleaseBox(APool, ChildBox); // prune display:none subtree root
      Continue;
    end;
    B.BaseAddChild(ChildBox);
  end;
  GenBox := MakePseudoBox(ATree, 'after', APool);
  if GenBox <> nil then
    B.BaseAddChild(GenBox);
  ApplyFixupTo(B, APool);
  Result := B;
end;

class function TGpBox.BuildFrom(const ATree: TGpStyledTree): TGpBox;
begin
  Result := BuildBoxInternal(ATree, nil);
end;

class function TGpBox.BuildRootFrom(const ATree: TGpStyledTree): TGpBox;
begin
  Result := BuildBoxInternal(ATree, nil);
  if (Result.FKind = gpBoxBlock) or (Result.FKind = gpBoxInline) then
    Result.FKind := gpBoxRoot; // flex/grid/table roots keep their kind (staged)
end;

class function TGpBox.BuildFromPooled(const ATree: TGpStyledTree; const APool: TGpPool<TGpBox>): TGpBox;
begin
  Result := BuildBoxInternal(ATree, APool);
end;

procedure CollectBoxesPostOrder(const ABox: TGpBox; var AOut: TArray<TGpBox>);
var
  I: Integer;
begin
  for I := 0 to ABox.ChildCount - 1 do
    CollectBoxesPostOrder(ABox.Child(I), AOut);
  SetLength(AOut, Length(AOut) + 1);
  AOut[High(AOut)] := ABox;
end;

class procedure TGpBox.ReleaseToPool(const ABox: TGpBox; const APool: TGpPool<TGpBox>);
var
  All: TArray<TGpBox>;
  I: Integer;
begin
  if ABox = nil then
    Exit;
  if APool = nil then
  begin
    ABox.Free;
    Exit;
  end;
  All := nil;
  CollectBoxesPostOrder(ABox, All);
  for I := 0 to High(All) do
  begin
    if All[I].BaseParent <> nil then
      TGpBox(All[I].BaseParent).BaseRemoveChild(All[I]);
    ResetBox(All[I]);
    APool.Release(All[I]);
  end;
end;

function TGpBox.ChildCount: Integer;
begin
  Result := BaseChildCount;
end;

function TGpBox.Child(Index: Integer): TGpBox;
begin
  Result := BaseChild(Index) as TGpBox;
end;

// TGpLayoutRect = TGpRectF (Gp.Types); constructor inherited from TGpRectF.Create

function AsciiLower(const S: string): string;
var
  I: Integer;
  C: Char;
begin
  Result := S;
  for I := 1 to Length(Result) do
  begin
    C := Result[I];
    if (C >= 'A') and (C <= 'Z') then
      Result[I] := Char(Ord(C) + 32);
  end;
end;

function PxVal(const S: TGpComputedStyle; const Name: string; const Default: Double): Double;
var
  V, L: string;
  N: Double;
  Code: Integer;
begin
  Result := Default;
  if not S.HasProperty(Name) then
    Exit;
  V := Trim(S.GetPropertyValue(Name));
  L := V;
  if (L = '') or (L = 'auto') or (L = 'none') or (L = 'medium') or (L = 'thin') or (L = 'thick') then
    Exit;
  // strip trailing 'px'
  if (Length(L) >= 2) and (Copy(LowerCase(L), Length(L) - 1, 2) = 'px') then
    L := Trim(Copy(L, 1, Length(L) - 2));
  Val(L, N, Code);
  if Code = 0 then
    Result := N;
end;

// width value: px (or bare number) or staged percentage of containing width; 'auto'/empty/none/medium/thin/thick -> Default
function WidthPx(const S: TGpComputedStyle; const Name: string; const Base, Default: Double): Double;
var
  V, NumStr: string;
  N: Double;
  Code: Integer;
begin
  Result := Default;
  V := Trim(S.GetPropertyValue(Name));
  if (V = '') or (V = 'auto') or (V = 'none') or (V = 'medium') or (V = 'thin') or (V = 'thick') then Exit;
  // staged percentage: NN% -> NN% of Base
  if (Length(V) >= 2) and (V[Length(V)] = '%') then
  begin
    NumStr := Trim(Copy(V, 1, Length(V) - 1));
    Val(NumStr, N, Code);
    if Code = 0 then Result := N * Base / 100;
    Exit;
  end;
  // strip trailing 'px'
  if (Length(V) >= 2) and (Copy(AsciiLower(V), Length(V) - 1, 2) = 'px') then V := Trim(Copy(V, 1, Length(V) - 2));
  Val(V, N, Code);
  if Code = 0 then Result := N;
end;

function BorderWidthPx(const S: TGpComputedStyle; const Side: string): Double;
begin
  // border occupies space only when border-<side>-style <> none
  Result := 0;
  if AsciiLower(Trim(S.GetPropertyValue('border-' + Side + '-style'))) = 'none' then
    Exit;
  Result := PxVal(S, 'border-' + Side + '-width', 0);
end;

// ---------- 37.a margin collapsing / 37.e floats / 37.c replaced sizing ----------

function CollapseMargin(const A, B: Double): Double;
begin
  Result := Max(0, Max(A, B)) + Min(0, Min(A, B));
end;

function StyleLowerOf(const AStyle: TGpComputedStyle; const AProp: string): string;
begin
  Result := AsciiLower(Trim(AStyle.GetPropertyValue(AProp)));
end;

function EstablishesBFC(const ABox: TGpBox): Boolean;
var
  Ov: string;
begin
  Ov := StyleLowerOf(ABox.Style, 'overflow');
  if (Ov = 'hidden') or (Ov = 'scroll') or (Ov = 'auto') or (Ov = 'clip') then
    Exit(True);
  Ov := StyleLowerOf(ABox.Style, 'overflow-x');
  if (Ov = 'hidden') or (Ov = 'scroll') or (Ov = 'auto') or (Ov = 'clip') then
    Exit(True);
  Ov := StyleLowerOf(ABox.Style, 'overflow-y');
  if (Ov = 'hidden') or (Ov = 'scroll') or (Ov = 'auto') or (Ov = 'clip') then
    Exit(True);
  if StyleLowerOf(ABox.Style, 'display') = 'flow-root' then
    Exit(True);
  if (ABox.Kind = gpBoxFlex) or (ABox.Kind = gpBoxGrid) or (ABox.Kind = gpBoxTableCell) then
    Exit(True);
  if (StyleLowerOf(ABox.Style, 'float') <> 'none') and (StyleLowerOf(ABox.Style, 'float') <> '') then
    Exit(True);
  if (StyleLowerOf(ABox.Style, 'position') = 'absolute') or (StyleLowerOf(ABox.Style, 'position') = 'fixed') then
    Exit(True);
  Result := False;
end;

function IsFloatedBox(const ABox: TGpBox): Boolean;
var
  F, P: string;
begin
  P := StyleLowerOf(ABox.Style, 'position');
  F := StyleLowerOf(ABox.Style, 'float');
  Result := ((F = 'left') or (F = 'right') or (F = 'inline-start') or (F = 'inline-end')) and
    (P <> 'absolute') and (P <> 'fixed');
end;

function IsAbsPosBox(const ABox: TGpBox): Boolean;
var
  P: string;
begin
  P := StyleLowerOf(ABox.Style, 'position');
  Result := (P = 'absolute') or (P = 'fixed');
end;

function FirstInflowBlockChild(const ABox: TGpBox): TGpBox;
var
  I: Integer;
  C: TGpBox;
begin
  Result := nil;
  for I := 0 to ABox.ChildCount - 1 do
  begin
    C := ABox.Child(I);
    if C.Kind = gpBoxNone then
      Continue;
    if IsInlineLevelBoxKind(C.Kind) then
      Exit(nil); // inline content before the block: no parent/first-child collapse
    if IsFloatedBox(C) or IsAbsPosBox(C) then
      Exit(nil); // staged: float/abs first child blocks the collapse chain
    if IsBlockLevelBoxKind(C.Kind) or (C.Kind = gpBoxReplaced) then
      Exit(C);
  end;
end;

function LastInflowBlockChild(const ABox: TGpBox): TGpBox;
var
  I: Integer;
  C: TGpBox;
begin
  Result := nil;
  for I := ABox.ChildCount - 1 downto 0 do
  begin
    C := ABox.Child(I);
    if C.Kind = gpBoxNone then
      Continue;
    if IsInlineLevelBoxKind(C.Kind) then
      Exit(nil);
    if IsFloatedBox(C) or IsAbsPosBox(C) then
      Exit(nil);
    if IsBlockLevelBoxKind(C.Kind) or (C.Kind = gpBoxReplaced) then
      Exit(C);
  end;
end;

function DeclaredHeightPx(const AStyle: TGpComputedStyle): Double;
begin
  Result := PxVal(AStyle, 'height', -1);
end;

function IsEmptyCollapsibleBox(const ABox: TGpBox): Boolean;
begin
  Result := (ABox.ChildCount = 0) and
    ((ABox.Kind = gpBoxBlock) or (ABox.Kind = gpBoxListItem) or (ABox.Kind = gpBoxAnonymousBlock) or (ABox.Kind = gpBoxRoot)) and
    (PxVal(ABox.Style, 'padding-top', 0) = 0) and (PxVal(ABox.Style, 'padding-bottom', 0) = 0) and
    (BorderWidthPx(ABox.Style, 'top') = 0) and (BorderWidthPx(ABox.Style, 'bottom') = 0) and
    (DeclaredHeightPx(ABox.Style) < 0) and (PxVal(ABox.Style, 'min-height', 0) <= 0) and
    not EstablishesBFC(ABox);
end;

function TopCollapsibleWithFirstChild(const ABox: TGpBox): Boolean;
begin
  Result := ((ABox.Kind = gpBoxBlock) or (ABox.Kind = gpBoxListItem) or
    (ABox.Kind = gpBoxAnonymousBlock) or (ABox.Kind = gpBoxRoot)) and
    (PxVal(ABox.Style, 'padding-top', 0) = 0) and (BorderWidthPx(ABox.Style, 'top') = 0) and
    not EstablishesBFC(ABox);
end;

function BottomCollapsibleWithLastChild(const ABox: TGpBox; const AHeightDefinite: Boolean): Boolean;
begin
  Result := (not AHeightDefinite) and
    ((ABox.Kind = gpBoxBlock) or (ABox.Kind = gpBoxListItem) or
    (ABox.Kind = gpBoxAnonymousBlock) or (ABox.Kind = gpBoxRoot)) and
    (PxVal(ABox.Style, 'padding-bottom', 0) = 0) and (BorderWidthPx(ABox.Style, 'bottom') = 0) and
    not EstablishesBFC(ABox);
end;

function EffectiveMarginTop(const ABox: TGpBox): Double;
var
  MT0, MB0: Double;
  C: TGpBox;
begin
  if ABox.Kind = gpBoxAnonymousBlock then
    Exit(0); // anonymous boxes have no margins of their own (36.a)
  MT0 := PxVal(ABox.Style, 'margin-top', 0);
  MB0 := PxVal(ABox.Style, 'margin-bottom', 0);
  if IsEmptyCollapsibleBox(ABox) then
    Exit(CollapseMargin(MT0, MB0));
  Result := MT0;
  if TopCollapsibleWithFirstChild(ABox) then
  begin
    C := FirstInflowBlockChild(ABox);
    if C <> nil then
      Result := CollapseMargin(MT0, EffectiveMarginTop(C));
  end;
end;

function EffectiveMarginBottom(const ABox: TGpBox; const AHeightDefinite: Boolean): Double;
var
  MT0, MB0: Double;
  C: TGpBox;
begin
  if ABox.Kind = gpBoxAnonymousBlock then
    Exit(0);
  MT0 := PxVal(ABox.Style, 'margin-top', 0);
  MB0 := PxVal(ABox.Style, 'margin-bottom', 0);
  if IsEmptyCollapsibleBox(ABox) then
    Exit(CollapseMargin(MT0, MB0));
  Result := MB0;
  if BottomCollapsibleWithLastChild(ABox, AHeightDefinite) then
  begin
    C := LastInflowBlockChild(ABox);
    if C <> nil then
      Result := CollapseMargin(MB0, EffectiveMarginBottom(C, DeclaredHeightPx(C.Style) >= 0));
  end;
end;

type
  // 37.e staged float bands inside one block container: rectangular
  // bands per side (multiple same-side floats take the max width/bottom
  // instead of side-by-side placement).
  TGpFloatBand = record
    LeftW, RightW: Double;
    LeftBottom, RightBottom: Double; // absolute Y of deepest float bottom per side, -1 = none
  end;

procedure BandWidthsAt(const ABand: TGpFloatBand; const AY: Double; out ALeftW, ARightW: Double);
begin
  ALeftW := 0;
  ARightW := 0;
  if (ABand.LeftBottom >= 0) and (AY < ABand.LeftBottom) then
    ALeftW := ABand.LeftW;
  if (ABand.RightBottom >= 0) and (AY < ABand.RightBottom) then
    ARightW := ABand.RightW;
end;

function DecodeBase64Bytes(const S: string): TBytes;
var
  Acc: Integer;
  NBits, I, V: Integer;
  Ch: Char;
begin
  Result := nil;
  Acc := 0;
  NBits := 0;
  for I := 1 to Length(S) do
  begin
    Ch := S[I];
    if Ch = '=' then
      Break;
    V := -1;
    if (Ch >= 'A') and (Ch <= 'Z') then
      V := Ord(Ch) - Ord('A')
    else if (Ch >= 'a') and (Ch <= 'z') then
      V := Ord(Ch) - Ord('a') + 26
    else if (Ch >= '0') and (Ch <= '9') then
      V := Ord(Ch) - Ord('0') + 52
    else if Ch = '+' then
      V := 62
    else if Ch = '/' then
      V := 63;
    if V < 0 then
      Continue; // whitespace / separators
    Acc := (Acc shl 6) or V;
    Inc(NBits, 6);
    if NBits >= 8 then
    begin
      Dec(NBits, 8);
      SetLength(Result, Length(Result) + 1);
      Result[High(Result)] := Byte((Acc shr NBits) and $FF);
    end;
  end;
end;

function BE16At(const B: TBytes; const AOff: Integer): Integer;
begin
  Result := (Integer(B[AOff]) shl 8) or Integer(B[AOff + 1]);
end;

function BE32At(const B: TBytes; const AOff: Integer): Integer;
begin
  Result := (Integer(B[AOff]) shl 24) or (Integer(B[AOff + 1]) shl 16) or
    (Integer(B[AOff + 2]) shl 8) or Integer(B[AOff + 3]);
end;

function LE16At(const B: TBytes; const AOff: Integer): Integer;
begin
  Result := Integer(B[AOff]) or (Integer(B[AOff + 1]) shl 8);
end;

function LEI32At(const B: TBytes; const AOff: Integer): Integer;
begin
  Result := Integer(B[AOff]) or (Integer(B[AOff + 1]) shl 8) or
    (Integer(B[AOff + 2]) shl 16) or (Integer(B[AOff + 3]) shl 24);
end;

function BytesMatch(const B: TBytes; const AOff: Integer; const AText: string): Boolean;
var
  I: Integer;
begin
  Result := False;
  if AOff + Length(AText) > Length(B) then
    Exit;
  for I := 1 to Length(AText) do
    if B[AOff + I - 1] <> Byte(Ord(AText[I])) then
      Exit;
  Result := True;
end;

function IntrinsicSizeFromBytes(const B: TBytes; out AW, AH: Double): Boolean;
// 37.c staged header parsers: PNG IHDR, GIF logical screen, BMP DIB,
// JPEG SOF, WebP VP8X/VP8L/VP8. No pixel decoding.
var
  I, Marker, SegLen: Integer;
begin
  AW := 0;
  AH := 0;
  Result := False;
  if Length(B) >= 24 then
  begin
    if BytesMatch(B, 0, #137'PNG'#13#10#26#10) and BytesMatch(B, 12, 'IHDR') then
    begin
      AW := BE32At(B, 16);
      AH := BE32At(B, 20);
      Exit((AW > 0) and (AH > 0));
    end;
  end;
  if Length(B) >= 10 then
  begin
    if BytesMatch(B, 0, 'GIF87a') or BytesMatch(B, 0, 'GIF89a') then
    begin
      AW := LE16At(B, 6);
      AH := LE16At(B, 8);
      Exit((AW > 0) and (AH > 0));
    end;
  end;
  if Length(B) >= 26 then
  begin
    if BytesMatch(B, 0, 'BM') and (LEI32At(B, 14) >= 40) then
    begin
      AW := LEI32At(B, 18);
      AH := Abs(LEI32At(B, 22));
      Exit((AW > 0) and (AH > 0));
    end;
  end;
  if Length(B) >= 4 then
  begin
    if BytesMatch(B, 0, 'RIFF') and BytesMatch(B, 8, 'WEBP') then
    begin
      if (Length(B) >= 30) and BytesMatch(B, 12, 'VP8X') then
      begin
        AW := Integer(B[24]) or (Integer(B[25]) shl 8) or (Integer(B[26]) shl 16);
        AH := Integer(B[27]) or (Integer(B[28]) shl 8) or (Integer(B[29]) shl 16);
        AW := AW + 1;
        AH := AH + 1;
        Exit((AW > 0) and (AH > 0));
      end;
      if (Length(B) >= 25) and BytesMatch(B, 12, 'VP8L') and (B[20] = $2F) then
      begin
        var V := LEI32At(B, 21);
        AW := (V and $3FFF) + 1;
        AH := ((V shr 14) and $3FFF) + 1;
        Exit(True);
      end;
      if (Length(B) >= 30) and BytesMatch(B, 12, 'VP8 ') and (B[23] = $9D) and (B[24] = $01) and (B[25] = $2A) then
      begin
        AW := LE16At(B, 26) and $3FFF;
        AH := LE16At(B, 28) and $3FFF;
        Exit((AW > 0) and (AH > 0));
      end;
      Exit(False);
    end;
  end;
  if Length(B) >= 4 then
  begin
    // JPEG: walk segments to a Start-Of-Frame marker
    if (B[0] = $FF) and (B[1] = $D8) then
    begin
      I := 2;
      while I + 9 <= Length(B) do
      begin
        if B[I] <> $FF then
          Break;
        Marker := B[I + 1];
        if (Marker = $D8) or (Marker = $D9) or ((Marker >= $D0) and (Marker <= $D7)) or (Marker = $01) then
        begin
          Inc(I, 2);
          Continue;
        end;
        SegLen := BE16At(B, I + 2);
        if SegLen < 2 then
          Break;
        if (Marker >= $C0) and (Marker <= $CF) and (Marker <> $C4) and (Marker <> $C8) and (Marker <> $CC) then
        begin
          AH := BE16At(B, I + 5);
          AW := BE16At(B, I + 7);
          Exit((AW > 0) and (AH > 0));
        end;
        Inc(I, 2 + SegLen);
      end;
    end;
  end;
end;

function IntrinsicImageSize(const ABox: TGpBox; out AW, AH: Double): Boolean;
// 37.c staged: data: URIs only (local file/network sources are the
// loader's job, 36/37.i+ reftest territory); canvas default 300x150.
var
  Src: string;
  CommaPos: Integer;
  DataPart: string;
  Bytes: TBytes;
  Tag: string;
begin
  AW := 0;
  AH := 0;
  Result := False;
  if ABox.Element = nil then
    Exit;
  Tag := LowerCase(Trim(ABox.Element.LocalName));
  if Tag = '' then
    Tag := LowerCase(Trim(ABox.Element.TagName));
  if Tag = 'canvas' then
  begin
    AW := 300;
    AH := 150;
    Exit(True);
  end;
  if not ABox.Element.GetAttribute('src', Src) then
    Exit;
  if Copy(LowerCase(Trim(Src)), 1, 5) <> 'data:' then
    Exit;
  CommaPos := Pos(',', Src);
  if CommaPos = 0 then
    Exit;
  if Pos(';base64', LowerCase(Copy(Src, 1, CommaPos))) = 0 then
    Exit; // non-base64 data URIs staged out
  DataPart := Copy(Src, CommaPos + 1, MaxInt);
  Bytes := DecodeBase64Bytes(DataPart);
  Result := IntrinsicSizeFromBytes(Bytes, AW, AH);
end;

procedure ReplacedContentSize(const ABox: TGpBox; const AvailW: Double; out AW, AH: Double);
// 37.c: content-box size of a replaced box. CSS width/height win, then
// HTML width/height attributes, then intrinsic size (aspect-preserving
// when only one dimension is known), else 0.
var
  S: TGpComputedStyle;
  El: TGpElement;
  WVal, HVal, AttrVal: string;
  DW, DH, IW, IH: Double;
  Code: Integer;
  N: Double;
begin
  S := ABox.Style;
  El := ABox.Element;
  DW := -1;
  DH := -1;
  WVal := Trim(S.GetPropertyValue('width'));
  if (WVal <> '') and (WVal <> 'auto') then
    DW := WidthPx(S, 'width', AvailW, -1);
  HVal := Trim(S.GetPropertyValue('height'));
  if (HVal <> '') and (HVal <> 'auto') and (HVal[Length(HVal)] <> '%') then
    DH := PxVal(S, 'height', -1); // % heights staged out (37.g)
  if El <> nil then
  begin
    if (DW < 0) and El.GetAttribute('width', AttrVal) then
    begin
      AttrVal := Trim(AttrVal);
      if (Length(AttrVal) >= 2) and (AttrVal[Length(AttrVal)] = '%') then
      begin
        Val(Copy(AttrVal, 1, Length(AttrVal) - 1), N, Code);
        if Code = 0 then
          DW := N * AvailW / 100;
      end
      else
      begin
        Val(AttrVal, N, Code);
        if Code = 0 then
          DW := N;
      end;
    end;
    if (DH < 0) and El.GetAttribute('height', AttrVal) then
    begin
      Val(Trim(AttrVal), N, Code);
      if (Code = 0) and not ((Length(Trim(AttrVal)) > 0) and (Trim(AttrVal)[Length(Trim(AttrVal))] = '%')) then
        DH := N;
    end;
  end;
  IW := 0;
  IH := 0;
  if IntrinsicImageSize(ABox, IW, IH) and (IW > 0) and (IH > 0) then
  begin
    if (DW >= 0) and (DH < 0) then
      DH := DW * IH / IW
    else if (DH >= 0) and (DW < 0) then
      DW := DH * IW / IH
    else if (DW < 0) and (DH < 0) then
    begin
      DW := IW;
      DH := IH;
    end;
  end;
  if DW < 0 then
    DW := 0;
  if DH < 0 then
    DH := 0;
  if AsciiLower(Trim(S.GetPropertyValue('box-sizing'))) = 'border-box' then
  begin
    DW := DW - PxVal(S, 'padding-left', 0) - PxVal(S, 'padding-right', 0) -
      BorderWidthPx(S, 'left') - BorderWidthPx(S, 'right');
    DH := DH - PxVal(S, 'padding-top', 0) - PxVal(S, 'padding-bottom', 0) -
      BorderWidthPx(S, 'top') - BorderWidthPx(S, 'bottom');
  end;
  if DW < 0 then
    DW := 0;
  if DH < 0 then
    DH := 0;
  AW := DW;
  AH := DH;
end;
// ---------- 37.b inline formatting context (staged metrics until 38) ----------

type
  TGpInlineAtom = record
    Src: TGpBox;
    Text: string;
    W, H: Double;
    X, Y: Double; // placement, filled by LayoutInlineRun
    IsSpace: Boolean;
    IsBreak: Boolean;
    VAlign: string;
  end;

function FontSizeOf(const AStyle: TGpComputedStyle): Double;
begin
  Result := PxVal(AStyle, 'font-size', 16);
  if Result <= 0 then
    Result := 16;
end;

function LineHeightOf(const AStyle: TGpComputedStyle): Double;
var
  V: string;
  N: Double;
  ValCode: Integer;
  PxV: Double;
begin
  Result := 1.2 * FontSizeOf(AStyle);
  V := Trim(AStyle.GetPropertyValue('line-height'));
  if (V = '') or SameText(V, 'normal') then
    Exit;
  Val(V, N, ValCode);
  if ValCode = 0 then
    Exit(N * FontSizeOf(AStyle)); // unitless multiplier
  PxV := PxVal(AStyle, 'line-height', -1);
  if PxV > 0 then
    Result := PxV;
end;

procedure CollectInlineAtoms(const AItem: TGpBox; const AvailW: Double; var AAtoms: TArray<TGpInlineAtom>);

  procedure AppendAtom(const ASrc: TGpBox; const AText: string; const AW, AH: Double;
    const AIsSpace, AIsBreak: Boolean);
  begin
    SetLength(AAtoms, Length(AAtoms) + 1);
    AAtoms[High(AAtoms)].Src := ASrc;
    AAtoms[High(AAtoms)].Text := AText;
    AAtoms[High(AAtoms)].W := AW;
    AAtoms[High(AAtoms)].H := AH;
    AAtoms[High(AAtoms)].X := 0;
    AAtoms[High(AAtoms)].Y := 0;
    AAtoms[High(AAtoms)].IsSpace := AIsSpace;
    AAtoms[High(AAtoms)].IsBreak := AIsBreak;
    if ASrc <> nil then
      AAtoms[High(AAtoms)].VAlign := StyleLowerOf(ASrc.Style, 'vertical-align')
    else
      AAtoms[High(AAtoms)].VAlign := 'baseline';
  end;

  procedure AddTextAtoms(const ABox: TGpBox);
  var
    WS: string;
    Preserve: Boolean;
    CharW, AtomH: Double;
    S: string;
    I: Integer;
    Word: string;
    InSpaceRun: Boolean;

    procedure FlushWord;
    begin
      if Word <> '' then
      begin
        AppendAtom(ABox, Word, Length(Word) * CharW, AtomH, False, False);
        Word := '';
      end;
    end;

  begin
    WS := StyleLowerOf(ABox.Style, 'white-space');
    Preserve := (WS = 'pre') or (WS = 'pre-wrap') or (WS = 'pre-line') or (WS = 'break-spaces');
    CharW := 0.5 * FontSizeOf(ABox.Style); // staged metric until 38.c glyph measurement
    AtomH := LineHeightOf(ABox.Style);
    S := ABox.FText;
    Word := '';
    InSpaceRun := False;
    I := 1;
    while I <= Length(S) do
    begin
      var Ch := S[I];
      if Preserve and (Ch = #10) then
      begin
        FlushWord;
        AppendAtom(ABox, '', 0, AtomH, False, True);
        InSpaceRun := False;
      end
      else if (Ch = ' ') or (Ch = #9) or (Ch = #10) or (Ch = #13) then
      begin
        FlushWord;
        if Preserve then
          AppendAtom(ABox, Ch, CharW, AtomH, True, False)
        else if not InSpaceRun then
        begin
          AppendAtom(ABox, ' ', CharW, AtomH, True, False);
          InSpaceRun := True;
        end;
      end
      else
      begin
        Word := Word + Ch;
        InSpaceRun := False;
      end;
      Inc(I);
    end;
    FlushWord;
  end;

  procedure Walk(const AB: TGpBox);
  var
    Tag: string;
    RW, RH: Double;
  begin
    if AB.Kind = gpBoxInlineText then
    begin
      AddTextAtoms(AB);
      Exit;
    end;
    if AB.Kind = gpBoxMarker then
    begin
      AppendAtom(AB, AB.FText, Length(AB.FText) * 0.5 * FontSizeOf(AB.Style), LineHeightOf(AB.Style), False, False);
      Exit;
    end;
    if AB.Kind = gpBoxReplaced then
    begin
      ReplacedContentSize(AB, AvailW, RW, RH);
      var OW := RW + PxVal(AB.Style, 'margin-left', 0) + PxVal(AB.Style, 'margin-right', 0) +
        PxVal(AB.Style, 'padding-left', 0) + PxVal(AB.Style, 'padding-right', 0) +
        BorderWidthPx(AB.Style, 'left') + BorderWidthPx(AB.Style, 'right');
      var OH := RH + PxVal(AB.Style, 'margin-top', 0) + PxVal(AB.Style, 'margin-bottom', 0) +
        PxVal(AB.Style, 'padding-top', 0) + PxVal(AB.Style, 'padding-bottom', 0) +
        BorderWidthPx(AB.Style, 'top') + BorderWidthPx(AB.Style, 'bottom');
      AppendAtom(AB, '', OW, OH, False, False);
      Exit;
    end;
    Tag := '';
    if AB.Element <> nil then
    begin
      Tag := LowerCase(Trim(AB.Element.LocalName));
      if Tag = '' then
        Tag := LowerCase(Trim(AB.Element.TagName));
    end;
    if Tag = 'br' then
    begin
      AppendAtom(AB, '', 0, LineHeightOf(AB.Style), False, True);
      Exit;
    end;
    // inline element: horizontal margin/padding/border as glue atoms
    AppendAtom(AB, '', PxVal(AB.Style, 'margin-left', 0) + PxVal(AB.Style, 'padding-left', 0) +
      BorderWidthPx(AB.Style, 'left'), LineHeightOf(AB.Style), False, False);
    for var CI := 0 to AB.ChildCount - 1 do
      Walk(AB.Child(CI));
    AppendAtom(AB, '', PxVal(AB.Style, 'margin-right', 0) + PxVal(AB.Style, 'padding-right', 0) +
      BorderWidthPx(AB.Style, 'right'), LineHeightOf(AB.Style), False, False);
  end;

begin
  Walk(AItem);
end;

function LayoutInlineRun(const AContainer: TGpBox; const AItems: TArray<TGpBox>;
  const AX, AY, AWidth: Double; const ABand: TGpFloatBand): Double;
// 37.b staged IFC: greedy word wrap at spaces (UAX #14 is 38.b), line
// heights from line-height, text-align (left/right/center; justify
// stretches space atoms on wrapped lines), vertical-align
// baseline/top/middle/bottom. Line boxes are recorded on AContainer.
var
  Atoms: TArray<TGpInlineAtom>;
  I, J: Integer;
  NoWrap: Boolean;
  Line: TArray<Integer>;
  LineW, LineY, TotalH: Double;
  CurAvail, CurBandL: Double;
  EndedByBreak: Boolean;
  TextAlign: string;

  procedure StartLine;
  var
    BL, BR: Double;
  begin
    Line := nil;
    LineW := 0;
    BandWidthsAt(ABand, LineY, BL, BR);
    CurBandL := BL;
    CurAvail := AWidth - BL - BR;
    if CurAvail < 0 then
      CurAvail := 0;
  end;

  procedure FlushLine(const AForced: Boolean);
  var
    LineH, AlignOff, ExtraPerSpace: Double;
    K, SpaceCount: Integer;
    Atom: TGpInlineAtom;
    CX: Double;
  begin
    LineH := LineHeightOf(AContainer.Style);
    while (Length(Line) > 0) and Atoms[Line[High(Line)]].IsSpace do
    begin
      LineW := LineW - Atoms[Line[High(Line)]].W;
      SetLength(Line, Length(Line) - 1);
    end;
    for K := 0 to High(Line) do
      if Atoms[Line[K]].H > LineH then
        LineH := Atoms[Line[K]].H;
    AlignOff := 0;
    ExtraPerSpace := 0;
    if TextAlign = 'center' then
      AlignOff := (CurAvail - LineW) / 2
    else if (TextAlign = 'right') or (TextAlign = 'end') then
      AlignOff := CurAvail - LineW
    else if (TextAlign = 'justify') and not AForced then
    begin
      SpaceCount := 0;
      for K := 0 to High(Line) do
        if Atoms[Line[K]].IsSpace then
          Inc(SpaceCount);
      if SpaceCount > 0 then
        ExtraPerSpace := (CurAvail - LineW) / SpaceCount;
    end;
    if AlignOff < 0 then
      AlignOff := 0;
    CX := AX + CurBandL + AlignOff;
    for K := 0 to High(Line) do
    begin
      Atom := Atoms[Line[K]];
      Atoms[Line[K]].X := CX;
      if Atom.VAlign = 'top' then
        Atoms[Line[K]].Y := LineY
      else if Atom.VAlign = 'middle' then
        Atoms[Line[K]].Y := LineY + (LineH - Atom.H) / 2
      else
        Atoms[Line[K]].Y := LineY + (LineH - Atom.H); // baseline/bottom staged: bottom-aligned
      CX := CX + Atom.W;
      if Atom.IsSpace then
        CX := CX + ExtraPerSpace;
    end;
    SetLength(AContainer.FLineRects, Length(AContainer.FLineRects) + 1);
    AContainer.FLineRects[High(AContainer.FLineRects)] :=
      TGpLayoutRect.Create(AX + CurBandL + AlignOff, LineY, LineW, LineH);
    LineY := LineY + LineH;
    TotalH := TotalH + LineH;
    StartLine;
  end;

var
  ItemI, AtomI: Integer;
  SrcList: TArray<TGpBox>;
  MinX, MinY, MaxX, MaxY: Double;
begin
  Result := 0;
  Atoms := nil;
  for ItemI := 0 to High(AItems) do
    CollectInlineAtoms(AItems[ItemI], AWidth, Atoms);
  if Length(Atoms) = 0 then
    Exit(0);
  TextAlign := StyleLowerOf(AContainer.Style, 'text-align');
  if TextAlign = '' then
    TextAlign := 'left';
  var WSAll := StyleLowerOf(AContainer.Style, 'white-space');
  NoWrap := (WSAll = 'nowrap') or (WSAll = 'pre');
  LineY := AY;
  TotalH := 0;
  StartLine;
  EndedByBreak := False;
  for AtomI := 0 to High(Atoms) do
  begin
    if Atoms[AtomI].IsBreak then
    begin
      Atoms[AtomI].X := AX + CurBandL + LineW;
      Atoms[AtomI].Y := LineY;
      FlushLine(True);
      EndedByBreak := True;
      Continue;
    end;
    if Atoms[AtomI].IsSpace and (Length(Line) = 0) then
      Continue; // leading space at line start dropped (normal wrapping)
    if (not NoWrap) and (Length(Line) > 0) and (LineW + Atoms[AtomI].W > CurAvail) then
    begin
      FlushLine(False);
      if Atoms[AtomI].IsSpace then
        Continue;
    end;
    SetLength(Line, Length(Line) + 1);
    Line[High(Line)] := AtomI;
    LineW := LineW + Atoms[AtomI].W;
    EndedByBreak := False;
  end;
  if (Length(Line) > 0) or EndedByBreak then
    FlushLine(False);
  // union rects per source box (inline boxes/text may fragment across lines)
  SrcList := nil;
  for I := 0 to High(Atoms) do
  begin
    if Atoms[I].Src = nil then
      Continue;
    if Atoms[I].IsBreak then
    begin
      if Atoms[I].Src.FRect.Width = 0 then
        Atoms[I].Src.FRect := TGpLayoutRect.Create(Atoms[I].X, Atoms[I].Y, 0, LineHeightOf(Atoms[I].Src.Style));
      Continue;
    end;
    var Seen := False;
    for J := 0 to High(SrcList) do
      if SrcList[J] = Atoms[I].Src then
        Seen := True;
    if Seen then
      Continue;
    SetLength(SrcList, Length(SrcList) + 1);
    SrcList[High(SrcList)] := Atoms[I].Src;
    MinX := Atoms[I].X;
    MinY := Atoms[I].Y;
    MaxX := Atoms[I].X + Atoms[I].W;
    MaxY := Atoms[I].Y + Atoms[I].H;
    for J := I + 1 to High(Atoms) do
      if Atoms[J].Src = Atoms[I].Src then
      begin
        if Atoms[J].X < MinX then
          MinX := Atoms[J].X;
        if Atoms[J].Y < MinY then
          MinY := Atoms[J].Y;
        if Atoms[J].X + Atoms[J].W > MaxX then
          MaxX := Atoms[J].X + Atoms[J].W;
        if Atoms[J].Y + Atoms[J].H > MaxY then
          MaxY := Atoms[J].Y + Atoms[J].H;
      end;
    Atoms[I].Src.FRect := TGpLayoutRect.Create(MinX, MinY, MaxX - MinX, MaxY - MinY);
  end;
  Result := TotalH;
end;

// lay out ABox's children for flex / grid / multi-column containers and
// return the content height consumed (used when height is auto).
function LayoutFlexChildren(const ABox: TGpBox; const AContentX, AContentY, AContentW, ADefiniteH: Double): Double; forward;
function LayoutGridChildren(const ABox: TGpBox; const AContentX, AContentY, AContentW, ADefiniteH: Double): Double; forward;
function LayoutMulticolChildren(const ABox: TGpBox; const AContentX, AContentY, AContentW: Double): Double; forward;

function LayoutBoxInternal(const ABox: TGpBox; const AContainingWidth, AX, AY: Double;
  const AForcedContentW, AForcedContentH: Double; const AHasForcedW, AHasForcedH: Boolean;
  const AIsRoot: Boolean = False): TGpLayoutRect; forward;

// 35.d: parses `anchor(<side>[, <length>])` — side lowercased, extra is a
// px length added after the anchor edge (percentages staged to 0).
function ParseAnchorCall(const AValue: string; out ASide: string; out AExtra: Double): Boolean;
var
  Lower, Inner, ExtraStr: string;
  OpenP, CloseP, CommaP: Integer;
  Code: Integer;
  N: Double;
begin
  ASide := '';
  AExtra := 0;
  Result := False;
  Lower := AsciiLower(AValue);
  OpenP := Pos('anchor(', Lower);
  if OpenP = 0 then
    Exit;
  Inc(OpenP, 6); // at '('
  CloseP := 0;
  var K := OpenP + 1;
  var Depth := 1;
  while K <= Length(AValue) do
  begin
    if AValue[K] = '(' then
      Inc(Depth)
    else if AValue[K] = ')' then
    begin
      Dec(Depth);
      if Depth = 0 then
      begin
        CloseP := K;
        Break;
      end;
    end;
    Inc(K);
  end;
  if CloseP = 0 then
    Exit;
  Inner := Copy(AValue, OpenP + 1, CloseP - OpenP - 1);
  CommaP := Pos(',', Inner);
  if CommaP > 0 then
  begin
    ASide := AsciiLower(Trim(Copy(Inner, 1, CommaP - 1)));
    ExtraStr := Trim(Copy(Inner, CommaP + 1, MaxInt));
    if (Length(ExtraStr) >= 2) and (Copy(AsciiLower(ExtraStr), Length(ExtraStr) - 1, 2) = 'px') then
      ExtraStr := Trim(Copy(ExtraStr, 1, Length(ExtraStr) - 2));
    Val(ExtraStr, N, Code);
    if Code = 0 then
      AExtra := N;
  end
  else
    ASide := AsciiLower(Trim(Inner));
  Result := ASide <> '';
end;

function AnchorCoordX(const R: TGpLayoutRect; const ASide: string): Double;
begin
  if ASide = 'right' then
    Result := R.Left + R.Width
  else if ASide = 'center' then
    Result := R.Left + R.Width / 2
  else if ASide = 'end' then
    Result := R.Left + R.Width
  else
    Result := R.Left; // left/start/default
end;

function AnchorCoordY(const R: TGpLayoutRect; const ASide: string): Double;
begin
  if ASide = 'bottom' then
    Result := R.Top + R.Height
  else if ASide = 'center' then
    Result := R.Top + R.Height / 2
  else if ASide = 'end' then
    Result := R.Top + R.Height
  else
    Result := R.Top; // top/start/default
end;

function LayoutBoxInternal(const ABox: TGpBox; const AContainingWidth, AX, AY: Double;
  const AForcedContentW, AForcedContentH: Double; const AHasForcedW, AHasForcedH: Boolean;
  const AIsRoot: Boolean = False): TGpLayoutRect;
var
  S: TGpComputedStyle;
  ML, MR, MT, MB: Double;
  PL, PR, PT, PB: Double;
  BL, BR, BT, BB: Double;
  ContentX, ContentY, ContentW, ContentH: Double;
  OuterW, CurY, H: Double;
  I: Integer;
  ChildR: TGpLayoutRect;
  ChildBox: TGpBox;
  WidthDecl: Boolean;
  HeightDecl: Double;
  MinW, MaxW, MinH, MaxH: Double;
  BorderBox: Boolean;
  MLAuto, MRAuto: Boolean;
  Remaining: Double;
  Relative: Boolean;
  OffX, OffY, BaseLeft, BaseTop, RW: Double;
  RUnshifted: TGpLayoutRect;
  DefH, KidsH: Double;
  J: Integer;
  WantName, AnchorName: string;
  AnchorRect, MeasureR: TGpLayoutRect;
  AnchorFound: Boolean;
  Side: string;
  ExtraPx, AX2, AY2: Double;
  // 37.a/37.b/37.e block-loop state
  PendingMB, ChildEffMT, TentativeTop, ClearYAbs, AvailW2, AXPass, AYPass: Double;
  HasPending, FirstInflow, ParentTopColl, ParentBotColl, IsEmptyChild: Boolean;
  FloatBand: TGpFloatBand;
  InlineRun: TArray<TGpBox>;
  BandL, BandR: Double;
  FloatOuterW, FloatBottom: Double;
  ClearVal: string;

  procedure FlushInlineRun;
  var
    Y0, RunH: Double;
  begin
    if Length(InlineRun) = 0 then
      Exit;
    Y0 := CurY;
    if HasPending then
      Y0 := Y0 + PendingMB;
    RunH := LayoutInlineRun(ABox, InlineRun, ContentX, Y0, ContentW, FloatBand);
    CurY := Y0 + RunH;
    PendingMB := 0;
    HasPending := False;
    FirstInflow := False;
    InlineRun := nil;
  end;

begin
  S := ABox.Style;
  ML := PxVal(S, 'margin-left', 0); MR := PxVal(S, 'margin-right', 0);
  MT := PxVal(S, 'margin-top', 0); MB := PxVal(S, 'margin-bottom', 0);
  // 37.a: the effective top margin (collapsed with the first-child chain
  // and self-collapsing empties) is what this box's rect placement and
  // its parent apply; flex/grid forced items never collapse (37/35).
  if (not AIsRoot) and (not AHasForcedW) and (not AHasForcedH) then
    MT := EffectiveMarginTop(ABox);
  PL := PxVal(S, 'padding-left', 0); PR := PxVal(S, 'padding-right', 0);
  PT := PxVal(S, 'padding-top', 0); PB := PxVal(S, 'padding-bottom', 0);
  BL := BorderWidthPx(S, 'left'); BR := BorderWidthPx(S, 'right');
  BT := BorderWidthPx(S, 'top'); BB := BorderWidthPx(S, 'bottom');
  // Anonymous boxes carry the container's style for inherited properties
  // only: their own margins/padding/borders and declared size are the
  // initial values (36.a fix-up invariant, 37.b).
  if ABox.Kind = gpBoxAnonymousBlock then
  begin
    ML := 0; MR := 0; MT := 0; MB := 0;
    PL := 0; PR := 0; PT := 0; PB := 0;
    BL := 0; BR := 0; BT := 0; BB := 0;
  end;

  // box-sizing: border-box -> declared width/height include padding+border (staged; min/max still on content; no %)
  BorderBox := AsciiLower(Trim(S.GetPropertyValue('box-sizing'))) = 'border-box';

  // width: declared px or fill containing width minus horizontal edges
  WidthDecl := (ABox.Kind <> gpBoxAnonymousBlock) and S.HasProperty('width') and (Trim(S.GetPropertyValue('width')) <> 'auto') and (Trim(S.GetPropertyValue('width')) <> '');
  if AHasForcedW then
    ContentW := AForcedContentW // 35.a/35.b: flex/grid item main/cell size (content box)
  else if ABox.Kind = gpBoxReplaced then
  begin
    var RepW, RepH: Double;
    ReplacedContentSize(ABox, AContainingWidth, RepW, RepH);
    ContentW := RepW; // 37.c: CSS > attrs > intrinsic (already content-box adjusted)
  end
  else if WidthDecl then
  begin
    ContentW := WidthPx(S, 'width', AContainingWidth, 0); // px or staged % of containing width
    if BorderBox then
      ContentW := ContentW - PL - PR - BL - BR; // border-box: width = content + padding + border
  end
  else
    ContentW := AContainingWidth - ML - MR - BL - BR - PL - PR;
  if ContentW < 0 then
    ContentW := 0;
  // min/max-width clamp (staged px; CSS2.1 order: max then min, min wins; 'none'/'auto'=no bound; no % intrinsic)
  if ABox.Kind <> gpBoxAnonymousBlock then
  begin
    MaxW := PxVal(S, 'max-width', -1);
    if (MaxW >= 0) and (ContentW > MaxW) then ContentW := MaxW;
    MinW := PxVal(S, 'min-width', 0);
    if ContentW < MinW then ContentW := MinW;
  end;

  // horizontal auto margins (CSS2.1 §10.3.3; staged: only when width declared; no overconstrain adjust; no % )
  if WidthDecl and not AHasForcedW then
  begin
    MLAuto := AsciiLower(Trim(S.GetPropertyValue('margin-left'))) = 'auto';
    MRAuto := AsciiLower(Trim(S.GetPropertyValue('margin-right'))) = 'auto';
    if MLAuto or MRAuto then
    begin
      Remaining := AContainingWidth - (ML + MR + BL + BR + PL + PR + ContentW);
      if Remaining < 0 then Remaining := 0; // auto margins -> 0 when overconstrained
      if MLAuto and MRAuto then
      begin
        ML := Remaining / 2; MR := Remaining / 2; // center
      end
      else if MLAuto then ML := Remaining // push to right
      else MR := Remaining;                // push left; margin-right auto absorbs (no positioning effect)
    end;
  end;
  OuterW := ContentW + ML + MR + BL + BR + PL + PR;

  ContentX := AX + ML + BL + PL;
  ContentY := AY + MT + BT + PT;
  CurY := ContentY;

  // definite content height (declared px) for flex/grid distribution
  DefH := PxVal(S, 'height', -1);
  if ABox.Kind = gpBoxAnonymousBlock then
    DefH := -1;
  if DefH >= 0 then
  begin
    if BorderBox then
      DefH := DefH - PT - PB - BT - BB;
    if DefH < 0 then
      DefH := 0;
  end
  else if ABox.Kind = gpBoxReplaced then
  begin
    var RepW2, RepH2: Double;
    ReplacedContentSize(ABox, AContainingWidth, RepW2, RepH2);
    DefH := RepH2; // 37.c definite replaced height (0 when unknown)
  end;

  KidsH := -1;
  if ABox.Kind = gpBoxFlex then
    KidsH := LayoutFlexChildren(ABox, ContentX, ContentY, ContentW, DefH)
  else if ABox.Kind = gpBoxGrid then
    KidsH := LayoutGridChildren(ABox, ContentX, ContentY, ContentW, DefH)
  else
  begin
   KidsH := LayoutMulticolChildren(ABox, ContentX, ContentY, ContentW); // -1 when not multi-column
    if KidsH < 0 then
    begin
  // 37.a/37.b/37.e normal-flow layout with a pending-margin accumulator:
  // CurY is the content bottom of the last laid in-flow box (excluding
  // its bottom margin); PendingMB collapses with the next top margin
  // (sibling collapsing), is suppressed for the first child when the
  // parent top collapses through (37.a), self-collapses for empty
  // blocks, and is excluded from auto height when the parent bottom
  // collapses through. Inline runs flush through the IFC (37.b);
  // floats register bands without advancing CurY (37.e).
  ABox.FLineRects := nil;
  FloatBand.LeftW := 0;
  FloatBand.RightW := 0;
  FloatBand.LeftBottom := -1;
  FloatBand.RightBottom := -1;
  PendingMB := 0;
  HasPending := False;
  FirstInflow := True;
  InlineRun := nil;
  ParentTopColl := TopCollapsibleWithFirstChild(ABox) and (not AIsRoot) and
    (not AHasForcedW) and (not AHasForcedH);
  ParentBotColl := BottomCollapsibleWithLastChild(ABox, (DefH >= 0) or AHasForcedH);
  for I := 0 to ABox.ChildCount - 1 do
  begin
    ChildBox := ABox.Child(I);
    if ChildBox.Kind = gpBoxNone then
      Continue;
    var IsBlockLev := IsBlockLevelBoxKind(ChildBox.Kind) or
      ((ChildBox.Kind = gpBoxReplaced) and (StyleLowerOf(ChildBox.Style, 'display') = 'block'));
    if not IsBlockLev then
    begin
      SetLength(InlineRun, Length(InlineRun) + 1);
      InlineRun[High(InlineRun)] := ChildBox;
      Continue;
    end;
    FlushInlineRun;
    if StyleLowerOf(ChildBox.Style, 'position') = 'absolute' then
      Continue; // 35.d: laid in the anchor pass below, out of flow
    if IsFloatedBox(ChildBox) then
    begin
      var Pend0 := 0.0;
      if HasPending then
        Pend0 := PendingMB;
      ChildR := LayoutBoxInternal(ChildBox, ContentW, ContentX, CurY + Pend0, 0, 0, False, False);
      FloatOuterW := ChildR.Width + PxVal(ChildBox.Style, 'margin-left', 0) +
        PxVal(ChildBox.Style, 'margin-right', 0);
      if AsciiLower(Trim(ChildBox.Style.GetPropertyValue('box-sizing'))) <> 'border-box' then
        FloatOuterW := FloatOuterW + BorderWidthPx(ChildBox.Style, 'left') + BorderWidthPx(ChildBox.Style, 'right');
      if StyleLowerOf(ChildBox.Style, 'float') = 'right' then
      begin
        LayoutBoxInternal(ChildBox, ContentW, ContentX + ContentW - FloatOuterW, CurY + Pend0, 0, 0, False, False);
        ChildR := ChildBox.Rect;
      end;
      FloatBottom := ChildR.Top + ChildR.Height + PxVal(ChildBox.Style, 'margin-bottom', 0);
      if StyleLowerOf(ChildBox.Style, 'float') = 'right' then
      begin
        if FloatOuterW > FloatBand.RightW then
          FloatBand.RightW := FloatOuterW;
        if FloatBottom > FloatBand.RightBottom then
          FloatBand.RightBottom := FloatBottom;
      end
      else
      begin
        if FloatOuterW > FloatBand.LeftW then
          FloatBand.LeftW := FloatOuterW;
        if FloatBottom > FloatBand.LeftBottom then
          FloatBand.LeftBottom := FloatBottom;
      end;
      Continue; // floats do not advance CurY/Pending/FirstInflow
    end;
    ChildEffMT := EffectiveMarginTop(ChildBox);
    IsEmptyChild := IsEmptyCollapsibleBox(ChildBox);
    var Pend := 0.0;
    if HasPending then
      Pend := PendingMB;
    BandWidthsAt(FloatBand, CurY + Pend, BandL, BandR);
    AvailW2 := ContentW - BandL - BandR;
    if AvailW2 < 0 then
      AvailW2 := 0;
    AXPass := ContentX + BandL;
    if IsEmptyChild then
    begin
      if FirstInflow and ParentTopColl then
        AYPass := ContentY - ChildEffMT // margin already collapsed into the parent's effective top margin
      else
      begin
        var Cmb := CollapseMargin(Pend, ChildEffMT);
        AYPass := CurY + Cmb - ChildEffMT;
        PendingMB := Cmb;
        HasPending := True;
      end;
      LayoutBoxInternal(ChildBox, AvailW2, AXPass, AYPass, 0, 0, False, False);
      if not ParentTopColl then
        FirstInflow := False;
      Continue;
    end;
    ClearVal := StyleLowerOf(ChildBox.Style, 'clear');
    ClearYAbs := -1;
    if ClearVal = 'left' then
      ClearYAbs := FloatBand.LeftBottom
    else if ClearVal = 'right' then
      ClearYAbs := FloatBand.RightBottom
    else if ClearVal = 'both' then
      ClearYAbs := Max(FloatBand.LeftBottom, FloatBand.RightBottom);
    TentativeTop := CurY + CollapseMargin(Pend, ChildEffMT);
    if FirstInflow and ParentTopColl then
      TentativeTop := CurY;
    if (ClearYAbs >= 0) and (ClearYAbs > TentativeTop) then
      // clearance: top margin does not collapse; border top at/below floats
      AYPass := ClearYAbs - ChildEffMT - BorderWidthPx(ChildBox.Style, 'top')
    else if FirstInflow and ParentTopColl then
      AYPass := CurY - ChildEffMT
    else
      AYPass := CurY + CollapseMargin(Pend, ChildEffMT) - ChildEffMT;
    ChildR := LayoutBoxInternal(ChildBox, AvailW2, AXPass, AYPass, 0, 0, False, False);
    CurY := ChildR.Top + ChildR.Height;
    PendingMB := EffectiveMarginBottom(ChildBox, DeclaredHeightPx(ChildBox.Style) >= 0);
    HasPending := True;
    FirstInflow := False;
  end;
  FlushInlineRun;
  KidsH := CurY - ContentY;
  if not ParentBotColl then
  begin
    if HasPending then
      KidsH := KidsH + PendingMB;
  end;
  if EstablishesBFC(ABox) then
  begin
    var DeepestFloat := Max(FloatBand.LeftBottom, FloatBand.RightBottom);
    if (DeepestFloat >= 0) and (DeepestFloat - ContentY > KidsH) then
      KidsH := DeepestFloat - ContentY;
  end;

  // 35.d anchor positioning (staged): position:absolute children are
  // placed after in-flow siblings, against a sibling anchor box named
  // by anchor-name / selected by position-anchor. inset values using
  // anchor(<side>) resolve to that anchor's edge (+ px extra); bare px
  // insets offset from the container content origin. Without an anchor
  // sibling the box falls back to the content origin (static fallback;
  // full absolute positioning is 37.f).
  for I := 0 to ABox.ChildCount - 1 do
  begin
    ChildBox := ABox.Child(I);
    if not IsBlockLevelBoxKind(ChildBox.Kind) then
      Continue;
    if AsciiLower(Trim(ChildBox.Style.GetPropertyValue('position'))) <> 'absolute' then
      Continue;
    MeasureR := LayoutBoxInternal(ChildBox, ContentW, ContentX, ContentY, 0, 0, False, False);
    WantName := Trim(ChildBox.Style.GetPropertyValue('position-anchor'));
    if SameText(WantName, 'auto') then
      WantName := '';
    AnchorFound := False;
    AnchorRect := TGpLayoutRect.Create(0, 0, 0, 0);
    for J := 0 to ABox.ChildCount - 1 do
    begin
      if J = I then
        Continue;
      AnchorName := Trim(ABox.Child(J).Style.GetPropertyValue('anchor-name'));
      if (AnchorName = '') or SameText(AnchorName, 'none') then
        Continue;
      if (WantName <> '') and (AnchorName <> WantName) then
        Continue;
      AnchorRect := ABox.Child(J).Rect;
      AnchorFound := True;
      Break;
    end;
    if not AnchorFound then
      Continue;
    AX2 := ContentX;
    AY2 := ContentY;
    if ParseAnchorCall(ChildBox.Style.GetPropertyValue('left'), Side, ExtraPx) then
      AX2 := AnchorCoordX(AnchorRect, Side) + ExtraPx - PxVal(ChildBox.Style, 'margin-left', 0) - BorderWidthPx(ChildBox.Style, 'left')
    else if ParseAnchorCall(ChildBox.Style.GetPropertyValue('right'), Side, ExtraPx) then
      AX2 := AnchorCoordX(AnchorRect, Side) + ExtraPx - MeasureR.Width - PxVal(ChildBox.Style, 'margin-left', 0) - BorderWidthPx(ChildBox.Style, 'left')
    else if Trim(ChildBox.Style.GetPropertyValue('left')) <> '' then
      AX2 := ContentX + PxVal(ChildBox.Style, 'left', 0);
    if ParseAnchorCall(ChildBox.Style.GetPropertyValue('top'), Side, ExtraPx) then
      AY2 := AnchorCoordY(AnchorRect, Side) + ExtraPx - PxVal(ChildBox.Style, 'margin-top', 0) - BorderWidthPx(ChildBox.Style, 'top')
    else if ParseAnchorCall(ChildBox.Style.GetPropertyValue('bottom'), Side, ExtraPx) then
      AY2 := AnchorCoordY(AnchorRect, Side) + ExtraPx - MeasureR.Height - PxVal(ChildBox.Style, 'margin-top', 0) - BorderWidthPx(ChildBox.Style, 'top')
    else if Trim(ChildBox.Style.GetPropertyValue('top')) <> '' then
      AY2 := ContentY + PxVal(ChildBox.Style, 'top', 0);
    LayoutBoxInternal(ChildBox, ContentW, AX2, AY2, 0, 0, False, False);
  end;
    end;
  end;

  // height: declared px or content
  HeightDecl := PxVal(S, 'height', -1);
  if ABox.Kind = gpBoxAnonymousBlock then
    HeightDecl := -1;
  if AHasForcedH then
    ContentH := AForcedContentH
  else if HeightDecl >= 0 then
  begin
    ContentH := HeightDecl;
    if BorderBox then
      ContentH := ContentH - PT - PB - BT - BB; // border-box: height = content + padding + border
  end
  else if (ABox.Kind = gpBoxReplaced) and (DefH >= 0) then
    ContentH := DefH // 37.c replaced definite height
  else if KidsH >= 0 then
    ContentH := KidsH
  else
    ContentH := CurY - ContentY;
  if ContentH < 0 then
    ContentH := 0;
  // min/max-height clamp (staged px; CSS2.1 order: max then min, min wins; 'none'/'auto'=no bound; no % intrinsic)
  if ABox.Kind <> gpBoxAnonymousBlock then
  begin
    MaxH := PxVal(S, 'max-height', -1);
    if (MaxH >= 0) and (ContentH > MaxH) then ContentH := MaxH;
    MinH := PxVal(S, 'min-height', 0);
    if ContentH < MinH then ContentH := MinH;
  end;

  H := ContentH + PT + PB + BT + BB;
  // rect width historically = content + padding (no border); for border-box add border to reach CSS border-box total
  BaseLeft := AX + ML + BL; BaseTop := AY + MT + BT;
  if BorderBox then RW := ContentW + PL + PR + BL + BR else RW := ContentW + PL + PR;
  RUnshifted := TGpLayoutRect.Create(BaseLeft, BaseTop, RW, H);

  // position:relative (CSS, staged px): shift own rect only; flow/siblings use unshifted; no subtree shift; no %
  Relative := AsciiLower(Trim(S.GetPropertyValue('position'))) = 'relative';
  if Relative then
  begin
    OffX := PxVal(S, 'left', 0);                                   // left wins over right
    if AsciiLower(Trim(S.GetPropertyValue('left'))) = 'auto' then OffX := -PxVal(S, 'right', 0);
    OffY := PxVal(S, 'top', 0);                                    // top wins over bottom
    if AsciiLower(Trim(S.GetPropertyValue('top'))) = 'auto' then OffY := -PxVal(S, 'bottom', 0);
    ABox.FRect := TGpLayoutRect.Create(BaseLeft + OffX, BaseTop + OffY, RW, H);
  end
  else
    ABox.FRect := RUnshifted;
  Result := RUnshifted; // flow uses unshifted normal-flow position
end;

class function TGpLayout.LayoutBlock(var ABox: TGpBox; const AContainingWidth, AX, AY: Double): TGpLayoutRect;
begin
  Result := LayoutBoxInternal(ABox, AContainingWidth, AX, AY, 0, 0, False, False, True);
end;

// ---------- 35.a flex / 35.b grid / 35.e multi-column (staged) ----------

function BoxStyleLower(const ABox: TGpBox; const AProp: string): string;
begin
  Result := AsciiLower(Trim(ABox.Style.GetPropertyValue(AProp)));
end;

function HEdges(const AStyle: TGpComputedStyle): Double;
begin
  Result := PxVal(AStyle, 'margin-left', 0) + PxVal(AStyle, 'margin-right', 0) +
    PxVal(AStyle, 'padding-left', 0) + PxVal(AStyle, 'padding-right', 0) +
    BorderWidthPx(AStyle, 'left') + BorderWidthPx(AStyle, 'right');
end;

function VEdges(const AStyle: TGpComputedStyle): Double;
begin
  Result := PxVal(AStyle, 'margin-top', 0) + PxVal(AStyle, 'margin-bottom', 0) +
    PxVal(AStyle, 'padding-top', 0) + PxVal(AStyle, 'padding-bottom', 0) +
    BorderWidthPx(AStyle, 'top') + BorderWidthPx(AStyle, 'bottom');
end;

function IsBorderBox(const AStyle: TGpComputedStyle): Boolean;
begin
  Result := AsciiLower(Trim(AStyle.GetPropertyValue('box-sizing'))) = 'border-box';
end;

function SplitSpaceTopLevel(const S: string): TArray<string>;
var
  Cur: string;
  Depth, I: Integer;
begin
  Result := nil;
  Cur := '';
  Depth := 0;
  for I := 1 to Length(S) do
  begin
    if S[I] = '(' then
      Inc(Depth)
    else if S[I] = ')' then
      Dec(Depth);
    if (Depth = 0) and ((S[I] = ' ') or (S[I] = #9) or (S[I] = #10) or (S[I] = #13)) then
    begin
      if Cur <> '' then
      begin
        SetLength(Result, Length(Result) + 1);
        Result[High(Result)] := Cur;
        Cur := '';
      end;
    end
    else
      Cur := Cur + S[I];
  end;
  if Cur <> '' then
  begin
    SetLength(Result, Length(Result) + 1);
    Result[High(Result)] := Cur;
  end;
end;

function FlexMainExtra(const AIt: TGpBox; const AIsColumn: Boolean): Double;
begin
  if AIsColumn then
    Result := VEdges(AIt.Style)
  else
    Result := HEdges(AIt.Style);
end;

function LayoutFlexChildren(const ABox: TGpBox; const AContentX, AContentY, AContentW, ADefiniteH: Double): Double;
var
  Items: TArray<TGpBox>;
  Basis, Grow, Shrink, OrderV: TArray<Double>;
  N, I, J: Integer;
  Dir, WrapVal, Justify, AlignItems: string;
  IsColumn, IsReverse, DoWrap: Boolean;
  GapMain, GapCross: Double;
  S: TGpComputedStyle;
  BasisTok: string;
  TotalGrow, TotalShrinkBasis, FreeMain, MainAvail, TotalOuter: Double;
  LineStarts, LineEnds: TArray<Integer>;
  LineTotal, AccumH, LineH, StartOff, Between: Double;
  LI, II, Idx: Integer;
  CursorMain, CursorCross, OuterCross, BoxMain, OuterMain: Double;
  R: TGpLayoutRect;
  AlignVal: string;
  HasDeclCross: Boolean;
  TmpBox: TGpBox;
  TmpD: Double;
begin
  Result := 0;
  N := ABox.ChildCount;
  Items := nil;
  Basis := nil;
  Grow := nil;
  Shrink := nil;
  OrderV := nil;
  Dir := BoxStyleLower(ABox, 'flex-direction');
  if Dir = '' then
    Dir := 'row';
  IsColumn := (Dir = 'column') or (Dir = 'column-reverse');
  IsReverse := (Dir = 'row-reverse') or (Dir = 'column-reverse');
  WrapVal := BoxStyleLower(ABox, 'flex-wrap');
  DoWrap := (WrapVal = 'wrap') or (WrapVal = 'wrap-reverse');
  Justify := BoxStyleLower(ABox, 'justify-content');
  if Justify = '' then
    Justify := 'normal';
  AlignItems := BoxStyleLower(ABox, 'align-items');
  GapMain := PxVal(ABox.Style, 'column-gap', 0);
  GapCross := PxVal(ABox.Style, 'row-gap', 0);
  if IsColumn then
  begin
    GapMain := PxVal(ABox.Style, 'row-gap', 0);
    GapCross := PxVal(ABox.Style, 'column-gap', 0);
  end;
  for I := 0 to N - 1 do
  begin
    // every child box is a flex item (36.b kinds included; text items
    // size 0 main-axis until text layout in 38, staged)
    if ABox.Child(I).Kind = gpBoxNone then
      Continue;
    SetLength(Items, Length(Items) + 1);
    Items[High(Items)] := ABox.Child(I);
  end;
  N := Length(Items);
  if N = 0 then
    Exit(0);
  SetLength(Basis, N);
  SetLength(Grow, N);
  SetLength(Shrink, N);
  SetLength(OrderV, N);
  MainAvail := AContentW;
  if IsColumn then
    MainAvail := ADefiniteH;
  for I := 0 to N - 1 do
  begin
    S := Items[I].Style;
    Grow[I] := PxVal(S, 'flex-grow', 0);
    Shrink[I] := PxVal(S, 'flex-shrink', 1);
    if not S.HasProperty('flex-shrink') then
      Shrink[I] := 1;
    OrderV[I] := PxVal(S, 'order', 0);
    BasisTok := AsciiLower(Trim(S.GetPropertyValue('flex-basis')));
    if (BasisTok <> '') and (BasisTok <> 'auto') and (BasisTok <> 'content') and
      (BasisTok <> 'min-content') and (BasisTok <> 'max-content') and (BasisTok <> 'fit-content') then
    begin
      if IsColumn then
        Basis[I] := WidthPx(S, 'flex-basis', Max(ADefiniteH, 0), 0)
      else
        Basis[I] := WidthPx(S, 'flex-basis', AContentW, 0);
    end
    else if IsColumn then
    begin
      if S.HasProperty('height') and (Trim(S.GetPropertyValue('height')) <> 'auto') then
        Basis[I] := WidthPx(S, 'height', Max(ADefiniteH, 0), 0)
      else
        Basis[I] := 0; // content-based main sizing needs text layout (staged)
    end
    else
    begin
      if S.HasProperty('width') and (Trim(S.GetPropertyValue('width')) <> 'auto') then
        Basis[I] := WidthPx(S, 'width', AContentW, 0)
      else
        Basis[I] := 0; // content-based main sizing needs text layout (staged)
    end;
    if IsBorderBox(S) then
    begin
      if IsColumn then
        Basis[I] := Basis[I] - PxVal(S, 'padding-top', 0) - PxVal(S, 'padding-bottom', 0) -
          BorderWidthPx(S, 'top') - BorderWidthPx(S, 'bottom')
      else
        Basis[I] := Basis[I] - PxVal(S, 'padding-left', 0) - PxVal(S, 'padding-right', 0) -
          BorderWidthPx(S, 'left') - BorderWidthPx(S, 'right');
    end;
    if Basis[I] < 0 then
      Basis[I] := 0;
  end;
  // order: stable bubble sort by `order`
  for I := 1 to N - 1 do
    for J := N - 1 downto I do
      if OrderV[J - 1] > OrderV[J] then
      begin
        TmpBox := Items[J - 1]; Items[J - 1] := Items[J]; Items[J] := TmpBox;
        TmpD := Basis[J - 1]; Basis[J - 1] := Basis[J]; Basis[J] := TmpD;
        TmpD := Grow[J - 1]; Grow[J - 1] := Grow[J]; Grow[J] := TmpD;
        TmpD := Shrink[J - 1]; Shrink[J - 1] := Shrink[J]; Shrink[J] := TmpD;
        TmpD := OrderV[J - 1]; OrderV[J - 1] := OrderV[J]; OrderV[J] := TmpD;
      end;
  // grow/shrink (nowrap only; wrap lines keep hypothetical sizes, staged)
  if MainAvail >= 0 then
  begin
    TotalOuter := 0;
    for I := 0 to N - 1 do
      TotalOuter := TotalOuter + Basis[I] + FlexMainExtra(Items[I], IsColumn);
    if N > 1 then
      TotalOuter := TotalOuter + GapMain * (N - 1);
    FreeMain := MainAvail - TotalOuter;
    if (FreeMain > 0) and not DoWrap then
    begin
      TotalGrow := 0;
      for I := 0 to N - 1 do
        TotalGrow := TotalGrow + Grow[I];
      if TotalGrow > 0 then
        for I := 0 to N - 1 do
          Basis[I] := Basis[I] + FreeMain * Grow[I] / TotalGrow;
    end
    else if (FreeMain < 0) and not DoWrap then
    begin
      TotalShrinkBasis := 0;
      for I := 0 to N - 1 do
        TotalShrinkBasis := TotalShrinkBasis + Shrink[I] * Basis[I];
      if TotalShrinkBasis > 0 then
        for I := 0 to N - 1 do
        begin
          Basis[I] := Basis[I] + FreeMain * Shrink[I] * Basis[I] / TotalShrinkBasis;
          if Basis[I] < 0 then
            Basis[I] := 0;
        end;
    end;
  end;
  // line breaking (row + wrap only; column wrap staged as nowrap)
  LineStarts := nil;
  LineEnds := nil;
  if DoWrap and not IsColumn and (AContentW > 0) then
  begin
    var StartIdx := 0;
    var Acc := 0.0;
    for I := 0 to N - 1 do
    begin
      var OuterI := Basis[I] + FlexMainExtra(Items[I], IsColumn);
      if (I > StartIdx) and (Acc + GapMain + OuterI > AContentW) then
      begin
        SetLength(LineStarts, Length(LineStarts) + 1);
        LineStarts[High(LineStarts)] := StartIdx;
        SetLength(LineEnds, Length(LineEnds) + 1);
        LineEnds[High(LineEnds)] := I - 1;
        StartIdx := I;
        Acc := 0;
      end;
      if I > StartIdx then
        Acc := Acc + GapMain;
      Acc := Acc + OuterI;
    end;
    SetLength(LineStarts, Length(LineStarts) + 1);
    LineStarts[High(LineStarts)] := StartIdx;
    SetLength(LineEnds, Length(LineEnds) + 1);
    LineEnds[High(LineEnds)] := N - 1;
  end
  else
  begin
    SetLength(LineStarts, 1);
    SetLength(LineEnds, 1);
    LineStarts[0] := 0;
    LineEnds[0] := N - 1;
  end;

  AccumH := 0;
  CursorCross := AContentY;
  for LI := 0 to High(LineStarts) do
  begin
    // justify along main axis for this line
    LineTotal := 0;
    for Idx := LineStarts[LI] to LineEnds[LI] do
      LineTotal := LineTotal + Basis[Idx] + FlexMainExtra(Items[Idx], IsColumn);
    if LineEnds[LI] > LineStarts[LI] then
      LineTotal := LineTotal + GapMain * (LineEnds[LI] - LineStarts[LI]);
    var Leftover := 0.0;
    if MainAvail >= 0 then
      Leftover := MainAvail - LineTotal;
    if Leftover < 0 then
      Leftover := 0;
    StartOff := 0;
    Between := 0;
    var LineCount := LineEnds[LI] - LineStarts[LI] + 1;
    if Justify = 'center' then
      StartOff := Leftover / 2
    else if Justify = 'flex-end' then
      StartOff := Leftover
    else if Justify = 'space-between' then
    begin
      if LineCount > 1 then
        Between := Leftover / (LineCount - 1);
    end
    else if Justify = 'space-around' then
    begin
      if LineCount > 0 then
      begin
        Between := Leftover / LineCount;
        StartOff := Between / 2;
      end;
    end
    else if Justify = 'space-evenly' then
    begin
      Between := Leftover / (LineCount + 1);
      StartOff := Between;
    end;
    LineH := 0;
    CursorMain := StartOff;
    // measure pass
    for II := LineStarts[LI] to LineEnds[LI] do
    begin
      Idx := II;
      if IsReverse then
        Idx := LineEnds[LI] - (II - LineStarts[LI]);
      if IsColumn then
      begin
        R := LayoutBoxInternal(Items[Idx], AContentW, AContentX, AContentY + CursorMain, 0, Basis[Idx], False, True);
        OuterCross := R.Width + PxVal(Items[Idx].Style, 'margin-left', 0) + PxVal(Items[Idx].Style, 'margin-right', 0);
        OuterMain := R.Height + PxVal(Items[Idx].Style, 'margin-top', 0) + PxVal(Items[Idx].Style, 'margin-bottom', 0);
      end
      else
      begin
        R := LayoutBoxInternal(Items[Idx], Basis[Idx], AContentX + CursorMain, CursorCross, Basis[Idx], 0, True, False);
        OuterCross := R.Height + PxVal(Items[Idx].Style, 'margin-top', 0) + PxVal(Items[Idx].Style, 'margin-bottom', 0);
        OuterMain := R.Width + PxVal(Items[Idx].Style, 'margin-left', 0) + PxVal(Items[Idx].Style, 'margin-right', 0);
      end;
      BoxMain := Basis[Idx];
      S := Items[Idx].Style;
      AlignVal := BoxStyleLower(Items[Idx], 'align-self');
      if (AlignVal = '') or (AlignVal = 'auto') then
        AlignVal := AlignItems;
      if IsColumn then
      begin
        HasDeclCross := S.HasProperty('width') and (Trim(S.GetPropertyValue('width')) <> 'auto') and (Trim(S.GetPropertyValue('width')) <> '');
        // final placement (cross axis X)
        var DX := 0.0;
        var ForcedW := 0.0;
        var UseForcedW := False;
        if ((AlignVal = 'stretch') or (AlignVal = 'normal')) and not HasDeclCross then
        begin
          ForcedW := AContentW - HEdges(S);
          if ForcedW < 0 then
            ForcedW := 0;
          UseForcedW := True;
        end
        else if AlignVal = 'center' then
          DX := (AContentW - OuterCross) / 2
        else if AlignVal = 'flex-end' then
          DX := AContentW - OuterCross;
        if DX < 0 then
          DX := 0;
        LayoutBoxInternal(Items[Idx], AContentW, AContentX + DX, AContentY + CursorMain, ForcedW, Basis[Idx], UseForcedW, True);
        if OuterMain > LineH then
          LineH := OuterMain; // reused as max main size on column lines
      end
      else
      begin
        if OuterCross > LineH then
          LineH := OuterCross;
      end;
      CursorMain := CursorMain + BoxMain + FlexMainExtra(Items[Idx], IsColumn) + GapMain + Between;
    end;
    if not IsColumn then
    begin
      // align pass needs final LineH: re-layout non-stretch / stretch items
      CursorMain := StartOff;
      for II := LineStarts[LI] to LineEnds[LI] do
      begin
        Idx := II;
        if IsReverse then
          Idx := LineEnds[LI] - (II - LineStarts[LI]);
        S := Items[Idx].Style;
        AlignVal := BoxStyleLower(Items[Idx], 'align-self');
        if (AlignVal = '') or (AlignVal = 'auto') then
          AlignVal := AlignItems;
        HasDeclCross := S.HasProperty('height') and (Trim(S.GetPropertyValue('height')) <> 'auto') and (Trim(S.GetPropertyValue('height')) <> '');
        var DY := 0.0;
        var ForcedH := 0.0;
        var UseForcedH := False;
        if ((AlignVal = 'stretch') or (AlignVal = 'normal')) and not HasDeclCross then
        begin
          ForcedH := LineH - VEdges(S);
          if ForcedH < 0 then
            ForcedH := 0;
          UseForcedH := True;
        end
        else
        begin
          // measure current outer cross from its laid-out rect
          var CurOuter := Items[Idx].Rect.Height + PxVal(S, 'margin-top', 0) + PxVal(S, 'margin-bottom', 0);
          if AlignVal = 'center' then
            DY := (LineH - CurOuter) / 2
          else if AlignVal = 'flex-end' then
            DY := LineH - CurOuter;
          if DY < 0 then
            DY := 0;
        end;
        LayoutBoxInternal(Items[Idx], Basis[Idx], AContentX + CursorMain, CursorCross + DY, Basis[Idx], ForcedH, True, UseForcedH);
        CursorMain := CursorMain + Basis[Idx] + FlexMainExtra(Items[Idx], IsColumn) + GapMain + Between;
      end;
      AccumH := AccumH + LineH;
      CursorCross := CursorCross + LineH + GapCross;
    end
    else
    begin
      // column: LineH accumulated per-item above is wrong shape; recompute from CursorMain
      AccumH := CursorMain - GapMain - Between;
      if AccumH < 0 then
        AccumH := 0;
    end;
  end;
  if IsColumn then
    Result := AccumH
  else
  begin
    Result := AccumH;
    if Length(LineStarts) > 1 then
      Result := Result + GapCross * (Length(LineStarts) - 1);
  end;
end;

function LayoutGridChildren(const ABox: TGpBox; const AContentX, AContentY, AContentW, ADefiniteH: Double): Double;
var
  Items: TArray<TGpBox>;
  N, I, J, K: Integer;
  ColSizes, RowSizes: TArray<Double>;
  ColKnown, RowKnown: TArray<Boolean>;
  ItemCol, ItemRow, ItemColSpan, ItemRowSpan: TArray<Integer>;
  Grid: TArray<TArray<Boolean>>;
  GapX, GapY: Double;
  CursorR, CursorC: Integer;
  RowsNeeded, RowCount, ColCount: Integer;
  AccumH, CellW, CellH, CellX: Double;
  R: TGpLayoutRect;
  JustifyItems, AlignItems: string;

  procedure ParseTrackList(const AValue: string; const Avail, AGap: Double; var ASizes: TArray<Double>; var AKnown: TArray<Boolean>);
  var
    Toks, Expanded: TArray<string>;
    TI, RI: Integer;
    Tok, LowerTok, InnerStr: string;
    CommaP, OpenP, CloseP: Integer;
    CountStr, RestStr: string;
    CountN, Code: Integer;
    SubToks: TArray<string>;
    IsFr: Boolean;
    FrW: TArray<Double>;
    FixedSum, FrTotal, Distributable: Double;
    Num: Double;
    Part: string;
  begin
    ASizes := nil;
    AKnown := nil;
    Expanded := nil;
    if (Trim(AValue) = '') or SameText(Trim(AValue), 'none') then
      Exit; // no explicit tracks (implicit tracks are measured)
    Toks := SplitSpaceTopLevel(Trim(AValue));
    for TI := 0 to High(Toks) do
    begin
      Tok := Toks[TI];
      LowerTok := AsciiLower(Tok);
      if Copy(LowerTok, 1, 7) = 'repeat(' then
      begin
        OpenP := Pos('(', Tok);
        CloseP := Length(Tok);
        InnerStr := Copy(Tok, OpenP + 1, CloseP - OpenP - 1);
        CommaP := Pos(',', InnerStr);
        if CommaP > 0 then
        begin
          CountStr := Trim(Copy(InnerStr, 1, CommaP - 1));
          RestStr := Trim(Copy(InnerStr, CommaP + 1, MaxInt));
          Val(CountStr, CountN, Code);
          if Code <> 0 then
            CountN := 1; // auto-fill/auto-fit staged: one copy
          if CountN < 1 then
            CountN := 1;
          if CountN > 64 then
            CountN := 64;
          SubToks := SplitSpaceTopLevel(RestStr);
          for RI := 1 to CountN do
            for var RJ := 0 to High(SubToks) do
            begin
              SetLength(Expanded, Length(Expanded) + 1);
              Expanded[High(Expanded)] := SubToks[RJ];
            end;
        end;
      end
      else
      begin
        SetLength(Expanded, Length(Expanded) + 1);
        Expanded[High(Expanded)] := Tok;
      end;
    end;
    FrW := nil;
    SetLength(FrW, Length(Expanded));
    SetLength(ASizes, Length(Expanded));
    SetLength(AKnown, Length(Expanded));
    for TI := 0 to High(Expanded) do
    begin
      Tok := Expanded[TI];
      LowerTok := AsciiLower(Trim(Tok));
      IsFr := False;
      Num := 0;
      // minmax(a, b): staged take the max part b
      if Copy(LowerTok, 1, 7) = 'minmax(' then
      begin
        var MMInner := Copy(Tok, 8, MaxInt);
        if (Length(MMInner) > 0) and (MMInner[Length(MMInner)] = ')') then
          MMInner := Copy(MMInner, 1, Length(MMInner) - 1);
        var MMComma := Pos(',', MMInner);
        if MMComma > 0 then
          LowerTok := AsciiLower(Trim(Copy(MMInner, MMComma + 1, MaxInt)))
        else
          LowerTok := '';
      end;
      AKnown[TI] := True;
      ASizes[TI] := 0;
      FrW[TI] := 0;
      if (LowerTok = 'none') or (LowerTok = '') then
        ASizes[TI] := 0
      else if (Length(LowerTok) >= 2) and (Copy(LowerTok, Length(LowerTok) - 1, 2) = 'fr') then
      begin
        IsFr := True;
        Part := Trim(Copy(LowerTok, 1, Length(LowerTok) - 2));
        Val(Part, Num, Code);
        if Code <> 0 then
          Num := 1;
        FrW[TI] := Num;
        if Avail < 0 then
          AKnown[TI] := False;
      end
      else if (Length(LowerTok) >= 1) and (LowerTok[Length(LowerTok)] = '%') then
      begin
        Val(Trim(Copy(LowerTok, 1, Length(LowerTok) - 1)), Num, Code);
        if (Code = 0) and (Avail >= 0) then
          ASizes[TI] := Num * Avail / 100
        else
          AKnown[TI] := False;
      end
      else if (LowerTok = 'auto') or (LowerTok = 'min-content') or (LowerTok = 'max-content') or
        (LowerTok = 'fit-content') or (Copy(LowerTok, 1, 4) = 'fit-') then
        AKnown[TI] := False // auto tracks measured from items (staged)
      else
      begin
        Part := LowerTok;
        var Mult := 1.0;
        var Suffix := '';
        if (Length(Part) >= 3) and (Copy(Part, Length(Part) - 1, 2) = 'em') then
        begin
          Suffix := 'em';
          Mult := 16;
        end
        else if (Length(Part) >= 2) and (Copy(Part, Length(Part) - 1, 2) = 'px') then
          Suffix := 'px';
        if Suffix <> '' then
          Part := Trim(Copy(Part, 1, Length(Part) - 2));
        Val(Part, Num, Code);
        if Code = 0 then
          ASizes[TI] := Num * Mult
        else
          AKnown[TI] := False;
      end;
      if IsFr then
        ASizes[TI] := 0;
    end;
    FixedSum := 0;
    FrTotal := 0;
    for TI := 0 to High(ASizes) do
    begin
      FixedSum := FixedSum + ASizes[TI];
      FrTotal := FrTotal + FrW[TI];
    end;
    if (FrTotal > 0) and (Avail >= 0) then
    begin
      Distributable := Avail - FixedSum;
      if Length(ASizes) > 1 then
        Distributable := Distributable - AGap * (Length(ASizes) - 1);
      if Distributable < 0 then
        Distributable := 0;
      for TI := 0 to High(ASizes) do
        if FrW[TI] > 0 then
          ASizes[TI] := FrW[TI] / FrTotal * Distributable;
    end;
  end;

  procedure ParseGridLine(const AValue: string; out AStart, ASpan: Integer);
  var
    Parts: TArray<string>;
    PI: Integer;
    Part, LPart: string;
    LineVal, SpanVal: Integer;
    Code: Integer;
    StartLine, StartSpan, EndLine, EndSpan: Integer;
    StartHas, EndHas, StartIsSpan, EndIsSpan: Boolean;

    procedure ParsePart(const AP: string; out AHasLine: Boolean; out ALine: Integer; out AIsSpan: Boolean; out ASpan: Integer);
    var
      T, L: string;
      C2: Integer;
      V: Double;
    begin
      AHasLine := False;
      ALine := 0;
      AIsSpan := False;
      ASpan := 1;
      T := Trim(AP);
      L := AsciiLower(T);
      if L = '' then
        Exit;
      if Copy(L, 1, 4) = 'span' then
      begin
        AIsSpan := True;
        Val(Trim(Copy(T, 5, MaxInt)), V, C2);
        if C2 = 0 then
          ASpan := Trunc(V);
        if ASpan < 1 then
          ASpan := 1;
        Exit;
      end;
      Val(T, V, C2);
      if (C2 = 0) and (V = Trunc(V)) and (V >= 1) then
      begin
        AHasLine := True;
        ALine := Trunc(V);
      end;
    end;

  begin
    AStart := 0;
    ASpan := 1;
    Parts := nil;
    // split on '/' at top level (values are short; plain split is fine)
    var Cur := '';
    for PI := 1 to Length(AValue) do
    begin
      if AValue[PI] = '/' then
      begin
        SetLength(Parts, Length(Parts) + 1);
        Parts[High(Parts)] := Cur;
        Cur := '';
      end
      else
        Cur := Cur + AValue[PI];
    end;
    SetLength(Parts, Length(Parts) + 1);
    Parts[High(Parts)] := Cur;
    ParsePart(Parts[0], StartHas, StartLine, StartIsSpan, StartSpan);
    EndHas := False;
    EndLine := 0;
    EndIsSpan := False;
    EndSpan := 1;
    if Length(Parts) > 1 then
      ParsePart(Parts[1], EndHas, EndLine, EndIsSpan, EndSpan);
    if StartHas then
    begin
      AStart := StartLine - 1;
      if EndHas then
      begin
        ASpan := EndLine - StartLine;
        if ASpan < 1 then
          ASpan := 1;
      end
      else if EndIsSpan then
        ASpan := EndSpan;
    end
    else if StartIsSpan then
      ASpan := StartSpan;
  end;

  procedure EnsureGrid(const AR, AC: Integer);
  var
    GI: Integer;
  begin
    while Length(Grid) <= AR do
    begin
      SetLength(Grid, Length(Grid) + 1);
      Grid[High(Grid)] := nil;
      SetLength(Grid[High(Grid)], 1024);
    end;
    // rows are wide fixed-capacity occupancy rows (staged cap 1024 cols)
    for GI := 0 to AR do
      if Length(Grid[GI]) = 0 then
        SetLength(Grid[GI], 1024);
  end;

  function CellsFree(const AR, AC, ARSpan, ACSpan: Integer): Boolean;
  var
    DI, DJ: Integer;
  begin
    Result := True;
    if AR >= Length(Grid) then
      Exit;
    for DI := AR to AR + ARSpan - 1 do
    begin
      if DI >= Length(Grid) then
        Break;
      for DJ := AC to AC + ACSpan - 1 do
        if (DJ >= 0) and (DJ < Length(Grid[DI])) and Grid[DI][DJ] then
          Exit(False);
    end;
  end;

  procedure Occupy(const AR, AC, ARSpan, ACSpan: Integer);
  var
    DI, DJ: Integer;
  begin
    EnsureGrid(AR + ARSpan - 1, AC + ACSpan - 1);
    for DI := AR to AR + ARSpan - 1 do
      for DJ := AC to AC + ACSpan - 1 do
        if (DJ >= 0) and (DJ < Length(Grid[DI])) then
          Grid[DI][DJ] := True;
  end;

begin
  Result := 0;
  Items := nil;
  for I := 0 to ABox.ChildCount - 1 do
    if ABox.Child(I).Kind <> gpBoxNone then
    begin
      SetLength(Items, Length(Items) + 1);
      Items[High(Items)] := ABox.Child(I);
    end;
  N := Length(Items);
  if N = 0 then
  begin
    // still size tracks for an empty container height: no rows
    Exit(0);
  end;
  GapX := PxVal(ABox.Style, 'column-gap', 0);
  GapY := PxVal(ABox.Style, 'row-gap', 0);
  // grid-template-columns: auto -> single full-width column (staged)
  ParseTrackList(ABox.Style.GetPropertyValue('grid-template-columns'), AContentW, GapX, ColSizes, ColKnown);
  if Length(ColSizes) = 0 then
  begin
    SetLength(ColSizes, 1);
    ColSizes[0] := AContentW;
    SetLength(ColKnown, 1);
    ColKnown[0] := True;
  end;
  ParseTrackList(ABox.Style.GetPropertyValue('grid-template-rows'), ADefiniteH, GapY, RowSizes, RowKnown);
  ColCount := Length(ColSizes);
  JustifyItems := BoxStyleLower(ABox, 'justify-items');
  AlignItems := BoxStyleLower(ABox, 'align-items');
  SetLength(ItemCol, N);
  SetLength(ItemRow, N);
  SetLength(ItemColSpan, N);
  SetLength(ItemRowSpan, N);
  Grid := nil;
  for I := 0 to N - 1 do
  begin
    ParseGridLine(Items[I].Style.GetPropertyValue('grid-column'), ItemCol[I], ItemColSpan[I]);
    ParseGridLine(Items[I].Style.GetPropertyValue('grid-row'), ItemRow[I], ItemRowSpan[I]);
  end;
  // Explicit starts are stored 0-based with a sentinel problem: line 1 -> cell 0
  // is indistinguishable from auto. Re-parse with explicit flags:
  var ExplicitCol: TArray<Boolean>;
  var ExplicitRow: TArray<Boolean>;
  SetLength(ExplicitCol, N);
  SetLength(ExplicitRow, N);
  for I := 0 to N - 1 do
  begin
    var CV := AsciiLower(Trim(Items[I].Style.GetPropertyValue('grid-column')));
    var RV := AsciiLower(Trim(Items[I].Style.GetPropertyValue('grid-row')));
    ExplicitCol[I] := (CV <> '') and (CV <> 'auto') and (CV[1] >= '0') and (CV[1] <= '9');
    ExplicitRow[I] := (RV <> '') and (RV <> 'auto') and (RV[1] >= '0') and (RV[1] <= '9');
    if ExplicitCol[I] and (ItemCol[I] < 0) then
      ItemCol[I] := 0;
  end;
  // pass 1: both axes explicit
  for I := 0 to N - 1 do
    if ExplicitCol[I] and ExplicitRow[I] then
    begin
      Occupy(ItemRow[I], ItemCol[I], ItemRowSpan[I], ItemColSpan[I]);
    end;
  // pass 2: rest, row-major auto flow (staged; grid-auto-flow column/dense ignored)
  CursorR := 0;
  CursorC := 0;
  for I := 0 to N - 1 do
  begin
    if ExplicitCol[I] and ExplicitRow[I] then
      Continue;
    if ExplicitCol[I] then
    begin
      var RR := 0;
      while not CellsFree(RR, ItemCol[I], ItemRowSpan[I], ItemColSpan[I]) do
        Inc(RR);
      ItemRow[I] := RR;
    end
    else if ExplicitRow[I] then
    begin
      var CC := 0;
      while not CellsFree(ItemRow[I], CC, ItemRowSpan[I], ItemColSpan[I]) do
        Inc(CC);
      ItemCol[I] := CC;
    end
    else
    begin
      var Found := False;
      var RR := CursorR;
      var CC := CursorC;
      while not Found do
      begin
        if CC + ItemColSpan[I] > ColCount then
        begin
          Inc(RR);
          CC := 0;
          Continue;
        end;
        if CellsFree(RR, CC, ItemRowSpan[I], ItemColSpan[I]) then
        begin
          ItemRow[I] := RR;
          ItemCol[I] := CC;
          Found := True;
        end
        else
          Inc(CC);
      end;
      CursorR := ItemRow[I];
      CursorC := ItemCol[I] + ItemColSpan[I];
    end;
    Occupy(ItemRow[I], ItemCol[I], ItemRowSpan[I], ItemColSpan[I]);
  end;
  // extend columns if placement overflowed the template (staged: 0-width)
  ColCount := Length(ColSizes);
  for I := 0 to N - 1 do
    if ItemCol[I] + ItemColSpan[I] > ColCount then
      ColCount := ItemCol[I] + ItemColSpan[I];
  if ColCount > Length(ColSizes) then
  begin
    // appended tracks are 0-width staged; their sizes are already 0
    SetLength(ColSizes, ColCount);
    SetLength(ColKnown, ColCount);
  end;
  RowsNeeded := 0;
  for I := 0 to N - 1 do
    if ItemRow[I] + ItemRowSpan[I] > RowsNeeded then
      RowsNeeded := ItemRow[I] + ItemRowSpan[I];
  RowCount := Length(RowSizes);
  if RowsNeeded > RowCount then
    RowCount := RowsNeeded;
  // appended (implicit) rows zero-fill to Known=False = measured below;
  // template rows keep their ParseTrackList sizes/known flags
  SetLength(RowSizes, RowCount);
  SetLength(RowKnown, RowCount);
  // measure pass: lay items at provisional Y, collect row heights / auto col widths
  var RowHeights: TArray<Double>;
  SetLength(RowHeights, RowCount);
  for I := 0 to RowCount - 1 do
  begin
    if (I < Length(RowSizes)) and (I < Length(RowKnown)) and RowKnown[I] then
      RowHeights[I] := RowSizes[I]
    else
      RowHeights[I] := 0;
  end;
  // auto column tracks: staged 0 (content-based track sizing needs shrink-to-fit)
  for I := 0 to N - 1 do
  begin
    CellW := 0;
    for K := ItemCol[I] to ItemCol[I] + ItemColSpan[I] - 1 do
      if K <= High(ColSizes) then
        CellW := CellW + ColSizes[K];
    if ItemColSpan[I] > 1 then
      CellW := CellW + GapX * (ItemColSpan[I] - 1);
    CellX := 0;
    for K := 0 to ItemCol[I] - 1 do
      if K <= High(ColSizes) then
        CellX := CellX + ColSizes[K] + GapX;
    var JS := BoxStyleLower(Items[I], 'justify-self');
    if (JS = '') or (JS = 'auto') then
      JS := JustifyItems;
    var StretchW := (JS = 'stretch') or (JS = 'normal') or (JS = '');
    var HasDeclW := Items[I].Style.HasProperty('width') and (Trim(Items[I].Style.GetPropertyValue('width')) <> 'auto');
    var ForcedW := 0.0;
    var UseForcedW := False;
    if StretchW and not HasDeclW then
    begin
      ForcedW := CellW - HEdges(Items[I].Style);
      if ForcedW < 0 then
        ForcedW := 0;
      UseForcedW := True;
    end;
    R := LayoutBoxInternal(Items[I], CellW, AContentX + CellX, AContentY, ForcedW, 0, UseForcedW, False);
    var OuterH := R.Height + PxVal(Items[I].Style, 'margin-top', 0) + PxVal(Items[I].Style, 'margin-bottom', 0);
    var SpanR := ItemRowSpan[I];
    if SpanR < 1 then
      SpanR := 1;
    var PerRow := OuterH / SpanR;
    for K := ItemRow[I] to ItemRow[I] + SpanR - 1 do
      if K <= High(RowHeights) then
      begin
        var Templated := (K < Length(RowKnown)) and RowKnown[K];
        if (not Templated) and (PerRow > RowHeights[K]) then
          RowHeights[K] := PerRow;
      end;
  end;
  // final pass
  AccumH := 0;
  for J := 0 to RowCount - 1 do
  begin
    CellH := RowHeights[J];
    for I := 0 to N - 1 do
    begin
      if (ItemRow[I] > J) or (J >= ItemRow[I] + ItemRowSpan[I]) then
        Continue;
      CellW := 0;
      for K := ItemCol[I] to ItemCol[I] + ItemColSpan[I] - 1 do
        if K <= High(ColSizes) then
          CellW := CellW + ColSizes[K];
      if ItemColSpan[I] > 1 then
        CellW := CellW + GapX * (ItemColSpan[I] - 1);
      CellH := 0;
      var CellY0 := AContentY;
      for K := 0 to ItemRow[I] - 1 do
        CellY0 := CellY0 + RowHeights[K] + GapY;
      for K := ItemRow[I] to ItemRow[I] + ItemRowSpan[I] - 1 do
        if K <= High(RowHeights) then
          CellH := CellH + RowHeights[K];
      if ItemRowSpan[I] > 1 then
        CellH := CellH + GapY * (ItemRowSpan[I] - 1);
      CellX := 0;
      for K := 0 to ItemCol[I] - 1 do
        if K <= High(ColSizes) then
          CellX := CellX + ColSizes[K] + GapX;
      var JS2 := BoxStyleLower(Items[I], 'justify-self');
      if (JS2 = '') or (JS2 = 'auto') then
        JS2 := JustifyItems;
      var AlignSelfVal := BoxStyleLower(Items[I], 'align-self');
      if (AlignSelfVal = '') or (AlignSelfVal = 'auto') then
        AlignSelfVal := AlignItems;
      var StretchW2 := (JS2 = 'stretch') or (JS2 = 'normal') or (JS2 = '');
      var StretchH := (AlignSelfVal = 'stretch') or (AlignSelfVal = 'normal') or (AlignSelfVal = '');
      var HasDeclW2 := Items[I].Style.HasProperty('width') and (Trim(Items[I].Style.GetPropertyValue('width')) <> 'auto');
      var HasDeclH2 := Items[I].Style.HasProperty('height') and (Trim(Items[I].Style.GetPropertyValue('height')) <> 'auto');
      var ForcedW2 := 0.0;
      var UseForcedW2 := False;
      var ForcedH2 := 0.0;
      var UseForcedH2 := False;
      var DX := 0.0;
      var DY := 0.0;
      var CurR := Items[I].Rect;
      var OuterW := CurR.Width + PxVal(Items[I].Style, 'margin-left', 0) + PxVal(Items[I].Style, 'margin-right', 0);
      var OuterH2 := CurR.Height + PxVal(Items[I].Style, 'margin-top', 0) + PxVal(Items[I].Style, 'margin-bottom', 0);
      if StretchW2 and not HasDeclW2 then
      begin
        ForcedW2 := CellW - HEdges(Items[I].Style);
        if ForcedW2 < 0 then
          ForcedW2 := 0;
        UseForcedW2 := True;
      end
      else if JS2 = 'center' then
        DX := (CellW - OuterW) / 2
      else if JS2 = 'end' then
        DX := CellW - OuterW;
      if StretchH and not HasDeclH2 then
      begin
        ForcedH2 := CellH - VEdges(Items[I].Style);
        if ForcedH2 < 0 then
          ForcedH2 := 0;
        UseForcedH2 := True;
      end
      else if AlignSelfVal = 'center' then
        DY := (CellH - OuterH2) / 2
      else if AlignSelfVal = 'end' then
        DY := CellH - OuterH2;
      if DX < 0 then
        DX := 0;
      if DY < 0 then
        DY := 0;
      LayoutBoxInternal(Items[I], CellW, AContentX + CellX + DX, CellY0 + DY, ForcedW2, ForcedH2, UseForcedW2, UseForcedH2);
    end;
    AccumH := AccumH + RowHeights[J];
  end;
  Result := AccumH;
  if RowCount > 1 then
    Result := Result + GapY * (RowCount - 1);
end;

function LayoutMulticolChildren(const ABox: TGpBox; const AContentX, AContentY, AContentW: Double): Double;
var
  Items: TArray<TGpBox>;
  N, I, J: Integer;
  ColCountWanted, ColCountByWidth, ColNum: Integer;
  ColWidthPx, Gap: Double;
  ColW: Double;
  Heights: TArray<Double>;
  ColOf: TArray<Integer>;
  ColHeights: TArray<Double>;
  R: TGpLayoutRect;
begin
  Result := -1;
  Items := nil;
  N := 0;
  Gap := PxVal(ABox.Style, 'column-gap', 0);
  ColWidthPx := PxVal(ABox.Style, 'column-width', 0);
  if AsciiLower(Trim(ABox.Style.GetPropertyValue('column-count'))) = 'auto' then
    ColCountWanted := 0
  else
  begin
    var CN := PxVal(ABox.Style, 'column-count', 0);
    ColCountWanted := Trunc(CN);
  end;
  ColCountByWidth := 0;
  if ColWidthPx > 0 then
  begin
    ColCountByWidth := Trunc((AContentW + Gap) / (ColWidthPx + Gap));
    if ColCountByWidth < 1 then
      ColCountByWidth := 1;
  end;
  if ColCountWanted > 0 then
    ColNum := ColCountWanted
  else
    ColNum := ColCountByWidth;
  if (ColCountWanted > 0) and (ColCountByWidth > 0) and (ColCountByWidth < ColNum) then
    ColNum := ColCountByWidth;
  if ColNum <= 1 then
    Exit(-1);
  for I := 0 to ABox.ChildCount - 1 do
  begin
    var CB := ABox.Child(I);
    if IsBlockLevelBoxKind(CB.Kind) then
    begin
      SetLength(Items, Length(Items) + 1);
      Items[High(Items)] := CB;
    end;
  end;
  N := Length(Items);
  if N = 0 then
    Exit(0);
  ColW := (AContentW - Gap * (ColNum - 1)) / ColNum;
  if ColW < 0 then
    ColW := 0;
  SetLength(Heights, N);
  for I := 0 to N - 1 do
  begin
    R := LayoutBoxInternal(Items[I], ColW, AContentX, AContentY, 0, 0, False, False);
    Heights[I] := R.Height + PxVal(Items[I].Style, 'margin-top', 0) + PxVal(Items[I].Style, 'margin-bottom', 0);
  end;
  // greedy balancing (staged: shortest-column assignment for atomic
  // block children; spec fragmentation fills sequentially then balances)
  SetLength(ColOf, N);
  SetLength(ColHeights, ColNum);
  for I := 0 to ColNum - 1 do
    ColHeights[I] := 0;
  for I := 0 to N - 1 do
  begin
    var Best := 0;
    for J := 1 to ColNum - 1 do
      if ColHeights[J] < ColHeights[Best] then
        Best := J;
    ColOf[I] := Best;
    ColHeights[Best] := ColHeights[Best] + Heights[I];
  end;
  // final pass in column order at column X positions
  var ColY: TArray<Double>;
  SetLength(ColY, ColNum);
  for I := 0 to ColNum - 1 do
    ColY[I] := AContentY;
  // iterate items in document order but place at their column cursor;
  // items in the same column stack in document order
  for I := 0 to N - 1 do
  begin
    var C := ColOf[I];
    LayoutBoxInternal(Items[I], ColW, AContentX + C * (ColW + Gap), ColY[C], 0, 0, False, False);
    ColY[C] := ColY[C] + Heights[I];
  end;
  Result := 0;
  for I := 0 to ColNum - 1 do
    if ColHeights[I] > Result then
      Result := ColHeights[I];
end;

class function TGpLayout.UAStyleSheet: TGpCssStyleSheet;
begin
  Result := TGpCss.UAStyleSheet; // 32.a: shared Gp.Css-owned UA sheet
end;

class function TGpLayout.WithUA(const ASheets: TArray<TGpCssStyleSheet>): TArray<TGpCssStyleSheet>;
var
  I: Integer;
begin
  SetLength(Result, Length(ASheets) + 1);
  Result[0] := TGpLayout.UAStyleSheet;
  for I := 0 to High(ASheets) do
    Result[I + 1] := ASheets[I];
end;

end.
