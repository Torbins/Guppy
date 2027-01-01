{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

// Step 53: TGpBrowser core - navigation events (location/title/progress/
// DOM ready/load/errors), JS EvalJS + console sink, GetHTML/InsertCSS,
// screenshot PNG output, history traversal, LoadHTML, resize/dispatch.

program GpBrowser53Tests;

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

uses
  Winapi.Windows, Winapi.D2D1,
  System.SysUtils, System.Classes, System.IOUtils, System.Math, System.SyncObjs, Vcl.Graphics, Vcl.Direct2D,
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
  Gp.Js.DomBindings in '..\..\src\Gp.Js\Gp.Js.DomBindings.pas',
  Gp.Text in '..\..\src\Gp.Text\Gp.Text.pas',
  Gp.HarfBuzz.Api in '..\..\src\Gp.Text\Gp.HarfBuzz.Api.pas',
  Gp.Text.HarfBuzz in '..\..\src\Gp.Text\Gp.Text.HarfBuzz.pas',
  Gp.Text.WinFontFiles in '..\..\src\Gp.Text\Gp.Text.WinFontFiles.pas',
  Gp.Svg.Geometry in '..\..\src\Gp.Layout\Gp.Svg.Geometry.pas',
  Gp.Svg.BoxGeometry in '..\..\src\Gp.Layout\Gp.Svg.BoxGeometry.pas',
  Gp.Svg.Text in '..\..\src\Gp.Layout\Gp.Svg.Text.pas',
  Gp.Svg.Layout in '..\..\src\Gp.Layout\Gp.Svg.Layout.pas',
  Gp.Svg.Clip in '..\..\src\Gp.Layout\Gp.Svg.Clip.pas',
  Gp.Layout in '..\..\src\Gp.Layout\Gp.Layout.pas',
  Gp.Viewport in '..\..\src\Gp.Layout\Gp.Viewport.pas',
  Gp.Geometry in '..\..\src\Gp.Layout\Gp.Geometry.pas',
  Gp.Window in '..\..\src\Gp.Web\Gp.Window.pas',
  Gp.Svg.Paint in '..\..\src\Gp.Render\Gp.Svg.Paint.pas',
  Gp.Svg.Filter in '..\..\src\Gp.Render\Gp.Svg.Filter.pas',
  Gp.Render in '..\..\src\Gp.Render\Gp.Render.pas',
  Gp.Svg.Raster in '..\..\src\Gp.RendererSoft\Gp.Svg.Raster.pas',
  Gp.Svg.FilterRaster in '..\..\src\Gp.RendererSoft\Gp.Svg.FilterRaster.pas',
  Gp.Svg.EffectRaster in '..\..\src\Gp.RendererSoft\Gp.Svg.EffectRaster.pas',
  Gp.RendererSoft in '..\..\src\Gp.RendererSoft\Gp.RendererSoft.pas',
  Gp.RendererVcl in '..\..\src\Gp.RendererSoft\Gp.RendererVcl.pas',
  Gp.RendererDirect2D in '..\..\src\Gp.RendererSoft\Gp.RendererDirect2D.pas',
  Gp.PngImage in '..\..\src\Gp.RendererSoft\Gp.PngImage.pas',
  Gp.Browser in '..\..\src\Gp.Web\Gp.Browser.pas';

type
  TMockSink = class(TInterfacedObject, IGpHttpSink)
  public
    function Send(const ARequest: TGpRequest;
      const ACancellation: TGpCancellation): TGpResult<TGpResponse, TGpNetError>;
  end;

  TContextShaper = class(TInterfacedObject, IGpPositionedFontFace, IGpPositionedTextShaper, IGpPositionedOutlineSink)
    OmitCombiningMark: Boolean;
    function CollectionIndex: UInt32;
    function Shape(const ARequest: TGpPositionedTextRequest): TGpResult<TGpPositionedGlyphRun, TGpError>;
    function TryOutlines(const ARun: TGpPositionedGlyphRun; out AOutlines: TArray<TGpGlyphOutline>): Boolean;
  end;

function TContextShaper.CollectionIndex: UInt32;
begin
  Result := 0;
end;

function TContextShaper.Shape(const ARequest: TGpPositionedTextRequest): TGpResult<TGpPositionedGlyphRun, TGpError>;
begin
  var Run: TGpPositionedGlyphRun;
  Run.Face := Self;
  Run.Text := ARequest.Text;
  Run.TextStart := ARequest.TextStart;
  Run.TextLength := ARequest.TextLength;
  Run.Direction := ARequest.Direction;
  Run.Metrics.Ascent := 12;
  Run.Metrics.Descent := 4;
  SetLength(Run.Glyphs, Run.TextLength);
  for var I := 0 to High(Run.Glyphs) do
  begin
    Run.Glyphs[I].Cluster := Run.TextStart + I;
    Run.Glyphs[I].Id := 1;
    if Run.Glyphs[I].Cluster > 0 then Inc(Run.Glyphs[I].Id);
    if Run.Glyphs[I].Cluster + 1 < UInt32(Length(Run.Text)) then Inc(Run.Glyphs[I].Id, 2);
    if ARequest.Language = 'ja' then Inc(Run.Glyphs[I].Id, 4);
    if OmitCombiningMark and (Run.Text[Run.TextStart + I + 1] = #$0301) then
      Run.Glyphs[I].Id := 0;
    Run.Glyphs[I].UnsafeToBreak := I > 0;
    Run.Glyphs[I].Advance := TGpPointF.Create(20, 0);
  end;
  Result := TGpResult<TGpPositionedGlyphRun, TGpError>.Ok(Run);
end;

function TContextShaper.TryOutlines(const ARun: TGpPositionedGlyphRun;
  out AOutlines: TArray<TGpGlyphOutline>): Boolean;
begin
  SetLength(AOutlines, Length(ARun.Glyphs));
  Result := True;
end;

function MockFactory: IGpHttpSink;
begin
  Result := TMockSink.Create;
end;

var
  FontResponseGate: TEvent;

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
  if UrlStr.EndsWith('/webfont.woff') or UrlStr.EndsWith('/webfont.woff2') then
  begin
    var Index := 3;
    if UrlStr.EndsWith('.woff2') then Index := 4;
    Resp.Body := TFile.ReadAllBytes(ParamStr(Index));
    Exit(TGpResult<TGpResponse, TGpNetError>.Ok(Resp));
  end;
  if UrlStr.EndsWith('/cors-redirect.ttf') then
  begin
    Resp.StatusCode := 302;
    Resp.Headers.Add('Location', 'http://other.test/allowed.ttf');
    Exit(TGpResult<TGpResponse, TGpNetError>.Ok(Resp));
  end;
  if UrlStr.EndsWith('/allowed.ttf') or UrlStr.EndsWith('/blocked.ttf') or
    UrlStr.EndsWith('/delayed.ttf') or UrlStr.EndsWith('/optional.ttf') then
  begin
    if UrlStr.EndsWith('/delayed.ttf') or UrlStr.EndsWith('/optional.ttf') then
      while FontResponseGate.WaitFor(10) = wrTimeout do
        if (ACancellation <> nil) and ACancellation.IsCancelled then
          Exit(TGpResult<TGpResponse, TGpNetError>.Err(TGpNetError.Create(GpNetCancelled, 'Cancelled')));
    if UrlStr.EndsWith('/allowed.ttf') and (ARequest.Headers.Get('Origin') = 'http://example.test') and
      (ARequest.Headers.Get('Cookie') = '') then
      Resp.Headers.Add('Access-Control-Allow-Origin', 'http://example.test');
    Resp.Body := TFile.ReadAllBytes(ParamStr(2));
    Exit(TGpResult<TGpResponse, TGpNetError>.Ok(Resp));
  end;
  if UrlStr.EndsWith('/assets/test-font.ttf') or UrlStr.EndsWith('/assets/nested/import-font.ttf') then
  begin
    Resp.Headers.Add('Content-Type', 'font/ttf');
    Resp.Body := TFile.ReadAllBytes(ParamStr(2));
    Exit(TGpResult<TGpResponse, TGpNetError>.Ok(Resp));
  end;
  if UrlStr.EndsWith('/assets/fonts.css') then
  begin
    Resp.Headers.Add('Content-Type', 'text/css');
    Resp.Body := TEncoding.UTF8.GetBytes('@font-face { font-family: Fixture; src: url(test-font.ttf); }');
    Exit(TGpResult<TGpResponse, TGpNetError>.Ok(Resp));
  end;
  if UrlStr.EndsWith('/assets/imports.css') or UrlStr.EndsWith('/assets/nested/definitions.css') then
  begin
    Resp.Headers.Add('Content-Type', 'text/css');
    if UrlStr.EndsWith('/assets/imports.css') then
      Body := '@import url(nested/definitions.css);'
    else
      Body := '@font-face { font-family: Fixture; src: url(invalid.ttf), url(import-font.ttf); }';
    Resp.Body := TEncoding.UTF8.GetBytes(Body);
    Exit(TGpResult<TGpResponse, TGpNetError>.Ok(Resp));
  end;
  if UrlStr.EndsWith('/guide/index.html') then
    Body := '<!doctype html><title>Guide</title><base href="/manual/">' +
      '<link rel="stylesheet" href="guide.css"><div class="main">' + sLineBreak +
      '<a id="sidebar" href="sections/second.html" target="manual">Next section</a>' + sLineBreak +
      '<div class="pane">' + sLineBreak +
      '<iframe name="manual" src="sections/first.html"></iframe>' + sLineBreak +
      '</div></div>'
  else if UrlStr.EndsWith('/manual/guide.css') then
  begin
    Resp.Headers.Add('Content-Type', 'text/css');
    Body := 'body { margin: 0; } .main { position: absolute; top: 20px; bottom: 30px; width: 100%; }' +
      '.pane { position: absolute; left: 100px; right: 20px; top: 0; height: 100%; }' +
      '.pane iframe { width: 100%; height: 100%; border: none; }';
  end
  else if UrlStr.EndsWith('/manual/sections/first.html') then
    Body := '<title>First</title><body style="margin:0">' +
      '<div style="width:500px;height:400px;background-color:#00bb00"></div>'
  else if UrlStr.EndsWith('/manual/sections/second.html') then
    Body := '<title>Second</title><body style="margin:0">' +
      '<div style="width:500px;height:400px;background-color:#0000bb">' +
      '<a id="inner-link" href="first.html">First section</a></div>'
  else if UrlStr.EndsWith('/geometry.html') then
    Body := '<!doctype html><link rel="stylesheet" href="/manual/guide.css">' +
      '<div id="target" class="main"></div><script>' +
      'var el = document.getElementById("target"); var initialWidth = el.clientWidth;' +
      'el.setAttribute("style", "width:42px");' +
      'document.title = initialWidth + ":" + el.clientWidth;' +
      '</script>'
  else if Pos('/page2', UrlStr) > 0 then
    Body := '<title>P2</title><p>two</p>'
  else if Pos('/fail', UrlStr) > 0 then
    Exit(TGpResult<TGpResponse, TGpNetError>.Err(
      TGpNetError.Create(GpNetConnectionFailed, 'mock failure')))
  else
    Body := '<title>Orig</title>' +
      '<script>document.title = ''Scripted''; console.log(''hello'', 42);</script>' +
      '<p id="p">text</p><input id="t" type="text">';
  if not UrlStr.EndsWith('/manual/guide.css') then
    Resp.Headers.Add('Content-Type', 'text/html');
  Resp.Body := TEncoding.UTF8.GetBytes(Body);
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

procedure CheckNamedFrame(ALoader: TGpLoader);
const
  GuideUrl = 'http://example.test/guide/index.html';
var
  Frame: TGpHTMLIFrameElement;
  Child: TGpBrowsingContext;
  Bounds, LinkRect: TGpRectF;
  Canvas: TGpCanvas;
  Pixel: TGpRgba;
  X, Y: Double;
begin
  var B := TGpBrowser.Create(ALoader, 320, 210);
  try
    Check(B.Navigate(GuideUrl), 'navigate to guide');
    Frame := B.Document.QuerySelector('iframe') as TGpHTMLIFrameElement;
    Child := B.BrowsingContext.FindByName('manual');
    Check((Child <> nil) and (Frame.ContentDocument = Child.Document) and
      (Child.Url = 'http://example.test/manual/sections/first.html'), 'frame src uses parent base URL');
    Bounds := B.Viewport.BoundingRectFor(Frame);
    Check((Bounds.Left = 100) and (Bounds.Top = 20) and (Bounds.Width = 200) and
      (Bounds.Height = 160), 'frame uses the available width and height');

    Canvas := TGpRendererSoft.Render(B.BuildDisplayList, 320, 210, TGpRgba.Create(255, 255, 255));
    Pixel := Canvas.Pixel(280, 160);
    Check((Pixel.R = 0) and (Pixel.G = $BB) and (Pixel.B = 0), 'initial frame content paints');
    Pixel := Canvas.Pixel(303, 160);
    Check((Pixel.R = 255) and (Pixel.G = 255) and (Pixel.B = 255), 'child overflow clipped on right');
    Pixel := Canvas.Pixel(280, 185);
    Check((Pixel.R = 255) and (Pixel.G = 255) and (Pixel.B = 255), 'child overflow clipped below');

    LinkRect := B.Viewport.BoundingRectFor(B.Document.GetElementById('sidebar'));
    X := LinkRect.Left + LinkRect.Width / 2;
    Y := LinkRect.Top + LinkRect.Height / 2;
    B.DispatchPointer('mouseup', X, Y);
    B.DispatchPointer('mousedown', X, Y, 1);
    B.DispatchPointer('mouseup', X, Y, 1);
    B.DispatchPointer('mousedown', X, Y);
    B.DispatchPointer('mouseup', 280, 160);
    Check(Child.Title = 'First', 'unpaired, non-primary or mismatched release does not activate link');
    B.DispatchPointer('mousedown', X, Y);
    B.DispatchPointer('mouseup', X, Y);
    Check((Child.Title = 'Second') and (B.Location = GuideUrl) and
      (Length(B.BrowsingContext.Spawned) = 0), 'primary click navigates the named frame in place');
    Canvas := TGpRendererSoft.Render(B.BuildDisplayList, 320, 210, TGpRgba.Create(255, 255, 255));
    Pixel := Canvas.Pixel(280, 160);
    Check((Pixel.R = 0) and (Pixel.G = 0) and (Pixel.B = $BB), 'frame repaint uses the new document');

    Check(B.Navigate('about:blank') and (B.BrowsingContext.FindByName('manual') = nil),
      'inactive frame is not a named target');
    Check(B.Back and (B.BrowsingContext.FindByName('manual') = Child) and (Child.Title = 'Second'),
      'back restores the frame and its navigation');
    LinkRect := Child.FrameViewport(Bounds.Width, Bounds.Height)
      .BoundingRectFor(Child.Document.GetElementById('inner-link'));
    X := Bounds.Left + LinkRect.Left + LinkRect.Width / 2;
    Y := Bounds.Top + LinkRect.Top + LinkRect.Height / 2;
    B.DispatchPointer('mousedown', X, Y);
    B.DispatchPointer('mouseup', X, Y);
    Check(Child.Title = 'First', 'pointer coordinates reach a link inside the frame');
    Frame.Src := 'sections/second.html';
    Check(Child.Title = 'Second', 'setting a relative src still resolves against the parent base');

    Frame.Parent.RemoveChild(Frame);
    Frame.Free;
    B.BrowsingContext.SyncFrames;
    Check(B.BrowsingContext.FindByName('manual') = nil, 'removed and freed frame is not retained');
  finally
    B.Free;
  end;
end;

procedure CheckLayoutDuringScript(ALoader: TGpLoader);
begin
  var Browser := TGpBrowser.Create(ALoader, 200, 120);
  try
    Check(Browser.Navigate('http://example.test/geometry.html'), 'navigate to geometry fixture');
    Check(Browser.Title = '200:42', 'script geometry flushes downloaded CSS and later DOM changes: ' + Browser.Title);
    Check(Browser.Viewport.BoundingRectFor(Browser.Document.GetElementById('target')).Width = 42,
      'completed load keeps the current geometry');
  finally
    Browser.Free;
  end;
end;

procedure CheckTextShaping(const AScenario: string);
const
  MissingGlyph = #$DBFF#$DFFF;
  Markup = '<!doctype html><style>body { margin:0; font: 24px ''No Such Test Font'', Arial }</style>' +
    '<div>Browser</div><div>' + MissingGlyph + '</div>' +
    '<iframe width="140" height="45" srcdoc="<div style=''font:18px Arial''>Frame</div>"></iframe>';

  function CheckItems(const AList: TGpDisplayList; APositioned: Boolean): TGpRenderItem;
  begin
    Result := Default(TGpRenderItem);
    var MainFound := False;
    var FrameFound := False;
    var FallbackFound := False;
    for var Item in AList.Items do
    begin
      var Positioned := Item.PositionedRun.Face <> nil;
      var Text := Item.Text;
      if Positioned then Text := Item.PositionedRun.Text;
      if (Text = 'Browser') or (Text = 'Frame') then
      begin
        Check(Positioned = APositioned, Text + ' uses the browser-selected shaper');
        if Text = 'Browser' then
        begin
          MainFound := True;
          Result := Item;
        end
        else
          FrameFound := True;
      end;
      if (Text = MissingGlyph) and (Item.Kind = gpRenderText) and not Positioned then
        FallbackFound := True;
    end;
    Check(MainFound and FrameFound and FallbackFound, 'main, frame and GDI fallback items are present');
  end;

  procedure CheckHardwareTarget(const AList: TGpDisplayList; const AClear: TGpRgba);
  begin
    var Window := CreateWindowEx(0, 'STATIC', nil, WS_POPUP, 0, 0, 180, 120, 0, 0, HInstance, nil);
    Check(Window <> 0, 'create Direct2D test window');
    try
      var Canvas := TDirect2DCanvas.Create(Window);
      try
        if Canvas.RenderTarget.IsSupported(D2D1RenderTargetProperties(D2D1_RENDER_TARGET_TYPE_HARDWARE)) then
        begin
          Check(TGpRendererDirect2D.RenderToCanvas(AList, Canvas, AClear), 'hardware target paints the browser list');
          Writeln('B3.1 Direct2D hardware PASS');
        end
        else
          Writeln('B3.1 Direct2D hardware skipped (unavailable)');
      finally
        Canvas.Free;
      end;
    finally
      DestroyWindow(Window);
    end;
  end;

begin
  var Browser := TGpBrowser.Create(nil, 180, 120);
  var Legacy := TGpBrowser.Create(nil, 180, 120, gpTextGdi);
  try
    var Positioned := AScenario = 'harfbuzz';
    var Reason := Browser.TextShapingFallbackReason;
    if Positioned then
      Check((Browser.TextShaping = gpTextHarfBuzz) and (Reason = ''), 'valid application DLL selects HarfBuzz')
    else
    begin
      Check(Browser.TextShaping = gpTextGdi, 'unavailable application DLL selects GDI');
      if AScenario = 'missing' then
        Check(Reason.StartsWith('HarfBuzz DLL not found:'), 'reports why the DLL was unavailable')
      else
        Check(Reason.StartsWith('HarfBuzz DLL rejected:'), 'reports the incompatible library');
    end;
    Check((Legacy.TextShaping = gpTextGdi) and (Legacy.TextShapingFallbackReason = ''),
      'explicit GDI does not attempt to load a DLL');
    Check(Browser.LoadHTML(Markup) and Legacy.LoadHTML(Markup), 'load text and frame in both browsers');
    CheckItems(Legacy.BuildDisplayList, False);
    var List := Browser.BuildDisplayList;
    var Item := CheckItems(List, Positioned);
    CheckItems(Legacy.BuildDisplayList, False);
    Check(Browser.ScreenshotPng <> '', 'browser software screenshot uses its selected text path');

    if Positioned and TGpRendererDirect2D.Supported then
    begin
      var Clear := TGpRgba.Create(255, 255, 255);
      var Cpu := TGpRendererSoft.Render(List, 180, 120, Clear);
      var Bitmap := TBitmap.Create;
      try
        Check(TGpRendererDirect2D.RenderToBitmap(List, 180, 120, Clear, Bitmap), 'Direct2D paints the browser list');
        var SharedInk := 0;
        var CpuInk := 0;
        for var Y := Floor(Item.Rect.Top) to Ceil(Item.Rect.Bottom) - 1 do
          for var X := Floor(Item.Rect.Left) to Ceil(Item.Rect.Right) - 1 do
            if Cpu.Pixel(X, Y).R < 128 then
            begin
              Inc(CpuInk);
              if (ColorToRGB(Bitmap.Canvas.Pixels[X, Y]) and $FF) < 128 then Inc(SharedInk);
            end;
        Check((CpuInk > 0) and (SharedInk * 10 >= CpuInk * 8), 'software and Direct2D positioned text aligns');
        Writeln('B3.1 Direct2D outline PASS');
      finally
        Bitmap.Free;
      end;
      CheckHardwareTarget(List, Clear);
    end;
    Writeln('B3.1 ', AScenario, ' PASS');
  finally
    Legacy.Free;
    Browser.Free;
  end;
end;

procedure CheckContextualWrap;
const
  WideText = #$4E00#$4E8C;

  function TextBox(ABox: TGpBox; ANode: TGpNode): TGpBox;
  begin
    if ABox.SourceNode = ANode then Exit(ABox);
    for var I := 0 to ABox.ChildCount - 1 do
    begin
      Result := TextBox(ABox.Child(I), ANode);
      if Result <> nil then Exit;
    end;
    Result := nil;
  end;

begin
  var Shaper: IGpPositionedTextShaper := TContextShaper.Create;
  var Fonts := TGpPositionedFontOverride.Some(
    function(const AFamily: string; const ARequest: TGpFontRequest): IGpPositionedTextShaper
    begin
      Result := Shaper;
    end);
  var Doc := TGpDocument.Parse('<body lang="ja" style="margin:0"><div id="sample">' + WideText + '</div>');
  var Viewport := TGpViewport.Create(100, 100, Fonts);
  try
    Viewport.AttachToDocument(Doc);
    var Sample := Doc.GetElementById('sample');
    var Box := TextBox(Viewport.RootBox, Sample.FirstChild);
    Check((Box <> nil) and (Box.TextFragmentCount = 1), 'unbroken unsafe boundary stays in one shaped fragment');
    Check((Box.TextFragment(0).Positioned.Run.Glyphs[0].Id = 7) and
      (Box.TextFragment(0).Positioned.Run.Glyphs[1].Id = 6), 'unbroken glyphs retain context and inherited language');
    Sample.SetAttribute('style', 'width:25px');
    Box := TextBox(Viewport.RootBox, Sample.FirstChild);
    Check((Box <> nil) and (Box.TextFragmentCount = 2), 'a legal unsafe boundary wraps');
    Check((Box.TextFragment(0).Positioned.Run.Glyphs[0].Id = 5) and
      (Box.TextFragment(1).Positioned.Run.Glyphs[0].Id = 5), 'both sides reshape without context across the line');
    Check(Box.TextFragment(1).Rect.Top > Box.TextFragment(0).Rect.Top, 'reshaped pieces use separate lines');
  finally
    Viewport.Free;
    Doc.Free;
  end;
end;

procedure CheckClusterFallback;
begin
  var PrimaryObject := TContextShaper.Create;
  PrimaryObject.OmitCombiningMark := True;
  var Primary: IGpPositionedTextShaper := PrimaryObject;
  var Secondary: IGpPositionedTextShaper := TContextShaper.Create;
  var Fonts := TGpPositionedFontOverride.Some(
    function(const AFamily: string; const ARequest: TGpFontRequest): IGpPositionedTextShaper
    begin
      if AFamily = 'Test Primary' then Result := Primary else Result := Secondary;
    end);
  TGpTextEngine.WithPositionedFontOverride(Fonts,
    procedure
    begin
      var Font := Default(TGpFontRequest);
      Font.Families := ['Test Primary', 'Test Secondary'];
      Font.SizePx := 20;
      var Request := Default(TGpPositionedTextRequest);
      Request.Text := 'BA' + #$0301 + 'C';
      Request.TextLength := Length(Request.Text);
      Request.Direction := gtdLeftToRight;
      var Items := TGpTextEngine.Shared.ItemizePositioned(Font, Request);
      Check(Length(Items) = 3, 'only the unsupported grapheme changes face');
      Check((Items[0].Shaper = Primary) and (Items[2].Shaper = Primary) and
        (Items[1].Shaper = Secondary) and (Items[1].Run.TextStart = 1) and (Items[1].Run.TextLength = 2),
        'base and combining mark fall back together');
      Request.Text := 'A' + #$03A9 + 'B';
      Request.TextLength := Length(Request.Text);
      Items := TGpTextEngine.Shared.ItemizePositioned(Font, Request);
      Check((Length(Items) = 3) and (Items[0].Request.Script = $4C61746E) and
        (Items[1].Request.Script = $4772656B) and (Items[2].Request.Script = $4C61746E),
        'Latin and Greek form distinct script runs even with the same face and direction');
    end);
end;

procedure AwaitFonts(ADocument: TGpDocument);
begin
  var Ready := TGpCssFontFaceSet(ADocument.Fonts).Ready;
  var Deadline := GetTickCount64 + 5000;
  while not Ready.IsResolved and (GetTickCount64 < Deadline) do CheckSynchronize(10);
  Check(Ready.IsResolved, 'document fonts reached readiness');
end;

procedure CheckStylesheetFonts;
const
  Markup = '<body style="font:30px Fixture, Arial"><span>ffi</span>';
  BaseUrl = 'http://example.test/page.html';

  function FixtureText(const AList: TGpDisplayList): TGpRenderItem;
  begin
    for var Item in AList.Items do
      if (Item.PositionedRun.Face <> nil) and (Item.PositionedRun.Text = 'ffi') then
        Exit(Item);
    Check(False, 'fixture text is positioned');
    Result := Default(TGpRenderItem);
  end;

begin
  var Loader := TGpLoader.Create(MockFactory);
  var Browser := TGpBrowser.Create(Loader, 300, 100);
  try
    Check(Browser.TextShaping = gpTextHarfBuzz, 'B3.2 uses the pinned HarfBuzz DLL');
    Check(Browser.LoadHTML(Markup, BaseUrl), 'load before font registration');
    var Original := FixtureText(Browser.BuildDisplayList);
    Browser.InsertCSS('@font-face { font-family: Fixture; src: url(/assets/test-font.ttf); }');
    AwaitFonts(Browser.Document);
    var Loaded := FixtureText(Browser.BuildDisplayList);
    Check(Original.PositionedRun.Face <> Loaded.PositionedRun.Face, 'stylesheet font load updates the face');
    Check(Abs(Original.Rect.Width - Loaded.Rect.Width) > 0.1, 'stylesheet font load updates layout geometry');
    Check(Browser.LoadHTML('<link rel="stylesheet" href="/assets/fonts.css">' + Markup, BaseUrl),
      'load linked stylesheet with relative font URL');
    AwaitFonts(Browser.Document);
    var Linked := FixtureText(Browser.BuildDisplayList);
    Check(Abs(Linked.Rect.Width - Loaded.Rect.Width) < 0.01, 'relative src resolves against the linked sheet');
    Check(Browser.LoadHTML('<link rel="stylesheet" href="/assets/imports.css">' + Markup, BaseUrl),
      'load imported stylesheet with relative font URL');
    AwaitFonts(Browser.Document);
    var Imported := FixtureText(Browser.BuildDisplayList);
    Check(Abs(Imported.Rect.Width - Loaded.Rect.Width) < 0.01,
      'imported sheet keeps its own base and tries the next font source');
    Check(Browser.LoadHTML(Markup, BaseUrl), 'navigate to document without the font');
    Check(FixtureText(Browser.BuildDisplayList).PositionedRun.Face = Original.PositionedRun.Face,
      'stylesheet fonts stay in the document that loaded them');

    Check(Browser.LoadHTML('<body style="font:30px Fixture, Arial"><style>' +
      '@font-face { font-family: Fixture; src: url(/assets/test-font.ttf); }</style>' +
      'f' + #$03A9 + 'i' + #$DBFF#$DFFF + 'l', BaseUrl), 'load mixed script and missing cluster');
    AwaitFonts(Browser.Document);
    var Found: set of 0..4 := [];
    for var Item in Browser.BuildDisplayList.Items do
      if Item.PositionedRun.Face <> nil then
      begin
        var Run := Item.PositionedRun;
        var Text := Copy(Run.Text, Run.TextStart + 1, Run.TextLength);
        if (Text = 'f') and (Run.Face <> Original.PositionedRun.Face) then Include(Found, 0);
        if (Text = #$03A9) and (Run.Face = Original.PositionedRun.Face) then Include(Found, 1);
        if (Text = 'i') and (Run.Face <> Original.PositionedRun.Face) then Include(Found, 2);
        if (Text = 'l') and (Run.Face <> Original.PositionedRun.Face) then Include(Found, 4);
      end
      else if Item.Text = #$DBFF#$DFFF then
        Include(Found, 3);
    Check(Found = [0..4], 'mixed scripts itemize within one bidi span with GDI only for the missing cluster');
    Writeln('B3.2 PASS');
  finally
    Browser.Free;
    Loader.Free;
  end;
end;

procedure CheckAsyncStylesheetFonts;
const
  BaseUrl = 'http://example.test/page.html';
  Markup = '<style>body { font:30px Fixture, Arial }' +
    '@font-face { font-family:Fixture; src:url(/delayed.ttf); unicode-range:U+66; font-display:swap }' +
    '@font-face { font-family:Fixture; src:url(/cors-redirect.ttf); unicode-range:U+69; font-display:swap }' +
    '@font-face { font-family:Fixture; src:url(http://other.test/blocked.ttf); unicode-range:U+6C; font-display:swap }' +
    '@font-face { font-family:Malformed; src:url(/invalid.ttf) }' +
    '@font-face { font-family:Optional; src:url(/optional.ttf); font-display:optional }' +
    '</style><body>fil<span style="font-family:Optional,Arial">ffi</span>' +
    '<script>document.fonts.ready.then(function(set) {' +
    'document.body.setAttribute("data-ready", set === document.fonts ? set.status : "wrong-set"); });' +
    'document.fonts.load("30px Fixture", "fi").then(function(faces) {' +
    'document.body.setAttribute("data-fonts", String(faces.length)); });</script>';
begin
  FontResponseGate := TEvent.Create(nil, True, False, '');
  var Loader := TGpLoader.Create(MockFactory);
  var Browser := TGpBrowser.Create(Loader, 300, 100);
  try
    Check(Browser.LoadHTML(Markup, BaseUrl), 'font delay does not block document layout');
    var Fonts := TGpCssFontFaceSet(Browser.Document.Fonts);
    Check((Fonts.Status = 'loading') and not Fonts.Ready.IsResolved, 'stylesheet fonts keep ready pending');
    var Subsets := Fonts.Load('30px Fixture', 'fi');
    var Denied := Fonts.Load('30px Fixture', 'l');
    var Malformed := Fonts.Load('30px Malformed');
    try
      var InitialFace: IGpPositionedFontFace := nil;
      for var Item in Browser.BuildDisplayList.Items do
      begin
        if (Item.PositionedRun.Text = 'fil') then InitialFace := Item.PositionedRun.Face;
        Check(Item.PositionedRun.Text <> 'ffi', 'optional blocks ink during its short block period');
      end;
      Check(InitialFace <> nil, 'swap paints fallback while fetch is pending');
      var UntilTick := GetTickCount64 + 150;
      while GetTickCount64 < UntilTick do CheckSynchronize(10);
      var Visible := False;
      for var Item in Browser.BuildDisplayList.Items do
        Visible := Visible or (Item.PositionedRun.Text = 'ffi');
      Check(Visible, 'optional paints fallback after the block period while fetch is pending');
      FontResponseGate.SetEvent;
      AwaitFonts(Browser.Document);
      UntilTick := GetTickCount64 + 5000;
      while not (Subsets.IsResolved and Denied.IsResolved and Malformed.IsResolved) and
        (GetTickCount64 < UntilTick) do CheckSynchronize(10);
      Check((Fonts.Status = 'loaded') and Fonts.Check('30px Fixture', 'fi'), 'ready follows successful relayout');
      Check(Subsets.Result.IsOk and (Length(Subsets.Result.Value) = 2), 'load resolves matching subsets');
      Check(Denied.IsRejected and Malformed.IsRejected, 'CORS and malformed fonts reject');
      var Body := Browser.Document.Body;
      while ((Body.GetAttributeOrDefault('data-ready', '') = '') or
        (Body.GetAttributeOrDefault('data-fonts', '') = '')) and
        (GetTickCount64 < UntilTick) do CheckSynchronize(10);
      Check((Body.GetAttributeOrDefault('data-ready', '') = 'loaded') and
        (Body.GetAttributeOrDefault('data-fonts', '') = '2'), 'JavaScript ready and load promises settle: ' +
        Body.GetAttributeOrDefault('data-ready', '(missing)') + ', ' + Body.GetAttributeOrDefault('data-fonts', '(missing)'));
      var SubsetFaces: array[0..1] of IGpPositionedFontFace;
      var FallbackL, OptionalFallback: Boolean;
      FallbackL := False;
      OptionalFallback := False;
      for var Item in Browser.BuildDisplayList.Items do
      begin
        var Run := Item.PositionedRun;
        var Text := Copy(Run.Text, Run.TextStart + 1, Run.TextLength);
        if Text = 'f' then SubsetFaces[0] := Run.Face;
        if Text = 'i' then SubsetFaces[1] := Run.Face;
        if Text = 'l' then FallbackL := Run.Face = InitialFace;
        if Text = 'ffi' then OptionalFallback := Run.Face = InitialFace;
      end;
      Check((SubsetFaces[0] <> nil) and (SubsetFaces[1] <> nil) and
        (SubsetFaces[0] <> SubsetFaces[1]) and (SubsetFaces[0] <> InitialFace) and
        (SubsetFaces[1] <> InitialFace) and FallbackL, 'distinct range faces and blocked font fallback');
      Check(OptionalFallback, 'optional keeps fallback after its block period');
    finally
      Subsets.Free;
      Denied.Free;
      Malformed.Free;
    end;
    for var I := 3 to 4 do
      if ParamStr(I) <> '' then
      begin
        var Extension := 'woff';
        if I = 4 then Extension := 'woff2';
        Check(Browser.LoadHTML('<style>@font-face { font-family: Web; src:url(/webfont.' +
          Extension + ') }</style><p style="font-family:Web,Arial">A</p>', BaseUrl), Extension + ' page');
        AwaitFonts(Browser.Document);
        Check(TGpCssFontFaceSet(Browser.Document.Fonts).Check('30px Web', 'A'), Extension + ' stylesheet decoded');
      end;
    FontResponseGate.ResetEvent;
    Check(Browser.LoadHTML('<style>@font-face { font-family: Pending; src:url(/delayed.ttf) }</style>' +
      '<p style="font-family:Pending">A</p>', BaseUrl), 'start a font load before navigation');
    Check(Browser.LoadHTML('<p>new document</p>', BaseUrl), 'navigation cancels pending stylesheet fonts');
    Check(TGpCssFontFaceSet(Browser.Document.Fonts).Size = 0, 'cancelled font cannot enter the new document');
    Writeln('B3.4 PASS');
  finally
    FontResponseGate.SetEvent;
    Browser.Free;
    Loader.Free;
    FreeAndNil(FontResponseGate);
  end;
end;

procedure CheckProportionalText;
const
  FirstWords: array[0..1] of string = ('click', 'About');
begin
  var Browser := TGpBrowser.Create(nil, 400, 160, gpTextGdi);
  var Native := TGpTextEngine.Create;
  try
    Native.Sink := TGpWinGdiFontSink.Create;
    Check(Browser.LoadHTML('<!doctype html><style>body { font: 12px Tahoma }</style>' +
      '<p>click on</p><p><strong>About FreeLaunch</strong></p>'), 'load proportional text');
    var List := Browser.BuildDisplayList;
    var Request := TGpTextEngine.DefaultRequest;
    Request.Families := ['Tahoma'];
    Request.SizePx := 12;
    for var FirstWord in FirstWords do
    begin
      var NextWord := 'on';
      Request.Weight := 400;
      if FirstWord = 'About' then
      begin
        NextWord := 'FreeLaunch';
        Request.Weight := 700;
      end;
      var FirstIndex := -1;
      var NextIndex := -1;
      for var I := 0 to List.Count - 1 do
      begin
        var Item := List.Item(I);
        if Item.Kind <> gpRenderText then
          Continue;
        if Item.Text = FirstWord then
          FirstIndex := I;
        if Item.Text = NextWord then
          NextIndex := I;
      end;
      Check((FirstIndex >= 0) and (NextIndex >= 0), 'find both words: ' + FirstWord);
      var First := List.Item(FirstIndex);
      var Next := List.Item(NextIndex);
      var Measured := Native.ShapeText(Request, FirstWord);
      var Space := Native.ShapeText(Request, ' ').Width;
      Check(SameText(First.FaceFamily, 'Tahoma') and (First.FontWeightInt = Request.Weight),
        'paint uses the requested face and weight: ' + FirstWord);
      Check((Measured.Width > 0) and (Space > 0) and (Abs(First.Rect.Width - Measured.Width) < 0.01) and
        (Abs(Next.Rect.Left - First.Rect.Right - Space) < 0.01) and
        (Abs(Next.Rect.Top - First.Rect.Top) < 0.01), 'layout uses native word and space widths: ' + FirstWord);
    end;
  finally
    Native.Free;
    Browser.Free;
  end;
end;

procedure CheckLocalImages;
var
  Dir, MainPath, FramePath, ImagePath, BadPath, BaseUrl: string;
  Image: RawByteString;
  Stream: TFileStream;
  Browser: TGpBrowser;
  List: TGpDisplayList;
  Canvas: TGpCanvas;
  Pixel: TGpRgba;
  FoundLogo, FoundScaled, FoundFrame, FoundMissing: Boolean;
begin
  Dir := TPath.Combine(TPath.GetTempPath, TPath.GetRandomFileName);
  TDirectory.CreateDirectory(Dir);
  MainPath := TPath.Combine(Dir, 'index.html');
  FramePath := TPath.Combine(Dir, 'section.html');
  ImagePath := TPath.Combine(Dir, 'logo file.png');
  BadPath := TPath.Combine(Dir, 'incomplete.png');
  BaseUrl := 'file:///' + StringReplace(MainPath, '\', '/', [rfReplaceAll]);
  try
    Image := TGpCanvas.Create(10, 6, TGpRgba.Create(234, 17, 91)).ToPNG;
    Stream := TFileStream.Create(ImagePath, fmCreate);
    try
      Stream.WriteBuffer(Image[1], Length(Image));
    finally
      Stream.Free;
    end;
    Stream := TFileStream.Create(BadPath, fmCreate);
    try
      Stream.WriteBuffer(Image[1], 33); // PNG header, no pixel data
    finally
      Stream.Free;
    end;
    TFile.WriteAllText(MainPath, '<!doctype html><body style="margin:0">' +
      '<img src="logo%20file.png" style="float:left">' +
      '<img src="logo%20file.png" width="20">' +
      '<img src="missing.png" width="5" height="5">' +
      '<img src="incomplete.png" width="5" height="5">' +
      '<iframe src="section.html" width="50" height="40"></iframe>');
    TFile.WriteAllText(FramePath, '<!doctype html><body style="margin:0">' +
      '<img src="./logo%20file.png">');

    Browser := TGpBrowser.Create(nil, 240, 120);
    try
      Check(Browser.Navigate(BaseUrl), 'navigate to local image fixture');
      List := Browser.BuildDisplayList;
      Canvas := TGpRendererSoft.Render(List, 240, 120, TGpRgba.Create(255, 255, 255));
      FoundLogo := False;
      FoundScaled := False;
      FoundFrame := False;
      FoundMissing := False;
      for var Item in List.Items do
      begin
        if Item.Kind <> gpRenderImage then
          Continue;
        if Item.Src = 'missing.png' then
        begin
          FoundMissing := Length(Item.ImageBytes) = 0;
          Continue;
        end;
        if Item.Src = 'incomplete.png' then
          Continue;
        Check(Length(Item.ImageBytes) = Length(Image), 'image bytes delivered to painter');
        Pixel := Canvas.Pixel(Trunc(Item.Rect.Left + Item.Rect.Width / 2),
          Trunc(Item.Rect.Top + Item.Rect.Height / 2));
        Check((Pixel.R = 234) and (Pixel.G = 17) and (Pixel.B = 91), 'loaded image paints its pixels');
        if Item.Src = './logo%20file.png' then
          FoundFrame := (Item.Rect.Width = 10) and (Item.Rect.Height = 6)
        else if Item.Rect.Width = 20 then
          FoundScaled := Item.Rect.Height = 12
        else
          FoundLogo := (Item.Rect.Width = 10) and (Item.Rect.Height = 6);
      end;
      Check(FoundLogo and FoundScaled and FoundFrame and FoundMissing,
        'floated, scaled, frame-relative and missing images');

      Browser.AllowLocalFileAccess := False;
      Check(Browser.LoadHTML('<img src="logo%20file.png" width="10" height="6">', BaseUrl),
        'local image denial does not fail HTML load');
      FoundMissing := False;
      for var Item in Browser.BuildDisplayList.Items do
        if Item.Kind = gpRenderImage then
          FoundMissing := Length(Item.ImageBytes) = 0;
      Check(FoundMissing, 'image loader honors file access policy');
    finally
      Browser.Free;
    end;
  finally
    DeleteFile(BadPath);
    DeleteFile(ImagePath);
    DeleteFile(FramePath);
    DeleteFile(MainPath);
    RemoveDir(Dir);
  end;
end;

procedure CheckSvgResources;
const
  SvgNs = ' xmlns="http://www.w3.org/2000/svg"';
  Markup = '<!doctype html><body style="margin:0"><svg width="110" height="20">' +
    '<rect id="target" width="1" height="1" fill="black"/>' +
    '<use id="live-use" href="art.svg#tile" x="5" width="15" height="15"/>' +
    '<use href="art.svg#tile" x="25" width="15" height="15"/>' +
    '<image id="live-image" href="art.svg" x="45" width="15" height="15"/>' +
    '<image href="color.png" x="65" width="15" height="15"/>' +
    '<use href="art.svg#cycle" x="85"/><use href="missing.svg#tile" x="90"/>' +
    '<image href="missing.png" x="95" width="10" height="10"/></svg>' +
    '<img src="art.svg" style="position:absolute;left:4px;top:20px;width:20px;height:16px">' +
    '<img src="art.svg" style="position:absolute;left:30px;top:20px;width:16px">' +
    '<img src="art.svg" style="position:absolute;left:85px;top:20px;width:24px;height:16px;' +
    'object-fit:contain;object-position:right">' +
    '<img style="position:absolute;left:55px;top:20px;width:20px" ' +
    'src="data:image/svg+xml,%3Csvg%20xmlns=%22http://www.w3.org/2000/svg%22%20viewBox=%220%200%202%201%22%3E' +
    '%3Crect%20width=%222%22%20height=%221%22%20fill=%22blue%22/%3E%3C/svg%3E">';
var
  Browser: TGpBrowser;
  Canvas: TGpCanvas;
  Stream: TFileStream;
begin
  var Dir := TPath.Combine(TPath.GetTempPath, TPath.GetRandomFileName);
  TDirectory.CreateDirectory(Dir);
  var Art := TPath.Combine(Dir, 'art.svg');
  var Other := TPath.Combine(Dir, 'other.svg');
  var Png := TPath.Combine(Dir, 'color.png');
  var NewArt := TPath.Combine(Dir, 'new.svg');
  var NewPng := TPath.Combine(Dir, 'new.png');
  var Base := 'file:///' + StringReplace(TPath.Combine(Dir, 'index.html'), '\', '/', [rfReplaceAll]);
  try
    TFile.WriteAllText(Art, '<svg' + SvgNs + ' viewBox="0 0 10 10">' +
      '<style>rect {fill:lime}</style><defs><rect id="target" width="10" height="10"/>' +
      '<symbol id="tile" viewBox="0 0 10 10"><use href="#target"/></symbol>' +
      '<g id="cycle"><use href="other.svg#cycle"/></g></defs><use href="#target"/></svg>');
    TFile.WriteAllText(Other, '<svg' + SvgNs + '><g id="cycle"><use href="art.svg#cycle"/></g></svg>');
    var Image := TGpCanvas.Create(3, 1, TGpRgba.Create(255, 0, 0)).ToPNG;
    Stream := TFileStream.Create(Png, fmCreate);
    try
      Stream.WriteBuffer(Image[1], Length(Image));
    finally
      Stream.Free;
    end;
    TFile.WriteAllText(NewArt, '<svg' + SvgNs + ' viewBox="0 0 10 10">' +
      '<symbol id="tile" viewBox="0 0 10 10"><rect width="10" height="10" fill="blue"/></symbol></svg>');
    TFile.Copy(Png, NewPng);
    Browser := TGpBrowser.Create(nil, 120, 40);
    try
      Check(Browser.LoadHTML(Markup, Base), 'load external SVG resources');
      Canvas := TGpRendererSoft.Render(Browser.BuildDisplayList, 120, 40, TGpRgba.Create(255, 255, 255));
      for var X in [10, 30, 50] do
        Check((Canvas.Pixel(X, 7).R = 0) and (Canvas.Pixel(X, 7).G = 255),
          Format('external scoped SVG instance at %d', [X]));
      Check((Canvas.Pixel(70, 7).G = 0) and (Canvas.Pixel(70, 2).G = 255),
        'external raster image uses meet sizing');
      var Missing := Canvas.Pixel(95, 7);
      Check((Missing.R = 255) and (Missing.G = 255) and (Missing.B = 255),
        Format('missing and cyclic references paint nothing (%d,%d,%d)', [Missing.R, Missing.G, Missing.B]));
      Check((Canvas.Pixel(12, 27) = TGpRgba.Create(0, 255, 0)) and
        (Canvas.Pixel(37, 27) = TGpRgba.Create(0, 255, 0)) and
        (Canvas.Pixel(4, 27) = TGpRgba.Create(255, 255, 255)),
        'HTML img paints external SVG instances with scoped styles and aspect ratio');
      Check((Canvas.Pixel(60, 25) = TGpRgba.Create(0, 0, 255)) and
        (Canvas.Pixel(60, 31) = TGpRgba.Create(255, 255, 255)),
        'SVG data image uses its intrinsic aspect ratio to infer the missing height');
      Check((Canvas.Pixel(90, 25) = TGpRgba.Create(255, 255, 255)) and
        (Canvas.Pixel(107, 25) = TGpRgba.Create(0, 255, 0)),
        'HTML SVG img uses the fitted viewport and right alignment');
      var LiveUse := Browser.Document.GetElementById('live-use');
      var LiveImage := Browser.Document.GetElementById('live-image');
      LiveUse.SetAttribute('href', 'new.svg#tile');
      LiveImage.SetAttribute('href', 'new.png');
      Canvas := TGpRendererSoft.Render(Browser.BuildDisplayList, 120, 40, TGpRgba.Create(255, 255, 255));
      Check(Canvas.Pixel(10, 7) = TGpRgba.Create(0, 0, 255), 'live SVG use fetches its new source');
      Check(Canvas.Pixel(50, 7) = TGpRgba.Create(255, 0, 0), 'live SVG image fetches its new raster source');
      LiveImage.RemoveAttribute('href');
      Canvas := TGpRendererSoft.Render(Browser.BuildDisplayList, 120, 40, TGpRgba.Create(255, 255, 255));
      Check(Canvas.Pixel(50, 7) = TGpRgba.Create(255, 255, 255), 'removing SVG image href clears its pixels');
      Browser.AllowLocalFileAccess := False;
      Check(Browser.LoadHTML(Markup, Base), 'load SVG with local resources denied');
      Canvas := TGpRendererSoft.Render(Browser.BuildDisplayList, 120, 40, TGpRgba.Create(255, 255, 255));
      for var X in [10, 30, 50, 70] do
        Check((Canvas.Pixel(X, 7).R = 255) and (Canvas.Pixel(X, 7).G = 255),
          'SVG resources respect local file access policy');
      Check(Canvas.Pixel(12, 27) = TGpRgba.Create(255, 255, 255),
        'HTML SVG img respects local file access policy');
    finally
      Browser.Free;
    end;
  finally
    DeleteFile(Png);
    DeleteFile(NewPng);
    DeleteFile(NewArt);
    DeleteFile(Other);
    DeleteFile(Art);
    RemoveDir(Dir);
  end;
end;

procedure CheckLiveSvgPaint;
begin
  var Browser := TGpBrowser.Create(nil, 100, 60);
  try
    Check(Browser.LoadHTML('<!doctype html><body style="margin:0"><svg width="100" height="60">' +
      '<defs><linearGradient id="paint"><stop id="stop" stop-color="red"/></linearGradient>' +
      '<clipPath id="clip"><rect id="edge" x="10" width="30" height="30"/></clipPath>' +
      '<filter id="effect" x="0" y="0" width="100" height="60" filterUnits="userSpaceOnUse">' +
      '<feOffset id="offset"/></filter></defs>' +
      '<rect id="shape" width="30" height="30" fill="url(#paint)" clip-path="url(#clip)" filter="url(#effect)"/>' +
      '</svg>'), 'load live SVG paint scene');
    var Clear := TGpRgba.Create(255, 255, 255);
    var Before := Browser.BuildDisplayList;
    var Canvas := TGpRendererSoft.Render(Before, 100, 60, Clear);
    Check((Canvas.Pixel(15, 10) = TGpRgba.Create(255, 0, 0)) and (Canvas.Pixel(5, 10) = Clear),
      'initial SVG resource layers');
    var Doc := Browser.Document;
    Doc.GetElementById('stop').Style.SetProperty('stop-color', 'lime', '');
    Doc.GetElementById('edge').SetAttribute('x', '20');
    Doc.GetElementById('offset').SetAttribute('dx', '10');
    Canvas := TGpRendererSoft.Render(Browser.BuildDisplayList, 100, 60, Clear);
    Check((Canvas.Pixel(25, 10) = TGpRgba.Create(0, 255, 0)) and (Canvas.Pixel(15, 10) = Clear),
      'live mutations rebuild paint servers and post-filter clip geometry');
    Check(Browser.Viewport.ElementFromPoint(25, 10) = Doc.GetElementById('shape'),
      'live SVG clip updates hit testing');
    Check(Browser.Viewport.ElementFromPoint(15, 10) <> Doc.GetElementById('shape'),
      'changed SVG clip excludes the previous hit');
    Canvas := TGpRendererSoft.Render(Before, 100, 60, Clear);
    Check(Canvas.Pixel(15, 10) = TGpRgba.Create(255, 0, 0), 'old display list retains its SVG resources');
  finally
    Browser.Free;
  end;
end;

procedure CheckLiveMathPaint;

  function FractionRule(const AList: TGpDisplayList): TGpRenderItem;
  begin
    for var Index := 0 to AList.Count - 1 do
    begin
      var Item := AList.Item(Index);
      if (Item.Kind = gpRenderBackground) and (Item.Tag = 'mfrac') then
        Exit(Item);
    end;
    Result := Default(TGpRenderItem);
  end;

begin
  var Browser := TGpBrowser.Create(nil, 240, 120);
  try
    Check(Browser.LoadHTML('<!doctype html><body style="margin:0"><math display="block">' +
      '<mfrac id="fraction" linethickness="3px" mathcolor="red">' +
      '<mi id="numerator">x</mi><mn>2</mn></mfrac></math>'), 'load live MathML');
    var Before := Browser.BuildDisplayList;
    var OldRule := FractionRule(Before);
    var Red := TGpRgba.Create(255, 0, 0);
    var Clear := TGpRgba.Create(255, 255, 255);
    var OldX := Round(OldRule.Rect.Left + OldRule.Rect.Width / 2);
    var OldY := Round(OldRule.Rect.Top + OldRule.Rect.Height / 2);
    var Canvas := TGpRendererSoft.Render(Before, 240, 120, Clear);
    Check((OldRule.Rect.Height = 3) and (Canvas.Pixel(OldX, OldY) = Red), 'MathML paints the initial rule');
    var Fraction := Browser.Document.GetElementById('fraction');
    Fraction.SetAttribute('mathcolor', 'blue');
    Browser.Document.GetElementById('numerator').TextContent := 'identifier';
    var After := Browser.BuildDisplayList;
    var NewRule := FractionRule(After);
    var X := Round(NewRule.Rect.Left + NewRule.Rect.Width / 2);
    var Y := Round(NewRule.Rect.Top + NewRule.Rect.Height / 2);
    Canvas := TGpRendererSoft.Render(After, 240, 120, Clear);
    Check((NewRule.Rect.Width > OldRule.Rect.Width) and (Canvas.Pixel(X, Y) = TGpRgba.Create(0, 0, 255)),
      'MathML text and presentation attributes invalidate geometry and paint');
    Fraction.Style.SetProperty('visibility', 'hidden', '');
    var Hidden := Browser.BuildDisplayList;
    Check(FractionRule(Hidden).Rect.IsEmpty, 'MathML hidden fraction does not paint a rule');
    for var Index := 0 to Hidden.Count - 1 do
      Check(Hidden.Item(Index).Kind <> gpRenderText, 'MathML hidden fraction does not paint its inherited text');
    Fraction.Style.RemoveProperty('visibility');
    Fraction.SetAttribute('linethickness', '0');
    Check(FractionRule(Browser.BuildDisplayList).Rect.IsEmpty, 'MathML thickness zero removes the rule');
    Canvas := TGpRendererSoft.Render(Before, 240, 120, Clear);
    Check(Canvas.Pixel(OldX, OldY) = Red, 'MathML relayout preserves the previous display list');
  finally
    Browser.Free;
  end;
end;

procedure CheckViewportScrolling;
const
  TallMarkup = '<style>body { margin: 0; }</style>' +
    '<div style="width:250px;height:100px;background-color:#bb0000"></div>' +
    '<div style="width:250px;height:350px;background-color:#0000bb">' +
    '<a id="link" href="about:blank">Scrolled link</a></div>' +
    '<div style="position:fixed;left:0;top:0;width:15px;height:15px;background-color:#00bb00"></div>';
var
  Browser: TGpBrowser;
  Bar, ScrolledBar: TGpScrollbarGeometry;
  Child: TGpBrowsingContext;
  View: TGpViewport;
  Bounds, LinkRect: TGpRectF;
  Canvas: TGpCanvas;
  Pixel: TGpRgba;
  X, Y: Double;
  Repaints, Bars: Integer;
begin
  Browser := TGpBrowser.Create(nil, 200, 100);
  try
    Repaints := 0;
    Browser.OnRepaint := procedure begin Inc(Repaints); end;
    Check(Browser.LoadHTML('<!doctype html>' + TallMarkup), 'load scrollable page');
    Repaints := 0;
    Check(Browser.Viewport.Scrollbar(gpScrollVertical, Bar), 'vertical viewport scrollbar');
    Check(Browser.DispatchWheel(70, 30, -120) and (Browser.Viewport.Scroll.Top = 100) and
      (Repaints = 1), 'wheel updates main viewport and requests repaint');
    Check((Browser.Window.ScrollY = 100) and (Browser.Window.ScrollMaxY > 0) and
      (Browser.Window.DevicePixelRatio = 1),
      'window geometry mirrors the live viewport');
    Check(Browser.Viewport.Scrollbar(gpScrollVertical, ScrolledBar) and
      (ScrolledBar.Track.Top = Bar.Track.Top) and (ScrolledBar.Thumb.Top > Bar.Thumb.Top),
      'track stays in place and thumb follows scroll');
    Canvas := TGpRendererSoft.Render(Browser.BuildDisplayList, 200, 100, TGpRgba.Create(255, 255, 255));
    Pixel := Canvas.Pixel(70, 30);
    Check((Pixel.R = 0) and (Pixel.G = 0) and (Pixel.B = $BB), 'viewport paint follows scroll');
    Pixel := Canvas.Pixel(5, 5);
    Check((Pixel.R = 0) and (Pixel.G = $BB) and (Pixel.B = 0), 'fixed content stays in place');
    var Link := Browser.Document.GetElementById('link');
    LinkRect := Browser.Viewport.BoundingRectFor(Link);
    Check(Browser.Viewport.ElementFromPoint(LinkRect.Left + LinkRect.Width / 2,
      LinkRect.Top + LinkRect.Height / 2) = Link, 'hit testing follows painted page offset');

    Browser.Resize(200, 101);
    Canvas := TGpRendererSoft.Render(Browser.BuildDisplayList, 200, 101, TGpRgba.Create(255, 255, 255));
    Pixel := Canvas.Pixel(70, 30);
    Check(Pixel.B = $BB, 'scroll remains applied once after relayout');
    Check(Browser.Viewport.Scrollbar(gpScrollVertical, Bar), 'vertical bar after resize');
    X := Bar.Thumb.Left + Bar.Thumb.Width / 2;
    Y := Bar.Thumb.Top + Bar.Thumb.Height / 2;
    Browser.DispatchPointer('mousedown', X, Y);
    Browser.DispatchPointer('mousemove', X, Bar.Track.Bottom + 10, -1);
    Browser.DispatchPointer('mouseup', X, Bar.Track.Bottom + 10);
    Check(Browser.Viewport.Scroll.Top = Bar.MaxOffset, 'thumb drag reaches bottom and survives leaving track');
    Check(Browser.DispatchWheel(70, 30, -120, True) and (Browser.Viewport.Scroll.Left > 0),
      'horizontal wheel scrolls wide document');

    Check(Browser.LoadHTML('<!doctype html><style>html,body{margin:0}iframe{display:block;border:0}</style>' +
      '<div style="height:20px"></div><iframe name="viewer" width="160" height="60" srcdoc="' +
      TallMarkup.Replace('"', '&quot;') + '"></iframe><div style="height:400px"></div>'),
      'load overflow in both frame and parent');
    Child := Browser.BrowsingContext.FindByName('viewer');
    Check(Child <> nil, 'scrollable frame attached');
    Bounds := Browser.Viewport.BoundingRectFor(Child.FrameElement);
    View := Child.FrameViewport(Bounds.Width, Bounds.Height);
    Check(Browser.DispatchWheel(70, 45, -120) and (View.Scroll.Top = 100) and
      (Browser.Viewport.Scroll.Top = 0), 'wheel scrolls the frame under pointer before its parent');
    Canvas := TGpRendererSoft.Render(Browser.BuildDisplayList, 200, 101, TGpRgba.Create(255, 255, 255));
    Pixel := Canvas.Pixel(70, 50);
    Check(Pixel.B = $BB, 'frame paint follows wheel');
    Bars := 0;
    for var Item in Browser.BuildDisplayList.Items do
      if (Item.Kind = gpRenderScrollbar) and (Item.Tag = 'v') then
        Inc(Bars);
    Check(Bars = 2, 'both document and frame draw their vertical scrollbar');
    Check(View.Scrollbar(gpScrollVertical, Bar), 'frame scrollbar geometry');
    X := Bounds.Left + Bar.Track.Left + Bar.Track.Width / 2;
    Y := Bounds.Top + Bar.Track.Bottom - 1;
    Browser.DispatchPointer('mousedown', X, Y);
    Browser.DispatchPointer('mouseup', X, Y);
    Check(View.Scroll.Top = 100 + View.HeightCss, 'clicking frame track pages its document');
    View.ScrollTo(0, Bar.MaxOffset);
    Check(Browser.DispatchWheel(70, 45, -120) and (Browser.Viewport.Scroll.Top = 100),
      'wheel chains to parent when the frame reaches its edge');

    Check(Browser.LoadHTML('<!doctype html><style>html { overflow:hidden }</style>' + TallMarkup),
      'load page with hidden viewport overflow');
    Check(not Browser.DispatchWheel(70, 30, -120) and
      not Browser.Viewport.Scrollbar(gpScrollVertical, Bar), 'hidden overflow has no wheel scroll or bar');

    Check(Browser.LoadHTML('<!doctype html><style>body { height:100px; overflow:auto }</style>' + TallMarkup),
      'load page with viewport overflow on body');
    Check(Browser.DispatchWheel(70, 30, -120), 'body overflow supplies viewport scrolling');
    Canvas := TGpRendererSoft.Render(Browser.BuildDisplayList, 200, 101, TGpRgba.Create(255, 255, 255));
    Pixel := Canvas.Pixel(70, 30);
    Check(Pixel.B = $BB, 'body overflow does not clip page content a second time');
  finally
    Browser.Free;
  end;
end;

procedure CheckWheelRouting;
var
  Browser: TGpBrowser;
  Inner, Outer, Leaf, Root: TGpElement;
  InnerCount, OuterCount, RootCount, LeafCount, OuterCaptureCount, OuterScrollCount: Integer;
  Canvas: TGpCanvas;
begin
  Browser := TGpBrowser.Create(nil, 230, 140);
  try
    Check(Browser.LoadHTML('<!doctype html><style>body { margin:0 }' +
      '#outer { overflow:auto; width:140px; height:100px }' +
      '#inner { position:relative; overflow:auto; width:100px; height:60px }</style>' +
      '<div id="outer"><div id="inner"><div id="leaf" style="height:60px;background-color:#bb0000"></div>' +
      '<div style="position:absolute;left:0;top:60px;width:100px;height:50px;background-color:#0000bb">' +
      '</div></div><div style="height:200px"></div></div>' +
      '<div style="height:400px"></div>'), 'load nested scroll containers');
    Inner := Browser.Document.GetElementById('inner');
    Outer := Browser.Document.GetElementById('outer');
    Leaf := Browser.Document.GetElementById('leaf');
    Root := Browser.Document.ScrollingElement;
    InnerCount := 0;
    OuterCount := 0;
    RootCount := 0;
    LeafCount := 0;
    OuterCaptureCount := 0;
    OuterScrollCount := 0;
    Check((Inner.ScrollTopMax = 50) and (Outer.ScrollTopMax = 160), 'nested scroll ranges exclude clipped contents');
    Leaf.AddEventListener('wheel', procedure(const E: TGpEvent) begin Inc(LeafCount); end);
    Outer.AddEventListener('wheel', procedure(const E: TGpEvent) begin Inc(OuterCaptureCount); end, True);
    Outer.AddEventListener('wheel', procedure(const E: TGpEvent) begin Inc(OuterCount); end);
    Outer.AddEventListener('scroll', procedure(const E: TGpEvent) begin Inc(OuterScrollCount); end);
    Root.AddEventListener('wheel', procedure(const E: TGpEvent) begin Inc(RootCount); end);
    Inner.AddEventListener('wheel',
      procedure(const E: TGpEvent)
      begin
        Check((E is TGpWheelEvent) and (E.Target = Inner) and (E.CurrentTarget = Inner) and
          E.IsTrusted and not E.Bubbles, 'wheel is delivered only to the selected scroller');
        Check((Abs(TGpWheelEvent(E).DeltaY) = 100) and (TGpWheelEvent(E).DeltaMode = 0) and
          (TGpWheelEvent(E).ClientX = 30) and (TGpWheelEvent(E).ClientY = 30), 'wheel payload');
        Inc(InnerCount);
        Inner.SetAttribute('data-wheel-count', IntToStr(InnerCount));
      end);

    Browser.EvalJS('var wheelSeen; document.getElementById("inner").addEventListener("wheel", function(e) {' +
      'wheelSeen = e.target.id + ":" + e.deltaY; e.preventDefault(); }, {once:true});');
    Check(Browser.DispatchWheel(30, 30, -120) and
      (Browser.EvalJS('wheelSeen') = 'inner:100') and (Inner.ScrollTop = 0) and
      (Outer.ScrollTop = 0), 'canceling selected wheel prevents fallback and scrolling');

    Check(Browser.DispatchWheel(30, 30, -120) and (Inner.ScrollTop = 50) and (Outer.ScrollTop = 0) and
      (InnerCount = 2) and (OuterCount = 0) and (LeafCount = 0) and (OuterCaptureCount = 0) and
      (OuterScrollCount = 0), 'overshoot is clamped without notifying or scrolling its parent');
    Canvas := TGpRendererSoft.Render(Browser.BuildDisplayList, 230, 140, TGpRgba.Create(255, 255, 255));
    Check(Canvas.Pixel(30, 30).B = $BB, 'wheel moves painted content inside overflow container');

    Check(Browser.DispatchWheel(30, 30, 120) and (Inner.ScrollTop = 0) and (InnerCount = 3) and
      (OuterCount = 0), 'at the bottom, reversing direction still scrolls the inner element');
    Check(not Browser.DispatchWheel(30, 30, 120) and (InnerCount = 3) and (OuterCount = 0) and
      (RootCount = 0), 'no wheel recipient when all scrollers are at the leading edge');

    Browser.DispatchWheel(30, 30, -120);
    Check(Browser.DispatchWheel(30, 30, -120) and (Inner.ScrollTop = 50) and
      (Outer.ScrollTop = 100) and (InnerCount = 4) and (OuterCount = 1) and
      (RootCount = 0), 'following downward event goes only to the parent');
    Browser.DispatchWheel(30, 30, -120);
    Check((Outer.ScrollTop = 160) and (RootCount = 0), 'parent consumes the event that reaches its end');
    Check(Browser.DispatchWheel(30, 30, -120) and (Browser.Viewport.Scroll.Top = 100) and
      (OuterCount = 2) and (RootCount = 1), 'viewport receives the next event after parent reaches its end');
  finally
    Browser.Free;
  end;
end;

procedure CheckWindowHandlerWiring(ALoader: TGpLoader);
var
  Browser: TGpBrowser;
  Win, WinB, WinC: TGpWindow;
  HashCount, PopCount, BeforeUnloadCount, PageHideCount, PageShowCount,
    UnloadCount, LoadSlotCount: Integer;
  CancelUnload: Boolean;
  LastPersisted: Boolean;
  ErrorMsg: string;
  LenBefore: Integer;
begin
  Browser := TGpBrowser.Create(ALoader, 200, 120);
  try
    HashCount := 0;
    PopCount := 0;
    BeforeUnloadCount := 0;
    PageHideCount := 0;
    PageShowCount := 0;
    UnloadCount := 0;
    LoadSlotCount := 0;
    CancelUnload := False;
    LastPersisted := False;
    ErrorMsg := '';
    // The parsed phase fires after commit and before the window's load
    // event: install the load handler on the fresh window right there.
    Browser.OnProgress := procedure(APhase: TGpLoadPhase; ADone, ATotal: Int64)
      begin
        if (APhase = gpLoadPhaseParsed) and (Browser.Window <> nil) then
          Browser.Window.OnLoad := procedure(const E: TGpEvent)
            begin
              Inc(LoadSlotCount);
            end;
      end;
    Check(Browser.LoadHTML('<title>A</title><p>a</p>', 'https://example.test/a'),
      'window wiring: load page A');
    Check(LoadSlotCount = 1, 'window OnLoad slot fires during load');
    Win := Browser.Window;
    Win.OnHashChange := procedure(const E: TGpEvent)
      begin
        Inc(HashCount);
      end;
    Win.OnPopState := procedure(const E: TGpEvent)
      begin
        Inc(PopCount);
      end;
    Win.OnBeforeUnload := procedure(const E: TGpEvent)
      begin
        Inc(BeforeUnloadCount);
        if CancelUnload then
          E.PreventDefault;
      end;
    Win.OnPageHide := procedure(const E: TGpEvent)
      begin
        Inc(PageHideCount);
      end;
    Win.OnPageShow := procedure(const E: TGpEvent)
      begin
        Inc(PageShowCount);
        LastPersisted := TGpPageTransitionEvent(E).Persisted;
      end;
    Win.OnUnload := procedure(const E: TGpEvent)
      begin
        Inc(UnloadCount);
      end;

    Check(Browser.Navigate('https://example.test/b'), 'window wiring: navigate to B');
    Check((BeforeUnloadCount = 1) and (PageHideCount = 1) and (UnloadCount = 1),
      'window handler slots receive the unload pipeline');

    Check(Browser.Back, 'window wiring: back');
    Check((PopCount = 1) and (PageShowCount = 1) and LastPersisted and
      (Browser.Window = Win), 'window handler slots receive traversal events');

    Check(Browser.Navigate('https://example.test/a#frag'), 'window wiring: fragment navigate');
    Check((HashCount = 1) and (Browser.Window = Win),
      'window OnHashChange fires on fragment navigation');
    Check((Win.Location.Href = 'https://example.test/a#frag') and
      (Win.Location.Protocol = 'https:') and (Win.Location.Host = 'example.test') and
      (Win.Location.HostName = 'example.test') and (Win.Location.Port = '') and
      (Win.Location.PathName = '/a') and (Win.Location.Search = '') and
      (Win.Location.Hash = '#frag') and (Win.Location.Origin = 'https://example.test'),
      'window location components read the live document URL');

    CancelUnload := True;
    Browser.OnError := procedure(const AMessage: string)
      begin
        ErrorMsg := AMessage;
      end;
    Check(not Browser.Navigate('https://example.test/blocked'),
      'window wiring: canceled beforeunload blocks navigation');
    Check((BeforeUnloadCount = 2) and (ErrorMsg <> '') and
      (Browser.Location = 'https://example.test/a#frag') and (Browser.Window = Win),
      'canceled beforeunload keeps document and reports the error');
    CancelUnload := False;

    Check(Browser.Navigate('https://example.test/b'), 'window wiring: navigate to B again');
    WinB := Browser.Window;
    WinB.Location.Assign('https://example.test/c');
    Check((Browser.Location = 'https://example.test/c') and (Browser.Window <> WinB),
      'location.assign navigates through the document hook');
    WinC := Browser.Window;
    LenBefore := Browser.BrowsingContext.HistoryLength;
    WinC.Location.Replace('https://example.test/d');
    Check((Browser.Location = 'https://example.test/d') and
      (Browser.BrowsingContext.HistoryLength = LenBefore),
      'location.replace swaps the current history entry');
    LoadSlotCount := 0;
    Browser.Window.Location.Reload;
    Check((LoadSlotCount = 1) and (Browser.Location = 'https://example.test/d'),
      'location.reload reloads and the load slot fires again');
  finally
    Browser.Free;
  end;
end;

procedure CheckWindowHistory(ALoader: TGpLoader);
var
  Browser: TGpBrowser;
  Win: TGpWindow;
  StateA: TObject;
  LenBefore: Cardinal;
begin
  Browser := TGpBrowser.Create(ALoader, 200, 120);
  try
    Check(Browser.LoadHTML('<title>H</title><p>h</p>', 'https://example.test/h'),
      'history: load page');
    Win := Browser.Window;
    Check((Int64(Win.History.Length) = Browser.BrowsingContext.HistoryLength) and
      (Win.History.State = nil), 'history length/state mirror the context');
    StateA := TObject.Create;
    try
      Win.History.PushState(StateA, '', 'https://example.test/pushed');
      Check((Browser.Location = 'https://example.test/pushed') and
        (Int64(Win.History.Length) = Browser.BrowsingContext.HistoryLength) and
        (Win.History.State = StateA), 'window.history pushState pushes entry and state');
      Win.History.Go(-1);
      Check((Browser.Location = 'https://example.test/h') and
        (Win.History.State = nil) and (Browser.Window = Win),
        'window.history go(-1) traverses back on the same document');
      Win.History.Forward;
      Check((Browser.Location = 'https://example.test/pushed') and
        (Win.History.State = StateA), 'window.history forward restores entry state');
      Win.History.Back;
      Check(Browser.Location = 'https://example.test/h', 'window.history back traverses');
      LenBefore := Win.History.Length;
      Win.History.PushState(nil, '', 'https://other.test/cross');
      Check((Win.History.Length = LenBefore) and
        (Browser.Location = 'https://example.test/h'),
        'cross-origin pushState rejected without effect');
      Win.History.PushState(nil, 'ignored', '');
      Check((Browser.Location = 'https://example.test/h') and (Browser.Window = Win),
        'pushState with empty URL keeps the current URL');
      Win.History.Go(0);
      Check((Browser.Window <> Win) and (Browser.Location = 'https://example.test/h'),
        'window.history go(0) reloads the current entry');
      Check(Int64(Browser.Window.History.Length) = Browser.BrowsingContext.HistoryLength,
        'reloaded window history is wired');
    finally
      StateA.Free;
    end;
  finally
    Browser.Free;
  end;
end;

var
  LoadCount, ReadyCount, ProgressCount: Integer;
  LastLocation, LastTitle, LastError, LastConsole: string;
  SawCompletePhase: Boolean;
  LoadedWindow: TGpWindow;
  WindowAtParse: TGpWindow;
  ResizeCount: Integer;

var
  Loader: TGpLoader;
  Browser: TGpBrowser;
  ShotPath: string;
  Bytes: TBytes;
  ColorBefore, ColorAfter: string;

begin
  ReportMemoryLeaksOnShutdown := True;
  TGpImageDecoder.Sink := nil; // keep the core decoder for the existing browser image checks
  if ParamStr(1) = '--b32' then
  begin
    CheckStylesheetFonts;
    Exit;
  end;
  if ParamStr(1) = '--b34' then
  begin
    CheckAsyncStylesheetFonts;
    Exit;
  end;
  if ParamStr(1) = '--b31' then
  begin
    CheckTextShaping(ParamStr(2));
    Exit;
  end;
  CheckContextualWrap;
  CheckClusterFallback;
  CheckProportionalText;
  LoadCount := 0;
  ReadyCount := 0;
  ProgressCount := 0;
  LastLocation := '';
  LastTitle := '';
  LastError := '';
  LastConsole := '';
  SawCompletePhase := False;

  Loader := TGpLoader.Create(MockFactory);
  try
    CheckLayoutDuringScript(Loader);
    Browser := TGpBrowser.Create(Loader, 200, 120);
    try
      Browser.OnLoad := procedure
        begin
          Inc(LoadCount);
          LoadedWindow := Browser.Window;
        end;
      Browser.OnDOMReady := procedure begin Inc(ReadyCount); end;
      Browser.OnProgress := procedure(AReadPhase: TGpLoadPhase; ADone, ATotal: Int64)
        begin
          Inc(ProgressCount);
          if AReadPhase = gpLoadPhaseParsed then
            WindowAtParse := Browser.Window;
          if AReadPhase = gpLoadPhaseComplete then
            SawCompletePhase := True;
        end;
      Browser.OnLocationChange := procedure(const AValue: string)
        begin
          LastLocation := AValue;
        end;
      Browser.OnTitleChange := procedure(const AValue: string)
        begin
          LastTitle := AValue;
        end;
      Browser.OnError := procedure(const AMessage: string)
        begin
          LastError := AMessage;
        end;
      Browser.OnConsole := procedure(const ALevel, AMessage: string)
        begin
          LastConsole := ALevel + ':' + AMessage;
        end;

      Check(Browser.Navigate('http://example.test/page'), 'navigate ok');
      var FirstWindow := Browser.Window;
      Check((FirstWindow = WindowAtParse) and (FirstWindow = LoadedWindow) and
        (FirstWindow.Document = Browser.Document) and
        (FirstWindow = Browser.Document.WindowTarget) and
        (FirstWindow = Browser.Document.DefaultView) and
        (Browser.Viewport.Document = Browser.Document), 'load uses document window and viewport');
      Check(FirstWindow.Window = FirstWindow.Self, 'window and self share proxy');
      Check(FirstWindow.Location.Href = Browser.Location, 'window location reflects navigation');
      Check(Browser.Location = 'http://example.test/page', 'location after navigate');
      Check(LastLocation = 'http://example.test/page', 'OnLocationChange fired');
      Check(Browser.Title = 'Scripted', 'script changed title during load');
      Check(LastTitle = 'Scripted', 'OnTitleChange fired');
      Check(ReadyCount >= 1, 'OnDOMReady fired');
      Check(LoadCount >= 1, 'OnLoad fired');
      Check(ProgressCount >= 2, 'OnProgress fired');
      Check(SawCompletePhase, 'progress saw complete phase');
      Check(LastConsole = 'log:hello 42', 'console.log reaches OnConsole, got [' + LastConsole + ']');

      Check(Browser.EvalJS('1+2') = '3', 'EvalJS arithmetic');
      Check(Browser.EvalJS('document.title') = 'Scripted', 'EvalJS reads DOM');
      LastError := '';
      Check(Browser.EvalJS('this is not js (') = '', 'EvalJS error returns empty');
      Check(LastError <> '', 'EvalJS error fires OnError');
      Check(Pos('Scripted', Browser.GetHTML) > 0, 'GetHTML contains scripted title');

      var PEl := Browser.Document.GetElementById('p');
      var CS1 := Browser.Document.GetComputedStyle(PEl);
      try
        ColorBefore := CS1.GetPropertyValue('color');
      finally
        CS1.Free;
      end;
      Browser.InsertCSS('p { color: rgb(255, 0, 0); }');
      var CS2 := Browser.Document.GetComputedStyle(PEl);
      try
        ColorAfter := CS2.GetPropertyValue('color');
      finally
        CS2.Free;
      end;
      Check(ColorAfter <> ColorBefore, 'InsertCSS changes computed style');
      Check(Pos('255', ColorAfter) > 0, 'inserted color applied: ' + ColorAfter);

      ShotPath := IncludeTrailingPathDelimiter(TPath.GetTempPath) + 'gp53shot.png';
      Check(Browser.SaveScreenshot(ShotPath), 'SaveScreenshot ok');
      Bytes := TFile.ReadAllBytes(ShotPath);
      DeleteFile(ShotPath);
      Check(Length(Bytes) > 100, 'screenshot has content');
      Check((Bytes[0] = $89) and (Bytes[1] = $50) and (Bytes[2] = $4E) and (Bytes[3] = $47),
        'screenshot is PNG');

      // History traversal + title/location change events.
      Check(Browser.Navigate('http://example.test/page2'), 'navigate page2');
      Check(Browser.Window <> FirstWindow, 'full navigation changes window');
      Check(Browser.Title = 'P2', 'page2 title');
      Check(Browser.CanGoBack, 'can go back');
      Check(Browser.Back, 'back');
      Check(Browser.Window = FirstWindow, 'back restores document window');
      Check(Browser.Location = 'http://example.test/page', 'back location');
      Check(Browser.Forward, 'forward');
      var SecondWindow := Browser.Window;
      Check(Browser.Location = 'http://example.test/page2', 'forward location');

      // Failed navigation fires OnError and keeps location.
      LastError := '';
      Check(not Browser.Navigate('http://example.test/fail'), 'failed navigate false');
      Check(LastError <> '', 'failed navigate OnError');
      Check(Browser.Location = 'http://example.test/page2', 'failed navigate keeps location');
      Check(Browser.Window = SecondWindow, 'failed navigation keeps window');

      Check(Browser.Navigate('#part'), 'fragment navigation');
      Check((Browser.Window = SecondWindow) and
        (Browser.Window.Location.Href = 'http://example.test/page2#part'), 'fragment keeps window');
      Check(Browser.Back, 'back to fragment document owner');
      Browser.EvalJS('addEventListener("resize", function () {});');
      Check(Browser.Reload, 'reload with active realm');
      Check(Browser.Window <> SecondWindow, 'reload replaces window');
      Check(Browser.Forward and (Browser.Window = SecondWindow),
        'reload preserves window still referenced by a forward entry');
      Check(Browser.Reload, 'reload current owner');

      // LoadHTML with explicit base.
      Check(Browser.LoadHTML('<title>Loaded</title><p>x</p>', 'https://example.test/loaded'),
        'LoadHTML ok');
      Check(Browser.Location = 'https://example.test/loaded', 'LoadHTML base location');
      Check(Browser.Title = 'Loaded', 'LoadHTML title');

      // Keyboard dispatch into the loaded input.
      Browser.LoadHTML('<input id="t" type="text">', 'https://example.test/keys');
      var TIn := TGpHTMLInputElement(Browser.Document.GetElementById('t'));
      TIn.Focus;
      var KI: TGpKeyInput;
      KI.Key := 'x';
      KI.Code := 'KeyX';
      Check(Browser.DispatchKey(KI, True), 'key dispatch');
      Check(TIn.Value = 'x', 'key insertion through browser');

      // Resize + JavaScript toggle.
      Browser.Window.OnResize := procedure(const AEvent: TGpEvent)
        begin
          Inc(ResizeCount);
        end;
      Browser.Resize(300, 200);
      Check((ResizeCount = 1) and (Browser.Window.InnerWidth = 300) and
        (Browser.Window.InnerHeight = 200), 'resize updates window and dispatches once');
      Check(Browser.Document.DocumentElement.ClientWidth = 300, 'resize syncs viewport');
      Browser.EnableJavaScript := False;
      LastError := '';
      Check(Browser.EvalJS('1+1') = '', 'EvalJS blocked when JS disabled');
      Check(LastError <> '', 'disabled JS fires OnError');
      Browser.EnableJavaScript := True;
      Check(Browser.EvalJS('1+1') = '2', 'EvalJS re-enabled');
    finally
      Browser.Free;
    end;

    CheckNamedFrame(Loader);
  CheckLocalImages;
  CheckSvgResources;
  CheckLiveSvgPaint;
  CheckLiveMathPaint;
    CheckViewportScrolling;
    CheckWheelRouting;
    CheckWindowHandlerWiring(Loader);
    CheckWindowHistory(Loader);

    // Own-loader browser: file: URLs load by default (53 fix); the
    // AllowLocalFileAccess toggle re-denies them.
    var TempHtml := IncludeTrailingPathDelimiter(TPath.GetTempPath) + 'gp53file.html';
    TFile.WriteAllText(TempHtml, '<title>FileWin</title><p>f</p>');
    try
      var B2 := TGpBrowser.Create(nil, 200, 120);
      try
        B2.OnError := procedure(const AMessage: string)
          begin
            LastError := AMessage;
          end;
        var FileUrl := 'file:///' + StringReplace(TempHtml, '\', '/', [rfReplaceAll]);
        Check(B2.AllowLocalFileAccess, 'own-loader file access default on');
        Check(B2.Navigate(FileUrl), 'own-loader file navigate');
        Check(B2.Title = 'FileWin', 'own-loader file title');
        B2.AllowLocalFileAccess := False;
        LastError := '';
        Check(not B2.Navigate(FileUrl), 'file denied when toggled off');
        Check(LastError <> '', 'file deny fires OnError');
        B2.AllowLocalFileAccess := True;
        Check(B2.Navigate(FileUrl), 'file navigate after re-enable');
      finally
        B2.Free;
      end;
    finally
      DeleteFile(TempHtml);
    end;
  finally
    Loader.Free;
  end;
  Writeln('GpBrowser53Tests PASS');
end.
