{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpRenderTests;

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

uses
  System.SysUtils,
  Gp.Render in '..\..\src\Gp.Render\Gp.Render.pas',
  Gp.Layout in '..\..\src\Gp.Layout\Gp.Layout.pas',
  Gp.Text in '..\..\src\Gp.Text\Gp.Text.pas',
  Gp.Types in '..\..\src\Gp.Base\Gp.Types.pas',
  Gp.Style in '..\..\src\Gp.Style\Gp.Style.pas',
  Gp.Css in '..\..\src\Gp.Css\Gp.Css.pas',
  Gp.Color in '..\..\src\Gp.Base\Gp.Color.pas',
  Gp.Dom in '..\..\src\Gp.Dom\Gp.Dom.pas',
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
  Gp.Url in '..\..\src\Gp.Url\Gp.Url.pas',
  Gp.Utf8 in '..\..\src\Gp.Base\Gp.Utf8.pas';

procedure Check(Condition: Boolean; const Name: string);
begin
  if not Condition then begin Writeln('FAIL ', Name); Halt(1); end;
end;

var
  GBuiltBoxes: TArray<TGpBox>;

function BuildBoxTracked(const AElement: TGpElement; const ASheets: TArray<TGpCssStyleSheet>): TGpBox;
var
  Styled: TGpStyledTree;
  N: Integer;
begin
  Styled := TGpStyledTree.BuildDefault(AElement, ASheets);
  try
    Result := TGpBox.BuildFrom(Styled);
  finally
    Styled.Free;
  end;
  N := Length(GBuiltBoxes);
  SetLength(GBuiltBoxes, N + 1);
  GBuiltBoxes[N] := Result;
end;

var
  Doc: TGpDocument;
  Sheet: TGpCssStyleSheet;
  Sheets: TArray<TGpCssStyleSheet>;

begin
  ReportMemoryLeaksOnShutdown := True;
  Sheet := TGpCss.ParseStyleSheet(
    '#root { display: block; margin: 0; padding: 0; border: 0; width: 800px; }' +
    '.a { display: block; width: 100px; height: 50px; margin: 0; padding: 0; border: 0; }' +
    '.gone { display: none; }');
  Sheets := TArray<TGpCssStyleSheet>.Create(Sheet);
  Doc := TGpDocument.Parse('<div id="root"><div class="a">a</div><span class="gone">x</span><p>b</p></div>');
  try
    var Box := BuildBoxTracked(Doc.QuerySelector('#root'), Sheets);
    TGpLayout.LayoutBlock(Box, 800, 0, 0);

    var DL := TGpRender.BuildDisplayList(Box);
    // 36.a: root + .a + anonymous block wrapping inline <p>; text boxes
    // have no paint item yet (39.b); display:none pruned already by TGpBox
    Check(DL.Count = 4, 'display list count');
    Check(DL.Item(0).Kind = gpRenderBoxRect, 'item kind');
    Check(DL.Item(0).BoxKind = gpBoxBlock, 'root block');
    Check(DL.Item(0).Tag = 'div', 'root tag');
    // pre-order: root first, then .a, then the anonymous wrapper, then p
    Check(DL.Item(1).Tag = 'div', 'child a tag');
    Check(DL.Item(1).BoxKind = gpBoxBlock, 'child a block');
    Check(Abs(DL.Item(1).Rect.Width - 100) < 0.01, 'child rect width');
    Check(DL.Item(2).BoxKind = gpBoxAnonymousBlock, 'anonymous wrapper kind');
    Check(DL.Item(3).Tag = 'p', 'p tag');
    // no display:none item
    Check(DL.Item(1).Tag <> 'span', 'no display:none');

    // CollectRects returns same rects in order, count == display list
    var Rects := TGpRender.CollectRects(Box);
    Check(Length(Rects) = DL.Count, 'collect rects count');
    Check(Abs(Rects[1].Width - 100) < 0.01, 'collect rect value');
    Check(Abs(Rects[1].Left - DL.Item(1).Rect.Left) < 0.01, 'collect rect matches item');

    // empty box -> empty display list
    var Empty := BuildBoxTracked(Doc.QuerySelector('#root'), nil);
    TGpLayout.LayoutBlock(Empty, 800, 0, 0);
    Check(TGpRender.BuildDisplayList(Empty).Count >= 1, 'nonempty root');
  finally
    Sheet.Free; Doc.Free;
  end;

  // ---- gpRenderBackground: background-color emission (not transparent); CollectRects unaffected ----
  Sheet := TGpCss.ParseStyleSheet(
    '#root { display: block; margin: 0; padding: 0; border: 0; width: 800px; background-color: white; }' +
    '.a { display: block; width: 100px; height: 50px; margin: 0; padding: 0; border: 0; background-color: red; }' +
    '.b { display: block; width: 50px; height: 50px; margin: 0; padding: 0; border: 0; background-color: transparent; }');
  Sheets := TArray<TGpCssStyleSheet>.Create(Sheet);
  Doc := TGpDocument.Parse('<div id="root"><div class="a">a</div><div class="b">b</div></div>');
  try
    var BgBox := BuildBoxTracked(Doc.QuerySelector('#root'), Sheets);
    TGpLayout.LayoutBlock(BgBox, 800, 0, 0);
    var BgDL := TGpRender.BuildDisplayList(BgBox);
    var FoundRed := False;
    var FoundWhite := False;
    var TransparentBg := False;
    var BgCount := 0;
    var I: Integer;
    for I := 0 to BgDL.Count - 1 do
    begin
      if BgDL.Item(I).Kind = gpRenderBackground then
      begin
        Inc(BgCount);
        if BgDL.Item(I).Color = 'red' then FoundRed := True;
        if BgDL.Item(I).Color = 'white' then FoundWhite := True;
        if (BgDL.Item(I).Tag = 'div') and (BgDL.Item(I).Color = 'transparent') then TransparentBg := True;
      end;
    end;
    Check(FoundRed, 'background-color red emitted');
    Check(FoundWhite, 'background-color white emitted'); // root
    Check(not TransparentBg, 'transparent background not emitted');
    Check(BgCount = 2, 'two backgrounds (root + red child)');
    // CollectRects still only box rects
    Check(Length(TGpRender.CollectRects(BgBox)) = 3, 'CollectRects excludes background items');
  finally Sheet.Free; Doc.Free; end;

  // ---- gpRenderBorder: border emission when any side style<>none + width>0; no paint ----
  Sheet := TGpCss.ParseStyleSheet(
    '#root { display: block; margin: 0; padding: 0; border: 0; width: 800px; }' +
    '.a { display: block; width: 100px; height: 50px; margin: 0; padding: 0; border: 2px solid red; }' +
    '.b { display: block; width: 50px; height: 50px; margin: 0; padding: 0; border: 0; }');
  Sheets := TArray<TGpCssStyleSheet>.Create(Sheet);
  Doc := TGpDocument.Parse('<div id="root"><div class="a">a</div><div class="b">b</div></div>');
  try
    var BdBox := BuildBoxTracked(Doc.QuerySelector('#root'), Sheets);
    TGpLayout.LayoutBlock(BdBox, 800, 0, 0);
    var BdDL := TGpRender.BuildDisplayList(BdBox);
    var FoundBorder := False;
    var BdCount := 0;
    var J: Integer;
    for J := 0 to BdDL.Count - 1 do
      if BdDL.Item(J).Kind = gpRenderBorder then
      begin
        Inc(BdCount);
        FoundBorder := True;
        Check(BdDL.Item(J).Color = 'red', 'border color red');
      end;
    Check(FoundBorder, 'gpRenderBorder emitted');
    Check(BdCount = 1, 'one border (2px solid red child only)');
    Check(Length(TGpRender.CollectRects(BdBox)) = 3, 'CollectRects excludes border items');
  finally Sheet.Free; Doc.Free; end;

  for var BuiltBox in GBuiltBoxes do
    BuiltBox.Free;
  GBuiltBoxes := nil;

  Writeln('GpRenderTests PASS');
end.

