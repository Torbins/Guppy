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
// contexts are borrowed and must not be freed by the caller. Frame
// elements must not be freed while attached (SyncFrames/destruction
// detach first). Documents handed out (Document, Navigate results,
// history entries) are non-owning views tied to entry lifetime.
// No load-pipeline events yet (DOMContentLoaded/load are step 50);
// traversal fires popstate and fragment changes fire hashchange on the
// document's window event target.

unit Gp.BrowsingContext;

{$ALIGN 8}
{$MINENUMSIZE 4}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

interface

uses
  System.SysUtils, System.Generics.Collections,
  Gp.Base, Gp.Url, Gp.Loader, Gp.Dom, Gp.Dom.HtmlElements, Gp.Events;

const
  GpBrowsingContextUnitVersion = 1;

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
  end;

  TGpBrowsingContext = class
  strict private
    type
      TEntry = record
        Url: string;
        Doc: TGpDocument;   // owned iff DocOwned
        DocOwned: Boolean;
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
      FSandbox: string;              // raw sandbox attribute; enforcement is 57
      FDataNavigationAllowed: Boolean;
      FJavascriptHandler: TGpJavascriptHandler;
      FInheritedOrigin: TGpUrlOrigin;
      FHasInheritedOrigin: Boolean;
    function GetDocument: TGpDocument;
    function GetUrl: string;
    function GetTitle: string;
    function GetTop: TGpBrowsingContext;
    function GetOrigin: TGpUrlOrigin;
    function CurrentEntry: TEntry;
    procedure AttachDocument(ADocument: TGpDocument);
    procedure DetachDocument(ADocument: TGpDocument);
    procedure HandleDocumentRequest(const ARequest: TGpNavigationRequest);
    function ResolveInputUrl(const AInput: string; out AUrl: TGpUrl): Boolean;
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
    procedure InstallFrameHook;
    procedure LoadFrameSource(const ASource: string; ASrcDoc: Boolean);
    procedure FirePopState(ADocument: TGpDocument);
    procedure FireHashChange(ADocument: TGpDocument; const AOldUrl, ANewUrl: string);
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
      entry's URL. Cross-origin URLs are rejected. }
    function PushSameDocumentEntry(const AUrl: string): TGpNavResult;
    function ReplaceCurrentEntryUrl(const AUrl: string): TGpNavResult;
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
    { Creates (or returns) the child context for a frame element and
      navigates it to src/srcdoc. The child is owned by this context. }
    function CreateChildForFrame(AFrameElement: TGpElement): TGpBrowsingContext;
    { Reconciles child contexts with the current document's iframe/frame
      elements: creates contexts for new frames, loads their sources,
      and frees contexts whose frame left the document. }
    procedure SyncFrames;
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
  end;

implementation

{ ---- helpers ---- }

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
  E.Url := 'about:blank';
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
  end;
end;

procedure TGpBrowsingContext.DetachDocument(ADocument: TGpDocument);
begin
  if (ADocument <> nil) and (GpDocumentBrowsingContext(ADocument) = Self) then
  begin
    GpSetDocumentNavigationHook(ADocument, nil);
    GpSetDocumentBrowsingContext(ADocument, nil);
  end;
end;

procedure TGpBrowsingContext.HandleDocumentRequest(const ARequest: TGpNavigationRequest);
var
  Opts: TGpNavigationOptions;
  TargetCtx: TGpBrowsingContext;
begin
  Opts := TGpNavigationOptions.Default;
  Opts.Referrer := ARequest.Referrer;
  TargetCtx := ResolveTarget(ARequest.Target);
  if ARequest.Kind = gpNavKindReload then
    TargetCtx.Reload
  else
  begin
    Opts.ReplaceCurrent := ARequest.Kind = gpNavKindReplace;
    Opts.Target := ''; // already resolved above; Navigate would re-resolve
    TargetCtx.Navigate(ARequest.Url, Opts);
  end;
end;

{ ---- entry bookkeeping ---- }

function TGpBrowsingContext.CurrentEntry: TEntry;
begin
  Result.Url := '';
  Result.Doc := nil;
  Result.DocOwned := False;
  if (FIndex >= 0) and (FIndex < FEntries.Count) then
    Result := FEntries[FIndex];
end;

procedure TGpBrowsingContext.FreeEntryDoc(const AEntry: TEntry);
begin
  if AEntry.DocOwned and (AEntry.Doc <> nil) then
  begin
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
  if FFrameElement <> nil then
    GpSetFrameContentDocument(FFrameElement, GetDocument);
end;

procedure TGpBrowsingContext.CommitDocument(ADocument: TGpDocument; const AUrl: string;
  AReplace: Boolean);
var
  E: TEntry;
begin
  AttachDocument(ADocument);
  if AReplace and (FIndex >= 0) and (FIndex < FEntries.Count) then
  begin
    FreeEntryDoc(FEntries[FIndex]);
    E.Url := AUrl;
    E.Doc := ADocument;
    E.DocOwned := True;
    FEntries[FIndex] := E;
  end
  else
  begin
    TruncateForward;
    E.Url := AUrl;
    E.Doc := ADocument;
    E.DocOwned := True;
    FEntries.Add(E);
    FIndex := FEntries.Count - 1;
  end;
  UpdateFrameContent;
end;

{ ---- navigation ---- }

function TGpBrowsingContext.ResolveInputUrl(const AInput: string; out AUrl: TGpUrl): Boolean;
var
  Base: TGpUrl;
begin
  Result := False;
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
      Result := TGpDocument.Parse(Text)
    else
      Result := TGpDocument.Parse('');
  end
  else if Pos('text/', AResource.Essence) = 1 then
  begin
    if AResource.TryDecodeText(Text) then
      Result := TGpDocument.Parse('<pre>' + EscapeText(Text) + '</pre>')
    else
      Result := TGpDocument.Parse('');
  end
  else
    Result := TGpDocument.Parse('');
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
  Doc := TGpDocument.Parse(R.Text);
  Doc.URL := CurrentUrl;
  if AOptions.Referrer <> '' then
    Doc.Referrer := AOptions.Referrer;
  CommitDocument(Doc, CurrentUrl, True);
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
        Doc := TGpDocument.Parse('');
        Doc.URL := UrlStr;
        if AOptions.Referrer <> '' then
          Doc.Referrer := AOptions.Referrer;
        CommitDocument(Doc, UrlStr, AOptions.ReplaceCurrent);
        Exit(TGpNavResult.Ok(Doc));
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
      E.Url := UrlStr;
      E.Doc := Doc;
      E.DocOwned := False;
      FEntries.Add(E);
      FIndex := FEntries.Count - 1;
    end;
    UpdateFrameContent;
    FireHashChange(Doc, OldUrl, UrlStr);
    Exit(TGpNavResult.Ok(Doc));
  end;

  LoadRes := FLoader.Load(UrlStr);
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
  CommitDocument(Doc, FinalUrl, AOptions.ReplaceCurrent);
  Result := TGpNavResult.Ok(Doc);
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
  Doc: TGpDocument;
begin
  Result := False;
  if ADelta = 0 then
    Exit(Reload.IsOk);
  NI := FIndex + ADelta;
  if (NI < 0) or (NI >= FEntries.Count) then
    Exit;
  FIndex := NI;
  Doc := FEntries[NI].Doc;
  if Doc <> nil then
    Doc.URL := FEntries[NI].Url;
  UpdateFrameContent;
  FirePopState(Doc);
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
  Result.Url := '';
  Result.Title := '';
  Result.Document := nil;
  if (AIndex >= 0) and (AIndex < FEntries.Count) then
  begin
    Result.Url := FEntries[AIndex].Url;
    Result.Document := FEntries[AIndex].Doc;
    if Result.Document <> nil then
      Result.Title := Result.Document.Title;
  end;
end;

function TGpBrowsingContext.PushSameDocumentEntry(const AUrl: string): TGpNavResult;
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
  E.Url := Resolved.Serialize;
  E.Doc := Doc;
  E.DocOwned := False;
  FEntries.Add(E);
  FIndex := FEntries.Count - 1;
  Doc.URL := E.Url;
  UpdateFrameContent;
  Result := TGpNavResult.Ok(Doc);
end;

function TGpBrowsingContext.ReplaceCurrentEntryUrl(const AUrl: string): TGpNavResult;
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
  Result := FChildren.ToArray;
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
  if (T = '') or SameText(T, '_blank') then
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
  if AUrl = '' then
  begin
    if TGpUrl.TryParse('about:blank', Resolved) then
      Result.NavigateResolved(Resolved, Opts);
  end
  else
    Result.Navigate(AUrl, Opts);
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
      end);
end;

procedure TGpBrowsingContext.LoadFrameSource(const ASource: string; ASrcDoc: Boolean);
var
  Doc: TGpDocument;
  Opts: TGpNavigationOptions;
  U: TGpUrl;
begin
  if ASrcDoc then
  begin
    Doc := TGpDocument.Parse(ASource);
    Doc.URL := 'about:srcdoc';
    if FParent <> nil then
      Doc.Referrer := FParent.GetUrl;
    CommitDocument(Doc, 'about:srcdoc', True);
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
    Navigate(ASource);
end;

function TGpBrowsingContext.CreateChildForFrame(AFrameElement: TGpElement): TGpBrowsingContext;
begin
  Result := nil;
  if AFrameElement = nil then
    Exit;
  if GpFrameContextObject(AFrameElement) <> nil then
    Exit(TGpBrowsingContext(GpFrameContextObject(AFrameElement)));
  Result := TGpBrowsingContext.Create(FLoader);
  Result.FParent := Self;
  Result.FFrameElement := AFrameElement;
  Result.FName := AFrameElement.GetAttributeOrDefault('name', '');
  Result.FSandbox := AFrameElement.GetAttributeOrDefault('sandbox', '');
  Result.FInheritedOrigin := Origin;
  Result.FHasInheritedOrigin := True;
  FChildren.Add(Result);
  Result.InstallFrameHook;
end;

procedure TGpBrowsingContext.SyncFrames;
var
  Doc: TGpDocument;
  Present: TArray<TGpElement>;
  Child: TGpBrowsingContext;
  SrcDoc, Src: string;
  IsPresent: Boolean;
  I: Integer;

  procedure Collect(const ATag: string);
  var
    Prep: TGpHTMLCollection;
    El: TGpElement;
    Tmp: TArray<TGpElement>;
  begin
    Prep := Doc.GetElementsByTagName(ATag);
    try
      Tmp := nil;
      for El in Prep do
      begin
        SetLength(Tmp, Length(Tmp) + 1);
        Tmp[High(Tmp)] := El;
      end;
      for El in Tmp do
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
  // Free contexts whose frame left the document.
  for I := High(FChildren.ToArray) downto 0 do
  begin
    Child := FChildren[I];
    if Child.FFrameElement = nil then
      Continue;
    IsPresent := False;
    for var El in Present do
      if El = Child.FFrameElement then
      begin
        IsPresent := True;
        Break;
      end;
    if not IsPresent then
    begin
      FChildren.Remove(Child);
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
