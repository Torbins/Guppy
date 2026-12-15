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
// Staged: scrollbar geometry (overlay only), pixel snapping of metrics,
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
  System.SysUtils, System.Math, System.Generics.Collections,
  Gp.Base, Gp.Types, Gp.Dom, Gp.Css, Gp.Layout, Gp.Events;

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
    function GetScroll: TGpScroll;
    procedure SetScroll(const AValue: TGpScroll);
    procedure SetZoomValue(const AValue: Double);
    procedure SetDpiValue(const AValue: TGpDpi);
    function ScrollingElement: TGpElement;
    function MediaContext: TGpMediaContext;
    procedure InstallHooks;
    procedure ClearHooks;
    procedure SyncScrollMetrics;
    procedure FireResizeEvent;
    procedure FireScrollEventOn(AElement: TGpElement);
    function HitBoxAt(ABox: TGpBox; AX, AY: Double): TGpBox;
    function UnionRectFor(AElement: TGpElement; out AFound: Boolean): TGpRectF;
  public
    constructor Create(AWidthCss: Double = 1024; AHeightCss: Double = 768);
    destructor Destroy; override;
    { Attaches to a document: installs DOM hooks (scrollIntoView,
      elementFromPoint(s)), seeds scroll from the scrolling element,
      and lays out. Detach (or destroy) clears hooks and frees the
      box tree. }
    procedure AttachToDocument(ADocument: TGpDocument);
    procedure DetachDocument;
    { Rebuilds styled/box tree + layout at the current viewport size
      and re-syncs scroll metrics. }
    procedure Relayout;
    { Changes the CSS viewport size, relayouts, fires resize. }
    procedure Resize(AWidthCss, AHeightCss: Double);
    procedure SetZoom(AValue: Double);
    procedure SetDpi(const AValue: TGpDpi);
    { Document scroll, clamped to the scrollable range; fires scroll
      on the scrolling element when the position changes. }
    procedure ScrollTo(AX, AY: Double);
    procedure ScrollBy(ADx, ADy: Double);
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
    { Hit-tests and dispatches a trusted mouse event at a viewport
      point (the embedder input loop hook, 53). }
    function DispatchPointerAt(const AType: string; AX, AY: Double; AButton: Integer = 0): Boolean;
    property Document: TGpDocument read FDocument;
    property RootBox: TGpBox read FRootBox;
    property WidthCss: Double read FWidthCss;
    property HeightCss: Double read FHeightCss;
    property Dpi: TGpDpi read FDpi write SetDpiValue;
    property Zoom: Double read FZoom write SetZoomValue;
    property Scroll: TGpScroll read GetScroll write SetScroll;
  end;

implementation

{ ---- small records ---- }

class function TGpScroll.Create(const ALeft, ATop: Double): TGpScroll;
begin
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
  inherited Create;
  FWidthCss := AWidthCss;
  FHeightCss := AHeightCss;
  FDpi := TGpDpi.Create(96);
  FZoom := 1;
  FScrollPos := TGpScroll.Create(0, 0);
end;

destructor TGpViewport.Destroy;
begin
  DetachDocument;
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
end;

procedure TGpViewport.ClearHooks;
begin
  if FDocument <> nil then
    GpSetDocumentViewportHooks(FDocument, nil, nil, nil);
end;

procedure TGpViewport.AttachToDocument(ADocument: TGpDocument);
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
  Relayout;
end;

procedure TGpViewport.DetachDocument;
begin
  ClearHooks;
  FDocument := nil;
  FreeAndNil(FRootBox);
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

function BoxStyleValue(ABox: TGpBox; const AProp: string): string;
begin
  Result := '';
  if ABox <> nil then
    Result := Trim(ABox.Style.GetPropertyValue(AProp));
end;

function BoxStylePx(ABox: TGpBox; const AProp: string): Double;
var
  V: string;
  D: Extended;
  Code: Integer;
begin
  Result := 0;
  V := Trim(BoxStyleValue(ABox, AProp));
  if V = '' then
    Exit;
  if V.EndsWith('px') then
    V := Trim(Copy(V, 1, Length(V) - 2));
  Val(V, D, Code);
  if Code > Length(V) then
    Result := 0
  else if D > 0 then
    Result := Double(D);
end;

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

procedure TGpViewport.Relayout;
var
  Sheets: TArray<TGpCssStyleSheet>;
  List: TGpStyleSheetList;
  Styled: TGpStyledTree;
  Box: TGpBox;
  I: Integer;
begin
  FreeAndNil(FRootBox);
  if (FDocument = nil) or (FDocument.DocumentElement = nil) then
    Exit;
  Sheets := nil;
  List := FDocument.StyleSheets;
  for I := 0 to List.Length - 1 do
  begin
    SetLength(Sheets, Length(Sheets) + 1);
    Sheets[High(Sheets)] := TGpCssStyleSheet(List.Item(I));
  end;
  Sheets := TGpLayout.WithUA(Sheets);
  Styled := TGpStyledTree.Build(FDocument.DocumentElement, Sheets, MediaContext);
  try
    Box := TGpBox.BuildRootFrom(Styled);
  finally
    Styled.Free;
  end;
  FRootBox := Box;
  TGpLayout.LayoutBlock(FRootBox, FWidthCss, 0, 0);
  SyncScrollMetrics;
  // Re-clamp the scroll position into the new range (fires scroll on
  // change via ScrollTo).
  var Cur := GetScroll;
  ScrollTo(Cur.Left, Cur.Top);
end;

procedure ExtentOf(ABox: TGpBox; var AMaxRight, AMaxBottom: Double);
var
  I: Integer;
  C: TGpBox;
begin
  if ABox = nil then
    Exit;
  if ABox.Rect.Right > AMaxRight then
    AMaxRight := ABox.Rect.Right;
  if ABox.Rect.Bottom > AMaxBottom then
    AMaxBottom := ABox.Rect.Bottom;
  for I := 0 to ABox.ChildCount - 1 do
  begin
    C := ABox.Child(I);
    ExtentOf(C, AMaxRight, AMaxBottom);
  end;
end;

type
  TMetricRec = record
    Element: TGpElement;
    ClientW, ClientH, ScrollW, ScrollH: Double;
  end;

procedure TGpViewport.SyncScrollMetrics;
var
  Metrics: TList<TMetricRec>;
  SE: TGpElement;

  procedure Walk(ABox: TGpBox);
  var
    El: TGpElement;
    BL, BR, BT, BB, PL, PR, PT, PB: Double;
    ClientW, ClientH, ScrollW, ScrollH, ExtR, ExtB: Double;
    I: Integer;
    Found: Boolean;
  begin
    if ABox = nil then
      Exit;
    El := ABox.Element;
    if El <> nil then
    begin
      BL := BoxStylePx(ABox, 'border-left-width');
      BR := BoxStylePx(ABox, 'border-right-width');
      BT := BoxStylePx(ABox, 'border-top-width');
      BB := BoxStylePx(ABox, 'border-bottom-width');
      PL := BoxStylePx(ABox, 'padding-left');
      PR := BoxStylePx(ABox, 'padding-right');
      PT := BoxStylePx(ABox, 'padding-top');
      PB := BoxStylePx(ABox, 'padding-bottom');
      ClientW := ABox.Rect.Width - BL - BR;
      ClientH := ABox.Rect.Height - BT - BB;
      if ClientW < 0 then ClientW := 0;
      if ClientH < 0 then ClientH := 0;
      ExtR := ABox.Rect.Right;
      ExtB := ABox.Rect.Bottom;
      ExtentOf(ABox, ExtR, ExtB);
      // Unscrolled content extent from the padding edge (children are
      // shifted by -scroll at layout, 37.g): staged approximation.
      var ExtentW := (ExtR + ABox.ScrollLeft) - (ABox.Rect.Left + BL + PL);
      var ExtentH := (ExtB + ABox.ScrollTop) - (ABox.Rect.Top + BT + PT);
      ScrollW := ClientW;
      if PL + ExtentW + PR > ScrollW then
        ScrollW := PL + ExtentW + PR;
      ScrollH := ClientH;
      if PT + ExtentH + PB > ScrollH then
        ScrollH := PT + ExtentH + PB;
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
  if (FDocument = nil) or (FRootBox = nil) then
    Exit;
  Metrics := TList<TMetricRec>.Create;
  try
    Walk(FRootBox);
    // The scrolling element's client size is the viewport (52).
    SE := ScrollingElement;
    if SE <> nil then
    begin
      var ExtR: Double := FRootBox.Rect.Right;
      var ExtB: Double := FRootBox.Rect.Bottom;
      ExtentOf(FRootBox, ExtR, ExtB);
      var Found := False;
      for I := 0 to Metrics.Count - 1 do
        if Metrics[I].Element = SE then
        begin
          Found := True;
          var MSE := Metrics[I];
          MSE.ClientW := FWidthCss;
          MSE.ClientH := FHeightCss;
          if ExtR > MSE.ScrollW then
            MSE.ScrollW := ExtR;
          if ExtB > MSE.ScrollH then
            MSE.ScrollH := ExtB;
          Metrics[I] := MSE;
        end;
      if not Found then
      begin
        M.Element := SE;
        M.ClientW := FWidthCss;
        M.ClientH := FHeightCss;
        M.ScrollW := Max(FWidthCss, ExtR);
        M.ScrollH := Max(FHeightCss, ExtB);
        Metrics.Add(M);
      end;
    end;
    for I := 0 to Metrics.Count - 1 do
    begin
      M := Metrics[I];
      GpSetElementScrollMetrics(M.Element, M.ClientW, M.ClientH, M.ScrollW, M.ScrollH);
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

procedure TGpViewport.FireScrollEventOn(AElement: TGpElement);
var
  Ev: TGpEvent;
begin
  if AElement = nil then
    Exit;
  Ev := TGpEvent.Create('scroll', True, False, False);
  try
    AElement.DispatchEvent(Ev);
  finally
    Ev.Free;
  end;
end;

procedure TGpViewport.ScrollTo(AX, AY: Double);
var
  SE: TGpElement;
  MaxL, MaxT, NL, NT: Double;
  Cur: TGpScroll;
begin
  SE := ScrollingElement;
  Cur := GetScroll;
  NL := AX;
  NT := AY;
  if NL < 0 then NL := 0;
  if NT < 0 then NT := 0;
  if SE <> nil then
  begin
    MaxL := SE.ScrollLeftMax;
    MaxT := SE.ScrollTopMax;
    if NL > MaxL then NL := MaxL;
    if NT > MaxT then NT := MaxT;
  end;
  if (NL = Cur.Left) and (NT = Cur.Top) then
    Exit;
  FScrollPos := TGpScroll.Create(NL, NT);
  if SE <> nil then
  begin
    SE.ScrollLeft := NL;
    SE.ScrollTop := NT;
    FireScrollEventOn(SE);
  end;
end;

procedure TGpViewport.ScrollBy(ADx, ADy: Double);
var
  Cur: TGpScroll;
begin
  Cur := GetScroll;
  ScrollTo(Cur.Left + ADx, Cur.Top + ADy);
end;

function TGpViewport.ScrollContainerTo(AElement: TGpElement; AX, AY: Double): Boolean;
var
  NL, NT: Double;
begin
  Result := False;
  if AElement = nil then
    Exit;
  NL := AX;
  NT := AY;
  if NL < 0 then NL := 0;
  if NT < 0 then NT := 0;
  if NL > AElement.ScrollLeftMax then NL := AElement.ScrollLeftMax;
  if NT > AElement.ScrollTopMax then NT := AElement.ScrollTopMax;
  if (NL = AElement.ScrollLeft) and (NT = AElement.ScrollTop) then
    Exit(True);
  AElement.ScrollLeft := NL;
  AElement.ScrollTop := NT;
  FireScrollEventOn(AElement);
  Result := True;
end;

procedure TGpViewport.ScrollElementIntoView(AElement: TGpElement; AAlignToTop: Boolean);
var
  Found: Boolean;
  R: TGpRectF;
  Cur: TGpScroll;
begin
  if AElement = nil then
    Exit;
  R := UnionRectFor(AElement, Found);
  if not Found then
    Exit;
  Cur := GetScroll;
  if AAlignToTop then
    ScrollTo(Cur.Left, R.Top)
  else
    ScrollTo(Cur.Left, R.Bottom - FHeightCss);
end;

{ ---- hit testing ---- }

function BoxClipsOverflow(ABox: TGpBox): Boolean;
var
  VX, VY: string;
begin
  VX := LowerCase(BoxStyleValue(ABox, 'overflow-x'));
  VY := LowerCase(BoxStyleValue(ABox, 'overflow-y'));
  if VX = '' then
    VX := LowerCase(BoxStyleValue(ABox, 'overflow'));
  if VY = '' then
    VY := VX;
  Result := (VX = 'hidden') or (VX = 'scroll') or (VX = 'auto') or (VX = 'clip') or
            (VY = 'hidden') or (VY = 'scroll') or (VY = 'auto') or (VY = 'clip');
end;

function TGpViewport.HitBoxAt(ABox: TGpBox; AX, AY: Double): TGpBox;
var
  I: Integer;
  Hit: TGpBox;
begin
  Result := nil;
  if (ABox = nil) or (ABox.Kind = gpBoxNone) then
    Exit;
  if BoxClipsOverflow(ABox) and not ABox.Rect.Contains(AX, AY) then
    Exit;
  for I := ABox.ChildCount - 1 downto 0 do
  begin
    Hit := HitBoxAt(ABox.Child(I), AX, AY);
    if Hit <> nil then
      Exit(Hit);
  end;
  if ABox.Rect.Contains(AX, AY) then
    Result := ABox;
end;

function TGpViewport.HitTest(AX, AY: Double): TGpBox;
var
  Cur: TGpScroll;
begin
  Result := nil;
  if FRootBox = nil then
    Exit;
  Cur := GetScroll;
  Result := HitBoxAt(FRootBox, AX + Cur.Left, AY + Cur.Top);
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
  var AUnion: TGpRectF; var AFound: Boolean);
var
  I: Integer;
  R: TGpRectF;
  C: TGpBox;
begin
  if ABox = nil then
    Exit;
  if EffectiveBoxElement(ABox) = AElement then
  begin
    R := ABox.Rect;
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
    UnionBoxRects(C, AElement, AUnion, AFound);
  end;
end;

function TGpViewport.UnionRectFor(AElement: TGpElement; out AFound: Boolean): TGpRectF;
begin
  Result := TGpRectF.Create(0, 0, 0, 0);
  AFound := False;
  if (AElement = nil) or (FRootBox = nil) then
    Exit;
  UnionBoxRects(FRootBox, AElement, Result, AFound);
end;

function TGpViewport.BoundingRectFor(AElement: TGpElement): TGpRectF;
var
  Found: Boolean;
  Cur: TGpScroll;
begin
  Result := TGpRectF.Create(0, 0, 0, 0);
  if AElement = nil then
    Exit;
  Result := UnionRectFor(AElement, Found);
  if not Found then
    Exit;
  Cur := GetScroll;
  Result := Result.Offset(-Cur.Left, -Cur.Top);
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

end.
