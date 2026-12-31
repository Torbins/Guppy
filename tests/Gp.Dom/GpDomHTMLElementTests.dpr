{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpDomHTMLElementTests;

// PLAN step 26: element factory by tag name, reflected attributes
// (id/className/hidden/title/lang/dir + href/src/value/checked/disabled on
// the tag-specific interfaces), document.title/head/body/documentElement,
// readyState, URL/baseURI.

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

uses
  System.SysUtils,
  Gp.Base in '..\..\src\Gp.Base\Gp.Base.pas',
  Gp.Types in '..\..\src\Gp.Base\Gp.Types.pas',
  Gp.Utf8 in '..\..\src\Gp.Base\Gp.Utf8.pas',
  Gp.Utf16 in '..\..\src\Gp.Base\Gp.Utf16.pas',
  Gp.TextEncoding in '..\..\src\Gp.Base\Gp.TextEncoding.pas',
  Gp.Idna in '..\..\src\Gp.Base\Gp.Idna.pas',
  Gp.IdnaTables in '..\..\src\Gp.Base\Gp.IdnaTables.pas',
  Gp.Punycode in '..\..\src\Gp.Base\Gp.Punycode.pas',
  Gp.Unicode in '..\..\src\Gp.Base\Gp.Unicode.pas',
  Gp.UnicodeTables in '..\..\src\Gp.Base\Gp.UnicodeTables.pas',
  Gp.Url in '..\..\src\Gp.Url\Gp.Url.pas',
  Gp.Events in '..\..\src\Gp.Events\Gp.Events.pas',
  Gp.Css in '..\..\src\Gp.Css\Gp.Css.pas',
  Gp.Cssom in '..\..\src\Gp.Css\Gp.Cssom.pas',
  Gp.CssTypedOM in '..\..\src\Gp.Css\Gp.CssTypedOM.pas',
  Gp.Task in '..\..\src\Gp.Base\Gp.Task.pas',
  Gp.Color in '..\..\src\Gp.Base\Gp.Color.pas',
  Gp.Html.Tokenizer in '..\..\src\Gp.Html\Gp.Html.Tokenizer.pas',
  Gp.Collections in '..\..\src\Gp.Base\Gp.Collections.pas',
  Gp.Html.Entities in '..\..\src\Gp.Html\Gp.Html.Entities.pas',
  Gp.Html.TreeBuilder in '..\..\src\Gp.Html\Gp.Html.TreeBuilder.pas',
  Gp.Dom in '..\..\src\Gp.Dom\Gp.Dom.pas',
  Gp.Geometry in '..\..\src\Gp.Layout\Gp.Geometry.pas',
  Gp.EventLoop in '..\..\src\Gp.Base\Gp.EventLoop.pas',
  Gp.Style in '..\..\src\Gp.Style\Gp.Style.pas',
  Gp.Dom.Markup in '..\..\src\Gp.Dom\Gp.Dom.Markup.pas',
  Gp.Dom.HtmlElements in '..\..\src\Gp.Dom\Gp.Dom.HtmlElements.pas';

procedure Check(Condition: Boolean; const Name: string);
begin
  if not Condition then
  begin
    Writeln('FAIL ', Name);
    Halt(1);
  end;
end;

// 64.b helpers: GetRows/GetCells collections are caller-owned.
function RowCount(ARows: TGpHTMLCollection): Integer;
begin
  try
    Result := ARows.Length;
  finally
    ARows.Free;
  end;
end;

function CellCount(ACells: TGpHTMLCollection): Integer;
begin
  try
    Result := ACells.Length;
  finally
    ACells.Free;
  end;
end;

function CellAt(ACells: TGpHTMLCollection; AIndex: Integer): TGpElement;
begin
  try
    Result := ACells[AIndex];
  finally
    ACells.Free;
  end;
end;

const
  Tags: array[0..57] of string = (
    'area', 'audio', 'base', 'body', 'br', 'canvas', 'caption', 'col', 'data', 'datalist', 'del',
    'details', 'dialog', 'dir', 'dl', 'embed', 'fieldset', 'font', 'form', 'frame', 'frameset',
    'h1', 'head', 'hr', 'html', 'iframe', 'ins', 'label', 'legend', 'li', 'link', 'map',
    'marquee', 'menu', 'meta', 'meter', 'object', 'ol', 'optgroup', 'output', 'param',
    'picture', 'pre', 'progress', 'q', 'script', 'selectedcontent', 'slot', 'source', 'span',
    'style', 'table', 'tbody', 'td', 'time', 'title', 'track', 'video');
  Classes26: array[0..57] of string = (
    'TGpHTMLAreaElement', 'TGpHTMLAudioElement', 'TGpHTMLBaseElement', 'TGpHTMLBodyElement',
    'TGpHTMLBRElement', 'TGpHTMLCanvasElement', 'TGpHTMLTableCaptionElement',
    'TGpHTMLTableColElement', 'TGpHTMLDataElement', 'TGpHTMLDataListElement',
    'TGpHTMLModElement', 'TGpHTMLDetailsElement', 'TGpHTMLDialogElement',
    'TGpHTMLDirectoryElement', 'TGpHTMLDListElement', 'TGpHTMLEmbedElement',
    'TGpHTMLFieldSetElement', 'TGpHTMLFontElement', 'TGpHTMLFormElement',
    'TGpHTMLFrameElement', 'TGpHTMLFrameSetElement', 'TGpHTMLHeadingElement',
    'TGpHTMLHeadElement', 'TGpHTMLHRElement', 'TGpHTMLHtmlElement',
    'TGpHTMLIFrameElement', 'TGpHTMLModElement', 'TGpHTMLLabelElement',
    'TGpHTMLLegendElement', 'TGpHTMLLIElement', 'TGpHTMLLinkElement',
    'TGpHTMLMapElement', 'TGpHTMLMarqueeElement', 'TGpHTMLMenuElement',
    'TGpHTMLMetaElement', 'TGpHTMLMeterElement', 'TGpHTMLObjectElement',
    'TGpHTMLOListElement', 'TGpHTMLOptGroupElement', 'TGpHTMLOutputElement',
    'TGpHTMLParamElement', 'TGpHTMLPictureElement', 'TGpHTMLPreElement',
    'TGpHTMLProgressElement', 'TGpHTMLQuoteElement', 'TGpHTMLScriptElement',
    'TGpHTMLSelectedContentElement', 'TGpHTMLSlotElement', 'TGpHTMLSourceElement',
    'TGpHTMLSpanElement', 'TGpHTMLStyleElement', 'TGpHTMLTableElement',
    'TGpHTMLTableSectionElement', 'TGpHTMLTableCellElement', 'TGpHTMLTimeElement',
    'TGpHTMLTitleElement', 'TGpHTMLTrackElement', 'TGpHTMLVideoElement');

var
  Doc: TGpDocument;
  El: TGpElement;

begin
  ReportMemoryLeaksOnShutdown := True;

  // ---- 26.b factory by tag name ----
  Doc := TGpDocument.Create;
  try
    var F1 := Doc.CreateElement('template');
    Check(F1 is TGpTemplateElement, 'factory template');
    F1.Free;
    var F2 := Doc.CreateElement('input');
    Check(F2 is TGpHTMLInputElement, 'factory input');
    F2.Free;
    var F3 := Doc.CreateElement('a');
    Check(F3 is TGpHTMLAnchorElement, 'factory anchor');
    F3.Free;
    var F4 := Doc.CreateElement('img');
    Check(F4 is TGpHTMLImageElement, 'factory img');
    F4.Free;
    var F5 := Doc.CreateElement('button');
    Check(F5 is TGpHTMLButtonElement, 'factory button');
    F5.Free;
    var F6 := Doc.CreateElement('textarea');
    Check(F6 is TGpHTMLTextAreaElement, 'factory textarea');
    F6.Free;
    var F7 := Doc.CreateElement('select');
    Check(F7 is TGpHTMLSelectElement, 'factory select');
    F7.Free;
    var F8 := Doc.CreateElement('option');
    Check(F8 is TGpHTMLOptionElement, 'factory option');
    F8.Free;
    var F9 := Doc.CreateElement('div');
    Check(F9.ClassName = 'TGpHTMLDivElement', 'factory div dispatched');
    F9.Free;
    var F10 := Doc.CreateElement('INPUT');
    Check(F10.ClassName = 'TGpHTMLInputElement', 'factory case-insensitive tag');
    F10.Free;
    El := Doc.CreateElementNS('http://www.w3.org/2000/svg', 'input');
    Check(El is TGpSvgElement, 'factory SVG input uses the SVG interface');
    El.Free;
    El := Doc.CreateElementNS('http://www.w3.org/1999/xhtml', 'input');
    Check(El.ClassName = 'TGpHTMLInputElement', 'factory xhtml input dispatched');
    El.Free;
    // template from the factory routes innerHTML to Content
    var Tpl := TGpTemplateElement(Doc.CreateElement('template'));
    Tpl.InnerHTML := '<b>x</b>';
    Check(Tpl.Content.ChildCount = 1, 'factory template content');
    Check(Tpl.OuterHTML = '<template><b>x</b></template>', 'factory template serialization');
    Tpl.Free;
  finally Doc.Free; end;

  // parser-created elements dispatch too; clone preserves the class and
  // resets dirty form state to the attributes
  Doc := TGpDocument.Parse('<body><input id=i value="attr"><a id=a href="/x">l</a></body>');
  try
    Check(Doc.GetElementById('i') is TGpHTMLInputElement, 'parsed input class');
    Check(Doc.GetElementById('a') is TGpHTMLAnchorElement, 'parsed anchor class');
    var Input := TGpHTMLInputElement(Doc.GetElementById('i'));
    Input.Value := 'dirty';
    var Cloned := Input.Clone(False);
    try
      Check(Cloned is TGpHTMLInputElement, 'clone input class');
      Check(TGpHTMLInputElement(Cloned).Value = 'attr', 'clone resets dirty value');
    finally Cloned.Free; end;
  finally Doc.Free; end;

  // ---- 26.b reflected global attributes ----
  Doc := TGpDocument.Parse('<body><div id=d></div></body>');
  try
    El := Doc.GetElementById('d');
    Check(El.Id = 'd', 'id get');
    El.Id := 'renamed';
    Check(El.GetAttributeOrDefault('id', '') = 'renamed', 'id set reflects');
    Check(Doc.GetElementById('renamed') = El, 'id set findable');
    El.ClassNameAttr := 'x y';
    Check(El.GetAttributeOrDefault('class', '') = 'x y', 'className set reflects');
    Check(not El.Hidden, 'hidden default false');
    El.Hidden := True;
    Check(El.HasAttribute('hidden'), 'hidden set');
    El.Hidden := False;
    Check(not El.HasAttribute('hidden'), 'hidden cleared');
    El.Title := 'tip';
    Check(El.GetAttributeOrDefault('title', '') = 'tip', 'title reflects');
    El.Lang := 'en';
    Check(El.Lang = 'en', 'lang reflects');
    El.Dir := 'RTL';
    Check(El.GetAttributeOrDefault('dir', '') = 'RTL', 'dir raw stored');
    Check(El.Dir = 'rtl', 'dir enumerated lowercase');
    El.Dir := 'bogus';
    Check(El.Dir = '', 'dir invalid reads empty');
  finally Doc.Free; end;

  // ---- 26.b href/src resolution + baseURI ----
  Doc := TGpDocument.Parse('<html><head></head><body><a id=a href="/x">l</a><a id=b>nohref</a><img id=im src="y.png"></body></html>');
  try
    Doc.URL := 'https://example.com/dir/page.html';
    var Anchor := TGpHTMLAnchorElement(Doc.GetElementById('a'));
    Check(Anchor.Href = 'https://example.com/x', 'anchor href absolute-path resolved');
    Anchor.SetAttribute('href', 'rel');
    Check(Anchor.Href = 'https://example.com/dir/rel', 'anchor href relative resolved');
    Check(TGpHTMLAnchorElement(Doc.GetElementById('b')).Href = '', 'anchor no href empty');
    var Img := TGpHTMLImageElement(Doc.GetElementById('im'));
    Check(Img.Src = 'https://example.com/dir/y.png', 'img src resolved');
    Img.Alt := 'picture';
    Check(Img.GetAttributeOrDefault('alt', '') = 'picture', 'img alt reflects');
    Check(Anchor.Text = 'l', 'anchor text');
  finally Doc.Free; end;

  Doc := TGpDocument.Parse('<html><head><base href="https://cdn.example.com/assets/"></head><body><a id=a href="i.png">l</a></body></html>');
  try
    Doc.URL := 'https://example.com/dir/page.html';
    Check(Doc.BaseURI = 'https://cdn.example.com/assets/', 'baseURI from base element');
    Check(TGpHTMLAnchorElement(Doc.GetElementById('a')).Href = 'https://cdn.example.com/assets/i.png',
      'anchor resolves against base element');
  finally Doc.Free; end;

  // ---- 26.b input value/checked/disabled ----
  Doc := TGpDocument.Parse('<body><input id=i value="v1" checked></body>');
  try
    var Input := TGpHTMLInputElement(Doc.GetElementById('i'));
    Check(Input.&Type = 'text', 'input type default');
    Input.SetAttribute('type', 'bogus');
    Check(Input.&Type = 'text', 'input type invalid sanitized');
    Input.SetAttribute('type', 'checkbox');
    Check(Input.&Type = 'checkbox', 'input type checkbox');
    Check(Input.Value = 'v1', 'input value from attr');
    Input.Value := 'typed';
    Input.SetAttribute('value', 'attr2');
    Check(Input.Value = 'typed', 'input dirty value wins over attr');
    Check(Input.DefaultValue = 'attr2', 'input defaultValue reflects attr');
    Check(Input.Checked, 'input checked from attr');
    Input.Checked := False;
    Check(not Input.Checked, 'input checked set false');
    Check(Input.DefaultChecked, 'input defaultChecked reflects attr');
    Input.DefaultChecked := False;
    Check(not Input.HasAttribute('checked'), 'input defaultChecked clears attr');
    Check(not Input.Disabled, 'input disabled default');
    Input.Disabled := True;
    Check(Input.HasAttribute('disabled'), 'input disabled set');
  finally Doc.Free; end;

  Doc := TGpDocument.Parse('<body><input id=n type=number value="abc"><input id=f type=file></body>');
  try
    Check(TGpHTMLInputElement(Doc.GetElementById('n')).Value = '', 'number value sanitized');
    var FileInput := TGpHTMLInputElement(Doc.GetElementById('f'));
    FileInput.Value := 'C:\fake\name.txt';
    Check(FileInput.Value = '', 'file value staged empty');
  finally Doc.Free; end;

  // ---- 26.b button / textarea / option / select ----
  Doc := TGpDocument.Parse('<body><button id=btn value="go">Go</button><textarea id=ta>hello</textarea></body>');
  try
    var Btn := TGpHTMLButtonElement(Doc.GetElementById('btn'));
    Check(Btn.&Type = 'submit', 'button type default submit');
    Check(Btn.Value = 'go', 'button value');
    Btn.Disabled := True;
    Check(Btn.Disabled, 'button disabled');
    var TA := TGpHTMLTextAreaElement(Doc.GetElementById('ta'));
    Check(TA.Value = 'hello', 'textarea value defaults to content');
    Check(TA.DefaultValue = 'hello', 'textarea defaultValue');
    TA.Value := 'edited';
    TA.TextContent := 'changed';
    Check(TA.Value = 'edited', 'textarea dirty value wins');
    Check(TA.DefaultValue = 'changed', 'textarea defaultValue follows content');
  finally Doc.Free; end;

  Doc := TGpDocument.Parse('<body><select id=s><option value="a">A</option><option id=o2>B</option></select></body>');
  try
    var Sel := TGpHTMLSelectElement(Doc.GetElementById('s'));
    Check(Sel.SelectedIndex = 0, 'select first option default selected');
    Check(Sel.Value = 'a', 'select value first option');
    var Opt2 := TGpHTMLOptionElement(Doc.GetElementById('o2'));
    Check(Opt2.Value = 'B', 'option value falls back to text');
    Check(Opt2.&Label = 'B', 'option label falls back to text');
    Check(not Opt2.Selected, 'option not selected');
    Sel.Value := 'B';
    Check(Sel.SelectedIndex = 1, 'select value setter selects');
    Check(Opt2.Selected, 'option selected after select value set');
    Sel.SelectedIndex := -1;
    Check(Sel.Value = '', 'select explicit none value empty');
    var Opts := Sel.Options;
    try
      Check(Opts.Length = 2, 'select options count');
    finally Opts.Free; end;
    Check(Sel.Item(1) = Opt2, 'select item(index) returns option (W0)');
    Check((Sel.Item(2) = nil) and (Sel.Item(-1) = nil), 'select item out of range nil');
    // 64.c: offsetParent walks ancestors (td/th/table/positioned) and falls
    // back to body; offset sizes are 0 without an attached viewport.
    Check((Sel.OffsetWidth = 0) and (Sel.OffsetHeight = 0) and (Sel.OffsetParent = Doc.Body),
      'offset attributes (no viewport: sizes 0, parent body)');
    Opt2.Text := 'Bee';
    Check(Opt2.TextContent = 'Bee', 'option text setter');
  finally Doc.Free; end;

  // ---- 26.c document.title/head/body/documentElement ----
  Doc := TGpDocument.Parse('<html><head><title>  Hello   World </title></head><body>x</body></html>');
  try
    Check(Doc.Title = 'Hello World', 'document title collapsed');
    Doc.QuerySelector('title').TextContent := 'Changed  Title';
    Check(Doc.Title = 'Changed Title', 'document title live');
    Doc.Title := '  New   Title ';
    Check(Doc.QuerySelector('title').TextContent = '  New   Title ', 'document title setter replaces text');
    Check(Doc.Title = 'New Title', 'document title setter collapsed read');
    Check(Doc.Head <> nil, 'document head');
    Check(Doc.Head.Name = 'head', 'document head element');
    Check(Doc.Body <> nil, 'document body');
    Check(Doc.Body.Name = 'body', 'document body element');
    Check(Doc.DocumentElement <> nil, 'documentElement');
    Check(Doc.DocumentElement.Name = 'html', 'documentElement is html');
  finally Doc.Free; end;

  // title setter creates the element in head; ignored without head
  Doc := TGpDocument.Parse('<html><body>x</body></html>');
  try
    Check(Doc.Title = '', 'no title element empty');
    Doc.Title := 'Created';
    Check(Doc.Title = 'Created', 'title setter creates in head');
    Check(Doc.QuerySelector('head title') <> nil, 'created title element in head');
  finally Doc.Free; end;

  Doc := TGpDocument.Create;
  try
    Doc.Title := 'ignored';
    Check(Doc.Title = '', 'title setter ignored without head');
    Check(Doc.DocumentElement = nil, 'fresh documentElement nil');
    Check(Doc.Head = nil, 'fresh head nil');
    Check(Doc.Body = nil, 'fresh body nil');
    Check(Doc.ReadyState = gpReadyComplete, 'fresh readyState complete');
    Check(Doc.URL = 'about:blank', 'fresh URL about:blank');
    Check(Doc.BaseURI = 'about:blank', 'fresh baseURI');
    var DivEl := Doc.CreateElement('div');
    Doc.AppendChild(DivEl);
    Check(Doc.DocumentElement = DivEl, 'documentElement live first element');
  finally Doc.Free; end;

  // body setter replaces; frameset counts as body
  Doc := TGpDocument.Parse('<html><head></head><body id=old>x</body></html>');
  try
    var OldBody := Doc.Body;
    var NewBody := Doc.CreateElement('body');
    NewBody.SetAttribute('id', 'new');
    Doc.Body := NewBody;
    Check(Doc.Body = NewBody, 'body setter replaces');
    Check(Doc.GetElementById('old') = nil, 'old body gone');
    OldBody.Free; // replaced element is detached, caller-owned
  finally Doc.Free; end;

  Doc := TGpDocument.Parse('<html><frameset></frameset></html>');
  try
    Check(Doc.Body <> nil, 'frameset document body');
    Check(Doc.Body.Name = 'frameset', 'frameset is body');
    Check(Doc.ReadyState = gpReadyComplete, 'parsed readyState complete');
  finally Doc.Free; end;

  // ---- 26.d factory table: every element with its own WebIDL file ----
  Doc := TGpDocument.Create;
  try
    for var I := 0 to High(Tags) do
    begin
      var Made := Doc.CreateElement(Tags[I]);
      Check(Made.ClassName = Classes26[I], 'factory 26.d ' + Tags[I] + ' -> ' + Classes26[I]);
      Made.Free;
    end;
    var Unknown := Doc.CreateElement('foobar');
    Check(Unknown.ClassName = 'TGpHTMLUnknownElement', 'factory unknown element');
    Unknown.Free;
    var Custom := Doc.CreateElement('my-el');
    Check(Custom.ClassName = 'TGpElement', 'factory hyphenated plain');
    Custom.Free;
    var Search := Doc.CreateElement('search');
    Check(Search.ClassName = 'TGpElement', 'factory search plain (HTMLElement)');
    Search.Free;
  finally Doc.Free; end;

  // ---- 26.d reflected attributes on the new classes ----
  Doc := TGpDocument.Parse('<html><head><base href="https://cdn.example.com/a/"></head><body>' +
    '<canvas id=cv></canvas><details id=dt open><summary>s</summary></details>' +
    '<dialog id=dg></dialog><ol id=ol><li id=li1 value="5">x</li></ol>' +
    '<progress id=pr value="50" max="200"></progress><meter id=me value="0.5"></meter>' +
    '<script id=sc src="app.js" async></script><style id=st media="print"></style>' +
    '<time id=tm datetime="2026-12-13"></time><track id=tr kind="bogus">' +
    '<link id=lk href="s.css"><table id=tb><tr><td id=cell>c</td></tr></table>' +
    '<div id=host><span>light</span></div></body></html>');
  try
    Doc.URL := 'https://example.com/dir/page.html';
    var Canvas := TGpHTMLCanvasElement(Doc.GetElementById('cv'));
    Check(Canvas.Width = 300, 'canvas default width');
    Check(Canvas.Height = 150, 'canvas default height');
    Canvas.Width := 640;
    Check(Canvas.GetAttributeOrDefault('width', '') = '640', 'canvas width set');
    Check(TGpHTMLDetailsElement(Doc.GetElementById('dt')).Open, 'details open attr');
    var Dlg := TGpHTMLDialogElement(Doc.GetElementById('dg'));
    Check(not Dlg.Open, 'dialog closed default');
    Dlg.ReturnValue := 'ok';
    Check(Dlg.GetAttributeOrDefault('returnvalue', '') = 'ok', 'dialog returnValue');
    Check(TGpHTMLOListElement(Doc.GetElementById('ol')).Start = 1, 'ol start default');
    Check(TGpHTMLLIElement(Doc.GetElementById('li1')).Value = 5, 'li value');
    var Prog := TGpHTMLProgressElement(Doc.GetElementById('pr'));
    Check(Abs(Prog.Position - 0.25) < 0.000000001, 'progress position');
    Check(Prog.Max = 200, 'progress max');
    var Meter := TGpHTMLMeterElement(Doc.GetElementById('me'));
    Check(Abs(Meter.Value - 0.5) < 0.000000001, 'meter value');
    Check(Meter.Max = 1, 'meter max default');
    var Script := TGpHTMLScriptElement(Doc.GetElementById('sc'));
    Check(Script.Async, 'script async attr');
    Check(Script.Src = 'https://cdn.example.com/a/app.js', 'script src resolved against base');
    var StyleEl := TGpHTMLStyleElement(Doc.GetElementById('st'));
    Check(StyleEl.Media = 'print', 'style media');
    Check(TGpHTMLTimeElement(Doc.GetElementById('tm')).DateTime = '2026-12-13', 'time dateTime');
    Check(TGpHTMLTrackElement(Doc.GetElementById('tr')).Kind = 'subtitles', 'track kind sanitized');
    Check(TGpHTMLLinkElement(Doc.GetElementById('lk')).Href = 'https://cdn.example.com/a/s.css',
      'link href resolved');
    var Cell := TGpHTMLTableCellElement(Doc.GetElementById('cell'));
    Check(Cell.ColSpan = 1, 'td colspan default');
    Cell.ColSpan := 3;
    Check(Cell.ColSpan = 3, 'td colspan set');
    // table caption get/set
    var Table := TGpHTMLTableElement(Doc.GetElementById('tb'));
    Check(Table.Caption = nil, 'table caption absent');
    var Cap := TGpHTMLTableCaptionElement(Doc.CreateElement('caption'));
    Cap.TextContent := 'cap';
    Table.Caption := Cap;
    Check(Table.Caption = Cap, 'table caption set');
    // slot class + assignment still works through the subclass
    var HostEl := Doc.GetElementById('host');
    var SR := HostEl.AttachShadow;
    SR.InnerHTML := '<slot></slot>';
    var SlotEl := TGpHTMLSlotElement(SR.Child[0]);
    Check(SlotEl.ClassName = 'TGpHTMLSlotElement', 'slot element class');
    Check(Length(SlotEl.AssignedNodes()) = 1, 'slot subclass assigned nodes');
    SlotEl.SlotName := 'named';
    Check(SlotEl.GetAttributeOrDefault('name', '') = 'named', 'slot name reflects');
    Check(Length(SlotEl.AssignedNodes()) = 0, 'slot renamed unassigns default light child');
  finally Doc.Free; end;

  // ---- 64.b: table delete family ----
  Doc := TGpDocument.Parse('<html><body><table id=t1><caption id=cap>cap</caption>' +
    '<thead id=th><tr id=trh><th>h</th></tr></thead>' +
    '<tbody id=tb1><tr id=tr1><td id=c11>a</td><td id=c12>b</td></tr>' +
    '<tr id=tr2><td id=c21>c</td><td id=c22>d</td></tr></tbody>' +
    '<tfoot id=tf><tr id=trf><td>f</td></tr></tfoot></table></body></html>');
  try
    var Tbl := TGpHTMLTableElement(Doc.GetElementById('t1'));
    Check(Tbl.Caption = Doc.GetElementById('cap'), 'table caption scans children');
    Check(Tbl.THead = Doc.GetElementById('th'), 'table thead scans children');
    Check(Tbl.TFoot = Doc.GetElementById('tf'), 'table tfoot scans children');
    Check(RowCount(Tbl.Rows) = 4, 'table rows count');
    var Tb1 := TGpHTMLTableSectionElement(Doc.GetElementById('tb1'));
    Check(RowCount(Tb1.Rows) = 2, 'section rows count');
    var Tr1 := TGpHTMLTableRowElement(Doc.GetElementById('tr1'));
    Check(CellCount(Tr1.Cells) = 2, 'row cells count');
    Check(CellAt(Tr1.Cells, 0) = Doc.GetElementById('c11'), 'row cells order');
    // deleteCell: index, -1 = last, out-of-range no-op
    Tr1.DeleteCell(0);
    Check(CellCount(Tr1.Cells) = 1, 'deleteCell removes');
    Check(CellAt(Tr1.Cells, 0) = Doc.GetElementById('c12'), 'deleteCell shifts');
    Tr1.DeleteCell(99);
    Check(CellCount(Tr1.Cells) = 1, 'deleteCell out-of-range no-op');
    Tr1.DeleteCell(-1);
    Check(CellCount(Tr1.Cells) = 0, 'deleteCell -1 last');
    Check(Doc.GetElementById('c12') = nil, 'deleteCell detaches');
    // deleteRow: index, -1 = last, out-of-range no-op
    Tbl.DeleteRow(0); // thead row first in tree order
    Check(RowCount(Tbl.Rows) = 3, 'table deleteRow removes');
    Check(Doc.GetElementById('trh') = nil, 'table deleteRow detaches');
    Tbl.DeleteRow(-1); // tfoot row last in tree order
    Check(RowCount(Tbl.Rows) = 2, 'table deleteRow -1 last');
    Check(Doc.GetElementById('trf') = nil, 'table deleteRow -1 detaches');
    Tbl.DeleteRow(42);
    Check(RowCount(Tbl.Rows) = 2, 'table deleteRow out-of-range no-op');
    // section deleteRow
    Tb1.DeleteRow(0);
    Check(RowCount(Tb1.Rows) = 1, 'section deleteRow removes');
    Check(Doc.GetElementById('tr1') = nil, 'section deleteRow detaches');
    // deleteTHead / deleteTFoot / deleteCaption remove the section elements
    Tbl.DeleteTHead;
    Check(Tbl.THead = nil, 'deleteTHead removes');
    Check(Doc.GetElementById('th') = nil, 'deleteTHead detaches');
    Tbl.DeleteTFoot;
    Check(Tbl.TFoot = nil, 'deleteTFoot removes');
    Check(Doc.GetElementById('tf') = nil, 'deleteTFoot detaches');
    Tbl.DeleteCaption;
    Check(Tbl.Caption = nil, 'deleteCaption removes');
    Check(Doc.GetElementById('cap') = nil, 'deleteCaption detaches');
    Tbl.DeleteTHead; // idempotent on absent parts
    Tbl.DeleteTFoot;
    Tbl.DeleteCaption;
    Tbl.DeleteRow(-1); // empty rows
    Check(RowCount(Tbl.Rows) = 0, 'table rows empty after deletes');
  finally Doc.Free; end;

  // ---- 64.b: input/textarea select + setRangeText ----
  Doc := TGpDocument.Parse('<html><body>' +
    '<input type=text id=t1 value="hello world">' +
    '<input type=number id=n1 value="5" min="1" max="10" step="2">' +
    '<input type=number id=n2 value="0" step="0.5">' +
    '<input type=number id=n3 value="3" step="any">' +
    '<input type=range id=r1>' +
    '<input type=email id=em value="a@b.c">' +
    '<input type=checkbox id=cb>' +
    '<textarea id=ta>line1&#10;line2</textarea>' +
    '</body></html>');
  try
    var T1 := TGpHTMLInputElement(Doc.GetElementById('t1'));
    // select(): whole value for text-like inputs, no-op elsewhere
    T1.Select;
    Check((T1.SelectionStart = 0) and (T1.SelectionEnd = 11), 'input select all');
    var CB := TGpHTMLInputElement(Doc.GetElementById('cb'));
    CB.Select;
    Check((CB.SelectionStart = 0) and (CB.SelectionEnd = 0), 'checkbox select no-op');
    var TA := TGpHTMLTextAreaElement(Doc.GetElementById('ta'));
    TA.Select;
    Check((TA.SelectionStart = 0) and (TA.SelectionEnd = 11), 'textarea select all');
    // setRangeText modes (Gecko TextControlState algorithm)
    T1.Value := 'hello';
    T1.SetRangeText('XY', 1, 3, 'select');
    Check(T1.Value = 'hXYlo', 'setRangeText select value');
    Check((T1.SelectionStart = 1) and (T1.SelectionEnd = 3), 'setRangeText select mode');
    T1.Value := 'hello';
    T1.SelectionStart := 2;
    T1.SetRangeText('Z', 2, 2, 'start');
    Check((T1.Value = 'heZllo') and (T1.SelectionStart = 2) and (T1.SelectionEnd = 2),
      'setRangeText start mode');
    T1.Value := 'hello';
    T1.SetRangeText('Z', 2, 2, 'end');
    Check((T1.Value = 'heZllo') and (T1.SelectionStart = 3) and (T1.SelectionEnd = 3),
      'setRangeText end mode');
    // preserve: selection after the range shifts by delta
    T1.Value := 'hello world';
    T1.SelectionStart := 8;
    T1.SelectionEnd := 9;
    T1.SetRangeText('XYZQ', 2, 5, 'preserve');
    Check(T1.Value = 'heXYZQ world', 'setRangeText preserve value');
    Check((T1.SelectionStart = 9) and (T1.SelectionEnd = 10), 'setRangeText preserve shift');
    // preserve: selection before the range is untouched
    T1.Value := 'hello';
    T1.SelectionStart := 1;
    T1.SelectionEnd := 2;
    T1.SetRangeText('XYZQ', 2, 5, 'preserve');
    Check((T1.Value = 'heXYZQ') and (T1.SelectionStart = 1) and (T1.SelectionEnd = 2),
      'setRangeText preserve before');
    // preserve: selection overlapping the range start snaps to aStart/newEnd
    T1.Value := 'hello';
    T1.SelectionStart := 3;
    T1.SelectionEnd := 4;
    T1.SetRangeText('XY', 2, 5, 'preserve');
    Check((T1.Value = 'heXY') and (T1.SelectionStart = 2) and (T1.SelectionEnd = 4),
      'setRangeText preserve overlap');
    // one-arg form replaces the current selection (preserve anchored at it)
    T1.Value := 'hello';
    T1.SelectionStart := 1;
    T1.SelectionEnd := 3;
    T1.SetRangeText('XY');
    Check((T1.Value = 'hXYlo') and (T1.SelectionStart = 1) and (T1.SelectionEnd = 3),
      'setRangeText one-arg');
    // gating: number/email inputs do not apply; start > end and clamping
    var N1 := TGpHTMLInputElement(Doc.GetElementById('n1'));
    N1.SetRangeText('X', 0, 1, 'select');
    Check(N1.Value = '5', 'setRangeText number no-op');
    var EM := TGpHTMLInputElement(Doc.GetElementById('em'));
    EM.SetRangeText('X', 0, 1, 'select');
    Check(EM.Value = 'a@b.c', 'setRangeText email no-op');
    T1.Value := 'hello';
    T1.SetRangeText('X', 5, 2, 'select');
    Check(T1.Value = 'hello', 'setRangeText start>end no-op');
    T1.SetRangeText('!', 100, 200, 'select');
    Check((T1.Value = 'hello!') and (T1.SelectionStart = 5) and (T1.SelectionEnd = 6),
      'setRangeText clamps out-of-range');
    // textarea setRangeText (always applies)
    TA.Value := 'ab';
    TA.SetRangeText('Z', 0, 1, 'select');
    Check((TA.Value = 'Zb') and (TA.SelectionStart = 0) and (TA.SelectionEnd = 1),
      'textarea setRangeText');
    TA.Value := 'ab';
    TA.SelectionStart := 0;
    TA.SelectionEnd := 1;
    TA.SetRangeText('Z');
    Check((TA.Value = 'Zb') and (TA.SelectionStart = 0) and (TA.SelectionEnd = 1),
      'textarea setRangeText one-arg');
    // script edits queue no change event
    var ChangeFires := 0;
    T1.AddEventListener('change',
      procedure(const Ev: TGpEvent)
      begin
        Inc(ChangeFires);
      end);
    T1.Value := 'xyz';
    T1.SetRangeText('Q', 0, 1, 'select');
    Check(ChangeFires = 0, 'setRangeText fires no change');
  finally Doc.Free; end;

  // ---- 64.b: stepUp/stepDown ----
  Doc := TGpDocument.Parse('<html><body>' +
    '<input type=number id=n1 value="5" min="1" max="10" step="2">' +
    '<input type=number id=n2 value="0" step="0.5">' +
    '<input type=number id=n3 value="3" step="any">' +
    '<input type=number id=n4 value="0">' +
    '<input type=range id=r1>' +
    '<input type=text id=t1 value="abc">' +
    '</body></html>');
  try
    var N1 := TGpHTMLInputElement(Doc.GetElementById('n1'));
    N1.StepUp;
    Check(N1.Value = '7', 'stepUp on-grid');
    N1.StepUp;
    Check(N1.Value = '9', 'stepUp second');
    N1.StepUp; // would exceed the snapped max (9): stays
    Check(N1.Value = '9', 'stepUp clamps to max');
    N1.StepDown;
    Check(N1.Value = '7', 'stepDown');
    N1.StepDown(2);
    Check(N1.Value = '3', 'stepDown n=2');
    N1.StepDown(2); // would go below min (1): clamps
    Check(N1.Value = '1', 'stepDown clamps to min');
    N1.StepDown; // at min: stays
    Check(N1.Value = '1', 'stepDown at min stays');
    N1.Value := '6'; // off-grid: snaps up to 7 / down to 5
    N1.StepUp;
    Check(N1.Value = '7', 'stepUp off-grid snaps up');
    N1.Value := '6';
    N1.StepDown;
    Check(N1.Value = '5', 'stepDown off-grid snaps down');
    N1.Value := ''; // "" steps as 0, no direction guard
    N1.StepUp;
    Check(N1.Value = '1', 'stepUp from empty');
    // fractional step
    var N2 := TGpHTMLInputElement(Doc.GetElementById('n2'));
    N2.StepUp;
    Check(N2.Value = '0.5', 'stepUp fractional');
    N2.StepUp;
    Check(N2.Value = '1', 'stepUp fractional to 1');
    N2.StepUp;
    Check(N2.Value = '1.5', 'stepUp fractional to 1.5');
    N2.StepDown;
    Check(N2.Value = '1', 'stepDown fractional');
    // step="any" cannot be stepped from script; other types no-op
    var N3 := TGpHTMLInputElement(Doc.GetElementById('n3'));
    N3.StepUp;
    Check(N3.Value = '3', 'stepUp step=any no-op');
    var T1 := TGpHTMLInputElement(Doc.GetElementById('t1'));
    T1.StepUp;
    Check(T1.Value = 'abc', 'stepUp text no-op');
    var N4 := TGpHTMLInputElement(Doc.GetElementById('n4'));
    N4.StepUp(0);
    Check(N4.Value = '0', 'stepUp n=0 no-op');
    N4.StepUp(3);
    Check(N4.Value = '3', 'stepUp n=3');
    N4.StepDown(1);
    Check(N4.Value = '2', 'stepDown n=1');
    // range: default bounds 0..100
    var R1 := TGpHTMLInputElement(Doc.GetElementById('r1'));
    R1.StepUp;
    Check(R1.Value = '1', 'range stepUp from empty');
    R1.Value := '99.5';
    R1.StepUp;
    Check(R1.Value = '100', 'range stepUp to max');
    R1.StepUp;
    Check(R1.Value = '100', 'range stepUp at max stays');
    R1.Value := '0';
    R1.StepDown;
    Check(R1.Value = '0', 'range stepDown at min stays');
  finally Doc.Free; end;

  // ---- 64.b: dialog requestClose + select showPicker ----
  Doc := TGpDocument.Parse('<html><body><dialog id=d1></dialog>' +
    '<select id=s1><option>a</option></select></body></html>');
  try
    var Dlg := TGpHTMLDialogElement(Doc.GetElementById('d1'));
    var CloseFires := 0;
    var CloseBubbles := True;
    Dlg.AddEventListener('close',
      procedure(const Ev: TGpEvent)
      begin
        Inc(CloseFires);
        CloseBubbles := Ev.Bubbles;
      end);
    Dlg.RequestClose('v'); // closed: no-op
    Check((CloseFires = 0) and (not Dlg.Open), 'requestClose closed no-op');
    Dlg.Show;
    Check(Dlg.Open, 'dialog show opens');
    Dlg.RequestClose('v');
    Check(not Dlg.Open, 'requestClose closes');
    Check(Dlg.ReturnValue = 'v', 'requestClose sets returnValue');
    Check(CloseFires = 1, 'requestClose fires close');
    Check(not CloseBubbles, 'close event non-bubbling');
    Dlg.RequestClose('w'); // closed again: no-op
    Check((CloseFires = 1) and (Dlg.ReturnValue = 'v'), 'requestClose closed no-op again');
    Dlg.Show;
    Dlg.Close('c');
    Check((not Dlg.Open) and (CloseFires = 2) and (Dlg.ReturnValue = 'c'),
      'close fires close + returnValue');
    var Sel := TGpHTMLSelectElement(Doc.GetElementById('s1'));
    Sel.ShowPicker;
    Check(Doc.ActiveElement = Sel, 'select showPicker focuses');
  finally Doc.Free; end;

  Writeln('GpDomHTMLElementTests PASS');
end.
