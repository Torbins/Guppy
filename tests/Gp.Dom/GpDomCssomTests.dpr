{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpDomCssomTests;

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

uses
  System.SysUtils,
  Gp.Events in '..\..\src\Gp.Events\Gp.Events.pas',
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
  Gp.Css in '..\..\src\Gp.Css\Gp.Css.pas',
  Gp.Cssom in '..\..\src\Gp.Css\Gp.Cssom.pas',
  Gp.CssTypedOM in '..\..\src\Gp.Css\Gp.CssTypedOM.pas',
  Gp.Task in '..\..\src\Gp.Base\Gp.Task.pas',
  Gp.Color in '..\..\src\Gp.Base\Gp.Color.pas',
  Gp.Types in '..\..\src\Gp.Base\Gp.Types.pas',
  Gp.Style in '..\..\src\Gp.Style\Gp.Style.pas';

procedure Check(Condition: Boolean; const Name: string);
begin
  if not Condition then begin Writeln('FAIL ', Name); Halt(1); end;
end;

begin
  ReportMemoryLeaksOnShutdown := True;
  var Doc := TGpDocument.Parse(
    '<html><head>' +
    '<style>p { color: red; } .a { margin: 1px; }</style>' +
    '<style>div { color: blue; }</style>' +
    '</head><body><p id="x" class="a">hi</p><div id="y">t</div><em id="z">e</em></body></html>');
  try
    var P := Doc.GetElementById('x');
    var Em := Doc.GetElementById('z');

    // ---- 29.d: document.styleSheets ----
    Check(Doc.StyleSheets = Doc.StyleSheets, 'styleSheets identity stable');
    Check(Doc.StyleSheets.Length = 2, 'two style sheets');
    var Sheet0 := TGpCssStyleSheet(Doc.StyleSheets.Item(0));
    var Sheet1 := TGpCssStyleSheet(Doc.StyleSheets.Item(1));
    Check(Sheet0.CssRules.Count = 2, 'sheet0 two rules');
    Check(Sheet1.CssRules.Count = 1, 'sheet1 one rule');
    var RuleP := Sheet0.CssRules[0] as TGpCssStyleRule;
    Check(RuleP.SelectorText = 'p', 'rule selectorText');
    Check(RuleP.Style.GetPropertyValue('color') = 'red', 'rule style value');
    Check(Doc.StyleSheets[0] = Sheet0, 'styleSheets indexed item identity');

    // ---- 29.e: getComputedStyle over document sheets ----
    var CS := Doc.GetComputedStyle(P);
    try
      Check(CS.GetPropertyValue('color') = 'red', 'computed color from sheet');
      Check(CS.GetPropertyValue('margin-top') = '1px', 'computed margin from class shorthand');
      // rule style mutation invalidates the computed cache (css serial)
      RuleP.Style.SetProperty('color', 'green');
      Check(CS.GetPropertyValue('color') = 'green', 'computed refreshes after rule style write');
      // selectorText write also invalidates
      RuleP.SelectorText := 'span';
      Check(RuleP.SelectorText = 'span', 'selectorText setter');
      Check(CS.GetPropertyValue('color') <> 'green', 'computed refreshes after selectorText write');
      // DOM mutation invalidates too (class removed -> margin initial)
      P.SetAttribute('class', '');
      Check(CS.GetPropertyValue('margin-top') <> '1px', 'computed refreshes after DOM mutation');
      // inline style wins over sheets
      P.Style.SetProperty('color', 'pink');
      Check(CS.GetPropertyValue('color') = 'pink', 'computed inline wins');
      // read-only (staged no-op writes)
      CS.SetProperty('color', 'black');
      Check(CS.GetPropertyValue('color') = 'pink', 'computed style is read-only');
      // refresh consumes the element dirty bit (27.c)
      P.SetAttribute('title', 't');
      Check(P.StyleDirty, 'element dirty after mutation');
      var V := CS.GetPropertyValue('color');
      Check(V = 'pink', 'computed still pink');
      Check(not P.StyleDirty, 'computed refresh clears element dirty');
    finally
      CS.Free;
    end;

    // ---- 29.d: insertRule / deleteRule / replaceSync ----
    var Idx := Sheet1.InsertRule('em { color: purple; }');
    Check(Idx = 1, 'insertRule append index');
    Check(Sheet1.CssRules.Count = 2, 'sheet1 grew');
    var CS2 := Doc.GetComputedStyle(Em);
    try
      Check(CS2.GetPropertyValue('color') = 'purple', 'computed sees inserted rule');
    finally
      CS2.Free;
    end;
    Sheet1.DeleteRule(1);
    Check(Sheet1.CssRules.Count = 1, 'deleteRule shrinks');
    var CS3 := Doc.GetComputedStyle(Em);
    try
      Check(CS3.GetPropertyValue('color') <> 'purple', 'computed refreshes after deleteRule');
    finally
      CS3.Free;
    end;
    Sheet1.ReplaceSync('em { color: orange; }');
    Check(Sheet1.CssRules.Count = 1, 'replaceSync one rule');
    var CS4 := Doc.GetComputedStyle(Em);
    try
      Check(CS4.GetPropertyValue('color') = 'orange', 'computed sees replaceSync');
    finally
      CS4.Free;
    end;
    Check(Sheet1.InsertRule(';;;') = -1, 'insertRule garbage returns -1 (staged)');

    // ---- style element text change re-parses the cached sheet ----
    var StyleEl := Doc.QuerySelector('style');
    Check(StyleEl <> nil, 'style element found');
    StyleEl.TextContent := 'q { color: teal; }';
    Check(Doc.StyleSheets.Item(0) = Sheet0, 'sheet identity kept across text change');
    Check(Sheet0.CssRules.Count = 1, 'sheet re-parsed');
    Check((Sheet0.CssRules[0] as TGpCssStyleRule).SelectorText = 'q', 're-parsed selector');
  finally
    Doc.Free;
  end;

  // ---- 30.b: document-level @import via ImportResolver ----
  var Doc2 := TGpDocument.Create;
  try
    Doc2.URL := 'https://example.test/css/main.css';
    var ImportCalls := 0;
    Doc2.ImportResolver :=
      function(const AUrl: string): TGpImportResult
      begin
        Inc(ImportCalls);
        Result.Ok := False;
        Result.Text := '';
        if AUrl = 'https://example.test/css/base.css' then
        begin
          Result.Ok := True;
          Result.Text := 'p { margin-top: 7px; }';
        end;
      end;
    var Style2 := Doc2.CreateElement('style');
    Style2.TextContent := '@import "base.css"; p { color: red; }';
    Doc2.AppendChild(Style2);
    var P2 := Doc2.CreateElement('p');
    Doc2.AppendChild(P2);
    var CSImp := Doc2.GetComputedStyle(P2);
    try
      Check(CSImp.GetPropertyValue('margin-top') = '7px', 'document import applies');
      Check(CSImp.GetPropertyValue('color') = 'red', 'document import main rule intact');
      Check(ImportCalls = 1, 'document import loaded once');
    finally
      CSImp.Free;
    end;
  finally
    Doc2.Free;
  end;

  Writeln('GpDomCssomTests PASS');
end.
