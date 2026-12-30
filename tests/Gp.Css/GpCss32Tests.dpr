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
  Gp.Cssom in '..\..\src\Gp.Css\Gp.Cssom.pas',
  Gp.CssTypedOM in '..\..\src\Gp.Css\Gp.CssTypedOM.pas',
  Gp.Task in '..\..\src\Gp.Base\Gp.Task.pas',
  Gp.Color in '..\..\src\Gp.Base\Gp.Color.pas',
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
  Gp.Types in '..\..\src\Gp.Base\Gp.Types.pas',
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
  UaS, UsS, AuS: TGpCssStyleSheet;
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
      Check(SC.GetPropertyValue('margin-top') = '0px', 'all:unset initial margin');
    finally AuS.Free; AuS2.Free; end;

    // declaration order within one rule decides
    AuS := SheetWithOrigin('p { all: initial; color: red; }', gpCssOriginAuthor);
    try
      SC := TGpStyle.ComputedStyle(P, [AuS]);
      Check(SC.GetPropertyValue('color') = 'red', 'all then color: color wins');
      Check(SC.GetPropertyValue('margin-top') = '0px', 'all initial margin');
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

// ---------- 32.f: recursive (tree-ordered) layer ordering ----------

procedure TestLayerOrdering;
var
  Doc: TGpDocument;
  P: TGpElement;
  Sheet: TGpCssStyleSheet;

  function Col(const ACss: string): string;
  begin
    Sheet := TGpCss.ParseStyleSheet(ACss);
    try
      Result := CssColor(P, [Sheet]);
    finally
      Sheet.Free;
    end;
  end;

begin
  Doc := TGpDocument.Parse('<body><p id="x">t</p></body>');
  try
    P := Doc.GetElementById('x');
    // sibling subtrees order by their parent's order, not by global
    // registration index (flat ordering would pick green here)
    Check(Col('@layer a { @layer z { p { color: orange; } } }' +
      '@layer b { @layer y { p { color: purple; } } }' +
      '@layer a { @layer y { p { color: green; } } }') = 'purple', 'tree order: a subtree before b subtree');
    // sublayer after parent's own styles (preorder flattening)
    Check(Col('@layer a { @layer b { p { color: green; } } } @layer a { p { color: red; } }') = 'green', 'sublayer after parent own');
    // deep siblings by registration order
    Check(Col('@layer a { @layer b { @layer c { p { color: red; } } @layer d { p { color: blue; } } } }') = 'blue', 'deep siblings c then d');
    Check(Col('@layer a { @layer b { @layer d { p { color: blue; } } @layer c { p { color: red; } } } }') = 'red', 'deep siblings d then c');
    // dotted shorthand registers the parent chain in order
    Check(Col('@layer a.b { p { color: red; } } @layer a { @layer x { p { color: blue; } } }') = 'blue', 'dotted a.b before a.x');
    // !important reversal applies recursively
    Check(Col('@layer a { @layer b { p { color: red !important; } } @layer c { p { color: blue !important; } } }') = 'red', 'deep !important reversal');
  finally
    Doc.Free;
  end;
end;

// ---------- 32.d: @scope ----------

procedure TestScope;
var
  Doc: TGpDocument;
  P1, P2, P3, OutP, Ct: TGpElement;
  Sheet: TGpCssStyleSheet;

  function Col(const E: TGpElement; const ACss: string): string;
  begin
    Sheet := TGpCss.ParseStyleSheet(ACss);
    try
      Result := CssColor(E, [Sheet]);
    finally
      Sheet.Free;
    end;
  end;

begin
  Doc := TGpDocument.Parse(
    '<body><div class="card" id="c1"><p id="p1">a</p><div class="content" id="ct"><p id="p2">b</p></div></div>' +
    '<div class="card" id="c2"><p id="p3">c</p></div><p id="out">d</p></body>');
  try
    P1 := Doc.GetElementById('p1'); P2 := Doc.GetElementById('p2'); P3 := Doc.GetElementById('p3');
    OutP := Doc.GetElementById('out'); Ct := Doc.GetElementById('ct');

    // scoped rules apply only inside the scope; proximity beats order
    Check(Col(P1, '@scope (.card) { p { color: red; } } p { color: blue; }') = 'red', '@scope inside wins over later unscoped');
    Check(Col(P3, '@scope (.card) { p { color: red; } } p { color: blue; }') = 'red', '@scope second root');
    Check(Col(P2, '@scope (.card) { p { color: red; } } p { color: blue; }') = 'red', '@scope deep descendant');
    Check(Col(OutP, '@scope (.card) { p { color: red; } } p { color: blue; }') = 'blue', '@scope outside unaffected');

    // scope-end boundary: descendants of the end element are out of
    // scope, and so is the end element itself
    Check(Col(P1, '@scope (.card) to (.content) { p { color: red; } }') = 'red', 'to(): before boundary in scope');
    Check(Col(P2, '@scope (.card) to (.content) { p { color: red; } }') = '', 'to(): inside boundary out of scope');
    Check(Col(Ct, '@scope (.card) to (.content) { .content { color: green; } }') = '', 'to(): boundary element itself out');

    // :scope inside scoped selectors is the scoping root
    Check(Col(P1, '@scope (.card) { :scope > p { color: red; } }') = 'red', '@scope :scope > p direct child');
    Check(Col(P2, '@scope (.card) { :scope > p { color: red; } }') = '', '@scope :scope > p grandchild no');

    // nested @scope inside a style rule: implicit start = parent selector
    Check(Col(P1, '.card { @scope { p { color: teal; } } }') = 'teal', 'nested @scope implicit start');

    // nested @scope: inner root must be inside the outer root
    Check(Col(P2, '@scope (.card) { .content { @scope { p { color: gold; } } } }') = 'gold', 'nested @scope inner root');
    Check(Col(P1, '@scope (.card) { .content { @scope { p { color: gold; } } } }') = '', 'nested @scope outer only no');
    Check(Col(P2, '@scope (.card) { @scope (:scope > .content) { p { color: gold; } } }') = 'gold', 'nested @scope explicit :scope start');

    Check(Col(P1, '@scope (.card) { p { color: green; } }') = 'green', '@scope sanity');
  finally
    Doc.Free;
  end;

  // proximity-specific document
  Doc := TGpDocument.Parse('<body><div class="a" id="a"><div class="b" id="b"><p id="x">t</p></div></div></body>');
  try
    var X := Doc.GetElementById('x');
    Check(Col(X, '@scope (.a) { p { color: red; } } @scope (.b) { p { color: blue; } } @scope (.a) { p { color: green; } }') = 'blue', 'proximity: nearer root wins over later farther');
    Check(Col(X, '@scope (.a) { p { color: red; } } #x { color: blue; }') = 'blue', 'specificity before proximity');
    Check(Col(X, '@scope (.a) { p { color: red; } } p { color: blue; }') = 'red', 'scoped beats later unscoped (proximity)');
  finally
    Doc.Free;
  end;
end;

// ---------- 32.e: var() cycles + @property ----------

procedure TestVarCycles;
var
  Doc: TGpDocument;
  P: TGpElement;
  Items: TGpStyledPropertyList;
  ChainStyle: string;
  I: Integer;

  function StyleProp(const AStyle, AProp: string): string;
  begin
    P.SetAttribute('style', AStyle);
    Result := TGpStyle.ComputedStyle(P, nil).GetPropertyValue(AProp);
  end;

begin
  Doc := TGpDocument.Parse('<body><div style="color: orange"><p id="x">t</p></div></body>');
  try
    P := Doc.GetElementById('x');

    Check(StyleProp('--a: var(--b); --b: var(--a); color: var(--a, red)', 'color') = 'red', 'cycle with fallback uses fallback');
    Check(StyleProp('--a: var(--b); --b: var(--a); color: var(--a)', 'color') = 'orange', 'cycle without fallback unset inherits');
    Check(StyleProp('--a: var(--a); width: var(--a, 3px)', 'width') = '3px', 'self cycle with fallback');
    Check(StyleProp('--a: var(--b, 1px); --b: var(--a); width: var(--a)', 'width') = '1px', 'cycle rescued by inner fallback');
    Check(StyleProp('--a: var(--b); --b: var(--a); width: var(--a, var(--b, 9px))', 'width') = '9px', 'nested fallback after cycle');

    // long acyclic chain resolves (not stopped by the old depth cap)
    ChainStyle := 'width: var(--c0); --c40: 7px';
    for I := 39 downto 0 do
      ChainStyle := ChainStyle + '; --c' + IntToStr(I) + ': var(--c' + IntToStr(I + 1) + ')';
    Check(StyleProp(ChainStyle, 'width') = '7px', '40-deep acyclic chain resolves');

    // direct ResolveValue with a cyclic provider
    SetLength(Items, 2);
    Items[0].Name := '--a'; Items[0].Value := 'var(--b)';
    Items[1].Name := '--b'; Items[1].Value := 'var(--a)';
    Check(TGpStyle.ResolveValue('var(--a, red)', TGpComputedStyle.Create(Items)) = 'red', 'ResolveValue cyclic fallback');
    Check(TGpStyle.ResolveValue('var(--a)', TGpComputedStyle.Create(Items)) = '', 'ResolveValue cyclic no fallback empty');
    Check(TGpStyle.ResolveValue('1px solid var(--a, blue)', TGpComputedStyle.Create(Items)) = '1px solid blue', 'ResolveValue mid-value cyclic fallback');
  finally
    Doc.Free;
  end;
end;

procedure TestPropertyRegistration;
var
  Doc: TGpDocument;
  P: TGpElement;
  Sheet: TGpCssStyleSheet;
  Regs: TGpCssRegisteredPropertyList;
  Names: string;
  I: Integer;

  function StyleProp(const AStyle, AProp: string): string;
  begin
    if AStyle <> '' then
      P.SetAttribute('style', AStyle)
    else
      P.SetAttribute('style', '');
    Result := TGpStyle.ComputedStyle(P, [Sheet]).GetPropertyValue(AProp);
  end;

begin
  Sheet := TGpCss.ParseStyleSheet(
    '@property --len { syntax: ''<length>''; inherits: false; initial-value: 1px; }' +
    '@property --col { syntax: ''<color>''; inherits: true; initial-value: red; }' +
    '@property --any { syntax: ''*''; inherits: true; }' +
    '@property --pair { syntax: ''<length> <length>''; inherits: false; initial-value: 1px 2px; }' +
    '@property --mix { syntax: ''<length> | <number>''; inherits: false; initial-value: 4px; }' +
    '@property --bad { syntax: ''<length>''; inherits: false; }' +
    '@property --bad2 { syntax: ''<frobnicate>''; inherits: true; initial-value: 1px; }' +
    'p { width: var(--len); color: var(--col); foo: var(--pair); bar: var(--mix); }');
  try
    Regs := TGpCss.RegisteredProperties([Sheet]);
    Names := '';
    for I := 0 to High(Regs) do
      Names := Names + Regs[I].Name + ' ';
    Check(Pos('--len', Names) > 0, 'registered --len');
    Check(Pos('--col', Names) > 0, 'registered --col');
    Check(Pos('--any', Names) > 0, 'registered --any');
    Check(Pos('--bad ', Names) = 0, 'unregistered --bad (no initial for <length>)');
    Check(Pos('--bad2', Names) = 0, 'unregistered --bad2 (unknown syntax type)');
    Check(TGpCss.RegisteredValueValid('<length>', '3px'), 'valid length px');
    Check(TGpCss.RegisteredValueValid('<length>', '0'), 'valid length zero');
    Check(not TGpCss.RegisteredValueValid('<length>', '3'), 'unitless nonzero not length');
    Check(not TGpCss.RegisteredValueValid('<color>', '12px'), '12px not color');
    Check(TGpCss.RegisteredValueValid('<color>', '#fff'), 'hex color valid');

    Doc := TGpDocument.Parse('<body><div style="--len: 9px; --col: blue"><p id="x">t</p></div></body>');
    try
      P := Doc.GetElementById('x');
      // inherits:false -> registration initial, not the parent's 9px
      Check(StyleProp('', 'width') = '1px', 'registered initial when inherits false');
      // inherits:true -> parent's value
      Check(StyleProp('', 'color') = 'blue', 'registered inherits parent value');
      Check(StyleProp('', 'foo') = '1px 2px', 'registered pair initial');
      Check(StyleProp('', 'bar') = '4px', 'registered alternative initial');
      // declared invalid vs syntax -> guaranteed-invalid -> fallback
      Check(StyleProp('--len: banana; width: var(--len, 5px)', 'width') = '5px', 'invalid declared uses fallback');
      Check(StyleProp('--len: 3px; width: var(--len)', 'width') = '3px', 'valid declared length');
      // keywords against registration
      Check(StyleProp('--len: initial; width: var(--len)', 'width') = '1px', 'initial keyword uses registration initial');
      Check(StyleProp('--len: unset; width: var(--len)', 'width') = '1px', 'unset non-inherited uses initial');
      Check(StyleProp('--col: unset; color: var(--col)', 'color') = 'blue', 'unset inherited uses parent');
      Check(StyleProp('--col: initial; color: var(--col)', 'color') = 'red', 'initial keyword on --col');
      // pair validation by component count
      Check(StyleProp('--pair: 1px; foo: var(--pair, fb)', 'foo') = 'fb', 'pair wrong count invalid');
      Check(StyleProp('--pair: 1px 2px; foo: var(--pair)', 'foo') = '1px 2px', 'pair valid');
      // alternative syntax accepts the number branch
      Check(StyleProp('--mix: 7; bar: var(--mix)', 'bar') = '7', 'alternative number branch');
      Check(StyleProp('--mix: solid; bar: var(--mix, fb)', 'bar') = 'fb', 'alternative no branch invalid');
      // universal without initial: guaranteed-invalid -> fallback
      Check(StyleProp('color: var(--any, purple)', 'color') = 'purple', 'universal no initial fallback');
      Check(StyleProp('--any: hello; color: var(--any)', 'color') = 'hello', 'universal accepts any value');
    finally
      Doc.Free;
    end;
  finally
    Sheet.Free;
  end;
end;

begin
  ReportMemoryLeaksOnShutdown := True;
  TestOrigins;
  TestRevert;
  TestAllShorthand;
  TestUASheetResource;
  TestLayerOrdering;
  TestScope;
  TestVarCycles;
  TestPropertyRegistration;
  Writeln('GpCss32Tests PASS');
end.
