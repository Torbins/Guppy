{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpCss31Tests;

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

function ContainsEl(const Arr: TArray<TGpElement>; const E: TGpElement): Boolean;
var
  I: Integer;
begin
  Result := False;
  for I := 0 to High(Arr) do
    if Arr[I] = E then
      Exit(True);
end;

// ---------- 31.a: element state model ----------

procedure TestElementState;
var
  Doc: TGpDocument;
  Wrap, Inner, Cb, Cb2, Rad, Sel, Opt1, Opt2, Btn, Txt, Dis, Leg, Fin: TGpElement;
  Lnk, Ar, Lk, NoHref, Ph, Ta, Req, Opt, Hid, Tgt, Em, Num, Ml, SReq, TReq: TGpElement;
  Sheet: TGpCssStyleSheet;
  CS: TGpCssComputedStyle;
begin
  Doc := TGpDocument.Parse(
    '<body>' +
    '<div id="wrap"><span id="inner" tabindex="-1">x</span></div>' +
    '<input id="cb" type="checkbox" checked>' +
    '<input id="cb2" type="checkbox">' +
    '<input id="rad" type="radio" checked>' +
    '<select id="sel"><option id="o1" value="1">one</option><option id="o2" value="2" selected>two</option></select>' +
    '<button id="btn" disabled>b</button>' +
    '<input id="txt" type="text">' +
    '<input id="dis" type="text" disabled>' +
    '<fieldset disabled><legend><input id="leg" type="text"></legend><input id="fin" type="text"></fieldset>' +
    '<a id="lnk" href="/x">l</a><area id="ar" href="/y"><link id="lk" href="/z"><a id="nohref">n</a>' +
    '<input id="ph" type="text" placeholder="Name">' +
    '<textarea id="ta" placeholder="Bio"></textarea>' +
    '<input id="req" type="text" required>' +
    '<input id="opt" type="text">' +
    '<input id="hid" type="hidden" required>' +
    '<input id="em" type="email" value="not-an-email">' +
    '<input id="num" type="number" value="5" min="10">' +
    '<input id="ml" type="text" maxlength="2" value="abcd">' +
    '<select id="sreq" required><option value="">choose</option><option value="1">one</option></select>' +
    '<textarea id="treq" required></textarea>' +
    '<div id="tgt"></div>' +
    '</body>');
  try
    Wrap := Doc.GetElementById('wrap'); Inner := Doc.GetElementById('inner');
    Cb := Doc.GetElementById('cb'); Cb2 := Doc.GetElementById('cb2'); Rad := Doc.GetElementById('rad');
    Sel := Doc.GetElementById('sel'); Opt1 := Doc.GetElementById('o1'); Opt2 := Doc.GetElementById('o2');
    Btn := Doc.GetElementById('btn'); Txt := Doc.GetElementById('txt'); Dis := Doc.GetElementById('dis');
    Leg := Doc.GetElementById('leg'); Fin := Doc.GetElementById('fin');
    Lnk := Doc.GetElementById('lnk'); Ar := Doc.GetElementById('ar'); Lk := Doc.GetElementById('lk');
    NoHref := Doc.GetElementById('nohref');
    Ph := Doc.GetElementById('ph'); Ta := Doc.GetElementById('ta');
    Req := Doc.GetElementById('req'); Opt := Doc.GetElementById('opt'); Hid := Doc.GetElementById('hid');
    Tgt := Doc.GetElementById('tgt'); Em := Doc.GetElementById('em'); Num := Doc.GetElementById('num');
    Ml := Doc.GetElementById('ml'); SReq := Doc.GetElementById('sreq'); TReq := Doc.GetElementById('treq');
    Check(Wrap <> nil, 'setup wrap');

    // :hover / :active match the flagged element and its ancestors
    Check(not TGpCss.Matches(Inner, ':hover'), 'no hover before state');
    Inner.Hovered := True;
    Check(TGpCss.Matches(Inner, ':hover'), ':hover self');
    Check(TGpCss.Matches(Wrap, 'div:hover'), ':hover ancestor');
    Check(TGpCss.Matches(Inner, ':hover > span'), ':hover in combinator query');
    Check(not TGpCss.Matches(Cb, ':hover'), ':hover unrelated');
    Inner.Hovered := False;
    Check(not TGpCss.Matches(Wrap, ':hover'), ':hover cleared');
    Inner.Active := True;
    Check(TGpCss.Matches(Inner, ':active'), ':active self');
    Check(TGpCss.Matches(Wrap, ':active'), ':active ancestor');
    Inner.Active := False;

    // focus model: Focus()/Blur(), :focus, :focus-visible, :focus-within
    Check(not TGpCss.Matches(Inner, ':focus'), 'no focus before');
    Inner.Focus;
    Check(TGpCss.Matches(Inner, ':focus'), ':focus after Focus()');
    Check(TGpCss.Matches(Wrap, ':focus-within'), ':focus-within ancestor');
    Check(TGpCss.Matches(Doc.Body, ':focus-within'), ':focus-within body');
    Check(Doc.ActiveElement = Inner, 'activeElement is focused element');
    Check(not TGpCss.Matches(Inner, ':focus-visible'), 'no focus-visible ring by default (staged modality)');
    Inner.FocusVisible := True;
    Check(TGpCss.Matches(Inner, ':focus-visible'), ':focus-visible with flag');
    Check(not TGpCss.Matches(Wrap, ':focus-visible'), 'focus-visible does not climb');
    Txt.Focus;
    Check(not TGpCss.Matches(Inner, ':focus'), 'focus moves (old cleared)');
    Check(TGpCss.Matches(Txt, ':focus'), 'focus on new element');
    Check(Doc.ActiveElement = Txt, 'activeElement moved');
    Txt.Blur;
    Check(not TGpCss.Matches(Txt, ':focus'), 'blur clears focus');
    Check(Doc.ActiveElement = Doc.Body, 'activeElement falls back to body');

    // dynamic pseudo in the cascade (Gp.Css + Gp.Style computed)
    Sheet := TGpCss.ParseStyleSheet('span:hover { color: red; } span { color: blue; }');
    try
      CS := TGpCss.GetComputedStyle(Inner, TArray<TGpCssStyleSheet>.Create(Sheet));
      Check(CS.GetPropertyValue('color') = 'blue', 'cascade without hover');
      Inner.Hovered := True;
      CS := TGpCss.GetComputedStyle(Inner, TArray<TGpCssStyleSheet>.Create(Sheet));
      Check(CS.GetPropertyValue('color') = 'red', 'cascade with hover');
      Inner.Hovered := False;
    finally
      Sheet.Free;
    end;

    // :checked from live control state (attribute and property driven)
    Check(TGpCss.Matches(Cb, ':checked'), ':checked attr checkbox');
    Check(TGpCss.Matches(Rad, ':checked'), ':checked attr radio');
    Check(not TGpCss.Matches(Cb2, ':checked'), ':checked unchecked');
    TGpHTMLInputElement(Cb2).Checked := True;
    Check(TGpCss.Matches(Cb2, ':checked'), ':checked property set');
    TGpHTMLInputElement(Cb2).Checked := False;
    Check(not TGpCss.Matches(Cb2, ':checked'), ':checked property cleared');
    Check(TGpCss.Matches(Opt2, ':checked'), ':checked selected option');
    Check(not TGpCss.Matches(Opt1, ':checked'), ':checked unselected option');
    TGpHTMLOptionElement(Opt1).Selected := True;
    Check(TGpCss.Matches(Opt1, ':checked'), ':checked option property');

    // :disabled / :enabled (incl. disabled-fieldset + first-legend rule)
    Check(TGpCss.Matches(Btn, ':disabled'), ':disabled button');
    Check(not TGpCss.Matches(Btn, ':enabled'), 'disabled button not enabled');
    Check(TGpCss.Matches(Dis, ':disabled'), ':disabled input');
    Check(TGpCss.Matches(Txt, ':enabled'), ':enabled plain input');
    Check(not TGpCss.Matches(Txt, ':disabled'), 'plain input not disabled');
    Check(TGpCss.Matches(Fin, ':disabled'), ':disabled via fieldset');
    Check(TGpCss.Matches(Leg, ':enabled'), 'first-legend descendant stays enabled');
    Check(not TGpCss.Matches(Hid, ':disabled'), 'hidden input not a disabled candidate');
    Check(not TGpCss.Matches(Hid, ':enabled'), 'hidden input not enabled candidate');
    Check(not TGpCss.Matches(Wrap, ':enabled'), 'div not enabled candidate');

    // :target from the document URL fragment
    Check(not TGpCss.Matches(Tgt, ':target'), 'no target without fragment');
    Doc.URL := 'https://example.test/page#tgt';
    Check(TGpCss.Matches(Tgt, ':target'), ':target matches fragment id');
    Check(not TGpCss.Matches(Wrap, ':target'), ':target other element');

    // :link / :visited / :any-link (+ activation marks visited)
    Check(TGpCss.Matches(Lnk, ':link'), ':link anchor');
    Check(TGpCss.Matches(Lnk, ':any-link'), ':any-link anchor');
    Check(not TGpCss.Matches(Lnk, ':visited'), 'anchor not visited yet');
    Check(TGpCss.Matches(Ar, ':any-link'), ':any-link area');
    Check(TGpCss.Matches(Lk, ':link'), ':link link element');
    Check(not TGpCss.Matches(NoHref, ':any-link'), 'anchor without href not any-link');
    Lnk.Visited := True;
    Check(TGpCss.Matches(Lnk, ':visited'), ':visited after flag');
    Check(not TGpCss.Matches(Lnk, ':link'), 'visited anchor not :link');
    Check(TGpCss.Matches(Lnk, ':any-link'), 'visited still :any-link');

    // :placeholder-shown
    Check(TGpCss.Matches(Ph, ':placeholder-shown'), 'placeholder-shown input empty');
    TGpHTMLInputElement(Ph).Value := 'x';
    Check(not TGpCss.Matches(Ph, ':placeholder-shown'), 'placeholder hidden once valued');
    TGpHTMLInputElement(Ph).Value := '';
    Check(TGpCss.Matches(Ph, ':placeholder-shown'), 'placeholder shown again');
    Check(TGpCss.Matches(Ta, ':placeholder-shown'), 'placeholder-shown textarea');
    Check(not TGpCss.Matches(Txt, ':placeholder-shown'), 'no placeholder attr -> not shown');

    // :required / :optional
    Check(TGpCss.Matches(Req, ':required'), ':required');
    Check(not TGpCss.Matches(Req, ':optional'), 'required not optional');
    Check(TGpCss.Matches(Opt, ':optional'), ':optional');
    Check(TGpCss.Matches(SReq, ':required'), ':required select');
    Check(TGpCss.Matches(TReq, ':required'), ':required textarea');
    Check(not TGpCss.Matches(Hid, ':required'), 'hidden excluded from :required');
    Check(not TGpCss.Matches(Wrap, ':optional'), 'div not optional candidate');

    // :valid / :invalid + CheckValidity agreement
    Check(TGpCss.Matches(Req, ':invalid'), 'required empty invalid');
    Check(not TGpCss.Matches(Req, ':valid'), 'required empty not valid');
    Check(not TGpHTMLInputElement(Req).CheckValidity, 'checkValidity false when invalid');
    TGpHTMLInputElement(Req).Value := 'x';
    Check(TGpCss.Matches(Req, ':valid'), 'required filled valid');
    Check(TGpHTMLInputElement(Req).CheckValidity, 'checkValidity true when valid');
    Check(TGpCss.Matches(Opt, ':valid'), 'optional empty is valid');
    Check(not TGpCss.Matches(Dis, ':valid'), 'disabled barred from :valid');
    Check(not TGpCss.Matches(Dis, ':invalid'), 'disabled barred from :invalid');
    Check(not TGpCss.Matches(Hid, ':valid'), 'hidden barred from :valid');
    Check(not TGpCss.Matches(Wrap, ':valid'), 'div not a validity candidate');
    Check(TGpCss.Matches(Em, ':invalid'), 'bad email invalid');
    TGpHTMLInputElement(Em).Value := 'a@b.test';
    Check(TGpCss.Matches(Em, ':valid'), 'good email valid');
    Check(TGpCss.Matches(Num, ':invalid'), 'number below min invalid');
    TGpHTMLInputElement(Num).Value := '15';
    Check(TGpCss.Matches(Num, ':valid'), 'number in range valid');
    Check(TGpCss.Matches(Ml, ':invalid'), 'maxlength exceeded invalid');
    TGpHTMLInputElement(Ml).Value := 'ab';
    Check(TGpCss.Matches(Ml, ':valid'), 'maxlength respected valid');
    Opt.SetAttribute('pattern', '[0-9]+');
    TGpHTMLInputElement(Opt).Value := 'abc';
    Check(TGpCss.Matches(Opt, ':invalid'), 'pattern mismatch invalid');
    TGpHTMLInputElement(Opt).Value := '123';
    Check(TGpCss.Matches(Opt, ':valid'), 'pattern match valid');
    Check(TGpCss.Matches(SReq, ':invalid'), 'required select with empty choice invalid');
    TGpHTMLSelectElement(SReq).Value := '1';
    Check(TGpCss.Matches(SReq, ':valid'), 'required select with choice valid');
    Check(TGpCss.Matches(TReq, ':invalid'), 'required empty textarea invalid');
    TGpHTMLTextAreaElement(TReq).Value := 'hi';
    Check(TGpCss.Matches(TReq, ':valid'), 'filled textarea valid');
    Check(Sel <> nil, 'setup select');
  finally
    Doc.Free;
  end;
end;

// ---------- 31.b: pseudo-elements in the cascade ----------

procedure TestPseudoCascade;
var
  Doc: TGpDocument;
  P: TGpElement;
  ElStyle, Before, After, FirstLetter, Bogus: TGpComputedStyleDeclaration;
  Sheet: TGpCssStyleSheet;
  Ctx: TGpMediaContext;
  CS: TGpCssComputedStyle;
  CS2: TGpComputedStyle;
begin
  Doc := TGpDocument.Parse(
    '<html><head><style>' +
    'p { color: blue; margin-top: 3px; }' +
    'p::before { content: "x"; color: red; }' +
    'p::after { color: green; }' +
    'p::first-line { font-weight: bold; }' +
    'p::first-letter { font-size: 20px; }' +
    'li::marker { color: purple; }' +
    '</style></head><body><div><p id="p1">hi</p><ul><li id="li1">item</li></ul></div></body></html>');
  try
    P := Doc.GetElementById('p1');
    Check(P <> nil, 'setup p');

    ElStyle := Doc.GetComputedStyle(P);
    try
      Check(ElStyle.GetPropertyValue('color') = 'blue', 'element style from element rule');
      Check(ElStyle.GetPropertyValue('margin-top') = '3px', 'element margin');
      Check(ElStyle.GetPropertyValue('content') = 'normal', 'pseudo rule does not leak into element style');
    finally ElStyle.Free; end;

    Before := Doc.GetComputedStyle(P, '::before');
    try
      Check(Before.PseudoElement = '::before', 'pseudo name recorded');
      Check(Before.GetPropertyValue('color') = 'red', '::before color');
      Check(Before.GetPropertyValue('content') = '"x"', '::before content');
      Check(Before.GetPropertyValue('margin-top') = '0', 'element rule does not leak into ::before');
    finally Before.Free; end;

    Before := Doc.GetComputedStyle(P, ':before');
    try
      Check(Before.GetPropertyValue('color') = 'red', 'legacy :before arg accepted');
    finally Before.Free; end;

    After := Doc.GetComputedStyle(P, '::after');
    try
      Check(After.GetPropertyValue('color') = 'green', '::after color');
    finally After.Free; end;

    FirstLetter := Doc.GetComputedStyle(P, '::first-letter');
    try
      Check(FirstLetter.GetPropertyValue('font-size') = '20px', '::first-letter size');
      Check(FirstLetter.GetPropertyValue('color') = 'blue', '::first-letter inherits color from originating element');
    finally FirstLetter.Free; end;

    Bogus := Doc.GetComputedStyle(P, '::bogus');
    try
      Check(Bogus.GetPropertyValue('color') = 'blue', 'unknown pseudo inherits only');
      Check(Bogus.GetPropertyValue('content') = 'normal', 'unknown pseudo gets initial content');
    finally Bogus.Free; end;

    // Gp.Css-level cascade with explicit context + normalization equivalence
    Sheet := TGpCss.ParseStyleSheet('p::before { color: red; } p { color: blue; }');
    try
      Ctx := Default(TGpMediaContext);
      Ctx.MediaType := 'screen'; Ctx.Width := 1024; Ctx.Height := 768;
      Ctx.Orientation := 'landscape'; Ctx.ColorScheme := 'light';
      CS := TGpCss.GetComputedStyleCtxPseudo(P, TArray<TGpCssStyleSheet>.Create(Sheet), Ctx, 'before');
      Check(CS.GetPropertyValue('color') = 'red', 'css-level ::before');
      CS := TGpCss.GetComputedStyleCtxPseudo(P, TArray<TGpCssStyleSheet>.Create(Sheet), Ctx, '::BEFORE');
      Check(CS.GetPropertyValue('color') = 'red', 'css-level ::BEFORE normalized');
      CS := TGpCss.GetComputedStyleCtx(P, TArray<TGpCssStyleSheet>.Create(Sheet), Ctx);
      Check(CS.GetPropertyValue('color') = 'blue', 'css-level element excludes pseudo rules');
      Check(TGpCss.NormalizePseudoElementName('::Before') = 'before', 'normalize pseudo name');
      Check(TGpCss.NormalizePseudoElementName('') = '', 'normalize empty pseudo');
    finally
      Sheet.Free;
    end;

    // nested pseudo-element rule (30.c desugaring -> :is(p)::after)
    Sheet := TGpCss.ParseStyleSheet('p { &::after { color: teal; } }');
    try
      CS := TGpCss.GetComputedStyleCtxPseudo(P, TArray<TGpCssStyleSheet>.Create(Sheet), Ctx, '::after');
      Check(CS.GetPropertyValue('color') = 'teal', 'nested ::after applies to pseudo');
      CS := TGpCss.GetComputedStyleCtx(P, TArray<TGpCssStyleSheet>.Create(Sheet), Ctx);
      Check(not CS.HasProperty('color'), 'nested ::after not in element style');
    finally
      Sheet.Free;
    end;

    // Gp.Style-level: pseudo inherits through the originating element
    Sheet := TGpCss.ParseStyleSheet('div { color: orange; } p::before { font-size: 9px; }');
    try
      CS2 := TGpStyle.ComputedStyleForPseudo(P, TArray<TGpCssStyleSheet>.Create(Sheet), '::before');
      Check(CS2.GetPropertyValue('font-size') = '9px', 'style-level pseudo own prop');
      Check(CS2.GetPropertyValue('color') = 'orange', 'style-level pseudo inherits via originating element');
    finally
      Sheet.Free;
    end;
  finally
    Doc.Free;
  end;
end;

// ---------- 31.c: :scope, :has anchoring, nth-of-S, :lang/:dir/:defined ----------

procedure TestScopeAndHas;
var
  Doc: TGpDocument;
  Outer, Mid, S1, H, Deep, A1, E1: TGpElement;
  Sheet: TGpCssStyleSheet;
  CS: TGpCssComputedStyle;
begin
  Doc := TGpDocument.Parse(
    '<body><div id="outer"><div id="mid"><span id="s1">x</span></div></div>' +
    '<div id="h"><p><span id="deep">x</span></p></div>' +
    '<span id="a1"></span><em id="e1"></em></body>');
  try
    Outer := Doc.GetElementById('outer'); Mid := Doc.GetElementById('mid'); S1 := Doc.GetElementById('s1');
    H := Doc.GetElementById('h'); Deep := Doc.GetElementById('deep');
    A1 := Doc.GetElementById('a1'); E1 := Doc.GetElementById('e1');

    // :scope = the element querySelector/matches was called on
    Check(Mid.QuerySelector(':scope > span') = S1, ':scope > span from mid');
    Check(Mid.QuerySelector(':scope span') = S1, ':scope span from mid');
    Check(Outer.QuerySelector(':scope span') = S1, ':scope span from outer');
    Check(Length(Mid.QuerySelectorAll(':scope')) = 0, 'element qsa :scope excludes self');
    Check(Mid.Matches(':scope'), 'matches :scope is self');
    Check(S1.Matches(':scope'), 'matches :scope on span is span');
    Check(not S1.Matches(':scope > span'), 'matches :scope > span false on span itself');
    Check(Doc.QuerySelector(':scope > body') = Doc.Body, 'document :scope is documentElement');
    Check(S1.Closest(':scope') = S1, 'closest :scope is self');
    Check(S1.Closest('div:has(> span)') = Mid, 'closest with anchored :has');

    // :has relative anchoring (regression: ancestors above the :has
    // element must not satisfy the relative selector)
    Check(TGpCss.Matches(H, ':has(span)'), ':has descendant');
    Check(not TGpCss.Matches(H, ':has(> span)'), ':has child no (grandchild)');
    Check(TGpCss.Matches(H, ':has(> p)'), ':has child yes');
    Check(not TGpCss.Matches(H, ':has(body span)'), ':has anchored: body above scope fails');
    Check(not TGpCss.Matches(H, ':has(div span)'), ':has anchored: div must be below scope');
    Check(TGpCss.Matches(H, ':has(:scope > p)'), ':has explicit :scope child');
    Check(TGpCss.Matches(H, ':has(:scope span)'), ':has explicit :scope descendant');
    Check(TGpCss.Matches(H, ':has(p > span)'), ':has complex descendant chain');
    Check(TGpCss.Matches(H, ':has(p span)'), ':has complex chain 2');
    Check(not TGpCss.Matches(H, ':has(p > em)'), ':has complex no match');
    Check(TGpCss.Matches(A1, ':has(+ em)'), ':has next sibling');
    Check(TGpCss.Matches(A1, ':has(:scope + em)'), ':has explicit scope next sibling');
    Check(TGpCss.Matches(A1, ':has(:scope ~ em)'), ':has explicit scope subsequent sibling');
    Check(not TGpCss.Matches(A1, ':has(+ span)'), ':has next sibling no');
    Check(not TGpCss.Matches(Deep, ':has(article)'), ':has leaf false');
    Check(E1 <> nil, 'setup em');

    // stylesheet cascade: :scope is the document element (31.c)
    Sheet := TGpCss.ParseStyleSheet(':scope > body { color: red; }');
    try
      CS := TGpCss.GetComputedStyle(Doc.Body, TArray<TGpCssStyleSheet>.Create(Sheet));
      Check(CS.GetPropertyValue('color') = 'red', 'cascade :scope is documentElement');
      CS := TGpCss.GetComputedStyle(Mid, TArray<TGpCssStyleSheet>.Create(Sheet));
      Check(not CS.HasProperty('color'), 'cascade :scope does not match mid');
    finally
      Sheet.Free;
    end;
  finally
    Doc.Free;
  end;
end;

procedure TestNthOfLangDirDefined;
var
  Doc: TGpDocument;
  Lis: TGpElementList;
  PEl, SFr, SEn, SRtl, Auto1, Cust, Plain: TGpElement;
  Spec: TGpCssSpecificity;
begin
  Doc := TGpDocument.Parse(
    '<html lang="en-US"><body>' +
    '<ul id="list"><li>a</li><p>x</p><li class="pick">b</li><li>c</li><li class="pick">d</li></ul>' +
    '<div id="d1" lang="fr"><span id="sfr">x</span></div>' +
    '<span id="sen">y</span>' +
    '<div id="rtl1" dir="rtl"><span id="srtl">z</span></div>' +
    '<div id="auto1" dir="auto">' + #$5E9#$5E9 + '</div>' +
    '<x-foo id="cust"></x-foo><span id="plain"></span>' +
    '</body></html>');
  try
    Lis := Doc.QuerySelectorAll('li');
    PEl := Doc.QuerySelector('#list p');
    Check((Length(Lis) = 4) and (PEl <> nil), 'setup nth-of');

    // :nth-child(An+B of S), :nth-last-child(An+B of S)
    // li order: a(0), pick-b(1), c(2), pick-d(3)
    Check(TGpCss.Matches(Lis[3], ':nth-child(2 of .pick)'), 'nth-child of: 2nd pick');
    Check(not TGpCss.Matches(Lis[3], ':nth-child(1 of .pick)'), 'nth-child of: not 1st pick');
    Check(TGpCss.Matches(Lis[1], ':nth-child(1 of .pick)'), 'nth-child of: 1st pick');
    Check(not TGpCss.Matches(Lis[0], ':nth-child(1 of .pick)'), 'nth-child of: non-pick li excluded');
    Check(TGpCss.Matches(Lis[3], ':nth-last-child(1 of .pick)'), 'nth-last-child of: last pick');
    Check(TGpCss.Matches(Lis[1], ':nth-last-child(2 of .pick)'), 'nth-last-child of: 2nd from end pick');
    Check(TGpCss.Matches(Lis[0], ':nth-child(1 of li)'), 'nth-child of li');
    Check(not TGpCss.Matches(PEl, ':nth-child(1 of .pick)'), 'nth-child of: p not in S');
    Check(TGpCss.Matches(PEl, ':nth-child(2)'), 'plain nth-child still counts all siblings');
    Check(not TGpCss.Matches(Lis[3], ':nth-child(odd of .pick)'), 'nth-child odd of S false for 2nd');
    Check(TGpCss.Matches(Lis[3], ':nth-child(even of .pick)'), 'nth-child even of S');

    // `of S` on *-of-type is invalid; specificity includes S
    Check(Length(TGpCss.ParseSelectorList(':nth-of-type(1 of .pick)')) = 0, 'nth-of-type of S invalid');
    Spec := TGpCss.Specificity(':nth-child(2n of #x)');
    Check((Spec.A = 1) and (Spec.B = 1) and (Spec.C = 0), 'nth-of specificity id in S');
    Spec := TGpCss.Specificity(':nth-child(2n of .a.b)');
    Check((Spec.A = 0) and (Spec.B = 3) and (Spec.C = 0), 'nth-of specificity classes in S');

    // :lang() — nearest lang, range prefix, case-insensitive
    SFr := Doc.GetElementById('sfr'); SEn := Doc.GetElementById('sen');
    Check(TGpCss.Matches(SFr, ':lang(fr)'), ':lang fr inherited');
    Check(not TGpCss.Matches(SFr, ':lang(en)'), ':lang en no');
    Check(not TGpCss.Matches(SFr, ':lang(fr-CA)'), ':lang longer range no');
    Check(TGpCss.Matches(SEn, ':lang(en)'), ':lang en prefix of en-US');
    Check(TGpCss.Matches(SEn, ':lang(en-US)'), ':lang en-US exact');
    Check(TGpCss.Matches(SEn, ':lang(EN-us)'), ':lang case-insensitive');

    // :dir() — inherited dir; auto picks first strong char; default ltr
    SRtl := Doc.GetElementById('srtl'); Auto1 := Doc.GetElementById('auto1');
    Check(TGpCss.Matches(SRtl, ':dir(rtl)'), ':dir rtl inherited');
    Check(not TGpCss.Matches(SRtl, ':dir(ltr)'), ':dir rtl not ltr');
    Check(TGpCss.Matches(SEn, ':dir(ltr)'), ':dir default ltr');
    Check(TGpCss.Matches(Auto1, ':dir(rtl)'), ':dir auto Hebrew text rtl');

    // :defined — hyphenated custom names undefined (no registry yet, W2/46)
    Cust := Doc.GetElementById('cust'); Plain := Doc.GetElementById('plain');
    Check(not TGpCss.Matches(Cust, ':defined'), 'custom element not defined');
    Check(TGpCss.Matches(Plain, ':defined'), 'plain span defined');
    Check(TGpCss.Matches(SEn, ':defined'), ':defined span');
    Check(TGpCss.Matches(Doc.QuerySelector('li'), ':defined'), ':defined li');
  finally
    Doc.Free;
  end;
end;

// ---------- 31.d: selector invalidation snapshot ----------

procedure TestInvalidationSnapshot;
var
  Doc: TGpDocument;
  Root, A, B, C, Hot: TGpElement;
  Sels: TGpCssSelectorList;
  Snap: TGpCssInvalidationSnapshot;
  Invalidated: TArray<TGpElement>;
  NewSpan: TGpElement;
begin
  Doc := TGpDocument.Parse('<body><div id="r"><span id="a">1</span><span id="b">2</span><span id="c">3</span></div></body>');
  try
    Root := Doc.GetElementById('r');
    A := Doc.GetElementById('a'); B := Doc.GetElementById('b'); C := Doc.GetElementById('c');

    // sibling insertion flips :nth-child(2) membership: A gains, B loses
    Sels := TGpCss.ParseSelectorList('span:nth-child(2)');
    Snap := TGpCss.SnapshotMatches(Root, Sels);
    NewSpan := TGpElement.CreateForTag('span');
    NewSpan.TextContent := '0';
    Root.InsertBefore(NewSpan, A);
    Invalidated := TGpCss.InvalidatedElements(Snap, Root, Sels);
    Check(ContainsEl(Invalidated, A), 'invalidation: A becomes nth-child(2)');
    Check(ContainsEl(Invalidated, B), 'invalidation: B stops being nth-child(2)');
    Check(not ContainsEl(Invalidated, C), 'invalidation: C unchanged');
    Check(not ContainsEl(Invalidated, NewSpan), 'invalidation: new span never matched');

    // :has flips when a descendant changes
    Sels := TGpCss.ParseSelectorList('div:has(.hot)');
    Snap := TGpCss.SnapshotMatches(Root, Sels);
    C.SetAttribute('class', 'hot');
    Invalidated := TGpCss.InvalidatedElements(Snap, Root, Sels);
    Check(ContainsEl(Invalidated, Root), 'invalidation: :has ancestor flips');
    Check(Length(Invalidated) = 1, 'invalidation: only the ancestor flips');

    // irrelevant attribute change flips nothing
    Sels := TGpCss.ParseSelectorList('span:nth-child(2)');
    Snap := TGpCss.SnapshotMatches(Root, Sels);
    A.SetAttribute('title', 'irrelevant');
    Invalidated := TGpCss.InvalidatedElements(Snap, Root, Sels);
    Check(Length(Invalidated) = 0, 'invalidation: irrelevant change is empty');

    // state change flips :hover membership of the flagged element
    Sels := TGpCss.ParseSelectorList(':hover');
    Snap := TGpCss.SnapshotMatches(Root, Sels);
    B.Hovered := True;
    Invalidated := TGpCss.InvalidatedElements(Snap, Root, Sels);
    Check(ContainsEl(Invalidated, B), 'invalidation: hovered element flips');
    Check(ContainsEl(Invalidated, Root), 'invalidation: hover ancestor flips');
    Hot := C; // keep references reachable for readability of intent
    Check(Hot = C, 'snapshot setup sanity');
  finally
    Doc.Free;
  end;
end;

procedure TestSelectorNamespaces;
const
  SvgNS = 'http://www.w3.org/2000/svg';
  HtmlNS = 'http://www.w3.org/1999/xhtml';
  XLinkNS = 'http://www.w3.org/1999/xlink';
  MathNS = 'http://www.w3.org/1998/Math/MathML';
var
  Doc: TGpDocument;
  Sheet: TGpCssStyleSheet;
  HTMLLink, SVGLink, SVG, BareLink, Qualified, Gradient: TGpElement;
  CS: TGpCssComputedStyle;
begin
  Doc := TGpDocument.Parse('<!doctype html><style>@namespace m "' + MathNS +
    '"; m|mi { --math: yes; } *|mi { --local: yes; }</style>' +
    '<a id="html" class="link" href="plain" lang="en-US"></a>' +
    '<svg id="svg"><a id="svg-link" class="link" href="plain" xlink:href="foreign"></a>' +
    '<linearGradient id="gradient"></linearGradient></svg><math><mi id="math">x</mi></math>');
  try
    HTMLLink := Doc.GetElementById('html');
    SVGLink := Doc.GetElementById('svg-link');
    SVG := Doc.GetElementById('svg');
    Gradient := Doc.GetElementById('gradient');
    BareLink := Doc.CreateElementNS('', 'a');
    Doc.Body.AppendChild(BareLink);
    Qualified := Doc.CreateElementNS(SvgNS, 'dom:a');
    SVG.AppendChild(Qualified);

    Check(HTMLLink.Matches('*|A[LANG|=en]'), 'HTML case and dash-match operator');
    Check(SVGLink.Matches('*|a[*|href="foreign"]'), 'wildcard attributes check all namespaces');
    Check(SVGLink.Matches('[|href=plain]') and not SVGLink.Matches('[href=foreign]'),
      'unprefixed attributes are in no namespace');
    Check(BareLink.Matches('|a') and not HTMLLink.Matches('|a'), 'explicit empty element namespace');
    Check(Gradient.Matches('*|linearGradient') and not Gradient.Matches('*|lineargradient'),
      'foreign local names are case-sensitive');
    Check(not Qualified.Matches('*|a:first-of-type'), 'of-type ignores the DOM prefix');
    Check(not BareLink.Matches('|A'), 'explicitly non-namespaced local names are case-sensitive');
    Check(BareLink.Matches('|a:first-of-type'), 'of-type distinguishes namespaces');
    Check(Doc.QuerySelector('s|a, #html') = nil, 'DOM queries have no stylesheet prefix bindings');
    Check(Doc.QuerySelector('a |a') = nil, 'whitespace before empty namespace starts another compound');
    Check(Doc.QuerySelector('a| a') = nil, 'no whitespace after namespace separator');
    Check(Doc.QuerySelector('[*|*]') = nil, 'attribute local name cannot be a wildcard');
    Check(Length(TGpCss.ParseSelectorList('*|a,')) = 0, 'namespace selector list rejects trailing comma');
    var MathStyle := Doc.GetComputedStyle(Doc.GetElementById('math'));
    try
      Check((MathStyle.GetPropertyValue('--math') = 'yes') and
        (MathStyle.GetPropertyValue('--local') = 'yes'), 'document cascade matches MathML namespaces');
    finally
      MathStyle.Free;
    end;

    Sheet := TGpCss.ParseStyleSheet(
      '@layer base; @namespace "' + HtmlNS + '"; ' +
      '@namespace s "urn:unused"; @namespace s url(' + SvgNS + '); ' +
      '@namespace x url("' + XLinkNS + '"); @namespace s\|v "' + SvgNS + '"; ' +
      '@namespace bad url(bad argument); @namespace invalid "urn:no" extra; ' +
      'a { --type: html; } .link { --implicit: html; } * { --universal: html; } ' +
      '*|a { --any: yes; } |a { --null: yes; } s|* { --svg: yes; } ' +
      's\|v|a { --escaped: yes; } S|a, *|a { --wrong-case: yes; } ' +
      'bad|a, *|a { --malformed-url: yes; } invalid|a, *|a { --malformed-prelude: yes; } ' +
      's|svg > s|a[x|href=foreign][href=plain] { --qualified: yes; } ' +
      's|svg:has(> s|a[x|href=foreign]) { --has: yes; } ' +
      's|a:nth-child(1 of s|a) { --nth: yes; } ' +
      's|a:is(missing|a#svg-link, .link) { --is: yes; } ' +
      's|a:is(.link, missing|a#svg-link) { --specificity: low; } ' +
      's|a.link.link { --specificity: high; } ' +
      's|a:not(.link) { --not-class: yes; } ' +
      's|a:not(missing|a), *|a { --invalid-not: yes; } ' +
      '*|a:not(*.link) { --explicit-default: yes; } ' +
      '@scope (s|svg) { s|a { --scope: yes; } } ' +
      '@supports selector(s|a) { s|a { --supports: yes; } } ' +
      '@media all { s|a { --group: yes; } } ' +
      'body { > s|svg > s|a { --nested: yes; } } ' +
      '@namespace late "' + SvgNS + '"; late|a, *|a { --late: yes; }');
    try
      CS := TGpCss.GetComputedStyle(HTMLLink, [Sheet]);
      Check(CS.HasProperty('--type') and CS.HasProperty('--implicit') and CS.HasProperty('--universal'),
        'default namespace applies to type, universal and implicit universal');
      Check(CS.HasProperty('--any') and not CS.HasProperty('--svg'), 'wildcard matches HTML; SVG prefix does not');
      CS := TGpCss.GetComputedStyle(SVGLink, [Sheet]);
      Check(not CS.HasProperty('--type') and not CS.HasProperty('--implicit') and not CS.HasProperty('--universal'),
        'default HTML namespace excludes SVG');
      Check(CS.HasProperty('--any') and CS.HasProperty('--svg') and CS.HasProperty('--qualified') and
        CS.HasProperty('--escaped'), 'namespace prefixes, rebinding, and namespaced and plain attributes');
      Check(CS.HasProperty('--is') and not CS.HasProperty('--not-class') and
        CS.HasProperty('--explicit-default') and CS.HasProperty('--nth'), 'namespace context in functional pseudos');
      Check(CS.GetPropertyValue('--specificity') = 'high', 'invalid forgiving branch adds no specificity');
      Check(CS.HasProperty('--scope') and CS.HasProperty('--supports') and CS.HasProperty('--group') and
        CS.HasProperty('--nested'), 'namespace context in grouped and nested rules');
      Check(not CS.HasProperty('--wrong-case') and not CS.HasProperty('--late') and
        not CS.HasProperty('--invalid-not') and not CS.HasProperty('--malformed-url') and
        not CS.HasProperty('--malformed-prelude'), 'invalid namespace bindings invalidate the selector list');
      Check(TGpCss.GetComputedStyle(SVG, [Sheet]).HasProperty('--has'), 'namespace in relative selector');
      Check(TGpCss.GetComputedStyle(BareLink, [Sheet]).HasProperty('--null'), 'explicit null overrides default');
      Check(TGpCss.GetComputedStyle(Qualified, [Sheet]).HasProperty('--escaped'), 'cascade index uses local name');
    finally
      Sheet.Free;
    end;

    Sheet := TGpCss.ParseStyleSheet('@namespace ""; a { --empty-default: yes; }');
    try
      Check(TGpCss.GetComputedStyle(BareLink, [Sheet]).HasProperty('--empty-default'), 'empty default namespace');
      Check(not TGpCss.GetComputedStyle(HTMLLink, [Sheet]).HasProperty('--empty-default'),
        'empty default is distinct from no declaration');
    finally
      Sheet.Free;
    end;
  finally
    Doc.Free;
  end;
end;

function LoadNamespaceImport(const AUrl: string): TGpCssImportResult;
begin
  Result := Default(TGpCssImportResult);
  if AUrl = 'https://example.test/foreign.css' then
  begin
    Result.Ok := True;
    Result.Text := '@namespace n "http://www.w3.org/2000/svg"; ' +
      '@namespace "http://www.w3.org/2000/svg"; n|a { --import-prefix: yes; } a { --import-default: yes; }';
  end
  else if AUrl = 'https://example.test/plain.css' then
  begin
    Result.Ok := True;
    Result.Text := 'n|a, a { --leaked-prefix: yes; } a { --no-default: yes; }';
  end;
end;

procedure TestNamespaceSheetBoundaries;
var
  Doc: TGpDocument;
  Sheet, Other: TGpCssStyleSheet;
  HTMLLink, SVGLink: TGpElement;
  CS: TGpCssComputedStyle;
begin
  Doc := TGpDocument.Parse('<a id="html"></a><svg><a id="svg-link"></a></svg>');
  Sheet := TGpCss.ParseStyleSheet('@import "foreign.css" layer(imported) all; @import "plain.css"; ' +
    '@namespace n "http://www.w3.org/1999/xhtml"; n|a { --main: yes; }');
  Other := TGpCss.ParseStyleSheet('n|a, a { --other-sheet: yes; }');
  try
    HTMLLink := Doc.GetElementById('html');
    SVGLink := Doc.GetElementById('svg-link');
    Check(TGpCss.ResolveImports(Sheet, 'https://example.test/main.css', LoadNamespaceImport), 'resolve namespace imports');
    CS := TGpCss.GetComputedStyle(HTMLLink, [Sheet, Other]);
    Check(CS.HasProperty('--main') and CS.HasProperty('--no-default') and
      not CS.HasProperty('--import-prefix') and not CS.HasProperty('--import-default') and
      not CS.HasProperty('--leaked-prefix') and not CS.HasProperty('--other-sheet'), 'namespace isolation across sheets');
    CS := TGpCss.GetComputedStyle(SVGLink, [Sheet, Other]);
    Check(CS.HasProperty('--import-prefix') and CS.HasProperty('--import-default') and
      CS.HasProperty('--no-default') and not CS.HasProperty('--main'), 'imports retain their own namespace bindings');

    Other.ReplaceSync('n|a { --edited: yes; }');
    Check(Other.InsertRule('@namespace n "http://www.w3.org/2000/svg";', 0) = 0, 'insert namespace declaration');
    Check(TGpCss.GetComputedStyle(SVGLink, [Other]).HasProperty('--edited'), 'insert refreshes namespace bindings');
    Other.Rules[0].CssText := '@namespace n "http://www.w3.org/1999/xhtml";';
    TGpCssStyleRule(Other.Rules[1]).SelectorText := 'n|*';
    Check(TGpCss.GetComputedStyle(HTMLLink, [Other]).HasProperty('--edited'), 'edit declaration and selector');
    Check(not TGpCss.GetComputedStyle(SVGLink, [Other]).HasProperty('--edited'), 'edit replaces old binding');
    Other.DeleteRule(0);
    Check(not TGpCss.GetComputedStyle(HTMLLink, [Other]).HasProperty('--edited'), 'delete removes namespace binding');
  finally
    Other.Free;
    Sheet.Free;
    Doc.Free;
  end;
end;

begin
  ReportMemoryLeaksOnShutdown := True;
  TestElementState;
  TestPseudoCascade;
  TestScopeAndHas;
  TestNthOfLangDirDefined;
  TestInvalidationSnapshot;
  TestSelectorNamespaces;
  TestNamespaceSheetBoundaries;
  Writeln('GpCss31Tests PASS');
end.
