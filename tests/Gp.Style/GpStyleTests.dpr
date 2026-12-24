{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpStyleTests;

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

uses
  System.SysUtils,
  Gp.Style in '..\..\src\Gp.Style\Gp.Style.pas',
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
  Sheet: TGpCssStyleSheet;
  Sheets: TArray<TGpCssStyleSheet>;
  Doc: TGpDocument;

function StyleOf(D: TGpDocument; const Sel: string): TGpComputedStyle;
begin
  Result := TGpStyle.ComputedStyle(D.QuerySelector(Sel), Sheets);
end;

begin
  ReportMemoryLeaksOnShutdown := True;
  // staged table sanity
  Check(TGpStyle.IsInheritedProperty('color'), 'color inherited');
  Check(TGpStyle.IsInheritedProperty('font-size'), 'font-size inherited');
  Check(not TGpStyle.IsInheritedProperty('display'), 'display not inherited');
  Check(not TGpStyle.IsInheritedProperty('background-color'), 'background not inherited');
  Check(TGpStyle.IsInheritedProperty('--x'), 'custom prop inherited');
  Check(TGpStyle.InitialValue('display') = 'inline', 'display initial');
  Check(TGpStyle.InitialValue('background-color') = 'transparent', 'background initial');
  Check(TGpStyle.InitialValue('color') <> '', 'color has initial');
  Check(TGpStyle.InitialValue('margin-top') = '0', 'margin initial');

  Sheet := TGpCss.ParseStyleSheet(
    'body { color: navy; font-size: 20px; }' +
    '.parent { background-color: red; color: green; }' +
    '.child { margin-top: 5px; }' +
    '.i { color: inherit; }' +
    '.n { color: initial; }' +
    '.u { color: unset; }' +
    '.r { color: revert; }' +
    '.b { background-color: unset; }' +
    '.var { color: var(--c); }' +
    '.varf { color: var(--nope, rebeccapurple); }' +
    '.varnested { color: var(--a); }' +
    '.provider { --c: teal; --a: var(--b); --b: orange; }' +
    '.customparent { --x: 10px; color: black; }' +
    '.customchild { width: var(--x); }' +
    '.badvar { color: var(--nope); }' +
    '.unknown { color: var(--nope, var(--alsonope, silver)); }');
  Sheets := TArray<TGpCssStyleSheet>.Create(Sheet);
  try
    // ---- inheritance ----
    Doc := TGpDocument.Parse('<body class="parent"><span class="child">x</span><span class="i">y</span><span class="n">z</span></body>');
    try
      // inherited property flows down
      Check(StyleOf(Doc, '.child').GetPropertyValue('color') = 'green', 'color inherits');
      Check(StyleOf(Doc, '.child').GetPropertyValue('font-size') = '20px', 'font-size inherits');
      // non-inherited does NOT flow down
      Check(StyleOf(Doc, '.child').GetPropertyValue('background-color') = 'transparent', 'background not inherited');
      // own declaration beats inheritance
      Check(StyleOf(Doc, 'body').GetPropertyValue('color') = 'green', 'class beats type; own value');
      // `inherit` keyword
      Check(StyleOf(Doc, '.i').GetPropertyValue('color') = 'green', 'inherit keyword');
      // `initial` keyword resets
      Check(StyleOf(Doc, '.n').GetPropertyValue('color') <> 'green', 'initial keyword resets');
      // initial for non-declared non-inherited
      Check(StyleOf(Doc, '.child').GetPropertyValue('display') = 'inline', 'display initial');
      Check(StyleOf(Doc, '.child').GetPropertyValue('margin-top') = '5px', 'margin declared');
      Check(StyleOf(Doc, '.child').GetPropertyValue('margin-left') = '0', 'margin initial');
    finally Doc.Free; end;

    // ---- unset / revert ----
    Doc := TGpDocument.Parse('<body class="parent"><span class="u">x</span><span class="r">y</span><span class="b">z</span></body>');
    try
      // unset on inherited -> inherit
      Check(StyleOf(Doc, '.u').GetPropertyValue('color') = 'green', 'unset inherited->inherit');
      // revert (staged->unset) on inherited -> inherit
      Check(StyleOf(Doc, '.r').GetPropertyValue('color') = 'green', 'revert->unset->inherit');
      // unset on non-inherited -> initial
      Check(StyleOf(Doc, '.b').GetPropertyValue('background-color') = 'transparent', 'unset non-inherited->initial');
    finally Doc.Free; end;

    // ---- var() ----
    Doc := TGpDocument.Parse('<body class="provider parent"><span class="var child">x</span><span class="varf child">y</span><span class="varnested child">z</span><span class="badvar child">w</span><span class="unknown child">q</span></body>');
    try
      // hmm: .provider sets --c on body; child inherits custom props
      Check(StyleOf(Doc, '.var').GetPropertyValue('color') = 'teal', 'var() custom prop');
      Check(StyleOf(Doc, '.varf').GetPropertyValue('color') = 'rebeccapurple', 'var() fallback');
      Check(StyleOf(Doc, '.varnested').GetPropertyValue('color') = 'orange', 'var() chained');
      Check(StyleOf(Doc, '.badvar').GetPropertyValue('color') <> '', 'bad var safe');
      Check(StyleOf(Doc, '.unknown').GetPropertyValue('color') = 'silver', 'nested var fallback');
    finally Doc.Free; end;

    // ---- custom property inheritance ----
    Doc := TGpDocument.Parse('<body class="customparent"><span class="customchild">x</span></body>');
    try
      Check(StyleOf(Doc, '.customchild').GetPropertyValue('width') = '10px', 'custom prop inherits + var()');
      Check(StyleOf(Doc, '.customchild').GetPropertyValue('--x') = '10px', 'custom prop visible');
      Check(StyleOf(Doc, '.customchild').GetPropertyValue('--nope') = '', 'unknown custom prop empty');
    finally Doc.Free; end;

    // ---- unknown props passthrough ----
    Doc := TGpDocument.Parse('<span style="frobnicate: blah; color: red">x</span>');
    try
      Check(StyleOf(Doc, 'span').GetPropertyValue('color') = 'red', 'inline style via Gp.Css');
      Check(StyleOf(Doc, 'span').GetPropertyValue('frobnicate') = 'blah', 'unknown prop passthrough');
    finally Doc.Free; end;

    // `margin`/`padding` 4-value shorthand expansion -> longhands
    Sheet.Free;
    Sheet := TGpCss.ParseStyleSheet('span { margin: 1px 2px 3px 4px; padding: 5px; }');
    Sheets := TArray<TGpCssStyleSheet>.Create(Sheet);
    Doc := TGpDocument.Parse('<body><span>x</span></body>');
    try
      var MS := TGpStyle.ComputedStyle(Doc.QuerySelector('span'), Sheets);
      Check(MS.GetPropertyValue('margin-top') = '1px', 'margin shorthand top');
      Check(MS.GetPropertyValue('margin-right') = '2px', 'margin shorthand right');
      Check(MS.GetPropertyValue('margin-bottom') = '3px', 'margin shorthand bottom');
      Check(MS.GetPropertyValue('margin-left') = '4px', 'margin shorthand left');
      Check(MS.GetPropertyValue('margin') = '1px 2px 3px 4px', 'margin key retained');
      Check(MS.GetPropertyValue('padding-top') = '5px', 'padding 1-value top');
      Check(MS.GetPropertyValue('padding-right') = '5px', 'padding 1-value right');
      Check(MS.GetPropertyValue('padding-bottom') = '5px', 'padding 1-value bottom');
      Check(MS.GetPropertyValue('padding-left') = '5px', 'padding 1-value left');
    finally Doc.Free; end;

    // 2-value and 3-value forms; explicit longhand wins over shorthand
    Sheet.Free;
    Sheet := TGpCss.ParseStyleSheet('span { margin: 1px 2px; } span { padding: 1px 2px 3px; padding-left: 9px; }');
    Sheets := TArray<TGpCssStyleSheet>.Create(Sheet);
    Doc := TGpDocument.Parse('<body><span>x</span></body>');
    try
      var MS2 := TGpStyle.ComputedStyle(Doc.QuerySelector('span'), Sheets);
      Check(MS2.GetPropertyValue('margin-top') = '1px', 'margin 2v top');
      Check(MS2.GetPropertyValue('margin-right') = '2px', 'margin 2v right');
      Check(MS2.GetPropertyValue('margin-bottom') = '1px', 'margin 2v bottom');
      Check(MS2.GetPropertyValue('margin-left') = '2px', 'margin 2v left');
      Check(MS2.GetPropertyValue('padding-top') = '1px', 'padding 3v top');
      Check(MS2.GetPropertyValue('padding-right') = '2px', 'padding 3v right');
      Check(MS2.GetPropertyValue('padding-bottom') = '3px', 'padding 3v bottom');
      Check(MS2.GetPropertyValue('padding-left') = '9px', 'padding explicit longhand wins');
    finally Doc.Free; end;

    // `border-width`/`border-style`/`border-color` 4-value shorthand; `overflow` shorthand
    Sheet.Free;
    Sheet := TGpCss.ParseStyleSheet('span { border-width: 1px 2px 3px 4px; border-style: solid dotted; border-color: red; overflow: hidden scroll; }');
    Sheets := TArray<TGpCssStyleSheet>.Create(Sheet);
    Doc := TGpDocument.Parse('<body><span>x</span></body>');
    try
      var BS := TGpStyle.ComputedStyle(Doc.QuerySelector('span'), Sheets);
      Check(BS.GetPropertyValue('border-top-width') = '1px', 'border-width top');
      Check(BS.GetPropertyValue('border-right-width') = '2px', 'border-width right');
      Check(BS.GetPropertyValue('border-bottom-width') = '3px', 'border-width bottom');
      Check(BS.GetPropertyValue('border-left-width') = '4px', 'border-width left');
      Check(BS.GetPropertyValue('border-top-style') = 'solid', 'border-style 2v top');
      Check(BS.GetPropertyValue('border-right-style') = 'dotted', 'border-style 2v right');
      Check(BS.GetPropertyValue('border-bottom-style') = 'solid', 'border-style 2v bottom');
      Check(BS.GetPropertyValue('border-left-color') = 'red', 'border-color 1v');
      Check(BS.GetPropertyValue('overflow-x') = 'hidden', 'overflow x');
      Check(BS.GetPropertyValue('overflow-y') = 'scroll', 'overflow y');
    finally Doc.Free; end;

    // `border` shorthand -> all-sides width+style+color; unspecified reset to initial
    Sheet.Free;
    Sheet := TGpCss.ParseStyleSheet('span { border: 1px solid red; }');
    Sheets := TArray<TGpCssStyleSheet>.Create(Sheet);
    Doc := TGpDocument.Parse('<body><span>x</span></body>');
    try
      var BD := TGpStyle.ComputedStyle(Doc.QuerySelector('span'), Sheets);
      Check(BD.GetPropertyValue('border-top-width') = '1px', 'border width');
      Check(BD.GetPropertyValue('border-left-style') = 'solid', 'border style');
      Check(BD.GetPropertyValue('border-top-color') = 'red', 'border color');
      Check(BD.GetPropertyValue('border-right-width') = '1px', 'border all sides width');
      Check(BD.GetPropertyValue('border-bottom-style') = 'solid', 'border all sides style');
      Check(BD.GetPropertyValue('border-right-color') = 'red', 'border all sides color');
    finally Doc.Free; end;

    // `border` parts in any order; omitted parts reset to initial
    Sheet.Free;
    Sheet := TGpCss.ParseStyleSheet('span { border: red dashed; }');
    Sheets := TArray<TGpCssStyleSheet>.Create(Sheet);
    Doc := TGpDocument.Parse('<body><span>x</span></body>');
    try
      var BD2 := TGpStyle.ComputedStyle(Doc.QuerySelector('span'), Sheets);
      Check(BD2.GetPropertyValue('border-top-color') = 'red', 'border any order color');
      Check(BD2.GetPropertyValue('border-top-style') = 'dashed', 'border any order style');
      Check(BD2.GetPropertyValue('border-top-width') = 'medium', 'border width reset');
    finally Doc.Free; end;

    // `TGpMediaContext` in cascade via `ComputedStyleCtx` (@media/@supports)
    Sheet.Free;
    Sheet := TGpCss.ParseStyleSheet('span { color: red; } @media print { span { color: blue; } } @media (min-width: 600px) { span { background-color: green; } }');
    Sheets := TArray<TGpCssStyleSheet>.Create(Sheet);
    Doc := TGpDocument.Parse('<body><span>x</span></body>');
    try
      var MC: TGpMediaContext := Default(TGpMediaContext);
      MC.MediaType := 'screen'; MC.Width := 400; MC.Height := 600; MC.Orientation := 'portrait';
      Check(TGpStyle.ComputedStyleCtx(Doc.QuerySelector('span'), Sheets, MC).GetPropertyValue('color') = 'red', 'ComputedStyleCtx screen narrow');
      Check(TGpStyle.ComputedStyle(Doc.QuerySelector('span'), Sheets).GetPropertyValue('color') = 'red', 'ComputedStyle default ctx');
      MC.MediaType := 'print';
      Check(TGpStyle.ComputedStyleCtx(Doc.QuerySelector('span'), Sheets, MC).GetPropertyValue('color') = 'blue', 'ComputedStyleCtx print');
      MC.MediaType := 'screen'; MC.Width := 800; MC.Orientation := 'landscape';
      Check(TGpStyle.ComputedStyleCtx(Doc.QuerySelector('span'), Sheets, MC).GetPropertyValue('background-color') = 'green', 'ComputedStyleCtx min-width');
      // default ctx (screen 1024x768) used by ComputedStyle applies @media (min-width:600px)
      Check(TGpStyle.ComputedStyle(Doc.QuerySelector('span'), Sheets).GetPropertyValue('background-color') = 'green', 'ComputedStyle default ctx media');
    finally Doc.Free; end;

    // `@media` inheritance: parent + child both evaluated with same media context
    Sheet.Free;
    Sheet := TGpCss.ParseStyleSheet('@media print { body { color: green; } } @media screen { body { color: red; } }');
    Sheets := TArray<TGpCssStyleSheet>.Create(Sheet);
    Doc := TGpDocument.Parse('<body><span>x</span></body>');
    try
      var MC2: TGpMediaContext := Default(TGpMediaContext);
      MC2.MediaType := 'print';
      Check(TGpStyle.ComputedStyleCtx(Doc.QuerySelector('span'), Sheets, MC2).GetPropertyValue('color') = 'green', 'ComputedStyleCtx inherit via media');
    finally Doc.Free; end;

    // `revert-layer` (CSS Cascade 5): rolls back current layer; Gp.Css resolves before inheritance
    Sheet.Free;
    Sheet := TGpCss.ParseStyleSheet('@layer a { span { color: red; } } @layer b { span { color: revert-layer; } }');
    Sheets := TArray<TGpCssStyleSheet>.Create(Sheet);
    Doc := TGpDocument.Parse('<body><span>x</span></body>');
    try
      Check(StyleOf(Doc, 'span').GetPropertyValue('color') = 'red', 'revert-layer -> earlier layer');
      Check(StyleOf(Doc, 'span').GetPropertyValue('color') <> 'revert-layer', 'revert-layer not passed through');
    finally Doc.Free; end;

    // ResolveValue unit
    Check(TGpStyle.ResolveValue('var(--x, red)', TGpComputedStyle.Create(nil)) = 'red', 'ResolveValue fallback');
    Check(TGpStyle.ResolveValue('1px solid', TGpComputedStyle.Create(nil)) = '1px solid', 'ResolveValue no-var');
  finally Sheet.Free; end;

  Writeln('GpStyleTests PASS');
end.


