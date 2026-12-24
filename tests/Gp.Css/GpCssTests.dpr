{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpCssTests;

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

function CountKind(const Toks: TGpCssTokenList; K: TGpCssTokenKind): Integer;
var I: Integer;
begin
  Result := 0;
  for I := 0 to High(Toks) do if Toks[I].Kind = K then Inc(Result);
end;

// ---------- tokenizer tests ----------

procedure TestTokenizer;
var Toks: TGpCssTokenList;
begin
  Toks := TGpCss.Tokenize('a { color: red; }');
  Check(CountKind(Toks, gpCssIdent) >= 3, 'token ident count');
  Check(CountKind(Toks, gpCssOpenBrace) = 1, 'token open brace');
  Check(CountKind(Toks, gpCssCloseBrace) = 1, 'token close brace');
  Check(CountKind(Toks, gpCssColon) = 1, 'token colon');
  Check(CountKind(Toks, gpCssSemicolon) = 1, 'token semicolon');
  Check(Toks[High(Toks)].Kind = gpCssEof, 'token EOF');

  // comments removed
  Toks := TGpCss.Tokenize('a/*x*/b /* unclosed');
  Check(CountKind(Toks, gpCssIdent) = 2, 'comments removed');

  // strings + escapes
  Toks := TGpCss.Tokenize('"a\A b"'); // \A escape inside string
  Check(CountKind(Toks, gpCssString) = 1, 'string token');
  Toks := TGpCss.Tokenize('"a' + #10 + 'b"'); // raw newline in string
  Check(CountKind(Toks, gpCssBadString) = 1, 'bad string');
  Toks := TGpCss.Tokenize('''it\' + #39 + 's' + #39); // CSS string 'it\'s'
  Check(CountKind(Toks, gpCssString) = 1, 'escaped quote string');

  // identifier escapes
  Toks := TGpCss.Tokenize('\61 bc'); // \61 -> 'a', then 'bc'
  Check((CountKind(Toks, gpCssIdent) = 1) and (Toks[0].Value = 'abc'), 'ident escape \61');
  Toks := TGpCss.Tokenize('\41'); // \41 -> 'A'
  Check(Toks[0].Value = 'A', 'ident escape hex');
  Toks := TGpCss.Tokenize('\!important');
  Check(Toks[0].Value = '!important', 'ident escape literal');

  // url
  Toks := TGpCss.Tokenize('url(foo.png)');
  Check(CountKind(Toks, gpCssUrl) = 1, 'url token');
  Toks := TGpCss.Tokenize('url( foo )');
  Check((CountKind(Toks, gpCssUrl) = 1) and (Toks[0].Value = 'foo'), 'url ws trim');
  Toks := TGpCss.Tokenize('url("foo bar")');
  Check(CountKind(Toks, gpCssFunction) = 1, 'url with string -> function');
  Toks := TGpCss.Tokenize('url(foo bar)');
  Check(CountKind(Toks, gpCssBadUrl) = 1, 'bad url');

  // numbers
  Toks := TGpCss.Tokenize('1 1.5 -1 +1 .5 1e3 1e-2');
  Check(CountKind(Toks, gpCssNumber) = 7, 'number count');
  Toks := TGpCss.Tokenize('1px 1.5em 2px');
  Check(CountKind(Toks, gpCssDimension) = 3, 'dimension count');
  Check(Toks[0].UnitName = 'px', 'dimension unit');
  Toks := TGpCss.Tokenize('50%');
  Check(CountKind(Toks, gpCssPercentage) = 1, 'percentage');
  Toks := TGpCss.Tokenize('1e3px');
  Check((Toks[0].Kind = gpCssDimension) and (Abs(Toks[0].Number - 1000) < 0.0001), 'dimension exponent');
  Toks := TGpCss.Tokenize('1e'); // '1e' = dimension with unit 'e'
  Check(Toks[0].Kind = gpCssDimension, '1e dimension');

  // at-keyword, hash, cdo/cdc
  Toks := TGpCss.Tokenize('@media');
  Check((Toks[0].Kind = gpCssAtKeyword) and (Toks[0].Value = 'media'), 'at-keyword');
  Toks := TGpCss.Tokenize('#id');
  Check((Toks[0].Kind = gpCssHash) and (Toks[0].Value = 'id'), 'hash');
  Toks := TGpCss.Tokenize('<!-- x -->');
  Check(CountKind(Toks, gpCssCdo) = 1, 'CDO');
  Check(CountKind(Toks, gpCssCdc) = 1, 'CDC');

  // preprocessing: CRLF + NUL
  Toks := TGpCss.Tokenize('a' + #13#10 + 'b');
  Check(CountKind(Toks, gpCssWhitespace) >= 1, 'CRLF preprocess');
end;

// ---------- parser tests ----------

procedure TestParser;
var Sheet: TGpCssStyleSheet; Rule: TGpCssRule; SR: TGpCssStyleRule; AR: TGpCssAtRule;
begin
  Sheet := TGpCss.ParseStyleSheet('DivEl { color: red; margin: 0 !important; }');
  try
    Check(Sheet.Rules.Count = 1, 'one rule');
    Rule := Sheet.Rules[0];
    Check(Rule.Kind = gpCssRuleStyle, 'style rule kind');
    SR := TGpCssStyleRule(Rule);
    Check(SR.SelectorText = 'DivEl', 'selector text');
    Check(Length(SR.Selectors) = 1, 'parsed selector');
    Check(Length(SR.Declarations) = 2, 'two declarations');
    Check(SR.Declarations[0].Name = 'color', 'decl name');
    Check(SR.Declarations[0].Value = 'red', 'decl value');
    Check(not SR.Declarations[0].Important, 'not important');
    Check(SR.Declarations[1].Important, '!important');
    Check(SR.Declarations[1].Value = '0', 'important value stripped');
  finally Sheet.Free; end;

  // multiple selectors + groups
  Sheet := TGpCss.ParseStyleSheet('DivEl, span.a , #x { color: red }');
  try
    SR := TGpCssStyleRule(Sheet.Rules[0]);
    Check(Length(SR.Selectors) = 3, 'selector group count');
  finally Sheet.Free; end;

  // custom properties
  Sheet := TGpCss.ParseStyleSheet('DivEl { --My-Var: Hello; color: var(--My-Var); }');
  try
    SR := TGpCssStyleRule(Sheet.Rules[0]);
    Check(SR.Declarations[0].Name = '--My-Var', 'custom prop name case');
    Check(SR.Declarations[0].Value = 'Hello', 'custom prop value');
    Check(SR.Declarations[1].Value = 'var(--My-Var)', 'var() preserved');
  finally Sheet.Free; end;

  // at-rules
  Sheet := TGpCss.ParseStyleSheet('@import url(x.css); @media screen { DivEl { color: red } } @font-face { font-family: X; src: url(y); }');
  try
    Check(Sheet.Rules.Count = 3, 'at-rule count');
    Check(Sheet.Rules[0].Kind = gpCssRuleAt, 'at-rule kind');
    AR := TGpCssAtRule(Sheet.Rules[0]);
    Check(AR.Name = 'import', 'at name');
    Check(not AR.HasBlock, '@import no block');
    Check(AR.Prelude = 'url("x.css")', '@import prelude'); // url serialized
    AR := TGpCssAtRule(Sheet.Rules[1]);
    Check(AR.Name = 'media', '@media name');
    Check(AR.HasBlock, '@media block');
    Check(AR.NestedRules.Count = 1, '@media nested rule');
    Check(AR.NestedRules[0].Kind = gpCssRuleStyle, '@media nested style');
    AR := TGpCssAtRule(Sheet.Rules[2]);
    Check(AR.Name = 'font-face', '@font-face name');
    Check(Length(AR.Declarations) = 2, '@font-face declarations');
  finally Sheet.Free; end;

  // garbage recovery: stray ;, stray }, invalid declaration, unterminated
  Sheet := TGpCss.ParseStyleSheet(';;; DivEl { color: red; ; garbage; width : 1px } } span { x: y }');
  try
    Check(Sheet.Rules.Count = 2, 'recover rule count');
    SR := TGpCssStyleRule(Sheet.Rules[0]);
    Check(Length(SR.Declarations) = 2, 'recover declarations'); // color + width; 'garbage' dropped
    Check(SR.Declarations[1].Value = '1px', 'recover width');
  finally Sheet.Free; end;

  // invalid selector -> never matches
  Sheet := TGpCss.ParseStyleSheet('DivEl > { color: red }');
  try
    SR := TGpCssStyleRule(Sheet.Rules[0]);
    Check(SR.InvalidSelector, 'invalid selector flag');
  finally Sheet.Free; end;

  // case-insensitive property name + value case preserved
  Sheet := TGpCss.ParseStyleSheet('DivEl { COLOR: RED }');
  try
    SR := TGpCssStyleRule(Sheet.Rules[0]);
    Check(SR.Declarations[0].Name = 'COLOR', 'decl name preserved');
  finally Sheet.Free; end;
end;

// ---------- selector tests ----------

procedure TestSelectors;
var Doc: TGpDocument; DivEl, Span1, P, Em: TGpElement;
begin
  Doc := TGpDocument.Parse('<!DOCTYPE html><html><body><DivEl id="root" class="a b" data-x="foo bar" data-lang="en-US"><span class="a">one</span><p>two</p><span>three</span><em>four</em></DivEl></body></html>');
  try
    DivEl := Doc.QuerySelector('DivEl');
    Span1 := Doc.QuerySelector('span');
    P := Doc.QuerySelector('p');
    Em := Doc.QuerySelector('em');
    Check(DivEl <> nil, 'setup DivEl');
    Check(Span1 <> nil, 'setup span');

    // type / universal / id / class
    Check(TGpCss.Matches(DivEl, 'DivEl'), 'type');
    Check(TGpCss.Matches(DivEl, 'DivEl'), 'type case-insensitive');
    Check(TGpCss.Matches(DivEl, '*'), 'universal');
    Check(TGpCss.Matches(DivEl, '#root'), 'id');
    Check(not TGpCss.Matches(DivEl, '#Root'), 'id case-sensitive');
    Check(TGpCss.Matches(DivEl, '.a.b'), 'multiple class');
    Check(TGpCss.Matches(Span1, '.a'), 'class');
    Check(not TGpCss.Matches(Span1, '.b'), 'not class');
    Check(TGpCss.Matches(DivEl, 'DivEl.a#root'), 'compound');

    // attributes
    Check(TGpCss.Matches(DivEl, '[data-x]'), 'attr exists');
    Check(not TGpCss.Matches(DivEl, '[data-nope]'), 'attr not exists');
    Check(TGpCss.Matches(DivEl, '[data-x="foo bar"]'), 'attr equals');
    Check(TGpCss.Matches(DivEl, '[data-x~=bar]'), 'attr includes');
    Check(TGpCss.Matches(DivEl, '[data-x~=foo]'), 'attr includes first');
    Check(not TGpCss.Matches(DivEl, '[data-x~=o]'), 'attr includes whole word');
    Check(TGpCss.Matches(DivEl, '[data-x^=foo]'), 'attr prefix');
    Check(TGpCss.Matches(DivEl, '[data-x$=bar]'), 'attr suffix');
    Check(TGpCss.Matches(DivEl, '[data-x*="o b"]'), 'attr substring');
    Check(TGpCss.Matches(DivEl, '[data-lang|=en]'), 'attr dash match');
    Check(not TGpCss.Matches(DivEl, '[data-lang|=e]'), 'attr dash match no partial');
    Check(TGpCss.Matches(DivEl, '[data-lang=EN-US i]'), 'attr case flag i');
    Check(TGpCss.Matches(DivEl, '[DATA-X]'), 'attr name case-insensitive');
    Check(TGpCss.Matches(DivEl, '[data-x~=bar s]'), 'attr flag s');

    // combinators
    Check(TGpCss.Matches(Span1, 'DivEl span'), 'descendant');
    Check(TGpCss.Matches(Span1, 'body span'), 'descendant body');
    Check(TGpCss.Matches(Span1, 'DivEl > span'), 'child');
    Check(not TGpCss.Matches(Span1, 'body > span'), 'not direct child');
    Check(TGpCss.Matches(P, 'span + p'), 'next sibling');
    Check(not TGpCss.Matches(Span1, 'span + p'), 'next sibling no');
    Check(TGpCss.Matches(Em, 'span ~ em'), 'subsequent sibling');
    Check(TGpCss.Matches(Em, 'span + p ~ em'), 'chained combinators');

    // structural pseudo-classes
    Check(TGpCss.Matches(Span1, ':first-child'), 'first-child');
    Check(TGpCss.Matches(Em, ':last-child'), 'last-child');
    Check(not TGpCss.Matches(Span1, ':last-child'), 'not last-child');
    Check(TGpCss.Matches(Doc.DocumentElement, ':root'), 'root');
    Check(TGpCss.Matches(Span1, 'span:nth-child(1)'), 'nth-child 1');
    Check(TGpCss.Matches(P, 'p:nth-child(2)'), 'nth-child 2');
    Check(TGpCss.Matches(Span1, 'span:nth-of-type(1)'), 'nth-of-type');
    Check(TGpCss.Matches(Em, ':nth-last-child(1)'), 'nth-last-child');
    var Span2b := TGpCss.Matches(Doc.QuerySelectorAll('span')[1], 'span:nth-of-type(2)');
    Check(Span2b, 'nth-of-type 2');
    Check(TGpCss.Matches(Span1, ':nth-child(odd)'), 'nth-child odd');
    Check(TGpCss.Matches(P, ':nth-child(2n)'), 'nth-child 2n');
    Check(TGpCss.Matches(P, ':nth-child(2n+1)') = False, 'nth-child 2n+1 no');
    Check(TGpCss.Matches(Span1, ':nth-child(-n+1)'), 'nth-child -n+1');
    Check(TGpCss.Matches(Em, ':nth-child(n+3)'), 'nth-child n+3');
    Check(TGpCss.Matches(Span1, ':not(.b)'), ':not');
    Check(not TGpCss.Matches(Span1, ':not(.a)'), ':not no');
    Check(TGpCss.Matches(Span1, ':not(.x, .y)'), ':not list');
    Check(TGpCss.Matches(Span1, ':is(span, p)'), ':is');
    Check(TGpCss.Matches(Span1, ':where(span, p)'), ':where');
    Check(not TGpCss.Matches(Span1, ':is(DivEl, p)'), ':is no');

    // :has (Selectors Level 4 staged subset)
    Check(TGpCss.Matches(DivEl, 'DivEl:has(span)'), ':has descendant');
    Check(TGpCss.Matches(DivEl, ':has(em)'), ':has descendant em');
    Check(not TGpCss.Matches(DivEl, 'DivEl:has(article)'), ':has no match');
    Check(TGpCss.Matches(DivEl, 'DivEl:has(span.a)'), ':has compound');
    Check(not TGpCss.Matches(DivEl, 'DivEl:has(span.z)'), ':has compound no');
    Check(TGpCss.Matches(DivEl, 'DivEl:has(article, em)'), ':has list');
    Check(TGpCss.Matches(DivEl, 'DivEl:has(> span)'), ':has child');
    Check(TGpCss.Matches(DivEl, 'DivEl:has(> p)'), ':has child p');
    Check(not TGpCss.Matches(DivEl, 'DivEl:has(> em.z)'), ':has child no');
    Check(TGpCss.Matches(Span1, 'span:has(+ p)'), ':has next sibling');
    Check(not TGpCss.Matches(Span1, 'span:has(+ span)'), ':has next sibling no');
    Check(TGpCss.Matches(Span1, 'span:has(~ em)'), ':has subsequent sibling');
    Check(not TGpCss.Matches(Span1, 'span:has(~ article)'), ':has subsequent sibling no');
    Check(TGpCss.Matches(DivEl, 'DivEl:not(:has(article))'), ':has inside :not');
    Check(not TGpCss.Matches(Span1, 'span:has(article)'), ':has no descendants');

    // pseudo-elements match the originating element for query/matches
    // purposes (31.b; the cascade itself filters per pseudo-element)
    Check(TGpCss.Matches(Span1, 'span::before'), 'pseudo-element matches originating element');
    Check(TGpCss.Matches(Span1, 'span:before'), 'legacy pseudo-element matches originating element');
    Check(Doc.QuerySelector('span::before') = Span1, 'querySelector with pseudo-element returns element');
    // dynamic pseudo-classes match only with element state set (31.a)
    Check(not TGpCss.Matches(Span1, 'span:hover'), 'dynamic pseudo no match without state');
    // invalid selector -> no match, no exception
    Check(not TGpCss.Matches(Span1, 'span >'), 'invalid selector');
    Check(not TGpCss.Matches(Span1, '[data-x=]'), 'invalid attr');
    Check(not TGpCss.Matches(Span1, ''), 'empty selector');

    // comma groups
    Check(TGpCss.Matches(Span1, 'DivEl, span'), 'comma group');
    Check(TGpCss.Matches(Em, 'span, em'), 'comma group 2');
  finally Doc.Free; end;
end;

procedure TestSpecificity;
var S: TGpCssSpecificity;
begin
  S := TGpCss.Specificity('#a'); Check((S.A=1) and (S.B=0) and (S.C=0), 'spec #a');
  S := TGpCss.Specificity('.a'); Check((S.A=0) and (S.B=1) and (S.C=0), 'spec .a');
  S := TGpCss.Specificity('DivEl'); Check((S.A=0) and (S.B=0) and (S.C=1), 'spec DivEl');
  S := TGpCss.Specificity('*'); Check((S.A=0) and (S.B=0) and (S.C=0), 'spec *');
  S := TGpCss.Specificity('DivEl.a#x'); Check((S.A=1) and (S.B=1) and (S.C=1), 'spec DivEl.a#x');
  S := TGpCss.Specificity('[a]'); Check(S.B=1, 'spec attr');
  S := TGpCss.Specificity(':first-child'); Check(S.B=1, 'spec pseudo-class');
  S := TGpCss.Specificity('::before'); Check(S.C=1, 'spec pseudo-element');
  S := TGpCss.Specificity('DivEl span'); Check(S.C=2, 'spec combinator');
  S := TGpCss.Specificity('DivEl > span'); Check(S.C=2, 'spec child');
  S := TGpCss.Specificity(':not(.a)'); Check((S.B=1) and (S.A=0), 'spec :not inner');
  S := TGpCss.Specificity(':not(#a)'); Check(S.A=1, 'spec :not id inner');
  S := TGpCss.Specificity(':is(#a, .b)'); Check(S.A=1, 'spec :is most specific');
  S := TGpCss.Specificity(':where(#a)'); Check((S.A=0) and (S.B=0) and (S.C=0), 'spec :where zero');
  // ordering
  Check(TGpCssSpecificity.Create(1,0,0) > TGpCssSpecificity.Create(0,99,99), 'spec order A');
  Check(TGpCssSpecificity.Create(0,1,0) > TGpCssSpecificity.Create(0,0,99), 'spec order B');
  Check(TGpCssSpecificity.Create(0,0,2) > TGpCssSpecificity.Create(0,0,1), 'spec order C');
end;

// ---------- staged cascade ----------

procedure TestComputedStyle;
var Doc: TGpDocument; Span: TGpElement; Sheet: TGpCssStyleSheet; CS: TGpCssComputedStyle; Sheets: TArray<TGpCssStyleSheet>;
begin
  Doc := TGpDocument.Parse('<body><span id="x" class="a" style="color: pink; margin: 5px">t</span></body>');
  try
    Span := Doc.QuerySelector('span');
    Sheet := TGpCss.ParseStyleSheet(
      'span { color: red; width: 10px; }' +
      '.a { color: blue; }' +
      '#x { color: yellow; }' +
      'span { color: green; }' +
      'span { padding: 1px !important; }' +
      '.a { padding: 2px; }');
    try
      Sheets := TArray<TGpCssStyleSheet>.Create(Sheet);
      CS := TGpCss.GetComputedStyle(Span, Sheets);
      // inline style wins over stylesheet for same property
      Check(CS.GetPropertyValue('color') = 'pink', 'inline wins');
      Check(CS.HasProperty('color'), 'HasProperty');
      // last-applied order + specificity for non-inline
      Check(CS.GetPropertyValue('width') = '10px', 'sheet property');
      // !important beats non-important
      Check(CS.GetPropertyValue('padding') = '1px', '!important wins');
      // inline (non-important) wins over sheet
      Check(CS.GetPropertyValue('margin') = '5px', 'inline margin');
      // case-insensitive property lookup
      Check(CS.GetPropertyValue('COLOR') = 'pink', 'case-insensitive lookup');
      Check(not CS.HasProperty('nope'), 'no such property');
      Check(CS.Count >= 4, 'count');
    finally Sheet.Free; end;

    // without inline style attr... test sheet-only ordering + specificity
    var Doc2 := TGpDocument.Parse('<body><span class="a" id="x">t</span></body>');
    try
      var S := Doc2.QuerySelector('span');
      var SheetA := TGpCss.ParseStyleSheet('span { color: red; } .a { color: blue; } #x { color: yellow; } span { color: green; }');
      try
        var CS2 := TGpCss.GetComputedStyle(S, TArray<TGpCssStyleSheet>.Create(SheetA));
        Check(CS2.GetPropertyValue('color') = 'yellow', 'specificity #id wins'); // #x beats order
      finally SheetA.Free; end;

      var SheetB := TGpCss.ParseStyleSheet('.a { color: blue; } .a { color: red; }');
      try
        var CS3 := TGpCss.GetComputedStyle(S, TArray<TGpCssStyleSheet>.Create(SheetB));
        Check(CS3.GetPropertyValue('color') = 'red', 'source order wins');
      finally SheetB.Free; end;
    finally Doc2.Free; end;

    // !important in inline style
    var Doc3 := TGpDocument.Parse('<body><span style="color: black !important">t</span></body>');
    try
      var S := Doc3.QuerySelector('span');
      var SheetC := TGpCss.ParseStyleSheet('span { color: red !important; }');
      try
        var CS4 := TGpCss.GetComputedStyle(S, TArray<TGpCssStyleSheet>.Create(SheetC));
        Check(CS4.GetPropertyValue('color') = 'black', 'inline !important wins');
      finally SheetC.Free; end;
    finally Doc3.Free; end;
  finally Doc.Free; end;
end;

begin
  ReportMemoryLeaksOnShutdown := True;
  TestTokenizer;
  TestParser;
  TestSelectors;
  TestSpecificity;
  TestComputedStyle;
  Writeln('GpCssTests PASS');
end.








