{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

// Gp.Window - Window / global scope WebIDL surface and embedder hooks.

unit Gp.Window;

{$ALIGN 8}
{$MINENUMSIZE 4}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

interface

uses
  System.SysUtils,
  Gp.Dom, Gp.Events, Gp.Url, Gp.Viewport, Gp.Cssom, Gp.Css, Gp.EventLoop;

type
  TGpWindow = class;
  TGpWindowProxy = class;
  TGpPlugin = class;

  { Optional host operations for an embedded window. }
  TGpWindowAlertHandler = reference to procedure(const AMessage: string);
  TGpWindowConfirmHandler = reference to function(const AMessage: string): Boolean;
  TGpWindowPromptHandler = reference to function(const AMessage, ADefault: string;
    out AValue: string): Boolean;
  TGpWindowPrintHandler = reference to procedure;
  TGpWindowOpenHandler = reference to function(const AUrl, ATarget, AFeatures: string): TGpWindowProxy;

  TGpWindowProxy = class(TGpEventTarget)
  strict private
    FWindow: TGpWindow;
  public
    constructor Create(const AWindow: TGpWindow);
    property Window: TGpWindow read FWindow;
  end;

  TGpLocation = class(TObject)
  strict private
    FHref: string;
    FDocument: TGpDocument;
    FAncestorOrigins: TGpDOMStringList;
    function GetHref: string;
    function GetOrigin: string;
    function GetProtocol: string;
    function GetHost: string;
    function GetHostName: string;
    function GetPort: string;
    function GetPathName: string;
    function GetSearch: string;
    function GetHash: string;
    procedure SetProtocol(const AValue: string);
    procedure SetHost(const AValue: string);
    procedure SetHostName(const AValue: string);
    procedure SetPort(const AValue: string);
    procedure SetPathName(const AValue: string);
    procedure SetSearch(const AValue: string);
    procedure SetHash(const AValue: string);
  public
    constructor Create(const ADocument: TGpDocument = nil);
    destructor Destroy; override;
    procedure Assign(const AUrl: string);
    procedure Replace(const AUrl: string);
    procedure Reload;
    property Href: string read GetHref write Assign;
    property Origin: string read GetOrigin;
    property Protocol: string read GetProtocol write SetProtocol;
    property Host: string read GetHost write SetHost;
    property HostName: string read GetHostName write SetHostName;
    property Port: string read GetPort write SetPort;
    property PathName: string read GetPathName write SetPathName;
    property Search: string read GetSearch write SetSearch;
    property Hash: string read GetHash write SetHash;
    property AncestorOrigins: TGpDOMStringList read FAncestorOrigins;
  end;

  { Session history hooks (49). The owning browsing context installs them
    when it attaches the document; the context outlives every document of
    its history, so the borrowed references stay valid. Without hooks the
    methods are no-ops and Length reports 1 (standalone document). }
  TGpHistoryGoProc = reference to procedure(const ADelta: Integer);
  TGpHistoryLengthProc = reference to function: Integer;
  TGpHistoryStateProc = reference to function: TObject;
  TGpHistorySameDocumentProc = reference to function(const AUrl: string;
    const AState: TObject): Boolean;

  TGpHistory = class(TObject)
  strict private
    FScrollRestoration: string;
    FGo: TGpHistoryGoProc;
    FGetLength: TGpHistoryLengthProc;
    FGetState: TGpHistoryStateProc;
    FPush: TGpHistorySameDocumentProc;
    FReplace: TGpHistorySameDocumentProc;
    function GetLength: Cardinal;
    function GetState: TObject;
  public
    constructor Create;
    procedure InstallSessionHistory(const AGo: TGpHistoryGoProc;
      const ALength: TGpHistoryLengthProc; const AState: TGpHistoryStateProc;
      const APush: TGpHistorySameDocumentProc;
      const AReplace: TGpHistorySameDocumentProc);
    { Go(0) reloads the current entry (the context's Go contract). }
    procedure Go(const ADelta: Integer = 0);
    procedure Back;
    procedure Forward;
    { AUrl '' keeps the current URL; cross-origin URLs are rejected by the
      context and ignored here (the IDL throw is not modeled). ATitle is
      accepted and ignored, as browsers do. State objects are borrowed:
      the caller keeps them alive for the entry's lifetime; nothing frees
      them. }
    procedure PushState(const AData: TObject; const ATitle: string;
      const AUrl: string = '');
    procedure ReplaceState(const AData: TObject; const ATitle: string;
      const AUrl: string = '');
    property Length: Cardinal read GetLength;
    property ScrollRestoration: string read FScrollRestoration write FScrollRestoration;
    property State: TObject read GetState;
  end;

  TGpStorageManager = class(TObject) end;
  TGpPermissions = class(TObject) end;

  TGpUserActivation = class(TObject)
  strict private
    FHasBeenActive: Boolean;
    FIsActive: Boolean;
  public
    constructor Create;
    property HasBeenActive: Boolean read FHasBeenActive;
    property IsActive: Boolean read FIsActive;
  end;

  TGpMimeType = class(TObject)
  strict private
    FType_: string;
    FDescription: string;
    FSuffixes: string;
    FEnabledPlugin: TGpPlugin;
  public
    constructor Create(const AType: string; const ADescription: string = '';
      const ASuffixes: string = '');
    // WebIDL `type` is a Delphi reserved word; the conformance test maps it.
    property Type_: string read FType_;
    property Description: string read FDescription;
    property Suffixes: string read FSuffixes;
    property EnabledPlugin: TGpPlugin read FEnabledPlugin;
  end;

  TGpMimeTypeArray = class(TObject)
  strict private
    FCount: Cardinal;
  public
    constructor Create;
    destructor Destroy; override;
    // Staged: the embedded list is not populated yet.
    function Item(AIndex: Integer): TGpMimeType;
    function NamedItem(const AName: string): TGpMimeType;
    property Length: Cardinal read FCount;
  end;

  TGpPlugin = class(TObject)
  strict private
    FName: string;
    FDescription: string;
    FFilename: string;
    FLength: Cardinal;
  public
    constructor Create(const AName: string; const ADescription: string = '';
      const AFilename: string = '');
    property Name: string read FName;
    property Description: string read FDescription;
    property Filename: string read FFilename;
    property Length: Cardinal read FLength; // staged: embedded mimeTypes not modeled
    function Item(AIndex: Integer): TGpMimeType;
    function NamedItem(const AName: string): TGpMimeType;
  end;

  TGpPluginArray = class(TObject)
  strict private
    FCount: Cardinal;
  public
    constructor Create;
    destructor Destroy; override;
    procedure Refresh;
    function Item(AIndex: Integer): TGpPlugin;
    function NamedItem(const AName: string): TGpPlugin;
    property Length: Cardinal read FCount;
  end;

  TGpNavigator = class(TObject)
  strict private
    FAppCodeName: string;
    FAppName: string;
    FAppVersion: string;
    FUserAgent: string;
    FProduct: string;
    FProductSub: string;
    FLanguage: string;
    FLanguages: TGpDOMStringList;
    FPlatform: string;
    FVendor: string;
    FVendorSub: string;
    FBuildID: string;
    FOscpu: string;
    FOnLine: Boolean;
    FCookieEnabled: Boolean;
    FDoNotTrack: string;
    FMaxTouchPoints: Integer;
    FHardwareConcurrency: Cardinal;
    FWebdriver: Boolean;
    FGlobalPrivacyControl: Boolean;
    FPdfViewerEnabled: Boolean;
    FTestTrialGatedAttribute: Boolean;
    FStorage: TGpStorageManager;
    FPermissions: TGpPermissions;
    FMimeTypes: TGpMimeTypeArray;
    FPlugins: TGpPluginArray;
    FUserActivation: TGpUserActivation;
    // Staged service objects (presence only; real types land with their specs):
    FMediaCapabilities: TObject;
    FConnection: TObject;
    FActiveVRDisplays: TObject;
    FXr: TObject;
    FSerial: TObject;
    FMediaDevices: TObject;
    FServiceWorker: TObject;
    FCredentials: TObject;
    FClipboard: TObject;
    FMediaSession: TObject;
    FAudioSession: TObject;
    FWakeLock: TObject;
    FLogin: TObject;
    FModelContext: TObject;
    FGeolocation: TObject;
    FLocks: TObject;
  public
    constructor Create;
    destructor Destroy; override;
    procedure RegisterProtocolHandler(const AScheme, AUrl: string);
    function TaintEnabled: Boolean;
    function JavaEnabled: Boolean;
    function Vibrate(const APattern: TObject): Boolean;
    function GetGamepads: TArray<TObject>;
    function GetVRDisplays: TObject;
    function RequestVRServiceTest: TObject;
    function RequestMIDIAccess(const AOptions: string = ''): TObject;
    function SendBeacon(const AUrl: string; const AData: TObject = nil): Boolean;
    function RequestMediaKeySystemAccess(const AKeySystem: string;
      const AConfigurations: TArray<TObject>): TObject;
    function Share(const AData: TObject = nil): TObject;
    function CanShare(const AData: TObject = nil): Boolean;
    function GetAutoplayPolicy(const ATarget: TObject): TObject;
    property AppCodeName: string read FAppCodeName;
    property AppName: string read FAppName;
    property AppVersion: string read FAppVersion;
    property UserAgent: string read FUserAgent;
    property Product: string read FProduct;
    property ProductSub: string read FProductSub;
    property Language: string read FLanguage;
    property Languages: TGpDOMStringList read FLanguages;
    property Platform: string read FPlatform;
    property Vendor: string read FVendor;
    property VendorSub: string read FVendorSub;
    property BuildID: string read FBuildID;
    property Oscpu: string read FOscpu;
    property OnLine: Boolean read FOnLine;
    property CookieEnabled: Boolean read FCookieEnabled;
    property DoNotTrack: string read FDoNotTrack;
    property MaxTouchPoints: Integer read FMaxTouchPoints;
    property HardwareConcurrency: Cardinal read FHardwareConcurrency;
    property Webdriver: Boolean read FWebdriver;
    property GlobalPrivacyControl: Boolean read FGlobalPrivacyControl;
    property PdfViewerEnabled: Boolean read FPdfViewerEnabled;
    property TestTrialGatedAttribute: Boolean read FTestTrialGatedAttribute;
    property Storage: TGpStorageManager read FStorage;
    property Permissions: TGpPermissions read FPermissions;
    property MimeTypes: TGpMimeTypeArray read FMimeTypes;
    property Plugins: TGpPluginArray read FPlugins;
    property UserActivation: TGpUserActivation read FUserActivation;
    property MediaCapabilities: TObject read FMediaCapabilities;
    property Connection: TObject read FConnection;
    property ActiveVRDisplays: TObject read FActiveVRDisplays;
    property Xr: TObject read FXr;
    property Serial: TObject read FSerial;
    property MediaDevices: TObject read FMediaDevices;
    property ServiceWorker: TObject read FServiceWorker;
    property Credentials: TObject read FCredentials;
    property Clipboard: TObject read FClipboard;
    property MediaSession: TObject read FMediaSession;
    property AudioSession: TObject read FAudioSession;
    property WakeLock: TObject read FWakeLock;
    property Login: TObject read FLogin;
    property ModelContext: TObject read FModelContext;
    property Geolocation: TObject read FGeolocation;
    property Locks: TObject read FLocks;
  end;

  TGpStorageEntry = record
    Key: string;
    Value: string;
  end;

  TGpStorage = class(TObject)
  strict private
    FEntries: TArray<TGpStorageEntry>;
    function GetLength: Integer;
    function FindIndex(const AKey: string): Integer;
  public
    constructor Create;
    destructor Destroy; override;
    property Length: Integer read GetLength;
    // IDL key(index): '' when out of range (DOMString? null staged as '').
    function Key(AIndex: Integer): string;
    function GetItem(const AKey: string): string;
    procedure SetItem(const AKey, AValue: string);
    procedure RemoveItem(const AKey: string);
    procedure Clear;
  end;

  TGpExternal = class(TObject)
  public
    procedure AddSearchProvider;
    function IsSearchProviderInstalled: Boolean;
  end;

  TGpIdleDeadline = class(TObject)
  strict private
    FDidTimeout: Boolean;
  public
    function TimeRemaining: Double;
    property DidTimeout: Boolean read FDidTimeout;
  end;

  TGpCloseWatcherOptions = record
    Signal: TObject;
  end;

  TGpCloseWatcher = class(TGpEventTarget)
  strict private
    FActive: Boolean;
    FSignal: TGpAbortSignal; // borrowed; must outlive the watcher
    function GetOnCancel: TGpEventHandler;
    procedure SetOnCancel(const AValue: TGpEventHandler);
    function GetOnClose: TGpEventHandler;
    procedure SetOnClose(const AValue: TGpEventHandler);
  public
    constructor Create(const AOptions: TGpCloseWatcherOptions);
    procedure RequestClose;
    procedure Close;
    { WebIDL destroy(): deactivates the watcher (no events fire). This is
      a plain method shadowing the destructor name; Free still runs the
      inherited destructor. }
    procedure Destroy;
    property OnCancel: TGpEventHandler read GetOnCancel write SetOnCancel;
    property OnClose: TGpEventHandler read GetOnClose write SetOnClose;
  end;

  // ==== Navigation API =================================================

  { Session-navigation hooks (49). The owning browsing context installs
    them via TGpNavigation.InstallSessionNavigation when it attaches the
    document; the context outlives every attached document, so the
    borrowed references stay valid. Without hooks the methods are no-ops
    and Entries is empty. }
  TGpNavigationEntryView = record
    Url: string;
    Key: string;
    Index: Int64;
    SameDocument: Boolean;
    State: TObject; // borrowed history state; never freed here
  end;

  TGpNavigationSnapshotProc =
    reference to function(out ACurrentIndex: Integer): TArray<TGpNavigationEntryView>;
  TGpNavigationCanGoProc = reference to function: Boolean;
  TGpNavigationGoProc = reference to function(const ADelta: Integer): Boolean;
  TGpNavigationLoadProc = reference to function(const AUrl: string;
    AReplace: Boolean): Boolean;
  TGpNavigationRunProc = reference to function: Boolean;
  TGpNavigationStateProc = reference to procedure(const AState: TObject);

  TGpNavigationHistoryEntry = class(TGpEventTarget)
  strict private
    FUrl: string;
    FKey: string;
    FId: string;
    FIndex: Int64;
    FSameDocument: Boolean;
    FState: TObject; // borrowed history state; never freed here
    function GetOnDispose: TGpEventHandler;
    procedure SetOnDispose(const AValue: TGpEventHandler);
  public
    constructor Create(const AUrl, AKey, AId: string; const AIndex: Int64;
      const ASameDocument: Boolean; const AState: TObject = nil);
    { Engine-side resync: mirror the latest session snapshot into this view
      object so references handed out by TGpNavigation.Entries/CurrentEntry
      stay valid across resyncs (no free/recreate churn). Not a WebIDL
      member. }
    procedure Update(const AUrl, AKey, AId: string; const AIndex: Int64;
      const ASameDocument: Boolean; const AState: TObject);
    property Url: string read FUrl;
    property Key: string read FKey;
    property Id: string read FId;
    property Index: Int64 read FIndex;
    property SameDocument: Boolean read FSameDocument;
    property OnDispose: TGpEventHandler read GetOnDispose write SetOnDispose;
    function GetState: TObject;
  end;

  TGpNavigationActivation = class(TObject)
  strict private
    FFrom: TGpNavigationHistoryEntry;
    FEntry: TGpNavigationHistoryEntry;
    FNavigationType: string;
  public
    constructor Create(const AFrom, AEntry: TGpNavigationHistoryEntry;
      const ANavigationType: string);
    property From: TGpNavigationHistoryEntry read FFrom;
    property Entry: TGpNavigationHistoryEntry read FEntry;
    property NavigationType: string read FNavigationType;
  end;

  TGpNavigationDestination = class(TGpEventTarget)
  strict private
    FUrl: string;
    FKey: string;
    FId: string;
    FIndex: Int64;
    FSameDocument: Boolean;
  public
    constructor Create(const AUrl, AKey, AId: string; const AIndex: Int64;
      const ASameDocument: Boolean);
    property Url: string read FUrl;
    property Key: string read FKey;
    property Id: string read FId;
    property Index: Int64 read FIndex;
    property SameDocument: Boolean read FSameDocument;
    function GetState: TObject;
  end;

  TGpNavigationCurrentEntryChangeEvent = class(TGpEvent)
  strict private
    FNavigationType: string;
    FFrom: TGpNavigationHistoryEntry;
  public
    constructor Create(const AType: string; const ANavigationType: string;
      const AFrom: TGpNavigationHistoryEntry);
    property NavigationType: string read FNavigationType;
    property From: TGpNavigationHistoryEntry read FFrom;
  end;

  TGpNavigationPrecommitController = class(TObject)
  public
    procedure Redirect(const AUrl: string; const AOptions: string = '');
    procedure AddHandler(const AHandler: TProc);
  end;

  TGpNavigationTransition = class(TGpEventTarget)
  strict private
    FNavigationType: string;
    FFrom: TGpNavigationHistoryEntry;
    FTo: TGpNavigationDestination;
    FCommitted: Boolean;
    FFinished: Boolean;
  public
    constructor Create(const ANavigationType: string;
      const AFrom: TGpNavigationHistoryEntry;
      const ATo: TGpNavigationDestination);
    property NavigationType: string read FNavigationType;
    property From: TGpNavigationHistoryEntry read FFrom;
    // WebIDL `to` is a Delphi reserved word; the conformance test maps it.
    property To_: TGpNavigationDestination read FTo;
    property Committed: Boolean read FCommitted;
    property Finished: Boolean read FFinished;
  end;

  TGpNavigation = class(TGpEventTarget)
  strict private
    { Owned entry views, mirrored from the context snapshot on every
      access (in place, so handed-out references stay valid): ondispose
      delivery is staged. }
    FEntries: TArray<TGpNavigationHistoryEntry>;
    FCurrentIndex: Integer;
    FLastDestination: TGpNavigationDestination; // owned; replaced per event
    FTransition: TGpNavigationTransition;
    FActivation: TGpNavigationActivation;
    FSnapshot: TGpNavigationSnapshotProc;
    FCanGoBackProc: TGpNavigationCanGoProc;
    FCanGoForwardProc: TGpNavigationCanGoProc;
    FGoProc: TGpNavigationGoProc;
    FLoadProc: TGpNavigationLoadProc;
    FReloadProc: TGpNavigationRunProc;
    FStateProc: TGpNavigationStateProc;
    function GetOnNavigate: TGpEventHandler;
    procedure SetOnNavigate(const AValue: TGpEventHandler);
    function GetOnNavigateSuccess: TGpEventHandler;
    procedure SetOnNavigateSuccess(const AValue: TGpEventHandler);
    function GetOnNavigateError: TGpEventHandler;
    procedure SetOnNavigateError(const AValue: TGpEventHandler);
    function GetOnCurrentEntryChange: TGpEventHandler;
    procedure SetOnCurrentEntryChange(const AValue: TGpEventHandler);
    procedure SyncEntries;
    function FindEntryIndex(const AKey: string): Integer;
    function GetCurrentEntry: TGpNavigationHistoryEntry;
    function GetCanGoBack: Boolean;
    function GetCanGoForward: Boolean;
    function FireNavigateEvent(const ANavigationType, ADestUrl,
      ADestKey: string; const ADestIndex: Int64;
      const ADestSameDocument: Boolean; ACanIntercept: Boolean): Boolean;
    procedure RunTraverse(const ADelta: Integer);
  public
    constructor Create;
    destructor Destroy; override;
    procedure InstallSessionNavigation(const ASnapshot: TGpNavigationSnapshotProc;
      const ACanGoBack, ACanGoForward: TGpNavigationCanGoProc;
      const AGo: TGpNavigationGoProc; const ALoad: TGpNavigationLoadProc;
      const AReload: TGpNavigationRunProc;
      const AUpdateState: TGpNavigationStateProc);
    function Entries: TArray<TGpNavigationHistoryEntry>;
    property CurrentEntry: TGpNavigationHistoryEntry read GetCurrentEntry;
    procedure UpdateCurrentEntry(const AState: TObject);
    property Transition: TGpNavigationTransition read FTransition;
    property Activation: TGpNavigationActivation read FActivation;
    property CanGoBack: Boolean read GetCanGoBack;
    property CanGoForward: Boolean read GetCanGoForward;
    property OnNavigate: TGpEventHandler read GetOnNavigate write SetOnNavigate;
    property OnNavigateSuccess: TGpEventHandler read GetOnNavigateSuccess write SetOnNavigateSuccess;
    property OnNavigateError: TGpEventHandler read GetOnNavigateError write SetOnNavigateError;
    property OnCurrentEntryChange: TGpEventHandler read GetOnCurrentEntryChange write SetOnCurrentEntryChange;
    function Navigate(const AUrl: string; const AOptions: string = ''): TObject;
    function Reload(const AOptions: string = ''): TObject;
    function TraverseTo(const AKey: string; const AOptions: string = ''): TObject;
    function Back(const AOptions: string = ''): TObject;
    function Forward(const AOptions: string = ''): TObject;
  end;

  // NavigateEvent (Navigation API, W7; step 49 constructs and dispatches
  // it from TGpNavigation's navigation methods).
  TGpNavigateEvent = class(TGpEvent)
  strict private
    FNavigationType: string;
    FDestination: TGpNavigationDestination;
    FCanIntercept: Boolean;
    FUserInitiated: Boolean;
    FHashChange: Boolean;
    FSignal: TGpAbortSignal;
    FFormData: TObject; // the FormData class lands with the Fetch specs
    FDownloadRequest: string;
    FInfo: TObject;
    FHasUAVisualTransition: Boolean;
    FSourceElement: TGpElement;
  private
    { Engine-side interception state set by intercept(); read by the
      TGpNavigation dispatcher (same unit). Not a WebIDL member. }
    FIntercepted: Boolean;
  public
    constructor Create(const AType: string; const AInit: TGpEventInit;
      const ANavigationType: string; ADestination: TGpNavigationDestination;
      ACanIntercept, AUserInitiated, AHashChange: Boolean);
    procedure Intercept(const AOptions: string = '');
    procedure Scroll;
    property NavigationType: string read FNavigationType;
    property Destination: TGpNavigationDestination read FDestination;
    property CanIntercept: Boolean read FCanIntercept;
    property UserInitiated: Boolean read FUserInitiated;
    property HashChange: Boolean read FHashChange;
    property Signal: TGpAbortSignal read FSignal;
    property FormData: TObject read FFormData;
    property DownloadRequest: string read FDownloadRequest;
    property Info: TObject read FInfo;
    property HasUAVisualTransition: Boolean read FHasUAVisualTransition;
    property SourceElement: TGpElement read FSourceElement;
  end;

  // ==== Task scheduling (W7, staged: dom.enable_web_task_scheduling) =====

  TGpTaskSignal = class(TGpAbortSignal)
  strict private
    FPriority: string;
    function GetOnPriorityChange: TGpEventHandler;
    procedure SetOnPriorityChange(const AValue: TGpEventHandler);
  public
    constructor Create;
    // TaskSignal._any: staged - nil until the scheduler lands.
    class function Any(const ASignals: TArray<TGpAbortSignal>;
      const AInit: string = ''): TGpTaskSignal; static;
    property Priority: string read FPriority;
    property OnPriorityChange: TGpEventHandler read GetOnPriorityChange write SetOnPriorityChange;
  end;

  TGpScheduler = class(TObject)
  public
    // Staged: no task queue yet; both return nil (Promise stubs).
    function PostTask(const ACallback: TObject;
      const AOptions: string = ''): TObject;
    function Yield: TObject;
  end;

  TGpTaskController = class(TGpAbortController)
  public
    // Staged: accepted but not acted on until the scheduler lands.
    procedure SetPriority(const APriority: string);
  end;

  TGpTaskPriorityChangeEvent = class(TGpEvent)
  strict private
    FPreviousPriority: string;
  public
    property PreviousPriority: string read FPreviousPriority;
  end;

  // PromiseNativeHandler (Promise.webidl): marker for JS-owned native
  // promise handlers; no members.
  TGpPromiseNativeHandler = class(TObject) end;

  TGpWindow = class(TGpWindowEventTarget)
  strict private
    FWindowProxy: TGpWindowProxy;
    FDocument: TGpDocument;
    FViewport: TGpViewport; // borrowed while this window is displayed
    FLocation: TGpLocation;
    FHistory: TGpHistory;
    FNavigator: TGpNavigator;
    FExternal: TGpExternal;
    FScreen: TGpScreen;
    FVisualViewport: TGpVisualViewport;
    FStatus: string;
    FClosed: Boolean;
    FName: string;
    FLength: Cardinal;
    FTop: TGpWindowProxy;
    FParent: TGpWindowProxy;
    FOpener: TObject;
    FFrameElement: TGpElement;
    FClientInformation: TGpNavigator;
    FOrigin: string;
    FCrossOriginIsolated: Boolean;
    FIsSecureContext: Boolean;
    FNavigation: TGpNavigation;
    FCustomElements: TGpCustomElementRegistry;
    FLocationBar, FMenuBar, FPersonalBar, FScrollBars, FStatusBar, FToolBar: TGpBarProp;
    FEvent: TGpEvent;
    FFrames: TGpWindowProxy;
    FPerformance: TObject;
    FSessionStorage: TGpStorage;
    FLocalStorage: TGpStorage;
    FScheduler: TGpScheduler;
    FInstallTrigger: TObject;
    FPaintWorklet: TObject;
    FCookieStore: TObject;
    FDocumentPictureInPicture: TObject;
    FSpeechSynthesis: TObject;
    FIndexedDB: TObject;
    FCaches: TObject;
    FTrustedTypes: TObject;
    FFullScreen: Boolean;
    FOrientation: Integer;
    FOriginAgentCluster: Boolean;
    FAlertHandler: TGpWindowAlertHandler;
    FConfirmHandler: TGpWindowConfirmHandler;
    FPromptHandler: TGpWindowPromptHandler;
    FPrintHandler: TGpWindowPrintHandler;
    FOpenHandler: TGpWindowOpenHandler;
    { Timer handles this window created (timeouts/intervals/rAF/idle);
      cancelled on destruction so pending callbacks cannot outlive it. }
    FOwnedTimerHandles: TArray<Integer>;
    { matchMedia lists this window created; re-evaluated when the
      viewport fires 'resize' and freed with the window. }
    FMediaQueryLists: TArray<TGpCssMediaQueryList>;
    FMediaResizeHooked: Boolean;
    function GetInnerWidth: Double;
    function GetInnerHeight: Double;
    function GetHandler(AIndex: Integer): TGpEventHandler;
    procedure SetHandler(AIndex: Integer; const AValue: TGpEventHandler);
    function GetScrollX: Double;
    function GetPageXOffset: Double;
    function GetScrollY: Double;
    function GetPageYOffset: Double;
    function GetScreenX: Double;
    function GetScreenY: Double;
    function GetScreenLeft: Double;
    function GetScreenTop: Double;
    function GetOuterWidth: Double;
    function GetOuterHeight: Double;
    function GetDevicePixelRatio: Double;
    function GetScrollMaxX: Integer;
    function GetScrollMaxY: Integer;
    procedure TrackTimer(AHandle: Integer);
    procedure UntrackTimer(AHandle: Integer);
    function WindowMediaContext: TGpMediaContext;
  public
    constructor Create(const ADocument: TGpDocument);
    destructor Destroy; override;
    property Window: TGpWindowProxy read FWindowProxy;
    property Self: TGpWindowProxy read FWindowProxy;
    property Document: TGpDocument read FDocument;
    property Name: string read FName write FName;
    property Location: TGpLocation read FLocation;
    property History: TGpHistory read FHistory;
    property Navigator: TGpNavigator read FNavigator;
    property ClientInformation: TGpNavigator read FClientInformation;
    property External: TGpExternal read FExternal;
    property Screen: TGpScreen read FScreen;
    property VisualViewport: TGpVisualViewport read FVisualViewport;
    property Status: string read FStatus write FStatus;
    property Closed: Boolean read FClosed;
    property Length: Cardinal read FLength;
    property Top: TGpWindowProxy read FTop;
    property Parent: TGpWindowProxy read FParent;
    property Opener: TObject read FOpener;
    property FrameElement: TGpElement read FFrameElement;
    property InnerWidth: Double read GetInnerWidth;
    property InnerHeight: Double read GetInnerHeight;
    property Origin: string read FOrigin;
    property CrossOriginIsolated: Boolean read FCrossOriginIsolated;
    property IsSecureContext: Boolean read FIsSecureContext;
    property Navigation: TGpNavigation read FNavigation;
    property CustomElements: TGpCustomElementRegistry read FCustomElements;
    property LocationBar: TGpBarProp read FLocationBar;
    property MenuBar: TGpBarProp read FMenuBar;
    property PersonalBar: TGpBarProp read FPersonalBar;
    property ScrollBars: TGpBarProp read FScrollBars;
    property StatusBar: TGpBarProp read FStatusBar;
    property ToolBar: TGpBarProp read FToolBar;
    property Event: TGpEvent read FEvent;
    property Frames: TGpWindowProxy read FFrames;
    property ScrollX: Double read GetScrollX;
    property PageXOffset: Double read GetPageXOffset;
    property ScrollY: Double read GetScrollY;
    property PageYOffset: Double read GetPageYOffset;
    property ScreenX: Double read GetScreenX;
    property ScreenY: Double read GetScreenY;
    property ScreenLeft: Double read GetScreenLeft;
    property ScreenTop: Double read GetScreenTop;
    property OuterWidth: Double read GetOuterWidth;
    property OuterHeight: Double read GetOuterHeight;
    property Performance: TObject read FPerformance;
    property DevicePixelRatio: Double read GetDevicePixelRatio;
    property ScrollMaxX: Integer read GetScrollMaxX;
    property ScrollMaxY: Integer read GetScrollMaxY;
    property FullScreen: Boolean read FFullScreen write FFullScreen;
    property InstallTrigger: TObject read FInstallTrigger;
    property Orientation: Integer read FOrientation;
    property PaintWorklet: TObject read FPaintWorklet;
    property CookieStore: TObject read FCookieStore;
    property OriginAgentCluster: Boolean read FOriginAgentCluster;
    property DocumentPictureInPicture: TObject read FDocumentPictureInPicture;
    property SessionStorage: TGpStorage read FSessionStorage;
    property LocalStorage: TGpStorage read FLocalStorage;
    property SpeechSynthesis: TObject read FSpeechSynthesis;
    property IndexedDB: TObject read FIndexedDB;
    property Caches: TObject read FCaches;
    property Scheduler: TGpScheduler read FScheduler;
    property TrustedTypes: TObject read FTrustedTypes;
    property OnAbort: TGpEventHandler index 0 read GetHandler write SetHandler;
    property OnBlur: TGpEventHandler index 1 read GetHandler write SetHandler;
    property OnError: TGpEventHandler index 2 read GetHandler write SetHandler;
    property OnFocus: TGpEventHandler index 3 read GetHandler write SetHandler;
    property OnClick: TGpEventHandler index 4 read GetHandler write SetHandler;
    property OnLoad: TGpEventHandler index 5 read GetHandler write SetHandler;
    property OnResize: TGpEventHandler index 6 read GetHandler write SetHandler;
    property OnScroll: TGpEventHandler index 7 read GetHandler write SetHandler;
    property OnUnload: TGpEventHandler index 8 read GetHandler write SetHandler;
    property OnDeviceMotion: TGpEventHandler index 9 read GetHandler write SetHandler;
    property OnDeviceOrientation: TGpEventHandler index 10 read GetHandler write SetHandler;
    property OnDeviceOrientationAbsolute: TGpEventHandler index 11 read GetHandler write SetHandler;
    property OnUserProximity: TGpEventHandler index 12 read GetHandler write SetHandler;
    property OnDeviceLight: TGpEventHandler index 13 read GetHandler write SetHandler;
    property OnOrientationChange: TGpEventHandler index 14 read GetHandler write SetHandler;
    property OnVRDisplayConnect: TGpEventHandler index 15 read GetHandler write SetHandler;
    property OnVRDisplayDisconnect: TGpEventHandler index 16 read GetHandler write SetHandler;
    property OnVRDisplayActivate: TGpEventHandler index 17 read GetHandler write SetHandler;
    property OnVRDisplayDeactivate: TGpEventHandler index 18 read GetHandler write SetHandler;
    property OnVRDisplayPresentChange: TGpEventHandler index 19 read GetHandler write SetHandler;
    property OnCancel: TGpEventHandler index 20 read GetHandler write SetHandler;
    property OnAuxClick: TGpEventHandler index 21 read GetHandler write SetHandler;
    property OnBeforeInput: TGpEventHandler index 22 read GetHandler write SetHandler;
    property OnBeforeMatch: TGpEventHandler index 23 read GetHandler write SetHandler;
    property OnBeforeToggle: TGpEventHandler index 24 read GetHandler write SetHandler;
    property OnCanPlay: TGpEventHandler index 25 read GetHandler write SetHandler;
    property OnCanPlayThrough: TGpEventHandler index 26 read GetHandler write SetHandler;
    property OnChange: TGpEventHandler index 27 read GetHandler write SetHandler;
    property OnClose: TGpEventHandler index 28 read GetHandler write SetHandler;
    property OnContentVisibilityAutoStateChange: TGpEventHandler index 29 read GetHandler write SetHandler;
    property OnContextLost: TGpEventHandler index 30 read GetHandler write SetHandler;
    property OnContextMenu: TGpEventHandler index 31 read GetHandler write SetHandler;
    property OnCommand: TGpEventHandler index 32 read GetHandler write SetHandler;
    property OnContextRestored: TGpEventHandler index 33 read GetHandler write SetHandler;
    property OnCopy: TGpEventHandler index 34 read GetHandler write SetHandler;
    property OnCueChange: TGpEventHandler index 35 read GetHandler write SetHandler;
    property OnCut: TGpEventHandler index 36 read GetHandler write SetHandler;
    property OnDblClick: TGpEventHandler index 37 read GetHandler write SetHandler;
    property OnDrag: TGpEventHandler index 38 read GetHandler write SetHandler;
    property OnDragEnd: TGpEventHandler index 39 read GetHandler write SetHandler;
    property OnDragEnter: TGpEventHandler index 40 read GetHandler write SetHandler;
    property OnDragExit: TGpEventHandler index 41 read GetHandler write SetHandler;
    property OnDragLeave: TGpEventHandler index 42 read GetHandler write SetHandler;
    property OnDragOver: TGpEventHandler index 43 read GetHandler write SetHandler;
    property OnDragStart: TGpEventHandler index 44 read GetHandler write SetHandler;
    property OnDrop: TGpEventHandler index 45 read GetHandler write SetHandler;
    property OnDurationChange: TGpEventHandler index 46 read GetHandler write SetHandler;
    property OnEmptied: TGpEventHandler index 47 read GetHandler write SetHandler;
    property OnEnded: TGpEventHandler index 48 read GetHandler write SetHandler;
    property OnFormData: TGpEventHandler index 49 read GetHandler write SetHandler;
    property OnInput: TGpEventHandler index 50 read GetHandler write SetHandler;
    property OnInvalid: TGpEventHandler index 51 read GetHandler write SetHandler;
    property OnKeyDown: TGpEventHandler index 52 read GetHandler write SetHandler;
    property OnKeyPress: TGpEventHandler index 53 read GetHandler write SetHandler;
    property OnKeyUp: TGpEventHandler index 54 read GetHandler write SetHandler;
    property OnLoadedData: TGpEventHandler index 55 read GetHandler write SetHandler;
    property OnLoadedMetadata: TGpEventHandler index 56 read GetHandler write SetHandler;
    property OnLoadStart: TGpEventHandler index 57 read GetHandler write SetHandler;
    property OnMouseDown: TGpEventHandler index 58 read GetHandler write SetHandler;
    property OnMouseEnter: TGpEventHandler index 59 read GetHandler write SetHandler;
    property OnMouseLeave: TGpEventHandler index 60 read GetHandler write SetHandler;
    property OnMouseMove: TGpEventHandler index 61 read GetHandler write SetHandler;
    property OnMouseOut: TGpEventHandler index 62 read GetHandler write SetHandler;
    property OnMouseOver: TGpEventHandler index 63 read GetHandler write SetHandler;
    property OnMouseUp: TGpEventHandler index 64 read GetHandler write SetHandler;
    property OnWheel: TGpEventHandler index 65 read GetHandler write SetHandler;
    property OnPaste: TGpEventHandler index 66 read GetHandler write SetHandler;
    property OnPause: TGpEventHandler index 67 read GetHandler write SetHandler;
    property OnPlay: TGpEventHandler index 68 read GetHandler write SetHandler;
    property OnPlaying: TGpEventHandler index 69 read GetHandler write SetHandler;
    property OnProgress: TGpEventHandler index 70 read GetHandler write SetHandler;
    property OnRateChange: TGpEventHandler index 71 read GetHandler write SetHandler;
    property OnReset: TGpEventHandler index 72 read GetHandler write SetHandler;
    property OnScrollEnd: TGpEventHandler index 73 read GetHandler write SetHandler;
    property OnSecurityPolicyViolation: TGpEventHandler index 74 read GetHandler write SetHandler;
    property OnSeeked: TGpEventHandler index 75 read GetHandler write SetHandler;
    property OnSeeking: TGpEventHandler index 76 read GetHandler write SetHandler;
    property OnSelect: TGpEventHandler index 77 read GetHandler write SetHandler;
    property OnSlotChange: TGpEventHandler index 78 read GetHandler write SetHandler;
    property OnStalled: TGpEventHandler index 79 read GetHandler write SetHandler;
    property OnSubmit: TGpEventHandler index 80 read GetHandler write SetHandler;
    property OnSuspend: TGpEventHandler index 81 read GetHandler write SetHandler;
    property OnTimeUpdate: TGpEventHandler index 82 read GetHandler write SetHandler;
    property OnVolumeChange: TGpEventHandler index 83 read GetHandler write SetHandler;
    property OnWaiting: TGpEventHandler index 84 read GetHandler write SetHandler;
    property OnSelectStart: TGpEventHandler index 85 read GetHandler write SetHandler;
    property OnSelectionChange: TGpEventHandler index 86 read GetHandler write SetHandler;
    property OnToggle: TGpEventHandler index 87 read GetHandler write SetHandler;
    property OnPointerCancel: TGpEventHandler index 88 read GetHandler write SetHandler;
    property OnPointerDown: TGpEventHandler index 89 read GetHandler write SetHandler;
    property OnPointerUp: TGpEventHandler index 90 read GetHandler write SetHandler;
    property OnPointerMove: TGpEventHandler index 91 read GetHandler write SetHandler;
    property OnPointerOut: TGpEventHandler index 92 read GetHandler write SetHandler;
    property OnPointerOver: TGpEventHandler index 93 read GetHandler write SetHandler;
    property OnPointerEnter: TGpEventHandler index 94 read GetHandler write SetHandler;
    property OnPointerLeave: TGpEventHandler index 95 read GetHandler write SetHandler;
    property OnPointerRawUpdate: TGpEventHandler index 96 read GetHandler write SetHandler;
    property OnGotPointerCapture: TGpEventHandler index 97 read GetHandler write SetHandler;
    property OnLostPointerCapture: TGpEventHandler index 98 read GetHandler write SetHandler;
    property OnAnimationCancel: TGpEventHandler index 99 read GetHandler write SetHandler;
    property OnAnimationEnd: TGpEventHandler index 100 read GetHandler write SetHandler;
    property OnAnimationIteration: TGpEventHandler index 101 read GetHandler write SetHandler;
    property OnAnimationStart: TGpEventHandler index 102 read GetHandler write SetHandler;
    property OnTransitionCancel: TGpEventHandler index 103 read GetHandler write SetHandler;
    property OnTransitionEnd: TGpEventHandler index 104 read GetHandler write SetHandler;
    property OnTransitionRun: TGpEventHandler index 105 read GetHandler write SetHandler;
    property OnTransitionStart: TGpEventHandler index 106 read GetHandler write SetHandler;
    property OnWebKitAnimationEnd: TGpEventHandler index 107 read GetHandler write SetHandler;
    property OnWebKitAnimationIteration: TGpEventHandler index 108 read GetHandler write SetHandler;
    property OnWebKitAnimationStart: TGpEventHandler index 109 read GetHandler write SetHandler;
    property OnWebKitTransitionEnd: TGpEventHandler index 110 read GetHandler write SetHandler;
    property OnAfterPrint: TGpEventHandler index 111 read GetHandler write SetHandler;
    property OnBeforePrint: TGpEventHandler index 112 read GetHandler write SetHandler;
    property OnBeforeUnload: TGpEventHandler index 113 read GetHandler write SetHandler;
    property OnHashChange: TGpEventHandler index 114 read GetHandler write SetHandler;
    property OnLanguageChange: TGpEventHandler index 115 read GetHandler write SetHandler;
    property OnMessage: TGpEventHandler index 116 read GetHandler write SetHandler;
    property OnMessageError: TGpEventHandler index 117 read GetHandler write SetHandler;
    property OnOffline: TGpEventHandler index 118 read GetHandler write SetHandler;
    property OnOnline: TGpEventHandler index 119 read GetHandler write SetHandler;
    property OnPageHide: TGpEventHandler index 120 read GetHandler write SetHandler;
    property OnPageReveal: TGpEventHandler index 121 read GetHandler write SetHandler;
    property OnPageShow: TGpEventHandler index 122 read GetHandler write SetHandler;
    property OnPageSwap: TGpEventHandler index 123 read GetHandler write SetHandler;
    property OnPopState: TGpEventHandler index 124 read GetHandler write SetHandler;
    property OnRejectionHandled: TGpEventHandler index 125 read GetHandler write SetHandler;
    property OnStorage: TGpEventHandler index 126 read GetHandler write SetHandler;
    property OnUnhandledRejection: TGpEventHandler index 127 read GetHandler write SetHandler;
    property OnGamepadConnected: TGpEventHandler index 128 read GetHandler write SetHandler;
    property OnGamepadDisconnected: TGpEventHandler index 129 read GetHandler write SetHandler;
    property OnTouchStart: TGpEventHandler index 130 read GetHandler write SetHandler;
    property OnTouchEnd: TGpEventHandler index 131 read GetHandler write SetHandler;
    property OnTouchMove: TGpEventHandler index 132 read GetHandler write SetHandler;
    property OnTouchCancel: TGpEventHandler index 133 read GetHandler write SetHandler;
    property Viewport: TGpViewport read FViewport write FViewport;
    property AlertHandler: TGpWindowAlertHandler read FAlertHandler write FAlertHandler;
    property ConfirmHandler: TGpWindowConfirmHandler read FConfirmHandler write FConfirmHandler;
    property PromptHandler: TGpWindowPromptHandler read FPromptHandler write FPromptHandler;
    property PrintHandler: TGpWindowPrintHandler read FPrintHandler write FPrintHandler;
    property OpenHandler: TGpWindowOpenHandler read FOpenHandler write FOpenHandler;
    procedure Alert; overload;
    procedure Alert(const AMessage: string); overload;
    function Confirm(const AMessage: string = ''): Boolean;
    function Prompt(const AMessage: string = ''; const ADefault: string = ''): string;
    function TryPrompt(const AMessage, ADefault: string; out AValue: string): Boolean;
    procedure Print;
    function Open(const AUrl: string = ''; const ATarget: string = '';
      const AFeatures: string = ''): TGpWindowProxy;
    procedure Close;
    procedure Stop;
    procedure Focus;
    procedure Blur;
    procedure PostMessage(const AMessage: string; const ATargetOrigin: string); overload;
    procedure PostMessage2(const AMessage: string; const AOptions: string = ''); overload;
    procedure CaptureEvents;
    procedure ReleaseEvents;
    function GetSelection: TGpSelection;
    function GetComputedStyle(const AElt: TGpElement;
      const APseudoElt: string = ''): TObject;
    function MatchMedia(const AQuery: string): TGpCssMediaQueryList;
    procedure MoveTo(const AX, AY: Integer);
    procedure MoveBy(const AX, AY: Integer);
    procedure ResizeTo(const AX, AY: Integer);
    procedure ResizeBy(const AX, AY: Integer);
    procedure Scroll; overload;
    procedure Scroll(AX, AY: Double); overload;
    procedure Scroll(const AOptions: string); overload;
    procedure ScrollTo(const AX, AY: Double); overload;
    procedure ScrollTo(const AOptions: string); overload;
    procedure ScrollBy(const AX, AY: Double); overload;
    procedure ScrollBy(const AOptions: string); overload;
    function RequestAnimationFrame(const ACallback: TProc): Cardinal;
    procedure CancelAnimationFrame(const AHandle: Cardinal);
    function SetTimeout(const AHandler: TProc; const ATimeout: Integer;
      const AArgs: array of const): Integer;
    procedure ClearTimeout(const AHandle: Integer = 0);
    function SetInterval(const AHandler: TProc; const ATimeout: Integer;
      const AArgs: array of const): Integer;
    procedure ClearInterval(const AHandle: Integer = 0);
    procedure QueueMicrotask(const ACallback: TProc);
    function Btoa(const ABtoa: string): string;
    function Atob(const AAtob: string): string;
    function GetDefaultComputedStyle(const AElt: TGpElement;
      const APseudoElt: string = ''): TObject;
    procedure ScrollByLines(const ACount: Integer; const AOptions: string = '');
    procedure ScrollByPages(const ACount: Integer; const AOptions: string = '');
    procedure UpdateCommands(const AAction: string);
    function Find(const AText: string = ''; const AWholeWord: Boolean = False;
      const ASearchInFrames: Boolean = False; const ACaseSensitive: Boolean = False;
      const AForwards: Boolean = True): Boolean;
    procedure Dump(const AStr: string);
    procedure SetResizable(const AResizable: Boolean);
    procedure ReportError(const AError: TObject);
    function CreateImageBitmap(const AInput: TObject;
      const AOptions: string = ''): TObject;
    function StructuredClone(const AValue: TObject;
      const AOptions: string = ''): TObject;
    function Fetch(const AInput: string;
      const AInit: string = ''): TObject;
    function RequestIdleCallback(const ACallback: TProc;
      const AOptions: string = ''): Integer;
    procedure CancelIdleCallback(const AHandle: Integer);
  end;

implementation

{ ---- Minimal flat-object JSON reader ----
  The IDL option dictionaries (ScrollOptions, NavigationNavigateOptions)
  reach this unit as plain strings. GpTryGetFlatJsonValue locates AKey
  (quoted or bare key, case-sensitive) and returns its raw value text;
  the typed wrappers below accept only values matching the IDL type (no
  JS-style coercion). Tolerant of whitespace and of non-JSON shapes;
  malformed input simply misses keys and callers keep their defaults. }

function GpJsonIsWs(C: Char): Boolean; inline;
begin
  Result := C in [#9, #10, #12, #13, #32];
end;

function GpTryGetFlatJsonValue(const AJson, AKey: string; out AText: string;
  out AIsString: Boolean): Boolean;
var
  P, N, Start: Integer;
  Key, Token: string;
  InString: Boolean;
begin
  Result := False;
  AText := '';
  AIsString := False;
  N := Length(AJson);
  P := 1;
  // Skip an object wrapper's opening brace (tolerant of missing braces).
  while (P <= N) and GpJsonIsWs(AJson[P]) do
    Inc(P);
  if (P <= N) and (AJson[P] = '{') then
    Inc(P);
  while True do
  begin
    while (P <= N) and GpJsonIsWs(AJson[P]) do
      Inc(P);
    if P > N then
      Exit;
    // key: quoted string or bare token
    if AJson[P] = '"' then
    begin
      Inc(P);
      Key := '';
      while (P <= N) and (AJson[P] <> '"') do
      begin
        if (AJson[P] = '\') and (P < N) then
          Inc(P);
        Key := Key + AJson[P];
        Inc(P);
      end;
      if P > N then
        Exit; // unterminated string
      Inc(P); // past the closing quote
    end
    else
    begin
      Start := P;
      while (P <= N) and not (AJson[P] in [':', ' ', #9, #10, #12, #13, ',', '}']) do
        Inc(P);
      Key := Copy(AJson, Start, P - Start);
    end;
    while (P <= N) and GpJsonIsWs(AJson[P]) do
      Inc(P);
    if (P > N) or (AJson[P] <> ':') then
      Exit; // malformed pair: stop scanning
    Inc(P);
    while (P <= N) and GpJsonIsWs(AJson[P]) do
      Inc(P);
    if P > N then
      Exit;
    // value: string token or bare token (number/true/false/null)
    InString := AJson[P] = '"';
    AIsString := InString;
    if InString then
    begin
      Inc(P);
      Token := '';
      while (P <= N) and (AJson[P] <> '"') do
      begin
        if (AJson[P] = '\') and (P < N) then
        begin
          Inc(P);
          case AJson[P] of
            'n': Token := Token + #10;
            'r': Token := Token + #13;
            't': Token := Token + #9;
            'b': Token := Token + #8;
            'f': Token := Token + #12;
          else
            Token := Token + AJson[P];
          end;
        end
        else
          Token := Token + AJson[P];
        Inc(P);
      end;
      if P <= N then
        Inc(P); // past the closing quote
    end
    else
    begin
      Start := P;
      while (P <= N) and not (AJson[P] in [',', '}', ' ', #9, #10, #12, #13, ':']) do
        Inc(P);
      Token := Copy(AJson, Start, P - Start);
    end;
    if Key = AKey then
    begin
      AText := Token;
      Result := True;
      Exit;
    end;
    // advance to the next ',' or '}'
    while (P <= N) and not (AJson[P] in [',', '}']) do
      Inc(P);
    if (P <= N) and (AJson[P] = ',') then
      Inc(P)
    else
      Exit;
  end;
end;

function GpTryGetFlatJsonNumber(const AJson, AKey: string;
  out AValue: Double): Boolean;
var
  Token: string;
  IsString: Boolean;
  D: Double;
  Code: Integer;
begin
  Result := False;
  if not GpTryGetFlatJsonValue(AJson, AKey, Token, IsString) then
    Exit;
  if IsString or (Token = '') then
    Exit; // IDL double members do not accept strings (no coercion)
  Val(Token, D, Code);
  if Code <> 0 then
    Exit;
  AValue := D;
  Result := True;
end;

function GpTryGetFlatJsonBoolean(const AJson, AKey: string;
  out AValue: Boolean): Boolean;
var
  Token: string;
  IsString: Boolean;
begin
  Result := False;
  if not GpTryGetFlatJsonValue(AJson, AKey, Token, IsString) then
    Exit;
  if IsString then
    Exit;
  if Token = 'true' then
    AValue := True
  else if Token = 'false' then
    AValue := False
  else
    Exit;
  Result := True;
end;

function GpTryGetFlatJsonString(const AJson, AKey: string;
  out AValue: string): Boolean;
var
  Token: string;
  IsString: Boolean;
begin
  Result := False;
  if not GpTryGetFlatJsonValue(AJson, AKey, Token, IsString) then
    Exit;
  if not IsString then
    Exit; // IDL DOMString/enum members do not coerce other types
  AValue := Token;
  Result := True;
end;

{ ---- Computed CSS length parsing (scrollByLines line metrics) ----
  Staged: a small value parser over computed-style strings, not the full
  Gp.Style resolver. Keyword font sizes use a UA default table; a
  'normal' line-height resolves to 1.2 x font-size (Gecko derives the
  exact line-scroll amount from font metrics; this is the UA default). }

function GpParseFontSizePx(const AValue: string): Double;
var
  T: string;
  D: Double;
  Code: Integer;
begin
  Result := 16; // UA default when the value is absent or unparseable
  T := Trim(LowerCase(AValue));
  if (T = '') or (T = 'medium') or (T = 'normal') then
    Exit;
  if T = 'small' then
    Exit(13)
  else if T = 'large' then
    Exit(18)
  else if T = 'x-small' then
    Exit(10)
  else if T = 'x-large' then
    Exit(24)
  else if T = 'xx-small' then
    Exit(9)
  else if T = 'xx-large' then
    Exit(32)
  else if T = 'xxx-large' then
    Exit(48);
  if T.EndsWith('px') then
    T := Trim(Copy(T, 1, Length(T) - 2));
  Val(T, D, Code);
  if (Code = 0) and (D > 0) then
    Result := D;
end;

function GpParseLineHeightPx(const AValue: string; AFontSizePx: Double): Double;
var
  T, Num: string;
  D: Double;
  Code: Integer;
begin
  Result := AFontSizePx * 1.2; // 'normal'/absent/unparseable: UA multiplier
  T := Trim(LowerCase(AValue));
  if (T = '') or SameText(T, 'normal') then
    Exit;
  if T.EndsWith('px') then
  begin
    Num := Trim(Copy(T, 1, Length(T) - 2));
    Val(Num, D, Code);
    if (Code = 0) and (D >= 0) then
      Result := D;
    Exit;
  end;
  if T.EndsWith('%') then
  begin
    Num := Trim(Copy(T, 1, Length(T) - 1));
    Val(Num, D, Code);
    if (Code = 0) and (D >= 0) then
      Result := AFontSizePx * D / 100;
    Exit;
  end;
  if T.EndsWith('em') or T.EndsWith('rem') then
  begin
    Num := Trim(Copy(T, 1, Length(T) - 2));
    Val(Num, D, Code);
    if (Code = 0) and (D >= 0) then
      Result := AFontSizePx * D; // rem == em against this font-size (staged)
    Exit;
  end;
  // Unitless: a multiplier of the font-size.
  Val(T, D, Code);
  if (Code = 0) and (D >= 0) then
    Result := AFontSizePx * D;
end;

{ ---- Base64 (btoa/atob) ----
  Standard alphabet with '=' padding, no line breaks. Failures follow
  the engine's no-exception convention (callers receive ''); the spec
  throws InvalidCharacterError. }

const
  GpBase64Alphabet = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/';

function GpBase64Encode(const ABytes: TBytes): string;
var
  I, N: Integer;
  B0, B1, B2: Byte;
  Has1, Has2: Boolean;
begin
  Result := '';
  N := Length(ABytes);
  I := 0;
  while I < N do
  begin
    B0 := ABytes[I];
    B1 := 0;
    B2 := 0;
    Has1 := I + 1 < N;
    Has2 := I + 2 < N;
    if Has1 then
      B1 := ABytes[I + 1];
    if Has2 then
      B2 := ABytes[I + 2];
    Result := Result + GpBase64Alphabet[(B0 shr 2) + 1];
    Result := Result + GpBase64Alphabet[(((B0 and $03) shl 4) or (B1 shr 4)) + 1];
    if Has1 then
      Result := Result + GpBase64Alphabet[(((B1 and $0F) shl 2) or (B2 shr 6)) + 1]
    else
      Result := Result + '=';
    if Has2 then
      Result := Result + GpBase64Alphabet[(B2 and $3F) + 1]
    else
      Result := Result + '=';
    Inc(I, 3);
  end;
end;

function GpBase64DecodeValue(C: Char): Integer;
begin
  if (C >= 'A') and (C <= 'Z') then
    Result := Ord(C) - Ord('A')
  else if (C >= 'a') and (C <= 'z') then
    Result := Ord(C) - Ord('a') + 26
  else if (C >= '0') and (C <= '9') then
    Result := Ord(C) - Ord('0') + 52
  else if C = '+' then
    Result := 62
  else if C = '/' then
    Result := 63
  else
    Result := -1;
end;

function GpTryBase64Decode(const AInput: string; out ABytes: TBytes): Boolean;
var
  S: string;
  I, N, Padding, DataLen, Full, Extra, O, Q: Integer;
  V0, V1, V2, V3: Integer;
begin
  Result := False;
  ABytes := nil;
  // Strip ASCII whitespace (HTML atob step).
  S := '';
  for var C in AInput do
    if not (C in [#9, #10, #12, #13, #32]) then
      S := S + C;
  N := Length(S);
  if (N mod 4) = 1 then
    Exit; // invalid length
  Padding := 0;
  if (N >= 2) and (S[N] = '=') and (S[N - 1] = '=') then
    Padding := 2
  else if (N >= 1) and (S[N] = '=') then
    Padding := 1;
  DataLen := N - Padding;
  if (DataLen mod 4) = 1 then
    Exit; // leftover character cannot encode anything
  // Every data character must be in the alphabet ('=' elsewhere fails).
  for I := 1 to DataLen do
    if GpBase64DecodeValue(S[I]) < 0 then
      Exit;
  Full := DataLen div 4;
  Extra := DataLen mod 4; // 0, 2 or 3
  case Extra of
    2: SetLength(ABytes, Full * 3 + 1);
    3: SetLength(ABytes, Full * 3 + 2);
  else
    SetLength(ABytes, Full * 3);
  end;
  O := 0;
  for Q := 0 to Full - 1 do
  begin
    V0 := GpBase64DecodeValue(S[Q * 4 + 1]);
    V1 := GpBase64DecodeValue(S[Q * 4 + 2]);
    V2 := GpBase64DecodeValue(S[Q * 4 + 3]);
    V3 := GpBase64DecodeValue(S[Q * 4 + 4]);
    ABytes[O] := Byte((V0 shl 2) or (V1 shr 4));
    ABytes[O + 1] := Byte(((V1 and $0F) shl 4) or (V2 shr 2));
    ABytes[O + 2] := Byte(((V2 and $03) shl 6) or V3);
    Inc(O, 3);
  end;
  if Extra >= 2 then
  begin
    V0 := GpBase64DecodeValue(S[Full * 4 + 1]);
    V1 := GpBase64DecodeValue(S[Full * 4 + 2]);
    ABytes[O] := Byte((V0 shl 2) or (V1 shr 4));
    Inc(O);
    if Extra = 3 then
    begin
      V2 := GpBase64DecodeValue(S[Full * 4 + 3]);
      ABytes[O] := Byte(((V1 and $0F) shl 4) or (V2 shr 2));
      Inc(O);
    end;
  end;
  Result := True;
end;

constructor TGpWindowProxy.Create(const AWindow: TGpWindow);
begin
  inherited Create;
  FWindow := AWindow;
end;

constructor TGpLocation.Create(const ADocument: TGpDocument);
begin
  inherited Create;
  FDocument := ADocument;
  FHref := 'about:blank';
  FAncestorOrigins := TGpDOMStringList.Create(nil);
end;

destructor TGpLocation.Destroy;
begin
  FAncestorOrigins.Free;
  inherited Destroy;
end;

function TGpLocation.GetHref: string;
begin
  if GpHasDocumentNavigationHook(FDocument) then
    Result := FDocument.URL
  else
    Result := FHref;
end;

// Component getters parse the current URL; opaque URLs (about:, data:)
// have no host/port and an opaque path.
function TGpLocation.GetOrigin: string;
var
  Url: TGpUrl;
begin
  Url := TGpUrl.Parse(GetHref);
  if Url.HasAuthority then
    Result := Url.OriginString
  else
    Result := 'null';
end;

function TGpLocation.GetProtocol: string;
var
  Url: TGpUrl;
begin
  Url := TGpUrl.Parse(GetHref);
  if Url.Scheme <> '' then
    Result := Url.Scheme + ':'
  else
    Result := '';
end;

function TGpLocation.GetHost: string;
var
  Url: TGpUrl;
begin
  Url := TGpUrl.Parse(GetHref);
  if not Url.HasAuthority then
    Result := ''
  else if Url.HasPort and (Url.Port >= 0) then
    Result := Url.Host + ':' + IntToStr(Url.Port)
  else
    Result := Url.Host;
end;

function TGpLocation.GetHostName: string;
var
  Url: TGpUrl;
begin
  Url := TGpUrl.Parse(GetHref);
  if Url.HasAuthority then
    Result := Url.HostName
  else
    Result := '';
end;

function TGpLocation.GetPort: string;
var
  Url: TGpUrl;
begin
  Url := TGpUrl.Parse(GetHref);
  if Url.HasPort and (Url.Port >= 0) then
    Result := IntToStr(Url.Port)
  else
    Result := '';
end;

function TGpLocation.GetPathName: string;
var
  Url: TGpUrl;
begin
  Url := TGpUrl.Parse(GetHref);
  if Url.Opaque <> '' then
    Result := Url.Opaque
  else if Url.HasAuthority and (Url.Path = '') then
    Result := '/'
  else
    Result := Url.Path;
end;

function TGpLocation.GetSearch: string;
var
  Url: TGpUrl;
begin
  Url := TGpUrl.Parse(GetHref);
  if Url.HasQuery then
    Result := '?' + Url.Query
  else
    Result := '';
end;

function TGpLocation.GetHash: string;
var
  Url: TGpUrl;
begin
  Url := TGpUrl.Parse(GetHref);
  if Url.HasFragment then
    Result := '#' + Url.Fragment
  else
    Result := '';
end;

{ ---- Location component setters ----
  Per the WHATWG Location setter steps: each setter mutates a copy of the
  current URL through the matching basic-URL-parse state, then navigates
  (Location-object navigate). The state machines are approximated by
  rebuilding the absolute URL string and re-parsing it with TGpUrl, so
  host/path normalization and percent-encoding come from the URL parser.
  Documented deviations: values that only make sense inside a state
  machine's continuation (host values with '/', pathname values starting
  '//' or carrying '?'/'#') follow the resolver's reading, not the
  state-machine one; parse failures are silent no-ops (the spec throws
  SyntaxError; the engine convention is no exception across the boundary).
  The cross-origin same-origin-domain SecurityError checks are staged
  (no cross-origin Location wrappers here). }

procedure TGpLocation.SetProtocol(const AValue: string);
var
  Url, New: TGpUrl;
  Scheme, S: string;
  I: Integer;
begin
  if not TGpUrl.TryParse(GetHref, Url) then
    Exit;
  if not Url.HasAuthority or (Url.Opaque <> '') then
    Exit; // no authority to keep the URL together (about:/data: pages)
  // Scheme start state over "value + ':'": leading scheme characters,
  // then the first colon ends the scheme (extra colons are ignored).
  Scheme := '';
  I := 1;
  while (I <= Length(AValue)) and (AValue[I] <> ':') do
  begin
    if (I = 1) and not (AValue[I] in ['a'..'z', 'A'..'Z']) then
      Exit; // the scheme must start with an ASCII alpha
    if not (AValue[I] in ['a'..'z', 'A'..'Z', '0'..'9', '+', '-', '.']) then
      Exit; // invalid character: parse failure
    Scheme := Scheme + AValue[I];
    Inc(I);
  end;
  if Scheme = '' then
    Exit; // empty scheme: failure
  if not SameText(Scheme, 'http') and not SameText(Scheme, 'https') then
    Exit; // the result scheme must be HTTP(S)
  S := Scheme + '://' + Url.Authority + Url.Path;
  if Url.HasQuery then
    S := S + '?' + Url.Query;
  if Url.HasFragment then
    S := S + '#' + Url.Fragment;
  // Identical result: the spec navigates to the unchanged copy (a
  // same-document no-op); staged as a silent no-op - in this engine an
  // identical-URL navigation would reload instead.
  if TGpUrl.TryParse(S, New) and (New.Serialize <> GetHref) then
    Assign(New.Serialize);
end;

procedure TGpLocation.SetHost(const AValue: string);
var
  Url, New: TGpUrl;
  S: string;
begin
  if not TGpUrl.TryParse(GetHref, Url) then
    Exit;
  if (Url.Opaque <> '') or not Url.HasAuthority then
    Exit; // opaque path: return
  if (AValue = '') or (Pos('@', AValue) > 0) or (Pos('?', AValue) > 0) or
    (Pos('#', AValue) > 0) or (Pos('\', AValue) > 0) then
    Exit; // host-missing or not host-parsable: no navigation
  S := Url.Scheme + '://';
  if Url.UserInfo <> '' then
    S := S + Url.UserInfo + '@';
  S := S + AValue + Url.Path; // the value may carry a port ('host:8080')
  if Url.HasQuery then
    S := S + '?' + Url.Query;
  if Url.HasFragment then
    S := S + '#' + Url.Fragment;
  if TGpUrl.TryParse(S, New) and (New.Serialize <> GetHref) then
    Assign(New.Serialize);
end;

procedure TGpLocation.SetHostName(const AValue: string);
var
  Url, New: TGpUrl;
  S: string;
  InBrackets: Boolean;
  C: Char;
begin
  // Hostname state over the value: a ':' outside brackets fails (the
  // state override is hostname state); brackets keep IPv6 colons intact.
  InBrackets := False;
  for C in AValue do
  begin
    if C = '[' then
      InBrackets := True
    else if C = ']' then
      InBrackets := False
    else if (C = ':') and not InBrackets then
      Exit;
  end;
  if not TGpUrl.TryParse(GetHref, Url) then
    Exit;
  if (Url.Opaque <> '') or not Url.HasAuthority then
    Exit; // opaque path: return
  if (AValue = '') or (Pos('@', AValue) > 0) or (Pos('?', AValue) > 0) or
    (Pos('#', AValue) > 0) or (Pos('\', AValue) > 0) then
    Exit; // host-missing or not host-parsable: no navigation
  // Hostname state replaces the host only: credentials and port survive.
  S := Url.Scheme + '://';
  if Url.UserInfo <> '' then
    S := S + Url.UserInfo + '@';
  S := S + AValue;
  if Url.HasPort then
    S := S + ':' + IntToStr(Url.Port);
  S := S + Url.Path;
  if Url.HasQuery then
    S := S + '?' + Url.Query;
  if Url.HasFragment then
    S := S + '#' + Url.Fragment;
  if TGpUrl.TryParse(S, New) and (New.Serialize <> GetHref) then
    Assign(New.Serialize);
end;

procedure TGpLocation.SetPort(const AValue: string);
var
  Url, New: TGpUrl;
  S, Auth, NumStr: string;
  PortVal: Integer;
  I: Integer;
begin
  if not TGpUrl.TryParse(GetHref, Url) then
    Exit;
  if (Url.Opaque <> '') or not Url.HasAuthority then
    Exit; // cannot have a username/password/port
  if (Url.SchemeKind = gpUrlSchemeFile) and (Url.Host = '') then
    Exit; // file URLs with an empty host cannot have a port
  Auth := Url.Host;
  if Url.UserInfo <> '' then
    Auth := Url.UserInfo + '@' + Url.Host;
  if AValue = '' then
  begin
    S := Url.Scheme + '://' + Auth + Url.Path; // port := null
  end
  else
  begin
    { Port state: ASCII digits accumulate; the first non-digit ends the
      accumulation and the state override returns (the rest of the value
      is not consumed). An empty accumulation fails; the accumulated
      value must be a 16-bit unsigned integer. }
    NumStr := '';
    for I := 1 to Length(AValue) do
      if AValue[I] in ['0'..'9'] then
        NumStr := NumStr + AValue[I]
      else
        Break;
    PortVal := StrToIntDef(NumStr, -1);
    if (NumStr = '') or (PortVal < 0) or (PortVal > 65535) then
      Exit; // empty accumulation or port-out-of-range: no navigation
    // A port equal to the scheme's default port is stored as null
    // (the serialized URL drops it).
    if PortVal = TGpUrl.DefaultPort(Url.Scheme) then
      S := Url.Scheme + '://' + Auth + Url.Path
    else
      S := Url.Scheme + '://' + Auth + ':' + NumStr + Url.Path;
  end;
  if Url.HasQuery then
    S := S + '?' + Url.Query;
  if Url.HasFragment then
    S := S + '#' + Url.Fragment;
  if TGpUrl.TryParse(S, New) and (New.Serialize <> GetHref) then
    Assign(New.Serialize);
end;

procedure TGpLocation.SetPathName(const AValue: string);
var
  Url, Base, Res, New: TGpUrl;
  S: string;
begin
  if not TGpUrl.TryParse(GetHref, Url) then
    Exit;
  if (Url.Opaque <> '') or not Url.HasAuthority then
    Exit; // opaque path: return
  // Path start state over the value with the path emptied: resolving
  // against "authority + /" yields the same normalized path for the
  // values the resolver models (dot segments, percent-encoding).
  if not TGpUrl.TryParse(Url.Scheme + '://' + Url.Authority + '/', Base) then
    Exit;
  if not TGpUrl.TryResolve(Base, AValue, Res) then
    Exit;
  S := Url.Scheme + '://' + Url.Authority + Res.Path;
  if Url.HasQuery then
    S := S + '?' + Url.Query;
  if Url.HasFragment then
    S := S + '#' + Url.Fragment;
  if TGpUrl.TryParse(S, New) and (New.Serialize <> GetHref) then
    Assign(New.Serialize);
end;

procedure TGpLocation.SetSearch(const AValue: string);
var
  Url, New: TGpUrl;
  Input, S: string;
  P: Integer;
begin
  if not TGpUrl.TryParse(GetHref, Url) then
    Exit;
  S := Url.Scheme;
  if Url.HasAuthority then
    S := S + '://' + Url.Authority
  else
    S := S + ':' + Url.Opaque;
  S := S + Url.Path;
  if AValue = '' then
  begin
    // query := null
    if Url.HasFragment then
      S := S + '#' + Url.Fragment;
  end
  else
  begin
    Input := AValue;
    if (Input <> '') and (Input[1] = '?') then
      Delete(Input, 1, 1);
    P := Pos('#', Input);
    if P > 0 then
    begin
      // Query state hands everything after the first '#' to fragment
      // state: the old fragment is replaced.
      S := S + '?' + Copy(Input, 1, P - 1) + '#' + Copy(Input, P + 1);
    end
    else
    begin
      S := S + '?' + Input;
      if Url.HasFragment then
        S := S + '#' + Url.Fragment;
    end;
  end;
  if TGpUrl.TryParse(S, New) and (New.Serialize <> GetHref) then
    Assign(New.Serialize);
end;

procedure TGpLocation.SetHash(const AValue: string);
var
  Url, New: TGpUrl;
  Input, S, OldFragment, NewFragment: string;
begin
  if not TGpUrl.TryParse(GetHref, Url) then
    Exit;
  OldFragment := '';
  if Url.HasFragment then
    OldFragment := Url.Fragment;
  Input := AValue;
  if (Input <> '') and (Input[1] = '#') then
    Delete(Input, 1, 1);
  // Fragment state over the input: everything after the leading '#' is
  // the fragment (the re-parse percent-encodes it).
  S := Url.Scheme;
  if Url.HasAuthority then
    S := S + '://' + Url.Authority + Url.Path
  else
    S := S + ':' + Url.Opaque;
  if Url.HasQuery then
    S := S + '?' + Url.Query;
  S := S + '#' + Input;
  if not TGpUrl.TryParse(S, New) then
    Exit;
  NewFragment := '';
  if New.HasFragment then
    NewFragment := New.Fragment;
  if NewFragment = OldFragment then
    Exit; // unchanged-fragment bailout (spec step 8)
  Assign(New.Serialize);
end;

procedure TGpLocation.Assign(const AUrl: string);
begin
  if GpHasDocumentNavigationHook(FDocument) then
    GpRequestDocumentNavigation(FDocument, AUrl, '', FDocument.URL, gpNavKindNavigate)
  else
    FHref := AUrl;
end;

procedure TGpLocation.Replace(const AUrl: string);
begin
  if GpHasDocumentNavigationHook(FDocument) then
    GpRequestDocumentNavigation(FDocument, AUrl, '', GetHref, gpNavKindReplace)
  else
    FHref := AUrl;
end;

procedure TGpLocation.Reload;
begin
  if GpHasDocumentNavigationHook(FDocument) then
    GpRequestDocumentNavigation(FDocument, GetHref, '', GetHref, gpNavKindReload);
end;

constructor TGpHistory.Create;
begin
  inherited Create;
  FScrollRestoration := 'auto';
end;

procedure TGpHistory.InstallSessionHistory(const AGo: TGpHistoryGoProc;
  const ALength: TGpHistoryLengthProc; const AState: TGpHistoryStateProc;
  const APush: TGpHistorySameDocumentProc;
  const AReplace: TGpHistorySameDocumentProc);
begin
  FGo := AGo;
  FGetLength := ALength;
  FGetState := AState;
  FPush := APush;
  FReplace := AReplace;
end;

procedure TGpHistory.Go(const ADelta: Integer);
begin
  if Assigned(FGo) then
    FGo(ADelta);
end;

procedure TGpHistory.Back;
begin
  Go(-1);
end;

procedure TGpHistory.Forward;
begin
  Go(1);
end;

procedure TGpHistory.PushState(const AData: TObject; const ATitle: string;
  const AUrl: string);
begin
  // ATitle is accepted and ignored, as browsers do.
  if Assigned(FPush) then
    FPush(AUrl, AData);
end;

procedure TGpHistory.ReplaceState(const AData: TObject; const ATitle: string;
  const AUrl: string);
begin
  if Assigned(FReplace) then
    FReplace(AUrl, AData);
end;

function TGpHistory.GetLength: Cardinal;
begin
  if Assigned(FGetLength) then
    Result := FGetLength()
  else
    Result := 1; // standalone document: one entry
end;

function TGpHistory.GetState: TObject;
begin
  if Assigned(FGetState) then
    Result := FGetState()
  else
    Result := nil;
end;

constructor TGpUserActivation.Create;
begin
  inherited Create;
  FHasBeenActive := False;
  FIsActive := False;
end;

constructor TGpMimeType.Create(const AType, ADescription, ASuffixes: string);
begin
  inherited Create;
  FType_ := AType;
  FDescription := ADescription;
  FSuffixes := ASuffixes;
end;

constructor TGpMimeTypeArray.Create;
begin
  inherited Create;
  FCount := 0;
end;

destructor TGpMimeTypeArray.Destroy;
begin
  inherited Destroy;
end;

function TGpMimeTypeArray.Item(AIndex: Integer): TGpMimeType;
begin
  Result := nil;
end;

function TGpMimeTypeArray.NamedItem(const AName: string): TGpMimeType;
begin
  Result := nil;
end;

constructor TGpPlugin.Create(const AName, ADescription, AFilename: string);
begin
  inherited Create;
  FName := AName;
  FDescription := ADescription;
  FFilename := AFilename;
  FLength := 0; // staged: embedded mimeTypes not modeled
end;

function TGpPlugin.Item(AIndex: Integer): TGpMimeType;
begin
  Result := nil;
end;

function TGpPlugin.NamedItem(const AName: string): TGpMimeType;
begin
  Result := nil;
end;

constructor TGpPluginArray.Create;
begin
  inherited Create;
  FCount := 0;
end;

destructor TGpPluginArray.Destroy;
begin
  inherited Destroy;
end;

procedure TGpPluginArray.Refresh;
begin
end;

function TGpPluginArray.Item(AIndex: Integer): TGpPlugin;
begin
  Result := nil;
end;

function TGpPluginArray.NamedItem(const AName: string): TGpPlugin;
begin
  Result := nil;
end;

constructor TGpNavigator.Create;
begin
  inherited Create;
  FAppCodeName := 'Mozilla';
  FAppName := 'Netscape';
  FAppVersion := '5.0 (GeckoPas)';
  FUserAgent := 'GeckoPas';
  FProduct := 'Gecko';
  FProductSub := '';
  FLanguage := 'en-US';
  FLanguages := TGpDOMStringList.Create(['en-US']);
  FPlatform := 'Win64';
  FOnLine := True;
  FCookieEnabled := True;
  FStorage := TGpStorageManager.Create;
  FPermissions := TGpPermissions.Create;
  FMimeTypes := TGpMimeTypeArray.Create;
  FPlugins := TGpPluginArray.Create;
  FUserActivation := TGpUserActivation.Create;
end;

destructor TGpNavigator.Destroy;
begin
  FLanguages.Free;
  FStorage.Free;
  FPermissions.Free;
  FMimeTypes.Free;
  FPlugins.Free;
  FUserActivation.Free;
  inherited Destroy;
end;

procedure TGpNavigator.RegisterProtocolHandler(const AScheme, AUrl: string);
begin
end;

function TGpNavigator.TaintEnabled: Boolean;
begin
  Result := False; // constant false (per the WebIDL)
end;

function TGpNavigator.JavaEnabled: Boolean;
begin
  Result := False;
end;

function TGpNavigator.Vibrate(const APattern: TObject): Boolean;
begin
  Result := False; // staged: no vibration hardware hookup
end;

function TGpNavigator.GetGamepads: TArray<TObject>;
begin
  Result := nil;
end;

function TGpNavigator.GetVRDisplays: TObject;
begin
  Result := nil;
end;

function TGpNavigator.RequestVRServiceTest: TObject;
begin
  Result := nil;
end;

function TGpNavigator.RequestMIDIAccess(const AOptions: string): TObject;
begin
  Result := nil;
end;

function TGpNavigator.SendBeacon(const AUrl: string; const AData: TObject): Boolean;
begin
  Result := False;
end;

function TGpNavigator.RequestMediaKeySystemAccess(const AKeySystem: string;
  const AConfigurations: TArray<TObject>): TObject;
begin
  Result := nil;
end;

function TGpNavigator.Share(const AData: TObject): TObject;
begin
  Result := nil;
end;

function TGpNavigator.CanShare(const AData: TObject): Boolean;
begin
  Result := False;
end;

function TGpNavigator.GetAutoplayPolicy(const ATarget: TObject): TObject;
begin
  Result := nil;
end;

constructor TGpStorage.Create;
begin
  inherited Create;
  FEntries := nil;
end;

destructor TGpStorage.Destroy;
begin
  inherited Destroy;
end;

function TGpStorage.GetLength: Integer;
begin
  Result := System.Length(FEntries);
end;

function TGpStorage.FindIndex(const AKey: string): Integer;
begin
  for Result := 0 to High(FEntries) do
    if FEntries[Result].Key = AKey then
      Exit;
  Result := -1;
end;

function TGpStorage.Key(AIndex: Integer): string;
begin
  if (AIndex >= 0) and (AIndex < System.Length(FEntries)) then
    Result := FEntries[AIndex].Key
  else
    Result := ''; // DOMString? null staged as ''
end;

function TGpStorage.GetItem(const AKey: string): string;
var
  Idx: Integer;
begin
  Idx := FindIndex(AKey);
  if Idx >= 0 then
    Result := FEntries[Idx].Value
  else
    Result := '';
end;

procedure TGpStorage.SetItem(const AKey, AValue: string);
var
  Idx: Integer;
begin
  Idx := FindIndex(AKey);
  if Idx >= 0 then
    FEntries[Idx].Value := AValue
  else
  begin
    SetLength(FEntries, System.Length(FEntries) + 1);
    FEntries[High(FEntries)].Key := AKey;
    FEntries[High(FEntries)].Value := AValue;
  end;
end;

procedure TGpStorage.RemoveItem(const AKey: string);
var
  Idx: Integer;
begin
  Idx := FindIndex(AKey);
  if Idx >= 0 then
    Delete(FEntries, Idx, 1);
end;

procedure TGpStorage.Clear;
begin
  FEntries := nil;
end;

procedure TGpExternal.AddSearchProvider;
begin
end;

function TGpExternal.IsSearchProviderInstalled: Boolean;
begin
  Result := False;
end;

function TGpIdleDeadline.TimeRemaining: Double;
begin
  Result := 0;
end;

{ ---- TGpCloseWatcher ----
  Per dom/closewatcher/CloseWatcher.cpp: an optional AbortSignal deactivates
  the watcher (born inactive when the signal is already aborted). The engine
  dispatches 'abort' on the signal itself, not on registered targets, so the
  signal state is checked lazily in RequestClose/Close instead of via an
  'abort' listener - observationally identical (the watcher goes inactive and
  no events fire) without a listener whose lifetime could dangle. The signal
  must outlive the watcher (same convention as AddEventListener signals). }

constructor TGpCloseWatcher.Create(const AOptions: TGpCloseWatcherOptions);
begin
  inherited Create;
  FActive := True;
  FSignal := TGpAbortSignal(AOptions.Signal);
  if (FSignal <> nil) and FSignal.Aborted then
    FActive := False; // already-aborted signal: born inactive
end;

function TGpCloseWatcher.GetOnCancel: TGpEventHandler;
begin
  Result := GetEventHandler('cancel');
end;

procedure TGpCloseWatcher.SetOnCancel(const AValue: TGpEventHandler);
begin
  SetEventHandler('cancel', AValue);
end;

function TGpCloseWatcher.GetOnClose: TGpEventHandler;
begin
  Result := GetEventHandler('close');
end;

procedure TGpCloseWatcher.SetOnClose(const AValue: TGpEventHandler);
begin
  SetEventHandler('close', AValue);
end;

procedure TGpCloseWatcher.RequestClose;
var
  Ev: TGpEvent;
begin
  if not FActive then
    Exit;
  if (FSignal <> nil) and FSignal.Aborted then
  begin
    FActive := False; // signal aborted after creation: deactivate, no events
    Exit;
  end;
  // Cancelable, non-bubbling 'cancel'; a canceled request keeps the
  // watcher active (no 'close' follows).
  Ev := TGpEvent.Create('cancel', False, True, False);
  Ev.MarkTrusted;
  try
    if not DispatchEvent(Ev) then
      Exit;
  finally
    Ev.Free;
  end;
  Close;
end;

procedure TGpCloseWatcher.Close;
var
  Ev: TGpEvent;
begin
  if not FActive then
    Exit;
  if (FSignal <> nil) and FSignal.Aborted then
  begin
    FActive := False; // signal aborted after creation: deactivate, no events
    Exit;
  end;
  Destroy; // deactivate first: a re-entrant RequestClose is then a no-op
  // Non-cancelable, non-bubbling 'close' dispatched after deactivation.
  Ev := TGpEvent.Create('close', False, False, False);
  Ev.MarkTrusted;
  try
    DispatchEvent(Ev);
  finally
    Ev.Free;
  end;
end;

{ WebIDL destroy(): deactivates without events. This plain method shadows
  the inherited virtual destructor name; Free still runs the destructor. }
procedure TGpCloseWatcher.Destroy;
begin
  FActive := False;
end;

{ ---- TGpNavigationHistoryEntry ---- }

constructor TGpNavigationHistoryEntry.Create(const AUrl, AKey, AId: string;
  const AIndex: Int64; const ASameDocument: Boolean; const AState: TObject);
begin
  inherited Create;
  Update(AUrl, AKey, AId, AIndex, ASameDocument, AState);
end;

procedure TGpNavigationHistoryEntry.Update(const AUrl, AKey, AId: string;
  const AIndex: Int64; const ASameDocument: Boolean; const AState: TObject);
begin
  FUrl := AUrl;
  FKey := AKey;
  FId := AId;
  FIndex := AIndex;
  FSameDocument := ASameDocument;
  FState := AState;
end;

function TGpNavigationHistoryEntry.GetState: TObject;
begin
  Result := FState;
end;

function TGpNavigationHistoryEntry.GetOnDispose: TGpEventHandler;
begin
  Result := GetEventHandler('dispose');
end;

procedure TGpNavigationHistoryEntry.SetOnDispose(const AValue: TGpEventHandler);
begin
  SetEventHandler('dispose', AValue);
end;

{ ---- TGpNavigationActivation ---- }

constructor TGpNavigationActivation.Create(const AFrom, AEntry: TGpNavigationHistoryEntry;
  const ANavigationType: string);
begin
  inherited Create;
  FFrom := AFrom;
  FEntry := AEntry;
  FNavigationType := ANavigationType;
end;

{ ---- TGpNavigationDestination ---- }

constructor TGpNavigationDestination.Create(const AUrl, AKey, AId: string;
  const AIndex: Int64; const ASameDocument: Boolean);
begin
  inherited Create;
  FUrl := AUrl;
  FKey := AKey;
  FId := AId;
  FIndex := AIndex;
  FSameDocument := ASameDocument;
end;

function TGpNavigationDestination.GetState: TObject;
begin
  Result := nil;
end;

{ ---- TGpNavigationCurrentEntryChangeEvent ---- }

constructor TGpNavigationCurrentEntryChangeEvent.Create(const AType: string;
  const ANavigationType: string;
  const AFrom: TGpNavigationHistoryEntry);
begin
  inherited Create(AType, TGpEventInit.Default);
  FNavigationType := ANavigationType;
  FFrom := AFrom;
end;

{ ---- TGpNavigationPrecommitController ---- }

procedure TGpNavigationPrecommitController.Redirect(const AUrl: string;
  const AOptions: string);
begin
end;

procedure TGpNavigationPrecommitController.AddHandler(const AHandler: TProc);
begin
end;

{ ---- TGpNavigationTransition ---- }

constructor TGpNavigationTransition.Create(const ANavigationType: string;
  const AFrom: TGpNavigationHistoryEntry;
  const ATo: TGpNavigationDestination);
begin
  inherited Create;
  FNavigationType := ANavigationType;
  FFrom := AFrom;
  FTo := ATo;
  FCommitted := False;
  FFinished := False;
end;

function TGpNavigation.GetOnNavigate: TGpEventHandler;
begin
  Result := GetEventHandler('navigate');
end;

procedure TGpNavigation.SetOnNavigate(const AValue: TGpEventHandler);
begin
  SetEventHandler('navigate', AValue);
end;

function TGpNavigation.GetOnNavigateSuccess: TGpEventHandler;
begin
  Result := GetEventHandler('navigatesuccess');
end;

procedure TGpNavigation.SetOnNavigateSuccess(const AValue: TGpEventHandler);
begin
  SetEventHandler('navigatesuccess', AValue);
end;

function TGpNavigation.GetOnNavigateError: TGpEventHandler;
begin
  Result := GetEventHandler('navigateerror');
end;

procedure TGpNavigation.SetOnNavigateError(const AValue: TGpEventHandler);
begin
  SetEventHandler('navigateerror', AValue);
end;

function TGpNavigation.GetOnCurrentEntryChange: TGpEventHandler;
begin
  Result := GetEventHandler('currententrychange');
end;

procedure TGpNavigation.SetOnCurrentEntryChange(const AValue: TGpEventHandler);
begin
  SetEventHandler('currententrychange', AValue);
end;

{ ---- TGpNavigateEvent ---- }

constructor TGpNavigateEvent.Create(const AType: string;
  const AInit: TGpEventInit; const ANavigationType: string;
  ADestination: TGpNavigationDestination;
  ACanIntercept, AUserInitiated, AHashChange: Boolean);
begin
  inherited Create(AType, AInit);
  FNavigationType := ANavigationType;
  FDestination := ADestination;
  FCanIntercept := ACanIntercept;
  FUserInitiated := AUserInitiated;
  FHashChange := AHashChange;
  FIntercepted := False;
  // Staged: signal wiring and user activation tracking land with the
  // Fetch/user-activation specs; form data with the FormData specs.
  FSignal := nil;
  FFormData := nil;
  FDownloadRequest := '';
  FInfo := nil;
  FHasUAVisualTransition := False;
  FSourceElement := nil;
end;

{ intercept(): marks the navigation as intercepted (prevents the default
  and records engine-side state so TGpNavigation aborts the navigation).
  No-op when the event is not cancelable-interceptable, already prevented,
  or already intercepted. }
procedure TGpNavigateEvent.Intercept(const AOptions: string);
begin
  if not FCanIntercept or DefaultPrevented or FIntercepted then
    Exit;
  FIntercepted := True;
  PreventDefault;
end;

{ Scroll: stages scroll restoration for an intercepted navigation. The
  scroll behavior needs the interception's committed state, which is
  staged; documented no-op. }
procedure TGpNavigateEvent.Scroll;
begin
end;

{ ---- Task scheduling (staged) ---- }

constructor TGpTaskSignal.Create;
begin
  inherited Create;
  FPriority := 'user-visible';
end;

class function TGpTaskSignal.Any(const ASignals: TArray<TGpAbortSignal>;
  const AInit: string): TGpTaskSignal;
begin
  Result := nil; // staged: no scheduler integration
end;

function TGpTaskSignal.GetOnPriorityChange: TGpEventHandler;
begin
  Result := GetEventHandler('prioritychange');
end;

procedure TGpTaskSignal.SetOnPriorityChange(const AValue: TGpEventHandler);
begin
  SetEventHandler('prioritychange', AValue);
end;

function TGpScheduler.PostTask(const ACallback: TObject;
  const AOptions: string): TObject;
begin
  Result := nil; // staged: no task queue
end;

function TGpScheduler.Yield: TObject;
begin
  Result := nil;
end;

procedure TGpTaskController.SetPriority(const APriority: string);
begin
end;

{ ---- TGpNavigation ----
  Session navigation (49). All operations route through the hooks the
  owning browsing context installs in AttachDocument; without hooks the
  methods are no-ops and Entries/CurrentEntry are empty.

  Event flow (HTML nav-history-apis):
  - navigate (cancelable, trusted) fires before every navigation action;
    preventDefault (or intercept()) aborts the navigation.
  - Traversal (Back/Forward/TraverseTo) is post-event-safe: the context
    retains every entry document, so after the context move we dispatch
    currententrychange (from = the entry we left) then navigatesuccess.
  - Cross-document Navigate/Reload replace the current document; the
    replace path can free this window's document (and with it this
    window/navigation), so after a successful context call we touch no
    members at all. Failure keeps the old document alive, so the
    navigateerror dispatch + resync there is safe.
  - Navigatesuccess/entry objects are views mirrored from the context
    snapshot on every public access (in place; handed-out references
    stay valid). }

constructor TGpNavigation.Create;
begin
  inherited Create;
  FEntries := nil;
  FCurrentIndex := -1;
  FLastDestination := nil;
  FTransition := nil;
  FActivation := nil;
end;

destructor TGpNavigation.Destroy;
var
  I: Integer;
begin
  for I := 0 to High(FEntries) do
    if FEntries[I] <> nil then
      FEntries[I].Free;
  FLastDestination.Free;
  FTransition.Free;
  FActivation.Free;
  inherited Destroy;
end;

procedure TGpNavigation.InstallSessionNavigation(
  const ASnapshot: TGpNavigationSnapshotProc;
  const ACanGoBack, ACanGoForward: TGpNavigationCanGoProc;
  const AGo: TGpNavigationGoProc; const ALoad: TGpNavigationLoadProc;
  const AReload: TGpNavigationRunProc;
  const AUpdateState: TGpNavigationStateProc);
begin
  FSnapshot := ASnapshot;
  FCanGoBackProc := ACanGoBack;
  FCanGoForwardProc := ACanGoForward;
  FGoProc := AGo;
  FLoadProc := ALoad;
  FReloadProc := AReload;
  FStateProc := AUpdateState;
end;

procedure TGpNavigation.SyncEntries;
var
  Idx: Integer;
  Views: TArray<TGpNavigationEntryView>;
  I, NewLen: Integer;
begin
  if not Assigned(FSnapshot) then
  begin
    for I := 0 to High(FEntries) do
      if FEntries[I] <> nil then
        FEntries[I].Free;
    FEntries := nil;
    FCurrentIndex := -1;
    Exit;
  end;
  Views := FSnapshot(Idx);
  // Resync mirrors the snapshot into the existing view objects instead of
  // free/recreate: references handed out by earlier Entries/CurrentEntry
  // calls stay valid (a freed view would dangle; SafeMM maps freed blocks
  // PAGE_NOACCESS and traps the read). Nil slots are either growth or a
  // checked-out entry (RunTraverse) - both receive a fresh object; a
  // checked-out object is still freed by RunTraverse after dispatch.
  FCurrentIndex := Idx;
  NewLen := Length(Views);
  for I := NewLen to High(FEntries) do
    if FEntries[I] <> nil then
      FEntries[I].Free; // session truncation: drop the surplus tail
  if Length(FEntries) <> NewLen then
    SetLength(FEntries, NewLen);
  for I := 0 to High(Views) do
    // Id stages as the entry key: every session entry carries a unique
    // key, which satisfies the id contract (unique per session).
    if FEntries[I] = nil then
      FEntries[I] := TGpNavigationHistoryEntry.Create(Views[I].Url,
        Views[I].Key, Views[I].Key, Views[I].Index, Views[I].SameDocument,
        Views[I].State)
    else
      FEntries[I].Update(Views[I].Url, Views[I].Key, Views[I].Key,
        Views[I].Index, Views[I].SameDocument, Views[I].State);
end;

function TGpNavigation.FindEntryIndex(const AKey: string): Integer;
var
  I: Integer;
begin
  Result := -1;
  if AKey = '' then
    Exit;
  for I := 0 to High(FEntries) do
    if (FEntries[I] <> nil) and (FEntries[I].Key = AKey) then
      Exit(I);
end;

function TGpNavigation.Entries: TArray<TGpNavigationHistoryEntry>;
begin
  SyncEntries;
  Result := Copy(FEntries);
end;

function TGpNavigation.GetCurrentEntry: TGpNavigationHistoryEntry;
begin
  SyncEntries;
  if (FCurrentIndex >= 0) and (FCurrentIndex < Length(FEntries)) then
    Result := FEntries[FCurrentIndex]
  else
    Result := nil;
end;

function TGpNavigation.GetCanGoBack: Boolean;
begin
  // The context hook is the source of truth; no cache resync needed.
  Result := False;
  if Assigned(FCanGoBackProc) then
    Result := FCanGoBackProc;
end;

function TGpNavigation.GetCanGoForward: Boolean;
begin
  Result := False;
  if Assigned(FCanGoForwardProc) then
    Result := FCanGoForwardProc;
end;

function TGpNavigation.FireNavigateEvent(const ANavigationType, ADestUrl,
  ADestKey: string; const ADestIndex: Int64;
  const ADestSameDocument: Boolean; ACanIntercept: Boolean): Boolean;
var
  Init: TGpEventInit;
  Ev: TGpNavigateEvent;
begin
  // True when the navigation must abort: prevented or intercepted.
  Result := False;
  FLastDestination.Free;
  FLastDestination := TGpNavigationDestination.Create(ADestUrl, ADestKey,
    ADestKey, ADestIndex, ADestSameDocument);
  Init := TGpEventInit.Default;
  Init.Bubbles := False;
  Init.Cancelable := True;
  Ev := TGpNavigateEvent.Create('navigate', Init, ANavigationType,
    FLastDestination, ACanIntercept, False, False);
  Ev.MarkTrusted;
  try
    DispatchEvent(Ev);
    Result := Ev.DefaultPrevented or Ev.FIntercepted;
  finally
    Ev.Free;
  end;
end;

procedure TGpNavigation.RunTraverse(const ADelta: Integer);
var
  Target: Integer;
  OldEntry: TGpNavigationHistoryEntry;
  DestUrl, DestKey: string;
  DestIndex: Int64;
  DestSameDoc: Boolean;
  Ev: TGpEvent;
  CeEv: TGpNavigationCurrentEntryChangeEvent;
begin
  if (ADelta = 0) or not Assigned(FGoProc) then
    Exit; // delta 0 / no session: no-op
  SyncEntries;
  if (FCurrentIndex < 0) or (FCurrentIndex >= Length(FEntries)) then
    Exit; // no current entry: nothing to traverse
  Target := FCurrentIndex + ADelta;
  if (Target < 0) or (Target >= Length(FEntries)) then
    Exit; // out of range: no-op
  OldEntry := FEntries[FCurrentIndex];
  DestUrl := FEntries[Target].Url;
  DestKey := FEntries[Target].Key;
  DestIndex := FEntries[Target].Index;
  DestSameDoc := FEntries[Target].SameDocument;
  if FireNavigateEvent('traverse', DestUrl, DestKey, DestIndex,
    DestSameDoc, True) then
    Exit; // intercepted/prevented: abort
  if not FGoProc(ADelta) then
  begin
    Ev := TGpEvent.Create('navigateerror', False, False, False);
    Ev.MarkTrusted;
    try
      DispatchEvent(Ev);
    finally
      Ev.Free;
    end;
    SyncEntries;
    Exit;
  end;
  { Traversal succeeded (documents retained). Check the old current
    entry out of the cache so the resync cannot free it while handlers
    may still read event.From; free it once currententrychange ends. }
  FEntries[FCurrentIndex] := nil;
  CeEv := TGpNavigationCurrentEntryChangeEvent.Create('currententrychange',
    'traverse', OldEntry);
  try
    DispatchEvent(CeEv);
  finally
    CeEv.Free;
    OldEntry.Free;
  end;
  Ev := TGpEvent.Create('navigatesuccess', False, False, False);
  Ev.MarkTrusted;
  try
    DispatchEvent(Ev);
  finally
    Ev.Free;
  end;
end;

procedure TGpNavigation.UpdateCurrentEntry(const AState: TObject);
begin
  if not Assigned(FStateProc) then
    Exit;
  SyncEntries;
  if (FCurrentIndex < 0) or (FCurrentIndex >= Length(FEntries)) then
    Exit; // no current entry: nothing to update
  { The context rewrites the current entry's URL (unchanged) and state;
    no events fire for updateCurrentEntry. }
  FStateProc(AState);
  SyncEntries;
end;

function TGpNavigation.Navigate(const AUrl, AOptions: string): TObject;
var
  Resolved, Base: TGpUrl;
  Replace: Boolean;
  DestIndex: Int64;
  NavType: string;
  Ok: Boolean;
  Ev: TGpEvent;
begin
  // Staged: the NavigationResult object lands with the result spec;
  // 'info'/'state' options and user-activation tracking are staged too.
  Result := nil;
  if not Assigned(FLoadProc) then
    Exit;
  SyncEntries;
  Replace := False;
  GpTryGetFlatJsonBoolean(AOptions, 'replace', Replace);
  // Resolve against the current entry URL so the navigate event carries
  // the absolute destination (the context resolves again internally).
  if TGpUrl.TryParse(AUrl, Resolved) then
    // absolute: keep
  else if (FCurrentIndex >= 0) and (FCurrentIndex < Length(FEntries)) and
    TGpUrl.TryParse(FEntries[FCurrentIndex].Url, Base) then
  begin
    if not TGpUrl.TryResolve(Base, AUrl, Resolved) then
      Exit; // unparseable: silent no-op (staged; spec fires nothing)
  end
  else
    Exit;
  if Replace then
    NavType := 'replace'
  else
    NavType := 'push';
  DestIndex := FCurrentIndex;
  if not Replace then
    Inc(DestIndex); // staged estimate: the index the new entry will get
  if FireNavigateEvent(NavType, Resolved.Serialize, '', DestIndex,
    False, True) then
    Exit; // intercepted/prevented: abort
  Ok := FLoadProc(Resolved.Serialize, Replace);
  if not Ok then
  begin
    // Failure: the old document/window/navigation are still alive.
    Ev := TGpEvent.Create('navigateerror', False, False, False);
    Ev.MarkTrusted;
    try
      DispatchEvent(Ev);
    finally
      Ev.Free;
    end;
    SyncEntries;
    Exit;
  end;
  { Success: a replace navigation may free this document (and with it
    this window/navigation). Touch no members from here on. }
end;

function TGpNavigation.Reload(const AOptions: string): TObject;
var
  Url, Key: string;
  Ok: Boolean;
  Ev: TGpEvent;
begin
  Result := nil; // staged: the NavigationResult object
  if not Assigned(FReloadProc) then
    Exit;
  SyncEntries;
  if (FCurrentIndex < 0) or (FCurrentIndex >= Length(FEntries)) then
    Exit; // nothing to reload
  Url := FEntries[FCurrentIndex].Url;
  Key := FEntries[FCurrentIndex].Key;
  if FireNavigateEvent('reload', Url, Key, FCurrentIndex, False,
    True) then
    Exit; // intercepted/prevented: abort
  Ok := FReloadProc;
  if not Ok then
  begin
    Ev := TGpEvent.Create('navigateerror', False, False, False);
    Ev.MarkTrusted;
    try
      DispatchEvent(Ev);
    finally
      Ev.Free;
    end;
    SyncEntries;
    Exit;
  end;
  // Success: the replaced document may free this window/navigation;
  // touch no members from here on.
end;

function TGpNavigation.TraverseTo(const AKey, AOptions: string): TObject;
var
  Idx: Integer;
begin
  Result := nil; // staged: the NavigationResult object
  if not Assigned(FGoProc) then
    Exit;
  SyncEntries;
  Idx := FindEntryIndex(AKey);
  if Idx < 0 then
    Exit; // unknown key: no-op
  // Delta 0 (the key names the current entry) is a no-op.
  RunTraverse(Idx - FCurrentIndex);
end;

function TGpNavigation.Back(const AOptions: string): TObject;
begin
  Result := nil; // staged: the NavigationResult object
  RunTraverse(-1);
end;

function TGpNavigation.Forward(const AOptions: string): TObject;
begin
  Result := nil; // staged: the NavigationResult object
  RunTraverse(1);
end;

constructor TGpWindow.Create(const ADocument: TGpDocument);
begin
  inherited Create;
  FWindowProxy := TGpWindowProxy.Create(Self);
  FDocument := ADocument;
  FLocation := TGpLocation.Create(ADocument);
  FHistory := TGpHistory.Create;
  FNavigator := TGpNavigator.Create;
  FExternal := TGpExternal.Create;
  FScreen := TGpScreen.Create;
  FVisualViewport := TGpVisualViewport.Create;
  FNavigation := TGpNavigation.Create;
  FCustomElements := TGpCustomElementRegistry.Create;
  FLocationBar := TGpBarProp.Create;
  FMenuBar := TGpBarProp.Create;
  FPersonalBar := TGpBarProp.Create;
  FScrollBars := TGpBarProp.Create;
  FStatusBar := TGpBarProp.Create;
  FToolBar := TGpBarProp.Create;
  FSessionStorage := TGpStorage.Create;
  FLocalStorage := TGpStorage.Create;
  FScheduler := TGpScheduler.Create;
  FStatus := '';
  FClosed := False;
  FName := '';
  FLength := 0;
  FTop := nil;
  FParent := nil;
  FOpener := nil;
  FFrameElement := nil;
  FClientInformation := FNavigator;
  FOrigin := 'null';
  FCrossOriginIsolated := False;
  FIsSecureContext := False;
  FOwnedTimerHandles := nil;
  FMediaQueryLists := nil;
  FMediaResizeHooked := False;
end;

destructor TGpWindow.Destroy;
var
  I: Integer;
begin
  { Cancel every timer handle this window created so pending callbacks
    cannot outlive it (handles already fired are no-ops). }
  for I := 0 to High(FOwnedTimerHandles) do
    GpDefaultEventLoop.ClearTimeout(FOwnedTimerHandles[I]);
  FOwnedTimerHandles := nil;
  for I := 0 to High(FMediaQueryLists) do
    FMediaQueryLists[I].Free;
  FMediaQueryLists := nil;
  FWindowProxy.Free;
  FLocation.Free;
  FHistory.Free;
  FNavigator.Free;
  FExternal.Free;
  FScreen.Free;
  FVisualViewport.Free;
  FNavigation.Free;
  FCustomElements.Free;
  FLocationBar.Free;
  FMenuBar.Free;
  FPersonalBar.Free;
  FScrollBars.Free;
  FStatusBar.Free;
  FToolBar.Free;
  FSessionStorage.Free;
  FLocalStorage.Free;
  FScheduler.Free;
  inherited Destroy;
end;

procedure TGpWindow.TrackTimer(AHandle: Integer);
var
  N: Integer;
begin
  if AHandle = 0 then
    Exit; // 0 is not a valid event-loop handle
  N := System.Length(FOwnedTimerHandles);
  SetLength(FOwnedTimerHandles, N + 1);
  FOwnedTimerHandles[N] := AHandle;
end;

procedure TGpWindow.UntrackTimer(AHandle: Integer);
var
  I: Integer;
begin
  for I := 0 to High(FOwnedTimerHandles) do
    if FOwnedTimerHandles[I] = AHandle then
    begin
      Delete(FOwnedTimerHandles, I + 1, 1); // dynamic arrays are 1-based
      Exit;
    end;
end;

function TGpWindow.WindowMediaContext: TGpMediaContext;
begin
  // Mirror of TGpViewport.MediaContext (strict private there): default
  // context overridden with the viewport's size and effective DPI.
  Result := TGpCss.DefaultMediaContext;
  if FViewport <> nil then
  begin
    Result.Width := FViewport.WidthCss;
    Result.Height := FViewport.HeightCss;
    Result.ResolutionDpi := FViewport.Dpi.Value * FViewport.Zoom;
  end;
end;

const
  // Event type names as dispatched (WebIDL event handler IDL attributes
  // minus the "on" prefix). SetEventHandler keys must match the event's
  // Type exactly, or the handler silently never fires.
  WindowEventTypes: array[0..133] of string = (
    'abort', 'blur', 'error', 'focus', 'click', 'load', 'resize', 'scroll', 'unload',
    'devicemotion',
    'deviceorientation',
    'deviceorientationabsolute',
    'userproximity',
    'devicelight',
    'orientationchange',
    'vrdisplayconnect',
    'vrdisplaydisconnect',
    'vrdisplayactivate',
    'vrdisplaydeactivate',
    'vrdisplaypresentchange',
    'cancel',
    'auxclick',
    'beforeinput',
    'beforematch',
    'beforetoggle',
    'canplay',
    'canplaythrough',
    'change',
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
    'afterprint',
    'beforeprint',
    'beforeunload',
    'hashchange',
    'languagechange',
    'message',
    'messageerror',
    'offline',
    'online',
    'pagehide',
    'pagereveal',
    'pageshow',
    'pageswap',
    'popstate',
    'rejectionhandled',
    'storage',
    'unhandledrejection',
    'gamepadconnected',
    'gamepaddisconnected',
    'touchstart',
    'touchend',
    'touchmove',
    'touchcancel');

function TGpWindow.GetHandler(AIndex: Integer): TGpEventHandler;
begin
  Result := GetEventHandler(WindowEventTypes[AIndex]);
end;

procedure TGpWindow.SetHandler(AIndex: Integer; const AValue: TGpEventHandler);
begin
  SetEventHandler(WindowEventTypes[AIndex], AValue);
end;

function TGpWindow.GetInnerWidth: Double;
begin
  if FViewport <> nil then
    Result := FViewport.WidthCss
  else
    Result := 1024;
end;

function TGpWindow.GetInnerHeight: Double;
begin
  if FViewport <> nil then
    Result := FViewport.HeightCss
  else
    Result := 768;
end;

function TGpWindow.GetScrollX: Double;
begin
  if FViewport <> nil then
    Result := FViewport.Scroll.Left
  else
    Result := 0;
end;

function TGpWindow.GetPageXOffset: Double;
begin
  Result := GetScrollX; // spec alias
end;

function TGpWindow.GetScrollY: Double;
begin
  if FViewport <> nil then
    Result := FViewport.Scroll.Top
  else
    Result := 0;
end;

function TGpWindow.GetPageYOffset: Double;
begin
  Result := GetScrollY; // spec alias
end;

function TGpWindow.GetScreenX: Double;
begin
  Result := 0; // staged: no platform window position yet
end;

function TGpWindow.GetScreenY: Double;
begin
  Result := 0;
end;

function TGpWindow.GetScreenLeft: Double;
begin
  Result := GetScreenX; // spec alias
end;

function TGpWindow.GetScreenTop: Double;
begin
  Result := GetScreenY; // spec alias
end;

function TGpWindow.GetOuterWidth: Double;
begin
  Result := GetInnerWidth; // staged: no browser chrome in the embedder
end;

function TGpWindow.GetOuterHeight: Double;
begin
  Result := GetInnerHeight;
end;

function TGpWindow.GetDevicePixelRatio: Double;
begin
  if FViewport <> nil then
    Result := FViewport.Dpi.ScaleFactor
  else
    Result := 1;
end;

function TGpWindow.GetScrollMaxX: Integer;
begin
  if FViewport <> nil then
    Result := Round(FViewport.ScrollLimit.Left)
  else
    Result := 0;
end;

function TGpWindow.GetScrollMaxY: Integer;
begin
  if FViewport <> nil then
    Result := Round(FViewport.ScrollLimit.Top)
  else
    Result := 0;
end;

procedure TGpWindow.Alert;
begin
  Alert('');
end;

procedure TGpWindow.Alert(const AMessage: string);
begin
  if Assigned(FAlertHandler) then
    FAlertHandler(AMessage);
end;

function TGpWindow.Confirm(const AMessage: string): Boolean;
begin
  if Assigned(FConfirmHandler) then
    Result := FConfirmHandler(AMessage)
  else
    Result := True; // staged default: accept when no platform dialog
end;

function TGpWindow.Prompt(const AMessage, ADefault: string): string;
begin
  if not Assigned(FPromptHandler) then
    Exit(ADefault);
  if not TryPrompt(AMessage, ADefault, Result) then
    Result := '';
end;

function TGpWindow.TryPrompt(const AMessage, ADefault: string; out AValue: string): Boolean;
begin
  AValue := '';
  Result := Assigned(FPromptHandler) and FPromptHandler(AMessage, ADefault, AValue);
end;

procedure TGpWindow.Print;
begin
  if Assigned(FPrintHandler) then
    FPrintHandler;
end;

function TGpWindow.Open(const AUrl, ATarget, AFeatures: string): TGpWindowProxy;
begin
  Result := nil;
  if Assigned(FOpenHandler) then
    Result := FOpenHandler(AUrl, ATarget, AFeatures);
end;

procedure TGpWindow.Close;
begin
  { The context has no close API (the embedder owns teardown); record
    the closed flag so later close()-dependent behavior can observe it. }
  FClosed := True;
end;

procedure TGpWindow.Stop;
begin
  // staged: no loader-cancellation API on the window surface
end;

procedure TGpWindow.Focus;
begin
  // staged: no focus subsystem
end;

procedure TGpWindow.Blur;
begin
  // staged: no focus subsystem
end;

procedure TGpWindow.PostMessage(const AMessage, ATargetOrigin: string);
begin
  // staged: no cross-document message wiring
end;

procedure TGpWindow.PostMessage2(const AMessage: string; const AOptions: string);
begin
  // staged: no cross-document message wiring
end;

procedure TGpWindow.CaptureEvents;
begin
  // staged: legacy capture-events surface
end;

procedure TGpWindow.ReleaseEvents;
begin
  // staged: legacy capture-events surface
end;

function TGpWindow.GetSelection: TGpSelection;
begin
  // The document owns/creates the selection on demand; nil without one.
  if FDocument <> nil then
    Result := FDocument.GetSelection
  else
    Result := nil;
end;

function TGpWindow.GetComputedStyle(const AElt: TGpElement;
  const APseudoElt: string): TObject;
begin
  // Caller-owned declaration (the document creates it on demand).
  Result := nil;
  if (FDocument <> nil) and (AElt <> nil) then
    Result := FDocument.GetComputedStyle(AElt, APseudoElt);
end;

function TGpWindow.MatchMedia(const AQuery: string): TGpCssMediaQueryList;
var
  N: Integer;
begin
  Result := TGpCssMediaQueryList.Create(AQuery, WindowMediaContext);
  // Tracked for resize-driven re-evaluation and window-owned cleanup.
  N := System.Length(FMediaQueryLists);
  SetLength(FMediaQueryLists, N + 1);
  FMediaQueryLists[N] := Result;
  if not FMediaResizeHooked then
  begin
    FMediaResizeHooked := True;
    // TGpViewport.FireResizeEvent dispatches 'resize' to the document's
    // window target (this window); re-evaluate every tracked list.
    AddEventListener('resize',
      procedure(const AEvent: TGpEvent)
      var
        I: Integer;
        Ctx: TGpMediaContext;
      begin
        Ctx := WindowMediaContext;
        for I := 0 to High(FMediaQueryLists) do
          if FMediaQueryLists[I] <> nil then
            FMediaQueryLists[I].UpdateMatches(Ctx);
      end);
  end;
end;

procedure TGpWindow.MoveTo(const AX, AY: Integer);
begin
  // staged: no OS-window control on the window surface
end;

procedure TGpWindow.MoveBy(const AX, AY: Integer);
begin
  // staged: no OS-window control on the window surface
end;

procedure TGpWindow.ResizeTo(const AX, AY: Integer);
begin
  // staged: no OS-window control on the window surface
end;

procedure TGpWindow.ResizeBy(const AX, AY: Integer);
begin
  // staged: no OS-window control on the window surface
end;

procedure TGpWindow.Scroll;
begin
  // scroll() with no arguments: no scrolling target, no-op (CSSOM-View).
end;

procedure TGpWindow.Scroll(AX, AY: Double);
begin
  ScrollTo(AX, AY);
end;

procedure TGpWindow.Scroll(const AOptions: string);
var
  X, Y: Double;
begin
  // scroll(options): ScrollToOptions — an unspecified left/top keeps the
  // current position; 'behavior' is accepted but ignored (no smooth
  // scrolling yet).
  if FViewport = nil then
    Exit;
  X := GetScrollX;
  Y := GetScrollY;
  GpTryGetFlatJsonNumber(AOptions, 'left', X);
  GpTryGetFlatJsonNumber(AOptions, 'top', Y);
  ScrollTo(X, Y);
end;

procedure TGpWindow.ScrollTo(const AX, AY: Double);
begin
  if FViewport <> nil then
    FViewport.ScrollTo(AX, AY);
end;

procedure TGpWindow.ScrollTo(const AOptions: string);
var
  X, Y: Double;
begin
  // scrollTo(options): an unspecified left/top keeps the current
  // position; 'behavior' is accepted but ignored.
  if FViewport = nil then
    Exit;
  X := GetScrollX;
  Y := GetScrollY;
  GpTryGetFlatJsonNumber(AOptions, 'left', X);
  GpTryGetFlatJsonNumber(AOptions, 'top', Y);
  ScrollTo(X, Y);
end;

procedure TGpWindow.ScrollBy(const AX, AY: Double);
begin
  if FViewport <> nil then
    FViewport.ScrollBy(AX, AY);
end;

procedure TGpWindow.ScrollBy(const AOptions: string);
var
  DX, DY: Double;
begin
  // scrollBy(options): the deltas are options.left/options.top; a
  // missing or zero delta is a no-op (CSSOM-View).
  if FViewport = nil then
    Exit;
  DX := 0;
  DY := 0;
  GpTryGetFlatJsonNumber(AOptions, 'left', DX);
  GpTryGetFlatJsonNumber(AOptions, 'top', DY);
  if (DX = 0) and (DY = 0) then
    Exit;
  ScrollBy(DX, DY);
end;

function TGpWindow.RequestAnimationFrame(const ACallback: TProc): Cardinal;
var
  Handle: Integer;
begin
  Result := 0;
  if not Assigned(ACallback) then
    Exit;
  { Staged: one frame at 16 ms (60 Hz). A self-rescheduling PostTask
    loop would hang RunUntilIdle (tasks never run out), so the frame is
    a timer: re-arming from a due time in the future drains safely.
    Real vsync timing lands with the compositor. The callback receives
    no timestamp argument yet. }
  Handle := GpDefaultEventLoop.SetTimeout(ACallback, 16);
  Result := Cardinal(Handle);
  TrackTimer(Handle);
end;

procedure TGpWindow.CancelAnimationFrame(const AHandle: Cardinal);
begin
  GpDefaultEventLoop.ClearTimeout(Integer(AHandle));
  UntrackTimer(Integer(AHandle));
end;

function TGpWindow.SetTimeout(const AHandler: TProc; const ATimeout: Integer;
  const AArgs: array of const): Integer;
var
  Delay: UInt64;
  Handle: Integer;
begin
  // AArgs is accepted for IDL parity but ignored: AHandler is a
  // parameterless TProc, so there are no arguments to forward.
  Result := 0;
  if not Assigned(AHandler) then
    Exit; // JS throws a TypeError; 0 = invalid handle here
  // JS-style delay clamping: negative delays run as soon as possible.
  // (Integer bounds already cap at 2147483647.)
  if ATimeout < 0 then
    Delay := 0
  else
    Delay := UInt64(ATimeout);
  Handle := GpDefaultEventLoop.SetTimeout(AHandler, Delay);
  Result := Handle;
  TrackTimer(Handle);
end;

procedure TGpWindow.ClearTimeout(const AHandle: Integer);
begin
  GpDefaultEventLoop.ClearTimeout(AHandle);
  UntrackTimer(AHandle);
end;

function TGpWindow.SetInterval(const AHandler: TProc; const ATimeout: Integer;
  const AArgs: array of const): Integer;
var
  Delay: UInt64;
  Handle: Integer;
begin
  // AArgs is accepted for IDL parity but ignored (see SetTimeout).
  // JS nesting clamps (4 ms past 5 levels) are staged: the loop's own
  // 0 -> 1 ms floor applies.
  Result := 0;
  if not Assigned(AHandler) then
    Exit;
  if ATimeout < 0 then
    Delay := 0
  else
    Delay := UInt64(ATimeout);
  Handle := GpDefaultEventLoop.SetInterval(AHandler, Delay);
  Result := Handle;
  TrackTimer(Handle);
end;

procedure TGpWindow.ClearInterval(const AHandle: Integer);
begin
  GpDefaultEventLoop.ClearTimeout(AHandle);
  UntrackTimer(AHandle);
end;

procedure TGpWindow.QueueMicrotask(const ACallback: TProc);
begin
  if Assigned(ACallback) then
    GpDefaultEventLoop.QueueMicrotask(ACallback);
end;

function TGpWindow.Btoa(const ABtoa: string): string;
var
  Bytes: TBytes;
  I: Integer;
begin
  // HTML btoa: the input is a DOMString whose code points must all be
  // <= 255 (Latin-1); otherwise InvalidCharacterError. Staged: '' per
  // the engine's no-exception convention.
  for var C in ABtoa do
    if Ord(C) > 255 then
      Exit('');
  SetLength(Bytes, System.Length(ABtoa));
  for I := 1 to System.Length(ABtoa) do
    Bytes[I - 1] := Byte(Ord(ABtoa[I]));
  Result := GpBase64Encode(Bytes);
end;

function TGpWindow.Atob(const AAtob: string): string;
var
  Bytes: TBytes;
  I: Integer;
begin
  // HTML atob: standard base64 (ASCII whitespace stripped, '=' padding
  // validated); invalid input is an InvalidCharacterError — staged as ''
  // per the engine's no-exception convention. Each decoded byte maps to
  // the same code point in the result (Latin-1 reading).
  Result := '';
  if not GpTryBase64Decode(AAtob, Bytes) then
    Exit;
  SetLength(Result, System.Length(Bytes));
  for I := 0 to High(Bytes) do
    Result[I + 1] := Char(Bytes[I]);
end;

function TGpWindow.GetDefaultComputedStyle(const AElt: TGpElement;
  const APseudoElt: string): TObject;
begin
  Result := GetComputedStyle(AElt, APseudoElt);
end;

procedure TGpWindow.ScrollByLines(const ACount: Integer;
  const AOptions: string);
var
  Elt: TGpElement;
  Style: TGpComputedStyleDeclaration;
  FontSize, LineHeight: Double;
begin
  // Vertical line scrolling: ACount x the line height from the scrolling
  // element's computed style (falling back to body, then documentElement).
  // 'behavior' is accepted but ignored.
  if (FViewport = nil) or (ACount = 0) or (FDocument = nil) then
    Exit;
  Elt := FDocument.ScrollingElement;
  if Elt = nil then
    Elt := FDocument.Body;
  if Elt = nil then
    Elt := FDocument.DocumentElement;
  if Elt = nil then
    Exit;
  Style := FDocument.GetComputedStyle(Elt);
  if Style = nil then
    Exit;
  try
    FontSize := GpParseFontSizePx(Style.GetPropertyValue('font-size'));
    LineHeight := GpParseLineHeightPx(Style.GetPropertyValue('line-height'),
      FontSize);
  finally
    Style.Free; // caller-owned (the document creates it per call)
  end;
  ScrollBy(0, ACount * LineHeight);
end;

procedure TGpWindow.ScrollByPages(const ACount: Integer;
  const AOptions: string);
begin
  // Vertical page scrolling: ACount x the viewport height. 'behavior'
  // is accepted but ignored.
  if (FViewport = nil) or (ACount = 0) then
    Exit;
  ScrollBy(0, ACount * FViewport.HeightCss);
end;

procedure TGpWindow.UpdateCommands(const AAction: string);
begin
  // staged: no command manager
end;

function TGpWindow.Find(const AText: string; const AWholeWord: Boolean;
  const ASearchInFrames: Boolean; const ACaseSensitive: Boolean;
  const AForwards: Boolean): Boolean;
begin
  Result := False; // staged: no find-in-page UI
end;

procedure TGpWindow.Dump(const AStr: string);
begin
  // staged: no output sink
end;

procedure TGpWindow.SetResizable(const AResizable: Boolean);
begin
  // staged: no OS-window control on the window surface
end;

procedure TGpWindow.ReportError(const AError: TObject);
var
  Init: TGpErrorEventInit;
  Ev: TGpErrorEvent;
begin
  // Report an error to the window: a cancelable, non-bubbling, trusted
  // 'error' event carrying the error object; the OnError handler slot
  // (event type 'error') fires automatically with it.
  Init := Default(TGpErrorEventInit);
  Init.Bubbles := False;
  Init.Cancelable := True;
  Init.Error := AError;
  Ev := TGpErrorEvent.Create('error', Init);
  Ev.MarkTrusted;
  try
    DispatchEvent(Ev);
  finally
    Ev.Free;
  end;
end;

function TGpWindow.CreateImageBitmap(const AInput: TObject;
  const AOptions: string): TObject;
begin
  Result := nil; // staged: image decoding lands with the image specs
end;

function TGpWindow.StructuredClone(const AValue: TObject;
  const AOptions: string): TObject;
begin
  Result := nil; // staged: the structured clone lands with the serialization specs
end;

function TGpWindow.Fetch(const AInput, AInit: string): TObject;
begin
  Result := nil; // staged: no fetch implementation
end;

function TGpWindow.RequestIdleCallback(const ACallback: TProc;
  const AOptions: string): Integer;
var
  Handle: Integer;
begin
  Result := 0;
  if not Assigned(ACallback) then
    Exit;
  { Staged: runs at the next loop drain (timeout 0). A real IdleDeadline
    (TimeRemaining/DidTimeout) and idle scheduling land with the
    scheduler; the callback receives no deadline argument yet, and the
    'timeout' option is ignored. }
  Handle := GpDefaultEventLoop.SetTimeout(ACallback, 0);
  Result := Handle;
  TrackTimer(Handle);
end;

procedure TGpWindow.CancelIdleCallback(const AHandle: Integer);
begin
  GpDefaultEventLoop.ClearTimeout(AHandle);
  UntrackTimer(AHandle);
end;

end.
