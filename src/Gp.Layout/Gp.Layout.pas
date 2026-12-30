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
    FSvgImageDocument: Boolean;
    function GetSiblingIndex: Integer;
    function GetParentStyled: TGpStyledTree;
    // Recursive worker: styles are computed top-down, reusing the
    // parent's already-computed style instead of recomputing the
    // whole ancestor chain for every node (ComputedStyleCtx).
    class function BuildInternal(const AElement: TGpElement; const ASheets: TArray<TGpCssStyleSheet>;
      const AMediaContext: TGpMediaContext; const AParentStyle: TGpComputedStyle;
      const AHasParent: Boolean; const ASvgImageDocument: Boolean = False): TGpStyledTree; static;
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
    gpBoxTableWrapper,   // outer table box, including captions
    gpBoxTable,          // inner table grid
    gpBoxTableRowGroup,  // table-row-group/header/footer
    gpBoxTableRow,       // table-row
    gpBoxTableCell,      // table-cell (also table-caption containment target)
    gpBoxTableColumnGroup, // table-column-group
    gpBoxTableColumn,    // table-column
    gpBoxFloat,          // floated box
    gpBoxAbsolute,       // position:absolute (geometry staged via 35.d anchor pass / 37.f)
    gpBoxFixed,          // position:fixed (geometry staged like absolute)
    gpBoxRoot,           // root box via TGpBox.BuildRootFrom (flex/grid/table roots keep their kind)
    gpBoxLine,           // line box (37.b): produced as rects on the containing box, see TGpBox.LineRects
    gpBoxSvg,            // 37.j: <svg> container
    gpBoxSvgShape);      // 37.j: SVG shape/group box (bounds in Rect, paint points in SvgPoints)

  TGpLayoutRect = TGpRectF;   // PLAN 14.a: replaced by TGpRectF

  TGpScrollAxis = (gpScrollHorizontal, gpScrollVertical);
  TGpScrollAxes = set of TGpScrollAxis;

  TGpSvgViewportClip = record
    Rect: TGpRectF;
    ToLocal: TGpMatrix;
    Axes: TGpScrollAxes;
    function Contains(const P: TGpPointF): Boolean;
  end;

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
    BaselineOffset: Double; // relative to Rect.Top, including half-leading
    RightToLeft: Boolean;
  end;

  TGpBoxFragment = record
    Rect: TGpLayoutRect;
    BlockStart, BlockEnd: Boolean;
    IsInline, InlineStart, InlineEnd: Boolean;
  end;

  TGpBox = class(TGpTree)
  private
    FKind: TGpBoxKind;
    FElement: TGpElement; // non-owning; layout/render dereference it - the element's document must outlive the box tree
    FSourceNode: TGpNode; // non-owning source DOM node (39.e selection mapping)
    FStyle: TGpComputedStyle;
    FRect: TGpLayoutRect;
    FContentRect: TGpLayoutRect;
    FFrameRect: TGpLayoutRect;
    FStaticRect, FGridPositionArea: TGpLayoutRect;
    FHasStaticPosition, FInlineStatic, FStartsViewportFixed, FScrollDependentPosition, FPositionReady: Boolean;
    FHasGridPositionArea: Boolean;
    FStickyOffset: TGpPointF;
    FScrollContentSize: TGpPointF;
    FImageBytes: TBytes;
    FText: string; // text for inline-text/marker/generated-content boxes, '' otherwise
    FLineRects: TArray<TGpLayoutRect>; // 37.b: line boxes of this box's inline formatting contexts
    FLastLineAscent: Double;
    FTextFragments: TArray<TGpTextFragment>; // 39.b: placed text atoms of this box
    FInlineFormatted: Boolean;
    FBoxFragments: TArray<TGpBoxFragment>;
    FCutInlineStart, FCutInlineEnd: Boolean; // inline split around an in-flow block
    FColumnRules: TArray<TGpLayoutRect>;
    FScrollLeft, FScrollTop: Double; // 37.g scroll offsets (applied at layout time)
    FSvgPoints: TArray<TGpPointF>; // 37.j transformed paint points for shape boxes
    FSvgContours: TArray<Integer>;
    FSvgStrokePoints: TArray<TGpPointF>;
    FSvgStrokeContours: TArray<Integer>;
    FSvgLocalBounds, FSvgViewport: TGpLayoutRect;
    FSvgHitBounds: TGpLayoutRect;
    FSvgMatrix: TGpMatrix;
    FSvgBoxTransform: TGpMatrix;
    FSvgOuterViewport: Boolean;
    FSvgUseViewport: Boolean;
    FSvgImageDocument: Boolean;
    FSvgSheets: TArray<TGpCssStyleSheet>;
    FSvgClipRect: TGpLayoutRect;
    FSvgClip: TGpSvgViewportClip;
    FSvgMediaSize: TGpPointF;
    FSvgMarkerSlot: Integer;
    procedure AttachSvgMarker(const AChild: TGpBox);
    procedure ReleaseSvgMarker(const AChild: TGpBox);
    class function SplitInlineBox(const ABox: TGpBox; const APool: TGpPool<TGpBox>): TArray<TGpBox>; static;
    class procedure FixTableChildren(const ABox: TGpBox; const APool: TGpPool<TGpBox>); static;
    class procedure ApplyFixupTo(const ABox: TGpBox; const APool: TGpPool<TGpBox>); static;
    class function BuildBoxInternal(const ATree: TGpStyledTree; const APool: TGpPool<TGpBox>;
      const AUseChain: TArray<TGpElement> = nil; AUseBudget: PInteger = nil): TGpBox; static;
    class procedure AppendStyledBoxes(const AParent: TGpBox; const ATree: TGpStyledTree;
      const APool: TGpPool<TGpBox>; const AUseChain: TArray<TGpElement>; AUseBudget: PInteger); static;
    class function MakePseudoBox(const ATree: TGpStyledTree; const APseudo: string; const APool: TGpPool<TGpBox>): TGpBox; static;
    class function MakeMarkerBox(const ATree: TGpStyledTree; const APool: TGpPool<TGpBox>): TGpBox; static;
    class function AcquireBox(const APool: TGpPool<TGpBox>): TGpBox; static;
    class procedure ReleaseBox(const APool: TGpPool<TGpBox>; const ABox: TGpBox); static;
    class procedure ResetBox(const ABox: TGpBox); static;
    function GetParentBox: TGpBox;
    function ContentScroll: TGpPointF;
    function ScrollExtentFrom(const ARight, ABottom: Double;
      AViewportBody: TGpElement; AInFlowOnly: Boolean; AOwnScrollport: Boolean = False): TGpPointF;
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
    property BoxFragments: TArray<TGpBoxFragment> read FBoxFragments;
    property ColumnRules: TArray<TGpLayoutRect> read FColumnRules;
    property FrameRect: TGpLayoutRect read FFrameRect;
    property ImageBytes: TBytes read FImageBytes;
    property Text: string read FText;
    property InlineFormatted: Boolean read FInlineFormatted;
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
    property StartsViewportFixed: Boolean read FStartsViewportFixed;
    property HasScrollDependentPosition: Boolean read FScrollDependentPosition;
    function IsFixedToViewport: Boolean;
    function PositionContainingBlock: TGpBox;
    function IsClippedBy(const AClip: TGpBox): Boolean;
    function ScrollportRect: TGpLayoutRect;
    function TableGrid: TGpBox;
    function OverflowFor(AAxis: TGpScrollAxis): string;
    function ScrollableAxes: TGpScrollAxes;
    function OverflowClipAxes: TGpScrollAxes;
    function ClipsOverflow: Boolean;
    function ScrollExtent(AViewportBody: TGpElement = nil; AInFlowOnly: Boolean = False): TGpPointF;
    function ScrollSize: TGpPointF;
    // 37.j: transformed paint points (viewBox + transforms applied)
    property SvgPoints: TArray<TGpPointF> read FSvgPoints;
    property SvgContours: TArray<Integer> read FSvgContours;
    property SvgStrokePoints: TArray<TGpPointF> read FSvgStrokePoints;
    property SvgStrokeContours: TArray<Integer> read FSvgStrokeContours;
    property SvgLocalBounds: TGpLayoutRect read FSvgLocalBounds;
    property SvgViewport: TGpLayoutRect read FSvgViewport;
    property SvgMatrix: TGpMatrix read FSvgMatrix;
    property SvgBoxTransform: TGpMatrix read FSvgBoxTransform;
    property SvgOuterViewport: Boolean read FSvgOuterViewport;
    property SvgUseViewport: Boolean read FSvgUseViewport;
    property SvgSheets: TArray<TGpCssStyleSheet> read FSvgSheets;
    property SvgClipRect: TGpLayoutRect read FSvgClipRect;
    property SvgClip: TGpSvgViewportClip read FSvgClip;
    function SvgContains(const P: TGpPointF): Boolean;
    function IsSvgTextRun: Boolean;
    function IsSvgMarkerInstance: Boolean;
    function IsSvgMarkerTemplate: Boolean;
    function ChildCount: Integer; inline;
    function Child(Index: Integer): TGpBox; inline;
  end;

  TGpLayout = record
  public
    class function LayoutBlock(var ABox: TGpBox; const AContainingWidth, AX, AY: Double;
      const AViewportHeight: Double = -1; const AViewportScrollX: Double = 0;
      const AViewportScrollY: Double = 0; const AViewportOverflowBody: TGpElement = nil): TGpLayoutRect; static;
    // Shared UA-origin stylesheet (32.a): TGpCss.UAStyleSheet (resources/ua.css
    // embedded as RCDATA), unit-owned singleton — callers must not Free it.
    class function UAStyleSheet: TGpCssStyleSheet; static;
    // sheets with the shared UA sheet prepended (UA entry is not caller-owned;
    // prepend is only for readability now — origin sorting decides)
    class function WithUA(const ASheets: TArray<TGpCssStyleSheet>): TArray<TGpCssStyleSheet>; static;
    class function BuildSvgPatternContent(const AOwner: TGpBox; const AContent: TGpElement;
      const ABasis: TGpLayoutRect; const AToTile: TGpMatrix): TGpBox; static;
  end;

function ParseSvgTransform(const S: string): TGpMatrix;
function SvgViewBox(const El: TGpElement; out R: TGpLayoutRect): Boolean;
function SvgViewBoxMapping(const PAR: string; const R: TGpLayoutRect; W, H: Double): TGpMatrix;
function IsSvgViewportElement(const AElement: TGpElement): Boolean;
function IsSvgTextContainer(const AElement: TGpElement): Boolean;
function SvgContainsPoint(const APoints: TArray<TGpPointF>; const AContours: TArray<Integer>;
  const P: TGpPointF; const AEvenOdd: Boolean): Boolean;

implementation

uses
  System.Generics.Collections, System.Generics.Defaults, System.StrUtils, Gp.Dom.HtmlElements, Gp.Url;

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
  const AHasParent: Boolean; const ASvgImageDocument: Boolean): TGpStyledTree;
var
  ChildTree: TGpStyledTree;
begin
  Result := TGpStyledTree.Create;
  Result.FElement := AElement;
  Result.FNode := AElement;
  Result.FSheets := ASheets;
  Result.FMediaContext := AMediaContext;
  Result.FSvgImageDocument := ASvgImageDocument;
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
      ChildTree := BuildInternal(TGpElement(N), ASheets, AMediaContext, Result.FStyle, True, ASvgImageDocument);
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

function IsSvgTextContainer(const AElement: TGpElement): Boolean;
begin
  Result := (AElement <> nil) and (AElement.NamespaceURI = 'http://www.w3.org/2000/svg') and
    MatchText(AElement.LocalName, ['text', 'tspan', 'textPath']);
end;

function TGpBox.IsSvgTextRun: Boolean;
begin
  Result := (FKind = gpBoxSvgShape) and (FSourceNode <> nil) and
    (FSourceNode.Kind in [gpNodeText, gpNodeCData]);
end;

function IsSvgViewportElement(const AElement: TGpElement): Boolean;
begin
  Result := (AElement <> nil) and (AElement.NamespaceURI = 'http://www.w3.org/2000/svg') and
    (ElemTagLower(AElement) = 'svg');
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
  if (AElement <> nil) and (AElement.NamespaceURI = 'http://www.w3.org/2000/svg') and
    not IsSvgViewportElement(AElement) then
    Exit(gpBoxSvgShape);
  PosV := LowerCase(Trim(AStyle.GetPropertyValue('position')));
  if PosV = 'absolute' then
    Exit(gpBoxAbsolute);
  if PosV = 'fixed' then
    Exit(gpBoxFixed);
  FloatV := LowerCase(Trim(AStyle.GetPropertyValue('float')));
  if (FloatV = 'left') or (FloatV = 'right') or (FloatV = 'inline-start') or (FloatV = 'inline-end') then
    Exit(gpBoxFloat);
  if IsSvgViewportElement(AElement) then
    Exit(gpBoxSvg);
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

function IsFlexContainer(const ABox: TGpBox): Boolean;
begin
  if ABox.Kind = gpBoxFlex then
    Exit(True);
  if not (ABox.Kind in [gpBoxAbsolute, gpBoxFixed, gpBoxFloat]) then
    Exit(False);
  var Display := ABox.Style.GetPropertyValue('display');
  Result := SameText(Display, 'flex') or SameText(Display, 'inline-flex');
end;

function ScrollsAxis(const AOverflow: string): Boolean; inline;
begin
  Result := (AOverflow = 'auto') or (AOverflow = 'scroll') or (AOverflow = 'hidden');
end;

function IsGridContainer(const ABox: TGpBox): Boolean;
begin
  if ABox.Kind = gpBoxGrid then
    Exit(True);
  if not (ABox.Kind in [gpBoxAbsolute, gpBoxFixed, gpBoxFloat]) then
    Exit(False);
  var Display := ABox.Style.GetPropertyValue('display');
  Result := SameText(Display, 'grid') or SameText(Display, 'inline-grid');
end;

function IsInlineAtomicContainer(const ABox: TGpBox): Boolean;
begin
  case ABox.Kind of
    gpBoxBlock: Result := SameText(ABox.Style.GetPropertyValue('display'), 'inline-block');
    gpBoxFlex: Result := SameText(ABox.Style.GetPropertyValue('display'), 'inline-flex');
    gpBoxGrid: Result := SameText(ABox.Style.GetPropertyValue('display'), 'inline-grid');
    gpBoxTableWrapper: Result := SameText(ABox.Style.GetPropertyValue('display'), 'inline-table');
    gpBoxSvg: Result := SameText(ABox.Style.GetPropertyValue('display'), 'inline') or
      SameText(ABox.Style.GetPropertyValue('display'), 'inline-block');
  else
    Result := False;
  end;
end;

function IsBlockLevelBox(const ABox: TGpBox): Boolean;
begin
  Result := IsBlockLevelBoxKind(ABox.Kind) and not IsInlineAtomicContainer(ABox);
end;

function IsTablePart(const ABox: TGpBox): Boolean;
begin
  Result := (ABox.Kind in [gpBoxTableRowGroup, gpBoxTableRow, gpBoxTableCell,
    gpBoxTableColumnGroup, gpBoxTableColumn]) or
    ((ABox.Kind = gpBoxBlock) and SameText(ABox.Style.GetPropertyValue('display'), 'table-caption'));
end;

function TGpBox.TableGrid: TGpBox;
begin
  Result := nil;
  if (ChildCount > 0) and (Child(0).Kind = gpBoxTable) then
    Result := Child(0);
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
  ABox.FContentRect := Default(TGpLayoutRect);
  ABox.FFrameRect := Default(TGpLayoutRect);
  ABox.FStaticRect := Default(TGpLayoutRect);
  ABox.FHasStaticPosition := False;
  ABox.FHasGridPositionArea := False;
  ABox.FInlineStatic := False;
  ABox.FStartsViewportFixed := False;
  ABox.FScrollDependentPosition := False;
  ABox.FPositionReady := False;
  ABox.FStickyOffset := Default(TGpPointF);
  ABox.FScrollContentSize := Default(TGpPointF);
  ABox.FImageBytes := nil;
  ABox.FText := '';
  ABox.FLineRects := nil;
  ABox.FLastLineAscent := 0;
  ABox.FTextFragments := nil;
  ABox.FInlineFormatted := False;
  ABox.FBoxFragments := nil;
  ABox.FCutInlineStart := False;
  ABox.FCutInlineEnd := False;
  ABox.FColumnRules := nil;
  ABox.FScrollLeft := 0;
  ABox.FScrollTop := 0;
  ABox.FSvgPoints := nil;
  ABox.FSvgContours := nil;
  ABox.FSvgStrokePoints := nil;
  ABox.FSvgStrokeContours := nil;
  ABox.FSvgLocalBounds := Default(TGpLayoutRect);
  ABox.FSvgHitBounds := Default(TGpLayoutRect);
  ABox.FSvgViewport := Default(TGpLayoutRect);
  ABox.FSvgMatrix := TGpMatrix.Identity;
  ABox.FSvgBoxTransform := TGpMatrix.Identity;
  ABox.FSvgOuterViewport := False;
  ABox.FSvgUseViewport := False;
  ABox.FSvgImageDocument := False;
  ABox.FSvgSheets := nil;
  ABox.FSvgClipRect := Default(TGpLayoutRect);
  ABox.FSvgClip := Default(TGpSvgViewportClip);
  ABox.FSvgMediaSize := Default(TGpPointF);
  ABox.FSvgMarkerSlot := 0;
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

  procedure FlushRunToClone(const ALast: Boolean);
  var
    RI: Integer;
  begin
    if Length(Run) = 0 then
      Exit;
    Clone := AcquireBox(APool);
    Clone.FKind := ABox.FKind;
    Clone.FElement := ABox.FElement;
    Clone.FSourceNode := ABox.FSourceNode;
    Clone.FStyle := ABox.FStyle;
    Clone.FText := ABox.FText;
    Clone.FCutInlineStart := ABox.FCutInlineStart or (Length(Grouped) <> 0);
    Clone.FCutInlineEnd := ABox.FCutInlineEnd or not ALast;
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
      if IsBlockLevelBox(Parts[J]) and not (Parts[J].Kind in [gpBoxAbsolute, gpBoxFixed]) then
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
    if IsBlockLevelBox(Seq[I]) and not (Seq[I].Kind in [gpBoxAbsolute, gpBoxFixed]) then
    begin
      FlushRunToClone(False);
      SetLength(Grouped, Length(Grouped) + 1);
      Grouped[High(Grouped)] := Seq[I];
    end
    else
    begin
      SetLength(Run, Length(Run) + 1);
      Run[High(Run)] := Seq[I];
    end;
  end;
  FlushRunToClone(True);
  ReleaseBox(APool, ABox); // original is now an empty shell
  Result := Grouped;
end;

class procedure TGpBox.FixTableChildren(const ABox: TGpBox; const APool: TGpPool<TGpBox>);
var
  Run, Target: TGpBox;
  Raw: TArray<TGpBox>;
  IsTable, IsInternal: Boolean;
  ColumnIndex: Integer;

  function AnonymousBox(AKind: TGpBoxKind; AParent: TGpBox; AGridStyle: Boolean = False): TGpBox;
  begin
    Result := AcquireBox(APool);
    Result.FKind := AKind;
    var Items: TGpStyledPropertyList := nil;
    for var Value in AParent.Style.Items do
      if TGpStyle.IsInheritedProperty(Value.Name) or
        (AGridStyle and (Value.Name.StartsWith('border-') or Value.Name.StartsWith('background-') or
          (Value.Name = 'box-shadow'))) then
        Items := Items + [Value];
    if (AKind = gpBoxTableWrapper) and IsInlineLevelBoxKind(AParent.Kind) then
    begin
      var Display: TGpStyledProperty;
      Display.Name := 'display';
      Display.Value := 'inline-table';
      Items := Items + [Display];
    end;
    Result.FStyle := TGpComputedStyle.Create(Items);
    AParent.BaseAddChild(Result);
  end;

  procedure FinishRun;
  begin
    if Run <> nil then
    begin
      ApplyFixupTo(Run, APool);
      Run := nil;
    end;
  end;

  function RequiredWrapper(const AItem: TGpBox): TGpBoxKind;
  begin
    Result := gpBoxNone;
    if AItem.Kind in [gpBoxAbsolute, gpBoxFixed] then
      Exit;
    case Target.Kind of
      gpBoxTable:
        if not (AItem.Kind in [gpBoxTableRow, gpBoxTableRowGroup, gpBoxTableColumn, gpBoxTableColumnGroup]) and
          not ((AItem.Kind = gpBoxBlock) and IsTablePart(AItem)) then
          Result := gpBoxTableRow;
      gpBoxTableRowGroup:
        if AItem.Kind <> gpBoxTableRow then
          Result := gpBoxTableRow;
      gpBoxTableRow:
        if AItem.Kind <> gpBoxTableCell then
          Result := gpBoxTableCell;
    else
      if IsTablePart(AItem) then
        Result := gpBoxTableWrapper;
    end;
  end;

begin
  if ABox.Kind = gpBoxTableColumn then
  begin
    while ABox.ChildCount > 0 do
    begin
      var ChildBox := ABox.Child(0);
      ABox.BaseRemoveChild(ChildBox);
      ReleaseToPool(ChildBox, APool);
    end;
    Exit;
  end;
  if ABox.TableGrid <> nil then
    Exit;
  IsTable := (ABox.Kind = gpBoxTableWrapper) or
    ((ABox.Kind in [gpBoxFloat, gpBoxAbsolute, gpBoxFixed]) and
      (SameText(ABox.Style.GetPropertyValue('display'), 'table') or
       SameText(ABox.Style.GetPropertyValue('display'), 'inline-table')));
  IsInternal := ABox.Kind in [gpBoxTable, gpBoxTableRowGroup, gpBoxTableRow, gpBoxTableColumnGroup];
  if not (IsTable or IsInternal) then
  begin
    var HasParts := False;
    for var I := 0 to ABox.ChildCount - 1 do
      HasParts := HasParts or IsTablePart(ABox.Child(I));
    if not HasParts then
      Exit;
  end;
  SetLength(Raw, ABox.ChildCount);
  for var I := 0 to High(Raw) do
  begin
    Raw[I] := ABox.Child(0);
    ABox.BaseRemoveChild(Raw[I]);
  end;
  Target := ABox;
  if IsTable then
    Target := AnonymousBox(gpBoxTable, ABox, True);
  Run := nil;
  ColumnIndex := 0;
  for var I := 0 to High(Raw) do
  begin
    var Item := Raw[I];
    var Ws := (Item.Kind = gpBoxInlineText) and IsWhitespaceOnlyText(Item.FText);
    if Ws and
      (((IsTable or IsInternal) and ((Run = nil) or (I = High(Raw)) or
        (RequiredWrapper(Raw[I + 1]) = gpBoxNone))) or
       (not (IsTable or IsInternal) and (Run <> nil) and (I < High(Raw)) and IsTablePart(Raw[I + 1]))) then
    begin
      ReleaseBox(APool, Item);
      Continue;
    end;
    if ABox.Kind = gpBoxTableColumnGroup then
    begin
      if Item.Kind = gpBoxTableColumn then
        ABox.BaseAddChild(Item)
      else
        ReleaseToPool(Item, APool);
      Continue;
    end;
    if IsTable and (Item.Kind = gpBoxBlock) and SameText(Item.Style.GetPropertyValue('display'), 'table-caption') then
    begin
      FinishRun;
      ABox.BaseAddChild(Item);
      Continue;
    end;
    var WrapKind := RequiredWrapper(Item);
    if WrapKind = gpBoxNone then
    begin
      FinishRun;
      if (Target.Kind = gpBoxTable) and (Item.Kind in [gpBoxTableColumn, gpBoxTableColumnGroup]) then
      begin
        Target.BaseInsertChildAt(Item, ColumnIndex);
        Inc(ColumnIndex);
      end
      else
        Target.BaseAddChild(Item);
    end
    else
    begin
      if Run = nil then
        Run := AnonymousBox(WrapKind, Target);
      Run.BaseAddChild(Item);
    end;
  end;
  FinishRun;
end;

class procedure TGpBox.ApplyFixupTo(const ABox: TGpBox; const APool: TGpPool<TGpBox>);
// 36.a fix-up for block containers: (1) split inline boxes around
// block-level children, (2) wrap maximal inline runs in anonymous
// block boxes when the container also has block-level children,
// dropping whitespace-only text at run edges (and whitespace-only runs
// between blocks). Pure-inline containers keep their children as-is.
// Flex and grid wrap only direct text runs as anonymous items.
var
  Raw, Stage1, Stage2, Run: TArray<TGpBox>;
  I, J: Integer;
  HasBlock: Boolean;
  Parts: TArray<TGpBox>;
  Anon: TGpBox;
  InheritedStyle: TGpComputedStyle;
  InheritedStyleReady: Boolean;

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
    if not Result then
      Exit;
    var WS := AB.Style.GetPropertyValue('white-space');
    if SameText(WS, 'pre-line') then
      Result := (Pos(#10, AB.FText) = 0) and (Pos(#13, AB.FText) = 0)
    else
      Result := not (SameText(WS, 'pre') or SameText(WS, 'pre-wrap') or SameText(WS, 'break-spaces'));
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
    if not InheritedStyleReady then
    begin
      var Items: TGpStyledPropertyList;
      SetLength(Items, ABox.Style.Count);
      var Count := 0;
      for var Value in ABox.Style.Items do
        if TGpStyle.IsInheritedProperty(Value.Name) then
        begin
          Items[Count] := Value;
          Inc(Count);
        end;
      SetLength(Items, Count);
      InheritedStyle := TGpComputedStyle.Create(Items);
      InheritedStyleReady := True;
    end;
    Anon := AcquireBox(APool);
    Anon.FKind := gpBoxAnonymousBlock;
    Anon.FElement := nil;
    Anon.FStyle := InheritedStyle;
    for RI := 0 to High(Kept) do
      Anon.BaseAddChild(Kept[RI]);
    SetLength(Stage2, Length(Stage2) + 1);
    Stage2[High(Stage2)] := Anon;
  end;

  function IsInlinePositioned(const AB: TGpBox): Boolean;
  begin
    if not (AB.Kind in [gpBoxAbsolute, gpBoxFixed]) then
      Exit(False);
    var Display := Trim(AB.Style.GetPropertyValue('display'));
    Result := (Display = '') or Display.StartsWith('inline', True);
  end;

  procedure MarkStaticInlineRuns;
  begin
    var Start := 0;
    var HasInline := False;
    for var Index := 0 to Length(Stage1) do
    begin
      if (Index = Length(Stage1)) or
        (IsBlockLevelBox(Stage1[Index]) and not IsInlinePositioned(Stage1[Index])) then
      begin
        if HasInline then
          for var K := Start to Index - 1 do
            Stage1[K].FInlineStatic := IsInlinePositioned(Stage1[K]);
        Start := Index + 1;
        HasInline := False;
      end
      else if not IsInlinePositioned(Stage1[Index]) and not IsWsText(Stage1[Index]) then
        HasInline := True;
    end;
  end;

begin
  FixTableChildren(ABox, APool);
  if ABox.TableGrid <> nil then
    Exit;
  InheritedStyleReady := False;
  if IsFlexContainer(ABox) or IsGridContainer(ABox) then
  begin
    DetachAll(ABox, Raw);
    Stage2 := nil;
    Run := nil;
    for var Item in Raw do
      if Item.Kind = gpBoxInlineText then
      begin
        SetLength(Run, Length(Run) + 1);
        Run[High(Run)] := Item;
      end
      else
      begin
        FlushRunToAnon;
        if Item.Kind = gpBoxInline then
        begin
          Item.FKind := gpBoxBlock;
          ApplyFixupTo(Item, APool);
        end;
        SetLength(Stage2, Length(Stage2) + 1);
        Stage2[High(Stage2)] := Item;
      end;
    FlushRunToAnon;
    for var Item in Stage2 do
      ABox.BaseAddChild(Item);
    Exit;
  end;
  if (ABox.Kind <> gpBoxBlock) and (ABox.Kind <> gpBoxListItem) and
    (ABox.Kind <> gpBoxTableCell) and (ABox.Kind <> gpBoxRoot) and
    (ABox.Kind <> gpBoxAnonymousBlock) and not (ABox.Kind in [gpBoxFloat, gpBoxAbsolute, gpBoxFixed]) then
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
  MarkStaticInlineRuns;
  HasBlock := False;
  for I := 0 to High(Stage1) do
    if IsBlockLevelBox(Stage1[I]) and not Stage1[I].FInlineStatic then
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
    if IsBlockLevelBox(Stage1[I]) and not Stage1[I].FInlineStatic then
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
  if B.Kind in [gpBoxAbsolute, gpBoxFixed] then
  begin
    var TextBox := AcquireBox(APool);
    TextBox.FKind := gpBoxInlineText;
    TextBox.FText := Text;
    TextBox.FStyle := PseudoStyle;
    B.BaseAddChild(TextBox);
  end;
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
    if Box.StartsViewportFixed then
      Exit(True);
    Box := Box.ParentBox;
  end;
  Result := False;
end;

function TGpBox.OverflowFor(AAxis: TGpScrollAxis): string;
const
  AxisProperty: array[TGpScrollAxis] of string = ('overflow-x', 'overflow-y');
  OtherAxis: array[TGpScrollAxis] of TGpScrollAxis = (gpScrollVertical, gpScrollHorizontal);

  function SpecifiedOverflow(AIndex: TGpScrollAxis): string;
  begin
    Result := LowerCase(Trim(FStyle.GetPropertyValue(AxisProperty[AIndex])));
    if Result = '' then
      Result := LowerCase(Trim(FStyle.GetPropertyValue('overflow')));
    if Result = '' then
      Result := 'visible';
  end;

begin
  Result := SpecifiedOverflow(AAxis);
  if ((Result = 'visible') or (Result = 'clip')) and
    ScrollsAxis(SpecifiedOverflow(OtherAxis[AAxis])) then
    if Result = 'visible' then
      Result := 'auto'
    else
      Result := 'hidden';
end;

function TGpBox.ScrollableAxes: TGpScrollAxes;
begin
  Result := [];
  if FElement <> nil then
    for var Axis := Low(TGpScrollAxis) to High(TGpScrollAxis) do
      if ScrollsAxis(OverflowFor(Axis)) then
        Include(Result, Axis);
end;

function TGpBox.OverflowClipAxes: TGpScrollAxes;
begin
  if FSvgUseViewport and (ParentBox <> nil) and SameText(ParentBox.Element.LocalName, 'image') then
    Exit([gpScrollHorizontal, gpScrollVertical]);
  Result := [];
  if FElement <> nil then
    for var Axis := Low(TGpScrollAxis) to High(TGpScrollAxis) do
      if ClipsAxis(OverflowFor(Axis)) then
        Include(Result, Axis);
end;

function TGpBox.ClipsOverflow: Boolean;
begin
  Result := OverflowClipAxes <> [];
end;

function TGpBox.ContentScroll: TGpPointF;
begin
  Result := Default(TGpPointF);
  if (FScrollLeft <> 0) and ScrollsAxis(OverflowFor(gpScrollHorizontal)) then
    Result.X := FScrollLeft;
  if (FScrollTop <> 0) and ScrollsAxis(OverflowFor(gpScrollVertical)) then
    Result.Y := FScrollTop;
end;

function TGpBox.ScrollExtentFrom(const ARight, ABottom: Double;
  AViewportBody: TGpElement; AInFlowOnly, AOwnScrollport: Boolean): TGpPointF;
var
  Right, Bottom: Double;

  procedure IncludeBox(ABox: TGpBox; AX, AY: Double; AAxes: TGpScrollAxes);
  begin
    if (AAxes = []) or ABox.StartsViewportFixed or
      (AInFlowOnly and (ABox.Kind in [gpBoxAbsolute, gpBoxFixed])) then
      Exit;
    // An out-of-flow box positioned outside this scrollport does not scroll with it.
    if AOwnScrollport and not ABox.IsClippedBy(Self) then
      Exit;
    AX := AX + ABox.FStickyOffset.X;
    AY := AY + ABox.FStickyOffset.Y;
    if gpScrollHorizontal in AAxes then
      Right := Max(Right, ABox.Rect.Right - AX);
    if gpScrollVertical in AAxes then
      Bottom := Max(Bottom, ABox.Rect.Bottom - AY);
    for var Fragment in ABox.FBoxFragments do
    begin
      if gpScrollHorizontal in AAxes then
        Right := Max(Right, Fragment.Rect.Right - AX);
      if gpScrollVertical in AAxes then
        Bottom := Max(Bottom, Fragment.Rect.Bottom - AY);
    end;
    if (AViewportBody = nil) or (ABox.Element <> AViewportBody) then
      AAxes := AAxes - ABox.OverflowClipAxes;
    for var I := 0 to ABox.ChildCount - 1 do
      IncludeBox(ABox.Child(I), AX, AY, AAxes);
  end;

begin
  var Scroll := ContentScroll;
  // Descendants are laid out at the scrolled origin; the box edge stays put.
  Right := ARight - Scroll.X;
  Bottom := ABottom - Scroll.Y;
  for var I := 0 to ChildCount - 1 do
    IncludeBox(Child(I), 0, 0, [gpScrollHorizontal, gpScrollVertical]);
  Result := TGpPointF.Create(Right + Scroll.X, Bottom + Scroll.Y);
end;

class procedure TGpBox.AppendStyledBoxes(const AParent: TGpBox; const ATree: TGpStyledTree;
  const APool: TGpPool<TGpBox>; const AUseChain: TArray<TGpElement>; AUseBudget: PInteger);
begin
  if (ATree.Element <> nil) and ATree.Element.IsSlotElement and
    SameText(ATree.Style.GetPropertyValue('display'), 'contents') then
  begin
    var Pseudo := MakePseudoBox(ATree, 'before', APool);
    if Pseudo <> nil then
      AParent.BaseAddChild(Pseudo);
    for var I := 0 to ATree.ChildCount - 1 do
      AppendStyledBoxes(AParent, ATree.Child(I), APool, AUseChain, AUseBudget);
    Pseudo := MakePseudoBox(ATree, 'after', APool);
    if Pseudo <> nil then
      AParent.BaseAddChild(Pseudo);
    Exit;
  end;
  var Box := BuildBoxInternal(ATree, APool, AUseChain, AUseBudget);
  if Box.Kind = gpBoxNone then
    ReleaseBox(APool, Box)
  else
    AParent.BaseAddChild(Box);
end;

function TGpBox.ScrollExtent(AViewportBody: TGpElement; AInFlowOnly: Boolean): TGpPointF;
begin
  Result := ScrollExtentFrom(FRect.Right, FRect.Bottom, AViewportBody, AInFlowOnly);
end;

class function TGpBox.BuildBoxInternal(const ATree: TGpStyledTree; const APool: TGpPool<TGpBox>;
  const AUseChain: TArray<TGpElement>; AUseBudget: PInteger): TGpBox;
var
  B, GenBox: TGpBox;
  I: Integer;

  procedure BuildMarkers;
  begin
    var Tag := ElemTagLower(B.Element);
    if (Tag <> 'path') and (Tag <> 'line') and (Tag <> 'polygon') and (Tag <> 'polyline') then
      Exit;
    if (Length(AUseChain) >= 32) or (B.Element.OwnerDocument = nil) then
      Exit;
    var Budget := 256;
    var Remaining := AUseBudget;
    if Remaining = nil then
      Remaining := @Budget;
    var Slot := 0;
    for var Name in ['marker-start', 'marker-mid', 'marker-end'] do
    begin
      Inc(Slot);
      if Remaining^ = 0 then
        Break;
      var URL := Trim(B.Style.GetPropertyValue(Name));
      if not LowerCase(URL).StartsWith('url(') or not URL.EndsWith(')') then
        Continue;
      URL := Trim(Copy(URL, 5, Length(URL) - 5));
      if (Length(URL) > 1) and CharInSet(URL[1], ['"', '''']) then
        URL := URL.DeQuotedString(URL[1]);
      if not URL.StartsWith('#') or (Length(URL) < 2) then
        Continue;
      var Target := GpSvgReference(B.Element, URL);
      if (Target = nil) or (Target.NamespaceURI <> B.Element.NamespaceURI) or
        not SameText(Target.LocalName, 'marker') then
        Continue;
      var Cyclic := False;
      for var Ancestor in AUseChain do
        if Ancestor = Target then
          Cyclic := True;
      if Cyclic then
        Continue;
      Dec(Remaining^);
      var Parent := Target.ParentElement;
      var Style := TGpStyle.ComputedStyleCtx(Parent, ATree.FSheets, ATree.FMediaContext);
      var Tree := TGpStyledTree.BuildInternal(Target, ATree.FSheets, ATree.FMediaContext, Style, Parent <> nil);
      try
        var Marker := BuildBoxInternal(Tree, APool, AUseChain + [Target], Remaining);
        if Marker.Kind = gpBoxNone then
          ReleaseBox(APool, Marker)
        else
        begin
          Marker.FSvgMarkerSlot := Slot;
          B.BaseAddChild(Marker);
        end;
      finally
        Tree.Free;
      end;
    end;
  end;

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
  if (B.Element <> nil) and (B.Element.NamespaceURI = 'http://www.w3.org/2000/svg') then
  begin
    B.FSvgMediaSize := TGpPointF.Create(ATree.FMediaContext.Width, ATree.FMediaContext.Height);
    B.FSvgSheets := ATree.FSheets;
    B.FSvgImageDocument := ATree.FSvgImageDocument;
  end;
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
  var Tag := ElemTagLower(B.Element);
  if (B.FKind = gpBoxSvgShape) and ((Tag = 'use') or (Tag = 'image')) then
  begin
    var Budget := 256;
    if AUseBudget = nil then
      AUseBudget := @Budget;
    if (AUseBudget^ = 0) or (Length(AUseChain) >= 32) or (B.Element.OwnerDocument = nil) then
      Exit(B);
    var Href := GpSvgHref(B.Element);
    var Target: TGpElement := nil;
    if not ATree.FSvgImageDocument or Href.StartsWith('#') then
      Target := GpSvgReference(B.Element, Href);
    if (Tag = 'image') and ((Target = nil) or (Target.OwnerDocument = B.Element.OwnerDocument) or
      not IsSvgViewportElement(Target)) then
    begin
      var Id: string;
      var URL := GpSvgResourceUrl(B.Element, Href, Id);
      var Parsed: TGpUrl;
      if TGpUrl.TryParse(URL, Parsed) and Parsed.IsData then
      begin
        var Mime: string;
        var Encoded: Boolean;
        if not Parsed.TryDecodeData(Mime, B.FImageBytes, Encoded) then
          B.FImageBytes := nil;
      end
      else if not ATree.FSvgImageDocument then
        B.Element.OwnerDocument.TryGetImageResource(URL, B.FImageBytes);
      Exit(B);
    end;
    if (Target = nil) or (Target = B.Element) or (Target.NamespaceURI <> B.Element.NamespaceURI) then
      Exit(B);
    if not MatchText(ElemTagLower(Target), ['svg', 'symbol', 'g', 'a', 'switch', 'use', 'image',
      'foreignobject', 'path', 'rect', 'circle', 'ellipse', 'line', 'polygon', 'polyline', 'text']) then
      Exit(B);
    for var Ancestor in AUseChain do
      if Target = Ancestor then
        Exit(B);
    Dec(AUseBudget^);
    var Sheets := ATree.FSheets;
    if Target.OwnerDocument <> B.Element.OwnerDocument then
    begin
      Sheets := nil;
      var List := Target.OwnerDocument.StyleSheets;
      for var Index := 0 to List.Length - 1 do
        if List.Item(Index) is TGpCssStyleSheet then
          Sheets := Sheets + [TGpCssStyleSheet(List.Item(Index))];
      Sheets := TGpLayout.WithUA(Sheets);
    end;
    var Instance := TGpStyledTree.BuildInternal(Target, Sheets, ATree.FMediaContext, B.Style, Tag = 'use',
      ATree.FSvgImageDocument or (Tag = 'image'));
    try
      AppendStyledBoxes(B, Instance, APool, AUseChain + [Target], AUseBudget);
      if (B.ChildCount > 0) and MatchText(ElemTagLower(Target), ['svg', 'symbol']) then
        B.Child(0).FSvgUseViewport := True;
    finally
      Instance.Free;
    end;
    Exit(B);
  end;
  if (B.FKind = gpBoxSvgShape) and (Tag = 'foreignobject') then
  begin
    var Flow := AcquireBox(APool);
    Flow.FKind := gpBoxBlock;
    var Containment: TGpStyledProperty;
    Containment.Name := 'contain';
    Containment.Value := 'layout';
    var Items: TGpStyledPropertyList := [Containment];
    for var Value in B.Style.Items do
      if TGpStyle.IsInheritedProperty(Value.Name) then
        Items := Items + [Value];
    Flow.FStyle := TGpComputedStyle.Create(Items);
    B.BaseAddChild(Flow);
    for I := 0 to ATree.ChildCount - 1 do
      AppendStyledBoxes(Flow, ATree.Child(I), APool, AUseChain, AUseBudget);
    ApplyFixupTo(Flow, APool);
    Exit(B);
  end;
  if (B.FKind = gpBoxSvgShape) or IsSvgViewportElement(B.Element) then
  begin
    for I := 0 to ATree.ChildCount - 1 do
      if ATree.Child(I).IsText and (IsSvgTextContainer(B.Element) or (Tag = 'a')) then
      begin
        var Run := BuildBoxInternal(ATree.Child(I), APool, AUseChain, AUseBudget);
        Run.FKind := gpBoxSvgShape;
        Run.FElement := B.Element;
        Run.FSvgMediaSize := B.FSvgMediaSize;
        Run.FSvgSheets := B.FSvgSheets;
        Run.FSvgImageDocument := B.FSvgImageDocument;
        B.BaseAddChild(Run);
      end
      else if (ATree.Child(I).Element <> nil) and
        (ATree.Child(I).Element.NamespaceURI = 'http://www.w3.org/2000/svg') then
      begin
        if Tag = 'switch' then
        begin
          var Candidate := ATree.Child(I).Element;
          var UnsupportedExtension := False;
          for var Extension in Candidate.GetAttributeOrDefault('requiredExtensions', '').Split(
            [' ', #9, #10, #13], TStringSplitOptions.ExcludeEmpty) do
            if Extension <> 'http://www.w3.org/1999/xhtml' then
              UnsupportedExtension := True;
          if UnsupportedExtension or (Trim(Candidate.GetAttributeOrDefault('requiredFeatures', '')) <> '') then
            Continue;
          if Candidate.HasAttribute('systemLanguage') then
          begin
            var LanguageMatches := False;
            for var Language in Candidate.GetAttributeOrDefault('systemLanguage', '').Split([',']) do
              if MatchText(Trim(Language), ['en-US', 'en']) then
                LanguageMatches := True;
            if not LanguageMatches then
              Continue;
          end;
        end;
        AppendStyledBoxes(B, ATree.Child(I), APool, AUseChain, AUseBudget);
        if Tag = 'switch' then
          Break;
      end;
    BuildMarkers;
    Exit(B);
  end;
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
    AppendStyledBoxes(B, ATree.Child(I), APool, AUseChain, AUseBudget);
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
  for I := ABox.ChildCount - 1 downto 0 do
    if ABox.Child(I).IsSvgMarkerInstance then
      ABox.ReleaseSvgMarker(ABox.Child(I));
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
begin
  if ABox.Kind = gpBoxAnonymousBlock then
    Exit(False);
  if ScrollsAxis(ABox.OverflowFor(gpScrollHorizontal)) or
    ScrollsAxis(ABox.OverflowFor(gpScrollVertical)) then
    Exit(True);
  if (StyleLowerOf(ABox.Style, 'display') = 'flow-root') or IsInlineAtomicContainer(ABox) then
    Exit(True);
  if ABox.Kind in [gpBoxRoot, gpBoxFlex, gpBoxGrid, gpBoxTableCell, gpBoxTableWrapper, gpBoxTable,
    gpBoxReplaced, gpBoxFloat, gpBoxAbsolute, gpBoxFixed] then
    Exit(True);
  var Parent := ABox.ParentBox;
  if (Parent <> nil) and (IsFlexContainer(Parent) or IsGridContainer(Parent)) then
    Exit(True);
  var ColumnWidth := StyleLowerOf(ABox.Style, 'column-width');
  Result := ((ColumnWidth <> '') and (ColumnWidth <> 'auto')) or
    (PxVal(ABox.Style, 'column-count', 0) > 0);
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

function FirstInflowBlockChild(const ABox: TGpBox; var AFloatsBefore: Boolean): TGpBox;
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
    if IsFloatedBox(C) then
    begin
      AFloatsBefore := True;
      Continue;
    end;
    if IsAbsPosBox(C) then
      Continue;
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
      Continue;
    if IsBlockLevelBoxKind(C.Kind) or (C.Kind = gpBoxReplaced) then
      Exit(C);
  end;
end;

function BlockSizePx(const AStyle: TGpComputedStyle; const AProperty: string;
  const AContainingHeight: Double): Double;
begin
  if (AContainingHeight < 0) and (Pos('%', AStyle.GetPropertyValue(AProperty)) > 0) then
    Exit(-1);
  Result := WidthPx(AStyle, AProperty, Max(0, AContainingHeight), -1);
end;

function HeightValuePx(const AStyle: TGpComputedStyle; const AContainingHeight: Double): Double; inline;
begin
  Result := BlockSizePx(AStyle, 'height', AContainingHeight);
end;

function HeightBorderPadding(const AStyle: TGpComputedStyle): Double;
begin
  Result := 0;
  if StyleLowerOf(AStyle, 'box-sizing') = 'border-box' then
    Result := PxVal(AStyle, 'padding-top', 0) + PxVal(AStyle, 'padding-bottom', 0) +
      BorderWidthPx(AStyle, 'top') + BorderWidthPx(AStyle, 'bottom');
end;

procedure ContentHeightLimits(const AStyle: TGpComputedStyle; const ABasis, ABorderPadding: Double;
  out AMin, AMax: Double);
begin
  AMin := Max(0, BlockSizePx(AStyle, 'min-height', ABasis) - ABorderPadding);
  AMax := BlockSizePx(AStyle, 'max-height', ABasis);
  if AMax < 0 then
    AMax := MaxDouble
  else
    AMax := Max(AMin, AMax - ABorderPadding);
end;

function IsEmptyCollapsibleBox(const ABox: TGpBox; const AContainingHeight: Double): Boolean;
begin
  Result := (ABox.Kind in [gpBoxBlock, gpBoxListItem, gpBoxAnonymousBlock, gpBoxRoot]) and
    (PxVal(ABox.Style, 'padding-top', 0) = 0) and (PxVal(ABox.Style, 'padding-bottom', 0) = 0) and
    (BorderWidthPx(ABox.Style, 'top') = 0) and (BorderWidthPx(ABox.Style, 'bottom') = 0) and
    (HeightValuePx(ABox.Style, AContainingHeight) <= 0) and
    (BlockSizePx(ABox.Style, 'min-height', AContainingHeight) <= 0) and
    not EstablishesBFC(ABox);
  if not Result then
    Exit;
  for var I := 0 to ABox.ChildCount - 1 do
  begin
    var Child := ABox.Child(I);
    if (Child.Kind <> gpBoxNone) and not IsFloatedBox(Child) and not IsAbsPosBox(Child) then
      Exit(False);
  end;
end;

function TopCollapseChild(const ABox: TGpBox; var AFloatsBefore: Boolean): TGpBox;
begin
  if not (ABox.Kind in [gpBoxBlock, gpBoxListItem, gpBoxAnonymousBlock, gpBoxRoot]) or
    (PxVal(ABox.Style, 'padding-top', 0) <> 0) or (BorderWidthPx(ABox.Style, 'top') <> 0) or
    EstablishesBFC(ABox) then
    Exit(nil);
  Result := FirstInflowBlockChild(ABox, AFloatsBefore);
  if AFloatsBefore and (Result <> nil) and (Result.Kind <> gpBoxAnonymousBlock) then
  begin
    var Clear := StyleLowerOf(Result.Style, 'clear');
    if (Clear <> '') and (Clear <> 'none') then
      Result := nil;
  end;
end;

function BottomCollapsibleWithLastChild(const ABox: TGpBox;
  const AHeightDefinite: Boolean; const AMinHeight: Double): Boolean;
begin
  Result := (not AHeightDefinite) and (AMinHeight <= 0) and
    ((ABox.Kind = gpBoxBlock) or (ABox.Kind = gpBoxListItem) or
    (ABox.Kind = gpBoxAnonymousBlock) or (ABox.Kind = gpBoxRoot)) and
    (PxVal(ABox.Style, 'padding-bottom', 0) = 0) and (BorderWidthPx(ABox.Style, 'bottom') = 0) and
    not EstablishesBFC(ABox);
end;

function EffectiveMarginTop(const ABox: TGpBox; const AFloatsBefore: Boolean = False;
  const AContainingHeight: Double = -1): Double;
var
  MT0, MB0: Double;
begin
  if ABox.Kind = gpBoxAnonymousBlock then
    Exit(0); // anonymous boxes have no margins of their own (36.a)
  MT0 := PxVal(ABox.Style, 'margin-top', 0);
  MB0 := PxVal(ABox.Style, 'margin-bottom', 0);
  if IsEmptyCollapsibleBox(ABox, AContainingHeight) then
    Exit(CollapseMargin(MT0, MB0));
  Result := MT0;
  var FloatsBefore := AFloatsBefore;
  var C := TopCollapseChild(ABox, FloatsBefore);
  if C <> nil then
  begin
    var ChildBasis := HeightValuePx(ABox.Style, AContainingHeight);
    if ChildBasis >= 0 then
    begin
      var Edges := HeightBorderPadding(ABox.Style);
      var MinHeight, MaxHeight: Double;
      ContentHeightLimits(ABox.Style, AContainingHeight, Edges, MinHeight, MaxHeight);
      ChildBasis := EnsureRange(ChildBasis - Edges, MinHeight, MaxHeight);
    end;
    Result := CollapseMargin(MT0, EffectiveMarginTop(C, FloatsBefore, ChildBasis));
  end;
end;

function EffectiveMarginBottom(const ABox: TGpBox; const AContainingHeight: Double): Double;
var
  MT0, MB0: Double;
  C: TGpBox;
begin
  if ABox.Kind = gpBoxAnonymousBlock then
    Exit(0);
  MT0 := PxVal(ABox.Style, 'margin-top', 0);
  MB0 := PxVal(ABox.Style, 'margin-bottom', 0);
  if IsEmptyCollapsibleBox(ABox, AContainingHeight) then
    Exit(CollapseMargin(MT0, MB0));
  Result := MB0;
  if BottomCollapsibleWithLastChild(ABox, HeightValuePx(ABox.Style, AContainingHeight) >= 0,
    BlockSizePx(ABox.Style, 'min-height', AContainingHeight)) then
  begin
    C := LastInflowBlockChild(ABox);
    if C <> nil then
      Result := CollapseMargin(MB0, EffectiveMarginBottom(C, -1));
  end;
end;

type
  TGpFloatSide = (fsNone, fsLeft, fsRight, fsBoth);
  TGpFloatExclusion = record
    Rect: TGpLayoutRect; // margin box, in unshifted layout coordinates
    Side: TGpFloatSide;
  end;
  TGpFloatContext = TList<TGpFloatExclusion>;

function FloatSideOf(const AValue: string; const AContainingBox: TGpBox): TGpFloatSide;
begin
  if AValue = 'both' then
    Exit(fsBoth);
  if AValue = 'left' then
    Exit(fsLeft);
  if AValue = 'right' then
    Exit(fsRight);
  if (AValue <> 'inline-start') and (AValue <> 'inline-end') then
    Exit(fsNone);
  if (AValue = 'inline-start') xor (StyleLowerOf(AContainingBox.Style, 'direction') = 'rtl') then
    Result := fsLeft
  else
    Result := fsRight;
end;

function FloatClearance(const AFloats: TGpFloatContext; const ASide: TGpFloatSide;
  const AY: Double): Double;
begin
  Result := AY;
  if (AFloats = nil) or (ASide = fsNone) then
    Exit;
  for var Exclusion in AFloats do
    if (ASide = fsBoth) or (ASide = Exclusion.Side) then
      Result := Max(Result, Exclusion.Rect.Bottom);
end;

procedure FloatSpace(const AFloats: TGpFloatContext; const AX, AWidth, ATop, ABottom: Double;
  out ALeft, ARight, ANextY: Double);
begin
  ALeft := AX;
  ARight := AX + AWidth;
  ANextY := Infinity;
  if AFloats = nil then
    Exit;
  for var Exclusion in AFloats do
  begin
    var R := Exclusion.Rect;
    if (R.Height <= 0) or (R.Bottom <= ATop) or ((R.Top >= ABottom) and (R.Top > ATop)) then
      Continue;
    if (Exclusion.Side = fsLeft) and (R.Right > AX) then
    begin
      ALeft := Max(ALeft, R.Right);
      ANextY := Min(ANextY, R.Bottom);
    end
    else if (Exclusion.Side = fsRight) and (R.Left < AX + AWidth) then
    begin
      ARight := Min(ARight, R.Left);
      ANextY := Min(ANextY, R.Bottom);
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
// ---------- 37.b inline formatting context ----------

type
  TGpInlineKind = (ikText, ikSpace, ikTab, ikObject, ikOpen, ikClose, ikOpportunity, ikHyphen, ikBreak,
    ikPosition);

  TGpInlineAtom = record
    Src: TGpBox;
    Text: string;
    Kind: TGpInlineKind;
    W, H, MinW, Ascent, EdgeMargin: Double;
    Collapse, Hang, NoWrap, BreakSpaces, BreakBefore: Boolean;
    Level: Integer;
    ParagraphOffset: Integer;
    HyphenBefore: Integer; // one-based index of the discretionary hyphen at this break
    SrcOffset: Integer; // UTF-16 offset within Src.Text (39.e)
  end;

function LayoutBoxInternal(const ABox: TGpBox; const AContainingWidth, AX, AY: Double;
  const AForcedContentW, AForcedContentH: Double; const AHasForcedW, AHasForcedH: Boolean;
  const AIsRoot: Boolean = False; const AContainingHeight: Double = -1;
  const AIgnoreHeight: Boolean = False; const AFloatContext: TGpFloatContext = nil;
  const AFlowWidth: Double = -1; const AMeasureOuterWidth: PDouble = nil): TGpLayoutRect; forward;
procedure IntrinsicWidths(const ABox: TGpBox; out AMin, AMax: Double;
  const AIgnoreWidth: Boolean = False); forward;
function HEdges(const AStyle: TGpComputedStyle): Double; forward;
function VEdges(const AStyle: TGpComputedStyle): Double; forward;

function FontSizeOf(const AStyle: TGpComputedStyle): Double;
begin
  Result := PxVal(AStyle, 'font-size', 16);
  if Result < 0 then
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
  if PxV >= 0 then
    Result := PxV;
end;

function InlineFontRequest(const AStyle: TGpComputedStyle): TGpFontRequest;
var
  WStr: string;
  Code: Integer;
  N: Double;
begin
  Result := TGpTextEngine.DefaultRequest;
  Result.Families := TGpTextEngine.ParseFamilyList(AStyle.GetPropertyValue('font-family'));
  if Length(Result.Families) = 0 then
    Result.Families := ['sans-serif'];
  Result.SizePx := FontSizeOf(AStyle);
  WStr := StyleLowerOf(AStyle, 'font-weight');
  if SameText(WStr, 'bold') then
    Result.Weight := 700
  else
  begin
    Val(WStr, N, Code);
    if Code = 0 then
      Result.Weight := Trunc(N);
  end;
  var FStyle := StyleLowerOf(AStyle, 'font-style');
  if Pos('italic', FStyle) = 1 then
    Result.Style := gfsItalic
  else if Pos('oblique', FStyle) = 1 then
    Result.Style := gfsOblique;
end;

function InlineAscent(const AStyle: TGpComputedStyle; const ALineHeight: Double): Double;
begin
  var Request := InlineFontRequest(AStyle);
  var Ascent, Descent: Double;
  TGpTextEngine.Shared.FontMetrics(Request, Ascent, Descent);
  Result := Ascent + (ALineHeight - Ascent - Descent) / 2;
end;

function LastInlineBaseline(const ABox: TGpBox; out ABaseline: Double): Boolean;
begin
  if ABox.LineCount > 0 then
  begin
    ABaseline := ABox.LineRect(ABox.LineCount - 1).Top + ABox.FLastLineAscent;
    Exit(True);
  end;
  for var I := ABox.ChildCount - 1 downto 0 do
  begin
    var Child := ABox.Child(I);
    if (Child.Kind in [gpBoxBlock, gpBoxAnonymousBlock]) and not IsInlineAtomicContainer(Child) and
      LastInlineBaseline(Child, ABaseline) then
      Exit(True);
  end;
  Result := False;
end;

procedure CollectInlineAtoms(const AItem: TGpBox; const AvailW, AvailH: Double;
  const AAtoms: TList<TGpInlineAtom>; const AIntrinsic: Boolean = False);

  procedure AppendAtom(const ASrc: TGpBox; const AKind: TGpInlineKind;
    const AW, AH: Double; const AText: string = ''; const AOffset: Integer = 0;
    const AMinW: Double = -1; const AAscent: Double = -1);
  begin
    var Atom := Default(TGpInlineAtom);
    Atom.Src := ASrc;
    Atom.Kind := AKind;
    Atom.Text := AText;
    Atom.W := AW;
    Atom.MinW := AW;
    if AMinW >= 0 then
      Atom.MinW := AMinW;
    Atom.H := AH;
    Atom.Ascent := AH;
    if AAscent >= 0 then
      Atom.Ascent := AAscent;
    Atom.SrcOffset := AOffset;
    var WS := StyleLowerOf(ASrc.Style, 'white-space');
    Atom.NoWrap := (WS = 'nowrap') or (WS = 'pre');
    Atom.Collapse := (AKind = ikSpace) and not ((WS = 'pre') or (WS = 'pre-wrap') or (WS = 'break-spaces'));
    Atom.Hang := (WS = 'pre-wrap') and (AKind in [ikSpace, ikTab]);
    Atom.BreakSpaces := WS = 'break-spaces';
    AAtoms.Add(Atom);
  end;

  procedure AppendEdge(const ABox: TGpBox; const AKind: TGpInlineKind; const ASide: string);
  begin
    if ((AKind = ikOpen) and ABox.FCutInlineStart) or ((AKind = ikClose) and ABox.FCutInlineEnd) then
    begin
      AppendAtom(ABox, AKind, 0, LineHeightOf(ABox.Style));
      Exit;
    end;
    var Margin := PxVal(ABox.Style, 'margin-' + ASide, 0);
    AppendAtom(ABox, AKind, Margin + PxVal(ABox.Style, 'padding-' + ASide, 0) +
      BorderWidthPx(ABox.Style, ASide), LineHeightOf(ABox.Style));
    var Edge := AAtoms.Last;
    Edge.EdgeMargin := Margin;
    AAtoms[AAtoms.Count - 1] := Edge;
  end;

  procedure AddTextAtoms(const ABox: TGpBox);
  var
    WS: string;
    Preserve, PreserveBreaks: Boolean;
    AtomH: Double;
    S: string;
    I, Start: Integer;

  begin
    WS := StyleLowerOf(ABox.Style, 'white-space');
    Preserve := (WS = 'pre') or (WS = 'pre-wrap') or (WS = 'break-spaces');
    PreserveBreaks := Preserve or (WS = 'pre-line');
    AtomH := LineHeightOf(ABox.Style);
    S := ABox.FText;
    I := 1;
    while I <= Length(S) do
    begin
      var Ch := S[I];
      Start := I;
      Inc(I);
      if (Ch = #13) and (I <= Length(S)) and (S[I] = #10) then
        Inc(I);
      if (PreserveBreaks and CharInSet(Ch, [#10, #13])) or
        (Ch = #$2028) or (Ch = #$2029) or CharInSet(Ch, [#11, #12, #$85]) then
        AppendAtom(ABox, ikBreak, 0, AtomH, '', Start - 1)
      else if Ch = #$200B then
        AppendAtom(ABox, ikOpportunity, 0, AtomH, Ch, Start - 1)
      else if Ch = #$00AD then
        AppendAtom(ABox, ikHyphen, 0, AtomH, Ch, Start - 1)
      else if Preserve and (Ch = #9) then
        AppendAtom(ABox, ikTab, 0, AtomH, #9, Start - 1)
      else if CharInSet(Ch, [' ', #9, #10, #13]) then
        AppendAtom(ABox, ikSpace, 0, AtomH, ' ', Start - 1)
      else
      begin
        while (I <= Length(S)) and not CharInSet(S[I], [' ', #9, #10, #11, #12, #13, #$85, #$AD]) and
          (S[I] <> #$200B) and (S[I] <> #$2028) and (S[I] <> #$2029) do
          Inc(I);
        AppendAtom(ABox, ikText, 0, AtomH, Copy(S, Start, I - Start), Start - 1);
      end;
    end;
  end;

  procedure Walk(const AB: TGpBox);
  var
    Tag: string;
    RW, RH: Double;
  begin
    if AB.Kind = gpBoxNone then
      Exit;
    if IsAbsPosBox(AB) then
    begin
      if not AIntrinsic then
        AppendAtom(AB, ikPosition, 0, 0);
      Exit;
    end;
    if IsInlineAtomicContainer(AB) then
    begin
      var Edges := HEdges(AB.Style);
      if AIntrinsic then
      begin
        IntrinsicWidths(AB, RW, RH);
        AppendAtom(AB, ikObject, RH + Edges, 0, '', 0, RW + Edges);
      end
      else
      begin
        LayoutBoxInternal(AB, AvailW, 0, 0, 0, 0, False, False, True, AvailH);
        var Ascent := -1.0;
        var Baseline: Double;
        if (AB.Kind = gpBoxBlock) and not AB.ClipsOverflow and LastInlineBaseline(AB, Baseline) then
          Ascent := Baseline;
        AppendAtom(AB, ikObject, AB.FContentRect.Width + Edges,
          AB.FContentRect.Height + VEdges(AB.Style), '', 0, -1, Ascent);
      end;
      Exit;
    end;
    if AB.Kind = gpBoxInlineText then
    begin
      AddTextAtoms(AB);
      Exit;
    end;
    if AB.Kind = gpBoxMarker then
    begin
      AppendAtom(AB, ikObject, 0, LineHeightOf(AB.Style), AB.FText);
      Exit;
    end;
    if AB.Kind = gpBoxReplaced then
    begin
      ReplacedContentSize(AB, AvailW, AvailH, RW, RH);
      var MinHeight, MaxHeight: Double;
      ContentHeightLimits(AB.Style, AvailH, HeightBorderPadding(AB.Style), MinHeight, MaxHeight);
      RH := EnsureRange(RH, MinHeight, MaxHeight);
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
      AppendAtom(AB, ikObject, OW, OH);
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
      AppendAtom(AB, ikBreak, 0, LineHeightOf(AB.Style));
      Exit;
    end;
    if Tag = 'wbr' then
    begin
      AppendAtom(AB, ikOpportunity, 0, LineHeightOf(AB.Style), #$200B);
      Exit;
    end;
    var StartSide := 'left';
    var EndSide := 'right';
    if StyleLowerOf(AB.Style, 'direction') = 'rtl' then
    begin
      StartSide := 'right';
      EndSide := 'left';
    end;
    AppendEdge(AB, ikOpen, StartSide);
    for var CI := 0 to AB.ChildCount - 1 do
      Walk(AB.Child(CI));
    AppendEdge(AB, ikClose, EndSide);
  end;

begin
  Walk(AItem);
end;

function PrepareInlineAtoms(const ARaw: TList<TGpInlineAtom>; const ABase: string): TArray<TGpInlineAtom>;
var
  Prepared: TList<TGpInlineAtom>;
  Paragraph: TStringBuilder;
  Raw: TArray<TGpInlineAtom>;

  procedure PrepareParagraph(const AStart, AEnd: Integer);
  var
    Breaks, Clusters: TArray<Boolean>;
    Levels: TArray<Integer>;
    Request: TGpFontRequest;
    Ascent, Descent: Double;
    Previous, FirstOpen, Hyphen: Integer;
    LastBox: TGpBox;

    procedure AddMeasured(var AAtom: TGpInlineAtom);
    begin
      if LastBox <> AAtom.Src then
      begin
        LastBox := AAtom.Src;
        Request := InlineFontRequest(LastBox.Style);
        TGpTextEngine.Shared.FontMetrics(Request, Ascent, Descent);
      end;
      if (AAtom.Kind <> ikObject) or (AAtom.Text <> '') then
        AAtom.Ascent := Ascent + (AAtom.H - Ascent - Descent) / 2;
      if AAtom.Kind = ikHyphen then
        AAtom.MinW := TGpTextEngine.Shared.ShapeText(Request, '-').Width
      else if AAtom.Kind = ikTab then
        AAtom.W := TGpTextEngine.Shared.ShapeText(Request, ' ').Width * 8
      else if (AAtom.Kind <> ikOpportunity) and (AAtom.Text <> '') then
      begin
        AAtom.W := TGpTextEngine.Shared.ShapeText(Request, AAtom.Text).Width;
        AAtom.MinW := AAtom.W;
      end;
      Prepared.Add(AAtom);
    end;

  begin
    Paragraph.Clear;
    // Inline edges carry width but no textual boundary. Objects participate as U+FFFC.
    var InCollapsedSpace := False;
    for var I := AStart to AEnd - 1 do
    begin
      var Atom := Raw[I];
      Raw[I].ParagraphOffset := Paragraph.Length;
      if Atom.Kind in [ikOpen, ikClose, ikPosition] then
        Continue;
      if Atom.Collapse and InCollapsedSpace then
      begin
        Raw[I].ParagraphOffset := -1;
        Continue;
      end;
      InCollapsedSpace := Atom.Collapse;
      if Atom.Kind = ikObject then
        Paragraph.Append(Char($FFFC))
      else if Atom.Kind = ikTab then
        Paragraph.Append(' ')
      else
        Paragraph.Append(Atom.Text);
    end;
    var Text := Paragraph.ToString;
    SetLength(Breaks, Length(Text) + 1);
    SetLength(Clusters, Length(Text) + 1);
    Clusters[0] := True;
    for var Offset in TGpTextSegmenter.GraphemeBreaks(Text) do
      Clusters[Offset] := True;
    Clusters[Length(Text)] := True;
    for var Offset in TGpTextSegmenter.LineBreakOpportunities(Text) do
      Breaks[Offset] := Clusters[Offset];
    var CodePointLevels := TGpBidi.Levels(Text, ABase);
    SetLength(Levels, Length(Text) + 1);
    var U := 1;
    for var Level in CodePointLevels do
    begin
      Levels[U - 1] := Level;
      if (U < Length(Text)) and (Ord(Text[U]) >= $D800) and (Ord(Text[U]) <= $DBFF) and
        (Ord(Text[U + 1]) >= $DC00) and (Ord(Text[U + 1]) <= $DFFF) then
      begin
        Inc(U);
        Levels[U - 1] := Level;
      end;
      Inc(U);
    end;
    Levels[High(Levels)] := Ord(ABase = 'rtl');
    Previous := -1;
    FirstOpen := -1;
    Hyphen := 0;
    LastBox := nil;
    for var I := AStart to AEnd - 1 do
    begin
      var Atom := Raw[I];
      var Offset := Atom.ParagraphOffset;
      if Offset < 0 then
        Continue;
      Atom.Level := Levels[Offset];
      if Atom.Kind = ikPosition then
      begin
        Prepared.Add(Atom);
        Continue;
      end;
      if Atom.Kind in [ikOpen, ikClose] then
      begin
        if (Atom.Kind = ikOpen) and (FirstOpen < 0) then
          FirstOpen := Prepared.Count
        else if (Atom.Kind = ikClose) and (FirstOpen < 0) and (Offset > 0) then
          Atom.Level := Levels[Offset - 1];
        AddMeasured(Atom);
        Continue;
      end;
      if Previous >= 0 then
      begin
        var Prev := Raw[Previous];
        Atom.BreakBefore := Clusters[Offset] and not (Atom.NoWrap and Prev.NoWrap) and
          (Breaks[Offset] or (Prev.BreakSpaces and (Prev.Kind in [ikSpace, ikTab])));
        if Atom.BreakBefore and (Prev.Kind = ikHyphen) then
          Atom.HyphenBefore := Hyphen;
        if Atom.BreakBefore and (FirstOpen >= 0) then
        begin
          var Open := Prepared[FirstOpen];
          // Move an opening edge with its first content to the next line.
          Open.BreakBefore := True;
          Open.HyphenBefore := Atom.HyphenBefore;
          Prepared[FirstOpen] := Open;
          Atom.BreakBefore := False;
          Atom.HyphenBefore := 0;
        end;
      end;
      Previous := I;
      FirstOpen := -1;
      if Atom.Kind <> ikText then
      begin
        AddMeasured(Atom);
        if Atom.Kind = ikHyphen then
          Hyphen := Prepared.Count;
        Continue;
      end;
      var Start := 0;
      for var J := 1 to Length(Atom.Text) do
        if (J = Length(Atom.Text)) or (Clusters[Offset + J] and
          ((not Atom.NoWrap and Breaks[Offset + J]) or (Levels[Offset + J] <> Levels[Offset + Start]))) then
        begin
          var Piece := Atom;
          Piece.Text := Copy(Atom.Text, Start + 1, J - Start);
          Piece.SrcOffset := Atom.SrcOffset + Start;
          Piece.Level := Levels[Offset + Start];
          if Start > 0 then
            Piece.BreakBefore := not Atom.NoWrap and Breaks[Offset + Start];
          AddMeasured(Piece);
          Start := J;
        end;
    end;
  end;

begin
  Raw := ARaw.ToArray;
  Prepared := TList<TGpInlineAtom>.Create;
  Paragraph := TStringBuilder.Create;
  try
    var Start := 0;
    for var I := 0 to High(Raw) do
      if Raw[I].Kind = ikBreak then
      begin
        PrepareParagraph(Start, I);
        var BreakAtom := Raw[I];
        BreakAtom.Ascent := InlineAscent(BreakAtom.Src.Style, BreakAtom.H);
        BreakAtom.Level := Ord(ABase = 'rtl');
        Prepared.Add(BreakAtom);
        Start := I + 1;
      end;
    PrepareParagraph(Start, Length(Raw));
    Result := Prepared.ToArray;
  finally
    Paragraph.Free;
    Prepared.Free;
  end;
end;

function InlineAdvance(const AAtom: TGpInlineAtom; const AX: Double): Double;
begin
  Result := AAtom.W;
  if (AAtom.Kind = ikTab) and (Result > 0) then
    Result := (Floor(AX / Result) + 1) * Result - AX;
end;

function InlineEdge(const AAtom: TGpInlineAtom): Boolean; inline;
begin
  Result := AAtom.Kind in [ikOpen, ikClose];
end;

type
  TGpInlineMeasure = record
    Width, Trailing: Double;
    HasContent: Boolean;
    procedure Add(const AAtom: TGpInlineAtom; const AMinContent: Boolean = False);
    function TrimmedWidth: Double;
  end;

procedure TGpInlineMeasure.Add(const AAtom: TGpInlineAtom; const AMinContent: Boolean);
begin
  if (AAtom.Kind in [ikOpportunity, ikHyphen, ikPosition]) or (AAtom.Collapse and not HasContent) then
    Exit;
  var Advance := InlineAdvance(AAtom, Width);
  if AMinContent and (AAtom.Kind <> ikTab) then
    Advance := AAtom.MinW;
  Width := Width + Advance;
  if AAtom.Collapse or AAtom.Hang then
    Trailing := Trailing + Advance
  else if not InlineEdge(AAtom) then
    Trailing := 0;
  HasContent := HasContent or not InlineEdge(AAtom);
end;

function TGpInlineMeasure.TrimmedWidth: Double;
begin
  Result := Width - Trailing;
end;

function UnionInlineRects(const A, B: TGpLayoutRect): TGpLayoutRect;
begin
  var X := Min(A.Left, B.Left);
  var Y := Min(A.Top, B.Top);
  Result := TGpLayoutRect.Create(X, Y, Max(A.Right, B.Right) - X, Max(A.Bottom, B.Bottom) - Y);
end;

function LayoutInlineRun(const AContainer: TGpBox; const AItems: TArray<TGpBox>;
  const AX, AY, AWidth, AHeight: Double; const AFloats: TGpFloatContext): Double;
type
  TVerticalExtents = record
    Ascent, Descent, FontAscent: Double;
  end;
  TVerticalPlacement = record
    Group: TGpBox; // nil shares the container's baseline
    Shift: Double;
  end;
var
  Atoms: TArray<TGpInlineAtom>;
  PlacedText: TArray<TGpTextFragment>;
  LastLine: TDictionary<TGpBox, Integer>;
  Metrics: TDictionary<TGpBox, TVerticalExtents>;
  Groups: TDictionary<TGpBox, TVerticalExtents>;
  Struts: TDictionary<TGpBox, Byte>;
  LineY, Available, LineLeft, LineRight, BandHeight, NextFloatY, BaseAscent, BaseDescent: Double;
  BaseDirection, TextAlign: string;
  BaseLevel: Integer;

  function BoxMetrics(const ABox: TGpBox): TVerticalExtents;
  begin
    if not Metrics.TryGetValue(ABox, Result) then
    begin
      var H := LineHeightOf(ABox.Style);
      Result.Ascent := InlineAscent(ABox.Style, H);
      Result.Descent := H - Result.Ascent;
      Result.FontAscent := Result.Ascent + (FontSizeOf(ABox.Style) - H) / 2;
      Metrics.Add(ABox, Result);
    end;
  end;

  function VerticalPlacement(const ABox: TGpBox; const AExtents: TVerticalExtents): TVerticalPlacement;
  begin
    Result := Default(TVerticalPlacement);
    var Box := ABox;
    while (Box <> nil) and (Box <> AContainer) do
    begin
      if Box.Kind <> gpBoxInlineText then
      begin
        var Align := StyleLowerOf(Box.Style, 'vertical-align');
        var Parent := Box.ParentBox;
        if Parent = nil then
          Parent := AContainer;
        var Extents := AExtents;
        if Box <> ABox then
          Extents := BoxMetrics(Box);
        if (Align = 'top') or (Align = 'bottom') then
        begin
          Result.Group := Box;
          Exit;
        end;
        if Align = 'middle' then
          Result.Shift := Result.Shift + (Extents.Descent - Extents.Ascent) / 2 + FontSizeOf(Parent.Style) * 0.25
        else if Align = 'sub' then
          Result.Shift := Result.Shift - FontSizeOf(Parent.Style) * 0.2
        else if Align = 'super' then
          Result.Shift := Result.Shift + FontSizeOf(Parent.Style) * 0.33
        else if Align = 'text-top' then
          Result.Shift := Result.Shift + BoxMetrics(Parent).FontAscent - Extents.Ascent
        else if Align = 'text-bottom' then
          Result.Shift := Result.Shift + Extents.Descent -
            (FontSizeOf(Parent.Style) - BoxMetrics(Parent).FontAscent)
        else if (Align <> '') and (Align <> 'baseline') then
          Result.Shift := Result.Shift + WidthPx(Box.Style, 'vertical-align', LineHeightOf(Box.Style), 0);
      end;
      Box := Box.ParentBox;
    end;
  end;

  function BaselineOf(const APlacement: TVerticalPlacement; const AAscent, ALineHeight: Double): Double;
  begin
    Result := LineY + AAscent;
    if APlacement.Group <> nil then
    begin
      var Extents := Groups[APlacement.Group];
      if StyleLowerOf(APlacement.Group.Style, 'vertical-align') = 'top' then
        Result := LineY + Extents.Ascent
      else
        Result := LineY + ALineHeight - Extents.Descent;
    end;
    Result := Result - APlacement.Shift;
  end;

  procedure Place(const AIndex: Integer; const AX, AY, AAdvance, AAscent, ALineHeight: Double);
  begin
    var AAtom := Atoms[AIndex];
    var Box := AAtom.Src;
    if AAtom.Kind = ikPosition then
    begin
      Box.FStaticRect := TGpLayoutRect.Create(AX, LineY, 0, 0);
      Box.FHasStaticPosition := True;
      Exit;
    end;
    var R := TGpLayoutRect.Create(AX, AY, Max(0, AAdvance), AAtom.H);
    if IsInlineAtomicContainer(Box) then
    begin
      LayoutBoxInternal(Box, Available, AX, AY, Box.FContentRect.Width, 0, True, False, True, AHeight);
      R := Box.FRect;
    end
    else if AAtom.Kind = ikObject then
    begin
      var ML := PxVal(Box.Style, 'margin-left', 0);
      var MT := PxVal(Box.Style, 'margin-top', 0);
      R := TGpLayoutRect.Create(AX + ML, AY + MT,
        Max(0, R.Width - ML - PxVal(Box.Style, 'margin-right', 0)),
        Max(0, R.Height - MT - PxVal(Box.Style, 'margin-bottom', 0)));
      if IsFrameElement(Box.Element) then
        Box.FFrameRect := Box.FFrameRect.Offset(AX, AY);
    end;
    if (AAtom.Text <> '') and (AAtom.Kind in [ikText, ikObject, ikHyphen]) then
    begin
      PlacedText[AIndex].Rect := R;
      PlacedText[AIndex].Text := AAtom.Text;
      if AAtom.Kind = ikHyphen then
        PlacedText[AIndex].Text := '-';
      PlacedText[AIndex].Offset := AAtom.SrcOffset;
      PlacedText[AIndex].BaselineOffset := AAtom.Ascent;
      PlacedText[AIndex].RightToLeft := Odd(AAtom.Level);
    end;
    var LineIndex := AContainer.LineCount;
    while (Box <> nil) and (Box <> AContainer) do
    begin
      var IsInline := Box.Kind in [gpBoxInline, gpBoxAnonymousInline];
      if IsInline and (AAtom.Kind <> ikBreak) then
      begin
        var Extents := BoxMetrics(Box);
        var Baseline := BaselineOf(VerticalPlacement(Box, Extents), AAscent, ALineHeight);
        var TopEdge := PxVal(Box.Style, 'padding-top', 0) + BorderWidthPx(Box.Style, 'top');
        var BottomEdge := PxVal(Box.Style, 'padding-bottom', 0) + BorderWidthPx(Box.Style, 'bottom');
        var Left := AX;
        var Width := AAdvance;
        if (Box = AAtom.Src) and InlineEdge(AAtom) then
        begin
          Width := Width - AAtom.EdgeMargin;
          if (AAtom.Kind = ikOpen) xor (StyleLowerOf(Box.Style, 'direction') = 'rtl') then
            Left := Left + AAtom.EdgeMargin;
        end;
        R := TGpLayoutRect.Create(Left, Baseline - Extents.FontAscent - TopEdge, Max(0, Width),
          FontSizeOf(Box.Style) + TopEdge + BottomEdge);
      end;
      var PriorLine: Integer;
      var Seen := LastLine.TryGetValue(Box, PriorLine);
      if Seen then
        Box.FRect := UnionInlineRects(Box.FRect, R)
      else
        Box.FRect := R;
      if IsInline and (AAtom.Kind <> ikBreak) then
      begin
        var N := High(Box.FBoxFragments);
        if (N < 0) or not Seen or (PriorLine <> LineIndex) or
          (R.Left > Box.FBoxFragments[N].Rect.Right + 0.00001) then
        begin
          Inc(N);
          SetLength(Box.FBoxFragments, N + 1);
          Box.FBoxFragments[N].Rect := R;
          Box.FBoxFragments[N].BlockStart := True;
          Box.FBoxFragments[N].BlockEnd := True;
          Box.FBoxFragments[N].IsInline := True;
        end
        else
          Box.FBoxFragments[N].Rect := UnionInlineRects(Box.FBoxFragments[N].Rect, R);
        if Box = AAtom.Src then
        begin
          if AAtom.Kind = ikOpen then
            Box.FBoxFragments[N].InlineStart := not Box.FCutInlineStart;
          if AAtom.Kind = ikClose then
            Box.FBoxFragments[N].InlineEnd := not Box.FCutInlineEnd;
        end;
      end;
      LastLine.AddOrSetValue(Box, LineIndex);
      Box := Box.ParentBox;
    end;
  end;

  function FlushLine(const AStart, AEnd: Integer; const ASoftWrap: Boolean): Boolean;
  type
    TPlacement = record
      Index, Level: Integer;
      Width: Double;
      Vertical: TVerticalPlacement;
    end;
  var
    First, Last, Count, SpaceCount, HighestLevel: Integer;
    Ascent, Descent, LineW, Advance, Extra, AlignOff: Double;
    Line: TArray<TPlacement>;

    procedure IncludeExtents(const APlacement: TVerticalPlacement; const AExtents: TVerticalExtents);
    begin
      var Extents := AExtents;
      Extents.Ascent := Extents.Ascent + APlacement.Shift;
      Extents.Descent := Extents.Descent - APlacement.Shift;
      if APlacement.Group <> nil then
      begin
        var Group: TVerticalExtents;
        if Groups.TryGetValue(APlacement.Group, Group) then
        begin
          Extents.Ascent := Max(Extents.Ascent, Group.Ascent);
          Extents.Descent := Max(Extents.Descent, Group.Descent);
        end;
        Groups.AddOrSetValue(APlacement.Group, Extents);
      end
      else
      begin
        Ascent := Max(Ascent, Extents.Ascent);
        Descent := Max(Descent, Extents.Descent);
      end;
    end;

  begin
    Result := True;
    Groups.Clear;
    Struts.Clear;
    var Hyphen := -1;
    if ASoftWrap then
      Hyphen := Atoms[AEnd].HyphenBefore - 1;
    First := AStart;
    while (First < AEnd) and (Atoms[First].Collapse or InlineEdge(Atoms[First]) or
      (Atoms[First].Kind in [ikHyphen, ikOpportunity, ikPosition])) do
      Inc(First);
    Last := AEnd - 1;
    while (Last >= First) and (Atoms[Last].Collapse or Atoms[Last].Hang or
      InlineEdge(Atoms[Last]) or (Atoms[Last].Kind in [ikHyphen, ikOpportunity, ikBreak, ikPosition])) do
      Dec(Last);
    Ascent := BaseAscent;
    Descent := BaseDescent;
    LineW := 0;
    Advance := 0;
    SpaceCount := 0;
    Count := 0;
    HighestLevel := BaseLevel;
    var HasLine := False;
    SetLength(Line, AEnd - AStart);
    for var I := AStart to AEnd - 1 do
    begin
      var Atom := Atoms[I];
      if (Atom.Kind in [ikHyphen, ikOpportunity]) and (I <> Hyphen) then
        Continue;
      if Atom.Collapse and ((I < First) or (I > Last)) then
        Continue;
      if Atom.Kind = ikPosition then
      begin
        Line[Count].Index := I;
        Line[Count].Level := Atom.Level;
        Inc(Count);
        Continue;
      end;
      HasLine := HasLine or not InlineEdge(Atom) or (Atom.W <> 0) or
        (PxVal(Atom.Src.Style, 'padding-top', 0) + PxVal(Atom.Src.Style, 'padding-bottom', 0) +
        BorderWidthPx(Atom.Src.Style, 'top') + BorderWidthPx(Atom.Src.Style, 'bottom') > 0);
      Line[Count].Index := I;
      Line[Count].Level := Atom.Level;
      if (I > Last) and (Atom.Kind in [ikSpace, ikTab]) then
        Line[Count].Level := BaseLevel;
      HighestLevel := Max(HighestLevel, Line[Count].Level);
      Line[Count].Width := InlineAdvance(Atom, Advance);
      if I = Hyphen then
        Line[Count].Width := Atom.MinW;
      Advance := Advance + Line[Count].Width;
      if not (Atom.Hang and (I > Last)) then
        LineW := LineW + Line[Count].Width;
      if (Atom.Kind = ikSpace) and (I < Last) then
        Inc(SpaceCount);
      var Extents := Default(TVerticalExtents);
      Extents.Ascent := Atom.Ascent;
      Extents.Descent := Atom.H - Atom.Ascent;
      var Placement := VerticalPlacement(Atom.Src, Extents);
      Line[Count].Vertical := Placement;
      IncludeExtents(Placement, Extents);
      var Parent := Atom.Src.ParentBox;
      while (Parent <> nil) and (Parent <> AContainer) and not Struts.ContainsKey(Parent) do
      begin
        Struts.Add(Parent, 0);
        Extents := BoxMetrics(Parent);
        IncludeExtents(VerticalPlacement(Parent, Extents), Extents);
        Parent := Parent.ParentBox;
      end;
      Inc(Count);
    end;
    if not HasLine then
    begin
      var X := LineLeft;
      if BaseLevel = 1 then
        X := LineRight;
      for var I := AStart to AEnd - 1 do
        if Atoms[I].Kind = ikPosition then
          Place(I, X, LineY, 0, 0, 0);
      Exit;
    end;
    for var Group in Groups do
      if StyleLowerOf(Group.Key.Style, 'vertical-align') = 'bottom' then
        Ascent := Max(Ascent, Group.Value.Ascent + Group.Value.Descent - Descent);
    var LineH := Ascent + Descent;
    for var Group in Groups do
      LineH := Max(LineH, Group.Value.Ascent + Group.Value.Descent);
    // A tall line can reach a lower float. Recheck before emitting fragments.
    if (AFloats <> nil) and (AFloats.Count > 0) and (LineH > BandHeight) then
    begin
      BandHeight := LineH;
      var Left, Right, NextY: Double;
      FloatSpace(AFloats, AX, AWidth, LineY, LineY + BandHeight, Left, Right, NextY);
      if (Left <> LineLeft) or (Right <> LineRight) then
        Exit(False);
      NextFloatY := NextY;
    end;
    if (LineW > Available) and (NextFloatY < Infinity) then
    begin
      LineY := NextFloatY;
      BandHeight := 0;
      Exit(False);
    end;
    Extra := 0;
    AlignOff := 0;
    if TextAlign = 'center' then
      AlignOff := (Available - LineW) / 2
    else if TextAlign = 'right' then
      AlignOff := Available - LineW
    else if (TextAlign = 'justify') and ASoftWrap and (SpaceCount > 0) then
      Extra := Max(0, Available - LineW) / SpaceCount
    else if (TextAlign = 'justify') and (BaseLevel = 1) then
      AlignOff := Available - LineW;
    // UAX #9 L2: reorder whole shaped pieces, leaving each piece in logical order.
    for var Level := HighestLevel downto 1 do
    begin
      var I := 0;
      while I < Count do
      begin
        if Line[I].Level < Level then
        begin
          Inc(I);
          Continue;
        end;
        var J := I;
        while (I < Count) and (Line[I].Level >= Level) do
          Inc(I);
        var K := I - 1;
        while J < K do
        begin
          var Temp := Line[J];
          Line[J] := Line[K];
          Line[K] := Temp;
          Inc(J);
          Dec(K);
        end;
      end;
    end;
    var X := LineLeft + AlignOff;
    if BaseLevel = 1 then
      X := X - (Advance - LineW);
    for var I := 0 to Count - 1 do
    begin
      var P := Line[I];
      var Atom := Atoms[P.Index];
      var Y := BaselineOf(P.Vertical, Ascent, LineH) - Atom.Ascent;
      if (Atom.Kind = ikSpace) and (P.Index < Last) then
        P.Width := P.Width + Extra;
      Place(P.Index, X, Y, P.Width, Ascent, LineH);
      X := X + P.Width;
    end;
    var N := AContainer.LineCount;
    SetLength(AContainer.FLineRects, N + 1);
    AContainer.FLineRects[N] := TGpLayoutRect.Create(LineLeft + AlignOff,
      LineY, LineW + Extra * SpaceCount, LineH);
    AContainer.FLastLineAscent := Ascent;
    LineY := LineY + LineH;
  end;

begin
  BaseDirection := StyleLowerOf(AContainer.Style, 'direction');
  BaseLevel := Ord(BaseDirection = 'rtl');
  if BaseLevel = 0 then
    BaseDirection := 'ltr';
  var Raw := TList<TGpInlineAtom>.Create;
  try
    for var Item in AItems do
      CollectInlineAtoms(Item, AWidth, AHeight, Raw);
    for var Atom in Raw do
    begin
      Atom.Src.FTextFragments := nil;
      Atom.Src.FInlineFormatted := True;
      Atom.Src.FBoxFragments := nil;
      if not IsInlineAtomicContainer(Atom.Src) then
        Atom.Src.FRect := Default(TGpLayoutRect);
    end;
    Atoms := PrepareInlineAtoms(Raw, BaseDirection);
  finally
    Raw.Free;
  end;
  SetLength(PlacedText, Length(Atoms));
  TextAlign := StyleLowerOf(AContainer.Style, 'text-align');
  if (TextAlign = '') or (TextAlign = 'start') or (TextAlign = 'end') then
    if (BaseLevel = 1) xor (TextAlign = 'end') then
      TextAlign := 'right'
    else
      TextAlign := 'left';
  var H := LineHeightOf(AContainer.Style);
  BaseAscent := InlineAscent(AContainer.Style, H);
  BaseDescent := H - BaseAscent;
  LineY := AY;
  LastLine := TDictionary<TGpBox, Integer>.Create;
  Metrics := TDictionary<TGpBox, TVerticalExtents>.Create;
  Groups := TDictionary<TGpBox, TVerticalExtents>.Create;
  Struts := TDictionary<TGpBox, Byte>.Create;
  try
    var Start := 0;
    BandHeight := 0;
    while Start < Length(Atoms) do
    begin
      FloatSpace(AFloats, AX, AWidth, LineY, LineY + BandHeight, LineLeft, LineRight, NextFloatY);
      Available := Max(0, LineRight - LineLeft);
      var Measure := Default(TGpInlineMeasure);
      var Candidate := -1;
      var I := Start;
      while I < Length(Atoms) do
      begin
        var Atom := Atoms[I];
        if Atom.Kind = ikBreak then
          Break;
        if Atom.BreakBefore and Measure.HasContent then
        begin
          if Measure.TrimmedWidth > Available then
            Break;
          var BreakWidth := Measure.TrimmedWidth;
          if Atom.HyphenBefore > 0 then
            BreakWidth := BreakWidth + Atoms[Atom.HyphenBefore - 1].MinW;
          if BreakWidth <= Available then
            Candidate := I;
        end;
        Measure.Add(Atom);
        if (Measure.TrimmedWidth > Available) and (Candidate > Start) then
        begin
          I := Candidate;
          Break;
        end;
        Inc(I);
      end;
      var Forced := (I < Length(Atoms)) and (Atoms[I].Kind = ikBreak);
      if Forced then
        Inc(I);
      if FlushLine(Start, I, not Forced and (I < Length(Atoms))) then
      begin
        Start := I;
        BandHeight := 0;
      end;
    end;
  finally
    Struts.Free;
    Groups.Free;
    Metrics.Free;
    LastLine.Free;
  end;
  for var I := 0 to High(PlacedText) do
    if PlacedText[I].Text <> '' then
    begin
      var Box := Atoms[I].Src;
      var N := Length(Box.FTextFragments);
      SetLength(Box.FTextFragments, N + 1);
      Box.FTextFragments[N] := PlacedText[I];
    end;
  Result := LineY - AY;
end;

// ---------- 37.j SVG layout ----------

{$I Gp.SvgGeometry.inc}

function ReadSvgNumber(const S: string; var I: Integer; out N: Double): Boolean;
begin
  Result := False;
  if I > Length(S) then
    Exit;
  var Start := I;
  if CharInSet(S[I], ['+', '-']) then
    Inc(I);
  while (I <= Length(S)) and CharInSet(S[I], ['0'..'9']) do
    Inc(I);
  if (I <= Length(S)) and (S[I] = '.') then
  begin
    Inc(I);
    while (I <= Length(S)) and CharInSet(S[I], ['0'..'9']) do
      Inc(I);
  end;
  if (I <= Length(S)) and CharInSet(S[I], ['e', 'E']) then
  begin
    Inc(I);
    if (I <= Length(S)) and CharInSet(S[I], ['+', '-']) then
      Inc(I);
    while (I <= Length(S)) and CharInSet(S[I], ['0'..'9']) do
      Inc(I);
  end;
  var Code: Integer;
  Val(Copy(S, Start, I - Start), N, Code);
  Result := (I > Start) and (Code = 0) and not IsNan(N) and not IsInfinite(N);
end;

function ParseSvgNumberList(const S: string; const AMax: Integer): TArray<Double>;
begin
  Result := nil;
  var I := 1;
  var Count := 0;
  while Count < AMax do
  begin
    while (I <= Length(S)) and CharInSet(S[I], [' ', #9, #10, #13, ',']) do
      Inc(I);
    var N: Double;
    if not ReadSvgNumber(S, I, N) then
      Break;
    if Count = Length(Result) then
      SetLength(Result, Min(AMax, Max(8, Count * 2)));
    Result[Count] := N;
    Inc(Count);
  end;
  SetLength(Result, Count);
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
    Nums := ParseSvgNumberList(ArgStr, 7);
    M := TGpMatrix.Identity;
    if Name = 'translate' then
    begin
      if Length(Nums) = 1 then
        M := TGpMatrix.Translation(Nums[0], 0);
      if Length(Nums) = 2 then
        M := TGpMatrix.Translation(Nums[0], Nums[1]);
    end
    else if Name = 'scale' then
    begin
      if Length(Nums) = 2 then
        M := TGpMatrix.Scaling(Nums[0], Nums[1])
      else if Length(Nums) = 1 then
        M := TGpMatrix.Scaling(Nums[0]);
    end
    else if Name = 'rotate' then
    begin
      if Length(Nums) in [1, 3] then
      begin
        AngleRad := Nums[0] * Pi / 180;
        if Length(Nums) = 3 then
          M := TGpMatrix.Translation(Nums[1], Nums[2]) * TGpMatrix.Rotation(AngleRad) *
            TGpMatrix.Translation(-Nums[1], -Nums[2])
        else
          M := TGpMatrix.Rotation(AngleRad);
      end;
    end
    else if Name = 'skewx' then
    begin
      if Length(Nums) = 1 then
      begin
        M := TGpMatrix.Identity;
        M.C := Tan(Nums[0] * Pi / 180);
      end;
    end
    else if Name = 'skewy' then
    begin
      if Length(Nums) = 1 then
      begin
        M := TGpMatrix.Identity;
        M.B := Tan(Nums[0] * Pi / 180);
      end;
    end
    else if Name = 'matrix' then
    begin
      if Length(Nums) = 6 then
        M := TGpMatrix.Create(Nums[0], Nums[1], Nums[2], Nums[3], Nums[4], Nums[5]);
    end;
    Result := Result * M;
    Rest := Trim(Copy(Rest, I + ArgsEnd, MaxInt));
    if Rest.StartsWith(',') then
      Rest := Trim(Copy(Rest, 2, MaxInt));
  end;
end;

function SvgTransform(const Box: TGpBox; const Reference: TGpLayoutRect): TGpMatrix;
begin
  var Text := Trim(Box.Style.GetPropertyValue('transform'));
  if Box.Style.SvgPresentationTransform then
    Exit(ParseSvgTransform(Text));
  Result := TGpMatrix.Identity;
  while (Text <> '') and not SameText(Text, 'none') do
  begin
    var Open := Pos('(', Text);
    if Open = 0 then
      Break;
    var Close := Open + 1;
    var Depth := 1;
    while (Close <= Length(Text)) and (Depth > 0) do
    begin
      if Text[Close] = '(' then Inc(Depth);
      if Text[Close] = ')' then Dec(Depth);
      Inc(Close);
    end;
    if Depth <> 0 then
      Break;
    var Name := LowerCase(Trim(Copy(Text, 1, Open - 1)));
    var Args := SvgTokens(Copy(Text, Open + 1, Close - Open - 2));
    Text := Trim(Copy(Text, Close, MaxInt));
    if Length(Args) = 0 then
      Break;
    var Next := TGpMatrix.Identity;
    if Name = 'translate' then
    begin
      var Y := 0.0;
      if Length(Args) > 1 then Y := SvgLength(Box, Args[1], 0, Reference.Height);
      Next := TGpMatrix.Translation(SvgLength(Box, Args[0], 0, Reference.Width), Y);
    end
    else if Name = 'translatex' then
      Next := TGpMatrix.Translation(SvgLength(Box, Args[0], 0, Reference.Width), 0)
    else if Name = 'translatey' then
      Next := TGpMatrix.Translation(0, SvgLength(Box, Args[0], 0, Reference.Height))
    else if (Name = 'rotate') or (Name = 'rotatez') then
      Next := TGpMatrix.Rotation(SvgAngle(Args[0]))
    else if (Name = 'skew') or (Name = 'skewx') or (Name = 'skewy') then
    begin
      if Name = 'skewy' then
        Next.B := Tan(SvgAngle(Args[0]))
      else
      begin
        Next.C := Tan(SvgAngle(Args[0]));
        if (Name = 'skew') and (Length(Args) > 1) then
          Next.B := Tan(SvgAngle(Args[1]));
      end;
    end
    else if Name = 'scalex' then
      Next := TGpMatrix.Scaling(SvgLength(Box, Args[0], 1, 1), 1)
    else if Name = 'scaley' then
      Next := TGpMatrix.Scaling(1, SvgLength(Box, Args[0], 1, 1))
    else if Name = 'scale' then
    begin
      var X := SvgLength(Box, Args[0], 1, 1);
      var Y := X;
      if Length(Args) > 1 then Y := SvgLength(Box, Args[1], 1, 1);
      Next := TGpMatrix.Scaling(X, Y);
    end
    else if Name = 'matrix' then
      Next := ParseSvgTransform('matrix(' + string.Join(',', Args) + ')');
    Result := Result * Next;
  end;
end;

function SvgOrigin(const Box: TGpBox; const R: TGpLayoutRect): TGpPointF;
begin
  var Tokens := SvgTokens(LowerCase(Box.Style.GetPropertyValue('transform-origin')));
  if Length(Tokens) = 0 then
    Exit(TGpPointF.Create(R.Left, R.Top));
  var X := Tokens[0];
  var Y := 'center';
  if Length(Tokens) > 1 then
    Y := Tokens[1];
  if (X = 'top') or (X = 'bottom') or (Y = 'left') or (Y = 'right') then
  begin
    var Swap := X;
    X := Y;
    Y := Swap;
  end;
  Result := TGpPointF.Create(R.Left, R.Top);
  if X = 'center' then Result.X := Result.X + R.Width / 2
  else if X = 'right' then Result.X := Result.X + R.Width
  else if X <> 'left' then Result.X := Result.X + SvgLength(Box, X, 0, R.Width);
  if Y = 'center' then Result.Y := Result.Y + R.Height / 2
  else if Y = 'bottom' then Result.Y := Result.Y + R.Height
  else if Y <> 'top' then Result.Y := Result.Y + SvgLength(Box, Y, 0, R.Height);
end;

function SvgElementTransform(const Box: TGpBox; const Reference: TGpLayoutRect): TGpMatrix;
begin
  Result := SvgTransform(Box, Reference);
  if Box.Style.SvgPresentationTransform and not Box.Style.SvgDeclaredTransformOrigin then
    Exit;
  var Origin := SvgOrigin(Box, Reference);
  Result := TGpMatrix.Translation(Origin.X, Origin.Y) * Result * TGpMatrix.Translation(-Origin.X, -Origin.Y);
end;

function SvgBoxReference(const Box: TGpBox; out IncludeStroke: Boolean): Boolean;
begin
  var Kind := LowerCase(Box.Style.GetPropertyValue('transform-box'));
  IncludeStroke := (Kind = 'stroke-box') or (Kind = 'border-box');
  Result := IncludeStroke or (Kind = 'fill-box') or (Kind = 'content-box');
end;

function SvgViewBox(const El: TGpElement; out R: TGpLayoutRect): Boolean;
begin
  var Values := ParseSvgNumberList(El.GetAttributeOrDefault('viewBox', ''), 5);
  Result := (Length(Values) = 4) and (Values[2] >= 0) and (Values[3] >= 0);
  if Result then
    R := TGpLayoutRect.Create(Values[0], Values[1], Values[2], Values[3]);
end;

function SvgViewBoxMapping(const PAR: string; const R: TGpLayoutRect; W, H: Double): TGpMatrix;
begin
  var SX := W / R.Width;
  var SY := H / R.Height;
  var AlignmentText := LowerCase(Trim(PAR));
  if AlignmentText.StartsWith('defer ') then
    AlignmentText := Trim(Copy(AlignmentText, 7, MaxInt));
  var X := 0.0;
  var Y := 0.0;
  if not AlignmentText.StartsWith('none') then
  begin
    if AlignmentText.EndsWith('slice') then
      SX := Max(SX, SY)
    else
      SX := Min(SX, SY);
    SY := SX;
    var Alignment := AlignmentText.Split([' ', #9, #10, #13], TStringSplitOptions.ExcludeEmpty);
    var Align := 'xmidymid';
    if (Length(Alignment) > 0) and (Length(Alignment[0]) = 8) then
      Align := Alignment[0];
    if Align.StartsWith('xmax') then X := W - R.Width * SX
    else if not Align.StartsWith('xmin') then X := (W - R.Width * SX) / 2;
    if Align.EndsWith('ymax') then Y := H - R.Height * SY
    else if not Align.EndsWith('ymin') then Y := (H - R.Height * SY) / 2;
  end;
  Result := TGpMatrix.Translation(X, Y) * TGpMatrix.Scaling(SX, SY) * TGpMatrix.Translation(-R.Left, -R.Top);
end;

function SvgIntrinsicRatio(const Box: TGpBox): Double;
begin
  var Natural := 0.0;
  var Width := SvgLength(Box, Box.Element.GetAttributeOrDefault('width', ''), -1, -1);
  var Height := SvgLength(Box, Box.Element.GetAttributeOrDefault('height', ''), -1, -1);
  if (Width > 0) and (Height > 0) then
    Natural := Width / Height
  else
  begin
    var R: TGpLayoutRect;
    if SvgViewBox(Box.Element, R) and (R.Width > 0) and (R.Height > 0) then
      Natural := R.Width / R.Height;
  end;
  var Text := LowerCase(Box.Style.GetPropertyValue('aspect-ratio'));
  if Text.Contains('auto') and (Natural > 0) then
    Exit(Natural);
  var Parts := Text.Replace('auto', '').Split(['/']);
  if (Length(Parts) = 1) or (Length(Parts) = 2) then
  begin
    var W := SvgLength(Box, Trim(Parts[0]), 0, -1);
    var H := 1.0;
    if Length(Parts) = 2 then H := SvgLength(Box, Trim(Parts[1]), 0, -1);
    if (W > 0) and (H > 0) then
      Exit(W / H);
  end;
  Result := Natural;
end;

function SvgAutoWidth(const Box: TGpBox; AHeightBasis: Double; AHeightEdges: Double = 0): Double;
begin
  var Ratio := SvgIntrinsicRatio(Box);
  if Ratio <= 0 then
    Exit(300);
  var H := SvgLength(Box, Box.Style.GetPropertyValue('height'), -1, AHeightBasis);
  if H >= 0 then
    Exit(Max(0, H - AHeightEdges) * Ratio);
  Result := Min(300, 150 * Ratio);
end;

procedure AppendSvgSampledPath(const AD: string; const AMatrix: TGpMatrix;
  var APoints: TArray<TGpPointF>; var AContours: TArray<Integer>; var AClosed: TArray<Boolean>;
  const AVertices: TList<TGpSvgVertex>);
var
  PointCount, ContourCount: Integer;
  Outgoing, Incoming: TGpPointF;

  procedure AddPt(const AX, AY: Double);
  begin
    if PointCount = Length(APoints) then
      SetLength(APoints, Max(32, PointCount * 2));
    APoints[PointCount] := TGpPointF.Create(AX, AY);
    Inc(PointCount);
  end;

  function Mix(const A, B: TGpPointF; T: Double): TGpPointF;
  begin
    Result := TGpPointF.Create(A.X + (B.X - A.X) * T, A.Y + (B.Y - A.Y) * T);
  end;

  procedure Extrema(var Cuts: TArray<Double>; P0, P1, P2, P3: Double);
  begin
    var A := (P3 - P2) - 2 * (P2 - P1) + (P1 - P0);
    var B := 2 * ((P2 - P1) - (P1 - P0));
    var C := P1 - P0;
    if A = 0 then
    begin
      if B <> 0 then
        SvgAddCut(Cuts, -C / B);
      Exit;
    end;
    var Discriminant := Sqr(B) - 4 * A * C;
    if Discriminant < 0 then
      Exit;
    var D := Sqrt(Discriminant);
    if B < 0 then
      D := -D;
    var Q := -(B + D) / 2;
    SvgAddCut(Cuts, Q / A);
    if Q <> 0 then
      SvgAddCut(Cuts, C / Q);
  end;

  procedure Split(const P0, P1, P2, P3: TGpPointF; T: Double;
    out L1, L2, Mid, R1, R2: TGpPointF);
  begin
    L1 := Mix(P0, P1, T);
    var Center := Mix(P1, P2, T);
    R2 := Mix(P2, P3, T);
    L2 := Mix(L1, Center, T);
    R1 := Mix(Center, R2, T);
    Mid := Mix(L2, R1, T);
  end;

  procedure Flatten(const P0, P1, P2, P3: TGpPointF; Depth: Integer);
  begin
    var Error1 := SvgVector(AMatrix, P1 - Mix(P0, P3, 1 / 3));
    var Error2 := SvgVector(AMatrix, P2 - Mix(P0, P3, 2 / 3));
    if (Depth >= 16) or ((Hypot(Error1.X, Error1.Y) <= 0.125) and
      (Hypot(Error2.X, Error2.Y) <= 0.125)) then
    begin
      AddPt(P3.X, P3.Y);
      Exit;
    end;
    var L1, L2, Mid, R1, R2: TGpPointF;
    Split(P0, P1, P2, P3, 0.5, L1, L2, Mid, R1, R2);
    Flatten(P0, L1, L2, Mid, Depth + 1);
    Flatten(Mid, R1, R2, P3, Depth + 1);
  end;

  procedure SampleBezier(P0, P1, P2: TGpPointF; const P3: TGpPointF);
  begin
    Outgoing := P1 - P0;
    if P1 = P0 then Outgoing := P2 - P0;
    if (P1 = P0) and (P2 = P0) then Outgoing := P3 - P0;
    Incoming := P3 - P2;
    if P2 = P3 then Incoming := P3 - P1;
    if (P2 = P3) and (P1 = P3) then Incoming := P3 - P0;
    var Cuts: TArray<Double> := [1];
    Extrema(Cuts, P0.X, P1.X, P2.X, P3.X);
    Extrema(Cuts, P0.Y, P1.Y, P2.Y, P3.Y);
    var W0 := SvgVector(AMatrix, P0);
    var W1 := SvgVector(AMatrix, P1);
    var W2 := SvgVector(AMatrix, P2);
    var W3 := SvgVector(AMatrix, P3);
    Extrema(Cuts, W0.X, W1.X, W2.X, W3.X);
    Extrema(Cuts, W0.Y, W1.Y, W2.Y, W3.Y);
    var Previous := 0.0;
    for var T in Cuts do
    begin
      if T = 1 then
        Flatten(P0, P1, P2, P3, 0)
      else
      begin
        var L1, L2, Mid, R1, R2: TGpPointF;
        Split(P0, P1, P2, P3, (T - Previous) / (1 - Previous), L1, L2, Mid, R1, R2);
        Flatten(P0, L1, L2, Mid, 0);
        P0 := Mid;
        P1 := R1;
        P2 := R2;
      end;
      Previous := T;
    end;
  end;

  procedure SampleCubic(const X1, Y1, X2, Y2, X3, Y3: Double; var CX, CY: Double);
  begin
    SampleBezier(TGpPointF.Create(CX, CY), TGpPointF.Create(X1, Y1), TGpPointF.Create(X2, Y2),
      TGpPointF.Create(X3, Y3));
    CX := X3;
    CY := Y3;
  end;

  procedure SampleQuad(const X1, Y1, X2, Y2: Double; var CX, CY: Double);
  begin
    var Start := TGpPointF.Create(CX, CY);
    var Control := TGpPointF.Create(X1, Y1);
    var Finish := TGpPointF.Create(X2, Y2);
    SampleBezier(Start, Mix(Start, Control, 2 / 3), Mix(Finish, Control, 2 / 3), Finish);
    CX := X2;
    CY := Y2;
  end;

  procedure SampleArc(const X0, Y0, X1, Y1, ARX, ARY, Rotation: Double;
    const LargeArc, Sweep: Boolean);
  begin
    Outgoing := TGpPointF.Create(X1 - X0, Y1 - Y0);
    Incoming := Outgoing;
    if (X0 = X1) and (Y0 = Y1) then
      Exit;
    var RX := Abs(ARX);
    var RY := Abs(ARY);
    if (RX > 0) and (RY > 0) then
    begin
      // Convert endpoint parameters to an ellipse center in the rotated frame.
      var Phi := DegToRad(Rotation);
      var C := Cos(Phi);
      var S := Sin(Phi);
      var DX := (X0 - X1) / 2;
      var DY := (Y0 - Y1) / 2;
      var U := (C * DX + S * DY) / RX;
      var V := (-S * DX + C * DY) / RY;
      var Norm := Hypot(U, V);
      if Norm > 1 then
      begin
        RX := RX * Norm;
        RY := RY * Norm;
        U := U / Norm;
        V := V / Norm;
        Norm := 1;
      end;
      if Norm > 0 then
      begin
        var Factor := Sqrt(Max(0, 1 - Sqr(Norm))) / Norm;
        if LargeArc = Sweep then
          Factor := -Factor;
        var CenterU := Factor * V;
        var CenterV := -Factor * U;
        var CenterX := (X0 + X1) / 2 + C * RX * CenterU - S * RY * CenterV;
        var CenterY := (Y0 + Y1) / 2 + S * RX * CenterU + C * RY * CenterV;
        var First := ArcTan2(V - CenterV, U - CenterU);
        var Delta := ArcTan2(-V - CenterV, -U - CenterU) - First;
        if Sweep and (Delta < 0) then
          Delta := Delta + 2 * Pi
        else if not Sweep and (Delta > 0) then
          Delta := Delta - 2 * Pi;
        if Delta = 0 then
        begin
          AddPt(X1, Y1);
          Exit;
        end;
        var Direction := Sign(Delta);
        Outgoing := TGpPointF.Create(Direction * (-C * RX * Sin(First) - S * RY * Cos(First)),
          Direction * (-S * RX * Sin(First) + C * RY * Cos(First)));
        var Finish := First + Delta;
        Incoming := TGpPointF.Create(Direction * (-C * RX * Sin(Finish) - S * RY * Cos(Finish)),
          Direction * (-S * RX * Sin(Finish) + C * RY * Cos(Finish)));
        var Points := SvgEllipseArc(AMatrix, TGpPointF.Create(CenterX, CenterY),
          TGpPointF.Create(C * RX, S * RX), TGpPointF.Create(-S * RY, C * RY), First, Delta);
        for var K := 1 to High(Points) - 1 do
          AddPt(Points[K].X, Points[K].Y);
      end;
    end;
    AddPt(X1, Y1);
  end;

var
  I: Integer;
  Cmd: Char;
  Rel: Boolean;
  CX, CY, StartX, StartY: Double;
  PrevCtrlX, PrevCtrlY: Double;
  HasPrevCtrlCubic, HasPrevCtrlQuad: Boolean;
  Nums: array[0..6] of Double;
  X1, Y1, X2, Y2, X3, Y3: Double;

  function ReadNums(const ACount: Integer; const AArc: Boolean = False): Boolean;
  begin
    Result := False;
    for var Argument := 0 to ACount - 1 do
    begin
      while (I <= Length(AD)) and CharInSet(AD[I], [' ', #9, #10, #13, ',']) do
        Inc(I);
      if I > Length(AD) then
        Exit;
      if AArc and (Argument in [3, 4]) then
      begin
        if not CharInSet(AD[I], ['0', '1']) then
          Exit;
        Nums[Argument] := Ord(AD[I]) - Ord('0');
        Inc(I);
      end
      else if not ReadSvgNumber(AD, I, Nums[Argument]) then
        Exit;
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

  procedure StartContour;
  begin
    if ContourCount = Length(AContours) then
    begin
      SetLength(AContours, Max(8, ContourCount * 2));
      SetLength(AClosed, Length(AContours));
    end;
    AContours[ContourCount] := PointCount;
    AClosed[ContourCount] := False;
    Inc(ContourCount);
    AddPt(CX, CY);
    if AVertices <> nil then
    begin
      var Vertex := Default(TGpSvgVertex);
      Vertex.Move := True;
      Vertex.Point := TGpPointF.Create(CX, CY);
      AVertices.Add(Vertex);
    end;
  end;

  procedure EndSegment;
  begin
    if AVertices = nil then
      Exit;
    var Vertex := AVertices.Last;
    Vertex.Outgoing := Outgoing;
    AVertices[AVertices.Count - 1] := Vertex;
    Vertex := Default(TGpSvgVertex);
    Vertex.Point := TGpPointF.Create(CX, CY);
    Vertex.Incoming := Incoming;
    AVertices.Add(Vertex);
  end;

begin
  PointCount := 0;
  ContourCount := 0;
  I := 1;
  CX := 0;
  CY := 0;
  StartX := 0;
  StartY := 0;
  Cmd := #0;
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
      if (PointCount = 0) and not CharInSet(Cmd, ['M', 'm']) then
        Break;
      Rel := CharInSet(Cmd, ['a'..'z']);
      Inc(I);
      if (Cmd = 'Z') or (Cmd = 'z') then
      begin
        if not AClosed[ContourCount - 1] then
        begin
          if (CX <> StartX) or (CY <> StartY) or (PointCount = AContours[ContourCount - 1] + 1) then
            AddPt(StartX, StartY);
          Outgoing := TGpPointF.Create(StartX - CX, StartY - CY);
          Incoming := Outgoing;
          CX := StartX;
          CY := StartY;
          EndSegment;
          AClosed[ContourCount - 1] := True;
        end;
        CX := StartX;
        CY := StartY;
        HasPrevCtrlCubic := False;
        HasPrevCtrlQuad := False;
        Cmd := #0;
        Continue;
      end;
    end;
    if (ContourCount > 0) and AClosed[ContourCount - 1] and
      not CharInSet(Cmd, ['m', 'M', #0]) then
      StartContour;
    var Previous := TGpPointF.Create(CX, CY);
    var Segment := True;
    case Cmd of
      'm','M':
        begin
          if not ReadNums(2) then Break;
          AbsPt(Nums[0], Nums[1]);
          CX := Nums[0];
          CY := Nums[1];
          StartX := CX;
          StartY := CY;
          StartContour;
          Segment := False;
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
          if not ReadNums(7, True) then Break;
          X1 := Nums[5];
          Y1 := Nums[6];
          AbsPt(X1, Y1);
          SampleArc(CX, CY, X1, Y1, Nums[0], Nums[1], Nums[2], Nums[3] = 1, Nums[4] = 1);
          CX := X1;
          CY := Y1;
          HasPrevCtrlCubic := False;
          HasPrevCtrlQuad := False;
        end;
    else
      Break;
    end;
    if Segment then
    begin
      if CharInSet(Cmd, ['L','l','H','h','V','v']) then
      begin
        Outgoing := TGpPointF.Create(CX - Previous.X, CY - Previous.Y);
        Incoming := Outgoing;
      end;
      EndSegment;
    end;
  end;
  SetLength(APoints, PointCount);
  SetLength(AContours, ContourCount);
  SetLength(AClosed, ContourCount);
end;

function BoundsOf(const APoints: TArray<TGpPointF>): TGpLayoutRect;
begin
  var MinX := APoints[0].X;
  var MaxX := MinX;
  var MinY := APoints[0].Y;
  var MaxY := MinY;
  for var P in APoints do
  begin
    MinX := Min(MinX, P.X);
    MaxX := Max(MaxX, P.X);
    MinY := Min(MinY, P.Y);
    MaxY := Max(MaxY, P.Y);
  end;
  Result := TGpLayoutRect.Create(MinX, MinY, MaxX - MinX, MaxY - MinY);
end;

function SvgRectOutline(const M: TGpMatrix; X, Y, W, H, RX, RY: Double): TArray<TGpPointF>;
begin
  Result := nil;
  if (W <= 0) or (H <= 0) then
    Exit;
  if RX < 0 then RX := Max(0, RY);
  if RY < 0 then RY := RX;
  RX := Min(RX, W / 2);
  RY := Min(RY, H / 2);
  if (RX > 0) and (RY > 0) then
  begin
    var U := TGpPointF.Create(RX, 0);
    var V := TGpPointF.Create(0, RY);
    Result := SvgEllipseArc(M, TGpPointF.Create(X + W - RX, Y + RY), U, V, -Pi / 2, Pi / 2) +
      SvgEllipseArc(M, TGpPointF.Create(X + W - RX, Y + H - RY), U, V, 0, Pi / 2) +
      SvgEllipseArc(M, TGpPointF.Create(X + RX, Y + H - RY), U, V, Pi / 2, Pi / 2) +
      SvgEllipseArc(M, TGpPointF.Create(X + RX, Y + RY), U, V, Pi, Pi / 2);
  end
  else
    Result := [TGpPointF.Create(X, Y), TGpPointF.Create(X + W, Y),
      TGpPointF.Create(X + W, Y + H), TGpPointF.Create(X, Y + H)];
  Result := Result + [Result[0]];
end;

function SvgPolygonOutline(const Text: string; Closed: Boolean): TArray<TGpPointF>;
begin
  var Nums := ParseSvgNumberList(Text, 100000);
  SetLength(Result, Length(Nums) div 2);
  for var I := 0 to High(Result) do
    Result[I] := TGpPointF.Create(Nums[I * 2], Nums[I * 2 + 1]);
  if Closed and (Length(Result) > 1) then
    Result := Result + [Result[0]];
end;

function SvgPathData(const Value: string): string;
begin
  Result := Trim(Value);
  if Result.StartsWith('path(') and Result.EndsWith(')') then
  begin
    Result := Trim(Copy(Result, 6, Length(Result) - 6));
    if (Length(Result) >= 2) and CharInSet(Result[1], ['"', '''']) then
      Result := Result.DeQuotedString(Result[1]);
  end;
end;

{$I Gp.SvgText.inc}

procedure MoveBoxGeometry(const ABox: TGpBox; const AX, AY: Double); forward;

type
  PSvgTransformBounds = ^TGpLayoutRect;

procedure LayoutSvgViewport(const ABox: TGpBox; const AContentX, AContentY, AContentW, ADefiniteH: Double;
  const AParentMatrix: TGpMatrix; const ANested: Boolean = False;
  const AScrollX: Double = 0; const AScrollY: Double = 0; AMarkerBudget: PInteger = nil;
  const ATransformBounds: PSvgTransformBounds = nil; const AResourceBasis: PSvgTransformBounds = nil;
  const AImageAspectRatio: PString = nil);
var
  ViewBox: array[0..3] of Double;
  HasVB: Boolean;
  VBW, VBH, ContentH: Double;
  El: TGpElement;
  RootMatrix: TGpMatrix;
  TransformMatrix: TGpMatrix;
  MarkerBudget: Integer;

  function CloneMarker(const Prototype: TGpBox): TGpBox;
  begin
    Result := TGpBox.Create;
    Result.FKind := Prototype.Kind;
    Result.FStyle := Prototype.Style;
    Result.FElement := Prototype.Element;
    Result.FSourceNode := Prototype.SourceNode;
    Result.FText := Prototype.FText;
    Result.FImageBytes := Prototype.FImageBytes;
    Result.FSvgMediaSize := Prototype.FSvgMediaSize;
    Result.FSvgSheets := Prototype.FSvgSheets;
    Result.FSvgUseViewport := Prototype.FSvgUseViewport;
    Result.FSvgImageDocument := Prototype.FSvgImageDocument;
    Result.FSvgMarkerSlot := Prototype.FSvgMarkerSlot;
    for var Index := 0 to Prototype.ChildCount - 1 do
      Result.AttachSvgMarker(CloneMarker(Prototype.Child(Index)));
  end;

  procedure PlaceMarker(const Owner, Template: TGpBox; const P: TGpPointF; Angle, StrokeWidth: Double);
  begin
    if (Template = nil) or (AMarkerBudget^ = 0) then
      Exit;
    var El := Template.Element;
    var W := SvgLength(Template, El.GetAttributeOrDefault('markerWidth', '3'), 3, VBW);
    var H := SvgLength(Template, El.GetAttributeOrDefault('markerHeight', '3'), 3, VBH);
    if (W <= 0) or (H <= 0) then
      Exit;
    var Scale := StrokeWidth;
    if SameText(El.GetAttributeOrDefault('markerUnits', ''), 'userSpaceOnUse') then
      Scale := 1;
    if Scale <= 0 then
      Exit;
    var Orient := LowerCase(Trim(El.GetAttributeOrDefault('orient', '0')));
    if Orient = 'auto-start-reverse' then
    begin
      if Template.FSvgMarkerSlot = 1 then
        Angle := Angle + Pi;
    end
    else if Orient <> 'auto' then
      Angle := SvgAngle(Orient);

    var R: TGpLayoutRect;
    var Map := TGpMatrix.Identity;
    if SvgViewBox(El, R) then
    begin
      if (R.Width = 0) or (R.Height = 0) then
        Exit;
      Map := SvgViewBoxMapping(El.GetAttributeOrDefault('preserveAspectRatio', ''), R, W, H);
    end
    else
      R := TGpLayoutRect.Create(0, 0, W, H);
    var X := El.GetAttributeOrDefault('refX', '0');
    var Y := El.GetAttributeOrDefault('refY', '0');
    var Ref := TGpPointF.Create(SvgLength(Template, X, 0, R.Width), SvgLength(Template, Y, 0, R.Height));
    if SameText(X, 'left') then Ref.X := R.Left
    else if SameText(X, 'center') then Ref.X := R.Left + R.Width / 2
    else if SameText(X, 'right') then Ref.X := R.Right
    else if X.EndsWith('%') then Ref.X := Ref.X + R.Left;
    if SameText(Y, 'top') then Ref.Y := R.Top
    else if SameText(Y, 'center') then Ref.Y := R.Top + R.Height / 2
    else if SameText(Y, 'bottom') then Ref.Y := R.Bottom
    else if Y.EndsWith('%') then Ref.Y := Ref.Y + R.Top;
    Ref := Map.TransformPoint(Ref);

    Dec(AMarkerBudget^);
    var Instance := CloneMarker(Template);
    Instance.FSvgMarkerSlot := -1;
    Owner.AttachSvgMarker(Instance);
    var M := Owner.SvgMatrix * TGpMatrix.Translation(P.X, P.Y) * TGpMatrix.Rotation(Angle) *
      TGpMatrix.Scaling(Scale, Scale) * TGpMatrix.Translation(-Ref.X, -Ref.Y);
    LayoutSvgViewport(Instance, 0, 0, W, H, M, True, 0, 0, AMarkerBudget);
    Instance.FRect := Instance.SvgClipRect;
  end;

  function MarkerAngle(const Vertices: TArray<TGpSvgVertex>; Index: Integer): Double;
  begin
    var InDir := Vertices[Index].Incoming;
    var OutDir := Vertices[Index].Outgoing;
    var Zero := Default(TGpPointF);
    var I := Index;
    while (InDir = Zero) and (I > 0) and not Vertices[I].Move do
    begin
      Dec(I);
      InDir := Vertices[I].Incoming;
    end;
    I := Index;
    while (OutDir = Zero) and (I < High(Vertices)) and not Vertices[I + 1].Move do
    begin
      Inc(I);
      OutDir := Vertices[I].Outgoing;
    end;
    if InDir = Zero then Exit(ArcTan2(OutDir.Y, OutDir.X));
    if OutDir = Zero then Exit(ArcTan2(InDir.Y, InDir.X));
    var A := ArcTan2(InDir.Y, InDir.X);
    var Delta := ArcTan2(OutDir.Y, OutDir.X) - A;
    if Delta > Pi then Delta := Delta - 2 * Pi
    else if Delta < -Pi then Delta := Delta + 2 * Pi;
    Result := A + Delta / 2;
  end;

  procedure MoveSubtree(const Box: TGpBox; const By: TGpPointF);
  begin
    if Box.IsSvgMarkerTemplate then
      Exit;
    MoveBoxGeometry(Box, By.X, By.Y);
    for var I := 0 to Box.ChildCount - 1 do
      MoveSubtree(Box.Child(I), By);
  end;

  function SubtreeBounds(const Box: TGpBox; const ToLocal: TGpMatrix;
    IncludeStroke: Boolean; out R: TGpLayoutRect): Boolean;
  var
    Left, Right, Top, Bottom: Double;
    Found: Boolean;
    procedure Add(const P: TGpPointF);
    begin
      if not Found then
      begin
        Found := True;
        Left := P.X;
        Right := P.X;
        Top := P.Y;
        Bottom := P.Y;
        Exit;
      end;
      Left := Min(Left, P.X);
      Right := Max(Right, P.X);
      Top := Min(Top, P.Y);
      Bottom := Max(Bottom, P.Y);
    end;
    procedure Walk(const B: TGpBox);
    begin
      if B.IsSvgMarkerTemplate or B.IsSvgMarkerInstance then
        Exit;
      for var P in B.SvgPoints do
        Add(ToLocal.TransformPoint(P));
      if IncludeStroke and not SameText(B.Style.GetPropertyValue('stroke'), 'none') then
        for var P in B.SvgStrokePoints do
          Add(ToLocal.TransformPoint(P));
      for var I := 0 to B.ChildCount - 1 do
        Walk(B.Child(I));
    end;
  begin
    Found := False;
    Walk(Box);
    if Found then
      R := TGpLayoutRect.Create(Left, Top, Right - Left, Bottom - Top);
    Result := Found;
  end;

  procedure WalkShape(const AB: TGpBox; const AAccum: TGpMatrix);
  var
    Tag: string;
    M: TGpMatrix;
    LocalPts, WorldPts: TArray<TGpPointF>;
    I: Integer;
    X, Y, Wd, Ht, CXv, CYv, RX, RY: Double;
    DStr: string;
    Closed: TArray<Boolean>;
    Reference: TGpLayoutRect;
    ShapeClosed: Boolean;
    Markers: array[1..3] of TGpBox;
    Vertices: TArray<TGpSvgVertex>;
    LocalReference, IncludeStroke: Boolean;

    procedure AddLocal(const AX, AY: Double);
    begin
      SetLength(LocalPts, Length(LocalPts) + 1);
      LocalPts[High(LocalPts)] := TGpPointF.Create(AX, AY);
    end;

    procedure AddEllipseArc(const ACX, ACY, ARX, ARY: Double; const StartStep, EndStep: Integer);
    begin
      LocalPts := LocalPts + SvgEllipseArc(M, TGpPointF.Create(ACX, ACY),
        TGpPointF.Create(ARX, 0), TGpPointF.Create(0, ARY), StartStep * Pi / 32,
        (EndStep - StartStep) * Pi / 32);
    end;

    function LengthAttr(const Name: string; ADefault: Double; Axis: Char): Double;
    begin
      var Basis := VBW;
      if Axis = 'y' then
        Basis := VBH
      else if Axis = 'r' then
        Basis := Hypot(VBW, VBH) / Sqrt(2);
      var Text := AB.Style.GetPropertyValue(Name);
      if Text = '' then
        Text := AB.Element.GetAttributeOrDefault(Name, '');
      Result := SvgLength(AB, Text, ADefault, Basis);
    end;

    function InstanceLength(const Name: string; Fallback, Basis: Double): Double;
    begin
      if not AB.FSvgUseViewport then
        Exit(Fallback);
      var Owner := AB.ParentBox;
      Result := SvgLength(Owner, Owner.Style.GetPropertyValue(Name), Fallback, Basis);
    end;

  begin
    if AB.IsSvgMarkerTemplate then
      Exit;
    AB.FSvgPoints := nil;
    AB.FSvgContours := nil;
    AB.FSvgStrokePoints := nil;
    AB.FSvgStrokeContours := nil;
    AB.FSvgHitBounds := Default(TGpLayoutRect);
    AB.FRect := TGpLayoutRect.Create(AContentX, AContentY, 0, 0);
    Tag := ElemTagLower(AB.Element);
    if (AB.Element = nil) or (AB.Kind = gpBoxNone) then
      Exit;
    if (Tag = 'svg') or AB.FSvgUseViewport then
    begin
      X := LengthAttr('x', 0, 'x');
      Y := LengthAttr('y', 0, 'y');
      LayoutSvgViewport(AB, X, Y,
        Max(0, InstanceLength('width', LengthAttr('width', VBW, 'x'), VBW)),
        Max(0, InstanceLength('height', LengthAttr('height', VBH, 'y'), VBH)), AAccum, True,
        0, 0, AMarkerBudget);
      AB.FRect := AB.FSvgClipRect;
      Exit;
    end;
    if (Tag = 'defs') or (Tag = 'symbol') or (Tag = 'mask') or (Tag = 'clippath') or
      (Tag = 'filter') or (Tag = 'pattern') or (Tag = 'marker') then
      Exit;
    for var Slot := Low(Markers) to High(Markers) do
      Markers[Slot] := nil;
    var HasMarkers := False;
    for var Index := AB.ChildCount - 1 downto 0 do
    begin
      var Child := AB.Child(Index);
      if Child.IsSvgMarkerInstance then
      begin
        AB.ReleaseSvgMarker(Child);
      end
      else if Child.IsSvgMarkerTemplate then
      begin
        Markers[Child.FSvgMarkerSlot] := Child;
        HasMarkers := True;
      end;
    end;
    Reference := TGpLayoutRect.Create(ViewBox[0], ViewBox[1], VBW, VBH);
    M := AAccum * SvgElementTransform(AB, Reference);
    LocalReference := SvgBoxReference(AB, IncludeStroke);
    if Tag = 'text' then
    begin
      LayoutSvgText(AB, M, Reference);
      var ToLocal: TGpMatrix;
      if LocalReference and M.TryInverse(ToLocal) and SubtreeBounds(AB, ToLocal, IncludeStroke, AB.FSvgLocalBounds) then
      begin
        var Actual := AAccum * SvgElementTransform(AB, AB.FSvgLocalBounds);
        MoveSubtree(AB, TGpPointF.Create(Actual.E - M.E, Actual.F - M.F));
      end;
      Exit;
    end;
    ShapeClosed := False;
    LocalPts := nil;
    if AB.Element <> nil then
    begin
      if Tag = 'use' then
        M := M * TGpMatrix.Translation(LengthAttr('x', 0, 'x'), LengthAttr('y', 0, 'y'));
      if (Tag = 'rect') or (Tag = 'image') or (Tag = 'foreignobject') then
      begin
        X := LengthAttr('x', 0, 'x');
        Y := LengthAttr('y', 0, 'y');
        Wd := LengthAttr('width', 0, 'x');
        Ht := LengthAttr('height', 0, 'y');
        if Tag = 'image' then
        begin
          Wd := LengthAttr('width', -1, 'x');
          Ht := LengthAttr('height', -1, 'y');
          var IW, IH: Double;
          if AB.ChildCount > 0 then
          begin
            var Source := AB.Child(0);
            IW := SvgLength(Source, Source.Style.GetPropertyValue('width'), SvgAutoWidth(Source, -1), -1);
            var Ratio := SvgIntrinsicRatio(Source);
            IH := 150;
            if Ratio > 0 then
              IH := IW / Ratio;
            IH := SvgLength(Source, Source.Style.GetPropertyValue('height'), IH, -1);
          end
          else if not IntrinsicImageSize(AB, IW, IH) then
          begin
            IW := 0;
            IH := 0;
          end;
          if (Wd < 0) and (Ht < 0) then
          begin
            Wd := IW;
            Ht := IH;
          end
          else if (IW > 0) and (IH > 0) then
          begin
            if Wd < 0 then Wd := Ht * IW / IH;
            if Ht < 0 then Ht := Wd * IH / IW;
          end;
        end;
        RX := 0;
        RY := 0;
        if Tag = 'rect' then
        begin
          RX := LengthAttr('rx', -1, 'x');
          RY := LengthAttr('ry', -1, 'y');
        end;
        LocalPts := SvgRectOutline(M, X, Y, Wd, Ht, RX, RY);
        ShapeClosed := Length(LocalPts) > 0;
      end
      else if (Tag = 'circle') or (Tag = 'ellipse') then
      begin
        CXv := LengthAttr('cx', 0, 'x');
        CYv := LengthAttr('cy', 0, 'y');
        if Tag = 'circle' then
        begin
          RX := LengthAttr('r', 0, 'r');
          RY := RX;
        end
        else
        begin
          RX := LengthAttr('rx', -1, 'x');
          RY := LengthAttr('ry', -1, 'y');
          if RX < 0 then RX := Max(0, RY);
          if RY < 0 then RY := RX;
        end;
        if (RX > 0) and (RY > 0) then
        begin
          AddEllipseArc(CXv, CYv, RX, RY, 0, 64);
          LocalPts[High(LocalPts)] := LocalPts[0];
          ShapeClosed := True;
        end;
      end
      else if Tag = 'line' then
      begin
        AddLocal(LengthAttr('x1', 0, 'x'), LengthAttr('y1', 0, 'y'));
        AddLocal(LengthAttr('x2', 0, 'x'), LengthAttr('y2', 0, 'y'));
      end
      else if (Tag = 'polyline') or (Tag = 'polygon') then
      begin
        LocalPts := SvgPolygonOutline(AB.Element.GetAttributeOrDefault('points', ''), Tag = 'polygon');
        ShapeClosed := (Tag = 'polygon') and (Length(LocalPts) > 1);
      end
      else if Tag = 'path' then
      begin
        DStr := SvgPathData(AB.Style.GetPropertyValue('d'));
        var PathVertices: TList<TGpSvgVertex> := nil;
        if HasMarkers then
          PathVertices := TList<TGpSvgVertex>.Create;
        try
          AppendSvgSampledPath(DStr, M, LocalPts, AB.FSvgContours, Closed, PathVertices);
          if PathVertices <> nil then
            Vertices := PathVertices.ToArray;
        finally
          PathVertices.Free;
        end;
      end;
    end;
    if Length(LocalPts) > 0 then
    begin
      if Length(AB.FSvgContours) = 0 then
      begin
        AB.FSvgContours := [0];
        Closed := [ShapeClosed];
      end;
      AB.FSvgViewport := Reference;
      AB.FSvgLocalBounds := BoundsOf(LocalPts);
      if LocalReference then
        M := AAccum * SvgElementTransform(AB, AB.FSvgLocalBounds);
      AB.FSvgMatrix := M;
      SetLength(WorldPts, Length(LocalPts));
      for I := 0 to High(LocalPts) do
        WorldPts[I] := M.TransformPoint(LocalPts[I]);
      AB.FSvgPoints := WorldPts;
      AB.FRect := BoundsOf(WorldPts);
      if (Tag = 'foreignobject') or (Tag = 'image') then
      begin
        AB.FSvgHitBounds := AB.FRect;
        if Tag = 'foreignobject' then
        begin
          if (AB.ChildCount > 0) and M.TryInverse(AB.FSvgClip.ToLocal) then
          begin
            AB.FSvgClip.Rect := AB.FSvgLocalBounds;
            AB.FSvgClip.Axes := [gpScrollHorizontal, gpScrollVertical];
            var Region := AB.FSvgLocalBounds;
            LayoutBoxInternal(AB.Child(0), Region.Width, Region.Left, Region.Top, Region.Width,
              Region.Height, True, True, False, Region.Height);
          end;
        end
        else if AB.ChildCount > 0 then
        begin
          var Region := AB.FSvgLocalBounds;
          var Source := AB.Child(0);
          var AspectRatio := AB.Element.GetAttributeOrDefault('preserveAspectRatio', '');
          if LowerCase(Trim(AspectRatio)).StartsWith('defer ') then
            AspectRatio := Source.Element.GetAttributeOrDefault('preserveAspectRatio',
              Trim(Copy(Trim(AspectRatio), 7, MaxInt)));
          LayoutSvgViewport(Source, 0, 0, Region.Width, Region.Height,
            M * TGpMatrix.Translation(Region.Left, Region.Top), True, 0, 0, AMarkerBudget,
            nil, nil, @AspectRatio);
          Source.FRect := Source.FSvgClipRect;
        end;
        Exit;
      end;
      var Basis := Hypot(VBW, VBH) / Sqrt(2);
      var StrokeWidth := SvgLength(AB, AB.Style.GetPropertyValue('stroke-width'), 1, Basis);
      BuildSvgStroke(AB, LocalPts, Closed, StrokeWidth, Basis);
      var ToLocal: TGpMatrix;
      var StrokeBox: TGpLayoutRect;
      if IncludeStroke and M.TryInverse(ToLocal) and SubtreeBounds(AB, ToLocal, True, StrokeBox) then
      begin
        var Actual := AAccum * SvgElementTransform(AB, StrokeBox);
        MoveBoxGeometry(AB, Actual.E - M.E, Actual.F - M.F);
        M := Actual;
      end;
      AB.FSvgHitBounds := AB.Rect;
      if HasMarkers then
      begin
        if (Tag <> 'path') and (Length(LocalPts) > 1) then
        begin
          SetLength(Vertices, Length(LocalPts));
          for var Index := 0 to High(LocalPts) do
          begin
            Vertices[Index].Point := LocalPts[Index];
            Vertices[Index].Move := Index = 0;
            if Index > 0 then
              Vertices[Index].Incoming := LocalPts[Index] - LocalPts[Index - 1];
            if Index < High(LocalPts) then
              Vertices[Index].Outgoing := LocalPts[Index + 1] - LocalPts[Index];
          end;
        end;
        for var Index := 0 to High(Vertices) do
        begin
          if Vertices[Index].Move and ((Index = High(Vertices)) or Vertices[Index + 1].Move) then
            Continue;
          var Slot := 2;
          if Index = 0 then Slot := 1
          else if Index = High(Vertices) then Slot := 3;
          if AMarkerBudget^ = 0 then
            Break;
          PlaceMarker(AB, Markers[Slot], Vertices[Index].Point, MarkerAngle(Vertices, Index), StrokeWidth);
        end;
      end;
    end;
    for I := 0 to AB.ChildCount - 1 do
      if not AB.Child(I).IsSvgMarkerInstance then
        WalkShape(AB.Child(I), M);
    if (Tag = 'g') or (Tag = 'a') or (Tag = 'switch') or (Tag = 'use') then
    begin
      if LocalReference then
      begin
        var ToLocal: TGpMatrix;
        var GroupTransform := AAccum * SvgElementTransform(AB, Reference);
        if GroupTransform.TryInverse(ToLocal) and SubtreeBounds(AB, ToLocal, IncludeStroke, AB.FSvgLocalBounds) then
        begin
          var Actual := AAccum * SvgElementTransform(AB, AB.FSvgLocalBounds);
          MoveSubtree(AB, TGpPointF.Create(Actual.E - GroupTransform.E, Actual.F - GroupTransform.F));
        end;
      end;
      if SameText(AB.Style.GetPropertyValue('pointer-events'), 'bounding-box') then
        SubtreeBounds(AB, TGpMatrix.Identity, False, AB.FSvgHitBounds);
    end;
  end;

var
  CI: Integer;
begin
  if AMarkerBudget = nil then
  begin
    MarkerBudget := 4096;
    AMarkerBudget := @MarkerBudget;
  end;
  El := ABox.Element;
  ViewBox[0] := 0;
  ViewBox[1] := 0;
  ViewBox[2] := AContentW;
  ViewBox[3] := Max(ADefiniteH, 0);
  HasVB := False;
  if AResourceBasis <> nil then
  begin
    ViewBox[0] := AResourceBasis^.Left;
    ViewBox[1] := AResourceBasis^.Top;
    ViewBox[2] := AResourceBasis^.Width;
    ViewBox[3] := AResourceBasis^.Height;
  end
  else if El <> nil then
  begin
    var R: TGpLayoutRect;
    HasVB := SvgViewBox(El, R);
    if HasVB then
    begin
      ViewBox[0] := R.Left;
      ViewBox[1] := R.Top;
      ViewBox[2] := R.Width;
      ViewBox[3] := R.Height;
    end;
  end;
  VBW := ViewBox[2];
  VBH := ViewBox[3];
  if not HasVB and (AResourceBasis = nil) then
  begin
    VBW := AContentW;
    VBH := ADefiniteH;
  end;
  if VBW <= 0 then
    VBW := 1;
  if VBH <= 0 then
    VBH := VBW;
  ContentH := ADefiniteH;
  if ContentH < 0 then
    ContentH := VBH;
  var Reference := TGpLayoutRect.Create(0, 0, AContentW, ContentH);
  if ANested then
    Reference := TGpLayoutRect.Create(AContentX, AContentY, AContentW, ContentH)
  else if ATransformBounds <> nil then
    Reference := ATransformBounds^;
  TransformMatrix := AParentMatrix * SvgElementTransform(ABox, Reference);
  ABox.FSvgOuterViewport := not ANested;
  ABox.FSvgBoxTransform := TGpMatrix.Identity;
  if not ANested then
  begin
    TransformMatrix := TGpMatrix.Translation(AContentX, AContentY) * TransformMatrix *
      TGpMatrix.Translation(-AContentX, -AContentY);
    ABox.FSvgBoxTransform := TransformMatrix;
  end;
  ABox.FSvgClip := Default(TGpSvgViewportClip);
  if (AContentW <= 0) or (ContentH <= 0) or
    (HasVB and ((ViewBox[2] = 0) or (ViewBox[3] = 0))) or
    not TransformMatrix.TryInverse(ABox.FSvgClip.ToLocal) then
  begin
    ABox.FSvgClipRect := Default(TGpLayoutRect);
    Exit;
  end;
  ABox.FSvgClip.Rect := TGpLayoutRect.Create(AContentX, AContentY, AContentW, ContentH);
  ABox.FSvgClip.Axes := ABox.OverflowClipAxes;
  ABox.FSvgClipRect := BoundsOf([
    TransformMatrix.TransformPoint(TGpPointF.Create(AContentX, AContentY)),
    TransformMatrix.TransformPoint(TGpPointF.Create(AContentX + AContentW, AContentY)),
    TransformMatrix.TransformPoint(TGpPointF.Create(AContentX, AContentY + ContentH)),
    TransformMatrix.TransformPoint(TGpPointF.Create(AContentX + AContentW, AContentY + ContentH))]);
  RootMatrix := TransformMatrix * TGpMatrix.Translation(AContentX - AScrollX, AContentY - AScrollY);
  if HasVB then
  begin
    var AspectRatio := El.GetAttributeOrDefault('preserveAspectRatio', '');
    if AImageAspectRatio <> nil then
      AspectRatio := AImageAspectRatio^;
    RootMatrix := RootMatrix * SvgViewBoxMapping(AspectRatio,
      TGpLayoutRect.Create(ViewBox[0], ViewBox[1], VBW, VBH), AContentW, ContentH);
  end;
  for CI := 0 to ABox.ChildCount - 1 do
    WalkShape(ABox.Child(CI), RootMatrix);
end;

procedure LayoutPositioned(const ARoot: TGpBox; const AViewport: TGpLayoutRect;
  const AScrollX, AScrollY: Double; const AOverflowBody: TGpElement); forward;

class function TGpLayout.BuildSvgPatternContent(const AOwner: TGpBox; const AContent: TGpElement;
  const ABasis: TGpLayoutRect; const AToTile: TGpMatrix): TGpBox;
begin
  var Media := TGpCss.DefaultMediaContext;
  Media.Width := AOwner.FSvgMediaSize.X;
  Media.Height := AOwner.FSvgMediaSize.Y;
  var Parent := AContent.ParentElement;
  var Style := TGpStyle.ComputedStyleCtx(Parent, AOwner.SvgSheets, Media);
  var Tree := TGpStyledTree.BuildInternal(AContent, AOwner.SvgSheets, Media, Style, Parent <> nil,
    AOwner.FSvgImageDocument);
  try
    Result := TGpBox.BuildFrom(Tree);
    var Basis := ABasis;
    LayoutSvgViewport(Result, 0, 0, 1, 1, AToTile, True, 0, 0, nil, nil, @Basis);
    LayoutPositioned(Result, ABasis, 0, 0, nil);
  finally
    Tree.Free;
  end;
end;

function IsBorderBox(const AStyle: TGpComputedStyle): Boolean; forward;
function SplitSpaceTopLevel(const S: string): TArray<string>; forward;
function TextBaseline(const ABox: TGpBox; const ALast: Boolean; out APosition: Double): Boolean; forward;

// ---------- 37.h tables ----------

type
  TGpTableTrack = record
    Percent: Double;
    Specified: Boolean;
  end;

  TGpTableCell = record
    Box: TGpBox;
    Column, Row, ColSpan, RowSpan: Integer;
    MinHeight, Baseline: Double;
  end;

  TGpTableColumnRun = record
    Box, Group: TGpBox;
    First, Count: Integer;
  end;

  TGpTableWidths = record
    Minimum, Preferred, Used, FixedBasis: Double;
  end;

function TableSpan(const ABox: TGpBox; const AName: string; ALimit: Integer; AAllowZero: Boolean = False): Integer;
begin
  Result := 1;
  if ABox.Element = nil then
    Exit;
  var Value := Trim(ABox.Element.GetAttributeOrDefault(AName, ''));
  var I := 1;
  if Value.StartsWith('+') then
    Inc(I);
  if (I > Length(Value)) or not CharInSet(Value[I], ['0'..'9']) then
    Exit;
  var N := 0;
  while (I <= Length(Value)) and CharInSet(Value[I], ['0'..'9']) do
  begin
    N := Min(ALimit, N * 10 + Ord(Value[I]) - Ord('0'));
    Inc(I);
  end;
  if (N > 0) or AAllowZero then
    Result := N;
end;

function TableCellHorizontalEdges(const AStyle: TGpComputedStyle): Double;
begin
  Result := HEdges(AStyle) - PxVal(AStyle, 'margin-left', 0) - PxVal(AStyle, 'margin-right', 0);
end;

function TableCellVerticalEdges(const AStyle: TGpComputedStyle): Double;
begin
  Result := VEdges(AStyle) - PxVal(AStyle, 'margin-top', 0) - PxVal(AStyle, 'margin-bottom', 0);
end;

function LayoutTableChildren(const ABox: TGpBox; const AContentX, AContentY, AContentW, ADefiniteH: Double;
  const AWidthOnly, AAutoWidth, AFixed: Boolean; out AWidths: TGpTableWidths;
  const AFixedBasis: Double = -1): Double;
var
  Grid: TGpBox;
  Rows, Groups, Captions: TArray<TGpBox>;
  GroupEnds, ColumnEnds: TArray<Integer>;
  Cells: TArray<TGpTableCell>;
  ColumnRuns: TArray<TGpTableColumnRun>;
  Tracks: TArray<TGpTableTrack>;
  RowY, ColX, RowH, RowBaselines: TArray<Double>;
  I, J, K: Integer;
  ColW: TArray<Double>;
  ColCount, DeclaredColumns, CellCount: Integer;
  GapX, GapY, SpacingW, SpacingH, Y, GridTop, Available: Double;

  procedure CollectRows(AGroup: TGpBox);
  begin
    var First := Length(Rows);
    for var Index := 0 to AGroup.ChildCount - 1 do
      if AGroup.Child(Index).Kind = gpBoxTableRow then
        Rows := Rows + [AGroup.Child(Index)];
    SetLength(GroupEnds, Length(Rows));
    for var Index := First to High(Rows) do
      GroupEnds[Index] := Length(Rows);
  end;

  procedure AddColumns(AColumn, AGroup: TGpBox);
  begin
    var Entry: TGpTableColumnRun;
    Entry.Box := AColumn;
    Entry.Group := AGroup;
    Entry.First := DeclaredColumns;
    Entry.Count := TableSpan(AColumn, 'span', 1000);
    Inc(DeclaredColumns, Entry.Count);
    ColumnRuns := ColumnRuns + [Entry];
  end;

  function ColumnWidth(AColumn, AGroup: TGpBox; const ABasis: Double): Double;
  begin
    Result := WidthPx(AColumn.Style, 'width', ABasis, -1);
    if (Result < 0) and (AGroup <> nil) and (AGroup <> AColumn) then
      Result := WidthPx(AGroup.Style, 'width', ABasis, -1);
  end;

  function HasPercent(AB: TGpBox): Boolean;
  begin
    Result := (AB <> nil) and (Pos('%', AB.Style.GetPropertyValue('width')) > 0);
  end;

  function SpanSize(const ASizes: TArray<Double>; AStart, ACount: Integer; AGap: Double): Double;
  begin
    Result := AGap * Max(0, ACount - 1);
    for var Index := AStart to AStart + ACount - 1 do
      Result := Result + ASizes[Index];
  end;

  procedure GrowSpan(var ASizes: TArray<Double>; AStart, ACount: Integer; ATarget: Double);
  begin
    var Extra := ATarget - SpanSize(ASizes, AStart, ACount, 0);
    if Extra > 0 then
      for var Index := AStart to AStart + ACount - 1 do
        ASizes[Index] := ASizes[Index] + Extra / ACount;
  end;

  function CellsBySpan(AColumns: Boolean): TArray<Integer>;
  begin
    SetLength(Result, Length(Cells));
    for var Index := 0 to High(Result) do
      Result[Index] := Index;
    TArray.Sort<Integer>(Result, TComparer<Integer>.Construct(
      function(const L, R: Integer): Integer
      begin
        if AColumns then
          Result := Cells[L].ColSpan - Cells[R].ColSpan
        else
          Result := Cells[L].RowSpan - Cells[R].RowSpan;
        if Result = 0 then
          Result := L - R;
      end));
  end;

  procedure MeasureAutoWidths(out AMinimum, APreferred: TArray<Double>);
  begin
    SetLength(AMinimum, ColCount);
    SetLength(APreferred, ColCount);
    for var Run in ColumnRuns do
    begin
      var Width := ColumnWidth(Run.Box, Run.Group, 0);
      for var Index := Run.First to Run.First + Run.Count - 1 do
        if HasPercent(Run.Box) or ((WidthPx(Run.Box.Style, 'width', 0, -1) < 0) and HasPercent(Run.Group)) then
          Tracks[Index].Percent := Max(0, ColumnWidth(Run.Box, Run.Group, 1) - Width)
        else if Width >= 0 then
        begin
          Tracks[Index].Specified := True;
          AMinimum[Index] := Width;
          APreferred[Index] := Width;
        end;
    end;
    // Single-track constraints come first; wider spans only add a deficit.
    for var Index in CellsBySpan(True) do
    begin
      var Cell := Cells[Index];
      var S := Cell.Box.Style;
      var MinW, MaxW: Double;
      IntrinsicWidths(Cell.Box, MinW, MaxW, True);
      var Edges := TableCellHorizontalEdges(S);
      var Declared := WidthPx(S, 'width', 0, -1);
      if HasPercent(Cell.Box) then
      begin
        var Percent := Max(0, WidthPx(S, 'width', 1, 0) - Declared);
        if Cell.ColSpan = 1 then
          Tracks[Cell.Column].Percent := Max(Tracks[Cell.Column].Percent, Percent)
        else
        begin
          var Unset := 0;
          for var Track := Cell.Column to Cell.Column + Cell.ColSpan - 1 do
          begin
            Percent := Percent - Tracks[Track].Percent;
            if Tracks[Track].Percent = 0 then
              Inc(Unset);
          end;
          if (Percent > 0) and (Unset > 0) then
            for var Track := Cell.Column to Cell.Column + Cell.ColSpan - 1 do
              if Tracks[Track].Percent = 0 then
                Tracks[Track].Percent := Percent / Unset;
        end;
      end
      else if Declared >= 0 then
      begin
        if IsBorderBox(S) then
          Declared := Max(0, Declared - Edges);
        MinW := Max(MinW, Declared);
        MaxW := Max(MaxW, Declared);
        if Cell.ColSpan = 1 then
          Tracks[Cell.Column].Specified := True;
      end;
      var InternalGaps := GapX * (Cell.ColSpan - 1);
      GrowSpan(AMinimum, Cell.Column, Cell.ColSpan, MinW + Edges - InternalGaps);
      GrowSpan(APreferred, Cell.Column, Cell.ColSpan, MaxW + Edges - InternalGaps);
    end;
    for var Index := 0 to High(AMinimum) do
      APreferred[Index] := Max(APreferred[Index], AMinimum[Index]);
  end;

  procedure SetColumnBounds(AColumn: TGpBox; const ARect: TGpLayoutRect);
  begin
    AColumn.FRect := ARect;
    AColumn.FContentRect := ARect;
  end;

  procedure PlaceCaption(ACaption: TGpBox; const AWidth, AX: Double);
  begin
    var R := LayoutBoxInternal(ACaption, AWidth, AX, Y, 0, 0, False, False, True, -1);
    Y := R.Bottom + PxVal(ACaption.Style, 'margin-bottom', 0);
  end;

  procedure MoveTableSubtree(AItem: TGpBox; const AX, AY: Double);
  begin
    MoveBoxGeometry(AItem, AX, AY);
    if AItem.FHasStaticPosition then
      AItem.FStaticRect := AItem.FStaticRect.Offset(AX, AY);
    if AItem.FHasGridPositionArea then
      AItem.FGridPositionArea := AItem.FGridPositionArea.Offset(AX, AY);
    for var Index := 0 to AItem.ChildCount - 1 do
      MoveTableSubtree(AItem.Child(Index), AX, AY);
  end;

begin
  Result := 0;
  AWidths := Default(TGpTableWidths);
  Grid := ABox.TableGrid;
  var EdgesW := TableCellHorizontalEdges(ABox.Style);
  var TopEdge := PxVal(ABox.Style, 'padding-top', 0) + BorderWidthPx(ABox.Style, 'top');
  var BottomEdge := PxVal(ABox.Style, 'padding-bottom', 0) + BorderWidthPx(ABox.Style, 'bottom');
  var LeftEdge := PxVal(ABox.Style, 'padding-left', 0) + BorderWidthPx(ABox.Style, 'left');
  for I := 1 to ABox.ChildCount - 1 do
    Captions := Captions + [ABox.Child(I)];

  GapX := 0;
  GapY := 0;
  if StyleLowerOf(ABox.Style, 'border-collapse') <> 'collapse' then
  begin
    var Values := SplitSpaceTopLevel(Trim(ABox.Style.GetPropertyValue('border-spacing')));
    if Length(Values) > 0 then
      TGpStyle.TryResolveLengthPercentage(Values[0], 0, GapX);
    GapY := GapX;
    if Length(Values) = 2 then
      TGpStyle.TryResolveLengthPercentage(Values[1], 0, GapY);
    GapX := Max(0, GapX);
    GapY := Max(0, GapY);
  end;

  DeclaredColumns := 0;
  var Header, Footer: TGpBox;
  Header := nil;
  Footer := nil;
  for I := 0 to Grid.ChildCount - 1 do
  begin
    var Part := Grid.Child(I);
    case Part.Kind of
      gpBoxTableRow:
        Groups := Groups + [Part];
      gpBoxTableRowGroup:
        if (Header = nil) and (StyleLowerOf(Part.Style, 'display') = 'table-header-group') then
          Header := Part
        else if (Footer = nil) and (StyleLowerOf(Part.Style, 'display') = 'table-footer-group') then
          Footer := Part
        else
          Groups := Groups + [Part];
      gpBoxTableColumn:
        AddColumns(Part, nil);
      gpBoxTableColumnGroup:
        if Part.ChildCount = 0 then
          AddColumns(Part, Part)
        else
          for J := 0 to Part.ChildCount - 1 do
            AddColumns(Part.Child(J), Part);
    end;
  end;
  if Header <> nil then
    Groups := [Header] + Groups;
  if Footer <> nil then
    Groups := Groups + [Footer];
  I := 0;
  while I < Length(Groups) do
  begin
    if Groups[I].Kind = gpBoxTableRowGroup then
    begin
      CollectRows(Groups[I]);
      Inc(I);
      Continue;
    end;
    var First := Length(Rows);
    repeat
      Rows := Rows + [Groups[I]];
      Inc(I);
    until (I = Length(Groups)) or (Groups[I].Kind <> gpBoxTableRow);
    SetLength(GroupEnds, Length(Rows));
    for J := First to High(Rows) do
      GroupEnds[J] := Length(Rows);
  end;

  ColCount := DeclaredColumns;
  CellCount := 0;
  for var Row in Rows do
    Inc(CellCount, Row.ChildCount);
  SetLength(Cells, CellCount);
  CellCount := 0;
  for I := 0 to High(Rows) do
  begin
    var NextColumn := 0;
    for J := 0 to Rows[I].ChildCount - 1 do
    begin
      var Cell: TGpTableCell;
      Cell.Box := Rows[I].Child(J);
      if Cell.Box.Kind <> gpBoxTableCell then
        Continue;
      Cell.Row := I;
      Cell.ColSpan := TableSpan(Cell.Box, 'colspan', 1000);
      Cell.RowSpan := TableSpan(Cell.Box, 'rowspan', 65534, True);
      if Cell.RowSpan = 0 then
        Cell.RowSpan := GroupEnds[I] - I
      else
        Cell.RowSpan := Min(Cell.RowSpan, GroupEnds[I] - I);
      // Each track stores the first row at which it becomes available again.
      K := NextColumn;
      while K < Min(Length(ColumnEnds), NextColumn + Cell.ColSpan) do
      begin
        if ColumnEnds[K] > I then
          NextColumn := K + 1;
        Inc(K);
      end;
      Cell.Column := NextColumn;
      Inc(NextColumn, Cell.ColSpan);
      if NextColumn > Length(ColumnEnds) then
        SetLength(ColumnEnds, NextColumn);
      for K := Cell.Column to NextColumn - 1 do
        ColumnEnds[K] := I + Cell.RowSpan;
      Cell.MinHeight := 0;
      Cell.Baseline := -1;
      Cells[CellCount] := Cell;
      Inc(CellCount);
      ColCount := Max(ColCount, NextColumn);
    end;
  end;
  SetLength(Cells, CellCount);

  if ColCount > 0 then
    SpacingW := GapX * (ColCount + 1)
  else
    SpacingW := 0;
  SetLength(Tracks, ColCount);
  SetLength(ColW, ColCount);
  var CaptionMin := 0.0;
  for var Caption in Captions do
  begin
    var MinW, PrefW: Double;
    IntrinsicWidths(Caption, MinW, PrefW);
    CaptionMin := Max(CaptionMin, MinW + HEdges(Caption.Style) - EdgesW);
  end;
  Available := Max(0, Max(AContentW, CaptionMin) - SpacingW);
  if AFixed then
  begin
    AWidths.FixedBasis := Available;
    if AFixedBasis >= 0 then
      AWidths.FixedBasis := AFixedBasis;
    for var Run in ColumnRuns do
    begin
      var Width := ColumnWidth(Run.Box, Run.Group, AWidths.FixedBasis);
      if Width >= 0 then
        for K := Run.First to Run.First + Run.Count - 1 do
        begin
          ColW[K] := Width;
          Tracks[K].Specified := True;
        end;
    end;
    for var Cell in Cells do
    begin
      if Cell.Row <> 0 then
        Break;
      var Width := WidthPx(Cell.Box.Style, 'width', AWidths.FixedBasis, -1);
      if Width < 0 then
        Continue;
      var Edges := TableCellHorizontalEdges(Cell.Box.Style);
      if not IsBorderBox(Cell.Box.Style) then
        Width := Width + Edges;
      Width := Max(Width, Edges) - SpanSize(ColW, Cell.Column, Cell.ColSpan, GapX);
      var Unset := 0;
      for K := Cell.Column to Cell.Column + Cell.ColSpan - 1 do
        if not Tracks[K].Specified then
          Inc(Unset);
      if Unset > 0 then
        for K := Cell.Column to Cell.Column + Cell.ColSpan - 1 do
          if not Tracks[K].Specified then
          begin
            ColW[K] := Max(0, Width) / Unset;
            Tracks[K].Specified := True;
          end;
    end;
    var Required := SpanSize(ColW, 0, ColCount, 0);
    AWidths.Minimum := Max(CaptionMin, Required + SpacingW);
    AWidths.Preferred := AWidths.Minimum;
    var Unset := 0;
    for I := 0 to High(Tracks) do
      if not Tracks[I].Specified then
        Inc(Unset);
    if Unset > 0 then
    begin
      for I := 0 to High(Tracks) do
        if not Tracks[I].Specified then
          ColW[I] := Max(0, Available - Required) / Unset;
    end
    else if (Required > 0) and (Available > Required) then
    begin
      for I := 0 to High(ColW) do
        ColW[I] := ColW[I] * (Available / Required);
    end
    else
      GrowSpan(ColW, 0, ColCount, Available);
  end
  else
  begin
    var MinTracks, PreferredTracks: TArray<Double>;
    MeasureAutoWidths(MinTracks, PreferredTracks);
    var MinSum := SpanSize(MinTracks, 0, ColCount, 0);
    var PreferredSum := SpanSize(PreferredTracks, 0, ColCount, 0);
    var PercentSum := 0.0;
    var OtherPreferred := 0.0;
    for I := 0 to High(Tracks) do
      if Tracks[I].Percent > 0 then
      begin
        PreferredSum := Max(PreferredSum, PreferredTracks[I] / Tracks[I].Percent);
        PercentSum := PercentSum + Tracks[I].Percent;
      end
      else
        OtherPreferred := OtherPreferred + PreferredTracks[I];
    if (PercentSum > 0) and (PercentSum < 1) then
      PreferredSum := Max(PreferredSum, OtherPreferred / (1 - PercentSum));
    AWidths.Minimum := Max(CaptionMin, MinSum + SpacingW);
    AWidths.Preferred := Max(CaptionMin, PreferredSum + SpacingW);
    if AAutoWidth then
      Available := Min(Available, Max(PreferredSum, CaptionMin - SpacingW));
    Available := Max(MinSum, Available);
    ColW := MinTracks;
    var Guess := Copy(ColW);
    // CSS table sizing guesses: minimum, percentages, specified widths, max-content.
    for var Stage := 1 to 3 do
    begin
      for I := 0 to High(Guess) do
        if Tracks[I].Percent > 0 then
          Guess[I] := Max(Guess[I], Available * Tracks[I].Percent)
        else if (Stage = 3) or ((Stage = 2) and Tracks[I].Specified) then
          Guess[I] := Max(Guess[I], PreferredTracks[I]);
      var Current := SpanSize(ColW, 0, ColCount, 0);
      var Candidate := SpanSize(Guess, 0, ColCount, 0);
      if Candidate > Available then
      begin
        var Ratio := (Available - Current) / (Candidate - Current);
        for I := 0 to High(ColW) do
          ColW[I] := ColW[I] + (Guess[I] - ColW[I]) * Ratio;
        Break;
      end;
      ColW := Copy(Guess);
    end;
    var Extra := Available - SpanSize(ColW, 0, ColCount, 0);
    if Extra > 0 then
    begin
      var Weight := 0.0;
      for I := 0 to High(ColW) do
        if not Tracks[I].Specified and (Tracks[I].Percent = 0) then
          Weight := Weight + PreferredTracks[I];
      if Weight > 0 then
      begin
        for I := 0 to High(ColW) do
          if not Tracks[I].Specified and (Tracks[I].Percent = 0) then
            ColW[I] := ColW[I] + Extra * PreferredTracks[I] / Weight;
      end
      else
        GrowSpan(ColW, 0, ColCount, Available);
    end;
  end;
  AWidths.Used := Max(CaptionMin, SpanSize(ColW, 0, ColCount, 0) + SpacingW);
  if not AAutoWidth then
    AWidths.Used := Max(AContentW, AWidths.Used);
  if AWidthOnly then
    Exit;

  var OuterWidth := AWidths.Used + EdgesW;
  var OuterX := AContentX - LeftEdge;
  Y := AContentY - TopEdge;
  for var Caption in Captions do
    if StyleLowerOf(Caption.Style, 'caption-side') <> 'bottom' then
      PlaceCaption(Caption, OuterWidth, OuterX);
  GridTop := Y + TopEdge;
  if Length(Rows) > 0 then
    SpacingH := GapY * (Length(Rows) + 1)
  else
    SpacingH := 0;

  SetLength(ColX, ColCount);
  var X := AContentX + GapX;
  var Rtl := StyleLowerOf(ABox.Style, 'direction') = 'rtl';
  for I := 0 to High(ColX) do
  begin
    ColX[I] := X;
    X := X + ColW[I] + GapX;
  end;
  if Rtl then
    for I := 0 to High(ColX) do
      ColX[I] := AContentX + AWidths.Used - (ColX[I] - AContentX) - ColW[I];

  SetLength(RowH, Length(Rows));
  SetLength(RowBaselines, Length(Rows));
  for I := 0 to High(Rows) do
    RowH[I] := Max(0, HeightValuePx(Rows[I].Style, ADefiniteH));
  for I := 0 to High(Cells) do
  begin
    var Cell := Cells[I];
    var Width := SpanSize(ColW, Cell.Column, Cell.ColSpan, GapX);
    var ContentWidth := Max(0, Width - TableCellHorizontalEdges(Cell.Box.Style));
    var R := LayoutBoxInternal(Cell.Box, Width, 0, 0, ContentWidth, 0, True, False, True, ADefiniteH);
    Cells[I].MinHeight := R.Height;
    var Alignment := StyleLowerOf(Cell.Box.Style, 'vertical-align');
    if (Alignment = '') or (Alignment = 'baseline') then
    begin
      var Baseline: Double;
      if not TextBaseline(Cell.Box, False, Baseline) then
        Baseline := Cell.Box.FContentRect.Bottom;
      Cells[I].Baseline := EnsureRange(Baseline - R.Top, 0, R.Height);
      RowBaselines[Cell.Row] := Max(RowBaselines[Cell.Row], Cells[I].Baseline);
    end;
  end;
  for I := 0 to High(Cells) do
  begin
    var Cell := Cells[I];
    if Cell.Baseline >= 0 then
      Cells[I].MinHeight := Cell.MinHeight + RowBaselines[Cell.Row] - Cell.Baseline;
    if Cell.RowSpan = 1 then
      RowH[Cell.Row] := Max(RowH[Cell.Row], Cells[I].MinHeight);
  end;
  for var Index in CellsBySpan(False) do
  begin
    var Cell := Cells[Index];
    if Cell.RowSpan > 1 then
      GrowSpan(RowH, Cell.Row, Cell.RowSpan, Cell.MinHeight - GapY * (Cell.RowSpan - 1));
  end;
  GrowSpan(RowH, 0, Length(Rows), ADefiniteH - SpacingH);

  SetLength(RowY, Length(Rows));
  Y := GridTop + GapY;
  for I := 0 to High(Rows) do
  begin
    RowY[I] := Y;
    Rows[I].FRect := TGpLayoutRect.Create(AContentX + GapX, Y, Max(0, AWidths.Used - 2 * GapX), RowH[I]);
    Rows[I].FContentRect := Rows[I].FRect;
    Y := Y + RowH[I] + GapY;
  end;
  var GridHeight := Max(Max(0, ADefiniteH), SpanSize(RowH, 0, Length(Rows), 0) + SpacingH);
  Grid.FRect := TGpLayoutRect.Create(OuterX, GridTop - TopEdge, OuterWidth, GridHeight + TopEdge + BottomEdge);
  Grid.FContentRect := TGpLayoutRect.Create(AContentX, GridTop, AWidths.Used, GridHeight);

  for var Cell in Cells do
  begin
    var Width := SpanSize(ColW, Cell.Column, Cell.ColSpan, GapX);
    var CellX := ColX[Cell.Column];
    if Rtl then
      CellX := ColX[Cell.Column + Cell.ColSpan - 1];
    var Height := SpanSize(RowH, Cell.Row, Cell.RowSpan, GapY);
    var ContentHeight := Max(0, Height - TableCellVerticalEdges(Cell.Box.Style));
    if (ADefiniteH >= 0) or (HeightValuePx(Cell.Box.Style, ADefiniteH) >= 0) then
      LayoutBoxInternal(Cell.Box, Width, CellX, RowY[Cell.Row],
        Max(0, Width - TableCellHorizontalEdges(Cell.Box.Style)), ContentHeight, True, True, True, ADefiniteH)
    else
    begin
      // A row's natural height does not make an auto cell's percentage basis definite.
      MoveTableSubtree(Cell.Box, CellX, RowY[Cell.Row]);
      Cell.Box.FRect.Height := Height;
      Cell.Box.FContentRect.Height := ContentHeight;
    end;
    var Offset := Max(0, Height - Cell.MinHeight);
    var Align := StyleLowerOf(Cell.Box.Style, 'vertical-align');
    if Cell.Baseline >= 0 then
      Offset := RowBaselines[Cell.Row] - Cell.Baseline
    else if Align = 'middle' then
      Offset := Offset / 2
    else if Align <> 'bottom' then
      Offset := 0;
    if Offset > 0 then
    begin
      for I := 0 to Cell.Box.ChildCount - 1 do
        MoveTableSubtree(Cell.Box.Child(I), 0, Offset);
      for I := 0 to High(Cell.Box.FLineRects) do
        Cell.Box.FLineRects[I] := Cell.Box.FLineRects[I].Offset(0, Offset);
    end;
  end;
  for var Group in Groups do
    if Group.Kind = gpBoxTableRowGroup then
    begin
      Group.FRect := Default(TGpLayoutRect);
      if Group.ChildCount > 0 then
      begin
        var FirstRow, LastRow: TGpBox;
        FirstRow := nil;
        LastRow := nil;
        for I := 0 to Group.ChildCount - 1 do
          if Group.Child(I).Kind = gpBoxTableRow then
          begin
            LastRow := Group.Child(I);
            if FirstRow = nil then
              FirstRow := LastRow;
          end;
        if FirstRow <> nil then
          Group.FRect := TGpLayoutRect.Create(FirstRow.Rect.Left, FirstRow.Rect.Top,
            FirstRow.Rect.Width, LastRow.Rect.Bottom - FirstRow.Rect.Top);
      end;
      Group.FContentRect := Group.FRect;
    end;
  for var Run in ColumnRuns do
  begin
    X := ColX[Run.First];
    if Rtl then
      X := ColX[Run.First + Run.Count - 1];
    SetColumnBounds(Run.Box, TGpLayoutRect.Create(X, GridTop + GapY,
      SpanSize(ColW, Run.First, Run.Count, GapX), Max(0, GridHeight - 2 * GapY)));
    if (Run.Group <> nil) and (Run.Group <> Run.Box) then
    begin
      if Run.Group.Child(0) = Run.Box then
        SetColumnBounds(Run.Group, Run.Box.FRect)
      else
        SetColumnBounds(Run.Group, UnionInlineRects(Run.Group.FRect, Run.Box.FRect));
    end;
  end;
  Y := Grid.FRect.Bottom;
  for var Caption in Captions do
    if StyleLowerOf(Caption.Style, 'caption-side') = 'bottom' then
      PlaceCaption(Caption, OuterWidth, OuterX);
  Result := Y - (AContentY - TopEdge) - TopEdge - BottomEdge;
end;

// lay out ABox's children for flex / grid / multi-column containers and
// return the content height consumed (used when height is auto).
function LayoutFlexChildren(const ABox: TGpBox; const AContentX, AContentY, AContentW, ADefiniteH: Double): Double; forward;
function LayoutGridChildren(const ABox: TGpBox; const AContentX, AContentY, AContentW, ADefiniteH: Double;
  const AIntrinsicWidth: PDouble = nil; const AMinContent: Boolean = False): Double; forward;
function LayoutMulticolChildren(const ABox: TGpBox; const AContentX, AContentY, AContentW, ADefiniteH: Double): Double; forward;

function DeclaredSize(const ABox: TGpBox; const AProp: string): Boolean;
begin
  var Value := StyleLowerOf(ABox.Style, AProp);
  Result := (ABox.Kind <> gpBoxAnonymousBlock) and (Value <> '') and (Value <> 'auto');
end;

procedure IntrinsicWidths(const ABox: TGpBox; out AMin, AMax: Double; const AIgnoreWidth: Boolean);
var
  Atoms: TList<TGpInlineAtom>;
  MinWidth, MaxWidth, Gap: Double;
  SumChildren: Boolean;

  procedure FinishRun;
  begin
    if Atoms.Count = 0 then
      Exit;
    var Line := Default(TGpInlineMeasure);
    var Segment := Default(TGpInlineMeasure);
    var Prepared := PrepareInlineAtoms(Atoms, StyleLowerOf(ABox.Style, 'direction'));
    for var Atom in Prepared do
    begin
      if Atom.BreakBefore or (Atom.Kind = ikBreak) then
      begin
        var BreakWidth := Segment.TrimmedWidth;
        if Atom.HyphenBefore > 0 then
          BreakWidth := BreakWidth + Prepared[Atom.HyphenBefore - 1].MinW;
        AMin := Max(AMin, BreakWidth);
        Segment := Default(TGpInlineMeasure);
      end;
      if Atom.Kind = ikBreak then
      begin
        AMax := Max(AMax, Line.TrimmedWidth);
        Line := Default(TGpInlineMeasure);
        Continue;
      end;
      Line.Add(Atom);
      Segment.Add(Atom, True);
    end;
    AMax := Max(AMax, Line.TrimmedWidth);
    AMin := Max(AMin, Segment.TrimmedWidth);
    Atoms.Clear;
  end;

begin
  AMin := 0;
  AMax := 0;
  var WidthValue := StyleLowerOf(ABox.Style, 'width');
  if ABox.TableGrid <> nil then
  begin
    var Widths: TGpTableWidths;
    var Declared := -1.0;
    if not AIgnoreWidth and (Pos('%', WidthValue) = 0) then
      Declared := WidthPx(ABox.Style, 'width', 0, -1);
    if (Declared >= 0) and IsBorderBox(ABox.Style) then
      Declared := Max(0, Declared - TableCellHorizontalEdges(ABox.Style));
    LayoutTableChildren(ABox, 0, 0, Declared, -1, True, Declared < 0,
      (Declared >= 0) and (StyleLowerOf(ABox.Style, 'table-layout') = 'fixed'), Widths);
    AMin := Max(Declared, Widths.Minimum);
    AMax := Max(AMin, Widths.Preferred);
  end
  else if not AIgnoreWidth and DeclaredSize(ABox, 'width') and (Pos('%', WidthValue) = 0) and
    (Pos('content', WidthValue) = 0) then
  begin
    AMax := WidthPx(ABox.Style, 'width', 0, 0);
    if IsBorderBox(ABox.Style) then
      AMax := Max(0, AMax - HEdges(ABox.Style) + PxVal(ABox.Style, 'margin-left', 0) +
        PxVal(ABox.Style, 'margin-right', 0));
    AMin := AMax;
  end
  else if IsSvgViewportElement(ABox.Element) then
  begin
    AMax := Max(0, SvgLength(ABox, ABox.Style.GetPropertyValue('width'), SvgAutoWidth(ABox, -1), -1));
    AMin := AMax;
  end
  else if ABox.Kind = gpBoxReplaced then
  begin
    ReplacedContentSize(ABox, 0, -1, AMax, MaxWidth);
    AMin := AMax;
  end
  else if IsGridContainer(ABox) then
  begin
    LayoutGridChildren(ABox, 0, 0, -1, -1, @AMin, True);
    LayoutGridChildren(ABox, 0, 0, -1, -1, @AMax, False);
  end
  else
  begin
    Atoms := TList<TGpInlineAtom>.Create;
    try
      SumChildren := IsFlexContainer(ABox) and
        (Pos('column', StyleLowerOf(ABox.Style, 'flex-direction')) <> 1);
      Gap := 0;
      for var I := 0 to ABox.ChildCount - 1 do
      begin
        var Child := ABox.Child(I);
        if (Child.Kind = gpBoxNone) or IsAbsPosBox(Child) then
          Continue;
        if not (IsFlexContainer(ABox) or IsGridContainer(ABox)) and
          (IsInlineLevelBoxKind(Child.Kind) or IsInlineAtomicContainer(Child)) then
        begin
          CollectInlineAtoms(Child, 0, -1, Atoms, True);
          Continue;
        end;
        FinishRun;
        IntrinsicWidths(Child, MinWidth, MaxWidth);
        if SumChildren and (Child.Kind <> gpBoxAnonymousBlock) then
        begin
          var BasisValue := StyleLowerOf(Child.Style, 'flex-basis');
          if Pos('%', BasisValue) = 0 then
          begin
            var BaseSize := WidthPx(Child.Style, 'flex-basis', 0, -1);
            if BaseSize >= 0 then
            begin
              if IsBorderBox(Child.Style) then
                BaseSize := Max(0, BaseSize - HEdges(Child.Style) +
                  PxVal(Child.Style, 'margin-left', 0) + PxVal(Child.Style, 'margin-right', 0));
              if PxVal(Child.Style, 'flex-grow', 0) = 0 then
                MaxWidth := Min(MaxWidth, BaseSize);
              if PxVal(Child.Style, 'flex-shrink', 1) = 0 then
                MinWidth := Max(MinWidth, BaseSize);
              MaxWidth := Max(MinWidth, MaxWidth);
            end;
          end;
        end;
        if Child.Kind <> gpBoxAnonymousBlock then
        begin
          MinWidth := MinWidth + HEdges(Child.Style);
          MaxWidth := MaxWidth + HEdges(Child.Style);
        end;
        if SumChildren then
        begin
          AMax := AMax + Gap + MaxWidth;
          if Pos('wrap', StyleLowerOf(ABox.Style, 'flex-wrap')) = 1 then
            AMin := Max(AMin, MinWidth)
          else
            AMin := AMin + Gap + MinWidth;
          Gap := PxVal(ABox.Style, 'column-gap', 0);
        end
        else
        begin
          AMin := Max(AMin, MinWidth);
          AMax := Max(AMax, MaxWidth);
        end;
      end;
      FinishRun;
    finally
      Atoms.Free;
    end;
    if not AIgnoreWidth and (WidthValue = 'min-content') and (ABox.Kind <> gpBoxAnonymousBlock) then
      AMax := AMin;
  end;
  if ABox.Kind <> gpBoxAnonymousBlock then
  begin
    var MaxConstraint := PxVal(ABox.Style, 'max-width', -1);
    if MaxConstraint >= 0 then
    begin
      AMin := Min(AMin, MaxConstraint);
      AMax := Min(AMax, MaxConstraint);
    end;
    var MinConstraint := PxVal(ABox.Style, 'min-width', 0);
    AMin := Max(AMin, MinConstraint);
    AMax := Max(AMax, MinConstraint);
  end;
end;

function ShrinkToFitWidth(const ABox: TGpBox; const AAvailable: Double): Double;
var
  MinWidth, MaxWidth: Double;
begin
  IntrinsicWidths(ABox, MinWidth, MaxWidth);
  Result := Max(MinWidth, Min(MaxWidth, AAvailable));
end;

procedure DistributeSpace(const AAlignment: string; const AFree: Double; const ACount: Integer;
  out AOffset, ABetween: Double);
begin
  AOffset := 0;
  ABetween := 0;
  if AAlignment = 'center' then
    AOffset := AFree / 2
  else if (AAlignment = 'end') or (AAlignment = 'flex-end') or (AAlignment = 'self-end') or
    (AAlignment = 'right') then
    AOffset := AFree
  else if (AAlignment = 'space-between') and (ACount > 1) then
    ABetween := Max(0, AFree) / (ACount - 1)
  else if (AAlignment = 'space-around') and (ACount > 0) then
  begin
    ABetween := Max(0, AFree) / ACount;
    AOffset := ABetween / 2;
  end
  else if AAlignment = 'space-evenly' then
  begin
    ABetween := Max(0, AFree) / (ACount + 1);
    AOffset := ABetween;
  end;
end;

function ParseAnchorCall(const AValue, AFunction: string; out AName, AKeyword, AFallback: string): Boolean;
var
  Comma, Depth: Integer;
begin
  AName := '';
  AKeyword := '';
  AFallback := '';
  Result := False;
  var Value := Trim(AValue);
  var Prefix := AFunction + '(';
  if not Value.StartsWith(Prefix, True) or not Value.EndsWith(')') then
    Exit;
  var Args := Copy(Value, Length(Prefix) + 1, Length(Value) - Length(Prefix) - 1);
  Comma := 0;
  Depth := 0;
  for var I := 1 to Length(Args) do
  begin
    if Args[I] = '(' then
      Inc(Depth)
    else if Args[I] = ')' then
      Dec(Depth)
    else if (Args[I] = ',') and (Depth = 0) then
    begin
      Comma := I;
      Break;
    end;
  end;
  if Comma > 0 then
  begin
    AFallback := Trim(Copy(Args, Comma + 1, MaxInt));
    SetLength(Args, Comma - 1);
  end;
  for var Token in SplitSpaceTopLevel(Trim(Args)) do
    if Token.StartsWith('--') and (AName = '') then
      AName := Token
    else if AKeyword = '' then
      AKeyword := AsciiLower(Token)
    else
      Exit;
  Result := (AKeyword <> '') or (AFunction = 'anchor-size');
end;

function LayoutBoxInternal(const ABox: TGpBox; const AContainingWidth, AX, AY: Double;
  const AForcedContentW, AForcedContentH: Double; const AHasForcedW, AHasForcedH: Boolean;
  const AIsRoot: Boolean; const AContainingHeight: Double; const AIgnoreHeight: Boolean;
  const AFloatContext: TGpFloatContext; const AFlowWidth: Double;
  const AMeasureOuterWidth: PDouble): TGpLayoutRect;
var
  S: TGpComputedStyle;
  ML, MR, MT: Double;
  PL, PR, PT, PB: Double;
  BL, BR, BT, BB: Double;
  ContentX, ContentY, ContentW, ContentH: Double;
  OuterW, CurY, H: Double;
  WidthDecl: Boolean;
  MinW, MaxW, MinH, MaxH: Double;
  BorderBox: Boolean;
  Replaced: Boolean;
  MLAuto, MRAuto: Boolean;
  Remaining: Double;
  BaseLeft, BaseTop, RW: Double;
  RUnshifted: TGpLayoutRect;
  DefH, KidsH: Double;
  PendingMB: Double;
  HasPending, FirstInflow: Boolean;
  Floats: TGpFloatContext;
  InlineRun: TArray<TGpBox>;
  FlowWidth: Double;
  HasTable, FixedTable: Boolean;
  TableWidths: TGpTableWidths;

  procedure PlaceFloat(const AChild: TGpBox; const AStartY: Double);
  var
    Exclusion: TGpFloatExclusion;
    Y, X, Left, Right, NextY, OuterWidth: Double;
  begin
    Exclusion.Side := FloatSideOf(StyleLowerOf(AChild.Style, 'float'), ABox);
    Y := Max(ContentY, AStartY);
    if Floats.Count > 0 then
      Y := Max(Y, Floats.Last.Rect.Top);
    Y := FloatClearance(Floats, FloatSideOf(StyleLowerOf(AChild.Style, 'clear'), ABox), Y);
    // Size the float against its containing block before searching for a band.
    var Width := LayoutBoxInternal(AChild, ContentW, 0, 0, 0, 0, False, False, False, DefH,
      False, nil, -1, @OuterWidth).Width;
    while True do
    begin
      FloatSpace(Floats, ContentX, ContentW, Y, Y, Left, Right, NextY);
      if (OuterWidth <= Right - Left) or (NextY = Infinity) then
        Break;
      Y := NextY;
    end;
    X := Left;
    if Exclusion.Side = fsRight then
      X := Right - OuterWidth;
    var R := LayoutBoxInternal(AChild, ContentW, X, Y, Width, 0, True, False, False, DefH);
    Exclusion.Rect := TGpLayoutRect.Create(X, Y, Max(0, OuterWidth),
      R.Height + PxVal(AChild.Style, 'margin-top', 0) + PxVal(AChild.Style, 'margin-bottom', 0));
    Floats.Add(Exclusion);
  end;

  function LayoutFloatAvoidingChild(const AChild: TGpBox; const ATop, AMarginTop: Double): TGpLayoutRect;
  var
    Top, Height, Left, Right, NextY, NewLeft, NewRight, ExtraLeft, ExtraRight: Double;
  begin
    Top := ATop;
    Height := 0;
    var MarginLeft := PxVal(AChild.Style, 'margin-left', 0);
    var MarginRight := PxVal(AChild.Style, 'margin-right', 0);
    while True do
    begin
      FloatSpace(Floats, ContentX, ContentW, Top, Top + Height, Left, Right, NextY);
      ExtraLeft := 0;
      ExtraRight := 0;
      if Left > ContentX then
        ExtraLeft := Max(0, Left - ContentX - MarginLeft);
      if Right < ContentX + ContentW then
        ExtraRight := Max(0, ContentX + ContentW - Right - MarginRight);
      var Available := Max(0, ContentW - ExtraLeft - ExtraRight);
      Result := LayoutBoxInternal(AChild, ContentW, ContentX + ExtraLeft, Top - AMarginTop, 0, 0,
        False, False, False, DefH, False, nil, Available);
      if (NextY < Infinity) and (AChild.FContentRect.Width + HEdges(AChild.Style) > Available) then
      begin
        Top := NextY;
        Height := 0;
        Continue;
      end;
      if Result.Height <= Height then
        Exit;
      Height := Result.Height;
      FloatSpace(Floats, ContentX, ContentW, Top, Top + Height, NewLeft, NewRight, NextY);
      if (Left = NewLeft) and (Right = NewRight) then
        Exit;
    end;
  end;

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
    RunH := LayoutInlineRun(ABox, InlineRun, ContentX, Y0, ContentW, LineBasisHeight, Floats);
    CurY := Y0 + RunH;
    PendingMB := 0;
    HasPending := False;
    FirstInflow := False;
    InlineRun := nil;
  end;

  function LayoutNormalFlow: Double;
  var
    OwnedFloats: TGpFloatContext;
    ChildR: TGpLayoutRect;
  begin
    OwnedFloats := nil;
    Floats := AFloatContext;
    var IsBFC := EstablishesBFC(ABox);
    if IsBFC or (Floats = nil) then
    begin
      OwnedFloats := TGpFloatContext.Create;
      Floats := OwnedFloats;
    end;
    try
      // CurY excludes the last in-flow child's bottom margin. Floats do not advance it.
      PendingMB := 0;
      HasPending := False;
      FirstInflow := True;
      var FloatsBefore := Floats.Count > 0;
      var ParentTopColl := (not AIsRoot) and (not AHasForcedW) and (not AHasForcedH) and
        (TopCollapseChild(ABox, FloatsBefore) <> nil);
      var ParentBotColl := BottomCollapsibleWithLastChild(ABox, DefH >= 0, MinH);
      var ClearedEmpty := False;
      for var I := 0 to ABox.ChildCount - 1 do
      begin
        var ChildBox := ABox.Child(I);
        if ChildBox.Kind = gpBoxNone then
          Continue;
        if ChildBox.FInlineStatic then
        begin
          SetLength(InlineRun, Length(InlineRun) + 1);
          InlineRun[High(InlineRun)] := ChildBox;
          Continue;
        end;
        if IsAbsPosBox(ChildBox) then
        begin
          var StaticY := CurY;
          if HasPending then
            StaticY := StaticY + PendingMB;
          ChildBox.FStaticRect := TGpLayoutRect.Create(ContentX, StaticY, ContentW, 0);
          ChildBox.FHasStaticPosition := True;
          Continue;
        end;
        if not IsBlockLevelBox(ChildBox) and
          not ((ChildBox.Kind = gpBoxReplaced) and (StyleLowerOf(ChildBox.Style, 'display') = 'block')) then
        begin
          SetLength(InlineRun, Length(InlineRun) + 1);
          InlineRun[High(InlineRun)] := ChildBox;
          Continue;
        end;
        FlushInlineRun;
        var Pend := 0.0;
        if HasPending then
          Pend := PendingMB;
        if IsFloatedBox(ChildBox) then
        begin
          PlaceFloat(ChildBox, CurY + Pend);
          Continue;
        end;

        var ChildEffMT := EffectiveMarginTop(ChildBox, Floats.Count > 0, DefH);
        var IsEmptyChild := IsEmptyCollapsibleBox(ChildBox, DefH);
        var TentativeTop := CurY + CollapseMargin(Pend, ChildEffMT);
        if FirstInflow and ParentTopColl then
          TentativeTop := CurY;
        var ClearedTop := TentativeTop;
        if ChildBox.Kind <> gpBoxAnonymousBlock then
          ClearedTop := FloatClearance(Floats, FloatSideOf(StyleLowerOf(ChildBox.Style, 'clear'), ABox),
            TentativeTop);
        var HasClearance := ClearedTop > TentativeTop;

        if (Floats.Count > 0) and EstablishesBFC(ChildBox) then
          ChildR := LayoutFloatAvoidingChild(ChildBox, ClearedTop, ChildEffMT)
        else
          ChildR := LayoutBoxInternal(ChildBox, ContentW, ContentX, ClearedTop - ChildEffMT,
            0, 0, False, False, False, DefH, False, Floats);
        if IsEmptyChild and not HasClearance then
        begin
          if not (FirstInflow and ParentTopColl) then
          begin
            PendingMB := TentativeTop - CurY;
            HasPending := True;
          end;
          if not ParentTopColl then
            FirstInflow := False;
          Continue;
        end;

        CurY := ChildR.Bottom;
        ClearedEmpty := HasClearance and IsEmptyChild;
        if ClearedEmpty then
        begin
          CurY := ClearedTop;
          PendingMB := PxVal(ChildBox.Style, 'margin-bottom', 0);
        end
        else
          PendingMB := EffectiveMarginBottom(ChildBox, DefH);
        HasPending := True;
        FirstInflow := False;
      end;
      FlushInlineRun;
      Result := CurY - ContentY;
      if HasPending and (ClearedEmpty or not ParentBotColl) then
        Result := Result + PendingMB;
      if IsBFC then
        Result := Max(Result, FloatClearance(Floats, fsBoth, ContentY) - ContentY);
    finally
      OwnedFloats.Free;
    end;
  end;

begin
  S := ABox.Style;
  if AMeasureOuterWidth = nil then
  begin
    ABox.FLineRects := nil;
    ABox.FBoxFragments := nil;
    ABox.FColumnRules := nil;
  end;
  HasTable := ABox.TableGrid <> nil;
  FixedTable := False;
  FlowWidth := AContainingWidth;
  if AFlowWidth >= 0 then
    FlowWidth := AFlowWidth;
  ML := PxVal(S, 'margin-left', 0); MR := PxVal(S, 'margin-right', 0);
  MT := PxVal(S, 'margin-top', 0);
  // 37.a: the effective top margin (collapsed with the first-child chain
  // and self-collapsing empties) is what this box's rect placement and
  // its parent apply; flex/grid forced items never collapse (37/35).
  if (not AIsRoot) and (not AHasForcedW) and (not AHasForcedH) then
    MT := EffectiveMarginTop(ABox, (AFloatContext <> nil) and (AFloatContext.Count > 0), AContainingHeight);
  PL := PxVal(S, 'padding-left', 0); PR := PxVal(S, 'padding-right', 0);
  PT := PxVal(S, 'padding-top', 0); PB := PxVal(S, 'padding-bottom', 0);
  BL := BorderWidthPx(S, 'left'); BR := BorderWidthPx(S, 'right');
  BT := BorderWidthPx(S, 'top'); BB := BorderWidthPx(S, 'bottom');
  // Anonymous boxes carry the container's style for inherited properties
  // only: their own margins/padding/borders and declared size are the
  // initial values (36.a fix-up invariant, 37.b).
  if ABox.Kind = gpBoxAnonymousBlock then
  begin
    ML := 0; MR := 0; MT := 0;
    PL := 0; PR := 0; PT := 0; PB := 0;
    BL := 0; BR := 0; BT := 0; BB := 0;
  end;

  if ABox.Kind = gpBoxTableCell then
  begin
    ML := 0; MR := 0; MT := 0;
  end;
  BorderBox := AsciiLower(Trim(S.GetPropertyValue('box-sizing'))) = 'border-box';
  Replaced := not IsSvgViewportElement(ABox.Element) and
    ((ABox.Kind = gpBoxReplaced) or IsFrameElement(ABox.Element) or
     ((ABox.Kind in [gpBoxFloat, gpBoxAbsolute, gpBoxFixed]) and IsReplacedElement(ABox.Element)) or
     (ABox.Element is TGpHTMLImageElement));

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
  else if IsSvgViewportElement(ABox.Element) then
  begin
    ContentW := SvgLength(ABox, S.GetPropertyValue('width'), -1, AContainingWidth);
    if ContentW < 0 then
    begin
      if AHasForcedH then
      begin
        var Ratio := SvgIntrinsicRatio(ABox);
        if Ratio > 0 then
          ContentW := AForcedContentH * Ratio;
      end;
      if ContentW < 0 then
      begin
        var HeightEdges := 0.0;
        if BorderBox then
          HeightEdges := PT + PB + BT + BB;
        ContentW := SvgAutoWidth(ABox, AContainingHeight, HeightEdges);
      end;
    end
    else if BorderBox then
      ContentW := ContentW - PL - PR - BL - BR;
  end
  else if WidthDecl and (Pos('content', StyleLowerOf(S, 'width')) > 0) then
  begin
    var MinWidth, MaxWidth: Double;
    IntrinsicWidths(ABox, MinWidth, MaxWidth);
    ContentW := MaxWidth;
    if StyleLowerOf(S, 'width') = 'min-content' then
      ContentW := MinWidth
    else if StyleLowerOf(S, 'width') = 'fit-content' then
      ContentW := Max(MinWidth, Min(MaxWidth, FlowWidth - HEdges(S)));
  end
  else if WidthDecl then
  begin
    ContentW := WidthPx(S, 'width', AContainingWidth, 0);
    if BorderBox then
      ContentW := ContentW - PL - PR - BL - BR; // border-box: width = content + padding + border
  end
  else if not HasTable and ((AMeasureOuterWidth <> nil) or IsInlineAtomicContainer(ABox)) then
    ContentW := ShrinkToFitWidth(ABox, FlowWidth - HEdges(S))
  else
    ContentW := FlowWidth - ML - MR - BL - BR - PL - PR;
  if ContentW < 0 then
    ContentW := 0;
  // min/max-width clamp (staged px; CSS2.1 order: max then min, min wins; 'none'/'auto'=no bound; no % intrinsic)
  if (ABox.Kind <> gpBoxAnonymousBlock) and not HasTable and
    not ((ABox.Kind = gpBoxTableCell) and AHasForcedW) then
  begin
    MaxW := PxVal(S, 'max-width', -1);
    if (MaxW >= 0) and (ContentW > MaxW) then ContentW := MaxW;
    MinW := PxVal(S, 'min-width', 0);
    if ContentW < MinW then ContentW := MinW;
  end;

  if HasTable then
  begin
    var SizingEdges := 0.0;
    if BorderBox then
      SizingEdges := PL + PR + BL + BR;
    MinW := Max(0, WidthPx(S, 'min-width', AContainingWidth, 0) - SizingEdges);
    MaxW := WidthPx(S, 'max-width', AContainingWidth, -1);
    if MaxW >= 0 then
      ContentW := Min(ContentW, MaxW - SizingEdges);
    ContentW := Max(ContentW, MinW);
    FixedTable := WidthDecl and (WidthPx(S, 'width', AContainingWidth, -1) >= 0) and
      (StyleLowerOf(S, 'table-layout') = 'fixed');
    LayoutTableChildren(ABox, 0, 0, ContentW, -1, True, not WidthDecl and not AHasForcedW,
      FixedTable, TableWidths);
    ContentW := Max(TableWidths.Used, MinW);
  end;

  // horizontal auto margins (CSS2.1 §10.3.3)
  if (WidthDecl or HasTable) and not AHasForcedW and
    not (ABox.Kind in [gpBoxFloat, gpBoxAbsolute, gpBoxFixed, gpBoxTableCell]) then
  begin
    MLAuto := AsciiLower(Trim(S.GetPropertyValue('margin-left'))) = 'auto';
    MRAuto := AsciiLower(Trim(S.GetPropertyValue('margin-right'))) = 'auto';
    if MLAuto or MRAuto then
    begin
      Remaining := FlowWidth - (ML + MR + BL + BR + PL + PR + ContentW);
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
  if AMeasureOuterWidth <> nil then
  begin
    AMeasureOuterWidth^ := OuterW;
    Exit(TGpLayoutRect.Create(0, 0, ContentW, 0));
  end;

  ContentX := AX + ML + BL + PL;
  ContentY := AY + MT + BT + PT;
  // 37.g: scroll containers shift their content by -scroll offset at
  // layout time (the box's own rect is unaffected).
  var BoxScroll := ABox.ContentScroll;
  ContentX := ContentX - BoxScroll.X;
  ContentY := ContentY - BoxScroll.Y;
  CurY := ContentY;

  var VerticalEdges := 0.0;
  if BorderBox then
    VerticalEdges := PT + PB + BT + BB;
  MinH := 0;
  MaxH := MaxDouble;
  if (ABox.Kind <> gpBoxAnonymousBlock) and not ((ABox.Kind = gpBoxTableCell) and AHasForcedH) then
    ContentHeightLimits(S, AContainingHeight, VerticalEdges, MinH, MaxH);

  // A clamped definite height supplies the basis for descendant percentages.
  if AHasForcedH then
    DefH := AForcedContentH
  else
  begin
    DefH := -1;
    if not AIgnoreHeight and (ABox.Kind <> gpBoxAnonymousBlock) then
      if IsSvgViewportElement(ABox.Element) then
        DefH := SvgLength(ABox, S.GetPropertyValue('height'), -1, AContainingHeight)
      else
        DefH := HeightValuePx(S, AContainingHeight);
    if DefH >= 0 then
    begin
      DefH := Max(0, DefH - VerticalEdges);
    end
    else if Replaced then
    begin
      var RepW2, RepH2: Double;
      ReplacedContentSize(ABox, AContainingWidth, AContainingHeight, RepW2, RepH2);
      DefH := RepH2;
    end
    else if IsSvgViewportElement(ABox.Element) then
    begin
      var Ratio := SvgIntrinsicRatio(ABox);
      DefH := 150;
      if Ratio > 0 then
        DefH := ContentW / Ratio;
    end;
  end;
  if DefH >= 0 then
    DefH := EnsureRange(DefH, MinH, MaxH);

  if IsSvgViewportElement(ABox.Element) then
  begin
    var TransformBounds := TGpLayoutRect.Create(0, 0, ContentW, DefH);
    var TransformBox := LowerCase(S.GetPropertyValue('transform-box'));
    if (TransformBox <> 'fill-box') and (TransformBox <> 'content-box') then
      TransformBounds := TGpLayoutRect.Create(-PL - BL, -PT - BT,
        ContentW + PL + PR + BL + BR, DefH + PT + PB + BT + BB);
    LayoutSvgViewport(ABox, ContentX + BoxScroll.X, ContentY + BoxScroll.Y, ContentW, DefH,
      TGpMatrix.Identity, False, BoxScroll.X, BoxScroll.Y, nil, @TransformBounds);
    KidsH := 0;
  end
  else if IsFlexContainer(ABox) then
    KidsH := LayoutFlexChildren(ABox, ContentX, ContentY, ContentW, DefH)
  else if IsGridContainer(ABox) then
    KidsH := LayoutGridChildren(ABox, ContentX, ContentY, ContentW, DefH)
  else if HasTable then
  begin
    var UsedWidths: TGpTableWidths;
    KidsH := LayoutTableChildren(ABox, ContentX, ContentY, ContentW, DefH, False, False,
      FixedTable, UsedWidths, TableWidths.FixedBasis);
    DefH := -1; // table height is a minimum for the grid, not a limit on rows or captions
    MaxH := MaxDouble;
  end
  else
  begin
    KidsH := LayoutMulticolChildren(ABox, ContentX, ContentY, ContentW, DefH);
    if KidsH < 0 then
      KidsH := LayoutNormalFlow;
  end;
  if DefH >= 0 then
    ContentH := DefH
  else if KidsH >= 0 then
    ContentH := KidsH
  else
    ContentH := CurY - ContentY;
  if (ABox.Kind = gpBoxTableCell) and not AHasForcedH then
    ContentH := Max(ContentH, KidsH);
  ContentH := EnsureRange(ContentH, MinH, MaxH);

  H := ContentH + PT + PB + BT + BB;
  // rect width historically = content + padding (no border); for border-box add border to reach CSS border-box total
  BaseLeft := AX + ML + BL; BaseTop := AY + MT + BT;
  if BorderBox then RW := ContentW + PL + PR + BL + BR else RW := ContentW + PL + PR;
  RUnshifted := TGpLayoutRect.Create(BaseLeft, BaseTop, RW, H);
  if HasTable or (ABox.Kind = gpBoxTableCell) then
    RUnshifted := TGpLayoutRect.Create(AX + ML, AY + MT, ContentW + PL + PR + BL + BR, H);

  ABox.FRect := RUnshifted;
  if IsFrameElement(ABox.Element) then
    ABox.FFrameRect := TGpLayoutRect.Create(ABox.FRect.Left + PL, ABox.FRect.Top + PT,
      ContentW, ContentH);
  ABox.FContentRect := TGpLayoutRect.Create(ContentX, ContentY, ContentW, ContentH);
  if (ABox.Element <> nil) and (ScrollsAxis(ABox.OverflowFor(gpScrollHorizontal)) or
    ScrollsAxis(ABox.OverflowFor(gpScrollVertical))) then
  begin
    var Extent := ABox.ScrollExtent(nil, True);
    ABox.FScrollContentSize.X := Max(ContentW, Extent.X - ContentX - BoxScroll.X - PR - BR);
    ABox.FScrollContentSize.Y := Max(Max(ContentH, KidsH), Extent.Y - ContentY - BoxScroll.Y - PB - BB);
  end;
  Result := RUnshifted; // flow uses unshifted normal-flow position
end;

function PaddingBoxOf(const ABox: TGpBox): TGpLayoutRect;
begin
  if (ABox.Kind = gpBoxInline) and (Length(ABox.FBoxFragments) > 0) then
  begin
    var First := ABox.FBoxFragments[0].Rect;
    var Last := ABox.FBoxFragments[High(ABox.FBoxFragments)].Rect;
    var Left := First.Left + BorderWidthPx(ABox.Style, 'left');
    var Right := Last.Right - BorderWidthPx(ABox.Style, 'right');
    if StyleLowerOf(ABox.Style, 'direction') = 'rtl' then
    begin
      Left := Last.Left + BorderWidthPx(ABox.Style, 'left');
      Right := First.Right - BorderWidthPx(ABox.Style, 'right');
    end;
    var Top := First.Top + BorderWidthPx(ABox.Style, 'top');
    Exit(TGpLayoutRect.Create(Left, Top, Max(0, Right - Left),
      Max(0, Last.Bottom - BorderWidthPx(ABox.Style, 'bottom') - Top)));
  end;
  if (ABox.Kind in [gpBoxSvgShape, gpBoxTableRow, gpBoxTableRowGroup, gpBoxTableColumn,
    gpBoxTableColumnGroup]) or ((ABox.Kind = gpBoxReplaced) and ABox.FInlineFormatted) then
  begin
    // These layout paths record the border box directly.
    var BoxRect := ABox.FRect;
    var BL := BorderWidthPx(ABox.Style, 'left');
    var BT := BorderWidthPx(ABox.Style, 'top');
    Exit(TGpLayoutRect.Create(BoxRect.Left + BL, BoxRect.Top + BT,
      Max(0, BoxRect.Width - BL - BorderWidthPx(ABox.Style, 'right')),
      Max(0, BoxRect.Height - BT - BorderWidthPx(ABox.Style, 'bottom'))));
  end;
  var R := ABox.FContentRect;
  var PL := PxVal(ABox.Style, 'padding-left', 0);
  var PT := PxVal(ABox.Style, 'padding-top', 0);
  Result := TGpLayoutRect.Create(R.Left - PL, R.Top - PT,
    R.Width + PL + PxVal(ABox.Style, 'padding-right', 0),
    R.Height + PT + PxVal(ABox.Style, 'padding-bottom', 0));
end;

function BorderBoxOf(const ABox: TGpBox): TGpLayoutRect;
begin
  if ABox.Kind = gpBoxInline then
    Exit(ABox.FRect);
  var R := PaddingBoxOf(ABox);
  var Scroll := ABox.ContentScroll;
  var BL := BorderWidthPx(ABox.Style, 'left');
  var BT := BorderWidthPx(ABox.Style, 'top');
  Result := TGpLayoutRect.Create(R.Left + Scroll.X - BL, R.Top + Scroll.Y - BT,
    R.Width + BL + BorderWidthPx(ABox.Style, 'right'),
    R.Height + BT + BorderWidthPx(ABox.Style, 'bottom'));
end;

function EstablishesFixedBlock(const ABox: TGpBox): Boolean;
begin
  if ABox.Kind in [gpBoxInline, gpBoxMarker] then
    Exit(False);
  var Transform := StyleLowerOf(ABox.Style, 'transform');
  if (Transform <> '') and (Transform <> 'none') then
    Exit(True);
  var Contain := StyleLowerOf(ABox.Style, 'contain');
  if (Contain <> '') and (Contain <> 'none') then
    for var Token in SplitSpaceTopLevel(Contain) do
      if (Token = 'layout') or (Token = 'paint') or (Token = 'strict') or (Token = 'content') then
        Exit(True);
  var WillChange := StyleLowerOf(ABox.Style, 'will-change');
  if (WillChange <> '') and (WillChange <> 'auto') then
    for var Token in WillChange.Split([',']) do
      if Trim(Token) = 'transform' then
        Exit(True);
  Result := False;
end;

function TGpBox.PositionContainingBlock: TGpBox;
begin
  Result := ParentBox;
  while Result <> nil do
  begin
    var Position := StyleLowerOf(Result.Style, 'position');
    if EstablishesFixedBlock(Result) or ((Kind <> gpBoxFixed) and (Result.Element <> nil) and
      (Position <> '') and (Position <> 'static')) then
      Exit;
    Result := Result.ParentBox;
  end;
end;

function TGpBox.IsClippedBy(const AClip: TGpBox): Boolean;
begin
  if not (Kind in [gpBoxAbsolute, gpBoxFixed]) then
    Exit(True);
  // Overflow between a positioned box and its containing block does not clip it.
  var Anc := PositionContainingBlock;
  while Anc <> nil do
  begin
    if Anc = AClip then
      Exit(True);
    Anc := Anc.ParentBox;
  end;
  Result := False;
end;

function TGpBox.ScrollportRect: TGpLayoutRect;
begin
  var Scroll := ContentScroll;
  Result := PaddingBoxOf(Self).Offset(Scroll.X, Scroll.Y);
end;

function TGpBox.ScrollSize: TGpPointF;
begin
  var Port := ScrollportRect;
  var PR := PxVal(Style, 'padding-right', 0);
  var PB := PxVal(Style, 'padding-bottom', 0);
  var Extent := ScrollExtentFrom(Port.Right - PR, Port.Bottom - PB, nil, False, True);
  Result := TGpPointF.Create(Max(Port.Width, Extent.X - Port.Left + PR),
    Max(Port.Height, Extent.Y - Port.Top + PB));
end;

procedure MoveBoxGeometry(const ABox: TGpBox; const AX, AY: Double);
begin
  if (AX = 0) and (AY = 0) then
    Exit;
  ABox.FRect := ABox.FRect.Offset(AX, AY);
  ABox.FSvgHitBounds := ABox.FSvgHitBounds.Offset(AX, AY);
  var ForeignObject := SameText(ElemTagLower(ABox.Element), 'foreignobject');
  if IsSvgViewportElement(ABox.Element) or ABox.FSvgUseViewport or ABox.IsSvgMarkerInstance or
    ForeignObject then
  begin
    ABox.FSvgClipRect := ABox.FSvgClipRect.Offset(AX, AY);
    ABox.FSvgClip.ToLocal := ABox.FSvgClip.ToLocal * TGpMatrix.Translation(-AX, -AY);
  end;
  if ABox.FSvgOuterViewport then
    ABox.FSvgBoxTransform := TGpMatrix.Translation(AX, AY) * ABox.FSvgBoxTransform *
      TGpMatrix.Translation(-AX, -AY);
  if (Length(ABox.FSvgPoints) > 0) or IsSvgTextContainer(ABox.Element) then
    ABox.FSvgMatrix := TGpMatrix.Translation(AX, AY) * ABox.FSvgMatrix;
  if ForeignObject then
  begin
    ABox.FSvgLocalBounds := ABox.FSvgLocalBounds.Offset(AX, AY);
    ABox.FSvgClip.Rect := ABox.FSvgClip.Rect.Offset(AX, AY);
    ABox.FSvgClip.ToLocal := TGpMatrix.Translation(AX, AY) * ABox.FSvgClip.ToLocal;
    ABox.FSvgMatrix := ABox.FSvgMatrix * TGpMatrix.Translation(-AX, -AY);
  end;
  ABox.FContentRect := ABox.FContentRect.Offset(AX, AY);
  if IsFrameElement(ABox.Element) then
    ABox.FFrameRect := ABox.FFrameRect.Offset(AX, AY);
  for var I := 0 to High(ABox.FLineRects) do
    ABox.FLineRects[I] := ABox.FLineRects[I].Offset(AX, AY);
  for var I := 0 to High(ABox.FBoxFragments) do
    ABox.FBoxFragments[I].Rect := ABox.FBoxFragments[I].Rect.Offset(AX, AY);
  for var I := 0 to High(ABox.FTextFragments) do
    ABox.FTextFragments[I].Rect := ABox.FTextFragments[I].Rect.Offset(AX, AY);
  for var I := 0 to High(ABox.FColumnRules) do
    ABox.FColumnRules[I] := ABox.FColumnRules[I].Offset(AX, AY);
  for var I := 0 to High(ABox.FSvgPoints) do
  begin
    ABox.FSvgPoints[I].X := ABox.FSvgPoints[I].X + AX;
    ABox.FSvgPoints[I].Y := ABox.FSvgPoints[I].Y + AY;
  end;
  for var I := 0 to High(ABox.FSvgStrokePoints) do
    ABox.FSvgStrokePoints[I] := ABox.FSvgStrokePoints[I] + TGpPointF.Create(AX, AY);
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
  if (Code = 0) or ((Pos('(', V) > 0) and TGpStyle.TryResolveLengthPercentage(V, ABasis, N)) then
  begin
    AVal := N;
    Exit(True);
  end;
end;

function AnchorScopeOf(const ABox: TGpBox; const AName: string): TGpBox;
begin
  Result := ABox;
  while Result <> nil do
  begin
    for var Name in Result.Style.GetPropertyValue('anchor-scope').Split([' ', #9, #10, #13, ','],
      TStringSplitOptions.ExcludeEmpty) do
      if SameText(Name, 'all') or (Name = AName) then
        Exit;
    Result := Result.ParentBox;
  end;
end;

function FindAnchor(const ARoot, ATarget: TGpBox; const AName: string): TGpBox;
var
  BeforeTarget: Boolean;
  BeforeBox, AfterBox, Scope: TGpBox;

  function Matches(const ABox: TGpBox): Boolean;
  begin
    for var Name in ABox.Style.GetPropertyValue('anchor-name').Split([' ', #9, #10, #13, ','],
      TStringSplitOptions.ExcludeEmpty) do
      if Name.StartsWith('--') and ((AName = '') or (Name = AName)) and
        (AnchorScopeOf(ABox, Name) = AnchorScopeOf(ATarget, Name)) then
        Exit(True);
    Result := False;
  end;

  procedure Search(const ABox: TGpBox);
  begin
    if ABox = ATarget then
    begin
      BeforeTarget := False;
      Exit;
    end;
    if not ABox.FPositionReady then
      Exit;
    if Matches(ABox) then
      if BeforeTarget then
        BeforeBox := ABox
      else if (AfterBox = nil) and (ABox.ParentBox = ATarget.ParentBox) then
        AfterBox := ABox;
    for var I := 0 to ABox.ChildCount - 1 do
      Search(ABox.Child(I));
  end;

begin
  if AName = '' then
  begin
    // Keep the engine's default named-sibling/ancestor convention.
    var Parent := ATarget.ParentBox;
    if Parent <> nil then
      for var I := 0 to Parent.ChildCount - 1 do
      begin
        var Sibling := Parent.Child(I);
        if (Sibling <> ATarget) and Sibling.FPositionReady and Matches(Sibling) then
          Exit(Sibling);
      end;
    while Parent <> nil do
    begin
      if Parent.FPositionReady and Matches(Parent) then
        Exit(Parent);
      Parent := Parent.ParentBox;
    end;
    Exit(nil);
  end;
  Scope := AnchorScopeOf(ATarget, AName);
  if Scope = nil then
    Scope := ARoot;
  BeforeTarget := True;
  BeforeBox := nil;
  AfterBox := nil;
  Search(Scope);
  Result := BeforeBox;
  if Result = nil then
    Result := AfterBox;
end;

function StickyAxis(const AStyle: TGpComputedStyle; const AStartProp, AEndProp: string;
  const ARectStart, ARectSize, APortStart, APortSize, ALimitStart, ALimitEnd: Double): Double;
var
  StartInset, EndInset: Double;
begin
  var HasStart := InsetValuePx(AStyle.GetPropertyValue(AStartProp), APortSize, StartInset);
  var HasEnd := InsetValuePx(AStyle.GetPropertyValue(AEndProp), APortSize, EndInset);
  EndInset := Min(EndInset, APortSize - StartInset - ARectSize);
  Result := 0;
  if HasStart then
    Result := Max(0, Min(APortStart + StartInset - ARectStart, ALimitEnd - ARectStart - ARectSize));
  if HasEnd and (Result = 0) then
    Result := Min(0, Max(APortStart + APortSize - EndInset - ARectStart - ARectSize,
      ALimitStart - ARectStart));
end;

procedure LayoutPositioned(const ARoot: TGpBox; const AViewport: TGpLayoutRect;
  const AScrollX, AScrollY: Double; const AOverflowBody: TGpElement);

  function FlowParent(const ABox: TGpBox): TGpBox;
  begin
    Result := ABox.ParentBox;
    while (Result <> nil) and (Result.Kind in [gpBoxAnonymousBlock, gpBoxInline, gpBoxAnonymousInline]) do
      Result := Result.ParentBox;
  end;

  procedure PositionFlow(const ABox: TGpBox; AX, AY: Double);
  var
    Offset, Other: Double;
  begin
    MoveBoxGeometry(ABox, AX, AY);
    ABox.FPositionReady := True;
    if ABox.Kind in [gpBoxInlineText, gpBoxMarker] then
      Exit;
    var Position := StyleLowerOf(ABox.Style, 'position');
    var Parent := FlowParent(ABox);
    var Limits := AViewport;
    if Parent <> nil then
      Limits := Parent.FContentRect;
    var Shift := Default(TGpPointF);
    if Position = 'relative' then
    begin
      var HasLeft := InsetValuePx(ABox.Style.GetPropertyValue('left'), Limits.Width, Offset);
      var HasRight := InsetValuePx(ABox.Style.GetPropertyValue('right'), Limits.Width, Other);
      if HasRight and (not HasLeft or ((Parent <> nil) and (StyleLowerOf(Parent.Style, 'direction') = 'rtl'))) then
        Shift.X := -Other
      else
        Shift.X := Offset;
      if InsetValuePx(ABox.Style.GetPropertyValue('top'), Limits.Height, Offset) then
        Shift.Y := Offset
      else if InsetValuePx(ABox.Style.GetPropertyValue('bottom'), Limits.Height, Offset) then
        Shift.Y := -Offset;
    end
    else if Position = 'sticky' then
    begin
      ARoot.FScrollDependentPosition := True;
      var Port := AViewport;
      if not ABox.IsFixedToViewport then
        Port := Port.Offset(AScrollX, AScrollY);
      var Anc := ABox.ParentBox;
      while (Anc <> nil) and (Anc <> ARoot) do
      begin
        if (Anc.Element <> nil) and (Anc.Element <> AOverflowBody) and
          (ScrollsAxis(Anc.OverflowFor(gpScrollHorizontal)) or ScrollsAxis(Anc.OverflowFor(gpScrollVertical))) then
        begin
          Port := Anc.ScrollportRect;
          if Anc = Parent then
          begin
            Limits.Width := Anc.FScrollContentSize.X;
            Limits.Height := Anc.FScrollContentSize.Y;
          end;
          Break;
        end;
        if Anc.StartsViewportFixed then
          Break;
        Anc := Anc.ParentBox;
      end;
      var R := BorderBoxOf(ABox);
      Shift.X := StickyAxis(ABox.Style, 'left', 'right', R.Left, R.Width, Port.Left, Port.Width,
        Limits.Left + Max(0, PxVal(ABox.Style, 'margin-left', 0)),
        Limits.Right - Max(0, PxVal(ABox.Style, 'margin-right', 0)));
      Shift.Y := StickyAxis(ABox.Style, 'top', 'bottom', R.Top, R.Height, Port.Top, Port.Height,
        Limits.Top + Max(0, PxVal(ABox.Style, 'margin-top', 0)),
        Limits.Bottom - Max(0, PxVal(ABox.Style, 'margin-bottom', 0)));
      ABox.FStickyOffset := Shift;
    end;
    MoveBoxGeometry(ABox, Shift.X, Shift.Y);
    AX := AX + Shift.X;
    AY := AY + Shift.Y;
    for var I := 0 to ABox.ChildCount - 1 do
    begin
      var Child := ABox.Child(I);
      if IsAbsPosBox(Child) then
      begin
        if Child.FHasStaticPosition then
          Child.FStaticRect := Child.FStaticRect.Offset(AX, AY);
        if Child.FHasGridPositionArea then
          Child.FGridPositionArea := Child.FGridPositionArea.Offset(AX, AY);
      end
      else
        PositionFlow(Child, AX, AY);
    end;
  end;

  procedure PositionAbsolute(const B: TGpBox);
  var
    CB, StaticArea: TGpLayoutRect;
    LeftV, RightV, TopV, BottomV, W, H: Double;

    function InsetOrAnchor(const AProperty: string; const AHorizontal, AEnd: Boolean;
      const AFunction: string; out AValue: Double): Boolean;
    var
      Name, Keyword, Fallback: string;
      Fraction: Double;
    begin
      var Raw := B.Style.GetPropertyValue(AProperty);
      var Basis := CB.Height;
      if AHorizontal then
        Basis := CB.Width;
      if not ParseAnchorCall(Raw, AFunction, Name, Keyword, Fallback) then
        Exit(InsetValuePx(Raw, Basis, AValue));
      if Name = '' then
        Name := Trim(B.Style.GetPropertyValue('position-anchor'));
      if SameText(Name, 'none') then
        Exit(InsetValuePx(Fallback, Basis, AValue));
      if SameText(Name, 'auto') then
        Name := '';
      var Anchor := FindAnchor(ARoot, B, Name);
      if Anchor = nil then
        Exit(InsetValuePx(Fallback, Basis, AValue));
      var R := BorderBoxOf(Anchor);
      if Anchor.IsFixedToViewport <> B.IsFixedToViewport then
      begin
        ARoot.FScrollDependentPosition := True;
        if Anchor.IsFixedToViewport then
          R := R.Offset(AScrollX, AScrollY)
        else
          R := R.Offset(-AScrollX, -AScrollY);
      end;
      if AFunction = 'anchor-size' then
      begin
        if (Keyword = 'width') or (Keyword = 'inline') or (Keyword = 'self-inline') or
          ((Keyword = '') and AHorizontal) then
          AValue := R.Width
        else if (Keyword = 'height') or (Keyword = 'block') or (Keyword = 'self-block') or (Keyword = '') then
          AValue := R.Height
        else
          Exit(InsetValuePx(Fallback, Basis, AValue));
        Exit(True);
      end;
      var DirectionBox := B.PositionContainingBlock;
      if DirectionBox = nil then
        DirectionBox := ARoot;
      var Reverse := AHorizontal and (StyleLowerOf(DirectionBox.Style, 'direction') = 'rtl');
      var SelfReverse := AHorizontal and (StyleLowerOf(B.Style, 'direction') = 'rtl');
      if Keyword = 'center' then
        Fraction := 0.5
      else if Keyword = 'start' then
        Fraction := Ord(Reverse)
      else if Keyword = 'end' then
        Fraction := Ord(not Reverse)
      else if Keyword = 'self-start' then
        Fraction := Ord(SelfReverse)
      else if Keyword = 'self-end' then
        Fraction := Ord(not SelfReverse)
      else if Keyword = 'inside' then
        Fraction := Ord(AEnd)
      else if Keyword = 'outside' then
        Fraction := Ord(not AEnd)
      else if (AHorizontal and (Keyword = 'left')) or (not AHorizontal and (Keyword = 'top')) then
        Fraction := 0
      else if (AHorizontal and (Keyword = 'right')) or (not AHorizontal and (Keyword = 'bottom')) then
        Fraction := 1
      else if not Keyword.EndsWith('%') or not InsetValuePx(Keyword, 1, Fraction) then
        Exit(InsetValuePx(Fallback, Basis, AValue))
      else if Reverse then
        Fraction := 1 - Fraction;
      if AHorizontal then
        AValue := R.Left + R.Width * Fraction - CB.Left
      else
        AValue := R.Top + R.Height * Fraction - CB.Top;
      if AEnd then
        AValue := Basis - AValue;
      Exit(True);
    end;

    function AutoMarginOffset(const AStart, AEnd: Boolean; const AFree: Double;
      const AHorizontal, ARTL: Boolean): Double;
    begin
      Result := 0;
      if AStart then
      begin
        Result := AFree;
        if AEnd then
          if (AFree >= 0) or not AHorizontal then
            Result := AFree / 2
          else if not ARTL then
            Result := 0;
      end;
    end;

  begin
    var Parent := B.ParentBox;
    var Containing := B.PositionContainingBlock;
    B.FStartsViewportFixed := (B.Kind = gpBoxFixed) and (Containing = nil);
    CB := AViewport;
    if Containing <> nil then
      CB := PaddingBoxOf(Containing);
    if (Containing = Parent) and B.FHasGridPositionArea then
      CB := B.FGridPositionArea;
    StaticArea := CB;
    if Parent <> nil then
      StaticArea := Parent.FContentRect;
    if B.FHasStaticPosition then
      StaticArea := B.FStaticRect;
    if B.StartsViewportFixed then
    begin
      // A viewport-fixed static position is computed with scrolling at its initial offset.
      var Anc := Parent;
      while (Anc <> nil) and not Anc.IsFixedToViewport do
      begin
        var Scroll := Anc.ContentScroll;
        StaticArea := StaticArea.Offset(Scroll.X - Anc.FStickyOffset.X, Scroll.Y - Anc.FStickyOffset.Y);
        Anc := Anc.ParentBox;
      end;
    end
    else if (Containing = nil) and (Parent <> nil) and Parent.IsFixedToViewport then
      StaticArea := StaticArea.Offset(AScrollX, AScrollY);

    var RTL := (Containing <> nil) and (StyleLowerOf(Containing.Style, 'direction') = 'rtl');
    if Containing = nil then
      RTL := StyleLowerOf(ARoot.Style, 'direction') = 'rtl';
    var StaticRTL := (Parent <> nil) and (StyleLowerOf(Parent.Style, 'direction') = 'rtl');
    var HasLeft := InsetOrAnchor('left', True, False, 'anchor', LeftV);
    var HasRight := InsetOrAnchor('right', True, True, 'anchor', RightV);
    var HasTop := InsetOrAnchor('top', False, False, 'anchor', TopV);
    var HasBottom := InsetOrAnchor('bottom', False, True, 'anchor', BottomV);
    var WidthValue := StyleLowerOf(B.Style, 'width');
    var HeightValue := StyleLowerOf(B.Style, 'height');
    var CanStretch := not (IsReplacedElement(B.Element) or IsFrameElement(B.Element));
    var AutoW := not DeclaredSize(B, 'width') or WidthValue.StartsWith('anchor-size(');
    var AutoH := not DeclaredSize(B, 'height') or HeightValue.StartsWith('anchor-size(');
    var ForceW := WidthValue.StartsWith('anchor-size(') and InsetOrAnchor('width', True, False, 'anchor-size', W);
    var ForceH := HeightValue.StartsWith('anchor-size(') and InsetOrAnchor('height', False, False, 'anchor-size', H);
    var EdgesW := HEdges(B.Style);
    var EdgesH := VEdges(B.Style);
    var FlexChild := (Parent <> nil) and IsFlexContainer(Parent);
    var GridChild := (Parent <> nil) and IsGridContainer(Parent);
    if ForceW then
    begin
      if IsBorderBox(B.Style) then
        W := W - EdgesW + PxVal(B.Style, 'margin-left', 0) + PxVal(B.Style, 'margin-right', 0);
      W := Max(0, W);
    end
    else if CanStretch and AutoW then
    begin
      W := CB.Width - LeftV - RightV - EdgesW;
      if not HasLeft and not HasRight and not FlexChild and not GridChild then
        if StaticRTL then
          W := StaticArea.Right - CB.Left - EdgesW
        else
          W := CB.Right - StaticArea.Left - EdgesW;
      if not (HasLeft and HasRight) then
        W := ShrinkToFitWidth(B, W);
      W := Max(0, W);
      ForceW := True;
    end;
    if ForceH then
    begin
      if IsBorderBox(B.Style) then
        H := H - EdgesH + PxVal(B.Style, 'margin-top', 0) + PxVal(B.Style, 'margin-bottom', 0);
      H := Max(0, H);
    end
    else if CanStretch and AutoH and HasTop and HasBottom then
    begin
      H := Max(0, CB.Height - TopV - BottomV - EdgesH);
      ForceH := True;
    end;
    if not ForceW then
      W := 0;
    if not ForceH then
      H := 0;
    LayoutBoxInternal(B, CB.Width, CB.Left, CB.Top, W, H, ForceW, ForceH, False, CB.Height);
    var OuterW := B.FContentRect.Width + EdgesW;
    var OuterH := B.FContentRect.Height + EdgesH;
    var X := StaticArea.Left;
    var Y := StaticArea.Top;
    if StaticRTL then
      X := StaticArea.Right - OuterW;
    if FlexChild or GridChild then
    begin
      var AlignX := StyleLowerOf(B.Style, 'justify-self');
      var AlignY := StyleLowerOf(B.Style, 'align-self');
      if (AlignY = '') or (AlignY = 'auto') then
        AlignY := StyleLowerOf(Parent.Style, 'align-items');
      var FreeX := StaticArea.Width - OuterW;
      var FreeY := StaticArea.Height - OuterH;
      var ReverseX := StaticRTL;
      var ReverseY := False;
      if GridChild then
      begin
        if (AlignX = '') or (AlignX = 'auto') then
          AlignX := StyleLowerOf(Parent.Style, 'justify-items');
      end
      else
      begin
        var Direction := StyleLowerOf(Parent.Style, 'flex-direction');
        var MainAlign := StyleLowerOf(Parent.Style, 'justify-content');
        if Pos('column', Direction) = 1 then
        begin
          AlignX := AlignY;
          AlignY := MainAlign;
          ReverseY := Direction.EndsWith('reverse') and ((AlignY = 'flex-start') or
            (AlignY = 'flex-end') or (AlignY = 'normal') or (AlignY = ''));
        end
        else
        begin
          AlignX := MainAlign;
          if Direction.EndsWith('reverse') and ((AlignX = 'flex-start') or
            (AlignX = 'flex-end') or (AlignX = 'normal') or (AlignX = '')) then
            ReverseX := not ReverseX;
        end;
      end;
      var DX, DY, Unused: Double;
      DistributeSpace(AlignX, FreeX, 1, DX, Unused);
      DistributeSpace(AlignY, FreeY, 1, DY, Unused);
      if ReverseX and (AlignX <> 'left') and (AlignX <> 'right') then
        DX := FreeX - DX;
      if ReverseY then
        DY := FreeY - DY;
      X := StaticArea.Left + DX;
      Y := StaticArea.Top + DY;
    end;
    if HasLeft and HasRight then
    begin
      var MLAuto := StyleLowerOf(B.Style, 'margin-left') = 'auto';
      var MRAuto := StyleLowerOf(B.Style, 'margin-right') = 'auto';
      if RTL and not (MLAuto or MRAuto) then
        X := CB.Right - RightV - OuterW
      else
        X := CB.Left + LeftV + AutoMarginOffset(MLAuto, MRAuto, CB.Width - LeftV - RightV - OuterW, True, RTL);
    end
    else if HasLeft then
      X := CB.Left + LeftV
    else if HasRight then
      X := CB.Right - RightV - OuterW;
    if HasTop then
    begin
      Y := CB.Top + TopV;
      if HasBottom then
        Y := Y + AutoMarginOffset(StyleLowerOf(B.Style, 'margin-top') = 'auto',
          StyleLowerOf(B.Style, 'margin-bottom') = 'auto', CB.Height - TopV - BottomV - OuterH, False, False);
    end
    else if HasBottom then
      Y := CB.Bottom - BottomV - OuterH;
    PositionFlow(B, X - CB.Left, Y - CB.Top);
  end;

  procedure VisitAbsolute(const ABox: TGpBox);
  begin
    for var I := 0 to ABox.ChildCount - 1 do
    begin
      var Child := ABox.Child(I);
      if IsAbsPosBox(Child) then
        PositionAbsolute(Child);
      VisitAbsolute(Child);
    end;
  end;

begin
  if IsAbsPosBox(ARoot) then
    PositionAbsolute(ARoot)
  else
    PositionFlow(ARoot, 0, 0);
  VisitAbsolute(ARoot);
end;

class function TGpLayout.LayoutBlock(var ABox: TGpBox; const AContainingWidth, AX, AY,
  AViewportHeight, AViewportScrollX, AViewportScrollY: Double;
  const AViewportOverflowBody: TGpElement): TGpLayoutRect;

  procedure ResetPosition(const AItem: TGpBox);
  begin
    AItem.FHasStaticPosition := False;
    AItem.FHasGridPositionArea := False;
    AItem.FStartsViewportFixed := False;
    AItem.FPositionReady := False;
    AItem.FStickyOffset := Default(TGpPointF);
    for var I := 0 to AItem.ChildCount - 1 do
      ResetPosition(AItem.Child(I));
  end;

begin
  if ABox = nil then
    Exit(Default(TGpLayoutRect));
  ResetPosition(ABox);
  ABox.FScrollDependentPosition := False;
  Result := LayoutBoxInternal(ABox, AContainingWidth, AX, AY, 0, 0, False, False, True, AViewportHeight);
  var Height := AViewportHeight;
  if Height < 0 then
    Height := Result.Height;
  LayoutPositioned(ABox, TGpLayoutRect.Create(AX, AY, AContainingWidth, Height),
    AViewportScrollX, AViewportScrollY, AViewportOverflowBody);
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

function ItemEdges(const AIt: TGpBox; const AVertical: Boolean): Double;
begin
  if AIt.Kind = gpBoxAnonymousBlock then
    Exit(0);
  if AVertical then
    Result := VEdges(AIt.Style)
  else
    Result := HEdges(AIt.Style);
end;

function TextBaseline(const ABox: TGpBox; const ALast: Boolean; out APosition: Double): Boolean;
begin
  if ABox.TextFragmentCount > 0 then
  begin
    var Index := 0;
    if ALast then
      Index := ABox.TextFragmentCount - 1;
    APosition := ABox.TextFragment(Index).Rect.Top + FontSizeOf(ABox.Style) * 0.8;
    Exit(True);
  end;
  for var I := 0 to ABox.ChildCount - 1 do
  begin
    var Index := I;
    if ALast then
      Index := ABox.ChildCount - 1 - I;
    if not IsAbsPosBox(ABox.Child(Index)) and TextBaseline(ABox.Child(Index), ALast, APosition) then
      Exit(True);
  end;
  Result := False;
end;

function LayoutFlexChildren(const ABox: TGpBox; const AContentX, AContentY, AContentW, ADefiniteH: Double): Double;
var
  Items: TArray<TGpBox>;
  Basis, MainSizes, MainMin, MainMax, Grow, Shrink, OrderV: TArray<Double>;
  N, I, J: Integer;
  Dir, WrapVal, Justify, AlignItems: string;
  IsColumn, IsReverse, DoWrap: Boolean;
  GapMain, GapCross: Double;
  S: TGpComputedStyle;
  BasisTok: string;
  FreeMain, MainAvail: Double;
  LineStarts, LineEnds: TArray<Integer>;
  LineTotal, AccumH, LineH, StartOff, Between: Double;
  LI, Idx: Integer;
  CursorMain, CursorCross, OuterCross, OuterMain: Double;
  AlignVal: string;
  HasDeclCross: Boolean;
  TmpBox: TGpBox;
  TmpD: Double;
  MinWidth, MaxWidth: Double;
  CrossAvail: Double;
  LineCross, LineBaselines, ItemBaselines: TArray<Double>;

  function ItemAlign(const AItem: TGpBox): string;
  begin
    Result := BoxStyleLower(AItem, 'align-self');
    if (Result = '') or (Result = 'auto') then
      Result := AlignItems;
  end;

  procedure MeasureColumnItem(const AItem: TGpBox; const AHeight: Double);
  var
    Width: Double;
    ForceWidth: Boolean;
  begin
    ForceWidth := not DeclaredSize(AItem, 'width') and (AItem.Kind <> gpBoxReplaced);
    Width := 0;
    if ForceWidth then
      Width := ShrinkToFitWidth(AItem, AContentW - ItemEdges(AItem, False));
    LayoutBoxInternal(AItem, AContentW, AContentX, AContentY, Width, AHeight,
      ForceWidth, True, False, ADefiniteH);
  end;

  function ClampMain(const AIndex: Integer; const ASize: Double): Double;
  begin
    Result := Max(MainMin[AIndex], Min(ASize, MainMax[AIndex]));
  end;

  procedure ResolveLine(const AFirst, ALast: Integer);
  var
    Frozen: TArray<Boolean>;
    Available, Hypothetical, Remaining, Factor, FactorSum, Weight, TotalWeight,
      InitialFree, Tentative, Violations: Double;
    Growth, Changed: Boolean;
  begin
    if MainAvail < 0 then
    begin
      for var I := AFirst to ALast do
        MainSizes[I] := ClampMain(I, Basis[I]);
      Exit;
    end;
    Available := MainAvail - GapMain * (ALast - AFirst);
    Hypothetical := 0;
    for var I := AFirst to ALast do
    begin
      Available := Available - ItemEdges(Items[I], IsColumn);
      Hypothetical := Hypothetical + ClampMain(I, Basis[I]);
    end;
    Growth := Hypothetical < Available;
    SetLength(Frozen, ALast - AFirst + 1);
    for var I := AFirst to ALast do
    begin
      Factor := Shrink[I];
      if Growth then
        Factor := Grow[I];
      MainSizes[I] := ClampMain(I, Basis[I]);
      Frozen[I - AFirst] := (Factor = 0) or
        (Growth and (Basis[I] > MainSizes[I])) or (not Growth and (Basis[I] < MainSizes[I]));
    end;
    InitialFree := Available;
    for var I := AFirst to ALast do
      if Frozen[I - AFirst] then
        InitialFree := InitialFree - MainSizes[I]
      else
        InitialFree := InitialFree - Basis[I];
    repeat
      Remaining := Available;
      TotalWeight := 0;
      FactorSum := 0;
      for var I := AFirst to ALast do
        if Frozen[I - AFirst] then
          Remaining := Remaining - MainSizes[I]
        else
        begin
          Remaining := Remaining - Basis[I];
          if Growth then
          begin
            FactorSum := FactorSum + Grow[I];
            TotalWeight := TotalWeight + Grow[I];
          end
          else
          begin
            FactorSum := FactorSum + Shrink[I];
            TotalWeight := TotalWeight + Shrink[I] * Basis[I];
          end;
        end;
      if TotalWeight <= 0 then
        Break;
      if (FactorSum < 1) and (Abs(InitialFree * FactorSum) < Abs(Remaining)) then
        Remaining := InitialFree * FactorSum;
      Violations := 0;
      for var I := AFirst to ALast do
        if not Frozen[I - AFirst] then
        begin
          Weight := Shrink[I] * Basis[I];
          if Growth then
            Weight := Grow[I];
          Tentative := Basis[I] + Remaining * Weight / TotalWeight;
          MainSizes[I] := ClampMain(I, Tentative);
          Violations := Violations + MainSizes[I] - Tentative;
        end;
      Changed := False;
      if Abs(Violations) > 0.00001 then
        for var I := AFirst to ALast do
          if not Frozen[I - AFirst] then
          begin
            Weight := Shrink[I] * Basis[I];
            if Growth then
              Weight := Grow[I];
            Tentative := Basis[I] + Remaining * Weight / TotalWeight;
            if (MainSizes[I] - Tentative) * Violations > 0 then
            begin
              Frozen[I - AFirst] := True;
              Changed := True;
            end;
          end;
    until not Changed;
  end;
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
  if (AlignItems = '') or (AlignItems = 'normal') then
    AlignItems := 'stretch';
  GapMain := PxVal(ABox.Style, 'column-gap', 0);
  GapCross := PxVal(ABox.Style, 'row-gap', 0);
  if IsColumn then
  begin
    GapMain := PxVal(ABox.Style, 'row-gap', 0);
    GapCross := PxVal(ABox.Style, 'column-gap', 0);
  end;
  for I := 0 to N - 1 do
  begin
    if (ABox.Child(I).Kind = gpBoxNone) or IsAbsPosBox(ABox.Child(I)) then
      Continue;
    SetLength(Items, Length(Items) + 1);
    Items[High(Items)] := ABox.Child(I);
  end;
  N := Length(Items);
  if N = 0 then
    Exit(0);
  SetLength(Basis, N);
  SetLength(MainSizes, N);
  SetLength(MainMin, N);
  SetLength(MainMax, N);
  SetLength(Grow, N);
  SetLength(Shrink, N);
  SetLength(OrderV, N);
  MainAvail := AContentW;
  if IsColumn then
    MainAvail := ADefiniteH;
  for I := 0 to N - 1 do
  begin
    S := Items[I].Style;
    Grow[I] := Max(0, PxVal(S, 'flex-grow', 0));
    Shrink[I] := Max(0, PxVal(S, 'flex-shrink', 1));
    OrderV[I] := PxVal(S, 'order', 0);
    var BasisProperty := 'flex-basis';
    BasisTok := BoxStyleLower(Items[I], BasisProperty);
    if Items[I].Kind = gpBoxAnonymousBlock then
    begin
      BasisTok := 'content';
      Grow[I] := 0;
      Shrink[I] := 1;
      OrderV[I] := 0;
    end;
    if (BasisTok = '') or (BasisTok = 'auto') then
    begin
      if IsColumn then
        BasisProperty := 'height'
      else
        BasisProperty := 'width';
      BasisTok := BoxStyleLower(Items[I], BasisProperty);
    end;
    if (MainAvail < 0) and (Pos('%', BasisTok) > 0) then
      BasisTok := 'content';
    var DeclaredBasis := (BasisTok <> '') and (BasisTok <> 'auto') and (BasisTok <> 'content') and
      (Pos('content', BasisTok) = 0);
    if DeclaredBasis then
      Basis[I] := WidthPx(S, BasisProperty, Max(0, MainAvail), 0)
    else if IsColumn then
    begin
      var MeasureWidth := AContentW;
      if DoWrap or (ItemAlign(Items[I]) <> 'stretch') then
        MeasureWidth := ShrinkToFitWidth(Items[I], AContentW - ItemEdges(Items[I], False)) +
          ItemEdges(Items[I], False);
      LayoutBoxInternal(Items[I], MeasureWidth, AContentX, AContentY, 0, 0,
        False, False, True, ADefiniteH, True);
      Basis[I] := Items[I].FContentRect.Height;
    end
    else
    begin
      IntrinsicWidths(Items[I], MinWidth, MaxWidth, True);
      Basis[I] := MaxWidth;
      if BasisTok = 'min-content' then
        Basis[I] := MinWidth
      else if BasisTok = 'fit-content' then
        Basis[I] := Max(MinWidth, Min(MaxWidth, AContentW - ItemEdges(Items[I], False)));
    end;
    if DeclaredBasis and IsBorderBox(S) then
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
    MainMin[I] := 0;
    MainMax[I] := MaxDouble;
    if Items[I].Kind <> gpBoxAnonymousBlock then
    begin
      if IsColumn then
        ContentHeightLimits(S, MainAvail, HeightBorderPadding(S), MainMin[I], MainMax[I])
      else
      begin
        MainMin[I] := WidthPx(S, 'min-width', MainAvail, 0);
        MainMax[I] := WidthPx(S, 'max-width', MainAvail, MaxDouble);
      end;
    end;
    if not IsColumn and ((Items[I].Kind = gpBoxAnonymousBlock) or (BoxStyleLower(Items[I], 'min-width') = 'auto')) and
      not ClipsAxis(Items[I].OverflowFor(gpScrollHorizontal)) then
    begin
      IntrinsicWidths(Items[I], MinWidth, MaxWidth, True);
      MainMin[I] := Min(MinWidth, MainMax[I]);
      if DeclaredSize(Items[I], 'width') then
        MainMin[I] := Min(MainMin[I], WidthPx(S, 'width', AContentW, MainMin[I]));
    end;
  end;
  // order: stable bubble sort by `order`
  for I := 1 to N - 1 do
    for J := N - 1 downto I do
      if OrderV[J - 1] > OrderV[J] then
      begin
        TmpBox := Items[J - 1]; Items[J - 1] := Items[J]; Items[J] := TmpBox;
        TmpD := Basis[J - 1]; Basis[J - 1] := Basis[J]; Basis[J] := TmpD;
        TmpD := MainMin[J - 1]; MainMin[J - 1] := MainMin[J]; MainMin[J] := TmpD;
        TmpD := MainMax[J - 1]; MainMax[J - 1] := MainMax[J]; MainMax[J] := TmpD;
        TmpD := Grow[J - 1]; Grow[J - 1] := Grow[J]; Grow[J] := TmpD;
        TmpD := Shrink[J - 1]; Shrink[J - 1] := Shrink[J]; Shrink[J] := TmpD;
        TmpD := OrderV[J - 1]; OrderV[J - 1] := OrderV[J]; OrderV[J] := TmpD;
      end;
  LineStarts := nil;
  LineEnds := nil;
  if DoWrap and (MainAvail >= 0) then
  begin
    var StartIdx := 0;
    var Acc := 0.0;
    for I := 0 to N - 1 do
    begin
      var OuterI := ClampMain(I, Basis[I]) + ItemEdges(Items[I], IsColumn);
      if (I > StartIdx) and (Acc + GapMain + OuterI > MainAvail) then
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

  SetLength(LineCross, Length(LineStarts));
  SetLength(LineBaselines, Length(LineStarts));
  SetLength(ItemBaselines, N);
  CrossAvail := ADefiniteH;
  if IsColumn then
    CrossAvail := AContentW;
  AccumH := GapCross * High(LineStarts);
  for LI := 0 to High(LineStarts) do
  begin
    ResolveLine(LineStarts[LI], LineEnds[LI]);
    var BaselineDescent := 0.0;
    for Idx := LineStarts[LI] to LineEnds[LI] do
    begin
      if IsColumn then
      begin
        MeasureColumnItem(Items[Idx], MainSizes[Idx]);
        OuterCross := Items[Idx].FContentRect.Width + ItemEdges(Items[Idx], False);
      end
      else
      begin
        LayoutBoxInternal(Items[Idx], AContentW, AContentX, AContentY, MainSizes[Idx], 0,
          True, False, False, ADefiniteH);
        OuterCross := Items[Idx].FContentRect.Height + ItemEdges(Items[Idx], True);
        AlignVal := ItemAlign(Items[Idx]);
        if Pos('baseline', AlignVal) > 0 then
        begin
          var Baseline: Double;
          if TextBaseline(Items[Idx], AlignVal = 'last baseline', Baseline) then
            ItemBaselines[Idx] := Baseline - AContentY
          else
            ItemBaselines[Idx] := OuterCross - PxVal(Items[Idx].Style, 'margin-bottom', 0);
          LineBaselines[LI] := Max(LineBaselines[LI], ItemBaselines[Idx]);
          BaselineDescent := Max(BaselineDescent, OuterCross - ItemBaselines[Idx]);
        end;
      end;
      LineCross[LI] := Max(LineCross[LI], OuterCross);
    end;
    LineCross[LI] := Max(LineCross[LI], LineBaselines[LI] + BaselineDescent);
    if not DoWrap and (CrossAvail >= 0) then
      LineCross[LI] := CrossAvail;
    AccumH := AccumH + LineCross[LI];
  end;

  var CrossOffset: Double := 0;
  var CrossBetween: Double := 0;
  if DoWrap and (CrossAvail >= 0) then
  begin
    var CrossAlign := BoxStyleLower(ABox, 'align-content');
    if (CrossAlign = '') or (CrossAlign = 'normal') or (CrossAlign = 'stretch') then
    begin
      var Extra := Max(0, CrossAvail - AccumH) / Length(LineCross);
      for LI := 0 to High(LineCross) do
        LineCross[LI] := LineCross[LI] + Extra;
    end
    else
      DistributeSpace(CrossAlign, CrossAvail - AccumH, Length(LineCross), CrossOffset, CrossBetween);
  end;
  CursorCross := CrossOffset;
  Result := AccumH;
  if IsColumn then
    Result := 0;
  for LI := 0 to High(LineStarts) do
  begin
    LineTotal := GapMain * (LineEnds[LI] - LineStarts[LI]);
    for Idx := LineStarts[LI] to LineEnds[LI] do
      LineTotal := LineTotal + MainSizes[Idx] + ItemEdges(Items[Idx], IsColumn);
    FreeMain := 0;
    if MainAvail >= 0 then
      FreeMain := MainAvail - LineTotal;
    DistributeSpace(Justify, FreeMain, LineEnds[LI] - LineStarts[LI] + 1, StartOff, Between);
    if IsReverse and ((Justify = 'start') or (Justify = 'end') or (Justify = 'right')) then
      StartOff := FreeMain - StartOff;
    CursorMain := StartOff;
    LineH := LineCross[LI];
    var CrossStart := CursorCross;
    if WrapVal = 'wrap-reverse' then
      CrossStart := Max(AccumH, CrossAvail) - CursorCross - LineH;
    for Idx := LineStarts[LI] to LineEnds[LI] do
    begin
      var Item := Items[Idx];
      AlignVal := ItemAlign(Item);
      OuterMain := MainSizes[Idx] + ItemEdges(Item, IsColumn);
      var MainStart := CursorMain;
      if IsReverse then
      begin
        var ReverseSize := MainAvail;
        if ReverseSize < 0 then
          ReverseSize := LineTotal;
        MainStart := ReverseSize - CursorMain - OuterMain;
      end;
      var CrossSize: Double := 0;
      var CrossPos: Double := 0;
      var ForceCross := False;
      if IsColumn then
      begin
        HasDeclCross := DeclaredSize(Item, 'width');
        OuterCross := Item.FContentRect.Width + ItemEdges(Item, False);
      end
      else
      begin
        HasDeclCross := DeclaredSize(Item, 'height');
        OuterCross := Item.FContentRect.Height + ItemEdges(Item, True);
      end;
      if (AlignVal = 'stretch') and not HasDeclCross and (Item.Kind <> gpBoxReplaced) then
      begin
        CrossSize := Max(0, LineH - ItemEdges(Item, not IsColumn));
        ForceCross := True;
      end
      else if not IsColumn and (Pos('baseline', AlignVal) > 0) then
        CrossPos := LineBaselines[LI] - ItemBaselines[Idx]
      else
      begin
        DistributeSpace(AlignVal, LineH - OuterCross, 1, CrossPos, TmpD);
        if (WrapVal = 'wrap-reverse') and (AlignVal <> 'center') and
          (AlignVal <> 'start') and (AlignVal <> 'end') then
          CrossPos := LineH - OuterCross - CrossPos;
      end;
      if IsColumn then
      begin
        if not HasDeclCross and not ForceCross and (Item.Kind <> gpBoxReplaced) then
        begin
          CrossSize := ShrinkToFitWidth(Item, LineH - ItemEdges(Item, False));
          ForceCross := True;
        end;
        LayoutBoxInternal(Item, AContentW, AContentX + CrossStart + CrossPos, AContentY + MainStart,
          CrossSize, MainSizes[Idx], ForceCross, True, False, ADefiniteH);
      end
      else
        LayoutBoxInternal(Item, AContentW, AContentX + MainStart, AContentY + CrossStart + CrossPos,
          MainSizes[Idx], CrossSize, True, ForceCross, False, ADefiniteH);
      CursorMain := CursorMain + OuterMain + GapMain + Between;
    end;
    if IsColumn then
      Result := Max(Result, LineTotal);
    CursorCross := CursorCross + LineH + GapCross + CrossBetween;
  end;
end;

function LayoutGridChildren(const ABox: TGpBox; const AContentX, AContentY, AContentW, ADefiniteH: Double;
  const AIntrinsicWidth: PDouble; const AMinContent: Boolean): Double;
var
  Items: TArray<TGpBox>;
  N, I, K: Integer;
  ColSizes, RowSizes, ColFr, RowFr: TArray<Double>;
  ColKnown, RowKnown, ColStretch, RowStretch: TArray<Boolean>;
  ItemCol, ItemRow, ItemColSpan, ItemRowSpan: TArray<Integer>;
  Grid: TArray<TArray<Boolean>>;
  GapX, GapY: Double;
  CursorR, CursorC: Integer;
  RowCount, ColCount, OffsetR, OffsetC: Integer;
  CellW, CellH, CellX, CellY: Double;
  R: TGpLayoutRect;
  JustifyItems, AlignItems: string;
  Areas: TArray<TArray<string>>;
  AreaCols: Integer;
  ExplicitCol, ExplicitRow: TArray<Boolean>;

  procedure ParseTrackList(const AValue: string; const Avail: Double;
    out ASizes, AFr: TArray<Double>; out AKnown, AStretch: TArray<Boolean>);
  var
    Toks, Expanded: TArray<string>;
    TI, RI: Integer;
    Tok, LowerTok, InnerStr: string;
    CommaP, OpenP, CloseP: Integer;
    CountStr, RestStr: string;
    CountN, Code: Integer;
    SubToks: TArray<string>;
    Num: Double;
    Part: string;
  begin
    ASizes := nil;
    AFr := nil;
    AKnown := nil;
    AStretch := nil;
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
    var TrackCount := 0;
    var InNames := False;
    for var Token in Expanded do
    begin
      if Token[1] = '[' then
        InNames := True;
      if not InNames then
      begin
        Expanded[TrackCount] := Token;
        Inc(TrackCount);
      end;
      if Token[Length(Token)] = ']' then
        InNames := False;
    end;
    SetLength(Expanded, TrackCount);
    SetLength(AFr, Length(Expanded));
    SetLength(ASizes, Length(Expanded));
    SetLength(AKnown, Length(Expanded));
    SetLength(AStretch, Length(Expanded));
    for TI := 0 to High(Expanded) do
    begin
      Tok := Expanded[TI];
      LowerTok := AsciiLower(Trim(Tok));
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
      if (LowerTok = 'none') or (LowerTok = '') then
        ASizes[TI] := 0
      else if (Length(LowerTok) >= 2) and (Copy(LowerTok, Length(LowerTok) - 1, 2) = 'fr') then
      begin
        Part := Trim(Copy(LowerTok, 1, Length(LowerTok) - 2));
        Val(Part, Num, Code);
        if Code <> 0 then
          Num := 1;
        AFr[TI] := Max(0.0, Num);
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
      begin
        AKnown[TI] := False;
        AStretch[TI] := LowerTok = 'auto';
      end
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
    end;
  end;

  procedure ParseAreas;
  var
    P, First: Integer;
    Quote: Char;
    Value: string;
    Row: TArray<string>;
  begin
    Value := ABox.Style.GetPropertyValue('grid-template-areas');
    P := 1;
    while P <= Length(Value) do
    begin
      if Value[P] <= ' ' then
      begin
        Inc(P);
        Continue;
      end;
      Quote := Value[P];
      if not CharInSet(Quote, ['"', '''']) then
        Break;
      Inc(P);
      First := P;
      while (P <= Length(Value)) and (Value[P] <> Quote) do
        Inc(P);
      if P > Length(Value) then
        Break;
      Row := SplitSpaceTopLevel(Copy(Value, First, P - First));
      if (Length(Row) = 0) or ((AreaCols > 0) and (Length(Row) <> AreaCols)) then
        Break;
      AreaCols := Length(Row);
      SetLength(Areas, Length(Areas) + 1);
      Areas[High(Areas)] := Row;
      Inc(P);
    end;
    if P <= Length(Value) then
    begin
      Areas := nil;
      AreaCols := 0;
      Exit;
    end;
    var Bounds := TDictionary<string, TGpLayoutRect>.Create;
    try
      for var Y := 0 to High(Areas) do
        for var X := 0 to AreaCols - 1 do
        begin
          var Name := Areas[Y][X];
          if Name[1] = '.' then
            Continue;
          var R: TGpLayoutRect;
          if Bounds.TryGetValue(Name, R) then
          begin
            var Left := Min(R.Left, X);
            R := TGpLayoutRect.Create(Left, R.Top, Max(R.Right, X + 1) - Left, Y + 1 - R.Top);
          end
          else
            R := TGpLayoutRect.Create(X, Y, 1, 1);
          Bounds.AddOrSetValue(Name, R);
        end;
      for var Entry in Bounds do
        for var Y := Trunc(Entry.Value.Top) to Trunc(Entry.Value.Bottom) - 1 do
          for var X := Trunc(Entry.Value.Left) to Trunc(Entry.Value.Right) - 1 do
            if Areas[Y][X] <> Entry.Key then
            begin
              Areas := nil;
              AreaCols := 0;
              Exit;
            end;
    finally
      Bounds.Free;
    end;
  end;

  function AreaLine(const AName: string; const AColumns, AEnd: Boolean; out ALine: Integer): Boolean;
  begin
    Result := False;
    ALine := MaxInt;
    if AEnd then
      ALine := 0;
    for var Y := 0 to High(Areas) do
      for var X := 0 to AreaCols - 1 do
        if (Areas[Y][X] = AName) and (AName[1] <> '.') then
        begin
          Result := True;
          var Line := Y;
          if AColumns then
            Line := X;
          if AEnd then
            ALine := Max(ALine, Line + 1)
          else
            ALine := Min(ALine, Line);
        end;
  end;

  function ParseGridPart(const AValue, AAxis: string; const AIsEnd: Boolean;
    const AExplicitCount: Integer; out ALine, APartSpan: Integer): Boolean;
  var
    N: Integer;
  begin
    Result := False;
    ALine := 0;
    APartSpan := 1;
    var Token := Trim(AValue);
    if (Token = '') or SameText(Token, 'auto') then
      Exit;
    if Pos('span ', AsciiLower(Token)) = 1 then
    begin
      if TryStrToInt(Trim(Copy(Token, 6, MaxInt)), N) then
        APartSpan := EnsureRange(N, 1, 1024);
    end
    else if TryStrToInt(Token, N) and (N <> 0) then
    begin
      N := EnsureRange(N, -1024, 1024);
      if N < 0 then
        ALine := AExplicitCount + 1 + N
      else
        ALine := N - 1;
      Result := True;
    end
    else
    begin
      Result := AreaLine(Token, AAxis = 'grid-column', AIsEnd, ALine);
      if not Result and Token.EndsWith('-start') then
        Result := AreaLine(Copy(Token, 1, Length(Token) - 6), AAxis = 'grid-column', False, ALine)
      else if not Result and Token.EndsWith('-end') then
        Result := AreaLine(Copy(Token, 1, Length(Token) - 4), AAxis = 'grid-column', True, ALine);
    end;
  end;

  procedure ParseGridLine(const AStyle: TGpComputedStyle; const AAxis: string;
    const AExplicitCount: Integer; out AStart, ASpan: Integer; out AExplicit: Boolean);
  var
    StartLine, EndLine, StartSpan, EndSpan: Integer;
    StartHas, EndHas: Boolean;
  begin
    StartHas := ParseGridPart(AStyle.GetPropertyValue(AAxis + '-start'), AAxis, False, AExplicitCount,
      StartLine, StartSpan);
    EndHas := ParseGridPart(AStyle.GetPropertyValue(AAxis + '-end'), AAxis, True, AExplicitCount,
      EndLine, EndSpan);
    AExplicit := StartHas or EndHas;
    AStart := 0;
    ASpan := Max(StartSpan, EndSpan);
    if StartHas and EndHas then
    begin
      AStart := Min(StartLine, EndLine);
      ASpan := Max(1, Abs(EndLine - StartLine));
    end
    else if StartHas then
      AStart := StartLine
    else if EndHas then
      AStart := EndLine - ASpan;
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
    if Length(Grid) < AR + ARSpan then
      SetLength(Grid, AR + ARSpan);
    for DI := AR to AR + ARSpan - 1 do
    begin
      if Length(Grid[DI]) < AC + ACSpan then
        SetLength(Grid[DI], AC + ACSpan);
      for DJ := AC to AC + ACSpan - 1 do
        Grid[DI][DJ] := True;
    end;
  end;

  procedure SwapAxes;
  begin
    var Positions := ItemCol;
    ItemCol := ItemRow;
    ItemRow := Positions;
    var Spans := ItemColSpan;
    ItemColSpan := ItemRowSpan;
    ItemRowSpan := Spans;
    var Explicit := ExplicitCol;
    ExplicitCol := ExplicitRow;
    ExplicitRow := Explicit;
    var Count := ColCount;
    ColCount := RowCount;
    RowCount := Count;
  end;

  procedure ExtendTracks(const ACount, ABefore: Integer; const AImplicit: string;
    const AAvailable: Double; var ASizes, AFr: TArray<Double>; var AKnown, AStretch: TArray<Boolean>);
  var
    Sizes, Fr: TArray<Double>;
    Known, Stretch: TArray<Boolean>;
  begin
    ParseTrackList(AImplicit, AAvailable, Sizes, Fr, Known, Stretch);
    if Length(Sizes) = 0 then
      ParseTrackList('auto', AAvailable, Sizes, Fr, Known, Stretch);
    var ExplicitCount := Length(ASizes);
    SetLength(ASizes, ACount);
    SetLength(AFr, ACount);
    SetLength(AKnown, ACount);
    SetLength(AStretch, ACount);
    for var T := ExplicitCount - 1 downto 0 do
    begin
      ASizes[T + ABefore] := ASizes[T];
      AFr[T + ABefore] := AFr[T];
      AKnown[T + ABefore] := AKnown[T];
      AStretch[T + ABefore] := AStretch[T];
    end;
    for var T := 0 to ACount - 1 do
      if (T < ABefore) or (T >= ABefore + ExplicitCount) then
      begin
        var Index := T - ABefore;
        if Index >= 0 then
          Index := Index - ExplicitCount;
        Index := (Index mod Length(Sizes) + Length(Sizes)) mod Length(Sizes);
        ASizes[T] := Sizes[Index];
        AFr[T] := Fr[Index];
        AKnown[T] := Known[Index];
        AStretch[T] := Stretch[Index];
      end;
  end;

  function TrackExtent(const ASizes: TArray<Double>; const AStart, ASpan: Integer;
    const AGap: Double): Double;
  begin
    Result := AGap * Max(0, ASpan - 1);
    for var T := AStart to AStart + ASpan - 1 do
      Result := Result + ASizes[T];
  end;

  procedure AbsoluteGridAxis(const AItem: TGpBox; const AAxis: string; const ASizes: TArray<Double>;
    const AExplicitCount, AImplicitBefore: Integer; const AOrigin, AGap, APaddingStart, APaddingEnd: Double;
    out AStart, AEnd: Double);
  var
    StartLine, EndLine, StartSpan, EndSpan: Integer;
  begin
    var StartValue := Trim(AItem.Style.GetPropertyValue(AAxis + '-start'));
    var EndValue := Trim(AItem.Style.GetPropertyValue(AAxis + '-end'));
    var StartHas := ParseGridPart(StartValue, AAxis, False, AExplicitCount, StartLine, StartSpan);
    var EndHas := ParseGridPart(EndValue, AAxis, True, AExplicitCount, EndLine, EndSpan);
    if StartHas and not EndHas and EndValue.StartsWith('span ', True) then
    begin
      EndLine := StartLine + EndSpan;
      EndHas := True;
    end
    else if EndHas and not StartHas and StartValue.StartsWith('span ', True) then
    begin
      StartLine := EndLine - StartSpan;
      StartHas := True;
    end;
    if StartHas and EndHas then
    begin
      var First := Min(StartLine, EndLine);
      EndLine := Max(StartLine, EndLine);
      StartLine := First;
      EndHas := EndLine <> StartLine;
    end;
    Inc(StartLine, AImplicitBefore);
    Inc(EndLine, AImplicitBefore);
    AStart := APaddingStart;
    AEnd := APaddingEnd;
    if StartHas and (StartLine >= 0) and (StartLine <= Length(ASizes)) then
    begin
      AStart := AOrigin + TrackExtent(ASizes, 0, StartLine, AGap);
      if (StartLine > 0) and (StartLine < Length(ASizes)) then
        AStart := AStart + AGap;
    end;
    if EndHas and (EndLine >= 0) and (EndLine <= Length(ASizes)) then
      AEnd := AOrigin + TrackExtent(ASizes, 0, EndLine, AGap);
  end;

  procedure GrowTracks(const AStart, ASpan: Integer; const AOuter, AGap: Double;
    var ASizes: TArray<Double>; const AKnown: TArray<Boolean>);
  begin
    var Deficit := AOuter - TrackExtent(ASizes, AStart, ASpan, AGap);
    if Deficit <= 0 then
      Exit;
    var GrowCount := 0;
    for var T := AStart to AStart + ASpan - 1 do
      if not AKnown[T] then
        Inc(GrowCount);
    if GrowCount > 0 then
      for var T := AStart to AStart + ASpan - 1 do
        if not AKnown[T] then
          ASizes[T] := ASizes[T] + Deficit / GrowCount;
  end;

  procedure AlignTracks(const AAlignment: string; const AAvailable: Double;
    const AFr: TArray<Double>; const AStretch: TArray<Boolean>; var ASizes: TArray<Double>;
    var AGap: Double; out AOffset: Double);
  var
    Frozen: TArray<Boolean>;
    Remaining, Weight, Fraction, BetweenTracks: Double;
    StretchCount: Integer;
  begin
    AOffset := 0;
    if AAvailable < 0 then
    begin
      Fraction := 0;
      for var T := 0 to High(ASizes) do
        if AFr[T] > 0 then
          Fraction := Max(Fraction, ASizes[T] / Max(1.0, AFr[T]));
      for var T := 0 to High(ASizes) do
        if AFr[T] > 0 then
          ASizes[T] := Max(ASizes[T], Fraction * AFr[T]);
      Exit;
    end;
    Remaining := AAvailable - AGap * Max(0, High(ASizes));
    Weight := 0;
    StretchCount := 0;
    SetLength(Frozen, Length(ASizes));
    for var T := 0 to High(ASizes) do
    begin
      Frozen[T] := AFr[T] <= 0;
      if Frozen[T] then
        Remaining := Remaining - ASizes[T]
      else
        Weight := Weight + AFr[T];
      if AStretch[T] then
        Inc(StretchCount);
    end;
    // Freeze flexible tracks whose intrinsic minimum exceeds their share.
    var Changed: Boolean;
    repeat
      Changed := False;
      Fraction := Max(0, Remaining) / Max(1.0, Weight);
      for var T := 0 to High(ASizes) do
        if not Frozen[T] and (ASizes[T] > Fraction * AFr[T]) then
        begin
          Frozen[T] := True;
          Weight := Weight - AFr[T];
          Remaining := Remaining - ASizes[T];
          Changed := True;
        end;
    until not Changed;
    for var T := 0 to High(ASizes) do
      if not Frozen[T] then
        ASizes[T] := Fraction * AFr[T];
    Remaining := AAvailable - TrackExtent(ASizes, 0, Length(ASizes), AGap);
    if (StretchCount > 0) and (Remaining > 0) and
      ((AAlignment = '') or (AAlignment = 'normal') or (AAlignment = 'stretch')) then
    begin
      for var T := 0 to High(ASizes) do
        if AStretch[T] then
          ASizes[T] := ASizes[T] + Remaining / StretchCount;
    end
    else
    begin
      DistributeSpace(AAlignment, Remaining, Length(ASizes), AOffset, BetweenTracks);
      AGap := AGap + BetweenTracks;
    end;
  end;

  procedure GrowTowardPreferred(const APreferred: TArray<Double>);
  begin
    var Free := Max(0, AContentW - TrackExtent(ColSizes, 0, ColCount, GapX));
    while Free > 0.00001 do
    begin
      var GrowCount := 0;
      for var C := 0 to High(ColSizes) do
        if APreferred[C] - ColSizes[C] > 0.00001 then
          Inc(GrowCount);
      if GrowCount = 0 then
        Break;
      var Share := Free / GrowCount;
      for var C := 0 to High(ColSizes) do
        if APreferred[C] - ColSizes[C] > 0.00001 then
        begin
          var Growth := Min(Share, APreferred[C] - ColSizes[C]);
          ColSizes[C] := ColSizes[C] + Growth;
          Free := Free - Growth;
        end;
    end;
  end;

  function GridOrder(const AItem: TGpBox): Double;
  begin
    if AItem.Kind = gpBoxAnonymousBlock then
      Exit(0);
    Result := PxVal(AItem.Style, 'order', 0);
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
  GapX := PxVal(ABox.Style, 'column-gap', 0);
  GapY := PxVal(ABox.Style, 'row-gap', 0);
  for I := 1 to N - 1 do
  begin
    var Item := Items[I];
    var Order := GridOrder(Item);
    var Index := I;
    while (Index > 0) and (Order < GridOrder(Items[Index - 1])) do
    begin
      Items[Index] := Items[Index - 1];
      Dec(Index);
    end;
    Items[Index] := Item;
  end;
  ParseTrackList(ABox.Style.GetPropertyValue('grid-template-columns'), AContentW, ColSizes, ColFr, ColKnown, ColStretch);
  ParseTrackList(ABox.Style.GetPropertyValue('grid-template-rows'), ADefiniteH, RowSizes, RowFr, RowKnown, RowStretch);
  AreaCols := 0;
  ParseAreas;
  ColCount := Max(Length(ColSizes), AreaCols);
  RowCount := Max(Length(RowSizes), Length(Areas));
  var ExplicitCols := ColCount;
  var ExplicitRows := RowCount;
  JustifyItems := BoxStyleLower(ABox, 'justify-items');
  AlignItems := BoxStyleLower(ABox, 'align-items');
  SetLength(ItemCol, N);
  SetLength(ItemRow, N);
  SetLength(ItemColSpan, N);
  SetLength(ItemRowSpan, N);
  SetLength(ExplicitCol, N);
  SetLength(ExplicitRow, N);
  OffsetC := 0;
  OffsetR := 0;
  for I := 0 to N - 1 do
  begin
    var Item := Items[I];
    if Item.Kind = gpBoxAnonymousBlock then
    begin
      ItemColSpan[I] := 1;
      ItemRowSpan[I] := 1;
      Continue;
    end;
    ParseGridLine(Item.Style, 'grid-column', ExplicitCols, ItemCol[I], ItemColSpan[I], ExplicitCol[I]);
    ParseGridLine(Item.Style, 'grid-row', ExplicitRows, ItemRow[I], ItemRowSpan[I], ExplicitRow[I]);
    OffsetC := Max(OffsetC, -ItemCol[I]);
    OffsetR := Max(OffsetR, -ItemRow[I]);
  end;
  ColCount := ColCount + OffsetC;
  RowCount := RowCount + OffsetR;
  for I := 0 to N - 1 do
  begin
    if ExplicitCol[I] then
      Inc(ItemCol[I], OffsetC);
    if ExplicitRow[I] then
      Inc(ItemRow[I], OffsetR);
  end;
  var Flow := BoxStyleLower(ABox, 'grid-auto-flow');
  var ByColumn := Pos('column', Flow) > 0;
  var Dense := Pos('dense', Flow) > 0;
  if ByColumn then
    SwapAxes;

  for I := 0 to N - 1 do
    if ExplicitCol[I] and ExplicitRow[I] then
      Occupy(ItemRow[I], ItemCol[I], ItemRowSpan[I], ItemColSpan[I]);
  // Items locked to a major-axis track are placed before the auto cursor runs.
  for I := 0 to N - 1 do
    if ExplicitRow[I] and not ExplicitCol[I] then
    begin
      var Column := 0;
      if not Dense then
        for var Earlier := 0 to I - 1 do
          if ExplicitRow[Earlier] and not ExplicitCol[Earlier] and (ItemRow[Earlier] = ItemRow[I]) then
            Column := Max(Column, ItemCol[Earlier] + ItemColSpan[Earlier]);
      while not CellsFree(ItemRow[I], Column, ItemRowSpan[I], ItemColSpan[I]) do
        Inc(Column);
      ItemCol[I] := Column;
      Occupy(ItemRow[I], ItemCol[I], ItemRowSpan[I], ItemColSpan[I]);
    end;
  for I := 0 to N - 1 do
    ColCount := Max(ColCount, ItemCol[I] + ItemColSpan[I]);
  CursorR := 0;
  CursorC := 0;
  for I := 0 to N - 1 do
  begin
    if ExplicitRow[I] then
      Continue;
    if Dense then
    begin
      CursorR := 0;
      CursorC := 0;
    end;
    if ExplicitCol[I] then
    begin
      if ItemCol[I] < CursorC then
        Inc(CursorR);
      CursorC := ItemCol[I];
      while not CellsFree(CursorR, CursorC, ItemRowSpan[I], ItemColSpan[I]) do
        Inc(CursorR);
      ItemRow[I] := CursorR;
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
      CursorC := ItemCol[I];
    end;
    Occupy(ItemRow[I], ItemCol[I], ItemRowSpan[I], ItemColSpan[I]);
  end;
  for I := 0 to N - 1 do
    RowCount := Max(RowCount, ItemRow[I] + ItemRowSpan[I]);
  if ByColumn then
    SwapAxes;
  ExtendTracks(ExplicitCols, 0, 'auto', AContentW, ColSizes, ColFr, ColKnown, ColStretch);
  ExtendTracks(ExplicitRows, 0, 'auto', ADefiniteH, RowSizes, RowFr, RowKnown, RowStretch);
  ExtendTracks(ColCount, OffsetC, ABox.Style.GetPropertyValue('grid-auto-columns'), AContentW,
    ColSizes, ColFr, ColKnown, ColStretch);
  ExtendTracks(RowCount, OffsetR, ABox.Style.GetPropertyValue('grid-auto-rows'), ADefiniteH,
    RowSizes, RowFr, RowKnown, RowStretch);

  var Preferred := Copy(ColSizes);
  for var SpanPass := 0 to 1 do
    for I := 0 to N - 1 do
      if (ItemColSpan[I] > 1) = (SpanPass = 1) then
      begin
        var MinWidth, MaxWidth: Double;
        IntrinsicWidths(Items[I], MinWidth, MaxWidth);
        var PreferredWidth := MaxWidth;
        for K := ItemCol[I] to ItemCol[I] + ItemColSpan[I] - 1 do
          if (ColFr[K] > 0) and (AContentW >= 0) then
            PreferredWidth := MinWidth;
        var Extra := ItemEdges(Items[I], False);
        GrowTracks(ItemCol[I], ItemColSpan[I], MinWidth + Extra, GapX, ColSizes, ColKnown);
        GrowTracks(ItemCol[I], ItemColSpan[I], PreferredWidth + Extra, GapX, Preferred, ColKnown);
      end;
  if AIntrinsicWidth <> nil then
  begin
    if not AMinContent then
      ColSizes := Preferred;
    var Offset: Double;
    AlignTracks('', -1, ColFr, ColStretch, ColSizes, GapX, Offset);
    AIntrinsicWidth^ := TrackExtent(ColSizes, 0, ColCount, GapX);
    Exit;
  end;
  GrowTowardPreferred(Preferred);
  var OffsetX, OffsetY: Double;
  AlignTracks(BoxStyleLower(ABox, 'justify-content'), AContentW, ColFr, ColStretch, ColSizes, GapX, OffsetX);
  var Widths: TArray<Double>;
  var ForcedWidths: TArray<Boolean>;
  var AlignX: TArray<string>;
  var OuterHeights: TArray<Double>;
  SetLength(Widths, N);
  SetLength(ForcedWidths, N);
  SetLength(AlignX, N);
  SetLength(OuterHeights, N);
  for I := 0 to N - 1 do
  begin
    var Item := Items[I];
    CellW := TrackExtent(ColSizes, ItemCol[I], ItemColSpan[I], GapX);
    AlignX[I] := BoxStyleLower(Item, 'justify-self');
    if (AlignX[I] = '') or (AlignX[I] = 'auto') or (Item.Kind = gpBoxAnonymousBlock) then
      AlignX[I] := JustifyItems;
    ForcedWidths[I] := not DeclaredSize(Item, 'width') and (Item.Kind <> gpBoxReplaced);
    if ForcedWidths[I] then
    begin
      Widths[I] := Max(0, CellW - ItemEdges(Item, False));
      if (AlignX[I] <> 'stretch') and (AlignX[I] <> 'normal') and (AlignX[I] <> '') then
        Widths[I] := ShrinkToFitWidth(Item, Widths[I]);
    end;
    // Intrinsic row sizing must not resolve cyclic percentages against the
    // grid's own height. Only an already definite grid area supplies a basis.
    var CellBasis := TrackExtent(RowSizes, ItemRow[I], ItemRowSpan[I], GapY);
    for K := ItemRow[I] to ItemRow[I] + ItemRowSpan[I] - 1 do
      if not RowKnown[K] then
      begin
        CellBasis := -1;
        Break;
      end;
    R := LayoutBoxInternal(Item, CellW, AContentX, AContentY, Widths[I], 0, ForcedWidths[I],
      False, True, CellBasis);
    OuterHeights[I] := R.Height;
    if Item.Kind <> gpBoxAnonymousBlock then
      OuterHeights[I] := OuterHeights[I] + PxVal(Item.Style, 'margin-top', 0) + PxVal(Item.Style, 'margin-bottom', 0);
  end;
  for var SpanPass := 0 to 1 do
    for I := 0 to N - 1 do
      if (ItemRowSpan[I] > 1) = (SpanPass = 1) then
        GrowTracks(ItemRow[I], ItemRowSpan[I], OuterHeights[I], GapY, RowSizes, RowKnown);
  AlignTracks(BoxStyleLower(ABox, 'align-content'), ADefiniteH, RowFr, RowStretch, RowSizes, GapY, OffsetY);
  for I := 0 to N - 1 do
  begin
    var Item := Items[I];
    CellW := TrackExtent(ColSizes, ItemCol[I], ItemColSpan[I], GapX);
    CellH := TrackExtent(RowSizes, ItemRow[I], ItemRowSpan[I], GapY);
    CellX := AContentX + OffsetX + TrackExtent(ColSizes, 0, ItemCol[I], GapX);
    CellY := AContentY + OffsetY + TrackExtent(RowSizes, 0, ItemRow[I], GapY);
    if ItemCol[I] > 0 then CellX := CellX + GapX;
    if ItemRow[I] > 0 then CellY := CellY + GapY;
    var AlignY := BoxStyleLower(Item, 'align-self');
    if (AlignY = '') or (AlignY = 'auto') or (Item.Kind = gpBoxAnonymousBlock) then
      AlignY := AlignItems;
    var ForceH := ((AlignY = 'stretch') or (AlignY = 'normal') or (AlignY = '')) and
      not DeclaredSize(Item, 'height') and (Item.Kind <> gpBoxReplaced);
    var OuterW := Item.Rect.Width;
    if Item.Kind <> gpBoxAnonymousBlock then
    begin
      OuterW := OuterW + PxVal(Item.Style, 'margin-left', 0) + PxVal(Item.Style, 'margin-right', 0);
      if not IsBorderBox(Item.Style) then
        OuterW := OuterW + BorderWidthPx(Item.Style, 'left') + BorderWidthPx(Item.Style, 'right');
    end;
    var DX, DY, Unused: Double;
    DistributeSpace(AlignX[I], CellW - OuterW, 1, DX, Unused);
    DistributeSpace(AlignY, CellH - OuterHeights[I], 1, DY, Unused);
    LayoutBoxInternal(Item, CellW, CellX + DX, CellY + DY, Widths[I],
      Max(0, CellH - ItemEdges(Item, True)), ForcedWidths[I], ForceH, True, CellH);
  end;
  Result := TrackExtent(RowSizes, 0, RowCount, GapY);
  for I := 0 to ABox.ChildCount - 1 do
  begin
    var Item := ABox.Child(I);
    if not IsAbsPosBox(Item) then
      Continue;
    var Left, Top, Right, Bottom: Double;
    AbsoluteGridAxis(Item, 'grid-column', ColSizes, ExplicitCols, OffsetC, AContentX + OffsetX, GapX,
      AContentX - PxVal(ABox.Style, 'padding-left', 0),
      AContentX + AContentW + PxVal(ABox.Style, 'padding-right', 0), Left, Right);
    var ContentH := ADefiniteH;
    if ContentH < 0 then
      ContentH := Result;
    AbsoluteGridAxis(Item, 'grid-row', RowSizes, ExplicitRows, OffsetR, AContentY + OffsetY, GapY,
      AContentY - PxVal(ABox.Style, 'padding-top', 0),
      AContentY + ContentH + PxVal(ABox.Style, 'padding-bottom', 0), Top, Bottom);
    Item.FGridPositionArea := TGpLayoutRect.Create(Left, Top, Max(0, Right - Left), Max(0, Bottom - Top));
    Item.FHasGridPositionArea := True;
  end;
end;

function LayoutMulticolChildren(const ABox: TGpBox; const AContentX, AContentY, AContentW,
  ADefiniteH: Double): Double;
type
  TColumn = record
    FirstY, EndY, DX, DY: Double;
  end;
var
  Items: TArray<TGpBox>;
  ColNum: Integer;
  ColW, Gap, RuleWidth, ActualY: Double;

  procedure LayoutColumnSet(const AFirst, AEnd: Integer; const ALast: Boolean);
  var
    Breaks, Forced: TArray<Double>;
    Columns: TArray<TColumn>;
    InlineRun: TArray<TGpBox>;
    LogicalY, Height, EndY, ColumnTop, UsedHeight: Double;
    FirstLine: Integer;

    procedure AddPoint(var APoints: TArray<Double>; const AY: Double);
    begin
      SetLength(APoints, Length(APoints) + 1);
      APoints[High(APoints)] := AY;
    end;

    function IsColumnBreak(const AChild: TGpBox; const AProp: string): Boolean;
    begin
      Result := (AChild.Kind <> gpBoxAnonymousBlock) and (BoxStyleLower(AChild, AProp) = 'column');
    end;

    procedure CollectBreaks(const AChild: TGpBox);
    begin
      var Avoid := BoxStyleLower(AChild, 'break-inside');
      if not (AChild.Kind in [gpBoxBlock, gpBoxAnonymousBlock, gpBoxListItem]) or
        AChild.ClipsOverflow or (Avoid = 'avoid') or (Avoid = 'avoid-column') or
        (PxVal(AChild.Style, 'column-count', 0) > 0) or
        (PxVal(AChild.Style, 'column-width', 0) > 0) then
        Exit;
      for var Y := 1 to High(AChild.FLineRects) do
        AddPoint(Breaks, AChild.FLineRects[Y].Top);
      for var C := 0 to AChild.ChildCount - 1 do
      begin
        var Child := AChild.Child(C);
        if not IsAbsPosBox(Child) and IsBlockLevelBox(Child) then
        begin
          var StartY := Child.Rect.Top - BorderWidthPx(Child.Style, 'top');
          AddPoint(Breaks, StartY);
          if IsColumnBreak(Child, 'break-before') then
            AddPoint(Forced, StartY);
          CollectBreaks(Child);
          if IsColumnBreak(Child, 'break-after') then
          begin
            AddPoint(Breaks, Child.Rect.Top + Child.Rect.Height);
            AddPoint(Forced, Child.Rect.Top + Child.Rect.Height);
          end;
        end;
      end;
    end;

    procedure FlushInline;
    begin
      if Length(InlineRun) = 0 then
        Exit;
      var StartLine := ABox.LineCount;
      LogicalY := LogicalY + LayoutInlineRun(ABox, InlineRun, AContentX, LogicalY, ColW, -1, nil);
      for var L := StartLine + 1 to ABox.LineCount - 1 do
        AddPoint(Breaks, ABox.FLineRects[L].Top);
      InlineRun := nil;
      AddPoint(Breaks, LogicalY);
    end;

    function NextBreak(const AStart, AForcedEnd: Integer; const AHeight: Double): Integer;
    begin
      Result := AStart + 1;
      while (Result < AForcedEnd) and
        (Breaks[Result + 1] - Breaks[AStart] <= AHeight + 0.00001) do
        Inc(Result);
    end;

    function LayoutColumns(const AHeight: Double; const ASave: Boolean): Integer;
    begin
      Result := 0;
      var Start := 0;
      var ForceIndex := 0;
      var ForcedEnd := 1;
      while Start < High(Breaks) do
      begin
        if Start >= ForcedEnd - 1 then
        begin
          while (ForceIndex < Length(Forced)) and (Forced[ForceIndex] <= Breaks[Start]) do
            Inc(ForceIndex);
          ForcedEnd := High(Breaks);
          if ForceIndex < Length(Forced) then
          begin
            ForcedEnd := Start + 1;
            while (ForcedEnd < High(Breaks)) and (Breaks[ForcedEnd] < Forced[ForceIndex]) do
              Inc(ForcedEnd);
          end;
        end;
        var Next := NextBreak(Start, ForcedEnd, AHeight);
        if ASave then
        begin
          SetLength(Columns, Result + 1);
          Columns[Result].FirstY := Breaks[Start];
          Columns[Result].EndY := Breaks[Next];
          Columns[Result].DX := Result * (ColW + Gap);
          Columns[Result].DY := ColumnTop - Breaks[Start];
          UsedHeight := Max(UsedHeight, Breaks[Next] - Breaks[Start]);
        end;
        Inc(Result);
        Start := Next;
      end;
    end;

    function ColumnAt(const AY: Double): Integer;
    begin
      Result := 0;
      var Last := High(Columns);
      while Result < Last do
      begin
        var Mid := (Result + Last) div 2;
        if AY < Columns[Mid].EndY then
          Last := Mid
        else
          Result := Mid + 1;
      end;
    end;

    function MoveRect(const ARect: TGpLayoutRect): TGpLayoutRect;
    begin
      var C := ColumnAt(ARect.Top);
      Result := ARect.Offset(Columns[C].DX, Columns[C].DY);
    end;

    procedure FragmentBox(const AChild: TGpBox);
    begin
      if AChild.Kind = gpBoxNone then
        Exit;
      if IsAbsPosBox(AChild) then
      begin
        if AChild.FHasStaticPosition then
          AChild.FStaticRect := MoveRect(AChild.FStaticRect);
        if AChild.FHasGridPositionArea then
          AChild.FGridPositionArea := MoveRect(AChild.FGridPositionArea);
        Exit;
      end;
      var Bounds := AChild.FRect;
      var BorderTop := BorderWidthPx(AChild.Style, 'top');
      if AChild.Kind in [gpBoxAnonymousBlock, gpBoxInline, gpBoxInlineText, gpBoxMarker] then
        BorderTop := 0;
      var StartCol := ColumnAt(Bounds.Top - BorderTop);
      var EndCol := StartCol;
      while (EndCol < High(Columns)) and (Bounds.Top - BorderTop + Bounds.Height > Columns[EndCol].EndY + 0.00001) do
        Inc(EndCol);
      if (StartCol < EndCol) and IsBlockLevelBoxKind(AChild.Kind) then
      begin
        SetLength(AChild.FBoxFragments, EndCol - StartCol + 1);
        for var C := StartCol to EndCol do
        begin
          var PieceTop := Max(Bounds.Top - BorderTop, Columns[C].FirstY);
          var PieceEnd := Min(Bounds.Top - BorderTop + Bounds.Height, Columns[C].EndY);
          var Piece := TGpLayoutRect.Create(Bounds.Left + Columns[C].DX,
            PieceTop + Columns[C].DY, Bounds.Width, Max(0, PieceEnd - PieceTop));
          AChild.FBoxFragments[C - StartCol].Rect := Piece;
          AChild.FBoxFragments[C - StartCol].BlockStart := C = StartCol;
          AChild.FBoxFragments[C - StartCol].BlockEnd := C = EndCol;
        end;
        AChild.FRect := AChild.FBoxFragments[0].Rect;
      end
      else
      begin
        AChild.FRect := Bounds.Offset(Columns[StartCol].DX, Columns[StartCol].DY);
        for var F := 0 to High(AChild.FBoxFragments) do
        begin
          AChild.FBoxFragments[F].Rect := MoveRect(AChild.FBoxFragments[F].Rect);
          if AChild.FBoxFragments[F].IsInline then
            if F = 0 then
              AChild.FRect := AChild.FBoxFragments[F].Rect
            else
              AChild.FRect := UnionInlineRects(AChild.FRect, AChild.FBoxFragments[F].Rect);
        end;
      end;
      if IsFrameElement(AChild.Element) then
        AChild.FFrameRect := MoveRect(AChild.FFrameRect);
      AChild.FContentRect := MoveRect(AChild.FContentRect);
      for var L := 0 to High(AChild.FLineRects) do
        AChild.FLineRects[L] := MoveRect(AChild.FLineRects[L]);
      var PreviousColumn := -1;
      for var F := 0 to High(AChild.FTextFragments) do
      begin
        var C := ColumnAt(AChild.FTextFragments[F].Rect.Top);
        var TextRect := MoveRect(AChild.FTextFragments[F].Rect);
        AChild.FTextFragments[F].Rect := TextRect;
        if StartCol = EndCol then
          Continue;
        if C <> PreviousColumn then
        begin
          SetLength(AChild.FBoxFragments, Length(AChild.FBoxFragments) + 1);
          AChild.FBoxFragments[High(AChild.FBoxFragments)].Rect := TextRect;
          PreviousColumn := C;
        end
        else
        begin
          var BoundsRect := AChild.FBoxFragments[High(AChild.FBoxFragments)].Rect;
          var Left := Min(BoundsRect.Left, TextRect.Left);
          var Top := Min(BoundsRect.Top, TextRect.Top);
          AChild.FBoxFragments[High(AChild.FBoxFragments)].Rect := TGpLayoutRect.Create(Left, Top,
            Max(BoundsRect.Right, TextRect.Right) - Left, Max(BoundsRect.Bottom, TextRect.Bottom) - Top);
        end;
      end;
      if (StartCol < EndCol) and (Length(AChild.FTextFragments) > 0) then
        AChild.FRect := AChild.FBoxFragments[0].Rect;
      for var C := 0 to High(AChild.FColumnRules) do
        AChild.FColumnRules[C] := MoveRect(AChild.FColumnRules[C]);
      for var P := 0 to High(AChild.FSvgPoints) do
      begin
        AChild.FSvgPoints[P].X := AChild.FSvgPoints[P].X + Columns[StartCol].DX;
        AChild.FSvgPoints[P].Y := AChild.FSvgPoints[P].Y + Columns[StartCol].DY;
      end;
      if (Length(AChild.FSvgPoints) > 0) or IsSvgTextContainer(AChild.Element) then
        AChild.FSvgMatrix := TGpMatrix.Translation(Columns[StartCol].DX, Columns[StartCol].DY) *
          AChild.FSvgMatrix;
      if IsSvgViewportElement(AChild.Element) or AChild.FSvgUseViewport or AChild.IsSvgMarkerInstance or
        SameText(ElemTagLower(AChild.Element), 'foreignobject') then
      begin
        AChild.FSvgClipRect := AChild.FSvgClipRect.Offset(Columns[StartCol].DX, Columns[StartCol].DY);
        AChild.FSvgClip.ToLocal := AChild.FSvgClip.ToLocal *
          TGpMatrix.Translation(-Columns[StartCol].DX, -Columns[StartCol].DY);
      end;
      if AChild.FSvgOuterViewport then
        AChild.FSvgBoxTransform := TGpMatrix.Translation(Columns[StartCol].DX, Columns[StartCol].DY) *
          AChild.FSvgBoxTransform * TGpMatrix.Translation(-Columns[StartCol].DX, -Columns[StartCol].DY);
      for var P := 0 to High(AChild.FSvgStrokePoints) do
        AChild.FSvgStrokePoints[P] := AChild.FSvgStrokePoints[P] +
          TGpPointF.Create(Columns[StartCol].DX, Columns[StartCol].DY);
      AChild.FSvgHitBounds := AChild.FSvgHitBounds.Offset(Columns[StartCol].DX, Columns[StartCol].DY);
      for var C := 0 to AChild.ChildCount - 1 do
        FragmentBox(AChild.Child(C));
    end;

  begin
    if AFirst = AEnd then
      Exit;
    FirstLine := ABox.LineCount;
    LogicalY := AContentY;
    AddPoint(Breaks, LogicalY);
    for var C := AFirst to AEnd - 1 do
    begin
      var Child := Items[C];
      if IsAbsPosBox(Child) and not Child.FInlineStatic then
      begin
        Child.FStaticRect := TGpLayoutRect.Create(AContentX, LogicalY, ColW, 0);
        Child.FHasStaticPosition := True;
        Continue;
      end;
      if Child.FInlineStatic or (not IsBlockLevelBox(Child) and
        not ((Child.Kind = gpBoxReplaced) and (BoxStyleLower(Child, 'display') = 'block'))) then
      begin
        SetLength(InlineRun, Length(InlineRun) + 1);
        InlineRun[High(InlineRun)] := Child;
        Continue;
      end;
      FlushInline;
      if IsColumnBreak(Child, 'break-before') then
        AddPoint(Forced, LogicalY);
      var R := LayoutBoxInternal(Child, ColW, AContentX, LogicalY, 0, 0, False, False, True);
      CollectBreaks(Child);
      var Margins: Double := 0;
      if Child.Kind <> gpBoxAnonymousBlock then
        Margins := PxVal(Child.Style, 'margin-top', 0) + PxVal(Child.Style, 'margin-bottom', 0);
      LogicalY := LogicalY + R.Height + Margins;
      AddPoint(Breaks, LogicalY);
      if IsColumnBreak(Child, 'break-after') then
        AddPoint(Forced, LogicalY);
    end;
    FlushInline;
    EndY := LogicalY;
    TArray.Sort<Double>(Breaks);
    TArray.Sort<Double>(Forced);
    var Count := 1;
    for var P := 1 to High(Breaks) do
      if (Breaks[P] > Breaks[Count - 1] + 0.00001) and
        (Breaks[P] > AContentY) and (Breaks[P] <= EndY) then
      begin
        Breaks[Count] := Breaks[P];
        Inc(Count);
      end;
    SetLength(Breaks, Count);
    ColumnTop := ActualY;
    UsedHeight := 0;
    Height := Max(0, EndY - AContentY);
    var Available := Max(0, AContentY + ADefiniteH - ActualY);
    var Fill := BoxStyleLower(ABox, 'column-fill');
    if (Fill = 'auto') and ALast and (ADefiniteH >= 0) then
      Height := Available
    else
    begin
      var LowHeight: Double := 0;
      for var P := 1 to High(Breaks) do
        LowHeight := Max(LowHeight, Breaks[P] - Breaks[P - 1]);
      if ADefiniteH >= 0 then
        Height := Min(Height, Available);
      while Height - LowHeight > 0.00001 do
      begin
        var Mid := (Height + LowHeight) / 2;
        if LayoutColumns(Mid, False) <= ColNum then
          Height := Mid
        else
          LowHeight := Mid;
      end;
    end;
    if LayoutColumns(Height, True) = 0 then
    begin
      for var C := AFirst to AEnd - 1 do
        if IsAbsPosBox(Items[C]) and Items[C].FHasStaticPosition then
          Items[C].FStaticRect := Items[C].FStaticRect.Offset(0, ActualY - AContentY);
      Exit;
    end;
    for var C := AFirst to AEnd - 1 do
      FragmentBox(Items[C]);
    for var L := FirstLine to High(ABox.FLineRects) do
      ABox.FLineRects[L] := MoveRect(ABox.FLineRects[L]);
    if (Fill = 'auto') and ALast and (ADefiniteH >= 0) then
      UsedHeight := Max(UsedHeight, Available);
    if (RuleWidth > 0) and (UsedHeight > 0) then
      for var C := 1 to High(Columns) do
      begin
        var Rule := Length(ABox.FColumnRules);
        SetLength(ABox.FColumnRules, Rule + 1);
        ABox.FColumnRules[Rule] := TGpLayoutRect.Create(
          AContentX + Columns[C].DX - (Gap + RuleWidth) / 2, ActualY, RuleWidth, UsedHeight);
      end;
    ActualY := ActualY + UsedHeight;
  end;

begin
  var RequestedWidth := PxVal(ABox.Style, 'column-width', 0);
  var RequestedCount := PxVal(ABox.Style, 'column-count', 0);
  if (RequestedCount <= 0) and (RequestedWidth <= 0) then
    Exit(-1);
  if ABox.Kind = gpBoxAnonymousBlock then
    Exit(-1);
  Gap := Max(0, WidthPx(ABox.Style, 'column-gap', AContentW, FontSizeOf(ABox.Style)));
  ColNum := Trunc(EnsureRange(RequestedCount, 1, 1024));
  if RequestedWidth > 0 then
  begin
    var CountByWidth := Trunc(EnsureRange((AContentW + Gap) / (RequestedWidth + Gap), 1, 1024));
    if RequestedCount > 0 then
      ColNum := Min(ColNum, CountByWidth)
    else
      ColNum := CountByWidth;
  end;
  ColW := Max(0, (AContentW - Gap * (ColNum - 1)) / ColNum);
  RuleWidth := 0;
  var RuleStyle := BoxStyleLower(ABox, 'column-rule-style');
  if (RuleStyle <> '') and (RuleStyle <> 'none') and (RuleStyle <> 'hidden') then
  begin
    var RuleValue := BoxStyleLower(ABox, 'column-rule-width');
    if RuleValue = 'thin' then RuleWidth := 1
    else if (RuleValue = '') or (RuleValue = 'medium') then RuleWidth := 3
    else if RuleValue = 'thick' then RuleWidth := 5
    else RuleWidth := PxVal(ABox.Style, 'column-rule-width', 0);
  end;
  for var I := 0 to ABox.ChildCount - 1 do
    if ABox.Child(I).Kind <> gpBoxNone then
    begin
      SetLength(Items, Length(Items) + 1);
      Items[High(Items)] := ABox.Child(I);
    end;
  var First := 0;
  ActualY := AContentY;
  for var I := 0 to High(Items) do
    if IsBlockLevelBox(Items[I]) and (Items[I].Kind <> gpBoxAnonymousBlock) and not IsAbsPosBox(Items[I]) and
      (BoxStyleLower(Items[I], 'column-span') = 'all') then
    begin
      LayoutColumnSet(First, I, False);
      var R := LayoutBoxInternal(Items[I], AContentW, AContentX, ActualY, 0, 0, False, False, True);
      ActualY := ActualY + R.Height + PxVal(Items[I].Style, 'margin-top', 0) +
        PxVal(Items[I].Style, 'margin-bottom', 0);
      First := I + 1;
    end;
  LayoutColumnSet(First, Length(Items), True);
  Result := ActualY - AContentY;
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
