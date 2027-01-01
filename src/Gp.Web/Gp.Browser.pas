{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

// Gp.Browser - framework-free browser controller (plan step 53).
// TGpBrowser owns a TGpBrowsingContext (49), a TGpViewport (52) and a
// TGpJsDocumentScripts host (50) and exposes the embedder API the VCL/FMX
// TGuppyBrowser controls wrap: Navigate/LoadHTML, history traversal,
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
  TGpBrowserTextShaping = (gpTextHarfBuzz, gpTextGdi);
  TGpBrowser = class
  strict private
    type
      TScrollbarPress = record
        Active, Dragging: Boolean;
        Document: TGpDocument; // identity only; reacquire the viewport on every drag
        Axis: TGpScrollAxis;
        Origin: TGpPointF;
        GrabOffset: Double;
      end;
      TWheelTarget = record
        Viewport: TGpViewport;
        Element: TGpElement;
        ClientX, ClientY: Double;
        Scroll: TGpScroll;
      end;
    var
    FLoader: TGpLoader;
    FOwnLoader: Boolean;
    FContext: TGpBrowsingContext; // owned
    FViewport: TGpViewport; // owned
    FWindow: TGpWindow; // borrowed from the displayed document
    FPressedTarget: TGpElement; // identity only; never dereferenced
    FScrollbarPress: TScrollbarPress;
    FHost: TGpJsDocumentScripts; // owned; freed before context/viewport
    FEnableJavaScript: Boolean;
    FTextShaping: TGpBrowserTextShaping;
    FTextShapingFallbackReason: string;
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
    procedure RequestRepaint;
    function ViewportForFrame(ABox: TGpBox): TGpViewport;
    function FramePaintSource(const ABox: TGpBox; out APaint: TGpViewportPaintInfo): TGpBox;
    function FrameUnderPointer(AView: TGpViewport; var AX, AY: Double): TGpViewport;
    function PointerViewport(var AX, AY: Double): TGpViewport;
    function FindWheelTarget(AView: TGpViewport; AX, AY, ADx, ADy: Double; ARefreshLayout: Boolean;
      out ATarget: TWheelTarget): Boolean;
    function HandleScrollbar(const AType: string; AX, AY: Double; AButton: Integer): Boolean;
  public
    { ALoader nil = owned fresh TGpLoader; otherwise borrowed (the
      context shares it; the caller keeps its lifetime past this browser). }
    constructor Create(const ALoader: TGpLoader = nil;
      AWidthCss: Double = 1024; AHeightCss: Double = 768;
      ATextShaping: TGpBrowserTextShaping = gpTextHarfBuzz);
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
    function DispatchWheel(AX, AY: Double; AWheelDelta: Integer; AHorizontal: Boolean = False;
      ACtrlKey: Boolean = False; AAltKey: Boolean = False): Boolean;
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
    { Effective browser policy. HarfBuzz can still fall back to GDI for individual runs. }
    property TextShaping: TGpBrowserTextShaping read FTextShaping;
    property TextShapingFallbackReason: string read FTextShapingFallbackReason;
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
  Winapi.Windows, Gp.Url, Gp.Js.Evaluator, Gp.Dom.HtmlElements, Gp.Events, Gp.Text, Gp.Text.HarfBuzz;

function HarfBuzzApplicationDll: string;
const
  PathCapacity = 32768;
begin
  var ExePath: string;
  SetLength(ExePath, PathCapacity);
  var Count := GetModuleFileNameW(0, PChar(ExePath), PathCapacity);
  if (Count = 0) or (Count >= PathCapacity) then
    Exit('');
  SetLength(ExePath, Count);
  Result := ExtractFilePath(ExePath) + 'harfbuzz.dll';
end;

constructor TGpBrowser.Create(const ALoader: TGpLoader = nil;
  AWidthCss: Double = 1024; AHeightCss: Double = 768;
  ATextShaping: TGpBrowserTextShaping = gpTextHarfBuzz);
var
  Ctx: TGpBrowser;
begin
  inherited Create;
  var TextEngine := TGpTextEngine.Shared;
  if not TextEngine.HasSink then
    TextEngine.Sink := TGpWinGdiFontSink.Create;
  var Fonts := TGpPositionedFontOverride.Some(nil);
  var OpenFont: TGpMemoryFontOpener := nil;
  FTextShaping := gpTextGdi;
  if ATextShaping = gpTextHarfBuzz then
  begin
    var DllPath := HarfBuzzApplicationDll;
    var Loaded := TGpHarfBuzz.Load(DllPath);
    if not Loaded.IsError then
    begin
      Fonts := TGpPositionedFontOverride.Some(TGpHarfBuzz.InstalledFontLookup(Loaded.Value));
      OpenFont := TGpHarfBuzz.MemoryFontOpener(Loaded.Value);
      FTextShaping := gpTextHarfBuzz;
    end
    else
    begin
      var Failure := Loaded.Error;
      case Failure.Code of
        gpHbDllNotFound:
          FTextShapingFallbackReason := 'HarfBuzz DLL not found: ' + DllPath;
        gpHbLoadFailed:
          FTextShapingFallbackReason := Format('HarfBuzz DLL could not be loaded: %s (Win32 error %d)',
            [DllPath, Failure.NativeCode]);
      else
        FTextShapingFallbackReason := 'HarfBuzz DLL rejected: ' + Failure.Message;
      end;
    end;
  end;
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
  FContext := TGpBrowsingContext.Create(FLoader, Fonts, OpenFont);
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
  FViewport := TGpViewport.Create(AWidthCss, AHeightCss, Fonts, OpenFont);
  FViewport.BeforeLayout := FContext.RefreshSvgResources;
  FViewport.FetchFont := FContext.StyleFontFetcher;
  FViewport.OnScroll := RequestRepaint;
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
        FViewport.EnsureLayout;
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
  FScrollbarPress.Active := False;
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
    FViewport.AttachToDocument(ADocument,
      (ADocument <> nil) and (ADocument.ReadyState = gpReadyLoading));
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
  { Same-document location tracking. Fragment navigation (anchor clicks,
    location.hash/href from script or a gesture) fires 'hashchange';
    traversal (history.go/back/forward, the Navigation API) fires
    'popstate' on the destination document's window (context.Go). None
    of these paths passes through TGpBrowser's own methods, so without
    these hooks OnLocationChange would stay stale for embedders.
    CheckTitleAndLocation is idempotent (fires only on a real change),
    and AddEventListener de-duplicates by code pointer: traversal back
    to a retained document re-enters FollowDocument with the same
    window, and the second registration is ignored — no accumulation,
    no removal bookkeeping. The listeners need no explicit teardown:
    every window belongs to a document of this browser's context, and
    the documents die with the context in ~TGpBrowser, before any
    further dispatch can reach a listener. }
  FWindow.AddEventListener('hashchange',
    procedure(const AEvent: TGpEvent)
    begin
      Browser.CheckTitleAndLocation;
    end);
  FWindow.AddEventListener('popstate',
    procedure(const AEvent: TGpEvent)
    begin
      Browser.CheckTitleAndLocation;
    end);
end;

procedure TGpBrowser.FrameChanged;
begin
  FPressedTarget := nil;
  FScrollbarPress.Active := False;
  RequestRepaint;
end;

procedure TGpBrowser.RequestRepaint;
begin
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
  begin
    Result := TGpBrowsingContext(Context).FrameViewport(ABox.FrameRect.Width, ABox.FrameRect.Height);
    Result.OnScroll := RequestRepaint;
  end;
end;

function PaintInfoFor(AView: TGpViewport): TGpViewportPaintInfo;
begin
  Result := Default(TGpViewportPaintInfo);
  Result.Bounds := TGpRectF.Create(0, 0, AView.WidthCss, AView.HeightCss);
  Result.OverflowBody := AView.OverflowBody;
  for var Axis := Low(TGpScrollAxis) to High(TGpScrollAxis) do
    if not AView.Scrollbar(Axis, Result.Scrollbars[Axis]) then
      Result.Scrollbars[Axis] := Default(TGpScrollbarGeometry);
  var Scroll := AView.Scroll;
  Result.Scroll := TGpPointF.Create(Scroll.Left, Scroll.Top);
  Result.Root := AView.RootBox;
end;

function TGpBrowser.FramePaintSource(const ABox: TGpBox; out APaint: TGpViewportPaintInfo): TGpBox;
begin
  Result := nil;
  var View := ViewportForFrame(ABox);
  if View = nil then
    Exit;
  APaint := PaintInfoFor(View);
  Result := APaint.Root;
end;

function TGpBrowser.BuildDisplayList: TGpDisplayList;
begin
  var Paint := PaintInfoFor(FViewport);
  Result := TGpRender.BuildViewportDisplayList(Paint.Root, Paint, FramePaintSource);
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

function ScrollbarAt(AView: TGpViewport; AX, AY: Double; out AAxis: TGpScrollAxis;
  out ABar: TGpScrollbarGeometry): Boolean;
begin
  for var Axis := Low(TGpScrollAxis) to High(TGpScrollAxis) do
    if AView.Scrollbar(Axis, ABar) and ABar.Track.Contains(AX, AY) then
    begin
      AAxis := Axis;
      Exit(True);
    end;
  Result := False;
end;

function TGpBrowser.FrameUnderPointer(AView: TGpViewport; var AX, AY: Double): TGpViewport;
var
  Box: TGpBox;
  Bounds: TGpRectF;
  Axis: TGpScrollAxis;
  Bar: TGpScrollbarGeometry;
begin
  Result := nil;
  if ScrollbarAt(AView, AX, AY, Axis, Bar) then
    Exit;
  Box := AView.HitTest(AX, AY);
  if (Box = nil) or (Box.FrameRect.Width <= 0) or (Box.FrameRect.Height <= 0) then
    Exit;
  Bounds := AView.BoxRectInViewport(Box, Box.FrameRect);
  if not Bounds.Contains(AX, AY) then
    Exit;
  Result := ViewportForFrame(Box);
  if Result <> nil then
  begin
    AX := AX - Bounds.Left;
    AY := AY - Bounds.Top;
  end;
end;

function TGpBrowser.PointerViewport(var AX, AY: Double): TGpViewport;
begin
  Result := FViewport;
  while True do
  begin
    var Child := FrameUnderPointer(Result, AX, AY);
    if Child = nil then
      Exit;
    Result := Child;
  end;
end;

function TGpBrowser.FindWheelTarget(AView: TGpViewport; AX, AY, ADx, ADy: Double;
  ARefreshLayout: Boolean; out ATarget: TWheelTarget): Boolean;
var
  Axis: TGpScrollAxis;
  Bar: TGpScrollbarGeometry;
begin
  if ARefreshLayout then
    AView.Relayout;
  var OverScrollbar := ScrollbarAt(AView, AX, AY, Axis, Bar);
  if not OverScrollbar then
  begin
    var ChildX: Double := AX;
    var ChildY: Double := AY;
    var Child := FrameUnderPointer(AView, ChildX, ChildY);
    if (Child <> nil) and FindWheelTarget(Child, ChildX, ChildY, ADx, ADy, ARefreshLayout, ATarget) then
      Exit(True);
  end;
  ATarget.Viewport := AView;
  ATarget.ClientX := AX;
  ATarget.ClientY := AY;
  ATarget.Element := AView.WheelScrollTarget(AX, AY, ADx, ADy, OverScrollbar, ATarget.Scroll);
  Result := ATarget.Element <> nil;
end;

function TGpBrowser.DispatchWheel(AX, AY: Double; AWheelDelta: Integer; AHorizontal, ACtrlKey,
  AAltKey: Boolean): Boolean;
const
  WheelDeltaPerNotch = 120;
  PixelsPerNotch = 100;
var
  Target, Current: TWheelTarget;
begin
  if (AWheelDelta = 0) or not TGpRectF.Create(0, 0, FViewport.WidthCss, FViewport.HeightCss).Contains(AX, AY) then
    Exit(False);

  var Delta := -(AWheelDelta / WheelDeltaPerNotch) * PixelsPerNotch;
  var Init := TGpWheelEventInit.Default;
  Init.Cancelable := True;
  Init.ShiftKey := AHorizontal;
  Init.CtrlKey := ACtrlKey;
  Init.AltKey := AAltKey;
  if AHorizontal then
    Init.DeltaX := Delta
  else
    Init.DeltaY := Delta;
  if not FindWheelTarget(FViewport, AX, AY, Init.DeltaX, Init.DeltaY, False, Target) then
    Exit(False);

  Init.ClientX := Target.ClientX;
  Init.ClientY := Target.ClientY;
  var TargetDocument := Target.Viewport.Document;
  var DomSerial := GpDomMutationSerial;
  var Event := TGpWheelEvent.Create('wheel', Init);
  try
    Event.MarkTrusted;
    if not Target.Element.DispatchEvent(Event, True) then
      Exit(True); // preventDefault consumes the wheel without scrolling
  finally
    Event.Free;
  end;

  // Reacquire after handlers run. This wheel must not move a different scroller,
  // even if the handler scrolls, removes, or navigates away from the original.
  if FindWheelTarget(FViewport, AX, AY, Init.DeltaX, Init.DeltaY,
    GpDomMutationSerial <> DomSerial, Current) and
    (Current.Viewport.Document = TargetDocument) and (Current.Element = Target.Element) then
  begin
    if Current.Element = TargetDocument.ScrollingElement then
      Current.Viewport.ScrollTo(Current.Scroll.Left, Current.Scroll.Top)
    else
      Current.Viewport.ScrollContainerTo(Current.Element, Current.Scroll.Left, Current.Scroll.Top);
  end;
  Result := True;
end;

function TGpBrowser.HandleScrollbar(const AType: string; AX, AY: Double; AButton: Integer): Boolean;
var
  View: TGpViewport;
  Axis: TGpScrollAxis;
  Bar: TGpScrollbarGeometry;
  X, Y, AxisOffset, ThumbStart, Travel: Double;
begin
  if (AType = 'mouseup') and (AButton = 0) then
  begin
    Result := FScrollbarPress.Active;
    FScrollbarPress.Active := False;
    Exit;
  end;
  if (AType = 'mousemove') and FScrollbarPress.Active then
  begin
    Result := True;
    if not FScrollbarPress.Dragging then
      Exit;
    X := FScrollbarPress.Origin.X;
    Y := FScrollbarPress.Origin.Y;
    View := PointerViewport(X, Y);
    Axis := FScrollbarPress.Axis;
    if (View.Document <> FScrollbarPress.Document) or not View.Scrollbar(Axis, Bar) then
    begin
      FScrollbarPress.Dragging := False;
      Exit;
    end;
    var Cur := View.Scroll;
    if Axis = gpScrollVertical then
    begin
      Travel := Bar.Track.Height - Bar.Thumb.Height;
      AxisOffset := Y + AY - FScrollbarPress.Origin.Y - FScrollbarPress.GrabOffset - Bar.Track.Top;
      if Travel > 0 then
        View.ScrollTo(Cur.Left, AxisOffset * Bar.MaxOffset / Travel);
    end
    else
    begin
      Travel := Bar.Track.Width - Bar.Thumb.Width;
      AxisOffset := X + AX - FScrollbarPress.Origin.X - FScrollbarPress.GrabOffset - Bar.Track.Left;
      if Travel > 0 then
        View.ScrollTo(AxisOffset * Bar.MaxOffset / Travel, Cur.Top);
    end;
    Exit;
  end;

  Result := False;
  if (AType <> 'mousedown') or (AButton <> 0) then
    Exit;
  FScrollbarPress.Active := False;
  X := AX;
  Y := AY;
  View := PointerViewport(X, Y);
  if not ScrollbarAt(View, X, Y, Axis, Bar) then
    Exit;
  FPressedTarget := nil;
  FScrollbarPress.Active := True;
  FScrollbarPress.Dragging := Bar.Thumb.Contains(X, Y);
  FScrollbarPress.Document := View.Document;
  FScrollbarPress.Axis := Axis;
  FScrollbarPress.Origin := TGpPointF.Create(AX, AY);
  if Axis = gpScrollVertical then
  begin
    ThumbStart := Bar.Thumb.Top;
    AxisOffset := Y;
  end
  else
  begin
    ThumbStart := Bar.Thumb.Left;
    AxisOffset := X;
  end;
  FScrollbarPress.GrabOffset := AxisOffset - ThumbStart;
  if not FScrollbarPress.Dragging then
  begin
    var Direction := 1;
    if AxisOffset < ThumbStart then
      Direction := -1;
    if Axis = gpScrollVertical then
      View.ScrollByUser(0, Direction * View.HeightCss)
    else
      View.ScrollByUser(Direction * View.WidthCss, 0);
  end;
  Result := True;
end;

function TGpBrowser.DispatchPointer(const AType: string; AX, AY: Double;
  AButton: Integer = 0): Boolean;
var
  X, Y: Double;
  Target: TGpElement;
begin
  if HandleScrollbar(AType, AX, AY, AButton) then
    Exit(True);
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
