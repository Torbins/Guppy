{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpGoldenImageTests;

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

{ Step 40: golden-image pixel tests with tolerance, alpha blending,
  coverage anti-aliasing, bilinear scaling, and the headless core PNG
  encoder (40.b). This program deliberately does NOT link any
  Gp.PngImage.Vcl/Fmx backend unit: TGpPngImage must stay the core
  System.ZLib encoder here. }

uses
  System.SysUtils,
  System.Classes,
  System.Math,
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

function Near(const A, B, Tol: Integer): Boolean;
begin
  Result := Abs(A - B) <= Tol;
end;

procedure CheckPixelNear(const ACanvas: TGpCanvas; const AX, AY: Integer;
  const AR, AG, AB, ATol: Integer; const AName: string);
var
  Px: TGpRgba;
begin
  Px := ACanvas.Pixel(AX, AY);
  Check(Near(Px.R, AR, ATol) and Near(Px.G, AG, ATol) and Near(Px.B, AB, ATol), AName);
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
  Sheet := TGpCss.ParseStyleSheet(
    'html { margin: 0; padding: 0; } body { margin: 0; padding: 0; } ' + ACss);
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

function RawToBytes(const ARaw: RawByteString): TBytes;
begin
  SetLength(Result, Length(ARaw));
  if Length(ARaw) > 0 then
    Move(ARaw[1], Result[0], Length(ARaw));
end;

function Be32At(const B: TBytes; const AOff: Integer): Integer;
begin
  Result := (Integer(B[AOff]) shl 24) or (Integer(B[AOff + 1]) shl 16) or
    (Integer(B[AOff + 2]) shl 8) or Integer(B[AOff + 3]);
end;

var
  C: TGpCanvas;
  Px: TGpRgba;
  PngBytes: TBytes;
  W, H: Integer;
  Pixels: TArray<TGpRgba>;
  X, Y: Integer;

begin
  ReportMemoryLeaksOnShutdown := True;

  // ---- 40.b headless core PNG encoder (no backend unit linked) ----
  Check(TGpPngImage.PngImageClass = TGpPngImage, 'core PNG encoder is the base class');
  C := TGpCanvas.Create(4, 4, TGpRgba.Create(255, 255, 255));
  C.SetPixel(0, 0, TGpRgba.Create(255, 0, 0));
  C.SetPixel(3, 0, TGpRgba.Create(0, 255, 0));
  C.SetPixel(0, 3, TGpRgba.Create(0, 0, 255));
  C.SetPixel(3, 3, TGpRgba.Create(0, 0, 0));
  var PngRaw := C.ToPNG;
  Check(Length(PngRaw) > 40, 'headless PNG produced bytes');
  PngBytes := RawToBytes(PngRaw);
  Check((PngBytes[0] = $89) and (PngBytes[1] = $50) and (PngBytes[2] = $4E) and (PngBytes[3] = $47),
    'headless PNG signature');
  Check(Be32At(PngBytes, 16) = 4, 'headless PNG IHDR width 4');
  Check(Be32At(PngBytes, 20) = 4, 'headless PNG IHDR height 4');
  Check((PngBytes[24] = 8) and (PngBytes[25] = 2), 'headless PNG RGB8');
  Check((PngBytes[Length(PngBytes) - 4] = $AE) and (PngBytes[Length(PngBytes) - 3] = $42) and
    (PngBytes[Length(PngBytes) - 2] = $60) and (PngBytes[Length(PngBytes) - 1] = $82),
    'headless PNG IEND CRC');
  Check(TGpRendererSoft.DecodeImageBytes(PngBytes, W, H, Pixels), 'headless PNG decodes (core decoder)');
  Check((W = 4) and (H = 4), 'headless PNG roundtrip dims');
  Px := Pixels[0];
  Check((Px.R = 255) and (Px.G = 0) and (Px.B = 0), 'roundtrip pixel (0,0) red exact');
  Px := Pixels[3];
  Check((Px.R = 0) and (Px.G = 255) and (Px.B = 0), 'roundtrip pixel (3,0) green exact');
  Px := Pixels[12];
  Check((Px.R = 0) and (Px.G = 0) and (Px.B = 255), 'roundtrip pixel (0,3) blue exact');
  Px := Pixels[15];
  Check((Px.R = 0) and (Px.G = 0) and (Px.B = 0), 'roundtrip pixel (3,3) black exact');
  Px := Pixels[5];
  Check((Px.R = 255) and (Px.G = 255) and (Px.B = 255), 'roundtrip clear white');

  // RenderPNG + TGpBitmap.ToPNG headless too
  var Png2 := TGpRendererSoft.RenderPNG(Default(TGpDisplayList), 3, 2, TGpRgba.Create(10, 20, 30));
  Check(Length(Png2) > 40, 'RenderPNG headless bytes');
  Check(TGpRendererSoft.DecodeImageBytes(RawToBytes(Png2), W, H, Pixels), 'RenderPNG decodes');
  Check((W = 3) and (H = 2) and (Pixels[0].R = 10) and (Pixels[0].G = 20) and (Pixels[0].B = 30),
    'RenderPNG pixel exact');
  var Bmp := TGpBitmap.Create(2, 2, TGpRgba.Create(200, 100, 50));
  try
    Check(Length(Bmp.ToPNG) > 40, 'TGpBitmap headless PNG');
    Check(TGpRendererSoft.DecodeImageBytes(RawToBytes(Bmp.ToPNG), W, H, Pixels),
      'TGpBitmap PNG decodes');
    Check((Pixels[0].R = 200) and (Pixels[0].G = 100) and (Pixels[0].B = 50), 'TGpBitmap PNG pixel');
  finally
    Bmp.Free;
  end;

  // ---- 40.a alpha blending ----
  C := TGpCanvas.Create(4, 4, TGpRgba.Create(255, 255, 255));
  C.BlendPixel(1, 1, TGpRgba.Create(255, 0, 0, 128));
  CheckPixelNear(C, 1, 1, 255, 127, 127, 2, 'BlendPixel 50% red over white');
  C.FillRect(TGpLayoutRect.Create(2, 2, 2, 2), TGpRgba.Create(0, 0, 255, 128));
  CheckPixelNear(C, 2, 2, 127, 127, 255, 2, 'FillRect translucent blends');
  C.BlendPixel(0, 0, TGpRgba.Create(0, 0, 0, 0));
  CheckPixelNear(C, 0, 0, 255, 255, 255, 0, 'BlendPixel alpha 0 is no-op');
  C.BlendPixel(0, 1, TGpRgba.Create(0, 0, 0, 255));
  CheckPixelNear(C, 0, 1, 0, 0, 0, 0, 'BlendPixel alpha 255 overwrites');
  var C2 := TGpCanvas.Create(2, 2, TGpRgba.Create(0, 0, 0, 0));
  C2.BlendPixel(0, 0, TGpRgba.Create(255, 0, 0, 128));
  Px := C2.Pixel(0, 0);
  Check((Px.A = 128) and (Px.R = 255) and (Px.G = 0), 'blend over transparent keeps src color+alpha');

  // TGpBitmap / TGpRenderTarget blending parity
  var Bmp2 := TGpBitmap.Create(2, 2, TGpRgba.Create(255, 255, 255));
  try
    Bmp2.BlendPixel(0, 0, TGpRgba.Create(255, 0, 0, 128));
    Px := Bmp2.Pixel(0, 0);
    Check(Near(Px.G, 127, 2), 'TGpBitmap BlendPixel');
    Bmp2.FillRect(TGpLayoutRect.Create(0.5, 0, 1, 1), TGpRgba.Create(0, 0, 0, 255));
    Px := Bmp2.Pixel(0, 0);
    Check(Near(Px.R, 127, 3), 'TGpBitmap fractional FillRect coverage');
  finally
    Bmp2.Free;
  end;
  var Target := TGpRenderTarget.Create(2, 2, TGpRgba.Create(255, 255, 255));
  try
    Target.BlendPixel(1, 1, TGpRgba.Create(0, 255, 0, 128));
    Px := Target.Pixel(1, 1);
    Check(Near(Px.R, 127, 2) and Near(Px.G, 255, 2), 'TGpRenderTarget BlendPixel');
  finally
    Target.Free;
  end;

  // ---- 40.a fractional-rect coverage AA ----
  C := TGpCanvas.Create(4, 2, TGpRgba.Create(255, 255, 255));
  C.FillRect(TGpLayoutRect.Create(0.5, 0, 2, 2), TGpRgba.Create(0, 0, 0, 255));
  CheckPixelNear(C, 0, 0, 127, 127, 127, 3, 'left edge half coverage');
  CheckPixelNear(C, 1, 0, 0, 0, 0, 0, 'interior full coverage');
  CheckPixelNear(C, 2, 0, 127, 127, 127, 3, 'right edge half coverage');
  CheckPixelNear(C, 3, 0, 255, 255, 255, 0, 'outside untouched');
  C := TGpCanvas.Create(2, 2, TGpRgba.Create(255, 255, 255));
  C.FillRect(TGpLayoutRect.Create(0.5, 0.5, 1, 1), TGpRgba.Create(0, 0, 0, 255));
  for Y := 0 to 1 do
    for X := 0 to 1 do
      CheckPixelNear(C, X, Y, 191, 191, 191, 3, 'quarter coverage each pixel');

  // ---- 40.a rounded-rect AA (rendered scene) ----
  C := RenderHtml(
    '<div id="root"><div class="a"></div></div>',
    '#root { margin: 0; padding: 0; } .a { width: 40px; height: 40px; margin: 0; padding: 0; background-color: red; border-radius: 20px; }',
    60, 60);
  var Partial := 0;
  var FullRed := 0;
  for Y := 0 to 59 do
    for X := 0 to 59 do
    begin
      Px := C.Pixel(X, Y);
      if (Px.R > 200) and (Px.G > 40) and (Px.G < 215) then
        Inc(Partial);
      if (Px.R > 200) and (Px.G < 40) then
        Inc(FullRed);
    end;
  Check(FullRed > 400, 'rounded rect interior painted');
  Check(Partial > 5, 'rounded corner arc has AA partial-coverage pixels');

  // ---- 40.a path AA (SVG polygon diagonal) ----
  C := RenderHtml(
    '<div id="root"><svg width="20" height="20"><polygon points="0,20 20,20 0,0" fill="black"/></svg></div>',
    '#root { margin: 0; padding: 0; } svg { display: block; }',
    24, 24);
  var MidGray := 0;
  for Y := 0 to 23 do
    for X := 0 to 23 do
    begin
      Px := C.Pixel(X, Y);
      if (Px.R > 60) and (Px.R < 195) and (Px.R = Px.G) and (Px.G = Px.B) then
        Inc(MidGray);
    end;
  Check(MidGray > 3, 'polygon diagonal has AA mid-gray pixels');

  // ---- 40.a bilinear image scaling ----
  var ImgPng: TGpPngImage := TGpPngImage.CreateRgb8(2, 1);
  try
    ImgPng.SetPixelRgb(0, 0, 0, 0, 0);
    ImgPng.SetPixelRgb(1, 0, 255, 255, 255);
    var ImgBytes := RawToBytes(ImgPng.SaveToRawByteString);
    C := RenderHtml(
      '<div id="root"><img src="data:image/png;base64,' + Base64Encode(ImgBytes) + '"></div>',
      '#root { margin: 0; padding: 0; } img { width: 4px; height: 1px; margin: 0; }',
      10, 30);
    // find the image row (first non-white row), then sample its quarters
    var RowY := -1;
    for Y := 0 to 29 do
      for X := 0 to 9 do
      begin
        Px := C.Pixel(X, Y);
        if (Px.R < 250) or (Px.G < 250) then
          if RowY < 0 then RowY := Y;
      end;
    Check(RowY >= 0, 'scaled image row found');
    var ScanX0 := -1;
    for X := 0 to 9 do
    begin
      Px := C.Pixel(X, RowY);
      if Px.R < 250 then
      begin
        ScanX0 := X;
        Break;
      end;
    end;
    Check(ScanX0 >= 0, 'scaled image start found');
    CheckPixelNear(C, ScanX0, RowY, 0, 0, 0, 40, 'bilinear left edge dark');
    Px := C.Pixel(ScanX0 + 1, RowY);
    Check((Px.R > 30) and (Px.R < 110), 'bilinear interior blends (not nearest)');
    Px := C.Pixel(ScanX0 + 3, RowY);
    Check(Px.R > 200, 'bilinear right edge light');
  finally
    ImgPng.Free;
  end;

  // ---- 40.c golden PPM bytes (exact) ----
  C := TGpCanvas.Create(2, 2, TGpRgba.Create(255, 255, 255));
  var GoldenBytes: TBytes;
  SetLength(GoldenBytes, 23);
  var HeaderAnsi := AnsiString('P6' + #10 + '2 2' + #10 + '255' + #10);
  Move(HeaderAnsi[1], GoldenBytes[0], Length(HeaderAnsi));
  GoldenBytes[11] := 255; GoldenBytes[12] := 0; GoldenBytes[13] := 0;
  GoldenBytes[14] := 0; GoldenBytes[15] := 255; GoldenBytes[16] := 0;
  GoldenBytes[17] := 0; GoldenBytes[18] := 0; GoldenBytes[19] := 255;
  GoldenBytes[20] := 255; GoldenBytes[21] := 255; GoldenBytes[22] := 255;
  var GoldenPpm: RawByteString;
  SetLength(GoldenPpm, Length(GoldenBytes));
  Move(GoldenBytes[0], GoldenPpm[1], Length(GoldenBytes));
  C.SetPixel(0, 0, TGpRgba.Create(255, 0, 0));
  C.SetPixel(1, 0, TGpRgba.Create(0, 255, 0));
  C.SetPixel(0, 1, TGpRgba.Create(0, 0, 255));
  Check(C.ToPPM = GoldenPpm, 'golden PPM bytes exact');

  // ---- 40.c golden scene pixels with tolerance ----
  C := RenderHtml(
    '<div id="root"><div class="a"></div><div class="b"></div></div>',
    '#root { margin: 0; padding: 0; }' +
    '.a { width: 30px; height: 20px; margin: 0; padding: 0; background-color: #336699; border: 2px solid black; }' +
    '.b { width: 20px; height: 10px; margin: 5px 0 0 10px; padding: 0; background-color: rgb(200, 100, 50); border-radius: 5px; }',
    60, 60);
  var FoundA := 0;
  for Y := 0 to 59 do
    for X := 0 to 59 do
    begin
      Px := C.Pixel(X, Y);
      if Near(Px.R, $33, 4) and Near(Px.G, $66, 4) and Near(Px.B, $99, 4) then
        Inc(FoundA);
    end;
  Check(FoundA > 400, 'golden scene .a interior color present');
  var FoundB := 0;
  for Y := 0 to 59 do
    for X := 0 to 59 do
    begin
      Px := C.Pixel(X, Y);
      if Near(Px.R, 200, 4) and Near(Px.G, 100, 4) and Near(Px.B, 50, 4) then
        Inc(FoundB);
    end;
  Check(FoundB > 100, 'golden scene .b interior color present');
  CheckPixelNear(C, 59, 0, 255, 255, 255, 0, 'golden scene untouched corner white');

  Writeln('GpGoldenImageTests PASS');
end.
