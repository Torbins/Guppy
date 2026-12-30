{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

// Gp.BrowsingContext - browsing contexts, navigation and session history
// (plan step 49). A TGpBrowsingContext owns a session-history list of
// entries; every entry that loaded a document owns that TGpDocument until
// the entry is truncated/replaced or the context is destroyed, so history
// traversal restores documents without reloading (bfcache-like). Fragment-
// only navigations and same-document pushState entries share the current
// document instead of loading a new one.
//
// Navigation schemes: about:blank/srcdoc (synthesized), data:/file:/
// http(s):/blob: through TGpLoader (step 20; file: stays behind the
// loader's deny-by-default root policy), javascript: only through the
// embedder JavascriptHandler (blocked by default - the core has no JS
// execution in this unit). HTML essences are parsed into documents;
// other text essences render as escaped text; binary essences produce an
// empty document (download/viewer staging is step 50+).
//
// Ownership: a context owns its child (iframe/frame) contexts and the
// popups it spawns via target=_blank/window.open; returned child/spawned
// contexts are borrowed and must not be freed by the caller.
// Documents handed out (Document, Navigate results,
// history entries) are non-owning views tied to entry lifetime.
// Traversal fires popstate and fragment changes fire hashchange on the
// document's window event target.
//
// Load pipeline (step 50): full navigations are chunk-fed through
// TGpLoader.LoadChunked with an incremental UTF-8 decoder; when a
// ProgressCallback is installed, each chunk reparses the accumulated
// prefix into a snapshot document for progressive paint (token-level
// resumable tree construction remains staged; the final document is
// authoritative and identical). After commit, the pipeline loads
// <link rel=stylesheet> sheets (before scripts), forces <style> sheets,
// executes parser-inserted scripts in blocking -> async -> defer order
// through the document script executor (Gp.Dom seam; the JS bindings
// install a realm executor), and fires readystatechange (loading ->
// interactive -> complete), DOMContentLoaded and load/pageshow.
// Navigating away fires cancelable beforeunload (prevents the navigation
// when canceled) then pagehide/unload on the old document; history
// traversal fires pagehide/pageshow with persisted=True. Deviations:
// scripts run after the full parse rather than parser-blocking at their
// parse point (document.write is unsupported), module scripts are
// skipped, and snapshot decoding assumes UTF-8.

unit Gp.BrowsingContext;

{$ALIGN 8}
{$MINENUMSIZE 4}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

interface

uses
  System.SysUtils, System.Generics.Collections,
  Gp.Base, Gp.Url, Gp.Loader, Gp.Dom, Gp.Dom.HtmlElements, Gp.Events,
  Gp.TextEncoding, Gp.Window, Gp.Viewport;

const
  GpBrowsingContextUnitVersion = 1;

  // Script classes for the load pipeline's ordered execution (50).
  GpScriptBlocking = 0;
  GpScriptAsync = 1;
  GpScriptDefer = 2;

type
  TGpNavErrorCode = (gpNavErrNone, gpNavErrInvalidUrl, gpNavErrUnsupportedScheme,
    gpNavErrBlocked, gpNavErrLoadFailed, gpNavErrCrossOrigin, gpNavErrNoHistoryEntry);

  TGpNavError = record
    Code: TGpNavErrorCode;
    Message: string;
    { TGpLoader error code (GpLoad*) when Code = gpNavErrLoadFailed. }
    LoadCode: Integer;
    class function Create(const ACode: TGpNavErrorCode; const AMessage: string;
      const ALoadCode: Integer = 0): TGpNavError; static;
  end;

  { Ok value is the context's current document after the navigation. }
  TGpNavResult = TGpResult<TGpDocument, TGpNavError>;

  TGpNavigationOptions = record
    Target: string;          // ''/_self/_parent/_top/_blank/named
    Referrer: string;        // recorded on the new document
    UseSourceReferrer: Boolean; // True (Default): '' Referrer = source URL;
                                // False: keep Referrer exactly (noreferrer)
    ReplaceCurrent: Boolean; // replace the current entry instead of pushing
    Method: string;          // form submission method (51); '' = GET
    Body: string;            // urlencoded form body (51); POST bodies are
                             // carried but not yet sent (loader is GET-only)
    class function Default: TGpNavigationOptions; static;
  end;

  TGpJavascriptResult = record
    Ok: Boolean;
    Text: string;        // non-empty: parsed as the replacement document
    ErrorMessage: string;
  end;

  TGpBrowsingContext = class;

  { Embedder javascript: handler. Receives the percent-decoded script and
    the target context; must not raise (raises become a blocked result). }
  TGpJavascriptHandler = reference to function(const AScript: string;
    AContext: TGpBrowsingContext): TGpJavascriptResult;

  { Snapshot view of one session-history entry. Document is non-owning. }
  TGpHistoryEntry = record
    Url: string;
    Title: string;
    Document: TGpDocument;
    State: TObject; // borrowed pushState/replaceState state; never freed
  end;

  TGpLoadPhase = (gpLoadPhaseLoading, gpLoadPhaseParsed,
    gpLoadPhaseInteractive, gpLoadPhaseComplete);

  { Load-pipeline progress (50). ADocument is the current (or snapshot)
    document; Loading snapshots exist only during the callback. Must not
    raise (raises are swallowed). ABytesTotal is -1 while streaming. }
  TGpLoadProgressProc = reference to procedure(AContext: TGpBrowsingContext;
    ADocument: TGpDocument; APhase: TGpLoadPhase;
    ABytesDone, ABytesTotal: Int64);
  TGpContextDocumentEvent = procedure(ADocument: TGpDocument) of object;
  TGpFrameChangeEvent = procedure of object;
  TGpNewWindowRequest = reference to function(const AUrl, ATarget,
    AFeatures: string): Boolean;

  TGpBrowsingContext = class
  strict private
    type
      { Start from Default(TEntry) and assign the fields you need: TObject
        fields are unmanaged pointers the compiler does NOT zero for record
        locals, so any field you skip keeps stack garbage. }
      TEntry = record
        Url: string;
        Key: string;         // unique session-history entry key (Navigation API)
        Doc: TGpDocument;   // owned iff DocOwned
        DocOwned: Boolean;
        State: TObject;     // borrowed history state; never freed here
      end;
      TResourceFetch = class
      private
        FLoader: TGpLoader;
        FUrls: TList<string>;
        FIndices: TDictionary<string, Integer>;
        FBatch: TGpLoadBatch;
        FCancellation: TGpCancellation;
      public
        constructor Create(ALoader: TGpLoader);
        destructor Destroy; override;
        procedure Add(const AUrl: string);
        procedure Start;
        procedure Finish;
        function TryLoad(const AUrl: string; out AResult: TGpLoadResult): Boolean;
        function Load(const AUrl: string): TGpLoadResult;
      end;
    var
      FLoader: TGpLoader;
      FOwnLoader: Boolean;
      FEntries: TList<TEntry>;
      FIndex: Integer;
      FName: string;
      FParent: TGpBrowsingContext;   // non-owning
      FOpener: TGpBrowsingContext;   // non-owning; nil for noopener/roots
      FChildren: TList<TGpBrowsingContext>;  // owned (iframe/frame)
      FSpawned: TList<TGpBrowsingContext>;   // owned (window.open/_blank)
      FFrameElement: TGpElement;     // non-owning; nil for non-frame contexts
      FFrameOwner: TGpDocument;      // owned by the parent's history
      FFrameViewport: TGpViewport;   // owned, created when the frame is displayed
      FOnFrameChange: TGpFrameChangeEvent;
      FSandbox: string;              // raw sandbox attribute; enforcement is 57
      FDataNavigationAllowed: Boolean;
      FJavascriptHandler: TGpJavascriptHandler;
      FScriptExecutor: TGpScriptExecutor; // copied onto owned documents (50)
      FProgressCallback: TGpLoadProgressProc;
      FOnDocumentChange, FOnDocumentRelease: TGpContextDocumentEvent;
      FOnNewWindowRequest: TGpNewWindowRequest;
      FLoadChunkSize: Integer;
      FInheritedOrigin: TGpUrlOrigin;
      FHasInheritedOrigin: Boolean;
    function GetDocument: TGpDocument;
    function GetWindow: TGpWindow;
    function GetUrl: string;
    function GetTitle: string;
    function GetTop: TGpBrowsingContext;
    function GetOrigin: TGpUrlOrigin;
    function CurrentEntry: TEntry;
    procedure AttachDocument(ADocument: TGpDocument);
    procedure DetachDocument(ADocument: TGpDocument);
    procedure HandleDocumentRequest(const ARequest: TGpNavigationRequest);
    function ResolveInputUrl(const AInput: string; out AUrl: TGpUrl): Boolean;
    function RequestNewWindow(const AUrl, ATarget, AFeatures: string): Boolean;
    function NavigateResolved(const AResolved: TGpUrl;
      const AOptions: TGpNavigationOptions): TGpNavResult;
    function NavigateJavascript(const AResolved: TGpUrl;
      const AOptions: TGpNavigationOptions): TGpNavResult;
    function BuildDocument(const AResource: TGpResource): TGpDocument;
    function Spawn(const AName: string; AOpener: TGpBrowsingContext): TGpBrowsingContext;
    function FindInTree(const AName: string): TGpBrowsingContext;
    procedure FreeEntryDoc(const AEntry: TEntry);
    procedure TruncateForward;
    procedure CommitDocument(ADocument: TGpDocument; const AUrl: string;
      AReplace: Boolean);
    procedure UpdateFrameContent;
    procedure NotifyFrameChange;
    procedure ReleaseFrameViewport;
    function IsFrameIn(ADocument: TGpDocument): Boolean;
    procedure InstallFrameHook;
    procedure LoadFrameSource(const ASource: string; ASrcDoc: Boolean);
    procedure FirePopState(ADocument: TGpDocument);
    procedure FireHashChange(ADocument: TGpDocument; const AOldUrl, ANewUrl: string);
    // Load pipeline (50).
    procedure NotifyProgress(ADocument: TGpDocument; APhase: TGpLoadPhase;
      ABytesDone, ABytesTotal: Int64);
    procedure FireReadyStateChange(ADocument: TGpDocument);
    procedure SetReadyState(ADocument: TGpDocument; AState: TGpReadyState);
    procedure FireDOMContentLoaded(ADocument: TGpDocument);
    procedure FireWindowEvent(ADocument: TGpDocument; const AType: string);
    procedure FirePageShow(ADocument: TGpDocument; APersisted: Boolean);
    procedure FirePageHide(ADocument: TGpDocument; APersisted: Boolean);
    function BeforeUnloadCancelled(ADocument: TGpDocument): Boolean;
    procedure PrefetchResources(ADocument: TGpDocument; AFetch: TResourceFetch);
    procedure LoadStylesheets(ADocument: TGpDocument; AFetch: TResourceFetch);
    procedure LoadImages(ADocument: TGpDocument; AFetch: TResourceFetch = nil);
    procedure ExecuteScripts(ADocument: TGpDocument; AClass: Integer; AFetch: TResourceFetch);
    procedure RunLoadPipeline(ADocument: TGpDocument);
    function ScriptingEnabled: Boolean;
  public
    { ALoader nil = this context owns a fresh TGpLoader; otherwise the
      loader is borrowed (children/popups share it and never free it). }
    constructor Create(const ALoader: TGpLoader = nil);
    destructor Destroy; override;
    { Full navigation. AUrl is resolved against the current URL; the
      target (options) context then loads it. On failure the current
      document and history are unchanged. }
    function Navigate(const AUrl: string): TGpNavResult; overload;
    function Navigate(const AUrl: string; const AOptions: TGpNavigationOptions): TGpNavResult; overload;
    { Reloads the current entry URL, replacing its document. }
    function Reload: TGpNavResult;
    { Loads an in-memory HTML string as a new entry at ABaseUrl (53;
      '' = about:blank), running the full load pipeline. }
    function LoadHtmlDocument(const AHtml: string; const ABaseUrl: string = ''): TGpNavResult;
    { Session-history traversal; restores the entry's document and fires
      popstate on its window target. Go(0) reloads. False when out of range. }
    function Go(const ADelta: Integer): Boolean;
    function Back: Boolean;
    function Forward: Boolean;
    function CanGoBack: Boolean;
    function CanGoForward: Boolean;
    function HistoryLength: Integer;
    function HistoryIndex: Integer;
    function Entry(AIndex: Integer): TGpHistoryEntry;
    { Same-document history mutations for the JS layer (step 46): push a
      new entry sharing the current document, or rewrite the current
      entry's URL. Cross-origin URLs are rejected. AState replaces the
      entry's borrowed state (nil = null state). }
    function PushSameDocumentEntry(const AUrl: string;
      const AState: TObject = nil): TGpNavResult;
    function ReplaceCurrentEntryUrl(const AUrl: string;
      const AState: TObject = nil): TGpNavResult;
    { Chooses the target context for ATarget, creating it for _blank and
      unknown names (spawned contexts are owned by this context). }
    function ResolveTarget(const ATarget: string): TGpBrowsingContext;
    { window.open: ''/missing URL opens about:blank; named targets reuse
      an existing related context; noopener/noreferrer features sever
      the opener (and referrer for noreferrer). Returns the target
      context (borrowed, owned here or by the opener chain). }
    function OpenWindow(const AUrl: string = ''; const ATarget: string = '';
      const AFeatures: string = ''): TGpBrowsingContext;
    function FindByName(const AName: string): TGpBrowsingContext;
    { Creates (or returns) the child context for a frame element.
      The child is owned by this context. }
    function CreateChildForFrame(AFrameElement: TGpElement): TGpBrowsingContext;
    { Reconciles child contexts with the current document's iframe/frame
      elements: creates contexts for new frames, loads their sources,
      and frees contexts whose frame left the document. }
    procedure SyncFrames;
    function FrameViewport(AWidth, AHeight: Double): TGpViewport;
    property OnFrameChange: TGpFrameChangeEvent read FOnFrameChange write FOnFrameChange;
    function OriginString: string;
    { True when both origins are non-opaque and equal; opaque origins are
      only same-origin with themselves (the identical context). }
    function IsSameOriginWith(AOther: TGpBrowsingContext): Boolean;
    function IsSameOriginUrl(const AUrl: string): Boolean;
    class function IsSameOrigin(const ALeft, ARight: TGpUrlOrigin): Boolean; static;
    { Non-owning snapshot arrays (context-owned objects). }
    function Children: TArray<TGpBrowsingContext>;
    function Spawned: TArray<TGpBrowsingContext>;
    property Document: TGpDocument read GetDocument;
    property Window: TGpWindow read GetWindow;
    property Url: string read GetUrl;
    property Title: string read GetTitle;
    property &Name: string read FName write FName;
    property Parent: TGpBrowsingContext read FParent;
    property Top: TGpBrowsingContext read GetTop;
    property Opener: TGpBrowsingContext read FOpener;
    property FrameElement: TGpElement read FFrameElement;
    property Sandbox: string read FSandbox;
    property Origin: TGpUrlOrigin read GetOrigin;
    property Loader: TGpLoader read FLoader;
    property DataNavigationAllowed: Boolean read FDataNavigationAllowed write FDataNavigationAllowed;
    property JavascriptHandler: TGpJavascriptHandler read FJavascriptHandler write FJavascriptHandler;
    { Script executor installed on every document this context loads
      (50). Set via SetScriptExecutor (direct-argument form) or the
      property; nil = scripts are not executed during load. }
    property ScriptExecutor: TGpScriptExecutor read FScriptExecutor write FScriptExecutor;
    procedure SetScriptExecutor(const AExecutor: TGpScriptExecutor);
    { Progressive-paint progress callback (50); nil = no snapshots. }
    property ProgressCallback: TGpLoadProgressProc read FProgressCallback write FProgressCallback;
    property OnDocumentChange: TGpContextDocumentEvent read FOnDocumentChange write FOnDocumentChange;
    property OnDocumentRelease: TGpContextDocumentEvent read FOnDocumentRelease write FOnDocumentRelease;
    { Returning True means the host took responsibility for the fresh target. }
    property OnNewWindowRequest: TGpNewWindowRequest read FOnNewWindowRequest write FOnNewWindowRequest;
    { Chunk size for LoadChunked snapshot delivery (50); default 65536. }
    property LoadChunkSize: Integer read FLoadChunkSize write FLoadChunkSize;
  end;

implementation

uses
  System.Variants, System.Win.ComObj, Winapi.ActiveX;

{ ---- helpers ---- }

{ Unique session-history entry keys (Navigation API): a unit-level counter
  keeps keys unique across every context in the process, which satisfies
  the per-session uniqueness contract as a superset. }
var
  GpNextEntryKey: Integer = 0;

function NextEntryKey: string;
begin
  Result := 'gpnav-' + IntToStr(GpNextEntryKey);
  Inc(GpNextEntryKey);
end;

function StripFragment(const AUrl: string): string;
var
  P: Integer;
begin
  P := Pos('#', AUrl);
  if P > 0 then
    Result := Copy(AUrl, 1, P - 1)
  else
    Result := AUrl;
end;

function EscapeText(const S: string): string;
begin
  Result := StringReplace(S, '&', '&amp;', [rfReplaceAll]);
  Result := StringReplace(Result, '<', '&lt;', [rfReplaceAll]);
  Result := StringReplace(Result, '>', '&gt;', [rfReplaceAll]);
end;

function OriginOfUrl(const AUrl: TGpUrl; const AInherited: TGpUrlOrigin;
  AHasInherited: Boolean): TGpUrlOrigin;
var
  Inner: TGpUrl;
begin
  Result := TGpUrlOrigin.OpaqueOrigin;
  case AUrl.SchemeKind of
    gpUrlSchemeHttp, gpUrlSchemeHttps, gpUrlSchemeFtp, gpUrlSchemeWs, gpUrlSchemeWss:
      Result := AUrl.Origin;
    gpUrlSchemeBlob:
      begin
        // blob:<inner URL> carries the inner URL's origin.
        if TGpUrl.TryParse(AUrl.Opaque, Inner) then
          Result := OriginOfUrl(Inner, AInherited, AHasInherited);
      end;
    gpUrlSchemeAbout:
      begin
        if (AUrl.Opaque = 'blank') or (AUrl.Opaque = 'srcdoc') then
        begin
          if AHasInherited then
            Result := AInherited;
        end;
      end;
  end;
end;

class function TGpNavError.Create(const ACode: TGpNavErrorCode; const AMessage: string;
  const ALoadCode: Integer = 0): TGpNavError;
begin
  Result.Code := ACode;
  Result.Message := AMessage;
  Result.LoadCode := ALoadCode;
end;

class function TGpNavigationOptions.Default: TGpNavigationOptions;
begin
  Result.Target := '';
  Result.Referrer := '';
  Result.UseSourceReferrer := True;
  Result.ReplaceCurrent := False;
  Result.Method := '';
  Result.Body := '';
end;

class function TGpBrowsingContext.IsSameOrigin(const ALeft, ARight: TGpUrlOrigin): Boolean;
begin
  Result := False;
  if ALeft.IsOpaque or ARight.IsOpaque then
    Exit;
  Result := (ALeft.Scheme = ARight.Scheme) and (ALeft.Host = ARight.Host) and
    (ALeft.Port = ARight.Port) and (ALeft.HasPort = ARight.HasPort);
end;

{ ---- construction / destruction ---- }

constructor TGpBrowsingContext.Create(const ALoader: TGpLoader = nil);
var
  Doc: TGpDocument;
  E: TEntry;
begin
  inherited Create;
  FChildren := TList<TGpBrowsingContext>.Create;
  FSpawned := TList<TGpBrowsingContext>.Create;
  FEntries := TList<TEntry>.Create;
  FIndex := -1;
  FDataNavigationAllowed := True;
  FLoadChunkSize := 65536;
  if ALoader <> nil then
  begin
    FLoader := ALoader;
    FOwnLoader := False;
  end
  else
  begin
    FLoader := TGpLoader.Create;
    FOwnLoader := True;
  end;
  Doc := TGpDocument.Parse('');
  Doc.URL := 'about:blank';
  AttachDocument(Doc);
  E := Default(TEntry);
  E.Url := 'about:blank';
  E.Key := NextEntryKey;
  E.Doc := Doc;
  E.DocOwned := True;
  FEntries.Add(E);
  FIndex := 0;
end;

destructor TGpBrowsingContext.Destroy;
var
  I: Integer;
  Child: TGpBrowsingContext;
begin
  if FFrameElement <> nil then
    GpDetachFrameContext(FFrameElement);
  ReleaseFrameViewport;
  // Spawned popups survive conceptually in browsers; here the opener owns
  // them, so sever their back-reference before freeing.
  for I := High(FSpawned.ToArray) downto 0 do
  begin
    Child := FSpawned[I];
    Child.FOpener := nil;
    Child.Free;
  end;
  FSpawned.Clear;
  // Children detach from frame elements in the current document, which is
  // freed only below - so frame elements are still alive here.
  for I := High(FChildren.ToArray) downto 0 do
    FChildren[I].Free;
  FChildren.Clear;
  if FOpener <> nil then
    FOpener.FSpawned.Remove(Self);
  for I := 0 to High(FEntries.ToArray) do
    FreeEntryDoc(FEntries[I]);
  FEntries.Clear;
  FEntries.Free;
  FChildren.Free;
  FSpawned.Free;
  if FOwnLoader then
    FLoader.Free;
  inherited Destroy;
end;

{ ---- document hook ---- }

procedure TGpBrowsingContext.AttachDocument(ADocument: TGpDocument);
var
  Ctx: TGpBrowsingContext;
  PageWindow: TGpWindow;
begin
  if ADocument <> nil then
  begin
    Ctx := Self;
    // Passed directly as an argument: dcc64 rejects assigning a
    // cross-unit reference-to-procedure type to a variable/Result.
    GpSetDocumentNavigationHook(ADocument,
      procedure(const ARequest: TGpNavigationRequest)
        begin
          Ctx.HandleDocumentRequest(ARequest);
        end);
    GpSetDocumentBrowsingContext(ADocument, Self);
    PageWindow := TGpWindow.Create(ADocument);
    GpSetDocumentWindowTarget(ADocument, PageWindow);
    PageWindow.OpenHandler := function(const AUrl, ATarget, AFeatures: string): TGpWindowProxy
      begin
        Result := nil;
        if Ctx.Document <> ADocument then
          Exit;
        var TargetContext := Ctx.OpenWindow(AUrl, ATarget, AFeatures);
        if TargetContext <> nil then
          Result := TargetContext.Window.Window;
      end;
    // Session history (49): window.history routes to this context's entry
    // stack. The hooks borrow Ctx, which outlives every attached document.
    PageWindow.History.InstallSessionHistory(
      procedure(const ADelta: Integer)
        begin
          Ctx.Go(ADelta);
        end,
      function: Integer
        begin
          Result := Ctx.HistoryLength;
        end,
      function: TObject
        begin
          Result := nil;
          if (Ctx.HistoryIndex >= 0) and (Ctx.HistoryIndex < Ctx.HistoryLength) then
            Result := Ctx.Entry(Ctx.HistoryIndex).State;
        end,
      function(const AUrl: string; const AState: TObject): Boolean
        begin
          Result := Ctx.PushSameDocumentEntry(AUrl, AState).IsOk;
        end,
      function(const AUrl: string; const AState: TObject): Boolean
        begin
          Result := Ctx.ReplaceCurrentEntryUrl(AUrl, AState).IsOk;
        end);
    // Navigation API (49): window.navigation routes to this context's
    // session history. The hooks borrow Ctx, which outlives every
    // attached document. Entry views are mirrored from the context
    // snapshot per access.
    PageWindow.Navigation.InstallSessionNavigation(
      function(out ACurrentIndex: Integer): TArray<TGpNavigationEntryView>
        var
          I: Integer;
          Arr: TArray<TEntry>;
          V: TGpNavigationEntryView;
        begin
          ACurrentIndex := Ctx.FIndex;
          Arr := Ctx.FEntries.ToArray;
          SetLength(Result, Length(Arr));
          for I := 0 to High(Arr) do
          begin
            V := Default(TGpNavigationEntryView);
            V.Url := Arr[I].Url;
            V.Key := Arr[I].Key;
            V.Index := I;
            // An entry shares its document with the previous entry when
            // the previous entry did not load a document of its own
            // (fragment/pushState entries reuse the current document).
            V.SameDocument := (I > 0) and (Arr[I].Doc = Arr[I - 1].Doc);
            V.State := Arr[I].State;
            Result[I] := V;
          end;
        end,
      function: Boolean
        begin
          Result := Ctx.CanGoBack;
        end,
      function: Boolean
        begin
          Result := Ctx.CanGoForward;
        end,
      function(const ADelta: Integer): Boolean
        begin
          Result := Ctx.Go(ADelta);
        end,
      function(const AUrl: string; AReplace: Boolean): Boolean
        var
          Opts: TGpNavigationOptions;
          Res: TGpNavResult;
        begin
          Opts := TGpNavigationOptions.Default;
          Opts.ReplaceCurrent := AReplace;
          Res := Ctx.Navigate(AUrl, Opts);
          Result := Res.IsOk;
        end,
      function: Boolean
        begin
          Result := Ctx.Reload.IsOk;
        end,
      procedure(const AState: TObject)
        begin
          // updateCurrentEntry: rewrite the current entry's URL
          // (unchanged) and swap its borrowed state.
          Ctx.ReplaceCurrentEntryUrl(Ctx.Url, AState);
        end);
    // Load pipeline (50): context script executor + loader-backed
    // @import resolver for style sheets loaded by this context.
    if Assigned(FScriptExecutor) then
      GpSetDocumentScriptExecutor(ADocument, FScriptExecutor);
    GpSetDocumentImportResolver(ADocument,
      function(const AUrl: string): TGpImportResult
        var
          Res: TGpLoadResult;
          Txt: string;
        begin
          Res := Ctx.FLoader.Load(AUrl);
          if Res.IsOk and Res.Value.TryDecodeText(Txt) then
          begin
            Result.Ok := True;
            Result.Text := Txt;
          end
          else
          begin
            Result.Ok := False;
            Result.Text := '';
          end;
        end);
  end;
end;

procedure TGpBrowsingContext.DetachDocument(ADocument: TGpDocument);
begin
  if (ADocument <> nil) and (GpDocumentBrowsingContext(ADocument) = Self) then
  begin
    GpSetDocumentNavigationHook(ADocument, nil);
    GpSetDocumentBrowsingContext(ADocument, nil);
    GpSetDocumentScriptExecutor(ADocument, nil);
    GpSetDocumentImportResolver(ADocument, nil);
  end;
end;

procedure TGpBrowsingContext.SetScriptExecutor(const AExecutor: TGpScriptExecutor);
begin
  FScriptExecutor := AExecutor;
end;

function TGpBrowsingContext.ScriptingEnabled: Boolean;
begin
  Result := Assigned(FScriptExecutor);
end;

procedure TGpBrowsingContext.HandleDocumentRequest(const ARequest: TGpNavigationRequest);
var
  Opts: TGpNavigationOptions;
begin
  Opts := TGpNavigationOptions.Default;
  Opts.Referrer := ARequest.Referrer;
  Opts.Method := ARequest.Method;
  Opts.Body := ARequest.Body;
  if ARequest.Kind = gpNavKindReload then
    ResolveTarget(ARequest.Target).Reload
  else
  begin
    Opts.ReplaceCurrent := ARequest.Kind = gpNavKindReplace;
    Opts.Target := ARequest.Target;
    Navigate(ARequest.Url, Opts);
  end;
end;

{ ---- entry bookkeeping ---- }

function TGpBrowsingContext.CurrentEntry: TEntry;
begin
  Result := Default(TEntry);
  if (FIndex >= 0) and (FIndex < FEntries.Count) then
    Result := FEntries[FIndex];
end;

procedure TGpBrowsingContext.FreeEntryDoc(const AEntry: TEntry);
begin
  if AEntry.DocOwned and (AEntry.Doc <> nil) then
  begin
    for var I := FChildren.Count - 1 downto 0 do
      if FChildren[I].FFrameOwner = AEntry.Doc then
      begin
        var Child := FChildren[I];
        FChildren.Delete(I);
        Child.Free;
      end;
    if Assigned(FOnDocumentRelease) then
      FOnDocumentRelease(AEntry.Doc);
    DetachDocument(AEntry.Doc);
    AEntry.Doc.Free;
  end;
end;

procedure TGpBrowsingContext.TruncateForward;
var
  I: Integer;
begin
  for I := High(FEntries.ToArray) downto FIndex + 1 do
  begin
    FreeEntryDoc(FEntries[I]);
    FEntries.Delete(I);
  end;
end;

procedure TGpBrowsingContext.UpdateFrameContent;
begin
  if (FFrameViewport <> nil) and (FFrameViewport.Document <> GetDocument) then
    ReleaseFrameViewport;
  if FFrameElement <> nil then
    GpSetFrameContentDocument(FFrameElement, GetDocument);
end;

procedure TGpBrowsingContext.NotifyFrameChange;
begin
  if FFrameElement = nil then
    Exit;
  var Root := Top;
  if Assigned(Root.FOnFrameChange) then
    Root.FOnFrameChange;
end;

procedure TGpBrowsingContext.ReleaseFrameViewport;
begin
  if FFrameViewport = nil then
    Exit;
  TGpWindow(FFrameViewport.Document.WindowTarget).Viewport := nil;
  FreeAndNil(FFrameViewport);
end;

function TGpBrowsingContext.FrameViewport(AWidth, AHeight: Double): TGpViewport;
begin
  if FFrameViewport = nil then
  begin
    FFrameViewport := TGpViewport.Create(AWidth, AHeight);
    GetWindow.Viewport := FFrameViewport;
    FFrameViewport.AttachToDocument(GetDocument, True);
  end
  else
    FFrameViewport.Resize(AWidth, AHeight);
  Result := FFrameViewport;
end;

procedure TGpBrowsingContext.CommitDocument(ADocument: TGpDocument; const AUrl: string;
  AReplace: Boolean);
var
  E, Replaced, Shared: TEntry;
begin
  AttachDocument(ADocument);
  Replaced := Default(TEntry);
  E := Default(TEntry);
  E.Url := AUrl;
  E.Doc := ADocument;
  E.DocOwned := True;
  if AReplace and (FIndex >= 0) and (FIndex < FEntries.Count) then
  begin
    Replaced := FEntries[FIndex];
    E.Key := Replaced.Key; // a replacement keeps the entry's key
    FEntries[FIndex] := E;
    // A later same-document entry may still reference the replaced document.
    if Replaced.DocOwned then
      for var I := FIndex + 1 to FEntries.Count - 1 do
      begin
        Shared := FEntries[I];
        if Shared.Doc <> Replaced.Doc then
          Continue;
        Shared.DocOwned := True;
        FEntries[I] := Shared;
        Replaced.DocOwned := False;
        Break;
      end;
  end
  else
  begin
    TruncateForward;
    E.Key := NextEntryKey;
    FEntries.Add(E);
    FIndex := FEntries.Count - 1;
  end;
  UpdateFrameContent;
  if Assigned(FOnDocumentChange) then
    FOnDocumentChange(ADocument);
  FreeEntryDoc(Replaced);
end;

{ ---- navigation ---- }

function TGpBrowsingContext.ResolveInputUrl(const AInput: string; out AUrl: TGpUrl): Boolean;
var
  Base: TGpUrl;
begin
  if TGpUrl.TryParse(GetUrl, Base) and TGpUrl.TryResolve(Base, AInput, AUrl) then
    Exit(True);
  Result := TGpUrl.TryParse(AInput, AUrl);
end;

function TGpBrowsingContext.BuildDocument(const AResource: TGpResource): TGpDocument;
var
  Text: string;
begin
  Text := '';
  if AResource.IsHtml then
  begin
    if AResource.TryDecodeText(Text) then
      Result := TGpDocument.Parse(Text, ScriptingEnabled)
    else
      Result := TGpDocument.Parse('', ScriptingEnabled);
  end
  else if Pos('text/', AResource.Essence) = 1 then
  begin
    if AResource.TryDecodeText(Text) then
      Result := TGpDocument.Parse('<pre>' + EscapeText(Text) + '</pre>', ScriptingEnabled)
    else
      Result := TGpDocument.Parse('', ScriptingEnabled);
  end
  else
    Result := TGpDocument.Parse('', ScriptingEnabled);
end;

{ ---- load pipeline (50) ---- }

procedure TGpBrowsingContext.NotifyProgress(ADocument: TGpDocument;
  APhase: TGpLoadPhase; ABytesDone, ABytesTotal: Int64);
var
  Cap: TGpResult<Integer, TGpError>;
begin
  if not Assigned(FProgressCallback) then
    Exit;
  Cap := TGpTry.Capture<Integer>(function: Integer
    begin
      FProgressCallback(Self, ADocument, APhase, ABytesDone, ABytesTotal);
      Result := 0;
    end);
  // Progress callback raises are swallowed (must not break the load).
end;

procedure TGpBrowsingContext.FireReadyStateChange(ADocument: TGpDocument);
var
  Ev: TGpEvent;
begin
  if ADocument = nil then
    Exit;
  Ev := TGpEvent.Create('readystatechange', False, False, False);
  try
    ADocument.DispatchEvent(Ev);
  finally
    Ev.Free;
  end;
end;

procedure TGpBrowsingContext.SetReadyState(ADocument: TGpDocument; AState: TGpReadyState);
begin
  if (ADocument <> nil) and (ADocument.ReadyState <> AState) then
  begin
    ADocument.ReadyState := AState;
    FireReadyStateChange(ADocument);
  end;
end;

procedure TGpBrowsingContext.FireDOMContentLoaded(ADocument: TGpDocument);
var
  Ev: TGpEvent;
begin
  if ADocument = nil then
    Exit;
  Ev := TGpEvent.Create('DOMContentLoaded', True, False, False);
  try
    ADocument.DispatchEvent(Ev);
  finally
    Ev.Free;
  end;
end;

procedure TGpBrowsingContext.FireWindowEvent(ADocument: TGpDocument; const AType: string);
var
  Ev: TGpEvent;
begin
  if ADocument = nil then
    Exit;
  Ev := TGpEvent.Create(AType, False, False, False);
  try
    ADocument.WindowTarget.DispatchEvent(Ev);
  finally
    Ev.Free;
  end;
end;

procedure TGpBrowsingContext.FirePageShow(ADocument: TGpDocument; APersisted: Boolean);
var
  Init: TGpPageTransitionEventInit;
  Ev: TGpPageTransitionEvent;
begin
  if ADocument = nil then
    Exit;
  Init := TGpPageTransitionEventInit.Default;
  Init.Persisted := APersisted;
  Ev := TGpPageTransitionEvent.Create('pageshow', Init);
  try
    ADocument.WindowTarget.DispatchEvent(Ev);
  finally
    Ev.Free;
  end;
end;

procedure TGpBrowsingContext.FirePageHide(ADocument: TGpDocument; APersisted: Boolean);
var
  Init: TGpPageTransitionEventInit;
  Ev: TGpPageTransitionEvent;
begin
  if ADocument = nil then
    Exit;
  Init := TGpPageTransitionEventInit.Default;
  Init.Persisted := APersisted;
  Ev := TGpPageTransitionEvent.Create('pagehide', Init);
  try
    ADocument.WindowTarget.DispatchEvent(Ev);
  finally
    Ev.Free;
  end;
end;

function TGpBrowsingContext.BeforeUnloadCancelled(ADocument: TGpDocument): Boolean;
var
  Ev: TGpBeforeUnloadEvent;
begin
  Result := False;
  if ADocument = nil then
    Exit;
  Ev := TGpBeforeUnloadEvent.Create('beforeunload', False, True, False);
  try
    ADocument.WindowTarget.DispatchEvent(Ev);
    Result := Ev.DefaultPrevented;
  finally
    Ev.Free;
  end;
end;

function PipelineRelHasToken(const ARel, AToken: string): Boolean;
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

constructor TGpBrowsingContext.TResourceFetch.Create(ALoader: TGpLoader);
begin
  inherited Create;
  FLoader := ALoader;
  FUrls := TList<string>.Create;
  FIndices := TDictionary<string, Integer>.Create;
  FCancellation := TGpCancellation.Create;
end;

destructor TGpBrowsingContext.TResourceFetch.Destroy;
begin
  Finish;
  FCancellation.Free;
  FIndices.Free;
  FUrls.Free;
  inherited;
end;

procedure TGpBrowsingContext.TResourceFetch.Add(const AUrl: string);
var
  Url: TGpUrl;
begin
  if (FLoader.MaxParallel <= 1) or (AUrl = '') or FIndices.ContainsKey(AUrl) then
    Exit;
  if not TGpUrl.TryParse(AUrl, Url) or not (Url.SchemeKind in [gpUrlSchemeHttp, gpUrlSchemeHttps]) then
    Exit;
  FIndices.Add(AUrl, FUrls.Add(AUrl));
end;

procedure TGpBrowsingContext.TResourceFetch.Start;
begin
  if FUrls.Count > 0 then
    FBatch := FLoader.BeginLoadMany(FUrls.ToArray, FCancellation);
end;

procedure TGpBrowsingContext.TResourceFetch.Finish;
begin
  if FBatch <> nil then
  begin
    FCancellation.Cancel;
    FreeAndNil(FBatch);
  end;
end;

function TGpBrowsingContext.TResourceFetch.TryLoad(const AUrl: string;
  out AResult: TGpLoadResult): Boolean;
var
  Index: Integer;
begin
  Result := (FBatch <> nil) and FIndices.TryGetValue(AUrl, Index);
  if Result then
    AResult := FBatch.Await(Index);
end;

function TGpBrowsingContext.TResourceFetch.Load(const AUrl: string): TGpLoadResult;
begin
  if not TryLoad(AUrl, Result) then
    Result := FLoader.Load(AUrl);
end;

function PipelineElements(ADocument: TGpDocument; const ATag: string;
  const ANamespace: string = ''): TArray<TGpElement>;
begin
  var Collection: TGpHTMLCollection;
  if ANamespace = '' then
    Collection := ADocument.GetElementsByTagName(ATag)
  else
    Collection := ADocument.GetElementsByTagNameNS(ANamespace, ATag);
  try
    SetLength(Result, Collection.Length);
    for var I := 0 to High(Result) do
      Result[I] := Collection.Item(I);
  finally
    Collection.Free;
  end;
end;

function PendingStylesheetUrl(AElement: TGpElement): string;
begin
  Result := '';
  if not (AElement is TGpHTMLLinkElement) or GpElementSheetLoaded(AElement) then
    Exit;
  var Link := TGpHTMLLinkElement(AElement);
  if Link.Disabled then
    Exit;
  var Rel := Link.GetAttributeOrDefault('rel', '');
  if PipelineRelHasToken(Rel, 'stylesheet') and not PipelineRelHasToken(Rel, 'alternate') then
    Result := Link.Href;
end;

procedure TGpBrowsingContext.LoadStylesheets(ADocument: TGpDocument; AFetch: TResourceFetch);
var
  Txt: string;
begin
  // External sheets first (they block script execution in browsers).
  var Links := PipelineElements(ADocument, 'link');
  for var El in Links do
  begin
    var Href := PendingStylesheetUrl(El);
    if Href = '' then
      Continue;
    Txt := '';
    var Res := AFetch.Load(Href);
    if Res.IsOk then
      Res.Value.TryDecodeText(Txt);
    // Mark loaded even on failure (empty sheet; no retry in this load).
    GpSetElementSheetText(El, Txt);
  end;
  // Force <style> and <link> sheet creation incl. @import resolution.
  for var El in PipelineElements(ADocument, 'style') do
    ADocument.SheetForElement(El);
  for var El in PipelineElements(ADocument, 'link') do
    ADocument.SheetForElement(El);
end;

function PendingImageUrl(ADocument: TGpDocument; AElement: TGpElement): string;
var
  Url: TGpUrl;
  Bytes: TBytes;
begin
  Result := '';
  if not (AElement is TGpHTMLImageElement) or
    (Trim(AElement.GetAttributeOrDefault('src', '')) = '') then
    Exit;
  var Src := TGpHTMLImageElement(AElement).Src;
  if TGpUrl.TryParse(Src, Url) and
    (Url.SchemeKind in [gpUrlSchemeFile, gpUrlSchemeHttp, gpUrlSchemeHttps, gpUrlSchemeBlob]) and
    not ADocument.TryGetImageResource(Src, Bytes) then
    Result := Src; // layout decodes inline data: URLs directly
end;

function ImportSvgDocument(const Text, Url: string): TGpDocument;
const
  SvgNs = 'http://www.w3.org/2000/svg';
var
  Document: TGpDocument;
  Remaining: Integer;

  procedure ImportNode(const Node: OleVariant; const Parent: TGpNode; Depth: Integer);
  begin
    if (Remaining = 0) or (Depth >= 128) then
      Abort;
    Dec(Remaining);
    case Integer(Node.nodeType) of
      1:
        begin
          var El := Document.CreateElementNS(VarToStr(Node.namespaceURI), VarToStr(Node.nodeName));
          Parent.AppendChild(El);
          var Attributes: OleVariant := Node.attributes;
          for var I := 0 to Integer(Attributes.length) - 1 do
          begin
            var Attr: OleVariant := Attributes.item[I];
            El.SetAttributeNS(VarToStr(Attr.namespaceURI), VarToStr(Attr.nodeName), VarToStr(Attr.nodeValue));
          end;
          var Children: OleVariant := Node.childNodes;
          for var I := 0 to Integer(Children.length) - 1 do
            ImportNode(Children.item[I], El, Depth + 1);
        end;
      3, 4: Parent.AppendChild(Document.CreateTextNode(VarToStr(Node.nodeValue)));
    end;
  end;

begin
  Result := nil;
  var Xml: OleVariant;
  var Root: OleVariant;
  Document := nil;
  try
    try
      Xml := CreateOleObject('Msxml2.DOMDocument.6.0');
      Xml.async := False;
      Xml.resolveExternals := False;
      Xml.validateOnParse := False;
      Xml.setProperty('ProhibitDTD', True);
      Xml.preserveWhiteSpace := True;
      if not Boolean(Xml.loadXML(Text)) then
        Exit;
      Root := Xml.documentElement;
      if (VarToStr(Root.namespaceURI) <> SvgNs) or (VarToStr(Root.baseName) <> 'svg') then
        Exit;
      Document := TGpXMLDocument.Create;
      Document.URL := Url;
      Remaining := 50000;
      ImportNode(Root, Document, 0);
      Result := Document;
      Document := nil;
    except
      // Failed XML or DOM import is an unavailable SVG resource.
    end;
  finally
    Document.Free;
  end;
end;

function ParseSvgResource(const AResource: TGpResource): TGpDocument;
begin
  Result := nil;
  var Text: string;
  if (AResource.Essence <> 'image/svg+xml') or (Length(AResource.Body) > 8 * 1024 * 1024) or
    not AResource.TryDecodeText(Text) then
    Exit;
  var Initialized := CoInitializeEx(nil, COINIT_APARTMENTTHREADED);
  try
    Result := ImportSvgDocument(Text, AResource.FinalUrl.Serialize);
  finally
    if Initialized >= 0 then
      CoUninitialize;
  end;
end;

function SvgUseOriginAllowed(const Owner, Resource: TGpUrl): Boolean;
begin
  if Owner.IsFile and Resource.IsFile then
    Exit(True); // the loader applies the configured filesystem roots
  Result := (Owner.IsHttp or Owner.IsHttps) and (Resource.IsHttp or Resource.IsHttps) and
    (Owner.OriginString = Resource.OriginString);
end;

procedure TGpBrowsingContext.LoadImages(ADocument: TGpDocument; AFetch: TResourceFetch);
var
  Res: TGpLoadResult;
  SvgBudget: Integer;
  Visited: TDictionary<TGpDocument, Byte>;

  procedure Store(const Doc: TGpDocument; const AUrl: string; const AResult: TGpLoadResult);
  var
    Bytes: TBytes;
  begin
    if AResult.IsOk and AResult.Value.IsImage and (AResult.Value.StatusCode div 100 = 2) then
      Bytes := AResult.Value.Body;
    Doc.StoreImageResource(AUrl, Bytes);
  end;

  procedure LoadSvgReferences(const Doc: TGpDocument; Depth: Integer);
  begin
    if (Depth >= 16) or Visited.ContainsKey(Doc) then
      Exit;
    Visited.Add(Doc, 0);
    for var Tag in ['use', 'image'] do
      for var El in PipelineElements(Doc, Tag, 'http://www.w3.org/2000/svg') do
      begin
        if SvgBudget = 0 then
          Exit;
        var Href := GpSvgHref(El);
        var Id: string;
        var Key := GpSvgResourceUrl(El, Href, Id);
        var Url, Owner: TGpUrl;
        if (Key = '') or not TGpUrl.TryParse(Key, Url) or
          (Doc.URL.Split(['#'], 2)[0] = Key) then
          Continue;
        TGpUrl.TryParse(Doc.URL, Owner);
        if (Tag = 'use') and not SvgUseOriginAllowed(Owner, Url) then
          Continue;
        var External: TGpDocument;
        var Bytes: TBytes;
        if Doc.TryGetSvgResource(Key, External) then
        begin
          if External <> nil then
          begin
            var FinalUrl: TGpUrl;
            if (Tag = 'use') and TGpUrl.TryParse(External.URL, FinalUrl) and
              SvgUseOriginAllowed(Owner, FinalUrl) then
              LoadSvgReferences(External, Depth + 1);
            Continue;
          end;
          if Tag = 'use' then
            Continue;
        end;
        if (Tag = 'image') and Doc.TryGetImageResource(Key, Bytes) then
          Continue;
        Dec(SvgBudget);
        var Response := FLoader.Load(Key);
        External := nil;
        if Response.IsOk and (Response.Value.StatusCode div 100 = 2) then
        begin
          var Resource := Response.Value;
          if (Tag = 'image') or SvgUseOriginAllowed(Owner, Resource.FinalUrl) then
            External := ParseSvgResource(Resource);
        end;
        if (Tag = 'use') or (External <> nil) then
        begin
          Doc.StoreSvgResource(Key, External);
          if (External <> nil) and (Tag = 'use') then
            LoadSvgReferences(External, Depth + 1);
        end
        else
          Store(Doc, Key, Response);
      end;
  end;

begin
  var Images := PipelineElements(ADocument, 'img');
  var LateFetch := TResourceFetch.Create(FLoader);
  try
    for var El in Images do
    begin
      var Src := PendingImageUrl(ADocument, El);
      if Src = '' then
        Continue;
      if (AFetch <> nil) and AFetch.TryLoad(Src, Res) then
        Store(ADocument, Src, Res)
      else
        LateFetch.Add(Src);
    end;
    if AFetch <> nil then
      AFetch.Finish;
    // Scripts and DOMContentLoaded handlers may have changed image URLs.
    LateFetch.Start;
    for var El in Images do
    begin
      var Src := PendingImageUrl(ADocument, El);
      if Src <> '' then
        Store(ADocument, Src, LateFetch.Load(Src));
    end;
  finally
    LateFetch.Free;
  end;
  SvgBudget := 256;
  Visited := TDictionary<TGpDocument, Byte>.Create;
  try
    LoadSvgReferences(ADocument, 0);
  finally
    Visited.Free;
  end;
end;

function PipelineIsJavaScriptType(const AType: string): Boolean;
var
  E: string;
  P: Integer;
begin
  E := LowerCase(Trim(AType));
  P := Pos(';', E);
  if P > 0 then
    E := Trim(Copy(E, 1, P - 1));
  Result := (E = 'text/javascript') or (E = 'application/javascript') or
    (E = 'text/ecmascript') or (E = 'application/ecmascript') or
    (E = 'text/x-javascript') or (E = 'application/x-javascript') or
    (E = 'text/x-ecmascript') or (E = 'application/x-ecmascript') or
    (E = 'text/jscript');
end;

function PipelineScriptClass(AElement: TGpElement): Integer;
begin
  Result := -1;
  if not (AElement is TGpHTMLScriptElement) or AElement.HasAttribute('nomodule') then
    Exit;
  var Script := TGpHTMLScriptElement(AElement);
  var ScriptType := Trim(Script.&Type);
  if (ScriptType <> '') and not PipelineIsJavaScriptType(ScriptType) then
    Exit; // module execution is staged
  if Script.Async then
    Exit(GpScriptAsync);
  if Script.Defer then
    Exit(GpScriptDefer);
  Result := GpScriptBlocking;
end;

procedure TGpBrowsingContext.PrefetchResources(ADocument: TGpDocument; AFetch: TResourceFetch);
begin
  if FLoader.MaxParallel <= 1 then
    Exit;
  for var El in PipelineElements(ADocument, 'link') do
    AFetch.Add(PendingStylesheetUrl(El));
  if Assigned(FScriptExecutor) or (GpDocumentScriptExecutor(ADocument) <> nil) then
  begin
    var Scripts := PipelineElements(ADocument, 'script');
    for var Kind := GpScriptBlocking to GpScriptDefer do
      for var El in Scripts do
        if PipelineScriptClass(El) = Kind then
          AFetch.Add(TGpHTMLScriptElement(El).Src);
  end;
  for var El in PipelineElements(ADocument, 'img') do
    AFetch.Add(PendingImageUrl(ADocument, El));
  AFetch.Start;
end;

procedure TGpBrowsingContext.ExecuteScripts(ADocument: TGpDocument; AClass: Integer; AFetch: TResourceFetch);
var
  S: TGpHTMLScriptElement;
  SrcUrl, SrcText, BaseUrl: string;
  Res: TGpLoadResult;
begin
  if (ADocument = nil) or
     (not Assigned(FScriptExecutor) and (GpDocumentScriptExecutor(ADocument) = nil)) then
    Exit;
  for var El in PipelineElements(ADocument, 'script') do
  begin
    if PipelineScriptClass(El) <> AClass then
      Continue;
    S := TGpHTMLScriptElement(El);
    SrcUrl := S.Src; // resolved
    if SrcUrl <> '' then
    begin
      Res := AFetch.Load(SrcUrl);
      if Res.IsError then
        Continue; // load failure: script does not run (error event staged)
      if not Res.Value.TryDecodeText(SrcText) then
        SrcText := TEncoding.UTF8.GetString(Res.Value.Body);
      BaseUrl := SrcUrl;
    end
    else
    begin
      SrcText := S.TextContent;
      BaseUrl := ADocument.URL;
    end;
    GpExecuteDocumentScript(ADocument, SrcText, BaseUrl);
  end;
end;

procedure TGpBrowsingContext.RunLoadPipeline(ADocument: TGpDocument);
begin
  if ADocument = nil then
    Exit;
  var Fetch := TResourceFetch.Create(FLoader);
  try
    PrefetchResources(ADocument, Fetch);
    LoadStylesheets(ADocument, Fetch);
    SyncFrames;
    ExecuteScripts(ADocument, GpScriptBlocking, Fetch);
    ExecuteScripts(ADocument, GpScriptAsync, Fetch);
    SetReadyState(ADocument, gpReadyInteractive);
    ExecuteScripts(ADocument, GpScriptDefer, Fetch);
    SyncFrames;
    FireDOMContentLoaded(ADocument);
    LoadImages(ADocument, Fetch);
  finally
    Fetch.Free;
  end;
  NotifyProgress(ADocument, gpLoadPhaseInteractive, -1, -1);
  if FFrameViewport <> nil then
    FFrameViewport.EnsureLayout;
  SetReadyState(ADocument, gpReadyComplete);
  FireWindowEvent(ADocument, 'load');
  FirePageShow(ADocument, False);
  NotifyProgress(ADocument, gpLoadPhaseComplete, -1, -1);
  NotifyFrameChange;
end;

function TGpBrowsingContext.LoadHtmlDocument(const AHtml: string;
  const ABaseUrl: string = ''): TGpNavResult;
var
  Doc, OldDoc: TGpDocument;
  UrlStr: string;
begin
  UrlStr := ABaseUrl;
  if UrlStr = '' then
    UrlStr := 'about:blank';
  OldDoc := GetDocument;
  if BeforeUnloadCancelled(OldDoc) then
    Exit(TGpNavResult.Err(TGpNavError.Create(gpNavErrBlocked,
      'navigation cancelled by beforeunload handler')));
  Doc := TGpDocument.Parse(AHtml, ScriptingEnabled);
  Doc.URL := UrlStr;
  Doc.Referrer := GetUrl;
  SetReadyState(Doc, gpReadyLoading);
  FirePageHide(OldDoc, False);
  FireWindowEvent(OldDoc, 'unload');
  CommitDocument(Doc, UrlStr, False);
  NotifyProgress(Doc, gpLoadPhaseParsed, Length(AHtml), Length(AHtml));
  RunLoadPipeline(Doc);
  Result := TGpNavResult.Ok(GetDocument);
end;

function TGpBrowsingContext.NavigateJavascript(const AResolved: TGpUrl;
  const AOptions: TGpNavigationOptions): TGpNavResult;
var
  Script: string;
  R: TGpJavascriptResult;
  Cap: TGpResult<TGpJavascriptResult, TGpError>;
  Doc: TGpDocument;
  CurrentUrl: string;
begin
  if not Assigned(FJavascriptHandler) then
    Exit(TGpNavResult.Err(TGpNavError.Create(gpNavErrBlocked,
      'javascript: navigation blocked (no JavascriptHandler installed)')));
  Script := TGpPercent.Decode(AResolved.Opaque);
  Cap := TGpTry.Capture<TGpJavascriptResult>(function: TGpJavascriptResult
    begin
      Result := FJavascriptHandler(Script, Self);
    end);
  if Cap.IsError then
    Exit(TGpNavResult.Err(TGpNavError.Create(gpNavErrBlocked,
      'javascript: handler raised: ' + Cap.Error.Message)));
  R := Cap.Value;
  if not R.Ok then
    Exit(TGpNavResult.Err(TGpNavError.Create(gpNavErrBlocked,
      'javascript: handler failed: ' + R.ErrorMessage)));
  if R.Text = '' then
    Exit(TGpNavResult.Ok(GetDocument));
  // A string result replaces the current document; the URL is unchanged.
  CurrentUrl := GetUrl;
  Doc := TGpDocument.Parse(R.Text, ScriptingEnabled);
  Doc.URL := CurrentUrl;
  if AOptions.Referrer <> '' then
    Doc.Referrer := AOptions.Referrer;
  CommitDocument(Doc, CurrentUrl, True);
  SyncFrames;
  LoadImages(Doc);
  NotifyFrameChange;
  Result := TGpNavResult.Ok(Doc);
end;

function TGpBrowsingContext.NavigateResolved(const AResolved: TGpUrl;
  const AOptions: TGpNavigationOptions): TGpNavResult;
var
  UrlStr: string;
  LoadRes: TGpLoadResult;
  Resource: TGpResource;
  Doc: TGpDocument;
  FinalUrl: string;
  E: TEntry;
  OldUrl: string;
  OldDoc: TGpDocument;
  SnapText: string;
  BytesDone: Int64;
  Decoder: TGpTextDecoder;
begin
  UrlStr := AResolved.Serialize;
  case AResolved.SchemeKind of
    gpUrlSchemeJavascript:
      Exit(NavigateJavascript(AResolved, AOptions));
    gpUrlSchemeAbout:
      begin
        if AResolved.Opaque <> 'blank' then
          Exit(TGpNavResult.Err(TGpNavError.Create(gpNavErrUnsupportedScheme,
            'unsupported about: URL: ' + UrlStr)));
        OldDoc := GetDocument;
        if BeforeUnloadCancelled(OldDoc) then
          Exit(TGpNavResult.Err(TGpNavError.Create(gpNavErrBlocked,
            'navigation cancelled by beforeunload handler')));
        Doc := TGpDocument.Parse('', ScriptingEnabled);
        Doc.URL := UrlStr;
        if AOptions.Referrer <> '' then
          Doc.Referrer := AOptions.Referrer;
        SetReadyState(Doc, gpReadyLoading);
        FirePageHide(OldDoc, False);
        FireWindowEvent(OldDoc, 'unload');
        CommitDocument(Doc, UrlStr, AOptions.ReplaceCurrent);
        NotifyProgress(Doc, gpLoadPhaseParsed, 0, 0);
        RunLoadPipeline(Doc);
        Exit(TGpNavResult.Ok(GetDocument));
      end;
    gpUrlSchemeData, gpUrlSchemeFile, gpUrlSchemeHttp, gpUrlSchemeHttps, gpUrlSchemeBlob:
      ;
  else
    Exit(TGpNavResult.Err(TGpNavError.Create(gpNavErrUnsupportedScheme,
      'unsupported navigation scheme: ' + AResolved.Scheme + ':')));
  end;

  if (AResolved.SchemeKind = gpUrlSchemeData) and not FDataNavigationAllowed then
    Exit(TGpNavResult.Err(TGpNavError.Create(gpNavErrBlocked,
      'data: navigation blocked by policy (DataNavigationAllowed = False)')));

  // Same-document navigation: only the fragment differs.
  if (FIndex >= 0) and (GetDocument <> nil) and
     (StripFragment(UrlStr) = StripFragment(GetUrl)) and (UrlStr <> GetUrl) then
  begin
    OldUrl := GetUrl;
    Doc := GetDocument;
    Doc.URL := UrlStr;
    if AOptions.ReplaceCurrent then
    begin
      E := FEntries[FIndex];
      E.Url := UrlStr;
      FEntries[FIndex] := E;
    end
    else
    begin
      TruncateForward;
      E := Default(TEntry);
      E.Url := UrlStr;
      E.Key := NextEntryKey;
      E.Doc := Doc;
      FEntries.Add(E);
      FIndex := FEntries.Count - 1;
    end;
    UpdateFrameContent;
    FireHashChange(Doc, OldUrl, UrlStr);
    NotifyFrameChange;
    Exit(TGpNavResult.Ok(Doc));
  end;

  OldDoc := GetDocument;
  if BeforeUnloadCancelled(OldDoc) then
    Exit(TGpNavResult.Err(TGpNavError.Create(gpNavErrBlocked,
      'navigation cancelled by beforeunload handler')));

  // Chunk-fed load (50): snapshots for progressive paint when a progress
  // callback is installed; the chunked result is authoritative.
  SnapText := '';
  BytesDone := 0;
  Decoder := TGpTextDecoder.Create(TGpTextEncoding.Utf8, gpDecodeReplacement);
  try
    LoadRes := FLoader.LoadChunked(UrlStr, nil,
      procedure(const AChunk: TBytes)
      var
        Snap: TGpDocument;
      begin
        Inc(BytesDone, Length(AChunk));
        if Assigned(FProgressCallback) then
        begin
          SnapText := SnapText + Decoder.Feed(AChunk);
          Snap := TGpDocument.Parse(SnapText, ScriptingEnabled);
          Snap.URL := UrlStr;
          NotifyProgress(Snap, gpLoadPhaseLoading, BytesDone, -1);
          Snap.Free;
        end;
      end, FLoadChunkSize);
  finally
    Decoder.Free;
  end;
  if LoadRes.IsError then
    Exit(TGpNavResult.Err(TGpNavError.Create(gpNavErrLoadFailed,
      'load failed for ' + UrlStr + ': ' + LoadRes.Error.Message, LoadRes.Error.Code)));
  Resource := LoadRes.Value;
  FinalUrl := UrlStr;
  if Resource.FinalUrl.IsValid and (Resource.FinalUrl.Serialize <> '') then
    FinalUrl := Resource.FinalUrl.Serialize;
  Doc := BuildDocument(Resource);
  Doc.URL := FinalUrl;
  if AOptions.Referrer <> '' then
    Doc.Referrer := AOptions.Referrer;
  SetReadyState(Doc, gpReadyLoading);
  FirePageHide(OldDoc, False);
  FireWindowEvent(OldDoc, 'unload');
  CommitDocument(Doc, FinalUrl, AOptions.ReplaceCurrent);
  NotifyProgress(Doc, gpLoadPhaseParsed, Length(Resource.Body), Length(Resource.Body));
  RunLoadPipeline(Doc);
  Result := TGpNavResult.Ok(GetDocument);
end;

function TGpBrowsingContext.Navigate(const AUrl: string): TGpNavResult;
begin
  Result := Navigate(AUrl, TGpNavigationOptions.Default);
end;

function TGpBrowsingContext.Navigate(const AUrl: string;
  const AOptions: TGpNavigationOptions): TGpNavResult;
var
  Resolved: TGpUrl;
  TargetCtx: TGpBrowsingContext;
  Opts: TGpNavigationOptions;
begin
  if not ResolveInputUrl(AUrl, Resolved) then
    Exit(TGpNavResult.Err(TGpNavError.Create(gpNavErrInvalidUrl,
      'invalid navigation URL: ' + AUrl)));
  if RequestNewWindow(Resolved.Serialize, AOptions.Target, '') then
    Exit(TGpNavResult.Ok(GetDocument));
  TargetCtx := ResolveTarget(AOptions.Target);
  Opts := AOptions;
  Opts.Target := '';
  if Opts.UseSourceReferrer and (Opts.Referrer = '') then
    Opts.Referrer := GetUrl;
  Result := TargetCtx.NavigateResolved(Resolved, Opts);
end;

function TGpBrowsingContext.Reload: TGpNavResult;
var
  U: TGpUrl;
  Opts: TGpNavigationOptions;
begin
  if (FIndex < 0) or (FIndex >= FEntries.Count) then
    Exit(TGpNavResult.Err(TGpNavError.Create(gpNavErrNoHistoryEntry,
      'reload with no current history entry')));
  if not TGpUrl.TryParse(FEntries[FIndex].Url, U) then
    Exit(TGpNavResult.Err(TGpNavError.Create(gpNavErrInvalidUrl,
      'current entry URL does not parse: ' + FEntries[FIndex].Url)));
  Opts := TGpNavigationOptions.Default;
  Opts.ReplaceCurrent := True;
  Result := NavigateResolved(U, Opts);
end;

{ ---- history traversal ---- }

procedure TGpBrowsingContext.FirePopState(ADocument: TGpDocument);
var
  Init: TGpPopStateEventInit;
  Ev: TGpPopStateEvent;
begin
  if ADocument = nil then
    Exit;
  Init := Default(TGpPopStateEventInit);
  Ev := TGpPopStateEvent.Create('popstate', Init);
  try
    ADocument.WindowTarget.DispatchEvent(Ev);
  finally
    Ev.Free;
  end;
end;

procedure TGpBrowsingContext.FireHashChange(ADocument: TGpDocument;
  const AOldUrl, ANewUrl: string);
var
  Init: TGpHashChangeEventInit;
  Ev: TGpHashChangeEvent;
begin
  if ADocument = nil then
    Exit;
  Init := Default(TGpHashChangeEventInit);
  Init.OldURL := AOldUrl;
  Init.NewURL := ANewUrl;
  Ev := TGpHashChangeEvent.Create('hashchange', Init);
  try
    ADocument.WindowTarget.DispatchEvent(Ev);
  finally
    Ev.Free;
  end;
end;

function TGpBrowsingContext.Go(const ADelta: Integer): Boolean;
var
  NI: Integer;
  Doc, OldDoc: TGpDocument;
begin
  Result := False;
  if ADelta = 0 then
    Exit(Reload.IsOk);
  NI := FIndex + ADelta;
  if (NI < 0) or (NI >= FEntries.Count) then
    Exit;
  OldDoc := GetDocument;
  Doc := FEntries[NI].Doc;
  if Doc <> OldDoc then
    FirePageHide(OldDoc, True);
  FIndex := NI;
  if Doc <> nil then
    Doc.URL := FEntries[NI].Url;
  UpdateFrameContent;
  if Doc <> OldDoc then
  begin
    // Retained documents restore from cache: persisted page transitions.
    if Assigned(FOnDocumentChange) then
      FOnDocumentChange(Doc);
    SyncFrames;
    FirePageShow(Doc, True);
  end;
  FirePopState(Doc);
  NotifyFrameChange;
  Result := True;
end;

function TGpBrowsingContext.Back: Boolean;
begin
  Result := Go(-1);
end;

function TGpBrowsingContext.Forward: Boolean;
begin
  Result := Go(1);
end;

function TGpBrowsingContext.CanGoBack: Boolean;
begin
  Result := FIndex > 0;
end;

function TGpBrowsingContext.CanGoForward: Boolean;
begin
  Result := (FIndex >= 0) and (FIndex < FEntries.Count - 1);
end;

function TGpBrowsingContext.HistoryLength: Integer;
begin
  Result := FEntries.Count;
end;

function TGpBrowsingContext.HistoryIndex: Integer;
begin
  Result := FIndex;
end;

function TGpBrowsingContext.Entry(AIndex: Integer): TGpHistoryEntry;
begin
  Result := Default(TGpHistoryEntry);
  if (AIndex >= 0) and (AIndex < FEntries.Count) then
  begin
    Result.Url := FEntries[AIndex].Url;
    Result.Document := FEntries[AIndex].Doc;
    Result.State := FEntries[AIndex].State;
    if Result.Document <> nil then
      Result.Title := Result.Document.Title;
  end;
end;

function TGpBrowsingContext.PushSameDocumentEntry(const AUrl: string;
  const AState: TObject): TGpNavResult;
var
  Resolved: TGpUrl;
  E: TEntry;
  Doc: TGpDocument;
begin
  if not ResolveInputUrl(AUrl, Resolved) then
    Exit(TGpNavResult.Err(TGpNavError.Create(gpNavErrInvalidUrl,
      'invalid pushState URL: ' + AUrl)));
  if not IsSameOriginUrl(Resolved.Serialize) then
    Exit(TGpNavResult.Err(TGpNavError.Create(gpNavErrCrossOrigin,
      'pushState to a cross-origin URL: ' + Resolved.Serialize)));
  Doc := GetDocument;
  if Doc = nil then
    Exit(TGpNavResult.Err(TGpNavError.Create(gpNavErrNoHistoryEntry,
      'pushState with no current document')));
  TruncateForward;
  E := Default(TEntry);
  E.Url := Resolved.Serialize;
  E.Key := NextEntryKey;
  E.Doc := Doc;
  E.State := AState;
  FEntries.Add(E);
  FIndex := FEntries.Count - 1;
  Doc.URL := E.Url;
  UpdateFrameContent;
  Result := TGpNavResult.Ok(Doc);
end;

function TGpBrowsingContext.ReplaceCurrentEntryUrl(const AUrl: string;
  const AState: TObject): TGpNavResult;
var
  Resolved: TGpUrl;
  Doc: TGpDocument;
begin
  if not ResolveInputUrl(AUrl, Resolved) then
    Exit(TGpNavResult.Err(TGpNavError.Create(gpNavErrInvalidUrl,
      'invalid replaceState URL: ' + AUrl)));
  if not IsSameOriginUrl(Resolved.Serialize) then
    Exit(TGpNavResult.Err(TGpNavError.Create(gpNavErrCrossOrigin,
      'replaceState to a cross-origin URL: ' + Resolved.Serialize)));
  if (FIndex < 0) or (FIndex >= FEntries.Count) then
    Exit(TGpNavResult.Err(TGpNavError.Create(gpNavErrNoHistoryEntry,
      'replaceState with no current entry')));
  var E := FEntries[FIndex];
  E.Url := Resolved.Serialize;
  E.State := AState;
  FEntries[FIndex] := E;
  Doc := GetDocument;
  if Doc <> nil then
    Doc.URL := Resolved.Serialize;
  Result := TGpNavResult.Ok(Doc);
end;

{ ---- accessors ---- }

function TGpBrowsingContext.GetDocument: TGpDocument;
var
  E: TEntry;
begin
  E := CurrentEntry;
  Result := E.Doc;
end;

function TGpBrowsingContext.GetWindow: TGpWindow;
begin
  Result := TGpWindow(GetDocument.WindowTarget);
end;

function TGpBrowsingContext.GetUrl: string;
var
  E: TEntry;
begin
  E := CurrentEntry;
  Result := E.Url;
  if Result = '' then
    Result := 'about:blank';
end;

function TGpBrowsingContext.GetTitle: string;
var
  Doc: TGpDocument;
begin
  Result := '';
  Doc := GetDocument;
  if Doc <> nil then
    Result := Doc.Title;
end;

function TGpBrowsingContext.GetTop: TGpBrowsingContext;
begin
  Result := Self;
  while Result.FParent <> nil do
    Result := Result.FParent;
end;

function TGpBrowsingContext.Children: TArray<TGpBrowsingContext>;
begin
  Result := nil;
  var Doc := GetDocument;
  for var Child in FChildren do
    if Child.IsFrameIn(Doc) then
    begin
      SetLength(Result, Length(Result) + 1);
      Result[High(Result)] := Child;
    end;
end;

function TGpBrowsingContext.Spawned: TArray<TGpBrowsingContext>;
begin
  Result := FSpawned.ToArray;
end;

{ ---- origins ---- }

function TGpBrowsingContext.GetOrigin: TGpUrlOrigin;
var
  U: TGpUrl;
begin
  Result := TGpUrlOrigin.OpaqueOrigin;
  if TGpUrl.TryParse(GetUrl, U) then
    Result := OriginOfUrl(U, FInheritedOrigin, FHasInheritedOrigin);
end;

function TGpBrowsingContext.OriginString: string;
begin
  Result := Origin.Serialize;
end;

function TGpBrowsingContext.IsSameOriginWith(AOther: TGpBrowsingContext): Boolean;
begin
  Result := False;
  if AOther = nil then
    Exit;
  if AOther = Self then
    Exit(True);
  Result := IsSameOrigin(Origin, AOther.Origin);
end;

function TGpBrowsingContext.IsSameOriginUrl(const AUrl: string): Boolean;
var
  U: TGpUrl;
  O: TGpUrlOrigin;
begin
  Result := False;
  if not TGpUrl.TryParse(AUrl, U) then
    Exit;
  O := OriginOfUrl(U, FInheritedOrigin, FHasInheritedOrigin);
  Result := IsSameOrigin(Origin, O);
  if (not Result) and (U.SchemeKind = gpUrlSchemeAbout) then
    // about:blank/srcdoc inherit this context's origin.
    Result := IsSameOrigin(Origin, FInheritedOrigin) or
      ((U.Opaque = 'blank') or (U.Opaque = 'srcdoc'));
end;

{ ---- target resolution / window.open ---- }

function TGpBrowsingContext.Spawn(const AName: string;
  AOpener: TGpBrowsingContext): TGpBrowsingContext;
begin
  Result := TGpBrowsingContext.Create(FLoader);
  Result.FName := AName;
  Result.FOpener := AOpener;
  if AOpener <> nil then
  begin
    Result.FInheritedOrigin := AOpener.Origin;
    Result.FHasInheritedOrigin := True;
    AOpener.FSpawned.Add(Result);
  end;
end;

function TGpBrowsingContext.FindInTree(const AName: string): TGpBrowsingContext;
var
  C: TGpBrowsingContext;
begin
  Result := nil;
  if (AName <> '') and (FName = AName) then
    Exit(Self);
  for C in FChildren do
  begin
    if not C.IsFrameIn(GetDocument) then
      Continue;
    Result := C.FindInTree(AName);
    if Result <> nil then
      Exit;
  end;
  for C in FSpawned do
  begin
    Result := C.FindInTree(AName);
    if Result <> nil then
      Exit;
  end;
end;

function TGpBrowsingContext.FindByName(const AName: string): TGpBrowsingContext;
var
  Ctx: TGpBrowsingContext;
begin
  Result := Top.FindInTree(AName);
  Ctx := Self;
  while Result = nil do
  begin
    Ctx := Ctx.FOpener;
    if Ctx = nil then
      Break;
    Result := Ctx.Top.FindInTree(AName);
  end;
end;

function TGpBrowsingContext.ResolveTarget(const ATarget: string): TGpBrowsingContext;
var
  T: string;
begin
  T := Trim(ATarget);
  if (T = '') or SameText(T, '_self') then
    Result := Self
  else if SameText(T, '_parent') then
  begin
    if FParent <> nil then
      Result := FParent
    else
      Result := Self;
  end
  else if SameText(T, '_top') then
    Result := Top
  else if SameText(T, '_blank') then
    Result := Spawn('', Self)
  else
  begin
    Result := FindByName(T);
    if Result = nil then
      Result := Spawn(T, Self);
  end;
end;

function TGpBrowsingContext.RequestNewWindow(const AUrl, ATarget,
  AFeatures: string): Boolean;
var
  Target: string;
begin
  Result := False;
  if not Assigned(FOnNewWindowRequest) then
    Exit;
  Target := Trim(ATarget);
  if (Target = '') or SameText(Target, '_self') or SameText(Target, '_parent') or
    SameText(Target, '_top') then
    Exit;
  if SameText(Target, '_blank') or (FindByName(Target) = nil) then
    Result := FOnNewWindowRequest(AUrl, Target, AFeatures);
end;

function FeatureEnabled(const AFeatures, AName: string): Boolean;
var
  Rest, Tok: string;
  P: Integer;
begin
  Result := False;
  Rest := AFeatures;
  while Rest <> '' do
  begin
    P := Pos(',', Rest);
    if P > 0 then
    begin
      Tok := Copy(Rest, 1, P - 1);
      Rest := Copy(Rest, P + 1, MaxInt);
    end
    else
    begin
      Tok := Rest;
      Rest := '';
    end;
    P := Pos('=', Tok);
    if P > 0 then
      Tok := Copy(Tok, 1, P - 1);
    if SameText(Trim(Tok), AName) then
      Exit(True);
  end;
end;

function TGpBrowsingContext.OpenWindow(const AUrl: string = ''; const ATarget: string = '';
  const AFeatures: string = ''): TGpBrowsingContext;
var
  Opts: TGpNavigationOptions;
  Resolved: TGpUrl;
  NoOpener: Boolean;
  Fresh: Boolean;
  T: string;
begin
  NoOpener := FeatureEnabled(AFeatures, 'noopener') or
    FeatureEnabled(AFeatures, 'noreferrer');
  Fresh := False;
  T := Trim(ATarget);
  if T = '' then
    T := '_blank';
  var Url := AUrl;
  if Url = '' then
    Url := 'about:blank';
  if not ResolveInputUrl(Url, Resolved) then
    Exit(nil);
  if RequestNewWindow(Resolved.Serialize, T, AFeatures) then
    Exit(nil);
  if SameText(T, '_blank') then
  begin
    Result := Spawn('', Self);
    Fresh := True;
  end
  else if SameText(T, '_self') or SameText(T, '_parent') or SameText(T, '_top') then
    Result := ResolveTarget(T)
  else
  begin
    Result := FindByName(T);
    if Result = nil then
    begin
      Result := Spawn(T, Self);
      Fresh := True;
    end;
  end;
  if Fresh and NoOpener then
  begin
    // noopener: sever the opener. Ownership stays with the spawner's
    // spawned list (already added by Spawn), just without a back-ref.
    Result.FOpener := nil;
  end;
  Opts := TGpNavigationOptions.Default;
  if FeatureEnabled(AFeatures, 'noreferrer') then
    Opts.UseSourceReferrer := False
  else
    Opts.Referrer := GetUrl;
  Result.NavigateResolved(Resolved, Opts);
end;

{ ---- frames ---- }

procedure TGpBrowsingContext.InstallFrameHook;
var
  Ctx: TGpBrowsingContext;
begin
  Ctx := Self;
  // Passed directly as an argument (see AttachDocument for why).
  GpAttachFrameContext(FFrameElement, Self, GetDocument,
    procedure(const ASource: string; ASrcDoc: Boolean)
      begin
        Ctx.LoadFrameSource(ASource, ASrcDoc);
      end,
    procedure
      begin
        Ctx.FFrameElement := nil;
      end);
end;

procedure TGpBrowsingContext.LoadFrameSource(const ASource: string; ASrcDoc: Boolean);
var
  Doc: TGpDocument;
  Opts: TGpNavigationOptions;
  U: TGpUrl;
begin
  if not IsFrameIn(FParent.Document) then
    Exit;
  if ASrcDoc then
  begin
    Doc := TGpDocument.Parse(ASource, ScriptingEnabled);
    Doc.URL := 'about:srcdoc';
    Doc.Referrer := FParent.GetUrl;
    CommitDocument(Doc, 'about:srcdoc', True);
    RunLoadPipeline(Doc);
  end
  else if Trim(ASource) = '' then
  begin
    if GetUrl <> 'about:blank' then
    begin
      Opts := TGpNavigationOptions.Default;
      if TGpUrl.TryParse('about:blank', U) then
        NavigateResolved(U, Opts);
    end;
  end
  else
  begin
    var Base: TGpUrl;
    if not (TGpUrl.TryParse(FFrameOwner.BaseURI, Base) and
      TGpUrl.TryResolve(Base, ASource, U)) and not TGpUrl.TryParse(ASource, U) then
      Exit;
    var Ancestor := FParent;
    while Ancestor <> nil do
    begin
      if StripFragment(Ancestor.Url) = StripFragment(U.Serialize) then
        Exit; // avoid recursive loads from a frame's src
      Ancestor := Ancestor.Parent;
    end;
    Opts := TGpNavigationOptions.Default;
    Opts.Referrer := FFrameOwner.URL;
    NavigateResolved(U, Opts);
  end;
end;

function TGpBrowsingContext.CreateChildForFrame(AFrameElement: TGpElement): TGpBrowsingContext;
const
  MaxFrameDepth = 32;
begin
  Result := nil;
  if (AFrameElement = nil) or (AFrameElement.OwnerDocument <> GetDocument) or
    not ((AFrameElement is TGpHTMLIFrameElement) or (AFrameElement is TGpHTMLFrameElement)) then
    Exit;
  if GpFrameContextObject(AFrameElement) <> nil then
    Exit(TGpBrowsingContext(GpFrameContextObject(AFrameElement)));
  // Bound synchronous nesting even when frame URLs redirect.
  var Ancestor := Self;
  for var Depth := 1 to MaxFrameDepth do
  begin
    Ancestor := Ancestor.Parent;
    if Ancestor = nil then
      Break;
  end;
  if Ancestor <> nil then
    Exit;
  Result := TGpBrowsingContext.Create(FLoader);
  Result.FParent := Self;
  Result.FFrameElement := AFrameElement;
  Result.FFrameOwner := GetDocument;
  Result.FName := AFrameElement.GetAttributeOrDefault('name', '');
  Result.FSandbox := AFrameElement.GetAttributeOrDefault('sandbox', '');
  Result.FInheritedOrigin := Origin;
  Result.FHasInheritedOrigin := True;
  FChildren.Add(Result);
  Result.InstallFrameHook;
end;

function TGpBrowsingContext.IsFrameIn(ADocument: TGpDocument): Boolean;
begin
  Result := (FFrameElement <> nil) and (FFrameOwner = ADocument) and
    (FFrameElement.OwnerDocument = ADocument) and FFrameElement.IsConnected;
end;

procedure TGpBrowsingContext.SyncFrames;
var
  Doc: TGpDocument;
  Present: TArray<TGpElement>;
  Child: TGpBrowsingContext;
  SrcDoc, Src: string;
  I: Integer;

  procedure Collect(const ATag: string);
  var
    Prep: TGpHTMLCollection;
    El: TGpElement;
  begin
    Prep := Doc.GetElementsByTagName(ATag);
    try
      for El in Prep do
      begin
        SetLength(Present, Length(Present) + 1);
        Present[High(Present)] := El;
      end;
    finally
      Prep.Free;
    end;
  end;

begin
  Doc := GetDocument;
  if Doc = nil then
    Exit;
  Present := nil;
  Collect('iframe');
  Collect('frame');
  // Inactive history documents keep their own contexts until eviction.
  for I := FChildren.Count - 1 downto 0 do
  begin
    Child := FChildren[I];
    if (Child.FFrameElement = nil) or ((Child.FFrameOwner = Doc) and
      not Child.IsFrameIn(Doc)) then
    begin
      FChildren.Delete(I);
      Child.Free;
    end;
  end;
  // Create and load contexts for new frames.
  for var El in Present do
  begin
    if GpFrameContextObject(El) <> nil then
      Continue;
    Child := CreateChildForFrame(El);
    if Child = nil then
      Continue;
    if El.HasAttribute('srcdoc') then
    begin
      SrcDoc := El.GetAttributeOrDefault('srcdoc', '');
      Child.LoadFrameSource(SrcDoc, True);
    end
    else
    begin
      Src := El.GetAttributeOrDefault('src', '');
      if Src <> '' then
        Child.LoadFrameSource(Src, False);
    end;
  end;
end;

end.
