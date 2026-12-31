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
  unless a tolerance is given. }

uses
  System.SysUtils,
  System.Classes,
  System.Diagnostics,
  System.IOUtils,
  Vcl.Imaging.pngimage,
  Gp.Svg.Raster in '..\..\src\Gp.RendererSoft\Gp.Svg.Raster.pas',
  Gp.Svg.FilterRaster in '..\..\src\Gp.RendererSoft\Gp.Svg.FilterRaster.pas',
  Gp.Svg.EffectRaster in '..\..\src\Gp.RendererSoft\Gp.Svg.EffectRaster.pas',
  Gp.RendererSoft in '..\..\src\Gp.RendererSoft\Gp.RendererSoft.pas',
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
  Box := nil;
  try
    var DocumentSheets := Doc.StyleSheets;
    SetLength(Sheets, DocumentSheets.Length);
    for var I := 0 to High(Sheets) do
      Sheets[I] := TGpCssStyleSheet(DocumentSheets.Item(I));
    Sheets := TGpLayout.WithUA(Sheets + [Sheet]);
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
  const AW, AH: Integer; ATolerance: Integer = 0; AMaxDifferent: Integer = MaxInt);
var
  A, B: TGpCanvas;
  X, Y: Integer;
  PA, PB: TGpRgba;
  Diff: Integer;
begin
  A := RenderHtml(AActualHtml, AActualCss, AW, AH);
  B := RenderHtml(ARefHtml, ARefCss, AW, AH);
  Diff := 0;
  var MaxDiff := 0;
  var First := '';
  for Y := 0 to AH - 1 do
    for X := 0 to AW - 1 do
    begin
      PA := A.Pixel(X, Y);
      PB := B.Pixel(X, Y);
      var PixelDiff := Abs(Integer(PA.R) - PB.R);
      if Abs(Integer(PA.G) - PB.G) > PixelDiff then
        PixelDiff := Abs(Integer(PA.G) - PB.G);
      if Abs(Integer(PA.B) - PB.B) > PixelDiff then
        PixelDiff := Abs(Integer(PA.B) - PB.B);
      if PixelDiff > 0 then
      begin
        if Diff = 0 then
          First := Format('(%d,%d): #%2.2x%2.2x%2.2x vs #%2.2x%2.2x%2.2x',
            [X, Y, PA.R, PA.G, PA.B, PB.R, PB.G, PB.B]);
        if PixelDiff > MaxDiff then
          MaxDiff := PixelDiff;
        Inc(Diff);
      end;
    end;
  if (MaxDiff > ATolerance) or (Diff > AMaxDifferent) then
    Writeln('ref diff ', ACase, ': ', Diff, ' differing pixels; max channel delta ', MaxDiff, '; first ', First);
  Check((MaxDiff <= ATolerance) and (Diff <= AMaxDifferent), ACase);
end;

procedure CheckUpstreamSvg;
var
  Root: string;

  function Input(const APath: string): string;
  begin
    Result := TFile.ReadAllText(TPath.Combine(Root, APath), TEncoding.UTF8);
  end;

  procedure Compare(const APath, AReference: string; W, H: Integer; ATolerance: Integer = 0;
    AMaxDifferent: Integer = MaxInt);
  begin
    var Css := '';
    if APath.EndsWith('.svg') then
      Css := Format('body {margin:0} body > svg:not([width]) {width:%dpx} ' +
        'body > svg:not([height]) {height:%dpx}', [W, H]);
    CheckRefEq('WPT ' + APath, Input(APath), Css, Input(AReference), Css, W, H, ATolerance, AMaxDifferent);
  end;

begin
  Root := ExpandFileName('../WebPlatform/data/svg-reftests');
  if not TDirectory.Exists(Root) then
    Root := ExpandFileName('tests/WebPlatform/data/svg-reftests');
  Compare('svg/shapes/rect-05.svg', 'svg/shapes/rect-05-ref.svg', 120, 120);
  Compare('svg/painting/negative-dashoffset-odd-dasharray.html',
    'svg/painting/negative-dashoffset-odd-dasharray-ref.html', 640, 380);
  Compare('svg/pservers/reftests/linear-gradient-transform-empty-attr.svg',
    'svg/pservers/reftests/reference/green-100x100.svg', 120, 140, 1);
  Compare('svg/struct/reftests/use-symbol-dimensions-override-001.svg',
    'svg/struct/reftests/reference/green-100x100.svg', 820, 640);
  Compare('svg/text/reftests/textpath-path-attr-use-up-to-first-error.svg',
    'svg/text/reftests/textpath-path-attr-ref.svg', 420, 220);
  Compare('css/filter-effects/svg-feoffset-001.html', 'css/filter-effects/reference/svg-feoffset-ref.html',
    540, 580, 32, 600);
  Compare('css/filter-effects/svg-feflood-001.html', 'css/filter-effects/reference/svg-feflood-ref.html',
    540, 580, 32, 600);
  Compare('css/css-masking/mask-image/bad-mask-image-svg-2.html',
    'css/css-masking/mask-image/reference/mask-image-ref.html', 340, 280);
  Compare('css/css-masking/clip-path-svg-content/clip-path-clip-nested-twice.svg',
    'css/css-masking/clip-path-svg-content/reference/clip-path-square-002-ref.svg', 220, 220);
  Compare('css/css-masking/clip-path-svg-content/clip-path-invalid.svg',
    'css/css-masking/clip-path-svg-content/reference/clip-path-invisible-ref.svg', 220, 220);
  for var Name in ['mask-type-001.svg', 'mask-type-002.svg'] do
    Compare('css/css-masking/mask-svg-content/' + Name,
      'css/css-masking/mask-svg-content/reference/mask-green-square-001-ref.svg', 220, 220);
  Check(RenderHtml(Input('svg/crashtests/negative-viewbox.html'), '', 120, 70).Pixel(20, 20) =
    TGpRgba.Create(255, 255, 255), 'WPT negative viewBox renders safely');
  Check(RenderHtml(Input('svg/painting/marker-with-clip-path-cycle-crash.html'), '', 130, 130).Pixel(50, 50) =
    TGpRgba.Create(0, 128, 0), 'WPT marker and clip reference cycle preserves the source path');
end;

procedure CheckUpstreamMathML;
var
  Root: string;

  procedure Compare(const AName: string; W, H: Integer; const ASuffix: string = '');
  begin
    var Actual := TFile.ReadAllText(TPath.Combine(Root, AName + ASuffix + '.html'), TEncoding.UTF8);
    var Reference := TFile.ReadAllText(TPath.Combine(Root, AName + ASuffix + '-ref.html'), TEncoding.UTF8);
    CheckRefEq('WPT MathML ' + AName, Actual, '', Reference, '', W, H);
  end;

begin
  Root := ExpandFileName('../WebPlatform/data/mathml-reftests');
  if not TDirectory.Exists(Root) then
    Root := ExpandFileName('tests/WebPlatform/data/mathml-reftests');
  var Engine := TGpTextEngine.Shared;
  var PreviousSink := Engine.Sink;
  Engine.Sink := TGpWinGdiFontSink.Create;
  try
    Compare('fractions/frac-invalid', 360, 100);
    Compare('fractions/frac-color-002', 400, 500);
    Compare('fractions/frac-linethickness-004', 400, 140);
    Compare('mrow/semantics-002', 720, 440);
    Compare('operators/mo-invisibleoperators', 200, 150);
    Compare('radicals/empty-msqrt', 120, 100);
    Compare('tokens/ms-001', 160, 100);
    Compare('scripts/subsup-legacy-scriptshift-attributes-001', 720, 180, '.tentative');
  finally
    Engine.Sink := PreviousSink;
  end;
end;

procedure CheckSvgPaintValidation;
begin
  Check(TGpCss.Supports('(fill: url("#paint") red) and (stroke-dasharray: 3px, 4%) and (mask-mode:alpha)'),
    'supports accepts SVG paint, stroke and mask grammar');
  Check(not TGpCss.SupportsPropertyValue('fill', 'url("#paint"'),
    'supports rejects malformed resource syntax');
  Check(not TGpCss.SupportsPropertyValue('fill', 'url(#paint) chartreuseish') and
    not TGpCss.SupportsPropertyValue('clip-rule', 'evenodd nonzero') and
    not TGpCss.SupportsPropertyValue('stroke-dasharray', '1,,2') and
    not TGpCss.SupportsPropertyValue('stroke-width', '-3px'), 'supports rejects invalid SVG tokens');
  Check(TGpCss.SupportsPropertyValue('filter', 'var(--fog)') and
    not TGpCss.SupportsPropertyValue('filter', 'blur(3px)'), 'supports reports the implemented filter grammar');

  var Doc := TGpDocument.Parse('<svg><rect id="target" style="fill:blue;fill:invalid;fill:url(#bad url)"/></svg>');
  try
    var Target := Doc.GetElementById('target');
    Check(Target.Style.GetPropertyValue('fill') = 'blue', 'CSSOM ignores invalid SVG declaration');
    Target.Style.SetProperty('fill', 'lime', '');
    Target.Style.SetProperty('fill', 'url(#missing) invalid', '');
    Check(Target.Style.GetPropertyValue('fill') = 'lime', 'invalid CSSOM edit preserves SVG paint');
    Target.Style.SetProperty('--paint', 'invalid', '');
    Target.Style.SetProperty('fill', 'var(--paint)', '');
    var Computed := Doc.GetComputedStyle(Target);
    try
      var Value := Computed.GetPropertyValue('fill');
      Check(Value = 'black', 'SVG computed style exposes the initial paint after invalid substitution: ' + Value);
    finally
      Computed.Free;
    end;
  finally
    Doc.Free;
  end;
  CheckRefEq('invalid SVG paint declarations preserve author and presentation fallback',
    '<svg width="40" height="40"><g fill="blue"><rect fill="invalid" width="20" height="20"/>' +
    '<rect class="test" x="20" width="20" height="20"/></g></svg>',
    '.test {fill:red;fill:invalid;stroke-width:-2px}',
    '<svg width="40" height="40"><rect width="20" height="20" fill="blue"/>' +
    '<rect x="20" width="20" height="20" fill="red"/></svg>', '', 60, 60);
end;

procedure ProfileSvg;
const
  Side = 384;
  Runs = 5;
  Header = '<!doctype html><body style="margin:0"><svg width="384" height="384" style="display:block">';
  Stroke = '" fill="none" stroke="blue" stroke-width="1"/>';

  procedure Measure(const AName, AMarkup: string);
  begin
    var Doc := TGpDocument.Parse(Header + AMarkup + '</svg>');
    try
      var Sheets := TGpLayout.WithUA(nil);
      var LayoutTicks, ListTicks, RasterTicks: Int64;
      LayoutTicks := 0;
      ListTicks := 0;
      RasterTicks := 0;
      for var Run := 0 to Runs do
      begin
        var Timer := TStopwatch.StartNew;
        var Styled := TGpStyledTree.BuildDefault(Doc.DocumentElement, Sheets);
        try
          var Box := TGpBox.BuildFrom(Styled);
          try
            TGpLayout.LayoutBlock(Box, Side, 0, 0);
            var LaidOut := Timer.ElapsedTicks;
            var List := TGpRender.BuildDisplayList(Box);
            var Listed := Timer.ElapsedTicks;
            var Canvas := TGpRendererSoft.Render(List, Side, Side, TGpRgba.Create(255, 255, 255));
            var Rendered := Timer.ElapsedTicks;
            Check((List.Count > 0) and (Canvas.Width = Side), AName + ' produced a frame');
            if Run > 0 then
            begin
              Inc(LayoutTicks, LaidOut);
              Inc(ListTicks, Listed - LaidOut);
              Inc(RasterTicks, Rendered - Listed);
            end;
          finally
            Box.Free;
          end;
        finally
          Styled.Free;
        end;
      end;
      var Ms := 1000.0 / (Runs * TStopwatch.Frequency);
      Writeln(Format('%s: layout %.2f ms; display list %.2f ms; software raster %.2f ms',
        [AName, LayoutTicks * Ms, ListTicks * Ms, RasterTicks * Ms]));
    finally
      Doc.Free;
    end;
  end;

begin
  var Markup := TStringBuilder.Create;
  try
    Markup.Append('<path d="M2 2');
    for var I := 0 to 511 do
    begin
      var X := 2 + (I mod 32) * 4;
      var Y := 2 + (I div 32) * 2;
      Markup.Append(Format('C%d %d %d %d %d %d', [X, Y + 2, X + 2, Y + 2, X + 2, Y]));
    end;
    Markup.Append(Stroke);
    Measure('512 cubic path segments', Markup.ToString);
    Markup.Clear;
    Markup.Append('<defs><radialGradient id="g"><stop stop-color="white"/>' +
      '<stop offset=".45" stop-color="red"/><stop offset="1" stop-color="navy"/></radialGradient></defs>');
    Markup.Append('<rect width="384" height="384" fill="url(#g)"/>');
    Measure('384 x 384 radial gradient', Markup.ToString);
    Markup.Clear;
    Markup.Append('<defs><symbol id="tile" viewBox="0 0 12 12"><rect width="12" height="12" rx="2"/>' +
      '<path d="M2 6H10" stroke="white"/></symbol></defs>');
    for var I := 0 to 255 do
      Markup.Append(Format('<use href="#tile" x="%d" y="%d" width="16" height="16"/>',
        [(I mod 16) * 24, (I div 16) * 24]));
    Measure('256 symbol instances', Markup.ToString);
  finally
    Markup.Free;
  end;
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

procedure CheckSvgResources;
const
  Css = 'body{margin:0}';
var
  Canvas: TGpCanvas;
  Pixel: TGpRgba;
begin
  CheckRefEq('symbol and svg viewport overrides and repeated instances',
    '<svg width="100" height="30"><defs>' +
    '<symbol id="s" viewBox="0 0 10 10" preserveAspectRatio="none"><rect width="10" height="10"/></symbol>' +
    '<svg id="v" width="5" height="5" viewBox="0 0 10 10"><rect width="10" height="10"/></svg>' +
    '</defs><use href="#s" x="5" y="2" width="20" height="10" fill="red"/>' +
    '<use href="#s" x="30" width="10" height="20" fill="blue"/>' +
    '<use href="#v" x="50" width="20" height="20" fill="lime"/>' +
    '<use href="#missing"/><g id="cycle"><use href="#cycle"/></g></svg>', Css,
    '<svg width="100" height="30"><rect x="5" y="2" width="20" height="10" fill="red"/>' +
    '<rect x="30" width="10" height="20" fill="blue"/>' +
    '<rect x="50" width="20" height="20" fill="lime"/></svg>', Css, 100, 30);

  CheckRefEq('pattern inheritance, repeat, stroke and cyclic fallback',
    '<svg width="50" height="20"><defs>' +
    '<pattern id="p" width="10" height="10" patternUnits="userSpaceOnUse" viewBox="0 0 10 10">' +
    '<rect width="5" height="10" fill="red"/></pattern>' +
    '<pattern id="link" href="#p" x="2"/><pattern id="loop" href="#loop"/>' +
    '</defs><rect x="2" width="30" height="10" fill="url(#link)"/>' +
    '<path d="M2 12H32" stroke="url(#link)" stroke-width="4"/>' +
    '<rect x="35" width="10" height="10" fill="url(#loop) lime"/></svg>', Css,
    '<svg width="50" height="20"><rect x="2" width="5" height="14" fill="red"/>' +
    '<rect x="12" width="5" height="14" fill="red"/><rect x="22" width="5" height="14" fill="red"/>' +
    '<rect x="35" width="10" height="10" fill="lime"/></svg>', Css, 50, 20);

  CheckRefEq('foreignObject HTML layout and switch selection',
    '<svg width="70" height="30"><foreignObject x="2" y="3" width="15" height="10" transform="translate(4 2)">' +
    '<div style="background:blue;width:200%;height:100%"></div></foreignObject>' +
    '<switch><rect requiredExtensions="urn:unsupported" width="70" height="30"/>' +
    '<rect systemLanguage="fr" width="70" height="30"/>' +
    '<rect systemLanguage="fr,en" requiredExtensions="http://www.w3.org/1999/xhtml" ' +
    'x="30" width="10" height="10" fill="lime"/>' +
    '<rect width="70" height="30"/></switch></svg>', Css,
    '<svg width="70" height="30"><rect x="6" y="5" width="15" height="10" fill="blue"/>' +
    '<rect x="30" width="10" height="10" fill="lime"/></svg>', Css, 70, 30);

  CheckRefEq('foreignObject establishes the positioned containing block',
    '<svg width="60" height="40"><foreignObject x="5" y="7" width="20" height="20" transform="scale(2)">' +
    '<div style="position:absolute;left:2px;top:3px;width:4px;height:5px;background:#106080"></div>' +
    '</foreignObject></svg>', Css,
    '<svg width="60" height="40"><rect x="14" y="20" width="8" height="10" fill="#106080"/></svg>', Css, 60, 40);

  CheckRefEq('pattern object units and translucent tile',
    '<svg width="40" height="20"><defs><pattern id="p" width=".5" height="1" ' +
    'patternContentUnits="objectBoundingBox"><rect width=".25" height="1" fill="#804020" opacity=".5"/>' +
    '</pattern></defs><rect width="40" height="20" fill="url(#p)"/></svg>', Css,
    '<svg width="40" height="20"><rect width="10" height="20" fill="#804020" opacity=".5"/>' +
    '<rect x="20" width="10" height="20" fill="#804020" opacity=".5"/></svg>', Css, 40, 20);

  Canvas := RenderHtml('<svg width="100" height="100"><defs><radialGradient id="f" fr="25%">' +
    '<stop stop-color="red"/><stop offset="1" stop-color="blue"/></radialGradient></defs>' +
    '<rect width="100" height="100" fill="url(#f)"/></svg>', Css, 100, 100);
  Pixel := Canvas.Pixel(68, 50);
  Check((Pixel.R = 255) and (Pixel.B = 0), 'fr keeps the initial circle solid');
  Pixel := Canvas.Pixel(87, 50);
  Check((Pixel.R in [126..129]) and (Pixel.B in [126..129]), 'fr interpolates between circles');
end;

procedure CheckSvgText;
const
  Css = 'body{margin:0} text{font-family:Arial;font-size:24px}';
  OpenSvg = '<svg width="160" height="100">';
var
  Canvas: TGpCanvas;
  Ink, Fill, Stroke: Integer;
begin
  Canvas := RenderHtml(OpenSvg + '<text x="10" y="54" style="font-size:44px" ' +
    'fill="red" stroke="blue" stroke-width="1.5">' +
    '<tspan>A</tspan><tspan fill="lime">B</tspan></text></svg>', Css, 160, 100);
  Ink := 0;
  Fill := 0;
  Stroke := 0;
  for var Y := 0 to 99 do
    for var X := 0 to 159 do
    begin
      var P := Canvas.Pixel(X, Y);
      if (P.R = 255) and (P.G < 32) and (P.B < 32) then Inc(Ink);
      if (P.R < 32) and (P.G = 255) and (P.B < 32) then Inc(Fill);
      if (P.R < 32) and (P.G < 32) and (P.B = 255) then Inc(Stroke);
    end;
  Check((Ink > 10) and (Fill > 10) and (Stroke > 10),
    Format('SVG text fills and strokes glyph outlines with tspan style (%d %d %d)', [Ink, Fill, Stroke]));

  CheckRefEq('SVG text positioning lists and repeat-last rotation',
    OpenSvg + '<text x="20 60 100" y="34 34 34" dx="1 2 3" dy="3 2 1" rotate="0 90">' +
    'A<tspan>BC</tspan></text></svg>', Css,
    OpenSvg + '<text x="21" y="37">A</text><text x="62" y="36" rotate="90">B</text>' +
    '<text x="103" y="35" rotate="90">C</text></svg>', Css, 160, 100);

  CheckRefEq('SVG text scope overrides individual list entries',
    OpenSvg + '<text x="10 35 60 85" y="34">A<tspan x="50" dy="5">BC</tspan>D</text></svg>', Css,
    OpenSvg + '<text x="10" y="34">A</text><text x="50 60 85" y="39">BCD</text></svg>', Css, 160, 100);

  CheckRefEq('SVG text anchor and baseline',
    OpenSvg + '<text x="50" y="30" text-anchor="middle" textLength="40" lengthAdjust="spacingAndGlyphs">' +
    'AB</text><text x="90" y="30" dominant-baseline="middle">C</text></svg>', Css,
    OpenSvg + '<text x="30" y="30" textLength="40" lengthAdjust="spacingAndGlyphs">AB</text>' +
    '<text x="90" y="36">C</text></svg>', Css, 160, 100);

  var Request := TGpTextEngine.DefaultRequest;
  Request.Families := ['Arial'];
  Request.SizePx := 24;
  var Run := TGpTextEngine.ForOutlines.ShapeText(Request, 'II');
  Check(Run.Width > 0, 'SVG text shaper returns advances');
  var Advance := Run.Advances[1];
  var Second := FloatToStr(10 + 60 - Advance, TFormatSettings.Invariant);
  CheckRefEq('SVG textLength spacing',
    OpenSvg + '<text x="10" y="34" textLength="60">II</text></svg>', Css,
    OpenSvg + '<text x="10 ' + Second + '" y="34">II</text></svg>', Css, 160, 100);
  var Factor := FloatToStr(60 / Run.Width, TFormatSettings.Invariant);
  CheckRefEq('SVG textLength scales glyph geometry',
    OpenSvg + '<text x="10" y="34" textLength="60" lengthAdjust="spacingAndGlyphs">II</text></svg>', Css,
    OpenSvg + '<g transform="translate(10 0) scale(' + Factor + ' 1)"><text y="34">II</text></g></svg>',
    Css, 160, 100);

  CheckRefEq('SVG textPath mapped offset, path transform and hidden missing reference',
    OpenSvg + '<defs><path id="track" d="M0 0H100" transform="translate(10 40)"/></defs>' +
    '<text><textPath href="#track" startOffset="20%">AB</textPath></text>' +
    '<text><textPath href="#missing">Missing</textPath></text></svg>', Css,
    OpenSvg + '<text x="30" y="40">AB</text></svg>', Css, 160, 100);
  CheckRefEq('SVG textPath follows the tangent and omits glyphs outside the path',
    OpenSvg + '<text><textPath path="M45 20V90" startOffset="10">I</textPath></text>' +
    '<text><textPath path="M45 20V90" startOffset="100">I</textPath></text></svg>', Css,
    OpenSvg + '<text x="45" y="30" rotate="90">I</text></svg>', Css, 160, 100);
  CheckRefEq('SVG textPath follows a basic shape and calibrates startOffset',
    OpenSvg + '<defs><line id="track" x1="10" x2="110" y1="40" y2="40" pathLength="50"/></defs>' +
    '<text><textPath href="#track" startOffset="10">AB</textPath></text></svg>', Css,
    OpenSvg + '<text x="30" y="40">AB</text></svg>', Css, 160, 100);
  CheckRefEq('SVG textPath wraps on a closed basic shape',
    OpenSvg + '<defs><rect id="track" x="10" y="40" width="100" height="20"/></defs>' +
    '<text><textPath href="#track" startOffset="241">AB</textPath></text></svg>', Css,
    OpenSvg + '<text x="11" y="40">AB</text></svg>', Css, 160, 100);

  CheckRefEq('SVG whitespace across text node boundaries',
    OpenSvg + '<text x="10" y="34">  A  <tspan>   B </tspan>   </text></svg>', Css,
    OpenSvg + '<text x="10" y="34">A B</text></svg>', Css, 160, 100);
  CheckRefEq('SVG legacy whitespace on the outer viewport',
    '<svg width="160" height="100" xml:space="preserve"><text x="10" y="34">  I</text></svg>', Css,
    OpenSvg + '<text x="10" y="34" style="white-space:pre">  I</text></svg>', Css, 160, 100);
  CheckRefEq('SVG gradient coordinates span the whole text element',
    OpenSvg + '<defs><linearGradient id="ink"><stop stop-color="red"/><stop offset="1" stop-color="blue"/>' +
    '</linearGradient></defs><text x="10 75" y="40" fill="url(#ink)">I<tspan>I</tspan></text></svg>', Css,
    OpenSvg + '<defs><linearGradient id="ink"><stop stop-color="red"/><stop offset="1" stop-color="blue"/>' +
    '</linearGradient></defs><text x="10 75" y="40" fill="url(#ink)">II</text></svg>', Css, 160, 100);
  CheckRefEq('SVG text instances keep their glyph geometry and baseline shifts',
    OpenSvg + '<defs><text id="label" x="10" y="40"><tspan baseline-shift="5">I</tspan></text></defs>' +
    '<use href="#label" x="30" y="5" fill="red"/></svg>', Css,
    OpenSvg + '<text x="40" y="40" fill="red">I</text></svg>', Css, 160, 100);
end;

procedure CheckSvgGeometry;
const
  White: TGpRgba = (R: 255; G: 255; B: 255; A: 255);
  Blue: TGpRgba = (R: 0; G: 0; B: 255; A: 255);
  Css = 'body {margin:0} line, .outline {stroke:blue; stroke-width:8; fill:none}';
begin
  var Canvas := RenderHtml('<svg width="120" height="95">' +
    '<line x1="12" y1="12" x2="28" y2="12"/>' +
    '<line x1="44" y1="12" x2="60" y2="12" stroke-linecap="square"/>' +
    '<line x1="76" y1="12" x2="92" y2="12" stroke-linecap="round"/>' +
    '<line x1="110" y1="12" x2="110" y2="12" stroke-linecap="round"/>' +
    '<path class="outline" d="M10 40h12v-12"/>' +
    '<path class="outline" d="M40 40h12v-12" stroke-miterlimit="1"/>' +
    '<path class="outline" d="M70 40h12v-12" stroke-linejoin="round"/>' +
    '<path class="outline" d="M10 56H100 M10 68H100" stroke-dasharray="8 4 4" stroke-dashoffset="2"/>' +
    '<line x1="10" y1="82" x2="90" y2="82" pathLength="40" stroke-dasharray="5 5"/>' +
    '</svg>', Css, 120, 95);
  Check((Canvas.Pixel(9, 12) = White) and (Canvas.Pixel(12, 12) = Blue), '37j.1 butt cap');
  Check(Canvas.Pixel(40, 8) = Blue, '37j.1 square cap extends by half a stroke');
  Check((Canvas.Pixel(72, 8) = White) and (Canvas.Pixel(73, 12) = Blue), '37j.1 round cap shape');
  Check(Canvas.Pixel(110, 12) = Blue, '37j.1 round cap on zero-length line');
  Check((Canvas.Pixel(25, 43) = Blue) and (Canvas.Pixel(55, 43) = White),
    '37j.1 miter tip and miter-limit bevel fallback');
  Check((Canvas.Pixel(85, 43) = White) and (Canvas.Pixel(84, 41) = Blue), '37j.1 round join');
  Check((Canvas.Pixel(14, 56) = Blue) and (Canvas.Pixel(17, 56) = White) and
    (Canvas.Pixel(27, 56) = White) and (Canvas.Pixel(14, 68) = Blue),
    '37j.1 odd dash arrays repeat and phase restarts at moveto');
  Check((Canvas.Pixel(18, 82) = Blue) and (Canvas.Pixel(23, 82) = White),
    '37j.1 pathLength calibrates dash distances');

  Canvas := RenderHtml('<svg width="120" height="80" viewBox="0 0 60 40">' +
    '<path d="M4 8H24" stroke="blue" stroke-width="4" vector-effect="non-scaling-stroke"/>' +
    '<path d="M4 16H24" stroke="blue" stroke-width="4"/>' +
    '<g stroke="blue" stroke-width="2em" font-size="4px">' +
    '<path d="M32 8H56" style="font-size:1px"/></g>' +
    '<svg x="30" y="20" width="16" height="16" transform="rotate(45 38 28)">' +
    '<rect x="-20" y="-20" width="56" height="56" fill="blue"/></svg></svg>', Css, 120, 80);
  Check((Canvas.Pixel(16, 16) = Blue) and (Canvas.Pixel(16, 19) = White) and
    (Canvas.Pixel(16, 35) = Blue), '37j.1 vector-effect stroke width is independent of viewBox scale');
  Check((Canvas.Pixel(84, 21) = Blue) and (Canvas.Pixel(84, 25) = White),
    '37j.1 inherited stroke lengths use the declaring font size');
  Check((Canvas.Pixel(76, 56) = Blue) and (Canvas.Pixel(57, 37) = White),
    '37j.1 clip tracks the rotated viewport instead of its bounding box');
  Check((Canvas.Pixel(70, 39).R > 0) and (Canvas.Pixel(70, 39).R < 255),
    '37j.1 transformed clip retains subpixel edge coverage');

  Canvas := RenderHtml('<svg width="100" height="80"><defs>' +
    '<marker id="arrow" markerWidth="6" markerHeight="4" viewBox="0 0 6 4" ' +
    'refX="3" refY="2" orient="auto-start-reverse" markerUnits="userSpaceOnUse">' +
    '<rect x="3" width="3" height="4" fill="red"/></marker>' +
    '<marker id="dot" markerWidth="4" markerHeight="4" viewBox="0 0 4 4" refX="2" refY="2">' +
    '<rect width="4" height="4" fill="context-stroke"/></marker>' +
    '</defs><path d="M20 20 H50 V50" fill="none" stroke="blue" stroke-width="2" ' +
    'style="marker:url(#arrow);marker-mid:url(#dot)"/></svg>', Css, 100, 80);
  Check(Canvas.Pixel(18, 20) = TGpRgba.Create(255, 0, 0), '37j.1 marker-start auto-start-reverse');
  Check(Canvas.Pixel(52, 18) = Blue, '37j.1 CSS marker-mid uses context-stroke and strokeWidth units');
  Check(Canvas.Pixel(50, 52) = TGpRgba.Create(255, 0, 0), '37j.1 marker-end follows the path tangent');
end;

procedure CheckSvgEffects;
const
  Css = 'body {margin:0} svg {display:block} .use-clip {clip-path:url(#outer)}';
  Svg = '<svg width="100" height="70">';
begin
  CheckRefEq('SVG nested clip paths, inherited even-odd, object units and CSS precedence',
    Svg + '<defs><clipPath id="inner" clipPathUnits="objectBoundingBox">' +
    '<rect width=".75" height="1"/></clipPath>' +
    '<clipPath id="outer" clip-rule="evenodd" clip-path="url(#inner)" transform="translate(10 0)">' +
    '<path d="M0 0h60v40h-60z M15 10h20v20h-20z" fill="none" stroke="black" stroke-width="8"/>' +
    '</clipPath><clipPath id="empty"/></defs>' +
    '<g class="use-clip" clip-path="url(#empty)" transform="translate(0 8)">' +
    '<rect width="90" height="50" fill="red"/></g></svg>', Css,
    Svg + '<path transform="translate(10 8)" d="M0 0h45v40h-45z M15 10h20v20h-20z" ' +
    'fill-rule="evenodd" fill="red"/></svg>', Css, 100, 70);

  CheckRefEq('SVG clip children union independently and nested clip cycles are bounded',
    Svg + '<defs><clipPath id="union"><rect width="20" height="20"/>' +
    '<rect x="10" width="20" height="20" clip-rule="evenodd"/></clipPath>' +
    '<clipPath id="cycle" clip-path="url(#cycle)"><rect width="100" height="70"/></clipPath></defs>' +
    '<g clip-path="url(#union)"><rect width="50" height="20" fill="red"/>' +
    '<rect width="50" height="20" fill="blue" clip-path="url(#cycle)"/></g></svg>', Css,
    Svg + '<rect width="30" height="20" fill="red"/></svg>', Css, 100, 70);

  CheckRefEq('SVG alpha and luminance masks, group opacity and mask region',
    Svg + '<defs><mask id="a" mask-type="alpha" maskContentUnits="objectBoundingBox" width=".75" x="0">' +
    '<rect width="1" height="1" fill="black" opacity=".5"/></mask>' +
    '<mask id="b" maskUnits="userSpaceOnUse" x="50" y="10" width="30" height="20">' +
    '<rect x="50" y="10" width="20" height="20" fill="black"/>' +
    '<rect x="70" y="10" width="20" height="20" fill="white"/></mask></defs>' +
    '<g mask="url(#a)" opacity=".5"><rect x="10" y="10" width="40" height="20" fill="blue"/>' +
    '<rect x="20" y="10" width="30" height="20" fill="red"/></g>' +
    '<rect x="50" y="10" width="40" height="20" fill="blue" style="mask-image:url(#b)"/></svg>', Css,
    Svg + '<g opacity=".25"><rect x="10" y="10" width="10" height="20" fill="blue"/>' +
    '<rect x="20" y="10" width="20" height="20" fill="red"/></g>' +
    '<rect x="70" y="10" width="10" height="20" fill="blue"/></svg>', Css, 100, 70);

  CheckRefEq('SVG mask shorthand and longhands cascade against presentation attributes',
    Svg + '<defs><mask id="black"><rect width="100" height="70" fill="black"/></mask></defs>' +
    '<rect x="5" y="10" width="20" height="20" fill="red" mask="url(#black)" style="mask-image:none"/>' +
    '<rect x="35" y="10" width="20" height="20" fill="blue" style="mask:url(#black) alpha"/>' +
    '<rect x="65" y="10" width="20" height="20" fill="lime" style="mask:url(#black) alpha;mask-mode:luminance"/>' +
    '</svg>', Css,
    Svg + '<rect x="5" y="10" width="20" height="20" fill="red"/>' +
    '<rect x="35" y="10" width="20" height="20" fill="blue"/></svg>', Css, 100, 70);

  CheckRefEq('SVG filter graph resolves named results, SourceAlpha, implicit input and merge',
    Svg + '<defs><filter id="f" filterUnits="userSpaceOnUse" x="0" y="0" width="80" height="40">' +
    '<feOffset in="SourceAlpha" dx="20" dy="10" result="shift"/>' +
    '<feFlood flood-color="red" x="0" y="0" width="40" height="40"/>' +
    '<feComposite in2="shift" operator="in" result="shadow"/>' +
    '<feMerge><feMergeNode in="shadow"/><feMergeNode in="SourceGraphic"/></feMerge>' +
    '</filter></defs><rect x="10" y="5" width="20" height="20" fill="blue" filter="url(#f)"/></svg>', Css,
    Svg + '<rect x="30" y="15" width="10" height="20" fill="red"/>' +
    '<rect x="10" y="5" width="20" height="20" fill="blue"/></svg>', Css, 100, 70);

  CheckRefEq('SVG filter primitive units, subregion, CSS transform and post-filter clipping',
    Svg + '<defs><filter id="f" x="0" y="0" width="2" height="1" primitiveUnits="objectBoundingBox">' +
    '<feOffset dx=".5" x=".5" y="0" width=".75" height="1"/></filter>' +
    '<clipPath id="c"><rect x="0" width="52" height="40"/></clipPath></defs>' +
    '<g clip-path="url(#c)"><rect x="10" y="5" width="20" height="20" fill="blue" ' +
    'transform="translate(20 0)" style="filter:url(#f)"/></g></svg>', Css,
    Svg + '<rect x="40" y="5" width="12" height="20" fill="blue"/></svg>', Css, 100, 70);

  CheckRefEq('SVG viewport clips the result after filtering in viewBox units',
    Svg + '<defs><filter id="f" filterUnits="userSpaceOnUse" x="-10" y="0" width="40" height="20">' +
    '<feOffset dx="12"/></filter></defs>' +
    '<svg x="20" y="10" width="40" height="30" viewBox="0 0 20 15" filter="url(#f)">' +
    '<rect x="-7" y="3" width="20" height="8" fill="blue"/></svg></svg>', Css,
    Svg + '<rect x="30" y="16" width="30" height="16" fill="blue"/></svg>', Css, 100, 70);

  CheckRefEq('SVG user-space filter defaults use viewport percentages',
    Svg + '<defs><filter id="f" filterUnits="userSpaceOnUse"><feOffset dx="30"/></filter></defs>' +
    '<rect x="10" y="10" width="20" height="20" fill="red" filter="url(#f)"/></svg>', Css,
    Svg + '<rect x="40" y="10" width="20" height="20" fill="red"/></svg>', Css, 100, 70);

  CheckRefEq('SVG color matrix and component transfer retain intermediate color and alpha',
    Svg + '<defs><filter id="f" color-interpolation-filters="sRGB">' +
    '<feColorMatrix values="0 0 0 0 0  1 0 0 0 0  0 0 0 0 0  0 0 0 1 0"/>' +
    '<feComponentTransfer><feFuncA type="linear" slope=".5"/></feComponentTransfer></filter></defs>' +
    '<rect x="10" y="10" width="20" height="20" fill="red" filter="url(#f)"/></svg>', Css,
    Svg + '<rect x="10" y="10" width="20" height="20" fill="lime" opacity=".5"/></svg>', Css, 100, 70);

  var Canvas := RenderHtml(Svg + '<defs><filter id="blur" filterUnits="userSpaceOnUse" x="0" y="0" width="70" height="50">' +
    '<feGaussianBlur stdDeviation="2 0"/><feOffset dx="8"/></filter></defs>' +
    '<rect x="15" y="15" width="16" height="16" fill="black" filter="url(#blur)"/></svg>', Css, 100, 70);
  Check((Canvas.Pixel(21, 20).R > 100) and (Canvas.Pixel(21, 20).R < 240) and
    (Canvas.Pixel(30, 20).R < 3) and (Canvas.Pixel(30, 14).R = 255),
    'SVG separable blur feeds a chained offset without blurring the zero-radius axis');
end;

var
  Grad: TGpCanvas;
  PngA, PngB: RawByteString;

begin
  ReportMemoryLeaksOnShutdown := True;
  if FindCmdLineSwitch('profile-svg', ['-'], True) then
  begin
    ProfileSvg;
    Exit;
  end;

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
  CheckSvgGeometry;
  CheckSvgResources;
  CheckSvgText;
  CheckSvgEffects;
  CheckSvgPaintValidation;
  CheckUpstreamSvg;
  CheckUpstreamMathML;

  // PNG path: identical renders encode to identical PNG bytes
  PngA := RenderHtml('<div id="root"><div class="a"></div></div>',
    '#root { margin: 0; padding: 0; } .a { width: 20px; height: 10px; background-color: red; }', 30, 20).ToPNG;
  PngB := RenderHtml('<div id="root"><div class="a"></div></div>',
    '#root { margin: 0; padding: 0; } .a { width: 20px; height: 10px; background-color: red; }', 30, 20).ToPNG;
  Check((Length(PngA) > 0) and (PngA = PngB), 'reftest PNG output stable');

  Writeln('GpReftestTests PASS');
end.
