{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

// Step 52: TGpScroll/TGpViewport/TGpDpi - viewport sizing, resize/zoom/
// DPI changes with relayout + resize events, document scrolling with
// clamping and scroll events, per-element container scrolling persisted
// across relayouts, scroll metrics sync (client/scroll sizes), hit
// testing (box tree -> element, elementFromPoint(s) delegation),
// bounding client rects, scrollIntoView, and pointer dispatch.

program GpViewport52Tests;

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

uses
  System.SysUtils,
  Gp.Svg.Geometry in '..\..\src\Gp.Layout\Gp.Svg.Geometry.pas',
  Gp.Svg.BoxGeometry in '..\..\src\Gp.Layout\Gp.Svg.BoxGeometry.pas',
  Gp.Svg.Text in '..\..\src\Gp.Layout\Gp.Svg.Text.pas',
  Gp.Svg.Layout in '..\..\src\Gp.Layout\Gp.Svg.Layout.pas',
  Gp.Svg.Clip in '..\..\src\Gp.Layout\Gp.Svg.Clip.pas',
  Gp.Layout in '..\..\src\Gp.Layout\Gp.Layout.pas',
  Gp.Viewport in '..\..\src\Gp.Layout\Gp.Viewport.pas',
  Gp.Text in '..\..\src\Gp.Text\Gp.Text.pas',
  Gp.Types in '..\..\src\Gp.Base\Gp.Types.pas',
  Gp.Style in '..\..\src\Gp.Style\Gp.Style.pas',
  Gp.Css in '..\..\src\Gp.Css\Gp.Css.pas',
  Gp.Cssom in '..\..\src\Gp.Css\Gp.Cssom.pas',
  Gp.CssTypedOM in '..\..\src\Gp.Css\Gp.CssTypedOM.pas',
  Gp.Task in '..\..\src\Gp.Base\Gp.Task.pas',
  Gp.Color in '..\..\src\Gp.Base\Gp.Color.pas',
  Gp.Dom in '..\..\src\Gp.Dom\Gp.Dom.pas',
  Gp.Geometry in '..\..\src\Gp.Layout\Gp.Geometry.pas',
  Gp.Dom.Markup in '..\..\src\Gp.Dom\Gp.Dom.Markup.pas',
  Gp.Dom.HtmlElements in '..\..\src\Gp.Dom\Gp.Dom.HtmlElements.pas',
  Gp.EventLoop in '..\..\src\Gp.Base\Gp.EventLoop.pas',
  Gp.Events in '..\..\src\Gp.Events\Gp.Events.pas',
  Gp.Html.TreeBuilder in '..\..\src\Gp.Html\Gp.Html.TreeBuilder.pas',
  Gp.Html.Tokenizer in '..\..\src\Gp.Html\Gp.Html.Tokenizer.pas',
  Gp.Collections in '..\..\src\Gp.Base\Gp.Collections.pas',
  Gp.Html.Entities in '..\..\src\Gp.Html\Gp.Html.Entities.pas',
  Gp.Utf16 in '..\..\src\Gp.Base\Gp.Utf16.pas',
  Gp.Base in '..\..\src\Gp.Base\Gp.Base.pas',
  Gp.TextEncoding in '..\..\src\Gp.Base\Gp.TextEncoding.pas',
  Gp.Idna in '..\..\src\Gp.Base\Gp.Idna.pas',
  Gp.IdnaTables in '..\..\src\Gp.Base\Gp.IdnaTables.pas',
  Gp.Punycode in '..\..\src\Gp.Base\Gp.Punycode.pas',
  Gp.Unicode in '..\..\src\Gp.Base\Gp.Unicode.pas',
  Gp.UnicodeTables in '..\..\src\Gp.Base\Gp.UnicodeTables.pas',
  Gp.Url in '..\..\src\Gp.Url\Gp.Url.pas',
  Gp.Utf8 in '..\..\src\Gp.Base\Gp.Utf8.pas';

var
  ResizeCount, DocScrollCount, ContainerScrollCount, MouseDownCount: Integer;

procedure Check(Condition: Boolean; const Name: string);
begin
  if not Condition then
  begin
    Writeln('FAIL ', Name);
    Halt(1);
  end;
end;

function Near(A, B: Double): Boolean;
begin
  Result := Abs(A - B) < 0.5;
end;

var
  Doc: TGpDocument;
  VP: TGpViewport;
  A, Inner, B, Scroller, K1, Tall: TGpElement;
  SE: TGpElement;
  All: TArray<TGpElement>;

begin
  ReportMemoryLeaksOnShutdown := True;

  // TGpDpi basics.
  Check(Near(TGpDpi.Create(192).ScaleFactor, 2), 'dpi 192 scale 2');
  Check(Near(TGpDpi.Create(192).ToDevicePx(10), 20), 'dpi to device px');
  Check(Near(TGpDpi.Create(192).ToCssPx(20), 10), 'dpi to css px');
  Check(Near(TGpDpi.SystemDefault.Value, 96), 'dpi default 96');

  Doc := TGpDocument.Parse(
    '<style>' +
    '#a { width: 100px; height: 50px; }' +
    '#inner { width: 50px; height: 20px; margin-left: 10px; margin-top: 5px; }' +
    '#b { width: 100px; height: 50px; margin-top: 10px; }' +
    '#scroller { width: 100px; height: 60px; overflow-y: auto; }' +
    '#k1 { width: 50px; height: 200px; }' +
    '#tall { width: 50px; height: 300px; }' +
    '#wide { width: 400px; height: 20px; }' +
    '</style>' +
    '<body>' +
    '<div id="a"><div id="inner">in</div></div>' +
    '<div id="b"></div>' +
    '<div id="scroller"><div id="k1"></div></div>' +
    '<div id="tall"></div>' +
    '<div id="wide"></div>' +
    '</body>');
  try
    A := Doc.GetElementById('a');
    Inner := Doc.GetElementById('inner');
    B := Doc.GetElementById('b');
    Scroller := Doc.GetElementById('scroller');
    K1 := Doc.GetElementById('k1');
    Tall := Doc.GetElementById('tall');
    SE := Doc.ScrollingElement;

    Check(Doc.ElementFromPoint(20, 15) = nil, 'no viewport: elementFromPoint nil');

    VP := TGpViewport.Create(200, 120);
    try
      ResizeCount := 0;
      DocScrollCount := 0;
      ContainerScrollCount := 0;
      MouseDownCount := 0;
      Doc.WindowTarget.AddEventListener('resize',
        procedure(const E: TGpEvent) begin Inc(ResizeCount); end);
      SE.AddEventListener('scroll',
        procedure(const E: TGpEvent) begin Inc(DocScrollCount); end);
      Scroller.AddEventListener('scroll',
        procedure(const E: TGpEvent) begin Inc(ContainerScrollCount); end);

      VP.AttachToDocument(Doc);
      Check(VP.RootBox <> nil, 'layout built on attach');
      Check(VP.Document = Doc, 'viewport document');
      Check(SE.ClientWidth = 200, 'scrolling element clientWidth = viewport width');
      Check(SE.ClientHeight = 120, 'scrolling element clientHeight = viewport height');
      Check(SE.ScrollHeight > 400, 'scrolling element scrollHeight covers content');
      Check(A.ClientWidth = 100, 'a clientWidth');
      Check(A.ClientHeight = 50, 'a clientHeight');
      Check(Scroller.ClientHeight = 60, 'scroller clientHeight');
      Check(Scroller.ScrollHeight >= 200, 'scroller scrollHeight covers kids');
      Check(Scroller.ScrollTopMax >= 140, 'scroller scrollTopMax');

      // Hit testing (body margin 8px from the UA sheet).
      Check(VP.ElementFromPoint(20, 15) = Inner, 'hit inner');
      Check(VP.ElementFromPoint(90, 10) = A, 'hit a outside inner');
      Check(VP.ElementFromPoint(20, 70) = B, 'hit b');
      Check(Doc.ElementFromPoint(20, 15) = Inner, 'document elementFromPoint delegates');
      All := VP.ElementsFromPoint(20, 15);
      Check((Length(All) >= 3) and (All[0] = Inner) and (All[1] = A), 'elementsFromPoint order');
      Check(Doc.ElementsFromPoint(20, 15)[0] = Inner, 'document elementsFromPoint delegates');

      var R := VP.BoundingRectFor(Inner);
      // Top is 8 (not 8+5): margin-top collapses through #a/body (37.a).
      Check(Near(R.Left, 18) and Near(R.Top, 8) and Near(R.Width, 50) and Near(R.Height, 20),
        'bounding rect inner');

      // 64.c geometry seam: offset* / client rects / box quads / caret /
      // convert, all backed by the attached viewport's box tree.
      var BodyR := VP.BoundingRectFor(Doc.Body);
      Check(A.OffsetParent = Doc.Body, 'offsetParent body (no positioned ancestor)');
      Check(Inner.OffsetParent = Doc.Body, 'offsetParent body for nested static');
      Check((A.OffsetWidth = 100) and (A.OffsetHeight = 50), 'offsetWidth/Height a');
      Check((Inner.OffsetWidth = 50) and (Inner.OffsetHeight = 20), 'offsetWidth/Height inner');
      Check(Inner.OffsetLeft = Round(R.Left - BodyR.Left), 'offsetLeft inner rel body');
      Check(Inner.OffsetTop = Round(R.Top - BodyR.Top), 'offsetTop inner rel body');
      var AR := A.GetBoundingClientRect;
      try
        Check(Near(AR.Width, 100) and Near(AR.Height, 50), 'getBoundingClientRect a');
      finally
        AR.Free;
      end;
      var ACR := A.GetClientRects;
      try
        Check(ACR.Length = 1, 'getClientRects a one box');
        Check(Near(ACR[0].Width, 100) and Near(ACR[0].Height, 50), 'client rect a size');
      finally
        ACR.Free;
      end;
      var Quads := A.GetBoxQuads;
      try
        Check(Length(Quads) = 1, 'getBoxQuads a one quad');
        if Length(Quads) = 1 then
          Check(Quads[0] is TGpDOMQuad, 'box quad type');
      finally
        for var Q in Quads do
          Q.Free;
      end;
      var Caret := Doc.CaretPositionFromPoint(20, 15);
      try
        Check(Caret is TGpCaretPosition, 'caretPositionFromPoint hits text');
        if Caret is TGpCaretPosition then
        begin
          var CP := TGpCaretPosition(Caret);
          Check((CP.OffsetNode <> nil) and (CP.OffsetNode.Kind = gpNodeText),
            'caret offset node is text');
          var CaretRect := CP.GetClientRect;
          if CaretRect <> nil then
            CaretRect.Free;
        end;
      finally
        TObject(Caret).Free;
      end;
      var CaretRange := Doc.CaretRangeFromPoint(20, 15);
      try
        Check((CaretRange <> nil) and CaretRange.Collapsed, 'caretRangeFromPoint collapsed');
      finally
        CaretRange.Free;
      end;
      var SrcRect := TGpDOMRectReadOnly.Create(0, 0, 10, 10);
      try
        var Conv := Inner.ConvertRectFromNode(SrcRect, Inner);
        try
          Check(Conv is TGpDOMRect, 'convertRectFromNode result');
          if Conv is TGpDOMRect then
            Check(Near(TGpDOMRect(Conv).X, 0) and Near(TGpDOMRect(Conv).Y, 0),
              'convertRectFromNode same-node identity');
        finally
          Conv.Free;
        end;
      finally
        SrcRect.Free;
      end;

      Inner.AddEventListener('mousedown',
        procedure(const E: TGpEvent) begin Inc(MouseDownCount); end);
      Check(VP.DispatchPointerAt('mousedown', 20, 15), 'pointer dispatch handled');
      Check(MouseDownCount = 1, 'mousedown reached hit element');

      // Document scrolling with clamping + event.
      VP.ScrollTo(0, 100000);
      Check(VP.Scroll.Top = SE.ScrollTopMax, 'document scroll clamps to max');
      Check(VP.Scroll.Top > 200, 'document scroll range large');
      Check(DocScrollCount = 1, 'scroll event on scrolling element');
      VP.ScrollTo(0, 50);
      Check(Near(VP.Scroll.Top, 50), 'scroll to 50');
      Check(VP.ElementFromPoint(20, 25) = B, 'hit test accounts document scroll');
      Check(Near(VP.BoundingRectFor(Inner).Top, 8 - 50), 'client rect shifted by scroll');
      VP.ScrollBy(0, 20);
      Check(Near(VP.Scroll.Top, 70), 'scrollBy');
      VP.ScrollTo(0, 0);
      Check(Near(VP.Scroll.Top, 0), 'scroll back to top');

      // Container scrolling persists across relayout (DOM field -> box).
      Check(VP.ScrollContainerTo(Scroller, 0, 9999), 'container scroll ok');
      Check(Scroller.ScrollTop = Scroller.ScrollTopMax, 'container scroll clamps');
      Check(ContainerScrollCount = 1, 'container scroll event');
      VP.Relayout; // container scroll applies at layout time (37.g)
      var BeforeTop := VP.BoundingRectFor(K1).Top;
      Check(BeforeTop < 100, 'scrolled kids shifted up');
      VP.Relayout;
      Check(Near(VP.BoundingRectFor(K1).Top, BeforeTop), 'container scroll persists relayout');
      Check(VP.ScrollContainerTo(Scroller, 0, 0), 'container scroll reset');
      VP.Relayout;

      // scrollIntoView (align top) via the DOM method + hook.
      Tall.ScrollIntoView(True);
      Check(VP.Scroll.Top > 0, 'scrollIntoView scrolled the document');
      Check(Near(VP.BoundingRectFor(Tall).Top, 0), 'align-top puts element at viewport top');
      VP.ScrollTo(0, 0);

      // Resize: relayout + resize event + new client size.
      VP.Resize(300, 400);
      Check(ResizeCount = 1, 'resize event fired');
      Check(SE.ClientWidth = 300, 'clientWidth follows resize');
      Check(SE.ClientHeight = 400, 'clientHeight follows resize');
      Check(VP.RootBox <> nil, 'relayout on resize');

      // Zoom halves the CSS viewport (physical size constant).
      VP.SetZoom(2);
      Check(Near(VP.WidthCss, 150) and Near(VP.Zoom, 2), 'zoom rescales css viewport');
      Check(ResizeCount = 2, 'zoom fires resize');

      // DPI change relayouts and fires resize.
      VP.Dpi := TGpDpi.Create(192);
      Check(Near(VP.Dpi.ScaleFactor, 2), 'dpi set');
      Check(ResizeCount = 3, 'dpi change fires resize');
      Check(VP.RootBox <> nil, 'layout alive after dpi change');
    finally
      VP.DetachDocument;
      VP.Free;
    end;
    Check(Doc.ElementFromPoint(20, 15) = nil, 'detach clears hit-test hook');
  finally
    Doc.Free;
  end;

  // Pointer dispatch focuses via mousedown default (51+52 integration).
  Doc := TGpDocument.Parse('<body><button id="btn" style="width:80px;height:40px;">B</button></body>');
  try
    VP := TGpViewport.Create(200, 120);
    try
      VP.AttachToDocument(Doc);
      var Btn := Doc.GetElementById('btn');
      var BR := VP.BoundingRectFor(Btn);
      Check(BR.Width > 0, 'button has rect');
      Check(VP.DispatchPointerAt('mousedown', BR.Left + 10, BR.Top + 10), 'pointer at button');
      Check(Doc.ActiveElement = Btn, 'mousedown at button focuses it');
    finally
      VP.Free;
    end;
  finally
    Doc.Free;
  end;

  // 64.f: observer registration (entry delivery stays staged W6) and
  // ScreenOrientation lock/unlock as desktop no-ops.
  Doc := TGpDocument.Parse('<body><div id="ro1"></div><div id="ro2"></div></body>');
  try
    var RO1 := Doc.GetElementById('ro1');
    var RO2 := Doc.GetElementById('ro2');
    var RO := TGpResizeObserver.Create(nil);
    try
      Check(not RO.IsObserving(RO1), 'RO not observing initially');
      RO.Observe(RO1);
      RO.Observe(RO1); // duplicate: no-op
      Check(RO.IsObserving(RO1) and not RO.IsObserving(RO2), 'RO observe + duplicate');
      RO.Observe(nil);
      Check(not RO.IsObserving(nil), 'RO observe nil is a no-op');
      RO.Unobserve(RO2); // not observed: no-op
      Check(RO.IsObserving(RO1), 'RO unobserve of other target is a no-op');
      RO.Unobserve(RO1);
      Check(not RO.IsObserving(RO1), 'RO unobserve');
      RO.Observe(RO1);
      RO.Disconnect;
      Check(not RO.IsObserving(RO1), 'RO disconnect clears observations');
    finally
      RO.Free;
    end;
    var IO := TGpIntersectionObserver.Create;
    try
      IO.Observe(RO1);
      IO.Observe(RO2);
      IO.Observe(RO1); // duplicate: no-op
      Check(IO.IsObserving(RO1) and IO.IsObserving(RO2), 'IO observe');
      IO.Unobserve(RO1);
      Check(not IO.IsObserving(RO1) and IO.IsObserving(RO2), 'IO unobserve');
      IO.Disconnect;
      Check(not IO.IsObserving(RO2), 'IO disconnect clears observations');
      Check(Length(IO.TakeRecords) = 0, 'IO takeRecords empty (delivery staged)');
    finally
      IO.Free;
    end;
    var Ori := TGpScreenOrientation.Create;
    try
      Check(not Ori.Lock('portrait-primary'), 'ScreenOrientation.lock unsupported on desktop');
      Ori.Unlock; // no-op: must not raise
      Check(Ori.Type_ = 'landscape-primary', 'orientation unchanged by lock/unlock');
    finally
      Ori.Free;
    end;
  finally
    Doc.Free;
  end;

  Doc := TGpDocument.Parse('<!doctype html><style>' +
    'body { margin: 0; } #lead { height: 50px; } #section { height: 140px; }' +
    '#sticky { position: sticky; top: 10px; height: 20px; z-index: 2; } #kid { height: 8px; }' +
    '#following { height: 120px; } #static-fixed { position: fixed; width: 10px; height: 10px; }' +
    '#scroll { position: relative; width: 100px; height: 60px; overflow: auto; border: 2px solid; }' +
    '#inside-lead { height: 30px; } #inside-sticky { position: sticky; top: 5px; height: 10px; z-index: 1; }' +
    '#inside-tail { height: 140px; } #tail { height: 400px; }' +
    '#fixed { position: fixed; left: 150px; top: 2px; width: 10px; height: 10px; }' +
    '#abs { position: absolute; top: 2px; left: 145px; width: 10px; height: 10px; }' +
    '#transform { position: absolute; top: 50px; left: 0; width: 30px; height: 30px; transform: translateX(0px); }' +
    '#local-fixed { position: fixed; top: 0; left: 0; width: 5px; height: 5px; }' +
    '</style><body><div id="lead"></div><div id="section"><div id="sticky"><div id="kid"></div></div>' +
    '<div id="static-fixed"></div><div id="following"></div></div>' +
    '<div id="scroll"><div id="inside-lead"></div><div id="inside-sticky"></div>' +
    '<div id="inside-tail"></div><div id="abs"></div><div id="fixed"></div></div>' +
    '<div id="transform"><div id="local-fixed"></div></div><div id="tail"></div></body>');
  try
    VP := TGpViewport.Create(200, 120);
    try
      VP.AttachToDocument(Doc);
      var Sticky := Doc.GetElementById('sticky');
      var Fixed := Doc.GetElementById('fixed');
      var StaticFixed := Doc.GetElementById('static-fixed');
      var LocalFixed := Doc.GetElementById('local-fixed');
      var Scroll := Doc.GetElementById('scroll');
      var InsideSticky := Doc.GetElementById('inside-sticky');
      var StaticTop := VP.BoundingRectFor(StaticFixed).Top;
      var LocalTop := VP.BoundingRectFor(LocalFixed).Top;
      var Limit := VP.ScrollLimit.Top;
      Check(Near(VP.BoundingRectFor(Sticky).Top, 50), '37f sticky starts in normal flow');
      VP.ScrollTo(0, 70);
      Check(Near(VP.BoundingRectFor(Sticky).Top, 10), '37f sticky pins during viewport scroll');
      Check(Near(VP.BoundingRectFor(Doc.GetElementById('kid')).Top, 10), '37f sticky moves descendants');
      Check(Near(VP.BoundingRectFor(Doc.GetElementById('following')).Top, 0), '37f sticky keeps its flow slot');
      Check(Near(VP.BoundingRectFor(StaticFixed).Top, StaticTop), '37f viewport fixed static position stays fixed');
      Check(Near(VP.BoundingRectFor(LocalFixed).Top, LocalTop - 70), '37f locally fixed descendant scrolls');
      Check(Near(VP.ScrollLimit.Top, Limit), '37f sticky movement leaves scroll range unchanged');
      Check(VP.ElementFromPoint(155, 5) = Fixed, '37f viewport-fixed hit escapes overflow ancestor');
      VP.ScrollTo(0, 190);
      Check(Near(VP.BoundingRectFor(Sticky).Top, -20), '37f sticky releases at its containing block end');
      Check(VP.ElementFromPoint(149, 5) <> Doc.GetElementById('abs'), '37f absolute hit retains containing-block clip');
      Check(VP.ScrollContainerTo(Scroll, 0, 60), '37f element scroll updated');
      Check(Near(VP.BoundingRectFor(InsideSticky).Top, 7), '37f sticky uses the element padding-box scrollport');
      Check(VP.ElementFromPoint(155, 5) = Fixed, '37f fixed hit remains independent of element scroll');
      VP.ScrollTo(0, 0);
      Check(Near(VP.BoundingRectFor(Sticky).Top, 50), '37f scrolling back restores normal sticky position');
    finally
      VP.Free;
    end;
  finally
    Doc.Free;
  end;

  Doc := TGpDocument.Parse('<!doctype html><body style="margin:0"><div id="outer">' +
    '<div id="port"><div id="child"></div><div id="escaped"></div></div></div>' +
    '<style>#outer{width:50px;overflow:visible clip;height:70px}' +
    '#port{width:40px;height:40px;overflow:clip visible}' +
    '#child{width:120px;height:100px}' +
    '#escaped{position:absolute;left:130px;top:75px;width:5px;height:5px}</style>');
  try
    VP := TGpViewport.Create(100, 90);
    try
      VP.AttachToDocument(Doc);
      var Port := Doc.GetElementById('port');
      var Child := Doc.GetElementById('child');
      Check(VP.ElementFromPoint(20, 60) = Child, '37g hit through visible vertical overflow');
      Check(VP.ElementFromPoint(45, 20) <> Child, '37g hit clipped only horizontally at inner port');
      Check(VP.ElementFromPoint(20, 80) <> Child, '37g outer clip also applies');
      Check((Port.ScrollWidth = 120) and (Port.ScrollLeftMax = 0), '37g clip reports overflow without a scroll range');
      VP.ScrollContainerTo(Port, 30, 30);
      Check((Port.ScrollTop = 0) and (Port.ScrollLeft = 0), '37g clip/visible does not scroll');

      Port.SetAttribute('style', 'overflow:hidden; border:4px solid; padding:2px');
      Check((Port.ClientWidth = 44) and (Port.ScrollWidth = 124), '37g padding-box scroll metrics exclude borders');
      VP.ScrollContainerTo(Port, 200, 200);
      Check((Port.ScrollLeft = 80) and (Port.ScrollTop = 60), '37g hidden permits programmatic scrolling on both axes');
      Child.SetAttribute('style', 'height:10px;width:10px');
      VP.BoundingRectFor(Child);
      Check((Port.ScrollTop = 0) and (Port.ScrollLeft = 0), '37g offsets clamp when overflow disappears');
      Check(Near(VP.BoundingRectFor(Child).Top, 6), '37g clamped offset is reflected in layout');
    finally
      VP.Free;
    end;
  finally
    Doc.Free;
  end;

  Doc := TGpDocument.Parse('<!doctype html><body style="margin:0">' +
    '<svg id="svg" width="60" height="40" style="display:block"><defs><rect id="source" width="20" height="18"/></defs>' +
    '<use id="instance" href="#source" x="5" y="5"/>' +
    '<svg x="30" y="5" width="10" height="10"><rect id="clipped" width="20" height="20"/></svg>' +
    '<rect id="overflow" x="58" y="20" width="20" height="15"/>' +
    '</svg>');
  try
    VP := TGpViewport.Create(80, 50);
    try
      VP.AttachToDocument(Doc);
      Check(VP.ElementFromPoint(10, 10) = Doc.GetElementById('instance'), '37j hit on use targets the instance');
      Check(VP.ElementFromPoint(33, 10) = Doc.GetElementById('clipped'), '37j hit inside nested SVG viewport');
      Check(VP.ElementFromPoint(45, 10) <> Doc.GetElementById('clipped'), '37j nested SVG clips hits');
      VP.ScrollContainerTo(Doc.GetElementById('svg'), 8, 0);
      Check(VP.ElementFromPoint(55, 25) = Doc.GetElementById('overflow'), '37j scroll shifts SVG contents');
      Check(VP.ElementFromPoint(65, 25) <> Doc.GetElementById('overflow'), '37j scroll leaves SVG clipping in place');
    finally
      VP.Free;
    end;
  finally
    Doc.Free;
  end;

  Doc := TGpDocument.Parse('<!doctype html><body style="margin:0">' +
    '<style>#ghost {pointer-events:stroke} #box {pointer-events:bounding-box} ' +
    '#all {pointer-events:all} #hole {transform:translateX(2px)}</style>' +
    '<svg width="140" height="110" style="display:block"><defs>' +
    '<marker id="tip" markerUnits="userSpaceOnUse" markerWidth="10" markerHeight="10" refY="5">' +
    '<rect id="marker-ink" width="10" height="10"/></marker></defs>' +
    '<circle id="circle" cx="18" cy="18" r="10"/>' +
    '<circle id="box" cx="42" cy="18" r="10"/>' +
    '<path id="hole" fill-rule="evenodd" d="M58 8h20v20h-20z M63 13h10v10h-10z"/>' +
    '<g pointer-events="none"><rect id="ignored" x="83" y="8" width="20" height="20"/>' +
    '<rect id="all" x="110" y="8" width="20" height="20" fill="none" visibility="hidden"/></g>' +
    '<line id="ghost" x1="12" x2="58" y1="45" y2="45" stroke-width="8" visibility="hidden"/>' +
    '<line id="dash" x1="12" x2="58" y1="63" y2="63" stroke="blue" stroke-width="6" ' +
    'stroke-dasharray="8 8" marker-end="url(#tip)"/>' +
    '<svg x="75" y="45" width="30" height="30" transform="rotate(45 90 60)">' +
    '<rect id="rotated" x="-20" y="-20" width="70" height="70"/></svg>' +
    '</svg>');
  try
    VP := TGpViewport.Create(140, 110);
    try
      VP.AttachToDocument(Doc);
      Check(VP.ElementFromPoint(18, 18) = Doc.GetElementById('circle'), '37j.1 hit circle fill');
      Check(VP.ElementFromPoint(9, 9) <> Doc.GetElementById('circle'), '37j.1 circle does not hit AABB corner');
      Check(VP.ElementFromPoint(33, 9) = Doc.GetElementById('box'), '37j.1 pointer-events bounding-box');
      Check(VP.ElementFromPoint(61, 18) = Doc.GetElementById('hole'), '37j.1 hit transformed path');
      Check(VP.ElementFromPoint(69, 18) <> Doc.GetElementById('hole'), '37j.1 even-odd hole excludes hits');
      Check(VP.ElementFromPoint(91, 18) <> Doc.GetElementById('ignored'), '37j.1 pointer-events none inherits');
      Check(VP.ElementFromPoint(118, 18) = Doc.GetElementById('all'), '37j.1 all ignores visibility and paint');
      Check(VP.ElementFromPoint(15, 43) = Doc.GetElementById('ghost'), '37j.1 stroke hits an unpainted hidden stroke');
      Check(VP.ElementFromPoint(15, 39) <> Doc.GetElementById('ghost'), '37j.1 stroke hit excludes exterior');
      Check(VP.ElementFromPoint(16, 63) = Doc.GetElementById('dash'), '37j.1 dashed stroke hits painted dash');
      Check(VP.ElementFromPoint(23, 63) <> Doc.GetElementById('dash'), '37j.1 dash gap excludes hit');
      Check(VP.ElementFromPoint(63, 63) <> Doc.GetElementById('marker-ink'), '37j.1 marker ink is not a DOM target');
      Check(VP.ElementFromPoint(90, 60) = Doc.GetElementById('rotated'), '37j.1 hit inside rotated viewport');
      Check(VP.ElementFromPoint(70, 40) <> Doc.GetElementById('rotated'), '37j.1 rotated clip rejects AABB corner');
      VP.Resize(146, 112);
      Check(VP.ElementFromPoint(16, 63) = Doc.GetElementById('dash'), '37j.1 marker instances survive viewport relayout');
    finally
      VP.Free;
    end;
  finally
    Doc.Free;
  end;

  Doc := TGpDocument.Parse('<!doctype html><body style="margin:0">' +
    '<svg width="100" height="50" style="display:block"><defs>' +
    '<symbol id="tile" viewBox="0 0 10 10"><rect width="20" height="10"/></symbol></defs>' +
    '<use id="left" href="#tile" x="5" y="5" width="10" height="10"/>' +
    '<use id="right" href="#tile" x="25" y="5" width="10" height="10"/>' +
    '<foreignObject x="4" y="12" width="10" height="10" transform="scale(2)">' +
    '<div id="inside" style="width:20px;height:10px"></div></foreignObject></svg>' +
    '<div id="host"></div>');
  try
    VP := TGpViewport.Create(100, 80);
    try
      VP.AttachToDocument(Doc);
      Check(VP.ElementFromPoint(10, 10) = Doc.GetElementById('left'), '37j.2 first symbol hits its use');
      Check(VP.ElementFromPoint(30, 10) = Doc.GetElementById('right'), '37j.2 second symbol hits its use');
      Check(VP.ElementFromPoint(20, 10) <> Doc.GetElementById('left'), '37j.2 symbol clips overflow hits');
      Check(VP.ElementFromPoint(14, 30) = Doc.GetElementById('inside'), '37j.2 transformed HTML hit');
      Check(VP.ElementFromPoint(32, 30) <> Doc.GetElementById('inside'), '37j.2 foreignObject clips HTML hits');
    finally
      VP.Free;
    end;
    var Shadow := Doc.GetElementById('host').AttachShadow(gpShadowOpen);
    var Scoped := Doc.CreateElementNS('http://www.w3.org/2000/svg', 'use');
    Shadow.AppendChild(Scoped);
    Check(GpSvgReference(Scoped, '#tile') = nil, '37j.2 fragments cannot escape the shadow root');
    var Tile := Doc.CreateElementNS('http://www.w3.org/2000/svg', 'symbol');
    Tile.SetAttribute('id', 'tile');
    Shadow.AppendChild(Tile);
    Check(GpSvgReference(Scoped, '#tile') = Tile, '37j.2 fragments resolve in the local tree scope');
  finally
    Doc.Free;
  end;

  Doc := TGpDocument.Parse('<!doctype html><body style="margin:0">' +
    '<svg width="140" height="110" style="display:block;font-family:Arial;font-size:24px">' +
    '<text id="label" x="10 60" y="35" transform="translate(5 2)">I<tspan id="span">I</tspan></text>' +
    '<text text-anchor="middle"><textPath id="on-path" path="M20 95Q70 35 120 95" ' +
    'startOffset="50%">I</textPath></text></svg>');
  try
    VP := TGpViewport.Create(140, 110);
    try
      VP.AttachToDocument(Doc);
      var LabelBox := VP.BoundingRectFor(Doc.GetElementById('label'));
      var Span := Doc.GetElementById('span');
      var SpanBox := VP.BoundingRectFor(Span);
      Check((LabelBox.Left >= 15) and (LabelBox.Right >= 65) and (LabelBox.Bottom <= 37),
        '37j.3 text bounds use the glyph positions and text transform');
      Check((SpanBox.Left >= 65) and (SpanBox.Height > 10), '37j.3 tspan has its own bounds');
      Check(VP.ElementFromPoint(SpanBox.Left + SpanBox.Width / 2, SpanBox.Top + SpanBox.Height / 2) = Span,
        '37j.3 glyph hit resolves to the tspan');
      var PathBox := VP.BoundingRectFor(Doc.GetElementById('on-path'));
      Check((PathBox.Left > 65) and (PathBox.Right < 75) and (PathBox.Top < 60) and (PathBox.Bottom <= 66),
        '37j.3 centered text tracks the midpoint and tangent of a curved path');
    finally
      VP.Free;
    end;
  finally
    Doc.Free;
  end;

  Doc := TGpDocument.Parse('<!doctype html><body style="margin:0">' +
    '<svg width="100" height="50" style="display:block"><defs>' +
    '<clipPath id="outer" clip-path="url(#inner)"><rect width="60" height="40"/></clipPath>' +
    '<clipPath id="inner"><path clip-rule="evenodd" d="M0 0h40v40h-40z M10 10h20v20h-20z"/></clipPath>' +
    '<mask id="invisible"><rect width="100" height="50" fill="black"/></mask>' +
    '</defs><g clip-path="url(#outer)" transform="translate(10 0)">' +
    '<rect id="effect-target" width="80" height="40" mask="url(#invisible)"/></g></svg>');
  try
    VP := TGpViewport.Create(100, 50);
    try
      VP.AttachToDocument(Doc);
      var Target := Doc.GetElementById('effect-target');
      Check(VP.ElementFromPoint(15, 5) = Target, '37j.4 transparent masks preserve hits');
      Check(VP.ElementFromPoint(25, 15) <> Target, '37j.4 nested even-odd clip excludes hits in holes');
      Check(VP.ElementFromPoint(55, 5) <> Target, '37j.4 nested clip boundaries constrain hits');
    finally
      VP.Free;
    end;
  finally
    Doc.Free;
  end;

  Writeln('GpViewport52Tests PASS');
end.
