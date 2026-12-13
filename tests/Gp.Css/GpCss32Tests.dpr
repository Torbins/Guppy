{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpCss32Tests;

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

uses
  System.SysUtils,
  Gp.Css in '..\..\src\Gp.Css\Gp.Css.pas',
  Gp.Dom in '..\..\src\Gp.Dom\Gp.Dom.pas',
  Gp.Dom.Markup in '..\..\src\Gp.Dom\Gp.Dom.Markup.pas',
  Gp.Dom.HtmlElements in '..\..\src\Gp.Dom\Gp.Dom.HtmlElements.pas',
  Gp.EventLoop in '..\..\src\Gp.Base\Gp.EventLoop.pas',
  Gp.Style in '..\..\src\Gp.Style\Gp.Style.pas',
  Gp.Layout in '..\..\src\Gp.Layout\Gp.Layout.pas',
  Gp.Types in '..\..\src\Gp.Base\Gp.Types.pas',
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

function SheetWithOrigin(const ACss: string; const AOrigin: TGpCssOrigin): TGpCssStyleSheet;
begin
  Result := TGpCss.ParseStyleSheet(ACss);
  Result.Origin := AOrigin;
end;

function CssColor(const E: TGpElement; const ASheets: TArray<TGpCssStyleSheet>): string;
begin
  Result := TGpCss.GetComputedStyle(E, ASheets).GetPropertyValue('color');
end;

function StyleColor(const E: TGpElement; const ASheets: TArray<TGpCssStyleSheet>): string;
begin
  Result := TGpStyle.ComputedStyle(E, ASheets).GetPropertyValue('color');
end;

// ---------- 32.a: origins + !important reversal ----------

procedure TestOrigins;
var
  Doc: TGpDocument;
  P: TGpElement;
  UaS, UsS, AuS: TGpCssStyleSheet;
begin
  Doc := TGpDocument.Parse('<body><p id="x">t</p></body>');
  try
    P := Doc.GetElementById('x');

    // normal: author > user > UA, regardless of array order
    UaS := SheetWithOrigin('p { color: gray; }', gpCssOriginUA);
    UsS := SheetWithOrigin('p { color: green; }', gpCssOriginUser);
    AuS := SheetWithOrigin('p { color: red; }', gpCssOriginAuthor);
    try
      Check(CssColor(P, [AuS, UsS, UaS]) = 'red', 'author normal wins (author first)');
      Check(CssColor(P, [UaS, UsS]) = 'green', 'user normal beats UA');
      Check(CssColor(P, [UaS]) = 'gray', 'UA alone');
      Check(CssColor(P, [UsS, AuS]) = 'red', 'author beats user');
    finally UaS.Free; UsS.Free; AuS.Free; end;

    // !important reversal: UA > user > author
    UaS := SheetWithOrigin('p { color: black !important; }', gpCssOriginUA);
    UsS := SheetWithOrigin('p { color: green !important; }', gpCssOriginUser);
    AuS := SheetWithOrigin('p { color: red !important; }', gpCssOriginAuthor);
    try
      Check(CssColor(P, [AuS, UsS, UaS]) = 'black', 'UA !important beats all (reversal)');
      Check(CssColor(P, [AuS, UsS]) = 'green', 'user !important beats author !important');
    finally UaS.Free; UsS.Free; AuS.Free; end;

    // important in a stronger origin beats normal in a weaker one, and
    // UA !important beats author inline !important (author origin)
    UaS := SheetWithOrigin('p { color: black !important; }', gpCssOriginUA);
    AuS := SheetWithOrigin('p { color: red; }', gpCssOriginAuthor);
    try
      Check(CssColor(P, [AuS, UaS]) = 'black', 'UA !important beats author normal');
      P.SetAttribute('style', 'color: pink !important');
      Check(CssColor(P, [AuS, UaS]) = 'black', 'UA !important beats inline !important');
      P.SetAttribute('style', 'color: pink');
      Check(CssColor(P, [AuS, UaS]) = 'black', 'UA !important beats inline normal');
      P.SetAttribute('style', '');
      Check(CssColor(P, [AuS]) = 'red', 'author normal after inline cleared');
    finally UaS.Free; AuS.Free; end;

    // inline !important still beats author sheet !important (same origin)
    AuS := SheetWithOrigin('p { color: red !important; }', gpCssOriginAuthor);
    try
      P.SetAttribute('style', 'color: pink !important');
      Check(CssColor(P, [AuS]) = 'pink', 'inline !important beats author !important');
      P.SetAttribute('style', '');
    finally AuS.Free; end;

    // same-origin order still decides ties
    UaS := SheetWithOrigin('p { color: gray; } p { color: silver; }', gpCssOriginUA);
    try
      Check(CssColor(P, [UaS]) = 'silver', 'same origin later rule wins');
    finally UaS.Free; end;

    // shorthand expansion is per-longhand in the cascade (32.a):
    // author `margin` shorthand beats UA `margin-top` longhand, and
    // author `margin-top` beats the UA `margin` shorthand expansion
    UaS := SheetWithOrigin('p { margin-top: 99px; }', gpCssOriginUA);
    AuS := SheetWithOrigin('p { margin: 3px; }', gpCssOriginAuthor);
    try
      Check(TGpCss.GetComputedStyle(P, [UaS, AuS]).GetPropertyValue('margin-top') = '3px', 'author shorthand beats UA longhand');
      Check(TGpCss.GetComputedStyle(P, [UaS, AuS]).GetPropertyValue('margin') = '3px', 'shorthand candidate kept');
    finally UaS.Free; AuS.Free; end;
    UaS := SheetWithOrigin('p { margin: 99px; }', gpCssOriginUA);
    AuS := SheetWithOrigin('p { margin-top: 3px; }', gpCssOriginAuthor);
    try
      Check(TGpCss.GetComputedStyle(P, [UaS, AuS]).GetPropertyValue('margin-top') = '3px', 'author longhand beats UA shorthand');
      Check(TGpCss.GetComputedStyle(P, [UaS, AuS]).GetPropertyValue('margin-bottom') = '99px', 'UA shorthand expansion fills other sides');
    finally UaS.Free; AuS.Free; end;

    // layers are per-origin: same layer name in UA and author do not mix
    UaS := SheetWithOrigin('@layer a { p { color: gray; } }', gpCssOriginUA);
    AuS := SheetWithOrigin('@layer a { p { color: red; } }', gpCssOriginAuthor);
    try
      Check(CssColor(P, [UaS, AuS]) = 'red', 'per-origin layers: author wins');
      Check(CssColor(P, [AuS, UaS]) = 'red', 'per-origin layers: order independent');
    finally UaS.Free; AuS.Free; end;
  finally
    Doc.Free;
  end;
end;

// ---------- 32.b: revert rolls back to previous origin ----------

procedure TestRevert;
var
  Doc: TGpDocument;
  P: TGpElement;
  UaS, UsS, AuS, AuS2: TGpCssStyleSheet;
  CS: TGpCssComputedStyle;
begin
  Doc := TGpDocument.Parse('<body><div style="color: orange"><p id="x">t</p></div></body>');
  try
    P := Doc.GetElementById('x');

    // author revert -> UA value; other UA props unaffected
    UaS := SheetWithOrigin('p { color: gray; margin-top: 7px; }', gpCssOriginUA);
    AuS := SheetWithOrigin('p { color: revert; }', gpCssOriginAuthor);
    try
      CS := TGpCss.GetComputedStyle(P, [UaS, AuS]);
      Check(CS.GetPropertyValue('color') = 'gray', 'revert to UA');
      Check(CS.GetPropertyValue('margin-top') = '7px', 'revert leaves other props');
    finally UaS.Free; AuS.Free; end;

    // author revert -> user value when no UA declaration
    UsS := SheetWithOrigin('p { color: green; }', gpCssOriginUser);
    AuS := SheetWithOrigin('p { color: revert; }', gpCssOriginAuthor);
    try
      Check(CssColor(P, [UsS, AuS]) = 'green', 'revert to user');
    finally UsS.Free; AuS.Free; end;

    // revert with no lower origin: undeclared in cascade, then
    // inherit (color) / initial at Style level
    AuS := SheetWithOrigin('p { color: revert; margin-top: revert; }', gpCssOriginAuthor);
    try
      CS := TGpCss.GetComputedStyle(P, [AuS]);
      Check(not CS.HasProperty('color'), 'revert alone undeclared in cascade');
      Check(StyleColor(P, [AuS]) = 'orange', 'revert alone inherits at style level');
      Check(TGpStyle.ComputedStyle(P, [AuS]).GetPropertyValue('margin-top') = '0', 'revert alone initial for non-inherited');
    finally AuS.Free; end;

    // author !important revert rolls back past author normal too
    UaS := SheetWithOrigin('p { color: gray; }', gpCssOriginUA);
    AuS := SheetWithOrigin('p { color: blue; } p { color: revert !important; }', gpCssOriginAuthor);
    try
      Check(CssColor(P, [UaS, AuS]) = 'gray', '!important revert skips own origin');
    finally UaS.Free; AuS.Free; end;

    // chained revert: author revert, then user revert -> undeclared
    UsS := SheetWithOrigin('p { color: revert; }', gpCssOriginUser);
    AuS := SheetWithOrigin('p { color: revert; }', gpCssOriginAuthor);
    try
      Check(not TGpCss.GetComputedStyle(P, [UsS, AuS]).HasProperty('color'), 'chained revert undeclared');
    finally UsS.Free; AuS.Free; end;

    // UA-origin revert alone -> undeclared (previous origin: none)
    UaS := SheetWithOrigin('p { color: revert; }', gpCssOriginUA);
    try
      Check(not TGpCss.GetComputedStyle(P, [UaS]).HasProperty('color'), 'UA revert undeclared');
      Check(StyleColor(P, [UaS]) = 'orange', 'UA revert inherits at style level');
    finally UaS.Free; end;

    // inline revert (author origin) rolls back sheet rules too
    UaS := SheetWithOrigin('p { color: gray; }', gpCssOriginUA);
    AuS := SheetWithOrigin('p { color: blue; }', gpCssOriginAuthor);
    try
      P.SetAttribute('style', 'color: revert');
      Check(CssColor(P, [UaS, AuS]) = 'gray', 'inline revert to UA');
      P.SetAttribute('style', '');
    finally UaS.Free; AuS.Free; end;

    // var()-produced revert is invalid -> unset behavior at Style level
    AuS := SheetWithOrigin('p { --x: revert; color: var(--x); }', gpCssOriginAuthor);
    try
      Check(StyleColor(P, [AuS]) = 'orange', 'var-produced revert treated as unset');
    finally AuS.Free; end;

    // revert-layer still works (regression)
    AuS := SheetWithOrigin('@layer a { p { color: red; } } p { color: revert-layer; }', gpCssOriginAuthor);
    try
      Check(CssColor(P, [AuS]) = 'red', 'revert-layer regression');
    finally AuS.Free; end;
    AuS2 := nil;
  finally
    Doc.Free;
  end;
end;

// ---------- 32.c: all shorthand ----------

procedure TestAllShorthand;
var
  Doc: TGpDocument;
  P: TGpElement;
  UaS, AuS, AuS2: TGpCssStyleSheet;
  CS: TGpCssComputedStyle;
  SC: TGpComputedStyle;
begin
  Doc := TGpDocument.Parse('<body><div style="color: orange; margin-top: 9px; direction: rtl"><p id="x">t</p></div></body>');
  try
    P := Doc.GetElementById('x');

    // all: revert per-property from the UA origin
    UaS := SheetWithOrigin('p { color: gray; margin-top: 7px; }', gpCssOriginUA);
    AuS := SheetWithOrigin('p { all: revert; }', gpCssOriginAuthor);
    try
      CS := TGpCss.GetComputedStyle(P, [UaS, AuS]);
      Check(CS.GetPropertyValue('color') = 'gray', 'all:revert color from UA');
      Check(CS.GetPropertyValue('margin-top') = '7px', 'all:revert margin from UA');
    finally UaS.Free; AuS.Free; end;

    // all: unset in a later sheet overrides earlier author rules
    AuS := SheetWithOrigin('p { color: red; margin-top: 5px; }', gpCssOriginAuthor);
    AuS2 := SheetWithOrigin('p { all: unset; }', gpCssOriginAuthor);
    try
      SC := TGpStyle.ComputedStyle(P, [AuS, AuS2]);
      Check(SC.GetPropertyValue('color') = 'orange', 'all:unset inherits color');
      Check(SC.GetPropertyValue('margin-top') = '0', 'all:unset initial margin');
    finally AuS.Free; AuS2.Free; end;

    // declaration order within one rule decides
    AuS := SheetWithOrigin('p { all: initial; color: red; }', gpCssOriginAuthor);
    try
      SC := TGpStyle.ComputedStyle(P, [AuS]);
      Check(SC.GetPropertyValue('color') = 'red', 'all then color: color wins');
      Check(SC.GetPropertyValue('margin-top') = '0', 'all initial margin');
    finally AuS.Free; end;
    AuS := SheetWithOrigin('p { color: red; all: initial; }', gpCssOriginAuthor);
    try
      SC := TGpStyle.ComputedStyle(P, [AuS]);
      Check(SC.GetPropertyValue('color') = 'canvastext', 'color then all:initial wins');
    finally AuS.Free; end;

    // all: inherit takes parent values even for non-inherited props
    AuS := SheetWithOrigin('p { all: inherit; }', gpCssOriginAuthor);
    try
      SC := TGpStyle.ComputedStyle(P, [AuS]);
      Check(SC.GetPropertyValue('color') = 'orange', 'all:inherit color');
      Check(SC.GetPropertyValue('margin-top') = '9px', 'all:inherit margin from parent');
    finally AuS.Free; end;

    // direction is excluded from all (spec): inherited rtl survives
    AuS := SheetWithOrigin('p { all: initial; }', gpCssOriginAuthor);
    try
      SC := TGpStyle.ComputedStyle(P, [AuS]);
      Check(SC.GetPropertyValue('direction') = 'rtl', 'all excludes direction');
      Check(SC.GetPropertyValue('color') = 'canvastext', 'all:initial color');
    finally AuS.Free; end;

    // invalid all value is dropped, other declarations unaffected
    AuS := SheetWithOrigin('p { color: red; all: bogus; }', gpCssOriginAuthor);
    try
      Check(CssColor(P, [AuS]) = 'red', 'invalid all dropped');
    finally AuS.Free; end;

    // !important all vs UA !important: origin reversal still applies
    UaS := SheetWithOrigin('p { color: gray !important; }', gpCssOriginUA);
    AuS := SheetWithOrigin('p { all: unset !important; }', gpCssOriginAuthor);
    try
      Check(CssColor(P, [UaS, AuS]) = 'gray', 'UA !important beats author all !important');
    finally UaS.Free; AuS.Free; end;

    // custom properties are never set by all
    AuS := SheetWithOrigin('p { --x: 42; all: unset; }', gpCssOriginAuthor);
    try
      CS := TGpCss.GetComputedStyle(P, [AuS]);
      Check(CS.HasProperty('--x') and (CS.GetPropertyValue('--x') = '42'), 'all leaves custom props');
      Check(TGpStyle.ComputedStyle(P, [AuS]).GetPropertyValue('--x') = '42', 'custom prop survives all at style level');
    finally AuS.Free; end;

    // inline all: unset wins over sheet color at Css level (value unset)
    AuS := SheetWithOrigin('p { color: red; }', gpCssOriginAuthor);
    try
      P.SetAttribute('style', 'all: unset');
      Check(CssColor(P, [AuS]) = 'unset', 'inline all wins in cascade');
      Check(StyleColor(P, [AuS]) = 'orange', 'inline all:unset inherits at style level');
      P.SetAttribute('style', '');
    finally AuS.Free; end;
  finally
    Doc.Free;
  end;
end;

// ---------- 32.a: UA sheet resource ----------

procedure TestUASheetResource;
var
  Doc: TGpDocument;
  D: TGpComputedStyleDeclaration;
begin
  Check(TGpCss.UAStyleSheet = TGpCss.UAStyleSheet, 'UA sheet singleton');
  Check(TGpCss.UAStyleSheet.Origin = gpCssOriginUA, 'UA sheet origin tagged');
  Check(TGpLayout.UAStyleSheet = TGpCss.UAStyleSheet, 'TGpLayout delegates to Gp.Css UA sheet');
  Check(TGpCss.UAStyleSheet.Rules.Count > 20, 'UA sheet loaded from resource (rule count)');

  Doc := TGpDocument.Parse(
    '<html><head><title>t</title><style>div { display: inline; }</style></head>' +
    '<body><div id="d">x</div><h1 id="h">H</h1><p id="p">y</p><span id="s">z</span><q id="q">?</q></body></html>');
  try
    // document computed style includes the UA origin; author <style> wins
    D := Doc.GetComputedStyle(Doc.GetElementById('d'));
    try
      Check(D.GetPropertyValue('display') = 'inline', 'doc computed: author beats UA');
    finally D.Free; end;
    D := Doc.GetComputedStyle(Doc.GetElementById('h'));
    try
      Check(D.GetPropertyValue('display') = 'block', 'UA h1 block');
      Check(D.GetPropertyValue('font-weight') = 'bold', 'UA h1 bold');
    finally D.Free; end;
    D := Doc.GetComputedStyle(Doc.Body);
    try
      Check(D.GetPropertyValue('margin-top') = '8px', 'UA body margin');
    finally D.Free; end;
    D := Doc.GetComputedStyle(Doc.QuerySelector('title'));
    try
      Check(D.GetPropertyValue('display') = 'none', 'UA title none');
    finally D.Free; end;
    D := Doc.GetComputedStyle(Doc.QuerySelector('q'), '::before');
    try
      Check(D.GetPropertyValue('content') = 'open-quote', 'UA q::before content');
    finally D.Free; end;
  finally
    Doc.Free;
  end;

  // without the author override the UA display applies in documents
  Doc := TGpDocument.Parse('<body><div id="d">x</div></body>');
  try
    D := Doc.GetComputedStyle(Doc.GetElementById('d'));
    try
      Check(D.GetPropertyValue('display') = 'block', 'doc computed includes UA div block');
    finally D.Free; end;
  finally
    Doc.Free;
  end;
end;

begin
  ReportMemoryLeaksOnShutdown := True;
  TestOrigins;
  TestRevert;
  TestAllShorthand;
  TestUASheetResource;
  Writeln('GpCss32Tests PASS');
end.
