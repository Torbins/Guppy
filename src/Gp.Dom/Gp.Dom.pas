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
  Gp.EventLoop, Gp.Geometry, Gp.Types; // TGpDOMRectList/TGpDOMRect (W6), TGpRectF

const
  GP_FILTER_ACCEPT = 1;
  GP_FILTER_REJECT = 2;
  GP_FILTER_SKIP = 3;

  // Node.nodeType values (W1).
  GP_ELEMENT_NODE = 1;
  GP_ATTRIBUTE_NODE = 2;
  GP_TEXT_NODE = 3;
  GP_CDATA_SECTION_NODE = 4;
  GP_PROCESSING_INSTRUCTION_NODE = 7;
  GP_COMMENT_NODE = 8;
  GP_DOCUMENT_NODE = 9;
  GP_DOCUMENT_TYPE_NODE = 10;
  GP_DOCUMENT_FRAGMENT_NODE = 11;

  // Event types of the IDL event handler attributes (W3), indexed like
  // the On* properties of TGpElement/TGpDocument/TGpShadowRoot.
  GpEventHandlerTypes: array[0..108] of string = (
    'abort',
    'blur',
    'error',
    'focus',
    'cancel',
    'auxclick',
    'beforeinput',
    'beforematch',
    'beforetoggle',
    'canplay',
    'canplaythrough',
    'change',
    'click',
    'close',
    'contentvisibilityautostatechange',
    'contextlost',
    'contextmenu',
    'command',
    'contextrestored',
    'copy',
    'cuechange',
    'cut',
    'dblclick',
    'drag',
    'dragend',
    'dragenter',
    'dragexit',
    'dragleave',
    'dragover',
    'dragstart',
    'drop',
    'durationchange',
    'emptied',
    'ended',
    'formdata',
    'input',
    'invalid',
    'keydown',
    'keypress',
    'keyup',
    'load',
    'loadeddata',
    'loadedmetadata',
    'loadstart',
    'mousedown',
    'mouseenter',
    'mouseleave',
    'mousemove',
    'mouseout',
    'mouseover',
    'mouseup',
    'wheel',
    'paste',
    'pause',
    'play',
    'playing',
    'progress',
    'ratechange',
    'reset',
    'resize',
    'scroll',
    'scrollend',
    'securitypolicyviolation',
    'seeked',
    'seeking',
    'select',
    'slotchange',
    'stalled',
    'submit',
    'suspend',
    'timeupdate',
    'volumechange',
    'waiting',
    'selectstart',
    'selectionchange',
    'toggle',
    'pointercancel',
    'pointerdown',
    'pointerup',
    'pointermove',
    'pointerout',
    'pointerover',
    'pointerenter',
    'pointerleave',
    'pointerrawupdate',
    'gotpointercapture',
    'lostpointercapture',
    'animationcancel',
    'animationend',
    'animationiteration',
    'animationstart',
    'transitioncancel',
    'transitionend',
    'transitionrun',
    'transitionstart',
    'webkitanimationend',
    'webkitanimationiteration',
    'webkitanimationstart',
    'webkittransitionend',
    'touchstart',
    'touchend',
    'touchmove',
    'touchcancel',
    'fullscreenchange',
    'fullscreenerror',
    'readystatechange',
    'pointerlockchange',
    'pointerlockerror',
    'visibilitychange'
  );

  GP_SHOW_ALL = Cardinal($FFFFFFFF);
  GP_SHOW_ELEMENT = Cardinal(1);
  GP_SHOW_ATTRIBUTE = Cardinal(2);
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
  TGpNodeKind = (gpNodeDocument, gpNodeElement, gpNodeText, gpNodeComment, gpNodeDocumentType, gpNodeCData, gpNodeDocumentFragment, gpNodeProcessingInstruction, gpNodeAttribute);

  TGpNode = class;

  TGpElement = class;

  TGpAttr = class;

  TGpStyleSheetList = class;

  TGpDOMImplementation = class;

  TGpDOMStringList = class;

  TGpDocument = class;

  TGpDocumentFragment = class;

  // Navigation seam (49): a browsing context installs a hook on every
  // document it owns; activation behavior (anchor/form/JS location) calls
  // GpRequestDocumentNavigation, which falls back to the document's
  // PendingNavigationUrl sink (28.e) when no hook is installed. Free
  // functions keep this off TGpDocument's WebIDL-visible surface.
  TGpNavigationKind = (gpNavKindNavigate, gpNavKindReplace, gpNavKindReload);

  TGpNavigationRequest = record
    Url: string;      // already resolved absolute by the caller
    Target: string;   // raw target attribute ('' = _self)
    Referrer: string;
    Kind: TGpNavigationKind;
    Method: string;   // form submission method, '' = GET (51)
    Body: string;     // urlencoded form body, '' unless POST (51)
  end;

  TGpNavigationHook = reference to procedure(const ARequest: TGpNavigationRequest);

  // Constraint-validation flags (51; defined early for TGpElement).
  TGpValidityStateFlags = record
    ValueMissing, TypeMismatch, PatternMismatch, TooLong, TooShort,
    RangeUnderflow, RangeOverflow, StepMismatch, BadInput, CustomError: Boolean;
  end;

  // Live ValidityState view over a control (51): every read recomputes
  // from the owner's ComputeValidityFlags, so it never goes stale.
  TGpValidityState = class
  private
    FOwner: TGpElement; // non-owning
    function GetFlag(AIndex: Integer): Boolean;
  public
    constructor Create(AOwner: TGpElement);
    function Flags: TGpValidityStateFlags;
    property ValueMissing: Boolean index 0 read GetFlag;
    property TypeMismatch: Boolean index 1 read GetFlag;
    property PatternMismatch: Boolean index 2 read GetFlag;
    property TooLong: Boolean index 3 read GetFlag;
    property TooShort: Boolean index 4 read GetFlag;
    property RangeUnderflow: Boolean index 5 read GetFlag;
    property RangeOverflow: Boolean index 6 read GetFlag;
    property StepMismatch: Boolean index 7 read GetFlag;
    property BadInput: Boolean index 8 read GetFlag;
    property CustomError: Boolean index 9 read GetFlag;
    property Valid: Boolean index 10 read GetFlag;
  end;

  // Viewport hooks (52): installed by TGpViewport; the DOM delegates
  // scrollIntoView/elementFromPoint(s) through them when present.
  TGpScrollIntoViewHook = reference to procedure(AElement: TGpElement; AAlignToTop: Boolean);
  TGpElementFromPointHook = reference to function(AX, AY: Double): TGpElement;
  TGpElementsFromPointHook = reference to function(AX, AY: Double): TArray<TGpElement>;
  // Geometry hooks (64.c): layout-backed geometry answered by the attached
  // TGpViewport (52); all rects are viewport CSS pixels. Installed on
  // AttachToDocument, cleared on DetachDocument (same lifetime as the hooks
  // above). ElementRects returns one border-box rect per layout box of the
  // element (empty when the element has no box); CaretHit reports the deepest
  // text node under a point (nil when none; the caret offset is staged at 0).
  TGpElementRectsHook = reference to function(AElement: TGpElement): TArray<TGpRectF>;
  TGpCaretHitHook = reference to function(AX, AY: Double; out AOffset: Integer): TGpNode;

  // Script execution seam (50): the load pipeline calls the document's
  // executor for parser-inserted scripts; the JS bindings install one
  // that runs the source in the document's realm. ABaseUrl is the
  // script's URL (external) or the document URL (inline).
  TGpScriptResult = record
    Ok: Boolean;
    ErrorMessage: string;
  end;

  TGpScriptExecutor = reference to function(ADocument: TGpDocument;
    const ASource, ABaseUrl: string): TGpScriptResult;

  // Clipboard sink (51): embedder/OS clipboard behind text get/set.
  // The default TGpMemoryClipboard keeps one in-memory string.
  IGpClipboardSink = interface(IInterface)
    ['{51C1B0A9-51C1-51C1-51C1-012345678951}']
    function GetText: string;
    procedure SetText(const AText: string);
  end;

  TGpMemoryClipboard = class(TInterfacedObject, IGpClipboardSink)
  private
    FText: string;
  public
    function GetText: string;
    procedure SetText(const AText: string);
  end;

  // Trusted keyboard input record for GpDispatchKeyEvent (51).
  TGpKeyInput = record
    Key: string;
    Code: string;
    CtrlKey: Boolean;
    AltKey: Boolean;
    ShiftKey: Boolean;
    MetaKey: Boolean;
    &Repeat: Boolean;
  end;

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

  TGpHTMLCollectionMode = (gpHTMLCollectChildren, gpHTMLCollectByTagName, gpHTMLCollectByClassName,
    gpHTMLCollectByPredicate);

  TGpElementPredicate = reference to function(AElement: TGpElement): Boolean;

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
    FPredicate: TGpElementPredicate;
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
    class function CreateByClassName(ARoot: TGpNode; const AClassName: string): TGpHTMLCollection;
    // Descendants of ARoot (tree order) for which APredicate holds (W1).
    constructor CreateByPredicate(ARoot: TGpNode; const APredicate: TGpElementPredicate);
    // First element whose id is AName, else first HTML element of a kind
    // that has a `name` attribute equal to AName; nil if none (W1).
    function NamedItem(const AName: string): TGpElement;
    function Item(Index: Integer): TGpElement; inline;
    function GetEnumerator: TGpElementListEnumerator;
    property Length: Integer read GetLength;
    property Items[Index: Integer]: TGpElement read GetItem; default;
  end;

  // HTMLAllCollection (W1): document.all — every element in tree order.
  // Document-owned. The legacy-caller form and the string item(nameOrIndex)
  // overload are staged (Item(index) + NamedItem cover both lookups).
  TGpHTMLAllCollection = class(TGpHTMLCollection)
  public
    constructor CreateAll(ARoot: TGpNode);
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
    AttributeNamespace: string;   // attributes: namespace URI ( = none) (W1)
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

  // Plain attribute data (parser input, snapshots; ADR-0007). `Name` is the
  // qualified name; `NamespaceURI=''` means no namespace. `Value=''` +
  // `HasValue=True` differs from a valueless attr (`HasValue=False`).
  TGpAttrInit = record
    Name: string;
    Value: string;
    HasValue: Boolean;
    NamespaceURI: string;
    Prefix: string;
    LocalName: string;
  end;

  // NamedNodeMap (W1): live view over an element's attributes. Caller-owned;
  // must not outlive its element. Qualified-name lookups use the element's
  // rule (ASCII case-insensitive for HTML elements in the HTML namespace).
  // Returned TGpAttr objects stay owned per TGpAttr's ownership rule.
  TGpNamedNodeMap = class
  private
    FElement: TGpElement; // non-owning
    function GetLength: Integer;
    function GetItems: TArray<TGpAttr>;
  public
    constructor Create(AElement: TGpElement);
    function Item(Index: Integer): TGpAttr; // nil out of range
    function GetNamedItem(const AQualifiedName: string): TGpAttr; overload; // nil if absent
    function GetNamedItem(const AName: string; out AValue: TGpAttr): Boolean; overload;
    function GetNamedItemNS(const ANamespaceURI, ALocalName: string): TGpAttr;
    function SetNamedItem(AAttr: TGpAttr): TGpAttr;   // = Element.SetAttributeNode
    function SetNamedItemNS(AAttr: TGpAttr): TGpAttr; // = Element.SetAttributeNodeNS
    function RemoveNamedItem(const AQualifiedName: string): TGpAttr; // nil = NotFoundError (staged)
    function RemoveNamedItemNS(const ANamespaceURI, ALocalName: string): TGpAttr;
    function Contains(const AName: string): Boolean;
    property Length: Integer read GetLength;
    property Items: TArray<TGpAttr> read GetItems;
  end;

  TGpNode = class(TGpEventTarget)
  private
    FKind: TGpNodeKind;
    FName: string;
    FData: string;
    FOwnerDocument: TGpDocument;
    FChildrenCollection: TGpHTMLCollection;
    FChildNodes: TGpChildNodes;
    FManualSlot: TGpElement;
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
    constructor Create(const AKind: TGpNodeKind; const AName: string = ''; const AData: string = ''); reintroduce;
    destructor Destroy; override;
    function AppendChild(ANode: TGpNode): TGpNode;
    function RemoveChild(ANode: TGpNode): TGpNode;
    // Removes ANode (a child) and disposes of it like Clear: freed now unless a
    // mutation observer queued the record, then retained until delivered.
    procedure DiscardChild(ANode: TGpNode);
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
    function ClosedEventRoots: TArray<TObject>; override;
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
    // ---- Node interface (W1). Empty string stands for WebIDL null in
    // NodeValue/LookupPrefix/LookupNamespaceURI. ----
    function GetNodeType: Integer;
    function GetNodeName: string;
    function GetNodeBaseURI: string;
    function GetIsConnected: Boolean;
    function GetNodeValue: string;
    procedure SetNodeValue(const AValue: string);
    function GetAccessibleNode: TObject;
    property NodeType: Integer read GetNodeType; // GP_*_NODE
    property NodeName: string read GetNodeName;
    property BaseURI: string read GetNodeBaseURI;
    property IsConnected: Boolean read GetIsConnected;
    property ParentNode: TGpNode read GetParentNode;
    property NodeValue: string read GetNodeValue write SetNodeValue;
    property AccessibleNode: TObject read GetAccessibleNode; // AOM is deferred: nil
    function GetRootNode(AComposed: Boolean = False): TGpNode;
    function HasChildNodes: Boolean;
    function CloneNode(ADeep: Boolean = False): TGpNode; // = Clone; caller-owned
    function LookupPrefix(const ANamespaceURI: string): string;
    function LookupNamespaceURI(const APrefix: string): string;
    function IsDefaultNamespace(const ANamespaceURI: string): Boolean;
    // ---- ParentNode mixin (W1) ----
    function GetFirstElementChild: TGpElement;
    function GetLastElementChild: TGpElement;
    function GetChildElementCount: Integer;
    property FirstElementChild: TGpElement read GetFirstElementChild;
    property LastElementChild: TGpElement read GetLastElementChild;
    property ChildElementCount: Integer read GetChildElementCount;
    // Removes all children (freed like Clear) and appends ANodes.
    procedure ReplaceChildren(const ANodes: TArray<TGpNode>);
    // State-preserving move is staged as InsertBefore (no state to keep yet).
    function MoveBefore(ANode, AChild: TGpNode): TGpNode;
    // ---- ChildNode / NonDocumentTypeChildNode mixins (W1) ----
    procedure Before(const ANodes: TArray<TGpNode>);
    procedure After(const ANodes: TArray<TGpNode>);
    function GetPreviousElementSibling: TGpElement;
    function GetNextElementSibling: TGpElement;
    property PreviousElementSibling: TGpElement read GetPreviousElementSibling;
    property NextElementSibling: TGpElement read GetNextElementSibling;
    // ---- GeometryUtils (W2; Text/Element/Document): layout geometry is
    // W6/52 - no quads yet (empty / nil). ----
    function GetBoxQuads: TArray<TObject>;
    function ConvertQuadFromNode(AQuad: TObject; AFrom: TGpNode): TObject;
    function ConvertRectFromNode(ARect: TObject; AFrom: TGpNode): TObject;
    function ConvertPointFromNode(APoint: TObject; AFrom: TGpNode): TObject;
    // ---- IDL event handler attributes (W3): index into GpEventHandlerTypes;
    // virtual so body/frameset can forward Window-reflecting handlers. ----
    function GetHandlerAt(AIndex: Integer): TGpEventHandler; virtual;
    procedure SetHandlerAt(AIndex: Integer; const AValue: TGpEventHandler); virtual;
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
    FDetached: Boolean; // Detach deactivates the iterator (W2)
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

  // AbstractRange (W1): boundary points + collapsed. TGpRange is the live
  // range; TGpStaticRange a fixed one (no mutation tracking).
  TGpAbstractRange = class
  protected
    FStart: TGpRangePoint;
    FEnd: TGpRangePoint;
    function GetCollapsed: Boolean;
    function GetStartContainer: TGpNode; inline;
    function GetStartOffset: Integer; inline;
    function GetEndContainer: TGpNode; inline;
    function GetEndOffset: Integer; inline;
  public
    property StartContainer: TGpNode read GetStartContainer;
    property StartOffset: Integer read GetStartOffset;
    property EndContainer: TGpNode read GetEndContainer;
    property EndOffset: Integer read GetEndOffset;
    property Collapsed: Boolean read GetCollapsed;
  end;

  // StaticRange (W1): boundary points as given (non-owning node refs); no
  // validation against the tree, as in the spec's constructor.
  TGpStaticRange = class(TGpAbstractRange)
  public
    constructor Create(AStartContainer: TGpNode; AStartOffset: Integer;
      AEndContainer: TGpNode; AEndOffset: Integer);
  end;

  TGpRange = class(TGpAbstractRange)
  private
    FOwnerDocument: TGpDocument; // non-owning
    function GetCommonAncestorContainer: TGpNode;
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
    // Layout geometry is W6/52: nil until DOMRect exists.
    function GetClientRects: TGpDOMRectList;
    function GetBoundingClientRect: TGpDOMRect;
    property CommonAncestorContainer: TGpNode read GetCommonAncestorContainer;
    property OwnerDocument: TGpDocument read FOwnerDocument;
  end;

  // Selection (39.e staged; full WebIDL Selection is W13): the document's
  // range list. AddRange takes ownership of the range (the selection
  // frees it); GetRangeAt returns the owned range (do not free).
  TGpSelection = class
  private
    FDocument: TGpDocument; // non-owning
    FRanges: TArray<TGpRange>;
    function GetAnchorNode: TGpNode;
    function GetAnchorOffset: Integer;
    function GetFocusNode: TGpNode;
    function GetFocusOffset: Integer;
    function GetIsCollapsed: Boolean;
    function GetRangeCount: Integer;
    function NewRange: TGpRange;
  public
    constructor Create(ADocument: TGpDocument);
    destructor Destroy; override;
    procedure AddRange(ARange: TGpRange);
    function GetRangeAt(AIndex: Integer): TGpRange;
    procedure RemoveAllRanges;
    procedure RemoveRange(ARange: TGpRange);
    procedure Collapse(ANode: TGpNode; AOffset: Integer);
    procedure CollapseToStart;
    procedure CollapseToEnd;
    procedure SetBaseAndExtent(AAnchorNode: TGpNode; AAnchorOffset: Integer;
      AFocusNode: TGpNode; AFocusOffset: Integer);
    procedure SelectAll;
    procedure DeleteFromDocument;
    function ContainsNode(ANode: TGpNode; APartial: Boolean = False): Boolean;
    function ToString: string; reintroduce;
    property AnchorNode: TGpNode read GetAnchorNode;
    property AnchorOffset: Integer read GetAnchorOffset;
    property FocusNode: TGpNode read GetFocusNode;
    property FocusOffset: Integer read GetFocusOffset;
    property IsCollapsed: Boolean read GetIsCollapsed;
    property RangeCount: Integer read GetRangeCount;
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
    // NonElementParentNode + ParentNode query members (W1).
    function GetElementById(const AId: string): TGpElement;
    function QuerySelector(const ASelector: string): TGpElement;
    function QuerySelectorAll(const ASelector: string): TGpElementList;
  end;

  TGpShadowRootMode = (gpShadowOpen, gpShadowClosed);

  TGpSlotAssignmentMode = (gpSlotAssignmentAutomatic, gpSlotAssignmentManual);

  EGpShadowNotSupported = class(Exception);
  TGpTemplateElement = class;

  TGpShadowRoot = class(TGpDocumentFragment)
  private
    FMode: TGpShadowRootMode;
    FSlotAssignment: TGpSlotAssignmentMode;
    FDelegatesFocus: Boolean;
    FClonable: Boolean;
    FSerializable: Boolean;
    FDeclarative: Boolean;
    FReferenceTarget: string;
    function GetHost: TGpElement;
    procedure SetSlotAssignment(const AValue: TGpSlotAssignmentMode);
    function GetNil: TObject;
    function GetShadowActiveElement: TGpElement; // 51: focus
    function GetShadowPointerLockElement: TGpElement; // W7
    function GetShadowFullscreenElement: TGpElement; // W7
    function GetShadowPictureInPictureElement: TGpElement; // W16
    function GetNilStyleSheets: TGpStyleSheetList;
  public
    constructor Create;
    property DelegatesFocus: Boolean read FDelegatesFocus write FDelegatesFocus;
    property Clonable: Boolean read FClonable write FClonable;
    property Serializable: Boolean read FSerializable write FSerializable;
    property ReferenceTarget: string read FReferenceTarget write FReferenceTarget;
    property OnSlotChange: TGpEventHandler index 66 read GetHandlerAt write SetHandlerAt; // W3
    // DocumentOrShadowRoot (W1): focus/fullscreen/pointer lock/PiP/custom
    // elements/adopted sheets are staged (nil/empty); sheets of a shadow
    // tree are not collected yet.
    property ActiveElement: TGpElement read GetShadowActiveElement;
    property StyleSheets: TGpStyleSheetList read GetNilStyleSheets;
    property PointerLockElement: TGpElement read GetShadowPointerLockElement;
    property FullscreenElement: TGpElement read GetShadowFullscreenElement;
    property PictureInPictureElement: TGpElement read GetShadowPictureInPictureElement;
    property CustomElementRegistry: TObject read GetNil;
    function GetAdoptedStyleSheets: TArray<TObject>;
    property AdoptedStyleSheets: TArray<TObject> read GetAdoptedStyleSheets; // constructable sheets staged: empty
    function ElementFromPoint(AX, AY: Double): TGpElement;
    function ElementsFromPoint(AX, AY: Double): TGpElementList;
    function GetAnimations: TArray<TObject>;
    // W2: ASanitizer is a TGpSanitizer (Gp.Dom.Markup) or nil for the default
    // one. SetHTML parses into an inert container, sanitizes in safe mode,
    // then replaces the children; SetHTMLUnsafe sanitizes (unsafe mode) only
    // when a sanitizer is given.
    procedure SetHTML(const AHtml: string; ASanitizer: TObject = nil);
    procedure SetHTMLUnsafe(const AHtml: string; ASanitizer: TObject = nil);
    function GetHTML(ASerializableShadowRoots: Boolean = False;
      const AShadowRoots: TArray<TGpShadowRoot> = nil): string;
    property Host: TGpElement read GetHost;
    property Mode: TGpShadowRootMode read FMode;
    property SlotAssignment: TGpSlotAssignmentMode read FSlotAssignment write SetSlotAssignment;
  end;

  // CharacterData (W1): offsets/counts are UTF-16 code units. An offset past
  // the end is IndexSizeError in the spec: staged as a no-op / empty result.
  // Every change goes through Data (characterData mutation record). Live
  // ranges are not adjusted (staged).
  TGpCharacterData = class(TGpNode)
  private
    function GetLength: Integer;
  public
    function SubstringData(AOffset, ACount: Integer): string;
    procedure AppendData(const AData: string);
    procedure InsertData(AOffset: Integer; const AData: string);
    procedure DeleteData(AOffset, ACount: Integer);
    procedure ReplaceData(AOffset, ACount: Integer; const AData: string);
    property Length: Integer read GetLength;
  end;

  TGpText = class(TGpCharacterData)
  private
    function GetWholeText: string;
  public
    constructor Create(const AData: string);
    // Splits at AOffset; the new node holds the tail and is inserted after
    // this one (tree-owned), or is caller-owned when this node has no parent.
    // nil when AOffset is past the end (IndexSizeError, staged).
    function SplitText(AOffset: Integer): TGpText;
    property WholeText: string read GetWholeText;
  end;

  TGpComment = class(TGpCharacterData)
  public
    constructor Create(const AData: string);
  end;

  // CDATASection derives from Text in the spec; kept directly under
  // CharacterData here so `is TGpText` checks keep their meaning (W1).
  TGpCData = class(TGpCharacterData)
  public
    constructor Create(const AData: string);
  end;

  TGpProcessingInstruction = class(TGpCharacterData)
  private
    function GetTarget: string;
  public
    // LinkStyle (W2): xml-stylesheet processing instructions are not
    // applied: always nil.
    function GetSheet: TObject;
    property Sheet: TObject read GetSheet;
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
    FAttrName: string; // backing attribute (`class`, `part`, ...)
    function GetLength: Integer;
    function GetItem(AIndex: Integer): string;
    function GetValue: string;
    procedure SetValue(const AValue: string);
  public
    constructor Create(AElement: TGpElement; const AAttrName: string = 'class');
    function Supports(const AToken: string): Boolean;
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

  // DOM Attr node (ADR-0007, supersedes ADR-0005). Qualified name in `Name`,
  // value in the node data slot (read via `Value`, not `Data`). Ownership:
  // an attached Attr is owned by its OwnerElement. A removed Attr that was
  // ever handed out by a public API (Attributes, AttributesNamedMap,
  // GetAttributeNode*, Set/RemoveAttributeNode*, Document.CreateAttribute*
  // once attached) is kept detached in that element's retained list until
  // the element is destroyed or the Attr is attached elsewhere; an Attr
  // never handed out is freed on removal. A new Attr from TGpAttr.Create or
  // CreateAttribute is caller-owned until attached. Setting `Value` on an
  // attached Attr goes through the element (attribute mutation record).
  TGpAttr = class(TGpNode)
  private
    FOwnerElement: TGpElement; // non-owning back reference while attached
    FKeeper: TGpElement;       // element whose retained list owns this detached Attr
    FHasValue: Boolean;
    FExposed: Boolean;
    function GetValue: string;
    procedure SetValue(const AValue: string);
    function GetSpecified: Boolean;
  public
    constructor Create(const AQualifiedName: string; const AValue: string = ''); reintroduce; overload;
    constructor CreateNS(const ANamespaceURI, AQualifiedName: string; const AValue: string = '');
    constructor CreateFromInit(const AInit: TGpAttrInit);
    destructor Destroy; override;
    function ToInit: TGpAttrInit;
    property Value: string read GetValue write SetValue;
    property HasValue: Boolean read FHasValue;
    property OwnerElement: TGpElement read FOwnerElement;
    property Specified: Boolean read GetSpecified;
  end;

  TGpElement = class(TGpNode)
  private
    FStyleDecl: TGpCSSStyleDeclaration;
    FSheetText, FSheetUrl: string;
    FHasSheetText: Boolean;
    FRetainedAttrs: TArray<TGpAttr>; // detached, exposed Attrs owned by this element (ADR-0007)
    FClassListObj: TGpDOMTokenList; // owned; bound to this element (29.b)
    FDatasetObj: TGpDOMStringMap;   // owned; bound to this element (29.a)
    FPartList: TGpDOMTokenList; // owned, lazily created (W1)
    FShadowRoot: TGpShadowRoot;
    FExplicitNullNamespace: Boolean; // CreateElement's legacy unqualified HTML uses '' too
    FAssignedNodes: TGpNodeList;       // slot elements: last computed assignment (slotchange change detection)
    FManualAssignedNodes: TGpNodeList; // slot elements: manual assignment (assign())
    FEditContext: TObject;
    FComputedStyleMap: TObject; // owned TGpStylePropertyMap (Gp.CssTypedOM), lazy (W5)
    FAttributeStyleMap: TObject; // owned TGpStylePropertyMap (Gp.CssTypedOM), lazy (W5)
    // Element state for selector matching (31.a). Set by the UA/input
    // layer (hit testing, focus management) or directly by embedders;
    // every change bumps the mutation serial and dirties ancestors, so
    // selector/computed-style caches refresh (no MutationRecord: state
    // changes are not DOM mutations).
    FCustomValidityMessage: string; // setCustomValidity storage (51)
    FValidityObj: TGpValidityState; // owned, lazy (51)
    FScrollLeft, FScrollTop: Double; // scroll offsets (52)
    FClientWidth, FClientHeight: Double; // layout-synced metrics (52)
    FScrollWidthM, FScrollHeightM: Double; // layout-synced metrics (52)
    FScrollLeftMax, FScrollTopMax: Double;
    FHovered: Boolean;
    FActive: Boolean;
    FFocused: Boolean;
    FFocusVisible: Boolean;
    FVisited: Boolean; // link visited state (:link/:visited, 31.a)
    function FindAttrIndex(const AQualifiedName: string): Integer;
    function FindAttrIndexNS(const ANamespaceURI, ALocalName: string): Integer;
    function NewOwnedAttr(const AInit: TGpAttrInit): TGpAttr;
    procedure ReleaseDetachedAttr(AAttr: TGpAttr);
    procedure DeleteAttrAt(AIndex: Integer);
    procedure ChangeAttrValue(AAttr: TGpAttr; const AValue: string);
    procedure AdoptAttrNode(AAttr: TGpAttr);
    procedure UnretainAttr(AAttr: TGpAttr);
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
    procedure SetHovered(const AValue: Boolean);
    procedure SetActive(const AValue: Boolean);
    procedure SetFocused(const AValue: Boolean);
    procedure SetFocusVisible(const AValue: Boolean);
    procedure SetVisited(const AValue: Boolean);
  protected
    // State-change invalidation for subclass state that selectors read
    // (input checked/value, option selected, ...): bumps the mutation
    // serial and dirties this element + ancestors, like the state
    // property setters. No MutationRecord is emitted.
    procedure NotifyStateChanged;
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
      attribute list with new element-owned Attrs; no mutation records. }
    procedure AssignAttributes(const AAttrs: TArray<TGpAttrInit>);
    // Parser path: appends attrs whose qualified name is absent (no records).
    procedure AppendMissingAttributes(const AAttrs: TArray<TGpAttrInit>);
    // Plain-data snapshot of the attribute list (does not expose Attr objects).
    function AttributeInits: TArray<TGpAttrInit>;
    // Attr node API (ADR-0007). nil results stand for DOM exceptions
    // (InUseAttributeError, NotFoundError) - no exceptions cross the API.
    function GetAttributeNode(const AQualifiedName: string): TGpAttr;
    function GetAttributeNodeNS(const ANamespaceURI, ALocalName: string): TGpAttr;
    function SetAttributeNode(AAttr: TGpAttr): TGpAttr;   // returns replaced Attr or nil
    function SetAttributeNodeNS(AAttr: TGpAttr): TGpAttr;
    function RemoveAttributeNode(AAttr: TGpAttr): TGpAttr; // nil if not an attribute of this element
    function GetAttributeNames: TArray<string>;
    function HasAttributes: Boolean;
    function ToggleAttribute(const AQualifiedName: string): Boolean; overload;
    function ToggleAttribute(const AQualifiedName: string; AForce: Boolean): Boolean; overload;
    // ---- Element (W1). Layout geometry, scrolling, fullscreen, pointer
    // capture/lock are staged (0/nil/no-op) until layout (37), hit testing
    // and scrolling (52), input (51); DOMRect is W6; typed OM W5; custom
    // element registries and the sanitizer W2. ----
    function GetPart: TGpDOMTokenList;
    property Part: TGpDOMTokenList read GetPart; // element-owned, over `part`
    function GetSlot: string;
    procedure SetSlot(const AValue: string);
    property Slot: string read GetSlot write SetSlot;
    procedure SetIgnoredDouble(const AValue: Double);
    function GetZeroInt: Integer;
    function GetOneDouble: Double;
    function GetNilObject: TObject;
    // Scroll offsets + layout-synced metrics (52). Sizes are 0 until a
    // TGpViewport layout syncs them; setters clamp at 0 (max clamping is
    // the viewport's job at scroll time).
    function GetScrollTop: Double;
    procedure SetScrollTop(const AValue: Double);
    function GetScrollLeft: Double;
    procedure SetScrollLeft(const AValue: Double);
    function GetScrollWidth: Integer;
    function GetScrollHeight: Integer;
    function GetClientWidth: Integer;
    function GetClientHeight: Integer;
    procedure EnsureLayoutMetrics;
    function GetScrollTopMax: Double;
    function GetScrollLeftMax: Double;
    property ScrollTop: Double read GetScrollTop write SetScrollTop;
    property ScrollLeft: Double read GetScrollLeft write SetScrollLeft;
    property ScrollWidth: Integer read GetScrollWidth;
    property ScrollHeight: Integer read GetScrollHeight;
    property ClientTop: Integer read GetZeroInt;
    property ClientLeft: Integer read GetZeroInt;
    property ClientWidth: Integer read GetClientWidth;
    property ClientHeight: Integer read GetClientHeight;
    property ScrollTopMax: Double read GetScrollTopMax;
    property ScrollLeftMax: Double read GetScrollLeftMax;
    property CurrentCSSZoom: Double read GetOneDouble;
    property CustomElementRegistry: TObject read GetNilObject;
    function WebkitMatchesSelector(const ASelector: string): Boolean; // = Matches
    function GetElementsByTagNameNS(const ANamespaceURI, ALocalName: string): TGpHTMLCollection; // caller-owned
    // beforebegin/afterbegin/beforeend/afterend; nil/no-op for an invalid
    // position or a missing parent (SyntaxError staged).
    function InsertAdjacentElement(const AWhere: string; AElement: TGpElement): TGpElement;
    procedure InsertAdjacentText(const AWhere, AData: string);
    procedure SetPointerCapture(APointerId: Integer);
    procedure ReleasePointerCapture(APointerId: Integer);
    function HasPointerCapture(APointerId: Integer): Boolean;
    procedure SetCapture(ARetargetToElement: Boolean = False);
    procedure ReleaseCapture;
    function GetClientRects: TGpDOMRectList;
    function GetBoundingClientRect: TGpDOMRect;
    // Staged: connected and no `hidden` attribute on self or an ancestor
    // (computed `display`/`visibility` not consulted yet).
    function CheckVisibility: Boolean;
    procedure ScrollIntoView(AAlignToTop: Boolean = True);
    procedure Scroll(AX, AY: Double);
    procedure ScrollTo(AX, AY: Double);
    procedure ScrollBy(AX, AY: Double);
    procedure RequestFullscreen;
    procedure RequestPointerLock;
    // See TGpShadowRoot.SetHTML (W2).
    procedure SetHTML(const AHtml: string; ASanitizer: TObject = nil);
    procedure SetHTMLUnsafe(const AHtml: string; ASanitizer: TObject = nil);
    function GetHTML(ASerializableShadowRoots: Boolean = False;
      const AShadowRoots: TArray<TGpShadowRoot> = nil): string;
    function ComputedStyleMap: TObject;
    function GetAttributeStyleMap: TObject;
    property AttributeStyleMap: TObject read GetAttributeStyleMap;
    // ---- HTMLElement members staged onto TGpElement (W1) ----
    function GetAutofocus: Boolean;
    procedure SetAutofocus(const AValue: Boolean);
    property Autofocus: Boolean read GetAutofocus write SetAutofocus;
    // `tabindex` reflection; default 0 for a/area with href, button,
    // input, select, textarea, iframe, frame, object, summary; else -1.
    function GetTabIndex: Integer;
    procedure SetTabIndex(const AValue: Integer);
    property TabIndex: Integer read GetTabIndex write SetTabIndex;
    // Minimal focus state (31.a): sets Focused, clears the previously
    // focused element in the same tree, and feeds Document.ActiveElement.
    // Full focus navigation/events/ring heuristics are step 51.
    procedure Focus;
    procedure Blur;
    // GlobalEventHandlers + TouchEventHandlers + fullscreen handlers (W3).
    property OnAbort: TGpEventHandler index 0 read GetHandlerAt write SetHandlerAt;
    property OnBlur: TGpEventHandler index 1 read GetHandlerAt write SetHandlerAt;
    property OnError: TGpEventHandler index 2 read GetHandlerAt write SetHandlerAt;
    property OnFocus: TGpEventHandler index 3 read GetHandlerAt write SetHandlerAt;
    property OnCancel: TGpEventHandler index 4 read GetHandlerAt write SetHandlerAt;
    property OnAuxclick: TGpEventHandler index 5 read GetHandlerAt write SetHandlerAt;
    property OnBeforeinput: TGpEventHandler index 6 read GetHandlerAt write SetHandlerAt;
    property OnBeforematch: TGpEventHandler index 7 read GetHandlerAt write SetHandlerAt;
    property OnBeforetoggle: TGpEventHandler index 8 read GetHandlerAt write SetHandlerAt;
    property OnCanplay: TGpEventHandler index 9 read GetHandlerAt write SetHandlerAt;
    property OnCanplaythrough: TGpEventHandler index 10 read GetHandlerAt write SetHandlerAt;
    property OnChange: TGpEventHandler index 11 read GetHandlerAt write SetHandlerAt;
    property OnClick: TGpEventHandler index 12 read GetHandlerAt write SetHandlerAt;
    property OnClose: TGpEventHandler index 13 read GetHandlerAt write SetHandlerAt;
    property OnContentvisibilityautostatechange: TGpEventHandler index 14 read GetHandlerAt write SetHandlerAt;
    property OnContextlost: TGpEventHandler index 15 read GetHandlerAt write SetHandlerAt;
    property OnContextmenu: TGpEventHandler index 16 read GetHandlerAt write SetHandlerAt;
    property OnCommand: TGpEventHandler index 17 read GetHandlerAt write SetHandlerAt;
    property OnContextrestored: TGpEventHandler index 18 read GetHandlerAt write SetHandlerAt;
    property OnCopy: TGpEventHandler index 19 read GetHandlerAt write SetHandlerAt;
    property OnCuechange: TGpEventHandler index 20 read GetHandlerAt write SetHandlerAt;
    property OnCut: TGpEventHandler index 21 read GetHandlerAt write SetHandlerAt;
    property OnDblclick: TGpEventHandler index 22 read GetHandlerAt write SetHandlerAt;
    property OnDrag: TGpEventHandler index 23 read GetHandlerAt write SetHandlerAt;
    property OnDragend: TGpEventHandler index 24 read GetHandlerAt write SetHandlerAt;
    property OnDragenter: TGpEventHandler index 25 read GetHandlerAt write SetHandlerAt;
    property OnDragexit: TGpEventHandler index 26 read GetHandlerAt write SetHandlerAt;
    property OnDragleave: TGpEventHandler index 27 read GetHandlerAt write SetHandlerAt;
    property OnDragover: TGpEventHandler index 28 read GetHandlerAt write SetHandlerAt;
    property OnDragstart: TGpEventHandler index 29 read GetHandlerAt write SetHandlerAt;
    property OnDrop: TGpEventHandler index 30 read GetHandlerAt write SetHandlerAt;
    property OnDurationchange: TGpEventHandler index 31 read GetHandlerAt write SetHandlerAt;
    property OnEmptied: TGpEventHandler index 32 read GetHandlerAt write SetHandlerAt;
    property OnEnded: TGpEventHandler index 33 read GetHandlerAt write SetHandlerAt;
    property OnFormdata: TGpEventHandler index 34 read GetHandlerAt write SetHandlerAt;
    property OnInput: TGpEventHandler index 35 read GetHandlerAt write SetHandlerAt;
    property OnInvalid: TGpEventHandler index 36 read GetHandlerAt write SetHandlerAt;
    property OnKeydown: TGpEventHandler index 37 read GetHandlerAt write SetHandlerAt;
    property OnKeypress: TGpEventHandler index 38 read GetHandlerAt write SetHandlerAt;
    property OnKeyup: TGpEventHandler index 39 read GetHandlerAt write SetHandlerAt;
    property OnLoad: TGpEventHandler index 40 read GetHandlerAt write SetHandlerAt;
    property OnLoadeddata: TGpEventHandler index 41 read GetHandlerAt write SetHandlerAt;
    property OnLoadedmetadata: TGpEventHandler index 42 read GetHandlerAt write SetHandlerAt;
    property OnLoadstart: TGpEventHandler index 43 read GetHandlerAt write SetHandlerAt;
    property OnMousedown: TGpEventHandler index 44 read GetHandlerAt write SetHandlerAt;
    property OnMouseenter: TGpEventHandler index 45 read GetHandlerAt write SetHandlerAt;
    property OnMouseleave: TGpEventHandler index 46 read GetHandlerAt write SetHandlerAt;
    property OnMousemove: TGpEventHandler index 47 read GetHandlerAt write SetHandlerAt;
    property OnMouseout: TGpEventHandler index 48 read GetHandlerAt write SetHandlerAt;
    property OnMouseover: TGpEventHandler index 49 read GetHandlerAt write SetHandlerAt;
    property OnMouseup: TGpEventHandler index 50 read GetHandlerAt write SetHandlerAt;
    property OnWheel: TGpEventHandler index 51 read GetHandlerAt write SetHandlerAt;
    property OnPaste: TGpEventHandler index 52 read GetHandlerAt write SetHandlerAt;
    property OnPause: TGpEventHandler index 53 read GetHandlerAt write SetHandlerAt;
    property OnPlay: TGpEventHandler index 54 read GetHandlerAt write SetHandlerAt;
    property OnPlaying: TGpEventHandler index 55 read GetHandlerAt write SetHandlerAt;
    property OnProgress: TGpEventHandler index 56 read GetHandlerAt write SetHandlerAt;
    property OnRatechange: TGpEventHandler index 57 read GetHandlerAt write SetHandlerAt;
    property OnReset: TGpEventHandler index 58 read GetHandlerAt write SetHandlerAt;
    property OnResize: TGpEventHandler index 59 read GetHandlerAt write SetHandlerAt;
    property OnScroll: TGpEventHandler index 60 read GetHandlerAt write SetHandlerAt;
    property OnScrollend: TGpEventHandler index 61 read GetHandlerAt write SetHandlerAt;
    property OnSecuritypolicyviolation: TGpEventHandler index 62 read GetHandlerAt write SetHandlerAt;
    property OnSeeked: TGpEventHandler index 63 read GetHandlerAt write SetHandlerAt;
    property OnSeeking: TGpEventHandler index 64 read GetHandlerAt write SetHandlerAt;
    property OnSelect: TGpEventHandler index 65 read GetHandlerAt write SetHandlerAt;
    property OnSlotchange: TGpEventHandler index 66 read GetHandlerAt write SetHandlerAt;
    property OnStalled: TGpEventHandler index 67 read GetHandlerAt write SetHandlerAt;
    property OnSubmit: TGpEventHandler index 68 read GetHandlerAt write SetHandlerAt;
    property OnSuspend: TGpEventHandler index 69 read GetHandlerAt write SetHandlerAt;
    property OnTimeupdate: TGpEventHandler index 70 read GetHandlerAt write SetHandlerAt;
    property OnVolumechange: TGpEventHandler index 71 read GetHandlerAt write SetHandlerAt;
    property OnWaiting: TGpEventHandler index 72 read GetHandlerAt write SetHandlerAt;
    property OnSelectstart: TGpEventHandler index 73 read GetHandlerAt write SetHandlerAt;
    property OnSelectionchange: TGpEventHandler index 74 read GetHandlerAt write SetHandlerAt;
    property OnToggle: TGpEventHandler index 75 read GetHandlerAt write SetHandlerAt;
    property OnPointercancel: TGpEventHandler index 76 read GetHandlerAt write SetHandlerAt;
    property OnPointerdown: TGpEventHandler index 77 read GetHandlerAt write SetHandlerAt;
    property OnPointerup: TGpEventHandler index 78 read GetHandlerAt write SetHandlerAt;
    property OnPointermove: TGpEventHandler index 79 read GetHandlerAt write SetHandlerAt;
    property OnPointerout: TGpEventHandler index 80 read GetHandlerAt write SetHandlerAt;
    property OnPointerover: TGpEventHandler index 81 read GetHandlerAt write SetHandlerAt;
    property OnPointerenter: TGpEventHandler index 82 read GetHandlerAt write SetHandlerAt;
    property OnPointerleave: TGpEventHandler index 83 read GetHandlerAt write SetHandlerAt;
    property OnPointerrawupdate: TGpEventHandler index 84 read GetHandlerAt write SetHandlerAt;
    property OnGotpointercapture: TGpEventHandler index 85 read GetHandlerAt write SetHandlerAt;
    property OnLostpointercapture: TGpEventHandler index 86 read GetHandlerAt write SetHandlerAt;
    property OnAnimationcancel: TGpEventHandler index 87 read GetHandlerAt write SetHandlerAt;
    property OnAnimationend: TGpEventHandler index 88 read GetHandlerAt write SetHandlerAt;
    property OnAnimationiteration: TGpEventHandler index 89 read GetHandlerAt write SetHandlerAt;
    property OnAnimationstart: TGpEventHandler index 90 read GetHandlerAt write SetHandlerAt;
    property OnTransitioncancel: TGpEventHandler index 91 read GetHandlerAt write SetHandlerAt;
    property OnTransitionend: TGpEventHandler index 92 read GetHandlerAt write SetHandlerAt;
    property OnTransitionrun: TGpEventHandler index 93 read GetHandlerAt write SetHandlerAt;
    property OnTransitionstart: TGpEventHandler index 94 read GetHandlerAt write SetHandlerAt;
    property OnWebkitanimationend: TGpEventHandler index 95 read GetHandlerAt write SetHandlerAt;
    property OnWebkitanimationiteration: TGpEventHandler index 96 read GetHandlerAt write SetHandlerAt;
    property OnWebkitanimationstart: TGpEventHandler index 97 read GetHandlerAt write SetHandlerAt;
    property OnWebkittransitionend: TGpEventHandler index 98 read GetHandlerAt write SetHandlerAt;
    property OnTouchstart: TGpEventHandler index 99 read GetHandlerAt write SetHandlerAt;
    property OnTouchend: TGpEventHandler index 100 read GetHandlerAt write SetHandlerAt;
    property OnTouchmove: TGpEventHandler index 101 read GetHandlerAt write SetHandlerAt;
    property OnTouchcancel: TGpEventHandler index 102 read GetHandlerAt write SetHandlerAt;
    property OnFullscreenchange: TGpEventHandler index 103 read GetHandlerAt write SetHandlerAt;
    property OnFullscreenerror: TGpEventHandler index 104 read GetHandlerAt write SetHandlerAt;
    // ariaNotify (W2): no assistive-technology bridge yet: no-op.
    procedure AriaNotify(const AAnnouncement: string);
    // ---- ARIAMixin (W2): string reflections of role/aria-* (empty string
    // when absent; setting '' keeps an empty attribute), element
    // references resolved from IDREF(s) in this node's tree; setting
    // writes the ids (elements without an id are skipped: staged).
    function GetAriaAttr(AIndex: Integer): string;
    procedure SetAriaAttr(AIndex: Integer; const AValue: string);
    function GetAriaElement(AIndex: Integer): TGpElement;
    procedure SetAriaElement(AIndex: Integer; const AValue: TGpElement);
    function GetAriaElements(AIndex: Integer): TGpElementList;
    procedure SetAriaElements(AIndex: Integer; const AValue: TGpElementList);
    property Role: string index 0 read GetAriaAttr write SetAriaAttr;
    property AriaAtomic: string index 1 read GetAriaAttr write SetAriaAttr;
    property AriaAutoComplete: string index 2 read GetAriaAttr write SetAriaAttr;
    property AriaBrailleLabel: string index 3 read GetAriaAttr write SetAriaAttr;
    property AriaBrailleRoleDescription: string index 4 read GetAriaAttr write SetAriaAttr;
    property AriaBusy: string index 5 read GetAriaAttr write SetAriaAttr;
    property AriaChecked: string index 6 read GetAriaAttr write SetAriaAttr;
    property AriaColCount: string index 7 read GetAriaAttr write SetAriaAttr;
    property AriaColIndex: string index 8 read GetAriaAttr write SetAriaAttr;
    property AriaColIndexText: string index 9 read GetAriaAttr write SetAriaAttr;
    property AriaColSpan: string index 10 read GetAriaAttr write SetAriaAttr;
    property AriaCurrent: string index 11 read GetAriaAttr write SetAriaAttr;
    property AriaDescription: string index 12 read GetAriaAttr write SetAriaAttr;
    property AriaDisabled: string index 13 read GetAriaAttr write SetAriaAttr;
    property AriaExpanded: string index 14 read GetAriaAttr write SetAriaAttr;
    property AriaHasPopup: string index 15 read GetAriaAttr write SetAriaAttr;
    property AriaHidden: string index 16 read GetAriaAttr write SetAriaAttr;
    property AriaInvalid: string index 17 read GetAriaAttr write SetAriaAttr;
    property AriaKeyShortcuts: string index 18 read GetAriaAttr write SetAriaAttr;
    property AriaLabel: string index 19 read GetAriaAttr write SetAriaAttr;
    property AriaLevel: string index 20 read GetAriaAttr write SetAriaAttr;
    property AriaLive: string index 21 read GetAriaAttr write SetAriaAttr;
    property AriaModal: string index 22 read GetAriaAttr write SetAriaAttr;
    property AriaMultiLine: string index 23 read GetAriaAttr write SetAriaAttr;
    property AriaMultiSelectable: string index 24 read GetAriaAttr write SetAriaAttr;
    property AriaOrientation: string index 25 read GetAriaAttr write SetAriaAttr;
    property AriaPlaceholder: string index 26 read GetAriaAttr write SetAriaAttr;
    property AriaPosInSet: string index 27 read GetAriaAttr write SetAriaAttr;
    property AriaPressed: string index 28 read GetAriaAttr write SetAriaAttr;
    property AriaReadOnly: string index 29 read GetAriaAttr write SetAriaAttr;
    property AriaRelevant: string index 30 read GetAriaAttr write SetAriaAttr;
    property AriaRequired: string index 31 read GetAriaAttr write SetAriaAttr;
    property AriaRoleDescription: string index 32 read GetAriaAttr write SetAriaAttr;
    property AriaRowCount: string index 33 read GetAriaAttr write SetAriaAttr;
    property AriaRowIndex: string index 34 read GetAriaAttr write SetAriaAttr;
    property AriaRowIndexText: string index 35 read GetAriaAttr write SetAriaAttr;
    property AriaRowSpan: string index 36 read GetAriaAttr write SetAriaAttr;
    property AriaSelected: string index 37 read GetAriaAttr write SetAriaAttr;
    property AriaSetSize: string index 38 read GetAriaAttr write SetAriaAttr;
    property AriaSort: string index 39 read GetAriaAttr write SetAriaAttr;
    property AriaValueMax: string index 40 read GetAriaAttr write SetAriaAttr;
    property AriaValueMin: string index 41 read GetAriaAttr write SetAriaAttr;
    property AriaValueNow: string index 42 read GetAriaAttr write SetAriaAttr;
    property AriaValueText: string index 43 read GetAriaAttr write SetAriaAttr;
    property AriaActiveDescendantElement: TGpElement index 0 read GetAriaElement write SetAriaElement;
    property AriaControlsElements: TGpElementList index 1 read GetAriaElements write SetAriaElements;
    property AriaDescribedByElements: TGpElementList index 2 read GetAriaElements write SetAriaElements;
    property AriaDetailsElements: TGpElementList index 3 read GetAriaElements write SetAriaElements;
    property AriaErrorMessageElements: TGpElementList index 4 read GetAriaElements write SetAriaElements;
    property AriaFlowToElements: TGpElementList index 5 read GetAriaElements write SetAriaElements;
    property AriaLabelledByElements: TGpElementList index 6 read GetAriaElements write SetAriaElements;
    property AriaOwnsElements: TGpElementList index 7 read GetAriaElements write SetAriaElements;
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
    // ---- element state (31.a): dynamic pseudo-class inputs, set by the
    // UA/input layer (hit testing + focus management are 51/52) or the
    // embedder. `:hover`/`:active` match the flagged element and its
    // ancestors; `:focus-within` the focused element and its ancestors;
    // `:focus-visible` additionally requires FocusVisible (the UA sets it
    // from the last input modality — staged: Focus() alone does not).
    property Hovered: Boolean read FHovered write SetHovered;
    property Active: Boolean read FActive write SetActive;
    property Focused: Boolean read FFocused write SetFocused;
    property FocusVisible: Boolean read FFocusVisible write SetFocusVisible;
    property Visited: Boolean read FVisited write SetVisited;
    // Selector-state hooks (31.a). Defaults suit plain elements; the
    // HTML form-control classes override them from their live state.
    function IsChecked: Boolean; virtual; // :checked (checkbox/radio input, option)
    function SelectorValue: string; virtual; // current value (:placeholder-shown, validity)
    function IsValidityCandidate: Boolean; virtual; // barred from validation -> neither :valid nor :invalid
    function IsValid: Boolean; virtual; // meaningful only when IsValidityCandidate
    // Constraint-validation flags (51); default is custom-error only.
    function ComputeValidityFlags: TGpValidityStateFlags; virtual;
    // Live ValidityState object (51), owned by this element.
    function ValidityStateObject: TGpValidityState;
    // Accessor pair, not a property: a public property here would surface
    // as an unexpected reflected member on every element subclass (W0).
    function GetCustomValidityMessage: string;
    procedure SetCustomValidityMessage(const AValue: string);
    // Fired on blur when the user edited the control since focus (51).
    procedure CommitPendingChange; virtual;
    // execCommand copy/cut/paste/selectAll for editable controls (51).
    function ExecEditingCommand(const ACommand: string; AShowUI: Boolean; const AValue: string): Boolean; virtual;
    function SupportsEditingCommand(const ACommand: string): Boolean; virtual;
    // Text drop target default action (51): insert dropped text.
    function DropText(const AText: string): Boolean; virtual;
    // Mousedown focuses the nearest focusable ancestor (51).
    procedure ActivationBehavior(AEvent: TGpEvent); override;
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
    // Live NamedNodeMap view (`attributes` name is taken by the array);
    // caller-owned, must not outlive this element.
    function AttributesNamedMap: TGpNamedNodeMap;
    property Style: TGpCSSStyleDeclaration read FStyleDecl; // CSSOM CSSStyleDeclaration (staged)
    property ShadowRoot: TGpShadowRoot read GetShadowRoot; // nil when unattached or closed
    function HasShadowRoot: Boolean; // attached, including closed roots
    function AttachShadow(const AMode: TGpShadowRootMode = gpShadowOpen): TGpShadowRoot;
    function AttachDeclarativeShadow(ATemplate: TGpTemplateElement): TGpShadowRoot;
    function ComposedChildren: TGpNodeList;
    function ComposedParent: TGpNode;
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
    procedure Click();
    function AttachInternals(): TObject;
    procedure ShowPopover(AOptions: TObject = nil);
    procedure HidePopover();
    function TogglePopover(AOptions: Boolean = False): Boolean;
  end;


  TGpMathMLElement = class(TGpElement)
  end;

  TGpSvgElement = class(TGpElement)
  public
    function OwnerSVGElement: TGpSvgElement;
    function ViewportElement: TGpSvgElement;
  end;

// CSSStyleDeclaration (29.c): backed by the Gp.Css declaration parser
  // (TGpCss.ParseDeclarations handles !important and error recovery).
  // Element-bound instances read/write the element's `style` attribute
  // (mutations emit `attributes` records via SetAttribute/RemoveAttribute);
  // the Gp.Css rule-bound subclass overrides ReadText/WriteText.
  // Shorthand components (margin/padding/border-*/overflow longhands) are
  // resolved on read from the shorthand declaration (explicit longhand
  // wins); removing a component expands the remaining sides. CssText
  // reads return normalized serialization (33.d).
  TGpCSSStyleDeclaration = class
  private
    FElement: TGpElement; // non-owning; nil when rule/computed-bound
    function GetCssText: string;
    procedure SetCssText(const AValue: string);
    function GetLength: Integer;
  protected
    function ReadText: string; virtual;
    procedure WriteText(const AText: string); virtual;
    // CSSStyleDeclaration.parentRule (W4): the TGpCssRule this
    // declaration is bound to (rule-bound subclass in Gp.Css), else nil.
    function GetParentRule: TObject; virtual;
  public
    constructor Create(AElement: TGpElement);
    function GetPropertyValue(const AName: string): string;   // '' when absent
    function GetPropertyPriority(const AName: string): string; // 'important' or ''
    procedure SetProperty(const AName, AValue: string; const APriority: string = '');
    function RemoveProperty(const AName: string): string; // previous value or ''
    function Item(AIndex: Integer): string; // property name at index, '' out of range
    property Length: Integer read GetLength;
    property CssText: string read GetCssText write SetCssText;
    property ParentRule: TObject read GetParentRule; // TGpCssRule or nil (W4)
  end;

  // Read-only computed style (29.e): live snapshot refreshed from
  // Gp.Style when the global mutation serial moved since the last read
  // (27.c invalidation); writes are staged no-ops. Caller-owned; the
  // element must outlive it. FPseudo (31.b) selects the pseudo-element
  // cascade ('' = the element itself).
  TGpComputedStyleDeclaration = class(TGpCSSStyleDeclaration)
  private
    FDocument: TGpDocument; // non-owning
    FPseudo: string;
    FCacheText: string;
    FCacheSerial: UInt64;
    FCacheCssSerial: UInt64;
    FCacheValid: Boolean;
    procedure Refresh;
  protected
    function ReadText: string; override;
    procedure WriteText(const AText: string); override;
  public
    constructor Create(ADocument: TGpDocument; AElement: TGpElement; const APseudo: string = '');
    property PseudoElement: string read FPseudo;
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
    FParserShadowTarget: TGpShadowRoot;
  public
    constructor Create;
    destructor Destroy; override;
    property Content: TGpDocumentFragment read FContent;
    procedure RedirectParserContent(AShadowRoot: TGpShadowRoot);
    function ParserContent: TGpDocumentFragment;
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

  TGpImageResourceVersion = record
    Id: Int64;         // stable for one URL in one document
    Generation: Int64; // process-unique content publication; zero means unversioned
  end;

  TGpStoredImage = record
    Bytes: TBytes;
    Version: TGpImageResourceVersion;
  end;

  TGpDocument = class(TGpNode)
  private
    FScriptingEnabled: Boolean;
    FMode: TGpDocumentMode;
    FReadyState: TGpReadyState;
    FURL: string;
    FWindow: TGpEventTarget; // lazily created window event target (28.d)
    FSlotEventLoop: TGpEventLoop; // borrowed from the bound realm
    FSelection: TGpSelection; // owned, lazy (39.e)
    FPendingNavigationUrl: string; // navigation sink fallback (28.e) when no browsing context hook (49)
    FNavigationHook: TGpNavigationHook; // installed by the owning TGpBrowsingContext (49)
    FBrowsingContextObj: TObject; // owning TGpBrowsingContext, non-owning (49)
    FScriptExecutor: TGpScriptExecutor; // installed by JS bindings / browsing context (50)
    FClipboardSink: IGpClipboardSink; // owned, lazy memory clipboard (51)
    FScrollIntoViewHook: TGpScrollIntoViewHook; // installed by TGpViewport (52)
    FElementFromPointHook: TGpElementFromPointHook;
    FElementsFromPointHook: TGpElementsFromPointHook;
    FElementRectsHook: TGpElementRectsHook; // geometry (64.c), installed by TGpViewport
    FCaretHitHook: TGpCaretHitHook;
    FEnsureLayout: TProc;
    FStyleSheetsList: TGpStyleSheetList; // owned live list (29.d)
    FFonts: TObject; // owned TGpCssFontFaceSet (Gp.Css), lazy (W4 FontFaceSource)
    // Sheet cache parallel arrays; sheets are TGpCssStyleSheet (Gp.Css,
    // referenced as TObject here — see TGpStyleSheetList).
    FCachedSheetElements: TArray<TGpElement>;
    FCachedSheets: TArray<TObject>;
    FCachedSheetSources: TArray<string>;
    FImportResolver: TGpImportResolver; // nil = @import unresolved (30.b)
    FImageResources: TDictionary<string, TGpStoredImage>;
    FSvgResources: TObjectDictionary<string, TGpDocument>;
    FSvgResourceOwner: TGpDocument;
    // W1
    FImplementation: TGpDOMImplementation; // owned, lazy
    FCollections: array[0..7] of TGpHTMLCollection; // owned, lazy (images..applets)
    FAllCollection: TGpHTMLAllCollection;           // owned, lazy
    FStyleSheetSets: TGpDOMStringList;              // owned, lazy (always empty)
    FCharacterSet: string;
    // Minimal per-document cookie store (64.c): ordered "name=value" pairs.
    // Domain/path/expiry/SameSite matching and origin relaxation are 57.
    FCookies: TArray<string>;
    FDomain: string;
    FContentType: string;
    FReferrer: string;
    FDesignMode: string;
    FLastModified: string;
    FWriteBuffer: string;
    FWriteOpen: Boolean;
    function GetWindowTarget: TGpEventTarget;
    function GetDefaultView: TObject;
    function GetStyleSheetsList: TGpStyleSheetList;
    function GetFonts: TObject;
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
    procedure SetSlotEventLoop(ALoop: TGpEventLoop);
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
    // Caller-owned until attached (ADR-0007). HTML documents lowercase the
    // local name of CreateAttribute.
    function CreateAttribute(const ALocalName: string): TGpAttr;
    function CreateAttributeNS(const ANamespaceURI, AQualifiedName: string): TGpAttr;
    function CreateCDATASection(const AData: string): TGpCData;
    function CreateProcessingInstruction(const ATarget: string; const AData: string = ''): TGpProcessingInstruction;
    function CreateDocumentFragment: TGpDocumentFragment;
    function CreateRange: TGpRange;
    function CreateNodeIterator(ARoot: TGpNode; AWhatToShow: Cardinal = GP_SHOW_ALL; AFilter: TGpNodeFilter = nil): TGpNodeIterator;
    function CreateTreeWalker(ARoot: TGpNode; AWhatToShow: Cardinal = GP_SHOW_ALL; AFilter: TGpNodeFilter = nil): TGpTreeWalker;
    // <style> element stylesheets in document order (29.d).
    property StyleSheets: TGpStyleSheetList read GetStyleSheetsList;
    // FontFaceSource.fonts (W4): the document's TGpCssFontFaceSet
    // (Gp.Css), lazily created and seeded from @font-face rules in the
    // document's sheets; same instance on every access (document-owned).
    property Fonts: TObject read GetFonts;
    procedure EnsureLayout;
    // Computed style for AElement via Gp.Style over this document's
    // sheets (29.e); APseudo (31.b) accepts '::before' / ':before' /
    // 'before' (case-insensitive) and returns that pseudo-element's style.
    function GetComputedStyle(AElement: TGpElement; const APseudo: string = ''): TGpComputedStyleDeclaration;
    // @import resolver used when (re)building <style> sheets (30.b);
    // assign before first StyleSheets/computed-style access.
    property ImportResolver: TGpImportResolver read FImportResolver write FImportResolver;
    // Encoded image subresources, keyed by their resolved request URL.
    // A nil body records a failed request. Callers treat the bytes as read-only.
    function TryGetImageResource(const AUrl: string; out ABytes: TBytes): Boolean; overload;
    function TryGetImageResource(const AUrl: string; out ABytes: TBytes;
      out AVersion: TGpImageResourceVersion): Boolean; overload;
    function TryGetSvgResource(const AUrl: string; out ADocument: TGpDocument): Boolean;
    procedure StoreSvgResource(const AUrl: string; ADocument: TGpDocument);
    procedure StoreImageResource(const AUrl: string; const ABytes: TBytes);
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
    // Navigation sink fallback: activation behavior (anchor click, form
    // submission) records the resolved URL here when the document has no
    // browsing context (49; with one, GpRequestDocumentNavigation routes
    // through the context hook instead).
    property PendingNavigationUrl: string read FPendingNavigationUrl write FPendingNavigationUrl;
    // ---- Document (W1). Browsing-context-dependent members are staged:
    // location/defaultView (W7), cookies (49/57), focus/selection (51,
    // W13), fullscreen/pointer lock/PiP, hit testing (52), animations
    // (W12), typed OM, sanitizer, custom element registries (W2), promises
    // (45). A document without a browsing context is `hidden`. ----
    function GetImplementation: TGpDOMImplementation;
    property &Implementation: TGpDOMImplementation read GetImplementation;
    function GetCompatMode: string;
    function GetDoctype: TGpDocumentType;
    function GetDomain: string;
    procedure SetDomain(const AValue: string);
    function GetCookie: string;
    procedure SetCookie(const AValue: string);
    function GetDir: string;
    procedure SetDir(const AValue: string);
    function GetCollection(AIndex: Integer): TGpHTMLCollection;
    function GetAll: TGpHTMLAllCollection;
    function GetBodyColor(AIndex: Integer): string;
    procedure SetBodyColor(AIndex: Integer; const AValue: string);
    function GetFalse: Boolean;
    function GetTrue: Boolean;
    function GetLocation: TObject; // W7
    function GetParsedPromise: TObject; // 45
    function GetContentLoadedPromise: TObject; // 45
    function GetLoadedPromise: TObject; // 45
    function GetDocumentCustomElementRegistry: TObject; // 46
    function GetTimeline: TObject; // W12
    function GetFeaturePolicy: TObject; // W17
    function GetFragmentDirective: TObject; // deferred (chrome-only)
    function GetActiveViewTransition: TObject; // W12
    function GetCurrentScript: TGpElement; // 50
    function GetPointerLockElement: TGpElement; // W7
    function GetFullscreenElement: TGpElement; // W7
    function GetPictureInPictureElement: TGpElement; // W16
    function GetEmptyString: string;
    procedure SetIgnoredString(const AValue: string);
    function GetVisibilityState: string;
    function GetStyleSheetSets: TGpDOMStringList;
    function GetScrollingElement: TGpElement;
    function GetRootElement: TGpElement;
    function GetActiveElement: TGpElement;
    property DocumentURI: string read FURL;
    property CompatMode: string read GetCompatMode; // BackCompat / CSS1Compat
    property CharacterSet: string read FCharacterSet write FCharacterSet; // UTF-8
    property Charset: string read FCharacterSet;
    property InputEncoding: string read FCharacterSet;
    property ContentType: string read FContentType write FContentType;
    property Doctype: TGpDocumentType read GetDoctype;
    property Location: TObject read GetLocation;
    property Domain: string read GetDomain write SetDomain; // URL host; setter stores (57 owns relaxation)
    property Referrer: string read FReferrer write FReferrer;
    property Cookie: string read GetCookie write SetCookie; // minimal per-document store (64.c)
    property LastModified: string read FLastModified;
    property Parsed: TObject read GetParsedPromise; // Promise (45)
    property ContentLoaded: TObject read GetContentLoadedPromise;
    property Loaded: TObject read GetLoadedPromise;
    property Dir: string read GetDir write SetDir;
    // Document-owned live collections.
    property Images: TGpHTMLCollection index 0 read GetCollection;
    property Embeds: TGpHTMLCollection index 1 read GetCollection;
    property Plugins: TGpHTMLCollection index 2 read GetCollection;
    property Links: TGpHTMLCollection index 3 read GetCollection;
    property Forms: TGpHTMLCollection index 4 read GetCollection;
    property Scripts: TGpHTMLCollection index 5 read GetCollection;
    property Anchors: TGpHTMLCollection index 6 read GetCollection;
    property Applets: TGpHTMLCollection index 7 read GetCollection; // always empty
    property All: TGpHTMLAllCollection read GetAll;
    property DefaultView: TObject read GetDefaultView;
    property DesignMode: string read FDesignMode write FDesignMode; // 'off'/'on', editing staged
    property CurrentScript: TGpElement read GetCurrentScript;
    // GlobalEventHandlers + TouchEventHandlers + document handlers (W3).
    property OnAbort: TGpEventHandler index 0 read GetHandlerAt write SetHandlerAt;
    property OnBlur: TGpEventHandler index 1 read GetHandlerAt write SetHandlerAt;
    property OnError: TGpEventHandler index 2 read GetHandlerAt write SetHandlerAt;
    property OnFocus: TGpEventHandler index 3 read GetHandlerAt write SetHandlerAt;
    property OnCancel: TGpEventHandler index 4 read GetHandlerAt write SetHandlerAt;
    property OnAuxclick: TGpEventHandler index 5 read GetHandlerAt write SetHandlerAt;
    property OnBeforeinput: TGpEventHandler index 6 read GetHandlerAt write SetHandlerAt;
    property OnBeforematch: TGpEventHandler index 7 read GetHandlerAt write SetHandlerAt;
    property OnBeforetoggle: TGpEventHandler index 8 read GetHandlerAt write SetHandlerAt;
    property OnCanplay: TGpEventHandler index 9 read GetHandlerAt write SetHandlerAt;
    property OnCanplaythrough: TGpEventHandler index 10 read GetHandlerAt write SetHandlerAt;
    property OnChange: TGpEventHandler index 11 read GetHandlerAt write SetHandlerAt;
    property OnClick: TGpEventHandler index 12 read GetHandlerAt write SetHandlerAt;
    property OnClose: TGpEventHandler index 13 read GetHandlerAt write SetHandlerAt;
    property OnContentvisibilityautostatechange: TGpEventHandler index 14 read GetHandlerAt write SetHandlerAt;
    property OnContextlost: TGpEventHandler index 15 read GetHandlerAt write SetHandlerAt;
    property OnContextmenu: TGpEventHandler index 16 read GetHandlerAt write SetHandlerAt;
    property OnCommand: TGpEventHandler index 17 read GetHandlerAt write SetHandlerAt;
    property OnContextrestored: TGpEventHandler index 18 read GetHandlerAt write SetHandlerAt;
    property OnCopy: TGpEventHandler index 19 read GetHandlerAt write SetHandlerAt;
    property OnCuechange: TGpEventHandler index 20 read GetHandlerAt write SetHandlerAt;
    property OnCut: TGpEventHandler index 21 read GetHandlerAt write SetHandlerAt;
    property OnDblclick: TGpEventHandler index 22 read GetHandlerAt write SetHandlerAt;
    property OnDrag: TGpEventHandler index 23 read GetHandlerAt write SetHandlerAt;
    property OnDragend: TGpEventHandler index 24 read GetHandlerAt write SetHandlerAt;
    property OnDragenter: TGpEventHandler index 25 read GetHandlerAt write SetHandlerAt;
    property OnDragexit: TGpEventHandler index 26 read GetHandlerAt write SetHandlerAt;
    property OnDragleave: TGpEventHandler index 27 read GetHandlerAt write SetHandlerAt;
    property OnDragover: TGpEventHandler index 28 read GetHandlerAt write SetHandlerAt;
    property OnDragstart: TGpEventHandler index 29 read GetHandlerAt write SetHandlerAt;
    property OnDrop: TGpEventHandler index 30 read GetHandlerAt write SetHandlerAt;
    property OnDurationchange: TGpEventHandler index 31 read GetHandlerAt write SetHandlerAt;
    property OnEmptied: TGpEventHandler index 32 read GetHandlerAt write SetHandlerAt;
    property OnEnded: TGpEventHandler index 33 read GetHandlerAt write SetHandlerAt;
    property OnFormdata: TGpEventHandler index 34 read GetHandlerAt write SetHandlerAt;
    property OnInput: TGpEventHandler index 35 read GetHandlerAt write SetHandlerAt;
    property OnInvalid: TGpEventHandler index 36 read GetHandlerAt write SetHandlerAt;
    property OnKeydown: TGpEventHandler index 37 read GetHandlerAt write SetHandlerAt;
    property OnKeypress: TGpEventHandler index 38 read GetHandlerAt write SetHandlerAt;
    property OnKeyup: TGpEventHandler index 39 read GetHandlerAt write SetHandlerAt;
    property OnLoad: TGpEventHandler index 40 read GetHandlerAt write SetHandlerAt;
    property OnLoadeddata: TGpEventHandler index 41 read GetHandlerAt write SetHandlerAt;
    property OnLoadedmetadata: TGpEventHandler index 42 read GetHandlerAt write SetHandlerAt;
    property OnLoadstart: TGpEventHandler index 43 read GetHandlerAt write SetHandlerAt;
    property OnMousedown: TGpEventHandler index 44 read GetHandlerAt write SetHandlerAt;
    property OnMouseenter: TGpEventHandler index 45 read GetHandlerAt write SetHandlerAt;
    property OnMouseleave: TGpEventHandler index 46 read GetHandlerAt write SetHandlerAt;
    property OnMousemove: TGpEventHandler index 47 read GetHandlerAt write SetHandlerAt;
    property OnMouseout: TGpEventHandler index 48 read GetHandlerAt write SetHandlerAt;
    property OnMouseover: TGpEventHandler index 49 read GetHandlerAt write SetHandlerAt;
    property OnMouseup: TGpEventHandler index 50 read GetHandlerAt write SetHandlerAt;
    property OnWheel: TGpEventHandler index 51 read GetHandlerAt write SetHandlerAt;
    property OnPaste: TGpEventHandler index 52 read GetHandlerAt write SetHandlerAt;
    property OnPause: TGpEventHandler index 53 read GetHandlerAt write SetHandlerAt;
    property OnPlay: TGpEventHandler index 54 read GetHandlerAt write SetHandlerAt;
    property OnPlaying: TGpEventHandler index 55 read GetHandlerAt write SetHandlerAt;
    property OnProgress: TGpEventHandler index 56 read GetHandlerAt write SetHandlerAt;
    property OnRatechange: TGpEventHandler index 57 read GetHandlerAt write SetHandlerAt;
    property OnReset: TGpEventHandler index 58 read GetHandlerAt write SetHandlerAt;
    property OnResize: TGpEventHandler index 59 read GetHandlerAt write SetHandlerAt;
    property OnScroll: TGpEventHandler index 60 read GetHandlerAt write SetHandlerAt;
    property OnScrollend: TGpEventHandler index 61 read GetHandlerAt write SetHandlerAt;
    property OnSecuritypolicyviolation: TGpEventHandler index 62 read GetHandlerAt write SetHandlerAt;
    property OnSeeked: TGpEventHandler index 63 read GetHandlerAt write SetHandlerAt;
    property OnSeeking: TGpEventHandler index 64 read GetHandlerAt write SetHandlerAt;
    property OnSelect: TGpEventHandler index 65 read GetHandlerAt write SetHandlerAt;
    property OnSlotchange: TGpEventHandler index 66 read GetHandlerAt write SetHandlerAt;
    property OnStalled: TGpEventHandler index 67 read GetHandlerAt write SetHandlerAt;
    property OnSubmit: TGpEventHandler index 68 read GetHandlerAt write SetHandlerAt;
    property OnSuspend: TGpEventHandler index 69 read GetHandlerAt write SetHandlerAt;
    property OnTimeupdate: TGpEventHandler index 70 read GetHandlerAt write SetHandlerAt;
    property OnVolumechange: TGpEventHandler index 71 read GetHandlerAt write SetHandlerAt;
    property OnWaiting: TGpEventHandler index 72 read GetHandlerAt write SetHandlerAt;
    property OnSelectstart: TGpEventHandler index 73 read GetHandlerAt write SetHandlerAt;
    property OnSelectionchange: TGpEventHandler index 74 read GetHandlerAt write SetHandlerAt;
    property OnToggle: TGpEventHandler index 75 read GetHandlerAt write SetHandlerAt;
    property OnPointercancel: TGpEventHandler index 76 read GetHandlerAt write SetHandlerAt;
    property OnPointerdown: TGpEventHandler index 77 read GetHandlerAt write SetHandlerAt;
    property OnPointerup: TGpEventHandler index 78 read GetHandlerAt write SetHandlerAt;
    property OnPointermove: TGpEventHandler index 79 read GetHandlerAt write SetHandlerAt;
    property OnPointerout: TGpEventHandler index 80 read GetHandlerAt write SetHandlerAt;
    property OnPointerover: TGpEventHandler index 81 read GetHandlerAt write SetHandlerAt;
    property OnPointerenter: TGpEventHandler index 82 read GetHandlerAt write SetHandlerAt;
    property OnPointerleave: TGpEventHandler index 83 read GetHandlerAt write SetHandlerAt;
    property OnPointerrawupdate: TGpEventHandler index 84 read GetHandlerAt write SetHandlerAt;
    property OnGotpointercapture: TGpEventHandler index 85 read GetHandlerAt write SetHandlerAt;
    property OnLostpointercapture: TGpEventHandler index 86 read GetHandlerAt write SetHandlerAt;
    property OnAnimationcancel: TGpEventHandler index 87 read GetHandlerAt write SetHandlerAt;
    property OnAnimationend: TGpEventHandler index 88 read GetHandlerAt write SetHandlerAt;
    property OnAnimationiteration: TGpEventHandler index 89 read GetHandlerAt write SetHandlerAt;
    property OnAnimationstart: TGpEventHandler index 90 read GetHandlerAt write SetHandlerAt;
    property OnTransitioncancel: TGpEventHandler index 91 read GetHandlerAt write SetHandlerAt;
    property OnTransitionend: TGpEventHandler index 92 read GetHandlerAt write SetHandlerAt;
    property OnTransitionrun: TGpEventHandler index 93 read GetHandlerAt write SetHandlerAt;
    property OnTransitionstart: TGpEventHandler index 94 read GetHandlerAt write SetHandlerAt;
    property OnWebkitanimationend: TGpEventHandler index 95 read GetHandlerAt write SetHandlerAt;
    property OnWebkitanimationiteration: TGpEventHandler index 96 read GetHandlerAt write SetHandlerAt;
    property OnWebkitanimationstart: TGpEventHandler index 97 read GetHandlerAt write SetHandlerAt;
    property OnWebkittransitionend: TGpEventHandler index 98 read GetHandlerAt write SetHandlerAt;
    property OnTouchstart: TGpEventHandler index 99 read GetHandlerAt write SetHandlerAt;
    property OnTouchend: TGpEventHandler index 100 read GetHandlerAt write SetHandlerAt;
    property OnTouchmove: TGpEventHandler index 101 read GetHandlerAt write SetHandlerAt;
    property OnTouchcancel: TGpEventHandler index 102 read GetHandlerAt write SetHandlerAt;
    property OnFullscreenchange: TGpEventHandler index 103 read GetHandlerAt write SetHandlerAt;
    property OnFullscreenerror: TGpEventHandler index 104 read GetHandlerAt write SetHandlerAt;
    property OnReadystatechange: TGpEventHandler index 105 read GetHandlerAt write SetHandlerAt;
    property OnPointerlockchange: TGpEventHandler index 106 read GetHandlerAt write SetHandlerAt;
    property OnPointerlockerror: TGpEventHandler index 107 read GetHandlerAt write SetHandlerAt;
    property OnVisibilitychange: TGpEventHandler index 108 read GetHandlerAt write SetHandlerAt;
    // Legacy body color reflections (`text`, `link`, `vlink`, `alink`,
    // `bgcolor` on the body element).
    property FgColor: string index 0 read GetBodyColor write SetBodyColor;
    property LinkColor: string index 1 read GetBodyColor write SetBodyColor;
    property VlinkColor: string index 2 read GetBodyColor write SetBodyColor;
    property AlinkColor: string index 3 read GetBodyColor write SetBodyColor;
    property BgColor: string index 4 read GetBodyColor write SetBodyColor;
    property Fullscreen: Boolean read GetFalse;
    property FullscreenEnabled: Boolean read GetFalse;
    property PictureInPictureEnabled: Boolean read GetFalse;
    property Hidden: Boolean read GetTrue;
    property VisibilityState: string read GetVisibilityState; // 'hidden'
    property SelectedStyleSheetSet: string read GetEmptyString write SetIgnoredString;
    property LastStyleSheetSet: string read GetEmptyString;
    property PreferredStyleSheetSet: string read GetEmptyString;
    property StyleSheetSets: TGpDOMStringList read GetStyleSheetSets;
    property ScrollingElement: TGpElement read GetScrollingElement;
    property Timeline: TObject read GetTimeline;
    property RootElement: TGpElement read GetRootElement; // SVG root element or nil
    property FeaturePolicy: TObject read GetFeaturePolicy;
    property FragmentDirective: TObject read GetFragmentDirective;
    property ActiveViewTransition: TObject read GetActiveViewTransition;
    // DocumentOrShadowRoot
    property ActiveElement: TGpElement read GetActiveElement; // body, else documentElement
    property PointerLockElement: TGpElement read GetPointerLockElement;
    property FullscreenElement: TGpElement read GetFullscreenElement;
    property PictureInPictureElement: TGpElement read GetPictureInPictureElement;
    property CustomElementRegistry: TObject read GetDocumentCustomElementRegistry;
    function GetAdoptedStyleSheets: TArray<TObject>;
    property AdoptedStyleSheets: TArray<TObject> read GetAdoptedStyleSheets; // constructable sheets staged: empty
    function ElementFromPoint(AX, AY: Double): TGpElement;
    function ElementsFromPoint(AX, AY: Double): TGpElementList;
    function GetAnimations: TArray<TObject>;
    function GetElementsByTagNameNS(const ANamespaceURI, ALocalName: string): TGpHTMLCollection; // caller-owned
    function GetElementsByName(const AName: string): TGpElementList;
    // Caller-owned copy with this owner document; nil for a Document (NotSupportedError).
    function ImportNode(ANode: TGpNode; ADeep: Boolean = False): TGpNode;
    // Detaches ANode and re-homes it here; returns it (caller-owned once
    // detached). nil for a Document.
    function AdoptNode(ANode: TGpNode): TGpNode;
    // Caller-owned event of the named legacy interface; nil if unsupported.
    function CreateEvent(const AInterface: string): TGpEvent;
    // Caller-owned documents (W2): ParseHTML sanitizes in safe mode with
    // ASanitizer (a TGpSanitizer) or the default; ParseHTMLUnsafe only when
    // a sanitizer is given.
    class function ParseHTMLUnsafe(const AHtml: string; ASanitizer: TObject = nil): TGpDocument; static;
    class function ParseHTML(const AHtml: string; ASanitizer: TObject = nil): TGpDocument; static;
    // document.open/write/writeln/close outside parser-inserted scripts:
    // open clears the document and buffers; close parses the buffer into
    // it (write without open opens). Script-time writes are 50.
    procedure Open;
    procedure Close;
    procedure Write(const AText: string);
    procedure Writeln(const AText: string);
    function HasFocus: Boolean;
    function ExecCommand(const ACommandId: string; AShowUI: Boolean = False; const AValue: string = ''): Boolean;
    function QueryCommandEnabled(const ACommandId: string): Boolean;
    function QueryCommandIndeterm(const ACommandId: string): Boolean;
    function QueryCommandState(const ACommandId: string): Boolean;
    function QueryCommandSupported(const ACommandId: string): Boolean;
    function QueryCommandValue(const ACommandId: string): string;
    procedure ReleaseCapture;
    procedure CaptureEvents;
    procedure ReleaseEvents;
    procedure ExitFullscreen;
    procedure ExitPictureInPicture;
    procedure ExitPointerLock;
    procedure EnableStyleSheetsForSet(const AName: string);
    function CaretPositionFromPoint(AX, AY: Double): TObject;
    function CaretRangeFromPoint(AX, AY: Double): TGpRange;
    function CreateTouch: TObject;
    function CreateTouchList(const ATouches: TArray<TGpTouch> = nil): TObject;
    function GetSelection: TGpSelection; // 39.e staged (full Selection is W13)
    function HasStorageAccess: Boolean;
    procedure RequestStorageAccess;
    function StartViewTransition: TObject;
    procedure AriaNotify(const AAnnouncement: string); // W2: no-op (no AT bridge)
    // LinkStyle (W2): the parsed sheet of a connected <style> element of this
    // document (a TGpCssStyleSheet, document-owned), else nil.
    function SheetForElement(AElement: TGpElement): TObject;
  end;

  // XMLDocument (W1): a Document with content type application/xml.
  TGpXMLDocument = class(TGpDocument)
  public
    constructor Create;
  end;

  // DOMStringList (W1): read-only string list; Item out of range is ''.
  TGpDOMStringList = class
  private
    FItems: TArray<string>;
    function GetLength: Integer;
  public
    constructor Create(const AItems: TArray<string>);
    function Item(AIndex: Integer): string;
    function Contains(const AString: string): Boolean;
    property Length: Integer read GetLength;
  end;

  // DOMImplementation (W1). Document-owned; created nodes/documents are
  // caller-owned. hasFeature always true (per spec).
  TGpDOMImplementation = class
  private
    FDocument: TGpDocument; // non-owning
  public
    constructor Create(ADocument: TGpDocument);
    function CreateDocumentType(const AQualifiedName, APublicId, ASystemId: string): TGpDocumentType;
    // XML document with an optional document element and doctype (ADoctype
    // is adopted into the new document).
    function CreateDocument(const ANamespaceURI, AQualifiedName: string;
      ADoctype: TGpDocumentType = nil): TGpXMLDocument;
    // doctype + html/head/title(ATitle)/body.
    function CreateHTMLDocument(const ATitle: string = ''): TGpDocument;
    function HasFeature: Boolean;
  end;

  // DOMException (W1) as a value object (no exceptions cross the API: DOM
  // APIs here report failures as nil/False). `Code` comes from the legacy
  // name table (0 for names without a legacy code). ExceptionMembers:
  // result/filename/line/column/stack are ''/0, data nil.
  TGpDOMException = class
  private
    FName: string;
    FMessage: string;
    function GetCode: Integer;
  public
    constructor Create(const AMessage: string = ''; const AName: string = 'Error');
    function ToString: string; override;
    property Name: string read FName;
    property Message: string read FMessage;
    property Code: Integer read GetCode;
    function GetZero: Cardinal;
    function GetEmpty: string;
    function GetNilData: TObject;
    property Result: Cardinal read GetZero;
    property Filename: string read GetEmpty;
    property LineNumber: Cardinal read GetZero;
    property ColumnNumber: Cardinal read GetZero;
    property Data: TObject read GetNilData;
    property Stack: string read GetEmpty;
  end;

  TGpQuotaExceededError = class(TGpDOMException)
  private
    FQuota, FRequested: Double;
    FHasQuota, FHasRequested: Boolean;
  public
    constructor Create(const AMessage: string = ''); overload;
    constructor Create(const AMessage: string; AQuota, ARequested: Double); overload;
    property Quota: Double read FQuota;       // valid when HasQuota
    property Requested: Double read FRequested; // valid when HasRequested
    property HasQuota: Boolean read FHasQuota;
    property HasRequested: Boolean read FHasRequested;
  end;

  // CaretPosition (W2): value object; Document.CaretPositionFromPoint
  // still returns nil until hit testing (52). GetClientRect: DOMRect is W6.
  TGpCaretPosition = class
  private
    FOffsetNode: TGpNode; // non-owning
    FOffset: Cardinal;
  public
    constructor Create(AOffsetNode: TGpNode; AOffset: Cardinal);
    function GetClientRect: TObject;
    property OffsetNode: TGpNode read FOffsetNode;
    property Offset: Cardinal read FOffset;
  end;

  // FragmentDirective (W2): web-exposed members are chrome-only in Gecko;
  // text fragments are navigation work (49).
  TGpFragmentDirective = class
  end;

  // CustomElementRegistry (W2): presence only (decision 2026-12-13) - custom
  // element constructors need JS bindings (46). Define records nothing, Get
  // returns nil, WhenDefined nil (promises 45), Upgrade/Initialize no-ops.
  TGpCustomElementRegistry = class
  public
    procedure Define(const AName: string; AConstructor: TObject; const AExtends: string = '');
    function Get(const AName: string): TObject;
    function GetName(AConstructor: TObject): string;
    function WhenDefined(const AName: string): TObject;
    procedure Upgrade(ARoot: TGpNode);
    procedure Initialize(ARoot: TGpNode);
  end;

  // CustomStateSet (W2): setlike<DOMString>, insertion-ordered.
  TGpCustomStateSet = class
  private
    FItems: TArray<string>;
    function GetSize: Integer;
  public
    procedure Add(const AState: string);
    function Delete(const AState: string): Boolean;
    procedure Clear;
    function Has(const AState: string): Boolean;
    function Values: TArray<string>;
    property Size: Integer read GetSize;
  end;

  // ElementInternals (W2): form-associated custom elements are staged with
  // custom elements (46), so Element.AttachInternals still returns nil; the
  // type is usable directly. ARIA values are internal (not attributes);
  // element references are kept as ids resolved in the element's tree.
  // Form value/validity are recorded, not acted on (constraint validation
  // and form submission are 51; ValidityState is W13).
  TGpElementInternals = class
  private
    FElement: TGpElement; // non-owning
    FStates: TGpCustomStateSet; // owned
    FAria: array[0..43] of string;
    FAriaRefIds: array[0..7] of TArray<string>;
    FFormValue: string;
    FFormState: string;
    FFlags: TGpValidityStateFlags;
    FValidationMessage: string;
    function GetShadowRoot: TGpShadowRoot;
    function GetNilElement: TGpElement;
    function GetFalse: Boolean;
    function GetNilObject: TObject;
  public
    constructor Create(AElement: TGpElement);
    destructor Destroy; override;
    property ShadowRoot: TGpShadowRoot read GetShadowRoot; // incl. closed
    procedure SetFormValue(const AValue: string; const AState: string = '');
    property FormValue: string read FFormValue;
    property FormState: string read FFormState;
    property Form: TGpElement read GetNilElement;
    procedure SetValidity(const AFlags: TGpValidityStateFlags; const AMessage: string = '';
      AAnchor: TGpElement = nil);
    property ValidityFlags: TGpValidityStateFlags read FFlags;
    property WillValidate: Boolean read GetFalse;
    property Validity: TObject read GetNilObject;
    property ValidationMessage: string read FValidationMessage;
    function CheckValidity: Boolean;
    function ReportValidity: Boolean;
    function GetLabels: TGpElementList;
    property Labels: TGpElementList read GetLabels; // staged: empty
    property States: TGpCustomStateSet read FStates;
    // ARIAMixin over internal storage (see TGpElement for the shape).
    function GetAriaAttr(AIndex: Integer): string;
    procedure SetAriaAttr(AIndex: Integer; const AValue: string);
    function GetAriaElement(AIndex: Integer): TGpElement;
    procedure SetAriaElement(AIndex: Integer; const AValue: TGpElement);
    function GetAriaElements(AIndex: Integer): TGpElementList;
    procedure SetAriaElements(AIndex: Integer; const AValue: TGpElementList);
    property Role: string index 0 read GetAriaAttr write SetAriaAttr;
    property AriaAtomic: string index 1 read GetAriaAttr write SetAriaAttr;
    property AriaAutoComplete: string index 2 read GetAriaAttr write SetAriaAttr;
    property AriaBrailleLabel: string index 3 read GetAriaAttr write SetAriaAttr;
    property AriaBrailleRoleDescription: string index 4 read GetAriaAttr write SetAriaAttr;
    property AriaBusy: string index 5 read GetAriaAttr write SetAriaAttr;
    property AriaChecked: string index 6 read GetAriaAttr write SetAriaAttr;
    property AriaColCount: string index 7 read GetAriaAttr write SetAriaAttr;
    property AriaColIndex: string index 8 read GetAriaAttr write SetAriaAttr;
    property AriaColIndexText: string index 9 read GetAriaAttr write SetAriaAttr;
    property AriaColSpan: string index 10 read GetAriaAttr write SetAriaAttr;
    property AriaCurrent: string index 11 read GetAriaAttr write SetAriaAttr;
    property AriaDescription: string index 12 read GetAriaAttr write SetAriaAttr;
    property AriaDisabled: string index 13 read GetAriaAttr write SetAriaAttr;
    property AriaExpanded: string index 14 read GetAriaAttr write SetAriaAttr;
    property AriaHasPopup: string index 15 read GetAriaAttr write SetAriaAttr;
    property AriaHidden: string index 16 read GetAriaAttr write SetAriaAttr;
    property AriaInvalid: string index 17 read GetAriaAttr write SetAriaAttr;
    property AriaKeyShortcuts: string index 18 read GetAriaAttr write SetAriaAttr;
    property AriaLabel: string index 19 read GetAriaAttr write SetAriaAttr;
    property AriaLevel: string index 20 read GetAriaAttr write SetAriaAttr;
    property AriaLive: string index 21 read GetAriaAttr write SetAriaAttr;
    property AriaModal: string index 22 read GetAriaAttr write SetAriaAttr;
    property AriaMultiLine: string index 23 read GetAriaAttr write SetAriaAttr;
    property AriaMultiSelectable: string index 24 read GetAriaAttr write SetAriaAttr;
    property AriaOrientation: string index 25 read GetAriaAttr write SetAriaAttr;
    property AriaPlaceholder: string index 26 read GetAriaAttr write SetAriaAttr;
    property AriaPosInSet: string index 27 read GetAriaAttr write SetAriaAttr;
    property AriaPressed: string index 28 read GetAriaAttr write SetAriaAttr;
    property AriaReadOnly: string index 29 read GetAriaAttr write SetAriaAttr;
    property AriaRelevant: string index 30 read GetAriaAttr write SetAriaAttr;
    property AriaRequired: string index 31 read GetAriaAttr write SetAriaAttr;
    property AriaRoleDescription: string index 32 read GetAriaAttr write SetAriaAttr;
    property AriaRowCount: string index 33 read GetAriaAttr write SetAriaAttr;
    property AriaRowIndex: string index 34 read GetAriaAttr write SetAriaAttr;
    property AriaRowIndexText: string index 35 read GetAriaAttr write SetAriaAttr;
    property AriaRowSpan: string index 36 read GetAriaAttr write SetAriaAttr;
    property AriaSelected: string index 37 read GetAriaAttr write SetAriaAttr;
    property AriaSetSize: string index 38 read GetAriaAttr write SetAriaAttr;
    property AriaSort: string index 39 read GetAriaAttr write SetAriaAttr;
    property AriaValueMax: string index 40 read GetAriaAttr write SetAriaAttr;
    property AriaValueMin: string index 41 read GetAriaAttr write SetAriaAttr;
    property AriaValueNow: string index 42 read GetAriaAttr write SetAriaAttr;
    property AriaValueText: string index 43 read GetAriaAttr write SetAriaAttr;
    property AriaActiveDescendantElement: TGpElement index 0 read GetAriaElement write SetAriaElement;
    property AriaControlsElements: TGpElementList index 1 read GetAriaElements write SetAriaElements;
    property AriaDescribedByElements: TGpElementList index 2 read GetAriaElements write SetAriaElements;
    property AriaDetailsElements: TGpElementList index 3 read GetAriaElements write SetAriaElements;
    property AriaErrorMessageElements: TGpElementList index 4 read GetAriaElements write SetAriaElements;
    property AriaFlowToElements: TGpElementList index 5 read GetAriaElements write SetAriaElements;
    property AriaLabelledByElements: TGpElementList index 6 read GetAriaElements write SetAriaElements;
    property AriaOwnsElements: TGpElementList index 7 read GetAriaElements write SetAriaElements;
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

// Shared default event loop for observers created without one (created
// lazily in Gp.EventLoop, freed at its finalization; pump it to deliver
// records). Kept here for callers that already use Gp.Dom.
function GpDefaultEventLoop: TGpEventLoop;

// Global mutation serial (bumped by every DOM mutation; 27.c). Style /
// layout consumers can key whole-tree caches on it.
function GpDomMutationSerial: UInt64;

function GpRegisterDomInvalidationHook(AHook: TGpDomInvalidationHook): Integer;
procedure GpUnregisterDomInvalidationHook(AId: Integer);

// Browsing-context navigation seam (49). GpSetDocumentNavigationHook
// installs the owning context's hook (nil clears). GpRequestDocument-
// Navigation dispatches through the hook when present and returns True;
// otherwise it records the URL in PendingNavigationUrl (28.e fallback)
// and returns False. The TGpBrowsingContext back-pointer is set by the
// owning context so JS bindings can sync JS history with session history.
procedure GpSetDocumentNavigationHook(ADocument: TGpDocument; const AHook: TGpNavigationHook);
function GpHasDocumentNavigationHook(ADocument: TGpDocument): Boolean;
function GpRequestDocumentNavigation(ADocument: TGpDocument; const AUrl, ATarget, AReferrer: string;
  AKind: TGpNavigationKind = gpNavKindNavigate; const AMethod: string = ''; const ABody: string = ''): Boolean;
procedure GpSetDocumentBrowsingContext(ADocument: TGpDocument; AContext: TObject);
function GpDocumentBrowsingContext(ADocument: TGpDocument): TObject;
{ Transfers ownership of ATarget to the document before it is published. }
procedure GpSetDocumentWindowTarget(ADocument: TGpDocument; ATarget: TGpEventTarget);

// Forms + input (51). Clipboard sink per document (lazy memory default).
function GpDocumentClipboard(ADocument: TGpDocument): IGpClipboardSink;
procedure GpSetDocumentClipboard(ADocument: TGpDocument; ASink: IGpClipboardSink);
// Default validation message for a control's current flags (51).
function GpValidationMessageFor(AElement: TGpElement): string;
function GpUsesHtmlNamespace(const AElement: TGpElement): Boolean;
// Focusability + sequential (Tab) navigation (51).
function GpIsFocusableElement(AElement: TGpElement): Boolean;
function GpFocusNextElement(ADocument: TGpDocument; AForward: Boolean): Boolean;
// Trusted input dispatch (51): keyboard targets the focused element
// (else body); keydown default actions (insert/backspace/enter-submit)
// run in editable controls' ActivationBehavior.
function GpDispatchKeyEvent(ADocument: TGpDocument; const AInput: TGpKeyInput; AKeyDown: Boolean): Boolean;
function GpDispatchMouseEvent(ATarget: TGpElement; const AType: string;
  AButton: Integer = 0; AX: Double = 0; AY: Double = 0): Boolean;
function GpDispatchCompositionEvent(ADocument: TGpDocument;
  const AType, AData: string): Boolean;
// Drag and drop (51): drop is allowed only when dragover is canceled;
// GpDropOnElement then runs the drop event + editable text default.
function GpBeginDrag(ASource: TGpElement; ATransfer: TGpDataTransfer): Boolean;
function GpDispatchDragOver(ATarget: TGpElement; ATransfer: TGpDataTransfer): Boolean;
function GpDropOnElement(ATarget: TGpElement; ATransfer: TGpDataTransfer): Boolean;
procedure GpEndDrag(ASource: TGpElement; ATransfer: TGpDataTransfer);

// Script executor seam (50). GpExecuteDocumentScript returns Ok=False
// when no executor is installed; script errors never throw across it.
procedure GpSetDocumentScriptExecutor(ADocument: TGpDocument; const AExecutor: TGpScriptExecutor);
function ShadowRootOfNode(N: TGpNode): TGpShadowRoot; // engine access, including closed roots
function GpDocumentScriptExecutor(ADocument: TGpDocument): TGpScriptExecutor;
function GpExecuteDocumentScript(ADocument: TGpDocument; const ASource, ABaseUrl: string): TGpScriptResult;
// @import resolver setter (the ImportResolver property is the read side).
procedure GpSetDocumentImportResolver(ADocument: TGpDocument; const AResolver: TGpImportResolver);
// Loaded <link rel=stylesheet> text storage (50), read by EnsureStyleSheets.
procedure GpSetElementSheetText(AElement: TGpElement; const AText: string; const AUrl: string = '');
function GpElementSheetText(AElement: TGpElement): string;
function GpElementSheetLoaded(AElement: TGpElement): Boolean;
function GpSvgHref(const AElement: TGpElement): string;
function GpSvgResourceUrl(const AElement: TGpElement; const AHref: string; out AId: string): string;
function GpSvgReference(const AElement: TGpElement; const AHref: string): TGpElement;
// Viewport hooks + layout-synced scroll metrics (52).
procedure GpSetDocumentViewportHooks(ADocument: TGpDocument;
  const AScrollIntoView: TGpScrollIntoViewHook;
  const AElementFromPoint: TGpElementFromPointHook;
  const AElementsFromPoint: TGpElementsFromPointHook);
function GpSetElementScrollMetrics(AElement: TGpElement; AClientW, AClientH, AScrollW, AScrollH: Double;
  ACanScrollX: Boolean = True; ACanScrollY: Boolean = True; AClampOffsets: Boolean = False): Boolean;
// Geometry hooks (64.c): per-element box rects + caret hit test (52).
procedure GpSetDocumentGeometryHooks(ADocument: TGpDocument;
  const AElementRects: TGpElementRectsHook;
  const ACaretHit: TGpCaretHitHook; const AEnsureLayout: TProc = nil);

implementation

uses
  System.SyncObjs,
  Gp.Css, // selector engine + declaration parser; Gp.Css interface uses Gp.Dom (implementation-level cycle)
  Gp.CssTypedOM, // CSS Typed OM value types + StylePropertyMap (W5: interface uses Gp.Dom)
  Gp.Style, // computed style for getComputedStyle (29.e)
  Gp.Html.TreeBuilder, // direct Dom building for Parse/fragment parsing (PLAN 23.g)
  Gp.Url, // URL resolution for reflected href/src and document baseURI (26.b/26.c)
  Gp.Dom.HtmlElements, // TGpHTML* element classes + tag factory (26.d: interface uses Gp.Dom)
  Gp.Dom.Markup; // Sanitizer for setHTML/parseHTML (W2: interface uses Gp.Dom)

// ---------- mutation observation ----------

var
  GMutationObservers: TArray<TGpMutationObserver> = nil;
  GMutationSerial: UInt64 = 0; // bumped on any mutation; invalidates live-collection snapshots
  GImageGeneration: Int64 = 0;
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
  Result := Gp.EventLoop.GpDefaultEventLoop;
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
    if N is TGpShadowRoot then
      N := TGpShadowRoot(N).Host
    else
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

// ---------- mutation and slot notification ----------

type
  TGpDomNotification = class(TInterfacedObject)
    EventLoop: TGpEventLoop;
    Delivering: Boolean;
    Observers: TArray<IGpMutationDeliveryState>;
    Slots: TArray<TGpElement>;
    destructor Destroy; override;
    procedure Deliver;
  end;

var
  GDomNotifications: TArray<TGpDomNotification>; // owned by queued callbacks

destructor TGpDomNotification.Destroy;
begin
  for var I := 0 to High(GDomNotifications) do
    if GDomNotifications[I] = Self then
    begin
      Delete(GDomNotifications, I, 1);
      Break;
    end;
  inherited Destroy;
end;

procedure TGpDomNotification.Deliver;
begin
  Delivering := True;
  for var State in Observers do
    if State.Alive then
      TGpMutationObserver(State.Observer).DeliverPendingRecords;
  for var I := 0 to High(Slots) do
  begin
    var Slot := Slots[I];
    if Slot = nil then
      Continue;
    var Event := TGpEvent.Create('slotchange', True);
    try
      Event.MarkTrusted;
      Slot.DispatchEvent(Event);
    finally
      Event.Free;
    end;
  end;
end;

function PendingDomNotification(ALoop: TGpEventLoop): TGpDomNotification;
begin
  if ALoop = nil then
    ALoop := GpDefaultEventLoop;
  for var Batch in GDomNotifications do
    if not Batch.Delivering and (Batch.EventLoop = ALoop) then
      Exit(Batch);
  var Batch := TGpDomNotification.Create;
  var Lifetime: IInterface := Batch;
  Batch.EventLoop := ALoop;
  GDomNotifications := GDomNotifications + [Batch];
  ALoop.QueueMicrotask(
    procedure
    begin
      if Lifetime <> nil then
        Batch.Deliver;
    end);
  Result := Batch;
end;

// ---------- shadow slots ----------
// Assignment is recomputed on demand (find-a-slot / find-slottables) and
// refreshed after mutations by comparing each slot's assigned list with its
// cached list; a change signals the slot for the next microtask checkpoint.

var
  GSlotHosts: TArray<TGpElement> = nil; // hosts queued for assignment refresh
  GSlotRefreshRunning: Boolean = False;
  GSlotSuppressDepth: Integer = 0;

procedure SignalSlot(ASlot: TGpElement);
begin
  var Loop: TGpEventLoop := nil;
  var Document := ASlot.OwnerDocument;
  if Document <> nil then
    Loop := Document.FSlotEventLoop;
  var Batch := PendingDomNotification(Loop);
  for var Slot in Batch.Slots do
    if Slot = ASlot then
      Exit;
  Batch.Slots := Batch.Slots + [ASlot];
end;

function IsSlotElementNode(N: TGpNode): Boolean;
begin
  // `is TGpElement` matters: plain TGpNode objects with element kind exist
  // (tests construct them), and TGpElement-only fields must not be read
  // through them.
  Result := (N <> nil) and (N is TGpElement) and
    not TGpElement(N).FExplicitNullNamespace and
    ((N.NamespaceURI = '') or (N.NamespaceURI = 'http://www.w3.org/1999/xhtml')) and
    (N.LocalName = 'slot');
end;

function ShadowRootOfNode(N: TGpNode): TGpShadowRoot;
begin
  Result := nil;
  if N is TGpElement then
    Result := TGpElement(N).FShadowRoot;
end;

function SlotNameOf(N: TGpNode): string;
begin
  Result := TGpElement(N).GetAttributeNS('', 'name');
end;

function IsSlottableNode(N: TGpNode): Boolean;
begin
  Result := (N <> nil) and (N.Kind in [gpNodeElement, gpNodeText, gpNodeCData]);
end;

function SlottableNameOf(N: TGpNode): string;
begin
  Result := '';
  if N is TGpElement then
    Result := TGpElement(N).GetAttributeNS('', 'slot');
end;

function NodeListContains(const AList: TGpNodeList; const ANode: TGpNode): Boolean;
begin
  for var X in AList do
    if X = ANode then
      Exit(True);
  Result := False;
end;

procedure ForgetManualSlot(ANode: TGpNode);
begin
  var Slot := ANode.FManualSlot;
  if Slot = nil then
    Exit;
  ANode.FManualSlot := nil;
  for var I := 0 to High(Slot.FManualAssignedNodes) do
    if Slot.FManualAssignedNodes[I] = ANode then
    begin
      Delete(Slot.FManualAssignedNodes, I, 1);
      Exit;
    end;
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
    if (ANode.FManualSlot <> nil) and (ANode.FManualSlot.Root = SR) then
      Result := ANode.FManualSlot;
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
    var Count := 0;
    for var Child in ASlot.ChildNodes do
      if IsSlottableNode(Child) then
      begin
        L[Count] := Child;
        Inc(Count);
      end;
    SetLength(L, Count);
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
      S.FAssignedNodes := NewList;
      SignalSlot(S);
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
  SetupCommon(AEventLoop);
end;

constructor TGpMutationObserver.Create(ACallback: TGpMutationCallbackList; AEventLoop: TGpEventLoop);
begin
  inherited Create;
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
begin
  if FDeliveryScheduled then
    Exit;
  FDeliveryScheduled := True;
  var Batch := PendingDomNotification(FEventLoop);
  for var State in Batch.Observers do
    if State = FDeliveryState then
      Exit;
  Batch.Observers := Batch.Observers + [FDeliveryState];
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
  R := Default(TGpMutationRecord);
  R.MutationType := gpMutationChildList;
  R.Target := ATarget;
  R.AddedNodes := Copy(AAdded);
  R.RemovedNodes := Copy(ARemoved);
  R.PreviousSibling := APrev;
  R.NextSibling := ANext;
  Result := QueueMutationRecord(R);
  if ATarget.Root is TGpShadowRoot then
  begin
    if IsSlotElementNode(ATarget) and (FindSlottablesForSlot(TGpElement(ATarget)) = nil) then
      SignalSlot(TGpElement(ATarget));
    var RemovedSlots: TArray<TGpElement> := nil;
    for var Removed in ARemoved do
    begin
      if IsSlotElementNode(Removed) then
        RemovedSlots := RemovedSlots + [TGpElement(Removed)];
      CollectSlotElements(Removed, RemovedSlots);
    end;
    for var Slot in RemovedSlots do
      if Slot.FAssignedNodes <> nil then
      begin
        Slot.FAssignedNodes := nil;
        SignalSlot(Slot);
      end;
  end;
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

procedure EmitAttribute(const ATarget: TGpNode; const AName, AOldValue: string; AHasOldValue: Boolean;
  const ANamespace: string = '');
var
  R: TGpMutationRecord;
begin
  BumpMutation;
  if ATarget.FDestroying then
    Exit;
  R := Default(TGpMutationRecord);
  R.MutationType := gpMutationAttributes;
  R.Target := ATarget;
  R.AttributeName := LowerCase(AName);
  R.AttributeNamespace := ANamespace;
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
  R := Default(TGpMutationRecord);
  R.MutationType := gpMutationCharacterData;
  R.Target := ATarget;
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

function ElementMatchesListScope(const E: TGpElement; const Sels: TGpCssSelectorList;
  const AScope: TGpElement; const AShadowHost: TGpElement = nil): Boolean; inline;
begin
  Result := (E <> nil) and (System.Length(Sels) > 0) and TGpCss.MatchesListScope(E, Sels, AScope, AShadowHost);
end;

function ElementMatchesList(const E: TGpElement; const Sels: TGpCssSelectorList): Boolean; inline;
begin
  // matches() semantics: the scoping root (:scope) is the element itself.
  Result := ElementMatchesListScope(E, Sels, E);
end;

function ElementMatches(const E: TGpElement; const Selector: string): Boolean;
begin
  Result := ElementMatchesList(E, TGpCss.ParseSelectorList(Selector));
end;

// The :scope element for a query rooted at ARoot (31.c): the root itself
// for elements, the document element for documents, the fragment's
// context element (template/shadow host) for fragments; nil otherwise
// (a hostless fragment's :scope cannot be an element here — staged).
function ScopeElementFor(const ARoot: TGpNode): TGpElement;
begin
  Result := nil;
  if ARoot = nil then
    Exit;
  if ARoot.Kind = gpNodeElement then
    Exit(TGpElement(ARoot));
  if ARoot.Kind = gpNodeDocument then
    Exit(TGpDocument(ARoot).DocumentElement);
  if ARoot.Kind = gpNodeDocumentFragment then
  begin
    var Ctx := TGpDocumentFragment(ARoot).FContextElement;
    if (Ctx <> nil) and (Ctx.Kind = gpNodeElement) then
      Exit(TGpElement(Ctx));
  end;
end;

function QueryShadowHost(ARoot: TGpNode): TGpElement;
begin
  Result := nil;
  if ARoot <> nil then
  begin
    var R := ARoot.Root;
    if R is TGpShadowRoot then
      Result := TGpShadowRoot(R).Host;
  end;
end;

// pre-order; includes Root itself when it is an element
procedure CollectMatchesList(const Root: TGpNode; const Sels: TGpCssSelectorList;
  const Results: TList<TGpElement>; const AScope, AShadowHost: TGpElement);
begin
  if Root = nil then
    Exit;
  if (Root.Kind = gpNodeElement) and ElementMatchesListScope(TGpElement(Root), Sels, AScope, AShadowHost) then
    Results.Add(TGpElement(Root));
  for var C in Root.ChildNodes do
    CollectMatchesList(C, Sels, Results, AScope, AShadowHost);
end;

function FirstMatchList(const Root: TGpNode; const Sels: TGpCssSelectorList;
  const AScope, AShadowHost: TGpElement): TGpElement;
begin
  Result := nil;
  if Root = nil then
    Exit;
  if (Root.Kind = gpNodeElement) and ElementMatchesListScope(TGpElement(Root), Sels, AScope, AShadowHost) then
    Exit(TGpElement(Root));
  for var C in Root.ChildNodes do
  begin
    Result := FirstMatchList(C, Sels, AScope, AShadowHost);
    if Result <> nil then
      Exit;
  end;
end;

// descendants of ARoot only (ARoot excluded), as Element.querySelectorAll
function DescendantMatches(const ARoot: TGpNode; const Selector: string): TGpElementList;
var
  Sels: TGpCssSelectorList;
  L: TList<TGpElement>;
  Scope: TGpElement;
begin
  Result := nil;
  Sels := TGpCss.ParseSelectorList(Selector);
  if (ARoot = nil) or (System.Length(Sels) = 0) then
    Exit;
  Scope := ScopeElementFor(ARoot);
  var ShadowHost := QueryShadowHost(ARoot);
  L := TList<TGpElement>.Create;
  try
    for var C in ARoot.ChildNodes do
      CollectMatchesList(C, Sels, L, Scope, ShadowHost);
    Result := L.ToArray;
  finally
    L.Free;
  end;
end;

function FirstDescendantMatch(const ARoot: TGpNode; const Selector: string): TGpElement;
var
  Sels: TGpCssSelectorList;
  Scope: TGpElement;
begin
  Result := nil;
  Sels := TGpCss.ParseSelectorList(Selector);
  if (ARoot = nil) or (System.Length(Sels) = 0) then
    Exit;
  Scope := ScopeElementFor(ARoot);
  var ShadowHost := QueryShadowHost(ARoot);
  for var C in ARoot.ChildNodes do
  begin
    Result := FirstMatchList(C, Sels, Scope, ShadowHost);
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
// Descendants of ARoot (not ARoot itself) in tree order matching APredicate.
procedure CollectByPredicate(const ARoot: TGpNode; const APredicate: TGpElementPredicate;
  var Results: TGpElementList);
var
  C: TGpNode;
begin
  for C in ARoot.ChildNodes do
  begin
    if (C.Kind = gpNodeElement) and APredicate(TGpElement(C)) then
    begin
      SetLength(Results, System.Length(Results) + 1);
      Results[High(Results)] := TGpElement(C);
    end;
    CollectByPredicate(C, APredicate, Results);
  end;
end;

constructor TGpHTMLCollection.CreateByPredicate(ARoot: TGpNode; const APredicate: TGpElementPredicate);
begin
  CreateChildren(ARoot);
  FMode := gpHTMLCollectByPredicate;
  FPredicate := APredicate;
end;

function HasNamedItemName(E: TGpElement): Boolean;
const
  // HTML elements whose `name` participates in HTMLCollection named lookup.
  Names: array[0..13] of string = ('a', 'button', 'embed', 'form', 'frame',
    'frameset', 'iframe', 'img', 'input', 'map', 'meta', 'object', 'select', 'textarea');
begin
  Result := False;
  if (E.FNamespaceURI <> '') and (E.FNamespaceURI <> 'http://www.w3.org/1999/xhtml') then
    Exit;
  for var N in Names do
    if SameText(E.LocalName, N) then
      Exit(True);
end;

function TGpHTMLCollection.NamedItem(const AName: string): TGpElement;
var
  Snapshot: TGpElementList;
begin
  if AName = '' then
    Exit(nil);
  Snapshot := EnsureSnapshot;
  for var E in Snapshot do
    if E.Id = AName then
      Exit(E);
  for var E in Snapshot do
    if HasNamedItemName(E) and (E.GetAttributeOrDefault('name', '') = AName) then
      Exit(E);
  Result := nil;
end;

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
end;

constructor TGpHTMLCollection.CreateByTagName(ARoot: TGpNode; const ATagName: string);
begin
  CreateChildren(ARoot);
  FMode := gpHTMLCollectByTagName;
  FFilter := ATagName;
end;

class function TGpHTMLCollection.CreateByClassName(ARoot: TGpNode; const AClassName: string): TGpHTMLCollection;
begin
  Result := CreateChildren(ARoot);
  Result.FMode := gpHTMLCollectByClassName;
  Result.FFilter := AClassName;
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
    gpHTMLCollectByPredicate:
      CollectByPredicate(FRoot, FPredicate, Result);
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
  ForgetManualSlot(Self);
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
  if (ANode.Kind = gpNodeAttribute) or (FKind = gpNodeAttribute) then
    Exit(nil); // HierarchyRequestError (staged as nil): Attr never has a parent or children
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

procedure TGpNode.DiscardChild(ANode: TGpNode);
var
  I: Integer;
  Prev, Next: TGpNode;
begin
  I := BaseChildIndex(ANode);
  if I < 0 then
    Exit;
  Prev := PrevSiblingOf(ANode);
  Next := NextSiblingOf(ANode);
  BaseRemoveChildAt(I);
  if EmitChildListMulti(Self, nil, [ANode], Prev, Next) = 0 then
    ANode.Free
  else
    RetainDetachedNodes([ANode]);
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
  if (ANode.Kind = gpNodeAttribute) or (FKind = gpNodeAttribute) then
    Exit(nil); // HierarchyRequestError (staged as nil)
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
  if FKind = gpNodeAttribute then
  begin
    TGpAttr(Self).Value := AValue;
    Exit;
  end;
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

function SerializeNodeHTML(N: TGpNode; const AChildrenOnly: Boolean;
  const ARawTextParent: Boolean = False; ASerializableShadowRoots: Boolean = False;
  const AShadowRoots: TArray<TGpShadowRoot> = nil): string;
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
  var SR := ShadowRootOfNode(N);
  var IncludeShadow := (SR <> nil) and ASerializableShadowRoots and SR.Serializable;
  if SR <> nil then
    for var Selected in AShadowRoots do
      if Selected = SR then
      begin
        IncludeShadow := True;
        Break;
      end;
  if IncludeShadow then
  begin
    if SR.Mode = gpShadowOpen then
      ChildHTML := '<template shadowrootmode="open"'
    else
      ChildHTML := '<template shadowrootmode="closed"';
    if SR.DelegatesFocus then
      ChildHTML := ChildHTML + ' shadowrootdelegatesfocus=""';
    if SR.Serializable then
      ChildHTML := ChildHTML + ' shadowrootserializable=""';
    if SR.SlotAssignment = gpSlotAssignmentManual then
      ChildHTML := ChildHTML + ' shadowrootslotassignment="manual"';
    if SR.Clonable then
      ChildHTML := ChildHTML + ' shadowrootclonable=""';
    if SR.ReferenceTarget <> '' then
      ChildHTML := ChildHTML + ' shadowrootreferencetarget="' + EscapeAttrHTML(SR.ReferenceTarget) + '"';
    ChildHTML := ChildHTML + '>' +
      SerializeNodeHTML(SR, True, False, ASerializableShadowRoots, AShadowRoots) + '</template>';
  end;
  RawParent := (N.Kind = gpNodeElement) and IsHTMLSerializationNamespace(N.NamespaceURI) and
    (IsRawTextSerialization(N.Name) or
     (SameText(N.Name, 'noscript') and NodeScriptingEnabled(N)));
  var Container := N;
  if N is TGpTemplateElement then
    Container := TGpTemplateElement(N).Content;
  for C in Container.ChildNodes do
    ChildHTML := ChildHTML + SerializeNodeHTML(C, False, RawParent, ASerializableShadowRoots, AShadowRoots);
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
    gpNodeAttribute:
      Exit(''); // an Attr has no markup of its own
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
  begin
    ContextTagName := 'body';
    ContextNamespaceURI := 'http://www.w3.org/1999/xhtml';
    Scripting := NodeScriptingEnabled(Self);
  end;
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
        if Self is TGpElement then
          TGpElement(Result).FExplicitNullNamespace := TGpElement(Self).FExplicitNullNamespace;
        for var A in FAttributes do
        begin
          SetLength(Result.FAttributes, System.Length(Result.FAttributes) + 1);
          Result.FAttributes[High(Result.FAttributes)] :=
            TGpElement(Result).NewOwnedAttr(A.ToInit);
        end;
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
    gpNodeAttribute:
      Result := TGpAttr.CreateFromInit(TGpAttr(Self).ToInit); // caller-owned, detached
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
  var SR := ShadowRootOfNode(Self);
  if (SR <> nil) and SR.Clonable then
  begin
    var ClonedRoot := TGpElement(Result).AttachShadow(SR.Mode);
    ClonedRoot.FDeclarative := SR.FDeclarative;
    ClonedRoot.FClonable := True;
    ClonedRoot.FSerializable := SR.FSerializable;
    ClonedRoot.FDelegatesFocus := SR.FDelegatesFocus;
    ClonedRoot.FSlotAssignment := SR.FSlotAssignment;
    ClonedRoot.FReferenceTarget := SR.FReferenceTarget;
    for var C in SR.ChildNodes do
      ClonedRoot.AppendChild(C.Clone(ADeep));
  end;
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
  if FKind = gpNodeAttribute then
    Exit(FData);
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
  if Self is TGpShadowRoot then
  begin
    if (AEvent <> nil) and (AEvent.Composed or
      ((AEvent.Target is TGpNode) and (TGpNode(AEvent.Target).Root <> Self))) then
      Exit(TGpShadowRoot(Self).Host);
    Exit(nil);
  end;
  Result := FindSlotForNode(Self, False);
  if Result = nil then
    Result := Parent;
end;

function GpUsesHtmlNamespace(const AElement: TGpElement): Boolean;
begin
  Result := not AElement.FExplicitNullNamespace and
    IsHTMLSerializationNamespace(AElement.NamespaceURI);
end;

function TGpNode.ClosedEventRoots: TArray<TObject>;
begin
  Result := nil;
  var R := Root;
  while R is TGpShadowRoot do
  begin
    var SR := TGpShadowRoot(R);
    if SR.Mode = gpShadowClosed then
      Result := Result + [SR];
    if SR.Host = nil then
      Break;
    R := SR.Host.Root;
  end;
end;

function TGpNode.WindowEventTarget: TGpEventTarget;
begin
  Result := nil;
  if Kind = gpNodeDocument then
    Result := TGpDocument(Self).WindowTarget;
end;

function TGpNode.AdjustEventTarget(ATarget: TObject): TObject;
var
  N, R, Observer: TGpNode;
begin
  // 28.c retargeting: while the target lives in a shadow tree other than
  // this node's tree, replace it with that tree's host.
  Result := ATarget;
  if not (ATarget is TGpNode) then
    Exit;
  N := TGpNode(ATarget);
  while N <> nil do
  begin
    R := N.Root;
    if not (R is TGpShadowRoot) then
      Break;
    Observer := Root;
    while (Observer <> R) and (Observer is TGpShadowRoot) do
    begin
      var Host := TGpShadowRoot(Observer).Host;
      if Host = nil then
        Break;
      Observer := Host.Root;
    end;
    if Observer = R then
      Break;
    N := TGpShadowRoot(R).Host;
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
  if (Kind = gpNodeAttribute) and (TGpAttr(Self).FOwnerElement <> nil) then
    Exit(TGpAttr(Self).FOwnerElement.OwnerDocument);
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

// ---------- setHTML / sanitizer glue (W2) ----------

function ResolveSanitizer(ASanitizer: TObject): TGpSanitizer;
begin
  if ASanitizer is TGpSanitizer then
    Result := TGpSanitizer(ASanitizer)
  else
    Result := GpDefaultSanitizer;
end;

procedure SetHTMLInto(ATarget: TGpNode; AContext: TGpElement; const AHtml: string;
  ASanitizer: TGpSanitizer; ASafe: Boolean);
var
  Fragment: TGpDocumentFragment;
  TagName, NamespaceURI, Encoding: string;
begin
  if ATarget is TGpTemplateElement then
    ATarget := TGpTemplateElement(ATarget).Content;
  FragmentContextFor(AContext, TagName, NamespaceURI, Encoding);
  Fragment := TGpHtmlTreeBuilder.BuildFragment(AHtml, TagName, NamespaceURI, Encoding,
    NodeScriptingEnabled(AContext));
  try
    SetOwnerDocumentRecursive(Fragment, nil);
    if ASanitizer <> nil then
      ASanitizer.Sanitize(Fragment, ASafe);
    TGpHtmlTreeBuilder.ActivateDeclarativeShadowRoots(Fragment);
    SlotRefreshBegin;
    try
      ATarget.Clear;
      while Fragment.FirstChild <> nil do
      begin
        var Moved := ATarget.AppendChild(Fragment.FirstChild);
        SetOwnerDocumentRecursive(Moved, RootOwnerDocument(ATarget));
      end;
    finally
      SlotRefreshEnd;
    end;
  finally
    Fragment.Free;
  end;
end;

// ---------- Node interface + ParentNode/ChildNode mixins (W1) ----------

const
  XmlNamespace = 'http://www.w3.org/XML/1998/namespace';
  XmlnsNamespace = 'http://www.w3.org/2000/xmlns/';

function TGpNode.GetNodeType: Integer;
begin
  case FKind of
    gpNodeElement: Result := GP_ELEMENT_NODE;
    gpNodeAttribute: Result := GP_ATTRIBUTE_NODE;
    gpNodeText: Result := GP_TEXT_NODE;
    gpNodeCData: Result := GP_CDATA_SECTION_NODE;
    gpNodeProcessingInstruction: Result := GP_PROCESSING_INSTRUCTION_NODE;
    gpNodeComment: Result := GP_COMMENT_NODE;
    gpNodeDocument: Result := GP_DOCUMENT_NODE;
    gpNodeDocumentType: Result := GP_DOCUMENT_TYPE_NODE;
    gpNodeDocumentFragment: Result := GP_DOCUMENT_FRAGMENT_NODE;
  else
    Result := 0;
  end;
end;

function TGpNode.GetNodeName: string;
begin
  case FKind of
    // HTML-namespace elements report the uppercased qualified name
    // (TagName keeps the stored case; see webidl/MAPPING.md).
    gpNodeElement:
      if IsHTMLSerializationNamespace(FNamespaceURI) then
        Result := AnsiUpperCase(FName)
      else
        Result := FName;
    gpNodeText: Result := '#text';
    gpNodeCData: Result := '#cdata-section';
    gpNodeComment: Result := '#comment';
    gpNodeDocument: Result := '#document';
    gpNodeDocumentFragment: Result := '#document-fragment';
  else
    Result := FName; // attribute qualified name, doctype name, PI target
  end;
end;

function TGpNode.GetNodeBaseURI: string;
var
  D: TGpDocument;
begin
  if FKind = gpNodeDocument then
    Exit(TGpDocument(Self).GetBaseURI);
  D := OwnerDocument;
  if D <> nil then
    Result := D.GetBaseURI
  else
    Result := 'about:blank';
end;

function TGpNode.GetRootNode(AComposed: Boolean): TGpNode;
begin
  Result := Self;
  while True do
  begin
    while Result.Parent <> nil do
      Result := Result.Parent;
    if AComposed and (Result is TGpShadowRoot) and (TGpShadowRoot(Result).Host <> nil) then
      Result := TGpShadowRoot(Result).Host
    else
      Exit;
  end;
end;

function TGpNode.GetIsConnected: Boolean;
begin
  Result := GetRootNode(True).Kind = gpNodeDocument;
end;

function TGpNode.GetNodeValue: string;
begin
  if FKind in [gpNodeAttribute, gpNodeText, gpNodeCData, gpNodeComment, gpNodeProcessingInstruction] then
    Result := FData
  else
    Result := '';
end;

procedure TGpNode.SetNodeValue(const AValue: string);
begin
  if FKind = gpNodeAttribute then
    TGpAttr(Self).Value := AValue
  else if FKind in [gpNodeText, gpNodeCData, gpNodeComment, gpNodeProcessingInstruction] then
    SetData(AValue);
end;

function TGpNode.GetAccessibleNode: TObject;
begin
  Result := nil;
end;

function TGpNode.HasChildNodes: Boolean;
begin
  Result := BaseChildCount > 0;
end;

function TGpNode.CloneNode(ADeep: Boolean): TGpNode;
begin
  Result := Clone(ADeep);
end;

function NodeLocateNamespace(ANode: TGpNode; const APrefix: string): string;
var
  E: TGpElement;
begin
  Result := '';
  if ANode = nil then
    Exit;
  case ANode.Kind of
    gpNodeElement:
      begin
        if APrefix = 'xml' then
          Exit(XmlNamespace);
        if APrefix = 'xmlns' then
          Exit(XmlnsNamespace);
        E := TGpElement(ANode);
        if (E.FNamespaceURI <> '') and (E.FPrefix = APrefix) then
          Exit(E.FNamespaceURI);
        for var A in E.FAttributes do
          if (A.FNamespaceURI = XmlnsNamespace) and
             (((A.FPrefix = 'xmlns') and (A.FLocalName = APrefix)) or
              ((APrefix = '') and (A.FPrefix = '') and (A.FLocalName = 'xmlns'))) then
            Exit(A.FData);
        Result := NodeLocateNamespace(E.ParentElement, APrefix);
      end;
    gpNodeDocument:
      Result := NodeLocateNamespace(TGpDocument(ANode).DocumentElement, APrefix);
    gpNodeDocumentType, gpNodeDocumentFragment:
      Result := '';
    gpNodeAttribute:
      Result := NodeLocateNamespace(TGpAttr(ANode).OwnerElement, APrefix);
  else
    Result := NodeLocateNamespace(ANode.ParentElement, APrefix);
  end;
end;

function ElementLocatePrefix(E: TGpElement; const ANamespaceURI: string): string;
begin
  while E <> nil do
  begin
    if (E.FNamespaceURI = ANamespaceURI) and (E.FPrefix <> '') then
      Exit(E.FPrefix);
    for var A in E.FAttributes do
      if (A.FPrefix = 'xmlns') and (A.FData = ANamespaceURI) then
        Exit(A.FLocalName);
    E := E.ParentElement;
  end;
  Result := '';
end;

function TGpNode.LookupPrefix(const ANamespaceURI: string): string;
begin
  if ANamespaceURI = '' then
    Exit('');
  case FKind of
    gpNodeElement: Result := ElementLocatePrefix(TGpElement(Self), ANamespaceURI);
    gpNodeDocument: Result := ElementLocatePrefix(TGpDocument(Self).DocumentElement, ANamespaceURI);
    gpNodeDocumentType, gpNodeDocumentFragment: Result := '';
    gpNodeAttribute: Result := ElementLocatePrefix(TGpAttr(Self).OwnerElement, ANamespaceURI);
  else
    Result := ElementLocatePrefix(ParentElement, ANamespaceURI);
  end;
end;

function TGpNode.LookupNamespaceURI(const APrefix: string): string;
begin
  Result := NodeLocateNamespace(Self, APrefix);
end;

function TGpNode.IsDefaultNamespace(const ANamespaceURI: string): Boolean;
begin
  Result := NodeLocateNamespace(Self, '') = ANamespaceURI;
end;

function TGpNode.GetFirstElementChild: TGpElement;
var
  I: Integer;
begin
  for I := 0 to BaseChildCount - 1 do
    if (BaseChild(I) as TGpNode).Kind = gpNodeElement then
      Exit(TGpElement(BaseChild(I)));
  Result := nil;
end;

function TGpNode.GetLastElementChild: TGpElement;
var
  I: Integer;
begin
  for I := BaseChildCount - 1 downto 0 do
    if (BaseChild(I) as TGpNode).Kind = gpNodeElement then
      Exit(TGpElement(BaseChild(I)));
  Result := nil;
end;

function TGpNode.GetChildElementCount: Integer;
var
  I: Integer;
begin
  Result := 0;
  for I := 0 to BaseChildCount - 1 do
    if (BaseChild(I) as TGpNode).Kind = gpNodeElement then
      Inc(Result);
end;

procedure TGpNode.ReplaceChildren(const ANodes: TArray<TGpNode>);
begin
  // Detach the new nodes first so Clear cannot free one of them.
  for var N in ANodes do
    if (N <> nil) and (N.Parent <> nil) then
      N.Parent.RemoveChild(N);
  Clear;
  for var N in ANodes do
    if N <> nil then
      AppendChild(N);
end;

function TGpNode.MoveBefore(ANode, AChild: TGpNode): TGpNode;
begin
  Result := InsertBefore(ANode, AChild);
end;

function NodeInList(ANode: TGpNode; const ANodes: TArray<TGpNode>): Boolean;
begin
  for var N in ANodes do
    if N = ANode then
      Exit(True);
  Result := False;
end;

procedure TGpNode.Before(const ANodes: TArray<TGpNode>);
var
  P: TGpNode;
begin
  P := Parent;
  if P = nil then
    Exit;
  for var N in ANodes do
    if (N <> nil) and (N <> Self) then
      P.InsertBefore(N, Self);
end;

procedure TGpNode.After(const ANodes: TArray<TGpNode>);
var
  P, Ref: TGpNode;
begin
  P := Parent;
  if P = nil then
    Exit;
  Ref := NextSibling;
  while (Ref <> nil) and NodeInList(Ref, ANodes) do
    Ref := Ref.NextSibling;
  for var N in ANodes do
    if (N <> nil) and (N <> Self) then
      P.InsertBefore(N, Ref);
end;

function TGpNode.GetPreviousElementSibling: TGpElement;
var
  N: TGpNode;
begin
  N := PreviousSibling;
  while (N <> nil) and (N.Kind <> gpNodeElement) do
    N := N.PreviousSibling;
  Result := TGpElement(N);
end;

function TGpNode.GetNextElementSibling: TGpElement;
var
  N: TGpNode;
begin
  N := NextSibling;
  while (N <> nil) and (N.Kind <> gpNodeElement) do
    N := N.NextSibling;
  Result := TGpElement(N);
end;

// ---------- CharacterData / Text (W1) ----------

function TGpCharacterData.GetLength: Integer;
begin
  Result := System.Length(FData);
end;

function TGpCharacterData.SubstringData(AOffset, ACount: Integer): string;
begin
  if (AOffset < 0) or (AOffset > System.Length(FData)) or (ACount < 0) then
    Exit('');
  Result := Copy(FData, AOffset + 1, ACount);
end;

procedure TGpCharacterData.ReplaceData(AOffset, ACount: Integer; const AData: string);
var
  Len: Integer;
begin
  Len := System.Length(FData);
  if (AOffset < 0) or (AOffset > Len) or (ACount < 0) then
    Exit;
  if AOffset + ACount > Len then
    ACount := Len - AOffset;
  SetData(Copy(FData, 1, AOffset) + AData + Copy(FData, AOffset + ACount + 1, MaxInt));
end;

procedure TGpCharacterData.AppendData(const AData: string);
begin
  ReplaceData(System.Length(FData), 0, AData);
end;

procedure TGpCharacterData.InsertData(AOffset: Integer; const AData: string);
begin
  ReplaceData(AOffset, 0, AData);
end;

procedure TGpCharacterData.DeleteData(AOffset, ACount: Integer);
begin
  ReplaceData(AOffset, ACount, '');
end;

function TGpText.GetWholeText: string;
var
  First, N: TGpNode;
begin
  First := Self;
  while (First.PreviousSibling <> nil) and
    (First.PreviousSibling.Kind in [gpNodeText, gpNodeCData]) do
    First := First.PreviousSibling;
  Result := '';
  N := First;
  while (N <> nil) and (N.Kind in [gpNodeText, gpNodeCData]) do
  begin
    Result := Result + N.FData;
    N := N.NextSibling;
  end;
end;

function TGpText.SplitText(AOffset: Integer): TGpText;
begin
  if (AOffset < 0) or (AOffset > System.Length(FData)) then
    Exit(nil);
  Result := TGpText.Create(Copy(FData, AOffset + 1, MaxInt));
  Result.FOwnerDocument := OwnerDocument;
  if Parent <> nil then
    Parent.InsertBefore(Result, NextSibling);
  SetData(Copy(FData, 1, AOffset));
end;

// ---------- TreeWalker + NodeIterator ----------

function NodeKindShowBit(AKind: TGpNodeKind): Cardinal;
begin
  case AKind of
    gpNodeElement: Result := GP_SHOW_ELEMENT;
    gpNodeAttribute: Result := GP_SHOW_ATTRIBUTE;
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
  if FDetached or (FRoot = nil) then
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
  if FDetached or (FRoot = nil) then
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
  // Deactivate: NextNode/PreviousNode return nil afterwards (W2). The spec
  // throws; no exceptions cross this API.
  FDetached := True;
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
  Result := Default(TGpRangePoint);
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

function TGpAbstractRange.GetStartContainer: TGpNode;
begin
  Result := FStart.Node;
end;

function TGpAbstractRange.GetStartOffset: Integer;
begin
  Result := FStart.Offset;
end;

function TGpAbstractRange.GetEndContainer: TGpNode;
begin
  Result := FEnd.Node;
end;

function TGpAbstractRange.GetEndOffset: Integer;
begin
  Result := FEnd.Offset;
end;

function TGpAbstractRange.GetCollapsed: Boolean;
begin
  Result := (FStart.Node = FEnd.Node) and (FStart.Offset = FEnd.Offset);
end;

constructor TGpStaticRange.Create(AStartContainer: TGpNode; AStartOffset: Integer;
  AEndContainer: TGpNode; AEndOffset: Integer);
begin
  inherited Create;
  FStart.Node := AStartContainer;
  FStart.Offset := AStartOffset;
  FEnd.Node := AEndContainer;
  FEnd.Offset := AEndOffset;
end;

function ElementViewportRects(ADocument: TGpDocument;
  AElement: TGpElement): TArray<TGpRectF>;
begin
  // Per-box viewport rects via the attached viewport (52/64.c); empty when
  // no viewport is attached or the element has no box. Repo rect semantics
  // apply: width excludes borders unless box-sizing:border-box, height
  // includes them (Gp.Layout).
  Result := nil;
  if (ADocument = nil) or (AElement = nil) or
     not Assigned(ADocument.FElementRectsHook) then
    Exit;
  Result := ADocument.FElementRectsHook(AElement);
end;

function UnionViewportRects(const ARects: TArray<TGpRectF>;
  out ARect: TGpRectF): Boolean;
var
  I: Integer;
begin
  Result := False;
  ARect := TGpRectF.Create(0, 0, 0, 0);
  if Length(ARects) = 0 then
    Exit;
  ARect := ARects[0];
  Result := True;
  for I := 1 to High(ARects) do
  begin
    if ARects[I].Left < ARect.Left then
      ARect.Left := ARects[I].Left;
    if ARects[I].Top < ARect.Top then
      ARect.Top := ARects[I].Top;
    if ARects[I].Right > ARect.Right then
      ARect.Width := ARects[I].Right - ARect.Left;
    if ARects[I].Bottom > ARect.Bottom then
      ARect.Height := ARects[I].Bottom - ARect.Top;
  end;
end;

function TGpRange.GetClientRects: TGpDOMRectList;
begin
  // Staged: nil until layout provides boxes (52). Range-to-box geometry
  // needs the 39.e selection mapping (W6/52); baselined in 64.c.
  Result := nil;
end;

function TGpRange.GetBoundingClientRect: TGpDOMRect;
begin
  // Staged: nil until layout provides boxes (52). Range-to-box geometry
  // needs the 39.e selection mapping (W6/52); baselined in 64.c.
  Result := nil;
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
  // Legacy (removed from the DOM spec): no detached-range behavior is
  // defined; stays a no-op (64.c).
end;

// ---------- TGpSelection (39.e staged) ----------

constructor TGpSelection.Create(ADocument: TGpDocument);
begin
  inherited Create;
  FDocument := ADocument;
end;

destructor TGpSelection.Destroy;
begin
  RemoveAllRanges;
  inherited Destroy;
end;

function TGpSelection.NewRange: TGpRange;
begin
  if FDocument <> nil then
    Result := FDocument.CreateRange
  else
    Result := TGpRange.Create(nil);
end;

function TGpSelection.GetRangeCount: Integer;
begin
  Result := Length(FRanges);
end;

function TGpSelection.GetAnchorNode: TGpNode;
begin
  Result := nil;
  if Length(FRanges) > 0 then
    Result := FRanges[0].StartContainer;
end;

function TGpSelection.GetAnchorOffset: Integer;
begin
  Result := 0;
  if Length(FRanges) > 0 then
    Result := FRanges[0].StartOffset;
end;

function TGpSelection.GetFocusNode: TGpNode;
begin
  Result := nil;
  if Length(FRanges) > 0 then
    Result := FRanges[0].EndContainer;
end;

function TGpSelection.GetFocusOffset: Integer;
begin
  Result := 0;
  if Length(FRanges) > 0 then
    Result := FRanges[0].EndOffset;
end;

function TGpSelection.GetIsCollapsed: Boolean;
begin
  Result := (Length(FRanges) = 0) or FRanges[0].Collapsed;
end;

procedure TGpSelection.AddRange(ARange: TGpRange);
var
  I: Integer;
begin
  if ARange = nil then Exit;
  for I := 0 to High(FRanges) do
    if FRanges[I] = ARange then
      Exit;
  SetLength(FRanges, Length(FRanges) + 1);
  FRanges[High(FRanges)] := ARange;
end;

function TGpSelection.GetRangeAt(AIndex: Integer): TGpRange;
begin
  Result := nil;
  if (AIndex >= 0) and (AIndex < Length(FRanges)) then
    Result := FRanges[AIndex];
end;

procedure TGpSelection.RemoveAllRanges;
var
  I: Integer;
begin
  for I := 0 to High(FRanges) do
    FRanges[I].Free;
  FRanges := nil;
end;

procedure TGpSelection.RemoveRange(ARange: TGpRange);
var
  I, J: Integer;
begin
  if ARange = nil then Exit;
  for I := 0 to High(FRanges) do
    if FRanges[I] = ARange then
    begin
      ARange.Free;
      for J := I to Length(FRanges) - 2 do
        FRanges[J] := FRanges[J + 1];
      SetLength(FRanges, Length(FRanges) - 1);
      Exit;
    end;
end;

procedure TGpSelection.Collapse(ANode: TGpNode; AOffset: Integer);
var
  R: TGpRange;
begin
  RemoveAllRanges;
  if ANode = nil then Exit;
  R := NewRange;
  R.SetStart(ANode, AOffset);
  R.SetEnd(ANode, AOffset);
  AddRange(R);
end;

procedure TGpSelection.CollapseToStart;
begin
  if Length(FRanges) > 0 then
    FRanges[0].Collapse(True);
end;

procedure TGpSelection.CollapseToEnd;
begin
  if Length(FRanges) > 0 then
    FRanges[0].Collapse(False);
end;

procedure TGpSelection.SetBaseAndExtent(AAnchorNode: TGpNode; AAnchorOffset: Integer;
  AFocusNode: TGpNode; AFocusOffset: Integer);
var
  R: TGpRange;
begin
  RemoveAllRanges;
  if (AAnchorNode = nil) or (AFocusNode = nil) then Exit;
  R := NewRange;
  R.SetStart(AAnchorNode, AAnchorOffset);
  R.SetEnd(AFocusNode, AFocusOffset);
  AddRange(R);
end;

procedure TGpSelection.SelectAll;
var
  R: TGpRange;
  Root: TGpNode;
begin
  RemoveAllRanges;
  if FDocument = nil then Exit;
  Root := FDocument.DocumentElement;
  if Root = nil then Exit;
  R := NewRange;
  R.SelectNodeContents(Root);
  AddRange(R);
end;

procedure TGpSelection.DeleteFromDocument;
begin
  if Length(FRanges) > 0 then
    FRanges[0].DeleteContents;
end;

function TGpSelection.ContainsNode(ANode: TGpNode; APartial: Boolean = False): Boolean;
begin
  Result := False;
  if Length(FRanges) > 0 then
    Result := FRanges[0].IntersectsNode(ANode);
end;

function TGpSelection.ToString: string;
begin
  Result := '';
  if Length(FRanges) > 0 then
    Result := FRanges[0].ToString;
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
  FExplicitNullNamespace := ANamespaceURI = '';
  SplitQualifiedName(ATagName, FPrefix, FLocalName);
end;

class function TGpElement.CreateForTag(const ATagName: string;
  const ANamespaceURI: string): TGpElement;
var
  IsHTML: Boolean;
begin
  if ANamespaceURI = 'http://www.w3.org/2000/svg' then
    Exit(TGpSvgElement.Create(ATagName, ANamespaceURI));
  if ANamespaceURI = 'http://www.w3.org/1998/Math/MathML' then
    Exit(TGpMathMLElement.Create(ATagName, ANamespaceURI));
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

function TGpSvgElement.OwnerSVGElement: TGpSvgElement;
begin
  var Ancestor := ParentElement;
  while Ancestor <> nil do
  begin
    if (Ancestor is TGpSvgElement) and (Ancestor.LocalName = 'svg') then
      Exit(TGpSvgElement(Ancestor));
    Ancestor := Ancestor.ParentElement;
  end;
  Result := nil;
end;

function TGpSvgElement.ViewportElement: TGpSvgElement;
begin
  var Ancestor := ParentElement;
  while Ancestor <> nil do
  begin
    if (Ancestor is TGpSvgElement) and ((Ancestor.LocalName = 'svg') or
      (Ancestor.LocalName = 'symbol') or (Ancestor.LocalName = 'foreignObject') or
      (Ancestor.LocalName = 'pattern') or (Ancestor.LocalName = 'marker')) then
      Exit(TGpSvgElement(Ancestor));
    Ancestor := Ancestor.ParentElement;
  end;
  Result := nil;
end;

// ---------- Attr nodes (ADR-0007) ----------

constructor TGpAttr.Create(const AQualifiedName: string; const AValue: string);
begin
  inherited Create(gpNodeAttribute, AQualifiedName, AValue);
  FLocalName := AQualifiedName;
  FHasValue := True;
end;

constructor TGpAttr.CreateNS(const ANamespaceURI, AQualifiedName: string; const AValue: string);
begin
  inherited Create(gpNodeAttribute, AQualifiedName, AValue);
  FNamespaceURI := ANamespaceURI;
  SplitQualifiedName(AQualifiedName, FPrefix, FLocalName);
  FHasValue := True;
end;

constructor TGpAttr.CreateFromInit(const AInit: TGpAttrInit);
begin
  inherited Create(gpNodeAttribute, AInit.Name, AInit.Value);
  FHasValue := AInit.HasValue;
  FNamespaceURI := AInit.NamespaceURI;
  FPrefix := AInit.Prefix;
  FLocalName := AInit.LocalName;
  if FLocalName = '' then
    FLocalName := AInit.Name;
end;

destructor TGpAttr.Destroy;
begin
  // Defensive: an Attr freed while still referenced by an element is
  // unlinked so the element never sees a dangling pointer.
  if FKeeper <> nil then
    FKeeper.UnretainAttr(Self);
  if FOwnerElement <> nil then
  begin
    var I := 0;
    while I < System.Length(FOwnerElement.FAttributes) do
      if FOwnerElement.FAttributes[I] = Self then
        Delete(FOwnerElement.FAttributes, I, 1)
      else
        Inc(I);
    FOwnerElement := nil;
  end;
  inherited Destroy;
end;

function TGpAttr.GetValue: string;
begin
  Result := FData;
end;

procedure TGpAttr.SetValue(const AValue: string);
begin
  if FOwnerElement <> nil then
    FOwnerElement.ChangeAttrValue(Self, AValue)
  else
  begin
    FData := AValue;
    FHasValue := True;
  end;
end;

function TGpAttr.GetSpecified: Boolean;
begin
  Result := True; // DOM: always true
end;

function TGpAttr.ToInit: TGpAttrInit;
begin
  Result.Name := FName;
  Result.Value := FData;
  Result.HasValue := FHasValue;
  Result.NamespaceURI := FNamespaceURI;
  Result.Prefix := FPrefix;
  Result.LocalName := FLocalName;
end;

function TGpElement.FindAttrIndex(const AQualifiedName: string): Integer;
var
  HtmlRule: Boolean;
begin
  HtmlRule := IsHTMLSerializationNamespace(FNamespaceURI);
  for Result := 0 to System.Length(FAttributes) - 1 do
    if (HtmlRule and SameText(FAttributes[Result].FName, AQualifiedName)) or
       (not HtmlRule and (FAttributes[Result].FName = AQualifiedName)) then
      Exit;
  Result := -1;
end;

function TGpElement.FindAttrIndexNS(const ANamespaceURI, ALocalName: string): Integer;
begin
  for Result := 0 to System.Length(FAttributes) - 1 do
    if (FAttributes[Result].FNamespaceURI = ANamespaceURI) and
       (FAttributes[Result].FLocalName = ALocalName) then
      Exit;
  Result := -1;
end;

function TGpElement.NewOwnedAttr(const AInit: TGpAttrInit): TGpAttr;
begin
  Result := TGpAttr.CreateFromInit(AInit);
  Result.FOwnerElement := Self;
  Result.FOwnerDocument := FOwnerDocument;
end;

procedure TGpElement.UnretainAttr(AAttr: TGpAttr);
var
  I: Integer;
begin
  for I := System.Length(FRetainedAttrs) - 1 downto 0 do
    if FRetainedAttrs[I] = AAttr then
      Delete(FRetainedAttrs, I, 1);
  AAttr.FKeeper := nil;
end;

// AAttr was just unlinked from FAttributes: keep it if it was handed out,
// else free it (ADR-0007).
procedure TGpElement.ReleaseDetachedAttr(AAttr: TGpAttr);
begin
  AAttr.FOwnerElement := nil;
  if AAttr.FExposed then
  begin
    AAttr.FKeeper := Self;
    SetLength(FRetainedAttrs, System.Length(FRetainedAttrs) + 1);
    FRetainedAttrs[High(FRetainedAttrs)] := AAttr;
  end
  else
    AAttr.Free;
end;

procedure TGpElement.DeleteAttrAt(AIndex: Integer);
var
  A: TGpAttr;
  OldName, OldValue, OldNS: string;
begin
  A := FAttributes[AIndex];
  OldName := A.FName;
  OldValue := A.FData;
  OldNS := A.FNamespaceURI;
  Delete(FAttributes, AIndex, 1);
  ReleaseDetachedAttr(A);
  EmitAttribute(Self, OldName, OldValue, True, OldNS);
end;

procedure TGpElement.ChangeAttrValue(AAttr: TGpAttr; const AValue: string);
var
  Old: string;
begin
  Old := AAttr.FData;
  AAttr.FData := AValue;
  AAttr.FHasValue := True;
  EmitAttribute(Self, AAttr.FName, Old, True, AAttr.FNamespaceURI);
end;

// Takes AAttr (detached, or retained by some element) into this element's
// ownership without touching FAttributes.
procedure TGpElement.AdoptAttrNode(AAttr: TGpAttr);
begin
  if AAttr.FKeeper <> nil then
    AAttr.FKeeper.UnretainAttr(AAttr);
  AAttr.FOwnerElement := Self;
  AAttr.FOwnerDocument := FOwnerDocument;
  AAttr.FExposed := True; // the caller holds it
end;

procedure TGpElement.AssignAttributes(const AAttrs: TArray<TGpAttrInit>);
var
  I: Integer;
begin
  while System.Length(FAttributes) > 0 do
  begin
    var A := FAttributes[High(FAttributes)];
    SetLength(FAttributes, System.Length(FAttributes) - 1);
    ReleaseDetachedAttr(A);
  end;
  SetLength(FAttributes, System.Length(AAttrs));
  for I := 0 to High(AAttrs) do
    FAttributes[I] := NewOwnedAttr(AAttrs[I]);
end;

procedure TGpElement.AppendMissingAttributes(const AAttrs: TArray<TGpAttrInit>);
begin
  for var A in AAttrs do
    if FindAttrIndex(A.Name) < 0 then
    begin
      SetLength(FAttributes, System.Length(FAttributes) + 1);
      FAttributes[High(FAttributes)] := NewOwnedAttr(A);
    end;
end;

function TGpElement.AttributeInits: TArray<TGpAttrInit>;
var
  I: Integer;
begin
  SetLength(Result, System.Length(FAttributes));
  for I := 0 to High(FAttributes) do
    Result[I] := FAttributes[I].ToInit;
end;

function TGpElement.GetAttributeNode(const AQualifiedName: string): TGpAttr;
var
  I: Integer;
begin
  I := FindAttrIndex(AQualifiedName);
  if I < 0 then
    Exit(nil);
  Result := FAttributes[I];
  Result.FExposed := True;
end;

function TGpElement.GetAttributeNodeNS(const ANamespaceURI, ALocalName: string): TGpAttr;
var
  I: Integer;
begin
  I := FindAttrIndexNS(ANamespaceURI, ALocalName);
  if I < 0 then
    Exit(nil);
  Result := FAttributes[I];
  Result.FExposed := True;
end;

function TGpElement.SetAttributeNode(AAttr: TGpAttr): TGpAttr;
var
  I: Integer;
  OldValue: string;
begin
  Result := nil;
  if AAttr = nil then
    Exit;
  if AAttr.FOwnerElement = Self then
    Exit(AAttr);
  if AAttr.FOwnerElement <> nil then
    Exit(nil); // InUseAttributeError (staged as nil, no change)
  I := FindAttrIndexNS(AAttr.FNamespaceURI, AAttr.FLocalName);
  AdoptAttrNode(AAttr);
  if I >= 0 then
  begin
    Result := FAttributes[I];
    OldValue := Result.FData;
    Result.FExposed := True; // returned to the caller
    FAttributes[I] := AAttr;
    ReleaseDetachedAttr(Result);
    EmitAttribute(Self, AAttr.FName, OldValue, True, AAttr.FNamespaceURI);
  end
  else
  begin
    SetLength(FAttributes, System.Length(FAttributes) + 1);
    FAttributes[High(FAttributes)] := AAttr;
    EmitAttribute(Self, AAttr.FName, '', False, AAttr.FNamespaceURI);
  end;
end;

function TGpElement.SetAttributeNodeNS(AAttr: TGpAttr): TGpAttr;
begin
  Result := SetAttributeNode(AAttr);
end;

function TGpElement.RemoveAttributeNode(AAttr: TGpAttr): TGpAttr;
var
  I: Integer;
begin
  Result := nil;
  if (AAttr = nil) or (AAttr.FOwnerElement <> Self) then
    Exit; // NotFoundError (staged as nil)
  for I := 0 to System.Length(FAttributes) - 1 do
    if FAttributes[I] = AAttr then
    begin
      AAttr.FExposed := True; // returned to the caller
      DeleteAttrAt(I);
      Exit(AAttr);
    end;
end;

function TGpElement.GetAttributeNames: TArray<string>;
var
  I: Integer;
begin
  SetLength(Result, System.Length(FAttributes));
  for I := 0 to High(FAttributes) do
    Result[I] := FAttributes[I].FName;
end;

function TGpElement.HasAttributes: Boolean;
begin
  Result := System.Length(FAttributes) > 0;
end;

function TGpElement.ToggleAttribute(const AQualifiedName: string): Boolean;
begin
  Result := ToggleAttribute(AQualifiedName, not HasAttribute(AQualifiedName));
end;

function TGpElement.ToggleAttribute(const AQualifiedName: string; AForce: Boolean): Boolean;
begin
  if HasAttribute(AQualifiedName) then
  begin
    if not AForce then
      RemoveAttribute(AQualifiedName);
  end
  else if AForce then
    SetAttribute(AQualifiedName, '');
  Result := AForce;
end;

// ---------- Element / HTMLElement members (W1) ----------

function TGpElement.GetPart: TGpDOMTokenList;
begin
  if FPartList = nil then
    FPartList := TGpDOMTokenList.Create(Self, 'part');
  Result := FPartList;
end;

function TGpElement.GetSlot: string;
begin
  Result := GetAttributeOrDefault('slot', '');
end;

procedure TGpElement.SetSlot(const AValue: string);
begin
  SetAttribute('slot', AValue);
end;

procedure TGpElement.SetIgnoredDouble(const AValue: Double);
begin
  // scrolling is 52
end;

function TGpElement.GetScrollTop: Double;
begin
  Result := FScrollTop;
end;

procedure TGpElement.SetScrollTop(const AValue: Double);
var
  V: Double;
begin
  V := AValue;
  if V < 0 then
    V := 0;
  if V <> FScrollTop then
  begin
    FScrollTop := V;
    NotifyStateChanged;
  end;
end;

function TGpElement.GetScrollLeft: Double;
begin
  Result := FScrollLeft;
end;

procedure TGpElement.SetScrollLeft(const AValue: Double);
var
  V: Double;
begin
  V := AValue;
  if V < 0 then
    V := 0;
  if V <> FScrollLeft then
  begin
    FScrollLeft := V;
    NotifyStateChanged;
  end;
end;

procedure TGpElement.EnsureLayoutMetrics;
begin
  if not IsConnected then
    Exit;
  var Doc := OwnerDocument;
  if (Doc <> nil) and Assigned(Doc.FEnsureLayout) then
    Doc.FEnsureLayout();
end;

procedure TGpTemplateElement.RedirectParserContent(AShadowRoot: TGpShadowRoot);
begin
  FParserShadowTarget := AShadowRoot;
end;

function TGpTemplateElement.ParserContent: TGpDocumentFragment;
begin
  Result := FContent;
  if FParserShadowTarget <> nil then
    Result := FParserShadowTarget;
end;

function TGpElement.GetScrollWidth: Integer;
begin
  EnsureLayoutMetrics;
  if FScrollWidthM > 0 then
    Result := Round(FScrollWidthM)
  else
    Result := Round(FClientWidth);
end;

function TGpElement.GetScrollHeight: Integer;
begin
  EnsureLayoutMetrics;
  if FScrollHeightM > 0 then
    Result := Round(FScrollHeightM)
  else
    Result := Round(FClientHeight);
end;

function TGpElement.GetClientWidth: Integer;
begin
  EnsureLayoutMetrics;
  Result := Round(FClientWidth);
end;

function TGpElement.GetClientHeight: Integer;
begin
  EnsureLayoutMetrics;
  Result := Round(FClientHeight);
end;

function TGpElement.GetScrollTopMax: Double;
begin
  EnsureLayoutMetrics;
  Result := FScrollTopMax;
end;

function TGpElement.GetScrollLeftMax: Double;
begin
  EnsureLayoutMetrics;
  Result := FScrollLeftMax;
end;

procedure FireElementScrollEvent(AElement: TGpElement);
var
  Ev: TGpEvent;
begin
  if AElement = nil then
    Exit;
  Ev := TGpEvent.Create('scroll', True, False, False);
  try
    AElement.DispatchEvent(Ev);
  finally
    Ev.Free;
  end;
end;

function TGpElement.GetZeroInt: Integer;
begin
  Result := 0;
end;

function TGpElement.GetOneDouble: Double;
begin
  Result := 1;
end;

function TGpElement.GetNilObject: TObject;
begin
  Result := nil;
end;

function TGpElement.WebkitMatchesSelector(const ASelector: string): Boolean;
begin
  Result := Matches(ASelector);
end;

function TGpElement.GetElementsByTagNameNS(const ANamespaceURI, ALocalName: string): TGpHTMLCollection;
var
  NS, Local: string;
begin
  NS := ANamespaceURI;
  Local := ALocalName;
  Result := TGpHTMLCollection.CreateByPredicate(Self,
    function(E: TGpElement): Boolean
    begin
      Result := ((NS = '*') or (E.FNamespaceURI = NS)) and
        ((Local = '*') or (E.LocalName = Local));
    end);
end;

// Inserts ANode at AWhere relative to Self; False when not inserted.
function InsertAdjacentNode(ASelf: TGpElement; const AWhere: string; ANode: TGpNode): Boolean;
begin
  Result := False;
  if SameText(AWhere, 'beforebegin') then
  begin
    if ASelf.Parent = nil then
      Exit;
    Result := ASelf.Parent.InsertBefore(ANode, ASelf) <> nil;
  end
  else if SameText(AWhere, 'afterbegin') then
    Result := ASelf.InsertBefore(ANode, ASelf.FirstChild) <> nil
  else if SameText(AWhere, 'beforeend') then
    Result := ASelf.AppendChild(ANode) <> nil
  else if SameText(AWhere, 'afterend') then
  begin
    if ASelf.Parent = nil then
      Exit;
    Result := ASelf.Parent.InsertBefore(ANode, ASelf.NextSibling) <> nil;
  end;
end;

function TGpElement.InsertAdjacentElement(const AWhere: string; AElement: TGpElement): TGpElement;
begin
  if (AElement <> nil) and InsertAdjacentNode(Self, AWhere, AElement) then
    Result := AElement
  else
    Result := nil;
end;

procedure TGpElement.InsertAdjacentText(const AWhere, AData: string);
var
  T: TGpText;
begin
  T := TGpText.Create(AData);
  T.FOwnerDocument := OwnerDocument;
  if not InsertAdjacentNode(Self, AWhere, T) then
    T.Free;
end;

procedure TGpElement.SetPointerCapture(APointerId: Integer);
begin
end;

procedure TGpElement.ReleasePointerCapture(APointerId: Integer);
begin
end;

function TGpElement.HasPointerCapture(APointerId: Integer): Boolean;
begin
  Result := False;
end;

procedure TGpElement.SetCapture(ARetargetToElement: Boolean);
begin
end;

procedure TGpElement.ReleaseCapture;
begin
end;

function TGpElement.GetClientRects: TGpDOMRectList;
var
  Rects: TArray<TGpRectF>;
  RO: TArray<TGpDOMRectReadOnly>;
  I: Integer;
begin
  // One client rect per layout box (64.c); empty without an attached
  // viewport (52). Caller owns the list.
  Rects := ElementViewportRects(OwnerDocument, Self);
  SetLength(RO, Length(Rects));
  for I := 0 to High(Rects) do
    RO[I] := TGpDOMRectReadOnly.Create(Rects[I]);
  Result := TGpDOMRectList.Create(RO);
end;

function TGpElement.GetBoundingClientRect: TGpDOMRect;
var
  R: TGpRectF;
begin
  // Union of the element's box rects, viewport-relative (64.c); zero rect
  // without an attached viewport (52). Caller owns the result.
  if UnionViewportRects(ElementViewportRects(OwnerDocument, Self), R) then
    Result := TGpDOMRect.Create(R)
  else
    Result := TGpDOMRect.Create(TGpRectF.Create(0, 0, 0, 0));
end;

function TGpElement.CheckVisibility: Boolean;
var
  N: TGpNode;
begin
  if not IsConnected then
    Exit(False);
  N := Self;
  while N <> nil do
  begin
    if (N.Kind = gpNodeElement) and TGpElement(N).HasAttribute('hidden') then
      Exit(False);
    N := N.Parent;
  end;
  Result := True;
end;

procedure TGpElement.ScrollIntoView(AAlignToTop: Boolean);
var
  Doc: TGpDocument;
begin
  // Delegates to the attached TGpViewport (52); without one there is no
  // layout to scroll against (staged no-op).
  Doc := OwnerDocument;
  if (Doc <> nil) and Assigned(Doc.FScrollIntoViewHook) then
    Doc.FScrollIntoViewHook(Self, AAlignToTop);
end;

procedure TGpElement.Scroll(AX, AY: Double);
begin
  ScrollTo(AX, AY);
end;

procedure TGpElement.ScrollTo(AX, AY: Double);
var
  OldL, OldT: Double;
begin
  OldL := FScrollLeft;
  OldT := FScrollTop;
  ScrollLeft := AX;
  ScrollTop := AY;
  if (FScrollLeft <> OldL) or (FScrollTop <> OldT) then
    FireElementScrollEvent(Self);
end;

procedure TGpElement.ScrollBy(AX, AY: Double);
begin
  ScrollTo(FScrollLeft + AX, FScrollTop + AY);
end;

procedure TGpElement.RequestFullscreen;
begin
end;

procedure TGpElement.RequestPointerLock;
begin
end;

procedure TGpElement.SetHTML(const AHtml: string; ASanitizer: TObject);
begin
  SetHTMLInto(Self, Self, AHtml, ResolveSanitizer(ASanitizer), True);
end;

procedure TGpElement.SetHTMLUnsafe(const AHtml: string; ASanitizer: TObject);
begin
  var Sanitizer: TGpSanitizer := nil;
  if ASanitizer is TGpSanitizer then
    Sanitizer := TGpSanitizer(ASanitizer);
  SetHTMLInto(Self, Self, AHtml, Sanitizer, False);
end;

function TGpElement.GetHTML(ASerializableShadowRoots: Boolean;
  const AShadowRoots: TArray<TGpShadowRoot>): string;
begin
  Result := SerializeNodeHTML(Self, True, False, ASerializableShadowRoots, AShadowRoots);
end;

function TGpElement.ComputedStyleMap: TObject;
begin
  if FComputedStyleMap = nil then
    FComputedStyleMap := TGpStylePropertyMap.Create;
  Result := FComputedStyleMap;
end;

function TGpElement.GetAutofocus: Boolean;
begin
  Result := HasAttribute('autofocus');
end;

procedure TGpElement.SetAutofocus(const AValue: Boolean);
begin
  ToggleAttribute('autofocus', AValue);
end;

function TGpElement.GetTabIndex: Integer;
var
  S: string;
  L: string;
begin
  if GetAttribute('tabindex', S) and TryStrToInt(Trim(S), Result) then
    Exit;
  L := LowerCase(LocalName);
  if ((L = 'a') or (L = 'area')) and HasAttribute('href') then
    Exit(0);
  if (L = 'button') or (L = 'input') or (L = 'select') or (L = 'textarea') or
     (L = 'iframe') or (L = 'frame') or (L = 'object') or (L = 'summary') then
    Exit(0);
  Result := -1;
end;

procedure TGpElement.SetTabIndex(const AValue: Integer);
begin
  SetAttribute('tabindex', IntToStr(AValue));
end;

procedure TGpElement.NotifyStateChanged;
begin
  BumpMutation;
  NotifyDomInvalidation(Self, gpMutationAttributes); // dirty + hooks; no record
end;

procedure TGpElement.SetHovered(const AValue: Boolean);
begin
  if FHovered = AValue then
    Exit;
  FHovered := AValue;
  NotifyStateChanged;
end;

procedure TGpElement.SetActive(const AValue: Boolean);
begin
  if FActive = AValue then
    Exit;
  FActive := AValue;
  NotifyStateChanged;
end;

procedure TGpElement.SetFocused(const AValue: Boolean);
begin
  if FFocused = AValue then
    Exit;
  FFocused := AValue;
  if not AValue then
    FFocusVisible := False;
  NotifyStateChanged;
end;

procedure TGpElement.SetFocusVisible(const AValue: Boolean);
begin
  if FFocusVisible = AValue then
    Exit;
  FFocusVisible := AValue;
  NotifyStateChanged;
end;

procedure TGpElement.SetVisited(const AValue: Boolean);
begin
  if FVisited = AValue then
    Exit;
  FVisited := AValue;
  NotifyStateChanged;
end;

procedure ClearFocusInTree(ARoot: TGpNode);
var
  C: TGpNode;
begin
  if ARoot = nil then
    Exit;
  if ARoot.Kind = gpNodeElement then
  begin
    var E := TGpElement(ARoot);
    if E.FFocused or E.FFocusVisible then
    begin
      E.FFocused := False;
      E.FFocusVisible := False;
      E.NotifyStateChanged;
    end;
  end;
  for C in ARoot.ChildNodes do
    ClearFocusInTree(C);
end;

function FindFocusedInTree(ARoot: TGpNode): TGpElement;
var
  C: TGpNode;
begin
  Result := nil;
  if ARoot = nil then
    Exit;
  if (ARoot.Kind = gpNodeElement) and TGpElement(ARoot).FFocused then
    Exit(TGpElement(ARoot));
  for C in ARoot.ChildNodes do
  begin
    Result := FindFocusedInTree(C);
    if Result <> nil then
      Exit;
  end;
end;

procedure FireFocusEventAt(AElement: TGpElement; const AType: string;
  ABubbles: Boolean; ARelated: TGpElement);
var
  Init: TGpFocusEventInit;
  Ev: TGpFocusEvent;
begin
  if AElement = nil then
    Exit;
  Init := TGpFocusEventInit.Default;
  Init.Bubbles := ABubbles;
  Init.RelatedTarget := ARelated;
  Ev := TGpFocusEvent.Create(AType, Init);
  try
    AElement.DispatchEvent(Ev);
  finally
    Ev.Free;
  end;
end;

// Blur sequence (51): pending user change, then focusout, then blur.
procedure UnfocusElement(AElement, ANewFocus: TGpElement);
begin
  if AElement = nil then
    Exit;
  AElement.CommitPendingChange;
  FireFocusEventAt(AElement, 'focusout', True, ANewFocus);
  FireFocusEventAt(AElement, 'blur', False, ANewFocus);
  AElement.FFocused := False;
  AElement.FFocusVisible := False;
  AElement.NotifyStateChanged;
end;

procedure DoFocusElement(AElement: TGpElement; AVisibleFocus: Boolean);
var
  Root: TGpNode;
  Old: TGpElement;
begin
  if (AElement = nil) or not GpIsFocusableElement(AElement) then
    Exit;
  if AElement.FFocused then
    Exit;
  Root := AElement;
  while Root.Parent <> nil do
    Root := Root.Parent;
  Old := FindFocusedInTree(Root);
  if (Old <> nil) and (Old <> AElement) then
    UnfocusElement(Old, AElement);
  ClearFocusInTree(Root);
  AElement.FFocused := True;
  AElement.FFocusVisible := AVisibleFocus;
  AElement.NotifyStateChanged;
  FireFocusEventAt(AElement, 'focus', False, Old);
  FireFocusEventAt(AElement, 'focusin', True, Old);
end;

procedure TGpElement.Focus;
begin
  // Programmatic focus is not focus-visible (51; sequential navigation
  // via GpFocusNextElement sets the flag). Focus/blur events fire here.
  DoFocusElement(Self, False);
end;

procedure TGpElement.Blur;
begin
  if FFocused then
    UnfocusElement(Self, nil)
  else
  begin
    FFocused := False;
    FFocusVisible := False;
    NotifyStateChanged;
  end;
end;

procedure TGpElement.ActivationBehavior(AEvent: TGpEvent);
var
  E: TGpElement;
begin
  // Mousedown focuses the nearest focusable ancestor (51), unless the
  // mousedown was canceled (DispatchEvent skips us when prevented).
  if (AEvent = nil) or (AEvent.&Type <> 'mousedown') then
    Exit;
  E := Self;
  while E <> nil do
  begin
    if GpIsFocusableElement(E) then
    begin
      DoFocusElement(E, False);
      Exit;
    end;
    E := E.ParentElement;
  end;
end;

function TGpElement.IsChecked: Boolean;
begin
  Result := False;
end;

function TGpElement.SelectorValue: string;
begin
  Result := GetAttributeOrDefault('value', '');
end;

function TGpElement.IsValidityCandidate: Boolean;
begin
  Result := False;
end;

function TGpElement.IsValid: Boolean;
begin
  Result := False;
end;

destructor TGpElement.Destroy;
begin
  FDestroying := True;
  for var Batch in GDomNotifications do
    for var I := 0 to High(Batch.Slots) do
      if Batch.Slots[I] = Self then
        Batch.Slots[I] := nil;
  for var I := 0 to High(GSlotHosts) do
    if GSlotHosts[I] = Self then
      GSlotHosts[I] := nil;
  for var Node in FManualAssignedNodes do
    Node.FManualSlot := nil;
  FManualAssignedNodes := nil;
  FValidityObj.Free;
  FStyleDecl.Free;
  FClassListObj.Free;
  FPartList.Free;
  FDatasetObj.Free;
  FComputedStyleMap.Free;
  FAttributeStyleMap.Free;
  FShadowRoot.Free;
  while System.Length(FAttributes) > 0 do
  begin
    var A := FAttributes[High(FAttributes)];
    SetLength(FAttributes, System.Length(FAttributes) - 1);
    A.FOwnerElement := nil;
    A.Free;
  end;
  while System.Length(FRetainedAttrs) > 0 do
  begin
    var A := FRetainedAttrs[High(FRetainedAttrs)];
    SetLength(FRetainedAttrs, System.Length(FRetainedAttrs) - 1);
    A.FKeeper := nil;
    A.Free;
  end;
  inherited Destroy;
end;

function IsValidShadowHost(const E: TGpElement): Boolean;
const
  Hosts: array[0..17] of string = ('article', 'aside', 'blockquote', 'body',
    'div', 'footer', 'h1', 'h2', 'h3', 'h4', 'h5', 'h6', 'header', 'main',
    'nav', 'p', 'section', 'span');
  Reserved: array[0..7] of string = ('annotation-xml', 'color-profile',
    'font-face', 'font-face-src', 'font-face-uri', 'font-face-format',
    'font-face-name', 'missing-glyph');
begin
  if E.FExplicitNullNamespace or not IsHTMLSerializationNamespace(E.NamespaceURI) then
    Exit(False);
  var Local := E.LocalName;
  for var Host in Hosts do
    if Local = Host then
      Exit(True);
  if (Pos('-', Local) = 0) or not CharInSet(Local[1], ['a'..'z']) then
    Exit(False);
  for var Ch in Local do
    if CharInSet(Ch, ['A'..'Z', #0, #9, #10, #12, #13, ' ', '/', '>']) then
      Exit(False);
  for var Name in Reserved do
    if Local = Name then
      Exit(False);
  Result := True;
end;

function TGpElement.AttachShadow(const AMode: TGpShadowRootMode): TGpShadowRoot;
begin
  if not IsValidShadowHost(Self) then
    raise EGpShadowNotSupported.Create('NotSupportedError: invalid shadow host');
  if FShadowRoot <> nil then
  begin
    if not FShadowRoot.FDeclarative or (FShadowRoot.Mode <> AMode) then
      raise EGpShadowNotSupported.Create('NotSupportedError: shadow root already attached');
    FShadowRoot.FDeclarative := False;
    FShadowRoot.Clear;
    Exit(FShadowRoot);
  end;
  FShadowRoot := TGpShadowRoot.Create;
  FShadowRoot.FMode := AMode;
  FShadowRoot.FContextElement := Self;
  FShadowRoot.FOwnerDocument := GetOwnerDocument;
  BumpMutation;
  NotifyDomInvalidation(Self, gpMutationChildList);
  Result := FShadowRoot;
end;

function TGpElement.AttachDeclarativeShadow(ATemplate: TGpTemplateElement): TGpShadowRoot;
begin
  Result := nil;
  if (FShadowRoot <> nil) or not IsValidShadowHost(Self) then
    Exit;
  var Mode := ATemplate.ShadowRootMode;
  if Mode = 'open' then
    Result := AttachShadow(gpShadowOpen)
  else if Mode = 'closed' then
    Result := AttachShadow(gpShadowClosed)
  else
    Exit;
  Result.FDeclarative := True;
  Result.FDelegatesFocus := ATemplate.ShadowRootDelegatesFocus;
  Result.FSerializable := ATemplate.ShadowRootSerializable;
  Result.FClonable := ATemplate.ShadowRootClonable;
  Result.FReferenceTarget := ATemplate.ShadowRootReferenceTarget;
  if ATemplate.ShadowRootSlotAssignment = 'manual' then
    Result.FSlotAssignment := gpSlotAssignmentManual;
end;

function TGpElement.ComposedChildren: TGpNodeList;
begin
  var Container: TGpNode := Self;
  if HasShadowRoot then
    Container := FShadowRoot
  else if IsSlotElementNode(Self) and (Root is TGpShadowRoot) then
  begin
    Result := FindSlottablesForSlot(Self);
    if System.Length(Result) <> 0 then
      Exit;
  end;
  Result := NodeChildrenSnapshot(Container);
end;

function TGpElement.ComposedParent: TGpNode;
begin
  Result := FindSlotForNode(Self, False);
  if Result <> nil then
    Exit;
  Result := Parent;
  if Result is TGpShadowRoot then
    Result := TGpShadowRoot(Result).Host;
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
  Mine := nil;
  for var N in ANodes do
    if IsSlottableNode(N) and not NodeListContains(Mine, N) then
    begin
      if (N.FManualSlot <> nil) and (N.FManualSlot <> Self) then
      begin
        var PreviousSlot := N.FManualSlot;
        ForgetManualSlot(N);
        if PreviousSlot.Root is TGpShadowRoot then
          QueueSlotHost(TGpShadowRoot(PreviousSlot.Root).Host);
      end;
      Mine := Mine + [N];
    end;
  for var N in FManualAssignedNodes do
    N.FManualSlot := nil;
  FManualAssignedNodes := Mine;
  for var N in Mine do
    N.FManualSlot := Self;
  BumpMutation;
  NotifyDomInvalidation(Self, gpMutationChildList);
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
  BumpMutation;
  NotifyDomInvalidation(Self, gpMutationChildList);
  QueueSlotRefreshForTarget(Self);
end;

function TGpDocumentFragment.GetElementById(const AId: string): TGpElement;
begin
  Result := FindById(Self, AId);
end;

function TGpDocumentFragment.QuerySelector(const ASelector: string): TGpElement;
begin
  Result := FirstDescendantMatch(Self, ASelector);
end;

function TGpDocumentFragment.QuerySelectorAll(const ASelector: string): TGpElementList;
begin
  Result := DescendantMatches(Self, ASelector);
end;

function TGpShadowRoot.GetNil: TObject;
begin
  Result := nil;
end;

function TGpShadowRoot.GetShadowActiveElement: TGpElement;
begin
  Result := nil; // 51: focus within the shadow tree
end;

function TGpShadowRoot.GetShadowPointerLockElement: TGpElement;
begin
  Result := nil; // W7: pointer lock
end;

function TGpShadowRoot.GetShadowFullscreenElement: TGpElement;
begin
  Result := nil; // W7: fullscreen
end;

function TGpShadowRoot.GetShadowPictureInPictureElement: TGpElement;
begin
  Result := nil; // W16: Picture-in-Picture
end;

function TGpShadowRoot.GetNilStyleSheets: TGpStyleSheetList;
begin
  Result := nil;
end;

function TGpShadowRoot.GetAdoptedStyleSheets: TArray<TObject>;
begin
  Result := nil;
end;

function TGpShadowRoot.ElementFromPoint(AX, AY: Double): TGpElement;
begin
  Result := nil; // hit testing is 52
end;

function TGpShadowRoot.ElementsFromPoint(AX, AY: Double): TGpElementList;
begin
  Result := nil;
end;

function TGpShadowRoot.GetAnimations: TArray<TObject>;
begin
  Result := nil; // Web Animations is W12
end;

procedure TGpShadowRoot.SetHTML(const AHtml: string; ASanitizer: TObject);
begin
  if Host <> nil then
    SetHTMLInto(Self, Host, AHtml, ResolveSanitizer(ASanitizer), True);
end;

procedure TGpShadowRoot.SetHTMLUnsafe(const AHtml: string; ASanitizer: TObject);
begin
  var Sanitizer: TGpSanitizer := nil;
  if ASanitizer is TGpSanitizer then
    Sanitizer := TGpSanitizer(ASanitizer);
  if Host <> nil then
    SetHTMLInto(Self, Host, AHtml, Sanitizer, False);
end;

function TGpShadowRoot.GetHTML(ASerializableShadowRoots: Boolean;
  const AShadowRoots: TArray<TGpShadowRoot>): string;
begin
  Result := SerializeNodeHTML(Self, True, False, ASerializableShadowRoots, AShadowRoots);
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
    else if (Depth = 0) and CharInSet(C, [' ', #9, #10, #12, #13]) then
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

function CssomDeclarations(const AText: string): TGpCssDeclarationList;
begin
  var Decls := TGpCss.ParseDeclarations(AText);
  var Count := 0;
  for var Decl in Decls do
  begin
    var Info: TGpCssPropertyInfo;
    if TGpCss.FindProperty(Decl.Name, Info) and (Info.Kind = gpCssPropSvg) and
      not TGpCss.SupportsPropertyValue(Decl.Name, Decl.Value) then
      Continue;
    Decls[Count] := Decl;
    Inc(Count);
  end;
  SetLength(Decls, Count);
  Result := NormalizeDecls(Decls);
end;

function ReadDeclsOf(ADecl: TGpCSSStyleDeclaration): TGpCssDeclarationList;
begin
  Result := CssomDeclarations(ADecl.ReadText);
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

function TGpCSSStyleDeclaration.GetParentRule: TObject;
begin
  Result := nil; // element/computed-bound declarations have no parent rule
end;

function TGpCSSStyleDeclaration.ReadText: string;
begin
  // Normalized serialization (33.d): cssText reads return the parsed
  // declarations re-serialized (`name: value;` form), not the raw
  // attribute text.
  if FElement = nil then
    Result := ''
  else
    Result := TGpCss.SerializeDeclarations(CssomDeclarations(FElement.GetAttributeOrDefault('style', '')));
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
  var Info: TGpCssPropertyInfo;
  if TGpCss.FindProperty(Key, Info) and (Info.Kind = gpCssPropSvg) and
    not TGpCss.SupportsPropertyValue(Key, V) then
    Exit;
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

// True when ARel (a whitespace-separated token list, case-insensitive)
// contains AToken.
function RelHasToken(const ARel, AToken: string): Boolean;
var
  S: string;
  I, J: Integer;
begin
  Result := False;
  I := 1;
  while I <= Length(ARel) do
  begin
    while (I <= Length(ARel)) and (ARel[I] <= ' ') do
      Inc(I);
    if I > Length(ARel) then
      Break;
    J := I;
    while (J <= Length(ARel)) and (ARel[J] > ' ') do
      Inc(J);
    S := Copy(ARel, I, J - I);
    if SameText(S, AToken) then
      Exit(True);
    I := J;
  end;
end;

function IsHTMLSheetElement(ANode: TGpNode): Boolean;
begin
  Result := (ANode.Kind = gpNodeElement) and
    ((ANode.NamespaceURI = '') or SameText(ANode.NamespaceURI, 'http://www.w3.org/1999/xhtml'));
end;

procedure CollectStyleElements(ANode: TGpNode; var AList: TArray<TGpElement>);
var
  C: TGpNode;
  El: TGpElement;
begin
  if ANode = nil then
    Exit;
  if IsHTMLSheetElement(ANode) or ((ANode is TGpElement) and
    (ANode.NamespaceURI = 'http://www.w3.org/2000/svg') and (TGpElement(ANode).LocalName = 'style')) then
  begin
    El := TGpElement(ANode);
    // <style> sheets and loaded <link rel=stylesheet> sheets (50), in
    // document order. Unloaded/disabled/alternate links are not applied.
    if SameText(El.LocalName, 'style') or
       ((SameText(ANode.Name, 'link') and GpElementSheetLoaded(El) and
        (El.GetAttributeOrDefault('href', '') <> '') and
        RelHasToken(El.GetAttributeOrDefault('rel', ''), 'stylesheet') and
        not RelHasToken(El.GetAttributeOrDefault('rel', ''), 'alternate') and
        not El.HasAttribute('disabled'))) then
    begin
      SetLength(AList, System.Length(AList) + 1);
      AList[High(AList)] := El;
    end;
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
  // UA origin first (32.a): document computed style includes the UA
  // sheet; origin sorting in Gp.Css decides precedence regardless.
  SetLength(Result, System.Length(ADoc.FCachedSheets) + 1);
  Result[0] := TGpCss.UAStyleSheet;
  for I := 0 to High(ADoc.FCachedSheets) do
    Result[I + 1] := TGpCssStyleSheet(ADoc.FCachedSheets[I]);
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
    if SameText(E.Name, 'link') then
      Source := GpElementSheetText(E) // loaded external CSS (50)
    else
      Source := E.TextContent;
    Found := False;
    SourceChanged := False;
    Sheet := nil;
    for I := 0 to High(FCachedSheetElements) do
      if FCachedSheetElements[I] = E then
      begin
        Found := True;
        Sheet := TGpCssStyleSheet(FCachedSheets[I]);
        if (FCachedSheetSources[I] <> Source) or (Sheet.Href <> E.FSheetUrl) then
        begin
          Sheet.ReplaceSync(Source);
          SourceChanged := True;
        end;
        Break;
      end;
    if not Found then
      Sheet := TGpCss.ParseStyleSheet(Source);
    Sheet.Href := E.FSheetUrl;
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
      var SheetBase := Sheet.Href;
      if SheetBase = '' then SheetBase := BaseURI;
      TGpCss.ResolveImports(Sheet, SheetBase, LoadFunc);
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

function TGpDocument.GetFonts: TObject;
begin
  if FFonts = nil then
    FFonts := TGpCssFontFaceSet.FromSheets(SheetsForDocument(Self));
  Result := FFonts;
end;

function TGpDocument.GetComputedStyle(AElement: TGpElement; const APseudo: string): TGpComputedStyleDeclaration;
begin
  Result := TGpComputedStyleDeclaration.Create(Self, AElement, APseudo);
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

constructor TGpComputedStyleDeclaration.Create(ADocument: TGpDocument; AElement: TGpElement; const APseudo: string);
begin
  inherited Create(AElement);
  FDocument := ADocument;
  FPseudo := APseudo;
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
  if FPseudo <> '' then
    Computed := TGpStyle.ComputedStyleForPseudo(FElement, Sheets, FPseudo)
  else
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

function ElementComputedPosition(AElement: TGpElement): string;
var
  Sheets: TArray<TGpCssStyleSheet>;
  Computed: TGpComputedStyle;
  P: TGpStyledProperty;
begin
  // 'static' unless the cascade says otherwise; backs the offsetParent walk
  // (64.c). Computed style is cached per element by Gp.Style.
  Result := 'static';
  if (AElement = nil) or (AElement.OwnerDocument = nil) then
    Exit;
  Sheets := SheetsForDocument(AElement.OwnerDocument);
  Computed := TGpStyle.ComputedStyle(AElement, Sheets);
  for P in Computed.Items do
    if SameText(P.Name, 'position') then
      Exit(LowerCase(Trim(P.Value)));
end;

function ElementEstablishesOffsetParent(AElement: TGpElement): Boolean;
var
  Loc: string;
begin
  // Positioned elements and table cells/tables establish an offset
  // containing block (CSSOM View ElementOffsetAttributes).
  Loc := LowerCase(AElement.LocalName);
  Result := (Loc = 'td') or (Loc = 'th') or (Loc = 'table') or
    (ElementComputedPosition(AElement) <> 'static');
end;

function TGpElement.GetOffsetParent: TGpElement;
var
  N: TGpNode;
  E: TGpElement;
begin
  // Nearest ancestor establishing an offset containing block; else the body.
  // The body itself has no offset parent (CSSOM View).
  Result := nil;
  if (OwnerDocument <> nil) and (Self = OwnerDocument.Body) then
    Exit;
  N := Parent;
  while (N <> nil) and (N.Kind = gpNodeElement) do
  begin
    E := TGpElement(N);
    if ElementEstablishesOffsetParent(E) then
      Exit(E);
    N := N.Parent;
  end;
  if OwnerDocument <> nil then
    Result := OwnerDocument.Body;
end;

function TGpElement.GetOffsetTop: Integer;
var
  R, OPR: TGpRectF;
begin
  if not UnionViewportRects(ElementViewportRects(OwnerDocument, Self), R) then
    Exit(0);
  var OPEl := GetOffsetParent;
  if (OPEl <> nil) and UnionViewportRects(ElementViewportRects(OwnerDocument, OPEl), OPR) then
    Result := Round(R.Top - OPR.Top)
  else
    Result := Round(R.Top);
end;

function TGpElement.GetOffsetLeft: Integer;
var
  R, OPR: TGpRectF;
begin
  if not UnionViewportRects(ElementViewportRects(OwnerDocument, Self), R) then
    Exit(0);
  var OPEl := GetOffsetParent;
  if (OPEl <> nil) and UnionViewportRects(ElementViewportRects(OwnerDocument, OPEl), OPR) then
    Result := Round(R.Left - OPR.Left)
  else
    Result := Round(R.Left);
end;

function TGpElement.GetOffsetWidth: Integer;
var
  R: TGpRectF;
begin
  if UnionViewportRects(ElementViewportRects(OwnerDocument, Self), R) then
    Result := Round(R.Width)
  else
    Result := 0;
end;

function TGpElement.GetOffsetHeight: Integer;
var
  R: TGpRectF;
begin
  if UnionViewportRects(ElementViewportRects(OwnerDocument, Self), R) then
    Result := Round(R.Height)
  else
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

function TGpElement.GetAttributeStyleMap: TObject;
begin
  if FAttributeStyleMap = nil then
    FAttributeStyleMap := TGpStylePropertyMap.Create;
  Result := FAttributeStyleMap;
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
  var Value := GetAttributeNS('', 'shadowrootmode');
  if AsciiPositionMatch(Value, 'open') then
    Exit('open');
  if AsciiPositionMatch(Value, 'closed') then
    Exit('closed');
  Result := '';
end;

procedure TGpTemplateElement.SetShadowRootMode(const AValue: string);
begin
  SetAttribute('shadowrootmode', AValue);
end;

function TGpTemplateElement.GetShadowRootDelegatesFocus: Boolean;
begin
  Result := HasAttributeNS('', 'shadowrootdelegatesfocus');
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
  Result := HasAttributeNS('', 'shadowrootclonable');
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
  Result := HasAttributeNS('', 'shadowrootserializable');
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
  Result := GetAttributeNS('', 'shadowrootreferencetarget');
end;

procedure TGpTemplateElement.SetShadowRootReferenceTarget(const AValue: string);
begin
  SetAttribute('shadowrootreferencetarget', AValue);
end;

function TGpTemplateElement.GetShadowRootSlotAssignment: string;
begin
  if AsciiPositionMatch(GetAttributeNS('', 'shadowrootslotassignment'), 'manual') then
    Exit('manual');
  Result := 'named';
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
  // Live Attr objects (ADR-0007): handing them out marks them exposed.
  for var A in FAttributes do
    A.FExposed := True;
  Result := Copy(FAttributes);
end;

function TGpElement.AttributesNamedMap: TGpNamedNodeMap;
begin
  Result := TGpNamedNodeMap.Create(Self);
end;

// ---------- tag-specific element interfaces (26.b) ----------


constructor TGpNamedNodeMap.Create(AElement: TGpElement);
begin
  inherited Create;
  FElement := AElement;
end;

function TGpNamedNodeMap.GetLength: Integer;
begin
  Result := System.Length(FElement.FAttributes);
end;

function TGpNamedNodeMap.GetItems: TArray<TGpAttr>;
begin
  Result := FElement.GetAttributes;
end;

function TGpNamedNodeMap.Item(Index: Integer): TGpAttr;
begin
  if (Index < 0) or (Index >= System.Length(FElement.FAttributes)) then
    Exit(nil);
  Result := FElement.FAttributes[Index];
  Result.FExposed := True;
end;

function TGpNamedNodeMap.GetNamedItem(const AQualifiedName: string): TGpAttr;
begin
  Result := FElement.GetAttributeNode(AQualifiedName);
end;

function TGpNamedNodeMap.GetNamedItem(const AName: string; out AValue: TGpAttr): Boolean;
begin
  AValue := FElement.GetAttributeNode(AName);
  Result := AValue <> nil;
end;

function TGpNamedNodeMap.GetNamedItemNS(const ANamespaceURI, ALocalName: string): TGpAttr;
begin
  Result := FElement.GetAttributeNodeNS(ANamespaceURI, ALocalName);
end;

function TGpNamedNodeMap.SetNamedItem(AAttr: TGpAttr): TGpAttr;
begin
  Result := FElement.SetAttributeNode(AAttr);
end;

function TGpNamedNodeMap.SetNamedItemNS(AAttr: TGpAttr): TGpAttr;
begin
  Result := FElement.SetAttributeNodeNS(AAttr);
end;

function TGpNamedNodeMap.RemoveNamedItem(const AQualifiedName: string): TGpAttr;
begin
  Result := FElement.RemoveAttributeNode(FElement.GetAttributeNode(AQualifiedName));
end;

function TGpNamedNodeMap.RemoveNamedItemNS(const ANamespaceURI, ALocalName: string): TGpAttr;
begin
  Result := FElement.RemoveAttributeNode(FElement.GetAttributeNodeNS(ANamespaceURI, ALocalName));
end;

function TGpNamedNodeMap.Contains(const AName: string): Boolean;
begin
  Result := FElement.FindAttrIndex(AName) >= 0;
end;

function TGpElement.HasAttribute(const AName: string): Boolean;
begin
  Result := FindAttrIndex(AName) >= 0;
end;

function TGpElement.GetAttribute(const AName: string; out AValue: string): Boolean;
var
  I: Integer;
begin
  I := FindAttrIndex(AName);
  Result := I >= 0;
  if Result then
    AValue := FAttributes[I].FData
  else
    AValue := '';
end;

function TGpElement.GetAttributeOrDefault(const AName, ADefault: string): string;
begin
  if not GetAttribute(AName, Result) then
    Result := ADefault;
end;

procedure TGpElement.SetAttribute(const AName, AValue: string);
var
  I: Integer;
  Init: TGpAttrInit;
begin
  I := FindAttrIndex(AName);
  if I >= 0 then
  begin
    ChangeAttrValue(FAttributes[I], AValue);
    Exit;
  end;
  Init := Default(TGpAttrInit);
  if IsHTMLSerializationNamespace(FNamespaceURI) then
    Init.Name := LowerCase(AName)
  else
    Init.Name := AName;
  Init.Value := AValue;
  Init.HasValue := True;
  Init.LocalName := Init.Name;
  SetLength(FAttributes, System.Length(FAttributes) + 1);
  FAttributes[High(FAttributes)] := NewOwnedAttr(Init);
  EmitAttribute(Self, Init.Name, '', False);
end;

function TGpElement.HasAttributeNS(const ANamespaceURI, ALocalName: string): Boolean;
begin
  Result := FindAttrIndexNS(ANamespaceURI, ALocalName) >= 0;
end;

function TGpElement.GetAttributeNS(const ANamespaceURI, ALocalName: string; out AValue: string): Boolean;
var
  I: Integer;
begin
  I := FindAttrIndexNS(ANamespaceURI, ALocalName);
  Result := I >= 0;
  if Result then
    AValue := FAttributes[I].FData
  else
    AValue := '';
end;

function TGpElement.GetAttributeNS(const ANamespaceURI, ALocalName: string): string;
begin
  if not GetAttributeNS(ANamespaceURI, ALocalName, Result) then
    Result := '';
end;

procedure TGpElement.SetAttributeNS(const ANamespaceURI, AQualifiedName, AValue: string);
var
  I: Integer;
  Init: TGpAttrInit;
  A: TGpAttr;
  OldValue: string;
begin
  SplitQualifiedName(AQualifiedName, Init.Prefix, Init.LocalName);
  I := FindAttrIndexNS(ANamespaceURI, Init.LocalName);
  if I >= 0 then
  begin
    A := FAttributes[I];
    OldValue := A.FData;
    A.FName := AQualifiedName;
    A.FPrefix := Init.Prefix;
    A.FData := AValue;
    A.FHasValue := True;
    EmitAttribute(Self, A.FName, OldValue, True, ANamespaceURI);
    Exit;
  end;
  Init.Name := AQualifiedName;
  Init.Value := AValue;
  Init.HasValue := True;
  Init.NamespaceURI := ANamespaceURI;
  SetLength(FAttributes, System.Length(FAttributes) + 1);
  FAttributes[High(FAttributes)] := NewOwnedAttr(Init);
  EmitAttribute(Self, AQualifiedName, '', False, ANamespaceURI);
end;

procedure TGpElement.RemoveAttributeNS(const ANamespaceURI, ALocalName: string);
var
  I: Integer;
begin
  I := FindAttrIndexNS(ANamespaceURI, ALocalName);
  if I >= 0 then
    DeleteAttrAt(I);
end;

procedure TGpElement.RemoveAttribute(const AName: string);
var
  I: Integer;
begin
  I := FindAttrIndex(AName);
  if I >= 0 then
    DeleteAttrAt(I);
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

constructor TGpDOMTokenList.Create(AElement: TGpElement; const AAttrName: string);
begin
  inherited Create;
  FElement := AElement;
  FAttrName := AAttrName;
end;

function TGpDOMTokenList.Supports(const AToken: string): Boolean;
begin
  // class/part define no supported tokens: the spec throws TypeError;
  // staged as False (no exceptions cross the API).
  Result := False;
end;

function TGpDOMTokenList.GetLength: Integer;
begin
  if FElement = nil then
    Result := 0
  else
    Result := System.Length(SplitClassTokens(FElement.GetAttributeOrDefault(FAttrName, '')));
end;

function TGpDOMTokenList.GetItem(AIndex: Integer): string;
var
  Toks: TArray<string>;
begin
  Result := '';
  if FElement = nil then
    Exit;
  Toks := SplitClassTokens(FElement.GetAttributeOrDefault(FAttrName, ''));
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
    Result := string.Join(' ', SplitClassTokens(FElement.GetAttributeOrDefault(FAttrName, '')));
end;

procedure TGpDOMTokenList.SetValue(const AValue: string);
begin
  if FElement = nil then
    Exit;
  if AValue = '' then
    FElement.RemoveAttribute(FAttrName)
  else
    FElement.SetAttribute(FAttrName, AValue);
end;

function TGpDOMTokenList.Contains(const AToken: string): Boolean;
begin
  if FElement = nil then
    Exit(False);
  if FAttrName = 'class' then
    Exit(FElement.HasClass(AToken));
  for var T in SplitClassTokens(FElement.GetAttributeOrDefault(FAttrName, '')) do
    if T = AToken then
      Exit(True);
  Result := False;
end;

procedure TGpDOMTokenListWriteTokens(AElement: TGpElement; const AAttrName: string; const ATokens: TArray<string>);
var
  Normalized, Current: TArray<string>;
  Joined: string;
begin
  if AElement = nil then
    Exit;
  Normalized := NormalizeTokens(ATokens);
  Current := NormalizeTokens(SplitClassTokens(AElement.GetAttributeOrDefault(AAttrName, '')));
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
    AElement.RemoveAttribute(AAttrName)
  else
  begin
    Joined := string.Join(' ', Normalized);
    AElement.SetAttribute(AAttrName, Joined);
  end;
end;

procedure TGpDOMTokenList.Add(const ATokens: array of string);
var
  All: TArray<string>;
  T: string;
begin
  if FElement = nil then
    Exit;
  All := SplitClassTokens(FElement.GetAttributeOrDefault(FAttrName, ''));
  for T in ATokens do
  begin
    SetLength(All, System.Length(All) + 1);
    All[High(All)] := T;
  end;
  TGpDOMTokenListWriteTokens(FElement, FAttrName, All);
end;

procedure TGpDOMTokenList.Remove(const ATokens: array of string);
var
  All, Out_: TArray<string>;
  T, C: string;
  Drop: Boolean;
begin
  if FElement = nil then
    Exit;
  All := SplitClassTokens(FElement.GetAttributeOrDefault(FAttrName, ''));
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
  TGpDOMTokenListWriteTokens(FElement, FAttrName, Out_);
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
  All := SplitClassTokens(FElement.GetAttributeOrDefault(FAttrName, ''));
  for I := 0 to High(All) do
    if All[I] = AOldToken then
    begin
      All[I] := ANewToken;
      Break;
    end;
  TGpDOMTokenListWriteTokens(FElement, FAttrName, All);
  Result := True;
end;

function TGpDOMTokenList.GetEnumerator: TGpStringEnumerator;
begin
  if FElement = nil then
    Result := TGpStringEnumerator.Create(nil)
  else
    Result := TGpStringEnumerator.Create(SplitClassTokens(FElement.GetAttributeOrDefault(FAttrName, '')));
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
      Result := Result + AnsiUpperCase(Suffix[I + 1]);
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
  for A in FElement.FAttributes do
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
    if (N.Kind = gpNodeElement) and ElementMatchesListScope(TGpElement(N), Sels, Self) then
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
    if CharInSet(S[I], [#9, #10, #12, #13, ' ']) then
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
  FCharacterSet := 'UTF-8';
  FContentType := 'text/html';
  FDesignMode := 'off';
  // Unknown modification time: the current time (HTML spec).
  FLastModified := FormatDateTime('mm"/"dd"/"yyyy hh":"nn":"ss', Now);
end;

destructor TGpDocument.Destroy;
var
  I: Integer;
begin
  FreeAndNil(FWindow);
  FreeAndNil(FSelection);
  FreeAndNil(FStyleSheetsList);
  FreeAndNil(FFonts);
  FreeAndNil(FImplementation);
  for I := 0 to High(FCollections) do
    FreeAndNil(FCollections[I]);
  FreeAndNil(FAllCollection);
  FreeAndNil(FStyleSheetSets);
  for I := 0 to High(FCachedSheets) do
    FCachedSheets[I].Free;
  FCachedSheets := nil;
  FCachedSheetElements := nil;
  FCachedSheetSources := nil;
  FImageResources.Free;
  FSvgResources.Free;
  inherited Destroy;
end;

function TGpDocument.TryGetImageResource(const AUrl: string; out ABytes: TBytes): Boolean;
begin
  var Version: TGpImageResourceVersion;
  Result := TryGetImageResource(AUrl, ABytes, Version);
end;

function TGpDocument.TryGetImageResource(const AUrl: string; out ABytes: TBytes;
  out AVersion: TGpImageResourceVersion): Boolean;
begin
  ABytes := nil;
  AVersion := Default(TGpImageResourceVersion);
  var Image: TGpStoredImage;
  Result := (FImageResources <> nil) and FImageResources.TryGetValue(AUrl, Image);
  if Result then
  begin
    ABytes := Copy(Image.Bytes);
    AVersion := Image.Version;
  end;
end;

procedure TGpDocument.StoreImageResource(const AUrl: string; const ABytes: TBytes);
begin
  if FImageResources = nil then
    FImageResources := TDictionary<string, TGpStoredImage>.Create;
  var Image: TGpStoredImage;
  if FImageResources.TryGetValue(AUrl, Image) and (Length(Image.Bytes) = Length(ABytes)) and
     ((Length(ABytes) = 0) or CompareMem(@Image.Bytes[0], @ABytes[0], Length(ABytes))) then
    Exit;
  Image.Bytes := Copy(ABytes);
  Image.Version.Generation := TInterlocked.Increment(GImageGeneration);
  if Image.Version.Id = 0 then Image.Version.Id := Image.Version.Generation;
  FImageResources.AddOrSetValue(AUrl, Image);
  BumpMutation;
end;

procedure TGpDocument.SetSlotEventLoop(ALoop: TGpEventLoop);
begin
  if FSlotEventLoop = ALoop then
    Exit;
  FSlotEventLoop := ALoop;
  var Destination := ALoop;
  if Destination = nil then
    Destination := GpDefaultEventLoop;
  var Pending := Copy(GDomNotifications);
  for var Batch in Pending do
    if not Batch.Delivering and (Batch.EventLoop <> Destination) then
      for var I := 0 to High(Batch.Slots) do
      begin
        var Slot := Batch.Slots[I];
        if (Slot <> nil) and (Slot.OwnerDocument = Self) then
        begin
          Batch.Slots[I] := nil;
          SignalSlot(Slot);
        end;
      end;
end;

procedure TGpDocument.EnsureLayout;
begin
  if Assigned(FEnsureLayout) then FEnsureLayout();
end;

function GpSvgHref(const AElement: TGpElement): string;
begin
  if not AElement.GetAttribute('href', Result) then
    Result := AElement.GetAttributeNS('http://www.w3.org/1999/xlink', 'href');
  Result := Trim(Result);
end;

function GpSvgResourceUrl(const AElement: TGpElement; const AHref: string; out AId: string): string;
begin
  Result := '';
  AId := '';
  if AHref.StartsWith('#') then
  begin
    AId := TGpPercent.Decode(Copy(AHref, 2, MaxInt));
    Exit;
  end;
  if AHref = '' then
    Exit;
  var Base, Url: TGpUrl;
  if not TGpUrl.TryParse(AHref, Url) and
    not (TGpUrl.TryParse(AElement.BaseURI, Base) and TGpUrl.TryResolve(Base, AHref, Url)) then
    Exit;
  AId := Url.FragmentDecoded;
  Result := Url.Serialize;
  if Url.HasFragment then
    SetLength(Result, Length(Result) - Length(Url.Fragment) - 1);
end;

function GpSvgReference(const AElement: TGpElement; const AHref: string): TGpElement;
begin
  Result := nil;
  var Doc := AElement.OwnerDocument;
  if Doc = nil then
    Exit;
  var Id: string;
  var Url := GpSvgResourceUrl(AElement, AHref, Id);
  if Url = '' then
  begin
    if AHref.StartsWith('#') and (Id <> '') then
      Result := FindById(AElement.GetRootNode, Id);
    Exit;
  end;
  var Current := Doc.URL.Split(['#'], 2)[0];
  if Url = Current then
  begin
    if Id <> '' then
      Result := FindById(AElement.GetRootNode, Id);
    Exit;
  end;
  if (AElement.LocalName <> 'use') and (AElement.LocalName <> 'image') then
    Exit;
  var External: TGpDocument;
  if Doc.TryGetSvgResource(Url, External) and (External <> nil) then
  begin
    if AElement.LocalName = 'use' then
    begin
      var Owner, Requested, FinalUrl: TGpUrl;
      if not TGpUrl.TryParse(Current, Owner) or not TGpUrl.TryParse(Url, Requested) or
        not TGpUrl.TryParse(External.URL, FinalUrl) or
        not ((Owner.IsFile and Requested.IsFile and FinalUrl.IsFile) or
        ((Owner.IsHttp or Owner.IsHttps) and (Owner.OriginString = Requested.OriginString) and
        (Owner.OriginString = FinalUrl.OriginString))) then
        Exit;
    end;
    if Id = '' then
      Result := External.DocumentElement
    else
      Result := External.GetElementById(Id);
  end;
end;

function TGpDocument.TryGetSvgResource(const AUrl: string; out ADocument: TGpDocument): Boolean;
begin
  if FSvgResourceOwner <> nil then
    Exit(FSvgResourceOwner.TryGetSvgResource(AUrl, ADocument));
  ADocument := nil;
  Result := (FSvgResources <> nil) and FSvgResources.TryGetValue(AUrl, ADocument);
end;

procedure TGpDocument.StoreSvgResource(const AUrl: string; ADocument: TGpDocument);
begin
  if FSvgResourceOwner <> nil then
  begin
    FSvgResourceOwner.StoreSvgResource(AUrl, ADocument);
    Exit;
  end;
  if FSvgResources = nil then
    FSvgResources := TObjectDictionary<string, TGpDocument>.Create([doOwnsValues]);
  if ADocument <> nil then
    ADocument.FSvgResourceOwner := Self;
  var Existing: TGpDocument;
  if FSvgResources.TryGetValue(AUrl, Existing) then
  begin
    if Existing = ADocument then
      Exit;
    if Existing <> nil then
    begin
      ADocument.Free;
      Exit;
    end;
  end;
  FSvgResources.AddOrSetValue(AUrl, ADocument);
  BumpMutation;
end;

function TGpDocument.GetWindowTarget: TGpEventTarget;
begin
  if FWindow = nil then
    FWindow := TGpWindowEventTarget.Create;
  Result := FWindow;
end;

function TGpDocument.GetDefaultView: TObject;
begin
  Result := nil;
  if FBrowsingContextObj <> nil then
    Result := FWindow;
end;

procedure GpSetDocumentWindowTarget(ADocument: TGpDocument; ATarget: TGpEventTarget);
begin
  if ADocument.FWindow = ATarget then
    Exit;
  ADocument.FWindow.Free;
  ADocument.FWindow := ATarget;
end;

procedure GpSetDocumentNavigationHook(ADocument: TGpDocument; const AHook: TGpNavigationHook);
begin
  if ADocument <> nil then
    ADocument.FNavigationHook := AHook;
end;

function GpHasDocumentNavigationHook(ADocument: TGpDocument): Boolean;
begin
  Result := (ADocument <> nil) and Assigned(ADocument.FNavigationHook);
end;

function GpRequestDocumentNavigation(ADocument: TGpDocument; const AUrl, ATarget, AReferrer: string;
  AKind: TGpNavigationKind; const AMethod: string; const ABody: string): Boolean;
var
  Req: TGpNavigationRequest;
begin
  Req := Default(TGpNavigationRequest);
  Result := False;
  if ADocument = nil then
    Exit;
  if Assigned(ADocument.FNavigationHook) then
  begin
    Req.Url := AUrl;
    Req.Target := ATarget;
    Req.Referrer := AReferrer;
    Req.Kind := AKind;
    Req.Method := AMethod;
    Req.Body := ABody;
    ADocument.FNavigationHook(Req);
    Result := True;
  end
  else
    ADocument.FPendingNavigationUrl := AUrl;
end;

procedure GpSetDocumentBrowsingContext(ADocument: TGpDocument; AContext: TObject);
begin
  if ADocument <> nil then
    ADocument.FBrowsingContextObj := AContext;
end;

function GpDocumentBrowsingContext(ADocument: TGpDocument): TObject;
begin
  Result := nil;
  if ADocument <> nil then
    Result := ADocument.FBrowsingContextObj;
end;

procedure GpSetDocumentScriptExecutor(ADocument: TGpDocument; const AExecutor: TGpScriptExecutor);
begin
  if ADocument <> nil then
    ADocument.FScriptExecutor := AExecutor;
end;

function GpDocumentScriptExecutor(ADocument: TGpDocument): TGpScriptExecutor;
begin
  Result := nil;
  if ADocument <> nil then
    Result := ADocument.FScriptExecutor;
end;

function GpExecuteDocumentScript(ADocument: TGpDocument; const ASource, ABaseUrl: string): TGpScriptResult;
begin
  Result.Ok := False;
  Result.ErrorMessage := '';
  if (ADocument <> nil) and Assigned(ADocument.FScriptExecutor) then
  begin
    try
      Result := ADocument.FScriptExecutor(ADocument, ASource, ABaseUrl);
    except
      on E: Exception do
      begin
        Result.Ok := False;
        Result.ErrorMessage := E.Message;
      end;
    end;
  end
  else
    Result.ErrorMessage := 'no script executor installed for this document';
end;

procedure GpSetDocumentImportResolver(ADocument: TGpDocument; const AResolver: TGpImportResolver);
begin
  if ADocument <> nil then
    ADocument.FImportResolver := AResolver;
end;

procedure GpSetElementSheetText(AElement: TGpElement; const AText: string; const AUrl: string);
begin
  if AElement <> nil then
  begin
    if not AElement.FHasSheetText or (AElement.FSheetText <> AText) or (AElement.FSheetUrl <> AUrl) then
      BumpMutation;
    AElement.FSheetText := AText;
    AElement.FSheetUrl := AUrl;
    AElement.FHasSheetText := True;
  end;
end;

function GpElementSheetText(AElement: TGpElement): string;
begin
  Result := '';
  if AElement <> nil then
    Result := AElement.FSheetText;
end;

function GpElementSheetLoaded(AElement: TGpElement): Boolean;
begin
  Result := (AElement <> nil) and AElement.FHasSheetText;
end;

procedure GpSetDocumentViewportHooks(ADocument: TGpDocument;
  const AScrollIntoView: TGpScrollIntoViewHook;
  const AElementFromPoint: TGpElementFromPointHook;
  const AElementsFromPoint: TGpElementsFromPointHook);
begin
  if ADocument <> nil then
  begin
    ADocument.FScrollIntoViewHook := AScrollIntoView;
    ADocument.FElementFromPointHook := AElementFromPoint;
    ADocument.FElementsFromPointHook := AElementsFromPoint;
  end;
end;

function GpSetElementScrollMetrics(AElement: TGpElement; AClientW, AClientH, AScrollW, AScrollH: Double;
  ACanScrollX, ACanScrollY, AClampOffsets: Boolean): Boolean;
begin
  Result := False;
  if AElement = nil then
    Exit;
  AElement.FClientWidth := AClientW;
  AElement.FClientHeight := AClientH;
  AElement.FScrollWidthM := AScrollW;
  AElement.FScrollHeightM := AScrollH;
  AElement.FScrollLeftMax := 0;
  AElement.FScrollTopMax := 0;
  if ACanScrollX and (AScrollW > AClientW) then
    AElement.FScrollLeftMax := AScrollW - AClientW;
  if ACanScrollY and (AScrollH > AClientH) then
    AElement.FScrollTopMax := AScrollH - AClientH;

  if AClampOffsets then
  begin
    if AElement.FScrollLeft > AElement.FScrollLeftMax then
    begin
      AElement.FScrollLeft := AElement.FScrollLeftMax;
      Result := True;
    end;
    if AElement.FScrollTop > AElement.FScrollTopMax then
    begin
      AElement.FScrollTop := AElement.FScrollTopMax;
      Result := True;
    end;
  end;
end;

procedure GpSetDocumentGeometryHooks(ADocument: TGpDocument;
  const AElementRects: TGpElementRectsHook;
  const ACaretHit: TGpCaretHitHook; const AEnsureLayout: TProc);
begin
  if ADocument <> nil then
  begin
    ADocument.FElementRectsHook := AElementRects;
    ADocument.FCaretHitHook := ACaretHit;
    ADocument.FEnsureLayout := AEnsureLayout;
  end;
end;

{ ---- clipboard (51) ---- }

function TGpMemoryClipboard.GetText: string;
begin
  Result := FText;
end;

procedure TGpMemoryClipboard.SetText(const AText: string);
begin
  FText := AText;
end;

function GpDocumentClipboard(ADocument: TGpDocument): IGpClipboardSink;
begin
  Result := nil;
  if ADocument <> nil then
  begin
    if ADocument.FClipboardSink = nil then
      ADocument.FClipboardSink := TGpMemoryClipboard.Create;
    Result := ADocument.FClipboardSink;
  end;
end;

procedure GpSetDocumentClipboard(ADocument: TGpDocument; ASink: IGpClipboardSink);
begin
  if ADocument <> nil then
    ADocument.FClipboardSink := ASink;
end;

{ ---- constraint validation (51) ---- }

constructor TGpValidityState.Create(AOwner: TGpElement);
begin
  inherited Create;
  FOwner := AOwner;
end;

function TGpValidityState.Flags: TGpValidityStateFlags;
begin
  Result := Default(TGpValidityStateFlags);
  if FOwner <> nil then
    Result := FOwner.ComputeValidityFlags;
end;

function TGpValidityState.GetFlag(AIndex: Integer): Boolean;
var
  F: TGpValidityStateFlags;
begin
  F := Flags;
  case AIndex of
    0: Result := F.ValueMissing;
    1: Result := F.TypeMismatch;
    2: Result := F.PatternMismatch;
    3: Result := F.TooLong;
    4: Result := F.TooShort;
    5: Result := F.RangeUnderflow;
    6: Result := F.RangeOverflow;
    7: Result := F.StepMismatch;
    8: Result := F.BadInput;
    9: Result := F.CustomError;
  else
    Result := not (F.ValueMissing or F.TypeMismatch or F.PatternMismatch or
      F.TooLong or F.TooShort or F.RangeUnderflow or F.RangeOverflow or
      F.StepMismatch or F.BadInput or F.CustomError);
  end;
end;

function TGpElement.ComputeValidityFlags: TGpValidityStateFlags;
begin
  Result := Default(TGpValidityStateFlags);
  Result.CustomError := FCustomValidityMessage <> '';
end;

function TGpElement.GetCustomValidityMessage: string;
begin
  Result := FCustomValidityMessage;
end;

procedure TGpElement.SetCustomValidityMessage(const AValue: string);
begin
  FCustomValidityMessage := AValue;
end;

function TGpElement.ValidityStateObject: TGpValidityState;
begin
  if FValidityObj = nil then
    FValidityObj := TGpValidityState.Create(Self);
  Result := FValidityObj;
end;

procedure TGpElement.CommitPendingChange;
begin
  // Default: no pending user edit (editable controls override).
end;

function TGpElement.ExecEditingCommand(const ACommand: string; AShowUI: Boolean;
  const AValue: string): Boolean;
begin
  Result := False; // editable controls override (51)
end;

function TGpElement.SupportsEditingCommand(const ACommand: string): Boolean;
begin
  Result := False; // editable controls override (51)
end;

function TGpElement.DropText(const AText: string): Boolean;
begin
  Result := False; // editable controls override (51)
end;

function GpValidationMessageFor(AElement: TGpElement): string;
var
  F: TGpValidityStateFlags;
begin
  Result := '';
  if AElement = nil then
    Exit;
  F := AElement.ComputeValidityFlags;
  if F.CustomError then
    Exit(AElement.GetCustomValidityMessage);
  if F.ValueMissing then
    Result := 'Please fill out this field.'
  else if F.TypeMismatch then
    Result := 'Please enter a valid value.'
  else if F.PatternMismatch then
    Result := 'Please match the requested format.'
  else if F.TooLong then
    Result := 'Please shorten this text.'
  else if F.TooShort then
    Result := 'Please lengthen this text.'
  else if F.RangeUnderflow then
    Result := 'Please enter a larger value.'
  else if F.RangeOverflow then
    Result := 'Please enter a smaller value.'
  else if F.StepMismatch then
    Result := 'Please enter a valid value.'
  else if F.BadInput then
    Result := 'Please enter a valid value.';
end;

{ ---- focusability + sequential navigation (51) ---- }

function IsNativelyFocusableByTag(AElement: TGpElement): Boolean;
var
  LName: string;
begin
  Result := False;
  if AElement = nil then
    Exit;
  LName := LowerCase(AElement.LocalName);
  if (LName = 'button') or (LName = 'select') or (LName = 'textarea') or
     (LName = 'summary') or (LName = 'iframe') then
    Exit(True);
  if LName = 'input' then
    Exit(LowerCase(AElement.GetAttributeOrDefault('type', 'text')) <> 'hidden');
  if ((LName = 'a') or (LName = 'area')) and AElement.HasAttribute('href') then
    Exit(True);
end;

function ElementTabIndex(AElement: TGpElement): Integer;
var
  Raw: string;
begin
  // Sequential-order key (51): explicit tabindex parsed (unparseable
  // treated as 0), natively focusable without tabindex = 0, else -1
  // (not in sequential navigation).
  if AElement = nil then
    Exit(-1);
  if AElement.HasAttribute('tabindex') then
  begin
    Raw := AElement.GetAttributeOrDefault('tabindex', '');
    if not TryStrToInt(Trim(Raw), Result) then
      Result := 0;
    Exit;
  end;
  if IsNativelyFocusableByTag(AElement) then
    Result := 0
  else
    Result := -1;
end;

function GpIsFocusableElement(AElement: TGpElement): Boolean;
begin
  Result := False;
  if (AElement = nil) or AElement.HasAttribute('hidden') then
    Exit;
  if AElement.HasAttribute('disabled') and
     (AElement is TGpElement) and IsNativelyFocusableByTag(AElement) then
    Exit;
  if IsNativelyFocusableByTag(AElement) then
    Exit(True);
  if AElement.HasAttribute('tabindex') then
    Exit(True);
end;

procedure CollectFocusable(ANode: TGpNode; AList: TList<TGpElement>);
var
  C: TGpNode;
begin
  if ANode = nil then
    Exit;
  if (ANode.Kind = gpNodeElement) and GpIsFocusableElement(TGpElement(ANode)) then
  begin
    var TI := ElementTabIndex(TGpElement(ANode));
    if TI >= 0 then
      AList.Add(TGpElement(ANode));
  end;
  for C in ANode.ChildNodes do
    CollectFocusable(C, AList);
end;

function GpFocusNextElement(ADocument: TGpDocument; AForward: Boolean): Boolean;
var
  List: TList<TGpElement>;
  Positive: TList<TGpElement>;
  Ordered: TList<TGpElement>;
  El: TGpElement;
  Current, Next: TGpElement;
  Idx, I, J, BestTI: Integer;
begin
  Result := False;
  if ADocument = nil then
    Exit;
  List := TList<TGpElement>.Create;
  Positive := TList<TGpElement>.Create;
  Ordered := TList<TGpElement>.Create;
  try
    CollectFocusable(ADocument, List);
    if List.Count = 0 then
      Exit;
    // Positive tabindex first (ascending, tree order tiebreak, stable),
    // then tabindex 0 / absent in tree order.
    for I := 0 to List.Count - 1 do
      if ElementTabIndex(List[I]) > 0 then
        Positive.Add(List[I]);
    for I := 1 to Positive.Count - 1 do
    begin
      El := Positive[I];
      BestTI := ElementTabIndex(El);
      J := I - 1;
      while (J >= 0) and (ElementTabIndex(Positive[J]) > BestTI) do
      begin
        Positive[J + 1] := Positive[J];
        Dec(J);
      end;
      Positive[J + 1] := El;
    end;
    for El in Positive do
      Ordered.Add(El);
    for El in List do
      if ElementTabIndex(El) = 0 then
        Ordered.Add(El);
    Current := FindFocusedInTree(ADocument);
    Idx := -1;
    for I := 0 to Ordered.Count - 1 do
      if Ordered[I] = Current then
      begin
        Idx := I;
        Break;
      end;
    if AForward then
    begin
      if Idx < 0 then
        Next := Ordered[0]
      else
        Next := Ordered[(Idx + 1) mod Ordered.Count];
    end
    else
    begin
      if Idx < 0 then
        Next := Ordered[Ordered.Count - 1]
      else
        Next := Ordered[(Idx - 1 + Ordered.Count) mod Ordered.Count];
    end;
    DoFocusElement(Next, True);
    Result := True;
  finally
    List.Free;
    Positive.Free;
    Ordered.Free;
  end;
end;

{ ---- trusted input dispatch (51) ---- }

function FocusedOrBodyElement(ADocument: TGpDocument): TGpElement;
begin
  Result := nil;
  if ADocument = nil then
    Exit;
  Result := FindFocusedInTree(ADocument);
  if Result = nil then
    Result := ADocument.Body;
  if Result = nil then
    Result := ADocument.DocumentElement;
end;

function GpDispatchKeyEvent(ADocument: TGpDocument; const AInput: TGpKeyInput;
  AKeyDown: Boolean): Boolean;
var
  Target: TGpElement;
  Init: TGpKeyboardEventInit;
  Ev: TGpKeyboardEvent;
begin
  Result := True;
  Target := FocusedOrBodyElement(ADocument);
  if Target = nil then
    Exit;
  Init := TGpKeyboardEventInit.Default;
  Init.Bubbles := True;
  Init.Cancelable := True;
  Init.Key := AInput.Key;
  Init.Code := AInput.Code;
  Init.CtrlKey := AInput.CtrlKey;
  Init.AltKey := AInput.AltKey;
  Init.ShiftKey := AInput.ShiftKey;
  Init.MetaKey := AInput.MetaKey;
  Init.&Repeat := AInput.&Repeat;
  if AKeyDown then
    Ev := TGpKeyboardEvent.Create('keydown', Init)
  else
    Ev := TGpKeyboardEvent.Create('keyup', Init);
  try
    Ev.MarkTrusted;
    Result := Target.DispatchEvent(Ev);
  finally
    Ev.Free;
  end;
end;

function GpDispatchMouseEvent(ATarget: TGpElement; const AType: string;
  AButton: Integer; AX: Double; AY: Double): Boolean;
var
  Init: TGpMouseEventInit;
  Ev: TGpMouseEvent;
begin
  if ATarget = nil then
    Exit(False);
  Init := TGpMouseEventInit.Default;
  Init.Bubbles := True;
  Init.Cancelable := True;
  Init.Button := AButton;
  Init.ClientX := AX;
  Init.ClientY := AY;
  Ev := TGpMouseEvent.Create(AType, Init);
  try
    Ev.MarkTrusted;
    Result := ATarget.DispatchEvent(Ev);
  finally
    Ev.Free;
  end;
end;

function GpDispatchCompositionEvent(ADocument: TGpDocument;
  const AType, AData: string): Boolean;
var
  Target: TGpElement;
  Init: TGpCompositionEventInit;
  Ev: TGpCompositionEvent;
begin
  Init := Default(TGpCompositionEventInit);
  Result := True;
  Target := FocusedOrBodyElement(ADocument);
  if Target = nil then
    Exit;
  Init.Bubbles := True;
  Init.Cancelable := True;
  Init.Composed := False;
  Init.View := nil;
  Init.Detail := 0;
  Init.Data := AData;
  Ev := TGpCompositionEvent.Create(AType, Init);
  try
    Ev.MarkTrusted;
    Result := Target.DispatchEvent(Ev);
  finally
    Ev.Free;
  end;
end;

{ ---- drag and drop (51) ---- }

function MakeDragEvent(const AType: string; ATransfer: TGpDataTransfer): TGpDragEvent;
var
  Init: TGpDragEventInit;
begin
  Init := Default(TGpDragEventInit);
  Init.Mouse := TGpMouseEventInit.Default;
  Init.Mouse.Bubbles := True;
  Init.Mouse.Cancelable := True;
  Init.DataTransfer := ATransfer;
  Result := TGpDragEvent.Create(AType, Init);
end;

function GpBeginDrag(ASource: TGpElement; ATransfer: TGpDataTransfer): Boolean;
var
  Ev: TGpDragEvent;
begin
  Result := False;
  if (ASource = nil) or (ATransfer = nil) then
    Exit;
  Ev := MakeDragEvent('dragstart', ATransfer);
  try
    Ev.MarkTrusted;
    Result := ASource.DispatchEvent(Ev);
  finally
    Ev.Free;
  end;
end;

function GpDispatchDragOver(ATarget: TGpElement; ATransfer: TGpDataTransfer): Boolean;
var
  Ev: TGpDragEvent;
begin
  Result := False;
  if (ATarget = nil) or (ATransfer = nil) then
    Exit;
  Ev := MakeDragEvent('dragover', ATransfer);
  try
    Ev.MarkTrusted;
    ATarget.DispatchEvent(Ev);
    Result := Ev.DefaultPrevented; // drop allowed only when canceled
  finally
    Ev.Free;
  end;
end;

function GpDropOnElement(ATarget: TGpElement; ATransfer: TGpDataTransfer): Boolean;
var
  Ev: TGpDragEvent;
begin
  Result := False;
  if (ATarget = nil) or (ATransfer = nil) then
    Exit;
  Ev := MakeDragEvent('drop', ATransfer);
  try
    Ev.MarkTrusted;
    if not ATarget.DispatchEvent(Ev) then
      Exit;
  finally
    Ev.Free;
  end;
  Result := ATarget.DropText(ATransfer.GetData('text/plain'));
end;

procedure GpEndDrag(ASource: TGpElement; ATransfer: TGpDataTransfer);
var
  Ev: TGpDragEvent;
begin
  if (ASource = nil) or (ATransfer = nil) then
    Exit;
  Ev := MakeDragEvent('dragend', ATransfer);
  try
    Ev.MarkTrusted;
    ASource.DispatchEvent(Ev);
  finally
    Ev.Free;
  end;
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
  Result.FExplicitNullNamespace := ANamespaceURI = '';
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

function TGpDocument.CreateAttribute(const ALocalName: string): TGpAttr;
begin
  Result := TGpAttr.Create(LowerCase(ALocalName));
  Result.FOwnerDocument := Self;
end;

function TGpDocument.CreateAttributeNS(const ANamespaceURI, AQualifiedName: string): TGpAttr;
begin
  Result := TGpAttr.CreateNS(ANamespaceURI, AQualifiedName);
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
  Result := FirstMatchList(ARoot, TGpCss.ParseSelectorList(ASelector), ScopeElementFor(ARoot), QueryShadowHost(ARoot));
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
    CollectMatchesList(ARoot, Sels, L, ScopeElementFor(ARoot), QueryShadowHost(ARoot));
    Result := L.ToArray;
  finally
    L.Free;
  end;
end;

// ---------- Document members (W1) ----------

function TGpDocument.GetImplementation: TGpDOMImplementation;
begin
  if FImplementation = nil then
    FImplementation := TGpDOMImplementation.Create(Self);
  Result := FImplementation;
end;

function TGpDocument.GetCompatMode: string;
begin
  if FMode = gpDocQuirks then
    Result := 'BackCompat'
  else
    Result := 'CSS1Compat';
end;

function TGpDocument.GetDoctype: TGpDocumentType;
var
  C: TGpNode;
begin
  for C in ChildNodes do
    if C.Kind = gpNodeDocumentType then
      Exit(TGpDocumentType(C));
  Result := nil;
end;

function TGpDocument.GetDomain: string;
var
  U: TGpUrl;
begin
  // A domain set through the setter wins over the URL host (64.c minimal
  // store; host-suffix validation / origin relaxation is owned by 57).
  if FDomain <> '' then
    Result := FDomain
  else if TGpUrl.TryParse(FURL, U) then
    Result := U.HostName
  else
    Result := '';
end;

procedure TGpDocument.SetDomain(const AValue: string);
begin
  // Records the document domain (the getter returns it once set). Full
  // origin relaxation (host-suffix validation, security) is owned by 57;
  // the minimal store (64.c) keeps the value but does not filter cookies
  // by it.
  FDomain := AValue;
end;

function TGpDocument.GetCookie: string;
begin
  // The document's cookies as "name=value; name2=value2" (64.c minimal
  // store; domain/path/expiry filtering is 57).
  Result := string.Join('; ', FCookies);
end;

procedure TGpDocument.SetCookie(const AValue: string);
var
  S, Name, Val, Existing, ExpName: string;
  Semi, Eq, ExpEq, I: Integer;
begin
  // Minimal set: the first "name=value" pair (before the first ';'); the
  // name replaces any existing cookie of the same name. Attributes
  // (Expires/Path/Domain/SameSite/Secure) are ignored (64.c; 57 owns them).
  S := AValue;
  Semi := Pos(';', S);
  if Semi > 0 then
    S := Copy(S, 1, Semi - 1);
  S := Trim(S);
  if S = '' then
    Exit;
  Eq := Pos('=', S);
  if Eq > 0 then
  begin
    Name := Trim(Copy(S, 1, Eq - 1));
    Val := Copy(S, Eq + 1, MaxInt);
  end
  else
    begin
      Name := S;
      Val := '';
    end;
  if Name = '' then
    Exit;
  for I := 0 to High(FCookies) do
  begin
    Existing := FCookies[I];
    ExpEq := Pos('=', Existing);
    if ExpEq > 0 then
      ExpName := Copy(Existing, 1, ExpEq - 1)
    else
      ExpName := Existing;
    if ExpName = Name then
    begin
      FCookies[I] := Name + '=' + Val;
      Exit;
    end;
  end;
  SetLength(FCookies, Length(FCookies) + 1);
  FCookies[High(FCookies)] := Name + '=' + Val;
end;

function TGpDocument.GetDir: string;
var
  E: TGpElement;
begin
  E := DocumentElement;
  if E = nil then
    Result := ''
  else
    Result := E.Dir;
end;

procedure TGpDocument.SetDir(const AValue: string);
var
  E: TGpElement;
begin
  E := DocumentElement;
  if E <> nil then
    E.Dir := AValue;
end;

function IsHtmlTag(E: TGpElement; const ALocal: string): Boolean;
begin
  Result := IsHTMLSerializationNamespace(E.FNamespaceURI) and SameText(E.LocalName, ALocal);
end;

function TGpDocument.GetCollection(AIndex: Integer): TGpHTMLCollection;
var
  P: TGpElementPredicate;
begin
  if FCollections[AIndex] = nil then
  begin
    case AIndex of
      0: P := function(E: TGpElement): Boolean begin Result := IsHtmlTag(E, 'img'); end;
      1, 2: P := function(E: TGpElement): Boolean begin Result := IsHtmlTag(E, 'embed'); end;
      3: P := function(E: TGpElement): Boolean
           begin
             Result := (IsHtmlTag(E, 'a') or IsHtmlTag(E, 'area')) and E.HasAttribute('href');
           end;
      4: P := function(E: TGpElement): Boolean begin Result := IsHtmlTag(E, 'form'); end;
      5: P := function(E: TGpElement): Boolean begin Result := IsHtmlTag(E, 'script'); end;
      6: P := function(E: TGpElement): Boolean
           begin
             Result := IsHtmlTag(E, 'a') and E.HasAttribute('name');
           end;
    else
      P := function(E: TGpElement): Boolean begin Result := False; end;
    end;
    FCollections[AIndex] := TGpHTMLCollection.CreateByPredicate(Self, P);
  end;
  Result := FCollections[AIndex];
end;

function TGpDocument.GetAll: TGpHTMLAllCollection;
begin
  if FAllCollection = nil then
    FAllCollection := TGpHTMLAllCollection.CreateAll(Self);
  Result := FAllCollection;
end;

const
  BodyColorAttrs: array[0..4] of string = ('text', 'link', 'vlink', 'alink', 'bgcolor');

function TGpDocument.GetBodyColor(AIndex: Integer): string;
var
  B: TGpElement;
begin
  B := Body;
  if (B = nil) or not IsHtmlTag(B, 'body') then
    Result := ''
  else
    Result := B.GetAttributeOrDefault(BodyColorAttrs[AIndex], '');
end;

procedure TGpDocument.SetBodyColor(AIndex: Integer; const AValue: string);
var
  B: TGpElement;
begin
  B := Body;
  if (B <> nil) and IsHtmlTag(B, 'body') then
    B.SetAttribute(BodyColorAttrs[AIndex], AValue);
end;

function TGpDocument.GetFalse: Boolean;
begin
  Result := False;
end;

function TGpDocument.GetTrue: Boolean;
begin
  Result := True;
end;

function TGpDocument.GetLocation: TObject;
begin
  Result := nil; // W7: document.location via the browsing context
end;

function TGpDocument.GetParsedPromise: TObject;
begin
  Result := nil; // 45: document.parsed Promise
end;

function TGpDocument.GetContentLoadedPromise: TObject;
begin
  Result := nil; // 45: document.contentLoaded Promise
end;

function TGpDocument.GetLoadedPromise: TObject;
begin
  Result := nil; // 45: document.loaded Promise
end;

function TGpDocument.GetDocumentCustomElementRegistry: TObject;
begin
  Result := nil; // 46: the functional registry is the JS customElements
end;

function TGpDocument.GetTimeline: TObject;
begin
  Result := nil; // W12: DocumentTimeline
end;

function TGpDocument.GetFeaturePolicy: TObject;
begin
  Result := nil; // W17: FeaturePolicy
end;

function TGpDocument.GetFragmentDirective: TObject;
begin
  Result := nil; // deferred: chrome-only in Gecko (COVERAGE.md)
end;

function TGpDocument.GetActiveViewTransition: TObject;
begin
  Result := nil; // W12: ViewTransition
end;

function TGpDocument.GetCurrentScript: TGpElement;
begin
  Result := nil; // 50: set only while a parser-inserted script runs
end;

function TGpDocument.GetPointerLockElement: TGpElement;
begin
  Result := nil; // W7: pointer lock
end;

function TGpDocument.GetFullscreenElement: TGpElement;
begin
  Result := nil; // W7: fullscreen
end;

function TGpDocument.GetPictureInPictureElement: TGpElement;
begin
  Result := nil; // W16: Picture-in-Picture
end;

function TGpDocument.GetEmptyString: string;
begin
  Result := '';
end;

procedure TGpDocument.SetIgnoredString(const AValue: string);
begin
end;

function TGpDocument.GetVisibilityState: string;
begin
  Result := 'hidden'; // no browsing context (49)
end;

function TGpDocument.GetStyleSheetSets: TGpDOMStringList;
begin
  if FStyleSheetSets = nil then
    FStyleSheetSets := TGpDOMStringList.Create(nil);
  Result := FStyleSheetSets;
end;

function TGpDocument.GetScrollingElement: TGpElement;
begin
  if FMode = gpDocQuirks then
    Result := Body
  else
    Result := DocumentElement;
end;

function TGpDocument.GetRootElement: TGpElement;
var
  E: TGpElement;
begin
  E := DocumentElement;
  if (E <> nil) and (E.FNamespaceURI = 'http://www.w3.org/2000/svg') and SameText(E.LocalName, 'svg') then
    Result := E
  else
    Result := nil;
end;

function FindFocusedElement(const ANode: TGpNode): TGpElement;
var
  C: TGpNode;
begin
  Result := nil;
  if ANode = nil then
    Exit;
  if (ANode.Kind = gpNodeElement) and TGpElement(ANode).FFocused then
    Exit(TGpElement(ANode));
  for C in ANode.ChildNodes do
  begin
    Result := FindFocusedElement(C);
    if Result <> nil then
      Exit;
  end;
end;

function TGpDocument.GetActiveElement: TGpElement;
begin
  // The focused element while it is in this document's tree (31.a);
  // the body (else the document element) otherwise, as before. Found
  // by scanning, so a freed focused element can never dangle here.
  Result := FindFocusedElement(Self);
  if Result = nil then
  begin
    Result := Body;
    if Result = nil then
      Result := DocumentElement;
  end;
end;

function TGpDocument.GetAdoptedStyleSheets: TArray<TObject>;
begin
  Result := nil;
end;

function TGpDocument.ElementFromPoint(AX, AY: Double): TGpElement;
begin
  Result := nil;
  if Assigned(FElementFromPointHook) then
    Result := FElementFromPointHook(AX, AY);
end;

function TGpDocument.ElementsFromPoint(AX, AY: Double): TGpElementList;
begin
  Result := nil;
  if Assigned(FElementsFromPointHook) then
    Result := FElementsFromPointHook(AX, AY);
end;

function TGpDocument.GetAnimations: TArray<TObject>;
begin
  Result := nil;
end;

function TGpDocument.GetElementsByTagNameNS(const ANamespaceURI, ALocalName: string): TGpHTMLCollection;
var
  NS, Local: string;
begin
  NS := ANamespaceURI;
  Local := ALocalName;
  Result := TGpHTMLCollection.CreateByPredicate(Self,
    function(E: TGpElement): Boolean
    begin
      Result := ((NS = '*') or (E.FNamespaceURI = NS)) and
        ((Local = '*') or (E.LocalName = Local));
    end);
end;

function TGpDocument.GetElementsByName(const AName: string): TGpElementList;
var
  L: TGpElementList;
begin
  L := nil;
  CollectByPredicate(Self,
    function(E: TGpElement): Boolean
    begin
      Result := IsHTMLSerializationNamespace(E.FNamespaceURI) and
        (E.GetAttributeOrDefault('name', #0) = AName);
    end, L);
  Result := L;
end;

function TGpDocument.ImportNode(ANode: TGpNode; ADeep: Boolean): TGpNode;
begin
  if (ANode = nil) or (ANode.Kind = gpNodeDocument) then
    Exit(nil);
  Result := ANode.Clone(ADeep);
  SetOwnerDocumentRecursive(Result, Self);
end;

function TGpDocument.AdoptNode(ANode: TGpNode): TGpNode;
begin
  if (ANode = nil) or (ANode.Kind = gpNodeDocument) then
    Exit(nil);
  if ANode.Kind = gpNodeAttribute then
  begin
    if TGpAttr(ANode).OwnerElement <> nil then
      TGpAttr(ANode).OwnerElement.RemoveAttributeNode(TGpAttr(ANode));
  end
  else if ANode.Parent <> nil then
    ANode.Parent.RemoveChild(ANode);
  SetOwnerDocumentRecursive(ANode, Self);
  Result := ANode;
end;

function TGpDocument.CreateEvent(const AInterface: string): TGpEvent;
var
  I: string;
begin
  I := LowerCase(AInterface);
  if (I = 'event') or (I = 'events') or (I = 'htmlevents') or (I = 'svgevents') then
    Result := TGpEvent.Create('')
  else if I = 'customevent' then
    Result := TGpCustomEvent.Create('')
  else if (I = 'uievent') or (I = 'uievents') then
    Result := TGpUIEvent.Create('', Default(TGpUIEventInit))
  else if (I = 'mouseevent') or (I = 'mouseevents') then
    Result := TGpMouseEvent.Create('', Default(TGpMouseEventInit))
  else if I = 'keyboardevent' then
    Result := TGpKeyboardEvent.Create('', Default(TGpKeyboardEventInit))
  else if I = 'focusevent' then
    Result := TGpFocusEvent.Create('', Default(TGpFocusEventInit))
  else if I = 'beforeunloadevent' then
    Result := TGpBeforeUnloadEvent.Create('')
  else if I = 'compositionevent' then
    Result := TGpCompositionEvent.Create('', Default(TGpCompositionEventInit))
  else if I = 'dragevent' then
    Result := TGpDragEvent.Create('', Default(TGpDragEventInit))
  else if I = 'hashchangeevent' then
    Result := TGpHashChangeEvent.Create('', Default(TGpHashChangeEventInit))
  else if I = 'messageevent' then
    Result := TGpMessageEvent.Create('', Default(TGpMessageEventInit))
  else if I = 'storageevent' then
    Result := TGpStorageEvent.Create('', Default(TGpStorageEventInit))
  else if I = 'textevent' then
    Result := TGpTextEvent.Create('', TGpUIEventInit.Default)
  else if I = 'touchevent' then
    Result := TGpTouchEvent.Create('', Default(TGpTouchEventInit))
  else
    Result := nil; // NotSupportedError (staged as nil)
end;

class function TGpDocument.ParseHTMLUnsafe(const AHtml: string; ASanitizer: TObject): TGpDocument;
begin
  if ASanitizer is TGpSanitizer then
  begin
    Result := TGpHtmlTreeBuilder.Build(AHtml, False, False);
    TGpSanitizer(ASanitizer).Sanitize(Result, False);
    TGpHtmlTreeBuilder.ActivateDeclarativeShadowRoots(Result);
  end
  else
    Result := TGpDocument.Parse(AHtml);
end;

class function TGpDocument.ParseHTML(const AHtml: string; ASanitizer: TObject): TGpDocument;
begin
  Result := TGpHtmlTreeBuilder.Build(AHtml, False, False);
  ResolveSanitizer(ASanitizer).Sanitize(Result, True);
  TGpHtmlTreeBuilder.ActivateDeclarativeShadowRoots(Result);
end;

procedure TGpDocument.Open;
begin
  Clear;
  FWriteBuffer := '';
  FWriteOpen := True;
  FReadyState := gpReadyLoading;
end;

procedure TGpDocument.Write(const AText: string);
begin
  if not FWriteOpen then
    Open;
  FWriteBuffer := FWriteBuffer + AText;
end;

procedure TGpDocument.Writeln(const AText: string);
begin
  Write(AText + #10);
end;

procedure TGpDocument.Close;
var
  D: TGpDocument;
begin
  if not FWriteOpen then
    Exit;
  FWriteOpen := False;
  D := TGpDocument.Parse(FWriteBuffer, FScriptingEnabled);
  try
    while D.FirstChild <> nil do
      AppendChild(D.RemoveChild(D.FirstChild));
    FMode := D.FMode;
  finally
    D.Free;
  end;
  FWriteBuffer := '';
  FReadyState := gpReadyComplete;
end;

function TGpDocument.HasFocus: Boolean;
begin
  // True while a focused element is in this document's tree (31.a state).
  Result := FindFocusedElement(Self) <> nil;
end;

function TGpDocument.ExecCommand(const ACommandId: string; AShowUI: Boolean; const AValue: string): Boolean;
var
  El: TGpElement;
begin
  // copy/cut/paste/selectAll on the focused editable control (51);
  // other commands remain unsupported (W13).
  Result := False;
  El := FindFocusedInTree(Self);
  if El <> nil then
    Result := El.ExecEditingCommand(LowerCase(Trim(ACommandId)), AShowUI, AValue);
end;

function TGpDocument.QueryCommandEnabled(const ACommandId: string): Boolean;
var
  El: TGpElement;
begin
  Result := False;
  El := FindFocusedInTree(Self);
  if El <> nil then
    Result := El.SupportsEditingCommand(LowerCase(Trim(ACommandId)));
end;

function TGpDocument.QueryCommandIndeterm(const ACommandId: string): Boolean;
begin
  Result := False;
end;

function TGpDocument.QueryCommandState(const ACommandId: string): Boolean;
begin
  Result := False;
end;

function TGpDocument.QueryCommandSupported(const ACommandId: string): Boolean;
begin
  Result := False;
end;

function TGpDocument.QueryCommandValue(const ACommandId: string): string;
begin
  Result := '';
end;

procedure TGpDocument.ReleaseCapture;
begin
end;

procedure TGpDocument.CaptureEvents;
begin
end;

procedure TGpDocument.ReleaseEvents;
begin
end;

procedure TGpDocument.ExitFullscreen;
begin
end;

procedure TGpDocument.ExitPictureInPicture;
begin
end;

procedure TGpDocument.ExitPointerLock;
begin
end;

procedure TGpDocument.EnableStyleSheetsForSet(const AName: string);
begin
end;

function TGpDocument.CaretPositionFromPoint(AX, AY: Double): TObject;
var
  N: TGpNode;
  Offset: Integer;
begin
  Result := nil;
  if not Assigned(FCaretHitHook) then
    Exit;
  N := FCaretHitHook(AX, AY, Offset);
  if N = nil then
    Exit;
  Result := TGpCaretPosition.Create(N, Offset);
end;

function TGpDocument.CaretRangeFromPoint(AX, AY: Double): TGpRange;
var
  N: TGpNode;
  Offset: Integer;
begin
  // Collapsed range at the caret position (64.c/52 hit test). nil when no
  // viewport is attached or the point hits no text. Caller owns the result.
  Result := nil;
  if not Assigned(FCaretHitHook) then
    Exit;
  N := FCaretHitHook(AX, AY, Offset);
  if N = nil then
    Exit;
  Result := TGpRange.Create(Self);
  Result.SetStart(N, Offset);
  Result.SetEnd(N, Offset);
end;

function TGpDocument.CreateTouch: TObject;
begin
  // A default Touch value object (W3 Touch); caller owns the result.
  Result := TGpTouch.Create(Default(TGpTouchInit));
end;

function TGpDocument.CreateTouchList(const ATouches: TArray<TGpTouch>): TObject;
begin
  // Non-owning TouchList over ATouches (W3 Touch); caller owns the list and
  // the touches it references.
  Result := TGpTouchList.Create(ATouches);
end;

function TGpDocument.GetSelection: TGpSelection;
begin
  if FSelection = nil then
    FSelection := TGpSelection.Create(Self);
  Result := FSelection;
end;

function TGpDocument.HasStorageAccess: Boolean;
begin
  Result := False;
end;

procedure TGpDocument.RequestStorageAccess;
begin
end;

function TGpDocument.StartViewTransition: TObject;
begin
  Result := nil;
end;

// ---------- XMLDocument / DOMStringList / DOMImplementation (W1) ----------

constructor TGpXMLDocument.Create;
begin
  inherited Create;
  FContentType := 'application/xml';
end;

constructor TGpDOMStringList.Create(const AItems: TArray<string>);
begin
  inherited Create;
  FItems := Copy(AItems);
end;

function TGpDOMStringList.GetLength: Integer;
begin
  Result := System.Length(FItems);
end;

function TGpDOMStringList.Item(AIndex: Integer): string;
begin
  if (AIndex < 0) or (AIndex > High(FItems)) then
    Exit('');
  Result := FItems[AIndex];
end;

function TGpDOMStringList.Contains(const AString: string): Boolean;
begin
  for var S in FItems do
    if S = AString then
      Exit(True);
  Result := False;
end;

constructor TGpDOMImplementation.Create(ADocument: TGpDocument);
begin
  inherited Create;
  FDocument := ADocument;
end;

function TGpDOMImplementation.CreateDocumentType(const AQualifiedName, APublicId,
  ASystemId: string): TGpDocumentType;
begin
  Result := TGpDocumentType.Create(AQualifiedName);
  Result.PublicId := APublicId;
  Result.SystemId := ASystemId;
  Result.HasPublicId := APublicId <> '';
  Result.HasSystemId := ASystemId <> '';
  Result.FOwnerDocument := FDocument;
end;

function TGpDOMImplementation.CreateDocument(const ANamespaceURI, AQualifiedName: string;
  ADoctype: TGpDocumentType): TGpXMLDocument;
begin
  Result := TGpXMLDocument.Create;
  if ANamespaceURI = 'http://www.w3.org/1999/xhtml' then
    Result.FContentType := 'application/xhtml+xml'
  else if ANamespaceURI = 'http://www.w3.org/2000/svg' then
    Result.FContentType := 'image/svg+xml';
  if ADoctype <> nil then
  begin
    if ADoctype.Parent <> nil then
      ADoctype.Parent.RemoveChild(ADoctype);
    Result.AppendChild(ADoctype);
  end;
  if AQualifiedName <> '' then
    Result.AppendChild(Result.CreateElementNS(ANamespaceURI, AQualifiedName));
end;

function TGpDOMImplementation.CreateHTMLDocument(const ATitle: string): TGpDocument;
var
  Html, Head, Title: TGpElement;
begin
  Result := TGpDocument.Create;
  Result.AppendChild(TGpDocumentType.Create('html'));
  Html := Result.CreateElement('html');
  Result.AppendChild(Html);
  Head := Result.CreateElement('head');
  Html.AppendChild(Head);
  Title := Result.CreateElement('title');
  Title.AppendChild(Result.CreateTextNode(ATitle));
  Head.AppendChild(Title);
  Html.AppendChild(Result.CreateElement('body'));
end;

function TGpDOMImplementation.HasFeature: Boolean;
begin
  Result := True;
end;

// ---------- DOMException (W1) ----------

const
  DomExceptionLegacyNames: array[1..25] of string = (
    'IndexSizeError', '', 'HierarchyRequestError', 'WrongDocumentError',
    'InvalidCharacterError', '', 'NoModificationAllowedError', 'NotFoundError',
    'NotSupportedError', 'InUseAttributeError', 'InvalidStateError', 'SyntaxError',
    'InvalidModificationError', 'NamespaceError', 'InvalidAccessError', '',
    'TypeMismatchError', 'SecurityError', 'NetworkError', 'AbortError',
    'URLMismatchError', 'QuotaExceededError', 'TimeoutError', 'InvalidNodeTypeError',
    'DataCloneError');

constructor TGpDOMException.Create(const AMessage, AName: string);
begin
  inherited Create;
  FMessage := AMessage;
  FName := AName;
end;

function TGpDOMException.GetCode: Integer;
begin
  for Result := Low(DomExceptionLegacyNames) to High(DomExceptionLegacyNames) do
    if (DomExceptionLegacyNames[Result] <> '') and (DomExceptionLegacyNames[Result] = FName) then
      Exit;
  Result := 0;
end;

function TGpDOMException.ToString: string;
begin
  if FMessage = '' then
    Result := FName
  else
    Result := FName + ': ' + FMessage;
end;

function TGpDOMException.GetZero: Cardinal;
begin
  Result := 0;
end;

function TGpDOMException.GetEmpty: string;
begin
  Result := '';
end;

function TGpDOMException.GetNilData: TObject;
begin
  Result := nil;
end;

constructor TGpQuotaExceededError.Create(const AMessage: string);
begin
  inherited Create(AMessage, 'QuotaExceededError');
end;

constructor TGpQuotaExceededError.Create(const AMessage: string; AQuota, ARequested: Double);
begin
  inherited Create(AMessage, 'QuotaExceededError');
  FQuota := AQuota;
  FRequested := ARequested;
  FHasQuota := True;
  FHasRequested := True;
end;

constructor TGpHTMLAllCollection.CreateAll(ARoot: TGpNode);
begin
  CreateByPredicate(ARoot, function(E: TGpElement): Boolean begin Result := True; end);
end;

const
  // ARIAMixin content attributes (W2), indexed like the properties.
  GpAriaStringAttrs: array[0..43] of string = (
    'role',
    'aria-atomic',
    'aria-autocomplete',
    'aria-braillelabel',
    'aria-brailleroledescription',
    'aria-busy',
    'aria-checked',
    'aria-colcount',
    'aria-colindex',
    'aria-colindextext',
    'aria-colspan',
    'aria-current',
    'aria-description',
    'aria-disabled',
    'aria-expanded',
    'aria-haspopup',
    'aria-hidden',
    'aria-invalid',
    'aria-keyshortcuts',
    'aria-label',
    'aria-level',
    'aria-live',
    'aria-modal',
    'aria-multiline',
    'aria-multiselectable',
    'aria-orientation',
    'aria-placeholder',
    'aria-posinset',
    'aria-pressed',
    'aria-readonly',
    'aria-relevant',
    'aria-required',
    'aria-roledescription',
    'aria-rowcount',
    'aria-rowindex',
    'aria-rowindextext',
    'aria-rowspan',
    'aria-selected',
    'aria-setsize',
    'aria-sort',
    'aria-valuemax',
    'aria-valuemin',
    'aria-valuenow',
    'aria-valuetext'
  );
  GpAriaRefAttrs: array[0..7] of string = (
    'aria-activedescendant',
    'aria-controls',
    'aria-describedby',
    'aria-details',
    'aria-errormessage',
    'aria-flowto',
    'aria-labelledby',
    'aria-owns'
  );

// ---------- ARIAMixin / GeometryUtils / W2 classes ----------

function AriaResolveIds(AContext: TGpNode; const AIds: TArray<string>): TGpElementList;
var
  Root: TGpNode;
  E: TGpElement;
begin
  Result := nil;
  Root := AContext.GetRootNode;
  for var Id in AIds do
  begin
    E := FindById(Root, Id);
    if E <> nil then
      Result := Result + [E];
  end;
end;

function AriaIdsOf(const AElements: TGpElementList): TArray<string>;
begin
  Result := nil;
  for var E in AElements do
    if (E <> nil) and (E.Id <> '') then
      Result := Result + [E.Id];
end;

function TGpElement.GetAriaAttr(AIndex: Integer): string;
begin
  Result := GetAttributeOrDefault(GpAriaStringAttrs[AIndex], '');
end;

procedure TGpElement.SetAriaAttr(AIndex: Integer; const AValue: string);
begin
  SetAttribute(GpAriaStringAttrs[AIndex], AValue);
end;

function TGpElement.GetAriaElement(AIndex: Integer): TGpElement;
var
  L: TGpElementList;
begin
  L := AriaResolveIds(Self, SplitClassTokens(GetAttributeOrDefault(GpAriaRefAttrs[AIndex], '')));
  if System.Length(L) > 0 then
    Result := L[0]
  else
    Result := nil;
end;

procedure TGpElement.SetAriaElement(AIndex: Integer; const AValue: TGpElement);
begin
  if AValue = nil then
    RemoveAttribute(GpAriaRefAttrs[AIndex])
  else if AValue.Id <> '' then
    SetAttribute(GpAriaRefAttrs[AIndex], AValue.Id);
end;

function TGpElement.GetAriaElements(AIndex: Integer): TGpElementList;
begin
  Result := AriaResolveIds(Self, SplitClassTokens(GetAttributeOrDefault(GpAriaRefAttrs[AIndex], '')));
end;

procedure TGpElement.SetAriaElements(AIndex: Integer; const AValue: TGpElementList);
var
  Ids: TArray<string>;
begin
  Ids := AriaIdsOf(AValue);
  if System.Length(Ids) = 0 then
    RemoveAttribute(GpAriaRefAttrs[AIndex])
  else
    SetAttribute(GpAriaRefAttrs[AIndex], string.Join(' ', Ids));
end;

procedure TGpElement.AriaNotify(const AAnnouncement: string);
begin
end;

function NodeGeometryElement(ANode: TGpNode): TGpElement;
begin
  // The element whose boxes represent ANode: itself for elements, its parent
  // for text nodes (staged: text uses its containing element's boxes, 64.c).
  Result := nil;
  if ANode = nil then
    Exit;
  if ANode.Kind = gpNodeElement then
    Result := TGpElement(ANode)
  else if (ANode.Kind = gpNodeText) and (ANode.Parent <> nil) and
          (ANode.Parent.Kind = gpNodeElement) then
    Result := TGpElement(ANode.Parent);
end;

function NodeViewportOrigin(ANode: TGpNode; out AX, AY: Double): Boolean;
var
  El: TGpElement;
  R: TGpRectF;
begin
  Result := False;
  AX := 0;
  AY := 0;
  El := NodeGeometryElement(ANode);
  if El = nil then
    Exit;
  if UnionViewportRects(ElementViewportRects(El.OwnerDocument, El), R) then
  begin
    AX := R.Left;
    AY := R.Top;
    Result := True;
  end;
end;

function TGpNode.GetBoxQuads: TArray<TObject>;
var
  El: TGpElement;
  Rects: TArray<TGpRectF>;
  R: TGpDOMRectReadOnly;
  I: Integer;
begin
  // One quad per layout box (64.c); text nodes use their containing
  // element's boxes (staged). Empty without an attached viewport (52).
  // Caller owns the returned TGpDOMQuad objects.
  Result := nil;
  El := NodeGeometryElement(Self);
  if El = nil then
    Exit;
  Rects := ElementViewportRects(El.OwnerDocument, El);
  SetLength(Result, Length(Rects));
  for I := 0 to High(Rects) do
  begin
    R := TGpDOMRectReadOnly.Create(Rects[I]);
    try
      Result[I] := TGpDOMQuad.Create(R);
    finally
      R.Free;
    end;
  end;
end;

function TGpNode.ConvertRectFromNode(ARect: TObject; AFrom: TGpNode): TObject;
var
  Src: TGpDOMRectReadOnly;
  FX, FY, SX, SY: Double;
begin
  // Staged (64.c): translate by the difference of the two nodes' viewport
  // border-box origins (no transform matrices). The input rect is expressed
  // in AFrom's coordinate space; the result is in Self's. nil when either
  // node lacks geometry or the input is not a DOMRectReadOnly. Caller owns
  // the result.
  Result := nil;
  if not (ARect is TGpDOMRectReadOnly) then
    Exit;
  Src := TGpDOMRectReadOnly(ARect);
  if not NodeViewportOrigin(AFrom, FX, FY) then
    Exit;
  if not NodeViewportOrigin(Self, SX, SY) then
    Exit;
  Result := TGpDOMRect.Create(Src.X + FX - SX, Src.Y + FY - SY,
    Src.Width, Src.Height);
end;

function TGpNode.ConvertPointFromNode(APoint: TObject; AFrom: TGpNode): TObject;
var
  PX, PY, PZ, PW: Double;
  FX, FY, SX, SY: Double;
begin
  // Staged (64.c), as ConvertRectFromNode. Caller owns the result.
  Result := nil;
  if APoint is TGpDOMPointReadOnly then
  begin
    PX := TGpDOMPointReadOnly(APoint).X;
    PY := TGpDOMPointReadOnly(APoint).Y;
    PZ := TGpDOMPointReadOnly(APoint).Z;
    PW := TGpDOMPointReadOnly(APoint).W;
  end
  else if APoint is TGpDOMPoint then
  begin
    PX := TGpDOMPoint(APoint).X;
    PY := TGpDOMPoint(APoint).Y;
    PZ := TGpDOMPoint(APoint).Z;
    PW := TGpDOMPoint(APoint).W;
  end
  else
    Exit;
  if not NodeViewportOrigin(AFrom, FX, FY) then
    Exit;
  if not NodeViewportOrigin(Self, SX, SY) then
    Exit;
  Result := TGpDOMPoint.Create(PX + FX - SX, PY + FY - SY, PZ, PW);
end;

function TGpNode.ConvertQuadFromNode(AQuad: TObject; AFrom: TGpNode): TObject;
var
  Q: TGpDOMQuad;
  FX, FY, SX, SY: Double;
  I1, I2, I3, I4: TGpDOMPointInit;
begin
  // Staged (64.c), as ConvertRectFromNode. Caller owns the result.
  Result := nil;
  if not (AQuad is TGpDOMQuad) then
    Exit;
  Q := TGpDOMQuad(AQuad);
  if not NodeViewportOrigin(AFrom, FX, FY) then
    Exit;
  if not NodeViewportOrigin(Self, SX, SY) then
    Exit;
  I1 := TGpDOMPointInit.Default;
  I1.X := Q.P1.X + FX - SX;
  I1.Y := Q.P1.Y + FY - SY;
  I1.Z := Q.P1.Z;
  I1.W := Q.P1.W;
  I2 := I1;
  I2.X := Q.P2.X + FX - SX;
  I2.Y := Q.P2.Y + FY - SY;
  I3 := I1;
  I3.X := Q.P3.X + FX - SX;
  I3.Y := Q.P3.Y + FY - SY;
  I4 := I1;
  I4.X := Q.P4.X + FX - SX;
  I4.Y := Q.P4.Y + FY - SY;
  Result := TGpDOMQuad.Create(I1, I2, I3, I4);
end;

function TGpProcessingInstruction.GetSheet: TObject;
begin
  Result := nil;
end;

constructor TGpCaretPosition.Create(AOffsetNode: TGpNode; AOffset: Cardinal);
begin
  inherited Create;
  FOffsetNode := AOffsetNode;
  FOffset := AOffset;
end;

function TGpCaretPosition.GetClientRect: TObject;
var
  El: TGpElement;
  R: TGpRectF;
begin
  // Staged (64.c): the caret's client rect is the bounding rect of its offset
  // node's element (text nodes use their parent). nil without geometry.
  // Caller owns the result.
  Result := nil;
  El := NodeGeometryElement(FOffsetNode);
  if El = nil then
    Exit;
  if UnionViewportRects(ElementViewportRects(El.OwnerDocument, El), R) then
    Result := TGpDOMRect.Create(R)
  else
    Result := TGpDOMRect.Create(TGpRectF.Create(0, 0, 0, 0));
end;

procedure TGpCustomElementRegistry.Define(const AName: string; AConstructor: TObject; const AExtends: string);
begin
end;

function TGpCustomElementRegistry.Get(const AName: string): TObject;
begin
  Result := nil;
end;

function TGpCustomElementRegistry.GetName(AConstructor: TObject): string;
begin
  Result := '';
end;

function TGpCustomElementRegistry.WhenDefined(const AName: string): TObject;
begin
  Result := nil;
end;

procedure TGpCustomElementRegistry.Upgrade(ARoot: TGpNode);
begin
end;

procedure TGpCustomElementRegistry.Initialize(ARoot: TGpNode);
begin
end;

function TGpCustomStateSet.GetSize: Integer;
begin
  Result := System.Length(FItems);
end;

procedure TGpCustomStateSet.Add(const AState: string);
begin
  if not Has(AState) then
    FItems := FItems + [AState];
end;

function TGpCustomStateSet.Delete(const AState: string): Boolean;
begin
  for var I := 0 to High(FItems) do
    if FItems[I] = AState then
    begin
      System.Delete(FItems, I, 1);
      Exit(True);
    end;
  Result := False;
end;

procedure TGpCustomStateSet.Clear;
begin
  FItems := nil;
end;

function TGpCustomStateSet.Has(const AState: string): Boolean;
begin
  for var S in FItems do
    if S = AState then
      Exit(True);
  Result := False;
end;

function TGpCustomStateSet.Values: TArray<string>;
begin
  Result := Copy(FItems);
end;

constructor TGpElementInternals.Create(AElement: TGpElement);
begin
  inherited Create;
  FElement := AElement;
  FStates := TGpCustomStateSet.Create;
end;

destructor TGpElementInternals.Destroy;
begin
  FStates.Free;
  inherited Destroy;
end;

function TGpElementInternals.GetShadowRoot: TGpShadowRoot;
begin
  if (FElement <> nil) and FElement.HasShadowRoot then
    Result := FElement.FShadowRoot
  else
    Result := nil;
end;

function TGpElementInternals.GetNilElement: TGpElement;
begin
  Result := nil;
end;

function TGpElementInternals.GetFalse: Boolean;
begin
  Result := False;
end;

function TGpElementInternals.GetNilObject: TObject;
begin
  Result := nil;
end;

procedure TGpElementInternals.SetFormValue(const AValue, AState: string);
begin
  FFormValue := AValue;
  if AState = '' then
    FFormState := AValue
  else
    FFormState := AState;
end;

procedure TGpElementInternals.SetValidity(const AFlags: TGpValidityStateFlags; const AMessage: string;
  AAnchor: TGpElement);
begin
  FFlags := AFlags;
  FValidationMessage := AMessage;
end;

function TGpElementInternals.CheckValidity: Boolean;
begin
  Result := True; // not a candidate for constraint validation (WillValidate = False)
end;

function TGpElementInternals.ReportValidity: Boolean;
begin
  Result := True;
end;

function TGpElementInternals.GetLabels: TGpElementList;
begin
  Result := nil;
end;

function TGpElementInternals.GetAriaAttr(AIndex: Integer): string;
begin
  Result := FAria[AIndex];
end;

procedure TGpElementInternals.SetAriaAttr(AIndex: Integer; const AValue: string);
begin
  FAria[AIndex] := AValue;
end;

function TGpElementInternals.GetAriaElement(AIndex: Integer): TGpElement;
var
  L: TGpElementList;
begin
  Result := nil;
  if FElement = nil then
    Exit;
  L := AriaResolveIds(FElement, FAriaRefIds[AIndex]);
  if System.Length(L) > 0 then
    Result := L[0];
end;

procedure TGpElementInternals.SetAriaElement(AIndex: Integer; const AValue: TGpElement);
begin
  FAriaRefIds[AIndex] := AriaIdsOf([AValue]);
end;

function TGpElementInternals.GetAriaElements(AIndex: Integer): TGpElementList;
begin
  if FElement = nil then
    Exit(nil);
  Result := AriaResolveIds(FElement, FAriaRefIds[AIndex]);
end;

procedure TGpElementInternals.SetAriaElements(AIndex: Integer; const AValue: TGpElementList);
begin
  FAriaRefIds[AIndex] := AriaIdsOf(AValue);
end;

procedure TGpDocument.AriaNotify(const AAnnouncement: string);
begin
end;

function TGpDocument.SheetForElement(AElement: TGpElement): TObject;
begin
  Result := nil;
  if AElement = nil then
    Exit;
  EnsureStyleSheets;
  for var I := 0 to High(FCachedSheetElements) do
    if FCachedSheetElements[I] = AElement then
      Exit(FCachedSheets[I]);
end;


function TGpNode.GetHandlerAt(AIndex: Integer): TGpEventHandler;
begin
  Result := GetEventHandler(GpEventHandlerTypes[AIndex]);
end;

procedure TGpNode.SetHandlerAt(AIndex: Integer; const AValue: TGpEventHandler);
begin
  SetEventHandler(GpEventHandlerTypes[AIndex], AValue);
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
  // GpDefaultEventLoop is owned by Gp.EventLoop (freed at its finalization).

end.

