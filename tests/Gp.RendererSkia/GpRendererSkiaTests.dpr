{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpRendererSkiaTests;

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

{ 41.a: Skia sink runtime test (Gp.RendererSkia) via a plain dcc64
  console program over the RTL System.Skia / Vcl.Skia units
  (Skia.Package.VCL is linked by Vcl.Skia itself; no IDE project is
  needed). Covers RenderToCanvas on a headless raster surface,
  RenderToBitmap via Vcl.Skia.SkiaDraw, the 41.b parity scene, and
  the unit-init Skia image-decoder sink (39.c).
  Test image bytes are generated with the VCL imaging units; the
  decoder under test is the Skia sink. }

uses
  System.SysUtils,
  System.Classes,
  System.Skia,
  Winapi.Windows, Winapi.OpenGL,
  Vcl.Graphics,
  Vcl.Skia,
  Vcl.Imaging.pngimage,
  Vcl.Imaging.jpeg,
  Vcl.Imaging.GIFImg,
  Gp.Svg.Skia in '..\..\src\Gp.RendererSoft\Gp.Svg.Skia.pas',
  Gp.RendererSkia in '..\..\src\Gp.RendererSoft\Gp.RendererSkia.pas',
  Gp.RendererVcl in '..\..\src\Gp.RendererSoft\Gp.RendererVcl.pas',
  Gp.SinkParity in '..\Gp.Render\Gp.SinkParity.pas',
  Gp.Svg.Raster in '..\..\src\Gp.RendererSoft\Gp.Svg.Raster.pas',
  Gp.Svg.FilterRaster in '..\..\src\Gp.RendererSoft\Gp.Svg.FilterRaster.pas',
  Gp.Svg.EffectRaster in '..\..\src\Gp.RendererSoft\Gp.Svg.EffectRaster.pas',
  Gp.RendererSoft in '..\..\src\Gp.RendererSoft\Gp.RendererSoft.pas',
  Gp.Color in '..\..\src\Gp.Base\Gp.Color.pas',
  Gp.PngImage in '..\..\src\Gp.RendererSoft\Gp.PngImage.pas',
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
  Gp.Unicode in '..\..\src\Gp.Base\Gp.Unicode.pas',
  Gp.UnicodeTables in '..\..\src\Gp.Base\Gp.UnicodeTables.pas',
  Gp.Base in '..\..\src\Gp.Base\Gp.Base.pas',
  Gp.Types in '..\..\src\Gp.Base\Gp.Types.pas',
  Gp.TextEncoding in '..\..\src\Gp.Base\Gp.TextEncoding.pas',
  Gp.Idna in '..\..\src\Gp.Base\Gp.Idna.pas',
  Gp.IdnaTables in '..\..\src\Gp.Base\Gp.IdnaTables.pas',
  Gp.Punycode in '..\..\src\Gp.Base\Gp.Punycode.pas',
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

function VclPixel(const ABmp: Vcl.Graphics.TBitmap; const AX, AY: Integer): TGpRgba;
var
  Col: TColor;
begin
  Col := ABmp.Canvas.Pixels[AX, AY];
  Result := TGpRgba.Create(Byte(Col and $FF), Byte((Col shr 8) and $FF), Byte((Col shr 16) and $FF));
end;

procedure CheckNativeSvgSurface(const AList: TGpDisplayList; const ASurface: ISkSurface);
begin
  Check(TGpRendererSkiaDelphi.RenderToCanvas(AList, ASurface.Canvas, TGpRgba.Create(255, 255, 255)),
    'Skia native SVG surface draw');
  var Pixels: TArray<TGpRgba>;
  SetLength(Pixels, GP_NATIVE_SVG_W * GP_NATIVE_SVG_H);
  var Info := TSkImageInfo.Create(GP_NATIVE_SVG_W, GP_NATIVE_SVG_H, TSkColorType.RGBA8888, TSkAlphaType.Unpremul);
  Check(ASurface.ReadPixels(Info, @Pixels[0], GP_NATIVE_SVG_W * SizeOf(TGpRgba)),
    'Skia native SVG surface readback');
  GpCheckNativeSvg(
    function(const AX, AY: Integer): TGpRgba begin Result := Pixels[AY * GP_NATIVE_SVG_W + AX]; end,
    procedure(const ACondition: Boolean; const AName: string) begin Check(ACondition, AName); end);
end;

procedure CheckGpuSurface(const AList: TGpDisplayList);
var
  Context: IGrDirectContext;
  Surface: ISkSurface;
begin
  var Window := CreateWindowEx(0, 'STATIC', nil, WS_POPUP,
    0, 0, GP_NATIVE_SVG_W, GP_NATIVE_SVG_H, 0, 0, HInstance, nil);
  Check(Window <> 0, 'Skia GPU test window created');
  try
    var DC := GetDC(Window);
    Check(DC <> 0, 'Skia GPU test device context acquired');
    try
      var Format := Default(TPixelFormatDescriptor);
      Format.nSize := SizeOf(Format);
      Format.nVersion := 1;
      Format.dwFlags := PFD_DRAW_TO_WINDOW or PFD_SUPPORT_OPENGL or PFD_DOUBLEBUFFER;
      Format.iPixelType := PFD_TYPE_RGBA;
      Format.cColorBits := 24;
      Format.cStencilBits := 8;
      var Index := ChoosePixelFormat(DC, @Format);
      if (Index = 0) or not SetPixelFormat(DC, Index, @Format) then
      begin
        Writeln('OpenGL pixel format unavailable; Skia GPU check skipped');
        Exit;
      end;
      var GL := wglCreateContext(DC);
      if GL = 0 then
      begin
        Writeln('OpenGL context unavailable; Skia GPU check skipped');
        Exit;
      end;
      try
        if not wglMakeCurrent(DC, GL) then
        begin
          Writeln('Could not bind OpenGL context; Skia GPU check skipped');
          Exit;
        end;
        try
          Context := TGrDirectContext.MakeGl;
          if Context <> nil then
            Surface := TSkSurface.MakeRenderTarget(Context, False, TSkImageInfo.Create(GP_NATIVE_SVG_W, GP_NATIVE_SVG_H));
          if Surface = nil then
          begin
            Writeln('Skia OpenGL surface unavailable; GPU check skipped');
            Exit;
          end;
          CheckNativeSvgSurface(AList, Surface);
          Writeln('Skia OpenGL SVG check PASS: ', glGetString(GL_RENDERER));
        finally
          Surface := nil;
          Context := nil;
          wglMakeCurrent(0, 0);
        end;
      finally
        wglDeleteContext(GL);
      end;
    finally
      ReleaseDC(Window, DC);
    end;
  finally
    DestroyWindow(Window);
  end;
end;

var
  W, H: Integer;
  Pixels: TArray<TGpRgba>;
  Px: TGpRgba;
  JpegRed, GifGreen: TBytes;
  SmallList: TGpDisplayList;
  Surface: System.Skia.ISkSurface;
  Snap: System.Skia.ISkImage;
  Info: System.Skia.TSkImageInfo;
  Raw: TBytes;
  ParityList: TGpDisplayList;
  ParityBmp: Vcl.Graphics.TBitmap;

begin
  ReportMemoryLeaksOnShutdown := True;

  // ---- image decoder sink registered by linking Gp.RendererSkia ----
  Check(TGpImageDecoder.Sink <> nil, 'Skia sink registered by Gp.RendererSkia');

  JpegRed := JpegBytesOf(clRed);
  Check(TGpRendererSoft.DecodeImageBytes(JpegRed, W, H, Pixels), 'JPEG decodes via Skia sink');
  Check((W = 4) and (H = 4), 'JPEG dimensions 4x4');
  Px := Pixels[5];
  Check((Px.R > 180) and (Px.G < 100) and (Px.B < 100), 'JPEG pixel approx red');
  Check(Px.A = 255, 'JPEG pixel opaque');

  GifGreen := GifBytesOf(clLime);
  Check(TGpRendererSoft.DecodeImageBytes(GifGreen, W, H, Pixels), 'GIF decodes via Skia sink');
  Px := Pixels[5];
  Check((Px.G > 150) and (Px.R < 120), 'GIF pixel greenish');

  Check(TGpRendererSoft.DecodeImageBytes(PngBytesOf(0, 0, 255), W, H, Pixels), 'PNG decodes via Skia sink');
  Px := Pixels[0];
  Check((Px.B = 255) and (Px.R = 0), 'PNG pixel blue');

  Check(TGpRendererSoft.DecodeImageBytes(BmpBytesOf(clBlue), W, H, Pixels), 'BMP decodes via Skia sink');
  Px := Pixels[0];
  Check(Px.B > 180, 'BMP pixel blueish');

  Check(not TGpRendererSoft.DecodeImageBytes(TBytes.Create(1, 2, 3, 4), W, H, Pixels),
    'garbage bytes do not decode');

  // ---- RenderToCanvas onto a headless raster surface ----
  SmallList := Default(TGpDisplayList);
  SmallList.Append(TGpRenderItem.CreateBackground(gpBoxBlock,
    TGpLayoutRect.Create(5, 5, 20, 10), 'div', 'rgb(255,0,0)'));
  SmallList.Append(TGpRenderItem.CreateSvgShape(TGpLayoutRect.Create(35, 5, 20, 10),
    'rect', 'rgb(0,200,0)', 'rgb(0,0,200)', nil));
  Surface := System.Skia.TSkSurface.MakeRaster(60, 30,
    System.Skia.TSkColorType.RGBA8888, System.Skia.TSkAlphaType.Unpremul);
  Check(Surface <> nil, 'raster surface created');
  Check(TGpRendererSkiaDelphi.RenderToCanvas(SmallList, Surface.Canvas,
    TGpRgba.Create(255, 255, 255)), 'RenderToCanvas true');
  Check(not TGpRendererSkiaDelphi.RenderToCanvas(SmallList, nil,
    TGpRgba.Create(255, 255, 255)), 'RenderToCanvas nil canvas false');
  Snap := Surface.MakeImageSnapshot;
  Check(Snap <> nil, 'surface snapshot');
  SetLength(Raw, 60 * 30 * 4);
  Info := System.Skia.TSkImageInfo.Create(60, 30,
    System.Skia.TSkColorType.RGBA8888, System.Skia.TSkAlphaType.Unpremul);
  Check(Snap.ReadPixels(Info, @Raw[0], NativeUInt(60 * 4)), 'snapshot ReadPixels');
  // red background center (15,10)
  Px := TGpRgba.Create(Raw[(10 * 60 + 15) * 4], Raw[(10 * 60 + 15) * 4 + 1], Raw[(10 * 60 + 15) * 4 + 2]);
  Check((Px.R > 200) and (Px.G < 60) and (Px.B < 60), 'surface background red');
  // svg rect fill center (45,10)
  Px := TGpRgba.Create(Raw[(10 * 60 + 45) * 4], Raw[(10 * 60 + 45) * 4 + 1], Raw[(10 * 60 + 45) * 4 + 2]);
  Check((Px.G > 150) and (Px.R < 60), 'surface svg rect fill');
  // clear corner (0,0) stays white
  Px := TGpRgba.Create(Raw[0], Raw[1], Raw[2]);
  Check((Px.R > 200) and (Px.G > 200) and (Px.B > 200), 'surface clear white');

  // ---- 41.b parity scene through RenderToBitmap (Vcl.Skia.SkiaDraw) ----
  GpBuildParityList(ParityList);
  ParityBmp := Vcl.Graphics.TBitmap.Create;
  try
    Check(TGpRendererSkiaDelphi.RenderToBitmap(ParityList, GP_PARITY_W, GP_PARITY_H,
      TGpRgba.Create(255, 255, 255), ParityBmp), 'parity RenderToBitmap true');
    Check((ParityBmp.Width = GP_PARITY_W) and (ParityBmp.Height = GP_PARITY_H), 'parity bitmap size');
    GpCheckParityScene(
      function(const AX, AY: Integer): TGpRgba begin Result := VclPixel(ParityBmp, AX, AY); end,
      procedure(const ACondition: Boolean; const AName: string) begin Check(ACondition, AName); end);
  finally
    ParityBmp.Free;
  end;
  Check(not TGpRendererSkiaDelphi.RenderToBitmap(ParityList, 4, 4,
    TGpRgba.Create(0, 0, 0), nil), 'nil bitmap false');

  var NativeList := GpNativeSvgList;
  var NativeSurface := TSkSurface.MakeRaster(GP_NATIVE_SVG_W, GP_NATIVE_SVG_H, TSkColorType.RGBA8888);
  Check(NativeSurface <> nil, 'Skia native SVG raster surface created');
  CheckNativeSvgSurface(NativeList, NativeSurface);
  var Recorder: ISkPictureRecorder := TSkPictureRecorder.Create;
  Check(TGpRendererSkiaDelphi.RenderToCanvas(NativeList,
    Recorder.BeginRecording(GP_NATIVE_SVG_W, GP_NATIVE_SVG_H), TGpRgba.Create(255, 255, 255)),
    'Skia records native SVG');
  var Picture := Recorder.FinishRecording;
  Check(Picture <> nil, 'Skia records the SVG picture');
  var OpCount := Picture.ApproximateOpCount;
  Check(OpCount < 50, Format('Skia records SVG paths and effect images as draws (%d operations)', [OpCount]));
  if FindCmdLineSwitch('gpu', ['-'], True) then
    CheckGpuSurface(NativeList);

  // empty list -> clear color
  var EmptyBmp := Vcl.Graphics.TBitmap.Create;
  try
    Check(TGpRendererSkiaDelphi.RenderToBitmap(Default(TGpDisplayList), 4, 4,
      TGpRgba.Create(10, 20, 30), EmptyBmp), 'empty list bitmap true');
    Px := VclPixel(EmptyBmp, 0, 0);
    Check((Px.R = 10) and (Px.G = 20) and (Px.B = 30), 'empty list clear color');
  finally
    EmptyBmp.Free;
  end;

  Writeln('GpRendererSkiaTests PASS');
end.
