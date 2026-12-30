{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpLayout36Tests;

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

function BuildRootBox(const AElement: TGpElement; const ASheets: TArray<TGpCssStyleSheet>): TGpBox;
var
  Styled: TGpStyledTree;
  N: Integer;
begin
  Styled := TGpStyledTree.BuildDefault(AElement, ASheets);
  try
    Result := TGpBox.BuildRootFrom(Styled);
  finally
    Styled.Free;
  end;
  N := Length(GBoxes);
  SetLength(GBoxes, N + 1);
  GBoxes[N] := Result;
end;

function BoxFromHtml(const AHtml, ACss: string): TGpBox;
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

function FindBoxByKind(const ABox: TGpBox; const AKind: TGpBoxKind): TGpBox;
var
  I: Integer;
begin
  Result := nil;
  if ABox.Kind = AKind then
    Exit(ABox);
  for I := 0 to ABox.ChildCount - 1 do
  begin
    Result := FindBoxByKind(ABox.Child(I), AKind);
    if Result <> nil then
      Exit;
  end;
end;

var
  Root, Found: TGpBox;
  Doc: TGpDocument;
  Sheet: TGpCssStyleSheet;
  Sheets: TArray<TGpCssStyleSheet>;
  Styled: TGpStyledTree;
  Pool: TGpPool<TGpBox>;
  PoolCreated: Integer;
  Pooled1, Pooled2: TGpBox;

begin
  ReportMemoryLeaksOnShutdown := True;

  Doc := TGpDocument.Parse('<div id=host style="display:flex">' +
    '<template shadowrootmode=closed><div id=before></div>' +
    '<slot name=shown style="font-size:25px"><b id=suppressed>fallback</b></slot>' +
    '<slot name=missing><b id=fallback>visible</b></slot></template>' +
    '<span id=hidden>hidden</span><span id=shown slot=shown>shown</span></div>');
  try
    var Host := Doc.GetElementById('host');
    Styled := TGpStyledTree.BuildDefault(Host, [TGpCss.UAStyleSheet]);
    try
      Root := TGpBox.BuildFrom(Styled);
      try
        Check(Root.ChildCount = 3, 'shadow flex has three composed children');
        Check(Root.Child(0).Element.Id = 'before', 'shadow child renders first');
        Check(Root.Child(1).SourceNode = Doc.GetElementById('shown'), 'slot distributes the original DOM node');
        Check(Root.Child(1).Style.GetPropertyValue('font-size') = '25px', 'assigned node inherits from slot');
        Check(Root.Child(2).Element.Id = 'fallback', 'empty slot renders fallback');
      finally
        Root.Free;
      end;
    finally
      Styled.Free;
    end;
  finally
    Doc.Free;
  end;

  // ---- 36.a: anonymous block wrapping + whitespace-only handling ----
  Root := BoxFromHtml(
    '<div id="root"><div class="b">block</div>   <span>inline</span> tail <div class="b">block2</div>   </div>',
    '#root { display: block; } .b { display: block; } span { display: inline; }');
  Check(Root.ChildCount = 3, '36a mixed container: block, anon, block');
  Check(Root.Child(0).Kind = gpBoxBlock, '36a first block');
  Check(Root.Child(1).Kind = gpBoxAnonymousBlock, '36a inline run wrapped anonymous');
  Check(Root.Child(1).Element = nil, '36a anonymous has no element');
  Check(Root.Child(1).ChildCount = 2, '36a anon holds span + text');
  Check(Root.Child(1).Child(0).Kind = gpBoxInline, '36a anon first is span');
  Check(Root.Child(1).Child(1).Kind = gpBoxInlineText, '36a anon second is text');
  Check(Root.Child(1).Child(1).Text = ' tail ', '36a text content preserved');
  Check(Root.Child(2).Kind = gpBoxBlock, '36a second block (whitespace-only runs dropped)');

  // ---- 36.a: inline splitting around block children ----
  Root := BoxFromHtml(
    '<div id="root"><span>before<div class="b">mid</div>after</span></div>',
    '#root { display: block; } .b { display: block; } span { display: inline; }');
  // split fragments are inline children of a mixed block container, so
  // each is wrapped in an anonymous block box (CSS2.1 9.2.1.1 + 9.2.1.2)
  Check(Root.ChildCount = 3, '36a split into anon, block, anon');
  Check(Root.Child(0).Kind = gpBoxAnonymousBlock, '36a leading fragment wrapped');
  Check(Root.Child(0).Child(0).Kind = gpBoxInline, '36a leading inline clone');
  Check(Root.Child(0).Child(0).ChildCount = 1, '36a leading clone holds before text');
  Check(Root.Child(0).Child(0).Child(0).Text = 'before', '36a before text');
  Check(Root.Child(1).Kind = gpBoxBlock, '36a split block in middle');
  Check(Root.Child(2).Kind = gpBoxAnonymousBlock, '36a trailing fragment wrapped');
  Check(Root.Child(2).Child(0).Kind = gpBoxInline, '36a trailing inline clone');
  Check(Root.Child(2).Child(0).Child(0).Text = 'after', '36a after text');
  Check((Root.Child(0).Child(0).Element <> nil) and (Root.Child(0).Child(0).Element = Root.Child(2).Child(0).Element) and (Root.Child(0).Child(0).Element <> Root.Element), '36a clones keep originating element');

  // ---- 36.a: pure inline container is not wrapped ----
  Root := BoxFromHtml(
    '<div id="root"><span>a</span> <span>b</span></div>',
    '#root { display: block; } span { display: inline; }');
  Check(Root.ChildCount = 3, '36a pure inline: span, ws text, span');
  Check(Root.Child(1).Kind = gpBoxInlineText, '36a whitespace text retained in IFC');
  Check(Root.Child(1).Text = ' ', '36a whitespace text content');

  // ---- 36.b: display/kind mapping incl. table, replaced, float, abs/fixed ----
  Root := BoxFromHtml(
    '<div id="root">' +
    '<div class="tbl"><div class="row"><div class="cell">c</div></div></div>' +
    '<ul><li class="li">one</li><li class="li num">two</li></ul>' +
    '<img src="x">' +
    '<div class="f"></div><div class="abs"></div><div class="fix"></div>' +
    '</div>',
    '#root { display: block; }' +
    '.tbl { display: table; } .row { display: table-row; } .cell { display: table-cell; }' +
    '.li { display: list-item; } .num { list-style-type: decimal; }' +
    '.f { display: block; float: left; } .abs { position: absolute; } .fix { position: fixed; }');
  Found := FindBoxByKind(Root, gpBoxTableWrapper);
  Check(Found <> nil, '36b table wrapper kind');
  Check((Found.TableGrid <> nil) and (Found.TableGrid.ChildCount >= 1) and
    (Found.TableGrid.Child(0).Kind = gpBoxTableRow), '36b table row kind');
  Check((Found.TableGrid.Child(0).ChildCount >= 1) and
    (Found.TableGrid.Child(0).Child(0).Kind = gpBoxTableCell), '36b table cell kind');
  Check(FindBoxByKind(Root, gpBoxReplaced) <> nil, '36b replaced img kind');
  Check(FindBoxByKind(Root, gpBoxFloat) <> nil, '36b float kind');
  Check(FindBoxByKind(Root, gpBoxAbsolute) <> nil, '36b absolute kind');
  Check(FindBoxByKind(Root, gpBoxFixed) <> nil, '36b fixed kind');
  Found := FindBoxByKind(Root, gpBoxListItem);
  Check(Found <> nil, '36b list-item kind');
  Check((Found.ChildCount >= 2) and (Found.Child(0).Kind = gpBoxMarker), '36b marker is first child');
  Check(Found.Child(0).Text = Char(8226), '36b disc marker bullet');

  // decimal marker numbers list items (staged sibling counting)
  Root := BoxFromHtml(
    '<div id="root"><ul><li class="li">one</li><li class="li num">two</li></ul></div>',
    '#root { display: block; } .li { display: list-item; } .num { list-style-type: decimal; }');
  Found := FindBoxByKind(Root, gpBoxListItem);
  Check((Found.ChildCount >= 1) and (Found.Child(0).Kind = gpBoxMarker) and (Found.Child(0).Text = Char(8226)), '36b first marker disc bullet');
  var Lis: TArray<TGpBox> := nil;
  CollectByKind(Root, gpBoxListItem, Lis);
  Check(Length(Lis) = 2, '36b two list items collected');
  Check(Lis[1].Child(0).Text = '2', '36b decimal marker counts siblings');

  // ---- 36.b: generated content ::before/::after ----
  Root := BoxFromHtml(
    '<div id="root"><p class="a">x</p><p class="b">y</p><p class="d" data-x="!">z</p></div>',
    '#root { display: block; } p { display: block; }' +
    '.a::before { content: "["; } .a::after { content: "]"; }' +
    '.b::before { content: none; }' +
    '.d::after { content: attr(data-x); }');
  Check(Root.Child(0).ChildCount = 3, '36b p.a has before, text, after');
  Check(Root.Child(0).Child(0).Text = '[', '36b ::before text');
  Check(Root.Child(0).Child(2).Text = ']', '36b ::after text');
  Check(Root.Child(1).ChildCount = 1, '36b content:none generates no box');
  Check(Root.Child(2).Child(Root.Child(2).ChildCount - 1).Text = '!', '36b attr() content');

  // block-level generated content participates in fix-up
  Root := BoxFromHtml(
    '<div id="root"><p class="c">x</p></div>',
    '#root { display: block; } p { display: block; } .c::before { content: "B"; display: block; }');
  Check(Root.Child(0).ChildCount = 2, '36b block pseudo + anon text');
  Check((Root.Child(0).Child(0).Kind = gpBoxBlock) and (Root.Child(0).Child(0).Text = 'B'), '36b block ::before box');
  Check(Root.Child(0).Child(1).Kind = gpBoxAnonymousBlock, '36b text wrapped after block pseudo');

  // ---- 36.b: root kind ----
  Doc := TGpDocument.Parse('<div id="root"><p>x</p></div>');
  Sheet := TGpCss.ParseStyleSheet('#root { display: block; } p { display: block; }');
  Sheets := TArray<TGpCssStyleSheet>.Create(Sheet);
  try
    var RootBox := BuildRootBox(Doc.QuerySelector('#root'), Sheets);
    Check(RootBox.Kind = gpBoxRoot, '36b BuildRootFrom retags block root');
  finally
    Sheet.Free;
    Doc.Free;
  end;
  Root := BoxFromHtml('<div id="root"></div>', '#root { display: flex; }');
  Check(Root.Kind = gpBoxFlex, '36b flex root keeps flex kind via BuildFrom');

  // ---- 36.c: pooled box allocation with reuse ----
  Pool := TGpPool<TGpBox>.Create;
  Doc := TGpDocument.Parse('<div id="root"><div class="a">x</div><span class="gone">y</span><p>z</p></div>');
  Sheet := TGpCss.ParseStyleSheet('#root { display: block; } .a { display: block; } .gone { display: none; }');
  Sheets := TArray<TGpCssStyleSheet>.Create(Sheet);
  try
    Styled := TGpStyledTree.BuildDefault(Doc.QuerySelector('#root'), Sheets);
    try
      Pooled1 := TGpBox.BuildFromPooled(Styled, Pool);
      Check(Pooled1.ChildCount = 2, '36c pooled tree structure (none pruned)');
      PoolCreated := Pool.Count;
      Check(PoolCreated > 0, '36c pool created boxes');
      TGpBox.ReleaseToPool(Pooled1, Pool);
      Check(Pool.InUse = 0, '36c all boxes returned to pool');
      Pooled2 := TGpBox.BuildFromPooled(Styled, Pool);
      Check(Pooled2.ChildCount = 2, '36c rebuilt tree structure');
      Check(Pool.Count = PoolCreated, '36c rebuild reuses pooled boxes');
      TGpBox.ReleaseToPool(Pooled2, Pool);
      Check(Pool.InUse = 0, '36c second tree returned');
    finally
      Styled.Free;
    end;
  finally
    Sheet.Free;
    Doc.Free;
    Pool.Free;
  end;

  for var BuiltBox in GBoxes do
    BuiltBox.Free;
  GBoxes := nil;

  Writeln('GpLayout36Tests PASS');
end.
