{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpDomW5Tests;

// PLAN W5: CSS Typed OM behavior. Exercises the CSSStyleValue hierarchy,
// numeric/math values, color values, transform components, and
// StylePropertyMap(ReadOnly) surface over Gp.CssTypedOM.

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

uses
  System.SysUtils,
  Gp.CssTypedOM in '..\..\src\Gp.Css\Gp.CssTypedOM.pas',
  Gp.Css in '..\..\src\Gp.Css\Gp.Css.pas',
  Gp.Cssom in '..\..\src\Gp.Css\Gp.Cssom.pas',
  Gp.Task in '..\..\src\Gp.Base\Gp.Task.pas',
  Gp.Color in '..\..\src\Gp.Base\Gp.Color.pas',
  Gp.Types in '..\..\src\Gp.Base\Gp.Types.pas',
  Gp.Dom in '..\..\src\Gp.Dom\Gp.Dom.pas',
  Gp.Geometry in '..\..\src\Gp.Layout\Gp.Geometry.pas',
  Gp.Dom.Markup in '..\..\src\Gp.Dom\Gp.Dom.Markup.pas',
  Gp.Dom.HtmlElements in '..\..\src\Gp.Dom\Gp.Dom.HtmlElements.pas',
  Gp.EventLoop in '..\..\src\Gp.Base\Gp.EventLoop.pas',
  Gp.Style in '..\..\src\Gp.Style\Gp.Style.pas',
  Gp.Base in '..\..\src\Gp.Base\Gp.Base.pas',
  Gp.Utf8 in '..\..\src\Gp.Base\Gp.Utf8.pas',
  Gp.TextEncoding in '..\..\src\Gp.Base\Gp.TextEncoding.pas',
  Gp.Idna in '..\..\src\Gp.Base\Gp.Idna.pas',
  Gp.IdnaTables in '..\..\src\Gp.Base\Gp.IdnaTables.pas',
  Gp.Punycode in '..\..\src\Gp.Base\Gp.Punycode.pas',
  Gp.Unicode in '..\..\src\Gp.Base\Gp.Unicode.pas',
  Gp.Url in '..\..\src\Gp.Url\Gp.Url.pas',
  Gp.Html.TreeBuilder in '..\..\src\Gp.Html\Gp.Html.TreeBuilder.pas',
  Gp.Html.Tokenizer in '..\..\src\Gp.Html\Gp.Html.Tokenizer.pas',
  Gp.Collections in '..\..\src\Gp.Base\Gp.Collections.pas',
  Gp.Html.Entities in '..\..\src\Gp.Html\Gp.Html.Entities.pas',
  Gp.Utf16 in '..\..\src\Gp.Base\Gp.Utf16.pas',
  Gp.Events in '..\..\src\Gp.Events\Gp.Events.pas';

procedure Check(Condition: Boolean; const Name: string);
begin
  if not Condition then begin Writeln('FAIL ', Name); Halt(1); end;
end;

var
  Doc: TGpDocument;
  El: TGpElement;
  UV, NV: TGpCSSUnitValue;
  MV: TGpCSSMathSum;
  Sum: TGpCSSMathSum;
  Prod: TGpCSSMathProduct;
  Min: TGpCSSMathMin;
  Max: TGpCSSMathMax;
  Neg: TGpCSSMathNegate;
  Inv: TGpCSSMathInvert;
  Clamp: TGpCSSMathClamp;
  Color: TGpCSSColor;
  RGB: TGpCSSRGB;
  HSL: TGpCSSHSL;
  HWB: TGpCSSHWB;
  Lab: TGpCSSLab;
  LCH: TGpCSSLCH;
  OKLab: TGpCSSOKLab;
  OKLCH: TGpCSSOKLCH;
  KV: TGpCSSKeywordValue;
  Img: TGpCSSImageValue;
  UV2: TGpCSSUnparsedValue;
  VRV: TGpCSSVariableReferenceValue;
  TC: TGpCSSTransformComponent;
  TV: TGpCSSTransformValue;
  MC: TGpCSSMatrixComponent;
  Tr: TGpCSSTranslate;
  R, R2: TGpCSSRotate;
  S: TGpCSSScale;
  Sk: TGpCSSSkew;
  SkX: TGpCSSSkewX;
  SkY: TGpCSSSkewY;
  P: TGpCSSPerspective;
  NA: TGpCSSNumericArray;
  SPM: TGpStylePropertyMapReadOnly;
  SPM2: TGpStylePropertyMap;

begin
  ReportMemoryLeaksOnShutdown := True;
  UV := nil;
  NV := nil;
  MV := nil;
  Sum := nil;
  Prod := nil;
  Min := nil;
  Max := nil;
  Neg := nil;
  Inv := nil;
  Clamp := nil;
  Color := nil;
  RGB := nil;
  HSL := nil;
  HWB := nil;
  Lab := nil;
  LCH := nil;
  OKLab := nil;
  OKLCH := nil;
  KV := nil;
  Img := nil;
  UV2 := nil;
  VRV := nil;
  TC := nil;
  TV := nil;
  MC := nil;
  Tr := nil;
  R := nil;
  R2 := nil;
  S := nil;
  Sk := nil;
  SkX := nil;
  SkY := nil;
  P := nil;
  NA := nil;
  SPM := nil;
  SPM2 := nil;
  El := nil;
  Doc := TGpDocument.Create;
  try
    El := Doc.CreateElement('div');

    // ---- CSSStyleValue ----
    Check(TGpCSSStyleValue.Parse('color', 'red') = nil, 'CSSStyleValue.parse stub');
    Check(TGpCSSStyleValue.ParseAll('color', 'red') = nil, 'CSSStyleValue.parseAll stub');

    // ---- CSSUnitValue ----
    UV := TGpCSSUnitValue.Create(10, 'px');
    Check(UV.Value = 10, 'CSSUnitValue.value');
    Check(UV.Unit_ = 'px', 'CSSUnitValue.unit');
    Check(UV.CssText = '', 'CSSUnitValue.cssText stub');

    // ---- CSSNumericValue ----
    NV := TGpCSSUnitValue.Create(5, 'em');
    Check(NV.Add(nil) = nil, 'CSSNumericValue.add stub');
    Check(NV.Sub(nil) = nil, 'CSSNumericValue.sub stub');
    Check(NV.Mul(nil) = nil, 'CSSNumericValue.mul stub');
    Check(NV.IDiv(nil) = nil, 'CSSNumericValue.div stub');
    Check(NV.Min(nil) = nil, 'CSSNumericValue.min stub');
    Check(NV.Max(nil) = nil, 'CSSNumericValue.max stub');
    Check(not NV.Equals(nil), 'CSSNumericValue.equals stub');
    Check(NV.ToUnit('px') = nil, 'CSSNumericValue.to stub');
    Check(NV.ToSum(nil) = nil, 'CSSNumericValue.toSum stub');
    Check(TGpCSSNumericValue.Parse('10px') = nil, 'CSSNumericValue.parse stub');

    // ---- CSSMathValue ----
    MV := TGpCSSMathSum.Create(nil);
    Check(MV.Operator = gmoSum, 'CSSMathValue.operator sum');
    MV.Operator := gmoProduct;
    Check(MV.Operator = gmoProduct, 'CSSMathValue.operator product');

    // ---- CSSMathSum/Product/Min/Max ----
    Sum := TGpCSSMathSum.Create(nil);
    Check(Sum.Values = nil, 'CSSMathSum.values stub');
    Prod := TGpCSSMathProduct.Create(nil);
    Check(Prod.Values = nil, 'CSSMathProduct.values stub');
    Min := TGpCSSMathMin.Create(nil);
    Check(Min.Values = nil, 'CSSMathMin.values stub');
    Max := TGpCSSMathMax.Create(nil);
    Check(Max.Values = nil, 'CSSMathMax.values stub');

    // ---- CSSMathNegate/Invert ----
    Neg := TGpCSSMathNegate.Create(nil);
    Check(Neg.Value = nil, 'CSSMathNegate.value stub');
    Inv := TGpCSSMathInvert.Create(nil);
    Check(Inv.Value = nil, 'CSSMathInvert.value stub');

    // ---- CSSMathClamp ----
    Clamp := TGpCSSMathClamp.Create(nil, nil, nil);
    Check(Clamp.Lower = nil, 'CSSMathClamp.lower stub');
    Check(Clamp.Value = nil, 'CSSMathClamp.value stub');
    Check(Clamp.Upper = nil, 'CSSMathClamp.upper stub');

    // ---- CSSColorValue ----
    Check(TGpCSSColorValue.Parse('red') = nil, 'CSSColorValue.parse stub');

    // ---- CSSColor ----
    Color := TGpCSSColor.Create('srgb', nil, 1.0);
    Check(Color.ColorSpace = 'srgb', 'CSSColor.colorSpace');
    Check(Color.Channels = nil, 'CSSColor.channels stub');
    Check(Color.Alpha = 1.0, 'CSSColor.alpha');

    // ---- CSSRGB ----
    RGB := TGpCSSRGB.Create(nil, nil, nil, 0.5);
    Check(RGB.R = nil, 'CSSRGB.r stub');
    Check(RGB.G = nil, 'CSSRGB.g stub');
    Check(RGB.B = nil, 'CSSRGB.b stub');
    Check(RGB.Alpha = 0.5, 'CSSRGB.alpha');

    // ---- CSSHSL ----
    HSL := TGpCSSHSL.Create(0, 50, 50, 1.0);
    Check(HSL.H = 0, 'CSSHSL.h');
    Check(HSL.S = 50, 'CSSHSL.s');
    Check(HSL.L = 50, 'CSSHSL.l');
    Check(HSL.Alpha = 1.0, 'CSSHSL.alpha');

    // ---- CSSHWB ----
    HWB := TGpCSSHWB.Create(0, nil, nil, nil);
    Check(HWB.H = 0, 'CSSHWB.h');
    Check(HWB.W = nil, 'CSSHWB.w stub');
    Check(HWB.B = nil, 'CSSHWB.b stub');

    // ---- CSSLab ----
    Lab := TGpCSSLab.Create(50, nil, nil, 1.0);
    Check(Lab.L = 50, 'CSSLab.l');
    Check(Lab.A = nil, 'CSSLab.a stub');
    Check(Lab.B = nil, 'CSSLab.b stub');

    // ---- CSSLCH ----
    LCH := TGpCSSLCH.Create(50, 50, nil, 1.0);
    Check(LCH.L = 50, 'CSSLCH.l');
    Check(LCH.C = 50, 'CSSLCH.c');
    Check(LCH.H = nil, 'CSSLCH.h stub');

    // ---- CSSOKLab ----
    OKLab := TGpCSSOKLab.Create(50, nil, nil, 1.0);
    Check(OKLab.L = 50, 'CSSOKLab.l');
    Check(OKLab.A = nil, 'CSSOKLab.a stub');
    Check(OKLab.B = nil, 'CSSOKLab.b stub');

    // ---- CSSOKLCH ----
    OKLCH := TGpCSSOKLCH.Create(50, 50, nil, 1.0);
    Check(OKLCH.L = 50, 'CSSOKLCH.l');
    Check(OKLCH.C = 50, 'CSSOKLCH.c');
    Check(OKLCH.H = nil, 'CSSOKLCH.h stub');

    // ---- CSSKeywordValue ----
    KV := TGpCSSKeywordValue.Create('red');
    Check(KV.Value = 'red', 'CSSKeywordValue.value');

    // ---- CSSImageValue ----
    Img := TGpCSSImageValue.Create;
    Check(Img <> nil, 'CSSImageValue create');

    // ---- CSSUnparsedValue ----
    UV2 := TGpCSSUnparsedValue.Create(nil);
    Check(UV2.Length = 0, 'CSSUnparsedValue.length');
    Check(UV2.Item(0) = nil, 'CSSUnparsedValue.item stub');

    // ---- CSSVariableReferenceValue ----
    VRV := TGpCSSVariableReferenceValue.Create('--x');
    Check(VRV.Variable = '--x', 'CSSVariableReferenceValue.variable');
    Check(VRV.Fallback = nil, 'CSSVariableReferenceValue.fallback stub');

    // ---- CSSTransformComponent ----
    TC := TGpCSSTransformComponent.Create;
    Check(TC.CssText = '', 'CSSTransformComponent.cssText stub');
    Check(TC.ToMatrix = nil, 'CSSTransformComponent.toMatrix stub');
    Check(not TC.Is2D, 'CSSTransformComponent.is2D default');

    // ---- CSSTransformValue ----
    TV := TGpCSSTransformValue.Create(nil);
    Check(TV.Length = 0, 'CSSTransformValue.length');
    Check(TV.Item(0) = nil, 'CSSTransformValue.item stub');
    Check(not TV.Is2D, 'CSSTransformValue.is2D default');
    Check(TV.ToMatrix = nil, 'CSSTransformValue.toMatrix stub');

    // ---- CSSMatrixComponent ----
    MC := TGpCSSMatrixComponent.Create(nil, TGpCSSMatrixComponentOptions.Create(False));
    Check(MC.Matrix = nil, 'CSSMatrixComponent.matrix stub');
    Check(MC.Is2D = False, 'CSSMatrixComponent.is2D from options');

    // ---- CSSTranslate ----
    Tr := TGpCSSTranslate.Create(NV, NV, NV);
    Check(Tr.X = NV, 'CSSTranslate.x');
    Check(Tr.Y = NV, 'CSSTranslate.y');
    Check(Tr.Z = NV, 'CSSTranslate.z');

    // ---- CSSRotate ----
    R := TGpCSSRotate.Create(NV);
    Check(R.Angle = NV, 'CSSRotate.angle');
    R2 := TGpCSSRotate.Create(nil, nil, nil, NV);
    Check(R2.X = nil, 'CSSRotate.x stub');
    Check(R2.Y = nil, 'CSSRotate.y stub');
    Check(R2.Z = nil, 'CSSRotate.z stub');

    // ---- CSSScale ----
    S := TGpCSSScale.Create(nil, nil, nil);
    Check(S.X = nil, 'CSSScale.x stub');
    Check(S.Y = nil, 'CSSScale.y stub');
    Check(S.Z = nil, 'CSSScale.z stub');

    // ---- CSSSkew ----
    Sk := TGpCSSSkew.Create(NV, NV);
    Check(Sk.AX = NV, 'CSSSkew.ax');
    Check(Sk.AY = NV, 'CSSSkew.ay');

    // ---- CSSSkewX ----
    SkX := TGpCSSSkewX.Create(NV);
    Check(SkX.AX = NV, 'CSSSkewX.ax');

    // ---- CSSSkewY ----
    SkY := TGpCSSSkewY.Create(NV);
    Check(SkY.AY = NV, 'CSSSkewY.ay');

    // ---- CSSPerspective ----
    P := TGpCSSPerspective.Create(NV);
    Check(P.Length = NV, 'CSSPerspective.length');

    // ---- CSSNumericArray ----
    NA := TGpCSSNumericArray.Create(nil);
    Check(NA.Length = 0, 'CSSNumericArray.length');
    Check(NA.Item(0) = nil, 'CSSNumericArray.item stub');

    // ---- StylePropertyMapReadOnly ----
    SPM := TGpStylePropertyMapReadOnly.Create;
    Check(SPM.Size = 0, 'StylePropertyMapReadOnly.size');
    Check(SPM.Get('color') = nil, 'StylePropertyMapReadOnly.get stub');
    Check(SPM.GetAll('color') = nil, 'StylePropertyMapReadOnly.getAll stub');
    Check(not SPM.Has('color'), 'StylePropertyMapReadOnly.has stub');

    // ---- StylePropertyMap ----
    SPM2 := TGpStylePropertyMap.Create;
    SPM2.SetValue('color', nil);
    SPM2.Append('color', nil);
    SPM2.Delete('color');
    SPM2.Clear;

    // ---- Document / Element style maps ----
    Check(El.ComputedStyleMap <> nil, 'Element.computedStyleMap');
    Check(El.AttributeStyleMap <> nil, 'Element.attributeStyleMap');

    // ---- CSS namespace factories ----
    Check(TGpCssGlobal.Number(5) = nil, 'CSS.number stub');
    Check(TGpCssGlobal.Px(10) = nil, 'CSS.px stub');
    Check(TGpCssGlobal.Em(1) = nil, 'CSS.em stub');
    Check(TGpCssGlobal.Supports('(min-width: 100px)'), 'CSS.supports');
    Check(TGpCssGlobal.Escape('#foo') = '\#foo', 'CSS.escape');

    Writeln('GpDomW5Tests PASS');
  finally
    UV.Free;
    NV.Free;
    MV.Free;
    Sum.Free;
    Prod.Free;
    Min.Free;
    Max.Free;
    Neg.Free;
    Inv.Free;
    Clamp.Free;
    Color.Free;
    RGB.Free;
    HSL.Free;
    HWB.Free;
    Lab.Free;
    LCH.Free;
    OKLab.Free;
    OKLCH.Free;
    KV.Free;
    Img.Free;
    UV2.Free;
    VRV.Free;
    TC.Free;
    TV.Free;
    MC.Free;
    Tr.Free;
    R.Free;
    R2.Free;
    S.Free;
    Sk.Free;
    SkX.Free;
    SkY.Free;
    P.Free;
    NA.Free;
    SPM.Free;
    SPM2.Free;
    El.Free;
    Doc.Free;
  end;
end.
