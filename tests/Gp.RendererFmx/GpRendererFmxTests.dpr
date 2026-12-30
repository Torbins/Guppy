{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpRendererFmxTests;

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

uses
  System.SysUtils,
  Gp.Color in '..\..\src\Gp.Base\Gp.Color.pas',
  System.UITypes,
  FMX.Types,
  FMX.Graphics,
  FMX.Forms, FMX.Skia, FMX.Skia.Canvas, FMX.Canvas.D2D,
  Gp.Svg.Skia in '..\..\src\Gp.RendererSoft\Gp.Svg.Skia.pas',
  Gp.RendererFmx in '..\..\src\Gp.RendererSoft\Gp.RendererFmx.pas',
  Gp.SinkParity in '..\Gp.Render\Gp.SinkParity.pas',
  Gp.Svg.Raster in '..\..\src\Gp.RendererSoft\Gp.Svg.Raster.pas',
  Gp.Svg.FilterRaster in '..\..\src\Gp.RendererSoft\Gp.Svg.FilterRaster.pas',
  Gp.Svg.EffectRaster in '..\..\src\Gp.RendererSoft\Gp.Svg.EffectRaster.pas',
  Gp.RendererSoft in '..\..\src\Gp.RendererSoft\Gp.RendererSoft.pas',
  Gp.Svg.Paint in '..\..\src\Gp.Render\Gp.Svg.Paint.pas',
  Gp.Svg.Filter in '..\..\src\Gp.Render\Gp.Svg.Filter.pas',
  Gp.Render in '..\..\src\Gp.Render\Gp.Render.pas',
  Gp.Svg.Geometry in '..\..\src\Gp.Layout\Gp.Svg.Geometry.pas',
  Gp.Svg.BoxGeometry in '..\..\src\Gp.Layout\Gp.Svg.BoxGeometry.pas',
  Gp.Svg.Text in '..\..\src\Gp.Layout\Gp.Svg.Text.pas',
  Gp.Svg.Layout in '..\..\src\Gp.Layout\Gp.Svg.Layout.pas',
  Gp.Svg.Clip in '..\..\src\Gp.Layout\Gp.Svg.Clip.pas',
  Gp.Layout in '..\..\src\Gp.Layout\Gp.Layout.pas',
  Gp.Text in '..\..\src\Gp.Text\Gp.Text.pas',
  Gp.Style in '..\..\src\Gp.Style\Gp.Style.pas',
  Gp.Css in '..\..\src\Gp.Css\Gp.Css.pas',
  Gp.Cssom in '..\..\src\Gp.Css\Gp.Cssom.pas',
  Gp.CssTypedOM in '..\..\src\Gp.Css\Gp.CssTypedOM.pas',
  Gp.Task in '..\..\src\Gp.Base\Gp.Task.pas',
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
  Gp.Types in '..\..\src\Gp.Base\Gp.Types.pas',
  Gp.TextEncoding in '..\..\src\Gp.Base\Gp.TextEncoding.pas',
  Gp.Idna in '..\..\src\Gp.Base\Gp.Idna.pas',
  Gp.IdnaTables in '..\..\src\Gp.Base\Gp.IdnaTables.pas',
  Gp.Punycode in '..\..\src\Gp.Base\Gp.Punycode.pas',
  Gp.Unicode in '..\..\src\Gp.Base\Gp.Unicode.pas',
  Gp.UnicodeTables in '..\..\src\Gp.Base\Gp.UnicodeTables.pas',
  Gp.Url in '..\..\src\Gp.Url\Gp.Url.pas',
  Gp.PngImage in '..\..\src\Gp.RendererSoft\Gp.PngImage.pas',
  Gp.Utf8 in '..\..\src\Gp.Base\Gp.Utf8.pas';

procedure Check(Condition: Boolean; const Name: string);
begin
  if not Condition then begin Writeln('FAIL ', Name); Halt(1); end;
end;

function BuildBox(const AElement: TGpElement; const ASheets: TArray<TGpCssStyleSheet>): TGpBox;
var
  Styled: TGpStyledTree;
begin
  Styled := TGpStyledTree.BuildDefault(AElement, ASheets);
  try
    Result := TGpBox.BuildFrom(Styled);
  finally
    Styled.Free;
  end;
end;

// TAlphaColor packs $AARRGGBB
function Red(C: TAlphaColor): Byte; begin Result := (C shr 16) and $FF; end;
function Green(C: TAlphaColor): Byte; begin Result := (C shr 8) and $FF; end;
function Blue(C: TAlphaColor): Byte; begin Result := C and $FF; end;

function PixelAt(const ABmp: FMX.Graphics.TBitmap; const X, Y: Integer): TAlphaColor;
var
  Data: TBitmapData;
begin
  if not ABmp.Map(TMapAccess.Read, Data) then Exit(0);
  try Result := Data.GetPixel(X, Y); finally ABmp.Unmap(Data); end;
end;

begin
  ReportMemoryLeaksOnShutdown := True;
  GlobalUseSkia := FindCmdLineSwitch('skia', ['-'], True);
  var CheckGpu := FindCmdLineSwitch('gpu', ['-'], True);
  GlobalUseSkiaRasterWhenAvailable := not CheckGpu;
  Application.Initialize;
  // real pipeline: CSS background -> layout -> display list -> FMX bitmap sink
  var Doc := TGpDocument.Parse('<div id="root"><div class="a">a</div></div>');
  var Sheet := TGpCss.ParseStyleSheet(
    '#root { display: block; margin: 0; padding: 0; border: 0; width: 800px; }' +
    '.a { display: block; width: 50px; height: 50px; margin: 0; padding: 0; border: 0; background-color: red; }');
  var Sheets := TArray<TGpCssStyleSheet>.Create(Sheet);
  var Box: TGpBox;
  try
    Box := BuildBox(Doc.QuerySelector('#root'), Sheets);
    TGpLayout.LayoutBlock(Box, 800, 0, 0);
    var DL := TGpRender.BuildDisplayList(Box);

    // ---- RenderToBitmap into an existing FMX bitmap ----
    var Bmp := FMX.Graphics.TBitmap.Create;
    try
      Check(TGpRendererFmx.RenderToBitmap(DL, 100, 100, TGpRgba.Create(255, 255, 255), Bmp), 'RenderToBitmap true');
      Check((Bmp.Width = 100) and (Bmp.Height = 100), 'bitmap size');
      // inside red 50x50 child at (0,0)
      Check((Red(PixelAt(Bmp, 10, 10)) = 255) and (Green(PixelAt(Bmp, 10, 10)) = 0) and (Blue(PixelAt(Bmp, 10, 10)) = 0), 'red child pixel');
      // outside child on white clear
      Check((Red(PixelAt(Bmp, 80, 80)) = 255) and (Green(PixelAt(Bmp, 80, 80)) = 255) and (Blue(PixelAt(Bmp, 80, 80)) = 255), 'white clear pixel');
    finally Bmp.Free; end;

    // ---- CreateBitmap ----
    var Created := TGpRendererFmx.CreateBitmap(DL, 100, 100, TGpRgba.Create(255, 255, 255));
    try
      Check(Created <> nil, 'CreateBitmap non-nil');
      Check((Created.Width = 100) and (Created.Height = 100), 'created size');
      Check((Red(PixelAt(Created, 10, 10)) = 255) and (Green(PixelAt(Created, 10, 10)) = 0), 'created red child pixel');
      Check(Red(PixelAt(Created, 80, 80)) = 255, 'created white clear pixel');
    finally Created.Free; end;

    // ---- empty display list -> clear color; nil bitmap -> false ----
    var EmptyBmp := TGpRendererFmx.CreateBitmap(Default(TGpDisplayList), 4, 4, TGpRgba.Create(0, 0, 0));
    try
      Check(EmptyBmp <> nil, 'empty list bitmap');
      Check((Red(PixelAt(EmptyBmp, 0, 0)) = 0) and (Green(PixelAt(EmptyBmp, 0, 0)) = 0) and (Blue(PixelAt(EmptyBmp, 0, 0)) = 0), 'empty list clear');
    finally EmptyBmp.Free; end;
    Check(not TGpRendererFmx.RenderToBitmap(Default(TGpDisplayList), 4, 4, TGpRgba.Create(0, 0, 0), nil), 'nil bitmap false');
  finally Box.Free; Sheet.Free; Doc.Free; end;

  // ---- 41.b sink parity scene (all display-list kinds from 39) ----
  var ParityList: TGpDisplayList;
  GpBuildParityList(ParityList);
  var ParityBmp := FMX.Graphics.TBitmap.Create;
  try
    Check(TGpRendererFmx.RenderToBitmap(ParityList, GP_PARITY_W, GP_PARITY_H, TGpRgba.Create(255, 255, 255), ParityBmp), 'parity RenderToBitmap true');
    GpCheckParityScene(
      function(const AX, AY: Integer): TGpRgba
      var
        Col: TAlphaColor;
      begin
        Col := PixelAt(ParityBmp, AX, AY);
        Result := TGpRgba.Create(Red(Col), Green(Col), Blue(Col), Byte((Col shr 24) and $FF));
      end,
      procedure(const ACondition: Boolean; const AName: string) begin Check(ACondition, AName); end);
  finally ParityBmp.Free; end;

  var NativeList := GpNativeSvgList;
  var NativeBmp := TGpRendererFmx.CreateBitmap(NativeList, GP_NATIVE_SVG_W, GP_NATIVE_SVG_H,
    TGpRgba.Create(255, 255, 255));
  Check(NativeBmp <> nil, 'FMX SVG bitmap rendered');
  try
    var UsesSkia := NativeBmp.Canvas is TSkCanvasCustom;
    Check(UsesSkia = GlobalUseSkia, 'FMX selected the requested canvas backend');
    GpCheckNativeSvg(
      function(const AX, AY: Integer): TGpRgba
      begin
        var Col := PixelAt(NativeBmp, AX, AY);
        Result := TGpRgba.Create(Red(Col), Green(Col), Blue(Col), Byte(Col shr 24));
      end,
      procedure(const ACondition: Boolean; const AName: string) begin Check(ACondition, AName); end,
      UsesSkia);
    Writeln('FMX SVG bitmap check PASS: ', NativeBmp.Canvas.ClassName);
  finally
    NativeBmp.Free;
  end;

  if CheckGpu then
  begin
    var Form := TForm.CreateNew(nil);
    try
      Form.SetBounds(0, 0, 200, 180);
      var Canvas := Form.Canvas;
      Check(Canvas <> nil, 'FMX window canvas created');
      Check(Canvas.BeginScene, 'FMX window scene started');
      try
        Check(TGpRendererFmx.RenderToCanvas(NativeList, Canvas, GP_NATIVE_SVG_W, GP_NATIVE_SVG_H,
          TGpRgba.Create(255, 255, 255)), 'FMX draws SVG in an active window scene');
        if Canvas is TGrCanvas then
          Check(TGrCanvas(Canvas).GrDirectContext <> nil, 'FMX window has a Skia GPU context')
        else
          Check((Canvas is TCustomCanvasD2D) and TCustomCanvasD2D.Direct3DHardware,
            'FMX window has a Direct2D hardware device');
        Writeln('FMX SVG hardware window check PASS: ', Canvas.ClassName);
      finally
        Canvas.EndScene;
      end;
    finally
      Form.Free;
    end;
  end;

  Writeln('GpRendererFmxTests PASS');
end.
