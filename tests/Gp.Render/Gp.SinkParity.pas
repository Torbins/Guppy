{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

unit Gp.SinkParity;

// Test support for step 41.b sink parity: one synthetic display list
// exercising every TGpRenderItemKind at fixed positions, plus shared
// pixel expectations. Each sink test program (Soft/Vcl/Fmx/Direct2D/
// Skia) renders the same list through its sink and runs the same
// checks against its own pixel accessor, so a kind missing from a
// sink fails identically everywhere. Not engine code.

{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

interface

uses
  System.SysUtils, System.Math, Gp.Types, Gp.Dom, Gp.Layout, Gp.Render, Gp.PngImage;

type
  TGpParityPixelFunc = reference to function(const AX, AY: Integer): TGpRgba;
  TGpParityCheckProc = reference to procedure(const ACondition: Boolean; const AName: string);
  TGpParityMatchFunc = reference to function(const AC: TGpRgba): Boolean;

const
  GP_PARITY_W = 360;
  GP_PARITY_H = 240;
  GP_NATIVE_SVG_W = 132;
  GP_NATIVE_SVG_H = 84;

procedure GpBuildParityList(out AList: TGpDisplayList);
procedure GpCheckParityScene(const AGetPixel: TGpParityPixelFunc; const ACheck: TGpParityCheckProc);
function GpNativeSvgList: TGpDisplayList;
procedure GpCheckNativeSvg(const AGetPixel: TGpParityPixelFunc; const ACheck: TGpParityCheckProc;
  const ACheckMiter: Boolean = True);

implementation

function GpNativeSvgList: TGpDisplayList;
begin
  var Doc := TGpDocument.Parse('<svg id="scene" width="132" height="84" style="display:block"><defs>' +
    '<linearGradient id="linear"><stop stop-color="red"/><stop offset="1" stop-color="blue"/></linearGradient>' +
    '<radialGradient id="radial" fx="30%"><stop stop-color="red"/><stop offset="1" stop-color="blue"/></radialGradient>' +
     '<filter id="effect" color-interpolation-filters="sRGB" filterUnits="userSpaceOnUse" ' +
     'x="32" y="67" width="37" height="17"><feGaussianBlur stdDeviation="1 0"/><feOffset dx="7"/></filter>' +
     '<clipPath id="corner"><path d="M112 5h18v18h-18z M116 9h10v10h-10z" clip-rule="evenodd"/></clipPath>' +
     '<mask id="half" mask-type="alpha"><rect x="112" y="5" width="18" height="18" fill="black" opacity=".5"/></mask>' +
     '</defs><svg x="32" y="8" width="28" height="60">' +
    '<g transform="translate(27 0) rotate(90) scale(1.5 1)">' +
    '<path d="M0 0h40v30h-40z M12 10h17v12h-17z" fill-rule="evenodd" fill="url(#linear)"/>' +
    '</g></svg><rect x="72" y="7" width="38" height="38" fill="url(#radial)"/>' +
    '<path d="M73 76 L90 52 107 76" fill="none" stroke="red" stroke-width="8"/>' +
     '<path d="M114 67 L122 51 130 67 Z" fill="none" stroke="red" stroke-width="5"/>' +
     '<line x1="7" y1="18" x2="28" y2="18" stroke="blue" stroke-width="6" ' +
     'stroke-dasharray="5 9" stroke-linecap="round"/>' +
     '<svg x="4" y="54" width="20" height="20" transform="rotate(45 14 64)">' +
     '<rect x="-20" y="-20" width="60" height="60" fill="lime"/></svg>' +
     '<text x="3" y="47" font-family="Arial" font-size="28" font-weight="700" ' +
      'fill="black" stroke="magenta" stroke-width="1">H</text>' +
      '<rect x="33" y="73" width="18" height="8" fill="blue" filter="url(#effect)"/>' +
      '<rect x="112" y="5" width="18" height="18" fill="red" clip-path="url(#corner)" mask="url(#half)"/>' +
      '</svg>');
  try
    var Styled := TGpStyledTree.BuildDefault(Doc.GetElementById('scene'), nil);
    try
      var Box := TGpBox.BuildFrom(Styled);
      try
        TGpLayout.LayoutBlock(Box, GP_NATIVE_SVG_W, 0, 0);
        Result := TGpRender.BuildDisplayList(Box);
      finally
        Box.Free;
      end;
    finally
      Styled.Free;
    end;
  finally
    Doc.Free;
  end;
end;

procedure GpCheckNativeSvg(const AGetPixel: TGpParityPixelFunc; const ACheck: TGpParityCheckProc;
  const ACheckMiter: Boolean);
begin
  var White := TGpRgba.Create(255, 255, 255);
  var P := AGetPixel(50, 12);
  ACheck((P.R > 220) and (P.B < 35), 'native SVG transformed linear gradient start');
  P := AGetPixel(50, 63);
  ACheck((P.B > 220) and (P.R < 35), 'native SVG transformed linear gradient end');
  ACheck(AGetPixel(42, 35) = White, 'native SVG even-odd hole');
  ACheck(AGetPixel(30, 14) = White, 'native SVG clips before applying path transform');
  P := AGetPixel(83, 26);
  ACheck((P.R > 235) and (P.B < 20), 'native SVG radial gradient focus');
  P := AGetPixel(108, 26);
  ACheck((P.B > 220) and (P.R < 35), 'native SVG radial gradient edge');
  if ACheckMiter then
    P := AGetPixel(90, 46)
  else
    P := AGetPixel(90, 53);
  ACheck((P.R > 230) and (P.G < 110), 'native SVG rasterizes the stroke join');
  P := AGetPixel(122, 47);
  ACheck((P.R > 230) and (P.G < 110), 'native SVG closed stroke keeps its miter join');
  P := AGetPixel(5, 18);
  ACheck((P.B > 230) and (P.R < 20) and (AGetPixel(16, 18) = White),
    'SVG stroke outlines preserve dash gaps and round caps across sinks');
  P := AGetPixel(14, 64);
  ACheck((P.G > 230) and (P.R < 20) and (AGetPixel(1, 52) = White),
    'SVG viewport clipping follows the rotated viewport across sinks');
  var FillPixels := 0;
  var StrokePixels := 0;
  for var Y := 24 to 48 do
    for var X := 1 to 29 do
    begin
      P := AGetPixel(X, Y);
      if (P.R < 24) and (P.G < 24) and (P.B < 24) then
        Inc(FillPixels);
      if (P.R > 110) and (P.G < 110) and (P.B > 110) then
        Inc(StrokePixels);
    end;
  ACheck((FillPixels > 10) and (StrokePixels > 10), 'SVG glyph fill and stroke paint across sinks');
  P := AGetPixel(46, 76);
  ACheck((P.B > 240) and (P.R < 10) and (AGetPixel(34, 76) = White),
    'SVG filter blur and offset paint across sinks');
  P := AGetPixel(113, 6);
  ACheck((P.R = 255) and (P.G in [126..129]) and (P.B in [126..129]) and (AGetPixel(120, 14) = White),
    'SVG clip-path and alpha mask compose across sinks');
end;

function R(const AX, AY, AW, AH: Double): TGpLayoutRect;
begin
  Result := TGpLayoutRect.Create(AX, AY, AW, AH);
end;

function Pt(const AX, AY: Double): TGpPointF;
begin
  Result := TGpPointF.Create(AX, AY);
end;

function Image2x2Bytes: TBytes;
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

procedure GpBuildParityList(out AList: TGpDisplayList);
var
  It: TGpRenderItem;
  Radius: TArray<Double>;
  I: Integer;
begin
  AList := Default(TGpDisplayList);
  // row 0 (y=10): background, border, boxrect(no paint), svg shapes
  AList.Append(TGpRenderItem.CreateBackground(gpBoxBlock, R(10, 10, 24, 24), 'div', 'rgb(255,0,0)'));
  AList.Append(TGpRenderItem.CreateBorder(gpBoxBlock, R(50, 10, 24, 24), 'div', '', [3, 3, 3, 3],
    ['rgb(0,0,255)', 'rgb(0,0,255)', 'rgb(0,0,255)', 'rgb(0,0,255)'],
    ['solid', 'solid', 'solid', 'solid']));
  AList.Append(TGpRenderItem.CreateBoxRect(gpBoxBlock, R(90, 10, 24, 24), 'div'));
  AList.Append(TGpRenderItem.CreateSvgShape(R(130, 10, 24, 24), 'rect', 'rgb(0,200,0)', 'rgb(0,0,200)', nil));
  AList.Append(TGpRenderItem.CreateSvgShape(R(170, 10, 24, 24), 'ellipse', 'rgb(255,165,0)', '', nil));
  AList.Append(TGpRenderItem.CreateSvgShape(R(210, 10, 24, 24), 'polygon', 'rgb(128,0,128)', '',
    [Pt(212, 32), Pt(222, 12), Pt(232, 32)]));
  AList.Append(TGpRenderItem.CreateSvgShape(R(250, 10, 24, 24), 'line', 'black', 'rgb(0,0,0)',
    [Pt(252, 32), Pt(272, 12)]));
  AList.Append(TGpRenderItem.CreateSvgShape(R(290, 10, 24, 24), 'rect',
    'grad:rgb(255,0,0):rgb(0,0,255)', '', nil));
  // row 1 (y=50): text+decoration, image, selection, caret, scrollbar,
  // box-shadow, clip pair, opacity group
  AList.Append(TGpRenderItem.CreateText(R(10, 50, 24, 24), 'X', 'rgb(0,0,0)', 16, 'Arial', 400,
    'normal', '', nil, nil, ['underline'], 'rgb(255,0,0)', 'solid', 1, 3));
  AList.Append(TGpRenderItem.CreateImage(R(50, 50, 24, 24), '', Image2x2Bytes, 'fill'));
  AList.Append(TGpRenderItem.CreateSelection(R(90, 50, 24, 24), 'rgb(10,120,250)'));
  AList.Append(TGpRenderItem.CreateCaret(R(130, 50, 2, 24), 'rgb(20,20,20)'));
  AList.Append(TGpRenderItem.CreateScrollbar(R(170, 50, 24, 24), R(170, 50, 24, 8), 'v',
    'rgb(200,200,200)', 'rgb(80,80,80)'));
  AList.Append(TGpRenderItem.CreateBoxShadow(R(210, 50, 24, 24), 'rgb(255,0,255)', 6, 6, 0, 0, False));
  AList.Append(TGpRenderItem.CreateClip(R(250, 50, 12, 24)));
  AList.Append(TGpRenderItem.CreateBackground(gpBoxBlock, R(250, 50, 24, 24), 'div', 'rgb(0,200,200)'));
  AList.Append(TGpRenderItem.CreateClipEnd);
  AList.Append(TGpRenderItem.CreateOpacityGroup(0.5));
  AList.Append(TGpRenderItem.CreateBackground(gpBoxBlock, R(290, 50, 24, 24), 'div', 'rgb(0,0,0)'));
  AList.Append(TGpRenderItem.CreateOpacityEnd);
  // row 2 (y=90): rounded background, translated background, dashed
  // border, svg path/polyline/circle-stroke, alpha background
  It := TGpRenderItem.CreateBackground(gpBoxBlock, R(10, 90, 24, 24), 'div', 'rgb(255,128,0)');
  SetLength(Radius, 8);
  for I := 0 to 7 do
    Radius[I] := 8;
  It.CornerRadius := Radius;
  AList.Append(It);
  It := TGpRenderItem.CreateBackground(gpBoxBlock, R(50, 90, 24, 24), 'div', 'rgb(139,0,0)');
  It.Transform := TGpMatrix.Translation(24, 0);
  It.HasTransform := True;
  AList.Append(It);
  AList.Append(TGpRenderItem.CreateBorder(gpBoxBlock, R(110, 90, 24, 24), 'div', '', [3, 3, 3, 3],
    ['rgb(0,0,0)', 'rgb(0,0,0)', 'rgb(0,0,0)', 'rgb(0,0,0)'],
    ['dashed', 'dashed', 'dashed', 'dashed']));
  AList.Append(TGpRenderItem.CreateSvgShape(R(150, 90, 24, 24), 'path', 'rgb(0,128,255)', '',
    [Pt(152, 112), Pt(162, 92), Pt(172, 112), Pt(152, 112)]));
  AList.Append(TGpRenderItem.CreateSvgShape(R(190, 90, 24, 24), 'polyline', '', 'rgb(255,0,0)',
    [Pt(192, 112), Pt(202, 92), Pt(212, 112)]));
  AList.Append(TGpRenderItem.CreateBackground(gpBoxBlock, R(230, 90, 24, 24), 'div', 'rgba(255,0,0,0.5)'));
  AList.Append(TGpRenderItem.CreateSvgShape(R(270, 90, 24, 24), 'circle', '', 'rgb(0,100,0)', nil));
  AList.Append(TGpRenderItem.CreateClip(R(10, 130, 12, 12), [gpScrollHorizontal]));
  AList.Append(TGpRenderItem.CreateBackground(gpBoxBlock, R(10, 130, 24, 24), 'div', 'rgb(255,0,0)'));
  AList.Append(TGpRenderItem.CreateClipEnd);
  AList.Append(TGpRenderItem.CreateClip(R(50, 130, 12, 12), [gpScrollVertical]));
  AList.Append(TGpRenderItem.CreateBackground(gpBoxBlock, R(50, 130, 24, 24), 'div', 'rgb(255,0,0)'));
  AList.Append(TGpRenderItem.CreateClipEnd);
  It := TGpRenderItem.CreateSvgShape(R(100, 130, 40, 24), 'path', '', 'none',
    [Pt(100, 130), Pt(140, 130), Pt(140, 154), Pt(100, 154), Pt(100, 130),
     Pt(113, 136), Pt(127, 136), Pt(127, 148), Pt(113, 148), Pt(113, 136)]);
  It.SvgContours := [0, 5];
  It.SvgMatrix := TGpMatrix.Identity;
  It.SvgEvenOdd := True;
  It.SvgFillOpacity := 1;
  It.SvgFillGradient.Inverse := TGpMatrix.Identity;
  It.SvgFillGradient.StartPoint := Pt(100, 130);
  It.SvgFillGradient.EndPoint := Pt(100, 154);
  SetLength(It.SvgFillGradient.Stops, 2);
  It.SvgFillGradient.Stops[0].Color := TGpRgba.Create(255, 0, 0);
  It.SvgFillGradient.Stops[1].Color := TGpRgba.Create(0, 0, 255);
  It.SvgFillGradient.Stops[1].Offset := 1;
  AList.Append(It);
  var ImageBytes := Image2x2Bytes;
  AList.Append(TGpRenderItem.CreateImage(R(250, 130, 24, 16), '', ImageBytes, 'contain', 'right'));
  It := TGpRenderItem.CreateImage(R(290, 130, 8, 24), '', ImageBytes, 'cover', 'right');
  It.Transform := TGpMatrix.Translation(10, 0);
  It.HasTransform := True;
  AList.Append(It);
end;

procedure GpCheckParityScene(const AGetPixel: TGpParityPixelFunc; const ACheck: TGpParityCheckProc);

  function Px(const AX, AY: Integer): TGpRgba;
  begin
    Result := AGetPixel(AX, AY);
  end;

  function Near(const AValue, AExpected, ATol: Integer): Boolean;
  begin
    Result := Abs(Integer(AValue) - AExpected) <= ATol;
  end;

  function IsColor(const AX, AY, AR, AG, AB, ATol: Integer): Boolean;
  var
    C: TGpRgba;
  begin
    C := Px(AX, AY);
    Result := Near(C.R, AR, ATol) and Near(C.G, AG, ATol) and Near(C.B, AB, ATol);
  end;

  function IsWhite(const AX, AY: Integer): Boolean;
  begin
    Result := IsColor(AX, AY, 255, 255, 255, 16);
  end;

  function CountInRect(const AX, AY, AW, AH: Integer;
    const AMatch: TGpParityMatchFunc): Integer;
  var
    X, Y: Integer;
  begin
    Result := 0;
    for Y := AY to AY + AH - 1 do
      for X := AX to AX + AW - 1 do
        if AMatch(Px(X, Y)) then
          Inc(Result);
  end;

var
  C: TGpRgba;
  DarkCount, RedCount: Integer;
begin
  // backgrounds / borders / boxrect
  ACheck(IsColor(15, 150, 255, 0, 0, 16) and IsWhite(30, 135), 'parity clip horizontal axis only');
  ACheck(IsColor(70, 135, 255, 0, 0, 16) and IsWhite(55, 150), 'parity clip vertical axis only');
  ACheck(IsWhite(120, 142) and IsColor(105, 132, 228, 0, 27, 12) and
    IsColor(105, 151, 27, 0, 228, 12), 'parity SVG compound path and typed vertical gradient');
  ACheck(IsColor(22, 22, 255, 0, 0, 16), 'parity background');
  ACheck(IsColor(62, 11, 0, 0, 255, 16), 'parity border top');
  ACheck(IsWhite(62, 22), 'parity border interior');
  ACheck(IsWhite(102, 22), 'parity boxrect paints nothing');
  // svg shapes
  ACheck(IsColor(142, 22, 0, 200, 0, 16), 'parity svg rect fill');
  ACheck(IsColor(142, 10, 0, 0, 200, 28), 'parity svg rect stroke');
  ACheck(IsColor(182, 22, 255, 165, 0, 16), 'parity svg ellipse fill');
  ACheck(IsWhite(171, 11), 'parity svg ellipse outside');
  ACheck(IsColor(222, 26, 128, 0, 128, 24), 'parity svg polygon fill');
  C := Px(262, 22);
  ACheck((C.R < 110) and (C.G < 110) and (C.B < 110), 'parity svg line stroke');
  C := Px(293, 22);
  ACheck((C.R > 150) and (C.R > C.B + 60), 'parity svg gradient left');
  C := Px(311, 22);
  ACheck((C.B > 150) and (C.B > C.R + 60), 'parity svg gradient right');
  ACheck(IsColor(162, 104, 0, 128, 255, 28), 'parity svg path fill');
  C := Px(202, 92);
  ACheck((C.R > 170) and (C.G < 120), 'parity svg polyline stroke');
  C := Px(293, 102);
  ACheck((C.G > 60) and (C.R < 60) and (C.B < 60), 'parity svg circle stroke');
  // text + decoration (font rendering differs per sink: count-based)
  DarkCount := CountInRect(10, 50, 24, 24,
    function(const AC: TGpRgba): Boolean begin Result := (AC.R < 110) and (AC.G < 110) and (AC.B < 110); end);
  ACheck(DarkCount >= 3, 'parity text glyphs');
  RedCount := CountInRect(10, 50, 24, 24,
    function(const AC: TGpRgba): Boolean begin Result := (AC.R > 140) and (AC.G < 130) and (AC.B < 130); end);
  ACheck(RedCount >= 3, 'parity text underline decoration');
  // image quadrants (bilinear in Soft, nearest fills elsewhere: loose)
  C := Px(56, 56);
  ACheck((C.R > 170) and (C.G < 110) and (C.B < 110), 'parity image TL red');
  C := Px(68, 56);
  ACheck((C.G > 170) and (C.R < 110) and (C.B < 110), 'parity image TR green');
  C := Px(56, 68);
  ACheck((C.B > 170) and (C.R < 110) and (C.G < 110), 'parity image BL blue');
  ACheck(IsWhite(254, 132) and IsColor(259, 131, 255, 0, 0, 16), 'parity contain with right alignment');
  ACheck(IsWhite(299, 132) and IsColor(305, 132, 0, 255, 0, 16) and IsWhite(308, 132),
    'parity cover crops to the translated content box and samples the right edge');
  // selection / caret / scrollbar / shadow
  ACheck(IsColor(102, 62, 10, 120, 250, 24), 'parity selection');
  ACheck(IsColor(130, 62, 20, 20, 20, 24) and IsColor(131, 62, 20, 20, 20, 24), 'parity caret');
  ACheck(IsColor(182, 54, 80, 80, 80, 24), 'parity scrollbar thumb');
  ACheck(IsColor(182, 70, 200, 200, 200, 24), 'parity scrollbar track');
  C := Px(238, 78);
  ACheck((C.R > 170) and (C.B > 170) and (C.G < 110), 'parity box shadow');
  // clip pair
  ACheck(IsColor(256, 62, 0, 200, 200, 24), 'parity clip inside');
  ACheck(IsWhite(268, 62), 'parity clip outside clipped');
  // opacity group: black at 0.5 over white clear is mid gray everywhere
  C := Px(302, 62);
  ACheck((C.R >= 95) and (C.R <= 165) and (C.G >= 95) and (C.G <= 165) and
    (C.B >= 95) and (C.B <= 165), 'parity opacity group blends');
  // rounded background
  ACheck(IsColor(22, 102, 255, 128, 0, 16), 'parity rounded bg center');
  ACheck(IsWhite(10, 90), 'parity rounded bg corner');
  // transform (translation only: rotation is staged AABB in the
  // non-software sinks, true inverse-mapping in Soft)
  ACheck(IsColor(86, 102, 139, 0, 0, 20), 'parity transform shifts paint');
  ACheck(IsWhite(62, 102), 'parity transform vacates origin');
  // dashed border: some dark pixels along the top run
  DarkCount := CountInRect(110, 90, 24, 3,
    function(const AC: TGpRgba): Boolean begin Result := (AC.R < 120) and (AC.G < 120) and (AC.B < 120); end);
  ACheck(DarkCount >= 3, 'parity dashed border');
  // alpha background over white clear
  C := Px(242, 102);
  ACheck((C.R > 200) and (C.G >= 70) and (C.G <= 190) and (C.B >= 70) and (C.B <= 190),
    'parity rgba background blends');
  // untouched control cell
  ACheck(IsWhite(322, 102), 'parity control cell');
end;

end.
