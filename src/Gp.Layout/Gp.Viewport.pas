{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

// Gp.Viewport - viewport, DPI/zoom, scrolling and hit testing (plan step
// 52). TGpViewport owns the layout box tree for one document at a CSS
// viewport size: it rebuilds styled/box/layout on resize/zoom/DPI
// change, syncs per-element scroll metrics (client/scroll sizes) onto
// DOM elements, owns the document scroll position (mirrored onto the
// scrolling element), fires resize/scroll events, and hit-tests points
// against the box tree (deepest box, paint-order reversed children).
// Element scroll offsets seed box scroll at build time (Gp.Layout), so
// overflow containers keep their scroll position across relayouts.
//
// Staged: pixel snapping of metrics,
// stacking-order-aware hit testing (reverse tree order approximates
// paint order), SVG shape-accurate hit testing (bounds only), text
// fragment-accurate hit testing (box rects), system DPI auto-detection
// (TGpDpi defaults to 96; the embedder sets the real value), scroll
// anchoring/smooth scrolling, and VisualViewport pinch semantics.

unit Gp.Viewport;

{$ALIGN 8}
{$MINENUMSIZE 4}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

interface

uses
  System.SysUtils, System.Classes, System.Math, System.Generics.Collections,
  Gp.Base, Gp.Types, Gp.Dom, Gp.Css, Gp.Layout, Gp.Events, Gp.Geometry, Gp.Collections, Gp.Text, Gp.Task;

const
  GpViewportUnitVersion = 1;

type
  // Scroll position in CSS pixels (52).
  TGpScroll = record
    Left: Double;
    Top: Double;
    class function Create(const ALeft, ATop: Double): TGpScroll; static; inline;
    class operator Equal(const ALeft, ARight: TGpScroll): Boolean; inline;
    class operator NotEqual(const ALeft, ARight: TGpScroll): Boolean; inline;
  end;

  // Device pixel density (52). 96 CSS px/inch is the reference density.
  TGpDpi = record
    Value: Double;
    class function Create(const AValue: Double = 96): TGpDpi; static; inline;
    class function SystemDefault: TGpDpi; static; inline;
    function ScaleFactor: Double; inline;
    function ToDevicePx(const ACssPx: Double): Double; inline;
    function ToCssPx(const ADevicePx: Double): Double; inline;
  end;

  TGpViewportScrollEvent = procedure of object;
  TGpViewportBeforeLayoutEvent = procedure(ADocument: TGpDocument) of object;
  TGpViewportFontFetch = reference to function(const AUrl: string;
    const ACancellation: TGpCancellation): TBytes;
  TGpViewportFontLoad = function(ADocument: TGpDocument; const AUrl: string): TBytes of object;
  TGpViewportFontFetchFactory = function(ADocument: TGpDocument): TGpViewportFontFetch of object;

  TGpViewport = class
  strict private
    type
      TMetric = record
        Element: TGpElement;
        ClientW, ClientH, ScrollW, ScrollH: Double;
      end;
    var
      FDocument: TGpDocument; // non-owning
      FWidthCss, FHeightCss: Double;
      FDpi: TGpDpi;
      FZoom: Double;
      FScrollPos: TGpScroll;
      FRootBox: TGpBox; // owned
      FLayoutCurrent, FInLayout: Boolean;
      FLayoutDomSerial, FLayoutCssSerial, FLayoutFontSerial: UInt64;
      FPositionedFontOverride: TGpPositionedFontOverride;
      FOpenFont: TGpMemoryFontOpener;
      FLoadFont: TGpViewportFontLoad;
      FFetchFont: TGpViewportFontFetchFactory;
      FStyleFonts: TGpFontDatabase;
      FFontWorker: TThread;
      FFontTimer: TThread;
      FRetiredFontWorkers: TArray<TThread>;
      FFontStart: UInt64;
      FStyleFontSheets: TArray<TGpCssStyleSheet>;
      FStyleFontSerial: UInt64;
      FStyleFontBase: string;
      FStyleFontWidth, FStyleFontHeight, FStyleFontDpi: Double;
      FOverflow: array[TGpScrollAxis] of string;
      FOverflowBody: TGpElement; // body whose overflow propagates to the viewport
      FOnScroll: TGpViewportScrollEvent;
      FBeforeLayout: TGpViewportBeforeLayoutEvent;
    function GetScroll: TGpScroll;
    function GetRootBox: TGpBox;
    function GetOverflowBody: TGpElement;
    procedure SetScroll(const AValue: TGpScroll);
    procedure SetZoomValue(const AValue: Double);
    procedure SetDpiValue(const AValue: TGpDpi);
    function ScrollingElement: TGpElement;
    function MediaContext: TGpMediaContext;
    procedure InstallHooks;
    procedure ClearHooks;
    function SyncScrollMetrics: Boolean;
    procedure SyncViewportOverflow;
    function SetDocumentScroll(AX, AY: Double): Boolean;
    function SetContainerScroll(AElement: TGpElement; AX, AY: Double): Boolean;
    procedure FireResizeEvent;
    procedure FireScrollEventOn(AElement: TGpElement; ABubbles: Boolean = True);
    function HitBoxAt(ABox: TGpBox; AX, AY: Double; const AScroll: TGpScroll;
      const ABlockedBy: TArray<TGpBox> = nil; ATextOffset: PInteger = nil): TGpBox;
    function TextOffsetFromPoint(AX, AY: Double; out AOffset: Integer): TGpNode;
    procedure RefreshStyleFonts(const ASheets: TArray<TGpCssStyleSheet>; const AMedia: TGpMediaContext);
    procedure StopStyleFonts;
    procedure ReapStyleFontWorkers(AWait: Boolean);
    procedure ApplyStyleFont(AIndex: Integer; const AUrl: string; const AFace: IGpPositionedTextShaper;
      AElapsed: UInt64);
    procedure FinishStyleFonts;
    procedure NotifyStyleFontsLoading;
    procedure RefreshFontDisplay;
    function LayoutFontOverride: TGpPositionedFontOverride;
    function UnionRectFor(AElement: TGpElement; const AScroll: TGpScroll; out AFound: Boolean): TGpRectF;
  public
    constructor Create(AWidthCss: Double = 1024; AHeightCss: Double = 768); overload;
    constructor Create(AWidthCss, AHeightCss: Double;
      const APositionedFonts: TGpPositionedFontOverride; const AOpenFont: TGpMemoryFontOpener = nil); overload;
    destructor Destroy; override;
    { Attaches to a document: installs DOM hooks (scrollIntoView,
      elementFromPoint(s)), seeds scroll from the scrolling element,
       and lays out unless deferred. Geometry reads flush deferred layout.
       Detach (or destroy) clears hooks and frees the box tree. }
    procedure AttachToDocument(ADocument: TGpDocument; ADeferLayout: Boolean = False);
    procedure DetachDocument;
    { Rebuilds styled/box tree + layout at the current viewport size
      and re-syncs scroll metrics. }
    procedure Relayout;
    procedure EnsureLayout;
    { Changes the CSS viewport size, relayouts, fires resize. }
    procedure Resize(AWidthCss, AHeightCss: Double);
    procedure SetZoom(AValue: Double);
    procedure SetDpi(const AValue: TGpDpi);
    { Document scroll, clamped to the scrollable range; fires scroll
      on the scrolling element when the position changes. }
    procedure ScrollTo(AX, AY: Double);
    procedure ScrollBy(ADx, ADy: Double);
    { Maximum scrollable document position (window.scrollMaxX/scrollMaxY). }
    function ScrollLimit: TGpScroll;
    function ScrollByUser(ADx, ADy: Double): Boolean;
    function WheelScrollTarget(AX, AY, ADx, ADy: Double; AViewportOnly: Boolean;
      out AScroll: TGpScroll): TGpElement;
    function Scrollbar(AAxis: TGpScrollAxis; out ABar: TGpScrollbarGeometry): Boolean;
    { Scrolls an overflow container element (clamped by its synced
      metrics) and fires scroll on it. }
    function ScrollContainerTo(AElement: TGpElement; AX, AY: Double): Boolean;
    procedure ScrollElementIntoView(AElement: TGpElement; AAlignToTop: Boolean = True);
    { Hit testing in viewport CSS pixels (52). }
    function HitTest(AX, AY: Double): TGpBox;
    function ElementFromPoint(AX, AY: Double): TGpElement;
    function ElementsFromPoint(AX, AY: Double): TArray<TGpElement>;
    { Union of the element's box rects, viewport-relative. }
    function BoundingRectFor(AElement: TGpElement): TGpRectF;
    function BoxRectInViewport(ABox: TGpBox; const ARect: TGpRectF): TGpRectF;
    { One border-box rect per layout box of the element, viewport-relative
      (64.c geometry seam); empty when the element has no box. }
    function BoxRectsFor(AElement: TGpElement): TArray<TGpRectF>;
    { Hit-tests and dispatches a trusted mouse event at a viewport
      point (the embedder input loop hook, 53). }
    function DispatchPointerAt(const AType: string; AX, AY: Double; AButton: Integer = 0): Boolean;
    property Document: TGpDocument read FDocument;
    property BeforeLayout: TGpViewportBeforeLayoutEvent read FBeforeLayout write FBeforeLayout;
    property LoadFont: TGpViewportFontLoad read FLoadFont write FLoadFont;
    property FetchFont: TGpViewportFontFetchFactory read FFetchFont write FFetchFont;
    property RootBox: TGpBox read GetRootBox;
    property OverflowBody: TGpElement read GetOverflowBody;
    property WidthCss: Double read FWidthCss;
    property HeightCss: Double read FHeightCss;
    property Dpi: TGpDpi read FDpi write SetDpiValue;
    property Zoom: Double read FZoom write SetZoomValue;
    property Scroll: TGpScroll read GetScroll write SetScroll;
    property OnScroll: TGpViewportScrollEvent read FOnScroll write FOnScroll;
  end;

// ---- W6: Screen / ScreenOrientation / VisualViewport / ResizeObserver /
// IntersectionObserver / BarProp. Observation registration (observe /
// unobserve / disconnect) is real; entry delivery on layout sync, and
// ScreenOrientation lock/unlock, stay staged (W6/W7) ----

  // BarProp (W6): browser UI bar visibility (e.g. window.locationbar).
  TGpBarProp = class(TObject)
  strict private
    FVisible: Boolean;
  public
    constructor Create(AVisible: Boolean = True);
    property Visible: Boolean read FVisible write FVisible;
  end;

  // ScreenLuminance (W6): screen luminance (staged).
  TGpScreenLuminance = class(TObject)
  strict private
    FMin, FMax, FMaxAverage: Double;
  public
    constructor Create(const AMin, AMax, AMaxAverage: Double);
    property Min: Double read FMin;
    property Max: Double read FMax;
    property MaxAverage: Double read FMaxAverage;
  end;

  // ScreenOrientation (W6): screen orientation state.
  TGpScreenOrientation = class(TGpEventTarget)
  strict private
    FType_: string;
    FAngle: Integer;
    FOnChange: TGpEventHandler;
  public
    constructor Create; reintroduce;
    property Type_: string read FType_;
    property Angle: Integer read FAngle;
    property OnChange: TGpEventHandler read FOnChange write FOnChange;
    function Lock(const AOrientation: string): Boolean;
    procedure Unlock;
  end;

  // Screen (W6): screen dimensions. Extends EventTarget per WebIDL.
  TGpScreen = class(TGpEventTarget)
  strict private
    FAvailWidth, FAvailHeight, FWidth, FHeight: Integer;
    FColorDepth, FPixelDepth: Integer;
    FTop, FLeft, FAvailTop, FAvailLeft: Integer;
    FOrientation: TGpScreenOrientation;
    FColorGamut: string;
    FLuminance: TGpScreenLuminance;
    FOnChange: TGpEventHandler;
  public
    constructor Create; reintroduce;
    destructor Destroy; override;
    property AvailWidth: Integer read FAvailWidth;
    property AvailHeight: Integer read FAvailHeight;
    property Width: Integer read FWidth;
    property Height: Integer read FHeight;
    property ColorDepth: Integer read FColorDepth;
    property PixelDepth: Integer read FPixelDepth;
    property Top: Integer read FTop;
    property Left: Integer read FLeft;
    property AvailTop: Integer read FAvailTop;
    property AvailLeft: Integer read FAvailLeft;
    property Orientation: TGpScreenOrientation read FOrientation;
    property ColorGamut: string read FColorGamut;
    property Luminance: TGpScreenLuminance read FLuminance;
    property OnChange: TGpEventHandler read FOnChange write FOnChange;
  end;

  // VisualViewport (W6): visual viewport geometry.
  TGpVisualViewport = class(TGpEventTarget)
  strict private
    FOffsetLeft, FOffsetTop: Double;
    FPageLeft, FPageTop: Double;
    FWidth, FHeight: Double;
    FScale: Double;
    FOnResize, FOnScroll, FOnScrollEnd: TGpEventHandler;
  public
    constructor Create; reintroduce;
    property OffsetLeft: Double read FOffsetLeft;
    property OffsetTop: Double read FOffsetTop;
    property PageLeft: Double read FPageLeft;
    property PageTop: Double read FPageTop;
    property Width: Double read FWidth;
    property Height: Double read FHeight;
    property Scale: Double read FScale;
    property OnResize: TGpEventHandler read FOnResize write FOnResize;
    property OnScroll: TGpEventHandler read FOnScroll write FOnScroll;
    property OnScrollEnd: TGpEventHandler read FOnScrollEnd write FOnScrollEnd;
  end;

  // ResizeObserver (W6): observes element size changes. Registration
  // (observe/unobserve/disconnect) is tracked; delivery of entries to
  // the callback on layout sync is staged (W6).
  TGpResizeObserver = class(TObject)
  strict private
    FCallback: TProc;
    FTargets: TArray<TGpElement>; // observed targets, non-owning
  public
    constructor Create(const ACallback: TProc);
    procedure Observe(ATarget: TGpElement; const AOptions: string = '');
    procedure Unobserve(ATarget: TGpElement);
    procedure Disconnect;
    function IsObserving(ATarget: TGpElement): Boolean;
  end;

  // ResizeObserverEntry (W6): observation result.
  TGpResizeObserverEntry = class(TObject)
  strict private
    FTarget: TGpElement;
    FContentRect: TGpDOMRectReadOnly;
    FBorderBoxSize: TArray<TGpDOMRectReadOnly>;
    FContentBoxSize: TArray<TGpDOMRectReadOnly>;
    FDevicePixelContentBoxSize: TArray<TGpDOMRectReadOnly>;
  public
    constructor Create(const ATarget: TGpElement; const AContentRect: TGpDOMRectReadOnly);
    destructor Destroy; override;
    property Target: TGpElement read FTarget;
    property ContentRect: TGpDOMRectReadOnly read FContentRect;
    property BorderBoxSize: TArray<TGpDOMRectReadOnly> read FBorderBoxSize;
    property ContentBoxSize: TArray<TGpDOMRectReadOnly> read FContentBoxSize;
    property DevicePixelContentBoxSize: TArray<TGpDOMRectReadOnly> read FDevicePixelContentBoxSize;
  end;

  // ResizeObserverSize (W6): box size.
  TGpResizeObserverSize = class(TObject)
  strict private
    FInlineSize, FBlockSize: Double;
  public
    constructor Create(const AInlineSize, ABlockSize: Double);
    property InlineSize: Double read FInlineSize;
    property BlockSize: Double read FBlockSize;
  end;

  // IntersectionObserverEntry (W6): intersection observation result.
  TGpIntersectionObserverEntry = class(TObject)
  strict private
    FTime: Double;
    FRootBounds: TGpDOMRectReadOnly;
    FBoundingClientRect: TGpDOMRectReadOnly;
    FIntersectionRect: TGpDOMRectReadOnly;
    FIsIntersecting: Boolean;
    FIntersectionRatio: Double;
    FTarget: TGpElement;
  public
    constructor Create(const ATime: Double; const ARootBounds, ABoundingClientRect,
      AIntersectionRect: TGpDOMRectReadOnly; const AIsIntersecting: Boolean;
      const AIntersectionRatio: Double; const ATarget: TGpElement);
    destructor Destroy; override;
    property Time: Double read FTime;
    property RootBounds: TGpDOMRectReadOnly read FRootBounds;
    property BoundingClientRect: TGpDOMRectReadOnly read FBoundingClientRect;
    property IntersectionRect: TGpDOMRectReadOnly read FIntersectionRect;
    property IsIntersecting: Boolean read FIsIntersecting;
    property IntersectionRatio: Double read FIntersectionRatio;
    property Target: TGpElement read FTarget;
  end;

  // IntersectionObserver (W6): observes element intersection with root.
  // Registration (observe/unobserve/disconnect) is tracked; intersection
  // timing/delivery (queued entries from layout sync) is staged (W6).
  TGpIntersectionObserver = class(TObject)
  strict private
    FRoot: TGpElement;
    FRootMargin: string;
    FScrollMargin: string;
    FThresholds: TArray<Double>;
    FDelay: Integer;
    FRecords: TArray<TGpIntersectionObserverEntry>;
    FTargets: TArray<TGpElement>; // observed targets, non-owning
  public
    constructor Create;
    destructor Destroy; override;
    property Root: TGpElement read FRoot;
    property RootMargin: string read FRootMargin;
    property ScrollMargin: string read FScrollMargin;
    property Thresholds: TArray<Double> read FThresholds;
    property Delay: Integer read FDelay;
    procedure Observe(ATarget: TGpElement);
    procedure Unobserve(ATarget: TGpElement);
    procedure Disconnect;
    function IsObserving(ATarget: TGpElement): Boolean;
    function TakeRecords: TArray<TGpIntersectionObserverEntry>;
  end;

implementation

uses
  Winapi.Windows, System.SyncObjs, Gp.Svg.Clip, Gp.Url;

type
  TGpStyleFontResult = procedure(AIndex: Integer; const AUrl: string;
    const AFace: IGpPositionedTextShaper; AElapsed: UInt64) of object;

  TGpStyleFontWorker = class(TThread)
  private
    procedure Publish(AIndex: Integer; const AUrl: string; const AFace: IGpPositionedTextShaper);
  public
    Cancellation: TGpCancellation;
    Delivery: IGpPromiseCancellation;
    Fetch: TGpViewportFontFetch;
    OpenFont: TGpMemoryFontOpener;
    Sources: TArray<TArray<string>>;
    StartedAt: UInt64;
    Loading, Completed: TThreadMethod;
    FontResult: TGpStyleFontResult;
    constructor Create;
    destructor Destroy; override;
    procedure Execute; override;
  end;

  TGpFontDisplayTimer = class(TThread)
  public
    Stopped: TEvent;
    Delivery: IGpPromiseCancellation;
    Refresh: TThreadMethod;
    constructor Create(const ARefresh: TThreadMethod);
    destructor Destroy; override;
    procedure Execute; override;
  end;

constructor TGpFontDisplayTimer.Create(const ARefresh: TThreadMethod);
begin
  inherited Create(True);
  Refresh := ARefresh;
  Delivery := TGpPromiseCancellation.Create;
  Stopped := TEvent.Create(nil, True, False, '');
end;

destructor TGpFontDisplayTimer.Destroy;
begin
  Delivery.Cancel;
  Stopped.SetEvent;
  inherited Destroy;
  Stopped.Free;
end;

procedure TGpFontDisplayTimer.Execute;
begin
  var Guard := Delivery;
  var Update := Refresh;
  var Notify: TThreadProcedure :=
    procedure
    begin
      if not Guard.IsCancelled then Update();
    end;
  if Stopped.WaitFor(100) <> wrTimeout then Exit;
  TThread.Queue(Self, Notify);
  if Stopped.WaitFor(2900) = wrTimeout then TThread.Queue(Self, Notify);
end;

constructor TGpStyleFontWorker.Create;
begin
  inherited Create(True);
  Cancellation := TGpCancellation.Create;
  Delivery := TGpPromiseCancellation.Create;
end;

destructor TGpStyleFontWorker.Destroy;
begin
  inherited Destroy;
  Cancellation.Free;
end;

procedure TGpStyleFontWorker.Publish(AIndex: Integer; const AUrl: string;
  const AFace: IGpPositionedTextShaper);
begin
  var Guard := Delivery;
  var OnResult := FontResult;
  var Url := AUrl;
  var Face := AFace;
  var Elapsed := GetTickCount64 - StartedAt;
  TThread.ForceQueue(Self,
    procedure
    begin
      if not Guard.IsCancelled then OnResult(AIndex, Url, Face, Elapsed);
    end);
end;

procedure TGpStyleFontWorker.Execute;
begin
  var Guard := Delivery;
  var OnLoading := Loading;
  var OnComplete := Completed;
  TThread.ForceQueue(Self,
    procedure
    begin
      if not Guard.IsCancelled then OnLoading();
    end);
  for var I := 0 to High(Sources) do
  begin
    var Face: IGpPositionedTextShaper := nil;
    var LoadedUrl := '';
    for var Url in Sources[I] do
    begin
      if Cancellation.IsCancelled then Exit;
      try
        var Bytes := Fetch(Url, Cancellation);
        if Length(Bytes) > 0 then Face := OpenFont(Bytes);
      except
        on E: Exception do Face := nil;
      end;
      if Face = nil then Continue;
      LoadedUrl := Url;
      Break;
    end;
    if Cancellation.IsCancelled then Exit;
    Publish(I, LoadedUrl, Face);
  end;
  if not Cancellation.IsCancelled then
    TThread.ForceQueue(Self,
      procedure
      begin
        if not Guard.IsCancelled then OnComplete();
      end);
end;

{ ---- small records ---- }

class function TGpScroll.Create(const ALeft, ATop: Double): TGpScroll;
begin
  Result := Default(TGpScroll);
  Result.Left := ALeft;
  Result.Top := ATop;
end;

class operator TGpScroll.Equal(const ALeft, ARight: TGpScroll): Boolean;
begin
  Result := (ALeft.Left = ARight.Left) and (ALeft.Top = ARight.Top);
end;

class operator TGpScroll.NotEqual(const ALeft, ARight: TGpScroll): Boolean;
begin
  Result := not (ALeft = ARight);
end;

class function TGpDpi.Create(const AValue: Double = 96): TGpDpi;
begin
  Result := Default(TGpDpi);
  Result.Value := AValue;
end;

class function TGpDpi.SystemDefault: TGpDpi;
begin
  // Staged: no OS query in the core; embedders set the real density.
  Result.Value := 96;
end;

function TGpDpi.ScaleFactor: Double;
begin
  if Value > 0 then
    Result := Value / 96
  else
    Result := 1;
end;

function TGpDpi.ToDevicePx(const ACssPx: Double): Double;
begin
  Result := ACssPx * ScaleFactor;
end;

function TGpDpi.ToCssPx(const ADevicePx: Double): Double;
begin
  Result := ADevicePx / ScaleFactor;
end;

{ ---- construction / attachment ---- }

constructor TGpViewport.Create(AWidthCss: Double = 1024; AHeightCss: Double = 768);
begin
  Create(AWidthCss, AHeightCss, TGpPositionedFontOverride.None);
end;

constructor TGpViewport.Create(AWidthCss, AHeightCss: Double;
  const APositionedFonts: TGpPositionedFontOverride; const AOpenFont: TGpMemoryFontOpener);
begin
  inherited Create;
  FPositionedFontOverride := APositionedFonts;
  FOpenFont := AOpenFont;
  FWidthCss := AWidthCss;
  FHeightCss := AHeightCss;
  FDpi := TGpDpi.Create(96);
  FZoom := 1;
  FScrollPos := TGpScroll.Create(0, 0);
end;

destructor TGpViewport.Destroy;
begin
  DetachDocument;
  ReapStyleFontWorkers(True);
  inherited Destroy;
end;

procedure TGpViewport.InstallHooks;
var
  Ctx: TGpViewport;
begin
  if FDocument = nil then
    Exit;
  Ctx := Self;
  // Passed directly as arguments: dcc64 rejects assigning cross-unit
  // anonymous types to variables (see Gp.BrowsingContext AttachDocument).
  GpSetDocumentViewportHooks(FDocument,
    procedure(AElement: TGpElement; AAlignToTop: Boolean)
      begin
        Ctx.ScrollElementIntoView(AElement, AAlignToTop);
      end,
    function(AX, AY: Double): TGpElement
      begin
        Result := Ctx.ElementFromPoint(AX, AY);
      end,
    function(AX, AY: Double): TArray<TGpElement>
      begin
        Result := Ctx.ElementsFromPoint(AX, AY);
      end);
  GpSetDocumentGeometryHooks(FDocument,
    function(AElement: TGpElement): TArray<TGpRectF>
      begin
        Result := Ctx.BoxRectsFor(AElement);
      end,
    function(AX, AY: Double; out AOffset: Integer): TGpNode
      begin
        Result := Ctx.TextOffsetFromPoint(AX, AY, AOffset);
      end,
    procedure
      begin
        Ctx.EnsureLayout;
      end);
end;

procedure TGpViewport.ClearHooks;
begin
  if FDocument <> nil then
  begin
    GpSetDocumentViewportHooks(FDocument, nil, nil, nil);
    GpSetDocumentGeometryHooks(FDocument, nil, nil);
  end;
end;

procedure TGpViewport.AttachToDocument(ADocument: TGpDocument; ADeferLayout: Boolean);
var
  SE: TGpElement;
begin
  if ADocument = FDocument then
    Exit;
  DetachDocument;
  FDocument := ADocument;
  if FDocument = nil then
    Exit;
  SE := ScrollingElement;
  if SE <> nil then
    FScrollPos := TGpScroll.Create(SE.ScrollLeft, SE.ScrollTop);
  InstallHooks;
  if not ADeferLayout then
    Relayout;
end;

procedure TGpViewport.DetachDocument;
begin
  if (FFontWorker <> nil) and (FDocument <> nil) then
    TGpCssFontFaceSet(FDocument.Fonts).BeginStylesheetLoad(nil);
  StopStyleFonts;
  ClearHooks;
  FDocument := nil;
  FOverflowBody := nil;
  FScrollPos := Default(TGpScroll);
  FLayoutCurrent := False;
  FreeAndNil(FRootBox);
  FreeAndNil(FStyleFonts);
  FStyleFontSheets := nil;
  FStyleFontBase := '';
end;

procedure TGpViewport.StopStyleFonts;
begin
  if FFontWorker = nil then Exit;
  var Worker := TGpStyleFontWorker(FFontWorker);
  FFontWorker := nil;
  Worker.Delivery.Cancel;
  FreeAndNil(FFontTimer);
  Worker.Cancellation.Cancel;
  TThread.RemoveQueuedEvents(Worker);
  FRetiredFontWorkers := FRetiredFontWorkers + [Worker];
  ReapStyleFontWorkers(False);
end;

procedure TGpViewport.ReapStyleFontWorkers(AWait: Boolean);
begin
  var Remaining: TArray<TThread>;
  for var Worker in FRetiredFontWorkers do
    if AWait or Worker.Finished then
    begin
      if AWait then Worker.WaitFor;
      TThread.RemoveQueuedEvents(Worker);
      Worker.Free;
    end
    else
      Remaining := Remaining + [Worker];
  FRetiredFontWorkers := Remaining;
end;

procedure TGpViewport.NotifyStyleFontsLoading;
begin
  if FFontWorker <> nil then TGpCssFontFaceSet(FDocument.Fonts).NotifyStylesheetLoading;
end;

procedure TGpViewport.RefreshFontDisplay;
begin
  if FFontWorker = nil then Exit;
  FLayoutCurrent := False;
  if Assigned(FOnScroll) then FOnScroll;
end;

procedure TGpViewport.ApplyStyleFont(AIndex: Integer; const AUrl: string;
  const AFace: IGpPositionedTextShaper; AElapsed: UInt64);
begin
  if FFontWorker = nil then Exit;
  var Doc := FDocument;
  var Guard := TGpStyleFontWorker(FFontWorker).Delivery;
  var Face := AFace;
  if not FStyleFonts.AcceptsLateFace(AIndex, AElapsed) then Face := nil;
  FStyleFonts.SetPositionedFace(AIndex, AUrl, Face);
  FLayoutCurrent := False;
  EnsureLayout;
  if Guard.IsCancelled then Exit;
  TGpCssFontFaceSet(Doc.Fonts).SetStylesheetResult(AIndex, AFace <> nil);
  if Assigned(FOnScroll) then FOnScroll;
end;

procedure TGpViewport.FinishStyleFonts;
begin
  if FFontWorker = nil then Exit;
  StopStyleFonts;
  TGpCssFontFaceSet(FDocument.Fonts).FinishStylesheetLoad;
end;

function TGpViewport.ScrollingElement: TGpElement;
begin
  Result := nil;
  if FDocument <> nil then
    Result := FDocument.ScrollingElement;
end;

function TGpViewport.MediaContext: TGpMediaContext;
begin
  Result := TGpCss.DefaultMediaContext;
  Result.Width := FWidthCss;
  Result.Height := FHeightCss;
  Result.ResolutionDpi := FDpi.Value * FZoom;
end;

{ ---- layout + metrics sync ---- }

function EffectiveBoxElement(ABox: TGpBox): TGpElement;
begin
  Result := nil;
  if ABox = nil then
    Exit;
  if ABox.Element <> nil then
    Exit(ABox.Element);
  if (ABox.SourceNode <> nil) and (ABox.SourceNode.Parent is TGpElement) then
    Result := TGpElement(ABox.SourceNode.Parent);
end;

procedure CollectBoxRects(ABox: TGpBox; AElement: TGpElement;
  var ARects: TArray<TGpRectF>; const AScroll: TGpScroll);
var
  I: Integer;
  C: TGpBox;
begin
  if ABox = nil then
    Exit;
  var Scroll := AScroll;
  if ABox.StartsViewportFixed then
    Scroll := Default(TGpScroll);
  if EffectiveBoxElement(ABox) = AElement then
  begin
    var Fragments := ABox.BoxFragments;
    if Length(Fragments) = 0 then
    begin
      SetLength(ARects, Length(ARects) + 1);
      ARects[High(ARects)] := ABox.Rect.Offset(-Scroll.Left, -Scroll.Top);
    end
    else
      for var Fragment in Fragments do
      begin
        SetLength(ARects, Length(ARects) + 1);
        ARects[High(ARects)] := Fragment.Rect.Offset(-Scroll.Left, -Scroll.Top);
      end;
  end;
  for I := 0 to ABox.ChildCount - 1 do
  begin
    C := ABox.Child(I);
    CollectBoxRects(C, AElement, ARects, Scroll);
  end;
end;

function TGpViewport.BoxRectsFor(AElement: TGpElement): TArray<TGpRectF>;
begin
  EnsureLayout;
  Result := nil;
  if (AElement = nil) or (FRootBox = nil) then
    Exit;
  CollectBoxRects(FRootBox, AElement, Result, GetScroll);
end;

procedure TGpViewport.SyncViewportOverflow;
var
  BodyBox, Box: TGpBox;
begin
  FOverflowBody := nil;
  BodyBox := nil;
  for var I := 0 to FRootBox.ChildCount - 1 do
  begin
    Box := FRootBox.Child(I);
    if (Box.Element <> nil) and (Box.Element = FDocument.Body) then
    begin
      BodyBox := Box;
      Break;
    end;
  end;
  for var Axis := Low(TGpScrollAxis) to High(TGpScrollAxis) do
    FOverflow[Axis] := FRootBox.OverflowFor(Axis);
  if (BodyBox <> nil) and (FOverflow[gpScrollHorizontal] = 'visible') and
    (FOverflow[gpScrollVertical] = 'visible') then
  begin
    FOverflowBody := BodyBox.Element;
    for var Axis := Low(TGpScrollAxis) to High(TGpScrollAxis) do
      FOverflow[Axis] := BodyBox.OverflowFor(Axis);
  end;

  // The viewport applies its scrolling independently of element layout.
  FRootBox.ScrollLeft := 0;
  FRootBox.ScrollTop := 0;
  if (BodyBox <> nil) and ((BodyBox.Element = FOverflowBody) or
    (BodyBox.Element = ScrollingElement)) then
  begin
    BodyBox.ScrollLeft := 0;
    BodyBox.ScrollTop := 0;
  end;
end;

procedure TGpViewport.RefreshStyleFonts(const ASheets: TArray<TGpCssStyleSheet>; const AMedia: TGpMediaContext);
begin
  ReapStyleFontWorkers(False);
  if not Assigned(FOpenFont) or (not Assigned(FFetchFont) and not Assigned(FLoadFont)) then Exit;
  var Active: TArray<TGpCssStyleSheet>;
  for var Sheet in ASheets do
    if (Sheet <> nil) and not Sheet.Disabled and TGpCss.MediaMatches(Sheet.Media.MediaText, AMedia) then
      Active := Active + [Sheet];
  var Base := FDocument.BaseURI;
  var Serial := TGpCssMutationSerial;
  var Same := (FStyleFonts <> nil) and (Serial = FStyleFontSerial) and (Base = FStyleFontBase) and
    (AMedia.Width = FStyleFontWidth) and (AMedia.Height = FStyleFontHeight) and
    (AMedia.ResolutionDpi = FStyleFontDpi) and (Length(Active) = Length(FStyleFontSheets));
  if Same then
    for var I := 0 to High(Active) do
      if Active[I] <> FStyleFontSheets[I] then
      begin
        Same := False;
        Break;
      end;
  if Same then Exit;

  var Fonts := TGpFontDatabase.Create(nil);
  try
    Fonts.RegisterFontFaces(Active,
      function(const AUrl, ASheetUrl: string): string
      begin
        Result := '';
        if AUrl = '' then Exit;
        var SheetUrl, Resolved: TGpUrl;
        if not TGpUrl.TryParse(ASheetUrl, SheetUrl) then
          TGpUrl.TryParse(Base, SheetUrl);
        if TGpUrl.TryParse(AUrl, Resolved) or TGpUrl.TryResolve(SheetUrl, AUrl, Resolved) then
          Result := Resolved.Serialize;
      end, AMedia);
    FStyleFontSheets := Active;
    FStyleFontSerial := Serial;
    FStyleFontBase := Base;
    FStyleFontWidth := AMedia.Width;
    FStyleFontHeight := AMedia.Height;
    FStyleFontDpi := AMedia.ResolutionDpi;
    if Fonts.SameRegistrations(FStyleFonts) then Exit;
    StopStyleFonts;
    if not Assigned(FFetchFont) then
      Fonts.LoadRegisteredFaces(
        function(const AUrl: string): TBytes
        begin
          Result := FLoadFont(FDocument, AUrl);
        end, FOpenFont, FStyleFonts);
    FreeAndNil(FStyleFonts);
    FStyleFonts := Fonts;
    Fonts := nil;
    if not Assigned(FFetchFont) then Exit;
    var FontSet := TGpCssFontFaceSet(FDocument.Fonts);
    var Count := FStyleFonts.RegisteredFaceCount;
    var Rules: TArray<TGpCssAtRule>;
    SetLength(Rules, Count);
    for var I := 0 to Count - 1 do Rules[I] := FStyleFonts.RegisteredRule(I);
    FontSet.BeginStylesheetLoad(Rules);
    if Count > 0 then
    begin
      var Worker := TGpStyleFontWorker.Create;
      FFontWorker := Worker;
      Worker.Fetch := FFetchFont(FDocument);
      Worker.OpenFont := FOpenFont;
      SetLength(Worker.Sources, Count);
      for var I := 0 to Count - 1 do Worker.Sources[I] := FStyleFonts.RegisteredSources(I);
      Worker.Loading := NotifyStyleFontsLoading;
      Worker.Completed := FinishStyleFonts;
      Worker.FontResult := ApplyStyleFont;
      FFontStart := GetTickCount64;
      Worker.StartedAt := FFontStart;
      Worker.Start;
      FFontTimer := TGpFontDisplayTimer.Create(RefreshFontDisplay);
      FFontTimer.Start;
    end;
  finally
    Fonts.Free;
  end;
end;

function TGpViewport.LayoutFontOverride: TGpPositionedFontOverride;
begin
  Result := FPositionedFontOverride;
  if (FStyleFonts = nil) or (FStyleFonts.RegisteredFaceCount = 0) then Exit;
  var Installed := FPositionedFontOverride.ValueOr(TGpTextEngine.Shared.PositionedFonts);
  Result := TGpPositionedFontOverride.Some(
    function(const AFamily: string; const ARequest: TGpFontRequest): IGpPositionedTextShaper
    begin
      Result := FStyleFonts.FindPositionedFace(AFamily, ARequest);
      if (Result = nil) and Assigned(Installed) then
        Result := Installed(AFamily, ARequest);
    end);
end;

procedure TGpViewport.Relayout;
var
  Sheets: TArray<TGpCssStyleSheet>;
  List: TGpStyleSheetList;
  I: Integer;
  SE: TGpElement;

  procedure SyncBoxOffsets(ABox: TGpBox);
  begin
    var Element := ABox.Element;
    if (ABox <> FRootBox) and (Element <> nil) and (Element <> FOverflowBody) and
      (Element <> SE) then
    begin
      ABox.ScrollLeft := Element.ScrollLeft;
      ABox.ScrollTop := Element.ScrollTop;
    end;
    for var ChildIndex := 0 to ABox.ChildCount - 1 do
      SyncBoxOffsets(ABox.Child(ChildIndex));
  end;

begin
  if FInLayout then
    Exit;
  FInLayout := True;
  try
    FLayoutCurrent := False;
    FreeAndNil(FRootBox);
    FOverflowBody := nil;
    if FDocument = nil then
      Exit;
    if Assigned(FBeforeLayout) then
      FBeforeLayout(FDocument);
    if FDocument.DocumentElement <> nil then
    begin
      List := FDocument.StyleSheets;
      SetLength(Sheets, List.Length);
      for I := 0 to High(Sheets) do
        Sheets[I] := TGpCssStyleSheet(List.Item(I));
      var Media := MediaContext;
      RefreshStyleFonts(Sheets, Media);
      Sheets := TGpLayout.WithUA(Sheets);
      TGpCss.WithPreparedCascade(Sheets, Media,
        procedure
        begin
          var Styled := TGpStyledTree.Build(FDocument.DocumentElement, Sheets, Media);
          try
            FRootBox := TGpBox.BuildRootFrom(Styled);
          finally
            Styled.Free;
          end;
        end);
      SyncViewportOverflow;
      SE := ScrollingElement;
      var Scroll := GetScroll;
      repeat
        TGpTextEngine.WithPositionedFontOverride(LayoutFontOverride,
          procedure
          begin
             TGpLayout.LayoutBlock(FRootBox, FWidthCss, 0, 0, FHeightCss, Scroll.Left, Scroll.Top, FOverflowBody);
           end, (FStyleFonts <> nil) and FStyleFonts.HasUnicodeSubsets,
           function(const ARequest: TGpFontRequest): Boolean
           begin
             Result := (FFontWorker <> nil) and FStyleFonts.BlocksText(ARequest, GetTickCount64 - FFontStart);
           end);
        if not SyncScrollMetrics then
          Break;
        SyncBoxOffsets(FRootBox);
      until False;
    end;
    FLayoutDomSerial := GpDomMutationSerial;
    FLayoutCssSerial := TGpCssMutationSerial;
    FLayoutFontSerial := TGpTextEngine.FontSerial;
    FLayoutCurrent := True;
    var Cur := GetScroll;
    SetDocumentScroll(Cur.Left, Cur.Top);
  finally
    FInLayout := False;
  end;
end;

procedure TGpViewport.EnsureLayout;
begin
  if (FDocument <> nil) and not FInLayout and
    (not FLayoutCurrent or (FLayoutDomSerial <> GpDomMutationSerial) or
     (FLayoutCssSerial <> TGpCssMutationSerial) or
     (FLayoutFontSerial <> TGpTextEngine.FontSerial)) then
    Relayout;
end;

function TGpViewport.GetRootBox: TGpBox;
begin
  EnsureLayout;
  Result := FRootBox;
end;

function TGpViewport.GetOverflowBody: TGpElement;
begin
  EnsureLayout;
  Result := FOverflowBody;
end;

type
  TMetricRec = record
    Element: TGpElement;
    ClientW, ClientH, ScrollW, ScrollH: Double;
    ScrollAxes: TGpScrollAxes;
  end;

function TGpViewport.SyncScrollMetrics: Boolean;
var
  Metrics: TList<TMetricRec>;
  SE: TGpElement;

  procedure Walk(ABox: TGpBox);
  var
    El: TGpElement;
    ClientW, ClientH, ScrollW, ScrollH: Double;
    I: Integer;
    Found: Boolean;
  begin
    if ABox = nil then
      Exit;
    El := ABox.Element;
    if El <> nil then
    begin
      var Port := ABox.ScrollportRect;
      ClientW := Port.Width;
      ClientH := Port.Height;
      var Size := ABox.ScrollSize;
      ScrollW := Size.X;
      ScrollH := Size.Y;
      var Axes := ABox.ScrollableAxes;
      Found := False;
      for I := 0 to Metrics.Count - 1 do
        if Metrics[I].Element = El then
        begin
          Found := True;
          var M := Metrics[I];
          if ClientW > M.ClientW then M.ClientW := ClientW;
          if ClientH > M.ClientH then M.ClientH := ClientH;
          if ScrollW > M.ScrollW then M.ScrollW := ScrollW;
          if ScrollH > M.ScrollH then M.ScrollH := ScrollH;
          M.ScrollAxes := M.ScrollAxes + Axes;
          Metrics[I] := M;
          Break;
        end;
      if not Found then
        Metrics.Add(Default(TMetricRec));
      if not Found then
      begin
        var M := Metrics[Metrics.Count - 1];
        M.Element := El;
        M.ClientW := ClientW;
        M.ClientH := ClientH;
        M.ScrollW := ScrollW;
        M.ScrollH := ScrollH;
        M.ScrollAxes := Axes;
        Metrics[Metrics.Count - 1] := M;
      end;
    end;
    for I := 0 to ABox.ChildCount - 1 do
      Walk(ABox.Child(I));
  end;

var
  I: Integer;
  M: TMetricRec;
begin
  Result := False;
  if (FDocument = nil) or (FRootBox = nil) then
    Exit;
  Metrics := TList<TMetricRec>.Create;
  try
    Walk(FRootBox);
    // The scrolling element's client size is the viewport (52).
    SE := ScrollingElement;
    if SE <> nil then
    begin
      var Extent := FRootBox.ScrollExtent(FOverflowBody);
      var Found := False;
      for I := 0 to Metrics.Count - 1 do
        if Metrics[I].Element = SE then
        begin
          Found := True;
          var MSE := Metrics[I];
          MSE.ClientW := FWidthCss;
          MSE.ClientH := FHeightCss;
          MSE.ScrollW := Max(FWidthCss, Extent.X);
          MSE.ScrollH := Max(FHeightCss, Extent.Y);
          MSE.ScrollAxes := [gpScrollHorizontal, gpScrollVertical];
          Metrics[I] := MSE;
        end;
      if not Found then
      begin
        M.Element := SE;
        M.ClientW := FWidthCss;
        M.ClientH := FHeightCss;
        M.ScrollW := Max(FWidthCss, Extent.X);
        M.ScrollH := Max(FHeightCss, Extent.Y);
        M.ScrollAxes := [gpScrollHorizontal, gpScrollVertical];
        Metrics.Add(M);
      end;
    end;
    for I := 0 to Metrics.Count - 1 do
    begin
      M := Metrics[I];
      if GpSetElementScrollMetrics(M.Element, M.ClientW, M.ClientH, M.ScrollW, M.ScrollH,
        gpScrollHorizontal in M.ScrollAxes, gpScrollVertical in M.ScrollAxes, M.Element <> SE) then
        Result := True;
    end;
  finally
    Metrics.Free;
  end;
end;

{ ---- resize / zoom / dpi ---- }

procedure TGpViewport.FireResizeEvent;
var
  Ev: TGpEvent;
begin
  if FDocument = nil then
    Exit;
  Ev := TGpEvent.Create('resize', False, False, False);
  try
    FDocument.WindowTarget.DispatchEvent(Ev);
  finally
    Ev.Free;
  end;
end;

procedure TGpViewport.Resize(AWidthCss, AHeightCss: Double);
begin
  if (AWidthCss = FWidthCss) and (AHeightCss = FHeightCss) then
    Exit;
  FWidthCss := AWidthCss;
  FHeightCss := AHeightCss;
  if FDocument <> nil then
  begin
    Relayout;
    FireResizeEvent;
  end;
end;

procedure TGpViewport.SetZoom(AValue: Double);
var
  Ratio: Double;
begin
  if (AValue <= 0) or (AValue = FZoom) then
    Exit;
  Ratio := FZoom / AValue;
  FWidthCss := FWidthCss * Ratio;
  FHeightCss := FHeightCss * Ratio;
  FZoom := AValue;
  if FDocument <> nil then
  begin
    Relayout;
    FireResizeEvent;
  end;
end;

procedure TGpViewport.SetZoomValue(const AValue: Double);
begin
  SetZoom(AValue);
end;

procedure TGpViewport.SetDpi(const AValue: TGpDpi);
begin
  if AValue.Value = FDpi.Value then
    Exit;
  FDpi := AValue;
  if FDocument <> nil then
  begin
    Relayout;
    FireResizeEvent;
  end;
end;

procedure TGpViewport.SetDpiValue(const AValue: TGpDpi);
begin
  SetDpi(AValue);
end;

{ ---- scrolling ---- }

function TGpViewport.GetScroll: TGpScroll;
var
  SE: TGpElement;
begin
  SE := ScrollingElement;
  if SE <> nil then
    Result := TGpScroll.Create(SE.ScrollLeft, SE.ScrollTop)
  else
    Result := FScrollPos;
end;

procedure TGpViewport.SetScroll(const AValue: TGpScroll);
begin
  ScrollTo(AValue.Left, AValue.Top);
end;

procedure TGpViewport.FireScrollEventOn(AElement: TGpElement; ABubbles: Boolean);
var
  Ev: TGpEvent;
begin
  if AElement = nil then
    Exit;
  Ev := TGpEvent.Create('scroll', ABubbles, False, False);
  try
    AElement.DispatchEvent(Ev);
  finally
    Ev.Free;
  end;
end;

function TGpViewport.ScrollLimit: TGpScroll;
begin
  EnsureLayout;
  Result := Default(TGpScroll);
  var SE := ScrollingElement;
  if SE <> nil then
    Result := TGpScroll.Create(SE.ScrollLeftMax, SE.ScrollTopMax);
end;

function TGpViewport.SetDocumentScroll(AX, AY: Double): Boolean;
var
  SE: TGpElement;
  Next: TGpScroll;
  Limit: TGpScroll;
begin
  EnsureLayout;
  SE := ScrollingElement;
  Next := TGpScroll.Create(Max(AX, 0), Max(AY, 0));
  if SE <> nil then
  begin
    Limit := ScrollLimit;
    Next.Left := Min(Next.Left, Limit.Left);
    Next.Top := Min(Next.Top, Limit.Top);
  end;
  Result := Next <> GetScroll;
  if not Result then
    Exit;
  FScrollPos := Next;
  if (FRootBox <> nil) and FRootBox.HasScrollDependentPosition then
    TGpLayout.LayoutBlock(FRootBox, FWidthCss, 0, 0, FHeightCss, Next.Left, Next.Top, FOverflowBody);
  var ScrollEvent := FOnScroll;
  if SE <> nil then
  begin
    // Extra mutations from invalidation hooks must still leave layout stale.
    var Serial := GpDomMutationSerial;
    var ScrollChanges := Ord(Next.Left <> SE.ScrollLeft) + Ord(Next.Top <> SE.ScrollTop);
    SE.ScrollLeft := Next.Left;
    SE.ScrollTop := Next.Top;
    if (FLayoutDomSerial = Serial) and (GpDomMutationSerial = Serial + UInt64(ScrollChanges)) then
      FLayoutDomSerial := GpDomMutationSerial;
    FireScrollEventOn(SE);
  end;
  if Assigned(ScrollEvent) then
    ScrollEvent();
end;

procedure TGpViewport.ScrollTo(AX, AY: Double);
begin
  SetDocumentScroll(AX, AY);
end;

procedure TGpViewport.ScrollBy(ADx, ADy: Double);
var
  Cur: TGpScroll;
begin
  Cur := GetScroll;
  ScrollTo(Cur.Left + ADx, Cur.Top + ADy);
end;

function TGpViewport.ScrollByUser(ADx, ADy: Double): Boolean;
begin
  EnsureLayout;
  if ScrollingElement = nil then
    Exit(False);
  if (FOverflow[gpScrollHorizontal] = 'hidden') or (FOverflow[gpScrollHorizontal] = 'clip') then
    ADx := 0;
  if (FOverflow[gpScrollVertical] = 'hidden') or (FOverflow[gpScrollVertical] = 'clip') then
    ADy := 0;
  var Cur := GetScroll;
  Result := SetDocumentScroll(Cur.Left + ADx, Cur.Top + ADy);
end;

function TGpViewport.WheelScrollTarget(AX, AY, ADx, ADy: Double; AViewportOnly: Boolean;
  out AScroll: TGpScroll): TGpElement;
var
  Box: TGpBox;
  Element, SE: TGpElement;

  function AllowsWheel(const AOverflow: string): Boolean;
  begin
    Result := (AOverflow = 'auto') or (AOverflow = 'scroll');
  end;

  function CanMove(AElement: TGpElement; ACanX, ACanY: Boolean): Boolean;
  begin
    var Cur := TGpScroll.Create(AElement.ScrollLeft, AElement.ScrollTop);
    AScroll := Cur;
    if ACanX and (ADx <> 0) then
      AScroll.Left := EnsureRange(Cur.Left + ADx, 0, AElement.ScrollLeftMax);
    if ACanY and (ADy <> 0) then
      AScroll.Top := EnsureRange(Cur.Top + ADy, 0, AElement.ScrollTopMax);
    Result := AScroll <> Cur;
  end;

begin
  EnsureLayout;
  Result := nil;
  AScroll := Default(TGpScroll);
  SE := ScrollingElement;
  if not AViewportOnly then
  begin
    Box := HitTest(AX, AY);
    while (Box <> nil) and (Box <> FRootBox) do
    begin
      Element := Box.Element;
      if (Element <> nil) and (Element <> SE) and (Element <> FOverflowBody) and
        CanMove(Element, AllowsWheel(Box.OverflowFor(gpScrollHorizontal)),
          AllowsWheel(Box.OverflowFor(gpScrollVertical))) then
        Exit(Element);
      Box := Box.ParentBox;
    end;
  end;
  if (SE <> nil) and
    CanMove(SE, AllowsWheel(FOverflow[gpScrollHorizontal]) or (FOverflow[gpScrollHorizontal] = 'visible'),
      AllowsWheel(FOverflow[gpScrollVertical]) or (FOverflow[gpScrollVertical] = 'visible')) then
    Result := SE;
end;

function TGpViewport.Scrollbar(AAxis: TGpScrollAxis; out ABar: TGpScrollbarGeometry): Boolean;
const
  Thickness = 15;
var
  Limits, Cur: TGpScroll;
  HasHorizontal, HasVertical: Boolean;
  TrackLength, ClientLength, ThumbLength, Offset, ThumbStart: Double;

  function Visible(AOrientation: TGpScrollAxis; AMax: Double): Boolean;
  begin
    Result := (FOverflow[AOrientation] = 'scroll') or
      ((FOverflow[AOrientation] <> 'hidden') and (FOverflow[AOrientation] <> 'clip') and (AMax > 0));
  end;

begin
  EnsureLayout;
  ABar := Default(TGpScrollbarGeometry);
  Result := False;
  if (FRootBox = nil) or (FWidthCss <= 0) or (FHeightCss <= 0) then
    Exit;
  Limits := ScrollLimit;
  Cur := GetScroll;
  HasHorizontal := Visible(gpScrollHorizontal, Limits.Left);
  HasVertical := Visible(gpScrollVertical, Limits.Top);
  if AAxis = gpScrollVertical then
  begin
    if not HasVertical then
      Exit;
    ClientLength := FHeightCss;
    TrackLength := ClientLength - Ord(HasHorizontal) * Thickness;
    ABar.MaxOffset := Limits.Top;
    Offset := Cur.Top;
  end
  else
  begin
    if not HasHorizontal then
      Exit;
    ClientLength := FWidthCss;
    TrackLength := ClientLength - Ord(HasVertical) * Thickness;
    ABar.MaxOffset := Limits.Left;
    Offset := Cur.Left;
  end;
  if TrackLength <= 0 then
    Exit;
  ThumbLength := Min(TrackLength, Max(Thickness, TrackLength * ClientLength / (ClientLength + ABar.MaxOffset)));
  ThumbStart := 0;
  if ABar.MaxOffset > 0 then
    ThumbStart := (TrackLength - ThumbLength) * EnsureRange(Offset / ABar.MaxOffset, 0, 1);
  if AAxis = gpScrollVertical then
  begin
    ABar.Track := TGpRectF.Create(Max(0, FWidthCss - Thickness), 0, Min(FWidthCss, Thickness), TrackLength);
    ABar.Thumb := TGpRectF.Create(ABar.Track.Left, ThumbStart, ABar.Track.Width, ThumbLength);
  end
  else
  begin
    ABar.Track := TGpRectF.Create(0, Max(0, FHeightCss - Thickness), TrackLength, Min(FHeightCss, Thickness));
    ABar.Thumb := TGpRectF.Create(ThumbStart, ABar.Track.Top, ThumbLength, ABar.Track.Height);
  end;
  Result := True;
end;

function TGpViewport.SetContainerScroll(AElement: TGpElement; AX, AY: Double): Boolean;
var
  NL, NT: Double;
begin
  NL := EnsureRange(AX, 0, AElement.ScrollLeftMax);
  NT := EnsureRange(AY, 0, AElement.ScrollTopMax);
  Result := (NL <> AElement.ScrollLeft) or (NT <> AElement.ScrollTop);
  if not Result then
    Exit;
  AElement.ScrollLeft := NL;
  AElement.ScrollTop := NT;
  var ScrollEvent := FOnScroll;
  if AElement.OwnerDocument = FDocument then
    Relayout;
  FireScrollEventOn(AElement, False);
  if Assigned(ScrollEvent) then
    ScrollEvent();
end;

function TGpViewport.ScrollContainerTo(AElement: TGpElement; AX, AY: Double): Boolean;
begin
  Result := AElement <> nil;
  if Result then
    SetContainerScroll(AElement, AX, AY);
end;

procedure TGpViewport.ScrollElementIntoView(AElement: TGpElement; AAlignToTop: Boolean);
var
  Found: Boolean;
  R: TGpRectF;
  Cur: TGpScroll;
begin
  if AElement = nil then
    Exit;
  EnsureLayout;
  R := UnionRectFor(AElement, Default(TGpScroll), Found);
  if not Found then
    Exit;
  Cur := GetScroll;
  if AAlignToTop then
    ScrollTo(Cur.Left, R.Top)
  else
    ScrollTo(Cur.Left, R.Bottom - FHeightCss);
end;

{ ---- hit testing ---- }

function TGpViewport.HitBoxAt(ABox: TGpBox; AX, AY: Double; const AScroll: TGpScroll;
  const ABlockedBy: TArray<TGpBox>; ATextOffset: PInteger): TGpBox;
var
  I: Integer;
  Hit: TGpBox;
begin
  Result := nil;
  if (ABox = nil) or (ABox.Kind = gpBoxNone) then
    Exit;
  if ABox.IsSvgMarkerTemplate or ABox.IsSvgMarkerInstance then
    Exit;
  var SvgViewport := IsSvgViewportElement(ABox.Element) or ABox.SvgUseViewport;
  var SvgUse := False;
  var ForeignObject := False;
  if (ABox.Kind = gpBoxSvgShape) and not SvgViewport then
  begin
    var Tag := LowerCase(ABox.Element.LocalName);
    SvgUse := (Tag = 'use') or (Tag = 'image');
    ForeignObject := Tag = 'foreignobject';
    if not SvgUse and not ABox.IsSvgTextRun and not IsSvgTextContainer(ABox.Element) and
      (Tag <> 'g') and (Tag <> 'a') and (Tag <> 'switch') and
      (Length(ABox.SvgContours) = 0) then
      Exit;
  end;
  var Scroll := AScroll;
  if ABox.StartsViewportFixed then
    Scroll := Default(TGpScroll);
  var ChildClips := ABlockedBy;
  if ABox.Kind in [gpBoxAbsolute, gpBoxFixed] then
  begin
    var Count := Length(ChildClips);
    while (Count > 0) and not ABox.IsClippedBy(ChildClips[Count - 1]) do
      Dec(Count);
    if Count < Length(ChildClips) then
      ChildClips := Copy(ChildClips, 0, Count);
  end;
  var Blocked := Length(ChildClips) > 0;
  var P := TGpPointF.Create(AX + Scroll.Left, AY + Scroll.Top);
  var Matrix, Inverse: TGpMatrix;
  if ABox.CssTransform(Matrix) then
  begin
    if not Matrix.TryInverse(Inverse) then Exit;
    P := Inverse.TransformPoint(P);
    AX := P.X - Scroll.Left;
    AY := P.Y - Scroll.Top;
  end;
  if not ABox.IsSvgTextRun and ((ABox.Kind = gpBoxSvgShape) or SvgViewport) then
  begin
    var PathClip := TGpSvgClipping.Resolve(ABox);
    if (PathClip <> nil) and not PathClip.Contains(P) then
      Exit;
  end;
  var Inside := ABox.Rect.Contains(P.X, P.Y);
  if (ABox.Kind = gpBoxSvgShape) and not SvgViewport then
    Inside := ABox.SvgContains(P)
  else if SvgViewport then
  begin
    var Clip := ABox.SvgClip;
    Clip.Axes := [gpScrollHorizontal, gpScrollVertical];
    if ABox.SvgOuterViewport then
    begin
      var ToLocal: TGpMatrix;
      Inside := ABox.SvgBoxTransform.TryInverse(ToLocal);
      if Inside then
      begin
        var Local := ToLocal.TransformPoint(P);
        Inside := ABox.Rect.Contains(Local.X, Local.Y);
      end;
    end
    else
      Inside := Clip.Contains(P);
    var Events := LowerCase(ABox.Style.GetPropertyValue('pointer-events'));
    Inside := Inside and (Events <> 'none') and
      (not ((Events = 'auto') or Events.StartsWith('visible')) or
       SameText(ABox.Style.GetPropertyValue('visibility'), 'visible'));
  end;
  if not SvgViewport and (Length(ABox.BoxFragments) > 0) then
  begin
    Inside := False;
    for var Fragment in ABox.BoxFragments do
      if Fragment.Rect.Contains(AX + Scroll.Left, AY + Scroll.Top) then
      begin
        Inside := True;
        Break;
      end;
  end;
  if SvgViewport or ((ABox <> FRootBox) and ((FOverflowBody = nil) or (ABox.Element <> FOverflowBody))) then
  begin
    var Axes := ABox.OverflowClipAxes;
    if Axes <> [] then
    begin
      var Port := ABox.ScrollportRect;
      if (SvgViewport and not ABox.SvgClip.Contains(P)) or
        (not SvgViewport and (((gpScrollHorizontal in Axes) and ((P.X < Port.Left) or (P.X >= Port.Right))) or
         ((gpScrollVertical in Axes) and ((P.Y < Port.Top) or (P.Y >= Port.Bottom))))) then
        ChildClips := ChildClips + [ABox];
    end;
  end;
  if ForeignObject then
  begin
    if not Blocked and (ABox.ChildCount > 0) and ABox.SvgClip.Contains(P) then
    begin
      var Local := ABox.SvgClip.ToLocal.TransformPoint(P);
      Hit := HitBoxAt(ABox.Child(0), Local.X, Local.Y, Default(TGpScroll), ChildClips, ATextOffset);
      if (Hit <> nil) and ((Hit.Element <> nil) or
        ((ATextOffset <> nil) and (ATextOffset^ >= 0))) then
        Exit(Hit);
    end;
  end
  else if not SvgViewport or not ABox.SvgClipRect.IsEmpty then
    for I := ABox.ChildCount - 1 downto 0 do
    begin
      Hit := HitBoxAt(ABox.Child(I), AX, AY, Scroll, ChildClips, ATextOffset);
      if Hit <> nil then
      begin
        if SvgUse then
        begin
          if ATextOffset <> nil then ATextOffset^ := -1;
          Exit(ABox);
        end;
        Exit(Hit);
      end;
    end;
  if not Blocked and (ATextOffset <> nil) and ABox.IsSvgTextRun then
  begin
    if ABox.SvgTextOffset(P, ATextOffset^) then Result := ABox;
    Exit;
  end;
  if Inside and not Blocked and not ABox.SvgUseViewport then
  begin
    if (ATextOffset <> nil) and (ABox.Kind = gpBoxInlineText) then
    begin
      if not (ABox.SourceNode is TGpCharacterData) or
        SameText(ABox.Style.GetPropertyValue('visibility'), 'hidden') then Exit;
      for I := 0 to ABox.TextFragmentCount - 1 do
      begin
        var Fragment := ABox.TextFragment(I);
        if Fragment.Rect.Contains(P.X, P.Y) then
        begin
          ATextOffset^ := Fragment.OffsetAt(P.X, InlineFontRequest(ABox.Style));
          Break;
        end;
      end;
      if ATextOffset^ < 0 then Exit;
    end;
    Result := ABox;
  end;
end;

function TGpViewport.HitTest(AX, AY: Double): TGpBox;
begin
  EnsureLayout;
  Result := nil;
  if (FRootBox = nil) or (AX < 0) or (AY < 0) or (AX >= FWidthCss) or (AY >= FHeightCss) then
    Exit;
  Result := HitBoxAt(FRootBox, AX, AY, GetScroll);
end;

function TGpViewport.TextOffsetFromPoint(AX, AY: Double; out AOffset: Integer): TGpNode;
begin
  EnsureLayout;
  AOffset := -1;
  Result := nil;
  if (FRootBox = nil) or (AX < 0) or (AY < 0) or (AX >= FWidthCss) or (AY >= FHeightCss) then
    Exit;
  var Box := HitBoxAt(FRootBox, AX, AY, GetScroll, nil, @AOffset);
  if (Box <> nil) and (AOffset >= 0) and (Box.SourceNode is TGpCharacterData) then
  begin
    Result := Box.SourceNode;
    AOffset := Min(AOffset, TGpCharacterData(Result).Length);
  end;
  if Result = nil then
    AOffset := -1;
end;

function TGpViewport.ElementFromPoint(AX, AY: Double): TGpElement;
var
  B: TGpBox;
begin
  B := HitTest(AX, AY);
  if B <> nil then
    Result := EffectiveBoxElement(B)
  else
    Result := nil;
end;

function TGpViewport.ElementsFromPoint(AX, AY: Double): TArray<TGpElement>;
var
  B: TGpBox;
  El: TGpElement;
  I: Integer;
  Seen: Boolean;
begin
  Result := nil;
  B := HitTest(AX, AY);
  while B <> nil do
  begin
    El := EffectiveBoxElement(B);
    if El <> nil then
    begin
      Seen := False;
      for I := 0 to High(Result) do
        if Result[I] = El then
          Seen := True;
      if not Seen then
      begin
        SetLength(Result, Length(Result) + 1);
        Result[High(Result)] := El;
      end;
    end;
    B := B.ParentBox;
  end;
end;

procedure UnionBoxRects(ABox: TGpBox; AElement: TGpElement;
  var AUnion: TGpRectF; var AFound: Boolean; const AScroll: TGpScroll);
var
  I: Integer;
  R: TGpRectF;
  C: TGpBox;
begin
  if ABox = nil then
    Exit;
  var Scroll := AScroll;
  if ABox.StartsViewportFixed then
    Scroll := Default(TGpScroll);
  if EffectiveBoxElement(ABox) = AElement then
  begin
    R := ABox.Rect.Offset(-Scroll.Left, -Scroll.Top);
    if not AFound then
    begin
      AUnion := R;
      AFound := True;
    end
    else
    begin
      if R.Left < AUnion.Left then AUnion.Left := R.Left;
      if R.Top < AUnion.Top then AUnion.Top := R.Top;
      if R.Right > AUnion.Right then AUnion.Width := R.Right - AUnion.Left;
      if R.Bottom > AUnion.Bottom then AUnion.Height := R.Bottom - AUnion.Top;
    end;
  end;
  for I := 0 to ABox.ChildCount - 1 do
  begin
    C := ABox.Child(I);
    UnionBoxRects(C, AElement, AUnion, AFound, Scroll);
  end;
end;

function TGpViewport.UnionRectFor(AElement: TGpElement; const AScroll: TGpScroll; out AFound: Boolean): TGpRectF;
begin
  Result := TGpRectF.Create(0, 0, 0, 0);
  AFound := False;
  if (AElement = nil) or (FRootBox = nil) then
    Exit;
  UnionBoxRects(FRootBox, AElement, Result, AFound, AScroll);
end;

function TGpViewport.BoundingRectFor(AElement: TGpElement): TGpRectF;
var
  Found: Boolean;
begin
  EnsureLayout;
  Result := UnionRectFor(AElement, GetScroll, Found);
end;

function TGpViewport.BoxRectInViewport(ABox: TGpBox; const ARect: TGpRectF): TGpRectF;
begin
  if ABox.IsFixedToViewport then
    Exit(ARect);
  var Scroll := GetScroll;
  Result := ARect.Offset(-Scroll.Left, -Scroll.Top);
end;

function TGpViewport.DispatchPointerAt(const AType: string; AX, AY: Double;
  AButton: Integer): Boolean;
var
  El: TGpElement;
begin
  Result := False;
  El := ElementFromPoint(AX, AY);
  if El = nil then
    Exit;
  Result := GpDispatchMouseEvent(El, AType, AButton, AX, AY);
end;

// ---- W6 implementations ----

constructor TGpBarProp.Create(AVisible: Boolean = True);
begin
  inherited Create;
  FVisible := AVisible;
end;

constructor TGpScreen.Create;
begin
  inherited Create;
  FWidth := 1920;
  FHeight := 1080;
  FAvailWidth := 1920;
  FAvailHeight := 1040;
  FColorDepth := 24;
  FPixelDepth := 24;
  FOrientation := TGpScreenOrientation.Create;
end;

destructor TGpScreen.Destroy;
begin
  FOrientation.Free;
  inherited Destroy;
end;

constructor TGpScreenOrientation.Create;
begin
  inherited Create;
  FType_ := 'landscape-primary';
end;

function TGpScreenOrientation.Lock(const AOrientation: string): Boolean;
begin
  // Desktop build: no OS orientation lock (W7); report unsupported.
  Result := False;
end;

procedure TGpScreenOrientation.Unlock;
begin
  // Desktop build: no orientation lock is ever held (W7); no-op.
end;

constructor TGpVisualViewport.Create;
begin
  inherited Create;
  FWidth := 1024;
  FHeight := 768;
  FScale := 1;
end;

constructor TGpResizeObserver.Create(const ACallback: TProc);
begin
  inherited Create;
  FCallback := ACallback;
end;

procedure TGpResizeObserver.Observe(ATarget: TGpElement; const AOptions: string = '');
begin
  // AOptions (box / contentVisibilityAuto) is staged: registration only.
  if (ATarget = nil) or IsObserving(ATarget) then
    Exit;
  FTargets := FTargets + [ATarget];
end;

procedure TGpResizeObserver.Unobserve(ATarget: TGpElement);
var
  I: Integer;
begin
  for I := High(FTargets) downto 0 do
    if FTargets[I] = ATarget then
    begin
      Delete(FTargets, I, 1);
      Exit;
    end;
end;

procedure TGpResizeObserver.Disconnect;
begin
  FTargets := nil;
end;

function TGpResizeObserver.IsObserving(ATarget: TGpElement): Boolean;
begin
  Result := False;
  for var T in FTargets do
    if T = ATarget then
      Exit(True);
end;

constructor TGpIntersectionObserverEntry.Create(const ATime: Double;
  const ARootBounds, ABoundingClientRect, AIntersectionRect: TGpDOMRectReadOnly;
  const AIsIntersecting: Boolean; const AIntersectionRatio: Double;
  const ATarget: TGpElement);
begin
  inherited Create;
  FTime := ATime;
  FRootBounds := ARootBounds;
  FBoundingClientRect := ABoundingClientRect;
  FIntersectionRect := AIntersectionRect;
  FIsIntersecting := AIsIntersecting;
  FIntersectionRatio := AIntersectionRatio;
  FTarget := ATarget;
end;

destructor TGpIntersectionObserverEntry.Destroy;
begin
  FRootBounds.Free;
  FBoundingClientRect.Free;
  FIntersectionRect.Free;
  inherited Destroy;
end;

constructor TGpIntersectionObserver.Create;
begin
  inherited Create;
end;

destructor TGpIntersectionObserver.Destroy;
var
  R: TGpIntersectionObserverEntry;
begin
  for R in FRecords do
    R.Free;
  inherited Destroy;
end;

procedure TGpIntersectionObserver.Observe(ATarget: TGpElement);
begin
  if (ATarget = nil) or IsObserving(ATarget) then
    Exit;
  FTargets := FTargets + [ATarget];
end;

procedure TGpIntersectionObserver.Unobserve(ATarget: TGpElement);
var
  I: Integer;
begin
  for I := High(FTargets) downto 0 do
    if FTargets[I] = ATarget then
    begin
      Delete(FTargets, I, 1);
      Exit;
    end;
end;

procedure TGpIntersectionObserver.Disconnect;
var
  R: TGpIntersectionObserverEntry;
begin
  FTargets := nil;
  for R in FRecords do
    R.Free;
  FRecords := nil;
end;

function TGpIntersectionObserver.IsObserving(ATarget: TGpElement): Boolean;
begin
  Result := False;
  for var T in FTargets do
    if T = ATarget then
      Exit(True);
end;

function TGpIntersectionObserver.TakeRecords: TArray<TGpIntersectionObserverEntry>;
begin
  Result := FRecords;
  FRecords := nil;
end;

constructor TGpResizeObserverEntry.Create(const ATarget: TGpElement;
  const AContentRect: TGpDOMRectReadOnly);
begin
  inherited Create;
  FTarget := ATarget;
  FContentRect := AContentRect;
end;

destructor TGpResizeObserverEntry.Destroy;
begin
  FContentRect.Free;
  inherited Destroy;
end;

constructor TGpResizeObserverSize.Create(const AInlineSize, ABlockSize: Double);
begin
  inherited Create;
  FInlineSize := AInlineSize;
  FBlockSize := ABlockSize;
end;

constructor TGpScreenLuminance.Create(const AMin, AMax, AMaxAverage: Double);
begin
  inherited Create;
  FMin := AMin;
  FMax := AMax;
  FMaxAverage := AMaxAverage;
end;

end.
