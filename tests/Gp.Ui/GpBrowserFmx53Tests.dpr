{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

// Step 53: TGeckoPasBrowserFmx (FMX) headless smoke - construction,
// LoadHTML/Navigate/EvalJS/GetHTML/InsertCSS/SaveScreenshot delegation
// to the TGpBrowser core, and control resize syncing the viewport.

program GpBrowserFmx53Tests;

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

uses
  System.SysUtils, System.IOUtils,
  FMX.Forms, FMX.Controls,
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
  Gp.Layout in '..\..\src\Gp.Layout\Gp.Layout.pas',
  Gp.Viewport in '..\..\src\Gp.Layout\Gp.Viewport.pas',
  Gp.Geometry in '..\..\src\Gp.Layout\Gp.Geometry.pas',
  Gp.Window in '..\..\src\Gp.Web\Gp.Window.pas',
  Gp.Render in '..\..\src\Gp.Render\Gp.Render.pas',
  Gp.RendererSoft in '..\..\src\Gp.RendererSoft\Gp.RendererSoft.pas',
  Gp.PngImage in '..\..\src\Gp.RendererSoft\Gp.PngImage.pas',
  Gp.RendererFmx in '..\..\src\Gp.RendererSoft\Gp.RendererFmx.pas',
  Gp.Browser in '..\..\src\Gp.Web\Gp.Browser.pas',
  Gp.Browser.Fmx in '..\..\src\Gp.Ui\Gp.Browser.Fmx.pas';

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
    Alerts, Prints: Integer;
    procedure Alert(Sender: TObject; const AMessage: string);
    procedure Confirm(Sender: TObject; const AMessage: string; var AAccepted: Boolean);
    procedure Prompt(Sender: TObject; const AMessage: string; var AValue: string;
      var AAccepted: Boolean);
    procedure Print(Sender: TObject);
  end;

procedure TWindowEvents.Alert(Sender: TObject; const AMessage: string);
begin
  Check((Sender is TGeckoPasBrowserFmx) and (AMessage = 'loaded'), 'fmx alert event');
  Inc(Alerts);
end;

procedure TWindowEvents.Confirm(Sender: TObject; const AMessage: string; var AAccepted: Boolean);
begin
  AAccepted := AMessage = 'continue?';
end;

procedure TWindowEvents.Prompt(Sender: TObject; const AMessage: string; var AValue: string;
  var AAccepted: Boolean);
begin
  Check(AValue = 'default', 'fmx prompt gets supplied default');
  AAccepted := AMessage = 'name?';
  AValue := '';
end;

procedure TWindowEvents.Print(Sender: TObject);
begin
  Inc(Prints);
end;

var
  C: TGeckoPasBrowserFmx;
  Events: TWindowEvents;
  ShotPath: string;
  Bytes: TBytes;

begin
  ReportMemoryLeaksOnShutdown := True;
  C := TGeckoPasBrowserFmx.Create(nil);
  Events := TWindowEvents.Create;
  try
    C.Width := 250;
    C.Height := 180;
    Check(Abs(C.Viewport.WidthCss - 250) < 0.5, 'fmx resize syncs viewport width');
    C.OnAlert := Events.Alert;
    C.OnConfirm := Events.Confirm;
    C.OnPrompt := Events.Prompt;
    C.OnPrint := Events.Print;
    Check(C.LoadHTML('<title>V</title><p>hi</p>' +
      '<script>window.alert("loaded"); document.title = "Ran";</script>'), 'fmx LoadHTML');
    Check((Events.Alerts = 1) and (C.Window = C.Browser.Window) and
      (C.Window.Document = C.Document) and (C.Window.InnerWidth = 250),
      'fmx exposes the current window during load');
    Check(C.EvalJS('confirm("continue?")') = 'true', 'fmx confirm result');
    Check(C.EvalJS('window.prompt("name?", "default") === ""') = 'true',
      'fmx prompt accepts an empty response');
    Check(C.EvalJS('prompt("cancel", "default") === null') = 'true', 'fmx prompt cancellation');
    C.EvalJS('print()');
    Check(Events.Prints = 1, 'fmx print event');
    Check(C.Title = 'Ran', 'fmx script ran during load');
    Check(C.Location = 'about:blank', 'fmx LoadHTML base location');
    Check(C.EvalJS('1+2') = '3', 'fmx EvalJS');
    Check(Pos('Ran', C.GetHTML) > 0, 'fmx GetHTML');
    C.InsertCSS('p { color: rgb(0, 128, 0); }');
    Check(C.Browser <> nil, 'core browser exposed');
    var FmxHashSeen := False;
    Check(C.LoadHTML('<p>fmx</p>', 'https://example.test/fmx'), 'fmx load hash base');
    C.Window.OnHashChange := procedure(const E: TGpEvent)
      begin
        FmxHashSeen := True;
      end;
    Check(C.Navigate('https://example.test/fmx#fmx'), 'fmx fragment navigate');
    Check(FmxHashSeen, 'fmx window hashchange handler fires');
    Check(C.Navigate('about:blank'), 'fmx Navigate about:blank');
    ShotPath := IncludeTrailingPathDelimiter(TPath.GetTempPath) + 'gp53fmx.png';
    Check(C.SaveScreenshot(ShotPath), 'fmx SaveScreenshot');
    Bytes := TFile.ReadAllBytes(ShotPath);
    DeleteFile(ShotPath);
    Check((Length(Bytes) > 8) and (Bytes[0] = $89), 'fmx screenshot PNG');
  finally
    C.Free;
    Events.Free;
  end;
  Writeln('GpBrowserFmx53Tests PASS');
end.
