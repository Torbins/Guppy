{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

// VCL sample (step 53): TGuppyBrowser in a hand-built form (no .dfm).
// Type a URL (http/https/data/file/about) and press Go; the window
// caption tracks the page title via OnTitleChange.

program VclBrowserSample;

{$APPTYPE GUI}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

{$R *.res}

uses
  System.SysUtils, System.Classes,
  Vcl.Forms, Vcl.Controls, Vcl.StdCtrls, Vcl.ExtCtrls,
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
  Gp.RendererDirect2D in '..\..\src\Gp.RendererSoft\Gp.RendererDirect2D.pas',
  Gp.Svg.Skia in '..\..\src\Gp.RendererSoft\Gp.Svg.Skia.pas',
  Gp.RendererSkia in '..\..\src\Gp.RendererSoft\Gp.RendererSkia.pas',
  Gp.Browser in '..\..\src\Gp.Web\Gp.Browser.pas',
  Gp.Browser.Vcl in '..\..\src\Gp.Ui\Gp.Browser.Vcl.pas';

type
  TMainForm = class(TForm)
  private
    FBrowser: TGuppyBrowser;
    FAddr: TEdit;
    FRenderer: TComboBox;
    procedure GoClick(Sender: TObject);
    procedure RendererChanged(Sender: TObject);
    procedure BackClick(Sender: TObject);
    procedure TitleChanged(Sender: TObject);
    procedure ErrorShown(Sender: TObject; const AMessage: string);
  public
    constructor Create(AOwner: TComponent); override;
  end;

constructor TMainForm.Create(AOwner: TComponent);
var
  Bar: TPanel;
  NativeBtn: TButton;
  BackBtn: TButton;
begin
  inherited CreateNew(AOwner);
  Caption := 'Guppy VCL Browser Sample';
  Width := 900;
  Height := 620;

  Bar := TPanel.Create(Self);
  Bar.Parent := Self;
  Bar.Align := alTop;
  Bar.BevelOuter := bvNone;

  BackBtn := TButton.Create(Self);
  BackBtn.Parent := Bar;
  BackBtn.Align := alLeft;
  BackBtn.Width := 60;
  BackBtn.Caption := '< Back';
  BackBtn.OnClick := BackClick;

  NativeBtn := TButton.Create(Self);
  NativeBtn.Parent := Bar;
  NativeBtn.Align := alRight;
  NativeBtn.Width := 60;
  NativeBtn.Caption := 'Go';
  NativeBtn.OnClick := GoClick;

  // Live renderer switch: Soft (GDI) / Direct2D / Skia sinks. The
  // Direct2D and Skia units are linked above, which registers their
  // bitmap sinks with TGpRendererVcl (see TGuppyBrowser.RendererKind).
  FRenderer := TComboBox.Create(Self);
  FRenderer.Parent := Bar;
  FRenderer.Align := alRight;
  FRenderer.Width := 140;
  FRenderer.Style := csDropDownList;
  FRenderer.Items.Add('Soft (GDI)');
  FRenderer.Items.Add('Direct2D');
  FRenderer.Items.Add('Skia');
  FRenderer.ItemIndex := 0;
  FRenderer.OnChange := RendererChanged;

  FAddr := TEdit.Create(Self);
  FAddr.Parent := Bar;
  FAddr.Align := alClient;
  FAddr.Text := 'about:blank';

  FBrowser := TGuppyBrowser.Create(Self);
  FBrowser.Parent := Self;
  FBrowser.Align := alClient;
  FBrowser.TabStop := True;
  FBrowser.OnTitleChange := TitleChanged;
  FBrowser.OnError := ErrorShown;
  FBrowser.LoadHTML(
    '<!doctype html><title>Guppy VCL Sample</title>' +
    '<h1 style="color:#204060">Hello from TGuppyBrowser</h1>' +
    '<p style="font-size:12px">12px text HgpyWMWM</p>' +
    '<p style="font-size:16px">16px text HgpyWMWM</p>' +
    '<p style="font-size:24px">24px text HgpyWMWM</p>' +
    '<p id="msg">Edit the address bar and press Go.</p>' +
    '<script>document.getElementById(''msg'').textContent = ''JavaScript ran during load.'';' +
    'console.log(''sample loaded'');</script>');
end;

procedure TMainForm.GoClick(Sender: TObject);
begin
  FBrowser.Navigate(FAddr.Text);
end;

procedure TMainForm.RendererChanged(Sender: TObject);
begin
  // Item order matches TGpVclRendererKind (gpVclSoft, gpVclDirect2D, gpVclSkia).
  FBrowser.RendererKind := TGpVclRendererKind(FRenderer.ItemIndex);
end;

procedure TMainForm.BackClick(Sender: TObject);
begin
  FBrowser.Back;
end;

procedure TMainForm.ErrorShown(Sender: TObject; const AMessage: string);
begin
  Caption := 'Load error: ' + AMessage;
end;

procedure TMainForm.TitleChanged(Sender: TObject);
begin
  if FBrowser.Title <> '' then
    Caption := FBrowser.Title + ' - Guppy VCL Sample';
end;

var
  Form: TMainForm;

begin
  ReportMemoryLeaksOnShutdown := True;
  Application.Initialize;
  Application.CreateForm(TMainForm, Form);
  Application.Run;
end.
