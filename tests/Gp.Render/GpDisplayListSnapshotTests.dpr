{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpDisplayListSnapshotTests;

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

{ 39.f display-list snapshot tests: TGpRender.Dump textual snapshots
  compared verbatim (kind order, rects, paint payloads). }

uses
  System.SysUtils,
  Gp.Svg.Paint in '..\..\src\Gp.Render\Gp.Svg.Paint.pas',
  Gp.Svg.Filter in '..\..\src\Gp.Render\Gp.Svg.Filter.pas',
  Gp.Render in '..\..\src\Gp.Render\Gp.Render.pas',
  Gp.Svg.Geometry in '..\..\src\Gp.Layout\Gp.Svg.Geometry.pas',
  Gp.Svg.BoxGeometry in '..\..\src\Gp.Layout\Gp.Svg.BoxGeometry.pas',
  Gp.Svg.Text in '..\..\src\Gp.Layout\Gp.Svg.Text.pas',
  Gp.Svg.Layout in '..\..\src\Gp.Layout\Gp.Svg.Layout.pas',
  Gp.Svg.Clip in '..\..\src\Gp.Layout\Gp.Svg.Clip.pas',
  Gp.Layout in '..\..\src\Gp.Layout\Gp.Layout.pas',
  Gp.Text in '..\..\src\Gp.Text\Gp.Text.pas',
  Gp.Types in '..\..\src\Gp.Base\Gp.Types.pas',
  Gp.Style in '..\..\src\Gp.Style\Gp.Style.pas',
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
  Gp.Events in '..\..\src\Gp.Events\Gp.Events.pas',
  Gp.Html.TreeBuilder in '..\..\src\Gp.Html\Gp.Html.TreeBuilder.pas',
  Gp.Html.Tokenizer in '..\..\src\Gp.Html\Gp.Html.Tokenizer.pas',
  Gp.Collections in '..\..\src\Gp.Base\Gp.Collections.pas',
  Gp.Html.Entities in '..\..\src\Gp.Html\Gp.Html.Entities.pas',
  Gp.Utf16 in '..\..\src\Gp.Base\Gp.Utf16.pas',
  Gp.Base in '..\..\src\Gp.Base\Gp.Base.pas',
  Gp.TextEncoding in '..\..\src\Gp.Base\Gp.TextEncoding.pas',
  Gp.Idna in '..\..\src\Gp.Base\Gp.Idna.pas',
  Gp.IdnaTables in '..\..\src\Gp.Base\Gp.IdnaTables.pas',
  Gp.Punycode in '..\..\src\Gp.Base\Gp.Punycode.pas',
  Gp.Unicode in '..\..\src\Gp.Base\Gp.Unicode.pas',
  Gp.UnicodeTables in '..\..\src\Gp.Base\Gp.UnicodeTables.pas',
  Gp.Url in '..\..\src\Gp.Url\Gp.Url.pas',
  Gp.Utf8 in '..\..\src\Gp.Base\Gp.Utf8.pas';

procedure Check(Condition: Boolean; const Name: string);
begin
  if not Condition then begin Writeln('FAIL ', Name); Halt(1); end;
end;

var
  GBuiltBoxes: TArray<TGpBox>;

function DumpHtml(const AHtml, ACss: string; const AW: Integer): string;
var
  Doc: TGpDocument;
  Sheet: TGpCssStyleSheet;
  Sheets: TArray<TGpCssStyleSheet>;
  Styled: TGpStyledTree;
  Box: TGpBox;
  N: Integer;
begin
  Doc := TGpDocument.Parse(AHtml);
  Sheet := TGpCss.ParseStyleSheet(
    'html { margin: 0; padding: 0; } body { margin: 0; padding: 0; } ' + ACss);
  Sheets := TArray<TGpCssStyleSheet>.Create(Sheet);
  Box := nil;
  try
    Styled := TGpStyledTree.BuildDefault(Doc.QuerySelector('#root'), Sheets);
    try
      Box := TGpBox.BuildFrom(Styled);
    finally
      Styled.Free;
    end;
    TGpLayout.LayoutBlock(Box, AW, 0, 0);
    Result := TGpRender.Dump(TGpRender.BuildDisplayList(Box));
    N := Length(GBuiltBoxes);
    SetLength(GBuiltBoxes, N + 1);
    GBuiltBoxes[N] := Box;
    Box := nil;
  finally
    Box.Free;
    Sheet.Free;
    Doc.Free;
  end;
end;

var
  Dump1, Dump2, Dump3: string;

begin
  ReportMemoryLeaksOnShutdown := True;

  Dump1 := DumpHtml(
    '<div id="root"><div class="a">Hi</div></div>',
    '#root { display: block; margin: 0; padding: 0; border: 0; width: 100px; background-color: white; }' +
    '.a { display: block; width: 50px; height: 20px; margin: 0; padding: 0; border: 2px solid red; background-color: blue; }',
    100);

  Dump2 := DumpHtml(
    '<div id="root"><div class="lo"></div><div class="st"></div><div class="hi"></div></div>',
    '#root { display: block; margin: 0; padding: 0; border: 0; width: 100px; position: relative; }' +
    '.lo { display: block; position: absolute; left: 0; top: 0; width: 30px; height: 30px; background-color: blue; z-index: -1; }' +
    '.st { display: block; width: 10px; height: 10px; background-color: green; }' +
    '.hi { display: block; position: absolute; left: 10px; top: 10px; width: 30px; height: 30px; background-color: red; z-index: 2; }',
    100);

  Dump3 := DumpHtml(
    '<div id="root"><div class="clip"><div class="a"></div></div></div>',
    '#root { display: block; margin: 0; padding: 0; border: 0; width: 100px; }' +
    '.clip { display: block; width: 30px; height: 30px; margin: 0; padding: 0; overflow: hidden; }' +
    '.a { display: block; width: 20px; height: 10px; margin: 0; padding: 0; background-color: red; border-radius: 5px; box-shadow: 2px 3px 4px 0 black; opacity: 0.5; transform: translate(5px, 2px); }',
    100);

  var Expected1 :=
    'boxrect div 0,0,100,26' + #10 +
    'background div 0,0,100,26 white' + #10 +
    'boxrect div 2,2,50,24' + #10 +
    'background div 2,2,50,24 blue' + #10 +
    'border div 2,2,50,24 w[2,2,2,2] s[solid,solid,solid,solid] c[red,red,red,red]' + #10 +
    'text 2,2,16,19.2 "Hi" size=16 color=black glyphs=2';
  if Dump1 <> Expected1 then
  begin
    Writeln('CASE1 ACTUAL:');
    Writeln(Dump1);
  end;
  Check(Dump1 = Expected1, 'snapshot case1 order/border/text');

  var Expected2 :=
    'boxrect div 0,0,100,10' + #10 +
    'boxrect div 0,0,30,30' + #10 +
    'background div 0,0,30,30 blue' + #10 +
    'boxrect div 0,0,10,10' + #10 +
    'background div 0,0,10,10 green' + #10 +
    'boxrect div 10,10,30,30' + #10 +
    'background div 10,10,30,30 red';
  if Dump2 <> Expected2 then
  begin
    Writeln('CASE2 ACTUAL:');
    Writeln(Dump2);
  end;
  Check(Dump2 = Expected2, 'snapshot case2 stacking order');

  var Expected3 :=
    'boxrect div 0,0,100,30' + #10 +
    'boxrect div 0,0,30,30' + #10 +
    'clip 0,0,30,30' + #10 +
    'opacity-group opacity=0.5 transform[1,0,0,1,5,2]' + #10 +
    'boxrect div 0,0,20,10 transform[1,0,0,1,5,2]' + #10 +
    'box-shadow 0,0,20,10 dx=2 dy=3 blur=4 spread=0 color=black inset=0 radius[5,5,5,5,5,5,5,5] transform[1,0,0,1,5,2]' + #10 +
    'background div 0,0,20,10 red radius[5,5,5,5,5,5,5,5] transform[1,0,0,1,5,2]' + #10 +
    'opacity-end transform[1,0,0,1,5,2]' + #10 +
    'clip-end';
  if Dump3 <> Expected3 then
  begin
    Writeln('CASE3 ACTUAL:');
    Writeln(Dump3);
  end;
  Check(Dump3 = Expected3, 'snapshot case3 clip/opacity/shadow/transform');

  for var BuiltBox in GBuiltBoxes do
    BuiltBox.Free;
  GBuiltBoxes := nil;

  Writeln('GpDisplayListSnapshotTests PASS');
end.
