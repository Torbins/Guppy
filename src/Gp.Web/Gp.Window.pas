{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

// Gp.Window - Window / global scope WebIDL surface (PLAN W6/W7).
// Real behavior is owned by bracketed steps (46 DOM bindings, 49 browsing
// context); this unit provides the Delphi type surface so every WebIDL
// attribute/operation is present via RTTI (checked by
// GpWebIdlConformanceTests). Staged members return defaults/nil.

unit Gp.Window;

{$ALIGN 8}
{$MINENUMSIZE 4}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

interface

uses
  System.SysUtils, System.Generics.Collections,
  Gp.Base, Gp.Dom, Gp.Events, Gp.Viewport, Gp.Cssom, Gp.Geometry;

type
  TGpWindow = class;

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
  public
    constructor Create;
    property Href: string read FHref write FHref;
    procedure Assign(const AUrl: string);
  end;

  TGpHistory = class(TObject)
  strict private
    FLength: Cardinal;
  public
    constructor Create;
    property Length: Cardinal read FLength;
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
  public
    constructor Create(const AType: string);
    property Type_: string read FType_;
  end;

  TGpMimeTypeArray = class(TObject)
  strict private
    FCount: Cardinal;
  public
    constructor Create;
    destructor Destroy; override;
    property Length: Cardinal read FCount;
  end;

  TGpPlugin = class(TObject)
  strict private
    FName: string;
  public
    constructor Create(const AName: string);
    property Name: string read FName;
  end;

  TGpPluginArray = class(TObject)
  strict private
    FCount: Cardinal;
  public
    constructor Create;
    destructor Destroy; override;
    property Length: Cardinal read FCount;
  end;

  TGpNavigator = class(TObject)
  strict private
    FAppCodeName: string;
    FAppName: string;
    FUserAgent: string;
    FProduct: string;
    FLanguage: string;
    FOnLine: Boolean;
    FCookieEnabled: Boolean;
    FStorage: TGpStorageManager;
    FPermissions: TGpPermissions;
    FMimeTypes: TGpMimeTypeArray;
    FPlugins: TGpPluginArray;
    FUserActivation: TGpUserActivation;
  public
    constructor Create;
    destructor Destroy; override;
    property AppCodeName: string read FAppCodeName;
    property AppName: string read FAppName;
    property UserAgent: string read FUserAgent;
    property Product: string read FProduct;
    property Language: string read FLanguage;
    property OnLine: Boolean read FOnLine;
    property CookieEnabled: Boolean read FCookieEnabled;
    property Storage: TGpStorageManager read FStorage;
    property Permissions: TGpPermissions read FPermissions;
    property MimeTypes: TGpMimeTypeArray read FMimeTypes;
    property Plugins: TGpPluginArray read FPlugins;
    property UserActivation: TGpUserActivation read FUserActivation;
  end;

  TGpStorage = class(TObject)
  strict private
    FCount: Cardinal;
  public
    constructor Create;
    destructor Destroy; override;
    property Length: Cardinal read FCount;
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
  public
    constructor Create(const ANavigationType: string;
      const AFrom: TGpNavigationHistoryEntry;
      const ATo: TGpNavigationDestination);
    property NavigationType: string read FNavigationType;
    property From: TGpNavigationHistoryEntry read FFrom;
    property To_: TGpNavigationDestination read FTo;
  end;

  TGpNavigation = class(TGpEventTarget)
  strict private
    FCurrentEntry: TGpNavigationHistoryEntry;
    FTransition: TGpNavigationTransition;
    FActivation: TGpNavigationActivation;
    FCanGoBack: Boolean;
    FCanGoForward: Boolean;
  public
    constructor Create;
    function Entries: TArray<TGpNavigationHistoryEntry>;
    property CurrentEntry: TGpNavigationHistoryEntry read FCurrentEntry;
    procedure UpdateCurrentEntry(const AState: TObject);
    property Transition: TGpNavigationTransition read FTransition;
    property Activation: TGpNavigationActivation read FActivation;
    property CanGoBack: Boolean read FCanGoBack;
    property CanGoForward: Boolean read FCanGoForward;
    function Navigate(const AUrl: string; const AOptions: string = ''): TObject;
    function Reload(const AOptions: string = ''): TObject;
    function TraverseTo(const AKey: string; const AOptions: string = ''): TObject;
    function Back(const AOptions: string = ''): TObject;
    function Forward(const AOptions: string = ''): TObject;
  end;

  TGpWindow = class(TGpEventTarget)
  strict private
    FWindowProxy: TGpWindowProxy;
    FSelfProxy: TGpWindowProxy;
    FDocument: TGpDocument;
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
    FInnerWidth: Double;
    FInnerHeight: Double;
    FOrigin: string;
    FCrossOriginIsolated: Boolean;
    FIsSecureContext: Boolean;
    FOnAbort: TGpEventHandler;
    FOnBlur: TGpEventHandler;
    FOnError: TGpEventHandler;
    FOnFocus: TGpEventHandler;
    FOnClick: TGpEventHandler;
    FOnLoad: TGpEventHandler;
    FOnResize: TGpEventHandler;
    FOnScroll: TGpEventHandler;
    FOnUnload: TGpEventHandler;
  public
    constructor Create(const ADocument: TGpDocument);
    destructor Destroy; override;
    property Window: TGpWindowProxy read FWindowProxy;
    property Self: TGpWindowProxy read FSelfProxy;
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
    property InnerWidth: Double read FInnerWidth;
    property InnerHeight: Double read FInnerHeight;
    property Origin: string read FOrigin;
    property CrossOriginIsolated: Boolean read FCrossOriginIsolated;
    property IsSecureContext: Boolean read FIsSecureContext;
    property OnAbort: TGpEventHandler read FOnAbort write FOnAbort;
    property OnBlur: TGpEventHandler read FOnBlur write FOnBlur;
    property OnError: TGpEventHandler read FOnError write FOnError;
    property OnFocus: TGpEventHandler read FOnFocus write FOnFocus;
    property OnClick: TGpEventHandler read FOnClick write FOnClick;
    property OnLoad: TGpEventHandler read FOnLoad write FOnLoad;
    property OnResize: TGpEventHandler read FOnResize write FOnResize;
    property OnScroll: TGpEventHandler read FOnScroll write FOnScroll;
    property OnUnload: TGpEventHandler read FOnUnload write FOnUnload;
    procedure Alert; overload;
    procedure Alert(const AMessage: string); overload;
    function Confirm(const AMessage: string = ''): Boolean;
    function Prompt(const AMessage: string = ''; const ADefault: string = ''): string;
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
    function Atox(const AAtox: string): string;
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

constructor TGpLocation.Create;
begin
  inherited Create;
  FHref := 'about:blank';
end;

procedure TGpLocation.Assign(const AUrl: string);
begin
  FHref := AUrl;
end;

constructor TGpHistory.Create;
begin
  inherited Create;
  FLength := 1;
end;

constructor TGpUserActivation.Create;
begin
  inherited Create;
  FHasBeenActive := False;
  FIsActive := False;
end;

constructor TGpMimeType.Create(const AType: string);
begin
  inherited Create;
  FType_ := AType;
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

constructor TGpPlugin.Create(const AName: string);
begin
  inherited Create;
  FName := AName;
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

constructor TGpNavigator.Create;
begin
  inherited Create;
  FAppCodeName := 'Mozilla';
  FAppName := 'Netscape';
  FUserAgent := 'GeckoPas';
  FProduct := 'Gecko';
  FLanguage := 'en-US';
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
  FStorage.Free;
  FPermissions.Free;
  FMimeTypes.Free;
  FPlugins.Free;
  FUserActivation.Free;
  inherited Destroy;
end;

constructor TGpStorage.Create;
begin
  inherited Create;
  FCount := 0;
end;

destructor TGpStorage.Destroy;
begin
  inherited Destroy;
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
  FSelfProxy := TGpWindowProxy.Create(Self);
  FDocument := ADocument;
  FLocation := TGpLocation.Create;
  FHistory := TGpHistory.Create;
  FNavigator := TGpNavigator.Create;
  FExternal := TGpExternal.Create;
  FScreen := TGpScreen.Create;
  FVisualViewport := TGpVisualViewport.Create;
  FStatus := '';
  FClosed := False;
  FName := '';
  FLength := 0;
  FTop := nil;
  FParent := nil;
  FOpener := nil;
  FFrameElement := nil;
  FClientInformation := FNavigator;
  FInnerWidth := 1024;
  FInnerHeight := 768;
  FOrigin := 'null';
  FCrossOriginIsolated := False;
  FIsSecureContext := False;
  FOnAbort := nil;
  FOnBlur := nil;
  FOnError := nil;
  FOnFocus := nil;
  FOnClick := nil;
  FOnLoad := nil;
  FOnResize := nil;
  FOnScroll := nil;
  FOnUnload := nil;
end;

destructor TGpWindow.Destroy;
begin
  FWindowProxy.Free;
  FSelfProxy.Free;
  FLocation.Free;
  FHistory.Free;
  FNavigator.Free;
  FExternal.Free;
  FScreen.Free;
  FVisualViewport.Free;
  inherited Destroy;
end;

procedure TGpWindow.Alert;
begin
end;

procedure TGpWindow.Alert(const AMessage: string);
begin
end;

function TGpWindow.Confirm(const AMessage: string): Boolean;
begin
  Result := True;
end;

function TGpWindow.Prompt(const AMessage, ADefault: string): string;
begin
  Result := ADefault;
end;

procedure TGpWindow.Print;
begin
end;

function TGpWindow.Open(const AUrl, ATarget, AFeatures: string): TGpWindowProxy;
begin
  Result := nil;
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
end;

procedure TGpWindow.ScrollTo(const AOptions: string);
begin
end;

procedure TGpWindow.ScrollBy(const AX, AY: Double);
begin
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

function TGpWindow.Atox(const AAtox: string): string;
begin
  Result := '';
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