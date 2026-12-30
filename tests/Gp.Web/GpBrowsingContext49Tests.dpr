{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

// Step 49: TGpBrowsingContext - navigation (about:blank, data:, file:,
// http(s): via TGpLoader, javascript: policy), session history
// (push/replace/traverse same-document fragment entries), origins,
// iframes (SyncFrames/src/srcdoc/ContentDocument), target resolution
// and window.open. HTTP is served by a canned mock sink; file: uses a
// temp directory behind the loader root policy.

program GpBrowsingContext49Tests;

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

uses
  System.SysUtils, System.Classes, System.IOUtils,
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
  MockCalls: Integer;
  SeenScript: string;

  { ---- canned HTTP sink ---- }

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
  Inc(MockCalls);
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
  if Pos('/redir', UrlStr) > 0 then
  begin
    Resp.StatusCode := 302;
    Resp.StatusText := 'Found';
    Resp.Headers.Add('Location', 'http://example.test/final');
    Resp.Body := TEncoding.UTF8.GetBytes('');
    Exit(TGpResult<TGpResponse, TGpNetError>.Ok(Resp));
  end;
  if Pos('/frames', UrlStr) > 0 then
    Body := '<title>Frames</title>' +
      '<iframe name="kid" src="http://example.test/inner"></iframe>' +
      '<iframe name="docsrc" srcdoc="<title>SrcDocT</title><p>s</p>"></iframe>' +
      '<iframe></iframe>'
  else if Pos('/links', UrlStr) > 0 then
    Body := '<title>Links</title>' +
      '<a id="blank" target="_blank" href="http://example.test/pop">b</a>' +
      '<a id="named" target="win1" href="http://example.test/pop2">n</a>' +
      '<a id="selfa" href="/selfpage">s</a>' +
      '<a id="parenta" target="_parent" href="/parentpage">p</a>' +
      '<form id="f" action="/submitted"><input type="submit"></form>'
  else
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

function ClickAnchor(ADoc: TGpDocument; const AId: string): Boolean;
var
  El: TGpElement;
begin
  Result := False;
  El := ADoc.QuerySelector('#' + AId);
  if El = nil then
    Exit;
  TGpElement(El).Click;
  Result := True;
end;

var
  Loader: TGpLoader;
  Ctx: TGpBrowsingContext;
  Nav: TGpNavResult;
  Opts: TGpNavigationOptions;
  DocBefore: TGpDocument;
  HashCount, PopCount: Integer;
  HashOld, HashNew, UrlBefore: string;
  RootDir, PagePath, FileUrl: string;
  Ctx2: TGpBrowsingContext;
  CtxA, CtxB: TGpBrowsingContext;
  Kid, Popup, Named1, Named2, W1, W2: TGpBrowsingContext;
  FrameEl: TGpHTMLIFrameElement;
  AnchDoc: TGpDocument;
  StateA, StateB: TObject;

begin
  ReportMemoryLeaksOnShutdown := True;
  MockCalls := 0;
  Loader := TGpLoader.Create(MockFactory);
  try
    // ---------- initial state + basic http navigation + origins ----------
    Ctx := TGpBrowsingContext.Create(Loader);
    try
      CheckStr('initial URL', 'about:blank', Ctx.Url);
      CheckStr('initial title', '', Ctx.Title);
      Check(Ctx.HistoryLength = 1, 'initial history length 1');
      Check(Ctx.Document <> nil, 'initial document exists');
      CheckStr('initial origin opaque', 'null', Ctx.OriginString);
      Check(Ctx.Top = Ctx, 'top is self');
      Check(Ctx.Parent = nil, 'no parent');
      Check(Ctx.Opener = nil, 'no opener');
      Check(not Ctx.CanGoBack and not Ctx.CanGoForward, 'no traverse initially');

      Nav := Ctx.Navigate('http://example.test/a');
      Check(Nav.IsOk, 'navigate http a ok');
      CheckStr('title a', 'title:http://example.test/a', Ctx.Title);
      CheckStr('url a', 'http://example.test/a', Ctx.Url);
      Check(Ctx.HistoryLength = 2, 'history length 2 after a');
      CheckStr('origin http', 'http://example.test', Ctx.OriginString);
      Check(Ctx.IsSameOriginUrl('http://example.test/other'), 'same origin other path');
      Check(Ctx.IsSameOriginUrl('http://example.test:80/other'), 'default port same origin');
      Check(not Ctx.IsSameOriginUrl('https://example.test/other'), 'scheme differs');
      Check(not Ctx.IsSameOriginUrl('http://example.test:8080/other'), 'port differs');
      Check(not Ctx.IsSameOriginUrl('http://other.test/'), 'host differs');

      Nav := Ctx.Navigate('/b');
      Check(Nav.IsOk and (Ctx.Url = 'http://example.test/b'), 'relative navigate /b');
      Nav := Ctx.Navigate('c');
      Check(Nav.IsOk and (Ctx.Url = 'http://example.test/c'), 'relative navigate c');
      Check(Ctx.HistoryLength = 4, 'history length 4');

      // ---------- traversal ----------
      Check(Ctx.Back and (Ctx.Url = 'http://example.test/b'), 'back to b');
      Check(Ctx.Back and (Ctx.Url = 'http://example.test/a'), 'back to a');
      CheckStr('title restored a', 'title:http://example.test/a', Ctx.Title);
      Check(Ctx.Forward and (Ctx.Url = 'http://example.test/b'), 'forward to b');
      Check(Ctx.CanGoForward, 'can go forward to c');
      Check(not Ctx.Go(10) and (Ctx.Url = 'http://example.test/b'), 'go out of range no-op');
      Check(Ctx.Go(1) and (Ctx.Url = 'http://example.test/c'), 'go +1 to c');
      Check(not Ctx.CanGoForward, 'at newest entry');

      // New navigation truncates forward entries.
      Check(Ctx.Back and (Ctx.Url = 'http://example.test/b'), 'back before truncate');
      Nav := Ctx.Navigate('/d');
      Check(Nav.IsOk and (Ctx.Url = 'http://example.test/d'), 'navigate d truncates');
      Check(not Ctx.CanGoForward, 'forward truncated');
      Check(Ctx.HistoryLength = 4, 'length 4 after truncate (blank,a,b,d)');
      CheckStr('entry 0 blank', 'about:blank', Ctx.Entry(0).Url);
      CheckStr('entry 2 b', 'http://example.test/b', Ctx.Entry(2).Url);
      CheckStr('entry 3 d title', 'title:http://example.test/d', Ctx.Entry(3).Title);

      // Replace current entry.
      Opts := TGpNavigationOptions.Default;
      Opts.ReplaceCurrent := True;
      Nav := Ctx.Navigate('/d2', Opts);
      Check(Nav.IsOk and (Ctx.Url = 'http://example.test/d2'), 'replace navigate');
      Check(Ctx.HistoryLength = 4, 'replace keeps length');

      // ---------- same-document fragment navigation ----------
      HashCount := 0; HashOld := ''; HashNew := '';
      PopCount := 0;
      Ctx.Document.WindowTarget.AddEventListener('hashchange',
        procedure(const E: TGpEvent)
        begin
          Inc(HashCount);
          if E is TGpHashChangeEvent then
          begin
            HashOld := TGpHashChangeEvent(E).OldURL;
            HashNew := TGpHashChangeEvent(E).NewURL;
          end;
        end);
      Ctx.Document.WindowTarget.AddEventListener('popstate',
        procedure(const E: TGpEvent) begin Inc(PopCount); end);
      DocBefore := Ctx.Document;
      Nav := Ctx.Navigate('#frag');
      Check(Nav.IsOk, 'fragment navigate ok');
      Check(Ctx.Document = DocBefore, 'fragment nav shares document');
      Check(Ctx.Url = 'http://example.test/d2#frag', 'fragment URL updated');
      Check(Ctx.HistoryLength = 5, 'fragment pushes entry');
      Check(HashCount = 1, 'hashchange fired once');
      CheckStr('hashchange old', 'http://example.test/d2', HashOld);
      CheckStr('hashchange new', 'http://example.test/d2#frag', HashNew);
      Check(Ctx.Back and (Ctx.Url = 'http://example.test/d2'), 'back over fragment');
      Check(PopCount = 1, 'popstate fired on traversal');
      Check(Ctx.Forward and (Ctx.Url = 'http://example.test/d2#frag'), 'forward over fragment');
      Check(PopCount = 2, 'popstate fired on forward');

      // ---------- reload / failure / redirect ----------
      MockCalls := 0;
      DocBefore := Ctx.Document;
      Nav := Ctx.Reload;
      Check(Nav.IsOk, 'reload ok');
      Check(Ctx.Document <> DocBefore, 'reload replaces document');
      Check(Ctx.HistoryLength = 5, 'reload keeps length');
      Check(MockCalls >= 1, 'reload hit the loader');

      UrlBefore := Ctx.Url;
      Nav := Ctx.Navigate('http://example.test/fail');
      Check(Nav.IsError and (Nav.Error.Code = gpNavErrLoadFailed), 'failed load error');
      Check(Nav.Error.LoadCode = GpLoadConnectionFailed, 'load code mapped');
      CheckStr('failed nav keeps URL', UrlBefore, Ctx.Url);
      Check(Ctx.HistoryLength = 5, 'failed nav keeps history');

      Nav := Ctx.Navigate('http://example.test/redir');
      Check(Nav.IsOk, 'redirect navigate ok');
      CheckStr('redirect final URL', 'http://example.test/final', Ctx.Url);

      // ---------- data: ----------
      Nav := Ctx.Navigate('data:text/html,<title>DataT</title><p>x</p>');
      Check(Nav.IsOk, 'data navigate ok');
      CheckStr('data title', 'DataT', Ctx.Title);
      CheckStr('data origin opaque', 'null', Ctx.OriginString);
      Ctx.DataNavigationAllowed := False;
      Nav := Ctx.Navigate('data:text/html,<title>Nope</title>');
      Check(Nav.IsError and (Nav.Error.Code = gpNavErrBlocked), 'data blocked by policy');
      CheckStr('data blocked keeps title', 'DataT', Ctx.Title);
      Ctx.DataNavigationAllowed := True;

      // ---------- javascript: policy ----------
      DocBefore := Ctx.Document;
      Nav := Ctx.Navigate('javascript:1+1');
      Check(Nav.IsError and (Nav.Error.Code = gpNavErrBlocked), 'javascript blocked default');
      Check(Ctx.Document = DocBefore, 'javascript blocked keeps document');

      SeenScript := '';
      Ctx.JavascriptHandler := function(const AScript: string;
        AContext: TGpBrowsingContext): TGpJavascriptResult
        begin
          SeenScript := AScript;
          Result.Ok := True;
          Result.Text := '<title>JsT</title><p>ran</p>';
          Result.ErrorMessage := '';
        end;
      Nav := Ctx.Navigate('javascript:1%2B1');
      Check(Nav.IsOk, 'javascript handler ok');
      CheckStr('javascript script decoded', '1+1', SeenScript);
      CheckStr('javascript result title', 'JsT', Ctx.Title);
      Check(Pos('data:text/html', Ctx.Url) = 1, 'javascript keeps URL');

      Ctx.JavascriptHandler := function(const AScript: string;
        AContext: TGpBrowsingContext): TGpJavascriptResult
        begin
          Result.Ok := True;
          Result.Text := '';
          Result.ErrorMessage := '';
        end;
      DocBefore := Ctx.Document;
      Nav := Ctx.Navigate('javascript:noop');
      Check(Nav.IsOk and (Ctx.Document = DocBefore), 'javascript empty result keeps document');

      Ctx.JavascriptHandler := function(const AScript: string;
        AContext: TGpBrowsingContext): TGpJavascriptResult
        begin
          raise Exception.Create('handler boom');
        end;
      Nav := Ctx.Navigate('javascript:boom');
      Check(Nav.IsError and (Nav.Error.Code = gpNavErrBlocked), 'javascript handler raise blocked');
      Ctx.JavascriptHandler := nil;

      // ---------- about: / unsupported schemes ----------
      Nav := Ctx.Navigate('about:blank');
      Check(Nav.IsOk and (Ctx.Url = 'about:blank'), 'about:blank navigate');
      CheckStr('about:blank empty title', '', Ctx.Title);
      Nav := Ctx.Navigate('mailto:someone@example.test');
      Check(Nav.IsError and (Nav.Error.Code = gpNavErrUnsupportedScheme), 'mailto unsupported');
      Nav := Ctx.Navigate('http://example.test/%zz');
      Check(Nav.IsOk or Nav.IsError, 'percent URL handled either way'); // parser-defined
      Nav := Ctx.Navigate('http://example.test:99999/x');
      Check(Nav.IsError and (Nav.Error.Code = gpNavErrInvalidUrl), 'invalid URL rejected');

      // ---------- file: behind loader policy ----------
      RootDir := IncludeTrailingPathDelimiter(TPath.GetTempPath) + 'gp49_' + IntToStr(Random(100000000));
      ForceDirectories(RootDir);
      try
        PagePath := RootDir + '\page.html';
        TFile.WriteAllText(PagePath, '<title>FileT</title><p>f</p>');
        FileUrl := 'file:///' + StringReplace(PagePath, '\', '/', [rfReplaceAll]);
        Ctx2 := TGpBrowsingContext.Create(Loader);
        try
          Nav := Ctx2.Navigate(FileUrl);
          Check(Nav.IsError and (Nav.Error.Code = gpNavErrLoadFailed), 'file denied by default');
          Check(Nav.Error.LoadCode = GpLoadForbidden, 'file deny is Forbidden');
          CheckStr('file denied keeps blank', 'about:blank', Ctx2.Url);
          Check(Loader.AddFileRoot(RootDir), 'add file root');
          Nav := Ctx2.Navigate(FileUrl);
          Check(Nav.IsOk, 'file navigate under root');
          CheckStr('file title', 'FileT', Ctx2.Title);
        finally
          Ctx2.Free;
          Loader.ClearFileRoots;
        end;
      finally
        DeleteFile(PagePath);
        RemoveDir(RootDir);
      end;

      // ---------- opaque origins are never same-origin ----------
      CtxA := TGpBrowsingContext.Create(Loader);
      CtxB := TGpBrowsingContext.Create(Loader);
      try
        CtxA.Navigate('https://a.test/x');
        CtxB.Navigate('https://a.test:443/y');
        Check(CtxA.IsSameOriginWith(CtxB), 'default port same origin across contexts');
        Check(CtxA.IsSameOriginWith(CtxA), 'same context same origin');
        CtxA.Navigate('data:text/html,<title>A</title>');
        CtxB.Navigate('data:text/html,<title>B</title>');
        Check(not CtxA.IsSameOriginWith(CtxB), 'two opaque origins differ');
        Check(CtxA.IsSameOriginWith(CtxA), 'opaque self still same');
      finally
        CtxA.Free;
        CtxB.Free;
      end;

      // ---------- iframes ----------
      Nav := Ctx.Navigate('http://example.test/frames');
      Check(Nav.IsOk, 'frames page navigate');
      Ctx.SyncFrames;
      Check(Ctx.HistoryLength >= 2, 'parent history unaffected by frames');
      Check(Length(Ctx.Children) = 3, 'three frame contexts created');
      Kid := Ctx.FindByName('kid');
      Check(Kid <> nil, 'find kid by name');
      Check(Kid.Parent = Ctx, 'kid parent');
      Check(Kid.Top = Ctx, 'kid top is parent');
      CheckStr('kid URL', 'http://example.test/inner', Kid.Url);
      CheckStr('kid title', 'title:http://example.test/inner', Kid.Title);
      AnchDoc := Ctx.Document;
      FrameEl := TGpHTMLIFrameElement(AnchDoc.QuerySelector('iframe'));
      Check(FrameEl <> nil, 'iframe element found');
      Check(FrameEl.ContentDocument = Kid.Document, 'iframe contentDocument');
      Check(FrameEl.ContentWindow = Kid, 'iframe contentWindow');

      Kid := Ctx.FindByName('docsrc');
      Check(Kid <> nil, 'find srcdoc frame');
      CheckStr('srcdoc URL', 'about:srcdoc', Kid.Url);
      CheckStr('srcdoc title', 'SrcDocT', Kid.Title);
      Check(Kid.IsSameOriginWith(Ctx), 'srcdoc inherits parent origin');

      // Frame src setter navigates the child through its hook.
      Kid := Ctx.FindByName('kid');
      FrameEl.Src := 'http://example.test/viaattr';
      CheckStr('src setter navigates child', 'http://example.test/viaattr', Kid.Url);
      Kid.Navigate('/kid2');
      CheckStr('kid own navigation', 'http://example.test/kid2', Kid.Url);
      CheckStr('parent unchanged by kid nav', 'http://example.test/frames', Ctx.Url);

      // Removing the frame from the document frees its context on sync.
      FrameEl.Parent.RemoveChild(FrameEl);
      Ctx.SyncFrames;
      Check(Ctx.FindByName('kid') = nil, 'removed frame context freed');
      Check(FrameEl.ContentDocument = nil, 'frame detached contentDocument');
      FrameEl.Free; // caller-owned after removal

      // ---------- target + window.open ----------
      Nav := Ctx.Navigate('http://example.test/links');
      Check(Nav.IsOk, 'links page navigate');
      Check(ClickAnchor(Ctx.Document, 'blank'), 'click _blank anchor');
      Check(Length(Ctx.Spawned) = 1, 'one popup spawned');
      Popup := Ctx.Spawned[0];
      Check(Popup <> Ctx, 'popup is a new context');
      Check(Popup.Opener = Ctx, 'popup opener');
      CheckStr('popup URL', 'http://example.test/pop', Popup.Url);
      CheckStr('blank click keeps source', 'http://example.test/links', Ctx.Url);

      Check(ClickAnchor(Ctx.Document, 'named'), 'click named anchor');
      Check(Length(Ctx.Spawned) = 2, 'named popup spawned');
      Named1 := Ctx.Spawned[1];
      CheckStr('named popup name', 'win1', Named1.Name);
      CheckStr('named popup URL', 'http://example.test/pop2', Named1.Url);
      Check(ClickAnchor(Ctx.Document, 'named'), 'click named anchor again');
      Named2 := Ctx.Spawned[1];
      Check(Named1 = Named2, 'named target reused');
      Check(Length(Ctx.Spawned) = 2, 'no second named popup');

      Check(ClickAnchor(Ctx.Document, 'selfa'), 'click _self anchor');
      CheckStr('self anchor navigated', 'http://example.test/selfpage', Ctx.Url);
      Check(Ctx.Back and (Ctx.Url = 'http://example.test/links'), 'back to links');
      Check(ClickAnchor(Ctx.Document, 'parenta'), 'click _parent anchor (top-level = self)');
      CheckStr('parent anchor navigated self', 'http://example.test/parentpage', Ctx.Url);
      Check(Ctx.Back and (Ctx.Url = 'http://example.test/links'), 'back to links again');

      // Form submission routes through the context hook.
      var FormEl := TGpHTMLFormElement(Ctx.Document.QuerySelector('#f'));
      Check(FormEl <> nil, 'form found');
      FormEl.Submit;
      CheckStr('form submit navigated', 'http://example.test/submitted', Ctx.Url);
      Check(Ctx.Back and (Ctx.Url = 'http://example.test/links'), 'back after submit');

      W1 := Ctx.OpenWindow('http://example.test/opened', 'win2', '');
      Check(W1 <> nil, 'window.open returns context');
      CheckStr('window.open name', 'win2', W1.Name);
      Check(W1.Opener = Ctx, 'window.open opener');
      CheckStr('window.open URL', 'http://example.test/opened', W1.Url);
      W2 := Ctx.OpenWindow('http://example.test/opened2', 'win2', '');
      Check(W2 = W1, 'window.open named reuse');
      CheckStr('window.open reuse navigated', 'http://example.test/opened2', W1.Url);

      W1 := Ctx.OpenWindow('http://example.test/noop', '_blank', 'noopener');
      Check(W1.Opener = nil, 'noopener severs opener');
      CheckStr('noopener referrer kept', 'http://example.test/links', W1.Document.Referrer);
      W1 := Ctx.OpenWindow('http://example.test/noreferrer', '_blank', 'noreferrer');
      Check(W1.Opener = nil, 'noreferrer severs opener');
      CheckStr('noreferrer referrer empty', '', W1.Document.Referrer);

      Check(Ctx.OpenWindow('', '_self') = Ctx, 'window.open _self returns self');

      // pushState contract on the Pascal side (JS layer uses this in 46).
      Ctx.Navigate('http://example.test/statepage');
      Nav := Ctx.PushSameDocumentEntry('/pushed?q=1');
      Check(Nav.IsOk, 'push same-document entry');
      CheckStr('pushState URL', 'http://example.test/pushed?q=1', Ctx.Url);
      Nav := Ctx.PushSameDocumentEntry('https://other.test/x');
      Check(Nav.IsError and (Nav.Error.Code = gpNavErrCrossOrigin), 'pushState cross-origin rejected');
      Nav := Ctx.ReplaceCurrentEntryUrl('/replacedstate');
      Check(Nav.IsOk and (Ctx.Url = 'http://example.test/replacedstate'), 'replaceState URL');

      // Entry state: borrowed storage carried by the entry (window.history).
      StateA := TObject.Create;
      StateB := TObject.Create;
      try
        Nav := Ctx.PushSameDocumentEntry('/stateful', StateA);
        Check(Nav.IsOk and (Ctx.Entry(Ctx.HistoryIndex).State = StateA),
          'pushState stores entry state');
        Nav := Ctx.PushSameDocumentEntry('/stateful2', StateB);
        Check(Nav.IsOk and (Ctx.Entry(Ctx.HistoryIndex).State = StateB),
          'second pushState entry state');
        Ctx.Go(-1);
        Check(Ctx.Entry(Ctx.HistoryIndex).State = StateA,
          'traversal restores entry state');
        Nav := Ctx.ReplaceCurrentEntryUrl('/replacedstate', StateB);
        Check(Nav.IsOk and (Ctx.Entry(Ctx.HistoryIndex).State = StateB),
          'replaceState replaces entry state');
      finally
        StateA.Free;
        StateB.Free;
      end;
    finally
      Ctx.Free;
    end;
  finally
    Loader.Free;
  end;
  Writeln('GpBrowsingContext49Tests PASS');
end.
