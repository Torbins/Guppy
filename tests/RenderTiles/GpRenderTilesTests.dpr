{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpRenderTilesTests;

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

uses
  System.SysUtils, System.Diagnostics, System.IOUtils, System.Math, System.NetEncoding,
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
  Gp.Render.GlyphAtlas in '..\..\src\Gp.Render\Gp.Render.GlyphAtlas.pas',
  Gp.Render.Scene in '..\..\src\Gp.Render\Gp.Render.Scene.pas',
  Gp.Render.Tiles in '..\..\src\Gp.Render\Gp.Render.Tiles.pas',
  Gp.Wgpu.Api in '..\..\src\Gp.RendererWgpu\Gp.Wgpu.Api.pas',
  Gp.Wgpu in '..\..\src\Gp.RendererWgpu\Gp.Wgpu.pas',
  Gp.Wgpu.Compute in '..\..\src\Gp.RendererWgpu\Gp.Wgpu.Compute.pas',
  Gp.Wgpu.Tests in 'Gp.Wgpu.Tests.pas',
  Gp.Svg.Raster in '..\..\src\Gp.RendererSoft\Gp.Svg.Raster.pas',
  Gp.Svg.FilterRaster in '..\..\src\Gp.RendererSoft\Gp.Svg.FilterRaster.pas',
  Gp.Svg.EffectRaster in '..\..\src\Gp.RendererSoft\Gp.Svg.EffectRaster.pas',
  Gp.RendererSoft in '..\..\src\Gp.RendererSoft\Gp.RendererSoft.pas',
  Gp.PngImage in '..\..\src\Gp.RendererSoft\Gp.PngImage.pas',
  Gp.Browser in '..\..\src\Gp.Web\Gp.Browser.pas';

type
  TExpectedPixel = reference to function(X, Y: Integer): TGpRgba;

const
  Transparent: TGpRgba = (R: 0; G: 0; B: 0; A: 0);
  HalfRed: TGpRgba = (R: 255; G: 0; B: 0; A: 128);
  HalfBlue: TGpRgba = (R: 0; G: 0; B: 255; A: 128);
  BlueOverRed: TGpRgba = (R: 85; G: 0; B: 170; A: 191);
  RedOverBlue: TGpRgba = (R: 170; G: 0; B: 85; A: 191);

procedure Check(Condition: Boolean; const AName: string);
begin
  if not Condition then
    raise Exception.Create(AName);
end;

function RgbaText(const AColor: TGpRgba): string;
begin
  Result := Format('(%d,%d,%d,%d)', [AColor.R, AColor.G, AColor.B, AColor.A]);
end;

procedure ReportTime(const AName: string; const ATimer: TStopwatch;
  const AIterations: Integer);
begin
  Writeln(Format('TIME %s: %.3f us/call (%d calls)',
    [AName, ATimer.ElapsedTicks * (1000000.0 / TStopwatch.Frequency) / AIterations,
     AIterations], TFormatSettings.Invariant));
end;

function CaptureScene(const AName: string; const AList: TGpDisplayList;
  AWidth, AHeight: Integer; const AClear: TGpRgba): TGpRenderScene;
begin
  var Captured := TGpRenderScene.Capture(AList, AWidth, AHeight, AClear);
  if Captured.IsError then
    Check(False, Format('%s scene capture: issue %d at item %d',
      [AName, Ord(Captured.Error.Code), Captured.Error.ItemIndex]));
  Result := Captured.Value;
end;

function ReplayScene(const AScene: TGpRenderScene): TGpCanvas;
begin
  // Replay the scene independently of tile encoding using the software painter.
  var Items: TArray<TGpRenderItem>;
  SetLength(Items, AScene.DrawCount);
  for var I := 0 to High(Items) do
  begin
    var Draw := AScene.DrawAt(I);
    var Color := Draw.Color;
    Items[I] := TGpRenderItem.CreateBackground(gpBoxBlock, Draw.Bounds, '',
      Format('#%.2x%.2x%.2x%.2x', [Color.R, Color.G, Color.B, Color.A]));
  end;
  Result := TGpRendererSoft.Render(TGpDisplayList.FromItems(Items),
    AScene.Width, AScene.Height, AScene.ClearColor);
end;

function BuildBatch(const AName: string; const AScene: TGpRenderScene): TGpTileBatch;
begin
  var Built := TGpTileBatch.Build(AScene, GpDefaultTileLimits);
  if Built.IsError then
    Check(False, Format('%s batch build: error %d', [AName, Ord(Built.Error)]));
  Result := Built.Value;
end;

function Premultiply(const AColor: TGpRgba): TGpRgba;
begin
  Result := TGpRgba.Create(Byte(Round(AColor.R * AColor.A / 255)),
    Byte(Round(AColor.G * AColor.A / 255)), Byte(Round(AColor.B * AColor.A / 255)),
    AColor.A);
end;

function ChannelDelta(const ALeft, ARight: TGpRgba): Integer;
begin
  Result := Max(Max(Abs(Integer(ALeft.R) - ARight.R), Abs(Integer(ALeft.G) - ARight.G)),
    Max(Abs(Integer(ALeft.B) - ARight.B), Abs(Integer(ALeft.A) - ARight.A)));
end;

type
  TTileFixture = record
    Name: string;
    Scene: TGpRenderScene;
    Tolerance: Integer;
    Software: TGpCanvas;
    CompareSoftware: Boolean;
  end;

var
  TileFixtures: TArray<TTileFixture>;

procedure AddTileFixture(const AName: string; const AScene: TGpRenderScene; ATolerance: Integer;
  ACompareSoftware: Boolean = True);
begin
  var I := Length(TileFixtures);
  SetLength(TileFixtures, I + 1);
  TileFixtures[I].Name := AName;
  TileFixtures[I].Scene := AScene;
  TileFixtures[I].Tolerance := ATolerance;
  TileFixtures[I].CompareSoftware := ACompareSoftware;
end;

procedure CheckReplay(const AName: string; const AList: TGpDisplayList;
  AWidth, AHeight: Integer; const AClear: TGpRgba; const AExpected: TExpectedPixel;
  AScalarTolerance: Integer = 0);
const
  Iterations = 32;
begin
  var Canvas := TGpRendererSoft.Render(AList, AWidth, AHeight, AClear);
  var Timer := TStopwatch.StartNew;
  for var I := 1 to Iterations do
    Canvas := TGpRendererSoft.Render(AList, AWidth, AHeight, AClear);
  Timer.Stop;
  ReportTime(AName + ' software replay', Timer, Iterations);

  var Scene := CaptureScene(AName, AList, AWidth, AHeight, AClear);
  AddTileFixture(AName, Scene, AScalarTolerance);
  var SceneCanvas := ReplayScene(Scene);
  var Batch := BuildBatch(AName, Scene);
  var Replay := Batch.Replay;
  Check(Replay.IsOk, AName + ' scalar replay succeeds');
  var Pixels := Replay.Value;
  Check((Canvas.Width = AWidth) and (Canvas.Height = AHeight), AName + ' dimensions');
  Check((SceneCanvas.Width = AWidth) and (SceneCanvas.Height = AHeight),
    AName + ' snapshot dimensions');
  Check((Batch.Width = AWidth) and (Batch.Height = AHeight) and
    (Length(Pixels) = AWidth * AHeight), AName + ' scalar dimensions');
  for var Y := 0 to AHeight - 1 do
    for var X := 0 to AWidth - 1 do
    begin
      var Actual := Canvas.Pixel(X, Y);
      var Expected := AExpected(X, Y);
      if (Actual.R <> Expected.R) or (Actual.G <> Expected.G) or
         (Actual.B <> Expected.B) or (Actual.A <> Expected.A) then
        Check(False, Format('%s pixel (%d,%d): expected %s, got %s',
          [AName, X, Y, RgbaText(Expected), RgbaText(Actual)]));
      var Captured := SceneCanvas.Pixel(X, Y);
      if Captured <> Expected then
        Check(False, Format('%s snapshot pixel (%d,%d): expected %s, got %s',
          [AName, X, Y, RgbaText(Expected), RgbaText(Captured)]));
      var Scalar := Pixels[Y * AWidth + X];
      var Delta := ChannelDelta(Scalar, Premultiply(Actual));
      if Delta > AScalarTolerance then
        Check(False, Format('%s scalar pixel (%d,%d): software %s, scalar %s (delta %d)',
          [AName, X, Y, RgbaText(Premultiply(Actual)), RgbaText(Scalar), Delta]));
    end;
end;

function Fill(const AColor: string; X, Y, AWidth, AHeight: Double): TGpRenderItem;
begin
  Result := TGpRenderItem.CreateBackground(gpBoxBlock,
    TGpLayoutRect.Create(X, Y, AWidth, AHeight), '', AColor);
end;

function Clip(X, Y, AWidth, AHeight: Double): TGpRenderItem;
begin
  Result := TGpRenderItem.CreateClip(TGpLayoutRect.Create(X, Y, AWidth, AHeight));
end;

procedure TestBrowser;
const
  Iterations = 32;
  ExpectedList =
    'clip 0,0,33,33'#10 +
    'boxrect html 0,0,33,30'#10 +
    'boxrect body 0,0,33,30'#10 +
    'boxrect div 0,0,30,30'#10 +
    'clip 0,0,30,30'#10 +
    'boxrect div 2,2,20,19'#10 +
    'background div 2,2,20,19 #ff000080'#10 +
    'boxrect div 14,14,18,18'#10 +
    'background div 14,14,18,18 #0000ff80'#10 +
    'clip-end'#10 +
    'clip-end';
var
  List: TGpDisplayList;
begin
  var Browser := TGpBrowser.Create(nil, 33, 33);
  try
    Check(Browser.LoadHTML(TFile.ReadAllText('overlap.html', TEncoding.UTF8)),
      'load overlap.html');
    List := Browser.BuildDisplayList;
    var Timer := TStopwatch.StartNew;
    for var I := 1 to Iterations do
      List := Browser.BuildDisplayList;
    Timer.Stop;
    ReportTime('browser BuildDisplayList', Timer, Iterations);

    var Dump := TGpRender.Dump(List);
    Check(Dump = ExpectedList, 'browser display-list sequence:' + sLineBreak + Dump);
    CheckReplay('browser overlap 33x33', List, 33, 33, Transparent,
      function(X, Y: Integer): TGpRgba
      begin
        var InRed := (X >= 2) and (X < 22) and (Y >= 2) and (Y < 21);
        var InBlue := (X >= 14) and (X < 30) and (Y >= 14) and (Y < 30);
        if InRed and InBlue then
          Exit(BlueOverRed);
        if InBlue then
          Exit(HalfBlue);
        if InRed then
          Exit(HalfRed);
        Result := Transparent;
      end, 1);
  finally
    Browser.Free;
  end;
end;

procedure TestClear;
const
  ClearColor: TGpRgba = (R: 12; G: 34; B: 56; A: 78);
begin
  CheckReplay('clear only 1x1', Default(TGpDisplayList), 1, 1, ClearColor,
    function(X, Y: Integer): TGpRgba
    begin
      Result := ClearColor;
    end);
end;

procedure TestFractionalEdges;
begin
  CheckReplay('fractional edges 33x33',
    TGpDisplayList.FromItems([Fill('#ff0000', 15.5, 15.5, 2, 2)]),
    33, 33, Transparent,
    function(X, Y: Integer): TGpRgba
    begin
      if (X < 15) or (X > 17) or (Y < 15) or (Y > 17) then
        Exit(Transparent);
      if (X = 16) and (Y = 16) then
        Exit(TGpRgba.Create(255, 0, 0));
      if (X = 16) or (Y = 16) then
        Exit(HalfRed);
      Result := TGpRgba.Create(255, 0, 0, 64);
    end);
end;

procedure TestNegativeOrigin;
begin
  CheckReplay('negative origin 15x1',
    TGpDisplayList.FromItems([Fill('#ff0000', -2, -1, 3, 2)]),
    15, 1, Transparent,
    function(X, Y: Integer): TGpRgba
    begin
      if X = 0 then
        Exit(TGpRgba.Create(255, 0, 0));
      Result := Transparent;
    end);
end;

procedure TestEmptyClips;
begin
  CheckReplay('empty clips 16x16', TGpDisplayList.FromItems([
    Clip(4, 0, 0, 16), Fill('#ff0000', 0, 0, 16, 16), TGpRenderItem.CreateClipEnd,
    Clip(0, 0, 8, 16),
      Clip(8, 0, 8, 16), Fill('#ffffff', 0, 0, 16, 16), TGpRenderItem.CreateClipEnd,
      Fill('#00ff00', 0, 0, 16, 1),
    TGpRenderItem.CreateClipEnd,
    Fill('#0000ff', 15, 15, 1, 1)]), 16, 16, Transparent,
    function(X, Y: Integer): TGpRgba
    begin
      if (X < 8) and (Y = 0) then
        Exit(TGpRgba.Create(0, 255, 0));
      if (X = 15) and (Y = 15) then
        Exit(TGpRgba.Create(0, 0, 255));
      Result := Transparent;
    end);
end;

procedure TestOverlap(AWidth, AHeight: Integer; AReverse: Boolean = False);
var
  List: TGpDisplayList;
  Overlap: TGpRgba;
  Name: string;
begin
  var Red := Fill('#ff000080', 0, 0, 32, 33);
  var Blue := Fill('#0000ff80', 0, 0, 33, 32);
  Name := Format('overlap %dx%d', [AWidth, AHeight]);
  if AReverse then
  begin
    List := TGpDisplayList.FromItems([Blue, Red]);
    Overlap := RedOverBlue;
    Name := Name + ' reversed';
  end
  else
  begin
    List := TGpDisplayList.FromItems([Red, Blue]);
    Overlap := BlueOverRed;
  end;
  CheckReplay(Name, List, AWidth, AHeight, Transparent,
    function(X, Y: Integer): TGpRgba
    begin
      if (X < 32) and (Y < 32) then
        Exit(Overlap);
      if Y < 32 then
        Exit(HalfBlue);
      if X < 32 then
        Exit(HalfRed);
      Result := Transparent;
    end, 1);
end;

procedure TestSnapshotOwnership;
begin
  var ClipItem := Clip(0, 0, 3, 3);
  SetLength(ClipItem.CornerRadius, 8);
  var List := TGpDisplayList.FromItems([ClipItem, Fill('#ff0000', 0, 0, 4, 4),
    TGpRenderItem.CreateClipEnd, Fill('#0000ff', 2, 2, 2, 2)]);
  var Scene := CaptureScene('snapshot ownership', List, 4, 4, Transparent);
  Check(Scene.DrawCount = 2, 'snapshot stores two fills');
  var Before := ReplayScene(Scene);
  Check((Before.Pixel(1, 1) = TGpRgba.Create(255, 0, 0)) and
    (Before.Pixel(2, 2) = TGpRgba.Create(0, 0, 255)) and (Before.Pixel(3, 0) = Transparent),
    'snapshot applies clip before restoring it for the next fill');

  var SourceItems := List.Items;
  ClipItem.CornerRadius[0] := 2;
  Check(SourceItems[0].CornerRadius[0] = 2, 'source radius storage was shared');
  SourceItems[1] := Fill('#00ff00', 0, 0, 1, 1);
  SourceItems[3].Color := '#ffffff';
  Check(List.Item(1).Color = '#00ff00', 'source item storage was mutated');
  List.Clear;
  SourceItems := nil;
  ClipItem := Default(TGpRenderItem);
  var CopyOfScene := Scene;
  Scene := Default(TGpRenderScene);
  var Draw := CopyOfScene.DrawAt(0);
  Draw.Color := TGpRgba.Create(0, 255, 0);
  Check(Draw.Color <> CopyOfScene.DrawAt(0).Color, 'draw accessor returns a value');
  var After := ReplayScene(CopyOfScene);
  for var Y := 0 to 3 do
    for var X := 0 to 3 do
      Check(Before.Pixel(X, Y) = After.Pixel(X, Y), 'replay unchanged after source mutation');
end;

procedure TestClipBounds;
begin
  var Scene := CaptureScene('fractional axis clips', TGpDisplayList.FromItems([
    TGpRenderItem.CreateClip(TGpRectF.Create(15.25, Infinity, 1.5, 0), [gpScrollHorizontal]),
    Fill('#ff0000', -2, -2, 35, 35),
    TGpRenderItem.CreateClip(TGpRectF.Create(90, 16.5, 0, 1.25), [gpScrollVertical]),
    Fill('#0000ff80', 15.5, 16, 2, 3),
    TGpRenderItem.CreateClipEnd, TGpRenderItem.CreateClipEnd,
    Fill('transparent', 0, 0, 33, 33), Fill('white', 35, 35, 1, 1)]),
    33, 33, Transparent);
  Check(Scene.DrawCount = 2, 'discard transparent and off-target fills');
  Check(Scene.DrawAt(0).Bounds = TGpRectF.Create(15.25, 0, 1.5, 33),
    'horizontal clip constrains only X');
  Check(Scene.DrawAt(1).Bounds = TGpRectF.Create(15.5, 16.5, 1.25, 1.25),
    'fractional fill intersects both clip axes in paint order');
  Check(Scene.DrawAt(1).Color = HalfBlue, 'snapshot retains straight RGBA');
  var Batch := BuildBatch('C2 independent clip axes', Scene);
  var Replay := Batch.Replay;
  Check(Replay.IsOk, 'C2 replay of independent clip axes');
  var Pixels := Replay.Value;
  Check((Pixels[15 * 33 + 15] = TGpRgba.Create(191, 0, 0, 191)) and
    (Pixels[16 * 33 + 16].B > 0) and (Pixels[16 * 33 + 17] = Transparent),
    'C2 order and fractional coverage at the intersection of X and Y clips');
  AddTileFixture('C2 independent clip axes', Scene, 1, False);
end;

procedure CheckSceneIssue(const AName: string; const AItems: TArray<TGpRenderItem>;
  ACode: TGpSceneIssue; AIndex: Integer; AKind: TGpRenderItemKind; AFallback: Boolean;
  AWidth: Integer = 4);
begin
  var Captured := TGpRenderScene.Capture(TGpDisplayList.FromItems(AItems),
    AWidth, 4, Transparent);
  Check(Captured.IsError, AName + ' returns no partial scene');
  var Issue := Captured.Error;
  Check((Issue.Code = ACode) and (Issue.ItemIndex = AIndex) and
    ((AIndex < 0) or (Issue.ItemKind = AKind)), AName + ' diagnostic');
  Check(Issue.RequiresSoftwareFallback = AFallback, AName + ' fallback classification');
end;

procedure TestSceneDiagnostics;
begin
  var Red := Fill('red', 0, 0, 4, 4);
  var Item := Default(TGpRenderItem);
  Item.Kind := gpRenderBoxShadow;
  Item.Rect := TGpRectF.Create(10, 10, 1, 1);
  CheckSceneIssue('unsupported paint even offscreen', [Red, Item, Red],
    gpSceneUnsupportedItem, 1, gpRenderBoxShadow, True);
  CheckSceneIssue('balanced opacity scope', [Red, TGpRenderItem.CreateOpacityGroup(0.5),
    Clip(0, 0, 4, 4), Red, TGpRenderItem.CreateClipEnd, TGpRenderItem.CreateOpacityEnd],
    gpSceneUnsupportedItem, 1, gpRenderOpacityGroup, True);
  Item := Clip(0, 0, 4, 4);
  Item.HasTransform := True;
  Item.Transform := TGpMatrix.Scaling(0, 1);
  CheckSceneIssue('singular clip transform', [Item, TGpRenderItem.CreateClipEnd],
    gpSceneUnsupportedTransform, 0, gpRenderClip, True);
  Item := Red;
  Item.CornerRadius := [1, 1, 0, 0];
  CheckSceneIssue('invalid corner data', [Item], gpSceneUnsupportedRadius, 0, gpRenderBackground, True);
  Item := Fill('currentcolor', 0, 0, 4, 4);
  CheckSceneIssue('unresolved color', [Item], gpSceneUnsupportedColor, 0, gpRenderBackground, True);
  CheckSceneIssue('clip stack underflow', [TGpRenderItem.CreateClipEnd],
    gpSceneUnexpectedEnd, 0, gpRenderClipEnd, False);
  CheckSceneIssue('unclosed clip', [Clip(0, 0, 4, 4), Red],
    gpSceneUnclosedScope, 0, gpRenderClip, False);
  CheckSceneIssue('unclosed opacity group', [Red, TGpRenderItem.CreateOpacityGroup(0.5)],
    gpSceneUnclosedScope, 1, gpRenderOpacityGroup, False);
  CheckSceneIssue('crossed scopes after unsupported paint', [Clip(0, 0, 4, 4),
    TGpRenderItem.CreateOpacityGroup(0.5), TGpRenderItem.CreateClipEnd,
    TGpRenderItem.CreateOpacityEnd], gpSceneMismatchedEnd, 2, gpRenderClipEnd, False);
  CheckSceneIssue('empty target', [], gpSceneInvalidTarget, -1, gpRenderBoxRect, False, 0);
  Item := Fill('red', Infinity, 0, 4, 4);
  CheckSceneIssue('nonfinite origin', [Item], gpSceneInvalidGeometry, 0, gpRenderBackground, False);
  Item := Fill('red', 0, 0, 4, NaN);
  CheckSceneIssue('nonfinite extent', [Item], gpSceneInvalidGeometry, 0, gpRenderBackground, False);
  Item := Fill('red', MaxDouble, 0, MaxDouble, 4);
  CheckSceneIssue('end coordinate overflow', [Item],
    gpSceneInvalidGeometry, 0, gpRenderBackground, False);
end;

type
  TPaintCoverage = (pcMetadata, pcSolid, pcClip, pcGradientOrGlyph, pcImage,
    pcBorder, pcDecoration, pcControl, pcFallback);

const
  PaintCoverage: array[TGpRenderItemKind] of TPaintCoverage = (
    pcMetadata, pcSolid, pcBorder, pcClip, pcGradientOrGlyph,
    pcDecoration, pcImage, pcClip, pcFallback, pcFallback, pcFallback, pcControl,
    pcControl, pcControl, pcFallback);

procedure TestPaintCoverage;
begin
  // The enum-indexed table requires a classification when a new kind is added.
  for var Kind := Low(TGpRenderItemKind) to High(TGpRenderItemKind) do
    if PaintCoverage[Kind] in [pcFallback, pcGradientOrGlyph, pcDecoration] then
    begin
      var Item := Default(TGpRenderItem);
      Item.Kind := Kind;
      var Name := 'paint coverage for ' + IntToStr(Ord(Kind));
      case Kind of
        gpRenderOpacityGroup, gpRenderOpacityEnd:
          CheckSceneIssue(Name, [TGpRenderItem.CreateOpacityGroup(0.5), TGpRenderItem.CreateOpacityEnd],
            gpSceneUnsupportedItem, 0, gpRenderOpacityGroup, True);
      else
        CheckSceneIssue(Name, [Item], gpSceneUnsupportedItem, 0, Kind, True);
      end;
    end;
end;

procedure CheckTileOrder(const AScene: TGpRenderScene; const ABatch: TGpTileBatch;
  const AName: string);
begin
  var Across := (AScene.Width - 1) div GpTileSize + 1;
  var Down := (AScene.Height - 1) div GpTileSize + 1;
  Check((ABatch.TilesAcross = Across) and (ABatch.TilesDown = Down), AName + ' tile grid');
  var ExpectedOffset: Cardinal := 0;
  for var Y := 0 to Down - 1 do
    for var X := 0 to Across - 1 do
    begin
      var Left := X * GpTileSize;
      var Top := Y * GpTileSize;
      var Right := Min(Left + GpTileSize, AScene.Width);
      var Bottom := Min(Top + GpTileSize, AScene.Height);
      var Range := ABatch.RangeAt(X, Y);
      Check(Range.FirstIndex = ExpectedOffset, AName + ' exclusive offset');
      var Matched: Cardinal := 0;
      for var I := 0 to AScene.DrawCount - 1 do
      begin
        var Rect := AScene.DrawAt(I).Bounds;
        if (Rect.Left >= Right) or (Rect.Right <= Left) or
           (Rect.Top >= Bottom) or (Rect.Bottom <= Top) then
          Continue;
        Check(Matched < Range.Count, AName + ' missing tile reference');
        Check(ABatch.DrawIndexAt(Range.FirstIndex + Matched) = Cardinal(I),
          AName + ' tile paint order');
        Inc(Matched);
      end;
      Check(Matched = Range.Count, AName + ' extra tile reference');
      Inc(ExpectedOffset, Matched);
    end;
  Check(ExpectedOffset = ABatch.ReferenceCount, AName + ' total references');
end;

procedure TestSeededTiles;
var
  Seed: Integer;

  function Next(ALimit: Integer): Integer;
  begin
    Seed := Integer(Int64(Seed) * 48271 mod 2147483647);
    Result := Seed mod ALimit;
  end;

  procedure CheckSoftwarePixel(const AName: string; const AList: TGpDisplayList;
    AWidth, AHeight, X, Y: Integer; const AExpected: TGpRgba);
  begin
    var Canvas := TGpRendererSoft.Render(AList, AWidth, AHeight, Transparent);
    var Actual := Canvas.Pixel(X, Y);
    Check(Actual = AExpected, Format('%s software pixel (%d,%d): expected %s, got %s',
      [AName, X, Y, RgbaText(AExpected), RgbaText(Actual)]));
  end;

begin
  Seed := 15791;
  for var I := 0 to 63 do
  begin
    var Width := 1 + Next(80);
    var Height := 1 + Next(80);
    var Items: TArray<TGpRenderItem>;
    SetLength(Items, 3 + Next(30));
    if I mod 4 < 2 then
      Items[0] := Fill('red', 0, 0, Width, Height)
    else
      Items[0] := Fill('red', Width - 1, Height - 1, 1, 1);
    Items[1] := Fill('lime', 0, 0, 16, 16);
    var Divisor := 4;
    var Color := '#c0ffee60';
    Items[2] := Fill('#0000ff80', 16, 0, 16, Height);
    if Odd(I) then
    begin
      Divisor := 1;
      Color := '#c0ffee';
      Items[2] := Fill('blue', 16, 0, 16, Height);
    end;
    for var J := 3 to High(Items) do
    begin
      var X := (Next(100 * Divisor) - 10 * Divisor) / Divisor;
      var Y := (Next(100 * Divisor) - 10 * Divisor) / Divisor;
      var W := Next(25 * Divisor) / Divisor;
      var H := Next(25 * Divisor) / Divisor;
      Items[J] := Fill(Color, X, Y, W, H);
    end;
    var Name := Format('seeded scene %d', [I]);
    var List := TGpDisplayList.FromItems(Items);
    var Scene := CaptureScene(Name, List, Width, Height, Transparent);
    AddTileFixture(Name, Scene, Ord(not Odd(I)));
    var Batch := BuildBatch(Name, Scene);
    CheckTileOrder(Scene, Batch, Name);
    case I of
      2: CheckSoftwarePixel(Name, List, Width, Height, 31, 12, TGpRgba.Create(8, 11, 255, 130));
      30: CheckSoftwarePixel(Name, List, Width, Height, 32, 12, TGpRgba.Create(193, 255, 239, 155));
    end;
    if Odd(I) then
    begin
      var Actual := Batch.Replay;
      Check(Actual.IsOk, Name + ' scalar replay');
      var Pixels := Actual.Value;
      var Expected := TGpRendererSoft.Render(List, Width, Height, Transparent);
      for var Y := 0 to Height - 1 do
        for var X := 0 to Width - 1 do
          if Pixels[Y * Width + X] <> Expected.Pixel(X, Y) then
            Check(False, Format('%s opaque pixel (%d,%d) differs from software', [Name, X, Y]));
    end;
  end;
end;

procedure CheckBytes(const ABytes: TBytes; const AExpected: array of Byte; const AName: string);
begin
  Check(Length(ABytes) = Length(AExpected), AName + ' byte size');
  for var I := 0 to High(AExpected) do
    if ABytes[I] <> AExpected[I] then
      Check(False, Format('%s byte %d: expected %.2x, got %.2x', [AName, I, AExpected[I], ABytes[I]]));
end;

procedure TestTileWire;
begin
  Check(GpTileWireVersion = 6, 'wire version');
  var Scene := CaptureScene('wire fixture',
    TGpDisplayList.FromItems([Fill('red', 0, 0, 16, 1), Fill('#0000ff80', 16, 0, 1, 1)]),
    17, 1, TGpRgba.Create(0, 0, 255));
  var Batch := BuildBatch('wire fixture', Scene);
  Check(Batch.DrawCount = 2, 'wire fixture draw count');
  CheckBytes(Batch.CopyBuffer(gpTileUniform), [
    $11,0,0,0, 1,0,0,0, 2,0,0,0, 2,0,0,0,
    0,0,0,0, 0,0,0,0, 0,0,$80,$3F, 0,0,$80,$3F], 'uniform v1');
  CheckBytes(Batch.CopyBuffer(gpTileDraws), [
    1,0,0,0, 0,0,0,0, 0,0,0,0, 0,0,0,0,
     0,0,0,0, 0,0,0,0, 0,0,0,0, 0,0,0,0,
    0,0,$80,$3F, 0,0,0,0, 0,0,0,0, 0,0,$80,$3F,
     0,0,0,0, 0,0,0,0, 0,0,0,0, 0,0,0,0,
     0,0,0,0, 0,0,0,0, 16,0,0,0, 1,0,0,0,
    1,0,0,0, 0,0,0,0, 0,0,0,0, 0,0,0,0,
     0,0,0,0, 0,0,0,0, 0,0,0,0, 0,0,0,0,
    0,0,0,0, 0,0,0,0, $81,$80,0,$3F, $81,$80,0,$3F,
     0,0,0,0, 0,0,0,0, 0,0,0,0, 0,0,0,0,
     16,0,0,0, 0,0,0,0, 17,0,0,0, 1,0,0,0], 'draws v6');
  CheckBytes(Batch.CopyBuffer(gpTileRanges), [0,0,0,0, 1,0,0,0, 1,0,0,0, 1,0,0,0], 'ranges v1');
  CheckBytes(Batch.CopyBuffer(gpTileIndices), [0,0,0,0, 0,0,0,0, 1,0,0,0, 0,0,0,0], 'references v6');
  var Upload := Batch.CopyBuffer(gpTileIndices);
  Upload[8] := 3;
  Check(Batch.DrawIndexAt(1) = 1, 'upload bytes cannot change the encoded batch');

  Scene := CaptureScene('empty bindings', Default(TGpDisplayList), 1, 1, Transparent);
  Batch := BuildBatch('empty bindings', Scene);
  Check((Batch.DrawCount = 0) and (Batch.ReferenceCount = 0) and
    (Batch.RangeAt(0, 0).Count = 0), 'empty frame has no logical draws or references');
  Check(Length(Batch.CopyBuffer(gpTileDraws)) = 80, 'minimum draw binding');
  CheckBytes(Batch.CopyBuffer(gpTileIndices), [0,0,0,0, 0,0,0,0], 'minimum reference binding');
  CheckBytes(Batch.CopyBuffer(gpTileAtlas), [0,0,0,0], 'minimum atlas binding');
end;

procedure TestTileLimits;
begin
  var Scene := CaptureScene('tile budget', TGpDisplayList.FromItems([Fill('red', 0, 0, 33, 17)]),
    33, 17, Transparent);
  var Limits := GpDefaultTileLimits;
  // 32 uniform + 80 draw + 6*8 ranges + 6*8 references + 4 atlas.
  Limits.MaxBatchBytes := 211;
  var Built := TGpTileBatch.Build(Scene, Limits);
  Check(Built.IsError and (Built.Error = gpTileBufferLimit), 'one byte short rejects the entire batch');
  Limits.MaxBatchBytes := 212;
  Built := TGpTileBatch.Build(Scene, Limits);
  Check(Built.IsOk, 'exact batch cap succeeds');
  var Batch := Built.Value;
  CheckTileOrder(Scene, Batch, 'exact cap');
  var Replayed := Batch.Replay(33 * 17 * 4 - 1);
  Check(Replayed.IsError and (Replayed.Error = gpTilePixelLimit), 'scalar output cap rejects whole frame');
  Check(Batch.Replay(33 * 17 * 4).IsOk, 'exact output cap succeeds');
  Limits.MaxBufferBytes := 63;
  Built := TGpTileBatch.Build(Scene, Limits);
  Check(Built.IsError and (Built.Error = gpTileBufferLimit), 'per-buffer binding cap');

  Scene := CaptureScene('tile work cap', TGpDisplayList.FromItems([
    Fill('red', 0, 0, 1, 1), Fill('blue', 0, 0, 1, 1)]), 1, 1, Transparent);
  Limits := GpDefaultTileLimits;
  Limits.MaxReferencesPerTile := 1;
  Built := TGpTileBatch.Build(Scene, Limits);
  Check(Built.IsError and (Built.Error = gpTileWorkLimit), 'per-tile work cap rejects the whole batch');

  Scene := CaptureScene('large grid', Default(TGpDisplayList), 1 shl 24, 1 shl 24, Transparent);
  Built := TGpTileBatch.Build(Scene, GpDefaultTileLimits);
  Check(Built.IsError and (Built.Error = gpTileBufferLimit), 'huge tile grid cannot overflow buffer sizes');
  Scene := CaptureScene('out-of-range target', Default(TGpDisplayList), (1 shl 24) + 1, 1, Transparent);
  Built := TGpTileBatch.Build(Scene, GpDefaultTileLimits);
  Check(Built.IsError and (Built.Error = gpTileInvalidTarget), 'maximum tile target dimension');
  Scene := CaptureScene('sub-f32 rectangle',
    TGpDisplayList.FromItems([Fill('red', 16.75, 0, 0.00000001, 1)]), 17, 1, Transparent);
  Built := TGpTileBatch.Build(Scene, GpDefaultTileLimits);
  Check(Built.IsError and (Built.Error = gpTileBoundsPrecision), 'narrowing cannot silently drop a draw');
end;

procedure TestFractionalClipCoverage;
begin
  var Scene := CaptureScene('joint coverage', TGpDisplayList.FromItems([
    Clip(15.75, 0, 0.5, 1), Fill('red', 15.5, 0.5, 1, 1), TGpRenderItem.CreateClipEnd]),
    17, 1, Transparent);
  var Batch := BuildBatch('joint coverage', Scene);
  AddTileFixture('joint coverage', Scene, 1);
  CheckTileOrder(Scene, Batch, 'joint coverage');
  var Replayed := Batch.Replay;
  Check(Replayed.IsOk, 'fractional clip replay');
  var Pixels := Replayed.Value;
  var Edge := TGpRgba.Create(32, 0, 0, 32);
  Check((Pixels[14] = Transparent) and (Pixels[15] = Edge) and (Pixels[16] = Edge),
    'shape and clip intersection covers one eighth of both seam pixels');
end;

function CheckPaintReplay(const AName: string; const AScene: TGpRenderScene;
  const AList: TGpDisplayList): TArray<TGpRgba>;
begin
  var Batch := BuildBatch(AName, AScene);
  CheckTileOrder(AScene, Batch, AName);
  var Replay := Batch.Replay;
  Check(Replay.IsOk, AName + ' scalar replay');
  Result := Replay.Value;
  var Software := TGpRendererSoft.Render(AList, AScene.Width, AScene.Height, AScene.ClearColor);
  for var Y := 0 to AScene.Height - 1 do
    for var X := 0 to AScene.Width - 1 do
      Check(ChannelDelta(Premultiply(Software.Pixel(X, Y)), Result[Y * AScene.Width + X]) <= 1,
        Format('%s software/scalar at (%d,%d)', [AName, X, Y]));
  AddTileFixture(AName, AScene, 1);
  TileFixtures[High(TileFixtures)].Software := Software;
end;

const
  OddWidthPng = 'iVBORw0KGgoAAAANSUhEUgAAAAMAAAACCAYAAACddGYaAAAAF0lEQVR4nGP4z8AAQSDw/z+E8/////8AcagK9sXdZhIAAAAASUVORK5CYII=';
  GreenPng = 'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR4nGNg+M/wHwAEAQH/cetH5QAAAABJRU5ErkJggg==';

procedure TestAffinePaint;
begin
  var Item := Fill('red', -3, 2, 22, 10);
  Item.CornerRadius := [5, 3, 2, 4, 6, 2, 1, 3];
  Item.HasTransform := True;
  Item.Transform := TGpMatrix.Identity;
  Item.Transform.C := 0.5;
  Item.Transform.E := -2;
  var Second := Fill('#0000ff80', 7, 8, 8, 5);
  Second.HasTransform := True;
  Second.Transform := Item.Transform;
  var List := TGpDisplayList.FromItems([Item, Second]);
  var Scene := CaptureScene('C2 affine rounded fill', List, 27, 16, Transparent);
  Check((Scene.TransformCount = 1) and (Scene.GeometryCount = 2), 'C2 shapes share the inverse transform');
  Check((Scene.DrawAt(0).Bounds.Left = 0) and (Scene.GeometryAt(0).Rect.Left = -3),
    'C2 device bounds are clipped without moving local geometry');
  var Pixels := CheckPaintReplay('C2 affine rounded fill', Scene, List);
  Check((Pixels[0] = Transparent) and (Pixels[6 * 27 + 8] = TGpRgba.Create(255, 0, 0)),
    'C2 affine rounded fill hides exterior and retains interior');
  Item.CornerRadius[0] := 0;
  Check(Scene.GeometryAt(0).Radius[0] = 5, 'C2 capture owns its corner radii');
  var Limits := GpDefaultTileLimits;
  Limits.MaxBufferBytes := 24 + 2 * 64 - 1;
  var Limited := TGpTileBatch.Build(Scene, Limits);
  Check(Limited.IsError and (Limited.Error = gpTileBufferLimit), 'C2 geometry shares the atlas budget');
  Limits := GpDefaultTileLimits;
  Limits.MaxReferencesPerTile := 33;
  Limited := TGpTileBatch.Build(Scene, Limits);
  Check(Limited.IsError and (Limited.Error = gpTileWorkLimit), 'C2 samples count towards the tile work budget');
  Limits.MaxReferencesPerTile := 34;
  Check(TGpTileBatch.Build(Scene, Limits).IsOk, 'C2 exact complex work budget');

  Item := Fill('blue', 2, 3, 10, 4);
  Item.HasTransform := True;
  Item.Transform := TGpMatrix.Translation(19, -1);
  Item.Transform.A := 0;
  Item.Transform.B := 1;
  Item.Transform.C := -1;
  Item.Transform.D := 0;
  List := TGpDisplayList.FromItems([Item]);
  Scene := CaptureScene('C2 rotated fill', List, 18, 12, Transparent);
  Pixels := CheckPaintReplay('C2 rotated fill', Scene, List);
  Check((Pixels[6 * 18 + 14] = TGpRgba.Create(0, 0, 255)) and
    (Pixels[6 * 18 + 16] = Transparent), 'C2 inverse transform maps both local axes');
end;

procedure TestNestedTransformedClips;
const
  Width = 56;
  Height = 30;
begin
  var Outer := Clip(0, 0, 20, 12);
  Outer.CornerRadius := [4, 3, 0, 0, 0, 0, 0, 0];
  Outer.HasTransform := True;
  Outer.Transform := TGpMatrix.Translation(-2, 1);
  Outer.Transform.C := 0.5;
  var Inner := TGpRenderItem.CreateClip(TGpRectF.Create(0, 90, 14, 0), [gpScrollHorizontal]);
  Inner.HasTransform := True;
  Inner.Transform := TGpMatrix.Translation(3, 0);
  Inner.Transform.C := -0.5;
  var Image := TGpRenderItem.CreateImage(TGpRectF.Create(-8, 0, 36, 14), '',
    TNetEncoding.Base64.DecodeStringToBytes(GreenPng), 'fill');
  var List := TGpDisplayList.FromItems([Outer, Inner, Image,
    TGpRenderItem.CreateClipEnd, TGpRenderItem.CreateClipEnd, Fill('blue', 24, 0, 2, 2)]);
  for var Scale in TArray<Double>.Create(1.0, 1.25, 2.0) do
  begin
    var Name := 'C2.1 nested transformed clips scale ' + FloatToStr(Scale, TFormatSettings.Invariant);
    var Captured := TGpRenderScene.Capture(List, Width, Height, Transparent, nil, Scale);
    Check(Captured.IsOk, Name + ' capture');
    var Scene := Captured.Value;
    Check((Scene.GeometryCount = 2) and (Scene.GeometryAt(1).Parent = 1) and
      (Scene.DrawAt(0).Clip = 2) and (Scene.DrawAt(1).Clip = 0), Name + ' clip stack restores state');
    var Batch := BuildBatch(Name, Scene);
    CheckTileOrder(Scene, Batch, Name);
    var Replay := Batch.Replay;
    Check(Replay.IsOk, Name + ' replay');
    var Pixels := Replay.Value;
    for var Y := 0 to Height - 1 do
      for var X := 0 to Width - 1 do
      begin
        // Independent inverse of each synthetic shear. The second clip is an infinite strip.
        var Hits := 0;
        for var J := 0 to 3 do
          for var I := 0 to 3 do
          begin
            var PY := (Y + (J + 0.5) / 4) / Scale;
            var PX := (X + (I + 0.5) / 4) / Scale;
            var V := PY - 1;
            var U := PX + 2 - V / 2;
            var StripX := PX - 3 + PY / 2;
            if (U < 0) or (U >= 20) or (V < 0) or (V >= 12) or (StripX < 0) or (StripX >= 14) then
              Continue;
            if (U < 4) and (V < 3) and (Sqr((U - 4) / 4) + Sqr((V - 3) / 3) > 1) then Continue;
            Inc(Hits);
          end;
        var Alpha := Byte(Round(Hits * 255 / 16));
        var Expected := TGpRgba.Create(0, Alpha, 0, Alpha);
        var Area := Max(0.0, Min(X + 1.0, 26 * Scale) - Max(Double(X), 24 * Scale)) *
          Max(0.0, Min(Y + 1.0, 2 * Scale) - Y);
        if Area > 0 then
        begin
          Check(Hits = 0, 'C2 blue fixture is outside the clips');
          Alpha := Byte(Round(255 * Area));
          Expected := TGpRgba.Create(0, 0, Alpha, Alpha);
        end;
        if ChannelDelta(Pixels[Y * Width + X], Expected) > 1 then
          Check(False, Format('%s at (%d,%d): expected %s, got %s',
            [Name, X, Y, RgbaText(Expected), RgbaText(Pixels[Y * Width + X])]));
      end;
    var DeviceOuter := Outer;
    var DeviceInner := Inner;
    var DeviceImage := Image;
    var DeviceScale := TGpMatrix.Scaling(Scale, Scale);
    DeviceOuter.Transform := DeviceScale * Outer.Transform;
    DeviceInner.Transform := DeviceScale * Inner.Transform;
    DeviceImage.Rect := Image.Rect.TransformBounds(DeviceScale);
    CheckPaintReplay(Name, Scene, TGpDisplayList.FromItems([DeviceOuter, DeviceInner, DeviceImage,
      TGpRenderItem.CreateClipEnd, TGpRenderItem.CreateClipEnd, Fill('blue', 24 * Scale, 0, 2 * Scale, 2 * Scale)]));
  end;

  var Items: TArray<TGpRenderItem>;
  for var I := 1 to 8 do Items := Items + [Outer];
  Items := Items + [Inner];
  for var I := 10 to 17 do Items := Items + [Outer];
  Items := Items + [Inner, Fill('red', -8, 0, 36, 14), TGpRenderItem.CreateClipEnd];
  for var I := 1 to 17 do Items := Items + [TGpRenderItem.CreateClipEnd];
  Items := Items + [Fill('blue', 24, 0, 2, 2)];
  List := TGpDisplayList.FromItems(Items);
  var Deep := CaptureScene('C2.1 deep clips', List, Width, Height, Transparent);
  Check(not Deep.GeometryAt(8).MaskBounds.IsEmpty and not Deep.GeometryAt(16).MaskBounds.IsEmpty,
    'C2.1 mask checkpoints bound the live clip chain');
  CheckPaintReplay('C2.1 deep clips', Deep, List);
  var Limits := GpDefaultTileLimits;
  Limits.MaxBufferBytes := 1300;
  var Limited := TGpTileBatch.Build(Deep, Limits);
  Check(Limited.IsError and (Limited.Error = gpTileBufferLimit), 'C2.1 deep masks share the atlas budget');

  Items := nil;
  var Broad := Clip(0, 0, 1024, 1024);
  Broad.HasTransform := True;
  for var I := 1 to 9 do Items := Items + [Broad];
  Items := Items + [Fill('red', 0, 0, 1, 1), Fill('blue', 2, 0, 1, 1)];
  for var I := 1 to 9 do Items := Items + [TGpRenderItem.CreateClipEnd];
  List := TGpDisplayList.FromItems(Items);
  Deep := CaptureScene('C2.1a sparse mask', List, 1024, 1024, Transparent);
  var Sparse := BuildBatch('C2.1a sparse mask', Deep);
  Check(Length(Sparse.CopyBuffer(gpTileAtlas)) = 24 + 9 * 64 + 16 * 16 * 2,
    'C2.1a two draws in one tile share one mask on a large surface');
  Items[9] := Fill('red', 0, 0, 1024, 1024);
  Deep := CaptureScene('C2.1a dense mask budget', TGpDisplayList.FromItems(Items), 1024, 1024, Transparent);
  Limited := TGpTileBatch.Build(Deep, GpDefaultTileLimits);
  Check(Limited.IsError and (Limited.Error = gpTileWorkLimit), 'C2.1 mask precomputation has a work ceiling');

  SetLength(Items, 9);
  for var B := 0 to 1 do
  begin
    var Branch := Clip(0.5, B * 8, 15.5, 8);
    Branch.HasTransform := True;
    Items := Items + [Branch];
    for var I := 0 to 11 do
    begin
      var Leaf := Fill('blue', (I mod 6) * 2, B * 8 + (I div 6) * 4, 1.5, 4);
      Leaf.HasTransform := True;
      Leaf.Transform := TGpMatrix.Translation(0.25, 0);
      Items := Items + [Leaf];
    end;
    Items := Items + [TGpRenderItem.CreateClipEnd];
  end;
  for var I := 1 to 9 do Items := Items + [TGpRenderItem.CreateClipEnd];
  List := TGpDisplayList.FromItems(Items);
  Deep := CaptureScene('C2.1b shared clip prefix', List, 16, 16, Transparent);
  Sparse := BuildBatch('C2.1b shared clip prefix', Deep);
  Check(Sparse.MaskSampleTests = (9 + 2 + 24) * 16 * 16 * 16,
    'C2.1b builds the shared prefix and its two branches once per tile');
  CheckPaintReplay('C2.1b shared clip prefix', Deep, List);
end;

procedure TestRebasedClips;
const
  Origin = 1000000000.0;
begin
  var Reflected := Clip(Origin, Origin, 6, 6);
  Reflected.HasTransform := True;
  Reflected.Transform := TGpMatrix.Translation(Origin + 16.125, 3.25 - Origin);
  Reflected.Transform.A := -1;
  Reflected.CornerRadius := [0, 0, 1, 2, 0, 0, 0, 0];
  var List := TGpDisplayList.FromItems([Reflected, Fill('red', 0, 0, 20, 12), TGpRenderItem.CreateClipEnd]);
  var Scene := CaptureScene('C2.1 rebased reflected clip', List, 20, 12, Transparent);
  Check((Scene.GeometryAt(0).Rect.Left = 0) and (Scene.GeometryAt(0).Rect.Top = 0) and
    (Scene.GeometryAt(0).Rect.Width = 6), 'C2.1 large local origins are removed before narrowing');
  var Pixels := CheckPaintReplay('C2.1 rebased reflected clip', Scene, List);
  Check((Pixels[5 * 20 + 16] = TGpRgba.Create(64, 0, 0, 64)) and
    (Pixels[5 * 20 + 17] = Transparent), 'C2.1 reflected low edge survives conservative bounds');

  var Small := Clip(0, 0, 2048, 2048);
  Small.HasTransform := True;
  Small.Transform := TGpMatrix.Translation(4.25, 2.5) * TGpMatrix.Scaling(1 / 512, 1 / 512);
  List := TGpDisplayList.FromItems([Small, Fill('blue', 0, 0, 20, 12), TGpRenderItem.CreateClipEnd]);
  Scene := CaptureScene('C2.1 small determinant', List, 20, 12, Transparent);
  Pixels := CheckPaintReplay('C2.1 small determinant', Scene, List);
  Check(Pixels[3 * 20 + 5] = TGpRgba.Create(0, 0, 255), 'C2.1 small well-conditioned transforms remain usable');
  Small.Transform.C := 1 / 512;
  Small.Transform.B := 1 / 512;
  Small.Transform.D := Small.Transform.D * (1 + 1e-14);
  CheckSceneIssue('C2.1 ill-conditioned matrix', [Small, TGpRenderItem.CreateClipEnd],
    gpSceneUnsupportedTransform, 0, gpRenderClip, True);

  var Thin := Clip(0, 0, 5000000, 4);
  Thin.HasTransform := True;
  Thin.Transform := TGpMatrix.Translation(15.25, 2) * TGpMatrix.Scaling(1e-7, 1);
  List := TGpDisplayList.FromItems([Thin, Fill('blue', 0, 0, 24, 8), TGpRenderItem.CreateClipEnd]);
  Scene := CaptureScene('C2.1a ill-conditioned clip', List, 24, 8, Transparent);
  Check(Scene.GeometryAt(0).Precise, 'C2.1a ill-conditioned geometry uses a Double mask');
  Pixels := CheckPaintReplay('C2.1a ill-conditioned clip', Scene, List);
  Check((Pixels[3 * 24 + 15] = TGpRgba.Create(0, 0, 128, 128)) and
    (Pixels[3 * 24 + 16] = Transparent), 'C2.1a keeps the half-pixel strip');
end;

procedure TestLargeTargetSubpixels;
const
  FarX = 1 shl 23;
begin
  var Stripe := Clip(FarX + 2.25, 0, 0.5, 1);
  Stripe.HasTransform := True;
  var List := TGpDisplayList.FromItems([Fill('red', FarX + 0.25, 0, 0.5, 1), Stripe,
    Fill('blue', FarX, 0, 4, 1), TGpRenderItem.CreateClipEnd]);
  var Scene := CaptureScene('C2.1a large target', List, FarX + 4, 1, Transparent);
  var Batch := BuildBatch('C2.1a large target', Scene);
  Check(Batch.ReferenceCount = 2, 'C2.1a far edge draws reference only their one tile');
  var Replay := Batch.Replay;
  Check(Replay.IsOk, 'C2.1a large target replay');
  var Pixels := Replay.Value;
  Check((Pixels[FarX] = TGpRgba.Create(128, 0, 0, 128)) and (Pixels[FarX + 1] = Transparent) and
    (Pixels[FarX + 2] = TGpRgba.Create(0, 0, 128, 128)) and (Pixels[FarX + 3] = Transparent),
    'C2.1a integer pixel offsets preserve fractional edges past binary32 subpixel precision');
end;

type
  TClipTestEffect = class(TInterfacedObject, IGpSvgEffect)
    Config: TGpSvgEffectData;
    Paint: TGpDisplayList;
    MaskPaint: TGpDisplayList;
    function Data: TGpSvgEffectData;
    function Source: TGpDisplayList;
    function Mask: TGpDisplayList;
  end;

function TClipTestEffect.Data: TGpSvgEffectData;
begin
  Result := Config;
end;

function TClipTestEffect.Source: TGpDisplayList;
begin
  Result := Paint;
end;

function TClipTestEffect.Mask: TGpDisplayList;
begin
  Result := MaskPaint;
end;

procedure TestIsolatedClipSamples;
begin
  var ClipItem := Clip(15.5, 0, 1, 4);
  var Red := Fill('red', 15, 0, 2, 4);
  var Blue := Fill('blue', 15, 0, 0.5, 4);
  var List := TGpDisplayList.FromItems([ClipItem, TGpRenderItem.CreateOpacityGroup(0.5), Red, Blue,
    TGpRenderItem.CreateOpacityEnd, TGpRenderItem.CreateClipEnd]);
  var Canvas := TGpRendererSoft.Render(List, 18, 4, Transparent);
  Check((Canvas.Pixel(15, 1) = TGpRgba.Create(255, 0, 0, 64)) and
    (Canvas.Pixel(16, 1) = TGpRgba.Create(255, 0, 0, 64)),
    'C2.1a layer blends children per sample and applies group opacity once across a tile seam');
  List := TGpDisplayList.FromItems([TGpRenderItem.CreateOpacityGroup(0.5), ClipItem, Red,
    Fill('blue', 15, 0, 2, 4), TGpRenderItem.CreateClipEnd, TGpRenderItem.CreateOpacityEnd]);
  Canvas := TGpRendererSoft.Render(List, 18, 4, Transparent);
  Check((Canvas.Pixel(15, 1) = TGpRgba.Create(0, 0, 255, 64)) and
    (Canvas.Pixel(16, 1) = TGpRgba.Create(0, 0, 255, 64)),
    'C2.1a clipped children in an isolated layer share the same surviving samples');

  var Effect := TClipTestEffect.Create;
  Effect.Config.ToPaint := TGpMatrix.Identity;
  Effect.Config.PaintToLayout := TGpMatrix.Identity;
  Effect.Config.Opacity := 0.5;
  Effect.Paint := TGpDisplayList.FromItems([Red, Blue]);
  var Item := Default(TGpRenderItem);
  Item.Kind := gpRenderSvgEffect;
  Item.Rect := TGpRectF.Create(15, 0, 2, 4);
  Item.SvgEffect := Effect;
  List := TGpDisplayList.FromItems([ClipItem, Item, TGpRenderItem.CreateClipEnd]);
  Canvas := TGpRendererSoft.Render(List, 18, 4, Transparent);
  Check((Canvas.Pixel(15, 1) = TGpRgba.Create(255, 0, 0, 64)) and
    (Canvas.Pixel(16, 1) = TGpRgba.Create(255, 0, 0, 64)), 'C2.1a clip samples the SVG effect source jointly');

  var Viewport := Default(TGpSvgViewportClip);
  Viewport.Rect := TGpRectF.Create(15, 0, 0.5, 4);
  Viewport.Axes := [gpScrollHorizontal];
  Viewport.ToLocal := TGpMatrix.Identity;
  Effect.Config.ViewportClips := [Viewport];
  Canvas := TGpRendererSoft.Render(List, 18, 4, Transparent);
  Check(Canvas.Pixel(15, 1) = Transparent, 'C2.1a disjoint surface and output clips have no joint samples');

  Effect.Config.ViewportClips := nil;
  Effect.Paint := TGpDisplayList.FromItems([Fill('red', 2, 0, 4, 4)]);
  var Offset := Default(TGpSvgFilterPrimitive);
  Offset.Kind := gpFilterOffset;
  Offset.Input := GpFilterSourceGraphic;
  Offset.Delta := TGpPointF.Create(8, 0);
  Offset.Region := TGpRectF.Create(0, 0, 18, 4);
  Effect.Config.Filter.Region := Offset.Region;
  Effect.Config.Filter.Primitives := [Offset];
  Item.Rect := Offset.Region;
  List := TGpDisplayList.FromItems([Clip(11.25, 0, 0.5, 4), Item, TGpRenderItem.CreateClipEnd]);
  Canvas := TGpRendererSoft.Render(List, 18, 4, Transparent);
  Check((Canvas.Pixel(11, 1) = TGpRgba.Create(255, 0, 0, 64)) and
    (Canvas.Pixel(3, 1) = Transparent), 'C2.1a output clipping preserves the filter input outside the clip');

  Item.HasTransform := True;
  Item.Transform := TGpMatrix.Translation(0, 0.25);
  List := TGpDisplayList.FromItems([Clip(11.25, 0.25, 0.5, 4), Item, TGpRenderItem.CreateClipEnd]);
  Canvas := TGpRendererSoft.Render(List, 18, 5, Transparent);
  Check(Canvas.Pixel(11, 0) = TGpRgba.Create(255, 0, 0, 48),
    'C2.1a output clip applies coverage once at a filtered surface edge');
end;

procedure TestNestedEffectPrecision;
begin
  var Inner := TClipTestEffect.Create;
  Inner.Config.ToPaint := TGpMatrix.Identity;
  Inner.Config.PaintToLayout := TGpMatrix.Identity;
  Inner.Config.Opacity := 0.0015;
  Inner.Paint := TGpDisplayList.FromItems([Fill('red', 1, 0, 4, 4)]);
  var Item := Default(TGpRenderItem);
  Item.Kind := gpRenderSvgEffect;
  Item.Rect := TGpRectF.Create(0, 0, 8, 4);
  Item.SvgEffect := Inner;

  var Outer := TClipTestEffect.Create;
  Outer.Config.ToPaint := TGpMatrix.Identity;
  Outer.Config.PaintToLayout := TGpMatrix.Identity;
  Outer.Config.PaintToMask := TGpMatrix.Identity;
  Outer.Config.Opacity := 1;
  Outer.Config.HasMask := True;
  Outer.Config.MaskRegion := Item.Rect;
  Outer.Paint := TGpDisplayList.FromItems([Item, Item]);
  Outer.MaskPaint := TGpDisplayList.FromItems([TGpRenderItem.CreateOpacityGroup(0.75),
    Fill('white', 0, 0, 8, 4), TGpRenderItem.CreateOpacityEnd]);
  var Offset := Default(TGpSvgFilterPrimitive);
  Offset.Kind := gpFilterOffset;
  Offset.Input := GpFilterSourceGraphic;
  Offset.Delta := TGpPointF.Create(2, 0);
  Offset.Region := Item.Rect;
  Outer.Config.Filter.Region := Offset.Region;
  Outer.Config.Filter.Primitives := [Offset];
  Item.SvgEffect := Outer;
  var List := TGpDisplayList.FromItems([TGpRenderItem.CreateOpacityGroup(0.95),
    TGpRenderItem.CreateOpacityGroup(0.95), Item, TGpRenderItem.CreateOpacityEnd, TGpRenderItem.CreateOpacityEnd]);
  var Canvas := TGpRendererSoft.Render(List, 8, 4, Transparent);
  Check((Canvas.Pixel(4, 1) = TGpRgba.Create(255, 0, 0, 1)) and (Canvas.Pixel(2, 1) = Transparent),
    'C2.1b sub-byte SVG paint survives the filter, mask and nested opacity groups until final resolve');
end;

procedure TestClippedRasterText;
begin
  var Item := TGpRenderItem.CreateText(TGpRectF.Create(4, 0, 48, 44), 'H', 'red', 40, 'Arial',
    700, '', '', nil, nil, nil, '', '', 0, 0);
  var Canvas := TGpRendererSoft.Render(TGpDisplayList.FromItems([Item]), 52, 44, Transparent);
  var EdgeX := -1;
  var EdgeY := -1;
  for var Y := 1 to 42 do
  begin
    for var X := 2 to 49 do
      if (Canvas.Pixel(X - 1, Y - 1).A = 255) and (Canvas.Pixel(X + 1, Y - 1).A = 255) and
         (Canvas.Pixel(X - 1, Y + 1).A = 255) and (Canvas.Pixel(X + 1, Y + 1).A = 255) then
      begin
        EdgeX := X;
        EdgeY := Y;
        Break;
      end;
    if EdgeX >= 0 then Break;
  end;
  Check(EdgeX >= 0, 'C2.1b legacy raster text paints alpha into a transparent surface');
  var List := TGpDisplayList.FromItems([TGpRenderItem.CreateOpacityGroup(0.5),
    Clip(EdgeX + 0.5, 0, 52 - EdgeX, 44), Item, Item,
    TGpRenderItem.CreateClipEnd, TGpRenderItem.CreateOpacityEnd]);
  Canvas := TGpRendererSoft.Render(List, 52, 44, Transparent);
  Check((Canvas.Pixel(EdgeX - 1, EdgeY) = Transparent) and
    (Canvas.Pixel(EdgeX, EdgeY) = TGpRgba.Create(255, 0, 0, 64)),
    'C2.1b overlapping GDI glyphs resolve their shared fractional clip before group opacity');
end;

procedure TestClippedRasterImage;
begin
  var Image := TGpRenderItem.CreateImage(TGpRectF.Create(0, 0, 0.5, 2), '',
    TNetEncoding.Base64.DecodeStringToBytes(GreenPng), 'fill');
  Image.HasTransform := True;
  Image.Transform := TGpMatrix.Translation(1.625, 0);
  var List := TGpDisplayList.FromItems([TGpRenderItem.CreateOpacityGroup(0.5),
    Clip(1.5, 0, 0.5, 2), Image, TGpRenderItem.CreateClipEnd, TGpRenderItem.CreateOpacityEnd]);
  var Canvas := TGpRendererSoft.Render(List, 3, 2, Transparent);
  Check((Canvas.Pixel(1, 0) = TGpRgba.Create(0, 255, 0, 64)) and (Canvas.Pixel(2, 0) = Transparent),
    'C2.1b an isolated transformed image can paint surviving samples even when its pixel center misses');
end;

procedure TestBordersAndControls;
begin
  var Border := TGpRenderItem.CreateBorder(gpBoxBlock, TGpRectF.Create(-1, 2, 21, 9), 'div', '',
    [2, 3, 1, 4], ['red', 'green', 'blue', 'black'], ['solid', 'solid', 'solid', 'solid']);
  var Selection := TGpRenderItem.CreateSelection(TGpRectF.Create(7, 6, 8, 3), '#80b0ff80');
  var Caret := TGpRenderItem.CreateCaret(TGpRectF.Create(14, 6, 1, 3), 'currentcolor');
  var Scrollbar := TGpRenderItem.CreateScrollbar(TGpRectF.Create(19, 0, 4, 12),
    TGpRectF.Create(19, 4, 4, 4), 'v', '', '');
  var List := TGpDisplayList.FromItems([Border, Selection, Caret, Scrollbar]);
  var Scene := CaptureScene('C2 border and control paint', List, 24, 13, Transparent);
  Check(Scene.DrawCount = 8, 'C2 border sides, selection, caret, track and thumb retain order');
  var Pixels := CheckPaintReplay('C2 border and control paint', Scene, List);
  Check((Pixels[6 * 24 + 8] = TGpRgba.Create(64, 88, 128, 128)) and
    (Pixels[7 * 24 + 14] = TGpRgba.Create(0, 0, 0)) and
    (Pixels[3 * 24 + 20] = TGpRgba.Create(240, 240, 240)) and
    (Pixels[5 * 24 + 20] = TGpRgba.Create(160, 160, 160)), 'C2 selection, caret and scrollbar defaults');
  Border.BorderStyles[0] := 'dashed';
  CheckSceneIssue('C2 patterned border fallback', [Border], gpSceneUnsupportedItem, 0, gpRenderBorder, True);
  Border.BorderStyles[0] := 'double';
  Border.BorderWidths[0] := 3;
  List := TGpDisplayList.FromItems([Border]);
  Scene := CaptureScene('C2 double border', List, 22, 12, Transparent);
  Pixels := CheckPaintReplay('C2 double border', Scene, List);
  Check((Pixels[2 * 22 + 12] = TGpRgba.Create(255, 0, 0)) and
    (Pixels[3 * 22 + 12] = Transparent) and (Pixels[4 * 22 + 12] = TGpRgba.Create(255, 0, 0)),
    'C2 double border leaves a gap between the strokes');
  Border.BorderStyles[0] := 'solid';
  Border.CornerRadius := [2, 2, 0, 0, 0, 0, 0, 0];
  CheckSceneIssue('C2 rounded border fallback', [Border], gpSceneUnsupportedRadius, 0, gpRenderBorder, True);
end;

procedure TestBrowserGradient;
begin
  var Browser := TGpBrowser.Create(nil, 36, 24);
  try
    Check(Browser.LoadHTML('<body style="margin:0"><svg width="34" height="12">' +
      '<defs><linearGradient id="ink"><stop offset=".2" stop-color="red"/>' +
      '<stop offset=".8" stop-color="blue" stop-opacity=".5"/></linearGradient></defs>' +
      '<rect x="3" y="1" width="30" height="10" fill="url(#ink)"/></svg>'), 'C2 load gradient page');
    var List := Browser.BuildDisplayList;
    var Captured := TGpRenderScene.Capture(List, 36, 24, Transparent);
    if Captured.IsError then
    begin
      var Item := List.Item(Captured.Error.ItemIndex);
      var G := Item.SvgFillGradient;
      var Detail := Format('kind=%d tag=%s stops=%d spread=%s transform=%d clips=%d contours=%d points=%d fill opacity=%g stroke width=%g',
        [Ord(Item.Kind), Item.Tag, Length(G.Stops), G.Spread, Ord(Item.HasTransform), Length(Item.SvgClips),
        Length(Item.SvgContours), Length(Item.Points), Item.SvgFillOpacity, Item.SvgStrokeWidth]);
      Check(False, 'C2 browser gradient capture: ' + Detail + sLineBreak + TGpRender.Dump(List));
    end;
    var Scene := Captured.Value;
    Check((Scene.DrawCount = 1) and Scene.DrawAt(0).HasGradient, 'C2 captured browser gradient stops');
    var Pixels := CheckPaintReplay('C2 browser SVG gradient', Scene, List);
    Check((Pixels[6 * 36 + 3] = TGpRgba.Create(255, 0, 0)) and
      (Pixels[6 * 36 + 32] = TGpRgba.Create(0, 0, 128, 128)) and
      (Pixels[6 * 36 + 16].R > 0) and (Pixels[6 * 36 + 16].B > 0),
      'C2 gradient pads the end stops and interpolates across the tile edge');
    for var Item in List.Items do
      if Item.Kind = gpRenderSvgShape then
      begin
        var Radial := Item;
        Radial.SvgFillGradient.Radial := True;
        CheckSceneIssue('C2 radial gradient fallback', [Radial], gpSceneUnsupportedItem, 0, gpRenderSvgShape, True);
      end;
  finally
    Browser.Free;
  end;
end;

procedure TestSampledImages;
begin
  var OddBytes := TNetEncoding.Base64.DecodeStringToBytes(OddWidthPng);
  var GreenBytes := TNetEncoding.Base64.DecodeStringToBytes(GreenPng);
  var Image := TGpRenderItem.CreateImage(TGpRectF.Create(12, 0, 6, 4), '', OddBytes, 'fill');
  var Green := TGpRenderItem.CreateImage(TGpRectF.Create(18, 0, 3, 4), '', GreenBytes, 'fill');
  var List := TGpDisplayList.FromItems([Image, Green, Fill('#00000080', 12, 3, 6, 1)]);
  var Scene := CaptureScene('C1 adjacent atlas entries', List, 21, 4, Transparent);
  var Pixels := CheckPaintReplay('C1 adjacent atlas entries', Scene, List);
  Check((Scene.ImageCount = 2) and (Scene.ImageAt(0).Width = 3) and
    (Scene.ImageAt(0).Height = 2), 'C1 three texels per row without padding');
  var Atlas := BuildBatch('C1 atlas', Scene).CopyBuffer(gpTileAtlas);
  CheckBytes(Atlas, [255,0,0,255, 0,0,255,0, 0,0,0,0,
    255,255,0,255, 0,0,255,0, 255,255,255,255, 0,255,0,255], 'C1 packed adjacent RGBA slots');
  Check((Pixels[13] = TGpRgba.Create(191, 0, 0, 191)) and (Pixels[17] = Transparent) and
    (Pixels[18] = TGpRgba.Create(0, 255, 0)) and
    (Pixels[2 * 21 + 17] = TGpRgba.Create(191, 191, 191, 191)),
    'C1 premultiplied filtering and independent right/bottom edges');
  var Copied := Scene.ImageAt(0).CopyBytes;
  Copied[0] := 0;
  Check(BuildBatch('C1 copied atlas', Scene).CopyBuffer(gpTileAtlas)[0] = 255,
    'C1 exported bytes cannot change a snapshot');
  var Limits := GpDefaultTileLimits;
  Limits.MaxBatchBytes := 32 + 3 * 80 + 2 * 8 + 5 * 8 + Length(Atlas) - 1;
  var Limited := TGpTileBatch.Build(Scene, Limits);
  Check(Limited.IsError and (Limited.Error = gpTileBufferLimit), 'C1 atlas consumes batch budget');

  Image.Rect := TGpRectF.Create(13, 0, 4, 4);
  Image.ObjectFit := 'cover';
  Image.ObjectPosition := 'right top';
  List := TGpDisplayList.FromItems([Clip(14, 0, 3, 4), Image, TGpRenderItem.CreateClipEnd]);
  Scene := CaptureScene('C1 cover crop', List, 17, 4, Transparent);
  Pixels := CheckPaintReplay('C1 cover crop', Scene, List);
  Check((Pixels[13] = Transparent) and (Pixels[14] = Transparent) and
    (Pixels[3 * 17 + 15] = TGpRgba.Create(191, 191, 191, 191)) and
    (Pixels[3 * 17 + 16] = TGpRgba.Create(255, 255, 255)), 'C1 clipped right-aligned cover mapping');

  Image.Rect := TGpRectF.Create(0, 0, 12, 4);
  Image.ObjectFit := 'contain';
  List := TGpDisplayList.FromItems([Image]);
  Pixels := CheckPaintReplay('C1 contain', CaptureScene('C1 contain', List, 12, 4, Transparent), List);
  Check((Pixels[5] = Transparent) and (Pixels[6] = TGpRgba.Create(255, 0, 0)), 'C1 contain letterboxes');
  for var Fit in TArray<string>.Create('none', 'scale-down') do
  begin
    Image.ObjectFit := Fit;
    Image.ObjectPosition := 'right 2px bottom 1px';
    List := TGpDisplayList.FromItems([Image]);
    Pixels := CheckPaintReplay('C1 ' + Fit, CaptureScene(Fit, List, 12, 4, Transparent), List);
    Check((Pixels[7] = Transparent) and (Pixels[12 + 7] = TGpRgba.Create(255, 0, 0)),
      'C1 ' + Fit + ' uses natural size and edge-relative position');
  end;

  Image.HasTransform := True;
  CheckSceneIssue('C1 transformed raster fallback', [Image], gpSceneUnsupportedTransform, 0, gpRenderImage, True);
  Image.HasTransform := False;
  Image.CornerRadius := [1, 1, 1, 1, 1, 1, 1, 1];
  CheckSceneIssue('C1 rounded raster fallback', [Image], gpSceneUnsupportedRadius, 0, gpRenderImage, True);
end;

procedure TestBrowserImageReplacement;
const
  Url = 'about:blank#photo.png'; // Installed directly in the document; no resource fetch.
begin
  var Browser := TGpBrowser.Create(nil, 8, 4);
  try
    Check(Browser.LoadHTML('<body style="margin:0;font-size:0">' +
      '<img src="' + Url + '" style="width:3px;height:2px;vertical-align:top">' +
      '<img src="' + Url + '" style="width:3px;height:2px;vertical-align:top">'), 'C1 load browser images');
    var Bytes := TNetEncoding.Base64.DecodeStringToBytes(OddWidthPng);
    Browser.Document.StoreImageResource(Url, Bytes);
    Bytes[0] := 0;
    var List := Browser.BuildDisplayList;
    var Original := CaptureScene('C1 browser original', List, 8, 4, Transparent);
    var OriginalPixels := CheckPaintReplay('C1 browser original', Original, List);
    Check(Original.ImageCount = 1, 'C1 two draws share one resource generation');
    var Version := Original.ImageAt(0).Version;
    Check((Version.Id <> 0) and (Version.Generation <> 0), 'C1 browser capture has resource version');
    var ReadBack: TGpImageResourceVersion;
    Check(Browser.Document.TryGetImageResource(Url, Bytes, ReadBack), 'C1 resource lookup');
    Browser.Document.StoreImageResource(Url, Bytes);
    Check(Browser.Document.TryGetImageResource(Url, Bytes, ReadBack) and
      (ReadBack.Generation = Version.Generation), 'C1 identical bytes keep generation');
    Bytes[0] := 0;

    Bytes := TNetEncoding.Base64.DecodeStringToBytes(GreenPng);
    Browser.Document.StoreImageResource(Url, Bytes);
    List := Browser.BuildDisplayList;
    var Replaced := CaptureScene('C1 browser replacement', List, 8, 4, Transparent);
    var ReplacementPixels := CheckPaintReplay('C1 browser replacement', Replaced, List);
    Check(Replaced.ImageCount = 1, 'C1 replacement is shared');
    var Replacement := Replaced.ImageAt(0).Version;
    Check((Replacement.Id = Version.Id) and (Replacement.Generation > Version.Generation),
      'C1 same URL keeps identity and changes generation');
    Check((OriginalPixels[1] = Transparent) and (ReplacementPixels[1] = TGpRgba.Create(0, 255, 0)),
      'C1 replacement repaints at the same URL');
    Check(BuildBatch('C1 original after replacement', Original).Replay.Value[1] = Transparent,
      'C1 older captured frame keeps its pixels');

    Browser.Document.StoreImageResource(Url, [137, 80, 78, 71]);
    List := Browser.BuildDisplayList;
    var Scene := CaptureScene('C1 browser decode failure', List, 8, 4, Transparent);
    var FailedPixels := CheckPaintReplay('C1 browser decode failure', Scene, List);
    Check((Scene.ImageCount = 0) and (Scene.DrawCount = 0), 'C1 failed decoder adds no atlas entry');
    for var Pixel in FailedPixels do
      Check(Pixel = Transparent, 'C1 failed resource paints no stale pixels');
  finally
    Browser.Free;
  end;
end;

procedure CheckWgpuSoftwareReplay;
begin
  var Canvas := TGpRendererSoft.Render(
    TGpDisplayList.FromItems([Fill('red', 0, 0, 1, 1)]), 2, 1, Transparent);
  Check((Canvas.Pixel(0, 0) = TGpRgba.Create(255, 0, 0)) and
    (Canvas.Pixel(1, 0) = Transparent), 'software paint remains usable after wgpu failure');
end;

type
  TMaskTestFace = class(TInterfacedObject, IGpPositionedFontFace, IGpGlyphMaskFace)
    Monochrome: Boolean;
    function CollectionIndex: UInt32;
    function CanUseGrayscaleMasks: Boolean;
  end;

function TMaskTestFace.CollectionIndex: UInt32;
begin
  Result := 0;
end;

function TMaskTestFace.CanUseGrayscaleMasks: Boolean;
begin
  Result := Monochrome;
end;

function MaskItem(AMonochrome: Boolean; AX: Double = 15.25): TGpRenderItem;
begin
  var Face := TMaskTestFace.Create;
  Face.Monochrome := AMonochrome;
  Result := TGpRenderItem.CreateSvgShape(TGpRectF.Create(AX, 2.25, 4, 4), 'text',
    'red', 'none', [TGpPointF.Create(AX, 2.25), TGpPointF.Create(AX + 4, 2.25),
      TGpPointF.Create(AX + 4, 6.25), TGpPointF.Create(AX, 6.25)]);
  Result.SvgContours := [0];
  Result.PositionedRun.Face := Face;
  Result.PositionedRun.SizePx := 12;
  SetLength(Result.PositionedRun.Glyphs, 1);
  Result.PositionedRun.Glyphs[0].Id := 1;
  Result.TextOrigin := TGpPointF.Create(AX, 2.25);
  Result.GlyphOrigins := [TGpPointF.Create(0, 0)];
  SetLength(Result.GlyphOutlines, 1, 1);
  SetLength(Result.GlyphOutlines[0][0].Segments, 3);
  Result.GlyphOutlines[0][0].Segments[0].Finish := TGpPointF.Create(4, 0);
  Result.GlyphOutlines[0][0].Segments[1].Finish := TGpPointF.Create(4, 4);
  Result.GlyphOutlines[0][0].Segments[2].Finish := TGpPointF.Create(0, 4);
end;

function CaptureMask(const AItem: TGpRenderItem; AAtlas: TGpGlyphAtlas; AScale: Double = 1):
  TGpResult<TGpRenderScene, TGpSceneDiagnostic>;
begin
  Result := TGpRenderScene.Capture(TGpDisplayList.FromItems([
    Fill('blue', 0, 0, 40, 24), AItem]), 40, 24, Transparent, AAtlas, AScale);
end;

procedure TestDecorations;
begin
  var Item := TGpRenderItem.CreateText(TGpRectF.Create(1, 2, 20, 14), '', 'red', 12, '',
    400, '', '', nil, nil, ['underline', 'line-through', 'overline'], '#0000ff80', 'double', 1, 2);
  Item.HasBaseline := True;
  Item.BaselineOffset := 8;
  Item.PositionedRun := MaskItem(True).PositionedRun;
  Item.PositionedRun.Metrics.Ascent := 8;
  var List := TGpDisplayList.FromItems([Item]);
  var Scene := CaptureScene('C2 positioned decorations', List, 22, 16, Transparent);
  Check(Scene.DrawCount = 6, 'C2 double rules for all three decoration positions');
  var Pixels := CheckPaintReplay('C2 positioned decorations', Scene, List);
  Check((Pixels[2 * 22 + 16] = TGpRgba.Create(0, 0, 128, 128)) and
    (Pixels[3 * 22 + 16] = Transparent) and (Pixels[14 * 22 + 16] = TGpRgba.Create(0, 0, 128, 128)),
    'C2 decoration baseline and thickness');
  Item.DecorationLines := ['underline'];
  for var Style in TArray<string>.Create('solid', 'dotted', 'dashed') do
  begin
    var Name := 'C2 ' + Style + ' decoration';
    Item.DecorationStyle := Style;
    List := TGpDisplayList.FromItems([Item]);
    Scene := CaptureScene(Name, List, 22, 16, Transparent);
    Pixels := CheckPaintReplay(Name, Scene, List);
    Check(Pixels[12 * 22 + 1] = TGpRgba.Create(0, 0, 128, 128), Name + ' starts at the text edge');
    if Style = 'dashed' then Check(Pixels[12 * 22 + 4] = Transparent, Name + ' gap');
    if Style = 'dotted' then Check(Pixels[12 * 22 + 2] = Transparent, Name + ' gap');
  end;
  Item.DecorationStyle := 'wavy';
  CheckSceneIssue('C2 wavy decoration fallback', [Item], gpSceneUnsupportedItem, 0, gpRenderText, True);
end;

procedure TestGlyphAtlas;
begin
  var Atlas := TGpGlyphAtlas.Create(16, 2);
  try
    var Item := MaskItem(True);
    var Captured := CaptureMask(Item, Atlas);
    Check(Captured.IsOk, 'capture fractional glyph');
    var Scene := Captured.Value;
    Check((Scene.DrawCount = 2) and (Scene.PageCount = 1), 'ordered fill and mask');
    var Draw := Scene.DrawAt(1);
    Check((Draw.Bounds.Left = 15) and (Draw.Bounds.Width = 5), 'fractional glyph bounds');
    var Page := Scene.PageAt(0);
    var Pixels := Page.CopyPixels;
    Check((Pixels[(Draw.MaskY - 1) * 16 + Draw.MaskX] = 0) and
      (Pixels[Draw.MaskY * 16 + Draw.MaskX - 1] = 0) and
      (Pixels[Draw.MaskY * 16 + Draw.MaskX] = 143), 'zero padding and 4x4 coverage');
    Pixels[Draw.MaskY * 16 + Draw.MaskX] := 0;
    var Replay := BuildBatch('fractional glyph', Scene).Replay;
    Check(Replay.IsOk, 'fractional glyph scalar replay');
    var Colors := Replay.Value;
    Check((Colors[2 * 40 + 15] = TGpRgba.Create(143, 0, 112)) and
      (Colors[3 * 40 + 16] = TGpRgba.Create(255, 0, 0)), 'mask samples across tile boundary');
    var RepeatCapture := CaptureMask(Item, Atlas);
    Check(RepeatCapture.IsOk and (RepeatCapture.Value.PageAt(0) = Page), 'unchanged glyph reuses page');
    var Zoom := CaptureMask(Item, Atlas, 2);
    Check(Zoom.IsOk and (Zoom.Value.PageAt(0) <> Page) and
      (Zoom.Value.DrawAt(1).Bounds.Width = 9), 'zoom uses larger coverage and a new slot');
    var Replacement := CaptureMask(MaskItem(True), Atlas);
    Check(Replacement.IsError and (Replacement.Error.Code = gpSceneGlyphAtlasLimit),
      'live captures pin both generations during font replacement');
    var Color := CaptureMask(MaskItem(False), Atlas);
    Check(Color.IsError and (Color.Error.Code = gpSceneUnsupportedColorGlyph) and
      Color.Error.RequiresSoftwareFallback, 'color font requests whole-frame fallback');
  finally
    Atlas.Free;
  end;
end;

procedure TestMultiPageGlyphClip;
begin
  var Atlas := TGpGlyphAtlas.Create(16, 2);
  try
    var List := TGpDisplayList.FromItems([MaskItem(True, 2.25), Clip(13, 0, 7, 12),
      MaskItem(True, 11.25), TGpRenderItem.CreateClipEnd]);
    var Captured := TGpRenderScene.Capture(List, 40, 24, Transparent, Atlas, 2);
    Check(Captured.IsOk, 'capture two zoomed glyphs and a device-aligned clip');
    var Scene := Captured.Value;
    Check((Scene.PageCount = 2) and (Scene.DrawAt(1).MaskX = 5), 'second page with clipped mask offset');
    var Replay := BuildBatch('clipped multiple pages', Scene).Replay;
    Check(Replay.IsOk, 'replay multiple atlas pages');
    var Pixels := Replay.Value;
    Check((Pixels[6 * 40 + 5] = TGpRgba.Create(255, 0, 0)) and
      (Pixels[6 * 40 + 25] = Transparent) and
      (Pixels[6 * 40 + 26] = TGpRgba.Create(255, 0, 0)) and
      (Pixels[6 * 40 + 30] = TGpRgba.Create(128, 0, 0, 128)),
      'page base and clipping preserve atlas samples');
  finally
    Atlas.Free;
  end;
end;

procedure TestJointGlyphClips;
begin
  var Atlas := TGpGlyphAtlas.Create(32, 2);
  try
    var Glyph := MaskItem(True);
    var Axis := Clip(15, 0, 0.25, 12);
    var List := TGpDisplayList.FromItems([Axis, Glyph, TGpRenderItem.CreateClipEnd]);
    var Captured := TGpRenderScene.Capture(List, 32, 12, Transparent, Atlas);
    Check(Captured.IsOk, 'C2.1 fractional glyph clip capture');
    var Pixels := CheckPaintReplay('C2.1 disjoint glyph and clip samples', Captured.Value, List);
    Check(Pixels[3 * 32 + 15] = Transparent, 'C2.1 disjoint sample sets do not multiply coverage');

    var Rounded := Clip(14.75, 2.0, 3.8, 4);
    Rounded.CornerRadius := [2, 2, 0, 0, 0, 0, 0, 0];
    Rounded.HasTransform := True;
    Rounded.Transform.C := 0.25;
    List := TGpDisplayList.FromItems([Rounded, Glyph, TGpRenderItem.CreateClipEnd]);
    Captured := TGpRenderScene.Capture(List, 32, 12, Transparent, Atlas);
    Check(Captured.IsOk and (Captured.Value.DrawAt(0).Clip <> 0), 'C2.1 rounded glyph clip capture');
    Pixels := CheckPaintReplay('C2.1 affine rounded glyph clip', Captured.Value, List);
    Check((Pixels[2 * 32 + 15] = TGpRgba.Create(16, 0, 0, 16)) and
      (Pixels[4 * 32 + 18] = TGpRgba.Create(255, 0, 0)),
      'C2.1 rounded glyph clip retains one joint corner sample and full interior ink');
  finally
    Atlas.Free;
  end;
end;

procedure CheckWgpuGlyphAtlas(AAdapter: IGpWgpuAdapter; const AShader: UTF8String);
var
  Generation: UInt64;
  Expected: TArray<TGpRgba>;

  function StartGlyphJob(AAtlas: TGpGlyphAtlas): TGpWgpuReadback;
  begin
    var Image := TGpRenderItem.CreateImage(TGpRectF.Create(4, 3, 3, 4), '',
      TNetEncoding.Base64.DecodeStringToBytes(GreenPng), 'fill');
    var Captured := TGpRenderScene.Capture(TGpDisplayList.FromItems([
      Fill('blue', 0, 0, 40, 24), MaskItem(True), Image]), 40, 24, Transparent, AAtlas);
    Check(Captured.IsOk, 'native glyph and image capture');
    var Scene := Captured.Value;
    Check((Scene.PageCount = 1) and (Scene.ImageCount = 1), 'C1 shared glyph/image binding');
    Generation := Scene.PageAt(0).Generation;
    var Replay := BuildBatch('native glyph', Scene).Replay;
    Check(Replay.IsOk, 'native glyph scalar replay');
    Expected := Replay.Value;
    Check(Expected[3 * 40 + 4] = TGpRgba.Create(0, 255, 0), 'C1 image after the glyph page and draw');
    var Started := TGpWgpuReadback.StartRectangles(AAdapter, Scene, AShader);
    if Started.IsError then Check(False, 'native glyph start: ' + Started.Error.Message);
    Result := Started.Value;
  end;

begin
  var Atlas := TGpGlyphAtlas.Create(16, 1);
  try
    var Job := StartGlyphJob(Atlas);
    try
      var Rejected := CaptureMask(MaskItem(True), Atlas);
      Check(Rejected.IsError and (Rejected.Error.Code = gpSceneGlyphAtlasLimit),
        'pending GPU job pins the atlas generation');
      var Completed := Job.Finish;
      if Completed.IsError then Check(False, 'native glyph finish: ' + Completed.Error.Message);
      var Actual := Completed.Value;
      var MaxDelta := 0;
      for var Y := 0 to Actual.Height - 1 do
        for var X := 0 to Actual.Width - 1 do
        begin
          var Offset := Y * Actual.RowPitch + X * 4;
          var Pixel := TGpRgba.Create(Actual.Bytes[Offset], Actual.Bytes[Offset + 1],
            Actual.Bytes[Offset + 2], Actual.Bytes[Offset + 3]);
          MaxDelta := Max(MaxDelta, ChannelDelta(Pixel, Expected[Y * Actual.Width + X]));
        end;
      Check(MaxDelta <= 1, 'native and CPU coverage differ by at most one channel value');
      Writeln('WGPU B4/C1 tile shader v', GpTileWireVersion, ': mixed atlas max scalar delta=', MaxDelta);
    finally
      Job.Free;
    end;
    var Captured := CaptureMask(MaskItem(True), Atlas);
    Check(Captured.IsOk and (Captured.Value.PageAt(0).Generation > Generation),
      'font replacement evicts the retired generation');
  finally
    Atlas.Free;
  end;
end;

procedure CheckWgpuTiles(AAdapter: IGpWgpuAdapter);
const
  ShaderPath = '..\..\src\Gp.RendererWgpu\shaders\rectangles.wgsl';
begin
  var Shader := UTF8Encode(TFile.ReadAllText(ShaderPath, TEncoding.UTF8));
  CheckWgpuGlyphAtlas(AAdapter, Shader);
  if FileExists(ExtractFilePath(ParamStr(0)) + 'harfbuzz.dll') or
    (GetEnvironmentVariable('GP_WGPU_REQUIRE_HARFBUZZ') = '1') then
  begin
    var Browser := TGpBrowser.Create(nil, 80, 32);
    var Atlas := TGpGlyphAtlas.Create;
    try
      Check(Browser.TextShaping = gpTextHarfBuzz, Browser.TextShapingFallbackReason);
      Check(Browser.LoadHTML('<style>body{margin:0;font:16px Arial}' +
        'span{text-decoration-line:underline;text-decoration-color:#008000}</style>' +
        '<span id="text">H</span>'), 'load HarfBuzz browser glyph and decoration fixture');
      var Element := Browser.Document.GetElementById('text');
      var Width := Browser.Viewport.BoundingRectFor(Element).Width;
      var List := Browser.BuildDisplayList;
      var Captured := TGpRenderScene.Capture(List, 80, 32, Transparent, Atlas);
      if Captured.IsError then
        Check(False, Format('browser glyph capture: issue %d at item %d',
          [Ord(Captured.Error.Code), Captured.Error.ItemIndex]));
      var Scene := Captured.Value;
      Check(Scene.PageCount > 0, 'browser outlines reach the glyph atlas');
      var Decoration := False;
      for var I := 0 to Scene.DrawCount - 1 do
        if Scene.DrawAt(I).Color = TGpRgba.Create(0, 128, 0) then Decoration := True;
      Check(Decoration, 'C2 browser underline reaches the tiled scene');
      AddTileFixture('C2 browser positioned underline', Scene, 1, False);
      var Rejected := TGpWgpuReadback.StartRectangles(AAdapter, Scene, 'invalid wgsl');
      if Rejected.IsOk then Rejected.Value.Free;
      Check(Rejected.IsError, 'force GPU failure with a shaped frame');
      var Software := TGpRendererSoft.Render(List, 80, 32, Transparent);
      var Painted := False;
      for var Y := 0 to Software.Height - 1 do
        for var X := 0 to Software.Width - 1 do
          if Software.Pixel(X, Y).A <> 0 then Painted := True;
      Check(Painted and (Width > 0) and (Browser.Viewport.BoundingRectFor(Element).Width = Width),
        'software preserves browser paint and measured width after GPU failure');
      Writeln('WGPU B4: captured browser HarfBuzz glyph; forced GPU failure preserves width');
    finally
      Atlas.Free;
      Browser.Free;
    end;
  end
  else
    Writeln('SKIP B4 browser HarfBuzz fixture: no application harfbuzz.dll');
  var Narrow := CaptureScene('sub-f32 rectangle',
    TGpDisplayList.FromItems([Fill('red', 16.75, 0, 0.00000001, 1)]), 17, 1, Transparent);
  var Rejected := TGpWgpuReadback.StartRectangles(AAdapter, Narrow, Shader);
  if Rejected.IsOk then Rejected.Value.Free;
  Check(Rejected.IsError and (Rejected.Error.Code = gpWgpuInvalidTarget),
    'unrepresentable tile bounds reject the GPU job');
  CheckWgpuSoftwareReplay;

  var MaxScalar := 0;
  var MaxSoft := 0;
  var Differences := 0;
  var ImageScenes := 0;
  var MaxImageDelta := 0;
  var PaintScenes := 0;
  var MaxPaintDelta := 0;
  var ClipScenes := 0;
  var MaxClipDelta := 0;
  var MaxClipSoftwareDelta := 0;
  var ForwardPixel := Transparent;
  var ReversePixel := Transparent;
  for var Fixture in TileFixtures do
  begin
    var Name := Fixture.Name;
    var IsImage := Name.StartsWith('C1 ');
    var IsPaint := Name.StartsWith('C2 ');
    var IsClip := Name.StartsWith('C2.1 ') or Name.StartsWith('C2.1a ') or Name.StartsWith('C2.1b ');
    if IsImage then Inc(ImageScenes);
    if IsPaint then Inc(PaintScenes);
    if IsClip then Inc(ClipScenes);
    var Scene := Fixture.Scene;
    var Batch := BuildBatch(Name, Scene);
    var Replay := Batch.Replay;
    Check(Replay.IsOk, Name + ' scalar replay for GPU');
    var Scalar := Replay.Value;
    var Soft := Fixture.Software;
    if Fixture.CompareSoftware and (Soft.Width = 0) then Soft := ReplayScene(Scene);
    var Measure := not Name.StartsWith('seeded');
    var Started := TGpWgpuReadback.StartRectangles(AAdapter, Scene, Shader, Measure);
    if Started.IsError then Check(False, Name + ' start: ' + Started.Error.Message);
    var Job := Started.Value;
    try
      var Completed := Job.Finish;
      if Completed.IsError then Check(False, Name + ' finish: ' + Completed.Error.Message);
      var Pixels := Completed.Value;
      var Stats := Job.TileStats;
      var Bytes: Cardinal := 0;
      for var Kind := Low(TGpTileBuffer) to High(TGpTileBuffer) do
        Inc(Bytes, Length(Batch.CopyBuffer(Kind)));
      Check((Stats.References = Batch.ReferenceCount) and (Stats.UploadBytes = Bytes),
        Name + ' GPU upload accounting');
      if Measure then
        Writeln(Format('WGPU A6 %s: prepare=%.1fus refs=%d bytes=%d upload=%.1fus compute=%.1fus readback=%.1fus',
          [Name, Stats.PrepareUs, Stats.References, Stats.UploadBytes, Stats.UploadUs,
           Stats.ComputeUs, Stats.ReadbackUs], TFormatSettings.Invariant));
      Check((Pixels.Width = Scene.Width) and (Pixels.Height = Scene.Height) and
        (Pixels.RowPitch = ((Scene.Width * 4 + 255) div 256) * 256) and
        (Length(Pixels.Bytes) = Pixels.RowPitch * Scene.Height), Name + ' GPU layout');
      for var Y := 0 to Scene.Height - 1 do
        for var X := 0 to Scene.Width - 1 do
        begin
          var Offset := Y * Pixels.RowPitch + 4 * X;
          var Actual := TGpRgba.Create(Pixels.Bytes[Offset], Pixels.Bytes[Offset + 1],
            Pixels.Bytes[Offset + 2], Pixels.Bytes[Offset + 3]);
          var Expected := Scalar[Y * Scene.Width + X];
          var Delta := ChannelDelta(Actual, Expected);
          if Delta > Fixture.Tolerance then
            Check(False, Format('%s GPU (%d,%d): scalar %s, GPU %s',
              [Name, X, Y, RgbaText(Expected), RgbaText(Actual)]));
          MaxScalar := Max(MaxScalar, Delta);
          if IsImage then MaxImageDelta := Max(MaxImageDelta, Delta);
          if IsPaint then MaxPaintDelta := Max(MaxPaintDelta, Delta);
          if IsClip then MaxClipDelta := Max(MaxClipDelta, Delta);
          if Fixture.CompareSoftware then
          begin
            var Software := Premultiply(Soft.Pixel(X, Y));
            Delta := ChannelDelta(Actual, Software);
            if IsClip then
            begin
              MaxClipSoftwareDelta := Max(MaxClipSoftwareDelta, Delta);
              Check(Delta <= 1, Format('%s GPU/software at (%d,%d)', [Name, X, Y]));
            end;
            if Delta > 0 then Inc(Differences);
            if Delta > MaxSoft then
            begin
              MaxSoft := Delta;
              Writeln(Format('WGPU A6 %s (%d,%d): software %s scalar %s GPU %s',
                [Name, X, Y, RgbaText(Software), RgbaText(Expected), RgbaText(Actual)]));
            end;
          end;
          if Offset = 0 then
          begin
            if Name = 'overlap 33x33' then ForwardPixel := Actual;
            if Name = 'overlap 33x33 reversed' then ReversePixel := Actual;
          end;
        end;
    finally
      Job.Free;
    end;
  end;
  Check((ForwardPixel.B > ForwardPixel.R) and (ReversePixel.R > ReversePixel.B),
    'reversing draw order changes the dominant channel');
  Writeln(Format('WGPU A6 %d scenes: max scalar delta=%d, software differences=%d pixels, max delta=%d',
    [Length(TileFixtures), MaxScalar, Differences, MaxSoft]));
  Writeln(Format('WGPU C1 %d scenes: max scalar delta=%d', [ImageScenes, MaxImageDelta]));
  Writeln(Format('WGPU C2 %d scenes: max scalar delta=%d', [PaintScenes, MaxPaintDelta]));
  Writeln(Format('WGPU C2.1/C2.1a/C2.1b %d scenes: max scalar delta=%d, max software delta=%d',
    [ClipScenes, MaxClipDelta, MaxClipSoftwareDelta]));
end;

begin
  ReportMemoryLeaksOnShutdown := True;
  try
    TestBrowser;
    TestClear;
    TestFractionalEdges;
    TestNegativeOrigin;
    TestEmptyClips;
    TestOverlap(1, 1);
    TestOverlap(15, 17);
    TestOverlap(16, 16);
    TestOverlap(17, 15);
    TestOverlap(33, 33);
    TestOverlap(33, 33, True);
    TestSnapshotOwnership;
    TestClipBounds;
    TestSceneDiagnostics;
    TestPaintCoverage;
    TestSeededTiles;
    TestTileWire;
    TestTileLimits;
    TestFractionalClipCoverage;
    TestSampledImages;
    TestBrowserImageReplacement;
    TestAffinePaint;
    TestNestedTransformedClips;
    TestRebasedClips;
    TestLargeTargetSubpixels;
    TestIsolatedClipSamples;
    TestNestedEffectPrecision;
    TestClippedRasterText;
    TestClippedRasterImage;
    TestBordersAndControls;
    TestBrowserGradient;
    TestDecorations;
    TestGlyphAtlas;
    TestMultiPageGlyphClip;
    TestJointGlyphClips;
    CheckWgpu(CheckWgpuSoftwareReplay, CheckWgpuTiles);
    Writeln('GpRenderTilesTests PASS');
  except
    on E: Exception do
    begin
      Writeln('FAIL ', E.Message);
      ExitCode := 1;
    end;
  end;
  if ExitCode <> 0 then
    Halt(1);
end.
