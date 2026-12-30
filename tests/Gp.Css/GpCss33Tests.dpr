{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpCss33Tests;

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

uses
  System.SysUtils,
  Gp.Css in '..\..\src\Gp.Css\Gp.Css.pas',
  Gp.Cssom in '..\..\src\Gp.Css\Gp.Cssom.pas',
  Gp.CssTypedOM in '..\..\src\Gp.Css\Gp.CssTypedOM.pas',
  Gp.Task in '..\..\src\Gp.Base\Gp.Task.pas',
  Gp.Color in '..\..\src\Gp.Base\Gp.Color.pas',
  Gp.Types in '..\..\src\Gp.Base\Gp.Types.pas',
  Gp.Dom in '..\..\src\Gp.Dom\Gp.Dom.pas',
  Gp.Geometry in '..\..\src\Gp.Layout\Gp.Geometry.pas',
  Gp.Dom.Markup in '..\..\src\Gp.Dom\Gp.Dom.Markup.pas',
  Gp.Dom.HtmlElements in '..\..\src\Gp.Dom\Gp.Dom.HtmlElements.pas',
  Gp.EventLoop in '..\..\src\Gp.Base\Gp.EventLoop.pas',
  Gp.Style in '..\..\src\Gp.Style\Gp.Style.pas',
  Gp.Svg.Geometry in '..\..\src\Gp.Layout\Gp.Svg.Geometry.pas',
  Gp.Svg.BoxGeometry in '..\..\src\Gp.Layout\Gp.Svg.BoxGeometry.pas',
  Gp.Svg.Text in '..\..\src\Gp.Layout\Gp.Svg.Text.pas',
  Gp.Svg.Layout in '..\..\src\Gp.Layout\Gp.Svg.Layout.pas',
  Gp.Svg.Clip in '..\..\src\Gp.Layout\Gp.Svg.Clip.pas',
  Gp.Layout in '..\..\src\Gp.Layout\Gp.Layout.pas',
  Gp.Text in '..\..\src\Gp.Text\Gp.Text.pas',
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

function CssProp(const E: TGpElement; const ASheet: TGpCssStyleSheet; const AProp: string): string;
begin
  Result := TGpCss.GetComputedStyle(E, [ASheet]).GetPropertyValue(AProp);
end;

function CssPropOn(const E: TGpElement; const ACss, AProp: string): string;
var
  Sheet: TGpCssStyleSheet;
begin
  Sheet := TGpCss.ParseStyleSheet(ACss);
  try
    Result := CssProp(E, Sheet, AProp);
  finally
    Sheet.Free;
  end;
end;

procedure TestRegistry;
var
  Info: TGpCssPropertyInfo;
begin
  Check(TGpCss.FindProperty('color', Info), 'registry has color');
  Check(Info.Kind = gpCssPropColor, 'color kind');
  Check(Info.IsInherited and (Info.Initial = 'canvastext'), 'color inherit/initial');
  Check(TGpCss.FindProperty('font-size', Info) and Info.IsInherited, 'font-size inherited');
  Check(TGpCss.FindProperty('margin-top', Info) and not Info.IsInherited, 'margin-top not inherited');
  Check(TGpCss.FindProperty('flex-grow', Info), 'registry has flex-grow (33.a)');
  Check(TGpCss.FindProperty('background', Info), 'registry has background shorthand');
  Check(not TGpCss.FindProperty('not-a-prop', Info), 'registry rejects unknown');
  Check(not TGpCss.FindProperty('--x', Info), 'custom props not in registry');
  Check(TGpCss.IsSupportedProperty('color'), 'supported color');
  Check(TGpCss.IsSupportedProperty('flex-grow'), 'supported flex-grow');
  Check(not TGpCss.IsSupportedProperty('not-a-prop'), 'unsupported unknown prop (34.a feed)');
  Check(TGpCss.IsSupportedProperty('--anything'), 'custom prop supported');
  Check(TGpCss.FindProperty('display', Info) and TGpCss.ValidatePropertyValue(Info, 'inline-block'), 'validate display keyword');
  Check(TGpCss.FindProperty('display', Info) and not TGpCss.ValidatePropertyValue(Info, 'banana'), 'validate display rejects banana');
  Check(TGpCss.FindProperty('width', Info) and TGpCss.ValidatePropertyValue(Info, '10px'), 'validate width length');
  Check(TGpCss.FindProperty('width', Info) and not TGpCss.ValidatePropertyValue(Info, 'banana'), 'validate width rejects banana');
  Check(TGpCss.SupportsPropertyValue('width', '10px'), 'supports width length');
  Check(not TGpCss.SupportsPropertyValue('width', 'banana'), 'supports width rejects banana');
  Check(not TGpCss.SupportsPropertyValue('display', 'banana'), 'supports display rejects banana');
end;

procedure TestShorthands33a;
var
  Doc: TGpDocument;
  P: TGpElement;
begin
  Doc := TGpDocument.Parse('<body><p id="x">t</p></body>');
  try
    P := Doc.GetElementById('x');

    // background (any-order components, /size, defaults emitted)
    Check(CssPropOn(P, 'p { background: url(a.png) no-repeat center / cover red; }', 'background-color') = 'red', 'bg color');
    Check(CssPropOn(P, 'p { background: url(a.png) no-repeat center / cover red; }', 'background-image') = 'url("a.png")', 'bg image');
    Check(CssPropOn(P, 'p { background: url(a.png) no-repeat center / cover red; }', 'background-repeat') = 'no-repeat', 'bg repeat');
    Check(CssPropOn(P, 'p { background: url(a.png) no-repeat center / cover red; }', 'background-position') = 'center', 'bg position');
    Check(CssPropOn(P, 'p { background: url(a.png) no-repeat center / cover red; }', 'background-size') = 'cover', 'bg size');
    Check(CssPropOn(P, 'p { background: url(a.png) no-repeat center / cover red; }', 'background-attachment') = 'scroll', 'bg attachment default');
    // shorthand/longhand ordering both ways + reset semantics
    Check(CssPropOn(P, 'p { background: red; background-color: blue; }', 'background-color') = 'blue', 'longhand after shorthand wins');
    Check(CssPropOn(P, 'p { background-color: blue; background: red; }', 'background-color') = 'red', 'shorthand after longhand wins');
    Check(CssPropOn(P, 'p { background-image: url(x); } p { background: red; }', 'background-image') = 'none', 'shorthand resets omitted longhands');

    // font
    Check(CssPropOn(P, 'p { font: italic bold 12px/1.5 Arial, sans-serif; }', 'font-style') = 'italic', 'font style');
    Check(CssPropOn(P, 'p { font: italic bold 12px/1.5 Arial, sans-serif; }', 'font-weight') = 'bold', 'font weight');
    Check(CssPropOn(P, 'p { font: italic bold 12px/1.5 Arial, sans-serif; }', 'font-size') = '12px', 'font size');
    Check(CssPropOn(P, 'p { font: italic bold 12px/1.5 Arial, sans-serif; }', 'line-height') = '1.5', 'font line-height');
    Check(CssPropOn(P, 'p { font: italic bold 12px/1.5 Arial, sans-serif; }', 'font-family') = 'Arial, sans-serif', 'font family');
    Check(CssPropOn(P, 'p { font: italic bold 12px/1.5 Arial, sans-serif; }', 'font-variant') = 'normal', 'font variant default');
    Check(CssPropOn(P, 'p { font: inherit; }', 'font-size') = 'inherit', 'font css-wide expands');

    // border side shorthands
    Check(CssPropOn(P, 'p { border-top: 2px dashed green; }', 'border-top-width') = '2px', 'border-top width');
    Check(CssPropOn(P, 'p { border-top: 2px dashed green; }', 'border-top-style') = 'dashed', 'border-top style');
    Check(CssPropOn(P, 'p { border-top: 2px dashed green; }', 'border-top-color') = 'green', 'border-top color');
    Check(CssPropOn(P, 'p { border-top: 2px dashed green; }', 'border-left-width') = '', 'border-top does not set left');

    // border-radius (corner mapping + elliptical)
    Check(CssPropOn(P, 'p { border-radius: 1px 2px / 3px; }', 'border-top-left-radius') = '1px 3px', 'radius TL elliptical');
    Check(CssPropOn(P, 'p { border-radius: 1px 2px / 3px; }', 'border-top-right-radius') = '2px 3px', 'radius TR elliptical');
    Check(CssPropOn(P, 'p { border-radius: 1px 2px / 3px; }', 'border-bottom-right-radius') = '1px 3px', 'radius BR elliptical');
    Check(CssPropOn(P, 'p { border-radius: 5px; }', 'border-bottom-left-radius') = '5px', 'radius single');

    // inset
    Check(CssPropOn(P, 'p { inset: 1px 2px 3px; }', 'top') = '1px', 'inset top');
    Check(CssPropOn(P, 'p { inset: 1px 2px 3px; }', 'right') = '2px', 'inset right');
    Check(CssPropOn(P, 'p { inset: 1px 2px 3px; }', 'bottom') = '3px', 'inset bottom');
    Check(CssPropOn(P, 'p { inset: 1px 2px 3px; }', 'left') = '2px', 'inset left');

    // list-style / outline
    Check(CssPropOn(P, 'p { list-style: square inside url(x.png); }', 'list-style-type') = 'square', 'list type');
    Check(CssPropOn(P, 'p { list-style: square inside url(x.png); }', 'list-style-position') = 'inside', 'list position');
    Check(CssPropOn(P, 'p { list-style: square inside url(x.png); }', 'list-style-image') = 'url("x.png")', 'list image');
    Check(CssPropOn(P, 'p { list-style: none; }', 'list-style-type') = 'none', 'list none');
    Check(CssPropOn(P, 'p { outline: 2px solid red; }', 'outline-width') = '2px', 'outline width');
    Check(CssPropOn(P, 'p { outline: 2px solid red; }', 'outline-style') = 'solid', 'outline style');
    Check(CssPropOn(P, 'p { outline: 2px solid red; }', 'outline-color') = 'red', 'outline color');

    // flex family
    Check(CssPropOn(P, 'p { flex: 2 30px; }', 'flex-grow') = '2', 'flex grow');
    Check(CssPropOn(P, 'p { flex: 2 30px; }', 'flex-shrink') = '1', 'flex shrink default');
    Check(CssPropOn(P, 'p { flex: 2 30px; }', 'flex-basis') = '30px', 'flex basis');
    Check(CssPropOn(P, 'p { flex: none; }', 'flex-basis') = 'auto', 'flex none basis');
    Check(CssPropOn(P, 'p { flex: 1; }', 'flex-basis') = '0%', 'flex single number basis');
    Check(CssPropOn(P, 'p { flex-flow: wrap column; }', 'flex-direction') = 'column', 'flex-flow direction');
    Check(CssPropOn(P, 'p { flex-flow: wrap column; }', 'flex-wrap') = 'wrap', 'flex-flow wrap');
    Check(CssPropOn(P, 'p { gap: 10px 20px; }', 'row-gap') = '10px', 'gap row');
    Check(CssPropOn(P, 'p { gap: 10px 20px; }', 'column-gap') = '20px', 'gap column');
    Check(CssPropOn(P, 'p { place-items: center start; }', 'align-items') = 'center', 'place-items align');
    Check(CssPropOn(P, 'p { place-items: center start; }', 'justify-items') = 'start', 'place-items justify');

    // text-decoration / transition / animation
    Check(CssPropOn(P, 'p { text-decoration: underline dotted red; }', 'text-decoration-line') = 'underline', 'textdec line');
    Check(CssPropOn(P, 'p { text-decoration: underline dotted red; }', 'text-decoration-style') = 'dotted', 'textdec style');
    Check(CssPropOn(P, 'p { text-decoration: underline dotted red; }', 'text-decoration-color') = 'red', 'textdec color');
    Check(CssPropOn(P, 'p { transition: color 1s ease-in 0.5s; }', 'transition-property') = 'color', 'transition prop');
    Check(CssPropOn(P, 'p { transition: color 1s ease-in 0.5s; }', 'transition-duration') = '1s', 'transition duration');
    Check(CssPropOn(P, 'p { transition: color 1s ease-in 0.5s; }', 'transition-timing-function') = 'ease-in', 'transition timing');
    Check(CssPropOn(P, 'p { transition: color 1s ease-in 0.5s; }', 'transition-delay') = '0.5s', 'transition delay');
    Check(CssPropOn(P, 'p { animation: spin 2s linear infinite; }', 'animation-name') = 'spin', 'animation name');
    Check(CssPropOn(P, 'p { animation: spin 2s linear infinite; }', 'animation-duration') = '2s', 'animation duration');
    Check(CssPropOn(P, 'p { animation: spin 2s linear infinite; }', 'animation-timing-function') = 'linear', 'animation timing');
    Check(CssPropOn(P, 'p { animation: spin 2s linear infinite; }', 'animation-iteration-count') = 'infinite', 'animation iteration');
  finally
    Doc.Free;
  end;
end;

procedure TestTypedValues;
var
  Doc: TGpDocument;
  P, Span: TGpElement;
  Sheet: TGpCssStyleSheet;
  Px: Double;

  function StyleProp(const E: TGpElement; const AProp: string): string;
  begin
    Result := TGpStyle.ComputedStyle(E, [Sheet]).GetPropertyValue(AProp);
  end;

begin
  Doc := TGpDocument.Parse('<html><body><div id="d"><p id="x"><span id="s">t</span></p></div></body></html>');
  try
    P := Doc.GetElementById('x');
    Span := Doc.GetElementById('s');
    Sheet := TGpCss.ParseStyleSheet(
      'html { font-size: 10px; }' +
      'body { font-size: 20px; }' +
      'div { font-size: 0.5em; }' +
      'p { font-size: 2em; margin-top: 1em; width: calc(100px + 2em); height: min(50vw, 200px);' +
      '    top: clamp(10px, 5vh, 30px); left: calc(2 * 10px); }' +
      'span { width: 2rem; height: 25vw; }');
    try
      Check(StyleProp(Doc.GetElementById('d'), 'font-size') = '10px', 'em font-size vs parent');
      Check(StyleProp(P, 'font-size') = '20px', 'em chain font-size');
      Check(StyleProp(P, 'margin-top') = '20px', 'em margin vs own font-size');
      Check(StyleProp(P, 'width') = '140px', 'calc px+em');
      Check(StyleProp(P, 'height') = '200px', 'min(vw, px)');
      Check(StyleProp(P, 'top') = '30px', 'clamp with vh');
      Check(StyleProp(P, 'left') = '20px', 'calc multiplication');
      Check(StyleProp(Span, 'width') = '20px', 'rem vs root 10px');
      Check(StyleProp(Span, 'height') = '256px', 'vw vs default viewport 1024');
    finally
      Sheet.Free;
    end;

    // % font-size/line-height resolve; other % stays specified
    Sheet := TGpCss.ParseStyleSheet(
      'body { font-size: 20px; } p { font-size: 150%; line-height: 150%; width: 50%; }');
    try
      Check(StyleProp(P, 'font-size') = '30px', 'percent font-size vs parent');
      Check(StyleProp(P, 'line-height') = '45px', 'percent line-height vs own');
      Check(StyleProp(P, 'width') = '50%', 'percent width stays specified (no basis)');
    finally
      Sheet.Free;
    end;

    Sheet := TGpCss.ParseStyleSheet(
      'p { font-size: 20px; line-height: calc(1 + 0.5); width: calc(100% - 335px); }' +
      'span { font-size: 10px; }');
    try
      Check(StyleProp(P, 'line-height') = '1.5', 'number line-height stays unitless');
      Check(StyleProp(Span, 'line-height') = '1.5', 'child inherits the line-height multiplier');
      Check(StyleProp(P, 'width') = 'calc(100% - 335px)', 'mixed width math waits for layout');
      Check(TGpStyle.TryResolveLengthPercentage('clamp(200px, 50%, 100px)', 800, Px) and (Px = 200),
        'clamp minimum wins when bounds are inverted');
      Check(not TGpStyle.TryResolveLengthPercentage('calc((100% - 335px) / 0)', 800, Px),
        'deferred math rejects division by zero');
    finally
      Sheet.Free;
    end;

    // ch/ex staged 0.5em approximation; invalid calc passes through
    Sheet := TGpCss.ParseStyleSheet(
      'body { font-size: 20px; } p { width: 10ch; height: calc(1px + red); }');
    try
      Check(StyleProp(P, 'width') = '100px', 'ch staged 0.5em');
      Check(StyleProp(P, 'height') = 'calc(1px + red)', 'invalid calc unresolved passthrough');
    finally
      Sheet.Free;
    end;

    // modern colors canonicalize to rgb()/rgba(); named passthrough
    Sheet := TGpCss.ParseStyleSheet(
      'p { color: hsl(120, 100%, 25%); background-color: lab(100% 0 0); }');
    try
      Check(StyleProp(P, 'color') = 'rgb(0,128,0)', 'hsl computed serializes rgb');
      Check(StyleProp(P, 'background-color') = 'rgb(255,255,255)', 'lab computed serializes rgb');
    finally
      Sheet.Free;
    end;
    Sheet := TGpCss.ParseStyleSheet('p { color: red; }');
    try
      Check(StyleProp(P, 'color') = 'red', 'named color passthrough');
    finally
      Sheet.Free;
    end;

    // validation drops (33.b): invalid later declaration dropped,
    // earlier valid one still wins; var() values pass through
    Sheet := TGpCss.ParseStyleSheet('p { display: block; display: banana; width: 10px; }');
    try
      Check(TGpCss.GetComputedStyle(P, [Sheet]).GetPropertyValue('display') = 'block', 'invalid later decl dropped');
    finally
      Sheet.Free;
    end;
    Sheet := TGpCss.ParseStyleSheet('p { width: banana; }');
    try
      Check(not TGpCss.GetComputedStyle(P, [Sheet]).HasProperty('width'), 'invalid width dropped');
    finally
      Sheet.Free;
    end;
    Sheet := TGpCss.ParseStyleSheet('p { display: var(--d, block); }');
    try
      Check(TGpCss.GetComputedStyle(P, [Sheet]).GetPropertyValue('display') = 'var(--d, block)', 'var() value not validation-dropped');
    finally
      Sheet.Free;
    end;
  finally
    Doc.Free;
  end;
end;

procedure TestColorSyntaxes;
var
  C: TGpColor;
  Rgba: TGpRgba;

  procedure CheckRgba(const AValue: string; const AR, AG, AB, AA: Integer; const AName: string);
  begin
    Check(TGpColor.TryParseCssColorRgba(AValue, Rgba), AName + ' parses');
    Check((Rgba.R = AR) and (Rgba.G = AG) and (Rgba.B = AB) and (Rgba.A = AA), AName + ' channels');
  end;

begin
  CheckRgba('rebeccapurple', 102, 51, 153, 255, 'rebeccapurple');
  CheckRgba('grey', 128, 128, 128, 255, 'grey alias');
  CheckRgba('darkslategrey', 47, 79, 79, 255, 'darkslategrey alias');
  CheckRgba('#ff000080', 255, 0, 0, 128, 'hex8 alpha');
  CheckRgba('#f008', 255, 0, 0, 136, 'hex4 alpha');
  CheckRgba('rgba(255,0,0,0.5)', 255, 0, 0, 128, 'rgba legacy alpha');
  CheckRgba('rgb(255 0 0 / 50%)', 255, 0, 0, 128, 'rgb modern slash alpha');
  CheckRgba('rgb(100% 0% 0%)', 255, 0, 0, 255, 'rgb percent channels');
  CheckRgba('hsl(120, 100%, 25%)', 0, 128, 0, 255, 'hsl legacy');
  CheckRgba('hsl(120deg 100% 25%)', 0, 128, 0, 255, 'hsl modern deg');
  CheckRgba('hwb(120 0% 0%)', 0, 255, 0, 255, 'hwb pure green');
  CheckRgba('lab(100% 0 0)', 255, 255, 255, 255, 'lab white');
  CheckRgba('lab(0% 0 0)', 0, 0, 0, 255, 'lab black');
  CheckRgba('oklch(1 0 0)', 255, 255, 255, 255, 'oklch white');
  CheckRgba('color(srgb 1 0 0)', 255, 0, 0, 255, 'color(srgb)');
  CheckRgba('color(display-p3 1 0 0)', 255, 0, 0, 255, 'color(display-p3 red)');
  Check(not TGpColor.TryParseCssColor('color(xyz 1 0 0)', C), 'color(xyz) staged unsupported');
  Check(not TGpColor.TryParseCssColor('rgb(from red r g b)', C), 'relative color staged unsupported');
  Check(not TGpColor.TryParseCssColor('notacolor', C), 'unknown keyword false');
end;

procedure TestSerialization33d;
var
  Doc: TGpDocument;
  P: TGpElement;
  D: TGpComputedStyleDeclaration;
  Decls: TGpCssDeclarationList;
begin
  Doc := TGpDocument.Parse('<body><p id="x" style="COLOR:  RED ;;; width:10px">t</p></body>');
  try
    P := Doc.GetElementById('x');
    Check(P.Style.CssText = 'color: RED; width: 10px;', 'cssText normalized serialization');
    Check(TGpCss.SerializeDeclarations(TGpCss.ParseDeclarations('color: red !important; margin: 0')) =
      'color: red !important; margin: 0;', 'SerializeDeclarations form');
    SetLength(Decls, 1);
    Decls[0].Name := '--MiX';
    Decls[0].Value := '1px';
    Decls[0].Important := False;
    Check(TGpCss.SerializeDeclarations(Decls) = '--MiX: 1px;', 'custom prop name case preserved');
  finally
    Doc.Free;
  end;

  // computed serialization carries resolved px values
  Doc := TGpDocument.Parse('<body><p id="x">t</p></body>');
  try
    P := Doc.GetElementById('x');
    P.SetAttribute('style', 'font-size: 20px; margin-top: 1em');
    D := Doc.GetComputedStyle(P);
    try
      Check(Pos('margin-top: 20px;', D.CssText) > 0, 'computed cssText has resolved px');
      Check(Pos('font-size: 20px;', D.CssText) > 0, 'computed cssText font-size px');
    finally
      D.Free;
    end;
  finally
    Doc.Free;
  end;
end;

begin
  ReportMemoryLeaksOnShutdown := True;
  TestRegistry;
  TestShorthands33a;
  TestTypedValues;
  TestColorSyntaxes;
  TestSerialization33d;
  Writeln('GpCss33Tests PASS');
end.
