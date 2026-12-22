{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

// Gp.Browser.Fmx - TGeckoPasBrowserFmx, the FMX browser control (plan
// step 53). Sibling of the VCL TGeckoPasBrowser over the same
// framework-free TGpBrowser core: FMX input/resize map to viewport and
// trusted dispatch; Paint blits through the FMX renderer sink.

unit Gp.Browser.Fmx;

{$ALIGN 8}
{$MINENUMSIZE 4}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

interface

uses
  System.SysUtils, System.Classes, System.UITypes, System.Types, System.UIConsts,
  FMX.Controls, FMX.Graphics, FMX.Types,
  Gp.Base, Gp.Types, Gp.Dom, Gp.Browser, Gp.BrowsingContext, Gp.Loader,
  Gp.Viewport, Gp.Render, Gp.RendererFmx, Gp.Window;

type
  TGeckoPasFmxErrorEvent = procedure(Sender: TObject; const AMessage: string) of object;
  TGeckoPasFmxProgressEvent = procedure(Sender: TObject; APhase: TGpLoadPhase;
    ABytesDone, ABytesTotal: Int64) of object;
  TGeckoPasFmxConsoleEvent = procedure(Sender: TObject; const ALevel, AMessage: string) of object;
  TGeckoPasFmxAlertEvent = procedure(Sender: TObject; const AMessage: string) of object;
  TGeckoPasFmxConfirmEvent = procedure(Sender: TObject; const AMessage: string; var AResult: Boolean) of object;
  TGeckoPasFmxPromptEvent = procedure(Sender: TObject; const AMessage: string;
    var AValue: string; var AAccepted: Boolean) of object;
  TGeckoPasFmxWindowRequestEvent = procedure(Sender: TObject;
    const AUrl, ATarget, AFeatures: string; var AHandled: Boolean) of object;

  TGeckoPasBrowserFmx = class(TControl)
  private
    FBrowser: TGpBrowser; // owned
    FOnLoad: TNotifyEvent;
    FOnDOMReady: TNotifyEvent;
    FOnLocationChange: TNotifyEvent;
    FOnTitleChange: TNotifyEvent;
    FOnError: TGeckoPasFmxErrorEvent;
    FOnProgress: TGeckoPasFmxProgressEvent;
    FOnConsole: TGeckoPasFmxConsoleEvent;
    FOnAlert: TGeckoPasFmxAlertEvent;
    FOnConfirm: TGeckoPasFmxConfirmEvent;
    FOnPrompt: TGeckoPasFmxPromptEvent;
    FOnPrint: TNotifyEvent;
    FOnBlankWindowRequest: TGeckoPasFmxWindowRequestEvent;
    procedure InitBrowser(const ALoader: TGpLoader);
    function GetLocation: string;
    procedure SetLocation(const AValue: string);
    function GetTitle: string;
    function GetWindow: TGpWindow;
  protected
    procedure Paint; override;
    procedure Resize; override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Single); override;
    procedure MouseMove(Shift: TShiftState; X, Y: Single); override;
    procedure MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Single); override;
    procedure MouseWheel(Shift: TShiftState; WheelDelta: Integer; var Handled: Boolean); override;
    procedure KeyDown(var Key: Word; var KeyChar: WideChar; Shift: TShiftState); override;
    procedure KeyUp(var Key: Word; var KeyChar: WideChar; Shift: TShiftState); override;
  public
    constructor Create(AOwner: TComponent); overload; override;
    { ALoader <> nil: the core borrows it — the caller owns it, keeps it
      alive past this control, and its own policy applies (no drive roots
      are added); nil: the core owns a fresh loader. }
    constructor Create(AOwner: TComponent; const ALoader: TGpLoader); overload;
    destructor Destroy; override;
    function Navigate(const AUrl: string): Boolean;
    function LoadHTML(const AHtml: string; const ABaseUrl: string = ''): Boolean;
    procedure SetHTML(const AHtml: string; const ABaseUrl: string = '');
    function Back: Boolean;
    function Forward: Boolean;
    function Reload: Boolean;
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
    property EnableJavaScript: Boolean read GetEnableJavaScript write SetEnableJavaScript;
  published
    property OnLoad: TNotifyEvent read FOnLoad write FOnLoad;
    property OnDOMReady: TNotifyEvent read FOnDOMReady write FOnDOMReady;
    property OnLocationChange: TNotifyEvent read FOnLocationChange write FOnLocationChange;
    property OnTitleChange: TNotifyEvent read FOnTitleChange write FOnTitleChange;
    property OnError: TGeckoPasFmxErrorEvent read FOnError write FOnError;
    property OnProgress: TGeckoPasFmxProgressEvent read FOnProgress write FOnProgress;
    property OnConsole: TGeckoPasFmxConsoleEvent read FOnConsole write FOnConsole;
    property OnAlert: TGeckoPasFmxAlertEvent read FOnAlert write FOnAlert;
    property OnConfirm: TGeckoPasFmxConfirmEvent read FOnConfirm write FOnConfirm;
    property OnPrompt: TGeckoPasFmxPromptEvent read FOnPrompt write FOnPrompt;
    property OnPrint: TNotifyEvent read FOnPrint write FOnPrint;
    property OnBlankWindowRequest: TGeckoPasFmxWindowRequestEvent read FOnBlankWindowRequest write FOnBlankWindowRequest;
    property Align;
    property Position;
    property Size;
    property Visible;
    property Enabled;
    property Opacity;
    property HitTest;
    property CanFocus;
  end;

procedure Register;

implementation

uses
  FMX.Platform;

// VK_* values (Winapi.Windows) kept literal: the FMX unit must not
// depend on the VCL/Winapi key names beyond the platform headers FMX
// already pulls in; these are the stable Win32 virtual-key codes.
const
  VK_BACK_F = 8;
  VK_TAB_F = 9;
  VK_RETURN_F = 13;
  VK_ESCAPE_F = 27;
  VK_DELETE_F = 46;
  VK_LEFT_F = 37;
  VK_RIGHT_F = 39;
  VK_UP_F = 38;
  VK_DOWN_F = 40;
  VK_HOME_F = 36;
  VK_END_F = 35;
  VK_SPACE_F = 32;

function MapFmxKey(AKey: Word; AKeyChar: WideChar; AShift: TShiftState): TGpKeyInput;
begin
  Result := Default(TGpKeyInput);
  Result.Key := '';
  Result.Code := '';
  Result.CtrlKey := ssCtrl in AShift;
  Result.AltKey := ssAlt in AShift;
  Result.ShiftKey := ssShift in AShift;
  Result.MetaKey := False;
  Result.&Repeat := False;
  if Ord(AKeyChar) >= 32 then
  begin
    Result.Key := AKeyChar;
    Exit;
  end;
  case AKey of
    VK_BACK_F: Result.Key := 'Backspace';
    VK_TAB_F: Result.Key := 'Tab';
    VK_RETURN_F: Result.Key := 'Enter';
    VK_ESCAPE_F: Result.Key := 'Escape';
    VK_DELETE_F: Result.Key := 'Delete';
    VK_LEFT_F: Result.Key := 'ArrowLeft';
    VK_RIGHT_F: Result.Key := 'ArrowRight';
    VK_UP_F: Result.Key := 'ArrowUp';
    VK_DOWN_F: Result.Key := 'ArrowDown';
    VK_HOME_F: Result.Key := 'Home';
    VK_END_F: Result.Key := 'End';
    VK_SPACE_F: Result.Key := ' ';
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

constructor TGeckoPasBrowserFmx.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  CanFocus := True;
  AutoCapture := True;
  InitBrowser(nil);
end;

constructor TGeckoPasBrowserFmx.Create(AOwner: TComponent; const ALoader: TGpLoader);
begin
  inherited Create(AOwner);
  CanFocus := True;
  AutoCapture := True;
  InitBrowser(ALoader);
end;

procedure TGeckoPasBrowserFmx.InitBrowser(const ALoader: TGpLoader);
begin
  FBrowser := TGpBrowser.Create(ALoader, Width, Height);
  FBrowser.OnRepaint := procedure begin Repaint; end;
  FBrowser.OnLoad := procedure
    begin
      Repaint;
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
      Repaint;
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

destructor TGeckoPasBrowserFmx.Destroy;
begin
  FBrowser.Free;
  inherited Destroy;
end;

function TGeckoPasBrowserFmx.GetLocation: string;
begin
  Result := FBrowser.Location;
end;

procedure TGeckoPasBrowserFmx.SetLocation(const AValue: string);
begin
  Navigate(AValue);
end;

function TGeckoPasBrowserFmx.GetTitle: string;
begin
  Result := FBrowser.Title;
end;

function TGeckoPasBrowserFmx.GetBrowsingContext: TGpBrowsingContext;
begin
  Result := FBrowser.BrowsingContext;
end;

function TGeckoPasBrowserFmx.GetViewport: TGpViewport;
begin
  Result := FBrowser.Viewport;
end;

function TGeckoPasBrowserFmx.GetDocument: TGpDocument;
begin
  Result := FBrowser.Document;
end;

function TGeckoPasBrowserFmx.GetWindow: TGpWindow;
begin
  Result := FBrowser.Window;
end;

function TGeckoPasBrowserFmx.GetCanGoBack: Boolean;
begin
  Result := FBrowser.CanGoBack;
end;

function TGeckoPasBrowserFmx.GetCanGoForward: Boolean;
begin
  Result := FBrowser.CanGoForward;
end;

function TGeckoPasBrowserFmx.GetEnableJavaScript: Boolean;
begin
  Result := FBrowser.EnableJavaScript;
end;

procedure TGeckoPasBrowserFmx.SetEnableJavaScript(AValue: Boolean);
begin
  FBrowser.EnableJavaScript := AValue;
end;

function TGeckoPasBrowserFmx.Navigate(const AUrl: string): Boolean;
begin
  Result := FBrowser.Navigate(AUrl);
  Repaint;
end;

function TGeckoPasBrowserFmx.LoadHTML(const AHtml: string; const ABaseUrl: string = ''): Boolean;
begin
  Result := FBrowser.LoadHTML(AHtml, ABaseUrl);
  Repaint;
end;

procedure TGeckoPasBrowserFmx.SetHTML(const AHtml: string; const ABaseUrl: string = '');
begin
  LoadHTML(AHtml, ABaseUrl);
end;

function TGeckoPasBrowserFmx.Back: Boolean;
begin
  Result := FBrowser.Back;
  Repaint;
end;

function TGeckoPasBrowserFmx.Forward: Boolean;
begin
  Result := FBrowser.Forward;
  Repaint;
end;

function TGeckoPasBrowserFmx.Reload: Boolean;
begin
  Result := FBrowser.Reload;
  Repaint;
end;

function TGeckoPasBrowserFmx.EvalJS(const ASource: string): string;
begin
  Result := FBrowser.EvalJS(ASource);
  Repaint;
end;

function TGeckoPasBrowserFmx.GetHTML: string;
begin
  Result := FBrowser.GetHTML;
end;

procedure TGeckoPasBrowserFmx.InsertCSS(const ACssText: string);
begin
  FBrowser.InsertCSS(ACssText);
  Repaint;
end;

function TGeckoPasBrowserFmx.SaveScreenshot(const AFileName: string): Boolean;
begin
  Result := FBrowser.SaveScreenshot(AFileName);
end;

function TGeckoPasBrowserFmx.ScreenshotPng: RawByteString;
begin
  Result := FBrowser.ScreenshotPng;
end;

function TGeckoPasBrowserFmx.GetLoader: TGpLoader;
begin
  Result := FBrowser.Loader;
end;

function TGeckoPasBrowserFmx.GetBusy: Boolean;
begin
  Result := FBrowser.Busy;
end;

function TGeckoPasBrowserFmx.GetAllowLocalFileAccess: Boolean;
begin
  Result := FBrowser.AllowLocalFileAccess;
end;

procedure TGeckoPasBrowserFmx.SetAllowLocalFileAccess(AValue: Boolean);
begin
  FBrowser.AllowLocalFileAccess := AValue;
end;

procedure TGeckoPasBrowserFmx.Paint;
var
  List: TGpDisplayList;
  W, H: Integer;
begin
  if FBrowser = nil then
    Exit;
  W := Trunc(Width);
  H := Trunc(Height);
  if (W <= 0) or (H <= 0) then
    Exit;
  if (FBrowser.Viewport.WidthCss <> Width) or (FBrowser.Viewport.HeightCss <> Height) then
    FBrowser.Resize(Width, Height);
  if FBrowser.Viewport.RootBox = nil then
    Exit;
  // Paint inside the framework's scene WITHOUT the sink's full-canvas
  // Clear (that would erase siblings painted earlier this frame):
  // fill only our own rect, then render with ADoClear=False. The
  // sink's nested BeginScene/EndScene is balanced (FMX counts scenes).
  // TGpDisplayList is a managed record (auto-finalized).
  Canvas.Fill.Color := claWhite;
  Canvas.FillRect(LocalRect, 1);
  List := FBrowser.BuildDisplayList;
  TGpRendererFmx.RenderToCanvas(List, Canvas, W, H, TGpRgba.Create(255, 255, 255), False);
end;

procedure TGeckoPasBrowserFmx.Resize;
begin
  inherited Resize;
  if (FBrowser <> nil) and (Width > 0) and (Height > 0) then
    FBrowser.Resize(Width, Height);
end;

procedure TGeckoPasBrowserFmx.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Single);
begin
  SetFocus;
  FBrowser.DispatchPointer('mousedown', X, Y, Ord(Button));
  inherited MouseDown(Button, Shift, X, Y);
end;

procedure TGeckoPasBrowserFmx.MouseMove(Shift: TShiftState; X, Y: Single);
begin
  FBrowser.DispatchPointer('mousemove', X, Y, -1);
  inherited MouseMove(Shift, X, Y);
end;

procedure TGeckoPasBrowserFmx.MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Single);
begin
  FBrowser.DispatchPointer('mouseup', X, Y, Ord(Button));
  inherited MouseUp(Button, Shift, X, Y);
end;

procedure TGeckoPasBrowserFmx.MouseWheel(Shift: TShiftState; WheelDelta: Integer; var Handled: Boolean);
var
  MouseService: IFMXMouseService;
begin
  inherited MouseWheel(Shift, WheelDelta, Handled);
  if not Handled and (FBrowser <> nil) and
    TPlatformServices.Current.SupportsPlatformService(IFMXMouseService, MouseService) then
  begin
    var Local := ScreenToLocal(MouseService.GetMousePos);
    Handled := FBrowser.DispatchWheel(Local.X, Local.Y, WheelDelta, ssShift in Shift,
      ssCtrl in Shift, ssAlt in Shift);
  end;
end;

procedure TGeckoPasBrowserFmx.KeyDown(var Key: Word; var KeyChar: WideChar; Shift: TShiftState);
begin
  FBrowser.DispatchKey(MapFmxKey(Key, KeyChar, Shift), True);
  inherited KeyDown(Key, KeyChar, Shift);
end;

procedure TGeckoPasBrowserFmx.KeyUp(var Key: Word; var KeyChar: WideChar; Shift: TShiftState);
begin
  FBrowser.DispatchKey(MapFmxKey(Key, KeyChar, Shift), False);
  inherited KeyUp(Key, KeyChar, Shift);
end;

procedure Register;
begin
  RegisterComponents('GeckoPas', [TGeckoPasBrowserFmx]);
end;

end.
