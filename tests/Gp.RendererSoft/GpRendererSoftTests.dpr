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
  Gp.RendererSoft in '..\..\src\Gp.RendererSoft\Gp.RendererSoft.pas',
  Gp.Render in '..\..\src\Gp.Render\Gp.Render.pas',
  Gp.Layout in '..\..\src\Gp.Layout\Gp.Layout.pas',
  Gp.Style in '..\..\src\Gp.Style\Gp.Style.pas',
  Gp.Css in '..\..\src\Gp.Css\Gp.Css.pas',
  Gp.Dom in '..\..\src\Gp.Dom\Gp.Dom.pas',
  Gp.Events in '..\..\src\Gp.Events\Gp.Events.pas',
  Gp.Html.TreeBuilder in '..\..\src\Gp.Html\Gp.Html.TreeBuilder.pas',
  Gp.Html.Tokenizer in '..\..\src\Gp.Html\Gp.Html.Tokenizer.pas',
  Gp.Html.Entities in '..\..\src\Gp.Html\Gp.Html.Entities.pas',
  Gp.Utf16 in '..\..\src\Gp.Base\Gp.Utf16.pas',
  Gp.Base in '..\..\src\Gp.Base\Gp.Base.pas',
  Gp.Types in '..\..\src\Gp.Base\Gp.Types.pas',
  Gp.Url in '..\..\src\Gp.Url\Gp.Url.pas';

procedure Check(Condition: Boolean; const Name: string);
begin
  if not Condition then begin Writeln('FAIL ', Name); Halt(1); end;
end;

var
  C: TGpRgba;

begin
  // ---- TryParseCssColor staged ----
  Check(TryParseCssColor('red', C) and (C.R = 255) and (C.G = 0) and (C.B = 0), 'named red');
  Check(TryParseCssColor('white', C) and (C.R = 255) and (C.G = 255) and (C.B = 255), 'named white');
  Check(TryParseCssColor('black', C) and (C.R = 0) and (C.G = 0) and (C.B = 0), 'named black');
  Check(not TryParseCssColor('transparent', C), 'transparent false');
  Check(not TryParseCssColor('', C), 'empty false');
  Check(not TryParseCssColor('currentcolor', C), 'currentcolor false (staged)');
  Check(TryParseCssColor('#f00', C) and (C.R = 255) and (C.G = 0) and (C.B = 0), 'hex #rgb');
  Check(TryParseCssColor('#ff0000', C) and (C.R = 255) and (C.G = 0) and (C.B = 0), 'hex #rrggbb');
  Check(TryParseCssColor('#00ff00', C) and (C.G = 255), 'hex green');
  Check(TryParseCssColor('rgb(0,0,255)', C) and (C.B = 255), 'rgb()');
  Check(TryParseCssColor('rgb(10, 20, 30)', C) and (C.R = 10) and (C.G = 20) and (C.B = 30), 'rgb spaces');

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
  Check(Pos('2 2' + #10 + '255' + #10, Ppm) > 0, 'PPM header dims/maxval');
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
  try
    var Box := TGpBox.BuildFrom(TGpStyledTree.BuildDefault(Doc.QuerySelector('#root'), Sheets));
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
  finally Sheet.Free; Doc.Free; end;

  Writeln('GpRendererSoftTests PASS');
end.
