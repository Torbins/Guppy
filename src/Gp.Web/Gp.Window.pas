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
  Gp.Dom, Gp.Events, Gp.Url, Gp.Viewport, Gp.Cssom;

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
    FOnCancel: TGpEventHandler;
    FOnClose: TGpEventHandler;
  public
    constructor Create(const AOptions: TGpCloseWatcherOptions);
    procedure RequestClose;
    procedure Close;
    procedure Destroy;
    property OnCancel: TGpEventHandler read FOnCancel write FOnCancel;
    property OnClose: TGpEventHandler read FOnClose write FOnClose;
  end;

  // ==== Navigation API =================================================

  TGpNavigationHistoryEntry = class(TGpEventTarget)
  strict private
    FUrl: string;
    FKey: string;
    FId: string;
    FIndex: Int64;
    FSameDocument: Boolean;
    function GetOnDispose: TGpEventHandler;
    procedure SetOnDispose(const AValue: TGpEventHandler);
  public
    constructor Create(const AUrl, AKey, AId: string; const AIndex: Int64;
      const ASameDocument: Boolean);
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
    FCurrentEntry: TGpNavigationHistoryEntry;
    FTransition: TGpNavigationTransition;
    FActivation: TGpNavigationActivation;
    FCanGoBack: Boolean;
    FCanGoForward: Boolean;
    function GetOnNavigate: TGpEventHandler;
    procedure SetOnNavigate(const AValue: TGpEventHandler);
    function GetOnNavigateSuccess: TGpEventHandler;
    procedure SetOnNavigateSuccess(const AValue: TGpEventHandler);
    function GetOnNavigateError: TGpEventHandler;
    procedure SetOnNavigateError(const AValue: TGpEventHandler);
    function GetOnCurrentEntryChange: TGpEventHandler;
    procedure SetOnCurrentEntryChange(const AValue: TGpEventHandler);
  public
    constructor Create;
    function Entries: TArray<TGpNavigationHistoryEntry>;
    property CurrentEntry: TGpNavigationHistoryEntry read FCurrentEntry;
    procedure UpdateCurrentEntry(const AState: TObject);
    property Transition: TGpNavigationTransition read FTransition;
    property Activation: TGpNavigationActivation read FActivation;
    property CanGoBack: Boolean read FCanGoBack;
    property CanGoForward: Boolean read FCanGoForward;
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

  // NavigateEvent (Navigation API, W7; staged: step 49 constructs and
  // dispatches it).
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
  public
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
    function GetSelection: TGpAbstractRange;
    function GetComputedStyle(const AElt: TGpElement;
      const APseudoElt: string = ''): TObject;
    function MatchMedia(const AQuery: string): TGpCssMediaQueryList;
    procedure MoveTo(const AX, AY: Integer);
    procedure MoveBy(const AX, AY: Integer);
    procedure ResizeTo(const AX, AY: Integer);
    procedure ResizeBy(const AX, AY: Integer);
    procedure Scroll; overload;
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

// Component setters are staged (step 49): a write needs a re-parse and
// re-navigate round-trip through the browsing context; discarded for now.
procedure TGpLocation.SetProtocol(const AValue: string);
begin
end;

procedure TGpLocation.SetHost(const AValue: string);
begin
end;

procedure TGpLocation.SetHostName(const AValue: string);
begin
end;

procedure TGpLocation.SetPort(const AValue: string);
begin
end;

procedure TGpLocation.SetPathName(const AValue: string);
begin
end;

procedure TGpLocation.SetSearch(const AValue: string);
begin
end;

procedure TGpLocation.SetHash(const AValue: string);
begin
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

constructor TGpCloseWatcher.Create(const AOptions: TGpCloseWatcherOptions);
begin
  inherited Create;
  FOnCancel := nil;
  FOnClose := nil;
end;

procedure TGpCloseWatcher.RequestClose;
begin
end;

procedure TGpCloseWatcher.Close;
begin
end;

procedure TGpCloseWatcher.Destroy;
begin
  inherited Destroy;
end;

{ ---- TGpNavigationHistoryEntry ---- }

constructor TGpNavigationHistoryEntry.Create(const AUrl, AKey, AId: string;
  const AIndex: Int64; const ASameDocument: Boolean);
begin
  inherited Create;
  FUrl := AUrl;
  FKey := AKey;
  FId := AId;
  FIndex := AIndex;
  FSameDocument := ASameDocument;
end;

function TGpNavigationHistoryEntry.GetState: TObject;
begin
  Result := nil;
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

{ ---- TGpNavigateEvent (staged: step 49 constructs and dispatches) ---- }

procedure TGpNavigateEvent.Intercept(const AOptions: string);
begin
end;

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

{ ---- TGpNavigation ---- }

constructor TGpNavigation.Create;
begin
  inherited Create;
  FCurrentEntry := nil;
  FTransition := nil;
  FActivation := nil;
  FCanGoBack := False;
  FCanGoForward := False;
end;

function TGpNavigation.Entries: TArray<TGpNavigationHistoryEntry>;
begin
  Result := nil;
end;

procedure TGpNavigation.UpdateCurrentEntry(const AState: TObject);
begin
end;

function TGpNavigation.Navigate(const AUrl, AOptions: string): TObject;
begin
  Result := nil;
end;

function TGpNavigation.Reload(const AOptions: string): TObject;
begin
  Result := nil;
end;

function TGpNavigation.TraverseTo(const AKey, AOptions: string): TObject;
begin
  Result := nil;
end;

function TGpNavigation.Back(const AOptions: string): TObject;
begin
  Result := nil;
end;

function TGpNavigation.Forward(const AOptions: string): TObject;
begin
  Result := nil;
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
end;

destructor TGpWindow.Destroy;
begin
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
end;

procedure TGpWindow.Stop;
begin
end;

procedure TGpWindow.Focus;
begin
end;

procedure TGpWindow.Blur;
begin
end;

procedure TGpWindow.PostMessage(const AMessage, ATargetOrigin: string);
begin
end;

procedure TGpWindow.PostMessage2(const AMessage: string; const AOptions: string);
begin
end;

procedure TGpWindow.CaptureEvents;
begin
end;

procedure TGpWindow.ReleaseEvents;
begin
end;

function TGpWindow.GetSelection: TGpAbstractRange;
begin
  Result := nil;
end;

function TGpWindow.GetComputedStyle(const AElt: TGpElement;
  const APseudoElt: string): TObject;
begin
  Result := nil;
end;

function TGpWindow.MatchMedia(const AQuery: string): TGpCssMediaQueryList;
begin
  Result := nil;
end;

procedure TGpWindow.MoveTo(const AX, AY: Integer);
begin
end;

procedure TGpWindow.MoveBy(const AX, AY: Integer);
begin
end;

procedure TGpWindow.ResizeTo(const AX, AY: Integer);
begin
end;

procedure TGpWindow.ResizeBy(const AX, AY: Integer);
begin
end;

procedure TGpWindow.Scroll;
begin
end;

procedure TGpWindow.Scroll(const AOptions: string);
begin
end;

procedure TGpWindow.ScrollTo(const AX, AY: Double);
begin
  if FViewport <> nil then
    FViewport.ScrollTo(AX, AY);
end;

procedure TGpWindow.ScrollTo(const AOptions: string);
begin
end;

procedure TGpWindow.ScrollBy(const AX, AY: Double);
begin
  if FViewport <> nil then
    FViewport.ScrollBy(AX, AY);
end;

procedure TGpWindow.ScrollBy(const AOptions: string);
begin
end;

function TGpWindow.RequestAnimationFrame(const ACallback: TProc): Cardinal;
begin
  Result := 0;
end;

procedure TGpWindow.CancelAnimationFrame(const AHandle: Cardinal);
begin
end;

function TGpWindow.SetTimeout(const AHandler: TProc; const ATimeout: Integer;
  const AArgs: array of const): Integer;
begin
  Result := 0;
end;

procedure TGpWindow.ClearTimeout(const AHandle: Integer);
begin
end;

function TGpWindow.SetInterval(const AHandler: TProc; const ATimeout: Integer;
  const AArgs: array of const): Integer;
begin
  Result := 0;
end;

procedure TGpWindow.ClearInterval(const AHandle: Integer);
begin
end;

procedure TGpWindow.QueueMicrotask(const ACallback: TProc);
begin
end;

function TGpWindow.Btoa(const ABtoa: string): string;
begin
  Result := '';
end;

function TGpWindow.Atob(const AAtob: string): string;
begin
  Result := '';
end;

function TGpWindow.GetDefaultComputedStyle(const AElt: TGpElement;
  const APseudoElt: string): TObject;
begin
  Result := GetComputedStyle(AElt, APseudoElt);
end;

procedure TGpWindow.ScrollByLines(const ACount: Integer;
  const AOptions: string);
begin
end;

procedure TGpWindow.ScrollByPages(const ACount: Integer;
  const AOptions: string);
begin
end;

procedure TGpWindow.UpdateCommands(const AAction: string);
begin
end;

function TGpWindow.Find(const AText: string; const AWholeWord: Boolean;
  const ASearchInFrames: Boolean; const ACaseSensitive: Boolean;
  const AForwards: Boolean): Boolean;
begin
  Result := False; // staged: no find-in-page UI
end;

procedure TGpWindow.Dump(const AStr: string);
begin
end;

procedure TGpWindow.SetResizable(const AResizable: Boolean);
begin
end;

procedure TGpWindow.ReportError(const AError: TObject);
begin
end;

function TGpWindow.CreateImageBitmap(const AInput: TObject;
  const AOptions: string): TObject;
begin
  Result := nil; // staged: image decoding lands with the image specs
end;

function TGpWindow.StructuredClone(const AValue: TObject;
  const AOptions: string): TObject;
begin
  Result := nil;
end;

function TGpWindow.Fetch(const AInput, AInit: string): TObject;
begin
  Result := nil;
end;

function TGpWindow.RequestIdleCallback(const ACallback: TProc;
  const AOptions: string): Integer;
begin
  Result := 0;
end;

procedure TGpWindow.CancelIdleCallback(const AHandle: Integer);
begin
end;

end.
