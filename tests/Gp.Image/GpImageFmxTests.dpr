{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpImageFmxTests;

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

{ 39.c FMX decoder sink (Gp.Image.Fmx): FMX.Graphics.TBitmap.LoadFromStream
  sniffs PNG/JPEG/GIF/BMP and decodes via the registered FMX bitmap codecs
  (WIC on Windows). Test bytes are generated with the VCL imaging units;
  the decoder under test is the FMX sink. }

uses
  System.SysUtils,
  System.Classes,
  System.IOUtils,
  FMX.Graphics,
  FMX.Surfaces,
  Vcl.Graphics,
  Vcl.Imaging.pngimage,
  Vcl.Imaging.jpeg,
  Vcl.Imaging.GIFImg,
  Gp.Svg.Raster in '..\..\src\Gp.RendererSoft\Gp.Svg.Raster.pas',
  Gp.Svg.FilterRaster in '..\..\src\Gp.RendererSoft\Gp.Svg.FilterRaster.pas',
  Gp.Svg.EffectRaster in '..\..\src\Gp.RendererSoft\Gp.Svg.EffectRaster.pas',
  Gp.RendererSoft in '..\..\src\Gp.RendererSoft\Gp.RendererSoft.pas',
  Gp.Color in '..\..\src\Gp.Base\Gp.Color.pas',
  Gp.PngImage in '..\..\src\Gp.RendererSoft\Gp.PngImage.pas',
  Gp.PngImage.Vcl in '..\..\src\Gp.RendererSoft\Gp.PngImage.Vcl.pas',
  Gp.Image.Fmx in '..\..\src\Gp.RendererSoft\Gp.Image.Fmx.pas',
  Gp.Svg.Image.Fmx in '..\..\src\Gp.RendererSoft\Gp.Svg.Image.Fmx.pas',
  Gp.Svg.Image in '..\..\src\Gp.RendererSoft\Gp.Svg.Image.pas',
  Gp.Svg.Resource in '..\..\src\Gp.Web\Gp.Svg.Resource.pas',
  Gp.Loader in '..\..\src\Gp.Net\Gp.Loader.pas',
  Gp.Net in '..\..\src\Gp.Net\Gp.Net.pas',
  Gp.Net.Sink.HttpClient in '..\..\src\Gp.Net\Gp.Net.Sink.HttpClient.pas',
  Gp.Stream in '..\..\src\Gp.Base\Gp.Stream.pas',
  Gp.MimeType in '..\..\src\Gp.Base\Gp.MimeType.pas',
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

function StreamToBytes(const AStream: TMemoryStream): TBytes;
begin
  SetLength(Result, Integer(AStream.Size));
  if AStream.Size > 0 then
    Move(AStream.Memory^, Result[0], Integer(AStream.Size));
end;

function SolidBitmap(const AColor: TColor): Vcl.Graphics.TBitmap;
begin
  Result := Vcl.Graphics.TBitmap.Create;
  Result.PixelFormat := pf32bit;
  Result.SetSize(4, 4);
  Result.Canvas.Brush.Style := bsSolid;
  Result.Canvas.Brush.Color := AColor;
  Result.Canvas.FillRect(Rect(0, 0, 4, 4));
end;

function JpegBytesOf(const AColor: TColor): TBytes;
var
  Bmp: Vcl.Graphics.TBitmap;
  Jpg: TJPEGImage;
  MS: TMemoryStream;
begin
  Bmp := SolidBitmap(AColor);
  try
    Jpg := TJPEGImage.Create;
    try
      Jpg.Assign(Bmp);
      MS := TMemoryStream.Create;
      try
        Jpg.SaveToStream(MS);
        Result := StreamToBytes(MS);
      finally
        MS.Free;
      end;
    finally
      Jpg.Free;
    end;
  finally
    Bmp.Free;
  end;
end;

function GifBytesOf(const AColor: TColor): TBytes;
var
  Bmp: Vcl.Graphics.TBitmap;
  Gif: TGIFImage;
  MS: TMemoryStream;
begin
  Bmp := SolidBitmap(AColor);
  try
    Gif := TGIFImage.Create;
    try
      Gif.Assign(Bmp);
      MS := TMemoryStream.Create;
      try
        Gif.SaveToStream(MS);
        Result := StreamToBytes(MS);
      finally
        MS.Free;
      end;
    finally
      Gif.Free;
    end;
  finally
    Bmp.Free;
  end;
end;

function PngBytesOf(const AR, AG, AB: Byte): TBytes;
var
  Png: TGpPngImage;
  Raw: RawByteString;
  X, Y: Integer;
begin
  Png := TGpPngImage.CreateRgb8(4, 4);
  try
    for Y := 0 to 3 do
      for X := 0 to 3 do
        Png.SetPixelRgb(X, Y, AR, AG, AB);
    Raw := Png.SaveToRawByteString;
    SetLength(Result, Length(Raw));
    if Length(Raw) > 0 then
      Move(Raw[1], Result[0], Length(Raw));
  finally
    Png.Free;
  end;
end;

function BmpBytesOf(const AColor: TColor): TBytes;
var
  Bmp: Vcl.Graphics.TBitmap;
  MS: TMemoryStream;
begin
  Bmp := SolidBitmap(AColor);
  try
    MS := TMemoryStream.Create;
    try
      Bmp.SaveToStream(MS);
      Result := StreamToBytes(MS);
    finally
      MS.Free;
    end;
  finally
    Bmp.Free;
  end;
end;

function Base64Encode(const ABytes: TBytes): string;
const
  Alphabet = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/';
var
  I, V: Integer;
begin
  Result := '';
  I := 0;
  while I + 3 <= Length(ABytes) do
  begin
    V := (Integer(ABytes[I]) shl 16) or (Integer(ABytes[I + 1]) shl 8) or Integer(ABytes[I + 2]);
    Result := Result + Alphabet[(V shr 18) and 63 + 1] + Alphabet[(V shr 12) and 63 + 1] +
      Alphabet[(V shr 6) and 63 + 1] + Alphabet[V and 63 + 1];
    I := I + 3;
  end;
  if I + 2 = Length(ABytes) then
  begin
    V := (Integer(ABytes[I]) shl 16) or (Integer(ABytes[I + 1]) shl 8);
    Result := Result + Alphabet[(V shr 18) and 63 + 1] + Alphabet[(V shr 12) and 63 + 1] +
      Alphabet[(V shr 6) and 63 + 1] + '=';
  end
  else if I + 1 = Length(ABytes) then
  begin
    V := Integer(ABytes[I]) shl 16;
    Result := Result + Alphabet[(V shr 18) and 63 + 1] + Alphabet[(V shr 12) and 63 + 1] + '==';
  end;
end;

function RenderHtml(const AHtml, ACss: string; const AW, AH: Integer): TGpCanvas;
var
  Doc: TGpDocument;
  Sheet: TGpCssStyleSheet;
  Sheets: TArray<TGpCssStyleSheet>;
  Styled: TGpStyledTree;
  Box: TGpBox;
begin
  Doc := TGpDocument.Parse(AHtml);
  Sheet := TGpCss.ParseStyleSheet('html { margin: 0; padding: 0; } body { margin: 0; padding: 0; } ' + ACss);
  Sheets := TGpLayout.WithUA(TArray<TGpCssStyleSheet>.Create(Sheet));
  Box := nil;
  try
    Styled := TGpStyledTree.BuildDefault(Doc.DocumentElement, Sheets);
    try
      Box := TGpBox.BuildFrom(Styled);
    finally
      Styled.Free;
    end;
    TGpLayout.LayoutBlock(Box, AW, 0, 0);
    Result := TGpRendererSoft.Render(TGpRender.BuildDisplayList(Box), AW, AH, TGpRgba.Create(255, 255, 255));
  finally
    Box.Free;
    Sheet.Free;
    Doc.Free;
  end;
end;

procedure CheckSvgCodec;
const
  Svg = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 10 10">' +
    '<rect width="5" height="10" fill="red" fill-opacity=".5"/></svg>';
begin
  var FileName := TPath.Combine(TPath.GetTempPath, TPath.GetRandomFileName + '.svg');
  var Bitmap := FMX.Graphics.TBitmap.Create;
  var Surface := TBitmapSurface.Create;
  var Stream := TStringStream.Create('prefix' + Svg, TEncoding.UTF8);
  try
    TFile.WriteAllText(FileName, Svg, TEncoding.UTF8);
    Check(TBitmapCodecManager.CodecExists(FileName), 'FMX SVG codec registered');
    Bitmap.LoadFromFile(FileName);
    Check((Bitmap.Width = 256) and (Bitmap.Height = 256), 'FMX SVG default raster size');
    Bitmap.LoadThumbnailFromFile(FileName, 80, 40);
    Check((Bitmap.Width = 80) and (Bitmap.Height = 40), 'FMX SVG thumbnail uses requested size');
    Check(TBitmapCodecManager.LoadFromFile(FileName, Surface, 32) and
      (Surface.Width = 32) and (Surface.Height = 32), 'FMX codec honors maximum size');

    Stream.Position := Length('prefix');
    Check(TGpSvgBitmapCodec.IsValid(Stream) and (Stream.Position = Length('prefix')),
      'FMX SVG probe preserves position');
    Bitmap.SetSize(60, 40);
    Check(GpLoadSvgBitmap(Stream, Bitmap), 'FMX explicit SVG stream load');
    Check((Bitmap.Width = 60) and (Bitmap.Height = 40), 'FMX SVG stream uses destination bitmap size');
    Surface.Assign(Bitmap);
    Check((Surface.Pixels[15, 20] = $80800000) and (Surface.Pixels[0, 20] = 0),
      'FMX SVG preserves premultiplied alpha and transparent padding');
    Stream.Position := 0;
    Check(not GpLoadSvgBitmap(Stream, Bitmap) and (Stream.Position = 0) and (Bitmap.Width = 60),
      'FMX rejects invalid SVG and keeps the destination');

    var Codec := TGpSvgBitmapCodec.Create;
    try
      Check(not Codec.SaveToFile(FileName, Surface), 'FMX SVG codec rejects file export');
      Check(not Codec.SaveToStream(Stream, Surface, '.svg'), 'FMX SVG codec rejects stream export');
    finally
      Codec.Free;
    end;
    Check(not TBitmapCodecManager.SaveToFile(FileName, Surface), 'FMX registers SVG as load-only for files');
    Check(not TBitmapCodecManager.SaveToStream(Stream, Surface, '.svg'), 'FMX registers SVG as load-only for streams');
    Check(TFile.ReadAllText(FileName, TEncoding.UTF8) = Svg, 'FMX rejected SVG export leaves the file intact');
    Check((Stream.DataString = 'prefix' + Svg) and (Stream.Position = 0),
      'FMX rejected SVG export leaves stream contents and position intact');
  finally
    Stream.Free;
    Surface.Free;
    Bitmap.Free;
    TFile.Delete(FileName);
  end;
end;

var
  W, H: Integer;
  Pixels: TArray<TGpRgba>;
  Px: TGpRgba;
  JpegRed, GifGreen: TBytes;
  C: TGpCanvas;
  FoundRed: Boolean;
  X, Y: Integer;

begin
  ReportMemoryLeaksOnShutdown := True;

  Check(TGpImageDecoder.Sink <> nil, 'FMX sink registered by Gp.Image.Fmx');
  CheckSvgCodec;

  // JPEG: solid red decodes approximately red
  JpegRed := JpegBytesOf(clRed);
  Check(Length(JpegRed) > 10, 'JPEG bytes generated');
  Check((JpegRed[0] = $FF) and (JpegRed[1] = $D8), 'JPEG magic');
  Check(TGpRendererSoft.DecodeImageBytes(JpegRed, W, H, Pixels), 'JPEG decodes via FMX sink');
  Check((W = 4) and (H = 4), 'JPEG dimensions 4x4');
  Px := Pixels[5];
  Check((Px.R > 180) and (Px.G < 100) and (Px.B < 100), 'JPEG pixel approx red');
  Check(Px.A = 255, 'JPEG pixel opaque');

  // GIF: solid green
  GifGreen := GifBytesOf(clLime);
  Check(Length(GifGreen) > 10, 'GIF bytes generated');
  Check(TGpRendererSoft.DecodeImageBytes(GifGreen, W, H, Pixels), 'GIF decodes via FMX sink');
  Check((W = 4) and (H = 4), 'GIF dimensions 4x4');
  Px := Pixels[5];
  Check((Px.G > 150) and (Px.R < 120), 'GIF pixel greenish');

  // PNG via the sink, solid blue
  Check(TGpRendererSoft.DecodeImageBytes(PngBytesOf(0, 0, 255), W, H, Pixels), 'PNG decodes via FMX sink');
  Px := Pixels[0];
  Check((Px.B = 255) and (Px.R = 0), 'PNG pixel blue');

  // BMP via FMX codec
  Check(TGpRendererSoft.DecodeImageBytes(BmpBytesOf(clBlue), W, H, Pixels), 'BMP decodes via FMX sink');
  Px := Pixels[0];
  Check(Px.B > 180, 'BMP pixel blueish');

  // Unsupported bytes fail cleanly (core PNG fallback also fails)
  Check(not TGpRendererSoft.DecodeImageBytes(TBytes.Create(1, 2, 3, 4), W, H, Pixels),
    'garbage bytes do not decode');

  // End-to-end paint: <img> with a JPEG data URI through the renderer
  C := RenderHtml(
    '<div id="root"><img src="data:image/jpeg;base64,' + Base64Encode(JpegRed) + '"></div>',
    '#root { margin: 0; padding: 0; } img { width: 4px; height: 4px; margin: 0; }',
    10, 30);
  FoundRed := False;
  for Y := 0 to 29 do
    for X := 0 to 9 do
    begin
      Px := C.Pixel(X, Y);
      if (Px.R > 180) and (Px.G < 100) then
        FoundRed := True;
    end;
  Check(FoundRed, 'JPEG img paints red through renderer');

  Writeln('GpImageFmxTests PASS');
end.
