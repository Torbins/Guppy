{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpRender39Tests;

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

{ 39.a/39.b/39.c paint tests: borders, text (WinGDI glyphs + decorations)
  and images (core PNG decoder + IGpImageSink routing) in TGpRendererSoft. }

uses
  System.SysUtils,
  System.Classes,
  System.IOUtils,
  System.Math,
  System.NetEncoding,
  Winapi.D2D1,
  Vcl.Graphics,
  Vcl.Imaging.pngimage,
  Gp.Svg.Raster in '..\..\src\Gp.RendererSoft\Gp.Svg.Raster.pas',
  Gp.Svg.FilterRaster in '..\..\src\Gp.RendererSoft\Gp.Svg.FilterRaster.pas',
  Gp.Svg.EffectRaster in '..\..\src\Gp.RendererSoft\Gp.Svg.EffectRaster.pas',
  Gp.RendererSoft in '..\..\src\Gp.RendererSoft\Gp.RendererSoft.pas',
  Gp.RendererDirect2D in '..\..\src\Gp.RendererSoft\Gp.RendererDirect2D.pas',
  Gp.RendererVcl in '..\..\src\Gp.RendererSoft\Gp.RendererVcl.pas',
  Gp.Color in '..\..\src\Gp.Base\Gp.Color.pas',
  Gp.PngImage in '..\..\src\Gp.RendererSoft\Gp.PngImage.pas',
  Gp.PngImage.Vcl in '..\..\src\Gp.RendererSoft\Gp.PngImage.Vcl.pas',
  Gp.Svg.Paint in '..\..\src\Gp.Render\Gp.Svg.Paint.pas',
  Gp.Svg.Filter in '..\..\src\Gp.Render\Gp.Svg.Filter.pas',
  Gp.Render in '..\..\src\Gp.Render\Gp.Render.pas',
  Gp.Svg.Geometry in '..\..\src\Gp.Layout\Gp.Svg.Geometry.pas',
  Gp.Svg.BoxGeometry in '..\..\src\Gp.Layout\Gp.Svg.BoxGeometry.pas',
  Gp.Svg.Text in '..\..\src\Gp.Layout\Gp.Svg.Text.pas',
  Gp.Svg.Layout in '..\..\src\Gp.Layout\Gp.Svg.Layout.pas',
  Gp.Svg.Clip in '..\..\src\Gp.Layout\Gp.Svg.Clip.pas',
  Gp.Layout in '..\..\src\Gp.Layout\Gp.Layout.pas',
  Gp.Viewport in '..\..\src\Gp.Layout\Gp.Viewport.pas',
  Gp.Text in '..\..\src\Gp.Text\Gp.Text.pas',
  Gp.HarfBuzz.Api in '..\..\src\Gp.Text\Gp.HarfBuzz.Api.pas',
  Gp.Text.HarfBuzz in '..\..\src\Gp.Text\Gp.Text.HarfBuzz.pas',
  Gp.Text.WinFontFiles in '..\..\src\Gp.Text\Gp.Text.WinFontFiles.pas',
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

type
  TFakeImageSink = class(TInterfacedObject, IGpImageSink)
  public
    function DecodeImage(const ABytes: TBytes; out AWidth, AHeight: Integer;
      out APixels: TArray<TGpRgba>): Boolean;
  end;

function TFakeImageSink.DecodeImage(const ABytes: TBytes; out AWidth, AHeight: Integer;
  out APixels: TArray<TGpRgba>): Boolean;
begin
  // 1x1 half-transparent green regardless of the (staged JPEG) bytes
  AWidth := 1;
  AHeight := 1;
  SetLength(APixels, 1);
  APixels[0] := TGpRgba.Create(0, 255, 0, 128);
  Result := Length(ABytes) > 0;
end;

procedure Check(Condition: Boolean; const Name: string);
begin
  if not Condition then begin Writeln('FAIL ', Name); Halt(1); end;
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

function MakePng22Bytes: TBytes;
var
  Png: TGpPngImage;
  Raw: RawByteString;
begin
  Png := TGpPngImage.CreateRgb8(2, 2);
  try
    Png.SetPixelRgb(0, 0, 255, 0, 0);
    Png.SetPixelRgb(1, 0, 0, 255, 0);
    Png.SetPixelRgb(0, 1, 0, 0, 255);
    Png.SetPixelRgb(1, 1, 255, 255, 255);
    Raw := Png.SaveToRawByteString;
    SetLength(Result, Length(Raw));
    if Length(Raw) > 0 then
      Move(Raw[1], Result[0], Length(Raw));
  finally
    Png.Free;
  end;
end;

// bounding box of pixels matching AKind (0=red, 1=blue, 3=non-white);
// false when none match. Paint tests stay position-agnostic (staged
// root offsets from html/body margins are not pixel contracts).
function ColorBBox(const ACanvas: TGpCanvas; const AW, AH, AKind: Integer;
  out AMinX, AMinY, AMaxX, AMaxY: Integer): Boolean;
var
  X, Y: Integer;
  Px: TGpRgba;
  Hit: Boolean;
begin
  Result := False;
  AMinX := AW; AMinY := AH; AMaxX := -1; AMaxY := -1;
  for Y := 0 to AH - 1 do
    for X := 0 to AW - 1 do
    begin
      Px := ACanvas.Pixel(X, Y);
      case AKind of
        0: Hit := (Px.R > 200) and (Px.G < 80) and (Px.B < 80);
        1: Hit := (Px.B > 200) and (Px.R < 80) and (Px.G < 80);
      else
        Hit := (Px.R < 250) or (Px.G < 250) or (Px.B < 250);
      end;
      if Hit then
      begin
        Result := True;
        if X < AMinX then AMinX := X;
        if Y < AMinY then AMinY := Y;
        if X > AMaxX then AMaxX := X;
        if Y > AMaxY then AMaxY := Y;
      end;
    end;
end;

function CountDark(const ACanvas: TGpCanvas; const AW, AH: Integer): Integer;
var
  X, Y: Integer;
  Px: TGpRgba;
begin
  Result := 0;
  for Y := 0 to AH - 1 do
    for X := 0 to AW - 1 do
    begin
      Px := ACanvas.Pixel(X, Y);
      if (Px.R < 128) and (Px.G < 128) and (Px.B < 128) then
        Inc(Result);
    end;
end;

procedure TestCorePng;
const
  Adam7 = 'iVBORw0KGgoAAAANSUhEUgAAAAkAAAAJAgMAAAHq+N4VAAAADFBMVEX/AAAA/wAAAP///wDWAo97AAAA' +
    'A3RSTlMAUKCWGzpiAAAABUlEQVR4nGNgYBBm010AAAA0SURBVGZgZGBhYGRgXsDEwLiAUekegxIDQzlTGsssxrvMnEwdHQ0sSgzXGDsY' +
    'fjCnCb4GAK2gCk57GDyUAAAAAElFTkSuQmCC';
  Rgb16 = 'iVBORw0KGgoAAAANSUhEUgAAAAIAAAABEAIAAAAr0DSeAAAABnRSTlMSNKvNVnjFOyKMAAAABUlEQVR4nGMQMro8mnMA' +
    'AAAOSURBVFl9NqxCyBREAgAeqAUagEsIuwAAAABJRU5ErkJggg==';
  Gray = 'iVBORw0KGgoAAAANSUhEUgAAAAMAAAABAgAAAAB0O1PJAAAAAnRSTlMAA++anIIAAAAFSURBVHicY7AA3Ox3GgAAAAVJREFU' +
    'AAA6ADk6dbGHAAAAAElFTkSuQmCC';
  BadFilter = 'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABAQAAAAA3bvkkAAAABUlEQVR4nGNtAOh6zEgAAAAFSURBVAAAjACGoHidOAAA' +
    'AABJRU5ErkJggg==';
  TruncatedZlib = 'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABAQAAAAA3bvkkAAAABUlEQVR4nGNoAJUNOA0AAAADSURBVAAAgvp8rK4AAAAASUVORK5CYII=';
var
  W, H: Integer;
  Pixels: TArray<TGpRgba>;
  Palette: array[0..3] of TGpRgba;

  procedure Reject(const ABytes: TBytes; const AName: string);
  begin
    Check(not TGpRendererSoft.DecodeImageBytes(ABytes, W, H, Pixels), AName);
    Check((W = 0) and (H = 0) and (Pixels = nil), AName + ' clears outputs');
  end;

begin
  var Bytes := TNetEncoding.Base64.DecodeStringToBytes(Adam7);
  Check(TGpRendererSoft.DecodeImageBytes(Bytes, W, H, Pixels) and (W = 9) and (H = 9),
    'Adam7 2-bit indexed split-IDAT PNG decodes');
  Palette[0] := TGpRgba.Create(255, 0, 0, 0);
  Palette[1] := TGpRgba.Create(0, 255, 0, 80);
  Palette[2] := TGpRgba.Create(0, 0, 255, 160);
  Palette[3] := TGpRgba.Create(255, 255, 0);
  for var Y := 0 to H - 1 do
    for var X := 0 to W - 1 do
      Check(Pixels[Y * W + X] = Palette[(X + 2 * Y + X * Y) mod 4], 'Adam7 pass/filter/palette pixel');

  Bytes[29] := Bytes[29] xor 1;
  Reject(Bytes, 'invalid PNG chunk CRC');
  Bytes := TNetEncoding.Base64.DecodeStringToBytes(Adam7);
  SetLength(Bytes, Length(Bytes) - 12);
  Reject(Bytes, 'missing PNG IEND');
  Reject(TNetEncoding.Base64.DecodeStringToBytes(BadFilter), 'invalid PNG scanline filter');
  Reject(TNetEncoding.Base64.DecodeStringToBytes(TruncatedZlib), 'truncated PNG zlib checksum');

  Check(TGpRendererSoft.DecodeImageBytes(TNetEncoding.Base64.DecodeStringToBytes(Rgb16), W, H, Pixels),
    '16-bit RGB transparency PNG decodes');
  Check((Pixels[0] = TGpRgba.Create($12, $AB, $56, 0)) and (Pixels[1] = TGpRgba.Create($12, $AB, $56)),
    'truecolor tRNS comparison uses the full sample depth');
  Check(TGpRendererSoft.DecodeImageBytes(TNetEncoding.Base64.DecodeStringToBytes(Gray), W, H, Pixels),
    'packed grayscale transparency PNG decodes');
  Check((Pixels[1] = TGpRgba.Create(255, 255, 255, 0)) and (Pixels[2] = TGpRgba.Create(170, 170, 170)),
    'grayscale tRNS and packed samples');
  Check(TGpRendererSoft.BilinearSample(Pixels, W, H, 1.5, 0) = TGpRgba.Create(170, 170, 170, 128),
    'scaling ignores the RGB channels of transparent pixels');
end;

procedure TestFallbackCarets;
begin
  var Doc := TGpDocument.Parse('<style>body { margin:0 } #text { font:24px Arial; width:100px;' +
    'transform:translate(45px,30px); transform-origin:0 0 }</style><div id="text">A   B</div>');
  var View := TGpViewport.Create(180, 100, TGpPositionedFontOverride.Some(nil));
  try
    View.AttachToDocument(Doc);
    var Node := Doc.GetElementById('text').FirstChild;
    var Offset := 0;
    var Found := False;
    for var X := 46 to 110 do
    begin
      var Range := Doc.CaretRangeFromPoint(X, 43);
      try
        if (Range <> nil) and (Range.StartContainer = Node) then
        begin
          Check((Range.StartOffset <> 2) and (Range.StartOffset <> 3),
            'GDI caret never lands inside omitted whitespace');
          Found := Found or (Range.StartOffset = 4);
          Offset := Max(Offset, Range.StartOffset);
        end;
      finally
        Range.Free;
      end;
    end;
    Check(Found and (Offset = 5), 'GDI caret follows the transform and includes the text end');
    var Outside := Doc.CaretRangeFromPoint(5, 13);
    try
      Check(Outside = nil, 'untransformed text location does not hit');
    finally
      Outside.Free;
    end;
  finally
    View.Free;
    Doc.Free;
  end;
end;

procedure TestTextCarets;
var
  Doc: TGpDocument;
  View: TGpViewport;

  function FindBox(ABox: TGpBox; const ANode: TGpNode): TGpBox;
  begin
    if ABox.SourceNode = ANode then Exit(ABox);
    for var I := 0 to ABox.ChildCount - 1 do
    begin
      Result := FindBox(ABox.Child(I), ANode);
      if Result <> nil then Exit;
    end;
    Result := nil;
  end;

  function TextBox(const AId: string): TGpBox;
  begin
    Result := FindBox(View.RootBox, Doc.GetElementById(AId).FirstChild);
    Check(Result <> nil, AId + ' has a text box');
  end;

  procedure CheckCaret(const APoint: TGpPointF; ABox: TGpBox; AOffset: Integer; const AName: string);
  begin
    var Range := Doc.CaretRangeFromPoint(APoint.X, APoint.Y);
    try
      Check(Range <> nil, AName + ': no range');
      Check(Range.StartContainer = ABox.SourceNode, AName + ': wrong source node');
      Check(Range.StartOffset = AOffset, AName + ': offset ' + IntToStr(Range.StartOffset));
    finally
      Range.Free;
    end;
  end;

  function SvgPoint(ABox: TGpBox; AHit: Integer; AX: Double): TGpPointF;
  begin
    Check(AHit < Length(ABox.SvgGeometry^.TextHits), 'SVG text has a placed hit region');
    var Hit := ABox.SvgGeometry^.TextHits[AHit];
    var FromGlyph: TGpMatrix;
    Check(Hit.ToGlyph.TryInverse(FromGlyph), 'SVG glyph has an invertible transform');
    Result := (ABox.SvgMatrix * FromGlyph).TransformPoint(
      TGpPointF.Create(AX * Hit.Bounds.Width, Hit.Bounds.Top + Hit.Bounds.Height * 0.6));
  end;

begin
  Doc := TGpDocument.Parse('<style>html,body,p { margin:0 } p,text { font:30px Fixture,Arial }' +
    '#turn { width:40px; transform-origin:left top; transform:translate(90px,30px) rotate(90deg) }' +
    '#collapse { position:absolute; top:60px; left:120px } svg { position:absolute; top:115px; left:0 }</style>' +
    '<p id="turn">ffi</p><p id="collapse">f   i</p>' +
    '<svg width="320" height="190">' +
    '<text id="positioned" x="10 65 115" y="38" rotate="0 20 -10">ffi</text>' +
    '<text id="relative" x="180" y="38" dx="0 20" dy="0 12" rotate="0 30">ffi</text>' +
    '<text id="normalized" x="10" y="82">  f   <tspan id="after">  i</tspan></text>' +
    '<text x="220" y="122" style="direction:rtl;font-family:Arial"><tspan id="right">&#x5D0;&#x5D1;</tspan>' +
    '<tspan id="middle">XY</tspan><tspan id="left">&#x5D2;&#x5D3;</tspan></text>' +
    '<text><textPath id="path" path="M10 180 L150 142" startOffset="20" rotate="12">ffi</textPath></text></svg>');
  View := TGpViewport.Create(360, 320);
  try
    View.AttachToDocument(Doc);
    var Turn := TextBox('turn');
    var Frag := Turn.TextFragment(0);
    CheckCaret(TGpPointF.Create(90 - (Frag.Rect.Top + Frag.Rect.Height / 2),
      30 + Frag.Rect.Left + Frag.Rect.Width / 3), Turn, 1, 'rotated HTML caret reaches inside a ligature');
    var Collapsed := TextBox('collapse');
    var Blank := Collapsed.TextFragment(1);
    CheckCaret(TGpPointF.Create(Blank.Rect.Left + Blank.Rect.Width * 0.8, Blank.Rect.Top + Blank.Rect.Height / 2),
      Collapsed, 4, 'collapsed HTML whitespace maps to the end of its source span');

    var Positioned := TextBox('positioned');
    Check(Length(Positioned.SvgGeometry^.TextHits) = 3, 'interior SVG positions split a discretionary ligature');
    var Second := SvgPoint(Positioned, 1, 0.25);
    var Third := SvgPoint(Positioned, 2, 0.25);
    Check((Second.X > 60) and (Third.X > 110), 'positioned SVG glyphs use the interior x values');
    CheckCaret(Second, Positioned, 1, 'second positioned SVG glyph keeps its UTF-16 offset');
    CheckCaret(Third, Positioned, 2, 'rotated SVG glyph keeps its UTF-16 offset');
    var Relative := TextBox('relative');
    Check(Length(Relative.SvgGeometry^.TextHits) >= 2, 'relative positioning also splits a ligature');
    var A := SvgPoint(Relative, 0, 0);
    var B := SvgPoint(Relative, 1, 0);
    var C := SvgPoint(Relative, 1, 0.75);
    Check((B.X > A.X + 20) and (B.Y > A.Y + 8) and (C.Y > B.Y + 1),
      'relative positioning applies dx, dy and clockwise rotation');

    var Normalized := TextBox('normalized');
    CheckCaret(SvgPoint(Normalized, 0, 0.1), Normalized, 2, 'SVG drops leading whitespace without losing offsets');
    CheckCaret(SvgPoint(Normalized, 1, 0.85), Normalized, 6, 'SVG collapsed space belongs to the preceding text node');
    var After := TextBox('after');
    CheckCaret(SvgPoint(After, 0, 0.15), After, 2, 'SVG skips adjacent whitespace across tspan');

    var Left := TextBox('left');
    var Middle := TextBox('middle');
    var Right := TextBox('right');
    Check((Left.Rect.Right <= Middle.Rect.Left + 1) and (Middle.Rect.Right <= Right.Rect.Left + 1),
      'SVG bidi visual order spans multiple tspans');
    CheckCaret(SvgPoint(Left, 1, 0.15), Left, 2, 'RTL glyph caret follows visual direction');

    var Path := TextBox('path');
    Check(Length(Path.SvgGeometry^.TextHits) = 1, 'undisturbed SVG text path retains its ligature');
    CheckCaret(SvgPoint(Path, 0, 0.33), Path, 1, 'rotated text path maps to the interior ligature caret');
    Writeln('B3.3 text caret PASS');
  finally
    View.Free;
    Doc.Free;
  end;
end;

procedure TestPositionedText(const ADll, AFont: string);
var
  Primary, Fallback: IGpPositionedTextShaper;
  LateFontReady: Boolean;

  function FindText(ABox: TGpBox; const ASource: TGpNode): TGpBox;
  begin
    if (ABox.SourceNode = ASource) and (ABox.TextFragmentCount > 0) then
      Exit(ABox);
    for var I := 0 to ABox.ChildCount - 1 do
    begin
      Result := FindText(ABox.Child(I), ASource);
      if Result <> nil then Exit;
    end;
    Result := nil;
  end;

begin
  var LibraryResult := TGpHarfBuzz.Load(ADll);
  Check(not LibraryResult.IsError, 'load pinned B3 DLL');
  var Hb := LibraryResult.Value;
  var FaceResult := TGpHarfBuzz.OpenFace(Hb, TFile.ReadAllBytes(AFont), 0);
  Check(not FaceResult.IsError and Supports(FaceResult.Value, IGpPositionedTextShaper, Primary),
    'open ligature fixture');
  var Installed := TGpWinFontFiles.ResolveInstalled('Arial', DWRITE_FONT_WEIGHT_NORMAL,
    DWRITE_FONT_STRETCH_NORMAL, DWRITE_FONT_STYLE_NORMAL);
  Check(not Installed.IsError, 'read installed fallback font');
  var FontData := Installed.Value;
  FaceResult := TGpHarfBuzz.OpenFace(Hb, FontData.Bytes, FontData.FaceIndex);
  Check(not FaceResult.IsError and Supports(FaceResult.Value, IGpPositionedTextShaper, Fallback),
    'open fallback face');

  var Engine := TGpTextEngine.Shared;
  var SavedLookup := Engine.PositionedFonts;
  var SavedSink := Engine.Sink;
  Engine.Sink := TGpWinGdiFontSink.Create;
  LateFontReady := False;
  Engine.PositionedFonts :=
    function(const AFamily: string; const ARequest: TGpFontRequest): IGpPositionedTextShaper
    begin
      Result := nil;
      if SameText(AFamily, 'Fixture') and LateFontReady then Result := Primary;
      if SameText(AFamily, 'Arial') then Result := Fallback;
    end;
  var Doc := TGpDocument.Parse('<style>html,body,p { margin:0 } p, text { font: 30px Fixture, Arial } ' +
    '#words { width:32px } #hyphen { width:42px; font-family:Arial }</style>' +
    '<p id="words">ffi ffi</p><p id="mixed">ffi &#x633;&#x644;&#x627;&#x645; x&#x301;</p><p id="hyphen">ffi-ffi</p>' +
    '<svg width="150" height="60"><path id="route" d="M 4,45 Q 60,8 146,37" fill="none"/>' +
    '<text><textPath href="#route">ffi</textPath></text></svg>');
  var View := TGpViewport.Create(160, 240);
  try
    View.AttachToDocument(Doc);
    var Node := Doc.GetElementById('words').FirstChild;
    var Box := FindText(View.RootBox, Node);
    Check(Box <> nil, 'fallback text laid out');
    var Before := Box.TextFragment(0);
    Check(Before.Positioned.Run.Face = Fallback as IGpPositionedFontFace, 'late font uses fallback first');
    LateFontReady := True;
    TGpTextEngine.NotifyFontsChanged;
    Box := FindText(View.RootBox, Node);
    Check((Box <> nil) and (Box.TextFragmentCount = 2), 'two words laid out');
    var First := Box.TextFragment(0);
    var Second := Box.TextFragment(1);
    Check((First.Positioned.Run.Face = Primary as IGpPositionedFontFace) and
      (Length(First.Positioned.Run.Glyphs) = 1) and (Length(First.Positioned.Clusters) = 1),
      'late font rebuilds layout with a single ligature cluster');
    Check((Second.Rect.Top > First.Rect.Top) and (Second.Offset = 4), 'positioned advances wrap words');
    var HyphenBox := FindText(View.RootBox, Doc.GetElementById('hyphen').FirstChild);
    Check((HyphenBox <> nil) and (HyphenBox.TextFragmentCount = 2), 'break inside a shaped span');
    var Prefix := HyphenBox.TextFragment(0);
    var Suffix := HyphenBox.TextFragment(1);
    Check((Prefix.Text = 'ffi-') and (Suffix.Text = 'ffi') and (Suffix.Rect.Top > Prefix.Rect.Top) and
      (Suffix.Positioned.Run.Text = 'ffi-ffi') and (Suffix.Positioned.Run.TextStart = 4) and
      (Suffix.Positioned.Run.Glyphs[0].Cluster = 4) and
      (Suffix.Positioned.Clusters[0].Start = 0) and (Suffix.Positioned.Origins[0].X = 0),
      'safe slice retains absolute source clusters and rebases the line origin');
    var Caret := Doc.CaretRangeFromPoint(First.Rect.Left + First.Rect.Width * 0.25,
      First.Rect.Top + First.Rect.Height / 2);
    try
      Check((Caret <> nil) and (Caret.StartContainer = Node) and (Caret.StartOffset = 1),
        'first interior ligature caret');
    finally
      Caret.Free;
    end;
    Caret := Doc.CaretRangeFromPoint(First.Rect.Left + First.Rect.Width * 0.75,
      First.Rect.Top + First.Rect.Height / 2);
    try
      Check((Caret <> nil) and (Caret.StartContainer = Node) and (Caret.StartOffset = 2),
        'second interior ligature caret');
    finally
      Caret.Free;
    end;

    Doc.GetSelection.SetBaseAndExtent(Node, 1, Node, 2);
    var Display := TGpRender.BuildDisplayList(View.RootBox);
    var Ligatures := 0;
    var FirstItem := Default(TGpRenderItem);
    var Selections := 0;
    var LigatureContours := Length(First.Positioned.Outlines[0]);
    var PathInk := False;
    var RTLInk := False;
    var MarkCluster := False;
    for var Item in Display.Items do
      if (Item.Kind = gpRenderSvgShape) and (Item.BoxKind = gpBoxInlineText) and
         (Item.PositionedRun.Face = Primary as IGpPositionedFontFace) and
         (Item.PositionedRun.Text = 'ffi') and (Item.TextOrigin.Y < Second.Rect.Bottom) then
      begin
        var Frag := Box.TextFragment(Ligatures);
        Check(SameValue(Item.TextOrigin.X, Frag.Rect.Left) and
          SameValue(Item.TextOrigin.Y, Frag.Rect.Top + Frag.BaselineOffset),
          'display-list pen and baseline match layout');
        if Ligatures = 0 then FirstItem := Item;
        Inc(Ligatures);
      end
      else if Item.Kind = gpRenderSelection then
      begin
        Check(SameValue(Item.Rect.Width, First.Rect.Width), 'selection inside ligature covers full cluster');
        Inc(Selections);
      end
      else if (Item.Kind = gpRenderSvgShape) and (Length(Item.SvgContours) > 0) then
      begin
        if Item.BoxKind = gpBoxSvgShape then
          PathInk := PathInk or (Length(Item.SvgContours) = LigatureContours)
        else if Item.PositionedRun.Direction = gtdRightToLeft then
          RTLInk := Item.PositionedRun.Face = Fallback as IGpPositionedFontFace;
      end;
    var Mixed := FindText(View.RootBox, Doc.GetElementById('mixed').FirstChild);
    for var I := 0 to Mixed.TextFragmentCount - 1 do
    begin
      var Frag := Mixed.TextFragment(I);
      if Frag.Text = 'x' + #$301 then
        MarkCluster := (Length(Frag.Positioned.Clusters) = 1) and
          (Frag.Positioned.Clusters[0].Finish = 2);
    end;
    Check((Ligatures = 2) and (Selections = 1) and RTLInk and MarkCluster and PathInk,
      'shared display list contains ligatures, selection, fallback RTL, marks and SVG text path');

    var Canvas := TGpRendererSoft.Render(Display, 160, 240, TGpRgba.Create(255, 255, 255));
    var EdgePixel := False;
    for var Y := Floor(First.Rect.Top) to Ceil(First.Rect.Bottom) - 1 do
      for var X := Floor(First.Rect.Left) to Ceil(First.Rect.Right) - 1 do
      begin
        var Pixel := Canvas.Pixel(X, Y);
        EdgePixel := EdgePixel or ((Pixel.R > 0) and (Pixel.R < $B3));
      end;
    Check(EdgePixel, 'CPU outline has fractional coverage');

    if TGpRendererDirect2D.Supported then
    begin
      var SingleGlyph := TGpDisplayList.FromItems([FirstItem]);
      var Clear := TGpRgba.Create(255, 255, 255);
      var Cpu := TGpRendererSoft.Render(SingleGlyph, 160, 180, Clear);
      var Bitmap := TBitmap.Create;
      try
        Check(TGpRendererDirect2D.RenderToBitmap(SingleGlyph, 160, 180, Clear, Bitmap),
          'Direct2D consumes the same positioned outline item');
        var CommonInk := 0;
        var CpuInk := 0;
        for var Y := Floor(First.Rect.Top) to Ceil(First.Rect.Bottom) - 1 do
          for var X := Floor(First.Rect.Left) to Ceil(First.Rect.Right) - 1 do
            if Cpu.Pixel(X, Y).R < 128 then
            begin
              Inc(CpuInk);
              if (ColorToRGB(Bitmap.Canvas.Pixels[X, Y]) and $FF) < 128 then Inc(CommonInk);
            end;
        Check((CpuInk > 0) and (CommonInk * 10 >= CpuInk * 8), 'CPU and Direct2D ink align');
        Writeln('B3 Direct2D outline PASS');
      finally
        Bitmap.Free;
      end;
    end
    else
      Writeln('B3 Direct2D check skipped (unavailable)');
    Writeln('B3 positioned text PASS');
    TestTextCarets;
  finally
    View.Free;
    Doc.Free;
    Engine.PositionedFonts := SavedLookup;
    Engine.Sink := SavedSink;
  end;
end;

var
  C: TGpCanvas;
  Px: TGpRgba;
  PngBytes: TBytes;
  DecW, DecH: Integer;
  DecPixels: TArray<TGpRgba>;
  Fake: IGpImageSink;

begin
  ReportMemoryLeaksOnShutdown := True;
  TGpImageDecoder.Sink := nil; // Direct2D registers WIC; these PNG checks exercise the core decoder.

  // ---- 39.a solid border paints all four sides inside the box rect ----
  C := RenderHtml(
    '<div id="root"><div class="a"></div></div>',
    '#root { margin: 0; padding: 0; } .a { width: 20px; height: 10px; margin: 0; padding: 0; border: 2px solid red; }',
    30, 20);
  var BX0, BY0, BX1, BY1: Integer;
  Check(ColorBBox(C, 30, 20, 0, BX0, BY0, BX1, BY1), 'border red pixels present');
  Check(BX1 - BX0 >= 19, 'border spans box width');
  Check(BY1 - BY0 >= 9, 'border spans box height');
  Px := C.Pixel(BX0 + 5, BY0);
  Check((Px.R > 200) and (Px.G < 80), 'border top row red');
  Check((C.Pixel(BX0 + 5, BY0 + 2).R > 250) and (C.Pixel(BX0 + 5, BY0 + 2).G > 250),
    'border interior stays clear below top side');
  Check((C.Pixel(BX0, BY0 + 5).R > 200) and (C.Pixel(BX0, BY0 + 5).G < 80), 'border left column red');
  Check((C.Pixel(BX1, BY0 + 5).R > 200) and (C.Pixel(BX1, BY0 + 5).G < 80), 'border right column red');
  Check((C.Pixel(BX0 + 5, BY1).R > 200) and (C.Pixel(BX0 + 5, BY1).G < 80), 'border bottom row red');

  // ---- 39.a dashed border: dash then gap along the top side ----
  C := RenderHtml(
    '<div id="root"><div class="a"></div></div>',
    '#root { margin: 0; padding: 0; } .a { width: 30px; height: 10px; margin: 0; padding: 0; border: 2px dashed blue; }',
    40, 20);
  Check(ColorBBox(C, 40, 20, 1, BX0, BY0, BX1, BY1), 'dashed border blue pixels present');
  Check((C.Pixel(BX0, BY0).B > 200) and (C.Pixel(BX0, BY0).R < 80), 'dashed top starts with dash');
  Check(C.Pixel(BX0 + 8, BY0).R > 200, 'dashed top gap after dash');

  // ---- 39.b text glyphs paint (WinGDI) and underline decoration paints ----
  C := RenderHtml(
    '<div id="root"><p>Hi</p></div>',
    '#root { margin: 0; padding: 0; } p { margin: 0; font-size: 20px; color: black; }',
    60, 40);
  Check(CountDark(C, 60, 40) > 10, 'text glyphs painted dark pixels');

  C := RenderHtml(
    '<div id="root"><p><span class="u">U</span></p></div>',
    '#root { margin: 0; padding: 0; } p { margin: 0; font-size: 20px; color: black; }' +
    '.u { text-decoration-line: underline; text-decoration-color: red; }',
    60, 40);
  var RedBelow := 0;
  var YI: Integer;
  for YI := 12 to 39 do
    for var XI := 0 to 59 do
    begin
      Px := C.Pixel(XI, YI);
      if (Px.R > 180) and (Px.G < 100) and (Px.B < 100) then
        Inc(RedBelow);
    end;
  Check(RedBelow > 3, 'underline decoration painted red below baseline');

  // ---- 39.c core PNG decoder + image paint ----
  TestCorePng;
  PngBytes := MakePng22Bytes;
  Check(TGpRendererSoft.DecodeImageBytes(PngBytes, DecW, DecH, DecPixels), 'PNG bytes decode');
  Check((DecW = 2) and (DecH = 2), 'PNG decode dimensions 2x2');
  Check(DecPixels[0].R = 255, 'PNG decode pixel (0,0) red');
  Check(DecPixels[1].G = 255, 'PNG decode pixel (1,0) green');
  Check(DecPixels[2].B = 255, 'PNG decode pixel (0,1) blue');

  C := RenderHtml(
    '<div id="root"><img src="data:image/png;base64,' + Base64Encode(PngBytes) + '"></div>',
    '#root { margin: 0; padding: 0; } img { width: 4px; height: 4px; margin: 0; }',
    10, 30);
  Check(ColorBBox(C, 10, 30, 3, BX0, BY0, BX1, BY1), 'image pixels present');
  Check((C.Pixel(BX0, BY0).R > 200) and (C.Pixel(BX0, BY0).G < 80), 'image paint (0,0) red');
  Check(C.Pixel(BX0 + 3, BY0).G > 200, 'image paint (1,0) green scaled');
  Check(C.Pixel(BX0, BY0 + 3).B > 200, 'image paint (0,1) blue scaled');

  var Img := '<img src="data:image/png;base64,' + Base64Encode(PngBytes) + '">';
  C := RenderHtml(Img, 'img { display: block; width: 8px; height: 6px; ' +
    'object-fit: scale-down; object-position: right 1px bottom 2px; }', 12, 10);
  Check(C.Pixel(5, 2) = TGpRgba.Create(255, 0, 0), 'scale-down positions the natural-size image from the right/bottom');
  Check(C.Pixel(4, 2) = TGpRgba.Create(255, 255, 255), 'scale-down leaves the rest of the box clear');
  C := RenderHtml(Img, 'img { display: block; visibility: hidden; width: 4px; height: 4px; }', 12, 10);
  Check(not ColorBBox(C, 12, 10, 3, BX0, BY0, BX1, BY1), 'hidden raster img does not paint');

  // ---- 39.c IGpImageSink routing: non-PNG bytes go to the sink, alpha blends ----
  Fake := TFakeImageSink.Create;
  TGpImageDecoder.Sink := Fake;
  try
    C := RenderHtml(
      '<div id="root"><img src="data:image/jpeg;base64,/9j/FAKE"></div>',
      '#root { margin: 0; padding: 0; } img { width: 2px; height: 2px; margin: 0; }',
      10, 30);
    Check(ColorBBox(C, 10, 30, 3, BX0, BY0, BX1, BY1), 'sink image pixels present');
    Px := C.Pixel(BX0, BY0);
    Check((Px.G > 200) and (Px.R > 90) and (Px.R < 180), 'sink image alpha-blended over white');
  finally
    TGpImageDecoder.Sink := nil;
    Fake := nil;
  end;

  TestFallbackCarets;
  var HbDll := GetEnvironmentVariable('GP_HARFBUZZ_B3_DLL');
  if HbDll <> '' then
    TestPositionedText(HbDll, GetEnvironmentVariable('GP_HARFBUZZ_B3_FONT'));
  Writeln('GpRender39Tests PASS');
end.
