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
  System.SysUtils, System.Classes, System.Generics.Collections, Gp.Collections, Gp.Events,
  Gp.EventLoop; // TGpEventLoop: MutationObserver microtask delivery (27.a)

const
  GP_FILTER_ACCEPT = 1;
  GP_FILTER_REJECT = 2;
  GP_FILTER_SKIP = 3;

  GP_SHOW_ALL = Cardinal($FFFFFFFF);
  GP_SHOW_ELEMENT = Cardinal(1);
  GP_SHOW_TEXT = Cardinal(4);
  GP_SHOW_CDATA_SECTION = Cardinal(8);
  GP_SHOW_PROCESSING_INSTRUCTION = Cardinal(64);
  GP_SHOW_COMMENT = Cardinal(128);
  GP_SHOW_DOCUMENT = Cardinal(256);
  GP_SHOW_DOCUMENT_TYPE = Cardinal(512);
  GP_SHOW_DOCUMENT_FRAGMENT = Cardinal(1024);

  GP_DOCUMENT_POSITION_DISCONNECTED = $01;
  GP_DOCUMENT_POSITION_PRECEDING = $02;
  GP_DOCUMENT_POSITION_FOLLOWING = $04;
  GP_DOCUMENT_POSITION_CONTAINS = $08;
  GP_DOCUMENT_POSITION_CONTAINED_BY = $10;
  GP_DOCUMENT_POSITION_IMPLEMENTATION_SPECIFIC = $20;

  GP_RANGE_START_TO_START = 0;
  GP_RANGE_START_TO_END = 1;
  GP_RANGE_END_TO_END = 2;
  GP_RANGE_END_TO_START = 3;

type
  TGpNodeKind = (gpNodeDocument, gpNodeElement, gpNodeText, gpNodeComment, gpNodeDocumentType, gpNodeCData, gpNodeDocumentFragment, gpNodeProcessingInstruction);

  TGpNode = class;

  TGpElement = class;

  TGpDocument = class;

  TGpDocumentFragment = class;

  TGpNodeList = TArray<TGpNode>;

  TGpElementList = TArray<TGpElement>;

  TGpNodeListEnumerator = class;

  // ---------- traversal + ranges (Phase 3 step 25.d) ----------

  // Live childNodes NodeList: reads current children on each access; `for-in`
  // iterates a snapshot.
  TGpChildNodes = class
  private
    FNode: TGpNode; // non-owning
    function GetLength: Integer; inline;
    function GetItem(Index: Integer): TGpNode;
  public
    constructor Create(ANode: TGpNode);
    function Item(Index: Integer): TGpNode; inline;
    function GetEnumerator: TGpNodeListEnumerator;
    property Length: Integer read GetLength;
    property Items[Index: Integer]: TGpNode read GetItem; default;
  end;

  TGpHTMLCollectionMode = (gpHTMLCollectChildren, gpHTMLCollectByTagName, gpHTMLCollectByClassName);

  TGpElementListEnumerator = class;

  // Live HTMLCollection: `children`, `getElementsBy*`. Contents are recomputed
  // when any DOM mutation bumped the mutation serial; matching is over current
  // tree. `for-in` iterates a snapshot. Instances returned by `GetElementsBy*`
  // are caller-owned; `children` is node-owned. Root itself is excluded;
  // `children` lists direct element children, `getElementsBy*` scan descendants.
  TGpHTMLCollection = class
  private
    FRoot: TGpNode; // non-owning
    FMode: TGpHTMLCollectionMode;
    FFilter: string;
    FSnapshot: TGpElementList;
    FSnapshotSerial: UInt64;
    FSnapshotValid: Boolean;
    function BuildSnapshot: TGpElementList;
    function EnsureSnapshot: TGpElementList;
    function GetLength: Integer; inline;
    function GetItem(Index: Integer): TGpElement;
  public
    constructor CreateChildren(ARoot: TGpNode);
    constructor CreateByTagName(ARoot: TGpNode; const ATagName: string);
    constructor CreateByClassName(ARoot: TGpNode; const AClassName: string);
    function Item(Index: Integer): TGpElement; inline;
    function GetEnumerator: TGpElementListEnumerator;
    property Length: Integer read GetLength;
    property Items[Index: Integer]: TGpElement read GetItem; default;
  end;

  TGpElementListEnumerator = class(TEnumerator<TGpElement>)
  private
    FItems: TGpElementList;
    FIndex: Integer;
  public
    constructor Create(const AItems: TGpElementList);
    function DoMoveNext: Boolean; override;
    function DoGetCurrent: TGpElement; override;
  end;

  // ---------- mutation observation (Phase 3 step 27) ----------
  // Records are queued per observer and delivered from a microtask on the
  // observer's event loop (13.c; WHATWG "notify mutation observers"), not
  // synchronously inside the mutating call. Hooks live on the primitives
  // AppendChild/InsertBefore/RemoveChild/ReplaceChild/Clear/SetAttribute/
  // RemoveAttribute/SetData (SetInnerHTML/TextContent therefore emit a
  // Clear record plus per-append records, not one replace-all record).
  // Lifetime rule (27.b): attached nodes are tree-owned; RemoveChild
  // detaches and the caller owns the node. Clear frees its children, so
  // when a Clear record is queued its removed nodes are retained detached
  // (owned by the pending records) and freed once no pending record
  // references them (after delivery, disconnect, or observer destruction);
  // TakeRecords transfers that ownership to the caller. Destroying any
  // node scrubs it from all pending records, so delivery never touches a
  // freed node. Records are only valid during the callback (and, for
  // Clear-removed nodes, until the queue release described above).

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

  TGpMutationRecords = TArray<TGpMutationRecord>;

  // Legacy per-record callback (invoked once per record at delivery).
  TGpMutationCallback = reference to procedure(const ARecord: TGpMutationRecord; AObserver: TGpMutationObserver);

  // WHATWG-shaped callback: invoked once per delivery with the full batch.
  TGpMutationCallbackList = reference to procedure(const ARecords: TGpMutationRecords; AObserver: TGpMutationObserver);

  // Shared state keeping a queued delivery microtask safe after the
  // observer is freed (the loop queue may outlive the observer). Held via
  // interface references, so a queued task keeps the state (not the
  // observer) alive and finds Alive=False once the observer is destroyed.
  IGpMutationDeliveryState = interface(IInterface)
    ['{A3F7C1E9-4B2D-4E85-9C31-7D5A2F8B6E04}']
    function GetObserver: TObject;
    procedure SetObserver(AObserver: TObject);
    function GetAlive: Boolean;
    procedure SetAlive(AValue: Boolean);
    property Observer: TObject read GetObserver write SetObserver;
    property Alive: Boolean read GetAlive write SetAlive;
  end;

  TGpMutationDeliveryState = class(TInterfacedObject, IGpMutationDeliveryState)
  private
    FObserver: TObject; // valid only while FAlive
    FAlive: Boolean;
    function GetObserver: TObject;
    procedure SetObserver(AObserver: TObject);
    function GetAlive: Boolean;
    procedure SetAlive(AValue: Boolean);
  public
    property Observer: TObject read GetObserver write SetObserver;
    property Alive: Boolean read GetAlive write SetAlive;
  end;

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
    FCallbackList: TGpMutationCallbackList;
    FTargets: TGpNodeList;
    FInits: TArray<TGpMutationObserverInit>;
    FQueue: TGpMutationRecords;
    FEventLoop: TGpEventLoop; // non-owning; nil = GpDefaultEventLoop
    FDeliveryScheduled: Boolean;
    FDeliveryState: IGpMutationDeliveryState;
    function GetPendingRecordCount: Integer; inline;
    procedure SetupCommon(AEventLoop: TGpEventLoop);
    procedure QueueRecord(const ARecord: TGpMutationRecord);
    procedure ScheduleDelivery;
  public
    // AEventLoop nil uses the shared default loop (GpDefaultEventLoop).
    constructor Create(ACallback: TGpMutationCallback; AEventLoop: TGpEventLoop = nil); overload;
    constructor Create(ACallback: TGpMutationCallbackList; AEventLoop: TGpEventLoop = nil); overload;
    destructor Destroy; override;
    procedure Observe(ATarget: TGpNode; const AOptions: TGpMutationObserverInit);
    // Clears all observations and any pending records (WHATWG disconnect).
    procedure Disconnect;
    // Returns and clears pending records; a scheduled delivery then finds
    // an empty queue. Ownership of Clear-retained removed nodes in the
    // returned records transfers to the caller.
    function TakeRecords: TGpMutationRecords;
    // The "notify mutation observers" microtask step for this observer;
    // also invoked via the event loop. Safe to call with an empty queue.
    procedure DeliverPendingRecords;
    property PendingRecordCount: Integer read GetPendingRecordCount;
    property EventLoop: TGpEventLoop read FEventLoop;
  end;

  // Attribute value object (ADR-0005): plain record, not a TGpNode.
  // `Name` is the qualified name; `NamespaceURI=''` means no namespace.
  // `Prefix`/`LocalName` accompany `Name`; `NamespaceURI` + `LocalName`
  // identify a namespaced attr. Element mutation APIs are the write path;
  // reads return records/copies. `Value=''` + `HasValue=True` differs from
  // valueless attr (`HasValue=False`, `Value=''`). No `ownerElement`.
  TGpAttr = record
    Name: string;
    Value: string;
    HasValue: Boolean;
    NamespaceURI: string;
    Prefix: string;
    LocalName: string;
  end;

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
    FOwnerDocument: TGpDocument;
    FChildrenCollection: TGpHTMLCollection;
    FChildNodes: TGpChildNodes;
    FAttributes: TArray<TGpAttr>;
    FNamespaceURI: string;
    FPrefix: string;
    FLocalName: string;
    FDestroying: Boolean;
    FStyleDirty: Boolean;  // 27.c: set on this node + ancestors at mutation
    FLayoutDirty: Boolean;
    procedure SetData(const AValue: string);
    function GetChildCount: Integer;
    function GetChildNode(Index: Integer): TGpNode; inline;
    function GetTextContent: string;
    procedure SetTextContent(const AValue: string);
    function GetFirstChild: TGpNode; inline;
    function GetLastChild: TGpNode; inline;
    function GetPreviousSibling: TGpNode;
    function GetNextSibling: TGpNode;
    function GetParentElement: TGpElement;
    function GetParentNode: TGpNode; inline;
    function GetOwnerDocument: TGpDocument;
    function GetAssignedSlot: TGpElement;
    function GetInnerHTML: string;
    function GetOuterHTML: string;
    procedure SetInnerHTML(const AValue: string);
    procedure SetOuterHTML(const AValue: string);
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
    property NamespaceURI: string read FNamespaceURI write FNamespaceURI;
    property Prefix: string read FPrefix write FPrefix;
    property LocalName: string read FLocalName write FLocalName;
    property Data: string read FData write SetData;
    property Parent: TGpNode read GetParentNode;
    property ChildNodes: TGpChildNodes read FChildNodes; // live NodeList
    property Children: TGpHTMLCollection read FChildrenCollection; // live HTMLCollection (elements only)
    property ChildCount: Integer read GetChildCount;
    property Child[Index: Integer]: TGpNode read GetChildNode;
    property FirstChild: TGpNode read GetFirstChild;
    property LastChild: TGpNode read GetLastChild;
    property PreviousSibling: TGpNode read GetPreviousSibling;
    property NextSibling: TGpNode read GetNextSibling;
    property ParentElement: TGpElement read GetParentElement;
    property TextContent: string read GetTextContent write SetTextContent;
    property InnerHTML: string read GetInnerHTML write SetInnerHTML;
    property OuterHTML: string read GetOuterHTML write SetOuterHTML;
    property OwnerDocument: TGpDocument read GetOwnerDocument;
    // The slot this node is assigned to (Slottable: elements and text);
    // nil for other kinds, when unassigned, or in a closed shadow root.
    property AssignedSlot: TGpElement read GetAssignedSlot;
    function HasAssignedSlot: Boolean; // assigned in any shadow root, incl. closed
    function Root: TGpNode;
    function Depth: Integer;
    function SiblingIndex: Integer;
    function HasChildren: Boolean; inline;
    function IsLeaf: Boolean; inline;
    function IsAncestorOf(const ADescendant: TGpNode): Boolean;
    function IsDescendantOf(const AAncestor: TGpNode): Boolean;
    procedure ForEachChild(const AVisitor: TProc<TGpNode>);
    function Find(const APredicate: TPredicate<TGpNode>): TGpNode;
    function Contains(ANode: TGpNode): Boolean;
    function IsSameNode(ANode: TGpNode): Boolean; inline;
    function IsEqualNode(ANode: TGpNode): Boolean;
    function CompareDocumentPosition(ANode: TGpNode): Integer;
    procedure Normalize;
    function ParentEventTarget: TGpEventTarget; override;
    // 28.c/d: shadow roots cross to their host only for composed events;
    // documents supply the window event target; target adjustment
    // retargets shadow-internal targets to their host for outer trees.
    function ParentEventTargetForEvent(AEvent: TGpEvent): TGpEventTarget; override;
    function WindowEventTarget: TGpEventTarget; override;
    function AdjustEventTarget(ATarget: TObject): TObject; override;
    // 27.c dirty bits: set on the mutated node and every ancestor, so a
    // dirty node means it and its subtree may need restyle/re-layout
    // (root-down consumers). Cleared by the consumer (Clear*Dirty).
    property StyleDirty: Boolean read FStyleDirty;
    property LayoutDirty: Boolean read FLayoutDirty;
    procedure ClearStyleDirty; inline;
    procedure ClearLayoutDirty; inline;
    procedure ClearDirty; inline;
  end;

  TGpNodeFilter = reference to function(ANode: TGpNode): Integer;

  TGpNodeListEnumerator = class(TEnumerator<TGpNode>)
  private
    FNodes: TGpNodeList;
    FIndex: Integer;
  public
    constructor Create(const ANodes: TGpNodeList);
    function DoMoveNext: Boolean; override;
    function DoGetCurrent: TGpNode; override;
  end;

  TGpNodeIterator = class
  private
    FRoot: TGpNode; // non-owning
    FWhatToShow: Cardinal;
    FFilter: TGpNodeFilter;
    FReferenceNode: TGpNode; // non-owning
    FPointerBeforeReferenceNode: Boolean;
    function TestNode(ANode: TGpNode): Integer;
  public
    constructor Create(ARoot: TGpNode; AWhatToShow: Cardinal = GP_SHOW_ALL; AFilter: TGpNodeFilter = nil);
    function NextNode: TGpNode;
    function PreviousNode: TGpNode;
    procedure Detach; inline;
    property Root: TGpNode read FRoot;
    property WhatToShow: Cardinal read FWhatToShow;
    property Filter: TGpNodeFilter read FFilter;
    property ReferenceNode: TGpNode read FReferenceNode;
    property PointerBeforeReferenceNode: Boolean read FPointerBeforeReferenceNode;
  end;

  TGpTreeWalker = class
  private
    FRoot: TGpNode; // non-owning
    FWhatToShow: Cardinal;
    FFilter: TGpNodeFilter;
    FCurrentNode: TGpNode; // non-owning
    function TestNode(ANode: TGpNode): Integer;
    procedure SetCurrentNode(AValue: TGpNode);
  public
    constructor Create(ARoot: TGpNode; AWhatToShow: Cardinal = GP_SHOW_ALL; AFilter: TGpNodeFilter = nil);
    function ParentNode: TGpNode;
    function FirstChild: TGpNode;
    function LastChild: TGpNode;
    function PreviousSibling: TGpNode;
    function NextSibling: TGpNode;
    function PreviousNode: TGpNode;
    function NextNode: TGpNode;
    property Root: TGpNode read FRoot;
    property WhatToShow: Cardinal read FWhatToShow;
    property Filter: TGpNodeFilter read FFilter;
    property CurrentNode: TGpNode read FCurrentNode write SetCurrentNode;
  end;

  TGpRangePoint = record
    Node: TGpNode;
    Offset: Integer;
  end;

  TGpRange = class
  private
    FStart: TGpRangePoint;
    FEnd: TGpRangePoint;
    FOwnerDocument: TGpDocument; // non-owning
    function GetCollapsed: Boolean;
    function GetCommonAncestorContainer: TGpNode;
    function GetStartContainer: TGpNode; inline;
    function GetStartOffset: Integer; inline;
    function GetEndContainer: TGpNode; inline;
    function GetEndOffset: Integer; inline;
    procedure SetStartInternal(ANode: TGpNode; AOffset: Integer);
    procedure SetEndInternal(ANode: TGpNode; AOffset: Integer);
  public
    constructor Create(ARoot: TGpNode = nil);
    procedure SetStartBefore(ANode: TGpNode);
    procedure SetStartAfter(ANode: TGpNode);
    procedure SetEndBefore(ANode: TGpNode);
    procedure SetEndAfter(ANode: TGpNode);
    procedure SelectNode(ANode: TGpNode);
    procedure SelectNodeContents(ANode: TGpNode);
    procedure Collapse(AToStart: Boolean = False);
    procedure SetStart(ANode: TGpNode; AOffset: Integer);
    procedure SetEnd(ANode: TGpNode; AOffset: Integer);
    function CloneRange: TGpRange;
    function CloneContents: TGpDocumentFragment;
    function CreateContextualFragment(const AHTML: string): TGpDocumentFragment;
    function ExtractContents: TGpDocumentFragment;
    procedure DeleteContents;
    procedure InsertNode(ANode: TGpNode);
    procedure SurroundContents(ANode: TGpNode);
    function CompareBoundaryPoints(AHow: Integer; ASourceRange: TGpRange): Integer;
    function ComparePoint(ANode: TGpNode; AOffset: Integer): Integer;
    function IsPointInRange(ANode: TGpNode; AOffset: Integer): Boolean;
    function IntersectsNode(ANode: TGpNode): Boolean;
    function ToString: string; reintroduce;
    procedure Detach; inline;
    property StartContainer: TGpNode read GetStartContainer;
    property StartOffset: Integer read GetStartOffset;
    property EndContainer: TGpNode read GetEndContainer;
    property EndOffset: Integer read GetEndOffset;
    property Collapsed: Boolean read GetCollapsed;
    property CommonAncestorContainer: TGpNode read GetCommonAncestorContainer;
    property OwnerDocument: TGpDocument read FOwnerDocument;
  end;

  TGpDocumentType = class(TGpNode)
  private
    FPublicId: string;
    FSystemId: string;
    FHasPublicId: Boolean;
    FHasSystemId: Boolean;
  public
    constructor Create(const AName: string; const AData: string = '');
    { Parser presence flags beyond the DOM string values: a PUBLIC/SYSTEM
      identifier that was present but empty keeps Has*=True (the html5lib
      tree dump distinguishes that from an absent identifier). }
    property PublicId: string read FPublicId write FPublicId;
    property SystemId: string read FSystemId write FSystemId;
    property HasPublicId: Boolean read FHasPublicId write FHasPublicId;
    property HasSystemId: Boolean read FHasSystemId write FHasSystemId;
  end;

  // `<template>` (Phase 3 step 24, staged): parsed children live in `Content`
  // (a TGpDocumentFragment), NOT in `Children`. `querySelector` on the template
  // does not search `Content`. No `<template>`-specific insertion-mode handling
  // in Gp.Html.TreeBuilder (not full HTML5); no shadow root; Content not freed
  // from tree queries. Serialization/clone of `Content` is staged-minimal.

  TGpDocumentFragment = class(TGpNode)
  private
    // Parser context element for fragment parsing targeted at this fragment
    // (template element for template contents, host element for a shadow
    // root); nil for a hostless fragment. Non-owning.
    FContextElement: TGpNode;
  public
    constructor Create;
  end;

  TGpShadowRootMode = (gpShadowOpen, gpShadowClosed);

  TGpSlotAssignmentMode = (gpSlotAssignmentAutomatic, gpSlotAssignmentManual);

  TGpShadowRoot = class(TGpDocumentFragment)
  private
    FMode: TGpShadowRootMode;
    FSlotAssignment: TGpSlotAssignmentMode;
    function GetHost: TGpElement;
    procedure SetSlotAssignment(const AValue: TGpSlotAssignmentMode);
  public
    constructor Create;
    function GetElementById(const AId: string): TGpElement;
    property Host: TGpElement read GetHost;
    property Mode: TGpShadowRootMode read FMode;
    property SlotAssignment: TGpSlotAssignmentMode read FSlotAssignment write SetSlotAssignment;
  end;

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

  TGpProcessingInstruction = class(TGpNode)
  private
    function GetTarget: string;
  public
    constructor Create(const ATarget: string; const AData: string = '');
    property Target: string read GetTarget;
  end;

  TGpCSSStyleDeclaration = class;

  TGpComputedStyleDeclaration = class;

  TGpStringEnumerator = class;

  // Live DOMTokenList bound to an element's `class` attribute (29.b):
  // reads re-split the attribute on each access; writes normalize
  // (whitespace-split, duplicates dropped keeping first occurrence) and
  // go through SetAttribute/RemoveAttribute like AddClass did. Token
  // validation is staged tolerant: empty/whitespace tokens are skipped
  // instead of throwing. `for-in` iterates a snapshot.
  TGpDOMTokenList = class
  private
    FElement: TGpElement; // non-owning
    function GetLength: Integer;
    function GetItem(AIndex: Integer): string;
    function GetValue: string;
    procedure SetValue(const AValue: string);
  public
    constructor Create(AElement: TGpElement);
    function Contains(const AToken: string): Boolean;
    function Item(AIndex: Integer): string; inline;
    procedure Add(const ATokens: array of string);
    procedure Remove(const ATokens: array of string);
    function Toggle(const AToken: string): Boolean; overload; // returns new presence
    function Toggle(const AToken: string; AForce: Boolean): Boolean; overload;
    function Replace(const AOldToken, ANewToken: string): Boolean;
    function GetEnumerator: TGpStringEnumerator;
    function ToString: string; reintroduce;
    property Length: Integer read GetLength;
    property Items[AIndex: Integer]: string read GetItem; default;
    property Value: string read GetValue write SetValue;
  end;

  // Live DOMStringMap bound to an element's `data-*` attributes (29.a):
  // dataset.fooBar <-> data-foo-bar (each uppercase letter becomes
  // `-` + lowercase; `-` + lowercase letter becomes uppercase).
  // Reads return '' when absent (staged; spec returns undefined).
  TGpDOMStringMap = class
  private
    FElement: TGpElement; // non-owning
  public
    constructor Create(AElement: TGpElement);
    function GetValue(const AName: string): string;
    procedure SetValue(const AName, AValue: string);
    procedure Remove(const AName: string);
    function Contains(const AName: string): Boolean;
    function Names: TArray<string>; // camelCase dataset names, document order
    function GetEnumerator: TGpStringEnumerator;
  end;

  TGpStringEnumerator = class(TEnumerator<string>)
  private
    FItems: TArray<string>;
    FIndex: Integer;
  public
    constructor Create(const AItems: TArray<string>);
    function DoMoveNext: Boolean; override;
    function DoGetCurrent: string; override;
  end;

  TGpElement = class(TGpNode)
  private
    FStyleDecl: TGpCSSStyleDeclaration;
    FClassListObj: TGpDOMTokenList; // owned; bound to this element (29.b)
    FDatasetObj: TGpDOMStringMap;   // owned; bound to this element (29.a)
    FOnTouchStart, FOnTouchEnd, FOnTouchMove, FOnTouchCancel: TObject; // non-owning, staged (46)
    FShadowRoot: TGpShadowRoot;
    FAssignedNodes: TGpNodeList;       // slot elements: last computed assignment (slotchange change detection)
    FManualAssignedNodes: TGpNodeList; // slot elements: manual assignment (assign())
    FEditContext: TObject;
    function GetId: string;
    procedure SetId(const AValue: string);
    function GetClassNameAttr: string;
    procedure SetClassNameAttr(const AValue: string);
    function GetTagName: string;
    function GetShadowRoot: TGpShadowRoot;
    function GetAttributes: TArray<TGpAttr>;
    function GetHidden: Boolean;
    procedure SetHidden(const AValue: Boolean);
    function GetTitle: string;
    procedure SetTitle(const AValue: string);
    function GetLang: string;
    procedure SetLang(const AValue: string);
    function GetDir: string;
    procedure SetDir(const AValue: string);
  public
    constructor Create(const ATagName: string); overload;
    // Parser-facing: tag name kept as given (no lower-casing), explicit
    // namespace/prefix/local name split on ':'.
    constructor Create(const ATagName: string; const ANamespaceURI: string); overload;
    // Element factory (26.b): HTML-namespace known tags dispatch to their
    // TGpHTML* subclass; other tags/namespaces yield a plain TGpElement.
    class function CreateForTag(const ATagName: string;
      const ANamespaceURI: string = ''): TGpElement; static;
    destructor Destroy; override;
    { Bulk attribute assignment for the HTML parser: replaces the whole
      attribute list (records copied). }
    procedure AssignAttributes(const AAttrs: TArray<TGpAttr>);
    function HasAttribute(const AName: string): Boolean;
    function GetAttribute(const AName: string; out AValue: string): Boolean;
    function GetAttributeOrDefault(const AName, ADefault: string): string;
    procedure SetAttribute(const AName, AValue: string);
    procedure RemoveAttribute(const AName: string);
    function HasAttributeNS(const ANamespaceURI, ALocalName: string): Boolean;
    function GetAttributeNS(const ANamespaceURI, ALocalName: string; out AValue: string): Boolean; overload;
    function GetAttributeNS(const ANamespaceURI, ALocalName: string): string; overload;
    procedure SetAttributeNS(const ANamespaceURI, AQualifiedName, AValue: string);
    procedure RemoveAttributeNS(const ANamespaceURI, ALocalName: string);
    // Raw class tokens (whitespace-split, duplicates kept); the public
    // DOMTokenList object is the ClassList property below (29.b).
    function ClassTokens: TArray<string>;
    property ClassList: TGpDOMTokenList read FClassListObj;
    // Live dataset map over data-* attributes (29.a).
    property Dataset: TGpDOMStringMap read FDatasetObj;
    function HasClass(const AClassName: string): Boolean;
    // classList mutation (staged); operates on `class` attr; emits attribute mutation
    procedure AddClass(const AClassName: string);
    procedure RemoveClass(const AClassName: string);
    function ToggleClass(const AClassName: string): Boolean; // returns new presence
    function ReplaceClass(const AOld, ANew: string): Boolean; // False if old absent
    function Matches(const ASelector: string): Boolean;
    function Closest(const ASelector: string): TGpElement; // self or nearest ancestor element
    function QuerySelector(const ASelector: string): TGpElement;    // descendants only
    function QuerySelectorAll(const ASelector: string): TGpElementList; // descendants only
    function GetElementsByTagName(const ATagName: string): TGpHTMLCollection;
    function GetElementsByClassName(const AClassName: string): TGpHTMLCollection;
    property TagName: string read GetTagName;
    // Reflected attributes (26.b; HTMLElement-level reflection staged onto
    // TGpElement — see webidl/MAPPING.md).
    property Id: string read GetId write SetId;
    // The `class` attribute value. Named ClassNameAttr (not ClassName) so it
    // does not hide TObject.ClassName (25.h).
    property ClassNameAttr: string read GetClassNameAttr write SetClassNameAttr;
    property Hidden: Boolean read GetHidden write SetHidden;
    property Title: string read GetTitle write SetTitle;
    property Lang: string read GetLang write SetLang;
    property Dir: string read GetDir write SetDir;
    property Attributes: TArray<TGpAttr> read GetAttributes;
    function AttributesNamedMap: TGpNamedNodeMap; // `attributes` name taken; returns snapshot map
    property Style: TGpCSSStyleDeclaration read FStyleDecl; // CSSOM CSSStyleDeclaration (staged)
    property ShadowRoot: TGpShadowRoot read GetShadowRoot; // nil when unattached or closed
    function HasShadowRoot: Boolean; // attached, including closed roots
    function AttachShadow(const AMode: TGpShadowRootMode = gpShadowOpen): TGpShadowRoot;
    function IsSlotElement: Boolean;
    function AssignedNodes(const AFlatten: Boolean = False): TGpNodeList;
    function AssignedElements(const AFlatten: Boolean = False): TGpElementList;
    procedure AssignSlotNodes(const ANodes: TArray<TGpNode>); // manual slot assignment
    function GetTranslate: Boolean;
    procedure SetTranslate(const AValue: Boolean);
    property Translate: Boolean read GetTranslate write SetTranslate;
    function GetInnerText: string;
    procedure SetInnerText(const AValue: string);
    property InnerText: string read GetInnerText write SetInnerText;
    function GetOuterText: string;
    procedure SetOuterText(const AValue: string);
    property OuterText: string read GetOuterText write SetOuterText;
    function GetInert: Boolean;
    procedure SetInert(const AValue: Boolean);
    property Inert: Boolean read GetInert write SetInert;
    function GetAccessKey: string;
    procedure SetAccessKey(const AValue: string);
    property AccessKey: string read GetAccessKey write SetAccessKey;
    function GetAccessKeyLabel: string;
    property AccessKeyLabel: string read GetAccessKeyLabel;
    function GetDraggable: Boolean;
    procedure SetDraggable(const AValue: Boolean);
    property Draggable: Boolean read GetDraggable write SetDraggable;
    function GetContentEditable: string;
    procedure SetContentEditable(const AValue: string);
    property ContentEditable: string read GetContentEditable write SetContentEditable;
    function GetIsContentEditable: Boolean;
    property IsContentEditable: Boolean read GetIsContentEditable;
    function GetEditContext: TObject;
    procedure SetEditContext(const AValue: TObject);
    property EditContext: TObject read GetEditContext write SetEditContext;
    function GetPopover: string;
    procedure SetPopover(const AValue: string);
    property Popover: string read GetPopover write SetPopover;
    function GetSpellcheck: Boolean;
    procedure SetSpellcheck(const AValue: Boolean);
    property Spellcheck: Boolean read GetSpellcheck write SetSpellcheck;
    function GetInputMode: string;
    procedure SetInputMode(const AValue: string);
    property InputMode: string read GetInputMode write SetInputMode;
    function GetEnterKeyHint: string;
    procedure SetEnterKeyHint(const AValue: string);
    property EnterKeyHint: string read GetEnterKeyHint write SetEnterKeyHint;
    function GetAutocapitalize: string;
    procedure SetAutocapitalize(const AValue: string);
    property Autocapitalize: string read GetAutocapitalize write SetAutocapitalize;
    function GetAutocorrect: Boolean;
    procedure SetAutocorrect(const AValue: Boolean);
    property Autocorrect: Boolean read GetAutocorrect write SetAutocorrect;
    function GetNonce: string;
    procedure SetNonce(const AValue: string);
    property Nonce: string read GetNonce write SetNonce;
    function GetHeadingOffset: Integer;
    procedure SetHeadingOffset(const AValue: Integer);
    property HeadingOffset: Integer read GetHeadingOffset write SetHeadingOffset;
    function GetHeadingReset: Boolean;
    procedure SetHeadingReset(const AValue: Boolean);
    property HeadingReset: Boolean read GetHeadingReset write SetHeadingReset;
    function GetInternals: TObject;
    property Internals: TObject read GetInternals;
    function GetIsFormAssociatedCustomElement: Boolean;
    property IsFormAssociatedCustomElement: Boolean read GetIsFormAssociatedCustomElement;
    function GetContainerTiming: string;
    procedure SetContainerTiming(const AValue: string);
    property ContainerTiming: string read GetContainerTiming write SetContainerTiming;
    function GetContainerTimingIgnore: Boolean;
    procedure SetContainerTimingIgnore(const AValue: Boolean);
    property ContainerTimingIgnore: Boolean read GetContainerTimingIgnore write SetContainerTimingIgnore;
    // ElementOffsetAttributes mixin (CSSOM View): staged until layout
    // geometry is exposed (37/52) — nil/0 for every element.
    function GetOffsetParent: TGpElement;
    property OffsetParent: TGpElement read GetOffsetParent;
    function GetOffsetTop: Integer;
    property OffsetTop: Integer read GetOffsetTop;
    function GetOffsetLeft: Integer;
    property OffsetLeft: Integer read GetOffsetLeft;
    function GetOffsetWidth: Integer;
    property OffsetWidth: Integer read GetOffsetWidth;
    function GetOffsetHeight: Integer;
    property OffsetHeight: Integer read GetOffsetHeight;
    // TouchEventHandlers mixin: IDL event-handler attributes need JS
    // function values (46); staged as opaque nil-holding slots.
    property OnTouchStart: TObject read FOnTouchStart write FOnTouchStart;
    property OnTouchEnd: TObject read FOnTouchEnd write FOnTouchEnd;
    property OnTouchMove: TObject read FOnTouchMove write FOnTouchMove;
    property OnTouchCancel: TObject read FOnTouchCancel write FOnTouchCancel;
    procedure Click();
    function AttachInternals(): TObject;
    procedure ShowPopover(AOptions: TObject = nil);
    procedure HidePopover();
    function TogglePopover(AOptions: Boolean = False): Boolean;
  end;


// CSSStyleDeclaration (29.c): backed by the Gp.Css declaration parser
  // (TGpCss.ParseDeclarations handles !important and error recovery).
  // Element-bound instances read/write the element's `style` attribute
  // (mutations emit `attributes` records via SetAttribute/RemoveAttribute);
  // the Gp.Css rule-bound subclass overrides ReadText/WriteText.
  // Shorthand components (margin/padding/border-*/overflow longhands) are
  // resolved on read from the shorthand declaration (explicit longhand
  // wins); removing a component expands the remaining sides. CssText
  // reads return the raw attribute text for element-bound objects
  // (serialization normalization is step 33.d).
  TGpCSSStyleDeclaration = class
  private
    FElement: TGpElement; // non-owning; nil when rule/computed-bound
    function GetCssText: string;
    procedure SetCssText(const AValue: string);
    function GetLength: Integer;
  protected
    function ReadText: string; virtual;
    procedure WriteText(const AText: string); virtual;
  public
    constructor Create(AElement: TGpElement);
    function GetPropertyValue(const AName: string): string;   // '' when absent
    function GetPropertyPriority(const AName: string): string; // 'important' or ''
    procedure SetProperty(const AName, AValue: string; const APriority: string = '');
    function RemoveProperty(const AName: string): string; // previous value or ''
    function Item(AIndex: Integer): string; // property name at index, '' out of range
    property Length: Integer read GetLength;
    property CssText: string read GetCssText write SetCssText;
  end;

  // Read-only computed style (29.e): live snapshot refreshed from
  // Gp.Style when the global mutation serial moved since the last read
  // (27.c invalidation); writes are staged no-ops. Caller-owned; the
  // element must outlive it.
  TGpComputedStyleDeclaration = class(TGpCSSStyleDeclaration)
  private
    FDocument: TGpDocument; // non-owning
    FCacheText: string;
    FCacheSerial: UInt64;
    FCacheCssSerial: UInt64;
    FCacheValid: Boolean;
    procedure Refresh;
  protected
    function ReadText: string; override;
    procedure WriteText(const AText: string); override;
  public
    constructor Create(ADocument: TGpDocument; AElement: TGpElement);
  end;

  // Live list of the document's stylesheets (29.d): <style> elements in
  // document order, rebuilt (reusing cached sheet objects per element,
  // re-parsing when the element text changed) on each access. Items are
  // TGpCssStyleSheet objects (Gp.Css) owned by the document — declared
  // as TObject here because Gp.Dom's interface cannot reference Gp.Css;
  // cast to TGpCssStyleSheet to use the CSSOM API.
  TGpStyleSheetList = class
  private
    FDocument: TGpDocument; // non-owning
    function GetLength: Integer;
    function GetItem(AIndex: Integer): TObject;
  public
    constructor Create(ADocument: TGpDocument);
    function Item(AIndex: Integer): TObject; inline;
    property Length: Integer read GetLength;
    property Items[AIndex: Integer]: TObject read GetItem; default;
  end;

  TGpTemplateElement = class(TGpElement)
  private
    FContent: TGpDocumentFragment;
  public
    constructor Create;
    destructor Destroy; override;
    property Content: TGpDocumentFragment read FContent;
    function GetHtmlFor: string;
    procedure SetHtmlFor(const AValue: string);
    property HtmlFor: string read GetHtmlFor write SetHtmlFor;
    function GetShadowRootMode: string;
    procedure SetShadowRootMode(const AValue: string);
    property ShadowRootMode: string read GetShadowRootMode write SetShadowRootMode;
    function GetShadowRootDelegatesFocus: Boolean;
    procedure SetShadowRootDelegatesFocus(const AValue: Boolean);
    property ShadowRootDelegatesFocus: Boolean read GetShadowRootDelegatesFocus write SetShadowRootDelegatesFocus;
    function GetShadowRootClonable: Boolean;
    procedure SetShadowRootClonable(const AValue: Boolean);
    property ShadowRootClonable: Boolean read GetShadowRootClonable write SetShadowRootClonable;
    function GetShadowRootSerializable: Boolean;
    procedure SetShadowRootSerializable(const AValue: Boolean);
    property ShadowRootSerializable: Boolean read GetShadowRootSerializable write SetShadowRootSerializable;
    function GetShadowRootReferenceTarget: string;
    procedure SetShadowRootReferenceTarget(const AValue: string);
    property ShadowRootReferenceTarget: string read GetShadowRootReferenceTarget write SetShadowRootReferenceTarget;
    function GetShadowRootSlotAssignment: string;
    procedure SetShadowRootSlotAssignment(const AValue: string);
    property ShadowRootSlotAssignment: string read GetShadowRootSlotAssignment write SetShadowRootSlotAssignment;
    function GetShadowRootCustomElementRegistry: string;
    procedure SetShadowRootCustomElementRegistry(const AValue: string);
    property ShadowRootCustomElementRegistry: string read GetShadowRootCustomElementRegistry write SetShadowRootCustomElementRegistry;
  end;

  // @import loader hook (30.b): embedder supplies CSS text for an
  // already-resolved absolute URL (e.g. backed by Gp.Loader).
  TGpImportResult = record
    Ok: Boolean;
    Text: string;
  end;

  TGpImportResolver = reference to function(const AUrl: string): TGpImportResult;

  TGpDocumentMode = (gpDocNoQuirks, gpDocLimitedQuirks, gpDocQuirks);

  TGpReadyState = (gpReadyLoading, gpReadyInteractive, gpReadyComplete);

  TGpDocument = class(TGpNode)
  private
    FScriptingEnabled: Boolean;
    FMode: TGpDocumentMode;
    FReadyState: TGpReadyState;
    FURL: string;
    FWindow: TGpEventTarget; // lazily created window event target (28.d)
    FPendingNavigationUrl: string; // staged navigation sink (28.e; real navigation is 49)
    FStyleSheetsList: TGpStyleSheetList; // owned live list (29.d)
    // Sheet cache parallel arrays; sheets are TGpCssStyleSheet (Gp.Css,
    // referenced as TObject here — see TGpStyleSheetList).
    FCachedSheetElements: TArray<TGpElement>;
    FCachedSheets: TArray<TObject>;
    FCachedSheetSources: TArray<string>;
    FImportResolver: TGpImportResolver; // nil = @import unresolved (30.b)
    function GetWindowTarget: TGpEventTarget;
    function GetStyleSheetsList: TGpStyleSheetList;
    procedure EnsureStyleSheets; // rebuilds the <style> sheet cache (29.d)
    function GetDocumentElement: TGpElement;
    function GetHead: TGpElement;
    function GetBody: TGpElement;
    procedure SetBody(const AValue: TGpElement);
    function GetTitle: string;
    procedure SetTitle(const AValue: string);
    function GetBaseURI: string;
  public
    constructor Create;
    destructor Destroy; override;
    class function Parse(const AHtml: string): TGpDocument; overload; static;
    class function Parse(const AHtml: string; const AScriptingEnabled: Boolean): TGpDocument; overload; static;
    class function FromHtml(const AHtml: string): TGpDocument; static; inline;
    function GetElementById(const AId: string): TGpElement;
    function QuerySelector(const ASelector: string): TGpElement;
    function QuerySelectorAll(const ASelector: string): TGpElementList;
    function GetElementsByTagName(const ATagName: string): TGpHTMLCollection;
    function GetElementsByClassName(const AClassName: string): TGpHTMLCollection;
    function CreateElement(const ATagName: string): TGpElement;
    function CreateElementNS(const ANamespaceURI, AQualifiedName: string): TGpElement;
    function CreateTextNode(const AData: string): TGpText;
    function CreateComment(const AData: string): TGpComment;
    function CreateCDATASection(const AData: string): TGpCData;
    function CreateProcessingInstruction(const ATarget: string; const AData: string = ''): TGpProcessingInstruction;
    function CreateDocumentFragment: TGpDocumentFragment;
    function CreateRange: TGpRange;
    function CreateNodeIterator(ARoot: TGpNode; AWhatToShow: Cardinal = GP_SHOW_ALL; AFilter: TGpNodeFilter = nil): TGpNodeIterator;
    function CreateTreeWalker(ARoot: TGpNode; AWhatToShow: Cardinal = GP_SHOW_ALL; AFilter: TGpNodeFilter = nil): TGpTreeWalker;
    // <style> element stylesheets in document order (29.d).
    property StyleSheets: TGpStyleSheetList read GetStyleSheetsList;
    // Computed style for AElement via Gp.Style over this document's
    // sheets (29.e); APseudo staged (ignored — pseudo cascade is 31.b).
    function GetComputedStyle(AElement: TGpElement; const APseudo: string = ''): TGpComputedStyleDeclaration;
    // @import resolver used when (re)building <style> sheets (30.b);
    // assign before first StyleSheets/computed-style access.
    property ImportResolver: TGpImportResolver read FImportResolver write FImportResolver;
    { Parser-facing: called by the tree builder when parsing finishes.
      DocumentElement/Title/Head/Body are computed live, so this is a no-op. }
    procedure FinishParsing;
    property DocumentElement: TGpElement read GetDocumentElement;
    property Head: TGpElement read GetHead;
    property Body: TGpElement read GetBody write SetBody;
    property Title: string read GetTitle write SetTitle;
    property ReadyState: TGpReadyState read FReadyState write FReadyState;
    property URL: string read FURL write FURL;
    property BaseURI: string read GetBaseURI;
    // Whether scripting is enabled for this document (set by the parser;
    // drives <noscript> parsing/serialization). False for a fresh document.
    property ScriptingEnabled: Boolean read FScriptingEnabled write FScriptingEnabled;
    // Document mode from the DOCTYPE (set by the parser; drives quirks-mode
    // CSS selector matching). No-quirks for a fresh document.
    property Mode: TGpDocumentMode read FMode write FMode;
    // Window event target at the top of every dispatch path in this
    // document (28.d; lazily created, document-owned).
    property WindowTarget: TGpEventTarget read GetWindowTarget;
    // Staged navigation sink: activation behavior (anchor click, form
    // submission) records the resolved URL here until browsing-context
    // navigation exists (49).
    property PendingNavigationUrl: string read FPendingNavigationUrl write FPendingNavigationUrl;
  end;

  TGpDom = record
  public
    class function Parse(const AHtml: string): TGpDocument; static; inline;
    class function Matches(const AElement: TGpElement; const ASelector: string): Boolean; static;
    class function QuerySelector(const ARoot: TGpNode; const ASelector: string): TGpElement; static;
    class function QuerySelectorAll(const ARoot: TGpNode; const ASelector: string): TGpElementList; static;
  end;

type
  // Synchronous invalidation hook (27.c): fired at mutation time (unlike
  // MutationObserver delivery) with the mutated node and record kind.
  // Style/layout register here to drop caches; polls via TGpNode
  // StyleDirty/LayoutDirty remain available for lazy consumers.
  TGpDomInvalidationHook = reference to procedure(ATarget: TGpNode; AKind: TGpMutationType);

// Shared default event loop for observers created without one; created
// lazily, freed at unit finalization. Pump it to deliver records.
function GpDefaultEventLoop: TGpEventLoop;

// Global mutation serial (bumped by every DOM mutation; 27.c). Style /
// layout consumers can key whole-tree caches on it.
function GpDomMutationSerial: UInt64;

function GpRegisterDomInvalidationHook(AHook: TGpDomInvalidationHook): Integer;
procedure GpUnregisterDomInvalidationHook(AId: Integer);

implementation

uses
  Gp.Css, // selector engine + declaration parser; Gp.Css interface uses Gp.Dom (implementation-level cycle)
  Gp.Style, // computed style for getComputedStyle (29.e)
  Gp.Html.TreeBuilder, // direct Dom building for Parse/fragment parsing (PLAN 23.g)
  Gp.Url, // URL resolution for reflected href/src and document baseURI (26.b/26.c)
  Gp.Dom.HtmlElements; // TGpHTML* element classes + tag factory (26.d: interface uses Gp.Dom)

// ---------- mutation observation ----------

var
  GMutationObservers: TArray<TGpMutationObserver> = nil;
  GMutationSerial: UInt64 = 0; // bumped on any mutation; invalidates live-collection snapshots
  GDefaultEventLoop: TGpEventLoop = nil;
  // Nodes detached by Clear whose removal records are still pending;
  // owned by those records and freed when no queue references them (27.b).
  GRetainedDetached: TGpNodeList = nil;
  GInvalidationHooks: TArray<TGpDomInvalidationHook> = nil;
  GInvalidationHookIds: TArray<Integer> = nil;
  GNextInvalidationHookId: Integer = 0;

procedure RetainDetachedNodes(const AList: TGpNodeList); forward;
procedure UnretainDetachedNode(ANode: TGpNode); forward;
procedure ReleaseRetainedDetached; forward;
procedure ScrubPendingRecordsForNode(ANode: TGpNode); forward;
procedure NotifyDomInvalidation(ATarget: TGpNode; AKind: TGpMutationType); forward;

procedure BumpMutation; inline;
begin
  Inc(GMutationSerial);
end;

function GpDefaultEventLoop: TGpEventLoop;
begin
  if GDefaultEventLoop = nil then
    GDefaultEventLoop := TGpEventLoop.Create;
  Result := GDefaultEventLoop;
end;

function GpDomMutationSerial: UInt64;
begin
  Result := GMutationSerial;
end;

function GpRegisterDomInvalidationHook(AHook: TGpDomInvalidationHook): Integer;
begin
  Inc(GNextInvalidationHookId);
  Result := GNextInvalidationHookId;
  SetLength(GInvalidationHooks, System.Length(GInvalidationHooks) + 1);
  SetLength(GInvalidationHookIds, System.Length(GInvalidationHookIds) + 1);
  GInvalidationHooks[High(GInvalidationHooks)] := AHook;
  GInvalidationHookIds[High(GInvalidationHookIds)] := Result;
end;

procedure GpUnregisterDomInvalidationHook(AId: Integer);
var
  I, K: Integer;
begin
  for I := 0 to System.Length(GInvalidationHookIds) - 1 do
    if GInvalidationHookIds[I] = AId then
    begin
      for K := I to System.Length(GInvalidationHookIds) - 2 do
      begin
        GInvalidationHooks[K] := GInvalidationHooks[K + 1];
        GInvalidationHookIds[K] := GInvalidationHookIds[K + 1];
      end;
      SetLength(GInvalidationHooks, System.Length(GInvalidationHooks) - 1);
      SetLength(GInvalidationHookIds, System.Length(GInvalidationHookIds) - 1);
      Exit;
    end;
end;

procedure NotifyDomInvalidation(ATarget: TGpNode; AKind: TGpMutationType);
var
  N: TGpNode;
  Hooks: TArray<TGpDomInvalidationHook>;
  H: TGpDomInvalidationHook;
begin
  N := ATarget;
  while N <> nil do
  begin
    N.FStyleDirty := True;
    N.FLayoutDirty := True;
    N := N.Parent;
  end;
  if System.Length(GInvalidationHooks) = 0 then
    Exit;
  Hooks := Copy(GInvalidationHooks);
  for H in Hooks do
  begin
    try
      if Assigned(H) then
        H(ATarget, AKind);
    except
    end; // no exception across the invalidation boundary
  end;
end;

// ---------- shadow slots (25.f) ----------
// Assignment is recomputed on demand (find-a-slot / find-slottables) and
// refreshed after mutations by comparing each slot's assigned list with its
// cached list; a change dispatches slotchange synchronously (the spec queues
// it in a microtask with the signal slots — staged; MutationObserver itself
// queues on the microtask queue since step 27.a).

var
  GSlotHosts: TArray<TGpElement> = nil; // hosts queued for assignment refresh
  GSlotRefreshRunning: Boolean = False;
  GSlotSuppressDepth: Integer = 0;

function IsSlotElementNode(N: TGpNode): Boolean;
begin
  // `is TGpElement` matters: plain TGpNode objects with element kind exist
  // (tests construct them), and TGpElement-only fields must not be read
  // through them.
  Result := (N <> nil) and (N is TGpElement) and
    ((N.NamespaceURI = '') or (N.NamespaceURI = 'http://www.w3.org/1999/xhtml')) and
    SameText(N.Name, 'slot');
end;

function ShadowRootOfNode(N: TGpNode): TGpShadowRoot;
begin
  Result := nil;
  if N is TGpElement then
    Result := TGpElement(N).FShadowRoot;
end;

function SlotNameOf(N: TGpNode): string;
begin
  Result := TGpElement(N).GetAttributeOrDefault('name', '');
end;

function IsSlottableNode(N: TGpNode): Boolean;
begin
  Result := (N <> nil) and (N.Kind in [gpNodeElement, gpNodeText, gpNodeCData]);
end;

function SlottableNameOf(N: TGpNode): string;
begin
  Result := '';
  if N is TGpElement then
    Result := TGpElement(N).GetAttributeOrDefault('slot', '');
end;

function NodeListContains(const AList: TGpNodeList; const ANode: TGpNode): Boolean;
begin
  for var X in AList do
    if X = ANode then
      Exit(True);
  Result := False;
end;

procedure CollectSlotElements(const ARoot: TGpNode; var AList: TArray<TGpElement>);
begin
  if ARoot = nil then
    Exit;
  for var C in ARoot.ChildNodes do
  begin
    if IsSlotElementNode(C) then
    begin
      SetLength(AList, System.Length(AList) + 1);
      AList[High(AList)] := TGpElement(C);
    end;
    CollectSlotElements(C, AList);
  end;
end;

function SlotsOfShadow(const ASR: TGpShadowRoot): TArray<TGpElement>;
begin
  Result := nil;
  CollectSlotElements(ASR, Result);
end;

// WHATWG "find a slot": AOpen gates closed shadow roots (assignedSlot getter).
function FindSlotForNode(const ANode: TGpNode; const AOpen: Boolean): TGpElement;
var
  P: TGpNode;
  SR: TGpShadowRoot;
  Wanted: string;
begin
  Result := nil;
  if not IsSlottableNode(ANode) then
    Exit;
  P := ANode.Parent;
  if (P = nil) or (P.Kind <> gpNodeElement) then
    Exit;
  SR := ShadowRootOfNode(P);
  if SR = nil then
    Exit;
  if AOpen and (SR.FMode <> gpShadowOpen) then
    Exit;
  if SR.FSlotAssignment = gpSlotAssignmentManual then
  begin
    for var S in SlotsOfShadow(SR) do
      if NodeListContains(S.FManualAssignedNodes, ANode) then
        Exit(S);
    Exit;
  end;
  Wanted := SlottableNameOf(ANode);
  for var S in SlotsOfShadow(SR) do
    if SlotNameOf(S) = Wanted then
      Exit(S);
end;

// WHATWG "find slottables" for a slot.
function FindSlottablesForSlot(const ASlot: TGpElement): TGpNodeList;
var
  R, Host: TGpNode;
  SR: TGpShadowRoot;
begin
  Result := nil;
  R := ASlot.Root;
  if not (R is TGpShadowRoot) then
    Exit;
  SR := TGpShadowRoot(R);
  Host := SR.FContextElement;
  if Host = nil then
    Exit;
  if SR.FSlotAssignment = gpSlotAssignmentManual then
  begin
    for var N in ASlot.FManualAssignedNodes do
      if N.Parent = Host then
      begin
        SetLength(Result, System.Length(Result) + 1);
        Result[High(Result)] := N;
      end;
    Exit;
  end;
  for var C in Host.ChildNodes do
    if IsSlottableNode(C) and (FindSlotForNode(C, False) = ASlot) then
    begin
      SetLength(Result, System.Length(Result) + 1);
      Result[High(Result)] := C;
    end;
end;

// WHATWG "find flattened slottables" for a slot.
function FlattenSlotList(const ASlot: TGpElement): TGpNodeList;
var
  L, Sub: TGpNodeList;
begin
  Result := nil;
  if not (ASlot.Root is TGpShadowRoot) then
    Exit;
  L := FindSlottablesForSlot(ASlot);
  if System.Length(L) = 0 then
  begin
    SetLength(L, ASlot.ChildCount);
    for var I := 0 to ASlot.ChildCount - 1 do
      L[I] := ASlot.Child[I];
  end;
  for var N in L do
  begin
    if IsSlotElementNode(N) and (N.Root is TGpShadowRoot) then
    begin
      Sub := FlattenSlotList(TGpElement(N));
      for var X in Sub do
      begin
        SetLength(Result, System.Length(Result) + 1);
        Result[High(Result)] := X;
      end;
    end
    else
    begin
      SetLength(Result, System.Length(Result) + 1);
      Result[High(Result)] := N;
    end;
  end;
end;

function SameNodeSequence(const A, B: TGpNodeList): Boolean;
begin
  if System.Length(A) <> System.Length(B) then
    Exit(False);
  for var I := 0 to High(A) do
    if A[I] <> B[I] then
      Exit(False);
  Result := True;
end;

procedure RefreshHostSlots(const AHost: TGpElement);
var
  SR: TGpShadowRoot;
  Ev: TGpEvent;
  NewList: TGpNodeList;
begin
  if (AHost = nil) or AHost.FDestroying then
    Exit;
  SR := AHost.FShadowRoot;
  if (SR = nil) or SR.FDestroying then
    Exit;
  for var S in SlotsOfShadow(SR) do
  begin
    if S.FDestroying then
      Continue;
    NewList := FindSlottablesForSlot(S);
    if not SameNodeSequence(NewList, S.FAssignedNodes) then
    begin
      S.FAssignedNodes := Copy(NewList);
      Ev := TGpEvent.Create('slotchange', True, False, False);
      try
        S.DispatchEvent(Ev);
      finally
        Ev.Free;
      end;
    end;
  end;
end;

procedure DrainSlotHosts; forward;

procedure QueueSlotHost(const AHost: TGpElement);
begin
  if AHost = nil then
    Exit;
  for var H in GSlotHosts do
    if H = AHost then
      Exit;
  SetLength(GSlotHosts, System.Length(GSlotHosts) + 1);
  GSlotHosts[High(GSlotHosts)] := AHost;
end;

procedure DrainSlotHosts;
var
  H: TGpElement;
begin
  if GSlotRefreshRunning or (GSlotSuppressDepth > 0) then
    Exit;
  GSlotRefreshRunning := True;
  try
    while System.Length(GSlotHosts) > 0 do
    begin
      H := GSlotHosts[0];
      for var I := 0 to System.Length(GSlotHosts) - 2 do
        GSlotHosts[I] := GSlotHosts[I + 1];
      SetLength(GSlotHosts, System.Length(GSlotHosts) - 1);
      RefreshHostSlots(H);
    end;
  finally
    GSlotRefreshRunning := False;
  end;
end;

// Queue a slot-assignment refresh for every shadow host a mutation of
// ATarget can affect: the host of the shadow tree containing the target,
// the target itself if it is a host, and the target's parent if it is one.
procedure QueueSlotRefreshForTarget(const ATarget: TGpNode);
var
  R, P: TGpNode;
begin
  if (ATarget = nil) or ATarget.FDestroying then
    Exit;
  R := ATarget.Root;
  if R is TGpShadowRoot then
    QueueSlotHost(TGpElement(TGpShadowRoot(R).FContextElement));
  if ShadowRootOfNode(ATarget) <> nil then
    QueueSlotHost(TGpElement(ATarget));
  P := ATarget.Parent;
  if ShadowRootOfNode(P) <> nil then
    QueueSlotHost(TGpElement(P));
  DrainSlotHosts;
end;

procedure SlotRefreshBegin;
begin
  Inc(GSlotSuppressDepth);
end;

procedure SlotRefreshEnd;
begin
  Dec(GSlotSuppressDepth);
  DrainSlotHosts;
end;

procedure SplitQualifiedName(const AName: string; out APrefix, ALocalName: string);
var
  Colon: Integer;
begin
  Colon := Pos(':', AName);
  if Colon = 0 then
  begin
    APrefix := '';
    ALocalName := AName;
  end
  else
  begin
    APrefix := Copy(AName, 1, Colon - 1);
    ALocalName := Copy(AName, Colon + 1, MaxInt);
  end;
end;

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

function TGpMutationDeliveryState.GetObserver: TObject;
begin
  Result := FObserver;
end;

procedure TGpMutationDeliveryState.SetObserver(AObserver: TObject);
begin
  FObserver := AObserver;
end;

function TGpMutationDeliveryState.GetAlive: Boolean;
begin
  Result := FAlive;
end;

procedure TGpMutationDeliveryState.SetAlive(AValue: Boolean);
begin
  FAlive := AValue;
end;

procedure TGpMutationObserver.SetupCommon(AEventLoop: TGpEventLoop);
begin
  FTargets := nil;
  FInits := nil;
  FQueue := nil;
  FEventLoop := AEventLoop;
  FDeliveryScheduled := False;
  FDeliveryState := TGpMutationDeliveryState.Create;
  FDeliveryState.Observer := Self;
  FDeliveryState.Alive := True;
  SetLength(GMutationObservers, System.Length(GMutationObservers) + 1);
  GMutationObservers[High(GMutationObservers)] := Self;
end;

constructor TGpMutationObserver.Create(ACallback: TGpMutationCallback; AEventLoop: TGpEventLoop);
begin
  inherited Create;
  FCallback := ACallback;
  FCallbackList := nil;
  SetupCommon(AEventLoop);
end;

constructor TGpMutationObserver.Create(ACallback: TGpMutationCallbackList; AEventLoop: TGpEventLoop);
begin
  inherited Create;
  FCallback := nil;
  FCallbackList := ACallback;
  SetupCommon(AEventLoop);
end;

destructor TGpMutationObserver.Destroy;
var
  I, K: Integer;
begin
  Disconnect;
  if FDeliveryState <> nil then
  begin
    FDeliveryState.Alive := False;
    FDeliveryState.Observer := nil;
  end;
  FCallback := nil;
  FCallbackList := nil;
  FDeliveryState := nil;
  for I := High(GMutationObservers) downto 0 do
    if GMutationObservers[I] = Self then
    begin
      for K := I to System.Length(GMutationObservers) - 2 do
        GMutationObservers[K] := GMutationObservers[K + 1];
      SetLength(GMutationObservers, System.Length(GMutationObservers) - 1);
    end;
  inherited Destroy;
end;

procedure TGpMutationObserver.Disconnect;
begin
  // Clears all observations and pending records (WHATWG); observer stays
  // registered and can Observe again; only Destroy unregisters it.
  FTargets := nil;
  FInits := nil;
  FQueue := nil;
  ReleaseRetainedDetached;
end;

function TGpMutationObserver.GetPendingRecordCount: Integer;
begin
  Result := System.Length(FQueue);
end;

procedure TGpMutationObserver.QueueRecord(const ARecord: TGpMutationRecord);
begin
  SetLength(FQueue, System.Length(FQueue) + 1);
  FQueue[High(FQueue)] := ARecord;
  ScheduleDelivery;
end;

procedure TGpMutationObserver.ScheduleDelivery;
var
  State: IGpMutationDeliveryState;
  Loop: TGpEventLoop;
begin
  if FDeliveryScheduled then
    Exit;
  FDeliveryScheduled := True;
  State := FDeliveryState;
  Loop := FEventLoop;
  if Loop = nil then
    Loop := GpDefaultEventLoop;
  Loop.QueueMicrotask(
    procedure
    begin
      if State.Alive then
        TGpMutationObserver(State.Observer).DeliverPendingRecords;
    end);
end;

function TGpMutationObserver.TakeRecords: TGpMutationRecords;
var
  R: TGpMutationRecord;
  N: TGpNode;
begin
  Result := FQueue;
  FQueue := nil;
  // Clear-retained nodes in the returned records are now caller-owned.
  for R in Result do
  begin
    for N in R.AddedNodes do
      UnretainDetachedNode(N);
    for N in R.RemovedNodes do
      UnretainDetachedNode(N);
  end;
end;

procedure TGpMutationObserver.DeliverPendingRecords;
var
  Records: TGpMutationRecords;
  R: TGpMutationRecord;
begin
  FDeliveryScheduled := False;
  Records := FQueue;
  FQueue := nil;
  if System.Length(Records) = 0 then
    Exit;
  try
    try
      if Assigned(FCallbackList) then
        FCallbackList(Records, Self)
      else if Assigned(FCallback) then
        for R in Records do
          FCallback(R, Self);
    except
    end; // no exception crosses the async (microtask) boundary
  finally
    ReleaseRetainedDetached;
  end;
end;

procedure TGpMutationObserver.Observe(ATarget: TGpNode; const AOptions: TGpMutationObserverInit);
var
  I, N: Integer;
begin
  if ATarget = nil then
    Exit;
  // re-observing a target replaces its options (DOM semantic)
  for I := 0 to System.Length(FTargets) - 1 do
    if FTargets[I] = ATarget then
    begin
      FInits[I] := AOptions;
      Exit;
    end;
  N := System.Length(FTargets);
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

function NodeContains(AContainer, ANode: TGpNode): Boolean; inline;
begin
  Result := (AContainer <> nil) and IsSelfOrAncestor(ANode, AContainer);
end;

function RootOf(ANode: TGpNode): TGpNode;
begin
  Result := ANode;
  if Result = nil then
    Exit;
  while Result.Parent <> nil do
    Result := Result.Parent;
end;

function RootOwnerDocument(ANode: TGpNode): TGpDocument;
var
  Root: TGpNode;
begin
  Result := nil;
  if ANode = nil then
    Exit;
  if ANode.Kind = gpNodeDocument then
    Exit(TGpDocument(ANode));
  Root := RootOf(ANode);
  if (Root <> nil) and (Root.Kind = gpNodeDocument) then
    Result := TGpDocument(Root)
  else if Root <> nil then
    Result := Root.FOwnerDocument
  else
    Result := ANode.FOwnerDocument;
end;

procedure SetOwnerDocumentRecursive(ANode: TGpNode; ADocument: TGpDocument);
var
  C: TGpNode;
begin
  if ANode = nil then
    Exit;
  ANode.FOwnerDocument := ADocument;
  for C in ANode.ChildNodes do
    SetOwnerDocumentRecursive(C, ADocument);
  if ANode is TGpTemplateElement then
    SetOwnerDocumentRecursive(TGpTemplateElement(ANode).FContent, ADocument);
  if (ANode is TGpElement) and (TGpElement(ANode).FShadowRoot <> nil) then
    SetOwnerDocumentRecursive(TGpElement(ANode).FShadowRoot, ADocument);
end;

procedure UnregisterObservedTarget(ATarget: TGpNode);
var
  O: TGpMutationObserver;
  I, K: Integer;
begin
  for O in GMutationObservers do
  begin
    I := 0;
    while I < System.Length(O.FTargets) do
      if O.FTargets[I] = ATarget then
      begin
        for K := I to System.Length(O.FTargets) - 2 do
        begin
          O.FTargets[K] := O.FTargets[K + 1];
          O.FInits[K] := O.FInits[K + 1];
        end;
        SetLength(O.FTargets, System.Length(O.FTargets) - 1);
        SetLength(O.FInits, System.Length(O.FInits) - 1);
      end
      else
        Inc(I);
  end;
end;

function AttributeFilterMatch(const Filter: TArray<string>; const AName: string): Boolean;
var
  F: string;
begin
  if System.Length(Filter) = 0 then
    Exit(True);
  for F in Filter do
    if SameText(F, AName) then
      Exit(True);
  Result := False;
end;

procedure RetainDetachedNodes(const AList: TGpNodeList);
var
  N: TGpNode;
begin
  for N in AList do
    if (N <> nil) and not NodeListContains(GRetainedDetached, N) then
    begin
      SetLength(GRetainedDetached, System.Length(GRetainedDetached) + 1);
      GRetainedDetached[High(GRetainedDetached)] := N;
    end;
end;

procedure UnretainDetachedNode(ANode: TGpNode);
var
  I, K: Integer;
begin
  for I := 0 to System.Length(GRetainedDetached) - 1 do
    if GRetainedDetached[I] = ANode then
    begin
      for K := I to System.Length(GRetainedDetached) - 2 do
        GRetainedDetached[K] := GRetainedDetached[K + 1];
      SetLength(GRetainedDetached, System.Length(GRetainedDetached) - 1);
      Exit;
    end;
end;

function NodeReferencedByPendingRecords(ANode: TGpNode): Boolean;
var
  O: TGpMutationObserver;
  R: TGpMutationRecord;
begin
  for O in GMutationObservers do
    for R in O.FQueue do
    begin
      if (R.Target = ANode) or (R.PreviousSibling = ANode) or (R.NextSibling = ANode) then
        Exit(True);
      if NodeListContains(R.AddedNodes, ANode) or NodeListContains(R.RemovedNodes, ANode) then
        Exit(True);
    end;
  Result := False;
end;

procedure ReleaseRetainedDetached;
var
  N, Found: TGpNode;
begin
  // Free one node at a time and rescan: freeing a subtree root also frees
  // descendants and scrubs the retained list / pending queues.
  repeat
    Found := nil;
    for N in GRetainedDetached do
      if (N.Parent = nil) and not NodeReferencedByPendingRecords(N) then
      begin
        Found := N;
        Break;
      end;
    if Found = nil then
      Exit;
    UnretainDetachedNode(Found);
    Found.Free;
  until False;
end;

function FilterNodeList(const AList: TGpNodeList; AExcluded: TGpNode): TGpNodeList;
var
  N: TGpNode;
begin
  Result := nil;
  for N in AList do
    if N <> AExcluded then
    begin
      SetLength(Result, System.Length(Result) + 1);
      Result[High(Result)] := N;
    end;
end;

procedure ScrubPendingRecordsForNode(ANode: TGpNode);
var
  O: TGpMutationObserver;
  R, Kept: TGpMutationRecord;
  NewQueue: TGpMutationRecords;
begin
  UnretainDetachedNode(ANode);
  for O in GMutationObservers do
  begin
    if System.Length(O.FQueue) = 0 then
      Continue;
    NewQueue := nil;
    for R in O.FQueue do
    begin
      if R.Target = ANode then
        Continue; // record about a destroyed target is dropped
      Kept := R;
      Kept.AddedNodes := FilterNodeList(R.AddedNodes, ANode);
      Kept.RemovedNodes := FilterNodeList(R.RemovedNodes, ANode);
      if Kept.PreviousSibling = ANode then
        Kept.PreviousSibling := nil;
      if Kept.NextSibling = ANode then
        Kept.NextSibling := nil;
      if (Kept.MutationType = gpMutationChildList) and (System.Length(Kept.AddedNodes) = 0) and
         (System.Length(Kept.RemovedNodes) = 0) and ((System.Length(R.AddedNodes) > 0) or (System.Length(R.RemovedNodes) > 0)) then
        Continue; // childList record emptied by scrubbing
      SetLength(NewQueue, System.Length(NewQueue) + 1);
      NewQueue[High(NewQueue)] := Kept;
    end;
    O.FQueue := NewQueue;
  end;
end;

// Queues one record copy per matching observer (old-value inclusion is
// per-observer) and schedules microtask delivery. Returns how many
// observers queued the record (Clear uses this for its retention rule).
function QueueMutationRecord(const ARecord: TGpMutationRecord): Integer;
var
  Snapshot: TArray<TGpMutationObserver>;
  O: TGpMutationObserver;
  I: Integer;
  Init: TGpMutationObserverInit;
  Emitted: TGpMutationRecord;
  Matched: Boolean;
begin
  Result := 0;
  if System.Length(GMutationObservers) = 0 then
    Exit;
  Snapshot := Copy(GMutationObservers);
  for O in Snapshot do
  begin
    Matched := False;
    for I := 0 to System.Length(O.FTargets) - 1 do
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
    O.QueueRecord(Emitted);
    Inc(Result);
  end;
end;

function EmitChildListMulti(const ATarget: TGpNode; const AAdded, ARemoved: TGpNodeList;
  const APrev, ANext: TGpNode): Integer;
var
  R: TGpMutationRecord;
begin
  BumpMutation;
  Result := 0;
  if ATarget.FDestroying then
    Exit;
  R.MutationType := gpMutationChildList;
  R.Target := ATarget;
  R.AddedNodes := Copy(AAdded);
  R.RemovedNodes := Copy(ARemoved);
  R.PreviousSibling := APrev;
  R.NextSibling := ANext;
  R.AttributeName := '';
  R.HasOldValue := False;
  R.OldValue := '';
  Result := QueueMutationRecord(R);
  NotifyDomInvalidation(ATarget, gpMutationChildList);
  QueueSlotRefreshForTarget(ATarget);
end;

procedure EmitChildList(const ATarget, AAdded, ARemoved, APrev, ANext: TGpNode);
var
  Added, Removed: TGpNodeList;
begin
  Added := nil;
  Removed := nil;
  if AAdded <> nil then
  begin
    SetLength(Added, 1);
    Added[0] := AAdded;
  end;
  if ARemoved <> nil then
  begin
    SetLength(Removed, 1);
    Removed[0] := ARemoved;
  end;
  EmitChildListMulti(ATarget, Added, Removed, APrev, ANext);
end;

procedure EmitAttribute(const ATarget: TGpNode; const AName, AOldValue: string; AHasOldValue: Boolean);
var
  R: TGpMutationRecord;
begin
  BumpMutation;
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
  QueueMutationRecord(R);
  NotifyDomInvalidation(ATarget, gpMutationAttributes);
  QueueSlotRefreshForTarget(ATarget);
end;

procedure EmitCharacterData(const ATarget: TGpNode; const AOldValue: string);
var
  R: TGpMutationRecord;
begin
  BumpMutation;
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
  QueueMutationRecord(R);
  NotifyDomInvalidation(ATarget, gpMutationCharacterData);
end;

function NodeChildrenSnapshot(const ANode: TGpNode): TGpNodeList;
var
  I, N: Integer;
begin
  Result := nil;
  if ANode = nil then
    Exit;
  N := ANode.ChildCount;
  SetLength(Result, N);
  for I := 0 to N - 1 do
    Result[I] := ANode.Child[I];
end;

function PrevSiblingOf(ANode: TGpNode): TGpNode;
var
  Sibs: TGpNodeList;
  I: Integer;
begin
  Result := nil;
  if ANode.Parent = nil then
    Exit;
  Sibs := NodeChildrenSnapshot(ANode.Parent);
  for I := 0 to High(Sibs) do
    if Sibs[I] = ANode then
    begin
      if I > 0 then
        Result := Sibs[I - 1];
      Exit;
    end;
end;

function NextSiblingOf(N: TGpNode): TGpNode; forward;

// Selectors: single engine in Gp.Css (parse once per call, then match).
// Invalid selector list -> empty list -> no match (no exception).

function ElementMatchesList(const E: TGpElement; const Sels: TGpCssSelectorList): Boolean; inline;
begin
  Result := (E <> nil) and (System.Length(Sels) > 0) and TGpCss.MatchesList(E, Sels);
end;

function ElementMatches(const E: TGpElement; const Selector: string): Boolean;
begin
  Result := ElementMatchesList(E, TGpCss.ParseSelectorList(Selector));
end;

// pre-order; includes Root itself when it is an element
procedure CollectMatchesList(const Root: TGpNode; const Sels: TGpCssSelectorList; const Results: TList<TGpElement>);
begin
  if Root = nil then
    Exit;
  if (Root.Kind = gpNodeElement) and ElementMatchesList(TGpElement(Root), Sels) then
    Results.Add(TGpElement(Root));
  for var C in Root.ChildNodes do
    CollectMatchesList(C, Sels, Results);
end;

function FirstMatchList(const Root: TGpNode; const Sels: TGpCssSelectorList): TGpElement;
begin
  Result := nil;
  if Root = nil then
    Exit;
  if (Root.Kind = gpNodeElement) and ElementMatchesList(TGpElement(Root), Sels) then
    Exit(TGpElement(Root));
  for var C in Root.ChildNodes do
  begin
    Result := FirstMatchList(C, Sels);
    if Result <> nil then
      Exit;
  end;
end;

// descendants of ARoot only (ARoot excluded), as Element.querySelectorAll
function DescendantMatches(const ARoot: TGpNode; const Selector: string): TGpElementList;
var
  Sels: TGpCssSelectorList;
  L: TList<TGpElement>;
begin
  Result := nil;
  Sels := TGpCss.ParseSelectorList(Selector);
  if (ARoot = nil) or (System.Length(Sels) = 0) then
    Exit;
  L := TList<TGpElement>.Create;
  try
    for var C in ARoot.ChildNodes do
      CollectMatchesList(C, Sels, L);
    Result := L.ToArray;
  finally
    L.Free;
  end;
end;

function FirstDescendantMatch(const ARoot: TGpNode; const Selector: string): TGpElement;
var
  Sels: TGpCssSelectorList;
begin
  Result := nil;
  Sels := TGpCss.ParseSelectorList(Selector);
  if (ARoot = nil) or (System.Length(Sels) = 0) then
    Exit;
  for var C in ARoot.ChildNodes do
  begin
    Result := FirstMatchList(C, Sels);
    if Result <> nil then
      Exit;
  end;
end;

function FindById(const Root: TGpNode; const AId: string): TGpElement;
begin
  Result := nil;
  if (Root = nil) or (AId = '') then
    Exit;
  // PLAN 25.g: id matching is exact (case-sensitive in every mode; quirks
  // case-insensitivity applies only to CSS #id/.class selectors)
  if (Root.Kind = gpNodeElement) and (TGpElement(Root).Id = AId) then
    Exit(TGpElement(Root));
  for var C in Root.ChildNodes do
  begin
    Result := FindById(C, AId);
    if Result <> nil then
      Exit;
  end;
end;

function AsciiLowerStr(const S: string): string;
var
  I: Integer;
begin
  Result := S;
  for I := 1 to System.Length(Result) do
    if (Result[I] >= 'A') and (Result[I] <= 'Z') then
      Result[I] := Chr(Ord(Result[I]) + 32);
end;

// DOM "list of elements with qualified name" (HTML document): HTML-namespace
// elements match the ASCII-lowercased query; other elements match exactly.
// The empty namespace counts as HTML here (engine-created elements, cf.
// IsHTMLSerializationNamespace).
function TagNameMatches(const AElement: TGpNode; const AQuery: string): Boolean;
begin
  if AQuery = '*' then
    Exit(True);
  if (AElement.NamespaceURI = '') or (AElement.NamespaceURI = 'http://www.w3.org/1999/xhtml') then
    Result := AElement.Name = AsciiLowerStr(AQuery)
  else
    Result := AElement.Name = AQuery;
end;

procedure CollectByTag(const Root: TGpNode; const TagName: string; var Results: TGpElementList);
begin
  if Root = nil then
    Exit;
  if (Root.Kind = gpNodeElement) and TagNameMatches(Root, TagName) then
  begin
    SetLength(Results, System.Length(Results) + 1);
    Results[High(Results)] := TGpElement(Root);
  end;
  for var C in Root.ChildNodes do
    CollectByTag(C, TagName, Results);
end;

// DOM "list of elements with class names": the argument is split on ASCII
// whitespace and an element must carry every token (no tokens -> no matches).
procedure CollectByClass(const Root: TGpNode; const ClassName: string; var Results: TGpElementList);
var
  Tokens: TArray<string>;
  El: TGpElement;
  All: Boolean;
begin
  if Root = nil then
    Exit;
  Tokens := nil;
  for var T in ClassName.Split([#9, #10, #12, #13, ' ']) do
    if T <> '' then
    begin
      SetLength(Tokens, System.Length(Tokens) + 1);
      Tokens[High(Tokens)] := T;
    end;
  if (Root.Kind = gpNodeElement) and (System.Length(Tokens) > 0) then
  begin
    El := TGpElement(Root);
    All := True;
    for var T in Tokens do
      if not El.HasClass(T) then
      begin
        All := False;
        Break;
      end;
    if All then
    begin
      SetLength(Results, System.Length(Results) + 1);
      Results[High(Results)] := El;
    end;
  end;
  for var C in Root.ChildNodes do
    CollectByClass(C, ClassName, Results);
end;

// ---------- live lists ----------

constructor TGpChildNodes.Create(ANode: TGpNode);
begin
  inherited Create;
  FNode := ANode;
end;

function TGpChildNodes.GetLength: Integer;
begin
  if FNode = nil then
    Result := 0
  else
    Result := FNode.ChildCount;
end;

function TGpChildNodes.GetItem(Index: Integer): TGpNode;
begin
  Result := nil;
  if FNode = nil then
    Exit;
  if (Index < 0) or (Index >= FNode.ChildCount) then
    Exit;
  Result := FNode.Child[Index];
end;

function TGpChildNodes.Item(Index: Integer): TGpNode;
begin
  Result := GetItem(Index);
end;

function TGpChildNodes.GetEnumerator: TGpNodeListEnumerator;
begin
  Result := TGpNodeListEnumerator.Create(NodeChildrenSnapshot(FNode));
end;

constructor TGpHTMLCollection.CreateChildren(ARoot: TGpNode);
begin
  inherited Create;
  FRoot := ARoot;
  FMode := gpHTMLCollectChildren;
  FFilter := '';
  FSnapshot := nil;
  FSnapshotSerial := 0;
  FSnapshotValid := False;
end;

constructor TGpHTMLCollection.CreateByTagName(ARoot: TGpNode; const ATagName: string);
begin
  CreateChildren(ARoot);
  FMode := gpHTMLCollectByTagName;
  FFilter := ATagName;
end;

constructor TGpHTMLCollection.CreateByClassName(ARoot: TGpNode; const AClassName: string);
begin
  CreateChildren(ARoot);
  FMode := gpHTMLCollectByClassName;
  FFilter := AClassName;
end;

function TGpHTMLCollection.BuildSnapshot: TGpElementList;
var
  C: TGpNode;
begin
  Result := nil;
  if FRoot = nil then
    Exit;
  case FMode of
    gpHTMLCollectChildren:
      for C in FRoot.ChildNodes do
        if C.Kind = gpNodeElement then
        begin
          SetLength(Result, System.Length(Result) + 1);
          Result[High(Result)] := TGpElement(C);
        end;
    gpHTMLCollectByTagName:
      for C in FRoot.ChildNodes do
        CollectByTag(C, FFilter, Result);
    gpHTMLCollectByClassName:
      for C in FRoot.ChildNodes do
        CollectByClass(C, FFilter, Result);
  end;
end;

function TGpHTMLCollection.EnsureSnapshot: TGpElementList;
begin
  if (not FSnapshotValid) or (FSnapshotSerial <> GMutationSerial) then
  begin
    FSnapshot := BuildSnapshot;
    FSnapshotSerial := GMutationSerial;
    FSnapshotValid := True;
  end;
  Result := FSnapshot;
end;

function TGpHTMLCollection.GetLength: Integer;
begin
  Result := System.Length(EnsureSnapshot);
end;

function TGpHTMLCollection.GetItem(Index: Integer): TGpElement;
var
  Snapshot: TGpElementList;
begin
  Snapshot := EnsureSnapshot;
  if (Index < 0) or (Index >= System.Length(Snapshot)) then
    Result := nil
  else
    Result := Snapshot[Index];
end;

function TGpHTMLCollection.Item(Index: Integer): TGpElement;
begin
  Result := GetItem(Index);
end;

function TGpHTMLCollection.GetEnumerator: TGpElementListEnumerator;
begin
  Result := TGpElementListEnumerator.Create(Copy(EnsureSnapshot));
end;

constructor TGpElementListEnumerator.Create(const AItems: TGpElementList);
begin
  inherited Create;
  FItems := Copy(AItems);
  FIndex := -1;
end;

function TGpElementListEnumerator.DoMoveNext: Boolean;
begin
  Inc(FIndex);
  Result := FIndex < System.Length(FItems);
end;

function TGpElementListEnumerator.DoGetCurrent: TGpElement;
begin
  Result := FItems[FIndex];
end;

constructor TGpNode.Create(const AKind: TGpNodeKind; const AName: string; const AData: string);
begin
  inherited Create;
  FKind := AKind;
  FName := AName;
  FData := AData;
  FOwnerDocument := nil;
  FAttributes := nil;
  FNamespaceURI := '';
  FPrefix := '';
  FLocalName := '';
  FDestroying := False;
  FStyleDirty := True; // fresh nodes have no computed style/layout yet
  FLayoutDirty := True;
  if FKind = gpNodeElement then
    FLocalName := FName;
  FChildNodes := TGpChildNodes.Create(Self);
  FChildrenCollection := TGpHTMLCollection.CreateChildren(Self);
end;

procedure TGpNode.ClearStyleDirty;
begin
  FStyleDirty := False;
end;

procedure TGpNode.ClearLayoutDirty;
begin
  FLayoutDirty := False;
end;

procedure TGpNode.ClearDirty;
begin
  FStyleDirty := False;
  FLayoutDirty := False;
end;

destructor TGpNode.Destroy;
begin
  FDestroying := True;
  UnregisterObservedTarget(Self);
  ScrubPendingRecordsForNode(Self);
  Clear;
  FChildNodes.Free;
  FChildrenCollection.Free;
  inherited Destroy;
end;

function TGpNode.GetParentNode: TGpNode;
begin
  Result := BaseParent as TGpNode;
end;

procedure TGpNode.Clear;
var
  Removed: TGpNodeList;
  C: TGpNode;
  I, Queued: Integer;
begin
  if BaseChildCount = 0 then
    Exit;
  SetLength(Removed, BaseChildCount);
  for I := 0 to BaseChildCount - 1 do
    Removed[I] := BaseChild(I) as TGpNode;
  while BaseChildCount > 0 do
    BaseRemoveChildAt(0);
  if FDestroying then
  begin
    // Teardown: free immediately, no records (target is going away).
    BumpMutation;
    for C in Removed do
      C.Free;
    QueueSlotRefreshForTarget(Self);
    Exit;
  end;
  // One record with all removed children (WHATWG remove-all). If an
  // observer queued it, the removed nodes are retained detached until
  // the records leave every queue; otherwise they are freed here (27.b).
  Queued := EmitChildListMulti(Self, nil, Removed, nil, nil);
  if Queued = 0 then
  begin
    for C in Removed do
      C.Free;
  end
  else
  begin
    RetainDetachedNodes(Removed);
    // An invalidation hook may have disconnected/delivered in between.
    ReleaseRetainedDetached;
  end;
end;

function TGpNode.AppendChild(ANode: TGpNode): TGpNode;
var
  Prev: TGpNode;
begin
  if ANode = nil then
    Exit(nil);
  if ANode.Parent <> nil then
    ANode.Parent.RemoveChild(ANode);
  if BaseChildCount = 0 then
    Prev := nil
  else
    Prev := BaseChild(BaseChildCount - 1) as TGpNode;
  UnretainDetachedNode(ANode); // re-attachment: the tree owns it again
  BaseAddChild(ANode);
  if RootOwnerDocument(Self) <> nil then
    SetOwnerDocumentRecursive(ANode, RootOwnerDocument(Self));
  Result := ANode;
  EmitChildList(Self, ANode, nil, Prev, nil);
end;

function TGpNode.RemoveChild(ANode: TGpNode): TGpNode;
var
  I: Integer;
  Prev, Next: TGpNode;
begin
  Result := nil;
  I := BaseChildIndex(ANode);
  if I < 0 then
    Exit;
  if I > 0 then
    Prev := BaseChild(I - 1) as TGpNode
  else
    Prev := nil;
  if I + 1 < BaseChildCount then
    Next := BaseChild(I + 1) as TGpNode
  else
    Next := nil;
  Result := BaseRemoveChildAt(I) as TGpNode;
  EmitChildList(Self, nil, Result, Prev, Next);
end;

// ---------- mutation ----------
// Ownership: appending a node re-parents it (removing it from any previous
// parent) but does not change ownership semantics of the tree (tree owns
// children; detaching does not free). Live lists invalidate cached snapshots
// on mutation. `for-in` over `ChildNodes` is safe: enumerator snapshots.
// Policy: `for-in` over `ChildNodes` iterates a snapshot; reordering during
// iteration does not affect current enumeration. `Children`/`getElementsBy*`
// are live but `for-in` iterates a snapshot.

function TGpNode.InsertBefore(ANode, ARef: TGpNode): TGpNode;
var
  I: Integer;
begin
  if ANode = nil then
    Exit(nil);
  if ANode = ARef then
    Exit(ANode);
  if ARef = nil then
    Exit(AppendChild(ANode));
  // find ref position
  I := BaseChildIndex(ARef);
  if I < 0 then
    Exit(AppendChild(ANode)); // ref not a child -> append (DOM would raise; staged tolerant)
  // re-parent
  if ANode.Parent <> nil then
    ANode.Parent.RemoveChild(ANode);
  // recompute I after removal (removal may have shifted indices, incl. removing ANode before ARef)
  I := BaseChildIndex(ARef);
  if I < 0 then
    Exit(AppendChild(ANode));
  UnretainDetachedNode(ANode); // re-attachment: the tree owns it again
  BaseInsertChildAt(ANode, I);
  if RootOwnerDocument(Self) <> nil then
    SetOwnerDocumentRecursive(ANode, RootOwnerDocument(Self));
  Result := ANode;
  EmitChildList(Self, ANode, nil, PrevSiblingOf(ANode), NextSiblingOf(ANode));
end;

function TGpNode.ReplaceChild(ANew, AOld: TGpNode): TGpNode;
var
  I: Integer;
  OldPrev, OldNext: TGpNode;
begin
  Result := nil;
  if (ANew = nil) or (AOld = nil) then
    Exit;
  if ANew = AOld then
    Exit(AOld);
  I := BaseChildIndex(AOld);
  if I < 0 then
    Exit; // not a child
  // re-parent new node
  if ANew.Parent <> nil then
    ANew.Parent.RemoveChild(ANew);
  // recompute I after removal
  I := BaseChildIndex(AOld);
  if I < 0 then
  begin
    AppendChild(ANew);
    Exit(AOld);
  end;
  // remove old
  if I > 0 then
    OldPrev := BaseChild(I - 1) as TGpNode
  else
    OldPrev := nil;
  BaseRemoveChildAt(I);
  if I < BaseChildCount then
    OldNext := BaseChild(I) as TGpNode
  else
    OldNext := nil;
  EmitChildList(Self, nil, AOld, OldPrev, OldNext); // removal before insertion
  // insert new at I
  UnretainDetachedNode(ANew); // re-attachment: the tree owns it again
  BaseInsertChildAt(ANew, I);
  if RootOwnerDocument(Self) <> nil then
    SetOwnerDocumentRecursive(ANew, RootOwnerDocument(Self));
  Result := AOld;
  EmitChildList(Self, ANew, nil, PrevSiblingOf(ANew), NextSiblingOf(ANew));
end;

function TGpNode.Remove: TGpNode;
begin
  if Parent <> nil then
    Parent.RemoveChild(Self);
  Result := Self;
end;

procedure TGpNode.ReplaceWith(ANode: TGpNode);
begin
  if Parent <> nil then
    Parent.ReplaceChild(ANode, Self);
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
  if not FDestroying and (FKind in [gpNodeText, gpNodeCData, gpNodeComment, gpNodeProcessingInstruction]) then
    EmitCharacterData(Self, Old);
end;

// ---------- HTML serialization ----------

function EscapeTextHTML(const S: string): string;
begin
  // WHATWG "escaping a string": &, U+00A0, <, > (& first so the entities
  // introduced by the later replacements are not re-escaped).
  Result := S;
  Result := StringReplace(Result, '&', '&amp;', [rfReplaceAll]);
  Result := StringReplace(Result, #$00A0, '&nbsp;', [rfReplaceAll]);
  Result := StringReplace(Result, '<', '&lt;', [rfReplaceAll]);
  Result := StringReplace(Result, '>', '&gt;', [rfReplaceAll]);
end;

function EscapeAttrHTML(const S: string): string;
begin
  // Attribute mode additionally escapes '"' (but not < or >).
  Result := S;
  Result := StringReplace(Result, '&', '&amp;', [rfReplaceAll]);
  Result := StringReplace(Result, #$00A0, '&nbsp;', [rfReplaceAll]);
  Result := StringReplace(Result, '"', '&quot;', [rfReplaceAll]);
end;

// Serialization-only void list: the void elements plus basefont, bgsound,
// frame and keygen serialize with no end tag (and no children) — WHATWG
// "serializes as void". HTML namespace only (checked by the caller).
function SerializesAsVoid(const TagName: string): Boolean;
const
  Voids: array[0..17] of string = ('area', 'base', 'basefont', 'bgsound', 'br', 'col', 'embed', 'frame', 'hr', 'img', 'input', 'keygen', 'link', 'meta', 'param', 'source', 'track', 'wbr');
var
  I: Integer;
begin
  for I := Low(Voids) to High(Voids) do
    if Voids[I] = LowerCase(TagName) then
      Exit(True);
  Result := False;
end;

// PLAN 24.c: raw-text elements are not escaped in serialization
function IsHTMLSerializationNamespace(const ANamespaceURI: string): Boolean; inline;
begin
  Result := (ANamespaceURI = '') or (ANamespaceURI = 'http://www.w3.org/1999/xhtml');
end;

function NodeScriptingEnabled(N: TGpNode): Boolean;
var
  Doc: TGpDocument;
begin
  Result := False;
  if N = nil then
    Exit;
  Doc := N.OwnerDocument;
  if Doc <> nil then
    Result := Doc.ScriptingEnabled;
end;

// PLAN 24.c: raw-text elements are not escaped in serialization. <noscript>
// is raw only when scripting is enabled for the node (handled by the caller).
function IsRawTextSerialization(const TagName: string): Boolean;
const
  Raw: array[0..6] of string = ('script', 'style', 'xmp', 'iframe', 'noembed', 'noframes', 'plaintext');
begin
  for var I := Low(Raw) to High(Raw) do
    if Raw[I] = LowerCase(TagName) then Exit(True);
  Result := False;
end;

function SerializedTagName(N: TGpNode): string;
begin
  // HTML/MathML/SVG elements serialize by local name; other namespaces by
  // qualified name.
  if (N.NamespaceURI = 'http://www.w3.org/1999/xhtml') or
     (N.NamespaceURI = 'http://www.w3.org/2000/svg') or
     (N.NamespaceURI = 'http://www.w3.org/1998/Math/MathML') then
  begin
    if N.LocalName <> '' then
      Exit(N.LocalName);
  end;
  if N.Name <> '' then
    Exit(N.Name);
  Result := N.LocalName;
end;

function SerializedAttrName(const A: TGpAttr): string;
var
  Local: string;
begin
  Local := A.LocalName;
  if Local = '' then
    Local := A.Name;
  if A.NamespaceURI = '' then
    Exit(A.Name);
  if A.NamespaceURI = 'http://www.w3.org/XML/1998/namespace' then
    Exit('xml:' + Local);
  if A.NamespaceURI = 'http://www.w3.org/2000/xmlns/' then
  begin
    if Local = 'xmlns' then
      Exit('xmlns');
    Exit('xmlns:' + Local);
  end;
  if A.NamespaceURI = 'http://www.w3.org/1999/xlink' then
    Exit('xlink:' + Local);
  // Any other namespace: the qualified name.
  if A.Prefix <> '' then
    Exit(A.Prefix + ':' + Local);
  if A.Name <> '' then
    Exit(A.Name);
  Result := Local;
end;

function SerializeNodeHTML(N: TGpNode; const AChildrenOnly: Boolean; const ARawTextParent: Boolean = False): string;
var
  C: TGpNode;
  A: TGpAttr;
  ChildHTML: string;
  RawParent, SkipEscape: Boolean;
begin
  Result := '';
  if N = nil then
    Exit;
  SkipEscape := ARawTextParent;   // inside raw-text element
  // The serialization algorithm returns the empty string for a node that
  // serializes as void (innerHTML of a void element, even with children
  // appended programmatically).
  if AChildrenOnly and (N.Kind = gpNodeElement) and
     IsHTMLSerializationNamespace(N.NamespaceURI) and SerializesAsVoid(N.Name) then
    Exit('');
  // children first
  ChildHTML := '';
  RawParent := (N.Kind = gpNodeElement) and IsHTMLSerializationNamespace(N.NamespaceURI) and
    (IsRawTextSerialization(N.Name) or
     (SameText(N.Name, 'noscript') and NodeScriptingEnabled(N)));
  for C in N.ChildNodes do
    ChildHTML := ChildHTML + SerializeNodeHTML(C, False, RawParent);
  // PLAN 24.b: <template> serializes its Content fragment
  if N is TGpTemplateElement then
  begin
    ChildHTML := '';
    for C in TGpTemplateElement(N).Content.ChildNodes do
      ChildHTML := ChildHTML + SerializeNodeHTML(C, False, RawParent);
  end;
  if AChildrenOnly then
    Exit(ChildHTML);
  case N.Kind of
    gpNodeText, gpNodeCData:
      // A CDATASection is a Text node for HTML serialization: escaped like
      // text (raw inside a raw-text parent), never wrapped in <![CDATA[..]]>.
      if SkipEscape then
        Exit(N.Data)
      else
        Exit(EscapeTextHTML(N.Data));
    gpNodeProcessingInstruction:
      Exit('<?' + N.Name + ' ' + N.Data + '?>');
    gpNodeComment:
      Exit('<!--' + N.Data + '-->');
    gpNodeDocumentType:
      // WHATWG HTML fragment serialization: only the name is written.
      Exit('<!DOCTYPE ' + N.Name + '>');
    gpNodeDocument, gpNodeDocumentFragment:
      Exit(ChildHTML); // no own tag
  end;
  // element: attributes always serialize as name="value" (a valueless
  // attribute has the empty-string value in the DOM)
  Result := '<' + SerializedTagName(N);
  if N.Kind = gpNodeElement then
    for A in N.FAttributes do
      Result := Result + ' ' + SerializedAttrName(A) + '="' + EscapeAttrHTML(A.Value) + '"';
  Result := Result + '>';
  if IsHTMLSerializationNamespace(N.NamespaceURI) and SerializesAsVoid(N.Name) then
    Exit; // serializes as void: no end tag, no children
  Result := Result + ChildHTML + '</' + SerializedTagName(N) + '>';
end;

function TGpNode.GetInnerHTML: string;
begin
  Result := SerializeNodeHTML(Self, True);
end;

function TGpNode.GetOuterHTML: string;
begin
  Result := SerializeNodeHTML(Self, False);
end;

// Fragment-parsing context taken from an element (tag name, namespace and,
// for a MathML annotation-xml element, its encoding attribute).
procedure FragmentContextFor(AElement: TGpNode;
  out ATagName, ANamespaceURI, AContextEncoding: string);
begin
  ATagName := '';
  ANamespaceURI := '';
  AContextEncoding := '';
  if AElement = nil then
    Exit;
  ATagName := AElement.Name;
  ANamespaceURI := AElement.NamespaceURI;
  if (AElement.Kind = gpNodeElement) and
     (ANamespaceURI = 'http://www.w3.org/1998/Math/MathML') and
     SameText(ATagName, 'annotation-xml') then
    AContextEncoding := TGpElement(AElement).GetAttributeOrDefault('encoding', '');
end;

function IsHtmlElementNode(N: TGpNode): Boolean;
begin
  Result := (N <> nil) and (N.Kind = gpNodeElement) and
    IsHTMLSerializationNamespace(N.NamespaceURI) and SameText(N.Name, 'html');
end;

// ASCII case-insensitive exact match (no trimming), for insertAdjacentHTML
// position values.
function AsciiPositionMatch(const AValue, AExpected: string): Boolean;
var
  I: Integer;
  C, D: Char;
begin
  if System.Length(AValue) <> System.Length(AExpected) then
    Exit(False);
  for I := 1 to System.Length(AValue) do
  begin
    C := AValue[I];
    D := AExpected[I];
    if (C >= 'a') and (C <= 'z') then C := Chr(Ord(C) - 32);
    if (D >= 'a') and (D <= 'z') then D := Chr(Ord(D) - 32);
    if C <> D then
      Exit(False);
  end;
  Result := True;
end;

procedure TGpNode.SetInnerHTML(const AValue: string);
var
  Frag: TGpDocumentFragment;
  ContextTagName, ContextNamespaceURI, ContextEncoding: string;
  Target, ContextElement: TGpNode;
  Scripting: Boolean;
begin
  // innerHTML is defined on elements (a template element's contents are the
  // target) and on fragments with a context element (template contents,
  // shadow roots). Other node kinds have no innerHTML setter: staged no-op
  // instead of building children under e.g. a text node.
  Target := Self;
  ContextElement := nil;
  if Kind = gpNodeElement then
  begin
    ContextElement := Self;
    if Self is TGpTemplateElement then
      Target := TGpTemplateElement(Self).FContent;
  end
  else if Kind = gpNodeDocumentFragment then
    ContextElement := TGpDocumentFragment(Self).FContextElement
  else
    Exit;
  FragmentContextFor(ContextElement, ContextTagName, ContextNamespaceURI, ContextEncoding);
  if ContextElement <> nil then
    Scripting := NodeScriptingEnabled(ContextElement)
  else
    Scripting := NodeScriptingEnabled(Self);
  SlotRefreshBegin;
  try
    Clear;
    if Target <> Self then
      Target.Clear;
    Frag := TGpHtmlTreeBuilder.BuildFragment(
      AValue, ContextTagName, ContextNamespaceURI, ContextEncoding, Scripting);
    try
      while Frag.FirstChild <> nil do
      begin
        var Moved := Target.AppendChild(Frag.FirstChild); // re-parent out of Frag
        // Fragment children carry the inert parse document as owner until
        // adopted here; clear/replace it even when the target has no owner.
        SetOwnerDocumentRecursive(Moved, RootOwnerDocument(Target));
      end;
    finally
      Frag.Free;
    end;
  finally
    SlotRefreshEnd;
  end;
end;

function NextSiblingOf(N: TGpNode): TGpNode;
var
  Sibs: TGpNodeList;
  I: Integer;
begin
  Result := nil;
  if N.Parent = nil then
    Exit;
  Sibs := NodeChildrenSnapshot(N.Parent);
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
  Frag: TGpDocumentFragment;
  ContextNode, InsertParent, InsertRef: TGpNode;
  ContextTagName, ContextNamespaceURI, ContextEncoding: string;
  Scripting: Boolean;

  procedure MoveFrag(ATarget: TGpNode; ARef: TGpNode);
  begin
    while Frag.FirstChild <> nil do
    begin
      var Moved := ATarget.InsertBefore(Frag.FirstChild, ARef);
      SetOwnerDocumentRecursive(Moved, RootOwnerDocument(ATarget));
    end;
  end;

begin
  // The fragment is parsed with the context element the position dictates:
  // the parent for beforebegin/afterend, this element for
  // afterbegin/beforeend. A context that is not an element (or is the html
  // element) becomes a synthetic body element for parsing; insertion still
  // happens at the requested location. Invalid positions, a missing or
  // Document parent are staged no-ops (the spec throws; this engine does not
  // throw across this boundary, cf. Range).
  InsertRef := nil;
  if AsciiPositionMatch(APosition, 'beforebegin') or
     AsciiPositionMatch(APosition, 'afterend') then
  begin
    ContextNode := Parent;
    if (ContextNode = nil) or (ContextNode.Kind = gpNodeDocument) then
      Exit;
    InsertParent := ContextNode;
    if AsciiPositionMatch(APosition, 'beforebegin') then
      InsertRef := Self
    else
      InsertRef := NextSiblingOf(Self);
  end
  else if AsciiPositionMatch(APosition, 'afterbegin') or
          AsciiPositionMatch(APosition, 'beforeend') then
  begin
    if Kind <> gpNodeElement then
      Exit;
    ContextNode := Self;
    InsertParent := Self;
    if AsciiPositionMatch(APosition, 'afterbegin') then
      InsertRef := FirstChild;
  end
  else
    Exit;
  if (ContextNode.Kind = gpNodeElement) and not IsHtmlElementNode(ContextNode) then
  begin
    FragmentContextFor(ContextNode, ContextTagName, ContextNamespaceURI, ContextEncoding);
    Scripting := NodeScriptingEnabled(ContextNode);
  end
  else
  begin
    ContextTagName := 'body';
    ContextNamespaceURI := 'http://www.w3.org/1999/xhtml';
    ContextEncoding := '';
    Scripting := NodeScriptingEnabled(Self);
  end;
  Frag := TGpHtmlTreeBuilder.BuildFragment(
    AHTML, ContextTagName, ContextNamespaceURI, ContextEncoding, Scripting);
  SlotRefreshBegin;
  try
    MoveFrag(InsertParent, InsertRef);
  finally
    Frag.Free;
    SlotRefreshEnd;
  end;
end;

procedure TGpNode.SetOuterHTML(const AValue: string);
var
  Frag: TGpDocumentFragment;
  ParentNode: TGpNode;
  ContextTagName, ContextNamespaceURI, ContextEncoding: string;
begin
  // Replace this node with the parsed fragment, parsed in the context of
  // this node's parent (a synthetic body element when the parent is a
  // fragment). No parent, or a Document parent, is a staged no-op (the spec
  // returns / throws NoModificationAllowedError respectively). The replaced
  // node is detached, not freed (engine ownership convention).
  ParentNode := Parent;
  if (ParentNode = nil) or (ParentNode.Kind = gpNodeDocument) then
    Exit;
  if ParentNode.Kind = gpNodeElement then
  begin
    FragmentContextFor(ParentNode, ContextTagName, ContextNamespaceURI, ContextEncoding);
    Frag := TGpHtmlTreeBuilder.BuildFragment(AValue, ContextTagName,
      ContextNamespaceURI, ContextEncoding, NodeScriptingEnabled(ParentNode));
  end
  else
  begin
    Frag := TGpHtmlTreeBuilder.BuildFragment(AValue, 'body',
      'http://www.w3.org/1999/xhtml', '', NodeScriptingEnabled(Self));
  end;
  SlotRefreshBegin;
  try
    while Frag.FirstChild <> nil do
    begin
      var Moved := ParentNode.InsertBefore(Frag.FirstChild, Self);
      SetOwnerDocumentRecursive(Moved, RootOwnerDocument(ParentNode));
    end;
    ParentNode.RemoveChild(Self);
  finally
    Frag.Free;
    SlotRefreshEnd;
  end;
end;

function TGpNode.Clone(const ADeep: Boolean): TGpNode;
begin
  case FKind of
    gpNodeElement:
      begin
        // Clone through the tag factory (26.b): template and the TGpHTML*
        // subclasses keep their class; per-instance form state (dirty
        // value/checked/selectedness) resets to attribute defaults, as in
        // the spec's clone steps. Namespace/prefix/local name copied below.
        Result := TGpElement.CreateForTag(FName, FNamespaceURI);
        Result.FName := FName;
        Result.FAttributes := Copy(FAttributes);
      end;
    gpNodeText:
      Result := TGpText.Create(FData);
    gpNodeComment:
      Result := TGpComment.Create(FData);
    gpNodeDocumentType:
      begin
        Result := TGpDocumentType.Create(FName, FData);
        TGpDocumentType(Result).FPublicId := TGpDocumentType(Self).FPublicId;
        TGpDocumentType(Result).FSystemId := TGpDocumentType(Self).FSystemId;
        TGpDocumentType(Result).FHasPublicId := TGpDocumentType(Self).FHasPublicId;
        TGpDocumentType(Result).FHasSystemId := TGpDocumentType(Self).FHasSystemId;
      end;
    gpNodeCData:
      Result := TGpCData.Create(FData);
    gpNodeProcessingInstruction:
      Result := TGpProcessingInstruction.Create(FName, FData);
    gpNodeDocumentFragment:
      Result := TGpDocumentFragment.Create;
    gpNodeDocument:
      Result := TGpDocument.Create;
  else
    Result := TGpNode.Create(FKind, FName, FData);
  end;
  Result.FNamespaceURI := FNamespaceURI;
  Result.FPrefix := FPrefix;
  Result.FLocalName := FLocalName;
  Result.FOwnerDocument := FOwnerDocument;
  if Result is TGpTemplateElement then
    TGpTemplateElement(Result).FContent.FOwnerDocument := FOwnerDocument;
  if ADeep then
    for var C in ChildNodes do
      Result.AppendChild(C.Clone(True));
  // PLAN 24.b: <template> clones its Content fragment separately
  if ADeep and (Self is TGpTemplateElement) and (Result is TGpTemplateElement) then
    for var C in TGpTemplateElement(Self).Content.ChildNodes do
      TGpTemplateElement(Result).Content.AppendChild(C.Clone(True));
end;

function TGpNode.Root: TGpNode;
begin
  Result := BaseRoot as TGpNode;
end;

function TGpNode.Depth: Integer;
begin
  Result := BaseDepth;
end;

function TGpNode.SiblingIndex: Integer;
begin
  Result := BaseSiblingIndex;
end;

function TGpNode.HasChildren: Boolean;
begin
  Result := BaseHasChildren;
end;

function TGpNode.IsLeaf: Boolean;
begin
  Result := BaseIsLeaf;
end;

function TGpNode.IsAncestorOf(const ADescendant: TGpNode): Boolean;
begin
  Result := BaseIsAncestorOf(ADescendant);
end;

function TGpNode.IsDescendantOf(const AAncestor: TGpNode): Boolean;
begin
  Result := BaseIsDescendantOf(AAncestor);
end;

procedure TGpNode.ForEachChild(const AVisitor: TProc<TGpNode>);
var
  LWrapped: TProc<TGpTree>;
begin
  if not Assigned(AVisitor) then
    Exit;
  LWrapped :=
    procedure(ANode: TGpTree)
    begin
      AVisitor(ANode as TGpNode);
    end;
  BaseForEachChild(LWrapped);
end;

function TGpNode.Find(const APredicate: TPredicate<TGpNode>): TGpNode;
var
  LWrapped: TPredicate<TGpTree>;
begin
  Result := nil;
  if not Assigned(APredicate) then
    Exit;
  LWrapped :=
    function(ANode: TGpTree): Boolean
    begin
      Result := APredicate(ANode as TGpNode);
    end;
  Result := BaseFind(LWrapped) as TGpNode;
end;

function TGpNode.GetChildCount: Integer;
begin
  Result := BaseChildCount;
end;

function TGpNode.GetChildNode(Index: Integer): TGpNode;
begin
  Result := BaseChild(Index) as TGpNode;
end;

function TGpNode.GetFirstChild: TGpNode;
begin
  if BaseChildCount = 0 then
    Result := nil
  else
    Result := BaseChild(0) as TGpNode;
end;

function TGpNode.GetLastChild: TGpNode;
begin
  if BaseChildCount = 0 then
    Result := nil
  else
    Result := BaseChild(BaseChildCount - 1) as TGpNode;
end;

function TGpNode.GetTextContent: string;
var
  I: Integer;
begin
  Result := '';
  if FKind = gpNodeText then
    Exit(FData);
  if FKind = gpNodeCData then
    Exit(FData);
  if FKind = gpNodeProcessingInstruction then
    Exit(FData);
  for I := 0 to BaseChildCount - 1 do
    Result := Result + (BaseChild(I) as TGpNode).TextContent;
end;

function TGpNode.ParentEventTarget: TGpEventTarget;
begin
  Result := Parent;
end;

function TGpNode.ParentEventTargetForEvent(AEvent: TGpEvent): TGpEventTarget;
begin
  // 28.c: a shadow root's dispatch parent is its host, but only composed
  // events cross the shadow boundary (path truncates at the shadow root
  // otherwise). Slottable nodes follow the light tree (staged: no slot
  // limb in the path).
  if Self is TGpShadowRoot then
  begin
    if (AEvent <> nil) and AEvent.Composed then
      Result := TGpShadowRoot(Self).Host
    else
      Result := nil;
  end
  else
    Result := Parent;
end;

function TGpNode.WindowEventTarget: TGpEventTarget;
begin
  Result := nil;
  if Kind = gpNodeDocument then
    Result := TGpDocument(Self).WindowTarget;
end;

function TGpNode.AdjustEventTarget(ATarget: TObject): TObject;
var
  N, R, MyRoot: TGpNode;
begin
  // 28.c retargeting: while the target lives in a shadow tree other than
  // this node's tree, replace it with that tree's host.
  Result := ATarget;
  if not (ATarget is TGpNode) then
    Exit;
  N := TGpNode(ATarget);
  MyRoot := Root;
  while N <> nil do
  begin
    R := N.Root;
    if (R is TGpShadowRoot) and (R <> MyRoot) then
      N := TGpShadowRoot(R).Host
    else
      Break;
  end;
  Result := N;
end;

function TGpNode.GetPreviousSibling: TGpNode;
begin
  Result := PrevSiblingOf(Self);
end;

function TGpNode.GetNextSibling: TGpNode;
begin
  Result := NextSiblingOf(Self);
end;

function TGpNode.GetParentElement: TGpElement;
begin
  Result := nil;
  if (Parent <> nil) and (Parent.Kind = gpNodeElement) then
    Result := TGpElement(Parent);
end;

function TGpNode.GetOwnerDocument: TGpDocument;
var
  N: TGpNode;
begin
  Result := nil;
  if Kind = gpNodeDocument then
    Exit;
  N := Self;
  while (N <> nil) and (N.Kind <> gpNodeDocument) do
    N := N.Parent;
  if (N <> nil) and (N.Kind = gpNodeDocument) then
    Result := TGpDocument(N)
  else if FOwnerDocument <> nil then
    Result := FOwnerDocument;
end;

function TGpNode.GetAssignedSlot: TGpElement;
begin
  Result := FindSlotForNode(Self, True);
end;

function TGpNode.HasAssignedSlot: Boolean;
begin
  Result := FindSlotForNode(Self, False) <> nil;
end;

function TGpNode.Contains(ANode: TGpNode): Boolean;
begin
  Result := NodeContains(Self, ANode);
end;

function TGpNode.IsSameNode(ANode: TGpNode): Boolean;
begin
  Result := Self = ANode;
end;

function AttrNameValueMatch(const AAttr: TGpAttr; const AOtherAttrs: TArray<TGpAttr>): Boolean;
var
  A: TGpAttr;
begin
  for A in AOtherAttrs do
    if (A.NamespaceURI = AAttr.NamespaceURI) and
       (A.LocalName = AAttr.LocalName) and
       (A.Value = AAttr.Value) then
      Exit(True);
  Result := False;
end;

function TGpNode.IsEqualNode(ANode: TGpNode): Boolean;
var
  I: Integer;
begin
  Result := False;
  if ANode = nil then
    Exit;
  if Self = ANode then
    Exit(True);
  if Kind <> ANode.Kind then
    Exit;
  if FName <> ANode.FName then
    Exit;
  if FNamespaceURI <> ANode.FNamespaceURI then
    Exit;
  if FData <> ANode.FData then
    Exit;
  if Kind = gpNodeElement then
  begin
    if System.Length(FAttributes) <> System.Length(ANode.FAttributes) then
      Exit;
    for var A in FAttributes do
      if not AttrNameValueMatch(A, ANode.FAttributes) then
        Exit;
  end;
  if ChildCount <> ANode.ChildCount then
    Exit;
  for I := 0 to ChildCount - 1 do
    if not Child[I].IsEqualNode(ANode.Child[I]) then
      Exit;
  if Self is TGpTemplateElement then
  begin
    if not (ANode is TGpTemplateElement) then
      Exit;
    if not TGpTemplateElement(Self).FContent.IsEqualNode(TGpTemplateElement(ANode).FContent) then
      Exit;
  end;
  Result := True;
end;

procedure CollectTreeOrder(ANode: TGpNode; var AList: TGpNodeList);
begin
  if ANode = nil then
    Exit;
  SetLength(AList, System.Length(AList) + 1);
  AList[High(AList)] := ANode;
  for var C in ANode.ChildNodes do
    CollectTreeOrder(C, AList);
end;

function TGpNode.CompareDocumentPosition(ANode: TGpNode): Integer;
var
  RootA, RootB: TGpNode;
  Ordered: TGpNodeList;
  IndexA, IndexB, I: Integer;
begin
  if ANode = nil then
    Exit(GP_DOCUMENT_POSITION_DISCONNECTED or GP_DOCUMENT_POSITION_IMPLEMENTATION_SPECIFIC or GP_DOCUMENT_POSITION_FOLLOWING);
  if Self = ANode then
    Exit(0);
  RootA := RootOf(Self);
  RootB := RootOf(ANode);
  if RootA <> RootB then
  begin
    Result := GP_DOCUMENT_POSITION_DISCONNECTED or GP_DOCUMENT_POSITION_IMPLEMENTATION_SPECIFIC;
    if NativeUInt(RootA) < NativeUInt(RootB) then
      Result := Result or GP_DOCUMENT_POSITION_PRECEDING
    else
      Result := Result or GP_DOCUMENT_POSITION_FOLLOWING;
    Exit;
  end;
  if NodeContains(Self, ANode) then
    Exit(GP_DOCUMENT_POSITION_CONTAINED_BY or GP_DOCUMENT_POSITION_FOLLOWING);
  if NodeContains(ANode, Self) then
    Exit(GP_DOCUMENT_POSITION_CONTAINS or GP_DOCUMENT_POSITION_PRECEDING);
  Ordered := nil;
  CollectTreeOrder(RootA, Ordered);
  IndexA := -1;
  IndexB := -1;
  for I := 0 to High(Ordered) do
  begin
    if Ordered[I] = Self then
      IndexA := I;
    if Ordered[I] = ANode then
      IndexB := I;
  end;
  if (IndexA < 0) or (IndexB < 0) then
    Exit(GP_DOCUMENT_POSITION_DISCONNECTED or GP_DOCUMENT_POSITION_IMPLEMENTATION_SPECIFIC or GP_DOCUMENT_POSITION_FOLLOWING);
  if IndexA < IndexB then
    Result := GP_DOCUMENT_POSITION_FOLLOWING
  else
    Result := GP_DOCUMENT_POSITION_PRECEDING;
end;

procedure TGpNode.Normalize;
var
  I: Integer;
  Current, Previous, Removed: TGpNode;
begin
  I := 0;
  while I < ChildCount do
  begin
    Current := Child[I];
    if Current.Kind = gpNodeText then
    begin
      if Current.FData = '' then
      begin
        Removed := RemoveChild(Current);
        if Removed <> nil then
          Removed.Free;
        Continue;
      end;
      if (I > 0) and (Child[I - 1].Kind = gpNodeText) then
      begin
        Previous := Child[I - 1];
        Previous.SetData(Previous.FData + Current.FData);
        Removed := RemoveChild(Current);
        if Removed <> nil then
          Removed.Free;
        Continue;
      end;
      Inc(I);
    end
    else
    begin
      Current.Normalize;
      Inc(I);
    end;
  end;
  if Self is TGpTemplateElement then
    TGpTemplateElement(Self).FContent.Normalize;
end;

function TGpNode.GetEnumerator: TGpNodeListEnumerator;
begin
  Result := TGpNodeListEnumerator.Create(NodeChildrenSnapshot(Self));
end;

constructor TGpNodeListEnumerator.Create(const ANodes: TGpNodeList);
begin
  inherited Create;
  FNodes := Copy(ANodes);
  FIndex := -1;
end;

function TGpNodeListEnumerator.DoMoveNext: Boolean;
begin
  Inc(FIndex);
  Result := FIndex < System.Length(FNodes);
end;

function TGpNodeListEnumerator.DoGetCurrent: TGpNode;
begin
  Result := FNodes[FIndex];
end;

// ---------- TreeWalker + NodeIterator ----------

function NodeKindShowBit(AKind: TGpNodeKind): Cardinal;
begin
  case AKind of
    gpNodeElement: Result := GP_SHOW_ELEMENT;
    gpNodeText: Result := GP_SHOW_TEXT;
    gpNodeComment: Result := GP_SHOW_COMMENT;
    gpNodeDocumentType: Result := GP_SHOW_DOCUMENT_TYPE;
    gpNodeCData: Result := GP_SHOW_CDATA_SECTION;
    gpNodeDocument: Result := GP_SHOW_DOCUMENT;
    gpNodeDocumentFragment: Result := GP_SHOW_DOCUMENT_FRAGMENT;
    gpNodeProcessingInstruction: Result := GP_SHOW_PROCESSING_INSTRUCTION;
  else
    Result := 0;
  end;
end;

function TraversalTestNode(ANode: TGpNode; AWhatToShow: Cardinal; AFilter: TGpNodeFilter): Integer;
var
  F: Integer;
begin
  Result := GP_FILTER_SKIP;
  if ANode = nil then
    Exit;
  if (AWhatToShow and NodeKindShowBit(ANode.Kind)) = 0 then
    Exit;
  if not Assigned(AFilter) then
    Exit(GP_FILTER_ACCEPT);
  F := AFilter(ANode);
  case F of
    GP_FILTER_ACCEPT, GP_FILTER_REJECT, GP_FILTER_SKIP: Result := F;
  else
    Result := GP_FILTER_SKIP;
  end;
end;

function NodeIteratorMoveToNext(var ANode: TGpNode; var ABefore: Boolean; ARoot: TGpNode): Boolean;
var
  Ordered: TGpNodeList;
  I: Integer;
begin
  Result := False;
  if ANode = nil then
    Exit;
  if ABefore then
  begin
    ABefore := False;
    Exit(True);
  end;
  Ordered := nil;
  CollectTreeOrder(ARoot, Ordered);
  for I := 0 to High(Ordered) - 1 do
    if Ordered[I] = ANode then
    begin
      ANode := Ordered[I + 1];
      Exit(True);
    end;
end;

function NodeIteratorMoveToPrevious(var ANode: TGpNode; var ABefore: Boolean; ARoot: TGpNode): Boolean;
var
  Ordered: TGpNodeList;
  I: Integer;
begin
  Result := False;
  if ANode = nil then
    Exit;
  if not ABefore then
  begin
    ABefore := True;
    Exit(True);
  end;
  if ANode = ARoot then
    Exit;
  Ordered := nil;
  CollectTreeOrder(ARoot, Ordered);
  for I := 1 to High(Ordered) do
    if Ordered[I] = ANode then
    begin
      ANode := Ordered[I - 1];
      Exit(True);
    end;
end;

constructor TGpNodeIterator.Create(ARoot: TGpNode; AWhatToShow: Cardinal; AFilter: TGpNodeFilter);
begin
  inherited Create;
  FRoot := ARoot;
  FWhatToShow := AWhatToShow;
  FFilter := AFilter;
  FReferenceNode := ARoot;
  FPointerBeforeReferenceNode := True;
end;

function TGpNodeIterator.TestNode(ANode: TGpNode): Integer;
begin
  Result := TraversalTestNode(ANode, FWhatToShow, FFilter);
end;

function TGpNodeIterator.NextNode: TGpNode;
var
  WorkNode: TGpNode;
  WorkBefore: Boolean;
begin
  Result := nil;
  if FRoot = nil then
    Exit;
  WorkNode := FReferenceNode;
  WorkBefore := FPointerBeforeReferenceNode;
  while NodeIteratorMoveToNext(WorkNode, WorkBefore, FRoot) do
    if TestNode(WorkNode) = GP_FILTER_ACCEPT then
    begin
      FReferenceNode := WorkNode;
      FPointerBeforeReferenceNode := WorkBefore;
      Exit(WorkNode);
    end;
end;

function TGpNodeIterator.PreviousNode: TGpNode;
var
  WorkNode: TGpNode;
  WorkBefore: Boolean;
begin
  Result := nil;
  if FRoot = nil then
    Exit;
  WorkNode := FReferenceNode;
  WorkBefore := FPointerBeforeReferenceNode;
  while NodeIteratorMoveToPrevious(WorkNode, WorkBefore, FRoot) do
    if TestNode(WorkNode) = GP_FILTER_ACCEPT then
    begin
      FReferenceNode := WorkNode;
      FPointerBeforeReferenceNode := WorkBefore;
      Exit(WorkNode);
    end;
end;

procedure TGpNodeIterator.Detach;
begin
end;

constructor TGpTreeWalker.Create(ARoot: TGpNode; AWhatToShow: Cardinal; AFilter: TGpNodeFilter);
begin
  inherited Create;
  FRoot := ARoot;
  FWhatToShow := AWhatToShow;
  FFilter := AFilter;
  FCurrentNode := ARoot;
end;

function TGpTreeWalker.TestNode(ANode: TGpNode): Integer;
begin
  Result := TraversalTestNode(ANode, FWhatToShow, FFilter);
end;

procedure TGpTreeWalker.SetCurrentNode(AValue: TGpNode);
begin
  if AValue <> nil then
    FCurrentNode := AValue;
end;

function TGpTreeWalker.ParentNode: TGpNode;
var
  Node: TGpNode;
begin
  Result := nil;
  if FCurrentNode = nil then
    Exit;
  Node := FCurrentNode;
  while (Node <> nil) and (Node <> FRoot) do
  begin
    Node := Node.Parent;
    if (Node <> nil) and (TestNode(Node) = GP_FILTER_ACCEPT) then
    begin
      FCurrentNode := Node;
      Exit(Node);
    end;
  end;
end;

function TreeWalkerFirstChild(ATreeWalker: TGpTreeWalker; AReversed: Boolean): TGpNode;
var
  Node, Child, Sibling, Parent: TGpNode;
  Filtered: Integer;
begin
  Result := nil;
  if ATreeWalker.FCurrentNode = nil then
    Exit;
  if AReversed then
    Node := ATreeWalker.FCurrentNode.LastChild
  else
    Node := ATreeWalker.FCurrentNode.FirstChild;
  while Node <> nil do
  begin
    Filtered := ATreeWalker.TestNode(Node);
    if Filtered = GP_FILTER_ACCEPT then
    begin
      ATreeWalker.FCurrentNode := Node;
      Exit(Node);
    end;
    if Filtered = GP_FILTER_SKIP then
    begin
      if AReversed then
        Child := Node.LastChild
      else
        Child := Node.FirstChild;
      if Child <> nil then
      begin
        Node := Child;
        Continue;
      end;
    end;
    while Node <> nil do
    begin
      if AReversed then
        Sibling := Node.PreviousSibling
      else
        Sibling := Node.NextSibling;
      if Sibling <> nil then
      begin
        Node := Sibling;
        Break;
      end;
      Parent := Node.Parent;
      if (Parent = nil) or (Parent = ATreeWalker.FRoot) or (Parent = ATreeWalker.FCurrentNode) then
        Exit;
      Node := Parent;
    end;
  end;
end;

function TGpTreeWalker.FirstChild: TGpNode;
begin
  Result := TreeWalkerFirstChild(Self, False);
end;

function TGpTreeWalker.LastChild: TGpNode;
begin
  Result := TreeWalkerFirstChild(Self, True);
end;

function TreeWalkerNextSiblingInternal(ATreeWalker: TGpTreeWalker; AReversed: Boolean): TGpNode;
var
  Node, Sibling: TGpNode;
  Filtered: Integer;
begin
  Result := nil;
  Node := ATreeWalker.FCurrentNode;
  if (Node = nil) or (Node = ATreeWalker.FRoot) then
    Exit;
  while True do
  begin
    if AReversed then
      Sibling := Node.PreviousSibling
    else
      Sibling := Node.NextSibling;
    while Sibling <> nil do
    begin
      Node := Sibling;
      Filtered := ATreeWalker.TestNode(Node);
      if Filtered = GP_FILTER_ACCEPT then
      begin
        ATreeWalker.FCurrentNode := Node;
        Exit(Node);
      end;
      if Filtered = GP_FILTER_REJECT then
        Sibling := nil
      else
      begin
        if AReversed then
          Sibling := Node.LastChild
        else
          Sibling := Node.FirstChild;
      end;
      if Sibling = nil then
      begin
        if AReversed then
          Sibling := Node.PreviousSibling
        else
          Sibling := Node.NextSibling;
      end;
    end;
    Node := Node.Parent;
    if (Node = nil) or (Node = ATreeWalker.FRoot) then
      Exit;
    if ATreeWalker.TestNode(Node) = GP_FILTER_ACCEPT then
      Exit;
  end;
end;

function TGpTreeWalker.PreviousSibling: TGpNode;
begin
  Result := TreeWalkerNextSiblingInternal(Self, True);
end;

function TGpTreeWalker.NextSibling: TGpNode;
begin
  Result := TreeWalkerNextSiblingInternal(Self, False);
end;

function TGpTreeWalker.PreviousNode: TGpNode;
var
  Node, LastChild, Parent: TGpNode;
  Filtered: Integer;
begin
  Result := nil;
  Node := FCurrentNode;
  if Node = nil then
    Exit;
  while Node <> FRoot do
  begin
    if Node = nil then
      Exit;
    while Node.PreviousSibling <> nil do
    begin
      Node := Node.PreviousSibling;
      Filtered := TestNode(Node);
      LastChild := Node.LastChild;
      while (Filtered <> GP_FILTER_REJECT) and (LastChild <> nil) do
      begin
        Node := LastChild;
        Filtered := TestNode(Node);
        LastChild := Node.LastChild;
      end;
      if Filtered = GP_FILTER_ACCEPT then
      begin
        FCurrentNode := Node;
        Exit(Node);
      end;
    end;
    if Node = FRoot then
      Break;
    Parent := Node.Parent;
    if Parent = nil then
      Exit;
    Node := Parent;
    Filtered := TestNode(Node);
    if Filtered = GP_FILTER_ACCEPT then
    begin
      FCurrentNode := Node;
      Exit(Node);
    end;
  end;
end;

function TGpTreeWalker.NextNode: TGpNode;
var
  Node, FirstChildNode, Sibling, Temp: TGpNode;
  Filtered: Integer;
begin
  Result := nil;
  if FCurrentNode = nil then
    Exit;
  Filtered := GP_FILTER_ACCEPT;
  Node := FCurrentNode;
  while True do
  begin
    while Filtered <> GP_FILTER_REJECT do
    begin
      FirstChildNode := Node.FirstChild;
      if FirstChildNode = nil then
        Break;
      Node := FirstChildNode;
      Filtered := TestNode(Node);
      if Filtered = GP_FILTER_ACCEPT then
      begin
        FCurrentNode := Node;
        Exit(Node);
      end;
    end;
    Sibling := nil;
    Temp := Node;
    while Temp <> nil do
    begin
      if Temp = FRoot then
        Break;
      Sibling := Temp.NextSibling;
      if Sibling <> nil then
        Break;
      Temp := Temp.Parent;
    end;
    if Sibling = nil then
      Exit;
    Node := Sibling;
    Filtered := TestNode(Node);
    if Filtered = GP_FILTER_ACCEPT then
    begin
      FCurrentNode := Node;
      Exit(Node);
    end;
  end;
end;

// ---------- Range ----------

function MakePoint(ANode: TGpNode; AOffset: Integer): TGpRangePoint;
begin
  Result.Node := ANode;
  Result.Offset := AOffset;
end;

function IsCharacterDataNode(ANode: TGpNode): Boolean; inline;
begin
  Result := (ANode <> nil) and (ANode.Kind in [gpNodeText, gpNodeCData, gpNodeComment, gpNodeProcessingInstruction]);
end;

function NodeContentLength(ANode: TGpNode): Integer;
begin
  Result := 0;
  if ANode = nil then
    Exit;
  if IsCharacterDataNode(ANode) then
    Result := System.Length(ANode.FData)
  else
    Result := ANode.ChildCount;
end;

function ClampRangeOffset(ANode: TGpNode; AOffset: Integer): Integer;
begin
  if AOffset < 0 then
    Result := 0
  else if AOffset > NodeContentLength(ANode) then
    Result := NodeContentLength(ANode)
  else
    Result := AOffset;
end;

function NodeChildIndex(ANode: TGpNode): Integer;
begin
  Result := -1;
  if (ANode = nil) or (ANode.Parent = nil) then
    Exit;
  Result := ANode.SiblingIndex;
end;

function NodeChildAt(ANode: TGpNode; AIndex: Integer): TGpNode;
begin
  Result := nil;
  if ANode = nil then
    Exit;
  if (AIndex < 0) or (AIndex >= ANode.ChildCount) then
    Exit;
  Result := ANode.Child[AIndex];
end;

function NodeStartPoint(ANode: TGpNode): TGpRangePoint;
begin
  if (ANode = nil) or (ANode.Parent = nil) then
    Result := MakePoint(ANode, 0)
  else
    Result := MakePoint(ANode.Parent, NodeChildIndex(ANode));
end;

function NodeEndPoint(ANode: TGpNode): TGpRangePoint;
begin
  if (ANode = nil) or (ANode.Parent = nil) then
    Result := MakePoint(ANode, 0)
  else
    Result := MakePoint(ANode.Parent, NodeChildIndex(ANode) + 1);
end;

function ChildOnPath(AContainer, ADescendant: TGpNode): TGpNode;
var
  N: TGpNode;
begin
  Result := nil;
  if not NodeContains(AContainer, ADescendant) or (AContainer = ADescendant) then
    Exit;
  N := ADescendant;
  while N <> nil do
  begin
    if N.Parent = AContainer then
      Exit(N);
    N := N.Parent;
  end;
end;

function PointCompare(const A, B: TGpRangePoint): Integer;
var
  ChildUnderA: TGpNode;
  ChildUnderB: TGpNode;
  RootA, RootB: TGpNode;
  Ordered: TGpNodeList;
  IndexA, IndexB, I: Integer;
  ChildIndex: Integer;
  ContainsB, ContainsA: Boolean;
begin
  if (A.Node = nil) or (B.Node = nil) then
    Exit(-1);
  if A.Node = B.Node then
  begin
    if A.Offset < B.Offset then
      Exit(-1);
    if A.Offset > B.Offset then
      Exit(1);
    Exit(0);
  end;
  RootA := RootOf(A.Node);
  RootB := RootOf(B.Node);
  if RootA <> RootB then
    Exit(-1);
  ContainsB := NodeContains(A.Node, B.Node); // A contains B
  ContainsA := NodeContains(B.Node, A.Node); // B contains A
  if ContainsB then
  begin
    ChildUnderA := ChildOnPath(A.Node, B.Node);
    ChildIndex := NodeChildIndex(ChildUnderA);
    if A.Offset <= ChildIndex then
      Exit(-1);
    Exit(1);
  end;
  if ContainsA then
    Exit(-PointCompare(B, A));
  Ordered := nil;
  CollectTreeOrder(RootA, Ordered);
  IndexA := -1;
  IndexB := -1;
  for I := 0 to High(Ordered) do
  begin
    if Ordered[I] = A.Node then
      IndexA := I;
    if Ordered[I] = B.Node then
      IndexB := I;
  end;
  if (IndexA < 0) or (IndexB < 0) then
    Exit(-1);
  if IndexA < IndexB then
    Result := -1
  else
    Result := 1;
end;

function NodeFullyContained(ARange: TGpRange; N: TGpNode): Boolean;
var
  NS, NE: TGpRangePoint;
begin
  Result := False;
  if (N = nil) or (ARange.FStart.Node = nil) or (RootOf(N) <> RootOf(ARange.FStart.Node)) then
    Exit;
  NS := NodeStartPoint(N);
  NE := NodeEndPoint(N);
  Result := (PointCompare(ARange.FStart, NS) <= 0) and (PointCompare(NE, ARange.FEnd) <= 0);
end;

function NodeIntersectsRange(ARange: TGpRange; N: TGpNode): Boolean;
begin
  Result := False;
  if (N = nil) or (ARange.FStart.Node = nil) or (RootOf(N) <> RootOf(ARange.FStart.Node)) then
    Exit;
  if NodeFullyContained(ARange, N) then
    Exit(True);
  if (N = ARange.FStart.Node) or (N = ARange.FEnd.Node) then
    Exit(True);
  if NodeContains(N, ARange.FStart.Node) or NodeContains(N, ARange.FEnd.Node) then
    Exit(True);
end;

function RangeCollapsed(ARange: TGpRange): Boolean;
begin
  Result := (ARange.FStart.Node = ARange.FEnd.Node) and (ARange.FStart.Offset = ARange.FEnd.Offset);
end;

procedure CloneNodeInto(ARange: TGpRange; N: TGpNode; OutParent: TGpNode); forward;

procedure CloneChildrenOf(ARange: TGpRange; OriginalParent, ClonedParent: TGpNode);
var
  Snapshot: TGpNodeList;
  C: TGpNode;
begin
  if (OriginalParent = nil) or (ClonedParent = nil) then
    Exit;
  Snapshot := NodeChildrenSnapshot(OriginalParent);
  for C in Snapshot do
    CloneNodeInto(ARange, C, ClonedParent);
end;

procedure CloneNodeInto(ARange: TGpRange; N: TGpNode; OutParent: TGpNode);
var
  ClonedShell, Cloned: TGpNode;
  OriginalData, ClonedData: string;
  IsStart, IsEnd: Boolean;
begin
  if (N = nil) or (OutParent = nil) then
    Exit;
  if not NodeIntersectsRange(ARange, N) then
    Exit;
  if NodeFullyContained(ARange, N) then
  begin
    OutParent.AppendChild(N.Clone(True));
    Exit;
  end;
  if IsCharacterDataNode(N) then
  begin
    OriginalData := N.FData;
    IsStart := N = ARange.FStart.Node;
    IsEnd := N = ARange.FEnd.Node;
    ClonedData := OriginalData;
    if IsStart and IsEnd then
      ClonedData := Copy(OriginalData, ARange.FStart.Offset + 1, ARange.FEnd.Offset - ARange.FStart.Offset)
    else if IsStart then
      ClonedData := Copy(OriginalData, ARange.FStart.Offset + 1, MaxInt)
    else if IsEnd then
      ClonedData := Copy(OriginalData, 1, ARange.FEnd.Offset);
    Cloned := N.Clone(False);
    Cloned.FData := ClonedData;
    OutParent.AppendChild(Cloned);
    Exit;
  end;
  ClonedShell := N.Clone(False);
  OutParent.AppendChild(ClonedShell);
  CloneChildrenOf(ARange, N, ClonedShell);
end;

constructor TGpRange.Create(ARoot: TGpNode);
begin
  inherited Create;
  if ARoot <> nil then
  begin
    FStart := MakePoint(ARoot, 0);
    FEnd := FStart;
    if ARoot.Kind = gpNodeDocument then
      FOwnerDocument := TGpDocument(ARoot)
    else
      FOwnerDocument := ARoot.OwnerDocument;
  end;
end;

function TGpRange.GetStartContainer: TGpNode;
begin
  Result := FStart.Node;
end;

function TGpRange.GetStartOffset: Integer;
begin
  Result := FStart.Offset;
end;

function TGpRange.GetEndContainer: TGpNode;
begin
  Result := FEnd.Node;
end;

function TGpRange.GetEndOffset: Integer;
begin
  Result := FEnd.Offset;
end;

function TGpRange.GetCollapsed: Boolean;
begin
  Result := RangeCollapsed(Self);
end;

function TGpRange.GetCommonAncestorContainer: TGpNode;
var
  Ancestors: TGpNodeList;
  N: TGpNode;
  A: TGpNode;
begin
  Result := nil;
  if FStart.Node = nil then
    Exit;
  if FStart.Node = FEnd.Node then
    Exit(FStart.Node);
  if RootOf(FStart.Node) <> RootOf(FEnd.Node) then
    Exit;
  Ancestors := nil;
  N := FStart.Node;
  while N <> nil do
  begin
    SetLength(Ancestors, System.Length(Ancestors) + 1);
    Ancestors[High(Ancestors)] := N;
    N := N.Parent;
  end;
  N := FEnd.Node;
  while N <> nil do
  begin
    for A in Ancestors do
      if A = N then
        Exit(A);
    N := N.Parent;
  end;
end;

procedure TGpRange.SetStartInternal(ANode: TGpNode; AOffset: Integer);
begin
  if ANode = nil then
    Exit;
  FStart := MakePoint(ANode, ClampRangeOffset(ANode, AOffset));
  if FOwnerDocument = nil then
    FOwnerDocument := ANode.OwnerDocument;
  if FEnd.Node = nil then
    FEnd := FStart
  else if RootOf(FEnd.Node) <> RootOf(FStart.Node) then
    FEnd := FStart
  else if PointCompare(FStart, FEnd) > 0 then
    FEnd := FStart;
end;

procedure TGpRange.SetEndInternal(ANode: TGpNode; AOffset: Integer);
begin
  if ANode = nil then
    Exit;
  FEnd := MakePoint(ANode, ClampRangeOffset(ANode, AOffset));
  if FOwnerDocument = nil then
    FOwnerDocument := ANode.OwnerDocument;
  if FStart.Node = nil then
    FStart := FEnd
  else if RootOf(FEnd.Node) <> RootOf(FStart.Node) then
    FStart := FEnd
  else if PointCompare(FStart, FEnd) > 0 then
    FStart := FEnd;
end;

procedure TGpRange.SetStart(ANode: TGpNode; AOffset: Integer);
begin
  SetStartInternal(ANode, AOffset);
end;

procedure TGpRange.SetEnd(ANode: TGpNode; AOffset: Integer);
begin
  SetEndInternal(ANode, AOffset);
end;

procedure TGpRange.SetStartBefore(ANode: TGpNode);
var
  Idx: Integer;
begin
  if (ANode = nil) or (ANode.Parent = nil) then
    Exit;
  Idx := NodeChildIndex(ANode);
  if Idx < 0 then
    Exit;
  SetStartInternal(ANode.Parent, Idx);
end;

procedure TGpRange.SetStartAfter(ANode: TGpNode);
var
  Idx: Integer;
begin
  if (ANode = nil) or (ANode.Parent = nil) then
    Exit;
  Idx := NodeChildIndex(ANode);
  if Idx < 0 then
    Exit;
  SetStartInternal(ANode.Parent, Idx + 1);
end;

procedure TGpRange.SetEndBefore(ANode: TGpNode);
var
  Idx: Integer;
begin
  if (ANode = nil) or (ANode.Parent = nil) then
    Exit;
  Idx := NodeChildIndex(ANode);
  if Idx < 0 then
    Exit;
  SetEndInternal(ANode.Parent, Idx);
end;

procedure TGpRange.SetEndAfter(ANode: TGpNode);
var
  Idx: Integer;
begin
  if (ANode = nil) or (ANode.Parent = nil) then
    Exit;
  Idx := NodeChildIndex(ANode);
  if Idx < 0 then
    Exit;
  SetEndInternal(ANode.Parent, Idx + 1);
end;

procedure TGpRange.SelectNode(ANode: TGpNode);
var
  Idx: Integer;
begin
  if (ANode = nil) or (ANode.Parent = nil) then
    Exit;
  Idx := NodeChildIndex(ANode);
  if Idx < 0 then
    Exit;
  SetStartInternal(ANode.Parent, Idx);
  SetEndInternal(ANode.Parent, Idx + 1);
end;

procedure TGpRange.SelectNodeContents(ANode: TGpNode);
begin
  if ANode = nil then
    Exit;
  SetStartInternal(ANode, 0);
  SetEndInternal(ANode, NodeContentLength(ANode));
end;

procedure TGpRange.Collapse(AToStart: Boolean);
begin
  if AToStart then
    FEnd := FStart
  else
    FStart := FEnd;
end;

function TGpRange.CloneRange: TGpRange;
begin
  Result := TGpRange.Create(FStart.Node);
  Result.FStart := FStart;
  Result.FEnd := FEnd;
  Result.FOwnerDocument := FOwnerDocument;
end;

function TGpRange.CloneContents: TGpDocumentFragment;
var
  Frag: TGpDocumentFragment;
  Cloned: TGpNode;
  CommonAncestor: TGpNode;
begin
  Frag := TGpDocumentFragment.Create;
  Frag.FOwnerDocument := FOwnerDocument;
  if RangeCollapsed(Self) then
    Exit(Frag);
  if FStart.Node = FEnd.Node then
  begin
    if IsCharacterDataNode(FStart.Node) then
    begin
      Cloned := FStart.Node.Clone(False);
      Cloned.FData := Copy(FStart.Node.FData, FStart.Offset + 1, FEnd.Offset - FStart.Offset);
      Frag.AppendChild(Cloned);
      Exit(Frag);
    end;
  end;
  CommonAncestor := GetCommonAncestorContainer;
  if CommonAncestor = nil then
    Exit(Frag);
  CloneChildrenOf(Self, CommonAncestor, Frag);
  Result := Frag;
end;

function TGpRange.CreateContextualFragment(const AHTML: string): TGpDocumentFragment;
var
  SrcNode, ContextElement, ParentNode: TGpNode;
  ContextTagName, ContextNamespaceURI, ContextEncoding: string;
begin
  // Parsed with the range's start node as context: the start node itself if
  // it is an element, its parent element for character-data nodes, and a
  // synthetic body element when neither applies (or the context is <html>).
  SrcNode := FStart.Node;
  ContextElement := nil;
  if SrcNode <> nil then
  begin
    if SrcNode.Kind = gpNodeElement then
      ContextElement := SrcNode
    else if SrcNode.Kind in [gpNodeText, gpNodeComment, gpNodeCData] then
    begin
      ParentNode := SrcNode.Parent;
      if (ParentNode <> nil) and (ParentNode.Kind = gpNodeElement) then
        ContextElement := ParentNode;
    end;
  end;
  if (ContextElement = nil) or IsHtmlElementNode(ContextElement) then
  begin
    ContextTagName := 'body';
    ContextNamespaceURI := 'http://www.w3.org/1999/xhtml';
    ContextEncoding := '';
  end
  else
    FragmentContextFor(ContextElement, ContextTagName, ContextNamespaceURI, ContextEncoding);
  if ContextElement <> nil then
    Result := TGpHtmlTreeBuilder.BuildFragment(AHTML, ContextTagName,
      ContextNamespaceURI, ContextEncoding, NodeScriptingEnabled(ContextElement))
  else
    Result := TGpHtmlTreeBuilder.BuildFragment(AHTML, ContextTagName,
      ContextNamespaceURI, ContextEncoding, NodeScriptingEnabled(SrcNode));
  Result.FOwnerDocument := FOwnerDocument;
  for var C in NodeChildrenSnapshot(Result) do
    SetOwnerDocumentRecursive(C, FOwnerDocument);
end;

procedure DeleteChildrenOf(ARange: TGpRange; N: TGpNode); forward;

procedure DeleteNodeIfSelected(ARange: TGpRange; N: TGpNode); forward;

function TGpRange.ExtractContents: TGpDocumentFragment;
begin
  Result := CloneContents;
  DeleteContents;
end;

procedure TGpRange.DeleteContents;
var
  SavedStart: TGpRangePoint;
  N: TGpNode;
  OriginalData, Prefix, Suffix: string;
  StartOffset, EndOffset, RemovedCount, I: Integer;
  CommonAncestor: TGpNode;
  Removed: TGpNode;
begin
  if RangeCollapsed(Self) or (FStart.Node = nil) then
    Exit;
  SavedStart := FStart;
  if FStart.Node = FEnd.Node then
  begin
    N := FStart.Node;
    StartOffset := FStart.Offset;
    EndOffset := FEnd.Offset;
    if IsCharacterDataNode(N) then
    begin
      OriginalData := N.FData;
      Prefix := Copy(OriginalData, 1, StartOffset);
      Suffix := Copy(OriginalData, EndOffset + 1, MaxInt);
      N.SetData(Prefix + Suffix);
      FStart := SavedStart;
      FEnd := SavedStart;
      Exit;
    end;
    RemovedCount := EndOffset - StartOffset;
    for I := 1 to RemovedCount do
      if StartOffset < N.ChildCount then
      begin
        Removed := N.Child[StartOffset];
        if N.RemoveChild(Removed) <> nil then
          Removed.Free;
      end;
    FStart := SavedStart;
    FEnd := SavedStart;
    Exit;
  end;
  CommonAncestor := GetCommonAncestorContainer;
  if CommonAncestor <> nil then
    DeleteChildrenOf(Self, CommonAncestor);
  FStart := SavedStart;
  FEnd := SavedStart;
end;

procedure DeleteNodeIfSelected(ARange: TGpRange; N: TGpNode);
var
  Parent, Removed: TGpNode;
  OriginalData, Prefix, Suffix: string;
  IsStart, IsEnd: Boolean;
  StartOffset, EndOffset: Integer;
begin
  if not NodeIntersectsRange(ARange, N) then
    Exit;
  if NodeFullyContained(ARange, N) then
  begin
    Parent := N.Parent;
    if Parent <> nil then
    begin
      Removed := Parent.RemoveChild(N);
      if Removed <> nil then
        Removed.Free;
    end;
    Exit;
  end;
  if IsCharacterDataNode(N) then
  begin
    IsStart := N = ARange.FStart.Node;
    IsEnd := N = ARange.FEnd.Node;
    OriginalData := N.FData;
    if IsStart and IsEnd then
    begin
      StartOffset := ARange.FStart.Offset;
      EndOffset := ARange.FEnd.Offset;
      Prefix := Copy(OriginalData, 1, StartOffset);
      Suffix := Copy(OriginalData, EndOffset + 1, MaxInt);
      N.SetData(Prefix + Suffix);
    end
    else if IsStart then
    begin
      StartOffset := ARange.FStart.Offset;
      N.SetData(Copy(OriginalData, 1, StartOffset));
    end
    else if IsEnd then
    begin
      EndOffset := ARange.FEnd.Offset;
      N.SetData(Copy(OriginalData, EndOffset + 1, MaxInt));
    end;
    Exit;
  end;
  DeleteChildrenOf(ARange, N);
end;

procedure DeleteChildrenOf(ARange: TGpRange; N: TGpNode);
var
  Snapshot: TGpNodeList;
  C: TGpNode;
begin
  if N = nil then
    Exit;
  Snapshot := NodeChildrenSnapshot(N);
  for C in Snapshot do
    DeleteNodeIfSelected(ARange, C);
end;

procedure InsertFragmentBefore(AParent, AFragment, ARef: TGpNode);
begin
  if (AParent = nil) or (AFragment = nil) then
    Exit;
  while AFragment.FirstChild <> nil do
    AParent.InsertBefore(AFragment.FirstChild, ARef);
end;

function SplitTextNode(ANode: TGpNode; AOffset: Integer): TGpNode;
var
  Parent: TGpNode;
  OriginalData, Prefix, Suffix: string;
begin
  Result := nil;
  if (ANode = nil) or (ANode.Kind <> gpNodeText) or (ANode.Parent = nil) then
    Exit;
  Parent := ANode.Parent;
  OriginalData := ANode.FData;
  Prefix := Copy(OriginalData, 1, AOffset);
  Suffix := Copy(OriginalData, AOffset + 1, MaxInt);
  Result := ANode.Clone(False);
  Result.FData := Suffix;
  ANode.SetData(Prefix);
  Parent.InsertBefore(Result, NextSiblingOf(ANode));
end;

procedure TGpRange.InsertNode(ANode: TGpNode);
var
  Parent: TGpNode;
  ARef: TGpNode;
  Trailing: TGpNode;
  InsertOffset: Integer;
begin
  if (ANode = nil) or (FStart.Node = nil) then
    Exit;
  if NodeContains(ANode, FStart.Node) then
    Exit;
  if FStart.Node.Kind = gpNodeText then
  begin
    if FStart.Node.Parent = nil then
      Exit;
    Parent := FStart.Node.Parent;
    if FStart.Offset = 0 then
      ARef := FStart.Node
    else if FStart.Offset >= System.Length(FStart.Node.FData) then
      ARef := NextSiblingOf(FStart.Node)
    else
    begin
      Trailing := SplitTextNode(FStart.Node, FStart.Offset);
      if Trailing = nil then
        Exit;
      ARef := Trailing;
    end;
  end
  else if FStart.Node.Kind in [gpNodeDocument, gpNodeDocumentFragment, gpNodeElement] then
  begin
    Parent := FStart.Node;
    InsertOffset := FStart.Offset;
    ARef := NodeChildAt(Parent, InsertOffset);
  end
  else
    Exit;
  if Parent = nil then
    Exit;
  if ANode.Kind = gpNodeDocumentFragment then
    InsertFragmentBefore(Parent, ANode, ARef)
  else
    Parent.InsertBefore(ANode, ARef);
end;

procedure TGpRange.SurroundContents(ANode: TGpNode);
var
  Frag: TGpDocumentFragment;
begin
  if ANode = nil then
    Exit;
  Frag := ExtractContents;
  try
    ANode.Clear;
    InsertNode(ANode);
    if ANode.Parent <> nil then
      InsertFragmentBefore(ANode, Frag, nil)
    else if FStart.Node <> nil then
    begin
      // InsertNode refused; restore extracted contents at collapsed start.
      if FStart.Node.Kind in [gpNodeDocument, gpNodeDocumentFragment, gpNodeElement] then
        InsertFragmentBefore(FStart.Node, Frag, NodeChildAt(FStart.Node, FStart.Offset));
    end;
  finally
    Frag.Free; // no children remain when insertion succeeded; otherwise discard only after restore
  end;
end;

function TGpRange.CompareBoundaryPoints(AHow: Integer; ASourceRange: TGpRange): Integer;
var
  A, B: TGpRangePoint;
begin
  Result := 0;
  if ASourceRange = nil then
    Exit;
  case AHow of
    GP_RANGE_START_TO_START:
      begin A := FStart; B := ASourceRange.FStart; end;
    GP_RANGE_START_TO_END:
      begin A := FEnd; B := ASourceRange.FStart; end;
    GP_RANGE_END_TO_END:
      begin A := FEnd; B := ASourceRange.FEnd; end;
    GP_RANGE_END_TO_START:
      begin A := FStart; B := ASourceRange.FEnd; end;
  else
    Exit;
  end;
  Result := PointCompare(A, B);
end;

function TGpRange.ComparePoint(ANode: TGpNode; AOffset: Integer): Integer;
var
  P: TGpRangePoint;
begin
  Result := -1;
  if (ANode = nil) or (FStart.Node = nil) then
    Exit;
  if (AOffset < 0) or (AOffset > NodeContentLength(ANode)) then
    Exit;
  if RootOf(ANode) <> RootOf(FStart.Node) then
    Exit;
  P := MakePoint(ANode, AOffset);
  if PointCompare(P, FStart) < 0 then
    Exit(-1);
  if PointCompare(P, FEnd) > 0 then
    Exit(1);
  Result := 0;
end;

function TGpRange.IsPointInRange(ANode: TGpNode; AOffset: Integer): Boolean;
var
  P: TGpRangePoint;
begin
  Result := False;
  if (ANode = nil) or (FStart.Node = nil) then
    Exit;
  if (AOffset < 0) or (AOffset > NodeContentLength(ANode)) then
    Exit;
  if RootOf(ANode) <> RootOf(FStart.Node) then
    Exit;
  P := MakePoint(ANode, AOffset);
  Result := (PointCompare(FStart, P) <= 0) and (PointCompare(P, FEnd) <= 0);
end;

function TGpRange.IntersectsNode(ANode: TGpNode): Boolean;
begin
  Result := NodeIntersectsRange(Self, ANode);
end;

function TGpRange.ToString: string;
var
  Frag: TGpDocumentFragment;
begin
  Frag := CloneContents;
  try
    Result := Frag.TextContent;
  finally
    Frag.Free;
  end;
end;

procedure TGpRange.Detach;
begin
end;

constructor TGpDocumentType.Create(const AName: string; const AData: string);
begin
  inherited Create(gpNodeDocumentType, AName, AData);
  FPublicId := '';
  FSystemId := '';
  FHasPublicId := False;
  FHasSystemId := False;
end;

constructor TGpDocumentFragment.Create;
begin
  inherited Create(gpNodeDocumentFragment);
  FContextElement := nil;
end;

constructor TGpTemplateElement.Create;
begin
  inherited Create('template');
  FContent := TGpDocumentFragment.Create;
  FContent.FContextElement := Self;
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

constructor TGpProcessingInstruction.Create(const ATarget: string; const AData: string);
begin
  inherited Create(gpNodeProcessingInstruction, ATarget, AData);
end;

function TGpProcessingInstruction.GetTarget: string;
begin
  Result := FName;
end;

constructor TGpElement.Create(const ATagName: string);
begin
  inherited Create(gpNodeElement, LowerCase(ATagName));
  FStyleDecl := TGpCSSStyleDeclaration.Create(Self);
  FClassListObj := TGpDOMTokenList.Create(Self);
  FDatasetObj := TGpDOMStringMap.Create(Self);
  FShadowRoot := nil;
end;

constructor TGpElement.Create(const ATagName: string; const ANamespaceURI: string);
begin
  inherited Create(gpNodeElement, ATagName);
  FStyleDecl := TGpCSSStyleDeclaration.Create(Self);
  FClassListObj := TGpDOMTokenList.Create(Self);
  FDatasetObj := TGpDOMStringMap.Create(Self);
  FShadowRoot := nil;
  FNamespaceURI := ANamespaceURI;
  SplitQualifiedName(ATagName, FPrefix, FLocalName);
end;

class function TGpElement.CreateForTag(const ATagName: string;
  const ANamespaceURI: string): TGpElement;
var
  IsHTML: Boolean;
begin
  // Dispatch lives in Gp.Dom.HtmlElements (TGpHTML* classes); nil means no
  // specific interface applies and a plain TGpElement is created here.
  Result := GpCreateHtmlElementForTag(ATagName, ANamespaceURI);
  if Result <> nil then
    Exit;
  IsHTML := (ANamespaceURI = '') or (ANamespaceURI = 'http://www.w3.org/1999/xhtml');
  if IsHTML and (ANamespaceURI = '') then
    Result := TGpElement.Create(ATagName)
  else
    Result := TGpElement.Create(ATagName, ANamespaceURI);
end;

procedure TGpElement.AssignAttributes(const AAttrs: TArray<TGpAttr>);
begin
  FAttributes := Copy(AAttrs, 0, System.Length(AAttrs));
end;

destructor TGpElement.Destroy;
begin
  FStyleDecl.Free;
  FClassListObj.Free;
  FDatasetObj.Free;
  FShadowRoot.Free;
  inherited Destroy;
end;

function TGpElement.AttachShadow(const AMode: TGpShadowRootMode): TGpShadowRoot;
begin
  // Staged: a second attach returns the existing root (the spec throws
  // NotSupportedError, and validates the host name/namespace).
  if FShadowRoot = nil then
  begin
    FShadowRoot := TGpShadowRoot.Create;
    FShadowRoot.FMode := AMode;
    FShadowRoot.FContextElement := Self;
    FShadowRoot.FOwnerDocument := GetOwnerDocument;
  end;
  Result := FShadowRoot;
end;

function TGpElement.GetShadowRoot: TGpShadowRoot;
begin
  if (FShadowRoot <> nil) and (FShadowRoot.FMode <> gpShadowClosed) then
    Result := FShadowRoot
  else
    Result := nil;
end;

function TGpElement.HasShadowRoot: Boolean;
begin
  // Runtime check: plain TGpNode objects with element kind exist and can be
  // cast to TGpElement by tree walks; FShadowRoot must not be read on them.
  Result := (Self is TGpElement) and (FShadowRoot <> nil);
end;

function TGpElement.IsSlotElement: Boolean;
begin
  Result := IsSlotElementNode(Self);
end;

function TGpElement.AssignedNodes(const AFlatten: Boolean): TGpNodeList;
begin
  Result := nil;
  if not IsSlotElementNode(Self) then
    Exit;
  if AFlatten then
    Result := FlattenSlotList(Self)
  else
    Result := FindSlottablesForSlot(Self);
end;

function TGpElement.AssignedElements(const AFlatten: Boolean): TGpElementList;
var
  Nodes: TGpNodeList;
begin
  Result := nil;
  Nodes := AssignedNodes(AFlatten);
  for var N in Nodes do
    if N.Kind = gpNodeElement then
    begin
      SetLength(Result, System.Length(Result) + 1);
      Result[High(Result)] := TGpElement(N);
    end;
end;

procedure TGpElement.AssignSlotNodes(const ANodes: TArray<TGpNode>);
var
  R: TGpNode;
  Mine: TGpNodeList;
begin
  if not IsSlotElementNode(Self) then
    Exit;
  R := Root;
  if not (R is TGpShadowRoot) then
    Exit;
  // Remove each node from any other slot's manual assignment in this tree.
  for var S in SlotsOfShadow(TGpShadowRoot(R)) do
    if S <> Self then
      for var I := High(S.FManualAssignedNodes) downto 0 do
        if NodeListContains(ANodes, S.FManualAssignedNodes[I]) then
        begin
          for var J := I to High(S.FManualAssignedNodes) - 1 do
            S.FManualAssignedNodes[J] := S.FManualAssignedNodes[J + 1];
          SetLength(S.FManualAssignedNodes, System.Length(S.FManualAssignedNodes) - 1);
        end;
  Mine := nil;
  for var N in ANodes do
    if IsSlottableNode(N) and not NodeListContains(Mine, N) then
    begin
      SetLength(Mine, System.Length(Mine) + 1);
      Mine[High(Mine)] := N;
    end;
  FManualAssignedNodes := Mine;
  QueueSlotRefreshForTarget(Self);
end;

constructor TGpShadowRoot.Create;
begin
  inherited Create;
  FMode := gpShadowOpen;
  FSlotAssignment := gpSlotAssignmentAutomatic;
end;

function TGpShadowRoot.GetHost: TGpElement;
begin
  Result := TGpElement(FContextElement);
end;

procedure TGpShadowRoot.SetSlotAssignment(const AValue: TGpSlotAssignmentMode);
begin
  if FSlotAssignment = AValue then
    Exit;
  FSlotAssignment := AValue;
  QueueSlotRefreshForTarget(Self);
end;

function TGpShadowRoot.GetElementById(const AId: string): TGpElement;
begin
  Result := FindById(Self, AId);
end;

// ---------- TGpCSSStyleDeclaration (29.c: Gp.Css declaration parser) ----------

function DeclKey(const AName: string): string;
var
  T: string;
begin
  T := Trim(AName);
  if (System.Length(T) >= 2) and (T[1] = '-') and (T[2] = '-') then
    Result := T // custom properties are case-sensitive
  else
    Result := LowerCase(T);
end;

function NormalizeDecls(const AList: TGpCssDeclarationList): TGpCssDeclarationList;
var
  D: TGpCssDeclaration;
  I: Integer;
  Key: string;
begin
  // Later declaration wins: drop earlier duplicates (CSSOM parsing).
  Result := nil;
  for D in AList do
  begin
    Key := DeclKey(D.Name);
    for I := High(Result) downto 0 do
      if DeclKey(Result[I].Name) = Key then
      begin
        var N := System.Length(Result);
        var K := I;
        while K < N - 1 do
        begin
          Result[K] := Result[K + 1];
          Inc(K);
        end;
        SetLength(Result, N - 1);
        Break;
      end;
    SetLength(Result, System.Length(Result) + 1);
    Result[High(Result)] := D;
  end;
end;

function FindDecl(const AList: TGpCssDeclarationList; const AKey: string): Integer;
var
  I: Integer;
begin
  Result := -1;
  for I := 0 to High(AList) do
    if DeclKey(AList[I].Name) = AKey then
      Exit(I);
end;

function SplitCssValueTokens(const S: string): TArray<string>;
var
  I, Depth, Start: Integer;
  C: Char;
begin
  Result := nil;
  Depth := 0;
  Start := 1;
  for I := 1 to System.Length(S) do
  begin
    C := S[I];
    if C = '(' then
      Inc(Depth)
    else if C = ')' then
    begin
      if Depth > 0 then
        Dec(Depth);
    end
    else if (Depth = 0) and (C in [' ', #9, #10, #12, #13]) then
    begin
      if I > Start then
      begin
        SetLength(Result, System.Length(Result) + 1);
        Result[High(Result)] := Copy(S, Start, I - Start);
      end;
      Start := I + 1;
    end;
  end;
  if Start <= System.Length(S) then
  begin
    SetLength(Result, System.Length(Result) + 1);
    Result[High(Result)] := Trim(Copy(S, Start, MaxInt));
  end;
end;

// Maps a longhand to its shorthand + component side (0..3 box, 0..1 overflow).
function ShorthandOf(const AKey: string; out AShorthand: string; out ASide: Integer): Boolean;
var
  Sides: array[0..3] of string;
  I: Integer;
begin
  Result := False;
  AShorthand := '';
  ASide := -1;
  Sides[0] := 'top';
  Sides[1] := 'right';
  Sides[2] := 'bottom';
  Sides[3] := 'left';
  for I := 0 to 3 do
    if AKey = 'margin-' + Sides[I] then
    begin
      AShorthand := 'margin';
      ASide := I;
      Exit(True);
    end;
  for I := 0 to 3 do
    if AKey = 'padding-' + Sides[I] then
    begin
      AShorthand := 'padding';
      ASide := I;
      Exit(True);
    end;
  for I := 0 to 3 do
    if AKey = 'border-' + Sides[I] + '-width' then
    begin
      AShorthand := 'border-width';
      ASide := I;
      Exit(True);
    end;
  for I := 0 to 3 do
    if AKey = 'border-' + Sides[I] + '-style' then
    begin
      AShorthand := 'border-style';
      ASide := I;
      Exit(True);
    end;
  for I := 0 to 3 do
    if AKey = 'border-' + Sides[I] + '-color' then
    begin
      AShorthand := 'border-color';
      ASide := I;
      Exit(True);
    end;
  if AKey = 'overflow-x' then
  begin
    AShorthand := 'overflow';
    ASide := 0;
    Exit(True);
  end;
  if AKey = 'overflow-y' then
  begin
    AShorthand := 'overflow';
    ASide := 1;
    Exit(True);
  end;
  Result := False;
end;

function ShorthandComponentCount(const AShorthand: string): Integer;
begin
  if AShorthand = 'overflow' then
    Result := 2
  else
    Result := 4;
end;

function ShorthandComponentValue(const ATokens: TArray<string>; const AShorthand: string; ASide: Integer): string;
begin
  Result := '';
  if System.Length(ATokens) = 0 then
    Exit;
  if AShorthand = 'overflow' then
  begin
    if ASide < System.Length(ATokens) then
      Result := ATokens[ASide]
    else
      Result := ATokens[0];
    Exit;
  end;
  case System.Length(ATokens) of
    1: Result := ATokens[0];
    2:
      if ASide mod 2 = 0 then
        Result := ATokens[0]
      else
        Result := ATokens[1];
    3:
      case ASide of
        0: Result := ATokens[0];
        1, 3: Result := ATokens[1];
      else
        Result := ATokens[2];
      end;
  else
    if (ASide >= 0) and (ASide <= High(ATokens)) then
      Result := ATokens[ASide];
  end;
end;

function ReadDeclsOf(ADecl: TGpCSSStyleDeclaration): TGpCssDeclarationList;
begin
  Result := NormalizeDecls(TGpCss.ParseDeclarations(ADecl.ReadText));
end;

procedure WriteDeclsOf(ADecl: TGpCSSStyleDeclaration; const AList: TGpCssDeclarationList);
begin
  ADecl.WriteText(TGpCss.SerializeDeclarations(AList));
end;

constructor TGpCSSStyleDeclaration.Create(AElement: TGpElement);
begin
  inherited Create;
  FElement := AElement;
end;

function TGpCSSStyleDeclaration.ReadText: string;
begin
  if FElement = nil then
    Result := ''
  else
    Result := FElement.GetAttributeOrDefault('style', '');
end;

procedure TGpCSSStyleDeclaration.WriteText(const AText: string);
begin
  if FElement = nil then
    Exit;
  if Trim(AText) = '' then
    FElement.RemoveAttribute('style')
  else
    FElement.SetAttribute('style', AText);
end;

function TGpCSSStyleDeclaration.GetCssText: string;
begin
  Result := ReadText;
end;

procedure TGpCSSStyleDeclaration.SetCssText(const AValue: string);
begin
  WriteText(AValue);
end;

function TGpCSSStyleDeclaration.GetLength: Integer;
begin
  Result := System.Length(ReadDeclsOf(Self));
end;

function TGpCSSStyleDeclaration.Item(AIndex: Integer): string;
var
  Decls: TGpCssDeclarationList;
begin
  Result := '';
  Decls := ReadDeclsOf(Self);
  if (AIndex >= 0) and (AIndex <= High(Decls)) then
    Result := DeclKey(Decls[AIndex].Name);
end;

function TGpCSSStyleDeclaration.GetPropertyValue(const AName: string): string;
var
  Decls: TGpCssDeclarationList;
  Key, Shorthand: string;
  Idx, Side: Integer;
begin
  Result := '';
  Key := DeclKey(AName);
  if Key = '' then
    Exit;
  Decls := ReadDeclsOf(Self);
  Idx := FindDecl(Decls, Key);
  if Idx >= 0 then
    Exit(Decls[Idx].Value);
  if ShorthandOf(Key, Shorthand, Side) then
  begin
    Idx := FindDecl(Decls, Shorthand);
    if Idx >= 0 then
      Result := ShorthandComponentValue(SplitCssValueTokens(Decls[Idx].Value), Shorthand, Side);
  end;
end;

function TGpCSSStyleDeclaration.GetPropertyPriority(const AName: string): string;
var
  Decls: TGpCssDeclarationList;
  Key, Shorthand: string;
  Idx, Side: Integer;
begin
  Result := '';
  Key := DeclKey(AName);
  if Key = '' then
    Exit;
  Decls := ReadDeclsOf(Self);
  Idx := FindDecl(Decls, Key);
  if Idx < 0 then
  begin
    if ShorthandOf(Key, Shorthand, Side) then
      Idx := FindDecl(Decls, Shorthand);
  end;
  if (Idx >= 0) and Decls[Idx].Important then
    Result := 'important';
end;

procedure TGpCSSStyleDeclaration.SetProperty(const AName, AValue: string; const APriority: string);
var
  Decls: TGpCssDeclarationList;
  Key, V: string;
  Idx: Integer;
  Important: Boolean;
begin
  Key := DeclKey(AName);
  if Key = '' then
    Exit;
  V := Trim(AValue);
  Important := SameText(Trim(APriority), 'important');
  // A trailing !important in the value is honored (staged; browsers
  // require the priority argument instead).
  if (System.Length(V) >= 10) and SameText(Copy(V, System.Length(V) - 9, 10), '!important') then
  begin
    Important := True;
    V := Trim(Copy(V, 1, System.Length(V) - 10));
  end;
  if V = '' then
  begin
    RemoveProperty(AName);
    Exit;
  end;
  Decls := ReadDeclsOf(Self);
  Idx := FindDecl(Decls, Key);
  if Idx >= 0 then
  begin
    Decls[Idx].Value := V;
    Decls[Idx].Important := Important;
  end
  else
  begin
    SetLength(Decls, System.Length(Decls) + 1);
    Decls[High(Decls)].Name := Key;
    Decls[High(Decls)].Value := V;
    Decls[High(Decls)].Important := Important;
  end;
  WriteDeclsOf(Self, Decls);
end;

function TGpCSSStyleDeclaration.RemoveProperty(const AName: string): string;
var
  Decls, Out_: TGpCssDeclarationList;
  Key, Shorthand, Longhand: string;
  Idx, Side, I, Count: Integer;
  D: TGpCssDeclaration;
  Tokens: TArray<string>;
  Sides: array[0..3] of string;
begin
  Result := '';
  Key := DeclKey(AName);
  if Key = '' then
    Exit;
  Decls := ReadDeclsOf(Self);
  Idx := FindDecl(Decls, Key);
  if Idx >= 0 then
  begin
    Result := Decls[Idx].Value;
    for I := Idx to High(Decls) - 1 do
      Decls[I] := Decls[I + 1];
    SetLength(Decls, System.Length(Decls) - 1);
    WriteDeclsOf(Self, Decls);
    Exit;
  end;
  // Component of a shorthand: expand the other sides as longhands.
  if ShorthandOf(Key, Shorthand, Side) then
  begin
    Idx := FindDecl(Decls, Shorthand);
    if Idx >= 0 then
    begin
      Tokens := SplitCssValueTokens(Decls[Idx].Value);
      Result := ShorthandComponentValue(Tokens, Shorthand, Side);
      Out_ := nil;
      for D in Decls do
        if DeclKey(D.Name) <> Shorthand then
        begin
          SetLength(Out_, System.Length(Out_) + 1);
          Out_[High(Out_)] := D;
        end;
      Sides[0] := 'top';
      Sides[1] := 'right';
      Sides[2] := 'bottom';
      Sides[3] := 'left';
      Count := ShorthandComponentCount(Shorthand);
      for I := 0 to Count - 1 do
      begin
        if I = Side then
          Continue;
        if Shorthand = 'overflow' then
        begin
          if I = 0 then
            Longhand := 'overflow-x'
          else
            Longhand := 'overflow-y';
        end
        else if Shorthand = 'margin' then
          Longhand := 'margin-' + Sides[I]
        else if Shorthand = 'padding' then
          Longhand := 'padding-' + Sides[I]
        else if Copy(Shorthand, 1, 7) = 'border-' then
          Longhand := 'border-' + Sides[I] + Copy(Shorthand, 7, MaxInt)
        else
          Continue;
        SetLength(Out_, System.Length(Out_) + 1);
        Out_[High(Out_)].Name := Longhand;
        Out_[High(Out_)].Value := ShorthandComponentValue(Tokens, Shorthand, I);
        Out_[High(Out_)].Important := Decls[Idx].Important;
      end;
      WriteDeclsOf(Self, Out_);
    end;
  end;
end;

// ---------- stylesheets + computed style (29.d/e) ----------

procedure CollectStyleElements(ANode: TGpNode; var AList: TArray<TGpElement>);
var
  C: TGpNode;
begin
  if ANode = nil then
    Exit;
  if (ANode.Kind = gpNodeElement) and SameText(ANode.Name, 'style') and
     ((ANode.NamespaceURI = '') or SameText(ANode.NamespaceURI, 'http://www.w3.org/1999/xhtml')) then
  begin
    SetLength(AList, System.Length(AList) + 1);
    AList[High(AList)] := TGpElement(ANode);
  end;
  for C in ANode.ChildNodes do
    CollectStyleElements(C, AList);
end;

function SheetsForDocument(ADoc: TGpDocument): TArray<TGpCssStyleSheet>;
var
  I: Integer;
begin
  Result := nil;
  if ADoc = nil then
    Exit;
  ADoc.EnsureStyleSheets;
  SetLength(Result, System.Length(ADoc.FCachedSheets));
  for I := 0 to High(ADoc.FCachedSheets) do
    Result[I] := TGpCssStyleSheet(ADoc.FCachedSheets[I]);
end;

procedure TGpDocument.EnsureStyleSheets;
var
  Collected: TArray<TGpElement>;
  NewElements: TArray<TGpElement>;
  NewSheets: TArray<TObject>;
  NewSources: TArray<string>;
  E: TGpElement;
  I, J: Integer;
  Source: string;
  Sheet: TGpCssStyleSheet;
  Found: Boolean;
  SourceChanged: Boolean;
begin
  Collected := nil;
  CollectStyleElements(Self, Collected);
  NewElements := nil;
  NewSheets := nil;
  NewSources := nil;
  for E in Collected do
  begin
    Source := E.TextContent;
    Found := False;
    SourceChanged := False;
    Sheet := nil;
    for I := 0 to High(FCachedSheetElements) do
      if FCachedSheetElements[I] = E then
      begin
        Found := True;
        Sheet := TGpCssStyleSheet(FCachedSheets[I]);
        if FCachedSheetSources[I] <> Source then
        begin
          Sheet.ReplaceSync(Source);
          SourceChanged := True;
        end;
        Break;
      end;
    if not Found then
      Sheet := TGpCss.ParseStyleSheet(Source);
    // Resolve @import (30.b) on creation and after text-driven re-parse.
    if Assigned(FImportResolver) and (SourceChanged or not Found) then
    begin
      var Resolver: TGpImportResolver := FImportResolver;
      var LoadFunc: TGpCssImportLoadFunc := nil;
      LoadFunc :=
        function(const AUrl: string): TGpCssImportResult
        begin
          var R := Resolver(AUrl);
          Result.Ok := R.Ok;
          Result.Text := R.Text;
        end;
      TGpCss.ResolveImports(Sheet, BaseURI, LoadFunc);
    end;
    SetLength(NewElements, System.Length(NewElements) + 1);
    SetLength(NewSheets, System.Length(NewSheets) + 1);
    SetLength(NewSources, System.Length(NewSources) + 1);
    NewElements[High(NewElements)] := E;
    NewSheets[High(NewSheets)] := Sheet;
    NewSources[High(NewSources)] := Source;
  end;
  // free sheets whose <style> element left the document
  for I := 0 to High(FCachedSheets) do
  begin
    Found := False;
    for J := 0 to High(NewElements) do
      if NewElements[J] = FCachedSheetElements[I] then
      begin
        Found := True;
        Break;
      end;
    if not Found then
      FCachedSheets[I].Free;
  end;
  FCachedSheetElements := NewElements;
  FCachedSheets := NewSheets;
  FCachedSheetSources := NewSources;
end;

function TGpDocument.GetStyleSheetsList: TGpStyleSheetList;
begin
  if FStyleSheetsList = nil then
    FStyleSheetsList := TGpStyleSheetList.Create(Self);
  Result := FStyleSheetsList;
end;

function TGpDocument.GetComputedStyle(AElement: TGpElement; const APseudo: string): TGpComputedStyleDeclaration;
begin
  // APseudo staged (ignored; pseudo-element cascade is 31.b).
  Result := TGpComputedStyleDeclaration.Create(Self, AElement);
end;

constructor TGpStyleSheetList.Create(ADocument: TGpDocument);
begin
  inherited Create;
  FDocument := ADocument;
end;

function TGpStyleSheetList.GetLength: Integer;
begin
  Result := 0;
  if FDocument <> nil then
  begin
    FDocument.EnsureStyleSheets;
    Result := System.Length(FDocument.FCachedSheets);
  end;
end;

function TGpStyleSheetList.GetItem(AIndex: Integer): TObject;
begin
  Result := nil;
  if FDocument = nil then
    Exit;
  FDocument.EnsureStyleSheets;
  if (AIndex >= 0) and (AIndex <= High(FDocument.FCachedSheets)) then
    Result := FDocument.FCachedSheets[AIndex];
end;

function TGpStyleSheetList.Item(AIndex: Integer): TObject;
begin
  Result := GetItem(AIndex);
end;

constructor TGpComputedStyleDeclaration.Create(ADocument: TGpDocument; AElement: TGpElement);
begin
  inherited Create(AElement);
  FDocument := ADocument;
  FCacheText := '';
  FCacheSerial := 0;
  FCacheValid := False;
end;

procedure TGpComputedStyleDeclaration.Refresh;
var
  Sheets: TArray<TGpCssStyleSheet>;
  Computed: TGpComputedStyle;
  Decls: TGpCssDeclarationList;
  P: TGpStyledProperty;
begin
  if FElement = nil then
    Exit;
  if FCacheValid and (FCacheSerial = GMutationSerial) and
     (FCacheCssSerial = TGpCssMutationSerial) then
    Exit;
  if FElement.FDestroying then
  begin
    FCacheText := '';
    FCacheValid := True;
    FCacheSerial := GMutationSerial;
    FCacheCssSerial := TGpCssMutationSerial;
    Exit;
  end;
  Sheets := SheetsForDocument(FDocument);
  Computed := TGpStyle.ComputedStyle(FElement, Sheets);
  Decls := nil;
  for P in Computed.Items do
  begin
    SetLength(Decls, System.Length(Decls) + 1);
    Decls[High(Decls)].Name := P.Name;
    Decls[High(Decls)].Value := P.Value;
    Decls[High(Decls)].Important := False; // staged: priority not carried by Gp.Style items
  end;
  FCacheText := TGpCss.SerializeDeclarations(Decls);
  FCacheSerial := GMutationSerial;
  FCacheCssSerial := TGpCssMutationSerial;
  FCacheValid := True;
  FElement.ClearDirty; // consumed the 27.c invalidation for this element
end;

function TGpComputedStyleDeclaration.ReadText: string;
begin
  Refresh;
  Result := FCacheText;
end;

procedure TGpComputedStyleDeclaration.WriteText(const AText: string);
begin
  // read-only (staged no-op; the spec throws on mutation attempts)
end;

function TGpElement.GetTranslate: Boolean;
begin
  Result := HasAttribute('translate');
end;

procedure TGpElement.SetTranslate(const AValue: Boolean);
begin
  if AValue then
    SetAttribute('translate', '')
  else
    RemoveAttribute('translate');
end;

function TGpElement.GetInnerText: string;
begin
  Result := GetAttributeOrDefault('innertext', '');
end;

procedure TGpElement.SetInnerText(const AValue: string);
begin
  SetAttribute('innertext', AValue);
end;

function TGpElement.GetOuterText: string;
begin
  Result := GetAttributeOrDefault('outertext', '');
end;

procedure TGpElement.SetOuterText(const AValue: string);
begin
  SetAttribute('outertext', AValue);
end;

function TGpElement.GetInert: Boolean;
begin
  Result := HasAttribute('inert');
end;

procedure TGpElement.SetInert(const AValue: Boolean);
begin
  if AValue then
    SetAttribute('inert', '')
  else
    RemoveAttribute('inert');
end;

function TGpElement.GetAccessKey: string;
begin
  Result := GetAttributeOrDefault('accesskey', '');
end;

procedure TGpElement.SetAccessKey(const AValue: string);
begin
  SetAttribute('accesskey', AValue);
end;

function TGpElement.GetAccessKeyLabel: string;
begin
  Result := GetAttributeOrDefault('accesskeylabel', '');
end;

function TGpElement.GetDraggable: Boolean;
begin
  Result := HasAttribute('draggable');
end;

procedure TGpElement.SetDraggable(const AValue: Boolean);
begin
  if AValue then
    SetAttribute('draggable', '')
  else
    RemoveAttribute('draggable');
end;

function TGpElement.GetContentEditable: string;
begin
  Result := GetAttributeOrDefault('contenteditable', '');
end;

procedure TGpElement.SetContentEditable(const AValue: string);
begin
  SetAttribute('contenteditable', AValue);
end;

function TGpElement.GetIsContentEditable: Boolean;
begin
  Result := HasAttribute('iscontenteditable');
end;

function TGpElement.GetEditContext: TObject;
begin
  Result := FEditContext;
end;

procedure TGpElement.SetEditContext(const AValue: TObject);
begin
  FEditContext := AValue;
end;

function TGpElement.GetPopover: string;
begin
  Result := GetAttributeOrDefault('popover', '');
end;

procedure TGpElement.SetPopover(const AValue: string);
begin
  SetAttribute('popover', AValue);
end;

function TGpElement.GetSpellcheck: Boolean;
begin
  Result := HasAttribute('spellcheck');
end;

procedure TGpElement.SetSpellcheck(const AValue: Boolean);
begin
  if AValue then
    SetAttribute('spellcheck', '')
  else
    RemoveAttribute('spellcheck');
end;

function TGpElement.GetInputMode: string;
begin
  Result := GetAttributeOrDefault('inputmode', '');
end;

procedure TGpElement.SetInputMode(const AValue: string);
begin
  SetAttribute('inputmode', AValue);
end;

function TGpElement.GetEnterKeyHint: string;
begin
  Result := GetAttributeOrDefault('enterkeyhint', '');
end;

procedure TGpElement.SetEnterKeyHint(const AValue: string);
begin
  SetAttribute('enterkeyhint', AValue);
end;

function TGpElement.GetAutocapitalize: string;
begin
  Result := GetAttributeOrDefault('autocapitalize', '');
end;

procedure TGpElement.SetAutocapitalize(const AValue: string);
begin
  SetAttribute('autocapitalize', AValue);
end;

function TGpElement.GetAutocorrect: Boolean;
begin
  Result := HasAttribute('autocorrect');
end;

procedure TGpElement.SetAutocorrect(const AValue: Boolean);
begin
  if AValue then
    SetAttribute('autocorrect', '')
  else
    RemoveAttribute('autocorrect');
end;

function TGpElement.GetNonce: string;
begin
  Result := GetAttributeOrDefault('nonce', '');
end;

procedure TGpElement.SetNonce(const AValue: string);
begin
  SetAttribute('nonce', AValue);
end;

function TGpElement.GetHeadingOffset: Integer;
var
  V: Integer;
begin
  Result := 0;
  if TryStrToInt(GetAttributeOrDefault('headingoffset', ''), V) then
    Result := V;
end;

procedure TGpElement.SetHeadingOffset(const AValue: Integer);
begin
  SetAttribute('headingoffset', IntToStr(AValue));
end;

function TGpElement.GetHeadingReset: Boolean;
begin
  Result := HasAttribute('headingreset');
end;

procedure TGpElement.SetHeadingReset(const AValue: Boolean);
begin
  if AValue then
    SetAttribute('headingreset', '')
  else
    RemoveAttribute('headingreset');
end;

function TGpElement.GetInternals: TObject;
begin
  Result := nil;
end;

function TGpElement.GetOffsetParent: TGpElement;
begin
  Result := nil;
end;

function TGpElement.GetOffsetTop: Integer;
begin
  Result := 0;
end;

function TGpElement.GetOffsetLeft: Integer;
begin
  Result := 0;
end;

function TGpElement.GetOffsetWidth: Integer;
begin
  Result := 0;
end;

function TGpElement.GetOffsetHeight: Integer;
begin
  Result := 0;
end;

function TGpElement.GetIsFormAssociatedCustomElement: Boolean;
begin
  Result := HasAttribute('isformassociatedcustomelement');
end;

function TGpElement.GetContainerTiming: string;
begin
  Result := GetAttributeOrDefault('containertiming', '');
end;

procedure TGpElement.SetContainerTiming(const AValue: string);
begin
  SetAttribute('containertiming', AValue);
end;

function TGpElement.GetContainerTimingIgnore: Boolean;
begin
  Result := HasAttribute('containertimingignore');
end;

procedure TGpElement.SetContainerTimingIgnore(const AValue: Boolean);
begin
  if AValue then
    SetAttribute('containertimingignore', '')
  else
    RemoveAttribute('containertimingignore');
end;

procedure TGpElement.Click();
var
  Init: TGpMouseEventInit;
  Ev: TGpMouseEvent;
begin
  // HTMLElement.click(): dispatch a trusted, bubbling, cancelable,
  // composed click; activation behavior (28.e) follows in DispatchEvent.
  if FDestroying then
    Exit;
  Init := TGpMouseEventInit.Default;
  Init.Bubbles := True;
  Init.Cancelable := True;
  Init.Composed := True;
  Ev := TGpMouseEvent.Create('click', Init);
  try
    Ev.MarkTrusted;
    DispatchEvent(Ev);
  finally
    Ev.Free;
  end;
end;

function TGpElement.AttachInternals(): TObject;
begin
  Result := nil;
end;

procedure TGpElement.ShowPopover(AOptions: TObject = nil);
begin
end;

procedure TGpElement.HidePopover();
begin
end;

function TGpElement.TogglePopover(AOptions: Boolean = False): Boolean;
begin
  Result := False;
end;

function TGpTemplateElement.GetHtmlFor: string;
begin
  Result := GetAttributeOrDefault('for', '');
end;

procedure TGpTemplateElement.SetHtmlFor(const AValue: string);
begin
  SetAttribute('for', AValue);
end;

function TGpTemplateElement.GetShadowRootMode: string;
begin
  Result := GetAttributeOrDefault('shadowrootmode', '');
end;

procedure TGpTemplateElement.SetShadowRootMode(const AValue: string);
begin
  SetAttribute('shadowrootmode', AValue);
end;

function TGpTemplateElement.GetShadowRootDelegatesFocus: Boolean;
begin
  Result := HasAttribute('shadowrootdelegatesfocus');
end;

procedure TGpTemplateElement.SetShadowRootDelegatesFocus(const AValue: Boolean);
begin
  if AValue then
    SetAttribute('shadowrootdelegatesfocus', '')
  else
    RemoveAttribute('shadowrootdelegatesfocus');
end;

function TGpTemplateElement.GetShadowRootClonable: Boolean;
begin
  Result := HasAttribute('shadowrootclonable');
end;

procedure TGpTemplateElement.SetShadowRootClonable(const AValue: Boolean);
begin
  if AValue then
    SetAttribute('shadowrootclonable', '')
  else
    RemoveAttribute('shadowrootclonable');
end;

function TGpTemplateElement.GetShadowRootSerializable: Boolean;
begin
  Result := HasAttribute('shadowrootserializable');
end;

procedure TGpTemplateElement.SetShadowRootSerializable(const AValue: Boolean);
begin
  if AValue then
    SetAttribute('shadowrootserializable', '')
  else
    RemoveAttribute('shadowrootserializable');
end;

function TGpTemplateElement.GetShadowRootReferenceTarget: string;
begin
  Result := GetAttributeOrDefault('shadowrootreferencetarget', '');
end;

procedure TGpTemplateElement.SetShadowRootReferenceTarget(const AValue: string);
begin
  SetAttribute('shadowrootreferencetarget', AValue);
end;

function TGpTemplateElement.GetShadowRootSlotAssignment: string;
begin
  Result := GetAttributeOrDefault('shadowrootslotassignment', '');
end;

procedure TGpTemplateElement.SetShadowRootSlotAssignment(const AValue: string);
begin
  SetAttribute('shadowrootslotassignment', AValue);
end;

function TGpTemplateElement.GetShadowRootCustomElementRegistry: string;
begin
  Result := GetAttributeOrDefault('shadowrootcustomelementregistry', '');
end;

procedure TGpTemplateElement.SetShadowRootCustomElementRegistry(const AValue: string);
begin
  SetAttribute('shadowrootcustomelementregistry', AValue);
end;

function TGpElement.GetId: string;
begin
  Result := GetAttributeOrDefault('id', '');
end;

procedure TGpElement.SetId(const AValue: string);
begin
  SetAttribute('id', AValue);
end;

function TGpElement.GetClassNameAttr: string;
begin
  Result := GetAttributeOrDefault('class', '');
end;

procedure TGpElement.SetClassNameAttr(const AValue: string);
begin
  SetAttribute('class', AValue);
end;

function TGpElement.GetTagName: string;
begin
  Result := FName;
end;

function TGpElement.GetHidden: Boolean;
begin
  // Boolean reflection staged: any present value reads True (the spec's
  // "until-found" state is not distinguished).
  Result := HasAttribute('hidden');
end;

procedure TGpElement.SetHidden(const AValue: Boolean);
begin
  if AValue then
    SetAttribute('hidden', '')
  else
    RemoveAttribute('hidden');
end;

function TGpElement.GetTitle: string;
begin
  Result := GetAttributeOrDefault('title', '');
end;

procedure TGpElement.SetTitle(const AValue: string);
begin
  SetAttribute('title', AValue);
end;

function TGpElement.GetLang: string;
begin
  Result := GetAttributeOrDefault('lang', '');
end;

procedure TGpElement.SetLang(const AValue: string);
begin
  SetAttribute('lang', AValue);
end;

function TGpElement.GetDir: string;
var
  Raw: string;
begin
  // Enumerated reflection: invalid/missing values read as ''.
  Raw := AsciiLowerStr(GetAttributeOrDefault('dir', ''));
  if (Raw = 'ltr') or (Raw = 'rtl') or (Raw = 'auto') then
    Result := Raw
  else
    Result := '';
end;

procedure TGpElement.SetDir(const AValue: string);
begin
  SetAttribute('dir', AValue);
end;

function TGpElement.GetAttributes: TArray<TGpAttr>;
begin
  Result := Copy(FAttributes);
end;

function TGpElement.AttributesNamedMap: TGpNamedNodeMap;
begin
  Result := TGpNamedNodeMap.Create(FAttributes);
end;

// ---------- tag-specific element interfaces (26.b) ----------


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
  AValue := Default(TGpAttr);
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
var
  NameMatches: Boolean;
begin
  AValue := '';
  for var A in FAttributes do
  begin
    if IsHTMLSerializationNamespace(FNamespaceURI) then
      NameMatches := SameText(A.Name, AName)
    else
      NameMatches := A.Name = AName;
    if NameMatches then
    begin
      AValue := A.Value;
      Exit(True);
    end;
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
  NameMatches: Boolean;
begin
  OldValue := '';
  HasOld := False;
  for var I := 0 to System.Length(FAttributes) - 1 do
  begin
    if IsHTMLSerializationNamespace(FNamespaceURI) then
      NameMatches := SameText(FAttributes[I].Name, AName)
    else
      NameMatches := FAttributes[I].Name = AName;
    if NameMatches then
    begin
      OldValue := FAttributes[I].Value;
      HasOld := True;
      FAttributes[I].Value := AValue;
      FAttributes[I].HasValue := True;
      EmitAttribute(Self, FAttributes[I].Name, OldValue, HasOld);
      Exit;
    end;
  end;
  SetLength(FAttributes, System.Length(FAttributes) + 1);
  if IsHTMLSerializationNamespace(FNamespaceURI) then
    FAttributes[High(FAttributes)].Name := LowerCase(AName)
  else
    FAttributes[High(FAttributes)].Name := AName;
  FAttributes[High(FAttributes)].Value := AValue;
  FAttributes[High(FAttributes)].HasValue := True;
  FAttributes[High(FAttributes)].NamespaceURI := '';
  FAttributes[High(FAttributes)].Prefix := '';
  FAttributes[High(FAttributes)].LocalName := FAttributes[High(FAttributes)].Name;
  EmitAttribute(Self, FAttributes[High(FAttributes)].Name, '', HasOld);
end;

function TGpElement.HasAttributeNS(const ANamespaceURI, ALocalName: string): Boolean;
var
  Dummy: string;
begin
  Result := GetAttributeNS(ANamespaceURI, ALocalName, Dummy);
end;

function TGpElement.GetAttributeNS(const ANamespaceURI, ALocalName: string; out AValue: string): Boolean;
begin
  AValue := '';
  for var A in FAttributes do
    if (A.NamespaceURI = ANamespaceURI) and (A.LocalName = ALocalName) then
    begin
      AValue := A.Value;
      Exit(True);
    end;
  Result := False;
end;

function TGpElement.GetAttributeNS(const ANamespaceURI, ALocalName: string): string;
begin
  if not GetAttributeNS(ANamespaceURI, ALocalName, Result) then
    Result := '';
end;

procedure TGpElement.SetAttributeNS(const ANamespaceURI, AQualifiedName, AValue: string);
var
  OldValue: string;
  Prefix, LocalName: string;
begin
  SplitQualifiedName(AQualifiedName, Prefix, LocalName);
  for var I := 0 to System.Length(FAttributes) - 1 do
    if (FAttributes[I].NamespaceURI = ANamespaceURI) and
       (FAttributes[I].LocalName = LocalName) then
    begin
      OldValue := FAttributes[I].Value;
      FAttributes[I].Name := AQualifiedName;
      FAttributes[I].Value := AValue;
      FAttributes[I].HasValue := True;
      FAttributes[I].NamespaceURI := ANamespaceURI;
      FAttributes[I].Prefix := Prefix;
      FAttributes[I].LocalName := LocalName;
      EmitAttribute(Self, FAttributes[I].Name, OldValue, True);
      Exit;
    end;
  SetLength(FAttributes, System.Length(FAttributes) + 1);
  FAttributes[High(FAttributes)].Name := AQualifiedName;
  FAttributes[High(FAttributes)].Value := AValue;
  FAttributes[High(FAttributes)].HasValue := True;
  FAttributes[High(FAttributes)].NamespaceURI := ANamespaceURI;
  FAttributes[High(FAttributes)].Prefix := Prefix;
  FAttributes[High(FAttributes)].LocalName := LocalName;
  EmitAttribute(Self, FAttributes[High(FAttributes)].Name, '', False);
end;

procedure TGpElement.RemoveAttributeNS(const ANamespaceURI, ALocalName: string);
var
  I, K: Integer;
  OldValue, OldName: string;
begin
  for I := 0 to System.Length(FAttributes) - 1 do
    if (FAttributes[I].NamespaceURI = ANamespaceURI) and
       (FAttributes[I].LocalName = ALocalName) then
    begin
      OldValue := FAttributes[I].Value;
      OldName := FAttributes[I].Name;
      for K := I to System.Length(FAttributes) - 2 do
        FAttributes[K] := FAttributes[K + 1];
      SetLength(FAttributes, System.Length(FAttributes) - 1);
      EmitAttribute(Self, OldName, OldValue, True);
      Exit;
    end;
end;

procedure TGpElement.RemoveAttribute(const AName: string);
var
  I, K: Integer;
  OldValue, OldName: string;
  NameMatches: Boolean;
begin
  for I := 0 to System.Length(FAttributes) - 1 do
  begin
    if IsHTMLSerializationNamespace(FNamespaceURI) then
      NameMatches := SameText(FAttributes[I].Name, AName)
    else
      NameMatches := FAttributes[I].Name = AName;
    if NameMatches then
    begin
      OldValue := FAttributes[I].Value;
      OldName := FAttributes[I].Name;
      for K := I to System.Length(FAttributes) - 2 do
        FAttributes[K] := FAttributes[K + 1];
      SetLength(FAttributes, System.Length(FAttributes) - 1);
      EmitAttribute(Self, OldName, OldValue, True);
      Exit;
    end;
  end;
end;

// ---------- class tokens / DOMTokenList (29.b) / dataset (29.a) ----------

function SplitClassTokens(const S: string): TArray<string>;
var
  Parts: TArray<string>;
begin
  Parts := S.Split([' ', #9, #10, #12, #13]);
  Result := nil;
  for var P in Parts do
    if P <> '' then
    begin
      SetLength(Result, System.Length(Result) + 1);
      Result[High(Result)] := P;
    end;
end;

function IsValidToken(const S: string): Boolean;
begin
  Result := (S <> '') and (Pos(' ', S) = 0) and (Pos(#9, S) = 0) and
    (Pos(#10, S) = 0) and (Pos(#12, S) = 0) and (Pos(#13, S) = 0);
end;

function NormalizeTokens(const ATokens: TArray<string>): TArray<string>;
var
  T: string;
  Dup: Boolean;
  J: Integer;
begin
  Result := nil;
  for T in ATokens do
  begin
    if not IsValidToken(T) then
      Continue;
    Dup := False;
    for J := 0 to High(Result) do
      if Result[J] = T then
      begin
        Dup := True;
        Break;
      end;
    if not Dup then
    begin
      SetLength(Result, System.Length(Result) + 1);
      Result[High(Result)] := T;
    end;
  end;
end;

function TGpElement.ClassTokens: TArray<string>;
begin
  Result := SplitClassTokens(ClassNameAttr);
end;

function TGpElement.HasClass(const AClassName: string): Boolean;
begin
  for var C in ClassTokens do
    if C = AClassName then
      Exit(True);
  Result := False;
end;

constructor TGpDOMTokenList.Create(AElement: TGpElement);
begin
  inherited Create;
  FElement := AElement;
end;

function TGpDOMTokenList.GetLength: Integer;
begin
  if FElement = nil then
    Result := 0
  else
    Result := System.Length(FElement.ClassTokens);
end;

function TGpDOMTokenList.GetItem(AIndex: Integer): string;
var
  Toks: TArray<string>;
begin
  Result := '';
  if FElement = nil then
    Exit;
  Toks := FElement.ClassTokens;
  if (AIndex >= 0) and (AIndex <= High(Toks)) then
    Result := Toks[AIndex];
end;

function TGpDOMTokenList.Item(AIndex: Integer): string;
begin
  Result := GetItem(AIndex);
end;

function TGpDOMTokenList.GetValue: string;
begin
  if FElement = nil then
    Result := ''
  else
    Result := string.Join(' ', FElement.ClassTokens);
end;

procedure TGpDOMTokenList.SetValue(const AValue: string);
begin
  if FElement = nil then
    Exit;
  if AValue = '' then
    FElement.RemoveAttribute('class')
  else
    FElement.SetAttribute('class', AValue);
end;

function TGpDOMTokenList.Contains(const AToken: string): Boolean;
begin
  Result := (FElement <> nil) and FElement.HasClass(AToken);
end;

procedure TGpDOMTokenListWriteTokens(AElement: TGpElement; const ATokens: TArray<string>);
var
  Normalized, Current: TArray<string>;
  Joined: string;
begin
  if AElement = nil then
    Exit;
  Normalized := NormalizeTokens(ATokens);
  Current := NormalizeTokens(AElement.ClassTokens);
  if (System.Length(Normalized) = System.Length(Current)) then
  begin
    var Same := True;
    var I := 0;
    while I <= High(Normalized) do
    begin
      if Normalized[I] <> Current[I] then
      begin
        Same := False;
        Break;
      end;
      Inc(I);
    end;
    if Same then
      Exit; // no change -> no mutation
  end;
  if System.Length(Normalized) = 0 then
    AElement.RemoveAttribute('class')
  else
  begin
    Joined := string.Join(' ', Normalized);
    AElement.SetAttribute('class', Joined);
  end;
end;

procedure TGpDOMTokenList.Add(const ATokens: array of string);
var
  All: TArray<string>;
  T: string;
begin
  if FElement = nil then
    Exit;
  All := FElement.ClassTokens;
  for T in ATokens do
  begin
    SetLength(All, System.Length(All) + 1);
    All[High(All)] := T;
  end;
  TGpDOMTokenListWriteTokens(FElement, All);
end;

procedure TGpDOMTokenList.Remove(const ATokens: array of string);
var
  All, Out_: TArray<string>;
  T, C: string;
  Drop: Boolean;
begin
  if FElement = nil then
    Exit;
  All := FElement.ClassTokens;
  Out_ := nil;
  for C in All do
  begin
    Drop := False;
    for T in ATokens do
      if T = C then
      begin
        Drop := True;
        Break;
      end;
    if not Drop then
    begin
      SetLength(Out_, System.Length(Out_) + 1);
      Out_[High(Out_)] := C;
    end;
  end;
  TGpDOMTokenListWriteTokens(FElement, Out_);
end;

function TGpDOMTokenList.Toggle(const AToken: string): Boolean;
begin
  if Contains(AToken) then
  begin
    Remove([AToken]);
    Result := False;
  end
  else if IsValidToken(AToken) then
  begin
    Add([AToken]);
    Result := True;
  end
  else
    Result := False;
end;

function TGpDOMTokenList.Toggle(const AToken: string; AForce: Boolean): Boolean;
begin
  if AForce then
  begin
    if IsValidToken(AToken) then
      Add([AToken]);
    Result := IsValidToken(AToken);
  end
  else
  begin
    if Contains(AToken) then
      Remove([AToken]);
    Result := False;
  end;
end;

function TGpDOMTokenList.Replace(const AOldToken, ANewToken: string): Boolean;
var
  All: TArray<string>;
  I: Integer;
begin
  Result := False;
  if (FElement = nil) or not Contains(AOldToken) then
    Exit;
  if not IsValidToken(ANewToken) then
    Exit;
  All := FElement.ClassTokens;
  for I := 0 to High(All) do
    if All[I] = AOldToken then
    begin
      All[I] := ANewToken;
      Break;
    end;
  TGpDOMTokenListWriteTokens(FElement, All);
  Result := True;
end;

function TGpDOMTokenList.GetEnumerator: TGpStringEnumerator;
begin
  if FElement = nil then
    Result := TGpStringEnumerator.Create(nil)
  else
    Result := TGpStringEnumerator.Create(FElement.ClassTokens);
end;

function TGpDOMTokenList.ToString: string;
begin
  Result := GetValue;
end;

procedure TGpElement.AddClass(const AClassName: string);
begin
  if FClassListObj <> nil then
    FClassListObj.Add([AClassName]);
end;

procedure TGpElement.RemoveClass(const AClassName: string);
begin
  if FClassListObj <> nil then
    FClassListObj.Remove([AClassName]);
end;

function TGpElement.ToggleClass(const AClassName: string): Boolean;
begin
  if FClassListObj <> nil then
    Result := FClassListObj.Toggle(AClassName)
  else
    Result := False;
end;

function TGpElement.ReplaceClass(const AOld, ANew: string): Boolean;
begin
  if FClassListObj <> nil then
    Result := FClassListObj.Replace(AOld, ANew)
  else
    Result := False;
end;

// ---------- dataset (29.a) ----------

function DatasetNameToAttr(const AName: string): string;
var
  I: Integer;
  C: Char;
begin
  Result := 'data-';
  for I := 1 to System.Length(AName) do
  begin
    C := AName[I];
    if (C >= 'A') and (C <= 'Z') then
      Result := Result + '-' + LowerCase(C)
    else
      Result := Result + C;
  end;
end;

function AttrToDatasetName(const AAttr: string): string;
var
  Suffix: string;
  I: Integer;
begin
  Result := '';
  if System.Length(AAttr) <= 5 then
    Exit;
  if LowerCase(Copy(AAttr, 1, 5)) <> 'data-' then
    Exit;
  Suffix := Copy(AAttr, 6, MaxInt);
  I := 1;
  while I <= System.Length(Suffix) do
  begin
    if (Suffix[I] = '-') and (I < System.Length(Suffix)) and (Suffix[I + 1] >= 'a') and (Suffix[I + 1] <= 'z') then
    begin
      Result := Result + UpperCase(Suffix[I + 1]);
      Inc(I, 2);
    end
    else
    begin
      Result := Result + Suffix[I];
      Inc(I);
    end;
  end;
end;

constructor TGpDOMStringMap.Create(AElement: TGpElement);
begin
  inherited Create;
  FElement := AElement;
end;

function TGpDOMStringMap.GetValue(const AName: string): string;
var
  V: string;
begin
  Result := '';
  if (FElement = nil) or (AName = '') then
    Exit;
  if FElement.GetAttribute(DatasetNameToAttr(AName), V) then
    Result := V;
end;

procedure TGpDOMStringMap.SetValue(const AName, AValue: string);
begin
  if (FElement = nil) or (AName = '') then
    Exit;
  FElement.SetAttribute(DatasetNameToAttr(AName), AValue);
end;

procedure TGpDOMStringMap.Remove(const AName: string);
begin
  if (FElement = nil) or (AName = '') then
    Exit;
  FElement.RemoveAttribute(DatasetNameToAttr(AName));
end;

function TGpDOMStringMap.Contains(const AName: string): Boolean;
begin
  Result := (FElement <> nil) and (AName <> '') and FElement.HasAttribute(DatasetNameToAttr(AName));
end;

function TGpDOMStringMap.Names: TArray<string>;
var
  A: TGpAttr;
  N: string;
begin
  Result := nil;
  if FElement = nil then
    Exit;
  for A in FElement.Attributes do
  begin
    N := AttrToDatasetName(A.Name);
    if N <> '' then
    begin
      SetLength(Result, System.Length(Result) + 1);
      Result[High(Result)] := N;
    end;
  end;
end;

function TGpDOMStringMap.GetEnumerator: TGpStringEnumerator;
begin
  Result := TGpStringEnumerator.Create(Names);
end;

constructor TGpStringEnumerator.Create(const AItems: TArray<string>);
begin
  inherited Create;
  FItems := AItems;
  FIndex := -1;
end;

function TGpStringEnumerator.DoMoveNext: Boolean;
begin
  Inc(FIndex);
  Result := FIndex <= High(FItems);
end;

function TGpStringEnumerator.DoGetCurrent: string;
begin
  Result := FItems[FIndex];
end;

function TGpElement.Matches(const ASelector: string): Boolean;
begin
  Result := ElementMatches(Self, ASelector);
end;

function TGpElement.Closest(const ASelector: string): TGpElement;
var
  Sels: TGpCssSelectorList;
  N: TGpNode;
begin
  Result := nil;
  Sels := TGpCss.ParseSelectorList(ASelector);
  if System.Length(Sels) = 0 then
    Exit;
  N := Self;
  while N <> nil do
  begin
    if (N.Kind = gpNodeElement) and ElementMatchesList(TGpElement(N), Sels) then
      Exit(TGpElement(N));
    N := N.Parent;
  end;
end;

function TGpElement.QuerySelector(const ASelector: string): TGpElement;
begin
  Result := FirstDescendantMatch(Self, ASelector);
end;

function TGpElement.QuerySelectorAll(const ASelector: string): TGpElementList;
begin
  Result := DescendantMatches(Self, ASelector);
end;

function TGpElement.GetElementsByTagName(const ATagName: string): TGpHTMLCollection;
begin
  Result := TGpHTMLCollection.CreateByTagName(Self, ATagName);
end;

function TGpElement.GetElementsByClassName(const AClassName: string): TGpHTMLCollection;
begin
  Result := TGpHTMLCollection.CreateByClassName(Self, AClassName);
end;

function IsHTMLDocElement(N: TGpNode; const AName: string): Boolean;
begin
  Result := (N <> nil) and (N.Kind = gpNodeElement) and
    ((N.NamespaceURI = '') or (N.NamespaceURI = 'http://www.w3.org/1999/xhtml')) and
    SameText(N.Name, AName);
end;

function FirstChildElementNamed(const AParent: TGpNode; const AName: string): TGpElement;
begin
  Result := nil;
  if AParent = nil then
    Exit;
  for var C in AParent.ChildNodes do
    if IsHTMLDocElement(C, AName) then
      Exit(TGpElement(C));
end;

function FindFirstTitleElement(const ANode: TGpNode): TGpElement;
begin
  Result := nil;
  if ANode = nil then
    Exit;
  for var C in ANode.ChildNodes do
  begin
    if IsHTMLDocElement(C, 'title') then
      Exit(TGpElement(C));
    Result := FindFirstTitleElement(C);
    if Result <> nil then
      Exit;
  end;
end;

function FindBaseHrefElement(const ANode: TGpNode): TGpElement;
begin
  Result := nil;
  if ANode = nil then
    Exit;
  for var C in ANode.ChildNodes do
  begin
    if IsHTMLDocElement(C, 'base') and TGpElement(C).HasAttribute('href') then
      Exit(TGpElement(C));
    Result := FindBaseHrefElement(C);
    if Result <> nil then
      Exit;
  end;
end;

function StripCollapseWhitespace(const S: string): string;
var
  I: Integer;
  InWS: Boolean;
begin
  Result := '';
  InWS := True; // suppress leading whitespace
  for I := 1 to System.Length(S) do
    if S[I] in [#9, #10, #12, #13, ' '] then
    begin
      if not InWS then
        Result := Result + ' ';
      InWS := True;
    end
    else
    begin
      Result := Result + S[I];
      InWS := False;
    end;
  if (System.Length(Result) > 0) and (Result[System.Length(Result)] = ' ') then
    SetLength(Result, System.Length(Result) - 1);
end;

constructor TGpDocument.Create;
begin
  inherited Create(gpNodeDocument);
  FScriptingEnabled := False;
  FMode := gpDocNoQuirks;
  FReadyState := gpReadyComplete;
  FURL := 'about:blank';
  FWindow := nil;
  FPendingNavigationUrl := '';
end;

destructor TGpDocument.Destroy;
var
  I: Integer;
begin
  FreeAndNil(FWindow);
  FreeAndNil(FStyleSheetsList);
  for I := 0 to High(FCachedSheets) do
    FCachedSheets[I].Free;
  FCachedSheets := nil;
  FCachedSheetElements := nil;
  FCachedSheetSources := nil;
  inherited Destroy;
end;

function TGpDocument.GetWindowTarget: TGpEventTarget;
begin
  if FWindow = nil then
    FWindow := TGpWindowEventTarget.Create;
  Result := FWindow;
end;

procedure TGpDocument.FinishParsing;
begin
  // DocumentElement/Title/Head/Body are computed live (26.c); nothing to cache.
end;

function TGpDocument.GetDocumentElement: TGpElement;
begin
  Result := nil;
  for var C in ChildNodes do
    if C.Kind = gpNodeElement then
      Exit(TGpElement(C));
end;

function TGpDocument.GetHead: TGpElement;
var
  DocEl: TGpElement;
begin
  Result := nil;
  DocEl := GetDocumentElement;
  if DocEl <> nil then
    Result := FirstChildElementNamed(DocEl, 'head');
end;

function TGpDocument.GetBody: TGpElement;
var
  DocEl: TGpElement;
begin
  Result := nil;
  DocEl := GetDocumentElement;
  if DocEl = nil then
    Exit;
  for var C in DocEl.ChildNodes do
    if IsHTMLDocElement(C, 'body') or IsHTMLDocElement(C, 'frameset') then
      Exit(TGpElement(C));
end;

procedure TGpDocument.SetBody(const AValue: TGpElement);
var
  Current: TGpElement;
  DocEl: TGpElement;
begin
  // Staged: the spec throws unless the value is a body/frameset element.
  if AValue = nil then
    Exit;
  if not (IsHTMLDocElement(AValue, 'body') or IsHTMLDocElement(AValue, 'frameset')) then
    Exit;
  Current := GetBody;
  if AValue = Current then
    Exit;
  if Current <> nil then
  begin
    if Current.Parent <> nil then
      Current.Parent.ReplaceChild(AValue, Current);
    Exit;
  end;
  DocEl := GetDocumentElement;
  if DocEl <> nil then
    DocEl.AppendChild(AValue);
end;

function TGpDocument.GetTitle: string;
var
  TitleEl: TGpElement;
begin
  TitleEl := FindFirstTitleElement(Self);
  if TitleEl = nil then
    Exit('');
  Result := StripCollapseWhitespace(TitleEl.TextContent);
end;

procedure TGpDocument.SetTitle(const AValue: string);
var
  TitleEl, HeadEl: TGpElement;
begin
  TitleEl := FindFirstTitleElement(Self);
  if TitleEl = nil then
  begin
    HeadEl := GetHead;
    if HeadEl = nil then
      Exit; // nowhere to put the title: ignored (spec)
    TitleEl := TGpElement.CreateForTag('title', 'http://www.w3.org/1999/xhtml');
    TitleEl.FOwnerDocument := Self;
    HeadEl.AppendChild(TitleEl);
  end;
  TitleEl.TextContent := AValue;
end;

function TGpDocument.GetBaseURI: string;
var
  BaseEl: TGpElement;
  Base, Resolved: TGpUrl;
begin
  Result := FURL;
  BaseEl := FindBaseHrefElement(Self);
  if BaseEl = nil then
    Exit;
  if TGpUrl.TryParse(FURL, Base) and
     TGpUrl.TryResolve(Base, BaseEl.GetAttributeOrDefault('href', ''), Resolved) then
    Result := Resolved.Serialize;
end;

class function TGpDocument.Parse(const AHtml: string): TGpDocument;
begin
  Result := FromHtml(AHtml);
end;

class function TGpDocument.Parse(const AHtml: string; const AScriptingEnabled: Boolean): TGpDocument;
begin
  Result := TGpHtmlTreeBuilder.Build(AHtml, AScriptingEnabled);
end;

class function TGpDocument.FromHtml(const AHtml: string): TGpDocument;
begin
  Result := TGpHtmlTreeBuilder.Build(AHtml);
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

function TGpDocument.GetElementsByTagName(const ATagName: string): TGpHTMLCollection;
begin
  Result := TGpHTMLCollection.CreateByTagName(Self, ATagName);
end;

function TGpDocument.GetElementsByClassName(const AClassName: string): TGpHTMLCollection;
begin
  Result := TGpHTMLCollection.CreateByClassName(Self, AClassName);
end;

function TGpDocument.CreateElement(const ATagName: string): TGpElement;
begin
  Result := TGpElement.CreateForTag(ATagName, '');
  Result.FOwnerDocument := Self;
  if Result is TGpTemplateElement then
    TGpTemplateElement(Result).FContent.FOwnerDocument := Self;
end;

function TGpDocument.CreateElementNS(const ANamespaceURI, AQualifiedName: string): TGpElement;
begin
  Result := TGpElement.CreateForTag(AQualifiedName, ANamespaceURI);
  Result.FName := AQualifiedName; // single-arg factory path lower-cases; restore source case
  Result.FNamespaceURI := ANamespaceURI;
  SplitQualifiedName(AQualifiedName, Result.FPrefix, Result.FLocalName);
  Result.FOwnerDocument := Self;
  if Result is TGpTemplateElement then
    TGpTemplateElement(Result).FContent.FOwnerDocument := Self;
end;

function TGpDocument.CreateTextNode(const AData: string): TGpText;
begin
  Result := TGpText.Create(AData);
  Result.FOwnerDocument := Self;
end;

function TGpDocument.CreateComment(const AData: string): TGpComment;
begin
  Result := TGpComment.Create(AData);
  Result.FOwnerDocument := Self;
end;

function TGpDocument.CreateCDATASection(const AData: string): TGpCData;
begin
  Result := TGpCData.Create(AData);
  Result.FOwnerDocument := Self;
end;

function TGpDocument.CreateProcessingInstruction(const ATarget: string; const AData: string): TGpProcessingInstruction;
begin
  Result := TGpProcessingInstruction.Create(ATarget, AData);
  Result.FOwnerDocument := Self;
end;

function TGpDocument.CreateDocumentFragment: TGpDocumentFragment;
begin
  Result := TGpDocumentFragment.Create;
  Result.FOwnerDocument := Self;
end;

function TGpDocument.CreateRange: TGpRange;
begin
  Result := TGpRange.Create(Self);
end;

function TGpDocument.CreateNodeIterator(ARoot: TGpNode; AWhatToShow: Cardinal; AFilter: TGpNodeFilter): TGpNodeIterator;
begin
  Result := TGpNodeIterator.Create(ARoot, AWhatToShow, AFilter);
end;

function TGpDocument.CreateTreeWalker(ARoot: TGpNode; AWhatToShow: Cardinal; AFilter: TGpNodeFilter): TGpTreeWalker;
begin
  Result := TGpTreeWalker.Create(ARoot, AWhatToShow, AFilter);
end;

class function TGpDom.Parse(const AHtml: string): TGpDocument;
begin
  Result := TGpDocument.Parse(AHtml);
end;

class function TGpDom.Matches(const AElement: TGpElement; const ASelector: string): Boolean;
begin
  Result := ElementMatches(AElement, ASelector);
end;

// subtree including ARoot itself (ARoot is usually a document/fragment)
class function TGpDom.QuerySelector(const ARoot: TGpNode; const ASelector: string): TGpElement;
begin
  Result := FirstMatchList(ARoot, TGpCss.ParseSelectorList(ASelector));
end;

class function TGpDom.QuerySelectorAll(const ARoot: TGpNode; const ASelector: string): TGpElementList;
var
  Sels: TGpCssSelectorList;
  L: TList<TGpElement>;
begin
  Result := nil;
  Sels := TGpCss.ParseSelectorList(ASelector);
  if (ARoot = nil) or (System.Length(Sels) = 0) then
    Exit;
  L := TList<TGpElement>.Create;
  try
    CollectMatchesList(ARoot, Sels, L);
    Result := L.ToArray;
  finally
    L.Free;
  end;
end;

initialization

finalization
  // Free Clear-retained detached nodes still owned by pending records
  // (observers normally release these earlier via delivery/disconnect).
  while System.Length(GRetainedDetached) > 0 do
  begin
    var N := GRetainedDetached[0];
    UnretainDetachedNode(N);
    if N.Parent = nil then
      N.Free
    else
      ReleaseRetainedDetached; // attached again: tree owns it; drop from list
  end;
  GMutationObservers := nil;
  GInvalidationHooks := nil;
  GInvalidationHookIds := nil;
  FreeAndNil(GDefaultEventLoop);

end.

