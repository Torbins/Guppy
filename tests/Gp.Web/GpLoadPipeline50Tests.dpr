{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

// Step 50: load pipeline - chunk-fed incremental parse with progressive
// snapshots, <link rel=stylesheet> + <style> loading before scripts,
// script execution (blocking -> async -> defer, type/nomodule/module/
// failing-load filtering, error tolerance), and lifecycle events
// (readystatechange, DOMContentLoaded, load, pageshow, pagehide,
// beforeunload cancelation, unload; persisted transitions on traversal).
// HTTP is served by a canned mock sink that logs requests into the same
// ordered log the stub script executor and event listeners append to.

program GpLoadPipeline50Tests;

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

uses
  System.SysUtils, System.Classes, System.SyncObjs,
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
  Log: TArray<string>;
  PreventUnload: Boolean;
  LoadingSnapshots: Integer;
  SawParsedPhase, SawInteractivePhase, SawCompletePhase: Boolean;
  LogLock: TObject;
  BlockingRequested, BlockingExecuted: TEvent;
  OverlapObserved, ImageDidNotBlockScript: Boolean;

procedure AddLog(const S: string);
begin
  TMonitor.Enter(LogLock);
  try
    SetLength(Log, Length(Log) + 1);
    Log[High(Log)] := S;
  finally
    TMonitor.Exit(LogLock);
  end;
end;

function LogIndex(const S: string): Integer;
var
  I: Integer;
begin
  Result := -1;
  for I := 0 to High(Log) do
    if Log[I] = S then
      Exit(I);
end;

function LogCount(const S: string): Integer;
var
  I: Integer;
begin
  Result := 0;
  for I := 0 to High(Log) do
    if Log[I] = S then
      Inc(Result);
end;

function ReadyStateName(AState: TGpReadyState): string;
begin
  case AState of
    gpReadyLoading: Result := 'loading';
    gpReadyInteractive: Result := 'interactive';
  else
    Result := 'complete';
  end;
end;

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
  AddLog('GET ' + UrlStr);
  Resp := Default(TGpResponse);
  Resp.StatusCode := 200;
  Resp.StatusText := 'OK';
  Resp.Url := ARequest.Url;
  Resp.Headers := Default(TGpHeaders);
  Resp.Headers.Add('Content-Type', 'text/html');
  if Pos('/fail', UrlStr) > 0 then
    Exit(TGpResult<TGpResponse, TGpNetError>.Err(
      TGpNetError.Create(GpNetConnectionFailed, 'mock connection failure')));
  if Pos('/style.css', UrlStr) > 0 then
  begin
    if BlockingRequested <> nil then
      OverlapObserved := BlockingRequested.WaitFor(2000) = wrSignaled;
    Resp.Headers.Clear;
    Resp.Headers.Add('Content-Type', 'text/css');
    Body := 'p { color: blue; }';
  end
  else if Pos('/blocking.js', UrlStr) > 0 then
  begin
    if BlockingRequested <> nil then
      BlockingRequested.SetEvent;
    Body := '/*b2*/';
  end
  else if Pos('/async.js', UrlStr) > 0 then
    Body := '/*a1*/'
  else if Pos('/defer.js', UrlStr) > 0 then
    Body := '/*d1*/'
  else if UrlStr.EndsWith('/late.png') or UrlStr.EndsWith('/early.png') then
  begin
    if UrlStr.EndsWith('/early.png') and (BlockingExecuted <> nil) then
      ImageDidNotBlockScript := BlockingExecuted.WaitFor(2000) = wrSignaled;
    Resp.Headers.Clear;
    Resp.Headers.Add('Content-Type', 'image/png');
    Body := 'mock image bytes';
  end
  else if Pos('/page2', UrlStr) > 0 then
    Body := '<title>P2</title><p>two</p>'
  else if Pos('/errpage', UrlStr) > 0 then
    Body := '<title>ErrP</title><script>/*boom*/</script><p>x</p>'
  else if Pos('/page', UrlStr) > 0 then
    Body := '<title>Pipe</title>' +
      '<link rel="stylesheet" href="/style.css">' +
      '<link rel="stylesheet" href="/style.css" disabled>' +
      '<style>#x { margin: 0; }</style>' +
      '<script>/*b1*/</script>' +
      '<script src="/blocking.js"></script>' +
      '<script async src="/async.js"></script>' +
      '<script defer src="/defer.js"></script>' +
      '<script type="application/json">{"k":1}</script>' +
      '<script type="module">/*mod*/</script>' +
      '<script src="/fail.js"></script>' +
      '<p id="x">hi</p><img id="picture" src="/early.png">'
  else
    Body := '<title>other</title><p>o</p>';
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

procedure AttachLifecycleListeners(ADoc: TGpDocument);
begin
  ADoc.AddEventListener('readystatechange',
    procedure(const E: TGpEvent)
    begin
      AddLog('rsc:' + ReadyStateName(TGpDocument(E.CurrentTarget).ReadyState));
    end);
  ADoc.AddEventListener('DOMContentLoaded',
    procedure(const E: TGpEvent) begin AddLog('dcl'); end);
  ADoc.WindowTarget.AddEventListener('load',
    procedure(const E: TGpEvent) begin AddLog('load'); end);
  ADoc.WindowTarget.AddEventListener('pageshow',
    procedure(const E: TGpEvent)
    begin
      if E is TGpPageTransitionEvent then
        AddLog('pageshow:' + BoolToStr(TGpPageTransitionEvent(E).Persisted, True))
      else
        AddLog('pageshow:?');
    end);
  ADoc.WindowTarget.AddEventListener('pagehide',
    procedure(const E: TGpEvent)
    begin
      if E is TGpPageTransitionEvent then
        AddLog('pagehide:' + BoolToStr(TGpPageTransitionEvent(E).Persisted, True))
      else
        AddLog('pagehide:?');
    end);
  ADoc.WindowTarget.AddEventListener('unload',
    procedure(const E: TGpEvent) begin AddLog('unload'); end);
  ADoc.WindowTarget.AddEventListener('beforeunload',
    procedure(const E: TGpEvent)
    begin
      AddLog('beforeunload');
      if PreventUnload then
        E.PreventDefault;
    end);
end;

var
  Loader: TGpLoader;
  Ctx, Ctx2: TGpBrowsingContext;
  Nav: TGpNavResult;
  LinkEl: TGpHTMLLinkElement;
  StyleEl: TGpHTMLStyleElement;
  PEl: TGpElement;
  ImageBytes: TBytes;
  IStyle, IB1, IB2, IA1, ID1, IDcl, ILoad: Integer;

begin
  ReportMemoryLeaksOnShutdown := True;
  Log := nil;
  PreventUnload := False;
  LoadingSnapshots := 0;
  SawParsedPhase := False;
  SawInteractivePhase := False;
  SawCompletePhase := False;

  Loader := TGpLoader.Create(MockFactory);
  LogLock := TObject.Create;
  try
    Ctx := TGpBrowsingContext.Create(Loader);
    try
      Ctx.LoadChunkSize := 24;
      Ctx.SetScriptExecutor(
        function(ADoc: TGpDocument; const ASource, ABaseUrl: string): TGpScriptResult
        begin
          AddLog('EXEC ' + ASource);
          if ASource = '/*b1*/' then
            ADoc.GetElementById('picture').SetAttribute('src', '/late.png');
          if (ASource = '/*b2*/') and (BlockingExecuted <> nil) then
            BlockingExecuted.SetEvent;
          Result.Ok := ASource <> '/*boom*/';
          if Result.Ok then
            Result.ErrorMessage := ''
          else
            Result.ErrorMessage := 'stub boom';
        end);
      Ctx.ProgressCallback := procedure(AContext: TGpBrowsingContext;
        ADocument: TGpDocument; APhase: TGpLoadPhase;
        ABytesDone, ABytesTotal: Int64)
        begin
          case APhase of
            gpLoadPhaseLoading:
              begin
                Inc(LoadingSnapshots);
                Check(ADocument <> nil, 'snapshot document during callback');
                Check(ADocument.URL <> '', 'snapshot has URL during callback');
              end;
            gpLoadPhaseParsed:
              begin
                SawParsedPhase := True;
                AttachLifecycleListeners(ADocument);
              end;
            gpLoadPhaseInteractive:
              SawInteractivePhase := True;
            gpLoadPhaseComplete:
              SawCompletePhase := True;
          end;
        end;

      // ---------- full pipeline on /page ----------
      BlockingRequested := TEvent.Create;
      try
        BlockingExecuted := TEvent.Create;
        try
          Nav := Ctx.Navigate('http://example.test/page');
          Check(OverlapObserved, 'script request started before stylesheet response');
          Check(ImageDidNotBlockScript, 'script did not wait for the image response');
        finally
          FreeAndNil(BlockingExecuted);
        end;
      finally
        FreeAndNil(BlockingRequested);
      end;
      Check(Nav.IsOk, 'navigate /page ok');
      Check(Ctx.Document.ReadyState = gpReadyComplete, 'readyState complete after load');
      Check(Ctx.Document.TryGetImageResource('http://example.test/late.png', ImageBytes) and
        (Length(ImageBytes) > 0), 'script-updated image URL is loaded');
      Check(not Ctx.Document.TryGetImageResource('http://example.test/early.png', ImageBytes),
        'superseded image response is not applied');
      Check(LoadingSnapshots >= 3, 'progressive snapshots delivered');
      Check(SawParsedPhase and SawInteractivePhase and SawCompletePhase, 'all progress phases seen');

      IStyle := LogIndex('GET http://example.test/style.css');
      IB1 := LogIndex('EXEC /*b1*/');
      IB2 := LogIndex('EXEC /*b2*/');
      IA1 := LogIndex('EXEC /*a1*/');
      ID1 := LogIndex('EXEC /*d1*/');
      Check(IStyle >= 0, 'stylesheet fetched');
      Check(LogCount('GET http://example.test/style.css') = 1, 'disabled link not fetched');
      Check((IB1 > IStyle) and (IB2 > IB1) and (IA1 > IB2) and (ID1 > IA1),
        'script order stylesheet < blocking < async < defer');
      Check(LogIndex('rsc:interactive') > IA1, 'interactive after async scripts');
      Check(LogIndex('rsc:interactive') < ID1, 'interactive before defer scripts');
      IDcl := LogIndex('dcl');
      Check(IDcl > ID1, 'DOMContentLoaded after defer');
      ILoad := LogIndex('load');
      Check(ILoad > IDcl, 'load after DOMContentLoaded');
      Check(LogIndex('rsc:complete') > IDcl, 'complete readystatechange after DCL');
      Check(LogIndex('pageshow:False') > ILoad, 'pageshow after load');
      Check(LogIndex('EXEC {"k":1}') < 0, 'json script not executed');
      Check(LogIndex('EXEC /*mod*/') < 0, 'module script skipped (staged)');
      Check(LogIndex('GET http://example.test/fail.js') >= 0, 'failing external script attempted');
      Check(Ctx.Title = 'Pipe', 'page title parsed');

      // Stylesheets participate in the cascade.
      LinkEl := TGpHTMLLinkElement(Ctx.Document.QuerySelector('link'));
      Check(LinkEl <> nil, 'link element found');
      Check(LinkEl.Sheet <> nil, 'link sheet loaded');
      StyleEl := TGpHTMLStyleElement(Ctx.Document.QuerySelector('style'));
      Check(StyleEl <> nil, 'style element found');
      Check(StyleEl.Sheet <> nil, 'style sheet created');
      PEl := Ctx.Document.QuerySelector('#x');
      Check(PEl <> nil, 'paragraph found');
      var CS := Ctx.Document.GetComputedStyle(PEl);
      try
        Check(CS.GetPropertyValue('color') = 'blue',
          'link stylesheet applies in cascade');
      finally
        CS.Free;
      end;

      // ---------- beforeunload cancelation ----------
      Log := nil;
      PreventUnload := True;
      Nav := Ctx.Navigate('http://example.test/page2');
      Check(Nav.IsError and (Nav.Error.Code = gpNavErrBlocked), 'beforeunload cancels navigation');
      Check(Ctx.Url = 'http://example.test/page', 'cancelled navigation keeps URL');
      Check(LogIndex('beforeunload') >= 0, 'beforeunload fired');
      Check(LogIndex('pagehide:False') < 0, 'no pagehide when cancelled');

      PreventUnload := False;
      Log := nil;
      Nav := Ctx.Navigate('http://example.test/page2');
      Check(Nav.IsOk, 'navigation proceeds after unarm');
      Check(LogIndex('beforeunload') >= 0, 'beforeunload fired on leave');
      Check((LogIndex('pagehide:False') > LogIndex('beforeunload')) and
            (LogIndex('unload') > LogIndex('pagehide:False')),
        'pagehide then unload on leave');
      Check(Ctx.Title = 'P2', 'page2 title');

      // Persisted transitions on history traversal.
      Log := nil;
      Check(Ctx.Back, 'back to /page');
      Check(Ctx.Url = 'http://example.test/page', 'back URL');
      Check((LogIndex('pagehide:True') >= 0) and (LogIndex('pageshow:True') > LogIndex('pagehide:True')),
        'persisted pagehide/pageshow on traversal');
      Check(Ctx.Forward, 'forward to /page2');
      Check(Ctx.Url = 'http://example.test/page2', 'forward URL');

      // A failing script does not stop the load.
      Log := nil;
      Nav := Ctx.Navigate('http://example.test/errpage');
      Check(Nav.IsOk, 'error script page loads');
      Check(Ctx.Title = 'ErrP', 'error script page title');
      Check(LogIndex('load') >= 0, 'load fired despite script error');

      // ---------- no executor: scripts skipped, stylesheets+events live ----------
      Ctx2 := TGpBrowsingContext.Create(Loader);
      try
        Ctx2.ProgressCallback := Ctx.ProgressCallback;
        Log := nil;
        Nav := Ctx2.Navigate('http://example.test/page');
        Check(Nav.IsOk, 'no-executor navigate ok');
        Check(LogIndex('EXEC /*b1*/') < 0, 'no execution without executor');
        Check(LogIndex('GET http://example.test/blocking.js') < 0, 'external scripts not fetched without executor');
        Check(LogIndex('GET http://example.test/style.css') >= 0, 'stylesheet still loaded without executor');
        Check(LogIndex('dcl') >= 0, 'DOMContentLoaded without executor');
        Check(LogIndex('load') >= 0, 'load without executor');
      finally
        Ctx2.Free;
      end;
    finally
      Ctx.Free;
    end;
  finally
    LogLock.Free;
    Loader.Free;
  end;
  Writeln('GpLoadPipeline50Tests PASS');
end.
