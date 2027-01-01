{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the Mozilla Public }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

unit Gp.Js.DomBindings;

// Step 46: DOM bindings for Gp.Js. One realm + one document per
// binding set. Wrappers are ordinary heap objects (44.c): a weak
// identity cache preserves === while the wrapper is reachable from
// JS, and the binding state itself is a rooted, traced GC object
// that keeps Pascal-held JS callbacks (event listeners, mutation
// observers, custom-element constructors) alive exactly as long as
// the registrations last. Contract: Shutdown (or freeing the
// bindings object, whose destructor shuts down) must happen before
// the document is freed; afterwards wrappers are inert.
// Staged: querySelectorAll/getElementsByName return plain Arrays;
// MutationRecord wrappers are valid during the observer callback
// (the Pascal 27.b lifetime rule); fetch() transport is synchronous
// under the hood (promises still settle via microtasks); FormData
// bodies serialize as urlencoded, not multipart; custom element
// upgrade() is a no-op (registry record-keeping only); dataset and
// named CSSStyleDeclaration properties beyond the common table are
// not proxied; AbortSignal options on addEventListener are ignored.
// Step 50: Install also installs the document script executor used by
// the load pipeline (parser-inserted scripts run in a per-document
// realm env); TGpJsDocumentScripts hosts one realm+bindings per
// document for TGpBrowsingContext pipelines.

{$ALIGN 8}
{$MINENUMSIZE 4}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

interface

uses
  System.Classes,
  System.SysUtils,
  Gp.Css,
  Gp.Task,
  Gp.Dom,
  Gp.Js.GC,
  Gp.Js.Realm,
  Gp.Js.Value,
  Gp.Net,
  Gp.BrowsingContext, // 49: session-history sync + hook-routed navigation
  Gp.Js.Environment,  // 50: per-document script environment
  Gp.Js.Evaluator,    // 50: script execution (TGpJsEvalResult)
  Gp.Js;              // 50: TGpJsError

const
  GpJsDomBindingsUnitVersion = 1;

type
  IGpJsDomBindingState = interface(IGpJsGCObject)
    ['{C46D0001-0001-4001-9001-000000000046}']
  end;

  TGpJsFetchRequest = record
    Url: string;
    Method: string;
    Headers: TGpHeaders;
    Body: TBytes;
  end;

  TGpJsFetchResponse = record
    Status: Integer;
    StatusText: string;
    Url: string;
    Headers: TGpHeaders;
    Body: TBytes;
  end;

  TGpJsFetchHandler = reference to function(
    const ARequest: TGpJsFetchRequest;
    out AResponse: TGpJsFetchResponse): Boolean;

  // Step 53: Pascal sink for JS console.* calls (nil = silent).
  TGpJsConsoleProc = reference to procedure(const ALevel, AMessage: string);

  TGpJsDomBindings = class
  private
    FState: IGpJsDomBindingState;
    FInstalled: Boolean;
    function GetMediaContext: TGpMediaContext;
    procedure SetMediaContext(const AValue: TGpMediaContext);
    function GetConsoleProc: TGpJsConsoleProc;
    procedure SetConsoleProc(const AValue: TGpJsConsoleProc);
  public
    constructor Create(const ARealm: TGpJsRealm; ADocument: TGpDocument;
      const AFetchHandler: TGpJsFetchHandler = nil);
    destructor Destroy; override;
    procedure Install;
    procedure Shutdown;
    function WrapNode(ANode: TGpNode): TGpJsValue;
    function WrapEventTarget(ATarget: TObject): TGpJsValue;
    function WrapEvent(AEvent: TObject): TGpJsValue;
    { Step 50: run script source in this document's realm environment
      (the same environment the load pipeline executor uses). }
    function RunScript(const ASource: string): TGpJsEvalResult;
    { Step 53: JS console.* sink (nil = silent). }
    property ConsoleProc: TGpJsConsoleProc read GetConsoleProc write SetConsoleProc;
    property MediaContext: TGpMediaContext read GetMediaContext write SetMediaContext;
  end;

  { Step 50: embedder script host for load pipelines. Owns one realm +
    bindings per document (recreated when the document changes, e.g.
    after navigation) and installs itself as a TGpBrowsingContext's
    script executor via InstallOn. Shutdown (or freeing) must happen
    before the context/documents are freed. }
  TGpJsDocumentScripts = class
  private
    FFetchHandler: TGpJsFetchHandler;
    FConsoleProc: TGpJsConsoleProc;
    FDocument: TGpDocument; // non-owning (current script document)
    FRealm: TGpJsRealm;     // owned
    FBindings: TGpJsDomBindings; // owned
    procedure SetConsoleProc(const AValue: TGpJsConsoleProc);
    function ExecuteScript(ADocument: TGpDocument;
      const ASource, ABaseUrl: string): TGpScriptResult;
  public
    constructor Create(const AFetchHandler: TGpJsFetchHandler = nil);
    destructor Destroy; override;
    procedure Shutdown;
    procedure ReleaseDocument(ADocument: TGpDocument);
    { Installs this host as AContext's script executor (50). }
    procedure InstallOn(AContext: TGpBrowsingContext);
    { Runs source against the current document's bindings (creating
      them on first use for ADocument). }
    function RunScript(ADocument: TGpDocument; const ASource: string): TGpJsEvalResult;
    { Step 53: console sink applied to every document's bindings. }
    property ConsoleProc: TGpJsConsoleProc read FConsoleProc write SetConsoleProc;
  end;

implementation

uses
  System.Math,
  System.Generics.Collections,
  Gp.Base,
  Gp.Collections,
  Gp.Events,
  Gp.Js.Builtins,
  Gp.Js.Functions,
  Gp.Js.Objects,
  Gp.Js.Promise,
  Gp.Js.Scope,
  Gp.Net.Sink.HttpClient,
  Gp.TextEncoding,
  Gp.Url,
  Gp.Window;

type
  TNodeHolder = class(TGpJsInternalData)
  public
    Node: TGpNode;
    SvgClassName, SvgHref: TGpWeak<IGpJsObject>;
  end;

  TSvgAnimatedStringHolder = class(TGpJsTracedInternalData)
  public
    Element: TGpJsValue;
    Attribute: string;
    procedure TraceGC(const ATracer: IGpJsGCTracer); override;
    procedure ClearGCRefs; override;
  end;

  TEventTargetHolder = class(TGpJsInternalData)
  public
    Target: TGpEventTarget;
    Owned: Boolean;
    destructor Destroy; override;
  end;

  TEventHolder = class(TGpJsInternalData)
  public
    Event: TGpEvent;
    Owned: Boolean;
    Detail: TGpJsValue;
    HasDetail: Boolean;
    constructor Create;
    destructor Destroy; override;
    procedure ClearGCRefs; override;
  end;

  TCollHolder = class(TGpJsInternalData)
  public
    Kind: Integer; // 0 live childNodes, 1 snapshot nodes, 2 HTMLCollection
    ChildNodes: TGpChildNodes;
    Nodes: TGpNodeList;
    Coll: TGpHTMLCollection;
    OwnedColl: Boolean;
    destructor Destroy; override;
  end;

  TClassListHolder = class(TGpJsInternalData)
  public
    List: TGpDOMTokenList;
  end;

  TStyleHolder = class(TGpJsInternalData)
  public
    Decl: TGpCSSStyleDeclaration;
  end;

  TUrlHolder = class(TGpJsInternalData)
  public
    Url: TGpUrl;
    ParamsHolder: TObject; // TParamsHolder, non-owning back-link
    destructor Destroy; override;
  end;

  TParamsHolder = class(TGpJsInternalData)
  public
    Params: TGpUrlSearchParams; // owned by this holder
    Owner: TUrlHolder;          // non-owning; nilled by ClearGCRefs
    constructor Create;
    destructor Destroy; override;
    procedure ClearGCRefs; override;
  end;

  THeadersHolder = class(TGpJsInternalData)
  public
    Headers: TGpHeaders;
  end;

  TFormEntry = record
    Name: string;
    Value: string;
  end;

  TFormDataHolder = class(TGpJsInternalData)
  public
    Entries: TArray<TFormEntry>;
  end;

  TDecoderHolder = class(TGpJsInternalData)
  public
    Decoder: TGpTextDecoder; // owned
    Fatal: Boolean;
    EncLabel: string;
    constructor Create;
    destructor Destroy; override;
  end;

  TResponseHolder = class(TGpJsInternalData)
  public
    Status: Integer;
    StatusText: string;
    UrlStr: string;
    Headers: TGpHeaders;
    Body: TBytes;
    BodyUsed: Boolean;
  end;

  TMqlHolder = class(TGpJsInternalData)
  public
    Target: TGpEventTarget; // owned
    Query: string;
    constructor Create;
    destructor Destroy; override;
  end;

  TObserverHolder = class(TGpJsInternalData)
  public
    Observer: TGpMutationObserver; // owned
    Callback: TGpJsValue;
    constructor Create;
    destructor Destroy; override;
    procedure ClearGCRefs; override;
  end;

  TSingletonHolder = class(TGpJsInternalData)
  public
    Kind: Integer; // 1 navigator, 2 location, 3 history, 4 customElements
  end;

  TGpJsDomBindingState = class(TInterfacedObject, IGpJsDomBindingState,
    IGpJsGCObject)
  strict private
    type
    TListenerRec = record
      Target: TGpEventTarget;
      ListenerType: string;
      Callback: TGpJsValue;
      Capture: Boolean;
      Listener: TGpEventListener;
    end;
    TObserverRec = record
      Observer: TGpMutationObserver;
      Callback: TGpJsValue;
    end;
    TWhenDefinedRec = record
      Name: string;
      Promise: TGpJsPromise;
    end;
  strict private
    FRealm: TGpJsRealm;
    FHeap: TGpJsGCHeap;
    FDocument: TGpDocument;
    FDisposed: Boolean;
    FGCHeap: TGpJsGCHeap;
    FMediaContext: TGpMediaContext;
    FFetchHandler: TGpJsFetchHandler;
    FCache: TDictionary<TObject, TGpWeak<IGpJsObject>>;
    FListeners: TArray<TListenerRec>;
    FObservers: TArray<TObserverRec>;
    FPendingAttrs: TArray<TGpAttr>;
    FJsOwnedRoots: TArray<TGpNode>; // detached roots owned by the bindings
    FHistoryUrls: TArray<string>;
    FHistoryStates: TArray<TGpJsValue>;
    FHistoryIndex: Integer;
    FLocationHref: string;
    FScriptEnv: IGpJsEnvironment; // lazy per-document script env (50)
    FConsoleProc: TGpJsConsoleProc; // JS console.* sink (53)
    FConsoleObj: IGpJsObject;
    FCustomDefs: TDictionary<string, TGpJsValue>;
    FWhenDefined: TArray<TWhenDefinedRec>;
    FFontSetObj: IGpJsObject;
    FFontReady: TGpPromise<TObject>;
    FJsFontReady: TGpJsPromise;
    FPendingFontLoads: TObjectList<TGpPromise<TArray<TGpCssFontFace>>>;
    FJsFontLoads: TArray<TGpJsPromise>;
    FFontCallbacks: IGpPromiseCancellation;
    FNodeProto: IGpJsObject;
    FElementProto: IGpJsObject;
    FHTMLElementProto: IGpJsObject;
    FMathMLElementProto: IGpJsObject;
    FSvgPrototypes: TDictionary<string, IGpJsObject>;
    FDocumentProto: IGpJsObject;
    FTextProto: IGpJsObject;
    FFragProto: IGpJsObject;
    FShadowProto: IGpJsObject;
    FAttrProto: IGpJsObject;
    FEventTargetProto: IGpJsObject;
    FEventProto: IGpJsObject;
    FCustomEventProto: IGpJsObject;
    FWheelEventProto: IGpJsObject;
    FClassListProto: IGpJsObject;
    FStyleProto: IGpJsObject;
    FNodeListProto: IGpJsObject;
    FURLProto: IGpJsObject;
    FURLParamsProto: IGpJsObject;
    FHeadersProto: IGpJsObject;
    FFormDataProto: IGpJsObject;
    FResponseProto: IGpJsObject;
    FEncoderProto: IGpJsObject;
    FDecoderProto: IGpJsObject;
    FMutationObsProto: IGpJsObject;
    FMqlProto: IGpJsObject;
    FLocationProto: IGpJsObject;
    FHistoryProto: IGpJsObject;
    FNavigatorProto: IGpJsObject;
    FCustomElProto: IGpJsObject;
    FNavigatorObj: IGpJsObject;
    FLocationObj: IGpJsObject;
    FHistoryObj: IGpJsObject;
    FCustomElObj: IGpJsObject;
    function Builtins: TGpJsBuiltins;
    function NewObj(const AProto: IGpJsObject): IGpJsObject;
    function NativeVal(const AName: string; const AImpl: TGpJsNativeFunc;
      const ALen: Integer = 0; const AConstructible: Boolean = False;
      const AProto: IGpJsObject = nil): TGpJsValue;
    procedure DefMethod(const AProto: IGpJsObject; const AName: string;
      const AImpl: TGpJsNativeFunc; const ALen: Integer = 0);
    procedure DefGetter(const AProto: IGpJsObject; const AName: string;
      const AImpl: TGpJsNativeFunc);
    procedure DefGetterSetter(const AProto: IGpJsObject; const AName: string;
      const AGetter, ASetter: TGpJsNativeFunc);
    procedure DefData(const AObj: IGpJsObject; const AName: string;
      const AValue: TGpJsValue; const AWritable, AEnumerable,
      AConfigurable: Boolean);
    function MakeCtor(const AName: string; const AImpl: TGpJsNativeFunc;
      const ALen: Integer; const AProto: IGpJsObject): IGpJsObject;
    function ThrowNamed(const AClassName, AMsg: string): Boolean;
    function MakeNamedError(const AClassName, AMsg: string;
      out AValue: TGpJsValue): Boolean;
    function NodeHolderOf(const AThis: TGpJsValue;
      out AHolder: TNodeHolder): Boolean;
    function NodeOf(const AThis: TGpJsValue; out ANode: TGpNode): Boolean;
    function ElementOf(const AThis: TGpJsValue; out AEl: TGpElement): Boolean;
    function UnwrapNode(const AValue: TGpJsValue; out ANode: TGpNode): Boolean;
    function ResolveTarget(const AThis: TGpJsValue;
      out ATarget: TGpEventTarget; out AThisVal: TGpJsValue): Boolean;
    function ArrayOf(const AItems: TArray<TGpJsValue>): TGpJsValue;
    function StrArrayOf(const AItems: TArray<string>): TGpJsValue;
    function IsConstructThis(const AThis: TGpJsValue;
      const AProto: IGpJsObject): Boolean;
    function CurrentLocationUrl(out AUrl: TGpUrl): Boolean;
    function ResolveHref(const ARef: string; out AHref: string): Boolean;
    // Step 49: owning browsing context (nil without one) and best-effort
    // session-history sync for JS history ops. JS arrays stay authoritative
    // for history.state values; the context mirrors URLs/entries and its
    // traversal fires popstate (reaching JS listeners via the event bridge).
    function BrowsingCtx: TGpBrowsingContext;
    procedure SyncCtxPush(const AHref: string);
    procedure SyncCtxReplace(const AHref: string);
    procedure SyncCtxGo(const ADelta: Integer);
    function ExecuteScriptSource(const ASource: string): TGpScriptResult;
    procedure SyncParamsFromUrl(const AHolder: TUrlHolder);
    procedure SyncUrlFromParams(const AHolder: TUrlHolder);
    function WrapNodeInternal(ANode: TGpNode): TGpJsValue;
    function WrapChildNodes(AList: TGpChildNodes): TGpJsValue;
    function WrapHTMLColl(ACollection: TGpHTMLCollection;
      const AOwned: Boolean): TGpJsValue;
    function WrapClassList(AList: TGpDOMTokenList): TGpJsValue;
    function WrapStyle(ADecl: TGpCSSStyleDeclaration): TGpJsValue;
    function WrapFontSet(ADocument: TGpDocument): TGpJsValue;
    function WrapLoadedFont(AFace: TGpCssFontFace): TGpJsValue;
    function WrapEventInternal(AEvent: TGpEvent;
      const AOwned: Boolean; const ADetail: TGpJsValue;
      const AHasDetail: Boolean): TGpJsValue;
    function EventHolderOf(const AThis: TGpJsValue;
      out AHolder: TEventHolder): Boolean;
    function ListHolder(const AThis: TGpJsValue;
      out H: TClassListHolder): Boolean;
    function StyleHolder(const AThis: TGpJsValue;
      out H: TStyleHolder): Boolean;
    function UrlHolderOf(const AThis: TGpJsValue;
      out H: TUrlHolder): Boolean;
    function ParamsHolderOf(const AThis: TGpJsValue;
      out H: TParamsHolder): Boolean;
    procedure ParamsAfterMutate(const H: TParamsHolder);
    function MakeParamsWrapper(const AUrlHolder: TUrlHolder): TGpJsValue;
    function EncoderHolderOf(const AThis: TGpJsValue): Boolean;
    function DecoderHolderOf(const AThis: TGpJsValue;
      out H: TDecoderHolder): Boolean;
    function HeadersHolderOf(const AThis: TGpJsValue;
      out H: THeadersHolder): Boolean;
    function FormHolderOf(const AThis: TGpJsValue;
      out H: TFormDataHolder): Boolean;
    procedure HeadersDeleteMatching(var AHeaders: TGpHeaders;
      const AName, AValue: string; const AExact: Boolean);
    function FillHeaders(const AValue: TGpJsValue;
      out AHeaders: TGpHeaders): Boolean;
    function MakeHeadersWrapper(const AHeaders: TGpHeaders): TGpJsValue;
    function ResponseHolderOf(const AThis: TGpJsValue;
      out H: TResponseHolder): Boolean;
    function ClaimBody(H: TResponseHolder;
      const APromise: TGpJsPromise): Boolean;
    function DefaultFetchSend(const AReq: TGpJsFetchRequest;
      out AResp: TGpJsFetchResponse): Boolean;
    function ObserverHolderOf(const AThis: TGpJsValue;
      out H: TObserverHolder): Boolean;
    function MutationOptionsInit(const AValue: TGpJsValue): TGpMutationObserverInit;
    function MakePromise: TGpJsPromise;
    function NodeListArray(const ANodes: TGpNodeList): TGpJsValue;
    function ElementListArray(const AList: TGpElementList): TGpJsValue;
    function AppendNodesOrStrings(const AParentNode: TGpNode;
      const AArgs: TArray<TGpJsValue>; const APrepend: Boolean): Boolean;
    procedure TrackOwnedRoot(ANode: TGpNode);
    procedure UntrackOwned(ANode: TGpNode);
    function NodeGetterFor(const AProp: string): TGpJsNativeFunc;
    function NodeSetterFor(const AProp: string): TGpJsNativeFunc;
    function ElementGetterFor(const AProp: string): TGpJsNativeFunc;
    function ElementSetterFor(const AProp: string): TGpJsNativeFunc;
    function ElementMethodFor(const AName: string): TGpJsNativeFunc;
    function DocumentGetterFor(const AProp: string): TGpJsNativeFunc;
    function DocumentSetterFor(const AProp: string): TGpJsNativeFunc;
    function DocumentMethodFor(const AName: string): TGpJsNativeFunc;
    function TextGetterFor(const AProp: string): TGpJsNativeFunc;
    function EventGetterFor(const AProp: string): TGpJsNativeFunc;
    procedure BuildEventTargetMethods(const AProto: IGpJsObject);
    procedure BuildClassListMethods;
    procedure BuildStyleMethods;
    procedure BuildPrototypes;
    procedure BuildSvgPrototypes(const AObjectPrototype: IGpJsObject);
    function SvgAnimatedStringFor(const AAttribute: string): TGpJsNativeFunc;
    procedure BuildSingletons;
    procedure InstallGlobals;
    procedure MirrorGlobal(const AName: string; const AValue: TGpJsValue;
      const AWritable, AEnumerable, AConfigurable: Boolean);
    procedure BuildUrlTypes;
    procedure BuildTextTypes;
    procedure BuildFetchTypes;
    procedure BuildObserverType;
    function ConsoleMethodFor(const ALevel: string): TGpJsNativeFunc;
    function LocationGetterFor(const AProp: string): TGpJsNativeFunc;
    function LocationSetterFor(const AProp: string): TGpJsNativeFunc;
    function CloneRecordsToJs(const ARecords: TGpMutationRecords;
      const AObserverVal: TGpJsValue): TGpJsValue;
    function RecordToJs(const R: TGpMutationRecord): TGpJsValue;
  public
    constructor Create(const ARealm: TGpJsRealm; ADocument: TGpDocument;
      const AFetchHandler: TGpJsFetchHandler);
    destructor Destroy; override;
    procedure Install;
    procedure Shutdown;
    function WrapNode(ANode: TGpNode): TGpJsValue;
    function WrapTargetObj(ATarget: TObject): TGpJsValue;
    function WrapEventPub(AEvent: TObject): TGpJsValue;
    // Step 50: run a script's source in this document's realm env.
    function RunScriptSource(const ASource: string): TGpJsEvalResult;
    property ConsoleProc: TGpJsConsoleProc read FConsoleProc write FConsoleProc;
    property Realm: TGpJsRealm read FRealm;
    property Document: TGpDocument read FDocument;
    property MediaContext: TGpMediaContext read FMediaContext write FMediaContext;
    property FetchHandler: TGpJsFetchHandler read FFetchHandler write FFetchHandler;
    function GCSelf: TObject;
    procedure TraceGC(const ATracer: IGpJsGCTracer);
    procedure ClearGCEdges;
    function GCHeap: TGpJsGCHeap;
    procedure GCSetHeap(const AHeap: TGpJsGCHeap);
  end;

{ ---- holders ---- }

destructor TEventTargetHolder.Destroy;
begin
  if Owned then
    Target.Free;
  inherited Destroy;
end;

constructor TEventHolder.Create;
begin
  inherited Create;
  Detail := TGpJsValue.MakeUndefined;
end;

destructor TEventHolder.Destroy;
begin
  if Owned then
    Event.Free;
  inherited Destroy;
end;

procedure TEventHolder.ClearGCRefs;
begin
  Detail := TGpJsValue.MakeUndefined;
  HasDetail := False;
end;

destructor TCollHolder.Destroy;
begin
  if OwnedColl then
    Coll.Free;
  inherited Destroy;
end;

destructor TUrlHolder.Destroy;
begin
  if ParamsHolder is TParamsHolder then
    TParamsHolder(ParamsHolder).Owner := nil;
  inherited Destroy;
end;

constructor TParamsHolder.Create;
begin
  inherited Create;
  Params := TGpUrlSearchParams.Create;
end;

destructor TParamsHolder.Destroy;
begin
  Params.Free;
  inherited Destroy;
end;

procedure TParamsHolder.ClearGCRefs;
begin
  Owner := nil;
end;

constructor TDecoderHolder.Create;
begin
  inherited Create;
  EncLabel := 'utf-8';
end;

destructor TDecoderHolder.Destroy;
begin
  Decoder.Free;
  inherited Destroy;
end;

constructor TMqlHolder.Create;
begin
  inherited Create;
  Target := TGpEventTarget.Create;
end;

destructor TMqlHolder.Destroy;
begin
  Target.Free;
  inherited Destroy;
end;

constructor TObserverHolder.Create;
begin
  inherited Create;
  Callback := TGpJsValue.MakeUndefined;
end;

destructor TObserverHolder.Destroy;
begin
  Observer.Free;
  inherited Destroy;
end;

procedure TObserverHolder.ClearGCRefs;
begin
  Callback := TGpJsValue.MakeUndefined;
end;

{ ---- small helpers ---- }

function ArgAt(const AArgs: TArray<TGpJsValue>; const AI: Integer): TGpJsValue;
begin
  if AI <= High(AArgs) then
    Result := AArgs[AI]
  else
    Result := TGpJsValue.MakeUndefined;
end;

function TryAsObj(const AValue: TGpJsValue; out AObj: IGpJsObject): Boolean;
begin
  Result := AValue.IsObject and Supports(AValue.ObjectValue, IGpJsObject, AObj);
end;

function TryAsFunc(const AValue: TGpJsValue; out AFunc: TGpJsFunction): Boolean;
begin
  Result := GpJsTryFunction(AValue, AFunc);
end;

function StrArg(const AArgs: TArray<TGpJsValue>; const AI: Integer;
  out S: string): Boolean;
begin
  Result := JsToString(ArgAt(AArgs, AI), S);
end;

function ObjPropOf(const AThis: TGpJsValue; const AName: string;
  out AValue: TGpJsValue): Boolean;
var
  Obj: IGpJsObject;
begin
  AValue := TGpJsValue.MakeUndefined;
  Result := TryAsObj(AThis, Obj) and Obj.TryGet(AName, AValue);
end;

function ObjBoolProp(const AThis: TGpJsValue; const AName: string;
  const ADefault: Boolean): Boolean;
var
  V: TGpJsValue;
begin
  if ObjPropOf(AThis, AName, V) then
    Result := V.ToBoolean
  else
    Result := ADefault;
end;

function ObjStrProp(const AThis: TGpJsValue; const AName: string;
  const ADefault: string): string;
var
  V: TGpJsValue;
begin
  if ObjPropOf(AThis, AName, V) and V.IsString then
    Result := V.StringValue
  else
    Result := ADefault;
end;

function DataOf(const AThis: TGpJsValue): TObject;
var
  Obj: IGpJsObject;
begin
  Result := nil;
  if TryAsObj(AThis, Obj) then
    Result := Obj.GetInternalData;
end;

function SameJsObject(const A, B: TGpJsValue): Boolean;
begin
  Result := A.IsObject and B.IsObject and (A.ObjectValue = B.ObjectValue);
end;

function ParseAbsoluteUrl(const S: string; out U: TGpUrl): Boolean;
begin
  Result := TGpUrl.TryParseAbsolute(S, U);
end;

function UrlFromParts(const P: TGpUrlParts): string;
begin
  Result := P.Scheme + ':';
  if P.CannotBeABase then
    Result := Result + P.Opaque
  else
  begin
    if P.HasAuthority then
    begin
      Result := Result + '//';
      if P.UserInfo <> '' then
        Result := Result + P.UserInfo + '@';
      Result := Result + P.Host;
      if P.HasPort and (P.Port >= 0) then
        Result := Result + ':' + IntToStr(P.Port);
    end;
    Result := Result + P.Path;
  end;
  if P.HasQuery then
    Result := Result + '?' + P.Query;
  if P.HasFragment then
    Result := Result + '#' + P.Fragment;
end;

function BytesFromValue(const AValue: TGpJsValue; out ABytes: TBytes): Boolean;
var
  Obj, BufObj: IGpJsObject;
  BufVal: TGpJsValue;
  All: TArray<Byte>;
  Kind: Integer;
  Off, Len, BPE, I: Int64;
begin
  ABytes := nil;
  Result := True;
  if AValue.IsUndefined then
    Exit;
  if AValue.IsString then
  begin
    ABytes := TGpTextEncoding.Utf8.Encode(AValue.StringValue);
    Exit;
  end;
  if not TryAsObj(AValue, Obj) then
    Exit(False);
  Kind := Obj.GetTypedArrayKind;
  if Kind = -2 then
  begin
    ABytes := Obj.GetByteData;
    Exit;
  end;
  if Kind < 0 then
    Exit(False);
  if not Obj.TryGetInternalValue(BufVal) or not TryAsObj(BufVal, BufObj) then
    Exit(False);
  All := BufObj.GetByteData;
  Off := Obj.GetTypedArrayOffset;
  BPE := GpJsTypedArrayBPE(Kind);
  Len := Obj.GetTypedArrayLength * BPE;
  if (Off < 0) or (Off + Len > Length(All)) then
    Exit(False);
  SetLength(ABytes, Integer(Len));
  for I := 0 to Len - 1 do
    ABytes[I] := All[Off + I];
end;

{ ---- state: construction / GC ---- }

constructor TGpJsDomBindingState.Create(const ARealm: TGpJsRealm;
  ADocument: TGpDocument; const AFetchHandler: TGpJsFetchHandler);
begin
  inherited Create;
  FRealm := ARealm;
  if ARealm <> nil then
    FHeap := ARealm.Heap;
  FDocument := ADocument;
  FFetchHandler := AFetchHandler;
  if ADocument <> nil then
    FLocationHref := ADocument.URL
  else
    FLocationHref := 'about:blank';
  if FLocationHref = '' then
    FLocationHref := 'about:blank';
  FMediaContext := TGpCss.DefaultMediaContext;
  FCache := TDictionary<TObject, TGpWeak<IGpJsObject>>.Create;
  FCustomDefs := TDictionary<string, TGpJsValue>.Create;
  SetLength(FHistoryUrls, 1);
  FHistoryUrls[0] := FLocationHref;
  SetLength(FHistoryStates, 1);
  FHistoryStates[0] := TGpJsValue.MakeNull;
  if FHeap <> nil then
  begin
    FHeap.Register(Self);
    FHeap.AddRoot(Self);
    if FDocument <> nil then
      FDocument.SetSlotEventLoop(FHeap.EventLoop);
  end;
end;

destructor TGpJsDomBindingState.Destroy;
begin
  Shutdown;
  FCache.Free;
  FCustomDefs.Free;
  FSvgPrototypes.Free;
  inherited Destroy;
end;

function TGpJsDomBindingState.GCSelf: TObject;
begin
  Result := Self;
end;

function TGpJsDomBindingState.GCHeap: TGpJsGCHeap;
begin
  Result := FGCHeap;
end;

procedure TGpJsDomBindingState.GCSetHeap(const AHeap: TGpJsGCHeap);
begin
  FGCHeap := AHeap;
end;

procedure TGpJsDomBindingState.TraceGC(const ATracer: IGpJsGCTracer);
var
  Rec: TListenerRec;
  ORec: TObserverRec;
  WRec: TWhenDefinedRec;
  K: string;
  S: TGpJsValue;
  I: Integer;
begin
  for Rec in FListeners do
    ATracer.VisitValue(Rec.Callback);
  for ORec in FObservers do
    ATracer.VisitValue(ORec.Callback);
  for WRec in FWhenDefined do
    if WRec.Promise <> nil then
      ATracer.VisitObject(WRec.Promise);
  if FFontSetObj <> nil then ATracer.VisitValue(TGpJsValue.MakeObject(FFontSetObj));
  if FJsFontReady <> nil then ATracer.VisitObject(FJsFontReady);
  for var Promise in FJsFontLoads do ATracer.VisitObject(Promise);
  for K in FCustomDefs.Keys do
    if FCustomDefs.TryGetValue(K, S) then
      ATracer.VisitValue(S);
  for I := 0 to High(FHistoryStates) do
    ATracer.VisitValue(FHistoryStates[I]);
  if FSvgPrototypes <> nil then
    for var Proto in FSvgPrototypes.Values do
      ATracer.VisitValue(TGpJsValue.MakeObject(Proto));
end;

procedure TGpJsDomBindingState.ClearGCEdges;
begin
  FListeners := nil;
  FObservers := nil;
  FWhenDefined := nil;
  if FCustomDefs <> nil then
    FCustomDefs.Clear;
  if FSvgPrototypes <> nil then
    FSvgPrototypes.Clear;
end;

function TGpJsDomBindingState.Builtins: TGpJsBuiltins;
begin
  if FRealm <> nil then
    Result := FRealm.Builtins
  else
    Result := nil;
end;

procedure TGpJsDomBindingState.Shutdown;
var
  Rec: TListenerRec;
  ORec: TObserverRec;
  N: TGpNode;
  A: TGpAttr;
  H: TGpJsGCHeap;
begin
  if FDisposed then
    Exit;
  FDisposed := True;
  if FFontCallbacks <> nil then FFontCallbacks.Cancel;
  FreeAndNil(FPendingFontLoads);
  FJsFontLoads := nil;
  FFontSetObj := nil;
  FJsFontReady := nil;
  if FDocument <> nil then
    FDocument.SetSlotEventLoop(nil);
  for Rec in FListeners do
    if Rec.Target <> nil then
      Rec.Target.RemoveEventListener(Rec.ListenerType, Rec.Listener,
        Rec.Capture);
  FListeners := nil;
  for ORec in FObservers do
    if ORec.Observer <> nil then
      ORec.Observer.Disconnect;
  FObservers := nil;
  for N in FJsOwnedRoots do
    if (N <> nil) and (N.Parent = nil) and (N.Kind <> gpNodeDocument) then
      N.Free;
  FJsOwnedRoots := nil;
  for A in FPendingAttrs do
    if (A <> nil) and (A.OwnerElement = nil) then
      A.Free;
  FPendingAttrs := nil;
  if FCustomDefs <> nil then
    FCustomDefs.Clear;
  FWhenDefined := nil;
  // Step 50: detach the script executor installed by Install.
  GpSetDocumentScriptExecutor(FDocument, nil);
  if FScriptEnv <> nil then
  begin
    FScriptEnv.Shutdown;
    FScriptEnv := nil;
  end;
  H := FHeap;
  if H <> nil then
    H.RemoveRoot(Self);
end;

{ ---- object construction helpers ---- }

function TGpJsDomBindingState.NewObj(const AProto: IGpJsObject): IGpJsObject;
var
  PrevHeap: TGpJsGCHeap;
begin
  PrevHeap := GpJsPushGCHeap(FHeap);
  try
    Result := TGpJsObject.Create;
  finally
    GpJsPopGCHeap(PrevHeap);
  end;
  if AProto <> nil then
    Result.TrySetPrototype(AProto);
  // TGpJsObject.Create self-registered into the pushed heap above.
end;

function TGpJsDomBindingState.NativeVal(const AName: string;
  const AImpl: TGpJsNativeFunc; const ALen: Integer;
  const AConstructible: Boolean; const AProto: IGpJsObject): TGpJsValue;
var
  Fn: TGpJsNativeFunction;
  PrevHeap: TGpJsGCHeap;
begin
  PrevHeap := GpJsPushGCHeap(FHeap);
  try
    Fn := TGpJsNativeFunction.Create(AName, AImpl, ALen);
  finally
    GpJsPopGCHeap(PrevHeap);
  end;
  if AConstructible then
    Fn.SetConstructible(True);
  if AProto <> nil then
    Fn.TrySetPrototype(AProto)
  else if Builtins <> nil then
    Fn.TrySetPrototype(Builtins.FunctionPrototype);
  Result := TGpJsValue.MakeObject(Fn);
end;

procedure TGpJsDomBindingState.DefMethod(const AProto: IGpJsObject;
  const AName: string; const AImpl: TGpJsNativeFunc; const ALen: Integer);
begin
  DefData(AProto, AName, NativeVal(AName, AImpl, ALen), True, False, True);
end;

procedure TGpJsDomBindingState.DefGetter(const AProto: IGpJsObject;
  const AName: string; const AImpl: TGpJsNativeFunc);
begin
  AProto.DefineAccessorProperty(AName, NativeVal('get ' + AName, AImpl),
    TGpJsValue.MakeUndefined, False, True);
end;

procedure TGpJsDomBindingState.DefGetterSetter(const AProto: IGpJsObject;
  const AName: string; const AGetter, ASetter: TGpJsNativeFunc);
begin
  AProto.DefineAccessorProperty(AName,
    NativeVal('get ' + AName, AGetter), NativeVal('set ' + AName, ASetter),
    False, True);
end;

procedure TGpJsDomBindingState.DefData(const AObj: IGpJsObject;
  const AName: string; const AValue: TGpJsValue; const AWritable,
  AEnumerable, AConfigurable: Boolean);
begin
  AObj.DefineOwnProperty(AName, AValue, AWritable, AEnumerable, AConfigurable);
end;

function TGpJsDomBindingState.MakeCtor(const AName: string;
  const AImpl: TGpJsNativeFunc; const ALen: Integer;
  const AProto: IGpJsObject): IGpJsObject;
var
  CtorVal: TGpJsValue;
begin
  CtorVal := NativeVal(AName, AImpl, ALen, True, Builtins.FunctionPrototype);
  TryAsObj(CtorVal, Result);
  DefData(Result, 'prototype', TGpJsValue.MakeObject(AProto),
    True, False, False);
  DefData(AProto, 'constructor', CtorVal, True, False, True);
end;

function TGpJsDomBindingState.ThrowNamed(const AClassName,
  AMsg: string): Boolean;
var
  ErrVal: TGpJsValue;
  ErrObj: IGpJsObject;
begin
  Result := False;
  if MakeNamedError(AClassName, AMsg, ErrVal) then
    GpJsSetPendingThrow(ErrVal)
  else if MakeNamedError('Error', AMsg, ErrVal) and TryAsObj(ErrVal, ErrObj) then
  begin
    DefData(ErrObj, 'name', TGpJsValue.MakeString(AClassName), True, False, True);
    GpJsSetPendingThrow(ErrVal);
  end
  else
    GpJsSetPendingThrow(TGpJsValue.MakeString(AMsg));
end;

function TGpJsDomBindingState.MakeNamedError(const AClassName, AMsg: string;
  out AValue: TGpJsValue): Boolean;
var
  CtorVal: TGpJsValue;
  F: TGpJsFunction;
  Res: TGpJsValue;
begin
  AValue := TGpJsValue.MakeUndefined;
  Result := False;
  if (FRealm = nil) or (FRealm.GlobalScope = nil) then
    Exit;
  if not FRealm.GlobalScope.TryGet(AClassName, CtorVal) then
    Exit;
  if TryAsFunc(CtorVal, F) and
    TGpJsEvaluator.CallFunction(F, TGpJsValue.MakeUndefined,
      TArray<TGpJsValue>.Create(TGpJsValue.MakeString(AMsg)), Res) and
    Res.IsObject then
  begin
    AValue := Res;
    Result := True;
  end;
end;

function TGpJsDomBindingState.IsConstructThis(const AThis: TGpJsValue;
  const AProto: IGpJsObject): Boolean;
var
  Obj: IGpJsObject;
begin
  Result := TryAsObj(AThis, Obj) and (Obj.Prototype = AProto);
end;

function TGpJsDomBindingState.ArrayOf(
  const AItems: TArray<TGpJsValue>): TGpJsValue;
begin
  Result := Builtins.MakeArrayValue(AItems);
end;

function TGpJsDomBindingState.StrArrayOf(
  const AItems: TArray<string>): TGpJsValue;
var
  Vals: TArray<TGpJsValue>;
  I: Integer;
begin
  SetLength(Vals, Length(AItems));
  for I := 0 to High(AItems) do
    Vals[I] := TGpJsValue.MakeString(AItems[I]);
  Result := ArrayOf(Vals);
end;

function TGpJsDomBindingState.MakePromise: TGpJsPromise;
begin
  Result := TGpJsPromise.CreateWithProto(Builtins.PromisePrototype,
    FHeap.EventLoop);
end;

{ ---- holder extraction ---- }

function TGpJsDomBindingState.NodeHolderOf(const AThis: TGpJsValue;
  out AHolder: TNodeHolder): Boolean;
begin
  AHolder := nil;
  Result := False;
  if FDisposed then
    Exit;
  if DataOf(AThis) is TNodeHolder then
  begin
    AHolder := TNodeHolder(DataOf(AThis));
    Result := AHolder.Node <> nil;
  end;
end;

function TGpJsDomBindingState.NodeOf(const AThis: TGpJsValue;
  out ANode: TGpNode): Boolean;
var
  H: TNodeHolder;
begin
  ANode := nil;
  Result := NodeHolderOf(AThis, H);
  if Result then
    ANode := H.Node
  else if not FDisposed then
    ThrowNamed('TypeError', 'Illegal invocation');
end;

function TGpJsDomBindingState.ElementOf(const AThis: TGpJsValue;
  out AEl: TGpElement): Boolean;
var
  Node: TGpNode;
begin
  AEl := nil;
  Result := NodeOf(AThis, Node) and (Node is TGpElement);
  if Result then
    AEl := TGpElement(Node);
end;

function TGpJsDomBindingState.UnwrapNode(const AValue: TGpJsValue;
  out ANode: TGpNode): Boolean;
var
  H: TNodeHolder;
begin
  ANode := nil;
  Result := False;
  if DataOf(AValue) is TNodeHolder then
  begin
    H := TNodeHolder(DataOf(AValue));
    ANode := H.Node;
    Result := ANode <> nil;
  end;
end;

function TGpJsDomBindingState.EventHolderOf(const AThis: TGpJsValue;
  out AHolder: TEventHolder): Boolean;
begin
  AHolder := nil;
  Result := False;
  if FDisposed then
    Exit;
  if DataOf(AThis) is TEventHolder then
  begin
    AHolder := TEventHolder(DataOf(AThis));
    Result := AHolder.Event <> nil;
  end;
end;

function TGpJsDomBindingState.ResolveTarget(const AThis: TGpJsValue;
  out ATarget: TGpEventTarget; out AThisVal: TGpJsValue): Boolean;
var
  D: TObject;
  H: TNodeHolder;
  TH: TEventTargetHolder;
  MH: TMqlHolder;
begin
  ATarget := nil;
  AThisVal := AThis;
  Result := False;
  if FDisposed then
    Exit;
  if (FRealm <> nil) and SameJsObject(AThis,
    TGpJsValue.MakeObject(FRealm.GlobalObject)) then
  begin
    if FDocument <> nil then
      ATarget := FDocument.WindowTarget;
    Result := ATarget <> nil;
    Exit;
  end;
  D := DataOf(AThis);
  if D is TNodeHolder then
  begin
    H := TNodeHolder(D);
    ATarget := H.Node;
    Result := ATarget <> nil;
  end
  else if D is TEventTargetHolder then
  begin
    TH := TEventTargetHolder(D);
    ATarget := TH.Target;
    Result := ATarget <> nil;
  end
  else if D is TMqlHolder then
  begin
    MH := TMqlHolder(D);
    ATarget := MH.Target;
    Result := ATarget <> nil;
  end;
  if not Result then
    ThrowNamed('TypeError', 'Illegal invocation');
end;

{ ---- wrappers ---- }

function TGpJsDomBindingState.WrapNode(ANode: TGpNode): TGpJsValue;
begin
  if ANode = nil then
    Result := TGpJsValue.MakeNull
  else
    Result := WrapNodeInternal(ANode);
end;

function TGpJsDomBindingState.WrapNodeInternal(ANode: TGpNode): TGpJsValue;
var
  WeakRef: TGpWeak<IGpJsObject>;
  Obj: IGpJsObject;
  Holder: TNodeHolder;
  Proto: IGpJsObject;
begin
  if FCache.TryGetValue(ANode, WeakRef) and WeakRef.TryGet(Obj) then
    Exit(TGpJsValue.MakeObject(Obj));
  if ANode is TGpShadowRoot then
    Proto := FShadowProto
  else if ANode is TGpDocument then
    Proto := FDocumentProto
  else if ANode is TGpMathMLElement then
    Proto := FMathMLElementProto
  else if ANode is TGpSvgElement then
  begin
    var Tag := TGpSvgElement(ANode).LocalName;
    var Name := UpperCase(Copy(Tag, 1, 1)) + Copy(Tag, 2, MaxInt);
    if Tag = 'svg' then
      Name := 'SVG'
    else if Tag = 'tspan' then
      Name := 'TSpan'
    else if Tag.StartsWith('fe') then
      Name := 'FE' + Copy(Tag, 3, MaxInt);
    if not FSvgPrototypes.TryGetValue('SVG' + Name + 'Element', Proto) then
      Proto := FSvgPrototypes['SVGElement'];
  end
  else if ANode is TGpElement then
  begin
    if TGpElement(ANode).NamespaceURI = 'http://www.w3.org/1999/xhtml' then
      Proto := FHTMLElementProto
    else
      Proto := FElementProto;
  end
  else if ANode is TGpAttr then
    Proto := FAttrProto
  else if ANode is TGpText then
    Proto := FTextProto
  else if ANode is TGpComment then
    Proto := FTextProto
  else if ANode is TGpDocumentFragment then
    Proto := FFragProto
  else
    Proto := FNodeProto;
  Obj := NewObj(Proto);
  Holder := TNodeHolder.Create;
  Holder.Node := ANode;
  Obj.SetInternalData(Holder);
  WeakRef.Reset(Obj);
  FCache.AddOrSetValue(ANode, WeakRef);
  Result := TGpJsValue.MakeObject(Obj);
end;

function TGpJsDomBindingState.WrapChildNodes(AList: TGpChildNodes): TGpJsValue;
var
  WeakRef: TGpWeak<IGpJsObject>;
  Obj: IGpJsObject;
  Holder: TCollHolder;
begin
  if AList = nil then
    Exit(TGpJsValue.MakeNull);
  if FCache.TryGetValue(AList, WeakRef) and WeakRef.TryGet(Obj) then
    Exit(TGpJsValue.MakeObject(Obj));
  Obj := NewObj(FNodeListProto);
  Holder := TCollHolder.Create;
  Holder.Kind := 0;
  Holder.ChildNodes := AList;
  Obj.SetInternalData(Holder);
  WeakRef.Reset(Obj);
  FCache.AddOrSetValue(AList, WeakRef);
  Result := TGpJsValue.MakeObject(Obj);
end;

function TGpJsDomBindingState.WrapHTMLColl(
  ACollection: TGpHTMLCollection; const AOwned: Boolean): TGpJsValue;
var
  WeakRef: TGpWeak<IGpJsObject>;
  Obj: IGpJsObject;
  Holder: TCollHolder;
begin
  if ACollection = nil then
    Exit(TGpJsValue.MakeNull);
  if not AOwned then
  begin
    if FCache.TryGetValue(ACollection, WeakRef) and WeakRef.TryGet(Obj) then
      Exit(TGpJsValue.MakeObject(Obj));
  end;
  Obj := NewObj(FNodeListProto);
  Holder := TCollHolder.Create;
  Holder.Kind := 2;
  Holder.Coll := ACollection;
  Holder.OwnedColl := AOwned;
  Obj.SetInternalData(Holder);
  if not AOwned then
  begin
    WeakRef.Reset(Obj);
    FCache.AddOrSetValue(ACollection, WeakRef);
  end;
  Result := TGpJsValue.MakeObject(Obj);
end;

function TGpJsDomBindingState.WrapClassList(
  AList: TGpDOMTokenList): TGpJsValue;
var
  WeakRef: TGpWeak<IGpJsObject>;
  Obj: IGpJsObject;
  Holder: TClassListHolder;
begin
  if AList = nil then
    Exit(TGpJsValue.MakeNull);
  if FCache.TryGetValue(AList, WeakRef) and WeakRef.TryGet(Obj) then
    Exit(TGpJsValue.MakeObject(Obj));
  Obj := NewObj(FClassListProto);
  Holder := TClassListHolder.Create;
  Holder.List := AList;
  Obj.SetInternalData(Holder);
  WeakRef.Reset(Obj);
  FCache.AddOrSetValue(AList, WeakRef);
  Result := TGpJsValue.MakeObject(Obj);
end;

function TGpJsDomBindingState.WrapStyle(
  ADecl: TGpCSSStyleDeclaration): TGpJsValue;
var
  WeakRef: TGpWeak<IGpJsObject>;
  Obj: IGpJsObject;
  Holder: TStyleHolder;
begin
  if ADecl = nil then
    Exit(TGpJsValue.MakeNull);
  if FCache.TryGetValue(ADecl, WeakRef) and WeakRef.TryGet(Obj) then
    Exit(TGpJsValue.MakeObject(Obj));
  Obj := NewObj(FStyleProto);
  Holder := TStyleHolder.Create;
  Holder.Decl := ADecl;
  Obj.SetInternalData(Holder);
  WeakRef.Reset(Obj);
  FCache.AddOrSetValue(ADecl, WeakRef);
  Result := TGpJsValue.MakeObject(Obj);
end;

function TGpJsDomBindingState.WrapTargetObj(ATarget: TObject): TGpJsValue;
var
  WeakRef: TGpWeak<IGpJsObject>;
  Obj: IGpJsObject;
  Holder: TEventTargetHolder;
begin
  if ATarget = nil then
    Exit(TGpJsValue.MakeNull);
  if ATarget is TGpNode then
    Exit(WrapNodeInternal(TGpNode(ATarget)));
  if (FDocument <> nil) and (ATarget = FDocument.WindowTarget) then
    Exit(TGpJsValue.MakeObject(FRealm.GlobalObject));
  if FCache.TryGetValue(ATarget, WeakRef) and WeakRef.TryGet(Obj) then
    Exit(TGpJsValue.MakeObject(Obj));
  if ATarget is TGpEventTarget then
  begin
    Obj := NewObj(FEventTargetProto);
    Holder := TEventTargetHolder.Create;
    Holder.Target := TGpEventTarget(ATarget);
    Holder.Owned := False;
    Obj.SetInternalData(Holder);
    WeakRef.Reset(Obj);
    FCache.AddOrSetValue(ATarget, WeakRef);
    Exit(TGpJsValue.MakeObject(Obj));
  end;
  Result := TGpJsValue.MakeNull;
end;

function TGpJsDomBindingState.WrapEventPub(AEvent: TObject): TGpJsValue;
begin
  if AEvent is TGpEvent then
    Result := WrapEventInternal(TGpEvent(AEvent), False,
      TGpJsValue.MakeUndefined, False)
  else
    Result := TGpJsValue.MakeNull;
end;

function TGpJsDomBindingState.WrapEventInternal(AEvent: TGpEvent;
  const AOwned: Boolean; const ADetail: TGpJsValue;
  const AHasDetail: Boolean): TGpJsValue;
var
  WeakRef: TGpWeak<IGpJsObject>;
  Obj: IGpJsObject;
  Holder: TEventHolder;
  Proto: IGpJsObject;
begin
  if AEvent = nil then
    Exit(TGpJsValue.MakeNull);
  if not AOwned then
  begin
    if FCache.TryGetValue(AEvent, WeakRef) and WeakRef.TryGet(Obj) then
      Exit(TGpJsValue.MakeObject(Obj));
  end;
  if AEvent is TGpCustomEvent then
    Proto := FCustomEventProto
  else if AEvent is TGpWheelEvent then
    Proto := FWheelEventProto
  else
    Proto := FEventProto;
  Obj := NewObj(Proto);
  Holder := TEventHolder.Create;
  Holder.Event := AEvent;
  Holder.Owned := AOwned;
  Holder.Detail := ADetail;
  Holder.HasDetail := AHasDetail;
  Obj.SetInternalData(Holder);
  if not AOwned then
  begin
    WeakRef.Reset(Obj);
    FCache.AddOrSetValue(AEvent, WeakRef);
  end;
  Result := TGpJsValue.MakeObject(Obj);
end;

function TGpJsDomBindingState.NodeListArray(
  const ANodes: TGpNodeList): TGpJsValue;
var
  Items: TArray<TGpJsValue>;
  I: Integer;
begin
  SetLength(Items, Length(ANodes));
  for I := 0 to High(ANodes) do
    Items[I] := WrapNodeInternal(ANodes[I]);
  Result := ArrayOf(Items);
end;

function TGpJsDomBindingState.ElementListArray(
  const AList: TGpElementList): TGpJsValue;
var
  Items: TArray<TGpJsValue>;
  I: Integer;
begin
  SetLength(Items, Length(AList));
  for I := 0 to High(AList) do
    Items[I] := WrapNodeInternal(AList[I]);
  Result := ArrayOf(Items);
end;

{ ---- URL helpers ---- }

function TGpJsDomBindingState.CurrentLocationUrl(out AUrl: TGpUrl): Boolean;
begin
  Result := ParseAbsoluteUrl(FLocationHref, AUrl);
end;

function TGpJsDomBindingState.BrowsingCtx: TGpBrowsingContext;
begin
  Result := nil;
  if (FDocument <> nil) and not FDisposed then
    Result := TGpBrowsingContext(GpDocumentBrowsingContext(FDocument));
end;

procedure TGpJsDomBindingState.SyncCtxPush(const AHref: string);
var
  Ctx: TGpBrowsingContext;
begin
  Ctx := BrowsingCtx;
  if Ctx <> nil then
    Ctx.PushSameDocumentEntry(AHref);
end;

procedure TGpJsDomBindingState.SyncCtxReplace(const AHref: string);
var
  Ctx: TGpBrowsingContext;
begin
  Ctx := BrowsingCtx;
  if Ctx <> nil then
    Ctx.ReplaceCurrentEntryUrl(AHref);
end;

procedure TGpJsDomBindingState.SyncCtxGo(const ADelta: Integer);
var
  Ctx: TGpBrowsingContext;
begin
  Ctx := BrowsingCtx;
  if (Ctx <> nil) and (ADelta <> 0) then
    Ctx.Go(ADelta);
end;

function TGpJsDomBindingState.RunScriptSource(const ASource: string): TGpJsEvalResult;
begin
  if FDisposed or (FRealm = nil) then
    Exit(TGpJsEvalResult.Err(TGpJsError.Create(gpJsErrorUnsupported,
      'script execution on disposed bindings', 0, 0, 0, 0)));
  if FScriptEnv = nil then
    FScriptEnv := TGpJsEnvironment.Create(FRealm);
  Result := TGpJsEvaluator.ExecSource(ASource, FScriptEnv);
end;

function TGpJsDomBindingState.ExecuteScriptSource(const ASource: string): TGpScriptResult;
var
  R: TGpJsEvalResult;
begin
  Result := Default(TGpScriptResult);
  R := RunScriptSource(ASource);
  Result.Ok := R.IsOk;
  if R.IsOk then
    Result.ErrorMessage := ''
  else
    Result.ErrorMessage := R.Error.Message;
end;

function TGpJsDomBindingState.ResolveHref(const ARef: string;
  out AHref: string): Boolean;
var
  Base, Resolved: TGpUrl;
begin
  AHref := '';
  if ParseAbsoluteUrl(ARef, Resolved) then
  begin
    AHref := Resolved.Serialize;
    Exit(True);
  end;
  if CurrentLocationUrl(Base) and TGpUrl.TryResolve(Base, ARef, Resolved) then
  begin
    AHref := Resolved.Serialize;
    Exit(True);
  end;
  Result := False;
end;

procedure TGpJsDomBindingState.SyncParamsFromUrl(const AHolder: TUrlHolder);
var
  PH: TParamsHolder;
  Q: string;
begin
  if (AHolder = nil) or not (AHolder.ParamsHolder is TParamsHolder) then
    Exit;
  PH := TParamsHolder(AHolder.ParamsHolder);
  Q := '';
  if AHolder.Url.HasQuery then
    Q := AHolder.Url.Query;
  PH.Params.Free;
  PH.Params := TGpUrlSearchParams.Create(Q);
end;

procedure TGpJsDomBindingState.SyncUrlFromParams(const AHolder: TUrlHolder);
var
  PH: TParamsHolder;
  Parts: TGpUrlParts;
  U: TGpUrl;
  S: string;
begin
  if (AHolder = nil) or not (AHolder.ParamsHolder is TParamsHolder) then
    Exit;
  PH := TParamsHolder(AHolder.ParamsHolder);
  Parts := AHolder.Url.Parts;
  S := PH.Params.Serialize;
  if S = '' then
  begin
    Parts.HasQuery := False;
    Parts.Query := '';
  end
  else
  begin
    Parts.HasQuery := True;
    Parts.Query := S;
  end;
  if ParseAbsoluteUrl(UrlFromParts(Parts), U) then
    AHolder.Url := U;
end;

procedure TGpJsDomBindingState.TrackOwnedRoot(ANode: TGpNode);
var
  I: Integer;
begin
  if (ANode = nil) or (ANode.Parent <> nil) or
    (ANode.Kind = gpNodeDocument) then
    Exit;
  for I := 0 to High(FJsOwnedRoots) do
    if FJsOwnedRoots[I] = ANode then
      Exit;
  SetLength(FJsOwnedRoots, Length(FJsOwnedRoots) + 1);
  FJsOwnedRoots[High(FJsOwnedRoots)] := ANode;
end;

procedure TGpJsDomBindingState.UntrackOwned(ANode: TGpNode);
var
  I, J: Integer;
begin
  for I := 0 to High(FJsOwnedRoots) do
    if FJsOwnedRoots[I] = ANode then
    begin
      for J := I to High(FJsOwnedRoots) - 1 do
        FJsOwnedRoots[J] := FJsOwnedRoots[J + 1];
      SetLength(FJsOwnedRoots, Length(FJsOwnedRoots) - 1);
      Exit;
    end;
end;

function TGpJsDomBindingState.AppendNodesOrStrings(const AParentNode: TGpNode;
  const AArgs: TArray<TGpJsValue>; const APrepend: Boolean): Boolean;
var
  I: Integer;
  N: TGpNode;
  Doc: TGpDocument;
begin
  Result := True;
  Doc := AParentNode.OwnerDocument;
  if Doc = nil then
    Doc := FDocument;
  for I := 0 to High(AArgs) do
  begin
    if AArgs[I].IsString then
    begin
      N := Doc.CreateTextNode(AArgs[I].StringValue);
      if APrepend then
        AParentNode.Prepend(N)
      else
        AParentNode.AppendChild(N);
    end
    else if UnwrapNode(AArgs[I], N) then
    begin
      if APrepend then
        AParentNode.Prepend(N)
      else
        AParentNode.AppendChild(N);
      UntrackOwned(N);
    end
    else
    begin
      Result := False;
      Exit;
    end;
  end;
end;

{ ---- Node factories ---- }

function TGpJsDomBindingState.NodeGetterFor(const AProp: string): TGpJsNativeFunc;
var
  N: string;
begin
  N := AProp;
  Result := function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
    out AResult: TGpJsValue): Boolean
  var
    Node: TGpNode;
    Doc: TGpDocument;
  begin
    AResult := TGpJsValue.MakeUndefined;
    Result := True;
    if not NodeOf(AThis, Node) then
      Exit(False);
    if N = 'childNodes' then
      AResult := WrapChildNodes(Node.ChildNodes)
    else if N = 'children' then
      AResult := WrapHTMLColl(Node.Children, False)
    else if N = 'firstChild' then
      AResult := WrapNode(Node.FirstChild)
    else if N = 'lastChild' then
      AResult := WrapNode(Node.LastChild)
    else if N = 'parentNode' then
      AResult := WrapNode(Node.ParentNode)
    else if N = 'parentElement' then
      AResult := WrapNode(Node.ParentElement)
    else if N = 'nextSibling' then
      AResult := WrapNode(Node.NextSibling)
    else if N = 'previousSibling' then
      AResult := WrapNode(Node.PreviousSibling)
    else if N = 'firstElementChild' then
      AResult := WrapNode(Node.FirstElementChild)
    else if N = 'lastElementChild' then
      AResult := WrapNode(Node.LastElementChild)
    else if N = 'nextElementSibling' then
      AResult := WrapNode(Node.NextElementSibling)
    else if N = 'previousElementSibling' then
      AResult := WrapNode(Node.PreviousElementSibling)
    else if N = 'nodeType' then
      AResult := TGpJsValue.MakeNumber(Node.GetNodeType)
    else if N = 'nodeName' then
      AResult := TGpJsValue.MakeString(Node.GetNodeName)
    else if N = 'nodeValue' then
      AResult := TGpJsValue.MakeString(Node.NodeValue)
    else if N = 'textContent' then
      AResult := TGpJsValue.MakeString(Node.TextContent)
    else if N = 'ownerDocument' then
    begin
      Doc := Node.OwnerDocument;
      if Doc <> nil then
        AResult := WrapNodeInternal(Doc)
      else
        AResult := TGpJsValue.MakeNull;
    end
    else if N = 'baseURI' then
      AResult := TGpJsValue.MakeString(Node.BaseURI)
    else if N = 'isConnected' then
      AResult := TGpJsValue.MakeBoolean(Node.GetIsConnected)
    else if N = 'childElementCount' then
      AResult := TGpJsValue.MakeNumber(Node.GetChildElementCount)
    else if N = 'innerHTML' then
      AResult := TGpJsValue.MakeString(Node.InnerHTML)
    else if N = 'outerHTML' then
      AResult := TGpJsValue.MakeString(Node.OuterHTML)
    else if N = 'data' then
      AResult := TGpJsValue.MakeString(Node.Data);
  end;
end;

function TGpJsDomBindingState.NodeSetterFor(const AProp: string): TGpJsNativeFunc;
var
  N: string;
begin
  N := AProp;
  Result := function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
    out AResult: TGpJsValue): Boolean
  var
    Node: TGpNode;
    S: string;
  begin
    AResult := TGpJsValue.MakeUndefined;
    Result := NodeOf(AThis, Node) and StrArg(AArgs, 0, S);
    if not Result then
      Exit;
    if N = 'nodeValue' then
      Node.NodeValue := S
    else if N = 'textContent' then
      Node.TextContent := S
    else if N = 'innerHTML' then
      Node.InnerHTML := S
    else if N = 'outerHTML' then
    begin
      if (Node.Parent <> nil) and (Node.Parent.Kind <> gpNodeDocument) then
      begin
        Node.OuterHTML := S;
        TrackOwnedRoot(Node);
      end;
    end
    else if N = 'data' then
      Node.Data := S;
  end;
end;

{ ---- Element factories ---- }

function TGpJsDomBindingState.ElementGetterFor(const AProp: string): TGpJsNativeFunc;
var
  N: string;
begin
  N := AProp;
  Result := function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
    out AResult: TGpJsValue): Boolean
  var
    El: TGpElement;
    Attrs: TArray<TGpAttr>;
    Items: TArray<TGpJsValue>;
    I: Integer;
  begin
    AResult := TGpJsValue.MakeUndefined;
    Result := True;
    if not ElementOf(AThis, El) then
      Exit(False);
    if N = 'tagName' then
    begin
      if (El.NamespaceURI = '') or
        (El.NamespaceURI = 'http://www.w3.org/1999/xhtml') then
        AResult := TGpJsValue.MakeString(AnsiUpperCase(El.TagName))
      else
        AResult := TGpJsValue.MakeString(El.TagName);
    end
    else if N = 'id' then
      AResult := TGpJsValue.MakeString(El.Id)
    else if N = 'className' then
      AResult := TGpJsValue.MakeString(El.ClassNameAttr)
    else if N = 'classList' then
      AResult := WrapClassList(El.ClassList)
    else if N = 'style' then
      AResult := WrapStyle(El.Style)
    else if N = 'attributes' then
    begin
      Attrs := El.Attributes;
      SetLength(Items, Length(Attrs));
      for I := 0 to High(Attrs) do
        Items[I] := WrapNodeInternal(Attrs[I]);
      AResult := ArrayOf(Items);
    end
    else if N = 'innerText' then
      AResult := TGpJsValue.MakeString(El.InnerText)
    else if N = 'shadowRoot' then
      AResult := WrapNode(El.ShadowRoot)
    else if N = 'clientWidth' then
      AResult := TGpJsValue.MakeNumber(El.ClientWidth)
    else if N = 'clientHeight' then
      AResult := TGpJsValue.MakeNumber(El.ClientHeight)
    else if N = 'scrollWidth' then
      AResult := TGpJsValue.MakeNumber(El.ScrollWidth)
    else if N = 'scrollHeight' then
      AResult := TGpJsValue.MakeNumber(El.ScrollHeight)
    else if N = 'offsetWidth' then
      AResult := TGpJsValue.MakeNumber(El.OffsetWidth)
    else if N = 'offsetHeight' then
      AResult := TGpJsValue.MakeNumber(El.OffsetHeight)
    else if N = 'ownerSVGElement' then
    begin
      if not (El is TGpSvgElement) then
        Exit(ThrowNamed('TypeError', 'Illegal invocation'));
      AResult := WrapNode(TGpSvgElement(El).OwnerSVGElement);
    end
    else if N = 'viewportElement' then
    begin
      if not (El is TGpSvgElement) then
        Exit(ThrowNamed('TypeError', 'Illegal invocation'));
      AResult := WrapNode(TGpSvgElement(El).ViewportElement);
    end;
  end;
end;

function TGpJsDomBindingState.ElementSetterFor(const AProp: string): TGpJsNativeFunc;
var
  N: string;
begin
  N := AProp;
  Result := function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
    out AResult: TGpJsValue): Boolean
  var
    El: TGpElement;
    S: string;
  begin
    AResult := TGpJsValue.MakeUndefined;
    Result := ElementOf(AThis, El) and StrArg(AArgs, 0, S);
    if not Result then
      Exit;
    if N = 'id' then
      El.Id := S
    else if N = 'className' then
      El.ClassNameAttr := S
    else if N = 'innerText' then
      El.InnerText := S;
  end;
end;

function TGpJsDomBindingState.ElementMethodFor(const AName: string): TGpJsNativeFunc;
var
  N: string;
begin
  N := AName;
  Result := function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
    out AResult: TGpJsValue): Boolean
  var
    El: TGpElement;
    Node: TGpNode;
    S, Val: string;
    Old: TGpAttr;
  begin
    AResult := TGpJsValue.MakeUndefined;
    Result := ElementOf(AThis, El);
    if not Result then
      Exit;
    Val := '';
    if N = 'getAttribute' then
    begin
      Result := StrArg(AArgs, 0, S);
      if Result and El.GetAttribute(S, Val) then
        AResult := TGpJsValue.MakeString(Val)
      else
        AResult := TGpJsValue.MakeNull;
    end
    else if N = 'setAttribute' then
    begin
      Result := StrArg(AArgs, 0, S);
      if Result and (Length(AArgs) > 1) then
        Result := StrArg(AArgs, 1, Val);
      if Result then
        El.SetAttribute(S, Val);
    end
    else if N = 'removeAttribute' then
    begin
      Result := StrArg(AArgs, 0, S);
      if Result then
        El.RemoveAttribute(S);
    end
    else if N = 'hasAttribute' then
    begin
      Result := StrArg(AArgs, 0, S);
      if Result then
        AResult := TGpJsValue.MakeBoolean(El.HasAttribute(S));
    end
    else if N = 'toggleAttribute' then
    begin
      Result := StrArg(AArgs, 0, S);
      if Result then
      begin
        if (Length(AArgs) > 1) and not ArgAt(AArgs, 1).IsUndefined then
          AResult := TGpJsValue.MakeBoolean(
            El.ToggleAttribute(S, ArgAt(AArgs, 1).ToBoolean))
        else
          AResult := TGpJsValue.MakeBoolean(El.ToggleAttribute(S));
      end;
    end
    else if N = 'getAttributeNames' then
      AResult := StrArrayOf(El.GetAttributeNames)
    else if N = 'querySelector' then
    begin
      Result := StrArg(AArgs, 0, S);
      if Result then
        AResult := WrapNode(El.QuerySelector(S));
    end
    else if N = 'querySelectorAll' then
    begin
      Result := StrArg(AArgs, 0, S);
      if Result then
        AResult := ElementListArray(El.QuerySelectorAll(S));
    end
    else if N = 'getElementsByTagName' then
    begin
      Result := StrArg(AArgs, 0, S);
      if Result then
        AResult := WrapHTMLColl(El.GetElementsByTagName(S), True);
    end
    else if N = 'getElementsByClassName' then
    begin
      Result := StrArg(AArgs, 0, S);
      if Result then
        AResult := WrapHTMLColl(El.GetElementsByClassName(S), True);
    end
    else if N = 'matches' then
    begin
      Result := StrArg(AArgs, 0, S);
      if Result then
        AResult := TGpJsValue.MakeBoolean(El.Matches(S));
    end
    else if N = 'closest' then
    begin
      Result := StrArg(AArgs, 0, S);
      if Result then
        AResult := WrapNode(El.Closest(S));
    end
    else if N = 'append' then
      Result := AppendNodesOrStrings(El, AArgs, False)
    else if N = 'prepend' then
      Result := AppendNodesOrStrings(El, AArgs, True)
    else if N = 'setAttributeNode' then
    begin
      Result := UnwrapNode(ArgAt(AArgs, 0), Node) and (Node is TGpAttr);
      if Result then
      begin
        Old := El.SetAttributeNode(TGpAttr(Node));
        AResult := WrapNode(Old);
      end;
    end
    else if N = 'removeAttributeNode' then
    begin
      Result := UnwrapNode(ArgAt(AArgs, 0), Node) and (Node is TGpAttr);
      if Result then
      begin
        Old := El.RemoveAttributeNode(TGpAttr(Node));
        AResult := WrapNode(Old);
      end;
    end
    else if N = 'click' then
      El.Click()
    else if N = 'focus' then
      El.Focus()
    else if N = 'blur' then
      El.Blur()
    else if N = 'attachShadow' then
    begin
      S := ObjStrProp(ArgAt(AArgs, 0), 'mode', 'open');
      try
        if S = 'closed' then
          AResult := WrapNodeInternal(El.AttachShadow(gpShadowClosed))
        else
          AResult := WrapNodeInternal(El.AttachShadow(gpShadowOpen));
      except
        on E: EGpShadowNotSupported do
          Exit(ThrowNamed('NotSupportedError', E.Message));
      end;
    end
    else if N = 'insertAdjacentHTML' then
    begin
      Result := StrArg(AArgs, 0, S);
      if Result and (Length(AArgs) > 1) then
        Result := StrArg(AArgs, 1, Val);
      if Result then
        El.InsertAdjacentHTML(S, Val);
    end;
  end;
end;

{ ---- Document factories ---- }

function TGpJsDomBindingState.DocumentGetterFor(const AProp: string): TGpJsNativeFunc;
var
  N: string;
begin
  N := AProp;
  Result := function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
    out AResult: TGpJsValue): Boolean
  var
    Node: TGpNode;
    Doc: TGpDocument;
    RS: string;
  begin
    AResult := TGpJsValue.MakeUndefined;
    Result := NodeOf(AThis, Node) and (Node is TGpDocument);
    if not Result then
      Exit(False);
    Doc := TGpDocument(Node);
    if N = 'documentElement' then
      AResult := WrapNode(Doc.DocumentElement)
    else if N = 'head' then
      AResult := WrapNode(Doc.Head)
    else if N = 'body' then
      AResult := WrapNode(Doc.Body)
    else if N = 'title' then
      AResult := TGpJsValue.MakeString(Doc.Title)
    else if N = 'URL' then
      AResult := TGpJsValue.MakeString(Doc.URL)
    else if N = 'documentURI' then
      AResult := TGpJsValue.MakeString(Doc.DocumentURI)
    else if N = 'domain' then
      AResult := TGpJsValue.MakeString(Doc.Domain)
    else if N = 'cookie' then
      AResult := TGpJsValue.MakeString(Doc.Cookie)
    else if N = 'readyState' then
    begin
      case Doc.ReadyState of
        gpReadyLoading: RS := 'loading';
        gpReadyInteractive: RS := 'interactive';
      else
        RS := 'complete';
      end;
      AResult := TGpJsValue.MakeString(RS);
    end
    else if N = 'characterSet' then
      AResult := TGpJsValue.MakeString(Doc.CharacterSet)
    else if N = 'contentType' then
      AResult := TGpJsValue.MakeString(Doc.ContentType)
    else if N = 'compatMode' then
      AResult := TGpJsValue.MakeString(Doc.CompatMode)
    else if N = 'doctype' then
      AResult := WrapNode(Doc.Doctype)
    else if N = 'referrer' then
      AResult := TGpJsValue.MakeString(Doc.Referrer)
    else if N = 'lastModified' then
      AResult := TGpJsValue.MakeString(Doc.LastModified)
    else if N = 'images' then
      AResult := WrapHTMLColl(Doc.Images, False)
    else if N = 'links' then
      AResult := WrapHTMLColl(Doc.Links, False)
    else if N = 'forms' then
      AResult := WrapHTMLColl(Doc.Forms, False)
    else if N = 'scripts' then
      AResult := WrapHTMLColl(Doc.Scripts, False)
    else if N = 'anchors' then
      AResult := WrapHTMLColl(Doc.Anchors, False)
    else if N = 'defaultView' then
      AResult := TGpJsValue.MakeObject(FRealm.GlobalObject)
    else if N = 'location' then
      AResult := TGpJsValue.MakeObject(FLocationObj)
    else if N = 'activeElement' then
      AResult := WrapNode(Doc.ActiveElement)
    else if N = 'fonts' then
      AResult := WrapFontSet(Doc);
  end;
end;

function TGpJsDomBindingState.WrapLoadedFont(AFace: TGpCssFontFace): TGpJsValue;
begin
  var Obj := NewObj(Builtins.ObjectPrototype);
  DefData(Obj, 'family', TGpJsValue.MakeString(AFace.Family), False, True, True);
  DefData(Obj, 'status', TGpJsValue.MakeString(AFace.Status), False, True, True);
  DefData(Obj, 'unicodeRange', TGpJsValue.MakeString(AFace.UnicodeRange), False, True, True);
  Result := TGpJsValue.MakeObject(Obj);
end;

function TGpJsDomBindingState.WrapFontSet(ADocument: TGpDocument): TGpJsValue;
begin
  ADocument.EnsureLayout;
  if FFontSetObj <> nil then Exit(TGpJsValue.MakeObject(FFontSetObj));
  var Fonts := TGpCssFontFaceSet(ADocument.Fonts);
  FFontCallbacks := TGpPromiseCancellation.Create;
  FPendingFontLoads := TObjectList<TGpPromise<TArray<TGpCssFontFace>>>.Create(True);
  FFontSetObj := NewObj(FEventTargetProto);
  var Holder := TEventTargetHolder.Create;
  Holder.Target := Fonts;
  FFontSetObj.SetInternalData(Holder);
  GpJsGCBarrierValue(Self, TGpJsValue.MakeObject(FFontSetObj));
  DefGetter(FFontSetObj, 'status',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>; out AValue: TGpJsValue): Boolean
    begin
      AValue := TGpJsValue.MakeString(Fonts.Status);
      Result := True;
    end);
  DefGetter(FFontSetObj, 'size',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>; out AValue: TGpJsValue): Boolean
    begin
      AValue := TGpJsValue.MakeNumber(Fonts.Size);
      Result := True;
    end);
  DefGetter(FFontSetObj, 'ready',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>; out AValue: TGpJsValue): Boolean
    begin
      ADocument.EnsureLayout;
      var Ready := Fonts.Ready;
      if Ready <> FFontReady then
      begin
        FFontReady := Ready;
        var Promise := MakePromise;
        FJsFontReady := Promise;
        GpJsGCBarrierObject(Self, Promise);
        var Guard := FFontCallbacks;
        var Pending := not Ready.IsResolved;
        Ready.&Then(
          procedure(const AResult: TGpResult<TObject, TGpError>)
          begin
            if Guard.IsCancelled then Exit;
            Promise.ResolveValue(TGpJsValue.MakeObject(FFontSetObj));
            if Pending and (FHeap <> nil) then FHeap.EventLoop.RunMicrotasks;
          end);
      end;
      AValue := TGpJsValue.MakeObject(FJsFontReady);
      Result := True;
    end);
  DefMethod(FFontSetObj, 'check',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>; out AValue: TGpJsValue): Boolean
    begin
      var Font, Text: string;
      Text := ' ';
      if not StrArg(AArgs, 0, Font) or ((Length(AArgs) > 1) and not StrArg(AArgs, 1, Text)) then Exit(False);
      ADocument.EnsureLayout;
      AValue := TGpJsValue.MakeBoolean(Fonts.Check(Font, Text));
      Result := True;
    end, 1);
  DefMethod(FFontSetObj, 'load',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>; out AValue: TGpJsValue): Boolean
    begin
      var Font, Text: string;
      Text := ' ';
      if not StrArg(AArgs, 0, Font) or ((Length(AArgs) > 1) and not StrArg(AArgs, 1, Text)) then Exit(False);
      ADocument.EnsureLayout;
      var Load := Fonts.Load(Font, Text);
      FPendingFontLoads.Add(Load);
      var Promise := MakePromise;
      FJsFontLoads := FJsFontLoads + [Promise];
      GpJsGCBarrierObject(Self, Promise);
      AValue := TGpJsValue.MakeObject(Promise);
      var Guard := FFontCallbacks;
      var Pending := not Load.IsResolved;
      Load.&Then(
        procedure(const AResult: TGpResult<TArray<TGpCssFontFace>, TGpError>)
        begin
          if Guard.IsCancelled then Exit;
          if AResult.IsOk then
          begin
            var Faces: TArray<TGpJsValue>;
            for var Face in AResult.Value do Faces := Faces + [WrapLoadedFont(Face)];
            Promise.ResolveValue(ArrayOf(Faces));
          end
          else
          begin
            var Error: TGpJsValue;
            if not MakeNamedError('NetworkError', AResult.Error.Message, Error) then
              Error := TGpJsValue.MakeString(AResult.Error.Message);
            Promise.RejectValue(Error);
          end;
          for var I := High(FJsFontLoads) downto 0 do
            if FJsFontLoads[I] = Promise then
            begin
              FJsFontLoads[I] := FJsFontLoads[High(FJsFontLoads)];
              SetLength(FJsFontLoads, Length(FJsFontLoads) - 1);
              Break;
            end;
          FPendingFontLoads.Remove(Load);
          if Pending and (FHeap <> nil) then FHeap.EventLoop.RunMicrotasks;
        end);
      Result := True;
    end, 1);
  Result := TGpJsValue.MakeObject(FFontSetObj);
end;

function TGpJsDomBindingState.DocumentSetterFor(const AProp: string): TGpJsNativeFunc;
var
  N: string;
begin
  N := AProp;
  Result := function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
    out AResult: TGpJsValue): Boolean
  var
    Node: TGpNode;
    Doc: TGpDocument;
    S: string;
  begin
    AResult := TGpJsValue.MakeUndefined;
    Result := NodeOf(AThis, Node) and (Node is TGpDocument);
    if not Result then
      Exit;
    Doc := TGpDocument(Node);
    if N = 'title' then
    begin
      Result := StrArg(AArgs, 0, S);
      if Result then
        Doc.Title := S;
    end
    else if N = 'cookie' then
    begin
      Result := StrArg(AArgs, 0, S);
      if Result then
        Doc.Cookie := S;
    end
    else if N = 'body' then
    begin
      Result := UnwrapNode(ArgAt(AArgs, 0), Node) and (Node is TGpElement);
      if Result then
        Doc.Body := TGpElement(Node);
    end;
  end;
end;

function TGpJsDomBindingState.DocumentMethodFor(const AName: string): TGpJsNativeFunc;
var
  N: string;
begin
  N := AName;
  Result := function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
    out AResult: TGpJsValue): Boolean
  var
    Node: TGpNode;
    Doc: TGpDocument;
    S, NS, Pseudo: string;
    El: TGpNode;
    Attr: TGpAttr;
  begin
    AResult := TGpJsValue.MakeUndefined;
    Result := NodeOf(AThis, Node) and (Node is TGpDocument);
    if not Result then
      Exit;
    Doc := TGpDocument(Node);
    if N = 'createElement' then
    begin
      Result := StrArg(AArgs, 0, S);
      if Result then
      begin
        var Created: TGpNode := Doc.CreateElement(S);
        TrackOwnedRoot(Created);
        AResult := WrapNodeInternal(Created);
      end;
    end
    else if N = 'createElementNS' then
    begin
      Result := StrArg(AArgs, 0, NS) and StrArg(AArgs, 1, S);
      if Result then
      begin
        var Created: TGpNode := Doc.CreateElementNS(NS, S);
        TrackOwnedRoot(Created);
        AResult := WrapNodeInternal(Created);
      end;
    end
    else if N = 'createTextNode' then
    begin
      Result := StrArg(AArgs, 0, S);
      if Result then
      begin
        var Created: TGpNode := Doc.CreateTextNode(S);
        TrackOwnedRoot(Created);
        AResult := WrapNodeInternal(Created);
      end;
    end
    else if N = 'createComment' then
    begin
      Result := StrArg(AArgs, 0, S);
      if Result then
      begin
        var Created: TGpNode := Doc.CreateComment(S);
        TrackOwnedRoot(Created);
        AResult := WrapNodeInternal(Created);
      end;
    end
    else if N = 'createDocumentFragment' then
    begin
      var Created: TGpNode := Doc.CreateDocumentFragment;
      TrackOwnedRoot(Created);
      AResult := WrapNodeInternal(Created);
    end
    else if N = 'createAttribute' then
    begin
      Result := StrArg(AArgs, 0, S);
      if Result then
      begin
        Attr := Doc.CreateAttribute(S);
        SetLength(FPendingAttrs, Length(FPendingAttrs) + 1);
        FPendingAttrs[High(FPendingAttrs)] := Attr;
        AResult := WrapNodeInternal(Attr);
      end;
    end
    else if N = 'getElementById' then
    begin
      Result := StrArg(AArgs, 0, S);
      if Result then
        AResult := WrapNode(Doc.GetElementById(S));
    end
    else if N = 'querySelector' then
    begin
      Result := StrArg(AArgs, 0, S);
      if Result then
        AResult := WrapNode(Doc.QuerySelector(S));
    end
    else if N = 'querySelectorAll' then
    begin
      Result := StrArg(AArgs, 0, S);
      if Result then
        AResult := ElementListArray(Doc.QuerySelectorAll(S));
    end
    else if N = 'getElementsByTagName' then
    begin
      Result := StrArg(AArgs, 0, S);
      if Result then
        AResult := WrapHTMLColl(Doc.GetElementsByTagName(S), True);
    end
    else if N = 'getElementsByClassName' then
    begin
      Result := StrArg(AArgs, 0, S);
      if Result then
        AResult := WrapHTMLColl(Doc.GetElementsByClassName(S), True);
    end
    else if N = 'getElementsByName' then
    begin
      Result := StrArg(AArgs, 0, S);
      if Result then
        AResult := ElementListArray(Doc.GetElementsByName(S));
    end
    else if N = 'getComputedStyle' then
    begin
      Result := UnwrapNode(ArgAt(AArgs, 0), El) and (El is TGpElement);
      if Result then
      begin
        Pseudo := '';
        if Length(AArgs) > 1 then
          StrArg(AArgs, 1, Pseudo);
        AResult := WrapStyle(Doc.GetComputedStyle(TGpElement(El), Pseudo));
      end;
    end;
  end;
end;

{ ---- Text / Event factories ---- }

function TGpJsDomBindingState.TextGetterFor(const AProp: string): TGpJsNativeFunc;
var
  N: string;
begin
  N := AProp;
  Result := function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
    out AResult: TGpJsValue): Boolean
  var
    Node: TGpNode;
  begin
    AResult := TGpJsValue.MakeUndefined;
    Result := True;
    if N = 'wholeText' then
    begin
      Result := NodeOf(AThis, Node) and (Node is TGpText);
      if Result then
        AResult := TGpJsValue.MakeString(TGpText(Node).WholeText);
    end
    else if N = 'length' then
    begin
      Result := NodeOf(AThis, Node) and (Node is TGpCharacterData);
      if Result then
        AResult := TGpJsValue.MakeNumber(TGpCharacterData(Node).Length);
    end;
  end;
end;

function TGpJsDomBindingState.EventGetterFor(const AProp: string): TGpJsNativeFunc;
var
  N: string;
begin
  N := AProp;
  Result := function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
    out AResult: TGpJsValue): Boolean
  var
    H: TEventHolder;
    E: TGpEvent;
    Path: TArray<TObject>;
    Items: TArray<TGpJsValue>;
    I: Integer;
  begin
    AResult := TGpJsValue.MakeUndefined;
    Result := True;
    if not EventHolderOf(AThis, H) then
      Exit(False);
    E := H.Event;
    if N = 'type' then
      AResult := TGpJsValue.MakeString(E.&Type)
    else if N = 'target' then
      AResult := WrapTargetObj(E.Target)
    else if N = 'currentTarget' then
      AResult := WrapTargetObj(E.CurrentTarget)
    else if N = 'eventPhase' then
      AResult := TGpJsValue.MakeNumber(Ord(E.EventPhase))
    else if N = 'bubbles' then
      AResult := TGpJsValue.MakeBoolean(E.Bubbles)
    else if N = 'cancelable' then
      AResult := TGpJsValue.MakeBoolean(E.Cancelable)
    else if N = 'composed' then
      AResult := TGpJsValue.MakeBoolean(E.Composed)
    else if N = 'defaultPrevented' then
      AResult := TGpJsValue.MakeBoolean(E.DefaultPrevented)
    else if N = 'isTrusted' then
      AResult := TGpJsValue.MakeBoolean(E.IsTrusted)
    else if N = 'timeStamp' then
      AResult := TGpJsValue.MakeNumber(E.TimeStamp)
    else if N = 'returnValue' then
      AResult := TGpJsValue.MakeBoolean(E.ReturnValue)
    else if N = 'cancelBubble' then
      AResult := TGpJsValue.MakeBoolean(E.CancelBubble)
    else if N = 'detail' then
    begin
      if H.HasDetail then
        AResult := H.Detail
      else
        AResult := TGpJsValue.MakeNull;
    end
    else if N = 'composedPath' then
    begin
      Path := E.ComposedPath;
      SetLength(Items, Length(Path));
      for I := 0 to High(Path) do
        Items[I] := WrapTargetObj(Path[I]);
      AResult := ArrayOf(Items);
    end
    else if E is TGpWheelEvent then
    begin
      var Wheel := TGpWheelEvent(E);
      if N = 'deltaX' then
        AResult := TGpJsValue.MakeNumber(Wheel.DeltaX)
      else if N = 'deltaY' then
        AResult := TGpJsValue.MakeNumber(Wheel.DeltaY)
      else if N = 'deltaZ' then
        AResult := TGpJsValue.MakeNumber(Wheel.DeltaZ)
      else if N = 'deltaMode' then
        AResult := TGpJsValue.MakeNumber(Wheel.DeltaMode)
      else if N = 'clientX' then
        AResult := TGpJsValue.MakeNumber(Wheel.ClientX)
      else if N = 'clientY' then
        AResult := TGpJsValue.MakeNumber(Wheel.ClientY)
      else if N = 'shiftKey' then
        AResult := TGpJsValue.MakeBoolean(Wheel.ShiftKey)
      else if N = 'ctrlKey' then
        AResult := TGpJsValue.MakeBoolean(Wheel.CtrlKey)
      else if N = 'altKey' then
        AResult := TGpJsValue.MakeBoolean(Wheel.AltKey);
    end;
  end;
end;

{ ---- EventTarget methods ---- }

procedure TGpJsDomBindingState.BuildEventTargetMethods(
  const AProto: IGpJsObject);
begin
  DefMethod(AProto, 'addEventListener',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      Target: TGpEventTarget;
      ThisVal: TGpJsValue;
      ListenerType, S: string;
      Callback: TGpJsValue;
      Capture, Once, Passive: Boolean;
      Listener: TGpEventListener;
      Rec: TListenerRec;
      I: Integer;
      CbVal: TGpJsValue;
      Tg: TGpEventTarget;
      St: TGpJsDomBindingState;
    begin
      Rec := Default(TListenerRec);
      AResult := TGpJsValue.MakeUndefined;
      St := Self;
      Result := ResolveTarget(AThis, Target, ThisVal);
      if not Result then
        Exit;
      Result := StrArg(AArgs, 0, ListenerType);
      if not Result then
        Exit;
      Callback := ArgAt(AArgs, 1);
      if Callback.IsNullish then
        Exit(True);
      var F: TGpJsFunction;
      if not TryAsFunc(Callback, F) then
        Exit(ThrowNamed('TypeError', 'Event listener is not callable'));
      Capture := False;
      Once := False;
      Passive := False;
      if Length(AArgs) > 2 then
      begin
        if ArgAt(AArgs, 2).IsObject then
        begin
          Capture := ObjBoolProp(ArgAt(AArgs, 2), 'capture', False);
          Once := ObjBoolProp(ArgAt(AArgs, 2), 'once', False);
          Passive := ObjBoolProp(ArgAt(AArgs, 2), 'passive', False);
        end
        else
          Capture := ArgAt(AArgs, 2).ToBoolean;
      end;
      for I := 0 to High(FListeners) do
        if (FListeners[I].Target = Target) and
          (FListeners[I].ListenerType = ListenerType) and
          (FListeners[I].Capture = Capture) and
          SameJsObject(FListeners[I].Callback, Callback) then
          Exit(True);
      CbVal := Callback;
      Tg := Target;
      Listener := procedure(const AEvent: TGpEvent)
      var
        EvVal, Res: TGpJsValue;
        ThisObj: TGpJsValue;
        Discard: TGpJsValue;
      begin
        if St.FDisposed or (AEvent = nil) then
          Exit;
        EvVal := St.WrapEventInternal(AEvent, False,
          TGpJsValue.MakeUndefined, False);
        ThisObj := St.WrapTargetObj(AEvent.CurrentTarget);
        if ThisObj.IsNull then
          ThisObj := St.WrapTargetObj(Tg);
        if not TGpJsEvaluator.CallValue(CbVal, ThisObj,
          TArray<TGpJsValue>.Create(EvVal), Res) then
          GpJsTakePendingThrow(Discard);
      end;
      Target.AddEventListener(ListenerType, Listener, Capture, Once,
        Passive, nil);
      Rec.Target := Target;
      Rec.ListenerType := ListenerType;
      Rec.Callback := Callback;
      Rec.Capture := Capture;
      Rec.Listener := Listener;
      SetLength(FListeners, Length(FListeners) + 1);
      FListeners[High(FListeners)] := Rec;
      GpJsGCBarrierValue(Self, Callback);
      Result := True;
      S := '';
    end, 2);

  DefMethod(AProto, 'removeEventListener',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      Target: TGpEventTarget;
      ThisVal: TGpJsValue;
      ListenerType: string;
      Callback: TGpJsValue;
      Capture: Boolean;
      I, J: Integer;
    begin
      AResult := TGpJsValue.MakeUndefined;
      Result := ResolveTarget(AThis, Target, ThisVal) and
        StrArg(AArgs, 0, ListenerType);
      if not Result then
        Exit;
      Callback := ArgAt(AArgs, 1);
      Capture := False;
      if Length(AArgs) > 2 then
      begin
        if ArgAt(AArgs, 2).IsObject then
          Capture := ObjBoolProp(ArgAt(AArgs, 2), 'capture', False)
        else
          Capture := ArgAt(AArgs, 2).ToBoolean;
      end;
      for I := 0 to High(FListeners) do
        if (FListeners[I].Target = Target) and
          (FListeners[I].ListenerType = ListenerType) and
          (FListeners[I].Capture = Capture) and
          SameJsObject(FListeners[I].Callback, Callback) then
        begin
          Target.RemoveEventListener(ListenerType,
            FListeners[I].Listener, Capture);
          for J := I to High(FListeners) - 1 do
            FListeners[J] := FListeners[J + 1];
          SetLength(FListeners, Length(FListeners) - 1);
          Exit(True);
        end;
      Result := True;
    end, 2);

  DefMethod(AProto, 'dispatchEvent',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      Target: TGpEventTarget;
      ThisVal: TGpJsValue;
      H: TEventHolder;
    begin
      AResult := TGpJsValue.MakeUndefined;
      Result := ResolveTarget(AThis, Target, ThisVal);
      if not Result then
        Exit;
      if not (DataOf(ArgAt(AArgs, 0)) is TEventHolder) then
        Exit(ThrowNamed('TypeError', 'dispatchEvent argument is not an Event'));
      H := TEventHolder(DataOf(ArgAt(AArgs, 0)));
      if H.Event = nil then
        Exit(ThrowNamed('TypeError', 'dispatchEvent argument is not an Event'));
      AResult := TGpJsValue.MakeBoolean(Target.DispatchEvent(H.Event));
      Result := True;
    end, 1);
end;

{ ---- holder helpers promoted to state methods (anonymous
  methods cannot capture local procedures) ---- }

function TGpJsDomBindingState.ListHolder(const AThis: TGpJsValue;
  out H: TClassListHolder): Boolean;
begin
  H := nil;
  Result := False;
  if FDisposed then
    Exit;
  if DataOf(AThis) is TClassListHolder then
  begin
    H := TClassListHolder(DataOf(AThis));
    Result := H.List <> nil;
  end;
  if not Result then
    ThrowNamed('TypeError', 'Illegal invocation');
end;

function TGpJsDomBindingState.StyleHolder(const AThis: TGpJsValue;
  out H: TStyleHolder): Boolean;
begin
  H := nil;
  Result := False;
  if FDisposed then
    Exit;
  if DataOf(AThis) is TStyleHolder then
  begin
    H := TStyleHolder(DataOf(AThis));
    Result := H.Decl <> nil;
  end;
  if not Result then
    ThrowNamed('TypeError', 'Illegal invocation');
end;

function TGpJsDomBindingState.UrlHolderOf(const AThis: TGpJsValue;
  out H: TUrlHolder): Boolean;
begin
  H := nil;
  Result := False;
  if FDisposed then
    Exit;
  if DataOf(AThis) is TUrlHolder then
  begin
    H := TUrlHolder(DataOf(AThis));
    Result := True;
  end;
  if not Result then
    ThrowNamed('TypeError', 'Illegal invocation');
end;

function TGpJsDomBindingState.ParamsHolderOf(const AThis: TGpJsValue;
  out H: TParamsHolder): Boolean;
begin
  H := nil;
  Result := False;
  if FDisposed then
    Exit;
  if DataOf(AThis) is TParamsHolder then
  begin
    H := TParamsHolder(DataOf(AThis));
    Result := H.Params <> nil;
  end;
  if not Result then
    ThrowNamed('TypeError', 'Illegal invocation');
end;

procedure TGpJsDomBindingState.ParamsAfterMutate(const H: TParamsHolder);
begin
  if H.Owner <> nil then
    SyncUrlFromParams(H.Owner);
end;

function TGpJsDomBindingState.MakeParamsWrapper(
  const AUrlHolder: TUrlHolder): TGpJsValue;
var
  PH: TParamsHolder;
  O: IGpJsObject;
begin
  O := NewObj(FURLParamsProto);
  PH := TParamsHolder.Create;
  PH.Owner := AUrlHolder;
  if AUrlHolder <> nil then
  begin
    AUrlHolder.ParamsHolder := PH;
    if AUrlHolder.Url.HasQuery then
    begin
      PH.Params.Free;
      PH.Params := TGpUrlSearchParams.Create(AUrlHolder.Url.Query);
    end;
  end;
  O.SetInternalData(PH);
  Result := TGpJsValue.MakeObject(O);
end;

function TGpJsDomBindingState.EncoderHolderOf(const AThis: TGpJsValue): Boolean;
begin
  Result := False;
  if FDisposed then
    Exit;
  Result := DataOf(AThis) is TSingletonHolder;
  if not Result then
    ThrowNamed('TypeError', 'Illegal invocation');
end;

function TGpJsDomBindingState.DecoderHolderOf(const AThis: TGpJsValue;
  out H: TDecoderHolder): Boolean;
begin
  H := nil;
  Result := False;
  if FDisposed then
    Exit;
  if DataOf(AThis) is TDecoderHolder then
  begin
    H := TDecoderHolder(DataOf(AThis));
    Result := H.Decoder <> nil;
  end;
  if not Result then
    ThrowNamed('TypeError', 'Illegal invocation');
end;

function TGpJsDomBindingState.HeadersHolderOf(const AThis: TGpJsValue;
  out H: THeadersHolder): Boolean;
begin
  H := nil;
  Result := False;
  if FDisposed then
    Exit;
  if DataOf(AThis) is THeadersHolder then
  begin
    H := THeadersHolder(DataOf(AThis));
    Result := True;
  end;
  if not Result then
    ThrowNamed('TypeError', 'Illegal invocation');
end;

function TGpJsDomBindingState.FormHolderOf(const AThis: TGpJsValue;
  out H: TFormDataHolder): Boolean;
begin
  H := nil;
  Result := False;
  if FDisposed then
    Exit;
  if DataOf(AThis) is TFormDataHolder then
  begin
    H := TFormDataHolder(DataOf(AThis));
    Result := True;
  end;
  if not Result then
    ThrowNamed('TypeError', 'Illegal invocation');
end;

procedure TGpJsDomBindingState.HeadersDeleteMatching(
  var AHeaders: TGpHeaders; const AName, AValue: string;
  const AExact: Boolean);
var
  Kept: TArray<TGpHeader>;
  I: Integer;
  Item: TGpHeader;
begin
  SetLength(Kept, 0);
  for I := 0 to AHeaders.Count - 1 do
  begin
    Item := AHeaders.Items(I);
    if SameText(Item.Name, AName) and
      ((not AExact) or (Item.Value = AValue)) then
      Continue;
    SetLength(Kept, Length(Kept) + 1);
    Kept[High(Kept)] := Item;
  end;
  AHeaders.Clear;
  for Item in Kept do
    AHeaders.Add(Item.Name, Item.Value);
end;

function TGpJsDomBindingState.FillHeaders(const AValue: TGpJsValue;
  out AHeaders: TGpHeaders): Boolean;
var
  Obj: IGpJsObject;
  H: THeadersHolder;
  I: Integer;
  PairObj: IGpJsObject;
  K, V: string;
  Pv: TGpJsValue;
  LenV: TGpJsValue;
  Item0, Item1: TGpJsValue;
begin
  AHeaders.Clear;
  Result := True;
  if AValue.IsUndefined or AValue.IsNull then
    Exit;
  if DataOf(AValue) is THeadersHolder then
  begin
    H := THeadersHolder(DataOf(AValue));
    AHeaders := H.Headers;
    Exit;
  end;
  if not TryAsObj(AValue, Obj) then
    Exit(False);
  if Obj.IsArrayBrand then
  begin
    if not Obj.TryGet('length', LenV) then
      LenV := TGpJsValue.MakeNumber(0);
    for I := 0 to Trunc(LenV.ToNumber) - 1 do
    begin
      if not Obj.TryGet(IntToStr(I), Pv) or not TryAsObj(Pv, PairObj) then
        Continue;
      if PairObj.TryGet('0', Item0) and PairObj.TryGet('1', Item1) and
        JsToString(Item0, K) and JsToString(Item1, V) then
        AHeaders.Add(K, V);
    end;
    Exit;
  end;
  for K in Obj.EnumerablePropertyNames do
  begin
    if Obj.TryGet(K, Pv) and JsToString(Pv, V) then
      AHeaders.Add(K, V);
  end;
end;

function TGpJsDomBindingState.MakeHeadersWrapper(
  const AHeaders: TGpHeaders): TGpJsValue;
var
  Obj: IGpJsObject;
  H: THeadersHolder;
begin
  Obj := NewObj(FHeadersProto);
  H := THeadersHolder.Create;
  H.Headers := AHeaders;
  Obj.SetInternalData(H);
  Result := TGpJsValue.MakeObject(Obj);
end;

function TGpJsDomBindingState.ResponseHolderOf(const AThis: TGpJsValue;
  out H: TResponseHolder): Boolean;
begin
  H := nil;
  Result := False;
  if FDisposed then
    Exit;
  if DataOf(AThis) is TResponseHolder then
  begin
    H := TResponseHolder(DataOf(AThis));
    Result := True;
  end;
  if not Result then
    ThrowNamed('TypeError', 'Illegal invocation');
end;

function TGpJsDomBindingState.ClaimBody(H: TResponseHolder;
  const APromise: TGpJsPromise): Boolean;
var
  ErrVal: TGpJsValue;
begin
  Result := True;
  if H.BodyUsed then
  begin
    if MakeNamedError('TypeError', 'Body has already been consumed',
      ErrVal) then
      APromise.RejectValue(ErrVal)
    else
      APromise.RejectValue(TGpJsValue.MakeString('Body used already'));
    Result := False;
  end
  else
    H.BodyUsed := True;
end;

function TGpJsDomBindingState.DefaultFetchSend(
  const AReq: TGpJsFetchRequest; out AResp: TGpJsFetchResponse): Boolean;
var
  U: TGpUrl;
  Req: TGpRequest;
  SinkI: IGpHttpSink;
  Client: TGpHttpClient;
  Res: TGpResult<TGpResponse, TGpNetError>;
  M: string;
begin
  AResp.Status := 0;
  AResp.StatusText := '';
  AResp.Url := '';
  AResp.Body := nil;
  Result := False;
  if not ParseAbsoluteUrl(AReq.Url, U) then
    Exit;
  Req := Default(TGpRequest);
  M := AnsiUpperCase(AReq.Method);
  if M = 'HEAD' then
    Req.Method := hmHead
  else if M = 'POST' then
    Req.Method := hmPost
  else if M = 'PUT' then
    Req.Method := hmPut
  else if M = 'DELETE' then
    Req.Method := hmDelete
  else if M = 'OPTIONS' then
    Req.Method := hmOptions
  else if M = 'PATCH' then
    Req.Method := hmPatch
  else
    Req.Method := hmGet;
  Req.Url := U;
  Req.Headers := AReq.Headers;
  Req.Body := AReq.Body;
  SinkI := TGpHttpSinkHttpClient.Create;
  Client := TGpHttpClient.Create(SinkI);
  try
    Res := Client.Send(Req);
  finally
    Client.Free;
  end;
  if not Res.IsOk then
    Exit;
  AResp.Status := Res.Value.StatusCode;
  AResp.StatusText := Res.Value.StatusText;
  AResp.Url := Res.Value.Url.Serialize;
  AResp.Headers := Res.Value.Headers;
  AResp.Body := Res.Value.Body;
  Result := True;
end;

function TGpJsDomBindingState.ObserverHolderOf(const AThis: TGpJsValue;
  out H: TObserverHolder): Boolean;
begin
  H := nil;
  Result := False;
  if FDisposed then
    Exit;
  if DataOf(AThis) is TObserverHolder then
  begin
    H := TObserverHolder(DataOf(AThis));
    Result := H.Observer <> nil;
  end;
  if not Result then
    ThrowNamed('TypeError', 'Illegal invocation');
end;

function TGpJsDomBindingState.MutationOptionsInit(
  const AValue: TGpJsValue): TGpMutationObserverInit;
var
  Obj: IGpJsObject;
  Pv: TGpJsValue;
  LenV: TGpJsValue;
  I: Integer;
begin
  Result := TGpMutationObserverInit.Default;
  if not TryAsObj(AValue, Obj) then
    Exit;
  if Obj.TryGet('childList', Pv) then
    Result.ChildList := Pv.ToBoolean;
  if Obj.TryGet('attributes', Pv) then
    Result.Attributes := Pv.ToBoolean;
  if Obj.TryGet('characterData', Pv) then
    Result.CharacterData := Pv.ToBoolean;
  if Obj.TryGet('subtree', Pv) then
    Result.Subtree := Pv.ToBoolean;
  if Obj.TryGet('attributeOldValue', Pv) then
    Result.AttributeOldValue := Pv.ToBoolean;
  if Obj.TryGet('characterDataOldValue', Pv) then
    Result.CharacterDataOldValue := Pv.ToBoolean;
  if Obj.TryGet('attributeFilter', Pv) and Pv.IsObject then
  begin
    var ArrObj: IGpJsObject;
    if TryAsObj(Pv, ArrObj) and ArrObj.TryGet('length', LenV) then
    begin
      SetLength(Result.AttributeFilter, 0);
      for I := 0 to Trunc(LenV.ToNumber) - 1 do
      begin
        var Item: TGpJsValue;
        var S: string;
        if ArrObj.TryGet(IntToStr(I), Item) and JsToString(Item, S) then
        begin
          SetLength(Result.AttributeFilter, Length(Result.AttributeFilter) + 1);
          Result.AttributeFilter[High(Result.AttributeFilter)] := S;
        end;
      end;
    end;
  end;
end;

{ ---- classList / style ---- }

procedure TGpJsDomBindingState.BuildClassListMethods;
var
  PropName: string;

  function MakeMethod(const AName: string): TGpJsNativeFunc;
  var
    N: string;
  begin
    N := AName;
    Result := function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      H: TClassListHolder;
      I: Integer;
      S: string;
      Toks: TArray<string>;
    begin
      AResult := TGpJsValue.MakeUndefined;
      Result := ListHolder(AThis, H);
      if not Result then
        Exit;
      if N = 'length' then
        AResult := TGpJsValue.MakeNumber(H.List.Length)
      else if N = 'item' then
      begin
        I := Trunc(ArgAt(AArgs, 0).ToNumber);
        if (I >= 0) and (I < H.List.Length) then
          AResult := TGpJsValue.MakeString(H.List[I])
        else
          AResult := TGpJsValue.MakeNull;
      end
      else if N = 'contains' then
      begin
        Result := StrArg(AArgs, 0, S);
        if Result then
          AResult := TGpJsValue.MakeBoolean(H.List.Contains(S));
      end
      else if N = 'add' then
      begin
        SetLength(Toks, Length(AArgs));
        for I := 0 to High(AArgs) do
          if not StrArg(AArgs, I, Toks[I]) then
            Exit(False);
        H.List.Add(Toks);
      end
      else if N = 'remove' then
      begin
        SetLength(Toks, Length(AArgs));
        for I := 0 to High(AArgs) do
          if not StrArg(AArgs, I, Toks[I]) then
            Exit(False);
        H.List.Remove(Toks);
      end
      else if N = 'toggle' then
      begin
        Result := StrArg(AArgs, 0, S);
        if Result then
        begin
          if (Length(AArgs) > 1) and not ArgAt(AArgs, 1).IsUndefined then
            AResult := TGpJsValue.MakeBoolean(
              H.List.Toggle(S, ArgAt(AArgs, 1).ToBoolean))
          else
            AResult := TGpJsValue.MakeBoolean(H.List.Toggle(S));
        end;
      end
      else if N = 'replace' then
      begin
        var OldT, NewT: string;
        Result := StrArg(AArgs, 0, OldT) and StrArg(AArgs, 1, NewT);
        if Result then
          AResult := TGpJsValue.MakeBoolean(H.List.Replace(OldT, NewT));
      end
      else if N = 'supports' then
      begin
        Result := StrArg(AArgs, 0, S);
        if Result then
          AResult := TGpJsValue.MakeBoolean(H.List.Supports(S));
      end
      else if N = 'toString' then
        AResult := TGpJsValue.MakeString(H.List.Value);
    end;
  end;

begin
  DefGetter(FClassListProto, 'length', MakeMethod('length'));
  DefMethod(FClassListProto, 'item', MakeMethod('item'), 1);
  DefMethod(FClassListProto, 'contains', MakeMethod('contains'), 1);
  DefMethod(FClassListProto, 'add', MakeMethod('add'), 0);
  DefMethod(FClassListProto, 'remove', MakeMethod('remove'), 0);
  DefMethod(FClassListProto, 'toggle', MakeMethod('toggle'), 1);
  DefMethod(FClassListProto, 'replace', MakeMethod('replace'), 2);
  DefMethod(FClassListProto, 'supports', MakeMethod('supports'), 1);
  DefMethod(FClassListProto, 'toString', MakeMethod('toString'), 0);
  DefGetterSetter(FClassListProto, 'value',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      H: TClassListHolder;
    begin
      AResult := TGpJsValue.MakeUndefined;
      Result := ListHolder(AThis, H);
      if Result then
        AResult := TGpJsValue.MakeString(H.List.Value);
    end,
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      H: TClassListHolder;
      S: string;
    begin
      AResult := TGpJsValue.MakeUndefined;
      Result := ListHolder(AThis, H) and StrArg(AArgs, 0, S);
      if Result then
        H.List.Value := S;
    end);
  PropName := '';
end;

procedure TGpJsDomBindingState.BuildStyleMethods;

  function MakeMethod(const AName: string): TGpJsNativeFunc;
  var
    N: string;
  begin
    N := AName;
    Result := function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      H: TStyleHolder;
      S, Val, Prio: string;
      I: Integer;
    begin
      AResult := TGpJsValue.MakeUndefined;
      Result := StyleHolder(AThis, H);
      if not Result then
        Exit;
      Val := '';
      Prio := '';
      if N = 'getPropertyValue' then
      begin
        Result := StrArg(AArgs, 0, S);
        if Result then
          AResult := TGpJsValue.MakeString(H.Decl.GetPropertyValue(S));
      end
      else if N = 'setProperty' then
      begin
        Result := StrArg(AArgs, 0, S) and StrArg(AArgs, 1, Val);
        if Result and (Length(AArgs) > 2) then
          Result := StrArg(AArgs, 2, Prio);
        if Result then
          H.Decl.SetProperty(S, Val, Prio);
      end
      else if N = 'removeProperty' then
      begin
        Result := StrArg(AArgs, 0, S);
        if Result then
          AResult := TGpJsValue.MakeString(H.Decl.RemoveProperty(S));
      end
      else if N = 'getPropertyPriority' then
      begin
        Result := StrArg(AArgs, 0, S);
        if Result then
          AResult := TGpJsValue.MakeString(H.Decl.GetPropertyPriority(S));
      end
      else if N = 'item' then
      begin
        I := Trunc(ArgAt(AArgs, 0).ToNumber);
        S := H.Decl.Item(I);
        if S = '' then
          AResult := TGpJsValue.MakeNull
        else
          AResult := TGpJsValue.MakeString(S);
      end;
    end;
  end;

  function MakeNamed(const AJsName, ACssName: string;
    const AWrite: Boolean): TGpJsNativeFunc;
  var
    Css: string;
    IsWrite: Boolean;
  begin
    Css := ACssName;
    IsWrite := AWrite;
    Result := function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      H: TStyleHolder;
      S: string;
    begin
      AResult := TGpJsValue.MakeUndefined;
      Result := StyleHolder(AThis, H);
      if not Result then
        Exit;
      if IsWrite then
      begin
        Result := StrArg(AArgs, 0, S);
        if Result then
          H.Decl.SetProperty(Css, S);
      end
      else
        AResult := TGpJsValue.MakeString(H.Decl.GetPropertyValue(Css));
    end;
  end;

const
  StylePairs: array[0..21] of TArray<string> = (
    ['display', 'display'], ['visibility', 'visibility'],
    ['opacity', 'opacity'], ['color', 'color'],
    ['backgroundColor', 'background-color'], ['width', 'width'],
    ['height', 'height'], ['position', 'position'], ['top', 'top'],
    ['left', 'left'], ['right', 'right'], ['bottom', 'bottom'],
    ['fontSize', 'font-size'], ['fontWeight', 'font-weight'],
    ['marginTop', 'margin-top'], ['marginBottom', 'margin-bottom'],
    ['marginLeft', 'margin-left'], ['marginRight', 'margin-right'],
    ['paddingTop', 'padding-top'], ['paddingBottom', 'padding-bottom'],
    ['paddingLeft', 'padding-left'], ['paddingRight', 'padding-right']);

var
  Pair: TArray<string>;
begin
  DefMethod(FStyleProto, 'getPropertyValue', MakeMethod('getPropertyValue'), 1);
  DefMethod(FStyleProto, 'setProperty', MakeMethod('setProperty'), 2);
  DefMethod(FStyleProto, 'removeProperty', MakeMethod('removeProperty'), 1);
  DefMethod(FStyleProto, 'getPropertyPriority',
    MakeMethod('getPropertyPriority'), 1);
  DefMethod(FStyleProto, 'item', MakeMethod('item'), 1);
  DefGetter(FStyleProto, 'length',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      H: TStyleHolder;
    begin
      AResult := TGpJsValue.MakeUndefined;
      Result := StyleHolder(AThis, H);
      if Result then
        AResult := TGpJsValue.MakeNumber(H.Decl.Length);
    end);
  DefGetterSetter(FStyleProto, 'cssText',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      H: TStyleHolder;
    begin
      AResult := TGpJsValue.MakeUndefined;
      Result := StyleHolder(AThis, H);
      if Result then
        AResult := TGpJsValue.MakeString(H.Decl.CssText);
    end,
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      H: TStyleHolder;
      S: string;
    begin
      AResult := TGpJsValue.MakeUndefined;
      Result := StyleHolder(AThis, H) and StrArg(AArgs, 0, S);
      if Result then
        H.Decl.CssText := S;
    end);
  for Pair in StylePairs do
    DefGetterSetter(FStyleProto, Pair[0],
      MakeNamed(Pair[0], Pair[1], False), MakeNamed(Pair[0], Pair[1], True));
end;

{ ---- prototypes ---- }

procedure TSvgAnimatedStringHolder.TraceGC(const ATracer: IGpJsGCTracer);
begin
  ATracer.VisitValue(Element);
end;

procedure TSvgAnimatedStringHolder.ClearGCRefs;
begin
  Element := TGpJsValue.MakeUndefined;
end;

function TGpJsDomBindingState.SvgAnimatedStringFor(const AAttribute: string): TGpJsNativeFunc;
begin
  Result := function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
    out AResult: TGpJsValue): Boolean
  begin
    AResult := TGpJsValue.MakeUndefined;
    var Data := DataOf(AThis);
    if not (Data is TNodeHolder) or not (TNodeHolder(Data).Node is TGpSvgElement) or FDisposed then
      Exit(ThrowNamed('TypeError', 'Illegal invocation'));
    var Node := TNodeHolder(Data);
    var Obj: IGpJsObject;
    if AAttribute = 'href' then
      Node.SvgHref.TryGet(Obj)
    else
      Node.SvgClassName.TryGet(Obj);
    if Obj = nil then
    begin
      Obj := NewObj(FSvgPrototypes['SVGAnimatedString']);
      var Holder := TSvgAnimatedStringHolder.Create;
      Holder.Element := AThis;
      Holder.Attribute := AAttribute;
      Obj.SetInternalData(Holder);
      if AAttribute = 'href' then
        Node.SvgHref.Reset(Obj)
      else
        Node.SvgClassName.Reset(Obj);
    end;
    AResult := TGpJsValue.MakeObject(Obj);
    Result := True;
  end;
end;

procedure TGpJsDomBindingState.BuildSvgPrototypes(const AObjectPrototype: IGpJsObject);
var
  BaseValue: TGpJsNativeFunc;
  Animated, Element, Graphics, Geometry, TextContent, TextPositioning, Gradient: IGpJsObject;
begin
  FSvgPrototypes := TDictionary<string, IGpJsObject>.Create;
  Animated := NewObj(AObjectPrototype);
  Element := NewObj(FElementProto);
  Graphics := NewObj(Element);
  Geometry := NewObj(Graphics);
  TextContent := NewObj(Graphics);
  TextPositioning := NewObj(TextContent);
  Gradient := NewObj(Element);
  FSvgPrototypes.Add('SVGAnimatedString', Animated);
  FSvgPrototypes.Add('SVGElement', Element);
  FSvgPrototypes.Add('SVGGraphicsElement', Graphics);
  FSvgPrototypes.Add('SVGGeometryElement', Geometry);
  FSvgPrototypes.Add('SVGTextContentElement', TextContent);
  FSvgPrototypes.Add('SVGTextPositioningElement', TextPositioning);
  FSvgPrototypes.Add('SVGGradientElement', Gradient);
  for var Name in ['A', 'G', 'SVG', 'Use', 'Image', 'ForeignObject', 'Symbol', 'Switch', 'Defs'] do
    FSvgPrototypes.Add('SVG' + Name + 'Element', NewObj(Graphics));
  for var Name in ['Rect', 'Circle', 'Ellipse', 'Line', 'Path', 'Polygon', 'Polyline'] do
    FSvgPrototypes.Add('SVG' + Name + 'Element', NewObj(Geometry));
  for var Name in ['ClipPath', 'Filter', 'Mask', 'Marker', 'Pattern', 'Stop', 'FEGaussianBlur', 'FEOffset',
    'FEFlood', 'FEColorMatrix', 'FEComponentTransfer', 'FEBlend', 'FEComposite', 'FEMerge', 'FEMergeNode',
    'FEMorphology', 'FEDropShadow', 'FETile', 'FEDisplacementMap', 'FEConvolveMatrix'] do
    FSvgPrototypes.Add('SVG' + Name + 'Element', NewObj(Element));
  for var Name in ['LinearGradient', 'RadialGradient'] do
    FSvgPrototypes.Add('SVG' + Name + 'Element', NewObj(Gradient));
  FSvgPrototypes.Add('SVGTextElement', NewObj(TextPositioning));
  FSvgPrototypes.Add('SVGTSpanElement', NewObj(TextPositioning));
  FSvgPrototypes.Add('SVGTextPathElement', NewObj(TextContent));
  DefGetter(Element, 'ownerSVGElement', ElementGetterFor('ownerSVGElement'));
  DefGetter(Element, 'viewportElement', ElementGetterFor('viewportElement'));
  DefGetter(Element, 'className', SvgAnimatedStringFor('class'));
  for var Name in ['SVGAElement', 'SVGUseElement', 'SVGImageElement', 'SVGTextPathElement',
    'SVGGradientElement', 'SVGPatternElement'] do
    DefGetter(FSvgPrototypes[Name], 'href', SvgAnimatedStringFor('href'));

  BaseValue := function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
    out AResult: TGpJsValue): Boolean
  begin
    AResult := TGpJsValue.MakeUndefined;
    var Data := DataOf(AThis);
    var El: TGpElement;
    if not (Data is TSvgAnimatedStringHolder) or
      not ElementOf(TSvgAnimatedStringHolder(Data).Element, El) then
      Exit(ThrowNamed('TypeError', 'Illegal invocation'));
    var Attr := TSvgAnimatedStringHolder(Data).Attribute;
    var Value: string;
    if not El.GetAttribute(Attr, Value) and (Attr = 'href') then
      Value := El.GetAttributeNS('http://www.w3.org/1999/xlink', 'href');
    AResult := TGpJsValue.MakeString(Value);
    Result := True;
  end;
  DefGetter(Animated, 'animVal', BaseValue);
  DefGetterSetter(Animated, 'baseVal', BaseValue,
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    begin
      AResult := TGpJsValue.MakeUndefined;
      var Data := DataOf(AThis);
      var El: TGpElement;
      if not (Data is TSvgAnimatedStringHolder) or
        not ElementOf(TSvgAnimatedStringHolder(Data).Element, El) then
        Exit(ThrowNamed('TypeError', 'Illegal invocation'));
      var Value: string;
      Result := StrArg(AArgs, 0, Value);
      if Result then
        El.SetAttribute(TSvgAnimatedStringHolder(Data).Attribute, Value);
    end);
end;

procedure TGpJsDomBindingState.BuildPrototypes;
var
  ObjProto: IGpJsObject;
  Name: string;
  CollLength: TGpJsNativeFunc;
  CollItem: TGpJsNativeFunc;
begin
  ObjProto := Builtins.ObjectPrototype;
  FNodeProto := NewObj(ObjProto);
  FElementProto := NewObj(FNodeProto);
  FHTMLElementProto := NewObj(FElementProto);
  FMathMLElementProto := NewObj(FElementProto);
  BuildSvgPrototypes(ObjProto);
  FDocumentProto := NewObj(FNodeProto);
  FTextProto := NewObj(FNodeProto);
  FFragProto := NewObj(FNodeProto);
  FShadowProto := NewObj(FFragProto);
  FAttrProto := NewObj(FNodeProto);
  FEventTargetProto := NewObj(ObjProto);
  FEventProto := NewObj(ObjProto);
  FCustomEventProto := NewObj(FEventProto);
  FWheelEventProto := NewObj(FEventProto);
  FClassListProto := NewObj(ObjProto);
  FStyleProto := NewObj(ObjProto);
  FNodeListProto := NewObj(ObjProto);
  FURLProto := NewObj(ObjProto);
  FURLParamsProto := NewObj(ObjProto);
  FHeadersProto := NewObj(ObjProto);
  FFormDataProto := NewObj(ObjProto);
  FResponseProto := NewObj(ObjProto);
  FEncoderProto := NewObj(ObjProto);
  FDecoderProto := NewObj(ObjProto);
  FMutationObsProto := NewObj(ObjProto);
  FMqlProto := NewObj(FEventTargetProto);
  FLocationProto := NewObj(ObjProto);
  FHistoryProto := NewObj(ObjProto);
  FNavigatorProto := NewObj(ObjProto);
  FCustomElProto := NewObj(ObjProto);

  for Name in ['childNodes', 'children', 'firstChild', 'lastChild',
    'parentNode', 'parentElement', 'nextSibling', 'previousSibling',
    'firstElementChild', 'lastElementChild', 'nextElementSibling',
    'previousElementSibling', 'nodeType', 'nodeName', 'ownerDocument',
    'baseURI', 'isConnected', 'childElementCount'] do
    DefGetter(FNodeProto, Name, NodeGetterFor(Name));
  for Name in ['nodeValue', 'textContent', 'innerHTML', 'outerHTML'] do
    DefGetterSetter(FNodeProto, Name, NodeGetterFor(Name), NodeSetterFor(Name));

  DefMethod(FNodeProto, 'appendChild',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      Node, Child: TGpNode;
    begin
      AResult := TGpJsValue.MakeUndefined;
      Result := NodeOf(AThis, Node) and UnwrapNode(ArgAt(AArgs, 0), Child);
      if Result then
      begin
        AResult := WrapNodeInternal(Node.AppendChild(Child));
        UntrackOwned(Child);
      end;
    end, 1);

  DefMethod(FNodeProto, 'removeChild',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      Node, Child: TGpNode;
    begin
      AResult := TGpJsValue.MakeUndefined;
      Result := NodeOf(AThis, Node) and UnwrapNode(ArgAt(AArgs, 0), Child);
      if Result then
      begin
        AResult := WrapNodeInternal(Node.RemoveChild(Child));
        TrackOwnedRoot(Child);
      end;
    end, 1);

  DefMethod(FNodeProto, 'insertBefore',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      Node, Child, Ref: TGpNode;
    begin
      AResult := TGpJsValue.MakeUndefined;
      Result := NodeOf(AThis, Node) and UnwrapNode(ArgAt(AArgs, 0), Child);
      if not Result then
        Exit;
      Ref := nil;
      if (Length(AArgs) > 1) and not ArgAt(AArgs, 1).IsNullish then
        if not UnwrapNode(ArgAt(AArgs, 1), Ref) then
          Exit(False);
      AResult := WrapNodeInternal(Node.InsertBefore(Child, Ref));
      UntrackOwned(Child);
    end, 2);

  DefMethod(FNodeProto, 'replaceChild',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      Node, NewNode, OldNode: TGpNode;
    begin
      AResult := TGpJsValue.MakeUndefined;
      Result := NodeOf(AThis, Node) and
        UnwrapNode(ArgAt(AArgs, 0), NewNode) and
        UnwrapNode(ArgAt(AArgs, 1), OldNode);
      if Result then
      begin
        AResult := WrapNodeInternal(Node.ReplaceChild(NewNode, OldNode));
        UntrackOwned(NewNode);
        TrackOwnedRoot(OldNode);
      end;
    end, 2);

  DefMethod(FNodeProto, 'cloneNode',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      Node: TGpNode;
    begin
      AResult := TGpJsValue.MakeUndefined;
      Result := NodeOf(AThis, Node);
      if Result then
      begin
        var ClonedNode: TGpNode :=
          Node.CloneNode(ArgAt(AArgs, 0).ToBoolean);
        TrackOwnedRoot(ClonedNode);
        AResult := WrapNodeInternal(ClonedNode);
      end;
    end, 0);

  DefMethod(FNodeProto, 'contains',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      Node, Other: TGpNode;
    begin
      AResult := TGpJsValue.MakeUndefined;
      Result := NodeOf(AThis, Node);
      if not Result then
        Exit;
      if UnwrapNode(ArgAt(AArgs, 0), Other) then
        AResult := TGpJsValue.MakeBoolean(Node.Contains(Other))
      else
        AResult := TGpJsValue.MakeBoolean(False);
    end, 1);

  DefMethod(FNodeProto, 'hasChildNodes',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      Node: TGpNode;
    begin
      AResult := TGpJsValue.MakeUndefined;
      Result := NodeOf(AThis, Node);
      if Result then
        AResult := TGpJsValue.MakeBoolean(Node.HasChildNodes);
    end, 0);

  DefMethod(FNodeProto, 'getRootNode',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      Node: TGpNode;
    begin
      AResult := TGpJsValue.MakeUndefined;
      Result := NodeOf(AThis, Node);
      if Result then
        AResult := WrapNode(Node.GetRootNode(
          ObjBoolProp(ArgAt(AArgs, 0), 'composed', False)));
    end, 0);

  DefMethod(FNodeProto, 'normalize',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      Node: TGpNode;
    begin
      AResult := TGpJsValue.MakeUndefined;
      Result := NodeOf(AThis, Node);
      if Result then
        Node.Normalize;
    end, 0);

  DefMethod(FNodeProto, 'remove',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      Node: TGpNode;
    begin
      AResult := TGpJsValue.MakeUndefined;
      Result := NodeOf(AThis, Node);
      if Result then
      begin
        Node.Remove;
        TrackOwnedRoot(Node);
      end;
    end, 0);

  // Text / CharacterData
  DefGetterSetter(FTextProto, 'data', NodeGetterFor('data'),
    NodeSetterFor('data'));
  DefGetter(FTextProto, 'length', TextGetterFor('length'));
  DefGetter(FTextProto, 'wholeText', TextGetterFor('wholeText'));
  DefMethod(FTextProto, 'appendData',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      Node: TGpNode;
      S: string;
    begin
      AResult := TGpJsValue.MakeUndefined;
      Result := NodeOf(AThis, Node) and (Node is TGpCharacterData) and
        StrArg(AArgs, 0, S);
      if Result then
        TGpCharacterData(Node).AppendData(S);
    end, 1);
  DefMethod(FTextProto, 'substringData',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      Node: TGpNode;
    begin
      AResult := TGpJsValue.MakeUndefined;
      Result := NodeOf(AThis, Node) and (Node is TGpCharacterData);
      if Result then
        AResult := TGpJsValue.MakeString(TGpCharacterData(Node).SubstringData(
          Trunc(ArgAt(AArgs, 0).ToNumber), Trunc(ArgAt(AArgs, 1).ToNumber)));
    end, 2);
  DefMethod(FTextProto, 'insertData',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      Node: TGpNode;
      S: string;
    begin
      AResult := TGpJsValue.MakeUndefined;
      Result := NodeOf(AThis, Node) and (Node is TGpCharacterData) and
        StrArg(AArgs, 1, S);
      if Result then
        TGpCharacterData(Node).InsertData(
          Trunc(ArgAt(AArgs, 0).ToNumber), S);
    end, 2);
  DefMethod(FTextProto, 'deleteData',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      Node: TGpNode;
    begin
      AResult := TGpJsValue.MakeUndefined;
      Result := NodeOf(AThis, Node) and (Node is TGpCharacterData);
      if Result then
        TGpCharacterData(Node).DeleteData(
          Trunc(ArgAt(AArgs, 0).ToNumber), Trunc(ArgAt(AArgs, 1).ToNumber));
    end, 2);
  DefMethod(FTextProto, 'replaceData',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      Node: TGpNode;
      S: string;
    begin
      AResult := TGpJsValue.MakeUndefined;
      Result := NodeOf(AThis, Node) and (Node is TGpCharacterData) and
        StrArg(AArgs, 2, S);
      if Result then
        TGpCharacterData(Node).ReplaceData(
          Trunc(ArgAt(AArgs, 0).ToNumber), Trunc(ArgAt(AArgs, 1).ToNumber), S);
    end, 3);

  // Element
  for Name in ['tagName', 'classList', 'style', 'attributes', 'shadowRoot',
    'clientWidth', 'clientHeight', 'scrollWidth', 'scrollHeight',
    'offsetWidth', 'offsetHeight'] do
    DefGetter(FElementProto, Name, ElementGetterFor(Name));
  for Name in ['id', 'className', 'innerText'] do
    DefGetterSetter(FElementProto, Name, ElementGetterFor(Name),
      ElementSetterFor(Name));
  for Name in ['getAttribute', 'setAttribute', 'removeAttribute',
    'hasAttribute', 'toggleAttribute', 'getAttributeNames',
    'querySelector', 'querySelectorAll', 'getElementsByTagName',
    'getElementsByClassName', 'matches', 'closest', 'append', 'prepend',
    'setAttributeNode', 'removeAttributeNode', 'click', 'focus', 'blur',
    'attachShadow', 'insertAdjacentHTML'] do
    DefMethod(FElementProto, Name, ElementMethodFor(Name), 0);

  // Document
  for Name in ['documentElement', 'head', 'URL', 'documentURI',
    'domain', 'readyState', 'characterSet', 'contentType',
    'compatMode', 'doctype', 'referrer', 'lastModified', 'images',
    'links', 'forms', 'scripts', 'anchors', 'defaultView', 'location',
    'activeElement', 'fonts'] do
    DefGetter(FDocumentProto, Name, DocumentGetterFor(Name));
  for Name in ['title', 'cookie', 'body'] do
    DefGetterSetter(FDocumentProto, Name, DocumentGetterFor(Name),
      DocumentSetterFor(Name));
  for Name in ['createElement', 'createElementNS', 'createTextNode',
    'createComment', 'createDocumentFragment', 'createAttribute',
    'getElementById', 'querySelector', 'querySelectorAll',
    'getElementsByTagName', 'getElementsByClassName', 'getElementsByName',
    'getComputedStyle'] do
    DefMethod(FDocumentProto, Name, DocumentMethodFor(Name), 0);

  // Attr
  DefGetter(FAttrProto, 'name',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      Node: TGpNode;
    begin
      AResult := TGpJsValue.MakeUndefined;
      Result := NodeOf(AThis, Node) and (Node is TGpAttr);
      if Result then
        AResult := TGpJsValue.MakeString(TGpAttr(Node).Name);
    end);
  DefGetterSetter(FAttrProto, 'value',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      Node: TGpNode;
    begin
      AResult := TGpJsValue.MakeUndefined;
      Result := NodeOf(AThis, Node) and (Node is TGpAttr);
      if Result then
        AResult := TGpJsValue.MakeString(TGpAttr(Node).Value);
    end,
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      Node: TGpNode;
      S: string;
    begin
      AResult := TGpJsValue.MakeUndefined;
      Result := NodeOf(AThis, Node) and (Node is TGpAttr) and
        StrArg(AArgs, 0, S);
      if Result then
        TGpAttr(Node).Value := S;
    end);
  DefGetter(FAttrProto, 'ownerElement',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      Node: TGpNode;
    begin
      AResult := TGpJsValue.MakeUndefined;
      Result := NodeOf(AThis, Node) and (Node is TGpAttr);
      if Result then
        AResult := WrapNode(TGpAttr(Node).OwnerElement);
    end);

  BuildEventTargetMethods(FNodeProto);
  BuildEventTargetMethods(FEventTargetProto);
  BuildEventTargetMethods(FMqlProto);

  // Event
  for Name in ['type', 'target', 'currentTarget', 'eventPhase', 'bubbles',
    'cancelable', 'composed', 'defaultPrevented', 'isTrusted', 'timeStamp',
    'cancelBubble'] do
    DefGetter(FEventProto, Name, EventGetterFor(Name));
  DefGetterSetter(FEventProto, 'returnValue', EventGetterFor('returnValue'),
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      H: TEventHolder;
    begin
      AResult := TGpJsValue.MakeUndefined;
      Result := EventHolderOf(AThis, H);
      if Result then
        H.Event.ReturnValue := ArgAt(AArgs, 0).ToBoolean;
    end);
  DefGetter(FCustomEventProto, 'detail', EventGetterFor('detail'));
  for Name in ['deltaX', 'deltaY', 'deltaZ', 'deltaMode', 'clientX', 'clientY', 'shiftKey', 'ctrlKey', 'altKey'] do
    DefGetter(FWheelEventProto, Name, EventGetterFor(Name));

  DefMethod(FEventProto, 'preventDefault',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      H: TEventHolder;
    begin
      AResult := TGpJsValue.MakeUndefined;
      Result := EventHolderOf(AThis, H);
      if Result then
        H.Event.PreventDefault;
    end, 0);
  DefMethod(FEventProto, 'stopPropagation',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      H: TEventHolder;
    begin
      AResult := TGpJsValue.MakeUndefined;
      Result := EventHolderOf(AThis, H);
      if Result then
        H.Event.StopPropagation;
    end, 0);
  DefMethod(FEventProto, 'stopImmediatePropagation',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      H: TEventHolder;
    begin
      AResult := TGpJsValue.MakeUndefined;
      Result := EventHolderOf(AThis, H);
      if Result then
        H.Event.StopImmediatePropagation;
    end, 0);
  DefMethod(FEventProto, 'composedPath', EventGetterFor('composedPath'), 0);

  BuildClassListMethods;
  BuildStyleMethods;

  // NodeList / HTMLCollection
  CollLength := function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
    out AResult: TGpJsValue): Boolean
  var
    H: TCollHolder;
  begin
    AResult := TGpJsValue.MakeUndefined;
    Result := True;
    if FDisposed then
      Exit;
    if DataOf(AThis) is TCollHolder then
    begin
      H := TCollHolder(DataOf(AThis));
      if H.Kind = 0 then
        AResult := TGpJsValue.MakeNumber(H.ChildNodes.Length)
      else if H.Kind = 1 then
        AResult := TGpJsValue.MakeNumber(Length(H.Nodes))
      else
        AResult := TGpJsValue.MakeNumber(H.Coll.Length);
    end
    else
      Result := ThrowNamed('TypeError', 'Illegal invocation');
  end;
  CollItem := function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
    out AResult: TGpJsValue): Boolean
  var
    H: TCollHolder;
    I: Integer;
    Node: TGpNode;
  begin
    AResult := TGpJsValue.MakeNull;
    Result := True;
    if FDisposed then
      Exit;
    if not (DataOf(AThis) is TCollHolder) then
      Exit(ThrowNamed('TypeError', 'Illegal invocation'));
    H := TCollHolder(DataOf(AThis));
    I := Trunc(ArgAt(AArgs, 0).ToNumber);
    Node := nil;
    if H.Kind = 0 then
    begin
      if (I >= 0) and (I < H.ChildNodes.Length) then
        Node := H.ChildNodes[I];
    end
    else if H.Kind = 1 then
    begin
      if (I >= 0) and (I < Length(H.Nodes)) then
        Node := H.Nodes[I];
    end
    else if (I >= 0) and (I < H.Coll.Length) then
      Node := H.Coll[I];
    AResult := WrapNode(Node);
  end;
  DefGetter(FNodeListProto, 'length', CollLength);
  DefMethod(FNodeListProto, 'item', CollItem, 1);
end;

{ ---- Location ---- }

function TGpJsDomBindingState.ConsoleMethodFor(const ALevel: string): TGpJsNativeFunc;
var
  L: string;
begin
  L := ALevel;
  Result := function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
    out AResult: TGpJsValue): Boolean
  var
    Msg: string;
    I: Integer;
  begin
    AResult := TGpJsValue.MakeUndefined;
    Result := True;
    if FDisposed then
      Exit;
    Msg := '';
    for I := 0 to High(AArgs) do
    begin
      if I > 0 then
        Msg := Msg + ' ';
      Msg := Msg + AArgs[I].ToJsString;
    end;
    if Assigned(FConsoleProc) then
      FConsoleProc(L, Msg);
  end;
end;

function TGpJsDomBindingState.LocationGetterFor(const AProp: string): TGpJsNativeFunc;
var
  N: string;
begin
  N := AProp;
  Result := function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
    out AResult: TGpJsValue): Boolean
  var
    U: TGpUrl;
  begin
    AResult := TGpJsValue.MakeUndefined;
    Result := True;
    if FDisposed then
      Exit;
    if not (DataOf(AThis) is TSingletonHolder) then
      Exit(ThrowNamed('TypeError', 'Illegal invocation'));
    if N = 'href' then
      AResult := TGpJsValue.MakeString(FLocationHref)
    else if not CurrentLocationUrl(U) then
      AResult := TGpJsValue.MakeString('')
    else if N = 'origin' then
      AResult := TGpJsValue.MakeString(U.OriginString)
    else if N = 'protocol' then
      AResult := TGpJsValue.MakeString(U.Scheme + ':')
    else if N = 'host' then
      AResult := TGpJsValue.MakeString(U.Authority)
    else if N = 'hostname' then
      AResult := TGpJsValue.MakeString(U.HostName)
    else if N = 'port' then
    begin
      if U.HasPort then
        AResult := TGpJsValue.MakeString(IntToStr(U.Port))
      else
        AResult := TGpJsValue.MakeString('');
    end
    else if N = 'pathname' then
    begin
      if U.CannotBeABase then
        AResult := TGpJsValue.MakeString(U.Opaque)
      else
        AResult := TGpJsValue.MakeString(U.Path);
    end
    else if N = 'search' then
    begin
      if U.HasQuery then
        AResult := TGpJsValue.MakeString('?' + U.Query)
      else
        AResult := TGpJsValue.MakeString('');
    end
    else if N = 'hash' then
    begin
      if U.HasFragment then
        AResult := TGpJsValue.MakeString('#' + U.Fragment)
      else
        AResult := TGpJsValue.MakeString('');
    end;
  end;
end;

function TGpJsDomBindingState.LocationSetterFor(const AProp: string): TGpJsNativeFunc;
var
  N: string;
begin
  N := AProp;
  Result := function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
    out AResult: TGpJsValue): Boolean
  var
    S: string;
    Href: string;
    U: TGpUrl;
    Parts: TGpUrlParts;
  begin
    AResult := TGpJsValue.MakeUndefined;
    Result := True;
    if FDisposed then
      Exit;
    if not (DataOf(AThis) is TSingletonHolder) then
      Exit(ThrowNamed('TypeError', 'Illegal invocation'));
    if not StrArg(AArgs, 0, S) then
      Exit(False);
    if N = 'href' then
    begin
      if ResolveHref(S, Href) then
      begin
        // Step 49: with a browsing context the navigation goes through its
        // hook (the context then owns the new document; these bindings are
        // stale afterwards and the embedder reinstalls them). Without one,
        // keep the staged local behavior + PendingNavigationUrl sink.
        if (FDocument <> nil) and
           GpRequestDocumentNavigation(FDocument, Href, '', FLocationHref) then
        begin
          FLocationHref := Href;
        end
        else
        begin
          FLocationHref := Href;
          if FDocument <> nil then
          begin
            FDocument.URL := Href;
            FDocument.PendingNavigationUrl := Href;
          end;
        end;
      end
      else
        Exit(ThrowNamed('TypeError', 'Invalid URL'));
      Exit;
    end;
    if not CurrentLocationUrl(U) then
      Exit;
    Parts := U.Parts;
    if N = 'protocol' then
    begin
      if S.EndsWith(':') then
        S := Copy(S, 1, Length(S) - 1);
      Parts.Scheme := S;
    end
    else if N = 'host' then
    begin
      Parts.HasAuthority := True;
      var P := Pos(':', S);
      if (P > 0) and (S[1] <> '[') then
      begin
        Parts.Host := Copy(S, 1, P - 1);
        Parts.HasPort := True;
        Parts.Port := StrToIntDef(Copy(S, P + 1, MaxInt), -1);
      end
      else
      begin
        Parts.Host := S;
        Parts.HasPort := False;
      end;
    end
    else if N = 'hostname' then
    begin
      Parts.HasAuthority := True;
      var P := Pos(':', S);
      if (P > 0) and (S[1] <> '[') then
        S := Copy(S, 1, P - 1);
      Parts.Host := S;
    end
    else if N = 'port' then
    begin
      if S = '' then
      begin
        Parts.HasPort := False;
        Parts.Port := -1;
      end
      else
      begin
        var PN := StrToIntDef(S, -999);
        if PN < 0 then
          Exit(True);
        Parts.HasPort := True;
        Parts.Port := PN;
      end;
    end
    else if N = 'pathname' then
    begin
      if Parts.CannotBeABase then
        Exit(True);
      Parts.Path := S;
    end
    else if N = 'search' then
    begin
      if S.StartsWith('?') then
        S := Copy(S, 2, MaxInt);
      if S = '' then
      begin
        Parts.HasQuery := False;
        Parts.Query := '';
      end
      else
      begin
        Parts.HasQuery := True;
        Parts.Query := S;
      end;
    end
    else if N = 'hash' then
    begin
      if S.StartsWith('#') then
        S := Copy(S, 2, MaxInt);
      if S = '' then
      begin
        Parts.HasFragment := False;
        Parts.Fragment := '';
      end
      else
      begin
        Parts.HasFragment := True;
        Parts.Fragment := S;
      end;
    end;
    if ParseAbsoluteUrl(UrlFromParts(Parts), U) then
    begin
      FLocationHref := U.Serialize;
      if FDocument <> nil then
        FDocument.URL := FLocationHref;
    end;
    Result := True;
  end;
end;

{ ---- singletons ---- }

procedure TGpJsDomBindingState.BuildSingletons;
var
  Holder: TSingletonHolder;
  Name: string;
  PrevHeap: TGpJsGCHeap;

  function Singleton(const AKind: Integer; const AProto: IGpJsObject): IGpJsObject;
  begin
    Result := NewObj(AProto);
    Holder := TSingletonHolder.Create;
    Holder.Kind := AKind;
    Result.SetInternalData(Holder);
  end;

begin
  // Navigator
  FNavigatorObj := Singleton(1, FNavigatorProto);
  DefData(FNavigatorObj, 'userAgent',
    TGpJsValue.MakeString('Guppy/1.0 (Win64)'), True, True, True);
  DefData(FNavigatorObj, 'platform',
    TGpJsValue.MakeString('Win64'), True, True, True);
  DefData(FNavigatorObj, 'language',
    TGpJsValue.MakeString('en-US'), True, True, True);
  DefData(FNavigatorObj, 'languages',
    StrArrayOf(['en-US', 'en']), True, True, True);
  DefData(FNavigatorObj, 'onLine',
    TGpJsValue.MakeBoolean(True), True, True, True);
  DefData(FNavigatorObj, 'cookieEnabled',
    TGpJsValue.MakeBoolean(True), True, True, True);
  DefData(FNavigatorObj, 'hardwareConcurrency',
    TGpJsValue.MakeNumber(4), True, True, True);
  DefData(FNavigatorObj, 'maxTouchPoints',
    TGpJsValue.MakeNumber(0), True, True, True);
  DefMethod(FNavigatorObj, 'javaEnabled',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    begin
      AResult := TGpJsValue.MakeBoolean(False);
      Result := True;
    end, 0);

  // Location
  FLocationObj := Singleton(2, FLocationProto);
  for Name in ['href', 'origin', 'protocol', 'host', 'hostname', 'port',
    'pathname', 'search', 'hash'] do
    DefGetterSetter(FLocationObj, Name, LocationGetterFor(Name),
      LocationSetterFor(Name));
  DefMethod(FLocationObj, 'assign',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      Setter: TGpJsNativeFunc;
    begin
      AResult := TGpJsValue.MakeUndefined;
      Setter := LocationSetterFor('href');
      Result := Setter(AThis, AArgs, AResult);
    end, 1);
  DefMethod(FLocationObj, 'replace',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      Setter: TGpJsNativeFunc;
      UrlStr, Href: string;
    begin
      AResult := TGpJsValue.MakeUndefined;
      // Step 49: with a browsing context, replace navigates with the
      // replace kind instead of pushing a new entry.
      if (FDocument <> nil) and not FDisposed and
         GpHasDocumentNavigationHook(FDocument) then
      begin
        if not StrArg(AArgs, 0, UrlStr) then
          Exit(False);
        if not ResolveHref(UrlStr, Href) then
          Exit(ThrowNamed('TypeError', 'Invalid URL'));
        GpRequestDocumentNavigation(FDocument, Href, '', FLocationHref, gpNavKindReplace);
        FLocationHref := Href;
        Exit(True);
      end;
      Setter := LocationSetterFor('href');
      Result := Setter(AThis, AArgs, AResult);
      if Result and (FDocument <> nil) then
        FDocument.PendingNavigationUrl := FLocationHref;
    end, 1);
  DefMethod(FLocationObj, 'reload',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    begin
      AResult := TGpJsValue.MakeUndefined;
      Result := True;
      if (FDocument <> nil) and not FDisposed then
        GpRequestDocumentNavigation(FDocument, FLocationHref, '', FLocationHref, gpNavKindReload);
    end, 0);
  DefMethod(FLocationObj, 'toString',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    begin
      AResult := TGpJsValue.MakeString(FLocationHref);
      Result := True;
    end, 0);

  // History
  FHistoryObj := Singleton(3, FHistoryProto);
  DefGetter(FHistoryObj, 'length',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    begin
      AResult := TGpJsValue.MakeNumber(Length(FHistoryUrls));
      Result := True;
    end);
  DefGetter(FHistoryObj, 'state',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    begin
      if (FHistoryIndex >= 0) and (FHistoryIndex <= High(FHistoryStates)) then
        AResult := FHistoryStates[FHistoryIndex]
      else
        AResult := TGpJsValue.MakeNull;
      Result := True;
    end);
  DefMethod(FHistoryObj, 'pushState',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      UrlStr, Href: string;
    begin
      AResult := TGpJsValue.MakeUndefined;
      Result := True;
      if FDisposed then
        Exit;
      UrlStr := ObjStrProp(AThis, 'unused', '');
      if (Length(AArgs) > 2) and not ArgAt(AArgs, 2).IsUndefined then
      begin
        if not StrArg(AArgs, 2, UrlStr) then
          Exit(False);
        if not ResolveHref(UrlStr, Href) then
          Exit(ThrowNamed('TypeError', 'Invalid URL'));
      end
      else
        Href := FLocationHref;
      SetLength(FHistoryUrls, FHistoryIndex + 1);
      SetLength(FHistoryStates, FHistoryIndex + 1);
      SetLength(FHistoryUrls, Length(FHistoryUrls) + 1);
      SetLength(FHistoryStates, Length(FHistoryStates) + 1);
      Inc(FHistoryIndex);
      FHistoryUrls[FHistoryIndex] := Href;
      FHistoryStates[FHistoryIndex] := ArgAt(AArgs, 0);
      GpJsGCBarrierValue(Self, ArgAt(AArgs, 0));
      FLocationHref := Href;
      if FDocument <> nil then
        FDocument.URL := Href;
      SyncCtxPush(Href);
    end, 3);
  DefMethod(FHistoryObj, 'replaceState',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      UrlStr, Href: string;
    begin
      AResult := TGpJsValue.MakeUndefined;
      Result := True;
      if FDisposed then
        Exit;
      if (Length(AArgs) > 2) and not ArgAt(AArgs, 2).IsUndefined then
      begin
        if not StrArg(AArgs, 2, UrlStr) then
          Exit(False);
        if not ResolveHref(UrlStr, Href) then
          Exit(ThrowNamed('TypeError', 'Invalid URL'));
      end
      else
        Href := FLocationHref;
      if (FHistoryIndex >= 0) and (FHistoryIndex <= High(FHistoryUrls)) then
      begin
        FHistoryUrls[FHistoryIndex] := Href;
        FHistoryStates[FHistoryIndex] := ArgAt(AArgs, 0);
        GpJsGCBarrierValue(Self, ArgAt(AArgs, 0));
      end;
      FLocationHref := Href;
      if FDocument <> nil then
        FDocument.URL := Href;
      SyncCtxReplace(Href);
    end, 3);
  DefMethod(FHistoryObj, 'back',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    begin
      AResult := TGpJsValue.MakeUndefined;
      Result := True;
      if (FHistoryIndex > 0) and not FDisposed then
      begin
        Dec(FHistoryIndex);
        FLocationHref := FHistoryUrls[FHistoryIndex];
        if FDocument <> nil then
          FDocument.URL := FLocationHref;
        SyncCtxGo(-1);
      end;
    end, 0);
  DefMethod(FHistoryObj, 'forward',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    begin
      AResult := TGpJsValue.MakeUndefined;
      Result := True;
      if (FHistoryIndex < High(FHistoryUrls)) and not FDisposed then
      begin
        Inc(FHistoryIndex);
        FLocationHref := FHistoryUrls[FHistoryIndex];
        if FDocument <> nil then
          FDocument.URL := FLocationHref;
        SyncCtxGo(1);
      end;
    end, 0);
  DefMethod(FHistoryObj, 'go',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      Delta: Integer;
      NI: Integer;
    begin
      AResult := TGpJsValue.MakeUndefined;
      Result := True;
      if FDisposed or (Length(AArgs) = 0) then
        Exit;
      Delta := Trunc(ArgAt(AArgs, 0).ToNumber);
      NI := FHistoryIndex + Delta;
      if (NI >= 0) and (NI <= High(FHistoryUrls)) then
      begin
        FHistoryIndex := NI;
        FLocationHref := FHistoryUrls[NI];
        if FDocument <> nil then
          FDocument.URL := FLocationHref;
        SyncCtxGo(Delta);
      end;
    end, 0);

  // customElements registry
  FCustomElObj := Singleton(4, FCustomElProto);
  DefMethod(FCustomElObj, 'define',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      NameStr: string;
      CtorVal: TGpJsValue;
      Existing: TGpJsValue;
      F: TGpJsFunction;
      K: string;
      I: Integer;
      P: TGpJsPromise;
    begin
      AResult := TGpJsValue.MakeUndefined;
      Result := True;
      if FDisposed then
        Exit;
      if not (DataOf(AThis) is TSingletonHolder) then
        Exit(ThrowNamed('TypeError', 'Illegal invocation'));
      if not StrArg(AArgs, 0, NameStr) then
        Exit(False);
      CtorVal := ArgAt(AArgs, 1);
      if not TryAsFunc(CtorVal, F) then
        Exit(ThrowNamed('TypeError', 'custom element constructor is not callable'));
      if (Pos('-', NameStr) = 0) or (NameStr <> LowerCase(NameStr)) then
        Exit(ThrowNamed('SyntaxError', 'Invalid custom element name'));
      if FCustomDefs.TryGetValue(NameStr, Existing) then
        Exit(ThrowNamed('TypeError', 'Custom element name already defined'));
      for K in FCustomDefs.Keys do
        if FCustomDefs.TryGetValue(K, Existing) and
          SameJsObject(Existing, CtorVal) then
          Exit(ThrowNamed('TypeError', 'Constructor already used for a custom element'));
      FCustomDefs.Add(NameStr, CtorVal);
      GpJsGCBarrierValue(Self, CtorVal);
      for I := High(FWhenDefined) downto 0 do
        if FWhenDefined[I].Name = NameStr then
        begin
          P := FWhenDefined[I].Promise;
          P.ResolveValue(TGpJsValue.MakeUndefined);
          FWhenDefined[I] := FWhenDefined[High(FWhenDefined)];
          SetLength(FWhenDefined, Length(FWhenDefined) - 1);
        end;
    end, 2);
  DefMethod(FCustomElObj, 'get',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      NameStr: string;
      V: TGpJsValue;
    begin
      AResult := TGpJsValue.MakeUndefined;
      Result := True;
      if not StrArg(AArgs, 0, NameStr) then
        Exit(False);
      if FCustomDefs.TryGetValue(NameStr, V) then
        AResult := V;
    end, 1);
  DefMethod(FCustomElObj, 'getName',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      CtorVal: TGpJsValue;
      V: TGpJsValue;
      K: string;
    begin
      AResult := TGpJsValue.MakeNull;
      Result := True;
      CtorVal := ArgAt(AArgs, 0);
      for K in FCustomDefs.Keys do
        if FCustomDefs.TryGetValue(K, V) and SameJsObject(V, CtorVal) then
        begin
          AResult := TGpJsValue.MakeString(K);
          Exit;
        end;
    end, 1);
  DefMethod(FCustomElObj, 'whenDefined',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      NameStr: string;
      V: TGpJsValue;
      P: TGpJsPromise;
      Rec: TWhenDefinedRec;
      ErrVal: TGpJsValue;
    begin
      Rec := Default(TWhenDefinedRec);
      AResult := TGpJsValue.MakeUndefined;
      Result := True;
      if not StrArg(AArgs, 0, NameStr) then
        Exit(False);
      P := MakePromise;
      if (Pos('-', NameStr) = 0) or (NameStr <> LowerCase(NameStr)) then
      begin
        if MakeNamedError('SyntaxError', 'Invalid custom element name', ErrVal) then
          P.RejectValue(ErrVal)
        else
          P.RejectValue(TGpJsValue.MakeString('Invalid custom element name'));
        AResult := TGpJsValue.MakeObject(P);
        Exit;
      end;
      if FCustomDefs.TryGetValue(NameStr, V) then
        P.ResolveValue(TGpJsValue.MakeUndefined)
      else
      begin
        Rec.Name := NameStr;
        Rec.Promise := P;
        SetLength(FWhenDefined, Length(FWhenDefined) + 1);
        FWhenDefined[High(FWhenDefined)] := Rec;
        GpJsGCBarrierObject(Self, P);
      end;
      AResult := TGpJsValue.MakeObject(P);
    end, 1);
  DefMethod(FCustomElObj, 'upgrade',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    begin
      // Staged: registry record-keeping only; element construction
      // and lifecycle callbacks are not wired (see unit header).
      AResult := TGpJsValue.MakeUndefined;
      Result := True;
    end, 1);
  PrevHeap := GpJsPushGCHeap(FHeap);
  GpJsPopGCHeap(PrevHeap);
end;

{ ---- URL / URLSearchParams ---- }

procedure TGpJsDomBindingState.BuildUrlTypes;
var
  URLCtor, ParamsCtor: IGpJsObject;
  PropName: string;

  function UrlSetterFor(const AProp: string): TGpJsNativeFunc;
  var
    N: string;
  begin
    N := AProp;
    Result := function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      H: TUrlHolder;
      S: string;
      Parts: TGpUrlParts;
      U: TGpUrl;
      Href: string;
    begin
      AResult := TGpJsValue.MakeUndefined;
      Result := UrlHolderOf(AThis, H);
      if not Result then
        Exit;
      if not StrArg(AArgs, 0, S) then
        Exit(False);
      if N = 'href' then
      begin
        if ParseAbsoluteUrl(S, U) then
          H.Url := U
        else if TGpUrl.TryResolve(H.Url, S, U) then
          H.Url := U
        else
          Exit(ThrowNamed('TypeError', 'Invalid URL'));
        SyncParamsFromUrl(H);
        Exit;
      end;
      Parts := H.Url.Parts;
      if N = 'protocol' then
      begin
        if S.EndsWith(':') then
          S := Copy(S, 1, Length(S) - 1);
        Parts.Scheme := S;
      end
      else if N = 'host' then
      begin
        Parts.HasAuthority := True;
        var P := Pos(':', S);
        if (P > 0) and (S[1] <> '[') then
        begin
          Parts.Host := Copy(S, 1, P - 1);
          Parts.HasPort := True;
          Parts.Port := StrToIntDef(Copy(S, P + 1, MaxInt), -1);
        end
        else
        begin
          Parts.Host := S;
          Parts.HasPort := False;
        end;
      end
      else if N = 'hostname' then
      begin
        Parts.HasAuthority := True;
        var P := Pos(':', S);
        if (P > 0) and (S[1] <> '[') then
          S := Copy(S, 1, P - 1);
        Parts.Host := S;
      end
      else if N = 'port' then
      begin
        if S = '' then
        begin
          Parts.HasPort := False;
          Parts.Port := -1;
        end
        else
        begin
          var PN := StrToIntDef(S, -999);
          if PN < 0 then
            Exit(True);
          Parts.HasPort := True;
          Parts.Port := PN;
        end;
      end
      else if N = 'pathname' then
      begin
        if Parts.CannotBeABase then
          Exit(True);
        Parts.Path := S;
      end
      else if N = 'search' then
      begin
        if S.StartsWith('?') then
          S := Copy(S, 2, MaxInt);
        if S = '' then
        begin
          Parts.HasQuery := False;
          Parts.Query := '';
        end
        else
        begin
          Parts.HasQuery := True;
          Parts.Query := S;
        end;
      end
      else if N = 'hash' then
      begin
        if S.StartsWith('#') then
          S := Copy(S, 2, MaxInt);
        if S = '' then
        begin
          Parts.HasFragment := False;
          Parts.Fragment := '';
        end
        else
        begin
          Parts.HasFragment := True;
          Parts.Fragment := S;
        end;
      end;
      if ParseAbsoluteUrl(UrlFromParts(Parts), U) then
      begin
        H.Url := U;
        SyncParamsFromUrl(H);
      end;
      Result := True;
      Href := S;
    end;
  end;

  function UrlGetterFor(const AProp: string): TGpJsNativeFunc;
  var
    N: string;
  begin
    N := AProp;
    Result := function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      H: TUrlHolder;
      U: TGpUrl;
    begin
      AResult := TGpJsValue.MakeUndefined;
      Result := UrlHolderOf(AThis, H);
      if not Result then
        Exit;
      U := H.Url;
      if N = 'href' then
        AResult := TGpJsValue.MakeString(U.Serialize)
      else if N = 'origin' then
        AResult := TGpJsValue.MakeString(U.OriginString)
      else if N = 'protocol' then
        AResult := TGpJsValue.MakeString(U.Scheme + ':')
      else if N = 'username' then
        AResult := TGpJsValue.MakeString(U.User)
      else if N = 'password' then
        AResult := TGpJsValue.MakeString(U.Password)
      else if N = 'host' then
        AResult := TGpJsValue.MakeString(U.Authority)
      else if N = 'hostname' then
        AResult := TGpJsValue.MakeString(U.HostName)
      else if N = 'port' then
      begin
        if U.HasPort then
          AResult := TGpJsValue.MakeString(IntToStr(U.Port))
        else
          AResult := TGpJsValue.MakeString('');
      end
      else if N = 'pathname' then
      begin
        if U.CannotBeABase then
          AResult := TGpJsValue.MakeString(U.Opaque)
        else
          AResult := TGpJsValue.MakeString(U.Path);
      end
      else if N = 'search' then
      begin
        if U.HasQuery then
          AResult := TGpJsValue.MakeString('?' + U.Query)
        else
          AResult := TGpJsValue.MakeString('');
      end
      else if N = 'hash' then
      begin
        if U.HasFragment then
          AResult := TGpJsValue.MakeString('#' + U.Fragment)
        else
          AResult := TGpJsValue.MakeString('');
      end;
    end;
  end;

  function ParamsMethodFor(const AName: string): TGpJsNativeFunc;
  var
    N: string;
  begin
    N := AName;
    Result := function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      H: TParamsHolder;
      K, V: string;
      All: TArray<string>;
      Items: TArray<TGpJsValue>;
      I: Integer;
      Pair: TGpUrlSearchParam;
    begin
      AResult := TGpJsValue.MakeUndefined;
      Result := ParamsHolderOf(AThis, H);
      if not Result then
        Exit;
      if N = 'append' then
      begin
        Result := StrArg(AArgs, 0, K) and StrArg(AArgs, 1, V);
        if Result then
        begin
          H.Params.Append(K, V);
          ParamsAfterMutate(H);
        end;
      end
      else if N = 'set' then
      begin
        Result := StrArg(AArgs, 0, K) and StrArg(AArgs, 1, V);
        if Result then
        begin
          H.Params.&Set(K, V);
          ParamsAfterMutate(H);
        end;
      end
      else if N = 'delete' then
      begin
        Result := StrArg(AArgs, 0, K);
        if Result then
        begin
          if Length(AArgs) > 1 then
          begin
            Result := StrArg(AArgs, 1, V);
            if Result then
              H.Params.Delete(K, V);
          end
          else
            H.Params.Delete(K);
          if Result then
            ParamsAfterMutate(H);
        end;
      end
      else if N = 'get' then
      begin
        Result := StrArg(AArgs, 0, K);
        if Result then
        begin
          if H.Params.Has(K) then
            AResult := TGpJsValue.MakeString(H.Params.Get(K))
          else
            AResult := TGpJsValue.MakeNull;
        end;
      end
      else if N = 'getAll' then
      begin
        Result := StrArg(AArgs, 0, K);
        if Result then
          AResult := StrArrayOf(H.Params.GetAll(K));
      end
      else if N = 'has' then
      begin
        Result := StrArg(AArgs, 0, K);
        if Result then
        begin
          if Length(AArgs) > 1 then
            AResult := TGpJsValue.MakeBoolean(
              H.Params.Has(K, ArgAt(AArgs, 1).ToJsString))
          else
            AResult := TGpJsValue.MakeBoolean(H.Params.Has(K));
        end;
      end
      else if N = 'sort' then
      begin
        H.Params.Sort;
        ParamsAfterMutate(H);
      end
      else if N = 'toString' then
        AResult := TGpJsValue.MakeString(H.Params.Serialize)
      else if N = 'size' then
        AResult := TGpJsValue.MakeNumber(H.Params.Count)
      else if N = 'entries' then
      begin
        SetLength(Items, H.Params.Count);
        I := 0;
        for Pair in H.Params do
        begin
          Items[I] := ArrayOf([TGpJsValue.MakeString(Pair.Name),
            TGpJsValue.MakeString(Pair.Value)]);
          Inc(I);
        end;
        AResult := ArrayOf(Items);
      end
      else if N = 'keys' then
      begin
        SetLength(Items, H.Params.Count);
        I := 0;
        for Pair in H.Params do
        begin
          Items[I] := TGpJsValue.MakeString(Pair.Name);
          Inc(I);
        end;
        AResult := ArrayOf(Items);
      end
      else if N = 'values' then
      begin
        SetLength(Items, H.Params.Count);
        I := 0;
        for Pair in H.Params do
        begin
          Items[I] := TGpJsValue.MakeString(Pair.Value);
          Inc(I);
        end;
        AResult := ArrayOf(Items);
      end
      else if N = 'forEach' then
      begin
        var Cb: TGpJsValue := ArgAt(AArgs, 0);
        var Res: TGpJsValue;
        for Pair in H.Params do
        begin
          if not TGpJsEvaluator.CallValue(Cb, AThis,
            TArray<TGpJsValue>.Create(TGpJsValue.MakeString(Pair.Value),
              TGpJsValue.MakeString(Pair.Name), AThis), Res) then
          begin
            var Discard: TGpJsValue;
            GpJsTakePendingThrow(Discard);
            Exit(False);
          end;
        end;
      end
      else if N = 'toJSON' then
        AResult := TGpJsValue.MakeString(H.Params.Serialize);
      All := nil;
    end;
  end;

begin
  // URLSearchParams prototype methods
  for PropName in ['append', 'set', 'delete', 'get', 'getAll', 'has',
    'sort', 'toString', 'entries', 'keys', 'values', 'forEach',
    'toJSON'] do
    DefMethod(FURLParamsProto, PropName, ParamsMethodFor(PropName), 0);
  DefGetter(FURLParamsProto, 'size', ParamsMethodFor('size'));
  FURLParamsProto.DefineOwnByKey(GpJsWellKnownSymbol('iterator'),
    NativeVal('[Symbol.iterator]', ParamsMethodFor('entries')),
    True, False, True);

  // URL prototype
  for PropName in ['origin', 'username', 'password', 'hostname'] do
    DefGetter(FURLProto, PropName, UrlGetterFor(PropName));
  for PropName in ['href', 'protocol', 'host', 'port', 'pathname',
    'search', 'hash'] do
    DefGetterSetter(FURLProto, PropName, UrlGetterFor(PropName),
      UrlSetterFor(PropName));
  DefMethod(FURLProto, 'toString',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      H: TUrlHolder;
    begin
      AResult := TGpJsValue.MakeUndefined;
      Result := UrlHolderOf(AThis, H);
      if Result then
        AResult := TGpJsValue.MakeString(H.Url.Serialize);
    end, 0);
  DefMethod(FURLProto, 'toJSON',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      H: TUrlHolder;
    begin
      AResult := TGpJsValue.MakeUndefined;
      Result := UrlHolderOf(AThis, H);
      if Result then
        AResult := TGpJsValue.MakeString(H.Url.Serialize);
    end, 0);

  // Constructors (prototypes replaced below via MakeCtor out param)
  ParamsCtor := MakeCtor('URLSearchParams',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      H: TParamsHolder;
      Obj: IGpJsObject;
      Init: TGpJsValue;
      PH: TParamsHolder;
      K, V: string;
    begin
      AResult := TGpJsValue.MakeUndefined;
      Result := True;
      if FDisposed then
        Exit;
      if not IsConstructThis(AThis, FURLParamsProto) then
        Exit(ThrowNamed('TypeError',
          'URLSearchParams constructor cannot be invoked without new'));
      if not TryAsObj(AThis, Obj) then
        Exit(ThrowNamed('TypeError', 'Illegal invocation'));
      H := TParamsHolder.Create;
      Obj.SetInternalData(H);
      Init := ArgAt(AArgs, 0);
      if Init.IsUndefined then
        Exit(True);
      if Init.IsString then
      begin
        H.Params.Free;
        H.Params := TGpUrlSearchParams.Create(Init.StringValue);
      end
      else if DataOf(Init) is TParamsHolder then
      begin
        PH := TParamsHolder(DataOf(Init));
        H.Params.Free;
        H.Params := TGpUrlSearchParams.Create(PH.Params.Serialize);
      end
      else if Init.IsObject then
      begin
        var InitObj: IGpJsObject;
        if TryAsObj(Init, InitObj) then
        begin
          for K in InitObj.EnumerablePropertyNames do
          begin
            var Pv: TGpJsValue;
            if InitObj.TryGet(K, Pv) and JsToString(Pv, V) then
              H.Params.Append(K, V);
          end;
        end;
      end
      else if not JsToString(Init, K) then
        Exit(False)
      else
      begin
        H.Params.Free;
        H.Params := TGpUrlSearchParams.Create(K);
      end;
    end, 0, FURLParamsProto);

  URLCtor := MakeCtor('URL',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      H: TUrlHolder;
      Obj: IGpJsObject;
      Input, BaseStr: string;
      Base, U: TGpUrl;
      HasBase: Boolean;
    begin
      AResult := TGpJsValue.MakeUndefined;
      Result := True;
      if FDisposed then
        Exit;
      if not IsConstructThis(AThis, FURLProto) then
        Exit(ThrowNamed('TypeError', 'URL constructor cannot be invoked without new'));
      if not TryAsObj(AThis, Obj) then
        Exit(ThrowNamed('TypeError', 'Illegal invocation'));
      if not StrArg(AArgs, 0, Input) then
        Exit(False);
      HasBase := False;
      BaseStr := '';
      if (Length(AArgs) > 1) and not ArgAt(AArgs, 1).IsUndefined then
      begin
        if DataOf(ArgAt(AArgs, 1)) is TUrlHolder then
          BaseStr := TUrlHolder(DataOf(ArgAt(AArgs, 1))).Url.Serialize
        else if not StrArg(AArgs, 1, BaseStr) then
          Exit(False);
        HasBase := ParseAbsoluteUrl(BaseStr, Base);
        if not HasBase then
          Exit(ThrowNamed('TypeError', 'Invalid base URL'));
      end;
      if ParseAbsoluteUrl(Input, U) then
        //
      else if HasBase and TGpUrl.TryResolve(Base, Input, U) then
        //
      else
        Exit(ThrowNamed('TypeError', 'Invalid URL'));
      H := TUrlHolder.Create;
      H.Url := U;
      Obj.SetInternalData(H);
      DefData(Obj, 'searchParams', MakeParamsWrapper(H), False, True, True);
    end, 1, FURLProto);

  MirrorGlobal('URL', TGpJsValue.MakeObject(URLCtor), True, False, True);
  MirrorGlobal('URLSearchParams', TGpJsValue.MakeObject(ParamsCtor),
    True, False, True);
end;

{ ---- TextEncoder / TextDecoder ---- }

procedure TGpJsDomBindingState.BuildTextTypes;
var
  EncoderCtor, DecoderCtor: IGpJsObject;

begin
  DefMethod(FEncoderProto, 'encode',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      S: string;
      Bytes: TBytes;
    begin
      AResult := TGpJsValue.MakeUndefined;
      Result := EncoderHolderOf(AThis);
      if not Result then
        Exit;
      if not JsToString(ArgAt(AArgs, 0), S) then
        Exit(False);
      Bytes := TGpTextEncoding.Utf8.Encode(S);
      AResult := Builtins.MakeUint8ArrayValue(Bytes);
    end, 1);

  DefMethod(FEncoderProto, 'encodeInto',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      S: string;
      Dest: IGpJsObject;
      Bytes: TBytes;
      I, N: Integer;
      Plain: IGpJsObject;
    begin
      AResult := TGpJsValue.MakeUndefined;
      Result := EncoderHolderOf(AThis);
      if not Result then
        Exit;
      if not JsToString(ArgAt(AArgs, 0), S) then
        Exit(False);
      if not TryAsObj(ArgAt(AArgs, 1), Dest) or
        (Dest.GetTypedArrayKind <> 1) and (Dest.GetTypedArrayKind <> 2) then
        Exit(ThrowNamed('TypeError', 'encodeInto destination is not a Uint8Array'));
      Bytes := TGpTextEncoding.Utf8.Encode(S);
      N := Min(Length(Bytes), Integer(Dest.GetTypedArrayLength));
      for I := 0 to N - 1 do
        Dest.TypedArraySetNumber(I, Bytes[I]);
      if N = Length(Bytes) then
        I := Length(S)
      else
        I := N;
      Plain := NewObj(Builtins.ObjectPrototype);
      DefData(Plain, 'read', TGpJsValue.MakeNumber(I), True, True, True);
      DefData(Plain, 'written', TGpJsValue.MakeNumber(N), True, True, True);
      AResult := TGpJsValue.MakeObject(Plain);
    end, 2);

  DefGetter(FEncoderProto, 'encoding',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    begin
      AResult := TGpJsValue.MakeString('utf-8');
      Result := EncoderHolderOf(AThis);
    end);

  DecoderCtor := MakeCtor('TextDecoder',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      Obj: IGpJsObject;
      LabelStr: string;
      Enc: TGpTextEncoding;
      H: TDecoderHolder;
      Fatal: Boolean;
      Mode: TGpTextDecodeMode;
    begin
      AResult := TGpJsValue.MakeUndefined;
      Result := True;
      if FDisposed then
        Exit;
      if not IsConstructThis(AThis, FDecoderProto) then
        Exit(ThrowNamed('TypeError',
          'TextDecoder constructor cannot be invoked without new'));
      if not TryAsObj(AThis, Obj) then
        Exit(ThrowNamed('TypeError', 'Illegal invocation'));
      LabelStr := 'utf-8';
      if (Length(AArgs) > 0) and not ArgAt(AArgs, 0).IsUndefined then
        if not JsToString(ArgAt(AArgs, 0), LabelStr) then
          Exit(False);
      if not TGpTextEncoding.FromNameWhatwg(LabelStr, Enc) then
        Exit(ThrowNamed('RangeError', 'Unknown encoding: ' + LabelStr));
      Fatal := ObjBoolProp(ArgAt(AArgs, 1), 'fatal', False);
      if Fatal then
        Mode := gpDecodeStrict
      else
        Mode := gpDecodeReplacement;
      H := TDecoderHolder.Create;
      H.Decoder := TGpTextDecoder.Create(Enc, Mode);
      H.Fatal := Fatal;
      H.EncLabel := Enc.EncodingName;
      Obj.SetInternalData(H);
    end, 0, FDecoderProto);

  DefGetter(FDecoderProto, 'encoding',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      H: TDecoderHolder;
    begin
      AResult := TGpJsValue.MakeUndefined;
      Result := DecoderHolderOf(AThis, H);
      if Result then
        AResult := TGpJsValue.MakeString(H.EncLabel);
    end);
  DefGetter(FDecoderProto, 'fatal',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      H: TDecoderHolder;
    begin
      AResult := TGpJsValue.MakeUndefined;
      Result := DecoderHolderOf(AThis, H);
      if Result then
        AResult := TGpJsValue.MakeBoolean(H.Fatal);
    end);
  DefGetter(FDecoderProto, 'ignoreBOM',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      H: TDecoderHolder;
    begin
      AResult := TGpJsValue.MakeUndefined;
      Result := DecoderHolderOf(AThis, H);
      if Result then
        AResult := TGpJsValue.MakeBoolean(False);
    end);

  DefMethod(FDecoderProto, 'decode',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      H: TDecoderHolder;
      Bytes: TBytes;
      Stream: Boolean;
      Text: string;
    begin
      AResult := TGpJsValue.MakeUndefined;
      Result := DecoderHolderOf(AThis, H);
      if not Result then
        Exit;
      if not BytesFromValue(ArgAt(AArgs, 0), Bytes) then
        Exit(ThrowNamed('TypeError', 'decode argument is not a BufferSource'));
      Stream := ObjBoolProp(ArgAt(AArgs, 1), 'stream', False);
      Text := H.Decoder.Feed(Bytes);
      if not Stream then
      begin
        Text := Text + H.Decoder.Finish;
        H.Decoder.Reset;
      end;
      if H.Decoder.HasError and H.Fatal then
        Exit(ThrowNamed('TypeError', 'Decoding failed'));
      AResult := TGpJsValue.MakeString(Text);
    end, 1);

  EncoderCtor := MakeCtor('TextEncoder',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      Obj: IGpJsObject;
      H: TSingletonHolder;
    begin
      AResult := TGpJsValue.MakeUndefined;
      Result := True;
      if FDisposed then
        Exit;
      if not IsConstructThis(AThis, FEncoderProto) then
        Exit(ThrowNamed('TypeError',
          'TextEncoder constructor cannot be invoked without new'));
      if not TryAsObj(AThis, Obj) then
        Exit(ThrowNamed('TypeError', 'Illegal invocation'));
      H := TSingletonHolder.Create;
      H.Kind := 5;
      Obj.SetInternalData(H);
    end, 0, FEncoderProto);

  MirrorGlobal('TextEncoder', TGpJsValue.MakeObject(EncoderCtor),
    True, False, True);
  MirrorGlobal('TextDecoder', TGpJsValue.MakeObject(DecoderCtor),
    True, False, True);
end;

{ ---- Headers / FormData / fetch ---- }

procedure TGpJsDomBindingState.BuildFetchTypes;
var
  HeadersCtor, FormDataCtor: IGpJsObject;
  Name: string;

  function HeadersMethodFor(const AName: string): TGpJsNativeFunc;
  var
    N: string;
  begin
    N := AName;
    Result := function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      H: THeadersHolder;
      K, V: string;
      Items: TArray<TGpJsValue>;
      I: Integer;
      Item: TGpHeader;
      Cb: TGpJsValue;
      Res: TGpJsValue;
      Discard: TGpJsValue;
    begin
      AResult := TGpJsValue.MakeUndefined;
      Result := HeadersHolderOf(AThis, H);
      if not Result then
        Exit;
      if N = 'append' then
      begin
        Result := StrArg(AArgs, 0, K) and StrArg(AArgs, 1, V);
        if Result then
          H.Headers.Add(K, V);
      end
      else if N = 'set' then
      begin
        Result := StrArg(AArgs, 0, K) and StrArg(AArgs, 1, V);
        if Result then
        begin
          HeadersDeleteMatching(H.Headers, K, '', False);
          H.Headers.Add(K, V);
        end;
      end
      else if N = 'delete' then
      begin
        Result := StrArg(AArgs, 0, K);
        if Result then
          HeadersDeleteMatching(H.Headers, K, '', False);
      end
      else if N = 'get' then
      begin
        Result := StrArg(AArgs, 0, K);
        if Result then
        begin
          if H.Headers.Has(K) then
            AResult := TGpJsValue.MakeString(H.Headers.Get(K))
          else
            AResult := TGpJsValue.MakeNull;
        end;
      end
      else if N = 'has' then
      begin
        Result := StrArg(AArgs, 0, K);
        if Result then
          AResult := TGpJsValue.MakeBoolean(H.Headers.Has(K));
      end
      else if N = 'entries' then
      begin
        SetLength(Items, H.Headers.Count);
        for I := 0 to H.Headers.Count - 1 do
        begin
          Item := H.Headers.Items(I);
          Items[I] := ArrayOf([TGpJsValue.MakeString(Item.Name),
            TGpJsValue.MakeString(Item.Value)]);
        end;
        AResult := ArrayOf(Items);
      end
      else if N = 'keys' then
      begin
        SetLength(Items, H.Headers.Count);
        for I := 0 to H.Headers.Count - 1 do
          Items[I] := TGpJsValue.MakeString(H.Headers.Items(I).Name);
        AResult := ArrayOf(Items);
      end
      else if N = 'values' then
      begin
        SetLength(Items, H.Headers.Count);
        for I := 0 to H.Headers.Count - 1 do
          Items[I] := TGpJsValue.MakeString(H.Headers.Items(I).Value);
        AResult := ArrayOf(Items);
      end
      else if N = 'forEach' then
      begin
        Cb := ArgAt(AArgs, 0);
        for I := 0 to H.Headers.Count - 1 do
        begin
          Item := H.Headers.Items(I);
          if not TGpJsEvaluator.CallValue(Cb, AThis,
            TArray<TGpJsValue>.Create(TGpJsValue.MakeString(Item.Value),
              TGpJsValue.MakeString(Item.Name), AThis), Res) then
          begin
            GpJsTakePendingThrow(Discard);
            Exit(False);
          end;
        end;
      end;
    end;
  end;

  function FormMethodFor(const AName: string): TGpJsNativeFunc;
  var
    N: string;
  begin
    N := AName;
    Result := function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      H: TFormDataHolder;
      K, V: string;
      Items: TArray<TGpJsValue>;
      I: Integer;
      Found: Boolean;
      Cb: TGpJsValue;
      Res: TGpJsValue;
      Discard: TGpJsValue;
    begin
      AResult := TGpJsValue.MakeUndefined;
      Result := FormHolderOf(AThis, H);
      if not Result then
        Exit;
      Found := False;
      if N = 'append' then
      begin
        Result := StrArg(AArgs, 0, K) and
          JsToString(ArgAt(AArgs, 1), V);
        if Result then
        begin
          SetLength(H.Entries, Length(H.Entries) + 1);
          H.Entries[High(H.Entries)].Name := K;
          H.Entries[High(H.Entries)].Value := V;
        end;
      end
      else if N = 'set' then
      begin
        Result := StrArg(AArgs, 0, K) and
          JsToString(ArgAt(AArgs, 1), V);
        if Result then
        begin
          I := 0;
          while I <= High(H.Entries) do
          begin
            if H.Entries[I].Name = K then
            begin
              if not Found then
              begin
                H.Entries[I].Value := V;
                Found := True;
                Inc(I);
              end
              else
              begin
                var J: Integer;
                for J := I to High(H.Entries) - 1 do
                  H.Entries[J] := H.Entries[J + 1];
                SetLength(H.Entries, Length(H.Entries) - 1);
              end;
            end
            else
              Inc(I);
          end;
          if not Found then
          begin
            SetLength(H.Entries, Length(H.Entries) + 1);
            H.Entries[High(H.Entries)].Name := K;
            H.Entries[High(H.Entries)].Value := V;
          end;
        end;
      end
      else if N = 'delete' then
      begin
        Result := StrArg(AArgs, 0, K);
        if Result then
        begin
          for I := High(H.Entries) downto 0 do
            if H.Entries[I].Name = K then
            begin
              var J: Integer;
              for J := I to High(H.Entries) - 1 do
                H.Entries[J] := H.Entries[J + 1];
              SetLength(H.Entries, Length(H.Entries) - 1);
            end;
        end;
      end
      else if N = 'get' then
      begin
        Result := StrArg(AArgs, 0, K);
        if Result then
        begin
          AResult := TGpJsValue.MakeNull;
          for I := 0 to High(H.Entries) do
            if H.Entries[I].Name = K then
            begin
              AResult := TGpJsValue.MakeString(H.Entries[I].Value);
              Break;
            end;
        end;
      end
      else if N = 'getAll' then
      begin
        Result := StrArg(AArgs, 0, K);
        if Result then
        begin
          SetLength(Items, 0);
          for I := 0 to High(H.Entries) do
            if H.Entries[I].Name = K then
            begin
              SetLength(Items, Length(Items) + 1);
              Items[High(Items)] := TGpJsValue.MakeString(H.Entries[I].Value);
            end;
          AResult := ArrayOf(Items);
        end;
      end
      else if N = 'has' then
      begin
        Result := StrArg(AArgs, 0, K);
        if Result then
        begin
          AResult := TGpJsValue.MakeBoolean(False);
          for I := 0 to High(H.Entries) do
            if H.Entries[I].Name = K then
            begin
              AResult := TGpJsValue.MakeBoolean(True);
              Break;
            end;
        end;
      end
      else if N = 'entries' then
      begin
        SetLength(Items, Length(H.Entries));
        for I := 0 to High(H.Entries) do
          Items[I] := ArrayOf([TGpJsValue.MakeString(H.Entries[I].Name),
            TGpJsValue.MakeString(H.Entries[I].Value)]);
        AResult := ArrayOf(Items);
      end
      else if N = 'keys' then
      begin
        SetLength(Items, Length(H.Entries));
        for I := 0 to High(H.Entries) do
          Items[I] := TGpJsValue.MakeString(H.Entries[I].Name);
        AResult := ArrayOf(Items);
      end
      else if N = 'values' then
      begin
        SetLength(Items, Length(H.Entries));
        for I := 0 to High(H.Entries) do
          Items[I] := TGpJsValue.MakeString(H.Entries[I].Value);
        AResult := ArrayOf(Items);
      end
      else if N = 'forEach' then
      begin
        Cb := ArgAt(AArgs, 0);
        for I := 0 to High(H.Entries) do
        begin
          if not TGpJsEvaluator.CallValue(Cb, AThis,
            TArray<TGpJsValue>.Create(
              TGpJsValue.MakeString(H.Entries[I].Value),
              TGpJsValue.MakeString(H.Entries[I].Name), AThis), Res) then
          begin
            GpJsTakePendingThrow(Discard);
            Exit(False);
          end;
        end;
      end;
    end;
  end;

begin
  for Name in ['append', 'set', 'delete', 'get', 'has', 'entries',
    'keys', 'values', 'forEach'] do
    DefMethod(FHeadersProto, Name, HeadersMethodFor(Name), 0);
  FHeadersProto.DefineOwnByKey(GpJsWellKnownSymbol('iterator'),
    NativeVal('[Symbol.iterator]', HeadersMethodFor('entries')),
    True, False, True);

  HeadersCtor := MakeCtor('Headers',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      Obj: IGpJsObject;
      H: THeadersHolder;
    begin
      AResult := TGpJsValue.MakeUndefined;
      Result := True;
      if FDisposed then
        Exit;
      if not IsConstructThis(AThis, FHeadersProto) then
        Exit(ThrowNamed('TypeError',
          'Headers constructor cannot be invoked without new'));
      if not TryAsObj(AThis, Obj) then
        Exit(ThrowNamed('TypeError', 'Illegal invocation'));
      H := THeadersHolder.Create;
      if not FillHeaders(ArgAt(AArgs, 0), H.Headers) then
        Exit(False);
      Obj.SetInternalData(H);
    end, 0, FHeadersProto);

  FormDataCtor := MakeCtor('FormData',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      Obj: IGpJsObject;
      H: TFormDataHolder;
    begin
      AResult := TGpJsValue.MakeUndefined;
      Result := True;
      if FDisposed then
        Exit;
      if not IsConstructThis(AThis, FFormDataProto) then
        Exit(ThrowNamed('TypeError',
          'FormData constructor cannot be invoked without new'));
      if not TryAsObj(AThis, Obj) then
        Exit(ThrowNamed('TypeError', 'Illegal invocation'));
      H := TFormDataHolder.Create;
      Obj.SetInternalData(H);
    end, 0, FFormDataProto);

  for Name in ['append', 'set', 'delete', 'get', 'getAll', 'has',
    'entries', 'keys', 'values', 'forEach'] do
    DefMethod(FFormDataProto, Name, FormMethodFor(Name), 0);
  FFormDataProto.DefineOwnByKey(GpJsWellKnownSymbol('iterator'),
    NativeVal('[Symbol.iterator]', FormMethodFor('entries')),
    True, False, True);

  // Response accessors/methods
  DefGetter(FResponseProto, 'status',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      H: TResponseHolder;
    begin
      AResult := TGpJsValue.MakeUndefined;
      Result := ResponseHolderOf(AThis, H);
      if Result then
        AResult := TGpJsValue.MakeNumber(H.Status);
    end);
  DefGetter(FResponseProto, 'ok',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      H: TResponseHolder;
    begin
      AResult := TGpJsValue.MakeBoolean(False);
      Result := ResponseHolderOf(AThis, H);
      if Result then
        AResult := TGpJsValue.MakeBoolean((H.Status >= 200) and (H.Status < 300));
    end);
  DefGetter(FResponseProto, 'statusText',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      H: TResponseHolder;
    begin
      AResult := TGpJsValue.MakeUndefined;
      Result := ResponseHolderOf(AThis, H);
      if Result then
        AResult := TGpJsValue.MakeString(H.StatusText);
    end);
  DefGetter(FResponseProto, 'url',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      H: TResponseHolder;
    begin
      AResult := TGpJsValue.MakeUndefined;
      Result := ResponseHolderOf(AThis, H);
      if Result then
        AResult := TGpJsValue.MakeString(H.UrlStr);
    end);
  DefGetter(FResponseProto, 'headers',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      H: TResponseHolder;
    begin
      AResult := TGpJsValue.MakeUndefined;
      Result := ResponseHolderOf(AThis, H);
      if Result then
        AResult := MakeHeadersWrapper(H.Headers);
    end);
  DefGetter(FResponseProto, 'bodyUsed',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      H: TResponseHolder;
    begin
      AResult := TGpJsValue.MakeBoolean(False);
      Result := ResponseHolderOf(AThis, H);
      if Result then
        AResult := TGpJsValue.MakeBoolean(H.BodyUsed);
    end);

  DefMethod(FResponseProto, 'text',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      H: TResponseHolder;
      P: TGpJsPromise;
      Dec: TGpTextDecoder;
      S: string;
    begin
      AResult := TGpJsValue.MakeUndefined;
      Result := ResponseHolderOf(AThis, H);
      if not Result then
        Exit;
      P := MakePromise;
      AResult := TGpJsValue.MakeObject(P);
      if not ClaimBody(H, P) then
        Exit(True);
      Dec := TGpTextDecoder.Create(TGpTextEncoding.Utf8, gpDecodeReplacement);
      try
        S := Dec.Feed(H.Body) + Dec.Finish;
      finally
        Dec.Free;
      end;
      P.ResolveValue(TGpJsValue.MakeString(S));
    end, 0);

  DefMethod(FResponseProto, 'json',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      H: TResponseHolder;
      P: TGpJsPromise;
      Dec: TGpTextDecoder;
      S: string;
      JsonVal, ParseVal, Res, Discard: TGpJsValue;
      JsonObj: IGpJsObject;
    begin
      AResult := TGpJsValue.MakeUndefined;
      Result := ResponseHolderOf(AThis, H);
      if not Result then
        Exit;
      P := MakePromise;
      AResult := TGpJsValue.MakeObject(P);
      if not ClaimBody(H, P) then
        Exit(True);
      Dec := TGpTextDecoder.Create(TGpTextEncoding.Utf8, gpDecodeReplacement);
      try
        S := Dec.Feed(H.Body) + Dec.Finish;
      finally
        Dec.Free;
      end;
      if (FRealm <> nil) and FRealm.GlobalScope.TryGet('JSON', JsonVal) and
        TryAsObj(JsonVal, JsonObj) and JsonObj.TryGet('parse', ParseVal) then
      begin
        if TGpJsEvaluator.CallValue(ParseVal, JsonVal,
          TArray<TGpJsValue>.Create(TGpJsValue.MakeString(S)), Res) then
          P.ResolveValue(Res)
        else if GpJsTakePendingThrow(Discard) then
          P.RejectValue(Discard)
        else
          P.RejectValue(TGpJsValue.MakeString('JSON parse failed'));
      end
      else
        P.RejectValue(TGpJsValue.MakeString('JSON unavailable'));
    end, 0);

  DefMethod(FResponseProto, 'arrayBuffer',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      H: TResponseHolder;
      P: TGpJsPromise;
    begin
      AResult := TGpJsValue.MakeUndefined;
      Result := ResponseHolderOf(AThis, H);
      if not Result then
        Exit;
      P := MakePromise;
      AResult := TGpJsValue.MakeObject(P);
      if not ClaimBody(H, P) then
        Exit(True);
      P.ResolveValue(Builtins.MakeArrayBufferValue(H.Body));
    end, 0);

  // fetch()
  MirrorGlobal('fetch', NativeVal('fetch',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      P: TGpJsPromise;
      Req: TGpJsFetchRequest;
      Resp: TGpJsFetchResponse;
      Input: TGpJsValue;
      InitObj: IGpJsObject;
      UrlStr: string;
      MethodStr: string;
      Href: string;
      BodyBytes: TBytes;
      HasBody: Boolean;
      BodyVal: TGpJsValue;
      ErrVal: TGpJsValue;
      RespObj: IGpJsObject;
      RespHolder: TResponseHolder;
      FillOk: Boolean;
      FormHolder: TFormDataHolder;
      ParamsHolder: TParamsHolder;
      SearchParams: TGpUrlSearchParams;
      Entry: TFormEntry;
      Enc: string;
    begin
      AResult := TGpJsValue.MakeUndefined;
      Result := True;
      if FDisposed then
        Exit;
      P := MakePromise;
      AResult := TGpJsValue.MakeObject(P);
      Input := ArgAt(AArgs, 0);
      UrlStr := '';
      MethodStr := 'GET';
      BodyBytes := nil;
      HasBody := False;
      Req := Default(TGpJsFetchRequest);
      // input
      if Input.IsString then
        UrlStr := Input.StringValue
      else if DataOf(Input) is TUrlHolder then
        UrlStr := TUrlHolder(DataOf(Input)).Url.Serialize
      else if Input.IsObject then
      begin
        var Pv: TGpJsValue;
        if ObjPropOf(Input, 'url', Pv) then
        begin
          if Pv.IsString then
            UrlStr := Pv.StringValue
          else if DataOf(Pv) is TUrlHolder then
            UrlStr := TUrlHolder(DataOf(Pv)).Url.Serialize
          else if not JsToString(Pv, UrlStr) then
            UrlStr := '';
        end;
        if ObjPropOf(Input, 'method', Pv) and Pv.IsString then
          MethodStr := Pv.StringValue;
        if ObjPropOf(Input, 'headers', Pv) then
          // Fill now, init headers below replace when present.
          FillHeaders(Pv, Req.Headers);
        if ObjPropOf(Input, 'body', Pv) and not Pv.IsNullish then
        begin
          HasBody := True;
          BytesFromValue(Pv, BodyBytes);
        end;
      end
      else if not JsToString(Input, UrlStr) then
        UrlStr := '';
      // init
      if (Length(AArgs) > 1) and ArgAt(AArgs, 1).IsObject and
        TryAsObj(ArgAt(AArgs, 1), InitObj) then
      begin
        var Pv2: TGpJsValue;
        if InitObj.TryGet('method', Pv2) and Pv2.IsString then
          MethodStr := Pv2.StringValue;
        if InitObj.TryGet('headers', Pv2) then
          FillHeaders(Pv2, Req.Headers);
        if InitObj.TryGet('body', Pv2) then
          BodyVal := Pv2
        else
          BodyVal := TGpJsValue.MakeUndefined;
      end
      else
        BodyVal := TGpJsValue.MakeUndefined;
      if not BodyVal.IsNullish then
      begin
        HasBody := True;
        if DataOf(BodyVal) is TFormDataHolder then
        begin
          FormHolder := TFormDataHolder(DataOf(BodyVal));
          SearchParams := TGpUrlSearchParams.Create;
          try
            for Entry in FormHolder.Entries do
              SearchParams.Append(Entry.Name, Entry.Value);
            Enc := SearchParams.Serialize;
          finally
            SearchParams.Free;
          end;
          BodyBytes := TGpTextEncoding.Utf8.Encode(Enc);
          if not Req.Headers.Has('Content-Type') then
            Req.Headers.Add('Content-Type',
              'application/x-www-form-urlencoded');
        end
        else if DataOf(BodyVal) is TParamsHolder then
        begin
          ParamsHolder := TParamsHolder(DataOf(BodyVal));
          BodyBytes := TGpTextEncoding.Utf8.Encode(ParamsHolder.Params.Serialize);
          if not Req.Headers.Has('Content-Type') then
            Req.Headers.Add('Content-Type',
              'application/x-www-form-urlencoded');
        end
        else
          BytesFromValue(BodyVal, BodyBytes);
      end;
      MethodStr := AnsiUpperCase(MethodStr);
      if (MethodStr = 'GET') or (MethodStr = 'HEAD') then
        if HasBody then
          Exit(ThrowNamed('TypeError',
            'Request with GET/HEAD method cannot have body'));
      if MethodStr = '' then
        MethodStr := 'GET';
      if not ResolveHref(UrlStr, Href) then
      begin
        if MakeNamedError('TypeError', 'Invalid URL', ErrVal) then
          P.RejectValue(ErrVal)
        else
          P.RejectValue(TGpJsValue.MakeString('Invalid URL'));
        Exit(True);
      end;
      Req.Url := Href;
      Req.Method := MethodStr;
      Req.Body := BodyBytes;
      if Assigned(FFetchHandler) then
        FillOk := FFetchHandler(Req, Resp)
      else
        FillOk := DefaultFetchSend(Req, Resp);
      if not FillOk then
      begin
        if MakeNamedError('TypeError', 'fetch failed', ErrVal) then
          P.RejectValue(ErrVal)
        else
          P.RejectValue(TGpJsValue.MakeString('fetch failed'));
        Exit(True);
      end;
      RespObj := NewObj(FResponseProto);
      RespHolder := TResponseHolder.Create;
      RespHolder.Status := Resp.Status;
      RespHolder.StatusText := Resp.StatusText;
      RespHolder.UrlStr := Resp.Url;
      if RespHolder.UrlStr = '' then
        RespHolder.UrlStr := Href;
      RespHolder.Headers := Resp.Headers;
      RespHolder.Body := Resp.Body;
      RespObj.SetInternalData(RespHolder);
      P.ResolveValue(TGpJsValue.MakeObject(RespObj));
      Result := True;
    end, 1), True, False, True);

  MirrorGlobal('Headers', TGpJsValue.MakeObject(HeadersCtor),
    True, False, True);
  MirrorGlobal('FormData', TGpJsValue.MakeObject(FormDataCtor),
    True, False, True);
end;

{ ---- MutationObserver ---- }

function TGpJsDomBindingState.RecordToJs(const R: TGpMutationRecord): TGpJsValue;
var
  Obj: IGpJsObject;
  TypeStr: string;
begin
  Obj := NewObj(Builtins.ObjectPrototype);
  case R.MutationType of
    gpMutationChildList: TypeStr := 'childList';
    gpMutationAttributes: TypeStr := 'attributes';
  else
    TypeStr := 'characterData';
  end;
  DefData(Obj, 'type', TGpJsValue.MakeString(TypeStr), True, True, True);
  DefData(Obj, 'target', WrapNode(R.Target), True, True, True);
  DefData(Obj, 'addedNodes', NodeListArray(R.AddedNodes), True, True, True);
  DefData(Obj, 'removedNodes', NodeListArray(R.RemovedNodes), True, True, True);
  DefData(Obj, 'previousSibling', WrapNode(R.PreviousSibling), True, True, True);
  DefData(Obj, 'nextSibling', WrapNode(R.NextSibling), True, True, True);
  if R.MutationType = gpMutationAttributes then
  begin
    DefData(Obj, 'attributeName',
      TGpJsValue.MakeString(R.AttributeName), True, True, True);
    if R.AttributeNamespace = '' then
      DefData(Obj, 'attributeNamespace', TGpJsValue.MakeNull, True, True, True)
    else
      DefData(Obj, 'attributeNamespace',
        TGpJsValue.MakeString(R.AttributeNamespace), True, True, True);
  end
  else
  begin
    DefData(Obj, 'attributeName', TGpJsValue.MakeNull, True, True, True);
    DefData(Obj, 'attributeNamespace', TGpJsValue.MakeNull, True, True, True);
  end;
  if R.HasOldValue then
    DefData(Obj, 'oldValue', TGpJsValue.MakeString(R.OldValue), True, True, True)
  else
    DefData(Obj, 'oldValue', TGpJsValue.MakeNull, True, True, True);
  Result := TGpJsValue.MakeObject(Obj);
end;

function TGpJsDomBindingState.CloneRecordsToJs(
  const ARecords: TGpMutationRecords; const AObserverVal: TGpJsValue): TGpJsValue;
var
  Items: TArray<TGpJsValue>;
  I: Integer;
begin
  SetLength(Items, Length(ARecords));
  for I := 0 to High(ARecords) do
    Items[I] := RecordToJs(ARecords[I]);
  Result := ArrayOf(Items);
end;

procedure TGpJsDomBindingState.BuildObserverType;
var
  ObsCtor: IGpJsObject;

begin
  DefMethod(FMutationObsProto, 'observe',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      H: TObserverHolder;
      Node: TGpNode;
    begin
      AResult := TGpJsValue.MakeUndefined;
      Result := ObserverHolderOf(AThis, H);
      if not Result then
        Exit;
      if not UnwrapNode(ArgAt(AArgs, 0), Node) then
        Exit(ThrowNamed('TypeError', 'observe target is not a Node'));
      H.Observer.Observe(Node, MutationOptionsInit(ArgAt(AArgs, 1)));
    end, 2);

  DefMethod(FMutationObsProto, 'disconnect',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      H: TObserverHolder;
      I, J: Integer;
    begin
      AResult := TGpJsValue.MakeUndefined;
      Result := ObserverHolderOf(AThis, H);
      if not Result then
        Exit;
      H.Observer.Disconnect;
      for I := High(FObservers) downto 0 do
        if FObservers[I].Observer = H.Observer then
        begin
          for J := I to High(FObservers) - 1 do
            FObservers[J] := FObservers[J + 1];
          SetLength(FObservers, Length(FObservers) - 1);
        end;
    end, 0);

  DefMethod(FMutationObsProto, 'takeRecords',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      H: TObserverHolder;
      Records: TGpMutationRecords;
      R: TGpMutationRecord;
      N: TGpNode;
    begin
      AResult := TGpJsValue.MakeUndefined;
      Result := ObserverHolderOf(AThis, H);
      if not Result then
        Exit;
      Records := H.Observer.TakeRecords;
      AResult := CloneRecordsToJs(Records, AThis);
      for R in Records do
      begin
        for N in R.AddedNodes do
          TrackOwnedRoot(N);
        for N in R.RemovedNodes do
          TrackOwnedRoot(N);
      end;
    end, 0);

  ObsCtor := MakeCtor('MutationObserver',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      Cb: TGpJsValue;
      F: TGpJsFunction;
      PascalObs: TGpMutationObserver;
      Holder: TObserverHolder;
      Obj: IGpJsObject;
      WeakRef: TGpWeak<IGpJsObject>;
      Rec: TObserverRec;
      CbVal: TGpJsValue;
    begin
      Rec := Default(TObserverRec);
      AResult := TGpJsValue.MakeUndefined;
      Result := True;
      if FDisposed then
        Exit;
      if not IsConstructThis(AThis, FMutationObsProto) then
        Exit(ThrowNamed('TypeError',
          'MutationObserver constructor cannot be invoked without new'));
      Cb := ArgAt(AArgs, 0);
      if not TryAsFunc(Cb, F) then
        Exit(ThrowNamed('TypeError', 'MutationObserver callback is not callable'));
      CbVal := Cb;
      var ListCb: TGpMutationCallbackList;
      ListCb :=
        procedure(const ARecords: TGpMutationRecords;
          AObserver: TGpMutationObserver)
        var
          RecArr, Res: TGpJsValue;
          Discard: TGpJsValue;
          ObsVal: TGpJsValue;
          W: TGpWeak<IGpJsObject>;
          O: IGpJsObject;
        begin
          if Self.FDisposed then
            Exit;
          ObsVal := TGpJsValue.MakeUndefined;
          if FCache.TryGetValue(AObserver, W) and W.TryGet(O) then
            ObsVal := TGpJsValue.MakeObject(O);
          RecArr := CloneRecordsToJs(ARecords, ObsVal);
          if not TGpJsEvaluator.CallValue(CbVal, ObsVal,
            TArray<TGpJsValue>.Create(RecArr, ObsVal), Res) then
            GpJsTakePendingThrow(Discard);
        end;
      PascalObs := TGpMutationObserver.Create(ListCb, FHeap.EventLoop);
      Holder := TObserverHolder.Create;
      Holder.Observer := PascalObs;
      Holder.Callback := Cb;
      Obj := NewObj(FMutationObsProto);
      Obj.SetInternalData(Holder);
      WeakRef.Reset(Obj);
      FCache.AddOrSetValue(PascalObs, WeakRef);
      Rec.Observer := PascalObs;
      Rec.Callback := Cb;
      SetLength(FObservers, Length(FObservers) + 1);
      FObservers[High(FObservers)] := Rec;
      GpJsGCBarrierValue(Self, Cb);
      AResult := TGpJsValue.MakeObject(Obj);
    end, 1, FMutationObsProto);

  MirrorGlobal('MutationObserver', TGpJsValue.MakeObject(ObsCtor),
    True, False, True);
end;

{ ---- globals / install ---- }

procedure TGpJsDomBindingState.MirrorGlobal(const AName: string;
  const AValue: TGpJsValue; const AWritable, AEnumerable,
  AConfigurable: Boolean);
var
  GO: IGpJsObject;
begin
  if FRealm = nil then
    Exit;
  if FRealm.GlobalScope <> nil then
    FRealm.GlobalScope.Define(AName, AValue);
  if TryAsObj(TGpJsValue.MakeObject(FRealm.GlobalObject), GO) then
    GO.DefineOwnProperty(AName, AValue, AWritable, AEnumerable, AConfigurable);
end;

procedure TGpJsDomBindingState.InstallGlobals;
var
  GO: IGpJsObject;
  DocVal: TGpJsValue;
  IllegalCtor: TGpJsNativeFunc;
  Name: string;
  CtorObj: IGpJsObject;

  function Illegal(const AWhat: string): TGpJsNativeFunc;
  var
    W: string;
  begin
    W := AWhat;
    Result := function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    begin
      AResult := TGpJsValue.MakeUndefined;
      Result := ThrowNamed('TypeError', W + ' constructor is illegal');
    end;
  end;

  function WindowHostMethod(const AName: string): TGpJsNativeFunc;
  begin
    Result := function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      MessageText, DefaultValue, Value: string;
      PageWindow: TGpWindow;
    begin
      AResult := TGpJsValue.MakeUndefined;
      if FDisposed then
        Exit(True);
      if (AName <> 'print') and (Length(AArgs) > 0) and
        not JsToString(AArgs[0], MessageText) then
        Exit(False);
      if (AName = 'prompt') and (Length(AArgs) > 1) and
        not JsToString(AArgs[1], DefaultValue) then
        Exit(False);
      if FDisposed or (FDocument = nil) then
        Exit(True);
      if not (FDocument.WindowTarget is TGpWindow) then
        Exit(True);
      PageWindow := TGpWindow(FDocument.WindowTarget);
      try
        if AName = 'alert' then
          PageWindow.Alert(MessageText)
        else if AName = 'confirm' then
          AResult := TGpJsValue.MakeBoolean(PageWindow.Confirm(MessageText))
        else if AName = 'prompt' then
        begin
          AResult := TGpJsValue.MakeNull;
          if PageWindow.TryPrompt(MessageText, DefaultValue, Value) then
            AResult := TGpJsValue.MakeString(Value);
        end
        else
          PageWindow.Print;
      except
        on E: Exception do
          Exit(ThrowNamed('Error', E.Message));
      end;
      Result := True;
    end;
  end;

begin
  GO := FRealm.GlobalObject;
  // Window event-target methods live on the global object itself;
  // ResolveTarget recognizes the global object as window. Mirror
  // them into the global scope so bare addEventListener() resolves.
  BuildEventTargetMethods(GO);
  if FRealm.GlobalScope <> nil then
  begin
    var MV: TGpJsValue;
    for Name in ['addEventListener', 'removeEventListener',
      'dispatchEvent'] do
      if GO.TryGet(Name, MV) then
        FRealm.GlobalScope.Define(Name, MV);
  end;

  DocVal := WrapNodeInternal(FDocument);
  MirrorGlobal('document', DocVal, True, False, True);
  MirrorGlobal('navigator', TGpJsValue.MakeObject(FNavigatorObj),
    True, False, True);
  MirrorGlobal('location', TGpJsValue.MakeObject(FLocationObj),
    True, False, True);
  MirrorGlobal('history', TGpJsValue.MakeObject(FHistoryObj),
    True, False, True);
  MirrorGlobal('customElements', TGpJsValue.MakeObject(FCustomElObj),
    True, False, True);
  // Step 53: console object (host sink via ConsoleProc; silent without).
  FConsoleObj := NewObj(Builtins.ObjectPrototype);
  DefMethod(FConsoleObj, 'log', ConsoleMethodFor('log'), 0);
  DefMethod(FConsoleObj, 'info', ConsoleMethodFor('info'), 0);
  DefMethod(FConsoleObj, 'debug', ConsoleMethodFor('debug'), 0);
  DefMethod(FConsoleObj, 'warn', ConsoleMethodFor('warn'), 0);
  DefMethod(FConsoleObj, 'error', ConsoleMethodFor('error'), 0);
  MirrorGlobal('console', TGpJsValue.MakeObject(FConsoleObj),
    True, False, True);

  MirrorGlobal('window', TGpJsValue.MakeObject(FRealm.GlobalObject),
    True, False, True);
  MirrorGlobal('self', TGpJsValue.MakeObject(FRealm.GlobalObject),
    True, False, True);

  if (FDocument <> nil) and (FDocument.WindowTarget is TGpWindow) then
  begin
    MirrorGlobal('alert', NativeVal('alert', WindowHostMethod('alert'), 0), True, False, True);
    MirrorGlobal('confirm', NativeVal('confirm', WindowHostMethod('confirm'), 0), True, False, True);
    MirrorGlobal('prompt', NativeVal('prompt', WindowHostMethod('prompt'), 0), True, False, True);
    MirrorGlobal('print', NativeVal('print', WindowHostMethod('print'), 0), True, False, True);
  end;

  DefData(GO, 'document', DocVal, True, False, True);

  // matchMedia + MediaQueryList members
  DefGetter(FMqlProto, 'media',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    begin
      AResult := TGpJsValue.MakeUndefined;
      Result := True;
      if FDisposed then
        Exit;
      if DataOf(AThis) is TMqlHolder then
        AResult := TGpJsValue.MakeString(TMqlHolder(DataOf(AThis)).Query)
      else
        Result := ThrowNamed('TypeError', 'Illegal invocation');
    end);
  DefGetter(FMqlProto, 'matches',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      H: TMqlHolder;
      M: TGpMediaQueryList;
    begin
      AResult := TGpJsValue.MakeBoolean(False);
      Result := True;
      if FDisposed then
        Exit;
      if DataOf(AThis) is TMqlHolder then
      begin
        H := TMqlHolder(DataOf(AThis));
        M := TGpCss.MatchMedia(H.Query, FMediaContext);
        AResult := TGpJsValue.MakeBoolean(M.Matches);
      end
      else
        Result := ThrowNamed('TypeError', 'Illegal invocation');
    end);
  DefData(GO, 'matchMedia', NativeVal('matchMedia',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      Q: string;
      M: TGpMediaQueryList;
      Obj: IGpJsObject;
      H: TMqlHolder;
    begin
      AResult := TGpJsValue.MakeUndefined;
      Result := True;
      if FDisposed then
        Exit;
      if not JsToString(ArgAt(AArgs, 0), Q) then
        Exit(False);
      M := TGpCss.MatchMedia(Q, FMediaContext);
      Obj := NewObj(FMqlProto);
      H := TMqlHolder.Create;
      H.Query := M.Media;
      Obj.SetInternalData(H);
      AResult := TGpJsValue.MakeObject(Obj);
    end, 1), True, False, True);
  if FRealm.GlobalScope <> nil then
  begin
    var MM: TGpJsValue;
    if TryAsObj(TGpJsValue.MakeObject(FRealm.GlobalObject), GO) and
      GO.TryGet('matchMedia', MM) then
      FRealm.GlobalScope.Define('matchMedia', MM);
  end;

  // Interface constructors (staged illegal where noted)
  IllegalCtor := Illegal('Node');
  CtorObj := MakeCtor('Node', IllegalCtor, 0, FNodeProto);
  MirrorGlobal('Node', TGpJsValue.MakeObject(CtorObj), True, False, True);
  CtorObj := MakeCtor('Element', Illegal('Element'), 0, FElementProto);
  MirrorGlobal('Element', TGpJsValue.MakeObject(CtorObj), True, False, True);
  CtorObj := MakeCtor('HTMLElement', Illegal('HTMLElement'), 0,
    FHTMLElementProto);
  MirrorGlobal('HTMLElement', TGpJsValue.MakeObject(CtorObj),
    True, False, True);
  CtorObj := MakeCtor('MathMLElement', Illegal('MathMLElement'), 0, FMathMLElementProto);
  var ElementCtor: TGpJsValue;
  var ElementCtorObj: IGpJsObject;
  if FElementProto.TryGetOwnValue('constructor', ElementCtor) and TryAsObj(ElementCtor, ElementCtorObj) then
    CtorObj.TrySetPrototype(ElementCtorObj);
  MirrorGlobal('MathMLElement', TGpJsValue.MakeObject(CtorObj), True, False, True);
  for var Svg in FSvgPrototypes do
  begin
    CtorObj := MakeCtor(Svg.Key, Illegal(Svg.Key), 0, Svg.Value);
    MirrorGlobal(Svg.Key, TGpJsValue.MakeObject(CtorObj), True, False, True);
  end;
  for var Svg in FSvgPrototypes do
  begin
    var ChildCtor, ParentCtor: TGpJsValue;
    var Parent := Svg.Value.Prototype;
    if (Parent <> nil) and Parent.TryGetOwnValue('constructor', ParentCtor) and
      Svg.Value.TryGetOwnValue('constructor', ChildCtor) and TryAsObj(ChildCtor, CtorObj) then
    begin
      var ParentObj: IGpJsObject;
      if (Svg.Key <> 'SVGAnimatedString') and TryAsObj(ParentCtor, ParentObj) then
        CtorObj.TrySetPrototype(ParentObj);
    end;
  end;
  CtorObj := MakeCtor('Document', Illegal('Document'), 0, FDocumentProto);
  MirrorGlobal('Document', TGpJsValue.MakeObject(CtorObj), True, False, True);

  CtorObj := MakeCtor('EventTarget',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      Obj: IGpJsObject;
      H: TEventTargetHolder;
    begin
      AResult := TGpJsValue.MakeUndefined;
      Result := True;
      if FDisposed then
        Exit;
      if not IsConstructThis(AThis, FEventTargetProto) then
        Exit(ThrowNamed('TypeError',
          'EventTarget constructor cannot be invoked without new'));
      if not TryAsObj(AThis, Obj) then
        Exit(ThrowNamed('TypeError', 'Illegal invocation'));
      H := TEventTargetHolder.Create;
      H.Target := TGpEventTarget.Create;
      H.Owned := True;
      Obj.SetInternalData(H);
    end, 0, FEventTargetProto);
  MirrorGlobal('EventTarget', TGpJsValue.MakeObject(CtorObj),
    True, False, True);

  CtorObj := MakeCtor('Event',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      Obj: IGpJsObject;
      H: TEventHolder;
      TypeStr: string;
      Init: TGpEventInit;
    begin
      AResult := TGpJsValue.MakeUndefined;
      Result := True;
      if FDisposed then
        Exit;
      if not IsConstructThis(AThis, FEventProto) then
        Exit(ThrowNamed('TypeError',
          'Event constructor cannot be invoked without new'));
      if Length(AArgs) = 0 then
        Exit(ThrowNamed('TypeError', 'Event type is required'));
      if not JsToString(ArgAt(AArgs, 0), TypeStr) then
        Exit(False);
      if not TryAsObj(AThis, Obj) then
        Exit(ThrowNamed('TypeError', 'Illegal invocation'));
      Init := TGpEventInit.Default;
      if Length(AArgs) > 1 then
      begin
        Init.Bubbles := ObjBoolProp(ArgAt(AArgs, 1), 'bubbles', False);
        Init.Cancelable := ObjBoolProp(ArgAt(AArgs, 1), 'cancelable', False);
        Init.Composed := ObjBoolProp(ArgAt(AArgs, 1), 'composed', False);
      end;
      H := TEventHolder.Create;
      H.Event := TGpEvent.Create(TypeStr, Init);
      H.Owned := True;
      Obj.SetInternalData(H);
    end, 1, FEventProto);
  MirrorGlobal('Event', TGpJsValue.MakeObject(CtorObj), True, False, True);

  CtorObj := MakeCtor('CustomEvent',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      Obj: IGpJsObject;
      H: TEventHolder;
      TypeStr: string;
      Bubbles, Cancelable: Boolean;
      DetailVal: TGpJsValue;
    begin
      AResult := TGpJsValue.MakeUndefined;
      Result := True;
      if FDisposed then
        Exit;
      if not IsConstructThis(AThis, FCustomEventProto) then
        Exit(ThrowNamed('TypeError',
          'CustomEvent constructor cannot be invoked without new'));
      if Length(AArgs) = 0 then
        Exit(ThrowNamed('TypeError', 'CustomEvent type is required'));
      if not JsToString(ArgAt(AArgs, 0), TypeStr) then
        Exit(False);
      if not TryAsObj(AThis, Obj) then
        Exit(ThrowNamed('TypeError', 'Illegal invocation'));
      Bubbles := False;
      Cancelable := False;
      DetailVal := TGpJsValue.MakeNull;
      if Length(AArgs) > 1 then
      begin
        Bubbles := ObjBoolProp(ArgAt(AArgs, 1), 'bubbles', False);
        Cancelable := ObjBoolProp(ArgAt(AArgs, 1), 'cancelable', False);
        // Read the option even though composed dispatch isn't used here yet.
        ObjBoolProp(ArgAt(AArgs, 1), 'composed', False);
        if ObjPropOf(ArgAt(AArgs, 1), 'detail', DetailVal) then
          DetailVal := DetailVal
        else
          DetailVal := TGpJsValue.MakeNull;
      end;
      H := TEventHolder.Create;
      H.Event := TGpCustomEvent.Create(TypeStr, nil, Bubbles, Cancelable);
      H.Owned := True;
      H.Detail := DetailVal;
      H.HasDetail := True;
      GpJsGCBarrierValue(Self, DetailVal);
      Obj.SetInternalData(H);
    end, 1, FCustomEventProto);
  MirrorGlobal('CustomEvent', TGpJsValue.MakeObject(CtorObj),
    True, False, True);

  Name := '';
end;

procedure TGpJsDomBindingState.Install;
var
  PrevHeap: TGpJsGCHeap;
begin
  if FDisposed then
    Exit;
  PrevHeap := GpJsPushGCHeap(FHeap);
  try
    BuildPrototypes;
    BuildUrlTypes;
    BuildTextTypes;
    BuildFetchTypes;
    BuildObserverType;
    BuildSingletons;
    InstallGlobals;
    // Step 50: the load pipeline runs parser-inserted scripts through
    // this document's executor (captures this state; cleared on Shutdown).
    if FDocument <> nil then
      GpSetDocumentScriptExecutor(FDocument,
        function(ADoc: TGpDocument; const ASource, ABaseUrl: string): TGpScriptResult
        begin
          Result := ExecuteScriptSource(ASource);
        end);
  finally
    GpJsPopGCHeap(PrevHeap);
  end;
end;

{ ---- TGpJsDomBindings ---- }

constructor TGpJsDomBindings.Create(const ARealm: TGpJsRealm;
  ADocument: TGpDocument; const AFetchHandler: TGpJsFetchHandler);
begin
  inherited Create;
  FState := TGpJsDomBindingState.Create(ARealm, ADocument, AFetchHandler);
end;

destructor TGpJsDomBindings.Destroy;
begin
  Shutdown;
  FState := nil;
  inherited Destroy;
end;

procedure TGpJsDomBindings.Install;
begin
  if FInstalled then
    Exit;
  FInstalled := True;
  TGpJsDomBindingState(FState as TGpJsDomBindingState).Install;
end;

procedure TGpJsDomBindings.Shutdown;
begin
  if FState <> nil then
    TGpJsDomBindingState(FState as TGpJsDomBindingState).Shutdown;
end;

function TGpJsDomBindings.WrapNode(ANode: TGpNode): TGpJsValue;
begin
  Result := TGpJsDomBindingState(FState as TGpJsDomBindingState).WrapNode(ANode);
end;

function TGpJsDomBindings.WrapEventTarget(ATarget: TObject): TGpJsValue;
begin
  Result := TGpJsDomBindingState(FState as TGpJsDomBindingState).WrapTargetObj(ATarget);
end;

function TGpJsDomBindings.WrapEvent(AEvent: TObject): TGpJsValue;
begin
  Result := TGpJsDomBindingState(FState as TGpJsDomBindingState).WrapEventPub(AEvent);
end;

function TGpJsDomBindings.GetMediaContext: TGpMediaContext;
begin
  Result := TGpJsDomBindingState(FState as TGpJsDomBindingState).MediaContext;
end;

procedure TGpJsDomBindings.SetMediaContext(const AValue: TGpMediaContext);
begin
  TGpJsDomBindingState(FState as TGpJsDomBindingState).MediaContext := AValue;
end;

function TGpJsDomBindings.RunScript(const ASource: string): TGpJsEvalResult;
begin
  Result := TGpJsDomBindingState(FState as TGpJsDomBindingState).RunScriptSource(ASource);
end;

function TGpJsDomBindings.GetConsoleProc: TGpJsConsoleProc;
begin
  Result := TGpJsDomBindingState(FState as TGpJsDomBindingState).ConsoleProc;
end;

procedure TGpJsDomBindings.SetConsoleProc(const AValue: TGpJsConsoleProc);
begin
  TGpJsDomBindingState(FState as TGpJsDomBindingState).ConsoleProc := AValue;
end;

{ ---- TGpJsDocumentScripts (50) ---- }

constructor TGpJsDocumentScripts.Create(const AFetchHandler: TGpJsFetchHandler = nil);
begin
  inherited Create;
  FFetchHandler := AFetchHandler;
end;

destructor TGpJsDocumentScripts.Destroy;
begin
  Shutdown;
  inherited Destroy;
end;

procedure TGpJsDocumentScripts.Shutdown;
begin
  FreeAndNil(FBindings);
  FreeAndNil(FRealm);
  FDocument := nil;
end;

procedure TGpJsDocumentScripts.ReleaseDocument(ADocument: TGpDocument);
begin
  if FDocument = ADocument then
    Shutdown;
end;

procedure TGpJsDocumentScripts.SetConsoleProc(const AValue: TGpJsConsoleProc);
begin
  FConsoleProc := AValue;
  if FBindings <> nil then
    FBindings.ConsoleProc := AValue;
end;

function TGpJsDocumentScripts.ExecuteScript(ADocument: TGpDocument;
  const ASource, ABaseUrl: string): TGpScriptResult;
var
  R: TGpJsEvalResult;
begin
  R := RunScript(ADocument, ASource);
  Result.Ok := R.IsOk;
  if R.IsOk then
    Result.ErrorMessage := ''
  else
    Result.ErrorMessage := R.Error.Message;
end;

procedure TGpJsDocumentScripts.InstallOn(AContext: TGpBrowsingContext);
begin
  if AContext = nil then
    Exit;
  AContext.SetScriptExecutor(
    function(ADoc: TGpDocument; const ASource, ABaseUrl: string): TGpScriptResult
    begin
      Result := ExecuteScript(ADoc, ASource, ABaseUrl);
    end);
end;

function TGpJsDocumentScripts.RunScript(ADocument: TGpDocument;
  const ASource: string): TGpJsEvalResult;
begin
  if ADocument = nil then
    Exit(TGpJsEvalResult.Err(TGpJsError.Create(gpJsErrorUnsupported,
      'script execution with no document', 0, 0, 0, 0)));
  if ADocument <> FDocument then
  begin
    // New document: retire the old realm/bindings first (bindings
    // contract: freed before their document; the old document itself
    // is retained by browsing-context history and outlives them here).
    Shutdown;
    FDocument := ADocument;
    FRealm := TGpJsRealm.Create;
    FBindings := TGpJsDomBindings.Create(FRealm, ADocument, FFetchHandler);
    FBindings.ConsoleProc := FConsoleProc;
    FBindings.Install;
  end;
  Result := FBindings.RunScript(ASource);
end;

end.

