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
  System.SysUtils, System.Classes, System.Math, System.SyncObjs, Gp.Types, Gp.Collections, Gp.Dom, Gp.Css, Gp.Style, Gp.Text;

type
  TGpStyledTree = class(TGpTree)
  private
    FElement: TGpElement;
    FNode: TGpNode; // source DOM node (39.e: selection mapping for boxes)
    FStyle: TGpComputedStyle;
    FText: string; // text-node data when IsText (36.a)
    FIsText: Boolean;
    // retained for generated-content boxes (36.b): sheets + media context
    FSheets: TArray<TGpCssStyleSheet>;
    FMediaContext: TGpMediaContext;
    function GetSiblingIndex: Integer;
    function GetParentStyled: TGpStyledTree;
    // Recursive worker: styles are computed top-down, reusing the
    // parent's already-computed style instead of recomputing the
    // whole ancestor chain for every node (ComputedStyleCtx).
    class function BuildInternal(const AElement: TGpElement; const ASheets: TArray<TGpCssStyleSheet>;
      const AMediaContext: TGpMediaContext; const AParentStyle: TGpComputedStyle;
      const AHasParent: Boolean): TGpStyledTree; static;
  public
    class function Build(const AElement: TGpElement; const ASheets: TArray<TGpCssStyleSheet>;
      const AMediaContext: TGpMediaContext): TGpStyledTree; static;
    class function BuildDefault(const AElement: TGpElement; const ASheets: TArray<TGpCssStyleSheet>): TGpStyledTree; static;
    property Element: TGpElement read FElement;
    property Node: TGpNode read FNode;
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
    gpBoxLine,           // line box (37.b): produced as rects on the containing box, see TGpBox.LineRects
    gpBoxSvg,            // 37.j: <svg> container
    gpBoxSvgShape);      // 37.j: SVG shape/group box (bounds in Rect, paint points in SvgPoints)

  TGpLayoutRect = TGpRectF;   // PLAN 14.a: replaced by TGpRectF

  TGpScrollAxis = (gpScrollHorizontal, gpScrollVertical);

  TGpScrollbarGeometry = record
    Track: TGpLayoutRect;
    Thumb: TGpLayoutRect;
    MaxOffset: Double;
  end;

  // 39.b: one placed run of text from the IFC (a word/marker atom);
  // a text box may fragment across lines, so paint uses fragments.
  TGpTextFragment = record
    Rect: TGpLayoutRect;
    Text: string;
    Offset: Integer; // UTF-16 offset of Text within the source text box (39.e)
  end;

  TGpBox = class(TGpTree)
  private
    FKind: TGpBoxKind;
    FElement: TGpElement; // non-owning; layout/render dereference it - the element's document must outlive the box tree
    FSourceNode: TGpNode; // non-owning source DOM node (39.e selection mapping)
    FStyle: TGpComputedStyle;
    FRect: TGpLayoutRect;
    FFrameRect: TGpLayoutRect;
    FImageBytes: TBytes;
    FText: string; // text for inline-text/marker/generated-content boxes, '' otherwise
    FLineRects: TArray<TGpLayoutRect>; // 37.b: line boxes of this box's inline formatting contexts
    FTextFragments: TArray<TGpTextFragment>; // 39.b: placed text atoms of this box
    FScrollLeft, FScrollTop: Double; // 37.g scroll offsets (applied at layout time)
    FSvgPoints: TArray<TGpPointF>; // 37.j transformed paint points for shape boxes
    class function SplitInlineBox(const ABox: TGpBox; const APool: TGpPool<TGpBox>): TArray<TGpBox>; static;
    class procedure ApplyFixupTo(const ABox: TGpBox; const APool: TGpPool<TGpBox>); static;
    class function BuildBoxInternal(const ATree: TGpStyledTree; const APool: TGpPool<TGpBox>): TGpBox; static;
    class procedure AppendStyledBoxes(const AParent: TGpBox; const ATree: TGpStyledTree;
      const APool: TGpPool<TGpBox>); static;
    class function MakePseudoBox(const ATree: TGpStyledTree; const APseudo: string; const APool: TGpPool<TGpBox>): TGpBox; static;
    class function MakeMarkerBox(const ATree: TGpStyledTree; const APool: TGpPool<TGpBox>): TGpBox; static;
    class function AcquireBox(const APool: TGpPool<TGpBox>): TGpBox; static;
    class procedure ReleaseBox(const APool: TGpPool<TGpBox>; const ABox: TGpBox); static;
    class procedure ResetBox(const ABox: TGpBox); static;
    function GetParentBox: TGpBox;
    function ContentScroll: TGpPointF;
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
    property SourceNode: TGpNode read FSourceNode;
    property Style: TGpComputedStyle read FStyle;
    property Rect: TGpLayoutRect read FRect;
    property FrameRect: TGpLayoutRect read FFrameRect;
    property ImageBytes: TBytes read FImageBytes;
    property Text: string read FText;
    // Line boxes generated by the most recent layout of this box's
    // inline-level children (37.b staged: rects, rebuilt every pass).
    function LineCount: Integer; inline;
    function LineRect(Index: Integer): TGpLayoutRect; inline;
    // 39.b: placed text fragments from the most recent IFC layout
    // (empty when the box never went through LayoutInlineRun)
    function TextFragmentCount: Integer; inline;
    function TextFragment(Index: Integer): TGpTextFragment; inline;
    // 37.g: scroll offsets for overflow scroll containers; set then
    // re-run layout to apply (children shift by -offset at layout time).
    property ScrollLeft: Double read FScrollLeft write FScrollLeft;
    property ScrollTop: Double read FScrollTop write FScrollTop;
    property ParentBox: TGpBox read GetParentBox;
    function IsFixedToViewport: Boolean;
    function OverflowFor(AAxis: TGpScrollAxis): string;
    function ClipsOverflow: Boolean;
    function ScrollExtent(AViewportBody: TGpElement = nil): TGpPointF;
    // 37.j: transformed paint points (viewBox + transforms applied)
    property SvgPoints: TArray<TGpPointF> read FSvgPoints;
    function ChildCount: Integer; inline;
    function Child(Index: Integer): TGpBox; inline;
  end;

  // staged normal-flow block layout (px); no inline/float/position/scroll
  TGpLayout = record
  public
    class function LayoutBlock(var ABox: TGpBox; const AContainingWidth, AX, AY: Double;
      const AViewportHeight: Double = -1): TGpLayoutRect; static;
    // Shared UA-origin stylesheet (32.a): TGpCss.UAStyleSheet (resources/ua.css
    // embedded as RCDATA), unit-owned singleton — callers must not Free it.
    class function UAStyleSheet: TGpCssStyleSheet; static;
    // sheets with the shared UA sheet prepended (UA entry is not caller-owned;
    // prepend is only for readability now — origin sorting decides)
    class function WithUA(const ASheets: TArray<TGpCssStyleSheet>): TArray<TGpCssStyleSheet>; static;
  end;

implementation

uses
  Gp.Dom.HtmlElements, Gp.Url;

function ClipsAxis(const AOverflow: string): Boolean; inline;
begin
  Result := (AOverflow = 'auto') or (AOverflow = 'scroll') or
    (AOverflow = 'hidden') or (AOverflow = 'clip');
end;

function IsFrameElement(AElement: TGpElement): Boolean; inline;
begin
  Result := (AElement is TGpHTMLIFrameElement) or (AElement is TGpHTMLFrameElement);
end;

function DefaultMediaCtx: TGpMediaContext; inline;
begin
  Result := TGpCss.DefaultMediaContext;
end;

class function TGpStyledTree.Build(const AElement: TGpElement; const ASheets: TArray<TGpCssStyleSheet>;
  const AMediaContext: TGpMediaContext): TGpStyledTree;
var
  ParentStyle: TGpComputedStyle;
  HasParent: Boolean;
  P: TGpNode;
begin
  ParentStyle := TGpComputedStyle.Create(nil);
  HasParent := False;
  if AElement <> nil then
  begin
    // Subtree roots keep their composed ancestors' styles (as
    // ComputedStyleCtx would compute them); descendants reuse the
    // styles computed along the way via BuildInternal.
    P := AElement.ComposedParent;
    while (P <> nil) and (P.Kind <> gpNodeElement) do
      P := P.Parent;
    if (P <> nil) and (P.Kind = gpNodeElement) then
    begin
      ParentStyle := TGpStyle.ComputedStyleCtx(TGpElement(P), ASheets, AMediaContext);
      HasParent := True;
    end;
  end;
  Result := BuildInternal(AElement, ASheets, AMediaContext, ParentStyle, HasParent);
end;

class function TGpStyledTree.BuildInternal(const AElement: TGpElement; const ASheets: TArray<TGpCssStyleSheet>;
  const AMediaContext: TGpMediaContext; const AParentStyle: TGpComputedStyle;
  const AHasParent: Boolean): TGpStyledTree;
var
  ChildTree: TGpStyledTree;
begin
  Result := TGpStyledTree.Create;
  Result.FElement := AElement;
  Result.FNode := AElement;
  Result.FSheets := ASheets;
  Result.FMediaContext := AMediaContext;
  if AElement = nil then
  begin
    Result.FStyle := TGpComputedStyle.Create(nil);
    Exit;
  end;
  Result.FStyle := TGpStyle.ComputedStyleFromCtx(AElement, ASheets, AMediaContext, AParentStyle, AHasParent);
  for var N in AElement.ComposedChildren do
  begin
    if N.Kind = gpNodeElement then
    begin
      ChildTree := BuildInternal(TGpElement(N), ASheets, AMediaContext, Result.FStyle, True);
      Result.BaseAddChild(ChildTree);
    end
    else if (N.Kind = gpNodeText) or (N.Kind = gpNodeCData) then
    begin
      // 36.a: text runs enter the styled tree (comments/PI/doctype do not)
      ChildTree := TGpStyledTree.Create;
      ChildTree.FIsText := True;
      ChildTree.FNode := N;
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

function ElemTagLower(const AElement: TGpElement): string; forward;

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
  // 37.j: SVG root and shapes (namespace-driven)
  if AElement <> nil then
  begin
    var SvgTag := ElemTagLower(AElement);
    if SvgTag = 'svg' then
      Exit(gpBoxSvg);
    if (Pos('svg', LowerCase(AElement.NamespaceURI)) > 0) and
      ((SvgTag = 'rect') or (SvgTag = 'circle') or (SvgTag = 'ellipse') or (SvgTag = 'line') or
       (SvgTag = 'polyline') or (SvgTag = 'polygon') or (SvgTag = 'path') or (SvgTag = 'g') or
       (SvgTag = 'defs') or (SvgTag = 'linearGradient') or (SvgTag = 'radialGradient') or
       (SvgTag = 'stop') or (SvgTag = 'a') or (SvgTag = 'use') or (SvgTag = 'text')) then
      Exit(gpBoxSvgShape);
  end;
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
    (AKind = gpBoxFixed) or (AKind = gpBoxRoot) or (AKind = gpBoxSvg);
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
  ABox.FSourceNode := nil;
  ABox.FStyle := TGpComputedStyle.Create(nil);
  ABox.FRect := Default(TGpLayoutRect);
  ABox.FFrameRect := Default(TGpLayoutRect);
  ABox.FImageBytes := nil;
  ABox.FText := '';
  ABox.FLineRects := nil;
  ABox.FTextFragments := nil;
  ABox.FScrollLeft := 0;
  ABox.FScrollTop := 0;
  ABox.FSvgPoints := nil;
end;

function TGpBox.GetParentBox: TGpBox;
begin
  Result := BaseParent as TGpBox;
end;

function TGpBox.LineCount: Integer;
begin
  Result := Length(FLineRects);
end;

function TGpBox.LineRect(Index: Integer): TGpLayoutRect;
begin
  Result := FLineRects[Index];
end;

function TGpBox.TextFragmentCount: Integer;
begin
  Result := Length(FTextFragments);
end;

function TGpBox.TextFragment(Index: Integer): TGpTextFragment;
begin
  Result := FTextFragments[Index];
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
  PseudoStyle := TGpStyle.ComputedStyleFromCtxPseudo(ATree.Element, ATree.FSheets,
    ATree.FMediaContext, ATree.Style, True, APseudo);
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
    Result := AnsiUpperCase(FormatAlpha(AValue))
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

function ImageBytesForElement(AElement: TGpElement): TBytes;
var
  Src, MimeType: string;
  IsBase64: Boolean;
begin
  Result := nil;
  if AElement = nil then
    Exit;
  Src := Trim(AElement.GetAttributeOrDefault('src', ''));
  if Src = '' then
    Exit;
  if Src.StartsWith('data:', True) then
    TGpUrl.TryDecodeData(Src, MimeType, Result, IsBase64)
  else if (AElement is TGpHTMLImageElement) and (AElement.OwnerDocument <> nil) then
    AElement.OwnerDocument.TryGetImageResource(TGpHTMLImageElement(AElement).Src, Result);
end;

function TGpBox.IsFixedToViewport: Boolean;
begin
  var Box := Self;
  while Box <> nil do
  begin
    if Box.Kind = gpBoxFixed then
      Exit(True);
    Box := Box.ParentBox;
  end;
  Result := False;
end;

function TGpBox.OverflowFor(AAxis: TGpScrollAxis): string;
const
  AxisProperty: array[TGpScrollAxis] of string = ('overflow-x', 'overflow-y');
begin
  Result := LowerCase(Trim(FStyle.GetPropertyValue(AxisProperty[AAxis])));
  if Result = '' then
    Result := LowerCase(Trim(FStyle.GetPropertyValue('overflow')));
  if Result = '' then
    Result := 'visible';
end;

function TGpBox.ClipsOverflow: Boolean;
begin
  Result := (FElement <> nil) and
    (ClipsAxis(OverflowFor(gpScrollHorizontal)) or ClipsAxis(OverflowFor(gpScrollVertical)));
end;

function TGpBox.ContentScroll: TGpPointF;
begin
  Result := Default(TGpPointF);
  if (FScrollLeft <> 0) and ClipsAxis(OverflowFor(gpScrollHorizontal)) then
    Result.X := FScrollLeft;
  if (FScrollTop <> 0) and ClipsAxis(OverflowFor(gpScrollVertical)) then
    Result.Y := FScrollTop;
end;

function TGpBox.ScrollExtent(AViewportBody: TGpElement): TGpPointF;
var
  Right, Bottom: Double;

  procedure IncludeBox(ABox: TGpBox);
  begin
    if ABox.Kind = gpBoxFixed then
      Exit;
    Right := Max(Right, ABox.Rect.Right);
    Bottom := Max(Bottom, ABox.Rect.Bottom);
    if ABox.ClipsOverflow and ((AViewportBody = nil) or (ABox.Element <> AViewportBody)) then
      Exit; // a nested scroll container contributes its box, not its clipped contents
    for var I := 0 to ABox.ChildCount - 1 do
      IncludeBox(ABox.Child(I));
  end;

begin
  var Scroll := ContentScroll;
  // The box itself stays in place; only the descendants include the scroll offset.
  Right := FRect.Right - Scroll.X;
  Bottom := FRect.Bottom - Scroll.Y;
  for var I := 0 to ChildCount - 1 do
    IncludeBox(Child(I));
  Result := TGpPointF.Create(Right + Scroll.X, Bottom + Scroll.Y);
end;

class procedure TGpBox.AppendStyledBoxes(const AParent: TGpBox; const ATree: TGpStyledTree;
  const APool: TGpPool<TGpBox>);
begin
  if (ATree.Element <> nil) and ATree.Element.IsSlotElement and
    SameText(ATree.Style.GetPropertyValue('display'), 'contents') then
  begin
    var Pseudo := MakePseudoBox(ATree, 'before', APool);
    if Pseudo <> nil then
      AParent.BaseAddChild(Pseudo);
    for var I := 0 to ATree.ChildCount - 1 do
      AppendStyledBoxes(AParent, ATree.Child(I), APool);
    Pseudo := MakePseudoBox(ATree, 'after', APool);
    if Pseudo <> nil then
      AParent.BaseAddChild(Pseudo);
    Exit;
  end;
  var Box := BuildBoxInternal(ATree, APool);
  if Box.Kind = gpBoxNone then
    ReleaseBox(APool, Box)
  else
    AParent.BaseAddChild(Box);
end;

class function TGpBox.BuildBoxInternal(const ATree: TGpStyledTree; const APool: TGpPool<TGpBox>): TGpBox;
var
  B, GenBox: TGpBox;
  I: Integer;
begin
  B := AcquireBox(APool);
  if ATree.IsText then
  begin
    B.FKind := gpBoxInlineText;
    B.FSourceNode := ATree.Node;
    B.FText := ATree.FText;
    B.FStyle := ATree.FStyle;
    Exit(B);
  end;
  B.FElement := ATree.Element;
  B.FSourceNode := ATree.Node;
  B.FStyle := ATree.Style;
  // 52: element scroll offsets seed the box (applied at layout time for
  // overflow containers, 37.g).
  if ATree.Element <> nil then
  begin
    B.FScrollLeft := ATree.Element.ScrollLeft;
    B.FScrollTop := ATree.Element.ScrollTop;
  end;
  B.FKind := BoxKindForStyle(ATree.Style, ATree.Element);
  if (B.FKind = gpBoxNone) or IsFrameElement(ATree.Element) then
    Exit(B);
  if (B.FKind = gpBoxReplaced) or (B.Element is TGpHTMLImageElement) then
    B.FImageBytes := ImageBytesForElement(B.Element);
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
    AppendStyledBoxes(B, ATree.Child(I), APool);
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

// Resolve against the containing size once it is known.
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
  if Code = 0 then
    Result := N
  else if (Pos('(', V) > 0) and TGpStyle.TryResolveLengthPercentage(V, Base, N) then
    Result := N;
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
  if ABox.Element = nil then
    Exit(False);
  P := StyleLowerOf(ABox.Style, 'position');
  F := StyleLowerOf(ABox.Style, 'float');
  Result := ((F = 'left') or (F = 'right') or (F = 'inline-start') or (F = 'inline-end')) and
    (P <> 'absolute') and (P <> 'fixed');
end;

function IsAbsPosBox(const ABox: TGpBox): Boolean;
var
  P: string;
begin
  if ABox.Element = nil then
    Exit(False);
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

function HeightValuePx(const AStyle: TGpComputedStyle; const AContainingHeight: Double): Double;
// 37.g: px heights always; % heights resolve only against a definite
// containing-block height (otherwise auto/-1, per spec).
var
  V: string;
  Code: Integer;
  N: Double;
begin
  Result := PxVal(AStyle, 'height', -1);
  if Result >= 0 then
    Exit;
  V := Trim(AStyle.GetPropertyValue('height'));
  if (Length(V) >= 2) and (V[Length(V)] = '%') and (AContainingHeight >= 0) then
  begin
    Val(Trim(Copy(V, 1, Length(V) - 1)), N, Code);
    if Code = 0 then
      Result := N * AContainingHeight / 100;
  end;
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
      AH := Abs(Int64(LEI32At(B, 22)));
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
begin
  if (ABox.Element <> nil) and SameText(ABox.Element.LocalName, 'canvas') then
  begin
    AW := 300;
    AH := 150;
    Exit(True);
  end;
  Result := IntrinsicSizeFromBytes(ABox.ImageBytes, AW, AH);
end;

procedure ReplacedContentSize(const ABox: TGpBox; const AvailW, AvailH: Double; out AW, AH: Double);
// 37.c: content-box size of a replaced box. CSS width/height win, then
// HTML width/height attributes, then intrinsic size (aspect-preserving
// when only one dimension is known), else 0.
var
  S: TGpComputedStyle;
  El: TGpElement;
  WVal, AttrVal: string;
  DW, DH, IW, IH: Double;
  Code: Integer;
  N: Double;
begin
  S := ABox.Style;
  El := ABox.Element;
  DW := -1;
  WVal := Trim(S.GetPropertyValue('width'));
  if (WVal <> '') and (WVal <> 'auto') then
    DW := WidthPx(S, 'width', AvailW, -1);
  DH := HeightValuePx(S, AvailH);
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
  if IsFrameElement(El) then
  begin
    if DW < 0 then
      DW := 300;
    if DH < 0 then
      DH := 150;
  end;
  DW := Max(0, DW);
  DH := Max(0, DH);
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
    SrcOffset: Integer; // UTF-16 offset within Src.Text (39.e)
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

function MeasureWordWidth(const ABox: TGpBox; const AWord: string; const AFallback: Double): Double;
// 38.c: when a font sink is installed on the shared text engine, words
// measure through font matching + glyph advances; otherwise the staged
// 0.5em fallback applies (existing 37.b behavior).
var
  Req: TGpFontRequest;
  Run: TGpGlyphRun;
  WStr: string;
  Code: Integer;
  N: Double;
begin
  Result := AFallback;
  if (TGpTextEngine.Shared = nil) or (not TGpTextEngine.Shared.HasSink()) then
    Exit;
  Req := TGpTextEngine.DefaultRequest;
  Req.Families := TGpTextEngine.ParseFamilyList(ABox.Style.GetPropertyValue('font-family'));
  if Length(Req.Families) = 0 then
    Req.Families := ['sans-serif'];
  Req.SizePx := FontSizeOf(ABox.Style);
  WStr := LowerCase(Trim(ABox.Style.GetPropertyValue('font-weight')));
  if SameText(WStr, 'bold') then
    Req.Weight := 700
  else
  begin
    Val(WStr, N, Code);
    if Code = 0 then
      Req.Weight := Trunc(N);
  end;
  var FStyle := LowerCase(Trim(ABox.Style.GetPropertyValue('font-style')));
  if Pos('italic', FStyle) = 1 then
    Req.Style := gfsItalic
  else if Pos('oblique', FStyle) = 1 then
    Req.Style := gfsOblique;
  Run := TGpTextEngine.Shared.ShapeText(Req, AWord);
  if Run.Width > 0 then
    Result := Run.Width;
end;

procedure CollectInlineAtoms(const AItem: TGpBox; const AvailW, AvailH: Double;
  var AAtoms: TArray<TGpInlineAtom>);

  procedure AppendAtom(const ASrc: TGpBox; const AText: string; const AW, AH: Double;
    const AIsSpace, AIsBreak: Boolean; const AOffset: Integer = 0);
  begin
    SetLength(AAtoms, Length(AAtoms) + 1);
    AAtoms[High(AAtoms)].Src := ASrc;
    AAtoms[High(AAtoms)].Text := AText;
    AAtoms[High(AAtoms)].W := AW;
    AAtoms[High(AAtoms)].H := AH;
    AAtoms[High(AAtoms)].X := 0;
    AAtoms[High(AAtoms)].Y := 0;
    AAtoms[High(AAtoms)].SrcOffset := AOffset;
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
    WordStart: Integer;
    InSpaceRun: Boolean;

    procedure FlushWord;
    begin
      if Word <> '' then
      begin
        AppendAtom(ABox, Word, MeasureWordWidth(ABox, Word, Length(Word) * CharW), AtomH, False, False, WordStart - 1);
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
    WordStart := 1;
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
        if Word = '' then
          WordStart := I;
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
      AppendAtom(AB, AB.FText, MeasureWordWidth(AB, AB.FText, Length(AB.FText) * 0.5 * FontSizeOf(AB.Style)), LineHeightOf(AB.Style), False, False);
      Exit;
    end;
    if AB.Kind = gpBoxReplaced then
    begin
      ReplacedContentSize(AB, AvailW, AvailH, RW, RH);
      if IsFrameElement(AB.Element) then
        AB.FFrameRect := TGpLayoutRect.Create(
          PxVal(AB.Style, 'margin-left', 0) + BorderWidthPx(AB.Style, 'left') + PxVal(AB.Style, 'padding-left', 0),
          PxVal(AB.Style, 'margin-top', 0) + BorderWidthPx(AB.Style, 'top') + PxVal(AB.Style, 'padding-top', 0),
          RW, RH);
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
  const AX, AY, AWidth, AHeight: Double; const ABand: TGpFloatBand): Double;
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
  Atoms := nil;
  for ItemI := 0 to High(AItems) do
    CollectInlineAtoms(AItems[ItemI], AWidth, AHeight, Atoms);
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
  // 39.b: record one paint fragment per placed text atom on its source
  // box (words and markers; spaces/breaks/glue atoms paint nothing)
  SrcList := nil;
  for I := 0 to High(Atoms) do
  begin
    if Atoms[I].Src = nil then
      Continue;
    var SeenClear := False;
    for J := 0 to High(SrcList) do
      if SrcList[J] = Atoms[I].Src then
        SeenClear := True;
    if not SeenClear then
    begin
      SetLength(SrcList, Length(SrcList) + 1);
      SrcList[High(SrcList)] := Atoms[I].Src;
      Atoms[I].Src.FTextFragments := nil;
    end;
    if (not Atoms[I].IsSpace) and (not Atoms[I].IsBreak) and (Atoms[I].Text <> '') then
    begin
      var FragIdx := Length(Atoms[I].Src.FTextFragments);
      SetLength(Atoms[I].Src.FTextFragments, FragIdx + 1);
      Atoms[I].Src.FTextFragments[FragIdx].Rect :=
        TGpLayoutRect.Create(Atoms[I].X, Atoms[I].Y, Atoms[I].W, Atoms[I].H);
      Atoms[I].Src.FTextFragments[FragIdx].Text := Atoms[I].Text;
      Atoms[I].Src.FTextFragments[FragIdx].Offset := Atoms[I].SrcOffset;
    end;
  end;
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
    if IsFrameElement(Atoms[I].Src.Element) then
      Atoms[I].Src.FFrameRect := Atoms[I].Src.FFrameRect.Offset(MinX, MinY);
  end;
  Result := TotalH;
end;

// ---------- 37.j SVG layout (staged) ----------

function SvgAttrFloat(const AElement: TGpElement; const AName: string; const ADef: Double): Double;
var
  V: string;
  Code: Integer;
begin
  Result := ADef;
  if (AElement <> nil) and AElement.GetAttribute(AName, V) then
  begin
    Val(Trim(V), Result, Code);
    if Code <> 0 then
      Result := ADef;
  end;
end;

function ParseSvgNumberList(const S: string; const AMax: Integer): TArray<Double>;
var
  I, Start: Integer;
  Cur: string;
  Code: Integer;
  N: Double;
begin
  Result := nil;
  I := 1;
  while I <= Length(S) do
  begin
    while (I <= Length(S)) and CharInSet(S[I], [' ', #9, #10, #13, ',']) do
      Inc(I);
    if I > Length(S) then
      Break;
    Start := I;
    if (S[I] = '-') or (S[I] = '+') then
      Inc(I);
    while (I <= Length(S)) and CharInSet(S[I], ['0'..'9', '.', 'e', 'E']) do
    begin
      if ((S[I] = 'e') or (S[I] = 'E')) and (I < Length(S)) and ((S[I + 1] = '-') or (S[I + 1] = '+')) then
        Inc(I);
      Inc(I);
    end;
    Cur := Copy(S, Start, I - Start);
    Val(Cur, N, Code);
    if Code = 0 then
    begin
      SetLength(Result, Length(Result) + 1);
      Result[High(Result)] := N;
      if Length(Result) >= AMax then
        Break;
    end;
  end;
end;

function ParseSvgTransform(const S: string): TGpMatrix;
// translate/scale/rotate/skewX/skewY/matrix (37.j staged subset)
var
  Rest, Name, ArgStr: string;
  I, ArgsEnd: Integer;
  Nums: TArray<Double>;
  M: TGpMatrix;
  AngleRad: Double;
begin
  Result := TGpMatrix.Identity;
  Rest := Trim(S);
  while Rest <> '' do
  begin
    I := Pos('(', Rest);
    if I = 0 then
      Break;
    Name := LowerCase(Trim(Copy(Rest, 1, I - 1)));
    ArgsEnd := Pos(')', Copy(Rest, I, MaxInt));
    if ArgsEnd = 0 then
      Break;
    ArgStr := Copy(Rest, I + 1, ArgsEnd - 2);
    Nums := ParseSvgNumberList(ArgStr, 6);
    M := TGpMatrix.Identity;
    if Name = 'translate' then
    begin
      if Length(Nums) >= 1 then
        M := TGpMatrix.Translation(Nums[0], 0);
      if Length(Nums) >= 2 then
        M := TGpMatrix.Translation(Nums[0], Nums[1]);
    end
    else if Name = 'scale' then
    begin
      if Length(Nums) >= 2 then
        M := TGpMatrix.Scaling(Nums[0], Nums[1])
      else if Length(Nums) >= 1 then
        M := TGpMatrix.Scaling(Nums[0]);
    end
    else if Name = 'rotate' then
    begin
      if Length(Nums) >= 1 then
      begin
        AngleRad := Nums[0] * Pi / 180;
        if Length(Nums) >= 3 then
          M := TGpMatrix.Translation(Nums[1], Nums[2]) * TGpMatrix.Rotation(AngleRad) *
            TGpMatrix.Translation(-Nums[1], -Nums[2])
        else
          M := TGpMatrix.Rotation(AngleRad);
      end;
    end
    else if Name = 'skewx' then
    begin
      if Length(Nums) >= 1 then
      begin
        M := TGpMatrix.Identity;
        M.C := Tan(Nums[0] * Pi / 180);
      end;
    end
    else if Name = 'skewy' then
    begin
      if Length(Nums) >= 1 then
      begin
        M := TGpMatrix.Identity;
        M.B := Tan(Nums[0] * Pi / 180);
      end;
    end
    else if Name = 'matrix' then
    begin
      if Length(Nums) >= 6 then
        M := TGpMatrix.Create(Nums[0], Nums[1], Nums[2], Nums[3], Nums[4], Nums[5]);
    end;
    Result := Result * M;
    Rest := Trim(Copy(Rest, I + ArgsEnd, MaxInt));
  end;
end;

procedure AppendSvgSampledPath(const AD: string; var APoints: TArray<TGpPointF>);

  procedure AddPt(const AX, AY: Double);
  begin
    SetLength(APoints, Length(APoints) + 1);
    APoints[High(APoints)] := TGpPointF.Create(AX, AY);
  end;

  function CubicAt(const P0, P1, P2, P3, T: Double): Double;
  var
    U: Double;
  begin
    U := 1 - T;
    Result := U * U * U * P0 + 3 * U * U * T * P1 + 3 * U * T * T * P2 + T * T * T * P3;
  end;

  function QuadAt(const P0, P1, P2, T: Double): Double;
  var
    U: Double;
  begin
    U := 1 - T;
    Result := U * U * P0 + 2 * U * T * P1 + T * T * P2;
  end;

  procedure SampleCubic(const X1, Y1, X2, Y2, X3, Y3: Double; var CX, CY: Double);
  var
    SX, SY: Double;
    K: Integer;
  begin
    SX := CX;
    SY := CY;
    for K := 1 to 12 do
    begin
      AddPt(CubicAt(SX, X1, X2, X3, K / 12), CubicAt(SY, Y1, Y2, Y3, K / 12));
    end;
    CX := X3;
    CY := Y3;
  end;

  procedure SampleQuad(const X1, Y1, X2, Y2: Double; var CX, CY: Double);
  var
    SX, SY: Double;
    K: Integer;
  begin
    SX := CX;
    SY := CY;
    for K := 1 to 8 do
    begin
      AddPt(QuadAt(SX, X1, X2, K / 8), QuadAt(SY, Y1, Y2, K / 8));
    end;
    CX := X2;
    CY := Y2;
  end;

var
  I: Integer;
  Cmd: Char;
  Rel: Boolean;
  CX, CY, StartX, StartY: Double;
  PrevCtrlX, PrevCtrlY: Double;
  HasPrevCtrlCubic, HasPrevCtrlQuad: Boolean;
  Nums: TArray<Double>;
  X1, Y1, X2, Y2, X3, Y3: Double;

  function ReadNums(const ACount: Integer): Boolean;
  var
    Start: Integer;
    Cur: string;
    Code: Integer;
    N: Double;
  begin
    Result := False;
    SetLength(Nums, 0);
    while Length(Nums) < ACount do
    begin
      while (I <= Length(AD)) and CharInSet(AD[I], [' ', #9, #10, #13, ',']) do
        Inc(I);
      if I > Length(AD) then
        Exit;
      if CharInSet(AD[I], ['A'..'Z', 'a'..'z']) then
        Exit; // next command reached with args missing (malformed)
      Start := I;
      if (AD[I] = '-') or (AD[I] = '+') then
        Inc(I);
      var SeenDot := False;
      while (I <= Length(AD)) and CharInSet(AD[I], ['0'..'9', '.', 'e', 'E']) do
      begin
        if AD[I] = '.' then
        begin
          if SeenDot then
            Break;
          SeenDot := True;
        end;
        if ((AD[I] = 'e') or (AD[I] = 'E')) and (I < Length(AD)) and ((AD[I + 1] = '-') or (AD[I + 1] = '+')) then
          Inc(I);
        Inc(I);
      end;
      Cur := Copy(AD, Start, I - Start);
      Val(Cur, N, Code);
      if Code <> 0 then
        Exit;
      SetLength(Nums, Length(Nums) + 1);
      Nums[High(Nums)] := N;
    end;
    Result := True;
  end;

  procedure AbsPt(var AX, AY: Double);
  begin
    if Rel then
    begin
      AX := CX + AX;
      AY := CY + AY;
    end;
  end;

begin
  I := 1;
  CX := 0;
  CY := 0;
  StartX := 0;
  StartY := 0;
  Cmd := 'M';
  Rel := False;
  HasPrevCtrlCubic := False;
  HasPrevCtrlQuad := False;
  PrevCtrlX := 0;
  PrevCtrlY := 0;
  while I <= Length(AD) do
  begin
    while (I <= Length(AD)) and CharInSet(AD[I], [' ', #9, #10, #13, ',']) do
      Inc(I);
    if I > Length(AD) then
      Break;
    if CharInSet(AD[I], ['A'..'Z', 'a'..'z']) then
    begin
      Cmd := AD[I];
      Rel := CharInSet(Cmd, ['a'..'z']);
      Inc(I);
      if (Cmd = 'Z') or (Cmd = 'z') then
      begin
        AddPt(StartX, StartY);
        CX := StartX;
        CY := StartY;
        HasPrevCtrlCubic := False;
        HasPrevCtrlQuad := False;
        Continue;
      end;
    end;
    case Cmd of
      'm','M':
        begin
          if not ReadNums(2) then Break;
          AbsPt(Nums[0], Nums[1]);
          CX := Nums[0];
          CY := Nums[1];
          StartX := CX;
          StartY := CY;
          AddPt(CX, CY);
          if Rel then
            Cmd := 'l'
          else
            Cmd := 'L';
          HasPrevCtrlCubic := False;
          HasPrevCtrlQuad := False;
        end;
      'l','L':
        begin
          if not ReadNums(2) then Break;
          AbsPt(Nums[0], Nums[1]);
          CX := Nums[0];
          CY := Nums[1];
          AddPt(CX, CY);
          HasPrevCtrlCubic := False;
          HasPrevCtrlQuad := False;
        end;
      'h','H':
        begin
          if not ReadNums(1) then Break;
          if Rel then
            CX := CX + Nums[0]
          else
            CX := Nums[0];
          AddPt(CX, CY);
          HasPrevCtrlCubic := False;
          HasPrevCtrlQuad := False;
        end;
      'v','V':
        begin
          if not ReadNums(1) then Break;
          if Rel then
            CY := CY + Nums[0]
          else
            CY := Nums[0];
          AddPt(CX, CY);
          HasPrevCtrlCubic := False;
          HasPrevCtrlQuad := False;
        end;
      'c','C':
        begin
          if not ReadNums(6) then Break;
          X1 := Nums[0]; Y1 := Nums[1];
          X2 := Nums[2]; Y2 := Nums[3];
          X3 := Nums[4]; Y3 := Nums[5];
          if Rel then
          begin
            X1 := CX + X1; Y1 := CY + Y1;
            X2 := CX + X2; Y2 := CY + Y2;
            X3 := CX + X3; Y3 := CY + Y3;
          end;
          SampleCubic(X1, Y1, X2, Y2, X3, Y3, CX, CY);
          PrevCtrlX := X2;
          PrevCtrlY := Y2;
          HasPrevCtrlCubic := True;
          HasPrevCtrlQuad := False;
        end;
      's','S':
        begin
          if not ReadNums(4) then Break;
          X2 := Nums[0]; Y2 := Nums[1];
          X3 := Nums[2]; Y3 := Nums[3];
          if Rel then
          begin
            X2 := CX + X2; Y2 := CY + Y2;
            X3 := CX + X3; Y3 := CY + Y3;
          end;
          if HasPrevCtrlCubic then
            X1 := 2 * CX - PrevCtrlX
          else
            X1 := CX;
          if HasPrevCtrlCubic then
            Y1 := 2 * CY - PrevCtrlY
          else
            Y1 := CY;
          SampleCubic(X1, Y1, X2, Y2, X3, Y3, CX, CY);
          PrevCtrlX := X2;
          PrevCtrlY := Y2;
          HasPrevCtrlCubic := True;
          HasPrevCtrlQuad := False;
        end;
      'q','Q':
        begin
          if not ReadNums(4) then Break;
          X1 := Nums[0]; Y1 := Nums[1];
          X2 := Nums[2]; Y2 := Nums[3];
          if Rel then
          begin
            X1 := CX + X1; Y1 := CY + Y1;
            X2 := CX + X2; Y2 := CY + Y2;
          end;
          SampleQuad(X1, Y1, X2, Y2, CX, CY);
          PrevCtrlX := X1;
          PrevCtrlY := Y1;
          HasPrevCtrlQuad := True;
          HasPrevCtrlCubic := False;
        end;
      't','T':
        begin
          if not ReadNums(2) then Break;
          X2 := Nums[0]; Y2 := Nums[1];
          if Rel then
          begin
            X2 := CX + X2;
            Y2 := CY + Y2;
          end;
          if HasPrevCtrlQuad then
            X1 := 2 * CX - PrevCtrlX
          else
            X1 := CX;
          if HasPrevCtrlQuad then
            Y1 := 2 * CY - PrevCtrlY
          else
            Y1 := CY;
          SampleQuad(X1, Y1, X2, Y2, CX, CY);
          PrevCtrlX := X1;
          PrevCtrlY := Y1;
          HasPrevCtrlQuad := True;
          HasPrevCtrlCubic := False;
        end;
      'a','A':
        begin
          // staged: arc contributes its endpoint only (bulge ignored)
          if not ReadNums(7) then Break;
          X1 := Nums[5];
          Y1 := Nums[6];
          AbsPt(X1, Y1);
          CX := X1;
          CY := Y1;
          AddPt(CX, CY);
          HasPrevCtrlCubic := False;
          HasPrevCtrlQuad := False;
        end;
    else
      Break;
    end;
  end;
end;

function LayoutSvgChildren(const ABox: TGpBox; const AContentX, AContentY, AContentW, ADefiniteH: Double): Double;
// 37.j staged: viewBox mapping (preserveAspectRatio meet/none staged),
// transform accumulation through groups, shape bounds + paint points.
var
  ViewBox: array[0..3] of Double;
  HasVB: Boolean;
  VBW, VBH, ContentH, SX, SY, OffX, OffY: Double;
  PAR: string;
  El: TGpElement;

  procedure WalkShape(const AB: TGpBox; const AAccum: TGpMatrix);
  var
    Tag: string;
    M: TGpMatrix;
    LocalPts, WorldPts: TArray<TGpPointF>;
    MinX, MinY, MaxX, MaxY: Double;
    I: Integer;
    P: TGpPointF;
    X, Y, Wd, Ht, CXv, CYv, Rv: Double;
    Nums: TArray<Double>;
    DStr: string;

    procedure AddLocal(const AX, AY: Double);
    begin
      SetLength(LocalPts, Length(LocalPts) + 1);
      LocalPts[High(LocalPts)] := TGpPointF.Create(AX, AY);
    end;

  begin
    Tag := ElemTagLower(AB.Element);
    if (Tag = 'defs') or (Tag = 'title') or (Tag = 'desc') or (Tag = 'linearGradient') or
      (Tag = 'radialGradient') or (Tag = 'stop') then
      Exit;
    M := AAccum;
    if AB.Element <> nil then
    begin
      var Tr: string;
      if AB.Element.GetAttribute('transform', Tr) then
        M := AAccum * ParseSvgTransform(Tr);
    end;
    LocalPts := nil;
    if AB.Element <> nil then
    begin
      if Tag = 'rect' then
      begin
        X := SvgAttrFloat(AB.Element, 'x', 0);
        Y := SvgAttrFloat(AB.Element, 'y', 0);
        Wd := SvgAttrFloat(AB.Element, 'width', 0);
        Ht := SvgAttrFloat(AB.Element, 'height', 0);
        AddLocal(X, Y);
        AddLocal(X + Wd, Y);
        AddLocal(X, Y + Ht);
        AddLocal(X + Wd, Y + Ht);
      end
      else if Tag = 'circle' then
      begin
        CXv := SvgAttrFloat(AB.Element, 'cx', 0);
        CYv := SvgAttrFloat(AB.Element, 'cy', 0);
        Rv := SvgAttrFloat(AB.Element, 'r', 0);
        AddLocal(CXv - Rv, CYv);
        AddLocal(CXv + Rv, CYv);
        AddLocal(CXv, CYv - Rv);
        AddLocal(CXv, CYv + Rv);
      end
      else if Tag = 'ellipse' then
      begin
        CXv := SvgAttrFloat(AB.Element, 'cx', 0);
        CYv := SvgAttrFloat(AB.Element, 'cy', 0);
        AddLocal(CXv - SvgAttrFloat(AB.Element, 'rx', 0), CYv);
        AddLocal(CXv + SvgAttrFloat(AB.Element, 'rx', 0), CYv);
        AddLocal(CXv, CYv - SvgAttrFloat(AB.Element, 'ry', 0));
        AddLocal(CXv, CYv + SvgAttrFloat(AB.Element, 'ry', 0));
      end
      else if Tag = 'line' then
      begin
        AddLocal(SvgAttrFloat(AB.Element, 'x1', 0), SvgAttrFloat(AB.Element, 'y1', 0));
        AddLocal(SvgAttrFloat(AB.Element, 'x2', 0), SvgAttrFloat(AB.Element, 'y2', 0));
      end
      else if (Tag = 'polyline') or (Tag = 'polygon') then
      begin
        var PtsStr: string;
        if AB.Element.GetAttribute('points', PtsStr) then
        begin
          Nums := ParseSvgNumberList(PtsStr, 100000);
          for I := 0 to (Length(Nums) div 2) - 1 do
            AddLocal(Nums[I * 2], Nums[I * 2 + 1]);
        end;
      end
      else if Tag = 'path' then
      begin
        if AB.Element.GetAttribute('d', DStr) then
          AppendSvgSampledPath(DStr, LocalPts);
      end;
    end;
    if Length(LocalPts) > 0 then
    begin
      WorldPts := nil;
      MinX := 0;
      MinY := 0;
      MaxX := 0;
      MaxY := 0;
      for I := 0 to High(LocalPts) do
      begin
        P := M.TransformPoint(LocalPts[I]);
        P.X := AContentX + OffX + (P.X - ViewBox[0]) * SX;
        P.Y := AContentY + OffY + (P.Y - ViewBox[1]) * SY;
        SetLength(WorldPts, Length(WorldPts) + 1);
        WorldPts[High(WorldPts)] := P;
        if I = 0 then
        begin
          MinX := P.X;
          MaxX := P.X;
          MinY := P.Y;
          MaxY := P.Y;
        end
        else
        begin
          if P.X < MinX then MinX := P.X;
          if P.X > MaxX then MaxX := P.X;
          if P.Y < MinY then MinY := P.Y;
          if P.Y > MaxY then MaxY := P.Y;
        end;
      end;
      AB.FSvgPoints := WorldPts;
      AB.FRect := TGpLayoutRect.Create(MinX, MinY, MaxX - MinX, MaxY - MinY);
    end
    else
      AB.FRect := TGpLayoutRect.Create(AContentX, AContentY, 0, 0);
    for I := 0 to AB.ChildCount - 1 do
      WalkShape(AB.Child(I), M);
  end;

var
  CI: Integer;
begin
  Result := 0;
  El := ABox.Element;
  ViewBox[0] := 0;
  ViewBox[1] := 0;
  ViewBox[2] := AContentW;
  ViewBox[3] := Max(ADefiniteH, 0);
  HasVB := False;
  if El <> nil then
  begin
    var VBStr: string;
    if El.GetAttribute('viewBox', VBStr) then
    begin
      var VBNums := ParseSvgNumberList(VBStr, 4);
      if Length(VBNums) = 4 then
      begin
        ViewBox[0] := VBNums[0];
        ViewBox[1] := VBNums[1];
        ViewBox[2] := VBNums[2];
        ViewBox[3] := VBNums[3];
        HasVB := (ViewBox[2] > 0) and (ViewBox[3] > 0);
      end;
    end;
    if El.GetAttribute('preserveAspectRatio', PAR) then
      PAR := LowerCase(Trim(PAR))
    else
      PAR := '';
  end;
  VBW := ViewBox[2];
  VBH := ViewBox[3];
  if VBW <= 0 then
    VBW := 1;
  if VBH <= 0 then
    VBH := VBW;
  ContentH := ADefiniteH;
  if ContentH < 0 then
    ContentH := VBH;
  if HasVB then
  begin
    if Pos('none', PAR) > 0 then
    begin
      SX := AContentW / VBW;
      SY := ContentH / VBH;
      OffX := 0;
      OffY := 0;
    end
    else
    begin
      SX := AContentW / VBW;
      SY := ContentH / VBH;
      if SY < SX then
        SX := SY
      else
        SY := SX;
      OffX := 0;
      OffY := 0;
      if Pos('xmax', PAR) > 0 then
        OffX := AContentW - VBW * SX
      else if Pos('xmid', PAR) > 0 then
        OffX := (AContentW - VBW * SX) / 2;
      if Pos('ymax', PAR) > 0 then
        OffY := ContentH - VBH * SY
      else if Pos('ymid', PAR) > 0 then
        OffY := (ContentH - VBH * SY) / 2;
      // default alignment is xMidYMid when unspecified
      if PAR = '' then
      begin
        OffX := (AContentW - VBW * SX) / 2;
        OffY := (ContentH - VBH * SY) / 2;
      end;
    end;
  end
  else
  begin
    SX := 1;
    SY := 1;
    OffX := 0;
    OffY := 0;
    ViewBox[0] := 0;
    ViewBox[1] := 0;
  end;
  for CI := 0 to ABox.ChildCount - 1 do
    WalkShape(ABox.Child(CI), TGpMatrix.Identity);
end;

function HEdges(const AStyle: TGpComputedStyle): Double; forward;
function VEdges(const AStyle: TGpComputedStyle): Double; forward;

function LayoutBoxInternal(const ABox: TGpBox; const AContainingWidth, AX, AY: Double;
  const AForcedContentW, AForcedContentH: Double; const AHasForcedW, AHasForcedH: Boolean;
  const AIsRoot: Boolean = False; const AContainingHeight: Double = -1): TGpLayoutRect; forward;

// ---------- 37.h tables (staged auto + fixed) ----------

function LayoutTableChildren(const ABox: TGpBox; const AContentX, AContentY, AContentW, ADefiniteH: Double): Double;

  function CellOuterPrefW(const ACell: TGpBox): Double;
  var
    S: TGpComputedStyle;
    DW: Double;
    I: Integer;
    ChildBox: TGpBox;
    ChildPref, Best: Double;
  begin
    S := ACell.Style;
    DW := WidthPx(S, 'width', AContentW, -1);
    if DW >= 0 then
    begin
      // DW is the declared width (content-box: add edges; border-box: as-is)
      Result := DW + HEdges(S);
      if AsciiLower(Trim(S.GetPropertyValue('box-sizing'))) = 'border-box' then
        Result := DW;
      Exit;
    end;
    Best := 0;
    for I := 0 to ACell.ChildCount - 1 do
    begin
      ChildBox := ACell.Child(I);
      ChildPref := WidthPx(ChildBox.Style, 'width', AContentW, -1);
      if ChildPref < 0 then
      begin
        if ChildBox.Kind = gpBoxInlineText then
          ChildPref := Length(ChildBox.FText) * 0.5 * FontSizeOf(ChildBox.Style)
        else
          ChildPref := 0;
      end;
      ChildPref := ChildPref + HEdges(ChildBox.Style);
      if ChildPref > Best then
        Best := ChildPref;
    end;
    Result := Best + HEdges(S);
  end;

var
  RowCells: TArray<TArray<TGpBox>>;
  RowBoxes: TArray<TGpBox>;
  Captions: TArray<TGpBox>;
  I, J, K: Integer;
  ChildBox, RowBox: TGpBox;
  PlainCells: TArray<TGpBox>;
  ColCount, RowCount: Integer;
  CellCol, CellRow, CellColSpan, CellRowSpan: TArray<Integer>;
  CellFlat: TArray<TGpBox>;
  Occupied: TArray<TArray<Boolean>>;
  ColW: TArray<Double>;
  ColKnown: TArray<Boolean>;
  BS: Double;
  FixedLayout: Boolean;
  AvailCols, SumW: Double;
  Y: Double;
  RowH: TArray<Double>;
  R: TGpLayoutRect;
  CellW, CellX, ContentCellW: Double;
  SpanH: Double;

  procedure EnsureOccupied(const AR, AC: Integer);
  begin
    while Length(Occupied) <= AR do
    begin
      SetLength(Occupied, Length(Occupied) + 1);
      SetLength(Occupied[High(Occupied)], 1024);
    end;
    if AC >= Length(Occupied[AR]) then
      SetLength(Occupied[AR], AC + 1);
  end;

  function CellsFree(const AR, AC, ARSpan, ACSpan: Integer): Boolean;
  var
    DI, DJ: Integer;
  begin
    Result := True;
    for DI := AR to AR + ARSpan - 1 do
    begin
      if DI >= Length(Occupied) then
        Break;
      for DJ := AC to AC + ACSpan - 1 do
        if (DJ < Length(Occupied[DI])) and Occupied[DI][DJ] then
          Exit(False);
    end;
  end;

  procedure OccupyCells(const AR, AC, ARSpan, ACSpan: Integer);
  var
    DI, DJ: Integer;
  begin
    EnsureOccupied(AR + ARSpan - 1, AC + ACSpan - 1);
    for DI := AR to AR + ARSpan - 1 do
    begin
      EnsureOccupied(DI, AC + ACSpan - 1);
      for DJ := AC to AC + ACSpan - 1 do
        Occupied[DI][DJ] := True;
    end;
  end;

  function SpanAttr(const ACell: TGpBox; const AName: string): Integer;
  var
    V: string;
    Code: Integer;
    N: Double;
  begin
    Result := 1;
    if (ACell.Element <> nil) and ACell.Element.GetAttribute(AName, V) then
    begin
      Val(Trim(V), N, Code);
      if (Code = 0) and (N >= 1) then
        Result := Trunc(N);
    end;
  end;

begin
  Result := 0;
  RowCells := nil;
  RowBoxes := nil;
  Captions := nil;
  PlainCells := nil;
  // collect captions / rows / row groups / bare cells (staged anonymous rows)
  for I := 0 to ABox.ChildCount - 1 do
  begin
    ChildBox := ABox.Child(I);
    if (StyleLowerOf(ChildBox.Style, 'display') = 'table-caption') or
      (ElemTagLower(ChildBox.Element) = 'caption') then
    begin
      SetLength(Captions, Length(Captions) + 1);
      Captions[High(Captions)] := ChildBox;
      Continue;
    end;
    if ChildBox.Kind = gpBoxTableRowGroup then
    begin
      for J := 0 to ChildBox.ChildCount - 1 do
        if ChildBox.Child(J).Kind = gpBoxTableRow then
        begin
          RowBox := ChildBox.Child(J);
          SetLength(RowBoxes, Length(RowBoxes) + 1);
          RowBoxes[High(RowBoxes)] := RowBox;
          SetLength(RowCells, Length(RowCells) + 1);
          RowCells[High(RowCells)] := nil;
          for K := 0 to RowBox.ChildCount - 1 do
            if RowBox.Child(K).Kind = gpBoxTableCell then
            begin
              SetLength(RowCells[High(RowCells)], Length(RowCells[High(RowCells)]) + 1);
              RowCells[High(RowCells)][High(RowCells[High(RowCells)])] := RowBox.Child(K);
            end;
        end;
      Continue;
    end;
    if ChildBox.Kind = gpBoxTableRow then
    begin
      RowBox := ChildBox;
      SetLength(RowBoxes, Length(RowBoxes) + 1);
      RowBoxes[High(RowBoxes)] := RowBox;
      SetLength(RowCells, Length(RowCells) + 1);
      RowCells[High(RowCells)] := nil;
      for K := 0 to RowBox.ChildCount - 1 do
        if RowBox.Child(K).Kind = gpBoxTableCell then
        begin
          SetLength(RowCells[High(RowCells)], Length(RowCells[High(RowCells)]) + 1);
          RowCells[High(RowCells)][High(RowCells[High(RowCells)])] := RowBox.Child(K);
        end;
      Continue;
    end;
    if ChildBox.Kind = gpBoxTableCell then
    begin
      SetLength(PlainCells, Length(PlainCells) + 1);
      PlainCells[High(PlainCells)] := ChildBox;
    end;
  end;
  if Length(PlainCells) > 0 then
  begin
    SetLength(RowBoxes, Length(RowBoxes) + 1);
    RowBoxes[High(RowBoxes)] := nil; // implicit row without a row box
    SetLength(RowCells, Length(RowCells) + 1);
    RowCells[High(RowCells)] := PlainCells;
  end;
  BS := PxVal(ABox.Style, 'border-spacing', 0);
  Y := AContentY;
  for I := 0 to High(Captions) do
  begin
    R := LayoutBoxInternal(Captions[I], AContentW, AContentX, Y, 0, 0, False, False, False, ADefiniteH);
    Y := R.Top + R.Height + PxVal(Captions[I].Style, 'margin-bottom', 0);
  end;
  if Length(RowCells) = 0 then
  begin
    Result := Y - AContentY;
    Exit;
  end;
  // placement (left-to-right, first free column per row)
  CellFlat := nil;
  CellCol := nil;
  CellRow := nil;
  CellColSpan := nil;
  CellRowSpan := nil;
  Occupied := nil;
  ColCount := 0;
  RowCount := Length(RowCells);
  for I := 0 to High(RowCells) do
    for J := 0 to High(RowCells[I]) do
    begin
      var Cell := RowCells[I][J];
      var CS := SpanAttr(Cell, 'colspan');
      var RS := SpanAttr(Cell, 'rowspan');
      var CC := 0;
      while not CellsFree(I, CC, RS, CS) do
        Inc(CC);
      SetLength(CellFlat, Length(CellFlat) + 1);
      CellFlat[High(CellFlat)] := Cell;
      SetLength(CellCol, Length(CellCol) + 1);
      CellCol[High(CellCol)] := CC;
      SetLength(CellRow, Length(CellRow) + 1);
      CellRow[High(CellRow)] := I;
      SetLength(CellColSpan, Length(CellColSpan) + 1);
      CellColSpan[High(CellColSpan)] := CS;
      SetLength(CellRowSpan, Length(CellRowSpan) + 1);
      CellRowSpan[High(CellRowSpan)] := RS;
      OccupyCells(I, CC, RS, CS);
      if CC + CS > ColCount then
        ColCount := CC + CS;
      if I + RS > RowCount then
        RowCount := I + RS;
    end;
  if ColCount = 0 then
  begin
    Result := Y - AContentY;
    Exit;
  end;
  SetLength(ColW, ColCount);
  SetLength(ColKnown, ColCount);
  FixedLayout := StyleLowerOf(ABox.Style, 'table-layout') = 'fixed';
  AvailCols := AContentW - BS * (ColCount + 1);
  if AvailCols < 0 then
    AvailCols := 0;
  if FixedLayout then
  begin
    // widths from first-row cells only (spec fixed layout)
    for I := 0 to High(CellFlat) do
    begin
      if CellRow[I] <> 0 then
        Continue;
      var DW2 := WidthPx(CellFlat[I].Style, 'width', AContentW, -1);
      if DW2 < 0 then
        Continue;
      var OuterW2 := DW2;
      if AsciiLower(Trim(CellFlat[I].Style.GetPropertyValue('box-sizing'))) <> 'border-box' then
        OuterW2 := DW2 + HEdges(CellFlat[I].Style);
      for K := CellCol[I] to CellCol[I] + CellColSpan[I] - 1 do
        if not ColKnown[K] then
        begin
          ColW[K] := OuterW2 / CellColSpan[I];
          ColKnown[K] := True;
        end;
    end;
    SumW := 0;
    var UnknownCount := 0;
    for I := 0 to ColCount - 1 do
    begin
      if ColKnown[I] then
        SumW := SumW + ColW[I]
      else
        Inc(UnknownCount);
    end;
    if UnknownCount > 0 then
    begin
      var Share := (AvailCols - SumW) / UnknownCount;
      if Share < 0 then
        Share := 0;
      for I := 0 to ColCount - 1 do
        if not ColKnown[I] then
          ColW[I] := Share;
    end
    else if SumW > 0 then
    begin
      // all specified: scale proportionally to the available width (staged)
      var Scale := AvailCols / SumW;
      for I := 0 to ColCount - 1 do
        ColW[I] := ColW[I] * Scale;
    end;
  end
  else
  begin
    for I := 0 to High(CellFlat) do
    begin
      var Pref := CellOuterPrefW(CellFlat[I]) / CellColSpan[I];
      for K := CellCol[I] to CellCol[I] + CellColSpan[I] - 1 do
        if Pref > ColW[K] then
          ColW[K] := Pref;
    end;
    SumW := 0;
    for I := 0 to ColCount - 1 do
      SumW := SumW + ColW[I];
    if (SumW > 0) and (AvailCols > 0) then
    begin
      var Scale2 := AvailCols / SumW;
      for I := 0 to ColCount - 1 do
        ColW[I] := ColW[I] * Scale2;
    end
    else if SumW = 0 then
      for I := 0 to ColCount - 1 do
        ColW[I] := AvailCols / ColCount;
  end;
  // measure row heights
  SetLength(RowH, RowCount);
  for I := 0 to High(CellFlat) do
  begin
    CellW := 0;
    for K := CellCol[I] to CellCol[I] + CellColSpan[I] - 1 do
      CellW := CellW + ColW[K];
    if CellColSpan[I] > 1 then
      CellW := CellW + BS * (CellColSpan[I] - 1);
    CellX := AContentX + BS;
    for K := 0 to CellCol[I] - 1 do
      CellX := CellX + ColW[K] + BS;
    ContentCellW := CellW - HEdges(CellFlat[I].Style);
    if ContentCellW < 0 then
      ContentCellW := 0;
    R := LayoutBoxInternal(CellFlat[I], CellW, CellX, AContentY, ContentCellW, 0, True, False, False, ADefiniteH);
    var OuterH := R.Height + PxVal(CellFlat[I].Style, 'margin-top', 0) + PxVal(CellFlat[I].Style, 'margin-bottom', 0);
    var PerRow := OuterH / CellRowSpan[I];
    for K := CellRow[I] to CellRow[I] + CellRowSpan[I] - 1 do
      if PerRow > RowH[K] then
        RowH[K] := PerRow;
  end;
  // final placement
  Y := Y + BS;
  var RowY: TArray<Double>;
  SetLength(RowY, RowCount);
  for I := 0 to RowCount - 1 do
  begin
    RowY[I] := Y;
    Y := Y + RowH[I] + BS;
  end;
  for I := 0 to High(CellFlat) do
  begin
    CellW := 0;
    for K := CellCol[I] to CellCol[I] + CellColSpan[I] - 1 do
      CellW := CellW + ColW[K];
    if CellColSpan[I] > 1 then
      CellW := CellW + BS * (CellColSpan[I] - 1);
    SpanH := 0;
    for K := CellRow[I] to CellRow[I] + CellRowSpan[I] - 1 do
      SpanH := SpanH + RowH[K] + BS;
    if CellRowSpan[I] > 0 then
      SpanH := SpanH - BS;
    CellX := AContentX + BS;
    for K := 0 to CellCol[I] - 1 do
      CellX := CellX + ColW[K] + BS;
    ContentCellW := CellW - HEdges(CellFlat[I].Style);
    if ContentCellW < 0 then
      ContentCellW := 0;
    var ForcedCellH := SpanH - VEdges(CellFlat[I].Style);
    if ForcedCellH < 0 then
      ForcedCellH := 0;
    var AutoH := DeclaredHeightPx(CellFlat[I].Style) < 0;
    LayoutBoxInternal(CellFlat[I], CellW, CellX, RowY[CellRow[I]], ContentCellW, ForcedCellH, True, AutoH, False, ADefiniteH);
  end;
  for I := 0 to High(RowBoxes) do
    if RowBoxes[I] <> nil then
    begin
      // row box rect over its (possibly spanned) row band
      var BandTop := RowY[I];
      var BandH := RowH[I];
      RowBoxes[I].FRect := TGpLayoutRect.Create(AContentX, BandTop, AContentW, BandH);
    end;
  // row-group rects: union of contained row rects
  for I := 0 to ABox.ChildCount - 1 do
  begin
    ChildBox := ABox.Child(I);
    if ChildBox.Kind <> gpBoxTableRowGroup then
      Continue;
    var MinY2 := 0.0;
    var MaxY2 := 0.0;
    var HasAny := False;
    for J := 0 to ChildBox.ChildCount - 1 do
    begin
      var RR2 := ChildBox.Child(J).FRect;
      if not HasAny then
      begin
        MinY2 := RR2.Top;
        MaxY2 := RR2.Top + RR2.Height;
        HasAny := True;
      end
      else
      begin
        if RR2.Top < MinY2 then
          MinY2 := RR2.Top;
        if RR2.Top + RR2.Height > MaxY2 then
          MaxY2 := RR2.Top + RR2.Height;
      end;
    end;
    if HasAny then
      ChildBox.FRect := TGpLayoutRect.Create(AContentX, MinY2, AContentW, MaxY2 - MinY2);
  end;
  Result := Y - AContentY;
end;

// lay out ABox's children for flex / grid / multi-column containers and
// return the content height consumed (used when height is auto).
function LayoutFlexChildren(const ABox: TGpBox; const AContentX, AContentY, AContentW, ADefiniteH: Double): Double; forward;
function LayoutGridChildren(const ABox: TGpBox; const AContentX, AContentY, AContentW, ADefiniteH: Double): Double; forward;
function LayoutMulticolChildren(const ABox: TGpBox; const AContentX, AContentY, AContentW: Double): Double; forward;

procedure LayoutAbsPass(const ARoot: TGpBox; const AViewportW, AViewportH: Double); forward;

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
  const AIsRoot: Boolean = False; const AContainingHeight: Double = -1): TGpLayoutRect;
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
  MinW, MaxW, MinH, MaxH: Double;
  BorderBox: Boolean;
  Replaced: Boolean;
  MLAuto, MRAuto: Boolean;
  Remaining: Double;
  Relative: Boolean;
  OffX, OffY, BaseLeft, BaseTop, RW: Double;
  RUnshifted: TGpLayoutRect;
  DefH, KidsH: Double;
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
    Y0, RunH, LineBasisHeight: Double;
  begin
    if Length(InlineRun) = 0 then
      Exit;
    Y0 := CurY;
    if HasPending then
      Y0 := Y0 + PendingMB;
    LineBasisHeight := DefH;
    if ABox.Kind = gpBoxAnonymousBlock then
      LineBasisHeight := AContainingHeight;
    RunH := LayoutInlineRun(ABox, InlineRun, ContentX, Y0, ContentW, LineBasisHeight, FloatBand);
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
  Replaced := (ABox.Kind = gpBoxReplaced) or IsFrameElement(ABox.Element) or
    (ABox.Element is TGpHTMLImageElement);

  // width: declared px or fill containing width minus horizontal edges
  WidthDecl := (ABox.Kind <> gpBoxAnonymousBlock) and S.HasProperty('width') and (Trim(S.GetPropertyValue('width')) <> 'auto') and (Trim(S.GetPropertyValue('width')) <> '');
  if AHasForcedW then
    ContentW := AForcedContentW // 35.a/35.b: flex/grid item main/cell size (content box)
  else if Replaced then
  begin
    var RepW, RepH: Double;
    ReplacedContentSize(ABox, AContainingWidth, AContainingHeight, RepW, RepH);
    ContentW := RepW; // 37.c: CSS > attrs > intrinsic (already content-box adjusted)
  end
  else if WidthDecl then
  begin
    ContentW := WidthPx(S, 'width', AContainingWidth, 0);
    if BorderBox then
      ContentW := ContentW - PL - PR - BL - BR; // border-box: width = content + padding + border
  end
  else if ABox.Kind = gpBoxSvg then
  begin
    // 37.j: CSS width already handled above; attr, else 300 default
    var SvgWAttr: string;
    ContentW := 300;
    if (ABox.Element <> nil) and ABox.Element.GetAttribute('width', SvgWAttr) then
    begin
      SvgWAttr := Trim(SvgWAttr);
      if (Length(SvgWAttr) >= 2) and (SvgWAttr[Length(SvgWAttr)] = '%') then
      begin
        var SvgCode: Integer;
        var SvgN: Double;
        Val(Copy(SvgWAttr, 1, Length(SvgWAttr) - 1), SvgN, SvgCode);
        if SvgCode = 0 then
          ContentW := SvgN * AContainingWidth / 100;
      end
      else
      begin
        var SvgCode2: Integer;
        var SvgN2: Double;
        Val(SvgWAttr, SvgN2, SvgCode2);
        if SvgCode2 = 0 then
          ContentW := SvgN2;
      end;
    end;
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
  // 37.g: scroll containers shift their content by -scroll offset at
  // layout time (the box's own rect is unaffected).
  var BoxScroll := ABox.ContentScroll;
  ContentX := ContentX - BoxScroll.X;
  ContentY := ContentY - BoxScroll.Y;
  CurY := ContentY;

  // definite content height (declared px) for flex/grid distribution
  if AHasForcedH then
    DefH := AForcedContentH
  else
  begin
    DefH := HeightValuePx(S, AContainingHeight);
    if ABox.Kind = gpBoxAnonymousBlock then
      DefH := -1;
    if DefH >= 0 then
    begin
      if BorderBox then
        DefH := Max(0, DefH - PT - PB - BT - BB);
    end
    else if Replaced then
    begin
      var RepW2, RepH2: Double;
      ReplacedContentSize(ABox, AContainingWidth, AContainingHeight, RepW2, RepH2);
      DefH := RepH2;
    end
    else if ABox.Kind = gpBoxSvg then
      DefH := SvgAttrFloat(ABox.Element, 'height', 150); // 37.j attr or default
  end;

  if ABox.Kind = gpBoxFlex then
    KidsH := LayoutFlexChildren(ABox, ContentX, ContentY, ContentW, DefH)
  else if ABox.Kind = gpBoxGrid then
    KidsH := LayoutGridChildren(ABox, ContentX, ContentY, ContentW, DefH)
  else if ABox.Kind = gpBoxSvg then
    KidsH := LayoutSvgChildren(ABox, ContentX, ContentY, ContentW, DefH)
  else if (ABox.Kind = gpBoxTableWrapper) or (ABox.Kind = gpBoxTable) then
    KidsH := LayoutTableChildren(ABox, ContentX, ContentY, ContentW, DefH)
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
    if IsAbsPosBox(ChildBox) then
      Continue; // 37.f: laid in the root post-pass (LayoutAbsPass), out of flow
    if IsFloatedBox(ChildBox) then
    begin
      var Pend0 := 0.0;
      if HasPending then
        Pend0 := PendingMB;
      ChildR := LayoutBoxInternal(ChildBox, ContentW, ContentX, CurY + Pend0, 0, 0, False, False, False, DefH);
      FloatOuterW := ChildR.Width + PxVal(ChildBox.Style, 'margin-left', 0) +
        PxVal(ChildBox.Style, 'margin-right', 0);
      if AsciiLower(Trim(ChildBox.Style.GetPropertyValue('box-sizing'))) <> 'border-box' then
        FloatOuterW := FloatOuterW + BorderWidthPx(ChildBox.Style, 'left') + BorderWidthPx(ChildBox.Style, 'right');
      if StyleLowerOf(ChildBox.Style, 'float') = 'right' then
      begin
        LayoutBoxInternal(ChildBox, ContentW, ContentX + ContentW - FloatOuterW, CurY + Pend0, 0, 0, False, False, False, DefH);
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
      LayoutBoxInternal(ChildBox, AvailW2, AXPass, AYPass, 0, 0, False, False, False, DefH);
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
    ChildR := LayoutBoxInternal(ChildBox, AvailW2, AXPass, AYPass, 0, 0, False, False, False, DefH);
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

    end;
  end;

  if DefH >= 0 then
    ContentH := DefH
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
  if IsFrameElement(ABox.Element) then
    ABox.FFrameRect := TGpLayoutRect.Create(ABox.FRect.Left + PL, ABox.FRect.Top + PT,
      ContentW, ContentH);
  Result := RUnshifted; // flow uses unshifted normal-flow position
end;

procedure CollectAbsBoxes(const ABox: TGpBox; var AOut: TArray<TGpBox>);
var
  I: Integer;
begin
  if IsAbsPosBox(ABox) then
  begin
    SetLength(AOut, Length(AOut) + 1);
    AOut[High(AOut)] := ABox;
  end;
  for I := 0 to ABox.ChildCount - 1 do
    CollectAbsBoxes(ABox.Child(I), AOut);
end;

function PaddingBoxOf(const ABox: TGpBox): TGpLayoutRect;
// Containing block of an absolutely positioned descendant: the padding
// box of ABox from its final rect (repo rect semantics: width excludes
// borders unless border-box; height always includes borders).
var
  R: TGpLayoutRect;
  BL2, BR2, BT2, BB2, PW, PH: Double;
begin
  R := ABox.FRect;
  BL2 := BorderWidthPx(ABox.Style, 'left');
  BR2 := BorderWidthPx(ABox.Style, 'right');
  BT2 := BorderWidthPx(ABox.Style, 'top');
  BB2 := BorderWidthPx(ABox.Style, 'bottom');
  PW := R.Width;
  if AsciiLower(Trim(ABox.Style.GetPropertyValue('box-sizing'))) = 'border-box' then
    PW := PW - BL2 - BR2;
  PH := R.Height - BT2 - BB2;
  if PW < 0 then
    PW := 0;
  if PH < 0 then
    PH := 0;
  Result := TGpLayoutRect.Create(R.Left + BL2, R.Top + BT2, PW, PH);
end;

function InsetValuePx(const AValue: string; const ABasis: Double; out AVal: Double): Boolean;
var
  V: string;
  Code: Integer;
  N: Double;
begin
  AVal := 0;
  Result := False;
  V := Trim(AValue);
  if (V = '') or SameText(V, 'auto') then
    Exit;
  if (Pos('anchor(', AsciiLower(V)) > 0) then
    Exit; // handled by anchor resolution, not a plain inset
  if (Length(V) >= 2) and (V[Length(V)] = '%') then
  begin
    Val(Trim(Copy(V, 1, Length(V) - 1)), N, Code);
    if Code = 0 then
    begin
      AVal := N * ABasis / 100;
      Exit(True);
    end;
    Exit;
  end;
  if (Length(V) >= 2) and (Copy(AsciiLower(V), Length(V) - 1, 2) = 'px') then
    V := Trim(Copy(V, 1, Length(V) - 2));
  Val(V, N, Code);
  if Code = 0 then
  begin
    AVal := N;
    Exit(True);
  end;
end;

procedure LayoutAbsPass(const ARoot: TGpBox; const AViewportW, AViewportH: Double);
// 37.f: position:absolute/fixed boxes are laid out here, after the
// in-flow tree has final rects, against their containing block (nearest
// positioned ancestor's padding box, or the initial containing block =
// viewport staged as root width x root height). anchor(<side>) insets
// resolve against the sibling/ancestor anchor box (35.d carried over).
// Staged: no static-position calculation (missing insets fall back to
// the containing block origin), fixed uses the staged viewport, sticky
// stays in flow (scroll-driven offsets are later).
var
  AbsBoxes: TArray<TGpBox>;
  I, J: Integer;
  B, Anc: TGpBox;
  CB, Viewport: TGpLayoutRect;
  MeasureR: TGpLayoutRect;
  ML2, BL2, MT2, BT2, OuterW, OuterH: Double;
  LeftV, RightV, TopV, BottomV: Double;
  HasLeft, HasRight, HasTop, HasBottom: Boolean;
  StretchW, StretchH: Boolean;
  ContentW, ContentH: Double;
  Side: string;
  ExtraPx, AXF, AYF: Double;
  AnchorBox: TGpBox;
  WantName, AnchorName: string;
  ParentBox: TGpBox;
begin
  if ARoot = nil then
    Exit;
  AbsBoxes := nil;
  CollectAbsBoxes(ARoot, AbsBoxes);
  if AViewportH >= 0 then
    Viewport := TGpLayoutRect.Create(0, 0, AViewportW, AViewportH)
  else
    Viewport := TGpLayoutRect.Create(0, 0, AViewportW, ARoot.FRect.Height);
  for I := 0 to High(AbsBoxes) do
  begin
    B := AbsBoxes[I];
    if StyleLowerOf(B.Style, 'position') = 'fixed' then
      CB := Viewport
    else
    begin
      CB := Viewport;
      Anc := B.ParentBox;
      while Anc <> nil do
      begin
        if (Anc.Element <> nil) and (StyleLowerOf(Anc.Style, 'position') <> 'static') then
        begin
          var Scroll := Anc.ContentScroll;
          CB := PaddingBoxOf(Anc).Offset(-Scroll.X, -Scroll.Y);
          Break;
        end;
        Anc := Anc.ParentBox;
      end;
    end;
    // anchor box: sibling first (position-anchor name or first named
    // sibling), then a named ancestor box itself (staged default anchor)
    AnchorBox := nil;
    ParentBox := B.ParentBox;
    WantName := Trim(B.Style.GetPropertyValue('position-anchor'));
    if SameText(WantName, 'auto') then
      WantName := '';
    if ParentBox <> nil then
      for J := 0 to ParentBox.ChildCount - 1 do
      begin
        if ParentBox.Child(J) = B then
          Continue;
        AnchorName := Trim(ParentBox.Child(J).Style.GetPropertyValue('anchor-name'));
        if (AnchorName = '') or SameText(AnchorName, 'none') then
          Continue;
        if (WantName <> '') and (AnchorName <> WantName) then
          Continue;
        AnchorBox := ParentBox.Child(J);
        Break;
      end;
    if AnchorBox = nil then
    begin
      Anc := ParentBox;
      while Anc <> nil do
      begin
        AnchorName := Trim(Anc.Style.GetPropertyValue('anchor-name'));
        if (AnchorName <> '') and (not SameText(AnchorName, 'none')) and
          ((WantName = '') or (AnchorName = WantName)) then
        begin
          AnchorBox := Anc;
          Break;
        end;
        Anc := Anc.ParentBox;
      end;
    end;
    HasLeft := InsetValuePx(B.Style.GetPropertyValue('left'), CB.Width, LeftV);
    HasRight := InsetValuePx(B.Style.GetPropertyValue('right'), CB.Width, RightV);
    HasTop := InsetValuePx(B.Style.GetPropertyValue('top'), CB.Height, TopV);
    HasBottom := InsetValuePx(B.Style.GetPropertyValue('bottom'), CB.Height, BottomV);
    var WidthValue := StyleLowerOf(B.Style, 'width');
    var HeightValue := StyleLowerOf(B.Style, 'height');
    var CanStretch := not (IsReplacedElement(B.Element) or IsFrameElement(B.Element));
    StretchW := CanStretch and HasLeft and HasRight and ((WidthValue = '') or (WidthValue = 'auto'));
    StretchH := CanStretch and HasTop and HasBottom and ((HeightValue = '') or (HeightValue = 'auto'));
    ContentW := Max(0, CB.Width - LeftV - RightV - HEdges(B.Style));
    ContentH := Max(0, CB.Height - TopV - BottomV - VEdges(B.Style));
    MeasureR := LayoutBoxInternal(B, CB.Width, CB.Left, CB.Top, ContentW, ContentH,
      StretchW, StretchH, False, CB.Height);
    ML2 := PxVal(B.Style, 'margin-left', 0);
    BL2 := BorderWidthPx(B.Style, 'left');
    MT2 := PxVal(B.Style, 'margin-top', 0);
    BT2 := BorderWidthPx(B.Style, 'top');
    OuterW := MeasureR.Width + ML2 + PxVal(B.Style, 'margin-right', 0);
    if AsciiLower(Trim(B.Style.GetPropertyValue('box-sizing'))) <> 'border-box' then
      OuterW := OuterW + BL2 + BorderWidthPx(B.Style, 'right');
    OuterH := MeasureR.Height + MT2 + PxVal(B.Style, 'margin-bottom', 0);
    AXF := CB.Left;
    AYF := CB.Top;
    if (AnchorBox <> nil) and ParseAnchorCall(B.Style.GetPropertyValue('left'), Side, ExtraPx) then
      AXF := AnchorCoordX(AnchorBox.FRect, Side) + ExtraPx - ML2 - BL2
    else if (AnchorBox <> nil) and ParseAnchorCall(B.Style.GetPropertyValue('right'), Side, ExtraPx) then
      AXF := AnchorCoordX(AnchorBox.FRect, Side) + ExtraPx - OuterW + ML2
    else if HasLeft then
      AXF := CB.Left + LeftV
    else if HasRight then
      AXF := CB.Left + CB.Width - RightV - OuterW;
    if (AnchorBox <> nil) and ParseAnchorCall(B.Style.GetPropertyValue('top'), Side, ExtraPx) then
      AYF := AnchorCoordY(AnchorBox.FRect, Side) + ExtraPx - MT2 - BT2
    else if (AnchorBox <> nil) and ParseAnchorCall(B.Style.GetPropertyValue('bottom'), Side, ExtraPx) then
      AYF := AnchorCoordY(AnchorBox.FRect, Side) + ExtraPx - OuterH + MT2
    else if HasTop then
      AYF := CB.Top + TopV
    else if HasBottom then
      AYF := CB.Top + CB.Height - BottomV - OuterH;
    if (AXF <> CB.Left) or (AYF <> CB.Top) then
      LayoutBoxInternal(B, CB.Width, AXF, AYF, ContentW, ContentH, StretchW, StretchH, False, CB.Height);
  end;
end;

class function TGpLayout.LayoutBlock(var ABox: TGpBox; const AContainingWidth, AX, AY,
  AViewportHeight: Double): TGpLayoutRect;
begin
  Result := LayoutBoxInternal(ABox, AContainingWidth, AX, AY, 0, 0, False, False, True, AViewportHeight);
  LayoutAbsPass(ABox, AContainingWidth, AViewportHeight);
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
    if (ABox.Child(I).Kind = gpBoxNone) or IsAbsPosBox(ABox.Child(I)) then
      Continue; // 37.f: abs/fixed children are not flex items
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
        R := LayoutBoxInternal(Items[Idx], AContentW, AContentX, AContentY + CursorMain, 0, Basis[Idx], False, True, False, ADefiniteH);
        OuterCross := R.Width + PxVal(Items[Idx].Style, 'margin-left', 0) + PxVal(Items[Idx].Style, 'margin-right', 0);
        OuterMain := R.Height + PxVal(Items[Idx].Style, 'margin-top', 0) + PxVal(Items[Idx].Style, 'margin-bottom', 0);
      end
      else
      begin
        R := LayoutBoxInternal(Items[Idx], Basis[Idx], AContentX + CursorMain, CursorCross, Basis[Idx], 0, True, False, False, ADefiniteH);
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
        LayoutBoxInternal(Items[Idx], AContentW, AContentX + DX, AContentY + CursorMain, ForcedW, Basis[Idx], UseForcedW, True, False, ADefiniteH);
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
        LayoutBoxInternal(Items[Idx], Basis[Idx], AContentX + CursorMain, CursorCross + DY, Basis[Idx], ForcedH, True, UseForcedH, False, ADefiniteH);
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
    if (ABox.Child(I).Kind <> gpBoxNone) and not IsAbsPosBox(ABox.Child(I)) then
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
    R := LayoutBoxInternal(Items[I], CellW, AContentX + CellX, AContentY, ForcedW, 0, UseForcedW, False, False, ADefiniteH);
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
      LayoutBoxInternal(Items[I], CellW, AContentX + CellX + DX, CellY0 + DY, ForcedW2, ForcedH2, UseForcedW2, UseForcedH2, False, ADefiniteH);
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
  Items := nil;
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
