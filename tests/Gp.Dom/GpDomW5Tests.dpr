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
  Gp.UnicodeTables in '..\..\src\Gp.Base\Gp.UnicodeTables.pas',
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
  R1: TGpCSSNumericValue;
  Sum2: TGpCSSMathSum;
  Parsed: TGpCSSStyleValue;
  ParsedArr: TArray<TGpCSSStyleValue>;
  ParsedColor: TGpCSSColorValue;
  ParsedHsl: TGpCSSHSL;
  Mtx: TGpDOMMatrix;
  Tr2: TGpCSSTranslate;
  Rot90: TGpCSSRotate;
  Sc2: TGpCSSScale;
  SkX2: TGpCSSSkewX;
  Pers: TGpCSSPerspective;
  TV2: TGpCSSTransformValue;
  NvFactory: TGpCSSUnitValue;
  UV2px: TGpCSSUnitValue;
  A2em, A2px, A1px, A3em, A9em, Num2, Num0, Sec2: TGpCSSUnitValue;
  Deg90, Deg45, Num3: TGpCSSUnitValue;
  I: Integer;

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
  Sum2 := nil;
  Tr2 := nil;
  Rot90 := nil;
  Sc2 := nil;
  SkX2 := nil;
  Pers := nil;
  TV2 := nil;
  UV2px := nil;
  A2em := nil;
  A2px := nil;
  A1px := nil;
  A3em := nil;
  A9em := nil;
  Num2 := nil;
  Num0 := nil;
  Sec2 := nil;
  Deg90 := nil;
  Deg45 := nil;
  Num3 := nil;
  El := nil;
  Doc := TGpDocument.Create;
  try
    El := Doc.CreateElement('div');

    // ---- CSSStyleValue ----
    Parsed := TGpCSSStyleValue.Parse('color', 'red');
    Check((Parsed is TGpCSSRGB) and (TGpCSSUnitValue(TGpCSSRGB(Parsed).R).Value = 255),
      'CSSStyleValue.parse color');
    Parsed.Free;
    Parsed := TGpCSSStyleValue.Parse('width', '10px');
    Check((Parsed is TGpCSSUnitValue) and (TGpCSSUnitValue(Parsed).Value = 10) and
      (TGpCSSUnitValue(Parsed).Unit_ = 'px'), 'CSSStyleValue.parse numeric');
    Parsed.Free;
    Parsed := TGpCSSStyleValue.Parse('font-family', 'serif');
    Check((Parsed is TGpCSSKeywordValue) and (TGpCSSKeywordValue(Parsed).Value = 'serif'),
      'CSSStyleValue.parse keyword');
    Parsed.Free;
    Check(TGpCSSStyleValue.Parse('width', 'bogus!!') = nil, 'CSSStyleValue.parse invalid');
    Check(TGpCSSStyleValue.Parse('width', '') = nil, 'CSSStyleValue.parse empty');
    ParsedArr := TGpCSSStyleValue.ParseAll('width', '10px, 20px');
    Check(Length(ParsedArr) = 2, 'CSSStyleValue.parseAll length');
    Check((ParsedArr[0] is TGpCSSUnitValue) and (TGpCSSUnitValue(ParsedArr[0]).Value = 10),
      'CSSStyleValue.parseAll first');
    Check((ParsedArr[1] is TGpCSSUnitValue) and (TGpCSSUnitValue(ParsedArr[1]).Value = 20),
      'CSSStyleValue.parseAll second');
    for I := 0 to Length(ParsedArr) - 1 do ParsedArr[I].Free;

    // ---- CSSUnitValue ----
    UV := TGpCSSUnitValue.Create(10, 'px');
    Check(UV.Value = 10, 'CSSUnitValue.value');
    Check(UV.Unit_ = 'px', 'CSSUnitValue.unit');
    Check(UV.CssText = '10px', 'CSSUnitValue.cssText');
    Check(UV.Type_.Length = 1, 'CSSNumericValue.type length');

    // ---- CSSNumericValue arithmetic ----
    NV := TGpCSSUnitValue.Create(5, 'em');
    A2em := TGpCSSUnitValue.Create(2, 'em');
    A2px := TGpCSSUnitValue.Create(2, 'px');
    A1px := TGpCSSUnitValue.Create(1, 'px');
    A3em := TGpCSSUnitValue.Create(3, 'em');
    A9em := TGpCSSUnitValue.Create(9, 'em');
    Num2 := TGpCSSUnitValue.Create(2, '');
    Num0 := TGpCSSUnitValue.Create(0, '');
    Sec2 := TGpCSSUnitValue.Create(2, 's');
    R1 := NV.Add(TArray<TObject>.Create(A2em));
    Check((R1 is TGpCSSUnitValue) and (TGpCSSUnitValue(R1).Value = 7) and
      (TGpCSSUnitValue(R1).Unit_ = 'em'), 'CSSNumericValue.add same unit');
    R1.Free;
    R1 := NV.Add(TArray<TObject>.Create(A2px));
    Check((R1 is TGpCSSMathSum) and (Length(TGpCSSMathSum(R1).Values) = 2),
      'CSSNumericValue.add sum');
    Check(R1.CssText = 'calc(5em + 2px)', 'CSSNumericValue.add cssText');
    R1.Free;
    R1 := NV.Sub(TArray<TObject>.Create(A2em));
    Check((R1 is TGpCSSUnitValue) and (TGpCSSUnitValue(R1).Value = 3),
      'CSSNumericValue.sub same unit');
    R1.Free;
    R1 := NV.Sub(TArray<TObject>.Create(A1px));
    Check((R1 is TGpCSSMathSum) and
      (TGpCSSUnitValue(TGpCSSMathSum(R1).Values[1]).Value = -1),
      'CSSNumericValue.sub negates term');
    TGpCSSMathSum(R1).Values[1].Free; // negated term is unique to the sum
    R1.Free;
    Check(NV.Add(nil) = NV, 'CSSNumericValue.add empty returns self');
    Check(NV.Add(TArray<TObject>.Create(Sec2)) = nil, 'CSSNumericValue.add incompatible');
    R1 := NV.Mul(Num2);
    Check((R1 is TGpCSSUnitValue) and (TGpCSSUnitValue(R1).Value = 10),
      'CSSNumericValue.mul number');
    R1.Free;
    Check(NV.Mul(A2px) = nil, 'CSSNumericValue.mul dimensioned');
    Check(NV.Mul(nil) = nil, 'CSSNumericValue.mul nil');
    R1 := NV.IDiv(Num2);
    Check((R1 is TGpCSSUnitValue) and (TGpCSSUnitValue(R1).Value = 2.5),
      'CSSNumericValue.IDiv number');
    R1.Free;
    Check(NV.IDiv(Num0) = nil, 'CSSNumericValue.IDiv zero');
    Check(NV.IDiv(A2px) = nil, 'CSSNumericValue.IDiv dimensioned');
    R1 := NV.Min(TArray<TObject>.Create(A3em, A9em));
    Check((R1 is TGpCSSUnitValue) and (TGpCSSUnitValue(R1).Value = 3),
      'CSSNumericValue.min folds');
    R1.Free;
    R1 := NV.Max(TArray<TObject>.Create(A3em, A9em));
    Check((R1 is TGpCSSUnitValue) and (TGpCSSUnitValue(R1).Value = 9),
      'CSSNumericValue.max folds');
    R1.Free;
    Check(NV.Min(nil) = nil, 'CSSNumericValue.min empty');
    Check(NV.Equals(TArray<TObject>.Create(NV)), 'CSSNumericValue.equals same');
    Check(not NV.Equals(TArray<TObject>.Create(A2em)), 'CSSNumericValue.equals different');
    Check(not NV.Equals(nil), 'CSSNumericValue.equals empty');
    UV2px := TGpCSSUnitValue.Create(1, 'in');
    R1 := UV2px.ToUnit('px');
    Check((R1 is TGpCSSUnitValue) and (TGpCSSUnitValue(R1).Value = 96),
      'CSSNumericValue.to in->px');
    R1.Free;
    Check(NV.ToUnit('px') = nil, 'CSSNumericValue.to relative nil');
    NV.ToUnit('em').Free;
    R1 := UV2px.ToSum(['px']);
    Check((R1 is TGpCSSMathSum) and (Length(TGpCSSMathSum(R1).Values) = 1) and
      (TGpCSSUnitValue(TGpCSSMathSum(R1).Values[0]).Value = 96),
      'CSSNumericValue.toSum converts');
    TGpCSSMathSum(R1).Values[0].Free;
    R1.Free;
    Check(NV.ToSum(nil) = nil, 'CSSNumericValue.toSum empty');
    R1 := TGpCSSNumericValue.Parse('10px');
    Check((R1 is TGpCSSUnitValue) and (TGpCSSUnitValue(R1).Value = 10) and
      (TGpCSSUnitValue(R1).Unit_ = 'px'), 'CSSNumericValue.parse dimension');
    R1.Free;
    R1 := TGpCSSNumericValue.Parse('calc(1px + 2px)');
    Check((R1 is TGpCSSUnitValue) and (TGpCSSUnitValue(R1).Value = 3),
      'CSSNumericValue.parse calc folds');
    R1.Free;
    R1 := TGpCSSNumericValue.Parse('calc(2 * 3px)');
    Check((R1 is TGpCSSUnitValue) and (TGpCSSUnitValue(R1).Value = 6),
      'CSSNumericValue.parse calc mul');
    R1.Free;
    R1 := TGpCSSNumericValue.Parse('calc(1em + 2px)');
    Check((R1 is TGpCSSMathSum) and (Length(TGpCSSMathSum(R1).Values) = 2),
      'CSSNumericValue.parse calc sum');
    for I := 0 to Length(TGpCSSMathSum(R1).Values) - 1 do
      TGpCSSMathSum(R1).Values[I].Free; // parser leaves are unique to the sum
    R1.Free;
    R1 := TGpCSSNumericValue.Parse('min(10px, 20px)');
    Check((R1 is TGpCSSUnitValue) and (TGpCSSUnitValue(R1).Value = 10),
      'CSSNumericValue.parse min');
    R1.Free;
    Check(TGpCSSNumericValue.Parse('bogus') = nil, 'CSSNumericValue.parse invalid');
    TGpCSSNumericValue.Parse('10').Free;

    // ---- CSSMathValue ----
    MV := TGpCSSMathSum.Create(nil);
    Check(MV.Operator = gmoSum, 'CSSMathValue.operator sum');
    MV.Operator := gmoProduct;
    Check(MV.Operator = gmoProduct, 'CSSMathValue.operator product');

    // ---- CSSMathSum/Product/Min/Max ----
    Sum := TGpCSSMathSum.Create(nil);
    Check(Sum.Values = nil, 'CSSMathSum.values empty');
    Sum2 := TGpCSSMathSum.Create(TArray<TObject>.Create(UV, A2px));
    Check(Length(Sum2.Values) = 2, 'CSSMathSum.values stored');
    Check(Sum2.CssText = 'calc(10px + 2px)', 'CSSMathSum.cssText');
    Sum2.Free;
    Prod := TGpCSSMathProduct.Create(nil);
    Check(Prod.Values = nil, 'CSSMathProduct.values empty');
    Min := TGpCSSMathMin.Create(nil);
    Check(Min.Values = nil, 'CSSMathMin.values empty');
    Max := TGpCSSMathMax.Create(nil);
    Check(Max.Values = nil, 'CSSMathMax.values empty');

    // ---- CSSMathNegate/Invert ----
    Neg := TGpCSSMathNegate.Create(nil);
    Check(Neg.Value = nil, 'CSSMathNegate.value empty');
    Neg.Free;
    Neg := TGpCSSMathNegate.Create(UV);
    Check(Neg.Value = UV, 'CSSMathNegate.value stored');
    Check(Neg.CssText = 'calc(-10px)', 'CSSMathNegate.cssText');
    Inv := TGpCSSMathInvert.Create(nil);
    Check(Inv.Value = nil, 'CSSMathInvert.value empty');

    // ---- CSSMathClamp ----
    Clamp := TGpCSSMathClamp.Create(nil, nil, nil);
    Check(Clamp.Lower = nil, 'CSSMathClamp.lower empty');
    Check(Clamp.Value = nil, 'CSSMathClamp.value empty');
    Check(Clamp.Upper = nil, 'CSSMathClamp.upper empty');
    Clamp.Free;
    Clamp := TGpCSSMathClamp.Create(A1px, UV, A9em);
    Check(Clamp.Lower = A1px, 'CSSMathClamp.lower stored');
    Check(Clamp.Value = UV, 'CSSMathClamp.value stored');
    Check(Clamp.Upper = A9em, 'CSSMathClamp.upper stored');

    // ---- CSSColorValue ----
    ParsedColor := TGpCSSColorValue.Parse('red');
    Check((ParsedColor is TGpCSSRGB) and
      (TGpCSSUnitValue(TGpCSSRGB(ParsedColor).R).Value = 255),
      'CSSColorValue.parse named');
    Check(ParsedColor.CssText = 'rgb(255, 0, 0)', 'CSSColorValue.parse cssText');
    ParsedColor.Free;
    ParsedColor := TGpCSSColorValue.Parse('rgb(10, 20, 30)');
    Check((ParsedColor is TGpCSSRGB) and
      (TGpCSSUnitValue(TGpCSSRGB(ParsedColor).G).Value = 20),
      'CSSColorValue.parse rgb()');
    ParsedColor.Free;
    ParsedHsl := TGpCSSHSL(TGpCSSColorValue.Parse('hsl(120, 50%, 50%)'));
    Check(ParsedHsl.H = 120, 'CSSColorValue.parse hsl h');
    Check(ParsedHsl.S = 50, 'CSSColorValue.parse hsl s');
    Check(ParsedHsl.L = 50, 'CSSColorValue.parse hsl l');
    ParsedHsl.Free;
    Check(TGpCSSColorValue.Parse('bogus') = nil, 'CSSColorValue.parse invalid');

    // ---- CSSColor ----
    Color := TGpCSSColor.Create('srgb', TArray<TObject>.Create(UV, A2px, A1px), 1.0);
    Check(Color.ColorSpace = 'srgb', 'CSSColor.colorSpace');
    Check(Length(Color.Channels) = 3, 'CSSColor.channels stored');
    Check(Color.Alpha = 1.0, 'CSSColor.alpha');
    Check(Color.CssText = 'color(srgb 10px 2px 1px)', 'CSSColor.cssText');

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
    Check(TC.CssText = '', 'CSSTransformComponent.cssText bare');
    Mtx := TGpDOMMatrix(TC.ToMatrix);
    Check(Mtx.IsIdentity, 'CSSTransformComponent.toMatrix identity');
    Mtx.Free;
    Check(not TC.Is2D, 'CSSTransformComponent.is2D default');

    // ---- CSSTransformValue ----
    TV := TGpCSSTransformValue.Create(nil);
    Check(TV.Length = 0, 'CSSTransformValue.length');
    Check(TV.Item(0) = nil, 'CSSTransformValue.item empty');
    Check(not TV.Is2D, 'CSSTransformValue.is2D default');
    Mtx := TGpDOMMatrix(TV.ToMatrix);
    Check(Mtx.IsIdentity, 'CSSTransformValue.toMatrix empty identity');
    Mtx.Free;

    // ---- CSSMatrixComponent ----
    MC := TGpCSSMatrixComponent.Create(nil, TGpCSSMatrixComponentOptions.Create(False));
    Check(MC.Matrix = nil, 'CSSMatrixComponent.matrix stub');
    Check(MC.Is2D = False, 'CSSMatrixComponent.is2D from options');

    // ---- CSSTranslate ----
    Tr := TGpCSSTranslate.Create(NV, NV, NV);
    Check(Tr.X = NV, 'CSSTranslate.x');
    Check(Tr.Y = NV, 'CSSTranslate.y');
    Check(Tr.Z = NV, 'CSSTranslate.z');
    Tr2 := TGpCSSTranslate.Create(UV, A2px);
    Check(Tr2.CssText = 'translate(10px, 2px)', 'CSSTranslate.cssText');
    Mtx := TGpDOMMatrix(Tr2.ToMatrix);
    Check((Mtx.E = 10) and (Mtx.F = 2), 'CSSTranslate.toMatrix');
    Mtx.Free;
    Tr2.Free;

    // ---- CSSRotate ----
    R := TGpCSSRotate.Create(NV);
    Check(R.Angle = NV, 'CSSRotate.angle');
    R2 := TGpCSSRotate.Create(nil, nil, nil, NV);
    Check(R2.X = nil, 'CSSRotate.x empty');
    Check(R2.Y = nil, 'CSSRotate.y empty');
    Check(R2.Z = nil, 'CSSRotate.z empty');
    Deg90 := TGpCSSUnitValue.Create(90, 'deg');
    Rot90 := TGpCSSRotate.Create(Deg90);
    Mtx := TGpDOMMatrix(Rot90.ToMatrix);
    Check(Abs(Mtx.A) < 0.000001, 'CSSRotate.toMatrix cos 90');
    Check(Abs(Mtx.B - 1) < 0.000001, 'CSSRotate.toMatrix sin 90');
    Mtx.Free;
    Rot90.Free;

    // ---- CSSScale ----
    S := TGpCSSScale.Create(nil, nil, nil);
    Check(S.X = nil, 'CSSScale.x empty');
    Check(S.Y = nil, 'CSSScale.y empty');
    Check(S.Z = nil, 'CSSScale.z empty');
    Num3 := TGpCSSUnitValue.Create(3, '');
    Sc2 := TGpCSSScale.Create(Num2, Num3);
    Mtx := TGpDOMMatrix(Sc2.ToMatrix);
    Check((Mtx.A = 2) and (Mtx.D = 3), 'CSSScale.toMatrix');
    Mtx.Free;
    Sc2.Free;

    // ---- CSSSkew ----
    Sk := TGpCSSSkew.Create(NV, NV);
    Check(Sk.AX = NV, 'CSSSkew.ax');
    Check(Sk.AY = NV, 'CSSSkew.ay');

    // ---- CSSSkewX ----
    SkX := TGpCSSSkewX.Create(NV);
    Check(SkX.AX = NV, 'CSSSkewX.ax');
    Deg45 := TGpCSSUnitValue.Create(45, 'deg');
    SkX2 := TGpCSSSkewX.Create(Deg45);
    Mtx := TGpDOMMatrix(SkX2.ToMatrix);
    Check(Abs(Mtx.C - 1) < 0.000001, 'CSSSkewX.toMatrix tan 45');
    Mtx.Free;
    SkX2.Free;

    // ---- CSSSkewY ----
    SkY := TGpCSSSkewY.Create(NV);
    Check(SkY.AY = NV, 'CSSSkewY.ay');

    // ---- CSSPerspective ----
    P := TGpCSSPerspective.Create(NV);
    Check(P.Length = NV, 'CSSPerspective.length');
    Pers := TGpCSSPerspective.Create(UV);
    Mtx := TGpDOMMatrix(Pers.ToMatrix);
    Check(Abs(Mtx.M34 + 0.1) < 0.000001, 'CSSPerspective.toMatrix');
    Check(not Mtx.Is2D, 'CSSPerspective.toMatrix 3d');
    Mtx.Free;
    Pers.Free;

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

    // ---- CSSTransformValue with component ----
    TV2 := TGpCSSTransformValue.Create(TArray<TGpCSSTransformComponent>.Create(Tr));
    Check(TV2.CssText = 'translate(5em, 5em, 5em)', 'CSSTransformValue.cssText');
    TV2.Free;

    // ---- StylePropertyMap ----
    SPM2 := TGpStylePropertyMap.Create;
    Check(SPM2.Size = 0, 'StylePropertyMap.size empty');
    SPM2.SetValue('color', TArray<TObject>.Create(UV));
    Check(SPM2.Size = 1, 'StylePropertyMap.set size');
    Check(SPM2.Has('color'), 'StylePropertyMap.has');
    Check(SPM2.Has('COLOR'), 'StylePropertyMap.has case-insensitive');
    Check(SPM2.Get('color') = UV, 'StylePropertyMap.get');
    Check(Length(SPM2.GetAll('color')) = 1, 'StylePropertyMap.getAll one');
    SPM2.Append('color', TArray<TObject>.Create(A2px));
    Check(Length(SPM2.GetAll('color')) = 2, 'StylePropertyMap.append grows');
    Check(SPM2.Get('color') = UV, 'StylePropertyMap.append keeps first');
    SPM2.Append('width', TArray<TObject>.Create(A1px));
    Check(SPM2.Size = 2, 'StylePropertyMap.append new key');
    SPM2.SetValue('color', TArray<TObject>.Create(A2px));
    Check(Length(SPM2.GetAll('color')) = 1, 'StylePropertyMap.set replaces');
    Check(SPM2.Get('color') = A2px, 'StylePropertyMap.set replaced value');
    SPM2.SetValue('width', nil);
    Check(not SPM2.Has('width'), 'StylePropertyMap.set empty removes');
    SPM2.Delete('color');
    Check(not SPM2.Has('color'), 'StylePropertyMap.delete');
    Check(SPM2.Size = 0, 'StylePropertyMap.delete size');
    SPM2.SetValue('color', TArray<TObject>.Create(UV));
    SPM2.Clear;
    Check(SPM2.Size = 0, 'StylePropertyMap.clear');

    // ---- Document / Element style maps ----
    Check(El.ComputedStyleMap <> nil, 'Element.computedStyleMap');
    Check(El.AttributeStyleMap <> nil, 'Element.attributeStyleMap');

    // ---- CSS namespace factories (64.h: caller-owned unit values) ----
    NvFactory := TGpCSSUnitValue(TGpCssGlobal.Number(5));
    Check(NvFactory.Value = 5, 'CSS.number value');
    Check(NvFactory.Unit_ = '', 'CSS.number unitless');
    Check(NvFactory.CssText = '5', 'CSS.number cssText');
    NvFactory.Free;
    NvFactory := TGpCSSUnitValue(TGpCssGlobal.Px(10));
    Check(NvFactory.Value = 10, 'CSS.px value');
    Check(NvFactory.Unit_ = 'px', 'CSS.px unit');
    Check(NvFactory.CssText = '10px', 'CSS.px cssText');
    Check(NvFactory.Type_.Length = 1, 'CSS.px type length');
    NvFactory.Free;
    NvFactory := TGpCSSUnitValue(TGpCssGlobal.Em(1.5));
    Check(NvFactory.Unit_ = 'em', 'CSS.em unit');
    NvFactory.Free;
    NvFactory := TGpCSSUnitValue(TGpCssGlobal.Percent(50));
    Check(NvFactory.Unit_ = '%', 'CSS.percent unit');
    Check(NvFactory.CssText = '50%', 'CSS.percent cssText');
    NvFactory.Free;
    NvFactory := TGpCSSUnitValue(TGpCssGlobal.Deg(90));
    Check(NvFactory.Unit_ = 'deg', 'CSS.deg unit');
    Check(NvFactory.Type_.Angle = 1, 'CSS.deg type angle');
    NvFactory.Free;
    NvFactory := TGpCSSUnitValue(TGpCssGlobal.KHz(2));
    Check(NvFactory.Unit_ = 'khz', 'CSS.khz unit lowercased');
    NvFactory.Free;
    NvFactory := TGpCSSUnitValue(TGpCssGlobal.&In(1));
    Check(NvFactory.Unit_ = 'in', 'CSS.in unit');
    NvFactory.Free;
    NvFactory := TGpCSSUnitValue(TGpCssGlobal.Rcap(2));
    Check(NvFactory.Unit_ = 'rcap', 'CSS.rcap unit');
    Check(NvFactory.Type_.Length = 1, 'CSS.rcap is a length');
    NvFactory.Free;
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
    UV2px.Free;
    A2em.Free;
    A2px.Free;
    A1px.Free;
    A3em.Free;
    A9em.Free;
    Num2.Free;
    Num0.Free;
    Sec2.Free;
    Deg90.Free;
    Deg45.Free;
    Num3.Free;
    SPM.Free;
    SPM2.Free;
    El.Free;
    Doc.Free;
  end;
end.
