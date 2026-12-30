{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

// Window surface tests: the Gp.Window members that were empty stubs are
// now implemented - Location component setters (WHATWG basic-URL-parse
// state overrides), btoa/atob, matchMedia (viewport-driven), the scroll
// family (ScrollOptions dictionaries via the flat-JSON reader), timers /
// requestAnimationFrame / microtask / idle callbacks (GpDefaultEventLoop,
// handles tracked and cancelled on window destruction), Close, ReportError,
// GetSelection/GetComputedStyle delegation, CloseWatcher (cancel/close
// events + AbortSignal deactivation), the Navigation API wired through
// TGpBrowsingContext (entries/keys, navigate interception, navigateerror,
// traversal with currententrychange/navigatesuccess, same-document push,
// updateCurrentEntry, replace/reload UAF paths), and the 64.d set: the
// window-control sink (focus/blur/stop/move/resize forwarding), the
// IdleDeadline event-loop clock + deadline-carrying idle callback, and
// the navigator MimeType/Plugin built-in registry (HTML 8.10.1.6 PDF
// viewer lists, gated on GpPdfViewerSupported).

program GpWindowSurfaceTests;

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

uses
  System.SysUtils, System.Classes,
  Gp.Base in '..\..\src\Gp.Base\Gp.Base.pas',
  Gp.Utf8 in '..\..\src\Gp.Base\Gp.Utf8.pas',
  Gp.Utf16 in '..\..\src\Gp.Base\Gp.Utf16.pas',
  Gp.TextEncoding in '..\..\src\Gp.Base\Gp.TextEncoding.pas',
  Gp.Unicode in '..\..\src\Gp.Base\Gp.Unicode.pas',
  Gp.UnicodeTables in '..\..\src\Gp.Base\Gp.UnicodeTables.pas',
  Gp.Punycode in '..\..\src\Gp.Base\Gp.Punycode.pas',
  Gp.IdnaTables in '..\..\src\Gp.Base\Gp.IdnaTables.pas',
  Gp.Idna in '..\..\src\Gp.Base\Gp.Idna.pas',
  Gp.MimeType in '..\..\src\Gp.Base\Gp.MimeType.pas',
  Gp.Stream in '..\..\src\Gp.Base\Gp.Stream.pas',
  Gp.Task in '..\..\src\Gp.Base\Gp.Task.pas',
  Gp.EventLoop in '..\..\src\Gp.Base\Gp.EventLoop.pas',
  Gp.Collections in '..\..\src\Gp.Base\Gp.Collections.pas',
  Gp.Types in '..\..\src\Gp.Base\Gp.Types.pas',
  Gp.Color in '..\..\src\Gp.Base\Gp.Color.pas',
  Gp.Url in '..\..\src\Gp.Url\Gp.Url.pas',
  Gp.Events in '..\..\src\Gp.Events\Gp.Events.pas',
  Gp.Html.Tokenizer in '..\..\src\Gp.Html\Gp.Html.Tokenizer.pas',
  Gp.Html.Entities in '..\..\src\Gp.Html\Gp.Html.Entities.pas',
  Gp.Html.TreeBuilder in '..\..\src\Gp.Html\Gp.Html.TreeBuilder.pas',
  Gp.Dom in '..\..\src\Gp.Dom\Gp.Dom.pas',
  Gp.Dom.Markup in '..\..\src\Gp.Dom\Gp.Dom.Markup.pas',
  Gp.Dom.HtmlElements in '..\..\src\Gp.Dom\Gp.Dom.HtmlElements.pas',
  Gp.Css in '..\..\src\Gp.Css\Gp.Css.pas',
  Gp.Cssom in '..\..\src\Gp.Css\Gp.Cssom.pas',
  Gp.CssTypedOM in '..\..\src\Gp.Css\Gp.CssTypedOM.pas',
  Gp.Style in '..\..\src\Gp.Style\Gp.Style.pas',
  Gp.Net in '..\..\src\Gp.Net\Gp.Net.pas',
  Gp.Net.Sink.HttpClient in '..\..\src\Gp.Net\Gp.Net.Sink.HttpClient.pas',
  Gp.Loader in '..\..\src\Gp.Net\Gp.Loader.pas',
  Gp.Geometry in '..\..\src\Gp.Layout\Gp.Geometry.pas',
  Gp.Svg.Geometry in '..\..\src\Gp.Layout\Gp.Svg.Geometry.pas',
  Gp.Svg.BoxGeometry in '..\..\src\Gp.Layout\Gp.Svg.BoxGeometry.pas',
  Gp.Svg.Text in '..\..\src\Gp.Layout\Gp.Svg.Text.pas',
  Gp.Svg.Layout in '..\..\src\Gp.Layout\Gp.Svg.Layout.pas',
  Gp.Svg.Clip in '..\..\src\Gp.Layout\Gp.Svg.Clip.pas',
  Gp.Layout in '..\..\src\Gp.Layout\Gp.Layout.pas',
  Gp.Text in '..\..\src\Gp.Text\Gp.Text.pas',
  Gp.Viewport in '..\..\src\Gp.Layout\Gp.Viewport.pas',
  Gp.Window in '..\..\src\Gp.Web\Gp.Window.pas',
  Gp.Svg.Resource in '..\..\src\Gp.Web\Gp.Svg.Resource.pas',
  Gp.BrowsingContext in '..\..\src\Gp.Web\Gp.BrowsingContext.pas';

var
  TimerFires, IntervalFires, RafFires, IdleFires, MicroFires: Integer;
  CancelFires, CloseFires, ErrorFires, ErrorObjFires: Integer;
  NavEventFires, NavSuccessFires, NavErrorFires, EntryChangeFires: Integer;
  SeenFromUrl, SeenNavigationType, SeenDestUrl, SeenDestType: string;
  InterceptNext: Boolean;
  StateA: TObject;

  { ---- canned HTTP sink (mirrors GpBrowsingContext49Tests) ---- }

type
  TMockSink = class(TInterfacedObject, IGpHttpSink)
  public
    function Send(const ARequest: TGpRequest;
      const ACancellation: TGpCancellation): TGpResult<TGpResponse, TGpNetError>;
  end;

function MockFactory: IGpHttpSink;
begin
  Result := TMockSink.Create;
end;

function TMockSink.Send(const ARequest: TGpRequest;
  const ACancellation: TGpCancellation): TGpResult<TGpResponse, TGpNetError>;
var
  Resp: TGpResponse;
  UrlStr, Body: string;
begin
  UrlStr := ARequest.Url.Serialize;
  Resp := Default(TGpResponse);
  Resp.StatusCode := 200;
  Resp.StatusText := 'OK';
  Resp.Url := ARequest.Url;
  Resp.Headers := Default(TGpHeaders);
  Resp.Headers.Add('Content-Type', 'text/html');
  if Pos('/fail', UrlStr) > 0 then
    Exit(TGpResult<TGpResponse, TGpNetError>.Err(
      TGpNetError.Create(GpNetConnectionFailed, 'mock connection failure')));
  Body := '<title>title:' + UrlStr + '</title><p>body:' + UrlStr + '</p>';
  Resp.Body := TEncoding.UTF8.GetBytes(Body);
  Resp.Headers.Add('Content-Length', IntToStr(Length(Resp.Body)));
  Result := TGpResult<TGpResponse, TGpNetError>.Ok(Resp);
end;

procedure Check(Condition: Boolean; const Name: string);
begin
  if not Condition then
  begin
    Writeln('FAIL ', Name);
    Halt(1);
  end;
end;

procedure CheckStr(const Name, Expected, Actual: string);
begin
  if Actual <> Expected then
  begin
    Writeln('FAIL ', Name, ': expected [', Expected, '] got [', Actual, ']');
    Halt(1);
  end;
end;

function Near(A, B: Double; Tol: Double = 0.001): Boolean;
begin
  Result := Abs(A - B) <= Tol;
end;

var
  Loader: TGpLoader;
  Ctx: TGpBrowsingContext;
  Doc: TGpDocument;
  W: TGpWindow;
  VP: TGpViewport;
  Loc: TGpLocation;
  Sel: TGpSelection;
  El: TGpElement;
  CS: TObject;
  ErrObj: TObject;
  MQL, MQL2, MQL3: TGpCssMediaQueryList;
  Opts: TGpCloseWatcherOptions;
  CW: TGpCloseWatcher;
  Ctrl: TGpAbortController;
  Nav: TGpNavigation;
  NavA, NavB, NavC: TGpNavigation;
  E: TArray<TGpNavigationHistoryEntry>;
  NavRes: TGpNavResult;
  H: Integer;
  H2: Cardinal;
  KeyA: string;
  S: string;
  I: Integer;
  Nav2: TGpNavigator;
  MT0: TGpMimeType;
  P0: TGpPlugin;
  TestLoop: TGpEventLoop;
  Deadline: TGpIdleDeadline;
  CtrlCalls: Integer;
  LastCtrlAction: TGpWindowControlAction;
  LastCtrlX, LastCtrlY: Integer;
  DeadlineSeen: Boolean;
  DeadlineRemaining: Double;

begin
  ReportMemoryLeaksOnShutdown := True;

  // ==================================================================
  // btoa / atob, Close, GetSelection, GetComputedStyle, ReportError
  // ==================================================================
  Doc := TGpDocument.Parse(
    '<body><p id="x" style="color: red; font-size: 20px;">t</p></body>');
  try
    W := TGpWindow.Create(Doc);
    try
      CheckStr('btoa hello', 'aGVsbG8=', W.Btoa('hello'));
      CheckStr('atob hello', 'hello', W.Atob('aGVsbG8='));
      CheckStr('btoa empty', '', W.Btoa(''));
      CheckStr('atob empty', '', W.Atob(''));
      CheckStr('btoa latin1 233', '6Q==', W.Btoa(Chr(233)));
      CheckStr('btoa >255 staged failure', '', W.Btoa(Chr($0131)));
      CheckStr('atob invalid char', '', W.Atob('!!!'));
      CheckStr('atob invalid length', '', W.Atob('A==='));
      CheckStr('atob unpadded', 'hello', W.Atob('aGVsbG8'));
      CheckStr('atob whitespace', 'hello', W.Atob('aGVs bG8='));
      S := '';
      for I := 1 to 255 do
        S := S + Chr(I);
      CheckStr('btoa/atob roundtrip 1..255', S, W.Atob(W.Btoa(S)));

      // RTL-decoder delegation locked in: '+'/'/' symbols, unpadded 2- and
      // 3-character tails, '=' only as trailing padding, CRLF whitespace,
      // and btoa never wraps lines (Base64String, not Base64).
      CheckStr('atob //8=', Chr(255) + Chr(255), W.Atob('//8='));
      CheckStr('atob +/8=', Chr(251) + Chr(255), W.Atob('+/8='));
      CheckStr('atob two-char tail', Chr(0), W.Atob('AA'));
      CheckStr('atob three-char tail', Chr(0) + Chr(0), W.Atob('AAA'));
      CheckStr('atob mid = rejected', '', W.Atob('Q=Q'));
      CheckStr('atob length 5 rejected', '', W.Atob('QQQQQ'));
      CheckStr('atob padded length 5 rejected', '', W.Atob('QQQQQ='));
      CheckStr('atob crlf whitespace', 'hello', W.Atob('aGVs' + #13#10 + 'bG8='));
      var Long64 := W.Btoa(StringOfChar('A', 100));
      Check((Length(Long64) = 136) and (Pos(#13, Long64) = 0) and (Pos(#10, Long64) = 0)
        and (Long64[135] = '=') and (Long64[136] = '='), 'btoa 100B single-line padded');

      Check(not W.Closed, 'open initially');
      W.Close;
      Check(W.Closed, 'Close sets Closed');

      Sel := W.GetSelection;
      Check(Sel <> nil, 'GetSelection creates');
      Check(Sel = W.GetSelection, 'GetSelection stable');
      Check(Sel = Doc.GetSelection, 'GetSelection is the document selection');

      El := Doc.GetElementById('x');
      Check(El <> nil, 'element found');
      CS := W.GetComputedStyle(El);
      Check(CS <> nil, 'GetComputedStyle creates');
      CheckStr('computed color', 'red',
        TGpCSSStyleDeclaration(CS).GetPropertyValue('color'));
      TGpCSSStyleDeclaration(CS).Free;
      CS := W.GetDefaultComputedStyle(El);
      Check(CS <> nil, 'GetDefaultComputedStyle delegates');
      TGpCSSStyleDeclaration(CS).Free;

      ErrObj := TObject.Create;
      try
        ErrorFires := 0;
        ErrorObjFires := 0;
        W.OnError := procedure(const Ev: TGpEvent)
          begin
            Inc(ErrorFires);
            if TGpErrorEvent(Ev).Error = ErrObj then
              Inc(ErrorObjFires);
          end;
        W.ReportError(ErrObj);
        Check(ErrorFires = 1, 'ReportError fires error handler');
        Check(ErrorObjFires = 1, 'error event carries the error object');
      finally
        ErrObj.Free;
      end;
    finally
      W.Free;
    end;
  finally
    Doc.Free;
  end;

  // ==================================================================
  // Location component setters (standalone: no navigation hook, so
  // Assign mutates FHref directly and Href reads it back)
  // ==================================================================
  Doc := TGpDocument.Parse('');
  try
    W := TGpWindow.Create(Doc);
    try
      Loc := W.Location;
      Loc.Assign('http://example.test:8080/a/b?q=1#f');
      CheckStr('seeded href', 'http://example.test:8080/a/b?q=1#f', Loc.Href);

      Loc.Protocol := 'https';
      CheckStr('protocol https', 'https://example.test:8080/a/b?q=1#f', Loc.Href);
      Loc.Protocol := 'http';
      CheckStr('protocol http', 'http://example.test:8080/a/b?q=1#f', Loc.Href);
      Loc.Protocol := 'ftp';
      CheckStr('protocol ftp no-op', 'http://example.test:8080/a/b?q=1#f', Loc.Href);
      Loc.Protocol := 'https:';
      CheckStr('protocol trailing colon', 'https://example.test:8080/a/b?q=1#f', Loc.Href);
      Loc.Protocol := 'http';

      Loc.Host := 'other.test:9000';
      CheckStr('host with port', 'http://other.test:9000/a/b?q=1#f', Loc.Href);
      Loc.Host := 'plain.test';
      CheckStr('host without port drops it', 'http://plain.test/a/b?q=1#f', Loc.Href);

      Loc.HostName := 'x.test';
      CheckStr('hostname replaces host', 'http://x.test/a/b?q=1#f', Loc.Href);
      Loc.Host := 'y.test:7070';
      Loc.HostName := 'z.test';
      CheckStr('hostname keeps port', 'http://z.test:7070/a/b?q=1#f', Loc.Href);
      Loc.HostName := 'bad:name';
      CheckStr('hostname colon no-op', 'http://z.test:7070/a/b?q=1#f', Loc.Href);

      Loc.Port := '';
      CheckStr('port empty nulls', 'http://z.test/a/b?q=1#f', Loc.Href);
      Loc.Port := '8080';
      CheckStr('port set', 'http://z.test:8080/a/b?q=1#f', Loc.Href);
      Loc.Port := '80';
      CheckStr('port default nulls', 'http://z.test/a/b?q=1#f', Loc.Href);
      Loc.Port := '99999';
      CheckStr('port range no-op', 'http://z.test/a/b?q=1#f', Loc.Href);
      Loc.Port := 'abc';
      CheckStr('port non-digit no-op', 'http://z.test/a/b?q=1#f', Loc.Href);
      Loc.Port := '12x34';
      CheckStr('port truncates at non-digit', 'http://z.test:12/a/b?q=1#f', Loc.Href);
      Loc.Port := '';

      Loc.PathName := '/c/d';
      CheckStr('pathname set', 'http://z.test/c/d?q=1#f', Loc.Href);
      Loc.PathName := '/e/../f';
      CheckStr('pathname dot segments', 'http://z.test/f?q=1#f', Loc.Href);

      Loc.Search := 'z=9';
      CheckStr('search set', 'http://z.test/f?z=9#f', Loc.Href);
      Loc.Search := '?w=8';
      CheckStr('search leading ? stripped', 'http://z.test/f?w=8#f', Loc.Href);
      Loc.Search := 'v=7#new';
      CheckStr('search splits fragment', 'http://z.test/f?v=7#new', Loc.Href);
      Loc.Search := '';
      CheckStr('search empty nulls', 'http://z.test/f#new', Loc.Href);

      Loc.Hash := '#top';
      CheckStr('hash set', 'http://z.test/f#top', Loc.Href);
      Loc.Hash := 'bottom';
      CheckStr('hash optional #', 'http://z.test/f#bottom', Loc.Href);
      Loc.Hash := '#bottom';
      CheckStr('hash unchanged no-op', 'http://z.test/f#bottom', Loc.Href);
    finally
      W.Free;
    end;
  finally
    Doc.Free;
  end;

  // ==================================================================
  // matchMedia: default context, viewport context, resize re-evaluation
  // ==================================================================
  Doc := TGpDocument.Parse('<body><p>t</p></body>');
  try
    W := TGpWindow.Create(Doc);
    GpSetDocumentWindowTarget(Doc, W); // Doc now owns W; free Doc only
    MQL := W.MatchMedia('(min-width: 100px)');
    Check(MQL <> nil, 'MatchMedia creates');
    Check(MQL.Matches, 'MatchMedia default width matches');
    MQL2 := W.MatchMedia('(min-width: 2000px)');
    Check(not MQL2.Matches, 'MatchMedia beyond default width');

    VP := TGpViewport.Create(200, 120);
    try
      W.Viewport := VP;
      VP.AttachToDocument(Doc);
      MQL3 := W.MatchMedia('(max-width: 300px)');
      Check(MQL3.Matches, 'MatchMedia viewport width matches');
      VP.Resize(2000, 1200); // fires 'resize' -> tracked MQLs re-evaluate
      Check(not MQL3.Matches, 'resize re-evaluates MQL');
      Check(MQL.Matches, 'still-matching MQL stays');
      Check(MQL2.Matches, 'min-width 2000 now matches');
    finally
      VP.Free;
    end;
  finally
    Doc.Free;
  end;

  // ==================================================================
  // scroll family
  // ==================================================================
  Doc := TGpDocument.Parse(
    '<style>#tall { width: 50px; height: 600px; }' +
    '#wide { width: 800px; height: 20px; }</style>' +
    '<body><div id="tall"></div><div id="wide"></div></body>');
  try
    W := TGpWindow.Create(Doc);
    VP := TGpViewport.Create(200, 120);
    try
      W.Viewport := VP;
      VP.AttachToDocument(Doc);
      Check(VP.ScrollLimit.Top > 100, 'tall content scrollable');
      Check(VP.ScrollLimit.Left > 100, 'wide content scrollable');

      W.ScrollTo(0, 50);
      Check(Near(W.ScrollY, 50), 'ScrollTo(x,y)');
      Check(Near(W.ScrollX, 0), 'ScrollTo x');

      W.ScrollTo('{"left":10,"top":30}');
      Check(Near(W.ScrollX, 10) and Near(W.ScrollY, 30), 'ScrollTo(options)');

      W.ScrollTo('{"top":999999}');
      Check(Near(W.ScrollY, VP.ScrollLimit.Top), 'ScrollTo clamped');

      W.Scroll('{"top":40}');
      Check(Near(W.ScrollY, 40), 'Scroll(options)');
      W.Scroll(0, 20);
      Check(Near(W.ScrollY, 20), 'Scroll(x,y)');

      W.ScrollBy('{"top":25}');
      Check(Near(W.ScrollY, 45), 'ScrollBy(options)');
      W.ScrollBy('{"left":5,"top":5}');
      Check(Near(W.ScrollX, 5) and Near(W.ScrollY, 50), 'ScrollBy deltas');
      W.ScrollBy('{}');
      Check(Near(W.ScrollX, 5) and Near(W.ScrollY, 50), 'ScrollBy zero delta no-op');
      W.ScrollBy('{"behavior":"smooth"}');
      Check(Near(W.ScrollX, 5) and Near(W.ScrollY, 50), 'ScrollBy behavior-only no-op');

      // System.JSON reader: a wrong-typed value and malformed JSON are
      // rejected (no coercion); an unspecified member keeps the position.
      W.ScrollTo('{"left":"99","top":99}');
      Check(Near(W.ScrollX, 5) and Near(W.ScrollY, 99), 'ScrollTo string left rejected (no coercion)');
      W.ScrollTo('{');
      Check(Near(W.ScrollX, 5) and Near(W.ScrollY, 99), 'ScrollTo malformed JSON rejected');

      W.ScrollTo(0, 0);
      W.ScrollByPages(1);
      Check(Near(W.ScrollY, 120), 'ScrollByPages 1');
      W.ScrollByPages(2);
      Check(Near(W.ScrollY, 360), 'ScrollByPages 2 more');

      W.ScrollTo(0, 0);
      W.ScrollByLines(1);
      Check(W.ScrollY > 0, 'ScrollByLines moves');
      Check(Near(W.ScrollY, 19.2, 0.5), 'ScrollByLines ~19.2px (16 * 1.2)');

      W.Scroll;
      Check(Near(W.ScrollY, 19.2, 0.5), 'Scroll() no-arg no-op');
    finally
      VP.Free;
    end;
    W.Free;
  finally
    Doc.Free;
  end;

  // ==================================================================
  // timers / rAF / microtask / idle (GpDefaultEventLoop)
  // ==================================================================
  Doc := TGpDocument.Parse('');
  try
    W := TGpWindow.Create(Doc);
    try
      // setTimeout
      TimerFires := 0;
      H := W.SetTimeout(procedure begin Inc(TimerFires); end, 100, []);
      Check(H <> 0, 'SetTimeout handle');
      GpDefaultEventLoop.AdvanceTimeMs(50);
      Check(TimerFires = 0, 'timeout not early');
      GpDefaultEventLoop.AdvanceTimeMs(50);
      Check(TimerFires = 1, 'timeout fires at due');

      // clearTimeout
      H := W.SetTimeout(procedure begin Inc(TimerFires); end, 100, []);
      W.ClearTimeout(H);
      GpDefaultEventLoop.AdvanceTimeMs(200);
      Check(TimerFires = 1, 'ClearTimeout cancels');

      // negative delay clamps to 0
      H := W.SetTimeout(procedure begin Inc(TimerFires); end, -5, []);
      Check(H <> 0, 'negative timeout handle');
      GpDefaultEventLoop.RunDueTimers;
      Check(TimerFires = 2, 'negative timeout runs now');

      // setInterval
      IntervalFires := 0;
      H := W.SetInterval(procedure begin Inc(IntervalFires); end, 50, []);
      GpDefaultEventLoop.AdvanceTimeMs(50);
      Check(IntervalFires = 1, 'interval first tick');
      GpDefaultEventLoop.AdvanceTimeMs(100);
      Check(IntervalFires = 3, 'interval repeats');
      W.ClearInterval(H);
      GpDefaultEventLoop.AdvanceTimeMs(200);
      Check(IntervalFires = 3, 'ClearInterval stops');

      // requestAnimationFrame
      RafFires := 0;
      H2 := W.RequestAnimationFrame(procedure begin Inc(RafFires); end);
      Check(H2 <> 0, 'RequestAnimationFrame handle');
      GpDefaultEventLoop.AdvanceTimeMs(16);
      Check(RafFires = 1, 'rAF fires after a frame');
      H2 := W.RequestAnimationFrame(procedure begin Inc(RafFires); end);
      W.CancelAnimationFrame(H2);
      GpDefaultEventLoop.AdvanceTimeMs(50);
      Check(RafFires = 1, 'CancelAnimationFrame');

      // queueMicrotask
      MicroFires := 0;
      W.QueueMicrotask(procedure begin Inc(MicroFires); end);
      Check(MicroFires = 0, 'microtask not synchronous');
      GpDefaultEventLoop.RunMicrotasks;
      Check(MicroFires = 1, 'microtask drains');

      // idle callback
      IdleFires := 0;
      H := W.RequestIdleCallback(procedure begin Inc(IdleFires); end);
      Check(H <> 0, 'RequestIdleCallback handle');
      GpDefaultEventLoop.RunDueTimers;
      Check(IdleFires = 1, 'idle callback runs at drain');
      H := W.RequestIdleCallback(procedure begin Inc(IdleFires); end);
      W.CancelIdleCallback(H);
      GpDefaultEventLoop.RunDueTimers;
      Check(IdleFires = 1, 'CancelIdleCallback');
    finally
      W.Free; // cancels every owned handle
    end;

    // handles are cancelled on window destruction
    TimerFires := 0;
    W := TGpWindow.Create(Doc);
    W.SetTimeout(procedure begin Inc(TimerFires); end, 1000, []);
    W.Free;
    GpDefaultEventLoop.AdvanceTimeMs(2000);
    Check(TimerFires = 0, 'destroy cancels pending timers');
  finally
    Doc.Free;
  end;

  // ==================================================================
  // window-control sink (64.d): focus/blur/stop/move/resize forward to
  // the embedder; no-ops without a sink
  // ==================================================================
  Doc := TGpDocument.Parse('');
  try
    W := TGpWindow.Create(Doc);
    try
      CtrlCalls := 0;
      LastCtrlAction := gpWinCtrlFocus;
      LastCtrlX := -1;
      LastCtrlY := -1;
      W.WindowControlHandler := procedure(AAction: TGpWindowControlAction;
        AX, AY: Integer)
        begin
          Inc(CtrlCalls);
          LastCtrlAction := AAction;
          LastCtrlX := AX;
          LastCtrlY := AY;
        end;

      W.Focus;
      Check((CtrlCalls = 1) and (LastCtrlAction = gpWinCtrlFocus),
        'Focus -> sink');
      W.Blur;
      Check((CtrlCalls = 2) and (LastCtrlAction = gpWinCtrlBlur),
        'Blur -> sink');
      W.Stop;
      Check((CtrlCalls = 3) and (LastCtrlAction = gpWinCtrlStop),
        'Stop -> sink');
      W.MoveTo(120, 80);
      Check((CtrlCalls = 4) and (LastCtrlAction = gpWinCtrlMoveTo)
        and (LastCtrlX = 120) and (LastCtrlY = 80), 'MoveTo -> sink coords');
      W.MoveBy(-10, 5);
      Check((CtrlCalls = 5) and (LastCtrlAction = gpWinCtrlMoveBy)
        and (LastCtrlX = -10) and (LastCtrlY = 5), 'MoveBy -> sink coords');
      W.ResizeTo(640, 480);
      Check((CtrlCalls = 6) and (LastCtrlAction = gpWinCtrlResizeTo)
        and (LastCtrlX = 640) and (LastCtrlY = 480), 'ResizeTo -> sink coords');
      W.ResizeBy(30, -20);
      Check((CtrlCalls = 7) and (LastCtrlAction = gpWinCtrlResizeBy)
        and (LastCtrlX = 30) and (LastCtrlY = -20), 'ResizeBy -> sink coords');

      // no sink installed: every call is a no-op
      W.WindowControlHandler := nil;
      W.Focus;
      W.Blur;
      W.Stop;
      W.MoveTo(1, 2);
      W.MoveBy(3, 4);
      W.ResizeTo(5, 6);
      W.ResizeBy(7, 8);
      Check(CtrlCalls = 7, 'no sink: calls are no-ops');
    finally
      W.Free;
    end;
  finally
    Doc.Free;
  end;

  // ==================================================================
  // IdleDeadline on the event-loop clock + deadline-carrying idle
  // callback (64.d)
  // ==================================================================
  TestLoop := TGpEventLoop.Create;
  try
    Deadline := TGpIdleDeadline.Create(TestLoop, 50);
    try
      Check(Near(Deadline.TimeRemaining, 50), 'deadline armed at 50ms');
      TestLoop.AdvanceTimeMs(20);
      Check(Near(Deadline.TimeRemaining, 30), 'deadline counts down');
      TestLoop.AdvanceTimeMs(100);
      Check(Near(Deadline.TimeRemaining, 0), 'deadline clamps at 0');
    finally
      Deadline.Free;
    end;

    Doc := TGpDocument.Parse('');
    try
      W := TGpWindow.Create(Doc);
      try
        DeadlineSeen := False;
        DeadlineRemaining := -1;
        H := W.RequestIdleCallback(procedure(const ADeadline: TGpIdleDeadline)
          begin
            DeadlineSeen := True;
            DeadlineRemaining := ADeadline.TimeRemaining;
          end);
        Check(H <> 0, 'deadline idle callback handle');
        GpDefaultEventLoop.RunDueTimers;
        Check(DeadlineSeen, 'deadline callback runs at drain');
        Check(Near(DeadlineRemaining, 50), 'callback deadline ~50ms');
      finally
        W.Free; // cancels the tracked handle
      end;
    finally
      Doc.Free;
    end;
  finally
    TestLoop.Free;
  end;

  // ==================================================================
  // CloseWatcher
  // ==================================================================
  Opts := Default(TGpCloseWatcherOptions);
  CW := TGpCloseWatcher.Create(Opts);
  try
    CancelFires := 0;
    CloseFires := 0;
    CW.OnCancel := procedure(const Ev: TGpEvent) begin Inc(CancelFires); end;
    CW.OnClose := procedure(const Ev: TGpEvent) begin Inc(CloseFires); end;
    CW.RequestClose;
    Check(CancelFires = 1, 'RequestClose fires cancel');
    Check(CloseFires = 1, 'RequestClose fires close');
    CW.RequestClose;
    Check(CancelFires = 1, 'closed watcher inactive (cancel)');
    Check(CloseFires = 1, 'closed watcher inactive (close)');
  finally
    CW.Free;
  end;

  CW := TGpCloseWatcher.Create(Default(TGpCloseWatcherOptions));
  try
    CancelFires := 0;
    CloseFires := 0;
    CW.OnCancel := procedure(const Ev: TGpEvent)
      begin
        Inc(CancelFires);
        Ev.PreventDefault;
      end;
    CW.OnClose := procedure(const Ev: TGpEvent) begin Inc(CloseFires); end;
    CW.RequestClose;
    Check(CancelFires = 1, 'prevented cancel fires');
    Check(CloseFires = 0, 'prevented cancel: no close');
    CW.RequestClose;
    Check(CancelFires = 2, 'still active after prevented cancel');
    Check(CloseFires = 0, 'still no close');
  finally
    CW.Free;
  end;

  CW := TGpCloseWatcher.Create(Default(TGpCloseWatcherOptions));
  try
    CancelFires := 0;
    CloseFires := 0;
    CW.Destroy; // WebIDL destroy(): deactivate without events
    CW.RequestClose;
    Check(CancelFires = 0, 'destroyed watcher: no cancel');
    Check(CloseFires = 0, 'destroyed watcher: no close');
    CW.Close;
    Check(CloseFires = 0, 'destroyed watcher Close no-op');
  finally
    CW.Free;
  end;

  Ctrl := TGpAbortController.Create;
  try
    Opts := Default(TGpCloseWatcherOptions);
    Opts.Signal := Ctrl.Signal;
    CW := TGpCloseWatcher.Create(Opts);
    try
      CloseFires := 0;
      CW.OnClose := procedure(const Ev: TGpEvent) begin Inc(CloseFires); end;
      Ctrl.Abort('test');
      Check(CloseFires = 0, 'abort fires no close');
      CW.RequestClose;
      Check(CloseFires = 0, 'aborted signal: watcher inactive');
    finally
      CW.Free;
    end;
  finally
    Ctrl.Free;
  end;

  Ctrl := TGpAbortController.Create;
  try
    Ctrl.Abort('pre');
    Opts := Default(TGpCloseWatcherOptions);
    Opts.Signal := Ctrl.Signal;
    CW := TGpCloseWatcher.Create(Opts);
    try
      CloseFires := 0;
      CW.RequestClose;
      Check(CloseFires = 0, 'born-inactive watcher never closes');
    finally
      CW.Free;
    end;
  finally
    Ctrl.Free;
  end;

  // ==================================================================
  // Navigation API through TGpBrowsingContext
  // ==================================================================
  Loader := TGpLoader.Create(MockFactory);
  try
    // ---- initial state + push navigate + entries/keys ----
    Ctx := TGpBrowsingContext.Create(Loader);
    try
      Nav := Ctx.Window.Navigation;
      Check(Nav <> nil, 'Navigation exists');
      E := Nav.Entries;
      Check(Length(E) = 1, 'initial entries 1');
      Check(Nav.CurrentEntry <> nil, 'initial current entry');
      CheckStr('initial entry url', 'about:blank', Nav.CurrentEntry.Url);
      Check(not Nav.CanGoBack and not Nav.CanGoForward, 'no traverse initially');
      Check(E[0].Key <> '', 'entry key non-empty');

      NavEventFires := 0;
      SeenDestType := '';
      Nav.OnNavigate := procedure(const Ev: TGpEvent)
        begin
          Inc(NavEventFires);
          SeenDestType := TGpNavigateEvent(Ev).NavigationType;
          SeenDestUrl := TGpNavigateEvent(Ev).Destination.Url;
        end;
      Ctx.Window.Navigation.Navigate('http://example.test/a');
      Check(NavEventFires = 1, 'navigate event fired');
      CheckStr('navigate type push', 'push', SeenDestType);
      CheckStr('navigate destination', 'http://example.test/a', SeenDestUrl);
      CheckStr('url after navigate', 'http://example.test/a', Ctx.Url);

      NavA := Ctx.Window.Navigation;
      E := NavA.Entries;
      Check(Length(E) = 2, 'entries 2 after push');
      CheckStr('entry 1 url', 'http://example.test/a', E[1].Url);
      Check(not E[1].SameDocument, 'pushed entry cross-document');
      Check(E[0].Key <> E[1].Key, 'entry keys unique');
      CheckStr('current entry url', 'http://example.test/a', NavA.CurrentEntry.Url);
      Check(NavA.CanGoBack, 'can go back');
      Check(not NavA.CanGoForward, 'no forward');
    finally
      Ctx.Free;
    end;

    // ---- interception + navigateerror ----
    Ctx := TGpBrowsingContext.Create(Loader);
    try
      Ctx.Navigate('http://example.test/a');
      NavA := Ctx.Window.Navigation;
      InterceptNext := True;
      NavEventFires := 0;
      NavA.OnNavigate := procedure(const Ev: TGpEvent)
        begin
          Inc(NavEventFires);
          if InterceptNext then
            TGpNavigateEvent(Ev).Intercept;
        end;
      NavA.Navigate('http://example.test/b');
      Check(NavEventFires = 1, 'navigate event fired (intercept)');
      CheckStr('intercepted: url unchanged', 'http://example.test/a', Ctx.Url);
      Check(Length(NavA.Entries) = 2, 'intercepted: no new entry');

      InterceptNext := False;
      NavErrorFires := 0;
      NavA.OnNavigateError := procedure(const Ev: TGpEvent) begin Inc(NavErrorFires); end;
      NavA.Navigate('http://example.test/fail');
      Check(NavErrorFires = 1, 'navigateerror on failure');
      CheckStr('url unchanged after failure', 'http://example.test/a', Ctx.Url);
    finally
      Ctx.Free;
    end;

    // ---- traversal: back + traverseTo + currententrychange ----
    Ctx := TGpBrowsingContext.Create(Loader);
    try
      Ctx.Navigate('http://example.test/a');
      NavA := Ctx.Window.Navigation;
      KeyA := NavA.Entries[1].Key;

      EntryChangeFires := 0;
      NavSuccessFires := 0;
      SeenFromUrl := '';
      SeenNavigationType := '';
      NavA.OnCurrentEntryChange := procedure(const Ev: TGpEvent)
        begin
          Inc(EntryChangeFires);
          var CE := TGpNavigationCurrentEntryChangeEvent(Ev);
          SeenNavigationType := CE.NavigationType;
          if CE.From <> nil then
            SeenFromUrl := CE.From.Url;
        end;
      NavA.OnNavigateSuccess := procedure(const Ev: TGpEvent) begin Inc(NavSuccessFires); end;
      NavA.Back;
      Check(EntryChangeFires = 1, 'currententrychange on traverse');
      CheckStr('traverse nav type', 'traverse', SeenNavigationType);
      CheckStr('traverse from', 'http://example.test/a', SeenFromUrl);
      Check(NavSuccessFires = 1, 'navigatesuccess on traverse');
      CheckStr('url after back', 'about:blank', Ctx.Url);
      Check(NavA.CanGoForward, 'can go forward after back');

      // traverseTo the /a entry from the blank window's navigation
      NavB := Ctx.Window.Navigation;
      EntryChangeFires := 0;
      NavB.OnCurrentEntryChange := procedure(const Ev: TGpEvent) begin Inc(EntryChangeFires); end;
      NavB.TraverseTo(KeyA);
      Check(EntryChangeFires = 1, 'currententrychange on traverseTo');
      CheckStr('traverseTo url', 'http://example.test/a', Ctx.Url);

      // unknown key + current key: no-ops
      NavC := Ctx.Window.Navigation;
      NavC.TraverseTo('no-such-key');
      CheckStr('unknown key no-op', 'http://example.test/a', Ctx.Url);
      NavC.TraverseTo(KeyA);
      CheckStr('current key no-op', 'http://example.test/a', Ctx.Url);
    finally
      Ctx.Free;
    end;

    // ---- same-document push + updateCurrentEntry ----
    StateA := nil;
    Ctx := TGpBrowsingContext.Create(Loader);
    try
      Ctx.Navigate('http://example.test/a');
      NavRes := Ctx.PushSameDocumentEntry('/pushed?q=1');
      Check(NavRes.IsOk, 'push same-document');
      NavC := Ctx.Window.Navigation;
      E := NavC.Entries;
      Check(Length(E) = 3, 'entries 3 after pushState');
      Check(E[2].SameDocument, 'pushed entry same-document');
      CheckStr('pushed entry url', 'http://example.test/pushed?q=1', E[2].Url);

      StateA := TObject.Create;
      NavC.UpdateCurrentEntry(StateA);
      Check(NavC.CurrentEntry.GetState = StateA, 'updateCurrentEntry state');
      Check(Ctx.Entry(Ctx.HistoryIndex).State = StateA, 'context entry state');
    finally
      Ctx.Free;
      StateA.Free; // borrowed by the (now freed) context; the test owns it
    end;

    // ---- replace (UAF path) + reload ----
    Ctx := TGpBrowsingContext.Create(Loader);
    try
      Ctx.Navigate('http://example.test/r1');
      Nav := Ctx.Window.Navigation;
      NavEventFires := 0;
      SeenDestType := '';
      Nav.OnNavigate := procedure(const Ev: TGpEvent)
        begin
          Inc(NavEventFires);
          SeenDestType := TGpNavigateEvent(Ev).NavigationType;
        end;
      // Replace frees the r1 document (and its window/navigation) mid-call;
      // touch nothing on Nav afterwards.
      Nav.Navigate('http://example.test/r2', '{"replace":true}');
      Check(NavEventFires = 1, 'navigate fired before replace');
      CheckStr('replace nav type', 'replace', SeenDestType);
      CheckStr('replace url', 'http://example.test/r2', Ctx.Url);
      NavA := Ctx.Window.Navigation;
      Check(Length(NavA.Entries) = 2, 'replace keeps length');
      CheckStr('replace entry url', 'http://example.test/r2', NavA.CurrentEntry.Url);

      // reload replaces the current document; success returns without events
      NavEventFires := 0;
      NavA.OnNavigate := procedure(const Ev: TGpEvent)
        begin
          Inc(NavEventFires);
          SeenDestType := TGpNavigateEvent(Ev).NavigationType;
        end;
      NavA.Reload;
      Check(NavEventFires = 1, 'navigate fired before reload');
      CheckStr('reload nav type', 'reload', SeenDestType);
      CheckStr('reload url', 'http://example.test/r2', Ctx.Url);
      NavB := Ctx.Window.Navigation;
      Check(Length(NavB.Entries) = 2, 'reload keeps length');
    finally
      Ctx.Free;
    end;

    // ---- Location setters route through the context ----
    Ctx := TGpBrowsingContext.Create(Loader);
    try
      Ctx.Navigate('http://example.test:8080/a/b?q=1#f');
      Loc := Ctx.Window.Location;
      Loc.Protocol := 'https';
      CheckStr('ctx protocol', 'https://example.test:8080/a/b?q=1#f', Ctx.Url);

      Loc := Ctx.Window.Location;
      Loc.Host := 'other.test:9000';
      CheckStr('ctx host', 'https://other.test:9000/a/b?q=1#f', Ctx.Url);

      Loc := Ctx.Window.Location;
      Loc.PathName := '/c';
      CheckStr('ctx pathname', 'https://other.test:9000/c?q=1#f', Ctx.Url);

      Loc := Ctx.Window.Location;
      Loc.Search := 'z=9';
      CheckStr('ctx search', 'https://other.test:9000/c?z=9#f', Ctx.Url);

      Loc := Ctx.Window.Location;
      Loc.Hash := '#top';
      CheckStr('ctx hash', 'https://other.test:9000/c?z=9#top', Ctx.Url);
    finally
      Ctx.Free;
    end;
  finally
    Loader.Free;
  end;

  // ==================================================================
  // navigator MimeType/Plugin built-in registry (64.d, HTML 8.10.1.6
  // PDF viewing support)
  // ==================================================================
  // default: no PDF viewer -> empty arrays, pdfViewerEnabled false
  Nav2 := TGpNavigator.Create;
  try
    Check(not Nav2.PdfViewerEnabled, 'pdfViewerEnabled default false');
    Check(Nav2.MimeTypes.Length = 0, 'mimeTypes empty by default');
    Check(Nav2.Plugins.Length = 0, 'plugins empty by default');
    Check(Nav2.MimeTypes.Item(0) = nil, 'mime item out of range nil');
    Check(Nav2.MimeTypes.NamedItem('application/pdf') = nil,
      'mime namedItem nil');
    Check(Nav2.Plugins.Item(0) = nil, 'plugin item out of range nil');
    Check(Nav2.Plugins.NamedItem('PDF Viewer') = nil, 'plugin namedItem nil');
    Check(not Nav2.JavaEnabled, 'javaEnabled false (spec constant)');
    Nav2.Plugins.Refresh; // spec no-op: must not throw or change state
    Check(Nav2.Plugins.Length = 0, 'Refresh keeps empty registry');
  finally
    Nav2.Free;
  end;

  GpPdfViewerSupported := True;
  try
    Nav2 := TGpNavigator.Create;
    try
      Check(Nav2.PdfViewerEnabled, 'pdfViewerEnabled true when supported');
      Check(Nav2.MimeTypes.Length = 2, 'two PDF viewer mime types');
      Check(Nav2.Plugins.Length = 5, 'five PDF viewer plugins');

      MT0 := Nav2.MimeTypes.Item(0);
      P0 := Nav2.Plugins.Item(0);
      Check(MT0 <> nil, 'mime item 0');
      Check(P0 <> nil, 'plugin item 0');
      CheckStr('mime type', 'application/pdf', MT0.Type_);
      CheckStr('mime description', 'Portable Document Format', MT0.Description);
      CheckStr('mime suffixes', 'pdf', MT0.Suffixes);
      Check(MT0.EnabledPlugin = P0, 'mime enabledPlugin = generic PDF Viewer');
      CheckStr('mime type 1', 'text/pdf', Nav2.MimeTypes.Item(1).Type_);

      // namedItem is case-sensitive exact match (Gecko nsMimeTypeArray)
      Check(Nav2.MimeTypes.NamedItem('application/pdf') = MT0,
        'mime namedItem');
      Check(Nav2.MimeTypes.NamedItem('text/pdf') = Nav2.MimeTypes.Item(1),
        'mime namedItem second');
      Check(Nav2.MimeTypes.NamedItem('Application/PDF') = nil,
        'mime namedItem case-sensitive');
      Check(Nav2.MimeTypes.Item(-1) = nil, 'mime item negative nil');
      Check(Nav2.MimeTypes.Item(2) = nil, 'mime item past end nil');

      // plugin fields + shared mime registry delegation
      CheckStr('plugin name', 'PDF Viewer', P0.Name);
      CheckStr('plugin description', 'Portable Document Format',
        P0.Description);
      CheckStr('plugin filename', 'internal-pdf-viewer', P0.Filename);
      Check(P0.Length = 2, 'plugin length = shared mime count');
      Check(P0.Item(0) = MT0, 'plugin item delegates');
      Check(P0.NamedItem('text/pdf') = Nav2.MimeTypes.Item(1),
        'plugin namedItem delegates');
      Check(Nav2.Plugins.NamedItem('PDF Viewer') = P0, 'plugin namedItem');
      Check(Nav2.Plugins.NamedItem('pdf viewer') = nil,
        'plugin namedItem case-sensitive');
      P0 := Nav2.Plugins.Item(4); // reuse: last plugin in the list
      Check(P0 <> nil, 'plugin item 4');
      CheckStr('plugin name 4', 'WebKit built-in PDF', P0.Name);
      Nav2.Plugins.Refresh; // still a no-op with a populated registry
      Check(Nav2.Plugins.Length = 5, 'Refresh keeps populated registry');
    finally
      Nav2.Free;
    end;
  finally
    GpPdfViewerSupported := False;
  end;

  Writeln('OK GpWindowSurfaceTests');
end.