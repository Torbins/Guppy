{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

// Gp.Browser.Vcl - TGuppyBrowser, the VCL browser control (plan step
// 53). A thin TCustomControl shell over the framework-free TGpBrowser
// core (Gp.Browser): OS messages map to viewport resize/scroll and to
// trusted key/pointer dispatch; Paint blits the display list through
// the VCL renderer sink. Not an nsIWebBrowser surface.

unit Gp.Browser.Vcl;

{$ALIGN 8}
{$MINENUMSIZE 4}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

interface

uses
  System.SysUtils, System.Classes, System.Types, Winapi.Windows, Vcl.Graphics, Vcl.Controls,
  Gp.Base, Gp.Types, Gp.Dom, Gp.Browser, Gp.BrowsingContext, Gp.Loader,
  Gp.Viewport, Gp.Render, Gp.RendererVcl, Gp.Window;

type
  TGuppyErrorEvent = procedure(Sender: TObject; const AMessage: string) of object;
  TGuppyProgressEvent = procedure(Sender: TObject; APhase: TGpLoadPhase;
    ABytesDone, ABytesTotal: Int64) of object;
  TGuppyConsoleEvent = procedure(Sender: TObject; const ALevel, AMessage: string) of object;
  TGuppyAlertEvent = procedure(Sender: TObject; const AMessage: string) of object;
  TGuppyConfirmEvent = procedure(Sender: TObject; const AMessage: string; var AResult: Boolean) of object;
  TGuppyPromptEvent = procedure(Sender: TObject; const AMessage: string;
    var AValue: string; var AAccepted: Boolean) of object;
  TGuppyWindowRequestEvent = procedure(Sender: TObject;
    const AUrl, ATarget, AFeatures: string; var AHandled: Boolean) of object;

  TGuppyBrowser = class(TCustomControl)
  private
    FBrowser: TGpBrowser; // owned
    FOnLoad: TNotifyEvent;
    FOnDOMReady: TNotifyEvent;
    FOnLocationChange: TNotifyEvent;
    FOnTitleChange: TNotifyEvent;
    FOnError: TGuppyErrorEvent;
    FOnProgress: TGuppyProgressEvent;
    FOnConsole: TGuppyConsoleEvent;
    FOnAlert: TGuppyAlertEvent;
    FOnConfirm: TGuppyConfirmEvent;
    FOnPrompt: TGuppyPromptEvent;
    FOnPrint: TNotifyEvent;
    FOnBlankWindowRequest: TGuppyWindowRequestEvent;
    FRendererKind: TGpVclRendererKind;
    procedure InitBrowser(const ALoader: TGpLoader; ATextShaping: TGpBrowserTextShaping);
    function GetLocation: string;
    procedure SetLocation(const AValue: string);
    function GetTitle: string;
    function GetWindow: TGpWindow;
    // VCL does not dispatch Resize for a parentless control; sync the
    // viewport size at API entry points as well as in Resize/Paint.
    procedure SyncSize;
  protected
    procedure Paint; override;
    procedure Resize; override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure MouseMove(Shift: TShiftState; X, Y: Integer); override;
    procedure MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    function DoMouseWheel(Shift: TShiftState; WheelDelta: Integer; MousePos: TPoint): Boolean; override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    procedure KeyUp(var Key: Word; Shift: TShiftState); override;
  public
    constructor Create(AOwner: TComponent); overload; override;
    { ALoader <> nil: the core borrows it — the caller owns it, keeps it
      alive past this control, and its own policy applies (no drive roots
      are added); nil: the core owns a fresh loader. }
    constructor Create(AOwner: TComponent; const ALoader: TGpLoader;
      ATextShaping: TGpBrowserTextShaping = gpTextHarfBuzz); reintroduce; overload;
    destructor Destroy; override;
    { Full navigation (synchronous). }
    function Navigate(const AUrl: string): Boolean;
    function LoadHTML(const AHtml: string; const ABaseUrl: string = ''): Boolean;
    procedure SetHTML(const AHtml: string; const ABaseUrl: string = '');
    function Back: Boolean;
    function Forward: Boolean;
    function Reload: Boolean;
    { Evaluates JavaScript in the current document; '' + OnError on failure. }
    function EvalJS(const ASource: string): string;
    function GetHTML: string;
    procedure InsertCSS(const ACssText: string);
    function SaveScreenshot(const AFileName: string): Boolean;
    { PNG bytes of the current layout at CSS size (no file). }
    function ScreenshotPng: RawByteString;
    { The core's loader (owned when created without one). }
    function GetLoader: TGpLoader;
    property Loader: TGpLoader read GetLoader;
    { True only inside load callbacks (loads are synchronous). }
    function GetBusy: Boolean;
    property Busy: Boolean read GetBusy;
    { file: URL access policy — see TGpBrowser.AllowLocalFileAccess. }
    function GetAllowLocalFileAccess: Boolean;
    procedure SetAllowLocalFileAccess(AValue: Boolean);
    property AllowLocalFileAccess: Boolean read GetAllowLocalFileAccess
      write SetAllowLocalFileAccess;
    { The framework-free core (borrowed view owned by this control). }
    property Browser: TGpBrowser read FBrowser;
    function GetBrowsingContext: TGpBrowsingContext;
    property BrowsingContext: TGpBrowsingContext read GetBrowsingContext;
    function GetViewport: TGpViewport;
    property Viewport: TGpViewport read GetViewport;
    function GetDocument: TGpDocument;
    property Document: TGpDocument read GetDocument;
    { Borrowed from the current document. Reacquire after navigation. }
    property Window: TGpWindow read GetWindow;
    property Location: string read GetLocation write SetLocation;
    property Title: string read GetTitle;
    function GetCanGoBack: Boolean;
    property CanGoBack: Boolean read GetCanGoBack;
    function GetCanGoForward: Boolean;
    property CanGoForward: Boolean read GetCanGoForward;
    function GetEnableJavaScript: Boolean;
    procedure SetEnableJavaScript(AValue: Boolean);
    function GetRendererKind: TGpVclRendererKind;
    procedure SetRendererKind(const AValue: TGpVclRendererKind);
    property EnableJavaScript: Boolean read GetEnableJavaScript write SetEnableJavaScript;
    { Display-list sink used by Paint. gpVclDirect2D/gpVclSkia need the
      app to link Gp.RendererDirect2D/Gp.RendererSkia (sink registration);
      when unavailable, Paint falls back to the Soft (GDI) sink. }
    property RendererKind: TGpVclRendererKind read GetRendererKind write SetRendererKind
      default gpVclSoft;
  published
    property OnLoad: TNotifyEvent read FOnLoad write FOnLoad;
    property OnDOMReady: TNotifyEvent read FOnDOMReady write FOnDOMReady;
    property OnLocationChange: TNotifyEvent read FOnLocationChange write FOnLocationChange;
    property OnTitleChange: TNotifyEvent read FOnTitleChange write FOnTitleChange;
    property OnError: TGuppyErrorEvent read FOnError write FOnError;
    property OnProgress: TGuppyProgressEvent read FOnProgress write FOnProgress;
    property OnConsole: TGuppyConsoleEvent read FOnConsole write FOnConsole;
    property OnAlert: TGuppyAlertEvent read FOnAlert write FOnAlert;
    property OnConfirm: TGuppyConfirmEvent read FOnConfirm write FOnConfirm;
    property OnPrompt: TGuppyPromptEvent read FOnPrompt write FOnPrompt;
    property OnPrint: TNotifyEvent read FOnPrint write FOnPrint;
    property OnBlankWindowRequest: TGuppyWindowRequestEvent read FOnBlankWindowRequest write FOnBlankWindowRequest;
  end;

procedure Register;

implementation

{ ---- VCL key mapping (staged subset) ---- }

function MapVclKey(AKey: Word; AShift: TShiftState): TGpKeyInput;
begin
  Result := Default(TGpKeyInput);
  Result.CtrlKey := ssCtrl in AShift;
  Result.AltKey := ssAlt in AShift;
  Result.ShiftKey := ssShift in AShift;
  case AKey of
    VK_BACK: Result.Key := 'Backspace';
    VK_TAB: Result.Key := 'Tab';
    VK_RETURN: Result.Key := 'Enter';
    VK_ESCAPE: Result.Key := 'Escape';
    VK_DELETE: Result.Key := 'Delete';
    VK_LEFT: Result.Key := 'ArrowLeft';
    VK_RIGHT: Result.Key := 'ArrowRight';
    VK_UP: Result.Key := 'ArrowUp';
    VK_DOWN: Result.Key := 'ArrowDown';
    VK_HOME: Result.Key := 'Home';
    VK_END: Result.Key := 'End';
    VK_SPACE: Result.Key := ' ';
  else
    if (AKey >= Ord('0')) and (AKey <= Ord('9')) then
      Result.Key := Chr(AKey)
    else if (AKey >= Ord('A')) and (AKey <= Ord('Z')) then
    begin
      Result.Code := 'Key' + Chr(AKey);
      if ssShift in AShift then
        Result.Key := Chr(AKey)
      else
        Result.Key := LowerCase(Chr(AKey));
    end;
  end;
end;

{ ---- TGuppyBrowser ---- }

constructor TGuppyBrowser.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  InitBrowser(nil, gpTextHarfBuzz);
end;

constructor TGuppyBrowser.Create(AOwner: TComponent; const ALoader: TGpLoader;
  ATextShaping: TGpBrowserTextShaping);
begin
  inherited Create(AOwner);
  InitBrowser(ALoader, ATextShaping);
end;

procedure TGuppyBrowser.InitBrowser(const ALoader: TGpLoader; ATextShaping: TGpBrowserTextShaping);
begin
  // TabStop is left at the TCustomControl default: setting it here
  // raises on a handle-less control (no parent window). Embedders set
  // TabStop := True when parenting.
  FBrowser := TGpBrowser.Create(ALoader, Width, Height, ATextShaping);
  FBrowser.OnRepaint := procedure begin Invalidate; end;
  FBrowser.OnLoad := procedure
    begin
      Invalidate;
      if Assigned(FOnLoad) then
        FOnLoad(Self);
    end;
  FBrowser.OnDOMReady := procedure
    begin
      if Assigned(FOnDOMReady) then
        FOnDOMReady(Self);
    end;
  FBrowser.OnLocationChange := procedure(const AValue: string)
    begin
      if Assigned(FOnLocationChange) then
        FOnLocationChange(Self);
      Invalidate;
    end;
  FBrowser.OnTitleChange := procedure(const AValue: string)
    begin
      if Assigned(FOnTitleChange) then
        FOnTitleChange(Self);
    end;
  FBrowser.OnError := procedure(const AMessage: string)
    begin
      if Assigned(FOnError) then
        FOnError(Self, AMessage);
    end;
  FBrowser.OnProgress := procedure(APhase: TGpLoadPhase; ADone, ATotal: Int64)
    begin
      if Assigned(FOnProgress) then
        FOnProgress(Self, APhase, ADone, ATotal);
    end;
  FBrowser.OnConsole := procedure(const ALevel, AMessage: string)
    begin
      if Assigned(FOnConsole) then
        FOnConsole(Self, ALevel, AMessage);
    end;
  FBrowser.OnAlert := procedure(const AMessage: string)
    begin
      if Assigned(FOnAlert) then
        FOnAlert(Self, AMessage);
    end;
  FBrowser.OnConfirm := function(const AMessage: string): Boolean
    begin
      Result := False;
      if Assigned(FOnConfirm) then
        FOnConfirm(Self, AMessage, Result);
    end;
  FBrowser.OnPrompt := function(const AMessage, ADefault: string; out AValue: string): Boolean
    begin
      Result := False;
      AValue := ADefault;
      if Assigned(FOnPrompt) then
        FOnPrompt(Self, AMessage, AValue, Result);
    end;
  FBrowser.OnPrint := procedure
    begin
      if Assigned(FOnPrint) then
        FOnPrint(Self);
    end;
  FBrowser.OnWindowOpen := function(const AUrl, ATarget, AFeatures: string): Boolean
    begin
      Result := False;
      if Assigned(FOnBlankWindowRequest) then
        FOnBlankWindowRequest(Self, AUrl, ATarget, AFeatures, Result);
    end;
end;

destructor TGuppyBrowser.Destroy;
begin
  FBrowser.Free;
  inherited Destroy;
end;

function TGuppyBrowser.GetLocation: string;
begin
  Result := FBrowser.Location;
end;

procedure TGuppyBrowser.SetLocation(const AValue: string);
begin
  Navigate(AValue);
end;

function TGuppyBrowser.GetTitle: string;
begin
  Result := FBrowser.Title;
end;

function TGuppyBrowser.GetBrowsingContext: TGpBrowsingContext;
begin
  Result := FBrowser.BrowsingContext;
end;

function TGuppyBrowser.GetViewport: TGpViewport;
begin
  Result := FBrowser.Viewport;
end;

function TGuppyBrowser.GetDocument: TGpDocument;
begin
  Result := FBrowser.Document;
end;

function TGuppyBrowser.GetWindow: TGpWindow;
begin
  SyncSize;
  Result := FBrowser.Window;
end;

function TGuppyBrowser.GetCanGoBack: Boolean;
begin
  Result := FBrowser.CanGoBack;
end;

function TGuppyBrowser.GetCanGoForward: Boolean;
begin
  Result := FBrowser.CanGoForward;
end;

function TGuppyBrowser.GetEnableJavaScript: Boolean;
begin
  Result := FBrowser.EnableJavaScript;
end;

procedure TGuppyBrowser.SetEnableJavaScript(AValue: Boolean);
begin
  FBrowser.EnableJavaScript := AValue;
end;

function TGuppyBrowser.GetRendererKind: TGpVclRendererKind;
begin
  Result := FRendererKind;
end;

procedure TGuppyBrowser.SetRendererKind(const AValue: TGpVclRendererKind);
begin
  if FRendererKind <> AValue then
  begin
    FRendererKind := AValue;
    Invalidate;
  end;
end;

procedure TGuppyBrowser.SyncSize;
begin
  if (FBrowser <> nil) and (Width > 0) and (Height > 0) and
     ((FBrowser.Viewport.WidthCss <> Width) or
      (FBrowser.Viewport.HeightCss <> Height)) then
    FBrowser.Resize(Width, Height);
end;

function TGuppyBrowser.Navigate(const AUrl: string): Boolean;
begin
  SyncSize;
  Result := FBrowser.Navigate(AUrl);
  Invalidate;
end;

function TGuppyBrowser.LoadHTML(const AHtml: string; const ABaseUrl: string = ''): Boolean;
begin
  SyncSize;
  Result := FBrowser.LoadHTML(AHtml, ABaseUrl);
  Invalidate;
end;

procedure TGuppyBrowser.SetHTML(const AHtml: string; const ABaseUrl: string = '');
begin
  LoadHTML(AHtml, ABaseUrl);
end;

function TGuppyBrowser.Back: Boolean;
begin
  Result := FBrowser.Back;
  Invalidate;
end;

function TGuppyBrowser.Forward: Boolean;
begin
  Result := FBrowser.Forward;
  Invalidate;
end;

function TGuppyBrowser.Reload: Boolean;
begin
  Result := FBrowser.Reload;
  Invalidate;
end;

function TGuppyBrowser.EvalJS(const ASource: string): string;
begin
  SyncSize;
  Result := FBrowser.EvalJS(ASource);
  Invalidate; // script may have mutated the DOM
end;

function TGuppyBrowser.GetHTML: string;
begin
  Result := FBrowser.GetHTML;
end;

procedure TGuppyBrowser.InsertCSS(const ACssText: string);
begin
  FBrowser.InsertCSS(ACssText);
  Invalidate;
end;

function TGuppyBrowser.SaveScreenshot(const AFileName: string): Boolean;
begin
  Result := FBrowser.SaveScreenshot(AFileName);
end;

function TGuppyBrowser.ScreenshotPng: RawByteString;
begin
  Result := FBrowser.ScreenshotPng;
end;

function TGuppyBrowser.GetLoader: TGpLoader;
begin
  Result := FBrowser.Loader;
end;

function TGuppyBrowser.GetBusy: Boolean;
begin
  Result := FBrowser.Busy;
end;

function TGuppyBrowser.GetAllowLocalFileAccess: Boolean;
begin
  Result := FBrowser.AllowLocalFileAccess;
end;

procedure TGuppyBrowser.SetAllowLocalFileAccess(AValue: Boolean);
begin
  FBrowser.AllowLocalFileAccess := AValue;
end;

procedure TGuppyBrowser.Paint;
var
  List: TGpDisplayList;
  Bmp: TBitmap;
  W, H: Integer;
begin
  if FBrowser = nil then
    Exit;
  W := Width;
  H := Height;
  if (W <= 0) or (H <= 0) then
    Exit;
  if (FBrowser.Viewport.WidthCss <> W) or (FBrowser.Viewport.HeightCss <> H) then
    FBrowser.Resize(W, H);
  if FBrowser.Viewport.RootBox = nil then
    Exit;
  // TGpDisplayList is a managed record (auto-finalized).
  List := FBrowser.BuildDisplayList;
  Bmp := TGpRendererVcl.CreateBitmapKind(List, W, H, TGpRgba.Create(255, 255, 255), FRendererKind);
  if Bmp = nil then
    Bmp := TGpRendererVcl.CreateBitmap(List, W, H, TGpRgba.Create(255, 255, 255));
  try
    if Bmp <> nil then
      Canvas.Draw(0, 0, Bmp);
  finally
    Bmp.Free;
  end;
end;

procedure TGuppyBrowser.Resize;
begin
  inherited Resize;
  if (FBrowser <> nil) and (Width > 0) and (Height > 0) then
    FBrowser.Resize(Width, Height);
end;

procedure TGuppyBrowser.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  SetFocus;
  FBrowser.DispatchPointer('mousedown', X, Y, Ord(Button));
  inherited MouseDown(Button, Shift, X, Y);
end;

procedure TGuppyBrowser.MouseMove(Shift: TShiftState; X, Y: Integer);
begin
  FBrowser.DispatchPointer('mousemove', X, Y, -1);
  inherited MouseMove(Shift, X, Y);
end;

procedure TGuppyBrowser.MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  FBrowser.DispatchPointer('mouseup', X, Y, Ord(Button));
  inherited MouseUp(Button, Shift, X, Y);
end;

function TGuppyBrowser.DoMouseWheel(Shift: TShiftState; WheelDelta: Integer; MousePos: TPoint): Boolean;
begin
  Result := False;
  if FBrowser <> nil then
  begin
    var Local := ScreenToClient(MousePos);
    Result := FBrowser.DispatchWheel(Local.X, Local.Y, WheelDelta, ssShift in Shift,
      ssCtrl in Shift, ssAlt in Shift);
  end;
  if not Result then
    Result := inherited DoMouseWheel(Shift, WheelDelta, MousePos);
end;

procedure TGuppyBrowser.KeyDown(var Key: Word; Shift: TShiftState);
begin
  FBrowser.DispatchKey(MapVclKey(Key, Shift), True);
  inherited KeyDown(Key, Shift);
end;

procedure TGuppyBrowser.KeyUp(var Key: Word; Shift: TShiftState);
begin
  FBrowser.DispatchKey(MapVclKey(Key, Shift), False);
  inherited KeyUp(Key, Shift);
end;

procedure Register;
begin
  RegisterComponents('Guppy', [TGuppyBrowser]);
end;

end.
