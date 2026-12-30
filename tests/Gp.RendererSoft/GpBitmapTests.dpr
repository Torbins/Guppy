{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpBitmapTests;

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

uses
  System.SysUtils,
  Gp.Color in '..\..\src\Gp.Base\Gp.Color.pas',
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
  Gp.PngImage.Vcl in '..\..\src\Gp.RendererSoft\Gp.PngImage.Vcl.pas',
  Gp.Utf8 in '..\..\src\Gp.Base\Gp.Utf8.pas';

procedure Check(Condition: Boolean; const Name: string);
begin
  if not Condition then begin Writeln('FAIL ', Name); Halt(1); end;
end;

begin
  ReportMemoryLeaksOnShutdown := True;
  // construction + clear + pixel access
  var Bmp := TGpBitmap.Create(4, 4, TGpRgba.Create(255, 255, 255));
  try
    Check((Bmp.Width = 4) and (Bmp.Height = 4), 'size');
    Check(Bmp.Pixel(2, 2).R = 255, 'clear white');
    Check(Bmp.Pixel(99, 99).A = 0, 'out-of-range transparent');
    Bmp.SetPixel(1, 1, TGpRgba.Create(255, 0, 0));
    Check((Bmp.Pixel(1, 1).R = 255) and (Bmp.Pixel(1, 1).G = 0), 'set pixel red');
    Bmp.SetPixel(-1, -1, TGpRgba.Create(0, 0, 0)); // no crash
    Check(Bmp.Pixel(1, 1).R = 255, 'set out-of-range ignored');
    Bmp.FillRect(TGpLayoutRect.Create(0, 0, 4, 4), TGpRgba.Create(0, 255, 0));
    Check(Bmp.Pixel(3, 3).G = 255, 'fill rect');
    Bmp.Clear(TGpRgba.Create(0, 0, 255));
    Check(Bmp.Pixel(0, 0).B = 255, 'clear blue');
    // PPM + PNG output
    Check(Copy(Bmp.ToPPM, 1, 2) = 'P6', 'ToPPM P6');
    var Png := Bmp.ToPNG;
    Check((Length(Png) >= 8) and (Byte(Png[1]) = $89) and (Byte(Png[2]) = $50) and (Byte(Png[3]) = $4E) and (Byte(Png[4]) = $47), 'ToPNG signature');
  finally Bmp.Free; end;

  // ---- canvas interop ----
  var Canvas := TGpCanvas.Create(2, 2, TGpRgba.Create(255, 255, 255));
  Canvas.SetPixel(0, 0, TGpRgba.Create(255, 0, 0));
  var FromCanvas := TGpBitmap.FromCanvas(Canvas);
  try
    Check((FromCanvas.Width = 2) and (FromCanvas.Height = 2), 'from canvas size');
    Check((FromCanvas.Pixel(0, 0).R = 255) and (FromCanvas.Pixel(0, 0).G = 0), 'from canvas red');
    Check(FromCanvas.Pixel(1, 1).R = 255, 'from canvas white');
  finally FromCanvas.Free; end;
  var Back := TGpBitmap.Create(1, 1, TGpRgba.Create(0, 0, 0));
  try
    Back.CopyFromCanvas(Canvas);
    Check((Back.Width = 2) and (Back.Height = 2), 'CopyFromCanvas resizes');
    Check((Back.Pixel(0, 0).R = 255) and (Back.Pixel(0, 0).G = 0), 'CopyFromCanvas red');
  finally Back.Free; end;
  var Temp := TGpBitmap.FromCanvas(Canvas);
  try
    var RoundTrip := Temp.ToCanvas;
    Check((RoundTrip.Width = 2) and (RoundTrip.Pixel(0, 0).R = 255) and (RoundTrip.Pixel(1, 1).R = 255), 'ToCanvas roundtrip');
  finally Temp.Free; end;

  // constructor from canvas
  var Ctor := TGpBitmap.CreateFromCanvas(Canvas);
  try
    Check((Ctor.Width = 2) and (Ctor.Pixel(0, 0).R = 255), 'CreateFromCanvas');
  finally Ctor.Free; end;

  Writeln('GpBitmapTests PASS');
end.
