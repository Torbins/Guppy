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

  // PNG path: identical renders encode to identical PNG bytes
  PngA := RenderHtml('<div id="root"><div class="a"></div></div>',
    '#root { margin: 0; padding: 0; } .a { width: 20px; height: 10px; background-color: red; }', 30, 20).ToPNG;
  PngB := RenderHtml('<div id="root"><div class="a"></div></div>',
    '#root { margin: 0; padding: 0; } .a { width: 20px; height: 10px; background-color: red; }', 30, 20).ToPNG;
  Check((Length(PngA) > 0) and (PngA = PngB), 'reftest PNG output stable');

  Writeln('GpReftestTests PASS');
end.
