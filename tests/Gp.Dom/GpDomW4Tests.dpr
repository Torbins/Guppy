{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpDomW4Tests;

// PLAN W4: CSSOM + fonts behavior. Exercises the CSS namespace,
// CSSStyleSheet/Rule/Declaration, MediaList, MediaQueryList, FontFace,
// FontFaceSet, CSSPseudoElement and Document.fonts surface over the
// Gp.Css parser classes.

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

uses
  System.SysUtils,
  Gp.Css in '..\..\src\Gp.Css\Gp.Css.pas',
  Gp.CssTypedOM in '..\..\src\Gp.Css\Gp.CssTypedOM.pas',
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
  Sheet: TGpCssStyleSheet;
  P: TGpPromise<TGpCssStyleSheet>;
  Pseudo, Pseudo2, Pseudo3: TGpCSSPseudoElement;
  Mql, Mql2: TGpCssMediaQueryList;
  FF, FF2: TGpCssFontFace;
  FFS: TGpCssFontFaceSet;
  SheetFF: TGpCssStyleSheet;
  FFRule: TGpCssFontFace;
  Def, Def2: TGpPropertyDefinition;
begin
  ReportMemoryLeaksOnShutdown := True;
  Doc := TGpDocument.Create;
  El := nil;
  try
    El := Doc.CreateElement('div');

    // ---- CSS namespace ----
    Check(TGpCssGlobal.Supports('(min-width: 100px)'), 'CSS.supports condition');
    Check(TGpCssGlobal.SupportsPropertyValue('display', 'flex'), 'CSS.supports property:value');
    Check(not TGpCssGlobal.SupportsPropertyValue('display', 'banana'), 'CSS.supports invalid value');
    Check(TGpCssGlobal.Escape('#foo') = '\#foo', 'CSS.escape');
    Check(TGpCssGlobal.Highlights = nil, 'CSS.highlights nil until W13');
    var NumW4 := TGpCSSUnitValue(TGpCssGlobal.Number(1)); // 64.h: real unit value
    Check(NumW4.Unit_ = '', 'CSS.number unitless (64.h)');
    Check(NumW4.CssText = '1', 'CSS.number cssText (64.h)');
    NumW4.Free;

    // ---- Document.fonts (FontFaceSource.fonts) ----
    Check(Doc.Fonts <> nil, 'Document.fonts non-nil');
    Check(TGpCssFontFaceSet(Doc.Fonts).Size = 0, 'Document.fonts empty initially');
    Check(TGpCssFontFaceSet(Doc.Fonts).Status = 'loaded', 'Document.fonts status loaded');

    // ---- CSSStyleSheet from parsed text ----
    Sheet := TGpCssStyleSheet.Parse(
      'a { color: red; }' +
      '@media screen { b { color: blue; } }' +
      '@import url("other.css");');
    Check(Sheet.SheetType = 'text/css', 'StyleSheet.type');
    Check(Sheet.Rules.Count = 3, 'StyleSheet rule count');
    Check(Sheet.Rules[0].RuleType = 1, 'style rule type');
    Check(Sheet.Rules[1].RuleType = 4, 'media rule type');
    Check(Sheet.Rules[2].RuleType = 3, 'import rule type');

    // ---- CSSRuleList / item ----
    Check(Sheet.Rules[0] <> nil, 'RuleList item(0)');
    Check(Sheet.Rules.Count = 3, 'RuleList count');

    // ---- CSSStyleRule cssText / selector ----
    Check(Sheet.Rules[0].CssText = 'a {color: red;}', 'style rule cssText');
    Check(TGpCssStyleRule(Sheet.Rules[0]).SelectorText = 'a', 'style rule selectorText');
    TGpCssStyleRule(Sheet.Rules[0]).SelectorText := 'b';
    Check(TGpCssStyleRule(Sheet.Rules[0]).SelectorText = 'b', 'style rule selectorText write');
    Check(Sheet.Rules[0].CssText = 'b {color: red;}', 'style rule cssText after selector write');

    // ---- CSSStyleDeclaration bound to rule ----
    Check(TGpCssStyleRule(Sheet.Rules[0]).Style.GetPropertyValue('color') = 'red', 'rule style getPropertyValue');
    TGpCssStyleRule(Sheet.Rules[0]).Style.SetProperty('color', 'blue');
    Check(TGpCssStyleRule(Sheet.Rules[0]).Style.GetPropertyValue('color') = 'blue', 'rule style setProperty');
    Check(TGpCssStyleRule(Sheet.Rules[0]).Style.Length = 1, 'rule style length');
    Check(TGpCssStyleRule(Sheet.Rules[0]).Style.Item(0) = 'color', 'rule style item');
    TGpCssStyleRule(Sheet.Rules[0]).Style.RemoveProperty('color');
    Check(TGpCssStyleRule(Sheet.Rules[0]).Style.Length = 0, 'rule style removeProperty');
    Check(TGpCssStyleRule(Sheet.Rules[0]).Style.ParentRule <> nil, 'rule style parentRule');

    // ---- CSSStyleRule.styleMap (64.h: populated from declarations) ----
    var SheetSM := TGpCssStyleSheet.Parse('p { width: 10px; color: red; }');
    try
      var RuleSM := TGpCssStyleRule(SheetSM.Rules[0]);
      var MapSM := TGpStylePropertyMap(RuleSM.StyleMap);
      Check(MapSM <> nil, 'style rule styleMap non-nil');
      Check(RuleSM.StyleMap = RuleSM.StyleMap, 'styleMap is cached per rule');
      Check(MapSM.Size = 2, 'styleMap size from declarations');
      Check(MapSM.Has('width'), 'styleMap has width');
      Check(TGpCSSUnitValue(MapSM.Get('width')).Value = 10, 'styleMap width value');
      Check(TGpCSSUnitValue(MapSM.Get('width')).Unit_ = 'px', 'styleMap width unit');
      Check(MapSM.Get('missing') = nil, 'styleMap missing property nil');
    finally
      SheetSM.Free;
    end;

    // ---- MediaList on sheet ----
    Sheet.Media.MediaText := 'screen, print';
    Check(Sheet.Media.Length = 2, 'sheet media length');
    Check(Sheet.Media.Item(0) = 'screen', 'sheet media item(0)');
    Sheet.Media.AppendMedium('speech');
    Check(Sheet.Media.Length = 3, 'sheet media append');
    Check(Sheet.Media.MediaText = 'screen, print, speech', 'sheet media text');
    Sheet.Media.DeleteMedium('print');
    Check(Sheet.Media.Length = 2, 'sheet media delete');
    Sheet.Media.AppendMedium('screen'); // duplicate, no-op
    Check(Sheet.Media.Length = 2, 'sheet media append duplicate no-op');

    // ---- MediaList on @media rule ----
    Check(TGpCssAtRule(Sheet.Rules[1]).Media.Length = 1, 'at-rule media length');
    Check(TGpCssAtRule(Sheet.Rules[1]).Media.Item(0) = 'screen', 'at-rule media item');
    TGpCssAtRule(Sheet.Rules[1]).Media.AppendMedium('print');
    Check(TGpCssAtRule(Sheet.Rules[1]).Media.Length = 2, 'at-rule media append');
    Check(TGpCssAtRule(Sheet.Rules[1]).ConditionText = 'screen, print', 'at-rule conditionText');

    // ---- @import rule ----
    Check(TGpCssAtRule(Sheet.Rules[2]).Href = 'other.css', 'import href');
    Check(TGpCssAtRule(Sheet.Rules[2]).LayerName = '', 'import layerName empty');
    Check(TGpCssAtRule(Sheet.Rules[2]).SupportsText = '', 'import supportsText empty');

    // ---- insertRule / deleteRule on sheet ----
    Check(Sheet.InsertRule('c { color: green; }', 1) = 1, 'sheet insertRule index');
    Check(Sheet.Rules.Count = 4, 'sheet rules after insert');
    Check(Sheet.Rules[1].CssText = 'c {color: green;}', 'inserted rule cssText');
    Sheet.DeleteRule(1);
    Check(Sheet.Rules.Count = 3, 'sheet rules after delete');

    // ---- replaceSync ----
    Sheet.ReplaceSync('d { color: yellow; }');
    Check(Sheet.Rules.Count = 1, 'sheet rules after replaceSync');
    Check(Sheet.Rules[0].CssText = 'd {color: yellow;}', 'replaceSync cssText');

    // ---- promise replace ----
    P := Sheet.Replace('e { color: orange; }');
    Check(P.IsResolved, 'replace promise resolved');
    Check(P.Result.Value = Sheet, 'replace promise value');

    // ---- WebKit aliases ----
    Sheet.AddRule('f', 'color: pink', 0);
    Check(Sheet.Rules.Count = 2, 'addRule count');
    Sheet.RemoveRule(0);
    Check(Sheet.Rules.Count = 1, 'removeRule count');

    Sheet.Free;

    // ---- CSSPseudoElement ----
    Pseudo := TGpCssom.PseudoElement(El, '::before');
    Check(Pseudo <> nil, 'pseudo element non-nil');
    Check(Pseudo.Element = El, 'pseudo element');
    Check(Pseudo.PseudoType = '::before', 'pseudo type');
    Pseudo2 := TGpCssom.PseudoElement(El, ':before');
    Check(Pseudo2.PseudoType = '::before', 'pseudo type normalized');
    Pseudo3 := TGpCssom.PseudoElement(El, 'before');
    Check(Pseudo3.PseudoType = '::before', 'pseudo type bare name');

    // ---- MediaQueryList ----
    Mql := TGpCssMediaQueryList.Create('(min-width: 100px)', TGpCss.DefaultMediaContext);
    Check(Mql.Media = '(min-width: 100px)', 'media query list media');
    Check(Mql.Matches = True, 'media query list matches');
    Mql2 := TGpCssMediaQueryList.Create('(min-width: 999999px)', TGpCss.DefaultMediaContext);
    Check(Mql2.Matches = False, 'media query list no match');

    // ---- FontFace ----
    FF := TGpCssFontFace.Create('TestFont', 'url(test.ttf)', TGpCssFontFaceDescriptors.Default);
    Check(FF.Family = 'TestFont', 'font face family');
    Check(FF.Style = 'normal', 'font face style');
    Check(FF.Weight = 'normal', 'font face weight');
    Check(FF.Status = 'unloaded', 'font face status unloaded');
    Check(not FF.HasSourceBytes, 'font face no source bytes');
    FF2 := TGpCssFontFace.Create('TestFont2', TEncoding.ASCII.GetBytes('data'), TGpCssFontFaceDescriptors.Default);
    Check(FF2.HasSourceBytes, 'font face has source bytes');
    FF2.Free;

    // ---- FontFaceSet ----
    FFS := TGpCssFontFaceSet.Create;
    Check(FFS.Status = 'loaded', 'font face set empty status loaded');
    FFS.Add(FF);
    Check(FFS.Size = 1, 'font face set size');
    Check(FFS.Has(FF), 'font face set has');
    Check(FFS.Status = 'loading', 'font face set status loading with unloaded face');
    var PLFF := FF.Load; // url(...) source: no bytes/data: URL -> error
    Check(FF.Status = 'error', 'font face load error status');
    Check(FFS.Status = 'loading', 'font face set status loading with errored face');
    PLFF.Free;
    FF2 := TGpCssFontFace.Create('TestFont3', 'data:font/ttf;base64,AA==', TGpCssFontFaceDescriptors.Default);
    FFS.Add(FF2);
    FF2.Load; // returned promise is face-owned (FLoadedPromise); do not free it
    Check(FF2.Status = 'loaded', 'font face data: load status');
    Check(FFS.Status = 'loading', 'font face set still loading while one face unloaded');
    Check(FFS.Delete(FF), 'font face set delete unloaded face');
    Check(FFS.Status = 'loaded', 'font face set status loaded when all faces loaded');
    Check(FFS.Delete(FF2), 'font face set delete loaded face');
    FF2.Free;
    Check(not FFS.Has(FF), 'font face set no longer has');
    Check(FFS.Size = 0, 'font face set size after delete');
    var PL4 := FFS.Load('nonexistent');
    Check(PL4.IsResolved, 'font face set load resolves');
    PL4.Free;
    Check(FFS.Check('nonexistent') = False, 'font face set check false');
    FFS.Free;
    FF.Free;

    // ---- FontFace from @font-face rule ----
    SheetFF := TGpCssStyleSheet.Parse('@font-face { font-family: MyFont; src: url(myfont.ttf); font-weight: bold; }');
    Check(SheetFF.Rules.Count = 1, 'font-face sheet rule count');
    Check(TGpCssAtRule(SheetFF.Rules[0]).RuleType = 5, 'font-face rule type');
    FFRule := TGpCssFontFace.FromFontFaceRule(TGpCssAtRule(SheetFF.Rules[0]));
    Check(FFRule <> nil, 'font face from rule non-nil');
    Check(FFRule.Family = 'MyFont', 'font face from rule family');
    Check(FFRule.Weight = 'bold', 'font face from rule weight');
    FFRule.Free;
    SheetFF.Free;

    // ---- registerProperty ----
    Check(not TGpCssGlobal.RegisterProperty(TGpPropertyDefinition.Default), 'registerProperty empty name fails');
    Def := TGpPropertyDefinition.Default;
    Def.Name := '--x';
    Def.Syntax := '*';
    Def.Inherits := True;
    Def.HasInitialValue := False;
    Check(TGpCssGlobal.RegisterProperty(Def), 'registerProperty custom prop');
    Def2 := TGpPropertyDefinition.Default;
    Def2.Name := '--y';
    Def2.Syntax := '<color>';
    Def2.Inherits := True;
    Def2.HasInitialValue := True;
    Def2.InitialValue := 'red';
    Check(TGpCssGlobal.RegisterProperty(Def2), 'registerProperty with initial');
    // invalid syntax should fail
    Def2.Name := '--z';
    Def2.Syntax := '<integer>';
    Def2.Inherits := True;
    Def2.HasInitialValue := True;
    Def2.InitialValue := 'not-an-integer';
    Check(not TGpCssGlobal.RegisterProperty(Def2), 'registerProperty invalid initial fails');

    // cleanup W4 objects
    Pseudo.Free;
    Pseudo2.Free;
    Pseudo3.Free;
    Mql.Free;
    Mql2.Free;
    P.Free;

    Writeln('GpDomW4Tests PASS');
  finally
    El.Free;
    Doc.Free;
  end;
end.
