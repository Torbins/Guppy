{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

// Gp.Browser - framework-free browser controller (plan step 53).
// TGpBrowser owns a TGpBrowsingContext (49), a TGpViewport (52) and a
// TGpJsDocumentScripts host (50) and exposes the embedder API the VCL/FMX
// TGeckoPasBrowser controls wrap: Navigate/LoadHTML, history traversal,
// EvalJS, GetHTML/SetHTML, InsertCSS, SaveScreenshot, resize/zoom/DPI,
// trusted key/pointer dispatch, and OnLoad/OnDOMReady/OnLocationChange/
// OnProgress/OnConsole/OnError/OnTitleChange notifications. Widgets own
// only platform plumbing (paint blit, OS messages); all engine behavior
// lives here and is headless-testable. Not an nsIWebBrowser surface.
//
// Staged: loads are synchronous (Busy is observable only from inside
// progress callbacks), screenshots render at CSS pixels (DPI scaling
// of the bitmap is the shell's job), POST bodies are carried on the
// navigation request but not transmitted (loader is GET-only).

unit Gp.Browser;

{$ALIGN 8}
{$MINENUMSIZE 4}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

interface

uses
  System.SysUtils, System.Classes,
  Gp.Base, Gp.Dom, Gp.Loader, Gp.BrowsingContext, Gp.Viewport,
  Gp.Js.DomBindings, Gp.Render, Gp.RendererSoft, Gp.Window, Gp.Layout, Gp.Types;

const
  GpBrowserUnitVersion = 1;

type
  TGpBrowserNotifyEvent = reference to procedure;
  TGpBrowserTextEvent = reference to procedure(const AValue: string);
  TGpBrowserProgressEvent = reference to procedure(APhase: TGpLoadPhase;
    ABytesDone, ABytesTotal: Int64);
  TGpBrowserConsoleEvent = reference to procedure(const ALevel, AMessage: string);
  TGpBrowser = class
  strict private
    FLoader: TGpLoader;
    FOwnLoader: Boolean;
    FContext: TGpBrowsingContext; // owned
    FViewport: TGpViewport; // owned
    FWindow: TGpWindow; // borrowed from the displayed document
    FPressedTarget: TGpElement; // identity only; never dereferenced
    FHost: TGpJsDocumentScripts; // owned; freed before context/viewport
    FEnableJavaScript: Boolean;
    FAllowLocalFileAccess: Boolean;
    FBusy: Boolean;
    FLastTitle, FLastUrl: string;
    FOnLoad, FOnDOMReady, FOnRepaint: TGpBrowserNotifyEvent;
    FOnLocationChange, FOnTitleChange, FOnError: TGpBrowserTextEvent;
    FOnProgress: TGpBrowserProgressEvent;
    FOnConsole: TGpBrowserConsoleEvent;
    FOnAlert: TGpBrowserTextEvent;
    FOnConfirm: TGpWindowConfirmHandler;
    FOnPrompt: TGpWindowPromptHandler;
    FOnPrint: TGpBrowserNotifyEvent;
    FOnWindowOpen: TGpNewWindowRequest;
    function GetLocation: string;
    function GetTitle: string;
    procedure SetEnableJavaScript(AValue: Boolean);
    procedure SetAllowLocalFileAccess(AValue: Boolean);
    procedure ApplyFileAccessPolicy;
    procedure HandleProgress(AContext: TGpBrowsingContext;
      ADocument: TGpDocument; APhase: TGpLoadPhase;
      ABytesDone, ABytesTotal: Int64);
    procedure CheckTitleAndLocation;
    procedure FireError(const AMessage: string);
    procedure FollowDocument(ADocument: TGpDocument);
    procedure FrameChanged;
    function ViewportForFrame(ABox: TGpBox): TGpViewport;
    function FramePaintSource(const ABox: TGpBox; out AScroll: TGpPointF): TGpBox;
    function PointerViewport(var AX, AY: Double): TGpViewport;
  public
    { ALoader nil = owned fresh TGpLoader; otherwise borrowed (the
      context shares it; the caller keeps its lifetime past this browser). }
    constructor Create(const ALoader: TGpLoader = nil;
      AWidthCss: Double = 1024; AHeightCss: Double = 768);
    destructor Destroy; override;
    { Full navigation; False + OnError on failure. }
    function Navigate(const AUrl: string): Boolean;
    { Loads an HTML string at ABaseUrl ('' = about:blank). }
    function LoadHTML(const AHtml: string; const ABaseUrl: string = ''): Boolean;
    procedure SetHTML(const AHtml: string; const ABaseUrl: string = '');
    function Back: Boolean;
    function Forward: Boolean;
    function Reload: Boolean;
    { Evaluates JavaScript in the current document's realm; '' + OnError
      on failure (or when JavaScript is disabled). }
    function EvalJS(const ASource: string): string;
    function GetHTML: string;
    { Appends a <style> element with ACssText and relayouts. }
    procedure InsertCSS(const ACssText: string);
    { Renders the current layout to a PNG file at CSS size. }
    function SaveScreenshot(const AFileName: string): Boolean;
    function ScreenshotPng: RawByteString;
    function BuildDisplayList: TGpDisplayList;
    procedure Resize(AWidthCss, AHeightCss: Double);
    { Trusted input (the platform shells translate OS events here). }
    function DispatchKey(const AInput: TGpKeyInput; AKeyDown: Boolean): Boolean;
    function DispatchPointer(const AType: string; AX, AY: Double; AButton: Integer = 0): Boolean;
    property Location: string read GetLocation;
    property Title: string read GetTitle;
    function GetDocument: TGpDocument;
    property Document: TGpDocument read GetDocument;
    property BrowsingContext: TGpBrowsingContext read FContext;
    property Viewport: TGpViewport read FViewport;
    property Loader: TGpLoader read FLoader;
    { Borrowed from the current document. Reacquire after navigation. }
    property Window: TGpWindow read FWindow;
    function GetCanGoBack: Boolean;
    property CanGoBack: Boolean read GetCanGoBack;
    function GetCanGoForward: Boolean;
    property CanGoForward: Boolean read GetCanGoForward;
    property Busy: Boolean read FBusy;
    property EnableJavaScript: Boolean read FEnableJavaScript write SetEnableJavaScript;
    { Local file: access (53 fix). Default True: a browser-owned loader
      gets every existing drive root so file: URLs typed by the user
      load (like a desktop browser); embedder-supplied loaders keep
      their own deny-by-default policy until this is set. False clears
      all file roots on the loader. }
    property AllowLocalFileAccess: Boolean read FAllowLocalFileAccess write SetAllowLocalFileAccess;
    property OnLoad: TGpBrowserNotifyEvent read FOnLoad write FOnLoad;
    property OnDOMReady: TGpBrowserNotifyEvent read FOnDOMReady write FOnDOMReady;
    property OnRepaint: TGpBrowserNotifyEvent read FOnRepaint write FOnRepaint;
    property OnLocationChange: TGpBrowserTextEvent read FOnLocationChange write FOnLocationChange;
    property OnTitleChange: TGpBrowserTextEvent read FOnTitleChange write FOnTitleChange;
    property OnError: TGpBrowserTextEvent read FOnError write FOnError;
    property OnProgress: TGpBrowserProgressEvent read FOnProgress write FOnProgress;
    property OnConsole: TGpBrowserConsoleEvent read FOnConsole write FOnConsole;
    { Host callbacks for the active window. A handled open is owned by the host. }
    property OnAlert: TGpBrowserTextEvent read FOnAlert write FOnAlert;
    property OnConfirm: TGpWindowConfirmHandler read FOnConfirm write FOnConfirm;
    property OnPrompt: TGpWindowPromptHandler read FOnPrompt write FOnPrompt;
    property OnPrint: TGpBrowserNotifyEvent read FOnPrint write FOnPrint;
    property OnWindowOpen: TGpNewWindowRequest read FOnWindowOpen write FOnWindowOpen;
  end;

implementation

uses
  Gp.Url, Gp.Js.Evaluator, Gp.Dom.HtmlElements;

constructor TGpBrowser.Create(const ALoader: TGpLoader = nil;
  AWidthCss: Double = 1024; AHeightCss: Double = 768);
var
  Ctx: TGpBrowser;
begin
  inherited Create;
  Ctx := Self;
  FEnableJavaScript := True;
  FAllowLocalFileAccess := True;
  FLastTitle := '';
  FLastUrl := 'about:blank';
  if ALoader <> nil then
  begin
    FLoader := ALoader;
    FOwnLoader := False;
  end
  else
  begin
    FLoader := TGpLoader.Create;
    FOwnLoader := True;
    ApplyFileAccessPolicy; // drive roots for file: URLs (53 fix)
  end;
  FContext := TGpBrowsingContext.Create(FLoader);
  FContext.ProgressCallback := procedure(AContext: TGpBrowsingContext;
    ADocument: TGpDocument; APhase: TGpLoadPhase;
    ABytesDone, ABytesTotal: Int64)
    begin
      Ctx.HandleProgress(AContext, ADocument, APhase, ABytesDone, ABytesTotal);
    end;
  FHost := TGpJsDocumentScripts.Create;
  FHost.ConsoleProc := procedure(const ALevel, AMessage: string)
    begin
      if Assigned(Ctx.FOnConsole) then
        Ctx.FOnConsole(ALevel, AMessage);
    end;
  FHost.InstallOn(FContext);
  FViewport := TGpViewport.Create(AWidthCss, AHeightCss);
  FContext.OnDocumentChange := FollowDocument;
  FContext.OnFrameChange := FrameChanged;
  FContext.OnDocumentRelease := FHost.ReleaseDocument;
  FContext.OnNewWindowRequest := function(const AUrl, ATarget, AFeatures: string): Boolean
    begin
      Result := Assigned(Ctx.FOnWindowOpen) and Ctx.FOnWindowOpen(AUrl, ATarget, AFeatures);
    end;
  FollowDocument(FContext.Document);
end;

destructor TGpBrowser.Destroy;
begin
  if FContext <> nil then
  begin
    FContext.OnDocumentChange := nil;
    FContext.OnFrameChange := nil;
    FContext.OnDocumentRelease := nil;
  end;
  FollowDocument(nil);
  FHost.Free;
  FViewport.Free;
  FContext.Free;
  if FOwnLoader then
    FLoader.Free;
  inherited Destroy;
end;

procedure TGpBrowser.ApplyFileAccessPolicy;
var
  C: Char;
  Root: string;
begin
  if FAllowLocalFileAccess then
  begin
    for C := 'A' to 'Z' do
    begin
      Root := C + ':\';
      if DirectoryExists(Root) then
        FLoader.AddFileRoot(Root);
    end;
  end
  else
    FLoader.ClearFileRoots;
end;

procedure TGpBrowser.SetAllowLocalFileAccess(AValue: Boolean);
begin
  if FAllowLocalFileAccess = AValue then
    Exit;
  FAllowLocalFileAccess := AValue;
  ApplyFileAccessPolicy;
end;

procedure TGpBrowser.SetEnableJavaScript(AValue: Boolean);
begin
  if FEnableJavaScript = AValue then
    Exit;
  FEnableJavaScript := AValue;
  if FEnableJavaScript then
    FHost.InstallOn(FContext)
  else
    FContext.SetScriptExecutor(nil);
end;

procedure TGpBrowser.HandleProgress(AContext: TGpBrowsingContext;
  ADocument: TGpDocument; APhase: TGpLoadPhase;
  ABytesDone, ABytesTotal: Int64);
begin
  if Assigned(FOnProgress) then
    FOnProgress(APhase, ABytesDone, ABytesTotal);
  case APhase of
    gpLoadPhaseParsed:
      CheckTitleAndLocation;
    gpLoadPhaseInteractive:
      begin
        CheckTitleAndLocation;
        if Assigned(FOnDOMReady) then
          FOnDOMReady;
      end;
    gpLoadPhaseComplete:
      begin
        FViewport.Relayout;
        CheckTitleAndLocation;
        if Assigned(FOnLoad) then
          FOnLoad;
      end;
  end;
end;

procedure TGpBrowser.CheckTitleAndLocation;
var
  T, U: string;
begin
  U := FContext.Url;
  if U <> FLastUrl then
  begin
    FLastUrl := U;
    if Assigned(FOnLocationChange) then
      FOnLocationChange(U);
  end;
  T := FContext.Title;
  if T <> FLastTitle then
  begin
    FLastTitle := T;
    if Assigned(FOnTitleChange) then
      FOnTitleChange(T);
  end;
end;

procedure TGpBrowser.FireError(const AMessage: string);
begin
  if Assigned(FOnError) then
    FOnError(AMessage);
end;

procedure TGpBrowser.FollowDocument(ADocument: TGpDocument);
var
  Browser: TGpBrowser;
begin
  FPressedTarget := nil;
  if FWindow <> nil then
  begin
    FWindow.Viewport := nil;
    FWindow.AlertHandler := nil;
    FWindow.ConfirmHandler := nil;
    FWindow.PromptHandler := nil;
    FWindow.PrintHandler := nil;
    FWindow := nil;
  end;
  if FViewport <> nil then
    FViewport.AttachToDocument(ADocument);
  if ADocument = nil then
    Exit;
  FWindow := FContext.Window;
  FWindow.Viewport := FViewport;
  Browser := Self;
  FWindow.AlertHandler := procedure(const AMessage: string)
    begin
      if Assigned(Browser.FOnAlert) then
        Browser.FOnAlert(AMessage);
    end;
  FWindow.ConfirmHandler := function(const AMessage: string): Boolean
    begin
      Result := Assigned(Browser.FOnConfirm) and Browser.FOnConfirm(AMessage);
    end;
  FWindow.PromptHandler := function(const AMessage, ADefault: string; out AValue: string): Boolean
    begin
      Result := Assigned(Browser.FOnPrompt) and Browser.FOnPrompt(AMessage, ADefault, AValue);
    end;
  FWindow.PrintHandler := procedure
    begin
      if Assigned(Browser.FOnPrint) then
        Browser.FOnPrint();
    end;
end;

procedure TGpBrowser.FrameChanged;
begin
  FPressedTarget := nil;
  if Assigned(FOnRepaint) then
    FOnRepaint;
end;

function TGpBrowser.GetLocation: string;
begin
  Result := FContext.Url;
end;

function TGpBrowser.GetTitle: string;
begin
  Result := FContext.Title;
end;

function TGpBrowser.GetDocument: TGpDocument;
begin
  Result := FContext.Document;
end;

function TGpBrowser.GetCanGoBack: Boolean;
begin
  Result := FContext.CanGoBack;
end;

function TGpBrowser.GetCanGoForward: Boolean;
begin
  Result := FContext.CanGoForward;
end;

function TGpBrowser.Navigate(const AUrl: string): Boolean;
var
  Res: TGpNavResult;
begin
  FBusy := True;
  try
    Res := FContext.Navigate(AUrl);
  finally
    FBusy := False;
  end;
  Result := Res.IsOk;
  if not Result then
    FireError(Res.Error.Message);
  CheckTitleAndLocation;
end;

function TGpBrowser.LoadHTML(const AHtml: string; const ABaseUrl: string = ''): Boolean;
var
  Res: TGpNavResult;
begin
  FBusy := True;
  try
    Res := FContext.LoadHtmlDocument(AHtml, ABaseUrl);
  finally
    FBusy := False;
  end;
  Result := Res.IsOk;
  if not Result then
    FireError(Res.Error.Message);
  CheckTitleAndLocation;
end;

procedure TGpBrowser.SetHTML(const AHtml: string; const ABaseUrl: string = '');
begin
  LoadHTML(AHtml, ABaseUrl);
end;

function TGpBrowser.Back: Boolean;
begin
  Result := FContext.Back;
  if Result then
    CheckTitleAndLocation;
end;

function TGpBrowser.Forward: Boolean;
begin
  Result := FContext.Forward;
  if Result then
    CheckTitleAndLocation;
end;

function TGpBrowser.Reload: Boolean;
var
  Res: TGpNavResult;
begin
  FBusy := True;
  try
    Res := FContext.Reload;
  finally
    FBusy := False;
  end;
  Result := Res.IsOk;
  if not Result then
    FireError(Res.Error.Message);
  CheckTitleAndLocation;
end;

function TGpBrowser.EvalJS(const ASource: string): string;
var
  R: TGpJsEvalResult;
begin
  Result := '';
  if not FEnableJavaScript then
  begin
    FireError('JavaScript is disabled');
    Exit;
  end;
  R := FHost.RunScript(FContext.Document, ASource);
  if R.IsOk then
  begin
    Result := R.Value.ToJsString;
    CheckTitleAndLocation;
  end
  else
    FireError(R.Error.Message);
end;

function TGpBrowser.GetHTML: string;
var
  Doc: TGpDocument;
  Root: TGpElement;
begin
  Result := '';
  Doc := FContext.Document;
  if Doc = nil then
    Exit;
  Root := Doc.DocumentElement;
  if Root <> nil then
    Result := Root.OuterHTML;
end;

procedure TGpBrowser.InsertCSS(const ACssText: string);
var
  Doc: TGpDocument;
  StyleEl: TGpElement;
begin
  Doc := FContext.Document;
  if Doc = nil then
    Exit;
  StyleEl := Doc.CreateElement('style');
  StyleEl.TextContent := ACssText;
  if Doc.Head <> nil then
    Doc.Head.AppendChild(StyleEl)
  else if Doc.DocumentElement <> nil then
    Doc.DocumentElement.AppendChild(StyleEl)
  else
    Exit;
  FViewport.Relayout; // same document: refresh styles/layout
end;

function TGpBrowser.ViewportForFrame(ABox: TGpBox): TGpViewport;
begin
  Result := nil;
  if (ABox = nil) or (ABox.FrameRect.Width <= 0) or (ABox.FrameRect.Height <= 0) then
    Exit;
  var Context := GpFrameContextObject(ABox.Element);
  if Context is TGpBrowsingContext then
    Result := TGpBrowsingContext(Context).FrameViewport(ABox.FrameRect.Width, ABox.FrameRect.Height);
end;

function TGpBrowser.FramePaintSource(const ABox: TGpBox; out AScroll: TGpPointF): TGpBox;
begin
  Result := nil;
  var View := ViewportForFrame(ABox);
  if View = nil then
    Exit;
  var Scroll := View.Scroll;
  AScroll := TGpPointF.Create(Scroll.Left, Scroll.Top);
  Result := View.RootBox;
end;

function TGpBrowser.BuildDisplayList: TGpDisplayList;
begin
  Result := TGpRender.BuildDisplayList(FViewport.RootBox, FramePaintSource);
end;

function TGpBrowser.ScreenshotPng: RawByteString;
var
  List: TGpDisplayList;
  Canvas: TGpCanvas;
  W, H: Integer;
begin
  Result := '';
  if FViewport.RootBox = nil then
    FViewport.Relayout;
  if FViewport.RootBox = nil then
    Exit;
  W := Trunc(FViewport.WidthCss);
  H := Trunc(FViewport.HeightCss);
  if (W <= 0) or (H <= 0) then
    Exit;
  // TGpDisplayList/TGpCanvas are managed records (auto-finalized).
  List := BuildDisplayList;
  Canvas := TGpRendererSoft.Render(List, W, H, TGpRgba.Create(255, 255, 255));
  Result := Canvas.ToPNG;
end;

function TGpBrowser.SaveScreenshot(const AFileName: string): Boolean;
var
  Png: RawByteString;
  FS: TFileStream;
begin
  Result := False;
  Png := ScreenshotPng;
  if Png = '' then
    Exit;
  try
    FS := TFileStream.Create(AFileName, fmCreate);
    try
      FS.Write(Png[1], Length(Png));
    finally
      FS.Free;
    end;
    Result := True;
  except
    Result := False;
  end;
end;

procedure TGpBrowser.Resize(AWidthCss, AHeightCss: Double);
begin
  FViewport.Resize(AWidthCss, AHeightCss);
end;

function TGpBrowser.DispatchKey(const AInput: TGpKeyInput; AKeyDown: Boolean): Boolean;
begin
  Result := GpDispatchKeyEvent(FContext.Document, AInput, AKeyDown);
  if Result then
    CheckTitleAndLocation;
end;

function TGpBrowser.PointerViewport(var AX, AY: Double): TGpViewport;
var
  Box: TGpBox;
  Scroll: TGpScroll;
  Child: TGpViewport;
begin
  Result := FViewport;
  while True do
  begin
    Box := Result.HitTest(AX, AY);
    if Box = nil then
      Exit;
    Scroll := Result.Scroll;
    if not Box.FrameRect.Contains(AX + Scroll.Left, AY + Scroll.Top) then
      Exit;
    Child := ViewportForFrame(Box);
    if Child = nil then
      Exit;
    AX := AX + Scroll.Left - Box.FrameRect.Left;
    AY := AY + Scroll.Top - Box.FrameRect.Top;
    Result := Child;
  end;
end;

function TGpBrowser.DispatchPointer(const AType: string; AX, AY: Double;
  AButton: Integer = 0): Boolean;
var
  X, Y: Double;
  Target: TGpElement;
begin
  X := AX;
  Y := AY;
  Target := PointerViewport(X, Y).ElementFromPoint(X, Y);
  if (AButton = 0) and (AType = 'mousedown') then
    FPressedTarget := Target;
  Result := GpDispatchMouseEvent(Target, AType, AButton, X, Y);
  if (AButton = 0) and (AType = 'mouseup') then
  begin
    var Pressed := FPressedTarget;
    FPressedTarget := nil;
    if (Pressed = nil) or (Target <> Pressed) then
      Exit;
    X := AX;
    Y := AY;
    Target := PointerViewport(X, Y).ElementFromPoint(X, Y);
    if Target = Pressed then
    begin
      if not GpDispatchMouseEvent(Target, 'click', AButton, X, Y) then
        Result := False;
      CheckTitleAndLocation;
    end;
  end;
end;

end.
