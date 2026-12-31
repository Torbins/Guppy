{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpJs46Tests;

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

{ 46: DOM bindings (Gp.Js.DomBindings): document/window/navigator/
  location/history, events, classList/style, fetch/FormData/Headers,
  URL/URLSearchParams, TextEncoder/TextDecoder, MutationObserver,
  customElements registry, matchMedia; weak wrapper identity cache
  and GC tracing of Pascal-held callbacks (44.c).
  Staged: querySelectorAll returns a plain Array; fetch transport is
  synchronous with microtask-settled promises; FormData bodies are
  urlencoded (not multipart); customElements.upgrade() is a no-op;
  MutationRecord wrappers follow the Pascal records-valid-during-
  callback rule; AbortSignal options are ignored. }

uses
  System.SysUtils,
  Gp.Base in '..\..\src\Gp.Base\Gp.Base.pas',
  Gp.Collections in '..\..\src\Gp.Base\Gp.Collections.pas',
  Gp.Color in '..\..\src\Gp.Base\Gp.Color.pas',
  Gp.EventLoop in '..\..\src\Gp.Base\Gp.EventLoop.pas',
  Gp.Events in '..\..\src\Gp.Events\Gp.Events.pas',
  Gp.Idna in '..\..\src\Gp.Base\Gp.Idna.pas',
  Gp.IdnaTables in '..\..\src\Gp.Base\Gp.IdnaTables.pas',
  Gp.Punycode in '..\..\src\Gp.Base\Gp.Punycode.pas',
  Gp.TextEncoding in '..\..\src\Gp.Base\Gp.TextEncoding.pas',
  Gp.Types in '..\..\src\Gp.Base\Gp.Types.pas',
  Gp.Utf8 in '..\..\src\Gp.Base\Gp.Utf8.pas',
  Gp.Utf16 in '..\..\src\Gp.Base\Gp.Utf16.pas',
  Gp.Unicode in '..\..\src\Gp.Base\Gp.Unicode.pas',
  Gp.UnicodeTables in '..\..\src\Gp.Base\Gp.UnicodeTables.pas',
  Gp.Url in '..\..\src\Gp.Url\Gp.Url.pas',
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
  Gp.Stream in '..\..\src\Gp.Base\Gp.Stream.pas',
  Gp.MimeType in '..\..\src\Gp.Base\Gp.MimeType.pas',
  Gp.Task in '..\..\src\Gp.Base\Gp.Task.pas',
  Gp.Loader in '..\..\src\Gp.Net\Gp.Loader.pas',
  Gp.Svg.Resource in '..\..\src\Gp.Web\Gp.Svg.Resource.pas',
  Gp.BrowsingContext in '..\..\src\Gp.Web\Gp.BrowsingContext.pas',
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
  Gp.Js in '..\..\src\Gp.Js\Gp.Js.pas',
  Gp.Js.Value in '..\..\src\Gp.Js\Gp.Js.Value.pas',
  Gp.Js.Parser in '..\..\src\Gp.Js\Gp.Js.Parser.pas',
  Gp.Js.GC in '..\..\src\Gp.Js\Gp.Js.GC.pas',
  Gp.Js.RegExp in '..\..\src\Gp.Js\Gp.Js.RegExp.pas',
  Gp.Js.Objects in '..\..\src\Gp.Js\Gp.Js.Objects.pas',
  Gp.Js.Scope in '..\..\src\Gp.Js\Gp.Js.Scope.pas',
  Gp.Js.Realm in '..\..\src\Gp.Js\Gp.Js.Realm.pas',
  Gp.Js.Environment in '..\..\src\Gp.Js\Gp.Js.Environment.pas',
  Gp.Js.Functions in '..\..\src\Gp.Js\Gp.Js.Functions.pas',
  Gp.Js.Promise in '..\..\src\Gp.Js\Gp.Js.Promise.pas',
  Gp.Js.Evaluator in '..\..\src\Gp.Js\Gp.Js.Evaluator.pas',
  Gp.Js.Builtins in '..\..\src\Gp.Js\Gp.Js.Builtins.pas',
  Gp.Js.DomBindings in '..\..\src\Gp.Js\Gp.Js.DomBindings.pas';

procedure Check(Condition: Boolean; const Name: string);
begin
  if not Condition then
  begin
    Writeln('FAIL ', Name);
    Halt(1);
  end;
end;

var
  Realm: TGpJsRealm;
  Env: IGpJsEnvironment;
  Doc: TGpDocument;
  Bindings: TGpJsDomBindings;
  R: TGpJsEvalResult;
  LastFetchUrl, LastFetchMethod, LastFetchBody: string;
  LastFetchContentType, LastFetchXA: string;

function ExecOk(const Source: string): TGpJsValue;
begin
  R := TGpJsEvaluator.ExecSource(Source, Env);
  if not R.IsOk then
  begin
    Writeln('FAIL exec ', Source, ': ', R.Error.Message);
    Halt(1);
  end;
  Result := R.Value;
end;

function EvalOk(const Source: string): TGpJsValue;
begin
  R := TGpJsEvaluator.EvalSource(Source, Env);
  if not R.IsOk then
  begin
    Writeln('FAIL eval ', Source, ': ', R.Error.Message);
    Halt(1);
  end;
  Result := R.Value;
end;

procedure CheckStr(const Source, Expected, Name: string);
var
  V: TGpJsValue;
begin
  V := EvalOk(Source);
  if (V.Kind <> gpJsValueString) or (V.StringValue <> Expected) then
  begin
    Writeln('FAIL ', Name, ': got ', V.ToJsString, ' want ', Expected);
    Halt(1);
  end;
end;

procedure CheckNum(const Source: string; const Expected: Double;
  const Name: string);
var
  V: TGpJsValue;
begin
  V := EvalOk(Source);
  if (V.Kind <> gpJsValueNumber) or (V.Number <> Expected) then
  begin
    Writeln('FAIL ', Name, ': got ', V.ToJsString);
    Halt(1);
  end;
end;

procedure CheckBool(const Source: string; const Expected: Boolean;
  const Name: string);
var
  V: TGpJsValue;
begin
  V := EvalOk(Source);
  if (V.Kind <> gpJsValueBoolean) or (V.BooleanValue <> Expected) then
  begin
    Writeln('FAIL ', Name, ': got ', V.ToJsString);
    Halt(1);
  end;
end;

function FetchHandler(const AReq: TGpJsFetchRequest;
  out AResp: TGpJsFetchResponse): Boolean;
begin
  LastFetchUrl := AReq.Url;
  LastFetchMethod := AReq.Method;
  LastFetchBody := '';
  if Length(AReq.Body) > 0 then
  begin
    var BodyStr: UnicodeString;
    if TGpTextEncoding.Utf8.TryDecode(AReq.Body, BodyStr) then
      LastFetchBody := BodyStr;
  end;
  LastFetchContentType := AReq.Headers.Get('Content-Type');
  LastFetchXA := AReq.Headers.Get('X-A');
  AResp.Status := 200;
  AResp.StatusText := 'OK';
  AResp.Url := AReq.Url;
  AResp.Headers.Clear;
  AResp.Headers.Add('content-type', 'text/plain');
  AResp.Body := nil;
  Result := True;
  if Pos('/json', AReq.Url) > 0 then
  begin
    AResp.Body := TGpTextEncoding.Utf8.Encode('{"a":7}');
    AResp.Headers.Clear;
    AResp.Headers.Add('content-type', 'application/json');
  end
  else if Pos('/missing', AReq.Url) > 0 then
  begin
    AResp.Status := 404;
    AResp.StatusText := 'Not Found';
    AResp.Body := TGpTextEncoding.Utf8.Encode('nope');
  end
  else if Pos('/boom', AReq.Url) > 0 then
    Result := False
  else
    AResp.Body := TGpTextEncoding.Utf8.Encode('hello fetch');
end;

{ Canned sink for the step-49 browsing-context phase below. }
type
  TGp49Sink = class(TInterfacedObject, IGpHttpSink)
  public
    function Send(const ARequest: TGpRequest;
      const ACancellation: TGpCancellation): TGpResult<TGpResponse, TGpNetError>;
  end;

function TGp49Sink.Send(const ARequest: TGpRequest;
  const ACancellation: TGpCancellation): TGpResult<TGpResponse, TGpNetError>;
var
  Resp: TGpResponse;
begin
  Resp := Default(TGpResponse);
  Resp.StatusCode := 200;
  Resp.StatusText := 'OK';
  Resp.Url := ARequest.Url;
  Resp.Headers := Default(TGpHeaders);
  Resp.Headers.Add('Content-Type', 'text/html');
  var UrlStr := ARequest.Url.Serialize;
  var BodyText: string;
  if Pos('/scriptpage', UrlStr) > 0 then
    BodyText := '<link rel="stylesheet" href="/s50.css">' +
      '<script>window.__order = [''b'']; document.title = ''Ran'';' +
      'document.addEventListener(''DOMContentLoaded'', function() { window.__dcl = document.readyState; });' +
      'window.addEventListener(''load'', function() { window.__load = document.readyState; });</script>' +
      '<script src="/ext50.js"></script>' +
      '<script async src="/async50.js"></script>' +
      '<script defer>window.__order.push(''d'');</script><p>body</p>'
  else if Pos('/ext50.js', UrlStr) > 0 then
    BodyText := 'window.__order.push(''x'');'
  else if Pos('/async50.js', UrlStr) > 0 then
    BodyText := 'window.__order.push(''a'');'
  else if Pos('/s50.css', UrlStr) > 0 then
    BodyText := 'p { color: blue; }'
  else
    BodyText := '<title>ctx49</title><p>' + UrlStr + '</p>';
  Resp.Body := TGpTextEncoding.Utf8.Encode(BodyText);
  Result := TGpResult<TGpResponse, TGpNetError>.Ok(Resp);
end;

function TGp49SinkFactory: IGpHttpSink;
begin
  Result := TGp49Sink.Create;
end;

begin
  ReportMemoryLeaksOnShutdown := True;
  Doc := TGpDocument.Parse(
    '<!doctype html><html><head><title>T46</title></head><body>' +
     '<div id="app" class="a"><p id="txt">hello</p><span>x</span></div>' +
     '<svg id="svg"><g id="svg-group"><rect id="svg-rect" class="old"/>' +
     '<use id="svg-use" xlink:href="#svg-rect"/></g></svg>' +
     '<math id="math"><mi id="math-token">x</mi></math>' +
     '</body></html>');
  Doc.URL := 'https://example.test/page?x=1#top';
  Realm := TGpJsRealm.Create;
  Bindings := TGpJsDomBindings.Create(Realm, Doc, FetchHandler);
  Env := TGpJsEnvironment.Create(Realm);
  try
    Bindings.Install;

    // ---- window / document identity ----
    CheckStr('typeof window', 'object', 'window exists');
    CheckBool('window === globalThis', True, 'window is globalThis');
    CheckBool('window.window === window', True, 'window self ref');
    CheckStr('typeof document', 'object', 'document exists');
    CheckBool('document === document', True, 'document identity');
    CheckBool('document.body === document.body', True, 'body identity');
    CheckBool('document.getElementById(''app'') === document.querySelector(''#app'')',
      True, 'element identity across queries');
    CheckBool('document.getElementById(''app'').ownerDocument === document',
      True, 'ownerDocument');
    CheckBool('document.defaultView === window', True, 'defaultView');
    CheckStr('document.title', 'T46', 'document title');
    CheckNum('document.nodeType', 9, 'document nodeType');
    CheckNum('document.body.nodeType', 1, 'element nodeType');
    CheckStr('document.body.tagName', 'BODY', 'body tagName');
    CheckBool('document.body instanceof Element', True, 'body instanceof Element');
    CheckBool('document.body instanceof Node', True, 'body instanceof Node');
    CheckBool('document.body instanceof HTMLElement', True,
      'body instanceof HTMLElement');
    CheckBool('document.querySelector("#svg") instanceof SVGSVGElement && ' +
      'document.querySelector("#svg-group") instanceof SVGGraphicsElement && ' +
      'document.querySelector("#svg-rect") instanceof SVGGeometryElement && ' +
      '!(document.querySelector("#svg-rect") instanceof HTMLElement)', True, 'SVG prototype hierarchy');
    CheckBool('Object.getPrototypeOf(SVGRectElement) === SVGGeometryElement && ' +
      'Object.getPrototypeOf(SVGElement) === Element', True, 'SVG interface constructor inheritance');
    CheckBool('document.querySelector("#svg-rect").ownerSVGElement === document.querySelector("#svg") && ' +
      'document.querySelector("#svg-rect").viewportElement === document.querySelector("#svg") && ' +
      'document.querySelector("#svg").ownerSVGElement === null', True, 'SVG viewport ownership');
    CheckBool('document.createElementNS("http://www.w3.org/2000/svg", "s:rect") instanceof SVGRectElement && ' +
      'document.querySelector("#svg-rect").cloneNode() instanceof SVGRectElement', True, 'SVG factory and cloning');
    CheckBool('(function(){var math = document.querySelector("#math"); var token = document.querySelector("#math-token"); ' +
      'return math instanceof MathMLElement && token instanceof MathMLElement && token instanceof Element && ' +
      '!(token instanceof HTMLElement) && Object.getPrototypeOf(MathMLElement) === Element && ' +
      'token.cloneNode() instanceof MathMLElement && ' +
      'document.createElementNS("http://www.w3.org/1998/Math/MathML", "m:mi") instanceof MathMLElement && ' +
      '!(document.createElement("math") instanceof MathMLElement);})()', True, 'MathML namespace factory and prototype');
    CheckBool('(function(){var svgUse = document.querySelector("#svg-use"); var svgHref = svgUse.href; ' +
      'return svgHref === svgUse.href && svgHref instanceof SVGAnimatedString && svgHref.baseVal === "#svg-rect";})()',
      True, 'SVG href reflects XLink with stable wrapper identity');
    CheckBool('(function(){var svgUse = document.querySelector("#svg-use"); var svgHref = svgUse.href; ' +
      'svgHref.baseVal = "#other"; return svgUse.getAttribute("href") === "#other" && svgHref.animVal === "#other";})()',
      True, 'SVG animated href mutates the presentation attribute');
    CheckBool('(function(){var svgRect = document.querySelector("#svg-rect"); var svgClass = svgRect.className; ' +
      'svgRect.setAttribute("class", "new"); return svgClass.baseVal === "new" && svgClass === svgRect.className;})()',
      True, 'SVG className stays live');
    CheckBool('document instanceof Node', True, 'document instanceof Node');
    CheckBool('document.documentElement === document.querySelector(''html'')',
      True, 'documentElement identity');
    CheckStr('document.getElementById(''txt'').textContent', 'hello',
      'textContent read');
    CheckNum('document.getElementById(''txt'').childNodes.length', 1,
      'childNodes length');
    CheckStr('document.getElementById(''txt'').firstChild.nodeValue', 'hello',
      'text nodeValue');
    CheckStr('document.getElementById(''txt'').firstChild.data', 'hello',
      'character data');
    CheckBool('document.getElementById(''txt'').firstChild.nextSibling === null',
      True, 'text nextSibling null');
    CheckBool('document.getElementById(''txt'').contains(document.getElementById(''txt'').firstChild)',
      True, 'node contains');
    CheckBool('document.body.contains(document.getElementById(''app''))',
      True, 'body contains descendant');

    // ---- node mutation ----
    CheckBool('(function() { var h = document.createElement(''div'');' +
      ' document.body.appendChild(h); var n0 = h.childNodes.length;' +
      ' var c = document.createElement(''i''); var r = h.appendChild(c);' +
      ' var ok = (h.childNodes.length === n0 + 1) && (r === c) &&' +
      ' (c.parentNode === h) && (h.firstChild === c);' +
      ' h.removeChild(c);' +
      ' return ok && (h.childNodes.length === n0) && (c.parentNode === null); })()',
      True, 'appendChild/removeChild');
    CheckBool('(function() { var h = document.createElement(''div'');' +
      ' var a = document.createElement(''b''); var b = document.createElement(''u'');' +
      ' h.appendChild(a); h.insertBefore(b, a);' +
      ' var ok = (h.firstChild === b) && (b.nextSibling === a) && (a.previousSibling === b);' +
      ' var old = h.replaceChild(a, b);' +
      ' return ok && (old === b) && (h.firstChild === a); })()',
      True, 'insertBefore/replaceChild');
    CheckBool('(function() { var c = document.createElement(''i'');' +
      ' c.textContent = ''hi'';' +
      ' var cl = c.cloneNode(true);' +
      ' return cl.textContent === ''hi'' && cl !== c; })()',
      True, 'cloneNode deep');
    CheckBool('(function() { var h = document.createElement(''div'');' +
      ' h.append(''text'', document.createElement(''i''));' +
      ' return h.childNodes.length === 2 && h.firstChild.nodeType === 3; })()',
      True, 'append with string');

    // ---- attributes / classList / style ----
    ExecOk('var appEl2 = document.getElementById(''app'');' +
      'appEl2.setAttribute(''data-k'', ''v1'');');
    CheckStr('appEl2.getAttribute(''data-k'')', 'v1', 'getAttribute');
    CheckBool('appEl2.hasAttribute(''data-k'')', True, 'hasAttribute');
    CheckBool('appEl2.getAttribute(''missing'') === null', True,
      'getAttribute missing is null');
    CheckBool('(function() { var was = appEl2.toggleAttribute(''data-t'');' +
      ' var has = appEl2.hasAttribute(''data-t'');' +
      ' var was2 = appEl2.toggleAttribute(''data-t'');' +
      ' return was && has && !was2 && !appEl2.hasAttribute(''data-t''); })()',
      True, 'toggleAttribute');
    ExecOk('appEl2.removeAttribute(''data-k'');');
    CheckBool('appEl2.getAttribute(''data-k'') === null', True,
      'removed attribute null');
    CheckBool('(function() { appEl2.id = ''app2''; var ok = (appEl2.id === ''app2'') &&' +
      ' (document.getElementById(''app2'') === appEl2); appEl2.id = ''app'';' +
      ' return ok; })()', True, 'id reflects');
    CheckBool('(function() { var cl = appEl2.classList;' +
      ' if (!cl.contains(''a'')) return false;' +
      ' cl.add(''b''); if (!cl.contains(''b'')) return false;' +
      ' if (appEl2.className.indexOf(''b'') < 0) return false;' +
      ' if (cl.item(9) !== null) return false;' +
      ' var t = cl.toggle(''a''); if (t || cl.contains(''a'')) return false;' +
      ' cl.toggle(''a'', true); if (!cl.contains(''a'')) return false;' +
      ' cl.remove(''b'');' +
      ' return cl.length === 1 && cl.item(0) === ''a''; })()',
      True, 'classList ops');
    CheckBool('appEl2.classList === appEl2.classList', True, 'classList identity');
    CheckBool('(function() { var st = appEl2.style;' +
      ' st.setProperty(''color'', ''red'');' +
      ' if (st.getPropertyValue(''color'') !== ''red'') return false;' +
      ' st.display = ''none'';' +
      ' if (st.getPropertyValue(''display'') !== ''none'') return false;' +
      ' if (st.display !== ''none'') return false;' +
      ' if (st.cssText.indexOf(''color'') < 0) return false;' +
      ' var prev = st.removeProperty(''display'');' +
      ' return prev === ''none'' && st.getPropertyValue(''display'') === ''''; })()',
      True, 'style declaration ops');
    CheckBool('appEl2.style === appEl2.style', True, 'style identity');

    // ---- queries ----
    CheckNum('document.querySelectorAll(''p, span'').length', 2,
      'querySelectorAll array length');
    CheckStr('document.querySelectorAll(''p, span'')[0].id', 'txt',
      'querySelectorAll order');
    CheckNum('document.getElementsByTagName(''span'').length', 1,
      'getElementsByTagName');
    CheckBool('document.getElementsByTagName(''span'').item(0).tagName === ''SPAN''',
      True, 'collection item');
    CheckBool('document.body.children.length >= 1', True, 'children present');
    CheckBool('document.getElementById(''txt'').matches(''p#txt'')', True,
      'matches');
    CheckBool('document.querySelector(''#txt'').closest(''div'') === document.getElementById(''app'')',
      True, 'closest');
    CheckBool('document.querySelector(''#nope'') === null', True,
      'querySelector missing null');

    // ---- events ----
    ExecOk('var clickLog = ''''; var clickTargetOk = false;' +
      ' var clickThisOk = false; var pingOk = false; var pingRet = true;' +
      ' var appEl = document.getElementById(''app'');' +
      ' function onAppClick(ev) { clickLog = clickLog + ''a'';' +
      '  clickTargetOk = (ev.target === appEl);' +
      '  clickThisOk = (this === appEl); }' +
      ' appEl.addEventListener(''click'', onAppClick);' +
      ' window.addEventListener(''click'', function(ev) {' +
      '  clickLog = clickLog + ''w''; });');
    var AppPascal: TGpElement := Doc.GetElementById('app');
    var ClickEv: TGpEvent;
    var ClickInit: TGpEventInit := TGpEventInit.Default;
    ClickInit.Bubbles := True;
    ClickEv := TGpEvent.Create('click', ClickInit);
    try
      AppPascal.DispatchEvent(ClickEv);
    finally
      ClickEv.Free;
    end;
    CheckStr('clickLog', 'aw', 'Pascal dispatch reaches JS + window bubble');
    CheckBool('clickTargetOk', True, 'event target');
    CheckBool('clickThisOk', True, 'listener this');
    ExecOk('appEl.removeEventListener(''click'', onAppClick);');
    ClickEv := TGpEvent.Create('click', ClickInit);
    try
      AppPascal.DispatchEvent(ClickEv);
    finally
      ClickEv.Free;
    end;
    CheckStr('clickLog', 'aww', 'removeEventListener stops app listener only');
    ExecOk('appEl.addEventListener(''ping'', function(ev) {' +
      ' pingOk = true; ev.preventDefault(); });' +
      ' pingRet = appEl.dispatchEvent(new Event(''ping'', {cancelable: true}));');
    CheckBool('pingOk', True, 'JS dispatchEvent listener runs');
    CheckBool('pingRet', False, 'preventDefault makes dispatchEvent false');
    CheckBool('(function() { try { Event(''x''); return false; }' +
      ' catch (e) { return e instanceof TypeError; } })()',
      True, 'Event without new throws');
    CheckBool('(new Event(''x'', {bubbles: true})).bubbles', True,
      'Event bubbles init');
    CheckNum('(new CustomEvent(''c'', {detail: 42})).detail', 42,
      'CustomEvent detail');
    CheckBool('window.dispatchEvent(new Event(''load''))', True,
      'window dispatchEvent');

    ExecOk('var shadowHost25 = document.createElement(''div'');' +
      ' document.body.appendChild(shadowHost25);' +
      ' var root25 = shadowHost25.attachShadow({mode: ''open''});' +
      ' root25.innerHTML = ''<slot></slot>'';' +
      ' var log25 = ''''; var sync25;' +
      ' root25.addEventListener(''slotchange'', function() { log25 += ''slot''; });' +
      ' shadowHost25.appendChild(document.createTextNode(''first''));' +
      ' var observer25 = new MutationObserver(function() { log25 += ''observer,''; });' +
      ' observer25.observe(shadowHost25, {childList: true});' +
      ' shadowHost25.appendChild(document.createTextNode(''second''));' +
      ' sync25 = log25;');
    CheckStr('sync25', '', 'slotchange waits for realm microtasks');
    CheckStr('log25', 'observer,slot', 'mutation observers deliver before batched slotchange');
    CheckBool('(function() { try { shadowHost25.attachShadow({mode: ''open''}); }' +
      ' catch (e) { return e.name === ''NotSupportedError''; } return false; })()',
      True, 'second attachShadow throws through JS');
    ExecOk('observer25.disconnect();');

    // ---- navigator / location / history ----
    CheckBool('navigator.userAgent.length > 0', True, 'navigator userAgent');
    CheckStr('navigator.platform', 'Win64', 'navigator platform');
    CheckStr('location.href', 'https://example.test/page?x=1#top',
      'location href');
    CheckStr('location.origin', 'https://example.test', 'location origin');
    CheckStr('location.protocol', 'https:', 'location protocol');
    CheckStr('location.hostname', 'example.test', 'location hostname');
    CheckStr('location.pathname', '/page', 'location pathname');
    CheckStr('location.search', '?x=1', 'location search');
    CheckStr('location.hash', '#top', 'location hash');
    CheckStr('location.port', '', 'location empty port');
    ExecOk('location.hash = ''#new'';');
    CheckStr('location.hash', '#new', 'location hash set');
    CheckNum('history.length', 1, 'history initial length');
    ExecOk('history.pushState({n: 5}, '''', ''/next?y=2'');');
    CheckStr('location.pathname', '/next', 'pushState updates location');
    CheckNum('history.state.n', 5, 'pushState state');
    CheckNum('history.length', 2, 'history length after push');
    ExecOk('history.back();');
    CheckStr('location.pathname', '/page', 'history back');
    CheckBool('history.state === null', True, 'history state after back');

    // ---- matchMedia ----
    CheckBool('matchMedia(''(min-width: 600px)'').matches', True,
      'matchMedia wide matches');
    CheckBool('matchMedia(''(max-width: 600px)'').matches', False,
      'matchMedia narrow does not match at 1024');
    CheckStr('matchMedia(''(max-width: 600px)'').media',
      '(max-width: 600px)', 'matchMedia media text');
    var MC: TGpMediaContext := TGpCss.DefaultMediaContext;
    MC.Width := 500;
    Bindings.MediaContext := MC;
    CheckBool('matchMedia(''(max-width: 600px)'').matches', True,
      'matchMedia re-evaluates against new context');
    Bindings.MediaContext := TGpCss.DefaultMediaContext;

    // ---- URL / URLSearchParams ----
    ExecOk('var u1 = new URL(''https://EXAMPLE.test/a/../b?x=1#f'');');
    CheckStr('u1.href', 'https://example.test/b?x=1#f', 'URL normalization');
    CheckStr('u1.hostname', 'example.test', 'URL hostname');
    CheckStr('u1.pathname', '/b', 'URL pathname');
    CheckStr('u1.search', '?x=1', 'URL search');
    CheckStr('u1.hash', '#f', 'URL hash');
    CheckStr('u1.origin', 'https://example.test', 'URL origin');
    CheckStr('u1.protocol', 'https:', 'URL protocol');
    ExecOk('u1.searchParams.append(''y'', ''2'');');
    CheckStr('u1.href', 'https://example.test/b?x=1&y=2#f',
      'URL searchParams sync to href');
    CheckStr('u1.searchParams.get(''y'')', '2', 'searchParams get');
    CheckBool('u1.searchParams === u1.searchParams', True,
      'searchParams identity');
    ExecOk('u1.search = ''?z=9'';');
    CheckStr('u1.searchParams.get(''z'')', '9', 'href search sync to params');
    ExecOk('var u2 = new URL(''rel/path'', ''https://example.test/dir/page'');');
    CheckStr('u2.pathname', '/dir/rel/path', 'URL relative resolution');
    CheckBool('(function() { try { new URL(''http://[''); return false; }' +
      ' catch (e) { return e instanceof TypeError; } })()',
      True, 'invalid URL throws TypeError');
    ExecOk('var sp = new URLSearchParams(''b=2&a=1&b=3'');');
    CheckStr('sp.get(''b'')', '2', 'URLSearchParams get first');
    CheckNum('sp.getAll(''b'').length', 2, 'URLSearchParams getAll');
    CheckBool('sp.has(''a'')', True, 'URLSearchParams has');
    CheckBool('sp.get(''nope'') === null', True, 'URLSearchParams get missing');
    ExecOk('sp.set(''b'', ''9''); sp.append(''c'', ''4'');');
    CheckStr('sp.toString()', 'b=9&a=1&c=4', 'URLSearchParams set/append');
    ExecOk('sp.delete(''c''); sp.sort();');
    CheckStr('sp.toString()', 'a=1&b=9', 'URLSearchParams delete/sort');

    // ---- TextEncoder / TextDecoder ----
    ExecOk('var enc1 = new TextEncoder(); var bytes1 = enc1.encode(''h\u00e9'');');
    CheckNum('bytes1.length', 3, 'TextEncoder utf8 length');
    CheckNum('bytes1[0]', 104, 'TextEncoder byte 0');
    CheckNum('bytes1[1]', 195, 'TextEncoder byte 1');
    CheckBool('bytes1 instanceof Uint8Array', True, 'encode returns Uint8Array');
    CheckStr('enc1.encoding', 'utf-8', 'TextEncoder encoding');
    ExecOk('var dec1 = new TextDecoder();');
    CheckStr('dec1.decode(new Uint8Array([104, 105]))', 'hi',
      'TextDecoder decode');
    CheckStr('new TextDecoder(''utf-16le'').decode(' +
      'new Uint8Array([104, 0, 105, 0]))', 'hi', 'TextDecoder utf16le');
    CheckBool('(function() { try { new TextDecoder(''bogus-enc'');' +
      ' return false; } catch (e) { return e instanceof RangeError; } })()',
      True, 'TextDecoder invalid label RangeError');

    // ---- MutationObserver ----
    ExecOk('var moLog = ''''; var moType = ''''; var moAdded = 0;' +
      ' var moIsEl = false; var moHost = document.getElementById(''app'');' +
      ' var mo = new MutationObserver(function(recs, obs) {' +
      '  moLog = moLog + recs.length; moType = recs[0].type;' +
      '  moAdded = recs[0].addedNodes.length;' +
      '  moIsEl = (recs[0].addedNodes[0] === moNewEl); });' +
      ' mo.observe(moHost, {childList: true});' +
      ' var moNewEl = document.createElement(''i'');' +
      ' moHost.appendChild(moNewEl);');
    CheckStr('moType', 'childList', 'MutationObserver record type');
    CheckNum('moAdded', 1, 'MutationObserver addedNodes');
    CheckBool('moIsEl', True, 'MutationObserver addedNode identity');
    ExecOk('var mo2 = new MutationObserver(function() {});' +
      ' mo2.observe(moHost, {childList: true});' +
      ' moHost.appendChild(document.createElement(''b''));' +
      ' var taken = mo2.takeRecords();' +
      ' var takenLen = taken.length;' +
      ' var takenTag = taken[0].addedNodes[0].tagName;');
    CheckNum('takenLen', 1, 'takeRecords length');
    CheckStr('takenTag', 'B', 'takeRecords record');
    ExecOk('mo.disconnect(); moHost.appendChild(document.createElement(''u''));');
    CheckStr('moLog', '11', 'disconnect stops delivery');

    // Replacing markup detaches the original node but keeps JS references alive.
    ExecOk('var replacedSpan = moHost.querySelector(''span'');' +
      ' replacedSpan.outerHTML = ''<strong id="replacement">new</strong>'';' +
      ' var replacementRecords = mo2.takeRecords();');
    CheckBool('replacedSpan.parentNode === null', True, 'outerHTML detaches the old node');
    CheckStr('replacedSpan.textContent', 'x', 'detached node keeps its subtree');
    CheckStr('document.getElementById(''replacement'').textContent', 'new',
      'outerHTML inserts the replacement');
    CheckBool('replacementRecords.some(function(record) {' +
      ' return record.removedNodes[0] === replacedSpan; })',
      True, 'takeRecords returns the detached node');
    ExecOk('mo2.disconnect();' +
      ' document.getElementById(''replacement'').outerHTML = '''';');

    // ---- customElements registry ----
    CheckBool('(function() { var C = function() {}; ' +
      ' customElements.define(''x-foo'', C);' +
      ' return customElements.get(''x-foo'') === C &&' +
      ' customElements.getName(C) === ''x-foo''; })()',
      True, 'customElements define/get/getName');
    ExecOk('var wdFlag = false;' +
      ' customElements.whenDefined(''x-bar'').then(function() { wdFlag = true; });' +
      ' customElements.define(''x-bar'', function() {});');
    CheckBool('wdFlag', True, 'whenDefined resolves on define');
    CheckBool('(function() { try { customElements.define(''x-foo'', function() {});' +
      ' return false; } catch (e) { return e instanceof TypeError; } })()',
      True, 'duplicate define throws');

    // ---- fetch / Headers / FormData ----
    ExecOk('var fetchText = ''''; var fetchStatus = 0; var fetchOk = false;' +
      ' var fetchCT = '''';' +
      ' fetch(''/ok'').then(function(r) { fetchStatus = r.status;' +
      '  fetchOk = r.ok; fetchCT = r.headers.get(''content-type'');' +
      '  return r.text(); }).then(function(t) { fetchText = t; });');
    CheckStr('fetchText', 'hello fetch', 'fetch text');
    CheckNum('fetchStatus', 200, 'fetch status');
    CheckBool('fetchOk', True, 'fetch ok');
    CheckStr('fetchCT', 'text/plain', 'fetch response header');
    Check(LastFetchUrl = 'https://example.test/ok', 'fetch relative resolved');
    ExecOk('var jsonA = 0; fetch(''/json'').then(function(r) { return r.json(); })' +
      '.then(function(j) { jsonA = j.a; });');
    CheckNum('jsonA', 7, 'fetch json');
    ExecOk('var nfStatus = 0; var nfOk = true; var nfText = '''';' +
      ' fetch(''/missing'').then(function(r) { nfStatus = r.status;' +
      '  nfOk = r.ok; return r.text(); }).then(function(t) { nfText = t; });');
    CheckNum('nfStatus', 404, 'fetch 404 status');
    CheckBool('nfOk', False, 'fetch 404 not ok');
    CheckStr('nfText', 'nope', 'fetch 404 body');
    ExecOk('var rejTE = false; var rejOther = ''no'';' +
      ' fetch(''/boom'').then(function() { rejOther = ''fulfilled''; })' +
      '.catch(function(e) { rejTE = e instanceof TypeError;' +
      ' rejOther = ''caught''; });');
    CheckBool('rejTE', True, 'fetch transport failure rejects TypeError');
    CheckStr('rejOther', 'caught', 'fetch rejection caught');
    ExecOk('fetch(''/echo'', {method: ''post'', headers: {''X-A'': ''1''},' +
      ' body: ''a=b''});');
    Check(LastFetchMethod = 'POST', 'fetch POST method');
    Check(LastFetchBody = 'a=b', 'fetch POST body');
    Check(LastFetchXA = '1', 'fetch init headers');
    CheckBool('(function() { var h = new Headers({''x-a'': ''1''});' +
      ' if (h.get(''x-a'') !== ''1'') return false;' +
      ' h.set(''x-a'', ''2''); if (h.get(''x-a'') !== ''2'') return false;' +
      ' h.append(''x-b'', ''3''); if (!h.has(''x-b'')) return false;' +
      ' h.delete(''x-b''); return !h.has(''x-b'') && h.get(''x-b'') === null; })()',
      True, 'Headers methods');
    CheckBool('(function() { var fd = new FormData();' +
      ' fd.append(''a'', ''1''); fd.append(''a'', ''2'');' +
      ' return fd.get(''a'') === ''1'' && fd.getAll(''a'').length === 2 &&' +
      ' fd.has(''a'') && fd.get(''zz'') === null; })()',
      True, 'FormData methods');
    ExecOk('var fd2 = new FormData(); fd2.append(''a'', ''1'');' +
      ' fd2.append(''a'', ''2'');' +
      ' fetch(''/form'', {method: ''POST'', body: fd2});');
    Check(LastFetchBody = 'a=1&a=2', 'fetch FormData body urlencoded');
    Check(Pos('urlencoded', LastFetchContentType) > 0,
      'fetch FormData content type');
    CheckBool('(function() { try { fetch(''/ok'', {body: ''x''});' +
      ' return false; } catch (e) { return e instanceof TypeError; } })()',
      True, 'fetch GET with body throws');

    // ---- GC integration (44.c) ----
    var V1, V2: TGpJsValue;
    V1 := Bindings.WrapNode(Doc.Body);
    V2 := Bindings.WrapNode(Doc.Body);
    Check(V1.IsObject and V2.IsObject and (V1.ObjectValue = V2.ObjectValue),
      'Pascal WrapNode identity');
    // Pin in the realm global scope (the child Env scope is only
    // traced while executing — the 44.c Pascal-pin contract).
    Realm.GlobalScope.Define('keepEl', Bindings.WrapNode(Doc.Body));
    Realm.Heap.CollectAll;
    CheckBool('keepEl === document.body', True,
      'rooted wrapper survives CollectAll');
    CheckStr('keepEl.tagName', 'BODY',
      'rooted wrapper still functional after CollectAll');
    ExecOk('(function() { var e = document.getElementById(''txt''); })();');
    var CountBefore: Integer := Realm.Heap.RegisteredCount;
    Realm.Heap.CollectAll;
    Check(Realm.Heap.RegisteredCount < CountBefore,
      'unrooted wrapper reclaimed by CollectAll');
    ExecOk('var survCount = 0;' +
      ' document.getElementById(''app'').addEventListener(''surv'',' +
      ' function(ev) { survCount = survCount + 1; });');
    Realm.Heap.CollectAll;
    ExecOk('document.getElementById(''app'').dispatchEvent(new Event(''surv''));');
    CheckNum('survCount', 1, 'anonymous JS listener survives CollectAll');

  finally
    Env := nil;
    Bindings.Free;
    Doc.Free;
    Realm.Free;
  end;

  // ---- step 49: browsing-context integration ----
  var Loader49 := TGpLoader.Create(TGp49SinkFactory);
  var Ctx49 := TGpBrowsingContext.Create(Loader49);
  try
    Check(Ctx49.Navigate('https://example.test/start').IsOk, '49 ctx navigate start');
    Realm := TGpJsRealm.Create;
    Doc := Ctx49.Document; // owned by Ctx49; freed with it below
    Bindings := TGpJsDomBindings.Create(Realm, Doc, FetchHandler);
    Env := TGpJsEnvironment.Create(Realm);
    try
      Bindings.Install;
      ExecOk('var pops = 0;');
      ExecOk('window.addEventListener(''popstate'', function() { pops = pops + 1; });');
      CheckNum('history.length', 1, '49 js history initial length');
      ExecOk('history.pushState({n: 7}, '''', ''/next'');');
      CheckNum('history.state.n', 7, '49 js pushState state');
      Check(Ctx49.HistoryLength = 3, '49 ctx history length after pushState');
      Check(Ctx49.Url = 'https://example.test/next', '49 ctx URL after pushState');
      Check(Ctx49.HistoryIndex = 2, '49 ctx index after pushState');
      ExecOk('history.back();');
      CheckStr('location.pathname', '/start', '49 js back pathname');
      Check(Ctx49.HistoryIndex = 1, '49 ctx index after js back');
      Check(Ctx49.Url = 'https://example.test/start', '49 ctx URL after js back');
      CheckNum('pops', 1, '49 popstate fired by ctx traversal');
      ExecOk('history.forward();');
      CheckNum('pops', 2, '49 popstate on js forward');
      CheckStr('location.pathname', '/next', '49 js forward pathname');
      ExecOk('history.replaceState({n: 8}, '''', ''/replaced'');');
      Check(Ctx49.Url = 'https://example.test/replaced', '49 ctx URL after replaceState');
      Check(Ctx49.HistoryLength = 3, '49 ctx length after replaceState');
      // Full navigations route through the context hook (49).
      ExecOk('location.assign(''/assigned'');');
      Check(Ctx49.Url = 'https://example.test/assigned', '49 ctx URL after assign');
      Check(Ctx49.HistoryLength = 4, '49 ctx length after assign');
      CheckStr('location.pathname', '/assigned', '49 js location after assign');
      ExecOk('location.replace(''/replaced2'');');
      Check(Ctx49.Url = 'https://example.test/replaced2', '49 ctx URL after location.replace');
      Check(Ctx49.HistoryLength = 4, '49 ctx length after location.replace');
      ExecOk('location.reload();');
      Check(Ctx49.Url = 'https://example.test/replaced2', '49 ctx URL after reload');
      Check(Ctx49.HistoryLength = 4, '49 ctx length after reload');
    finally
      Env := nil;
      Bindings.Free;
      Realm.Free;
    end;
  finally
    Ctx49.Free;
    Loader49.Free;
  end;

  // ---- step 50: load pipeline with real JS script execution ----
  var Loader50 := TGpLoader.Create(TGp49SinkFactory);
  var Ctx50 := TGpBrowsingContext.Create(Loader50);
  var Host50 := TGpJsDocumentScripts.Create;
  try
    Host50.InstallOn(Ctx50);
    Check(Ctx50.Navigate('https://example.test/scriptpage').IsOk, '50 ctx navigate scriptpage');
    Check(Ctx50.Title = 'Ran', '50 blocking script mutated title during load');

    var RR50: TGpJsEvalResult;
    RR50 := Host50.RunScript(Ctx50.Document, 'window.__order.join('','')');
    Check(RR50.IsOk and (RR50.Value.StringValue = 'b,x,a,d'),
      '50 script order b,x,a,d');
    RR50 := Host50.RunScript(Ctx50.Document, 'window.__dcl');
    Check(RR50.IsOk and (RR50.Value.StringValue = 'interactive'),
      '50 readyState at DOMContentLoaded');
    RR50 := Host50.RunScript(Ctx50.Document, 'window.__load');
    Check(RR50.IsOk and (RR50.Value.StringValue = 'complete'),
      '50 readyState at load');
    RR50 := Host50.RunScript(Ctx50.Document, 'document.readyState');
    Check(RR50.IsOk and (RR50.Value.StringValue = 'complete'),
      '50 readyState after load');
    var Link50 := TGpHTMLLinkElement(Ctx50.Document.QuerySelector('link'));
    Check((Link50 <> nil) and (Link50.Sheet <> nil), '50 link stylesheet loaded by pipeline');

    // A new document gets a fresh realm through the same host.
    Check(Ctx50.Navigate('https://example.test/other50').IsOk, '50 ctx navigate other');
    RR50 := Host50.RunScript(Ctx50.Document, 'typeof window.__order');
    Check(RR50.IsOk and (RR50.Value.StringValue = 'undefined'),
      '50 fresh realm per document');
  finally
    Host50.Free; // frees realm/bindings for the current doc first
    Ctx50.Free;
    Loader50.Free;
  end;
  Writeln('GpJs46Tests PASS');
end.
