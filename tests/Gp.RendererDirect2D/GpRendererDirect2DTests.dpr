{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpRendererDirect2DTests;

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

uses
  System.SysUtils,
  Winapi.Windows, Winapi.D2D1,
  Gp.Color in '..\..\src\Gp.Base\Gp.Color.pas',
  Vcl.Graphics,
  Vcl.Direct2D,
  Gp.RendererDirect2D in '..\..\src\Gp.RendererSoft\Gp.RendererDirect2D.pas',
  Gp.RendererVcl in '..\..\src\Gp.RendererSoft\Gp.RendererVcl.pas',
  Gp.SinkParity in '..\Gp.Render\Gp.SinkParity.pas',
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
  Gp.Utf8 in '..\..\src\Gp.Base\Gp.Utf8.pas';

procedure Check(Condition: Boolean; const Name: string);
begin
  if not Condition then begin Writeln('FAIL ', Name); Halt(1); end;
end;

function BuildBox(const AElement: TGpElement; const ASheets: TArray<TGpCssStyleSheet>): TGpBox;
var
  Styled: TGpStyledTree;
begin
  Styled := TGpStyledTree.BuildDefault(AElement, ASheets);
  try
    Result := TGpBox.BuildFrom(Styled);
  finally
    Styled.Free;
  end;
end;

procedure CheckHardwareWindow(const AList: TGpDisplayList);
begin
  var Window := CreateWindowEx(0, 'STATIC', nil, WS_POPUP,
    0, 0, GP_NATIVE_SVG_W, GP_NATIVE_SVG_H, 0, 0, HInstance, nil);
  Check(Window <> 0, 'Direct2D test window created');
  try
    var Canvas := TDirect2DCanvas.Create(Window);
    try
      if not Canvas.RenderTarget.IsSupported(D2D1RenderTargetProperties(D2D1_RENDER_TARGET_TYPE_HARDWARE)) then
      begin
        Writeln('Direct2D hardware window target unavailable; GPU check skipped');
        Exit;
      end;
      Check(TGpRendererDirect2D.RenderToCanvas(AList, Canvas, TGpRgba.Create(255, 255, 255)),
        'native SVG on hardware Direct2D window canvas');
      Writeln('Direct2D hardware window SVG check PASS');
    finally
      Canvas.Free;
    end;
  finally
    DestroyWindow(Window);
  end;
end;

begin
  ReportMemoryLeaksOnShutdown := True;
  // existing VCL Direct2D bindings used; check availability honestly
  var IsSupported := TGpRendererDirect2D.Supported;
  Check(IsSupported = Vcl.Direct2D.TDirect2DCanvas.Supported, 'Supported passthrough');

  // nil bitmap -> false (no crash)
  Check(not TGpRendererDirect2D.RenderToBitmap(Default(TGpDisplayList), 4, 4, TGpRgba.Create(0, 0, 0), nil), 'nil bitmap false');

  if not IsSupported then
  begin
    Writeln('GpRendererDirect2DTests PASS (Direct2D unsupported on this system; rendering skipped)');
    Halt(0);
  end;

  // real pipeline -> offscreen Direct2D bitmap
  var Doc := TGpDocument.Parse('<div id="root"><div class="a">a</div></div>');
  var Sheet := TGpCss.ParseStyleSheet(
    '#root { display: block; margin: 0; padding: 0; border: 0; width: 800px; }' +
    '.a { display: block; width: 50px; height: 50px; margin: 0; padding: 0; border: 0; background-color: red; }');
  var Sheets := TArray<TGpCssStyleSheet>.Create(Sheet);
  var Box: TGpBox;
  try
    Box := BuildBox(Doc.QuerySelector('#root'), Sheets);
    TGpLayout.LayoutBlock(Box, 800, 0, 0);
    var DL := TGpRender.BuildDisplayList(Box);
    var Bmp := TBitmap.Create;
    try
      Check(TGpRendererDirect2D.RenderToBitmap(DL, 100, 100, TGpRgba.Create(255, 255, 255), Bmp), 'RenderToBitmap true');
      Check((Bmp.Width = 100) and (Bmp.Height = 100), 'bitmap size');
    finally Bmp.Free; end;
  finally Box.Free; Sheet.Free; Doc.Free; end;

  // ---- 41.b sink parity scene (all display-list kinds from 39;
  // pf32bit VCL bitmap pixels carry RGB, alpha ignored) ----
  var ParityList: TGpDisplayList;
  GpBuildParityList(ParityList);
  var ParityBmp := TBitmap.Create;
  try
    Check(TGpRendererDirect2D.RenderToBitmap(ParityList, GP_PARITY_W, GP_PARITY_H, TGpRgba.Create(255, 255, 255), ParityBmp), 'parity RenderToBitmap true');
    GpCheckParityScene(
      function(const AX, AY: Integer): TGpRgba
      var
        Col: TColor;
      begin
        Col := ParityBmp.Canvas.Pixels[AX, AY];
        Result := TGpRgba.Create(Byte(Col and $FF), Byte((Col shr 8) and $FF), Byte((Col shr 16) and $FF));
      end,
      procedure(const ACondition: Boolean; const AName: string) begin Check(ACondition, AName); end);
  finally ParityBmp.Free; end;

  var NativeList := GpNativeSvgList;
  var NativeBmp := TBitmap.Create;
  try
    Check(TGpRendererDirect2D.RenderToBitmap(NativeList, GP_NATIVE_SVG_W, GP_NATIVE_SVG_H,
      TGpRgba.Create(255, 255, 255), NativeBmp), 'Direct2D native SVG bitmap');
    GpCheckNativeSvg(
      function(const AX, AY: Integer): TGpRgba
      begin
        var Col := NativeBmp.Canvas.Pixels[AX, AY];
        Result := TGpRgba.Create(GetRValue(Col), GetGValue(Col), GetBValue(Col));
      end,
      procedure(const ACondition: Boolean; const AName: string) begin Check(ACondition, AName); end);
  finally
    NativeBmp.Free;
  end;
  if FindCmdLineSwitch('gpu', ['-'], True) then
    CheckHardwareWindow(NativeList);

  Writeln('GpRendererDirect2DTests PASS');
end.
