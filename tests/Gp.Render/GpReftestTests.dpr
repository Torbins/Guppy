{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpReftestTests;

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

{ 37.i reftest harness (staged): renders HTML+CSS through
  TGpStyledTree -> TGpBox -> TGpLayout.LayoutBlock -> TGpRender ->
  TGpRendererSoft and pixel-compares against a reference document
  rendered the same way. Cases assert exact equality (diff count 0)
  unless a tolerance is given; text cases are excluded until glyph
  paint exists (39.b). }

uses
  System.SysUtils,
  System.Classes,
  Vcl.Imaging.pngimage,
  Gp.RendererSoft in '..\..\src\Gp.RendererSoft\Gp.RendererSoft.pas',
  Gp.Color in '..\..\src\Gp.Base\Gp.Color.pas',
  Gp.PngImage in '..\..\src\Gp.RendererSoft\Gp.PngImage.pas',
  Gp.PngImage.Vcl in '..\..\src\Gp.RendererSoft\Gp.PngImage.Vcl.pas',
  Gp.Render in '..\..\src\Gp.Render\Gp.Render.pas',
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

function RenderHtml(const AHtml, ACss: string; const AW, AH: Integer): TGpCanvas;
var
  Doc: TGpDocument;
  Sheet: TGpCssStyleSheet;
  Sheets: TArray<TGpCssStyleSheet>;
  Styled: TGpStyledTree;
  Box: TGpBox;
begin
  Doc := TGpDocument.Parse(AHtml);
  Sheet := TGpCss.ParseStyleSheet(ACss);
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

procedure CheckRefEq(const ACase, AActualHtml, AActualCss, ARefHtml, ARefCss: string;
  const AW, AH: Integer);
var
  A, B: TGpCanvas;
  X, Y: Integer;
  PA, PB: TGpRgba;
  Diff: Integer;
begin
  A := RenderHtml(AActualHtml, AActualCss, AW, AH);
  B := RenderHtml(ARefHtml, ARefCss, AW, AH);
  Diff := 0;
  for Y := 0 to AH - 1 do
    for X := 0 to AW - 1 do
    begin
      PA := A.Pixel(X, Y);
      PB := B.Pixel(X, Y);
      if (PA.R <> PB.R) or (PA.G <> PB.G) or (PA.B <> PB.B) then
        Inc(Diff);
    end;
  if Diff <> 0 then
    Writeln('ref diff ', ACase, ': ', Diff, ' differing pixels');
  Check(Diff = 0, ACase);
end;

procedure CheckSvg;
const
  Css = 'body { margin: 0 } .stroke { fill: none; stroke: blue; stroke-width: 4 } ' +
    '.override { fill: blue } stop.middle { stop-color: lime }';
var
  Canvas: TGpCanvas;
begin
  Canvas := RenderHtml('<svg width="100" height="80">' +
    '<g fill="red"><rect x="10" y="10" width="20" height="20" transform="rotate(45 20 20)"/>' +
    '<rect class="override" fill="red" x="40" y="10" width="20" height="20" rx="5"/>' +
    '<path d="M10 65 A15 15 0 0130 50 L30 65 Z"/>' +
    '<path fill-rule="evenodd" d="M40 40h25v25h-25z M46 46h13v13h-13z"/>' +
    '<path d="M72 40h25v25h-25z M78 46h13v13h-13z"/>' +
    '<polyline points="72,10 97,10 97,28"/></g>' +
    '<path class="stroke" d="M3 73h17 M30 73h17"/>' +
    '<line x1="60" y1="73" x2="95" y2="73" fill="none"/>' +
    '<polygon points="invalid"/></svg>', Css, 100, 80);
  Check(Canvas.Pixel(20, 20) = TGpRgba.Create(255, 0, 0), 'SVG rotated rectangle and inherited fill');
  Check(Canvas.Pixel(8, 8) = TGpRgba.Create(255, 255, 255), 'SVG rotated rectangle excludes AABB corner');
  Check(Canvas.Pixel(50, 20) = TGpRgba.Create(0, 0, 255), 'SVG CSS fill overrides presentation attribute');
  Check(Canvas.Pixel(40, 10) = TGpRgba.Create(255, 255, 255), 'SVG rounded rectangle excludes corner');
  Check(Canvas.Pixel(24, 53) = TGpRgba.Create(255, 0, 0), 'SVG compact arc flags and arc bulge');
  Check(Canvas.Pixel(51, 51) = TGpRgba.Create(255, 255, 255), 'SVG even-odd contour hole');
  Check(Canvas.Pixel(84, 51) = TGpRgba.Create(255, 0, 0), 'SVG default nonzero winding');
  Check(Canvas.Pixel(93, 13) = TGpRgba.Create(255, 0, 0), 'SVG polyline fills implicit closure');
  Check(Canvas.Pixel(10, 73) = TGpRgba.Create(0, 0, 255), 'SVG CSS stroke on open contour');
  Check(Canvas.Pixel(25, 73) = TGpRgba.Create(255, 255, 255), 'SVG moveto does not join stroke contours');
  Check(Canvas.Pixel(75, 73) = TGpRgba.Create(255, 255, 255), 'SVG line has no implicit stroke');

  Canvas := RenderHtml('<svg width="100" height="55">' +
    '<defs><g id="tile"><rect width="12" height="12"/></g>' +
    '<use id="a" href="#b"/><use id="b" href="#a"/></defs>' +
    '<use x="25" y="5" href="#tile" fill="red"/><use x="40" y="5" href="#tile" fill="blue"/>' +
    '<use href="#a"/><use href="#missing"/>' +
    '<svg x="30%" y="20" width="40" height="20" viewBox="0 0 10 10" preserveAspectRatio="xMidYMid slice">' +
    '<rect x="25%" width="50%" height="100%" fill="lime"/>' +
    '<rect x="-5" y="-5" width="5" height="15" fill="red"/></svg>' +
    '</svg>', Css, 100, 55);
  Check(Canvas.Pixel(5, 5) = TGpRgba.Create(255, 255, 255), 'SVG definitions and cyclic uses do not paint');
  Check(Canvas.Pixel(30, 10) = TGpRgba.Create(255, 0, 0), 'SVG use inherits instance fill');
  Check(Canvas.Pixel(45, 10) = TGpRgba.Create(0, 0, 255), 'SVG uses are independent');
  Check(Canvas.Pixel(50, 21) = TGpRgba.Create(0, 255, 0), 'SVG nested viewBox slice and percentages');
  Check(Canvas.Pixel(25, 28) = TGpRgba.Create(255, 255, 255), 'SVG nested viewport clips overflow');

  Canvas := RenderHtml('<svg width="100" height="50"><defs>' +
    '<linearGradient id="base"><stop offset="0" stop-color="red"/>' +
    '<stop offset="50%" class="middle"/><stop offset="100%" stop-color="blue"/></linearGradient>' +
    '<linearGradient id="vertical" href="#base" x2="0" y2="100%"/>' +
    '<radialGradient id="radial"><stop offset="0" stop-color="red"/>' +
    '<stop offset="100%" stop-color="blue"/></radialGradient></defs>' +
    '<rect width="40" height="41" fill="url(&quot;#vertical&quot;)"/>' +
    '<rect x="40" width="41" height="41" fill="url(#radial)"/>' +
    '<rect x="82" width="18" height="41" fill="url(#missing) red" fill-opacity="50%"/></svg>', Css, 100, 50);
  Check((Canvas.Pixel(20, 20).G > 240) and (Canvas.Pixel(20, 2).R > 200) and
    (Canvas.Pixel(20, 39).B > 200), 'SVG vertical linked gradient interpolates three CSS-colored stops');
  Check((Canvas.Pixel(60, 20).R > 240) and (Canvas.Pixel(79, 20).B > 220),
    'SVG radial gradient uses radius, not horizontal position');
  Check((Canvas.Pixel(90, 20).R = 255) and (Canvas.Pixel(90, 20).G in [127, 128]),
    'SVG missing paint server uses fallback and source-over opacity');

  Canvas := RenderHtml('<svg width="80" height="32"><defs>' +
    '<linearGradient id="g" gradientUnits="userSpaceOnUse" x2="20" ' +
    'gradientTransform="translate(10 0)" spreadMethod="reflect">' +
    '<stop stop-color="red"/><stop offset="1" stop-color="blue"/></linearGradient>' +
    '</defs><rect x="4" width="70" height="15" fill="url(#g)"/>' +
    '<line x1="4" y1="24" x2="74" y2="24" stroke-width="4" stroke="url(#g)"/></svg>', Css, 80, 32);
  Check((Canvas.Pixel(10, 8).R > 240) and (Canvas.Pixel(29, 8).B > 240) and
    (Canvas.Pixel(49, 8).R > 240), 'SVG user-space gradient transform and reflect spread');
  Check((Canvas.Pixel(29, 24).B > 240) and (Canvas.Pixel(29, 21) = TGpRgba.Create(255, 255, 255)),
    'SVG paint server applies to the width-aware stroke');

  Canvas := RenderHtml('<div><svg width="12px" height="12"><rect width="12" height="12" fill="red"/></svg>' +
    '<svg width="12" height="12"><rect width="12" height="12" fill="blue"/></svg></div>',
    Css + ' div {font-size: 0}', 32, 20);
  Check((Canvas.Pixel(6, 6) = TGpRgba.Create(255, 0, 0)) and
    (Canvas.Pixel(18, 6) = TGpRgba.Create(0, 0, 255)), 'SVG inline viewports occupy adjacent line atoms');
end;

var
  Grad: TGpCanvas;
  PngA, PngB: RawByteString;

begin
  ReportMemoryLeaksOnShutdown := True;

  // flex row vs fixed table: same two 50x50 cells (red | blue)
  CheckRefEq('reftest flex-vs-table',
    '<div id="root"><div class="a"></div><div class="b"></div></div>',
    '#root { display: flex; width: 100px; margin: 0; padding: 0; }' +
    '.a { width: 50px; height: 50px; background-color: red; } .b { width: 50px; height: 50px; background-color: blue; }',
    '<div id="root"><div class="row"><div class="a"></div><div class="b"></div></div></div>',
    '#root { display: table; table-layout: fixed; width: 100px; margin: 0; padding: 0; }' +
    '.row { display: table-row; }' +
    '.a { display: table-cell; width: 50px; height: 50px; background-color: red; }' +
    '.b { display: table-cell; height: 50px; background-color: blue; }',
    100, 50);

  // SVG rect vs CSS block box at the same position/size
  CheckRefEq('reftest svg-rect-vs-css',
    '<div id="root"><svg width="100" height="60"><rect x="10" y="10" width="40" height="20" fill="#ff0000"/></svg></div>',
    'body { margin: 0; } #root { margin: 0; padding: 0; } svg { display: block; }',
    '<div id="root"><div class="r"></div></div>',
    'body { margin: 0; } #root { margin: 0; padding: 0; } .r { width: 40px; height: 20px; margin: 10px 0 0 10px; background-color: #ff0000; }',
    100, 60);

  // absolutely positioned box vs margin-positioned box
  CheckRefEq('reftest absolute-vs-margin',
    '<div id="root"><div class="rel"><div class="a"></div></div></div>',
    'body { margin: 0; } #root { margin: 0; padding: 0; } .rel { position: relative; width: 100px; height: 60px; }' +
    '.a { position: absolute; left: 10px; top: 10px; width: 30px; height: 20px; background-color: green; }',
    '<div id="root"><div class="rel"><div class="a"></div></div></div>',
    'body { margin: 0; } #root { margin: 0; padding: 0; } .rel { width: 100px; height: 60px; }' +
    '.a { width: 30px; height: 20px; margin: 10px 0 0 10px; background-color: green; }',
    100, 60);

  // SVG gradient: left stays reddish, right goes bluish (staged lerp)
  Grad := RenderHtml(
    '<div id="root"><svg width="100" height="40"><defs><linearGradient id="g"><stop offset="0" stop-color="#ff0000"/><stop offset="1" stop-color="#0000ff"/></linearGradient></defs><rect x="0" y="0" width="100" height="40" fill="url(#g)"/></svg></div>',
    '#root { margin: 0; padding: 0; } svg { display: block; }',
    100, 40);
  Check(Grad.Pixel(2, 20).R > 200, 'reftest gradient left is red-ish');
  Check(Grad.Pixel(97, 20).B > 200, 'reftest gradient right is blue-ish');
  CheckSvg;

  // PNG path: identical renders encode to identical PNG bytes
  PngA := RenderHtml('<div id="root"><div class="a"></div></div>',
    '#root { margin: 0; padding: 0; } .a { width: 20px; height: 10px; background-color: red; }', 30, 20).ToPNG;
  PngB := RenderHtml('<div id="root"><div class="a"></div></div>',
    '#root { margin: 0; padding: 0; } .a { width: 20px; height: 10px; background-color: red; }', 30, 20).ToPNG;
  Check((Length(PngA) > 0) and (PngA = PngB), 'reftest PNG output stable');

  Writeln('GpReftestTests PASS');
end.
