{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpPngImageFmxTests;

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

uses
  System.SysUtils,
  Gp.Color in '..\..\src\Gp.Base\Gp.Color.pas',
  System.Classes,
  FMX.Types,
  FMX.Graphics,
  Gp.PngImage in '..\..\src\Gp.RendererSoft\Gp.PngImage.pas',
  Gp.PngImage.Fmx in '..\..\src\Gp.RendererSoft\Gp.PngImage.Fmx.pas',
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
  Gp.Utf8 in '..\..\src\Gp.Base\Gp.Utf8.pas';

procedure Check(Condition: Boolean; const Name: string);
begin
  if not Condition then begin Writeln('FAIL ', Name); Halt(1); end;
end;

begin
  ReportMemoryLeaksOnShutdown := True;
  // FMX backend registered
  Check(TGpPngImage.PngImageClass = TGpFmxPngImage, 'FMX PNG backend registered');

  // build 2x2 RGB8 proxy, encode PNG, verify signature + chunk order
  var PngImage := TGpPngImage.CreateRgb8(2, 2);
  try
    PngImage.SetPixelRgb(0, 0, 255, 0, 0);   // red
    PngImage.SetPixelRgb(1, 0, 0, 255, 0);   // green
    PngImage.SetPixelRgb(0, 1, 0, 0, 255);   // blue
    PngImage.SetPixelRgb(1, 1, 255, 255, 255); // white
    var Png := PngImage.SaveToRawByteString;
    Check(Length(Png) >= 8, 'PNG length');
    Check((Byte(Png[1]) = $89) and (Byte(Png[2]) = $50) and (Byte(Png[3]) = $4E) and (Byte(Png[4]) = $47) and
          (Byte(Png[5]) = $0D) and (Byte(Png[6]) = $0A) and (Byte(Png[7]) = $1A) and (Byte(Png[8]) = $0A), 'PNG signature');
    Check(Pos(RawByteString('IHDR'), Png) > 0, 'IHDR chunk');
    Check(Pos(RawByteString('IDAT'), Png) > Pos(RawByteString('IHDR'), Png), 'IDAT after IHDR');
    Check(Pos(RawByteString('IEND'), Png) > Pos(RawByteString('IDAT'), Png), 'IEND after IDAT');
    Check((Byte(Png[Length(Png) - 3]) = $AE) and (Byte(Png[Length(Png) - 2]) = $42) and
          (Byte(Png[Length(Png) - 1]) = $60) and (Byte(Png[Length(Png) - 0]) = $82), 'IEND CRC 0xAE426082');

    // roundtrip via FMX TBitmap.LoadFromStream
    var Ms := TMemoryStream.Create;
    try
      Ms.WriteBuffer(Png[1], Length(Png));
      Ms.Position := 0;
      var Bmp := FMX.Graphics.TBitmap.Create;
      try
        Bmp.LoadFromStream(Ms);
        Check((Bmp.Width = 2) and (Bmp.Height = 2), 'FMX roundtrip dims');
      finally Bmp.Free; end;
    finally Ms.Free; end;
  finally PngImage.Free; end;

  // end-to-end: TGpCanvas.ToPNG uses the registered FMX backend
  var Canvas := TGpCanvas.Create(2, 2, TGpRgba.Create(255, 255, 255));
  Canvas.SetPixel(0, 0, TGpRgba.Create(255, 0, 0));
  var CanvasPng := Canvas.ToPNG;
  Check(Length(CanvasPng) >= 8, 'canvas PNG length');
  Check((Byte(CanvasPng[1]) = $89) and (Byte(CanvasPng[2]) = $50) and (Byte(CanvasPng[3]) = $4E) and (Byte(CanvasPng[4]) = $47), 'canvas PNG signature');

  Writeln('GpPngImageFmxTests PASS');
end.
