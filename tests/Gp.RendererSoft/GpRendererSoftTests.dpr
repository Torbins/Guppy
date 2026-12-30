{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpRendererSoftTests;

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

uses
  System.SysUtils,
  System.Classes,
  Vcl.Imaging.pngimage,
  Gp.Svg.Raster in '..\\..\\src\\Gp.RendererSoft\\Gp.Svg.Raster.pas',
  Gp.Svg.FilterRaster in '..\\..\\src\\Gp.RendererSoft\\Gp.Svg.FilterRaster.pas',
  Gp.Svg.EffectRaster in '..\\..\\src\\Gp.RendererSoft\\Gp.Svg.EffectRaster.pas',
  Gp.RendererSoft in '..\\..\\src\\Gp.RendererSoft\\Gp.RendererSoft.pas',
  Gp.Color in '..\..\src\Gp.Base\Gp.Color.pas',
  Gp.PngImage in '..\..\src\Gp.RendererSoft\Gp.PngImage.pas',
  Gp.PngImage.Vcl in '..\..\src\Gp.RendererSoft\Gp.PngImage.Vcl.pas',
  Gp.SinkParity in '..\Gp.Render\Gp.SinkParity.pas',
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

var
  C: TGpRgba;

begin
  ReportMemoryLeaksOnShutdown := True;
  // ---- TryParseCssColor staged ----
  Check(TGpColor.TryParseCssColorRgba('red', C) and (C.R = 255) and (C.G = 0) and (C.B = 0), 'named red');
  Check(TGpColor.TryParseCssColorRgba('white', C) and (C.R = 255) and (C.G = 255) and (C.B = 255), 'named white');
  Check(TGpColor.TryParseCssColorRgba('black', C) and (C.R = 0) and (C.G = 0) and (C.B = 0), 'named black');
  Check(TGpColor.TryParseCssColorRgba('transparent', C) and (C.A = 0), 'transparent parses alpha 0 (33.b)');
  Check(not TGpColor.TryParseCssColorRgba('', C), 'empty false');
  Check(not TGpColor.TryParseCssColorRgba('currentcolor', C), 'currentcolor false (staged)');
  Check(TGpColor.TryParseCssColorRgba('#f00', C) and (C.R = 255) and (C.G = 0) and (C.B = 0), 'hex #rgb');
  Check(TGpColor.TryParseCssColorRgba('#ff0000', C) and (C.R = 255) and (C.G = 0) and (C.B = 0), 'hex #rrggbb');
  Check(TGpColor.TryParseCssColorRgba('#00ff00', C) and (C.G = 255), 'hex green');
  Check(TGpColor.TryParseCssColorRgba('rgb(0,0,255)', C) and (C.B = 255), 'rgb()');
  Check(TGpColor.TryParseCssColorRgba('rgb(10, 20, 30)', C) and (C.R = 10) and (C.G = 20) and (C.B = 30), 'rgb spaces');

  // ---- TGpCanvas + TGpRendererSoft PPM ----
  var Canvas := TGpCanvas.Create(2, 2, TGpRgba.Create(255, 255, 255));
  Check(Canvas.Width = 2, 'canvas width');
  Check(Canvas.Height = 2, 'canvas height');
  Check(Canvas.Pixel(0, 0).R = 255, 'clear white');
  Canvas.SetPixel(0, 0, TGpRgba.Create(255, 0, 0));
  Check((Canvas.Pixel(0, 0).R = 255) and (Canvas.Pixel(0, 0).G = 0), 'set pixel red');
  Check(Canvas.Pixel(99, 99).A = 0, 'out-of-range transparent'); // no crash
  Canvas.FillRect(TGpLayoutRect.Create(0, 0, 2, 2), TGpRgba.Create(0, 255, 0));
  Check(Canvas.Pixel(1, 1).G = 255, 'fill rect');
  var Ppm := Canvas.ToPPM;
  Check(Copy(Ppm, 1, 2) = 'P6', 'PPM P6 magic');
  Check(Pos(RawByteString('2 2'#10'255'#10), Ppm) > 0, 'PPM header dims/maxval');
  Check(Length(Ppm) = Length('P6' + #10 + '2 2' + #10 + '255' + #10) + 12, 'PPM size = header + 2*2*3');

  // ---- TGpRendererSoft.Render: empty list -> clear; background fill ----
  // empty display list
  var EmptyCanvas := TGpRendererSoft.Render(Default(TGpDisplayList), 4, 4, TGpRgba.Create(0, 0, 0));
  Check(EmptyCanvas.Pixel(0, 0).R = 0, 'empty list clear');
  Check(EmptyCanvas.Width = 4, 'render width');

  // real pipeline: Gp.Render display list (background-color) -> software render -> PPM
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
    var RCanvas := TGpRendererSoft.Render(DL, 800, 600, TGpRgba.Create(255, 255, 255));
    // inside the red 50x50 child at (0,0)
    Check((RCanvas.Pixel(10, 10).R = 255) and (RCanvas.Pixel(10, 10).G = 0), 'render background fill');
    // outside child on white clear
    Check(RCanvas.Pixel(100, 100).R = 255, 'outside clear');
    var PpmOut := TGpRendererSoft.RenderPPM(DL, 800, 600, TGpRgba.Create(255, 255, 255));
    Check(Copy(PpmOut, 1, 2) = 'P6', 'RenderPPM P6');
    Check(Length(PpmOut) = Length('P6' + #10 + '800 600' + #10 + '255' + #10) + 800 * 600 * 3, 'RenderPPM size');
  finally Box.Free; Sheet.Free; Doc.Free; end;

  // ---- PNG output (RGB8 non-interlaced; Vcl.Imaging.pngimage TPngImage backend) ----
  Check(TGpPngImage.PngImageClass = TGpVclPngImage, 'VCL PNG backend registered');
  var PngCanvas := TGpCanvas.Create(2, 2, TGpRgba.Create(255, 255, 255));
  PngCanvas.SetPixel(0, 0, TGpRgba.Create(255, 0, 0));
  var Png := PngCanvas.ToPNG;
  // 8-byte PNG signature
  Check(Length(Png) >= 8, 'PNG length');
  Check((Byte(Png[1]) = $89) and (Byte(Png[2]) = $50) and (Byte(Png[3]) = $4E) and (Byte(Png[4]) = $47) and
        (Byte(Png[5]) = $0D) and (Byte(Png[6]) = $0A) and (Byte(Png[7]) = $1A) and (Byte(Png[8]) = $0A), 'PNG signature');
  // chunk order IHDR .. IDAT .. IEND
  Check(Pos(RawByteString('IHDR'), Png) > 0, 'IHDR chunk');
  Check(Pos(RawByteString('IDAT'), Png) > Pos(RawByteString('IHDR'), Png), 'IDAT after IHDR');
  Check(Pos(RawByteString('IEND'), Png) > Pos(RawByteString('IDAT'), Png), 'IEND after IDAT');
  // IEND CRC = 0xAE426082
  Check((Byte(Png[Length(Png) - 3]) = $AE) and (Byte(Png[Length(Png) - 2]) = $42) and
        (Byte(Png[Length(Png) - 1]) = $60) and (Byte(Png[Length(Png) - 0]) = $82), 'IEND CRC 0xAE426082');
  // roundtrip via Vcl.Imaging.pngimage TPngImage: dimensions + pixels survive
  var PngStream := TMemoryStream.Create;
  try
    PngStream.WriteBuffer(Png[1], Length(Png));
    PngStream.Position := 0;
    var CheckPng := TPngImage.Create;
    try
      CheckPng.LoadFromStream(PngStream);
      Check((CheckPng.Width = 2) and (CheckPng.Height = 2), 'PNG roundtrip dims');
      Check(CheckPng.Header.ColorType = COLOR_RGB, 'PNG color type RGB');
      Check(CheckPng.Header.BitDepth = 8, 'PNG bit depth 8');
      // pixel (0,0) red; (1,1) white
      Check((CheckPng.Pixels[0, 0] and $FF) = 255, 'PNG roundtrip red R');
      Check(((CheckPng.Pixels[0, 0] shr 8) and $FF) = 0, 'PNG roundtrip red G');
      Check(((CheckPng.Pixels[0, 0] shr 16) and $FF) = 0, 'PNG roundtrip red B');
      Check(CheckPng.Pixels[1, 1] = $FFFFFF, 'PNG roundtrip white');
    finally CheckPng.Free; end;
  finally PngStream.Free; end;

  // ---- 41.b sink parity scene (reference sink: software renderer) ----
  var ParityList: TGpDisplayList;
  GpBuildParityList(ParityList);
  Check(ParityList.Count >= 20, 'parity list built');
  var ParityCanvas := TGpRendererSoft.Render(ParityList, GP_PARITY_W, GP_PARITY_H, TGpRgba.Create(255, 255, 255));
  GpCheckParityScene(
    function(const AX, AY: Integer): TGpRgba begin Result := ParityCanvas.Pixel(AX, AY); end,
    procedure(const ACondition: Boolean; const AName: string) begin Check(ACondition, AName); end);

  Writeln('GpRendererSoftTests PASS');
end.
