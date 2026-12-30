{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpLayout37Tests;

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

uses
  System.SysUtils,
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

procedure CheckNear(const Actual, Expected: Double; const Name: string);
begin
  if Abs(Actual - Expected) > 0.01 then
  begin
    Writeln('FAIL ', Name, ' expected ', Expected, ' got ', Actual);
    Halt(1);
  end;
end;

var
  GBoxes: TArray<TGpBox>;

function BuildBox(const AElement: TGpElement; const ASheets: TArray<TGpCssStyleSheet>): TGpBox;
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
  N := Length(GBoxes);
  SetLength(GBoxes, N + 1);
  GBoxes[N] := Result;
end;

function LayoutDoc(const AHtml, ACss: string; const AX: Double = 0; const AY: Double = 0): TGpBox;
var
  Doc: TGpDocument;
  Sheet: TGpCssStyleSheet;
  Sheets: TArray<TGpCssStyleSheet>;
begin
  Doc := TGpDocument.Parse(AHtml);
  Sheet := TGpCss.ParseStyleSheet(ACss);
  Sheets := TArray<TGpCssStyleSheet>.Create(Sheet);
  try
    Result := BuildBox(Doc.QuerySelector('#root'), Sheets);
    TGpLayout.LayoutBlock(Result, 800, AX, AY);
  finally
    Sheet.Free;
    Doc.Free;
  end;
end;

procedure CollectByKind(const ABox: TGpBox; const AKind: TGpBoxKind; var AOut: TArray<TGpBox>);
var
  I: Integer;
begin
  if ABox.Kind = AKind then
  begin
    SetLength(AOut, Length(AOut) + 1);
    AOut[High(AOut)] := ABox;
  end;
  for I := 0 to ABox.ChildCount - 1 do
    CollectByKind(ABox.Child(I), AKind, AOut);
end;

function Base64EncodeBytes(const ABytes: TBytes): string;
var
  Alphabet: string;
  I, Acc, NBits: Integer;
begin
  Alphabet := 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/';
  Result := '';
  Acc := 0;
  NBits := 0;
  for I := 0 to High(ABytes) do
  begin
    Acc := (Acc shl 8) or Integer(ABytes[I]);
    Inc(NBits, 8);
    while NBits >= 6 do
    begin
      Dec(NBits, 6);
      Result := Result + Alphabet[(Acc shr NBits) and 63 + 1];
    end;
  end;
  if NBits > 0 then
    Result := Result + Alphabet[((Acc shl (6 - NBits)) and 63) + 1];
  while (Length(Result) mod 4) <> 0 do
    Result := Result + '=';
end;

function PngDataUri(const AW, AH: Integer): string;
var
  B: TBytes;
begin
  SetLength(B, 33);
  B[0] := $89; B[1] := Ord('P'); B[2] := Ord('N'); B[3] := Ord('G');
  B[4] := 13; B[5] := 10; B[6] := 26; B[7] := 10;
  B[11] := 13; // IHDR length (BE)
  B[12] := Ord('I'); B[13] := Ord('H'); B[14] := Ord('D'); B[15] := Ord('R');
  B[16] := Byte(AW shr 24); B[17] := Byte(AW shr 16); B[18] := Byte(AW shr 8); B[19] := Byte(AW);
  B[20] := Byte(AH shr 24); B[21] := Byte(AH shr 16); B[22] := Byte(AH shr 8); B[23] := Byte(AH);
  B[24] := 8; B[25] := 6; // bit depth, color type; CRC bytes left zero (parser staged)
  Result := 'data:image/png;base64,' + Base64EncodeBytes(B);
end;

var
  Root: TGpBox;
  Found: TArray<TGpBox>;
  Png20x10: string;

begin
  ReportMemoryLeaksOnShutdown := True;

  // ---- 37.a parent/first-child + last-child collapsing ----
  Root := LayoutDoc(
    '<div id="root"><div class="p"><div class="c"></div></div><div class="next"></div></div>',
    '#root { display: block; margin: 0; padding: 0; border: 0; }' +
    '.p { display: block; margin-top: 10px; margin-bottom: 10px; padding: 0; border: 0; }' +
    '.c { display: block; margin-top: 30px; margin-bottom: 25px; height: 10px; padding: 0; border: 0; }' +
    '.next { display: block; margin-top: 5px; height: 10px; padding: 0; border: 0; }');
  CheckNear(Root.Child(0).Rect.Top, 30, '37a parent+first-child collapse to max');
  CheckNear(Root.Child(0).Child(0).Rect.Top, 30, '37a child at collapsed position');
  CheckNear(Root.Child(0).Rect.Height, 10, '37a parent bottom collapse excludes child margin');
  CheckNear(Root.Child(1).Rect.Top, 65, '37a next sibling after collapsed bottom margin');
  CheckNear(Root.Rect.Height, 75, '37a root auto height ends at next bottom');

  // ---- 37.a empty-block self-collapsing ----
  Root := LayoutDoc(
    '<div id="root"><div class="a"></div><div class="e"></div><div class="b"></div></div>',
    '#root { display: block; margin: 0; padding: 0; border: 0; }' +
    '.a { display: block; height: 10px; margin: 0 0 10px 0; padding: 0; border: 0; }' +
    '.e { display: block; margin-top: 20px; margin-bottom: 30px; padding: 0; border: 0; }' +
    '.b { display: block; height: 10px; margin-top: 15px; padding: 0; border: 0; }');
  CheckNear(Root.Child(1).Rect.Height, 0, '37a empty block height zero');
  CheckNear(Root.Child(2).Rect.Top, 40, '37a empty margins collapse into one gap of 30');
  CheckNear(Root.Rect.Height, 50, '37a empty collapse root height');

  // ---- 37.b line breaking, line-height, text-align ----
  Root := LayoutDoc(
    '<div id="root">aaaa bbbb cccc dddd eeee</div>',
    '#root { display: block; width: 200px; font-size: 20px; margin: 0; padding: 0; border: 0; }');
  Check(Root.LineCount = 2, '37b wrapped to two lines');
  CheckNear(Root.LineRect(0).Width, 190, '37b first line width');
  CheckNear(Root.LineRect(1).Width, 40, '37b second line width');
  CheckNear(Root.LineRect(0).Height, 24, '37b normal line-height is 1.2em staged');
  CheckNear(Root.Rect.Height, 48, '37b container height is two lines');

  Root := LayoutDoc(
    '<div id="root">aaaa bbbb cccc dddd eeee</div>',
    '#root { display: block; width: 200px; font-size: 20px; text-align: center; margin: 0; padding: 0; border: 0; }');
  CheckNear(Root.LineRect(0).Left, 5, '37b centered line offset');

  Root := LayoutDoc(
    '<div id="root">aaaa bbbb cccc dddd eeee</div>',
    '#root { display: block; width: 200px; font-size: 20px; white-space: nowrap; margin: 0; padding: 0; border: 0; }');
  Check(Root.LineCount = 1, '37b nowrap single line');

  Root := LayoutDoc(
    '<div id="root">  aa <span> </span> bb  </div>',
    '#root { width: 100px; font-size: 20px; }');
  CheckNear(Root.LineRect(0).Width, 50, '37b spaces collapse across inline edges');
  CheckNear(Root.Child(2).TextFragment(0).Rect.Left, 30, '37b collapsed space advances once');
  Check(Root.Child(2).TextFragment(0).Offset = 1, '37b collapsed space preserves source offsets');

  Root := LayoutDoc(
    '<div id="root">ab<span>cd</span> ef</div>',
    '#root { width: 25px; font-size: 20px; }');
  Check(Root.LineCount = 2, '37b unbreakable word spanning elements overflows as a unit');
  CheckNear(Root.LineRect(0).Width, 40, '37b style boundaries do not introduce breaks');

  Root := LayoutDoc(
    '<div id="root"><span>&#x4E00;&#x4E01;&#x4E02;</span></div>',
    '#root { width: 24px; font-size: 20px; } span { padding: 0 2px; }');
  Check(Root.LineCount = 2, '37b Unicode opportunities wrap without spaces');
  Check(Length(Root.Child(0).BoxFragments) = 2, '37b inline span fragments across lines');
  Check(Root.Child(0).BoxFragments[0].InlineStart and not Root.Child(0).BoxFragments[0].InlineEnd and
    Root.Child(0).BoxFragments[1].InlineEnd and not Root.Child(0).BoxFragments[1].InlineStart,
    '37b inline edges are sliced at the line break');
  CheckNear(Root.LineRect(0).Width, 22, '37b first fragment includes opening padding');
  CheckNear(Root.LineRect(1).Width, 12, '37b last fragment includes closing padding');
  Check(Root.Child(0).Child(0).TextFragment(2).Offset = 2, '37b Unicode fragments retain logical offsets');

  Root := LayoutDoc('<div id="root"><span>a<div>middle</div>b</span></div>',
    '#root { display: block; width: 150px; font-size: 20px; } #root div { display: block; }' +
    'span { display: inline; padding-left: 2px; padding-right: 3px; }');
  Check(Root.ChildCount = 3, '37b block split creates two inline formatting contexts');
  Check((Root.Child(0).LineCount = 1) and (Root.Child(2).LineCount = 1),
    '37b both inline continuations produce lines');
  CheckNear(Root.Child(0).LineRect(0).Width, 12, '37b block-split inline keeps just its opening edge');
  CheckNear(Root.Child(2).LineRect(0).Width, 13, '37b block-split inline keeps just its closing edge');
  Check(not Root.Child(0).Child(0).BoxFragments[0].InlineEnd and
    not Root.Child(2).Child(0).BoxFragments[0].InlineStart, '37b split edges are not painted inside a block split');

  Root := LayoutDoc(
    '<div id="root">&#x4E00;&#x301;&#x4E01;</div>',
    '#root { width: 10px; font-size: 20px; }');
  Check(Root.LineCount = 2, '37b wrapping does not split a combining sequence');
  Check(Length(Root.Child(0).TextFragment(0).Text) = 2, '37b base and combining mark stay together');

  Root := LayoutDoc('<div id="root">ab&shy;cd</div>',
    '#root { width: 30px; font-size: 20px; }');
  Check(Root.LineCount = 2, '37b soft hyphen is a discretionary break');
  Check(Root.Child(0).TextFragment(1).Text = '-', '37b taken soft hyphen paints a hyphen');
  CheckNear(Root.LineRect(0).Width, 30, '37b taken hyphen contributes to the line width');
  Root := LayoutDoc('<div id="root">ab&shy;cd</div>',
    '#root { width: 40px; font-size: 20px; }');
  Check((Root.LineCount = 1) and (Root.Child(0).TextFragmentCount = 2),
    '37b unused soft hyphen has no paint fragment');

  Root := LayoutDoc('<div id="root">ab<wbr>cd</div>',
    '#root { width: 25px; font-size: 20px; }');
  Check(Root.LineCount = 2, '37b wbr inserts a zero-width wrapping opportunity');
  CheckNear(Root.LineRect(0).Width, 20, '37b wbr contributes no width');

  Root := LayoutDoc('<div id="root"> a  b &#10;  c</div>',
    '#root { width: 35px; font-size: 20px; white-space: pre; }');
  Check(Root.LineCount = 2, '37b pre wraps only at explicit breaks');
  CheckNear(Root.LineRect(0).Width, 60, '37b pre keeps leading and trailing spaces');
  CheckNear(Root.Child(0).TextFragment(2).Rect.Left, 20, '37b pre keeps indentation on the next line');

  Root := LayoutDoc('<div id="root"> a  b &#10;  c</div>',
    '#root { width: 100px; font-size: 20px; white-space: pre-line; }');
  Check(Root.LineCount = 2, '37b pre-line preserves newlines');
  CheckNear(Root.LineRect(0).Width, 30, '37b pre-line collapses and trims spaces');
  CheckNear(Root.Child(0).TextFragment(2).Rect.Left, 0, '37b pre-line trims indentation');

  Root := LayoutDoc('<div id="root">aa   bb</div>',
    '#root { width: 25px; font-size: 20px; white-space: pre-wrap; }');
  Check(Root.LineCount = 2, '37b pre-wrap wraps after a preserved run of spaces');
  CheckNear(Root.LineRect(0).Width, 20, '37b pre-wrap trailing spaces hang');

  Root := LayoutDoc('<div id="root">a   b</div>',
    '#root { width: 30px; font-size: 20px; white-space: break-spaces; }');
  Check(Root.LineCount = 2, '37b break-spaces can wrap within a run of spaces');
  CheckNear(Root.LineRect(0).Width, 30, '37b break-spaces counts trailing spaces');
  CheckNear(Root.Child(0).TextFragment(1).Rect.Left, 10, '37b break-spaces preserves the next leading space');

  Root := LayoutDoc('<div id="root">a&#9;b</div>',
    '#root { width: 200px; font-size: 20px; white-space: pre; }');
  CheckNear(Root.Child(0).TextFragment(1).Rect.Left, 80, '37b pre tabs advance to the next tab stop');

  Root := LayoutDoc('<div id="root">&#x5D0;&#x5D1; abc &#x5D2;</div>',
    '#root { width: 100px; font-size: 20px; direction: rtl; text-align: start; }');
  CheckNear(Root.LineRect(0).Left, 20, '37b RTL start alignment');
  CheckNear(Root.Child(0).TextFragment(2).Rect.Left, 20, '37b bidi placement reverses RTL runs');
  CheckNear(Root.Child(0).TextFragment(1).Rect.Left, 40, '37b embedded LTR run keeps its visual slot');
  Check(Root.Child(0).TextFragment(2).RightToLeft and (Root.Child(0).TextFragment(2).Offset = 7),
    '37b bidi fragments retain direction and logical offsets');

  Root := LayoutDoc('<div id="root">aa bb cc</div>',
    '#root { width: 55px; font-size: 20px; text-align: justify; }');
  CheckNear(Root.LineRect(0).Width, 55, '37b justification spans the available width');
  CheckNear(Root.Child(0).TextFragment(1).Rect.Left, 35, '37b justification stretches a space');
  CheckNear(Root.LineRect(1).Width, 20, '37b final line is not justified');

  Root := LayoutDoc(
    '<div id="root">aaaa<br>bbbb</div>',
    '#root { display: block; width: 200px; font-size: 20px; line-height: 30px; margin: 0; padding: 0; border: 0; }');
  Check(Root.LineCount = 2, '37b br forces second line');
  CheckNear(Root.LineRect(0).Height, 30, '37b declared line-height');

  Root := LayoutDoc(
    '<div id="root"><main><p>First line<br>Second line</p></main></div>',
    '#root { display: block; width: 800px; margin: 0; line-height: 1.5; }' +
    'main { display: block; width: calc(100% - 335px); box-sizing: border-box; padding: 0 15px; }' +
    'p { display: block; font-size: 20px; margin: 0; }');
  CheckNear(Root.Child(0).Rect.Width, 465, 'mixed calc width uses the containing block');
  CheckNear(Root.Child(0).Child(0).Rect.Width, 435, 'paragraph fills the calculated content width');
  CheckNear(Root.Child(0).Child(0).LineRect(0).Height, 30, 'inherited line-height uses the paragraph font');
  CheckNear(Root.Child(0).Child(0).LineRect(1).Top - Root.Child(0).Child(0).LineRect(0).Top,
    30, 'unitless line-height spaces consecutive lines');

  Root := LayoutDoc(
    '<div id="root"><div></div><div></div></div>',
    '#root { display: flex; width: 600px; }' +
    '#root > div { display: block; flex-grow: 0; flex-shrink: 0; }' +
    '#root > div:first-child { width: clamp(100px, calc(50% - 40px), 300px); }' +
    '#root > div:last-child { width: min(75%, 280px); }');
  CheckNear(Root.Child(0).Rect.Width, 260, 'flex item width resolves mixed percentage math');
  CheckNear(Root.Child(1).Rect.Width, 280, 'flex item width respects min with a percentage');

  // A replaced box aligns its bottom margin edge with the text baseline.
  Root := LayoutDoc(
    '<div id="root">x<img class="i"></div>',
    '#root { display: block; width: 200px; font-size: 20px; margin: 0; padding: 0; border: 0; }' +
    '.i { width: 10px; height: 40px; }');
  CheckNear(Root.LineRect(0).Height, 46, '37b line height includes the descent below the replaced atom');
  CheckNear(Root.Child(0).Rect.Top + Root.Child(0).TextFragment(0).BaselineOffset, 40,
    '37b text baseline at replaced bottom');
  CheckNear(Root.Child(1).Rect.Top, 0, '37b replaced at line top');

  Root := LayoutDoc('<div id="root">x<span class="item">y</span>z</div>',
    '#root { width: 100px; font-size: 20px; } .item { display:inline-block; padding: 4px 2px; }');
  Check(Root.LineCount = 1, '37b inline-block stays in the inline run');
  CheckNear(Root.Child(1).Child(0).TextFragment(0).Rect.Left, 12, '37b inline-block shrink wraps and lays out its child');
  CheckNear(Root.Child(2).TextFragment(0).Rect.Left, 24, '37b following text starts after the inline-block');
  CheckNear(Root.Child(0).TextFragment(0).Rect.Top, Root.Child(1).Child(0).TextFragment(0).Rect.Top,
    '37b inline-block participates with its in-flow text baseline');

  Root := LayoutDoc('<div id="root">x<img class="short"><img class="tall"></div>',
    '#root { font-size: 20px; } .short { width: 10px; height: 10px; vertical-align: bottom; }' +
    '.tall { width: 10px; height: 50px; vertical-align: top; }');
  CheckNear(Root.LineRect(0).Height, 50, '37b top- and bottom-aligned boxes determine the line height');
  CheckNear(Root.Child(1).Rect.Top, 40, '37b vertical-align bottom uses the line bottom');
  CheckNear(Root.Child(2).Rect.Top, 0, '37b vertical-align top uses the line top');

  // ---- 37.c replaced intrinsic size + attrs + CSS override ----
  Png20x10 := PngDataUri(20, 10);
  Root := LayoutDoc(
    '<div id="root"><img class="i" src="' + Png20x10 + '"></div>',
    '#root { display: block; margin: 0; padding: 0; border: 0; } .i { display: block; }');
  CheckNear(Root.Child(0).Rect.Width, 20, '37c intrinsic PNG width');
  CheckNear(Root.Child(0).Rect.Height, 10, '37c intrinsic PNG height');

  Root := LayoutDoc(
    '<div id="root"><img class="i" width="40" src="' + Png20x10 + '"></div>',
    '#root { display: block; margin: 0; padding: 0; border: 0; } .i { display: block; }');
  CheckNear(Root.Child(0).Rect.Width, 40, '37c width attr wins over intrinsic');
  CheckNear(Root.Child(0).Rect.Height, 20, '37c height follows aspect ratio');

  Root := LayoutDoc(
    '<div id="root"><img class="i" width="40" src="' + Png20x10 + '"></div>',
    '#root { display: block; margin: 0; padding: 0; border: 0; } .i { display: block; width: 60px; }');
  CheckNear(Root.Child(0).Rect.Width, 60, '37c CSS width wins over attr');
  CheckNear(Root.Child(0).Rect.Height, 30, '37c CSS width keeps ratio');

  // ---- 37.d list counters ----
  Root := LayoutDoc(
    '<div id="root"><ol start="3"><li class="li">a</li><li class="li">b</li></ol></div>',
    '#root { display: block; } .li { display: list-item; } ol { list-style-type: decimal; }');
  Found := nil;
  CollectByKind(Root, gpBoxMarker, Found);
  Check((Length(Found) = 2) and (Found[0].Text = '3') and (Found[1].Text = '4'), '37d ol start=3 with decimal type');

  Root := LayoutDoc(
    '<div id="root"><ol><li class="li">a</li><li class="li" value="10">b</li><li class="li">c</li></ol></div>',
    '#root { display: block; } .li { display: list-item; } ol { list-style-type: decimal; }');
  Found := nil;
  CollectByKind(Root, gpBoxMarker, Found);
  Check((Length(Found) = 3) and (Found[0].Text = '1') and (Found[1].Text = '10') and (Found[2].Text = '11'), '37d li value resets counter');

  Root := LayoutDoc(
    '<div id="root"><ol reversed><li class="li">a</li><li class="li">b</li><li class="li">c</li></ol></div>',
    '#root { display: block; } .li { display: list-item; } ol { list-style-type: decimal; }');
  Found := nil;
  CollectByKind(Root, gpBoxMarker, Found);
  Check((Length(Found) = 3) and (Found[0].Text = '3') and (Found[1].Text = '2') and (Found[2].Text = '1'), '37d reversed counts down from item count');

  Root := LayoutDoc(
    '<div id="root"><ol class="alpha"><li class="li">a</li><li class="li">b</li></ol><ol class="roman"><li class="li">a</li><li class="li">b</li><li class="li">c</li><li class="li">d</li></ol></div>',
    '#root { display: block; } .li { display: list-item; } .alpha { list-style-type: lower-alpha; } .roman { list-style-type: upper-roman; }');
  Found := nil;
  CollectByKind(Root, gpBoxMarker, Found);
  Check((Length(Found) = 6) and (Found[0].Text = 'a') and (Found[1].Text = 'b') and (Found[2].Text = 'I') and (Found[5].Text = 'IV'), '37d alpha and roman marker formats');

  // ---- 37.e floats, clear, BFC ----
  Root := LayoutDoc(
    '<div id="root"><div class="f"></div><div class="b"></div></div>',
    '#root { display: block; width: 400px; margin: 0; padding: 0; border: 0; }' +
    '.f { display: block; float: left; width: 100px; height: 50px; margin: 0; padding: 0; border: 0; }' +
    '.b { display: block; height: 10px; margin: 0; padding: 0; border: 0; }');
  CheckNear(Root.Child(0).Rect.Left, 0, '37e left float at content left');
  CheckNear(Root.Child(1).Rect.Left, 0, '37e following block keeps its normal origin');
  CheckNear(Root.Child(1).Rect.Width, 400, '37e following block keeps its normal width');
  CheckNear(Root.Rect.Height, 10, '37e non-BFC container ignores float height');

  Root := LayoutDoc(
    '<div id="root"><div class="f"></div><div class="b"></div></div>',
    '#root { display: block; width: 400px; overflow: hidden; margin: 0; padding: 0; border: 0; }' +
    '.f { display: block; float: left; width: 100px; height: 50px; margin: 0; padding: 0; border: 0; }' +
    '.b { display: block; height: 10px; margin: 0; padding: 0; border: 0; }');
  CheckNear(Root.Rect.Height, 50, '37e BFC container includes float height');

  Root := LayoutDoc(
    '<div id="root"><div class="f"></div><div class="b"></div></div>',
    '#root { display: block; width: 400px; margin: 0; padding: 0; border: 0; }' +
    '.f { display: block; float: right; width: 100px; height: 50px; margin: 0; padding: 0; border: 0; }' +
    '.b { display: block; height: 10px; clear: right; margin: 0; padding: 0; border: 0; }');
  CheckNear(Root.Child(0).Rect.Left, 300, '37e right float at content right');
  CheckNear(Root.Child(1).Rect.Top, 50, '37e clear:right pushes below float');

  Root := LayoutDoc(
    '<div id="root"><div class="f"></div>aaaa bbbb cccc dddd eeee ffff gggg hhhh</div>',
    '#root { display: block; width: 400px; font-size: 20px; margin: 0; padding: 0; border: 0; }' +
    '.f { display: block; float: left; width: 100px; height: 50px; margin: 0; padding: 0; border: 0; }');
  // The anonymous text block shares the root's exclusions.
  Check(Root.ChildCount = 2, '37e float + anonymous text block');
  Check(Root.Child(1).LineCount >= 2, '37e inline text beside float wraps');
  CheckNear(Root.Child(1).LineRect(0).Left, 100, '37e first line narrowed by float band');
  CheckNear(Root.Child(1).LineRect(1).Left, 100, '37e second line still beside float');

  Root := LayoutDoc(
    '<div id="root"><div class="a"></div><div class="b"></div><div class="r"></div>' +
    '<div class="d"></div><div class="later"></div></div>',
    '#root { width: 200px; display: flow-root; } div { margin: 0; }' +
    '.a,.b,.d,.later { float: left; } .a { width: 60px; height: 30px; }' +
    '.b { width: 50px; height: 70px; } .r { float: right; width: 40px; height: 50px; }' +
    '.d { width: 85px; height: 20px; } .later { width: 20px; height: 10px; }');
  CheckNear(Root.Child(1).Rect.Left, 60, '37e same-side floats sit side by side');
  CheckNear(Root.Child(2).Rect.Left, 160, '37e opposing float uses the right edge');
  CheckNear(Root.Child(3).Rect.Top, 50, '37e float drops to the first band it fits');
  CheckNear(Root.Child(3).Rect.Left, 110, '37e lower float still clears the tall left float horizontally');
  CheckNear(Root.Child(4).Rect.Top, 70, '37e later float cannot rise above a previous float');
  CheckNear(Root.Rect.Height, 80, '37e flow-root includes the deepest float');

  Root := LayoutDoc(
    '<div id="root"><div class="a">aaaa bbbb</div><div class="b">aa</div><div class="c"></div></div>',
    '#root { width: 65px; display: flow-root; font-size: 20px; line-height: 20px; direction: rtl; }' +
    '.a,.b,.c { float: inline-start; margin-left: auto; margin-right: auto; }' +
    '.b { clear: inline-start; } .c { width: 10px; height: 10px; }');
  CheckNear(Root.Child(0).Rect.Width, 65, '37e shrink-to-fit uses available width between intrinsic bounds');
  Check(Root.Child(0).LineCount = 2, '37e auto float wraps its contents');
  CheckNear(Root.Child(1).Rect.Width, 20, '37e shrink-to-fit is capped at max-content');
  CheckNear(Root.Child(1).Rect.Left, 45, '37e inline-start in RTL floats right');
  CheckNear(Root.Child(1).Rect.Top, 40, '37e a logical clear also applies to floats');
  CheckNear(Root.Child(2).Rect.Left, 35, '37e right floats pack against their predecessors');

  Root := LayoutDoc(
    '<div id="root"><div class="word">aaaa</div><img class="img" src="' + Png20x10 + '"></div>',
    '#root { display: block; width: 30px; font-size: 20px; } .word,.img { float: left; }');
  CheckNear(Root.Child(0).Rect.Width, 40, '37e unbreakable float content keeps its min-content width');
  CheckNear(Root.Child(1).Rect.Width, 20, '37e floated image retains its intrinsic width');
  CheckNear(Root.Child(1).Rect.Height, 10, '37e floated image retains its intrinsic height');

  Root := LayoutDoc(
    '<div id="root"><div class="short"></div><div class="tall"></div><section><div>' +
    'aa<br>bb<br>cc<br>dd</div></section></div>',
    '#root { width: 180px; font-size: 20px; line-height: 20px; } section,div { display: block; }' +
    '.short { float: left; width: 40px; height: 20px; } .tall { float: left; width: 30px; height: 40px; }' +
    'section { width: 50%; }');
  CheckNear(Root.Child(2).Rect.Width, 90, '37e descendant percentage width keeps full containing basis');
  CheckNear(Root.Child(2).Child(0).LineRect(0).Left, 70, '37e exclusions reach nested lines');
  CheckNear(Root.Child(2).Child(0).LineRect(1).Left, 70, '37e staggered bands retain the tall adjacent float');
  CheckNear(Root.Child(2).Child(0).LineRect(2).Left, 0, '37e line returns to full width below the floats');

  Root := LayoutDoc(
    '<div id="root"><div class="left"></div><div class="right"></div><div class="text">aa<br>bb<br>cc</div></div>',
    '#root, .text { display: block; } #root { width: 160px; font-size: 20px; line-height: 20px; }' +
    '.left { float: left; width: 100px; height: 40px; } .right { float: right; width: 140px; height: 40px; }');
  CheckNear(Root.Child(1).Rect.Top, 40, '37e opposing float starts in a lower band');
  CheckNear(Root.Child(2).LineRect(0).Top, 0, '37e lower float does not constrain lines above it');
  CheckNear(Root.Child(2).LineRect(1).Left, 100, '37e line ending at next band still uses the earlier band');
  CheckNear(Root.Child(2).LineRect(2).Left, 0, '37e line at new band fits beside the right float');

  Root := LayoutDoc(
    '<div id="root"><section><div class="f"></div></section><div class="clip">aa</div>' +
    '<div class="bfc"><div class="inner"></div>bb</div><div class="clear"></div><div class="end"></div></div>',
    '#root { width: 160px; display: flow-root; font-size: 20px; line-height: 20px; }' +
    'section, div { display: block; }' +
    '.f { float: left; width: 70px; height: 65px; }' +
    '.clip { overflow: clip; } .bfc { overflow: hidden; width: 90px; }' +
    '.inner { float: right; width: 30px; height: 25px; }' +
    '.clear { clear: left; } .end { height: 10px; }');
  CheckNear(Root.Child(0).Rect.Height, 0, '37e ordinary descendant does not contain its float');
  CheckNear(Root.Child(1).Rect.Left, 0, '37e overflow:clip alone does not create a BFC');
  CheckNear(Root.Child(1).LineRect(0).Left, 70, '37e descendant float constrains the next sibling lines');
  CheckNear(Root.Child(2).Rect.Left, 70, '37e independent formatting context avoids the outer float');
  CheckNear(Root.Child(2).Rect.Height, 25, '37e independent formatting context contains only its own floats');
  CheckNear(Root.Child(3).Rect.Top, 65, '37e empty clearing block clears a descendant float');
  CheckNear(Root.Child(4).Rect.Top, 65, '37e clearance advances subsequent flow');

  Root := LayoutDoc(
    '<div id="root"><div class="f"></div><div class="bfc">aa</div></div>',
    '#root { display: block; width: 160px; } .f { float: left; width: 70px; height: 40px; }' +
    '.bfc { display: flow-root; width: 75%; }');
  CheckNear(Root.Child(1).Rect.Top, 40, '37e too-wide formatting context drops below the float');
  CheckNear(Root.Child(1).Rect.Width, 120, '37e avoiding float does not change percentage basis');

  Root := LayoutDoc(
    '<div id="root"><div class="f"></div><div class="bfc"><div class="kid"></div></div></div>',
    '#root { display: block; width: 180px; } .f { float: left; width: 50px; height: 45px; }' +
    '.bfc { display: flow-root; width: 110px; margin-left: 60px; }' +
    '.kid { display: block; height: 10px; margin: 10px 0 7px; clear: left; }');
  CheckNear(Root.Child(1).Rect.Left, 60, '37e a BFC margin can overlap a float beside its border box');
  CheckNear(Root.Child(1).Child(0).Rect.Top, 10, '37e BFC stops clearance and top-margin collapse through it');
  CheckNear(Root.Child(1).Rect.Height, 27, '37e BFC stops bottom-margin collapse through it');

  Root := LayoutDoc(
    '<div id="root"><div class="f"></div><div class="b">aaaaa</div></div>',
    '#root, .b { display: block; } #root { width: 100px; font-size: 20px; }' +
    '.f { float: right; position: relative; top: 20px; width: 40px; height: 15px;' +
    ' margin: 5px 10px; padding: 5px; border: 2px solid; }');
  CheckNear(Root.Child(1).LineRect(0).Top, 39, '37e unbreakable line skips to the unshifted float margin bottom');
  CheckNear(Root.Child(1).LineRect(0).Left, 0, '37e line below right float has full space');

  Root := LayoutDoc(
    '<div id="root"><div class="l"></div><div class="r"></div><div class="clear"></div></div>',
    '#root { display: block; width: 100px; } .l { float: left; width: 30px; height: 15px; }' +
    '.r { float: right; width: 30px; height: 35px; }' +
    '.clear { display: block; clear: left; height: 10px; border-top: 2px solid; }', 10, -50);
  CheckNear(Root.Child(2).Rect.Top, -33, '37e clearance uses the left margin bottom even at negative Y');
  CheckNear(Root.Child(2).Rect.Left, 10, '37e right float does not shift the clearing block itself');

  for var BuiltBox in GBoxes do
    BuiltBox.Free;
  GBoxes := nil;

  Writeln('GpLayout37Tests PASS');
end.
