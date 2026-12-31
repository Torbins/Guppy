{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

// Step 53: TGuppyBrowser (VCL) headless smoke - construction,
// LoadHTML/Navigate/EvalJS/GetHTML/InsertCSS/SaveScreenshot delegation
// to the TGpBrowser core, and control resize syncing the viewport.

program GpBrowserVcl53Tests;

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

uses
  System.SysUtils, System.IOUtils,
  Vcl.Forms, Vcl.Controls,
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
  Gp.PngImage in '..\..\src\Gp.RendererSoft\Gp.PngImage.pas',
  Gp.RendererVcl in '..\..\src\Gp.RendererSoft\Gp.RendererVcl.pas',
  Gp.Browser in '..\..\src\Gp.Web\Gp.Browser.pas',
  Gp.Browser.Vcl in '..\..\src\Gp.Ui\Gp.Browser.Vcl.pas';

procedure Check(Condition: Boolean; const Name: string);
begin
  if not Condition then
  begin
    Writeln('FAIL ', Name);
    Halt(1);
  end;
end;

type
  TWindowEvents = class
    Requests: Integer;
    Features: string;
    LocationChanges: Integer;
    BusyDuringLoad: Boolean;
    procedure NewWindow(Sender: TObject; const AUrl, ATarget, AFeatures: string;
      var AHandled: Boolean);
    procedure LocationChanged(Sender: TObject);
    procedure LoadDone(Sender: TObject);
  end;

procedure TWindowEvents.NewWindow(Sender: TObject;
  const AUrl, ATarget, AFeatures: string; var AHandled: Boolean);
begin
  Check(Sender is TGuppyBrowser, 'vcl new-window sender');
  Check((AUrl = 'https://example.test/details') and (ATarget = '_blank'),
    'vcl new-window request URL and target');
  Inc(Requests);
  Features := AFeatures;
  AHandled := True;
end;

procedure TWindowEvents.LocationChanged(Sender: TObject);
begin
  Check(Sender is TGuppyBrowser, 'vcl location-change sender');
  Inc(LocationChanges);
end;

procedure TWindowEvents.LoadDone(Sender: TObject);
begin
  if Sender is TGuppyBrowser then
    BusyDuringLoad := TGuppyBrowser(Sender).Busy;
end;

var
  C: TGuppyBrowser;
  Events: TWindowEvents;
  ShotPath: string;
  Bytes: TBytes;

begin
  ReportMemoryLeaksOnShutdown := True;
  C := TGuppyBrowser.Create(nil);
  Events := TWindowEvents.Create;
  try
    C.Width := 250;
    C.Height := 180;
    Check(C.LoadHTML('<title>V</title><p>hi</p>' +
      '<script>document.title = ''Ran'';</script>'), 'vcl LoadHTML');
    // Parentless controls do not get Resize dispatched; the size syncs
    // at API entry points (and in Resize/Paint when parented).
    Check(C.Viewport.WidthCss = 250, 'control resize syncs viewport width');
    Check(C.Title = 'Ran', 'vcl script ran during load');
    Check(C.Location = 'about:blank', 'vcl LoadHTML base location');
    Check(C.EvalJS('1+2') = '3', 'vcl EvalJS');
    Check(Pos('Ran', C.GetHTML) > 0, 'vcl GetHTML');
    C.InsertCSS('p { color: rgb(0, 128, 0); }');
    Check(C.Browser <> nil, 'core browser exposed');
    Check((C.Window = C.Browser.Window) and (C.Window.InnerWidth = 250),
      'vcl exposes the sized document window');
    C.OnBlankWindowRequest := Events.NewWindow;
    Check(C.LoadHTML('<a id="link" href="details" target="_blank">details</a>',
      'https://example.test/index'), 'vcl load popup source');
    C.Document.GetElementById('link').Click;
    Check((Events.Requests = 1) and (Events.Features = '') and
      (Length(C.BrowsingContext.Spawned) = 0), 'vcl host handles link popup');
    Check(C.Window.Open('details', '_blank', 'noopener') = nil,
      'vcl host handles Delphi open');
    Check((Events.Requests = 2) and (Events.Features = 'noopener') and
      (Length(C.BrowsingContext.Spawned) = 0), 'vcl passes open features to host');
    C.OnBlankWindowRequest := nil;
    var Popup := C.Window.Open('about:blank', 'popup');
    Check((Popup <> nil) and (Popup.Window.Document = C.BrowsingContext.Spawned[0].Document),
      'unhandled open uses an engine-owned window');
    var VclHashSeen := False;
    C.Window.OnHashChange := procedure(const E: TGpEvent)
      begin
        VclHashSeen := True;
      end;
    Check(C.Navigate('https://example.test/index#vcl'), 'vcl fragment navigate');
    Check(VclHashSeen, 'vcl window hashchange handler fires');
    Check(C.Navigate('about:blank'), 'vcl Navigate about:blank');
    ShotPath := IncludeTrailingPathDelimiter(TPath.GetTempPath) + 'gp53vcl.png';
    Check(C.SaveScreenshot(ShotPath), 'vcl SaveScreenshot');
    Bytes := TFile.ReadAllBytes(ShotPath);
    DeleteFile(ShotPath);
    Check((Length(Bytes) > 8) and (Bytes[0] = $89), 'vcl screenshot PNG');

    // ---- same-document location tracking + surface completion ----
    C.OnLocationChange := Events.LocationChanged;
    C.OnLoad := Events.LoadDone;
    Events.BusyDuringLoad := False;
    Check(C.LoadHTML('<title>Pa</title><p>page a</p>', 'https://example.test/pa'),
      'vcl load pa');
    Check(Events.BusyDuringLoad, 'vcl Busy true inside load callbacks');
    Check((not C.Busy) and (C.Busy = C.Browser.Busy), 'vcl Busy idle mirrors core');
    Check(C.LoadHTML('<title>Pb</title><p>page b</p>', 'https://example.test/pb'),
      'vcl load pb');
    Check(C.CanGoBack and (not C.CanGoForward), 'vcl history state after pb');
    Check(C.Back, 'vcl Back');
    Check((C.Location = 'https://example.test/pa') and (C.Title = 'Pa'),
      'vcl Back restores pa');
    Check(C.CanGoForward, 'vcl CanGoForward after Back');
    Check(C.Forward, 'vcl Forward');
    Check(C.Location = 'https://example.test/pb', 'vcl Forward restores pb');

    // Fragment click: hashchange raised by the document machinery must
    // reach OnLocationChange (the core hooks it; the click path does not
    // pass through TGpBrowser's own methods).
    var LocBefore := Events.LocationChanges;
    Check(C.LoadHTML('<a id="frag" href="#x">x</a>', 'https://example.test/fragbase'),
      'vcl load fragbase');
    C.Document.GetElementById('frag').Click;
    Check((Events.LocationChanges > LocBefore) and
      (C.Location = 'https://example.test/fragbase#x'),
      'vcl fragment click updates location + event');

    // window.history traversal from the Pascal side bypasses
    // TGpBrowser.Back/Forward, so the popstate raised by context.Go must
    // reach OnLocationChange through the core's hook. (NOTE: JS-side
    // history.back()/go() currently no-op after a Pascal-driven load —
    // the realm shadow history is seeded with one entry and never synced
    // from the context; pre-existing engine gap, documented in
    // PROGRESS.md.)
    Check(C.LoadHTML('<title>Pc</title><p>page c</p>', 'https://example.test/pc'),
      'vcl load pc');
    LocBefore := Events.LocationChanges;
    C.Window.History.Back;
    Check((Events.LocationChanges > LocBefore) and
      (C.Location = 'https://example.test/fragbase#x'),
      'vcl history traversal popstate updates location + event');

    // pushState through EvalJS updates the location and fires the event.
    LocBefore := Events.LocationChanges;
    C.EvalJS('history.pushState(null, "", "/pushed")');
    Check((C.Location = 'https://example.test/pushed') and
      (Events.LocationChanges > LocBefore),
      'vcl pushState updates location + event');

    // Surface completion: file-access policy, PNG bytes, borrowed loader.
    C.AllowLocalFileAccess := False;
    Check((not C.AllowLocalFileAccess) and (not C.Browser.AllowLocalFileAccess),
      'vcl file-access toggle delegates');
    C.AllowLocalFileAccess := True;
    var Png: RawByteString := C.ScreenshotPng;
    Check((Length(Png) > 8) and (PByte(Pointer(Png))^ = $89),
      'vcl ScreenshotPng PNG magic');
    var LoanLoader := TGpLoader.Create;
    try
      var C2 := TGuppyBrowser.Create(nil, LoanLoader);
      try
        Check((C2.Browser.Loader = LoanLoader) and (C2.Loader = LoanLoader),
          'vcl borrowed loader injected');
      finally
        C2.Free;
      end;
    finally
      LoanLoader.Free;
    end;
  finally
    C.Free;
    Events.Free;
  end;
  Writeln('GpBrowserVcl53Tests PASS');
end.
