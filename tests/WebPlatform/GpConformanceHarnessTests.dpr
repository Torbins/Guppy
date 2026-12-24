{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpConformanceHarnessTests;

// Self-tests of the conformance harness (PLAN R8): .dat reader, tree dump,
// expectation compare/save/load, escaping. No engine conformance involved.

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}

uses
  System.SysUtils,
  System.IOUtils,
  System.JSON,
  Gp.Conformance in 'Gp.Conformance.pas',
  Gp.Conformance.Html5lib in 'Gp.Conformance.Html5lib.pas',
  Gp.Dom in '..\..\src\Gp.Dom\Gp.Dom.pas',
  Gp.Dom.Markup in '..\..\src\Gp.Dom\Gp.Dom.Markup.pas',
  Gp.Dom.HtmlElements in '..\..\src\Gp.Dom\Gp.Dom.HtmlElements.pas',
  Gp.Geometry in '..\..\src\Gp.Layout\Gp.Geometry.pas',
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
  Gp.Css in '..\..\src\Gp.Css\Gp.Css.pas',
  Gp.Cssom in '..\..\src\Gp.Css\Gp.Cssom.pas',
  Gp.CssTypedOM in '..\..\src\Gp.Css\Gp.CssTypedOM.pas',
  Gp.Task in '..\..\src\Gp.Base\Gp.Task.pas',
  Gp.Color in '..\..\src\Gp.Base\Gp.Color.pas',
  Gp.Types in '..\..\src\Gp.Base\Gp.Types.pas',
  Gp.Events in '..\..\src\Gp.Events\Gp.Events.pas',
  Gp.Html.TreeBuilder in '..\..\src\Gp.Html\Gp.Html.TreeBuilder.pas',
  Gp.Html.Tokenizer in '..\..\src\Gp.Html\Gp.Html.Tokenizer.pas',
  Gp.Collections in '..\..\src\Gp.Base\Gp.Collections.pas', // TGpHtmlToken in canonical tests
  Gp.Html.Entities in '..\..\src\Gp.Html\Gp.Html.Entities.pas',
  Gp.Utf16 in '..\..\src\Gp.Base\Gp.Utf16.pas';

procedure Check(Condition: Boolean; const Name: string);
begin
  if not Condition then begin Writeln('FAIL ', Name); Halt(1); end;
end;

function R(const AKey: string; AStatus: TGpConfStatus): TGpConfResult;
begin
  Result := Default(TGpConfResult);
  Result.Key := AKey;
  Result.Status := AStatus;
end;

const
  LF = #10;

var
  Cases: TArray<TGpHtml5libTreeCase>;
  Cmp: TGpConfComparison;
  Doc: TGpDocument;
  Tmp: string;

begin
  ReportMemoryLeaksOnShutdown := True;

  // ---- .dat reader ----
  Cases := TGpHtml5lib.ParseTreeTests(
    '#data' + LF + 'Test' + LF + '#errors' + LF + '(1,0): expected-doctype' + LF +
    '#document' + LF + '| <html>' + LF + '|   <head>' + LF + '|   <body>' + LF + '|     "Test"' + LF +
    LF +
    '#description' + LF + 'blank line and CR inside data' + LF +
    '#data' + LF + '<p>a' + LF + LF + 'b'#13'c' + LF + '#errors' + LF + 'e1' + LF + 'e2' + LF +
    '#new-errors' + LF + 'e3' + LF +
    '#document' + LF + '| <p>' + LF + '|   "a' + LF + LF + 'b'#13'c"' + LF +
    LF +
    '#data' + LF + '<td>x' + LF + '#errors' + LF + '#document-fragment' + LF + 'tr' + LF +
    '#script-on' + LF + '#document' + LF + '| <td>' + LF + '|   "x"' + LF);
  Check(Length(Cases) = 3, 'three cases');
  Check(Cases[0].Index = 1, 'index 1-based');
  Check(Cases[0].Data = 'Test', 'data final newline removed');
  Check(Cases[0].ErrorCount = 1, 'error count');
  Check(Cases[0].Document = '| <html>'#10'|   <head>'#10'|   <body>'#10'|     "Test"', 'document, separator trimmed');
  Check(not Cases[0].HasFragment and (Cases[0].Script = gpScriptBoth), 'defaults');
  Check(Cases[1].Description = 'blank line and CR inside data', 'description');
  Check(Cases[1].Data = '<p>a'#10#10'b'#13'c', 'blank line + CR kept in data');
  Check(Cases[1].ErrorCount = 3, 'errors + new-errors');
  Check(Cases[1].Document = '| <p>'#10'|   "a'#10#10'b'#13'c"', 'multi-line text in document');
  Check(Cases[2].HasFragment and (Cases[2].FragmentContext = 'tr'), 'fragment context');
  Check(Cases[2].Script = gpScriptOn, 'script-on');
  Check(Cases[2].Document = '| <td>'#10'|   "x"', 'last case without trailing separator');

  // ---- tree dump ----
  Doc := TGpDocument.Parse('<div b="2" a="1">t<!--c--></div>');
  try
    var Div_ := Doc.QuerySelector('div');
    Check(TGpHtml5lib.DumpChildren(Div_) = '| "t"'#10'| <!-- c -->', 'dump children');
    var Holder := Doc.CreateElement('x');
    try
      Holder.AppendChild(Div_.Clone(True));
      Check(TGpHtml5lib.DumpChildren(Holder) =
        '| <div>'#10'|   a="1"'#10'|   b="2"'#10'|   "t"'#10'|   <!-- c -->', 'dump element, sorted attrs');
    finally
      Holder.Free;
    end;
  finally
    Doc.Free;
  end;

  // ---- compare ----
  Cmp := TGpConformance.Compare(TArray<string>.Create('a', 'b', 'gone'),
    TArray<TGpConfResult>.Create(R('a', gpConfPass), R('b', gpConfFail), R('c', gpConfPass), R('d', gpConfSkip)));
  Check((Length(Cmp.Regressions) = 2) and (Cmp.Regressions[0] = 'b') and (Cmp.Regressions[1] = 'gone'),
    'regressions: now failing + missing');
  Check((Length(Cmp.NewPasses) = 1) and (Cmp.NewPasses[0] = 'c'), 'new passes');
  Cmp := TGpConformance.Compare(nil, TArray<TGpConfResult>.Create(R('a', gpConfFail)));
  Check((Length(Cmp.Regressions) = 0) and (Length(Cmp.NewPasses) = 0), 'empty expectations');

  // ---- expectations save/load roundtrip ----
  // (TGUID.NewGuid is shadowed by TGpGuidHelper now that Gp.Types is in uses)
  Tmp := TPath.Combine(TPath.GetTempPath, 'GpConfHarness-' + FormatDateTime('yyyymmddhhnnsszzz', Now) + '-' + IntToStr(Random(MaxInt)) + '.txt');
  try
    var Rs := TArray<TGpConfResult>.Create(R('k1', gpConfPass), R('k2', gpConfFail), R('k3', gpConfPass));
    Rs[0].Description := 'tab'#9'and'#10'nl '#$00E9;
    TGpConformance.SaveExpectations(Tmp, Rs);
    var Loaded := TGpConformance.LoadExpectations(Tmp);
    Check((Length(Loaded) = 2) and (Loaded[0] = 'k1') and (Loaded[1] = 'k3'), 'expectations roundtrip (passes only)');
  finally
    if TFile.Exists(Tmp) then
      TFile.Delete(Tmp);
  end;
  Check(Length(TGpConformance.LoadExpectations(Tmp)) = 0, 'missing expectations file = empty');

  // ---- tokenizer canonical forms (each side against literals, not against each other) ----
  var Json := TJSONObject.ParseJSONValue(
    '[["StartTag","a",{"z":"2","b":"1&"}],["Character","x"],["Character","<y"],' +
    '["EndTag","a"],["Comment","c"],["StartTag","br",{},true],["DOCTYPE","html",null,null,true],' +
    '["DOCTYPE",null,"p","s",false]]');
  try
    Check(TGpHtml5lib.CanonicalExpected(TJSONArray(Json), False) =
      'StartTag "a" {"b"="1&", "z"="2"}'#10'Character "x<y"'#10'EndTag "a"'#10'Comment "c"'#10 +
      'StartTag "br" {} /'#10'DOCTYPE "html" null null no-quirks'#10'DOCTYPE null "p" "s" quirks',
      'canonical expected: coalesce, sorted attrs, self-closing, doctype');
  finally
    Json.Free;
  end;
  // doubleEscaped: JSON "\\uD800" -> backslash-u text -> lone surrogate
  Json := TJSONObject.ParseJSONValue('[["Character","a\\' + 'uD800b"]]');
  try
    Check(TGpHtml5lib.CanonicalExpected(TJSONArray(Json), True) = 'Character "a\' + 'uD800b"',
      'doubleEscaped unescape (escaped back for display)');
    Check(TGpHtml5lib.CanonicalExpected(TJSONArray(Json), False) = 'Character "a\\' + 'uD800b"',
      'no double unescape without flag');
  finally
    Json.Free;
  end;
  Check(TGpHtml5lib.UnescapeDouble('x\' + 'u0041\' + 'uZZZZ\' + 'u12') = 'xA\' + 'uZZZZ\' + 'u12',
    'unescape only well-formed \' + 'uHHHH');

  var Toks: TArray<TGpHtmlToken>;
  var A: TGpHtmlAttribute;
  // tokenizer emits already-decoded output (PLAN 21.c); adapter passes through
  A.Name := 'z'; A.Value := '1&2'; A.HasValue := True;
  Toks := [TGpHtmlToken.StartTag('a', [A], False), TGpHtmlToken.Text('x<'), TGpHtmlToken.Text('y'),
    TGpHtmlToken.EndTag('a')];
  SetLength(Toks, Length(Toks) + 2);
  Toks[4].Kind := gpHtmlError;
  Toks[5].Kind := gpHtmlEOF;
  Check(TGpHtml5lib.CanonicalEngine(Toks) =
    'StartTag "a" {"z"="1&2"}'#10'Character "x<y"'#10'EndTag "a"',
    'canonical engine: pass-through, coalesce, errors/EOF dropped');

  // ---- escape ----
  // non-ASCII via #$ escapes: dcc64 reads BOM-less source in the ANSI code page
  Check(TGpConformance.Escape('a\b'#9#10#13#$00E9#0)  = 'a\\b\t\n\r\' + 'u00E9\' + 'u0000', 'escape');

  Writeln('GpConformanceHarnessTests PASS');
end.
