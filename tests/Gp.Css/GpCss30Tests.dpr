{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpCss30Tests;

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

var
  GCallsBase, GCallsA, GCallsB, GCallsLayered: Integer;

function ImportLoad(const AUrl: string): TGpCssImportResult;
begin
  Result.Ok := True;
  Result.Text := '';
  if AUrl = 'https://example.test/css/base.css' then
  begin
    Inc(GCallsBase);
    Result.Text := 'p { color: red; margin-top: 5px; }';
  end
  else if AUrl = 'https://example.test/css/cycle-a.css' then
  begin
    Inc(GCallsA);
    Result.Text := '@import "cycle-b.css"; em { color: teal; }';
  end
  else if AUrl = 'https://example.test/css/cycle-b.css' then
  begin
    Inc(GCallsB);
    Result.Text := '@import "cycle-a.css"; em { background: gold; }';
  end
  else if AUrl = 'https://example.test/css/layered.css' then
  begin
    Inc(GCallsLayered);
    Result.Text := 'p { color: purple; }';
  end
  else
    Result.Ok := False;
end;

function PropOf(const ADoc: TGpDocument; const ASelector, AProp: string;
  const ASheet: TGpCssStyleSheet): string;
begin
  Result := TGpCss.GetComputedStyle(ADoc.QuerySelector(ASelector),
    TArray<TGpCssStyleSheet>.Create(ASheet)).GetPropertyValue(AProp);
end;

begin
  ReportMemoryLeaksOnShutdown := True;

  // ================= 30.c CSS Nesting =================
  var Doc := TGpDocument.Parse(
    '<body>' +
    '<div id="d" class="card wide"><span id="s" class="title">x</span>' +
    '<div><span id="deep" class="title">y</span></div></div>' +
    '<div id="p2" class="panel"><span id="s2" class="title">z</span></div>' +
    '<span id="o" class="title">o</span>' +
    '<div id="a1" class="a"><div class="b"><span id="c1" class="c">c</span></div></div>' +
    '</body>');
  try
    var Sheet := TGpCss.ParseStyleSheet('.card { .title { color: red; } }');
    try
      Check(PropOf(Doc, '#s', 'color', Sheet) = 'red', 'nest descendant');
      Check(PropOf(Doc, '#o', 'color', Sheet) = '', 'nest descendant scoped');
      // parsed structure: nested rule stored on the parent rule
      var Outer := Sheet.CssRules[0] as TGpCssStyleRule;
      Check(Outer.NestedRules.Count = 1, 'nest parsed nested count');
      Check((Outer.NestedRules[0] as TGpCssStyleRule).SelectorText = '.title', 'nest parsed selector');
    finally Sheet.Free; end;

    Sheet := TGpCss.ParseStyleSheet('.card { &.wide { margin-top: 3px; } }');
    try
      Check(PropOf(Doc, '#d', 'margin-top', Sheet) = '3px', 'nest & compound');
      Check(PropOf(Doc, '#s', 'margin-top', Sheet) = '', 'nest & compound scoped');
    finally Sheet.Free; end;

    Sheet := TGpCss.ParseStyleSheet('.card { > .title { color: green; } }');
    try
      Check(PropOf(Doc, '#s', 'color', Sheet) = 'green', 'nest leading combinator direct');
      Check(PropOf(Doc, '#deep', 'color', Sheet) = '', 'nest leading combinator not deep');
    finally Sheet.Free; end;

    Sheet := TGpCss.ParseStyleSheet('.card, .panel { .title { color: navy; } }');
    try
      Check(PropOf(Doc, '#s', 'color', Sheet) = 'navy', 'nest selector-list parent 1');
      Check(PropOf(Doc, '#s2', 'color', Sheet) = 'navy', 'nest selector-list parent 2');
    finally Sheet.Free; end;

    Sheet := TGpCss.ParseStyleSheet('.card { color: black; @media screen { color: white; .title { color: red; } } }');
    try
      Check(PropOf(Doc, '#d', 'color', Sheet) = 'white', 'nest at-media decls apply to parent');
      Check(PropOf(Doc, '#s', 'color', Sheet) = 'red', 'nest at-media nested rule');
      var Ctx := Default(TGpMediaContext);
      Ctx.MediaType := 'print';
      Ctx.Width := 1024; Ctx.Height := 768; Ctx.Orientation := 'landscape'; Ctx.ColorScheme := 'light';
      Check(TGpCss.GetComputedStyleCtx(Doc.QuerySelector('#d'),
        TArray<TGpCssStyleSheet>.Create(Sheet), Ctx).GetPropertyValue('color') = 'black', 'nest at-media print keeps parent');
    finally Sheet.Free; end;

    Sheet := TGpCss.ParseStyleSheet('.a { .b { .c { color: teal; } } }');
    try
      Check(PropOf(Doc, '#c1', 'color', Sheet) = 'teal', 'nest three levels');
    finally Sheet.Free; end;

    Sheet := TGpCss.ParseStyleSheet('.card { .title { color: red; } color: black; }');
    try
      Check(PropOf(Doc, '#d', 'color', Sheet) = 'black', 'nest decl after nested rule');
      Check(PropOf(Doc, '#s', 'color', Sheet) = 'red', 'nest rule before decl intact');
    finally Sheet.Free; end;

    Sheet := TGpCss.ParseStyleSheet('.card .title { color: red; } .card { .title { color: blue; } }');
    try
      Check(PropOf(Doc, '#s', 'color', Sheet) = 'blue', 'nest resolved specificity ties, later wins');
    finally Sheet.Free; end;

    Sheet := TGpCss.ParseStyleSheet('.card { --x: { color: red; }; color: black; .title { color: red; } }');
    try
      Check(PropOf(Doc, '#s', 'color', Sheet) = 'red', 'nest custom-prop block value does not break parse');
      Check(PropOf(Doc, '#d', 'color', Sheet) = 'black', 'nest custom-prop block parent decl');
    finally Sheet.Free; end;
  finally
    Doc.Free;
  end;

  // ================= 30.b @import resolution (Gp.Css level) =================
  Doc := TGpDocument.Parse('<body><p id="x">hi</p><em id="e">e</em></body>');
  try
    GCallsBase := 0; GCallsA := 0; GCallsB := 0; GCallsLayered := 0;
    var LoadFunc: TGpCssImportLoadFunc := ImportLoad;
    var Main := TGpCss.ParseStyleSheet(
      '@import "base.css"; @import "cycle-a.css"; @import "layered.css" layer; p { font-weight: bold; }');
    try
      Check(TGpCss.ResolveImports(Main, 'https://example.test/css/main.css', LoadFunc), 'import resolves');
      Check(GCallsBase = 1, 'import base loaded once');
      Check(GCallsA = 1, 'import cycle-a loaded once');
      Check(GCallsB = 1, 'import cycle-b loaded once (cycle terminates)');
      Check(GCallsLayered = 1, 'import layered loaded');
      Check(PropOf(Doc, '#x', 'margin-top', Main) = '5px', 'imported rule applies');
      Check(PropOf(Doc, '#x', 'color', Main) = 'red', 'layered import loses to unlayered');
      Check(PropOf(Doc, '#x', 'font-weight', Main) = 'bold', 'main sheet rule intact');
      Check(PropOf(Doc, '#e', 'color', Main) = 'teal', 'cycle-a rule applies');
      Check(PropOf(Doc, '#e', 'background', Main) = 'gold', 'cycle-b rule applies');
    finally Main.Free; end;

    // media-conditioned import does not apply under screen
    var MediaSheet := TGpCss.ParseStyleSheet('@import "base.css" print;');
    try
      TGpCss.ResolveImports(MediaSheet, 'https://example.test/css/main.css', LoadFunc);
      Check(PropOf(Doc, '#x', 'color', MediaSheet) = '', 'import media print skipped on screen');
    finally MediaSheet.Free; end;

    // supports-conditioned import that fails does not apply
    var SupSheet := TGpCss.ParseStyleSheet('@import "base.css" supports(not-a-real-prop: x);');
    try
      TGpCss.ResolveImports(SupSheet, 'https://example.test/css/main.css', LoadFunc);
      Check(PropOf(Doc, '#x', 'color', SupSheet) = '', 'import supports false skipped');
    finally SupSheet.Free; end;

    // @import after a style rule is invalid and not loaded
    var Before := GCallsBase;
    var Late := TGpCss.ParseStyleSheet('p { color: red; } @import "base.css";');
    try
      TGpCss.ResolveImports(Late, 'https://example.test/css/main.css', LoadFunc);
      Check(GCallsBase = Before, 'late @import not loaded');
    finally Late.Free; end;
  finally
    Doc.Free;
  end;

  // ================= 30.b @namespace + descriptors =================
  var NsSheet := TGpCss.ParseStyleSheet(
    '@namespace url(http://example.test/ns);' +
    '@namespace svg url(http://www.w3.org/2000/svg);' +
    'p { color: red; }');
  try
    Check(System.Length(NsSheet.Namespaces) = 2, 'namespace count');
    Check(NsSheet.Namespaces[0].Prefix = '', 'namespace default prefix');
    Check(NsSheet.Namespaces[0].Url = 'http://example.test/ns', 'namespace default url');
    Check(NsSheet.Namespaces[1].Prefix = 'svg', 'namespace svg prefix');
    Check(NsSheet.Namespaces[1].Url = 'http://www.w3.org/2000/svg', 'namespace svg url');
  finally NsSheet.Free; end;

  var DescSheet := TGpCss.ParseStyleSheet(
    '@font-face { font-family: X; src: url(x.woff); font-weight: 700; }' +
    '@property --my-color { syntax: "<color>"; inherits: false; initial-value: red; }' +
    '@keyframes spin { from { opacity: 0; } 50% { opacity: .5; } }' +
    '@page { margin: 1cm; }' +
    '@container (min-width: 400px) { p { color: red; } }');
  try
    var FF := DescSheet.CssRules[0] as TGpCssAtRule;
    Check(FF.DescriptorValue('font-family') = 'X', 'font-face family descriptor');
    Check(FF.DescriptorValue('font-weight') = '700', 'font-face weight descriptor');
    Check(Pos('url("x.woff")', FF.DescriptorValue('src')) > 0, 'font-face src descriptor');
    var Prop := DescSheet.CssRules[1] as TGpCssAtRule;
    Check(Prop.PropertyRuleName = '--my-color', 'property rule name');
    Check(Prop.DescriptorValue('syntax') = '"<color>"', 'property syntax descriptor');
    Check(Prop.DescriptorValue('inherits') = 'false', 'property inherits descriptor');
    var KF := DescSheet.CssRules[2] as TGpCssAtRule;
    Check(KF.AnimationName = 'spin', 'keyframes name');
    Check(KF.NestedRules.Count = 2, 'keyframes blocks parsed');
    Check((KF.NestedRules[0] as TGpCssStyleRule).SelectorText = 'from', 'keyframe selector from');
    Check((KF.NestedRules[1] as TGpCssStyleRule).SelectorText = '50%', 'keyframe selector percent');
  finally
    DescSheet.Free;
  end;

  // @container/@page never contribute to the document cascade (30.b)
  var Doc2 := TGpDocument.Parse('<body><p id="x">hi</p></body>');
  try
    var ContSheet := TGpCss.ParseStyleSheet(
      '@container (min-width: 400px) { p { color: red; } } @page { margin: 1cm; } p { color: blue; }');
    try
      Check(PropOf(Doc2, '#x', 'color', ContSheet) = 'blue', 'container skipped, page ignored');
    finally ContSheet.Free; end;
  finally
    Doc2.Free;
  end;

  Writeln('GpCss30Tests PASS');
end.
