{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpDomInnerOuterHTMLTests;

// PLAN step 24 audit: HTML fragment serialization (escaping incl. U+00A0,
// always-quoted attributes, serializes-as-void list, CDATA-as-text,
// namespace-derived tag/attribute names, <noscript> scripting condition,
// void innerHTML), context-element handling for innerHTML / outerHTML /
// insertAdjacentHTML (incl. the outerHTML setter), template contents and
// shadow-root fragment contexts.

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

uses
  System.SysUtils,
  Gp.Base in '..\..\src\Gp.Base\Gp.Base.pas',
  Gp.Types in '..\..\src\Gp.Base\Gp.Types.pas',
  Gp.Utf16 in '..\..\src\Gp.Base\Gp.Utf16.pas',
  Gp.Utf8 in '..\..\src\Gp.Base\Gp.Utf8.pas',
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
  Gp.Dom.Markup in '..\..\src\Gp.Dom\Gp.Dom.Markup.pas',
  Gp.Dom.HtmlElements in '..\..\src\Gp.Dom\Gp.Dom.HtmlElements.pas',
  Gp.EventLoop in '..\..\src\Gp.Base\Gp.EventLoop.pas',
  Gp.Style in '..\..\src\Gp.Style\Gp.Style.pas',
  Gp.TextEncoding in '..\..\src\Gp.Base\Gp.TextEncoding.pas',
  Gp.Idna in '..\..\src\Gp.Base\Gp.Idna.pas',
  Gp.IdnaTables in '..\..\src\Gp.Base\Gp.IdnaTables.pas',
  Gp.Punycode in '..\..\src\Gp.Base\Gp.Punycode.pas',
  Gp.Unicode in '..\..\src\Gp.Base\Gp.Unicode.pas',
  Gp.UnicodeTables in '..\..\src\Gp.Base\Gp.UnicodeTables.pas',
  Gp.Url in '..\..\src\Gp.Url\Gp.Url.pas';

procedure Check(Condition: Boolean; const Name: string);
begin
  if not Condition then
  begin
    Writeln('FAIL ', Name);
    Halt(1);
  end;
end;

var
  Doc: TGpDocument;
  El: TGpElement;
  N: TGpNode;

begin
  ReportMemoryLeaksOnShutdown := True;

  // ---- serialization: U+00A0 escaping in text and attribute values ----
  Doc := TGpDocument.Parse('<body><p title="a&nbsp;b">x&nbsp;y</p></body>');
  try
    Check(Doc.QuerySelector('p').OuterHTML = '<p title="a&nbsp;b">x&nbsp;y</p>',
      'nbsp escaped in attr and text');
  finally Doc.Free; end;

  // ---- serialization: valueless attributes still serialize as name="" ----
  Doc := TGpDocument.Parse('<body><input disabled><details open>x</details></body>');
  try
    Check(Doc.QuerySelector('input').OuterHTML = '<input disabled="">',
      'valueless attr on input');
    Check(Doc.QuerySelector('details').OuterHTML = '<details open="">x</details>',
      'valueless attr on details');
  finally Doc.Free; end;

  // ---- serialization: basefont/bgsound/frame/keygen serialize as void ----
  Doc := TGpDocument.Parse('<body><keygen><basefont><bgsound></body>');
  try
    Check(Doc.QuerySelector('keygen').OuterHTML = '<keygen>', 'keygen serializes as void');
    Check(Doc.QuerySelector('basefont').OuterHTML = '<basefont>', 'basefont serializes as void');
    Check(Doc.QuerySelector('bgsound').OuterHTML = '<bgsound>', 'bgsound serializes as void');
  finally Doc.Free; end;
  Doc := TGpDocument.Parse('<html><frameset><frame></frameset></html>');
  try
    Check(Doc.QuerySelector('frame').OuterHTML = '<frame>', 'frame serializes as void');
  finally Doc.Free; end;

  // ---- serialization: CDATASection is a Text node for HTML serialization ----
  Doc := TGpDocument.Create;
  try
    var CD := Doc.CreateCDATASection('raw <b> & text');
    Doc.AppendChild(CD);
    Check(CD.OuterHTML = 'raw &lt;b&gt; &amp; text', 'CDATA serializes as escaped text');
  finally Doc.Free; end;
  Doc := TGpDocument.Parse('<body><svg><![CDATA[<img>]]></svg></body>');
  try
    Check(Doc.QuerySelector('svg').OuterHTML = '<svg>&lt;img&gt;</svg>',
      'parsed foreign CDATA serializes as escaped text');
  finally Doc.Free; end;

  // ---- void element innerHTML is empty even with appended children ----
  Doc := TGpDocument.Parse('<body><br></body>');
  try
    El := Doc.QuerySelector('br');
    El.AppendChild(Doc.CreateTextNode('kid'));
    Check(El.InnerHTML = '', 'void innerHTML empty');
    Check(El.OuterHTML = '<br>', 'void outerHTML drops children');
  finally Doc.Free; end;

  // ---- namespaces: tag name by local name (HTML/MathML/SVG), attribute
  // serialized names derived from the attribute namespace ----
  Doc := TGpDocument.Create;
  try
    El := Doc.CreateElementNS('http://www.w3.org/2000/svg', 'svg:rect');
    El.SetAttributeNS('http://www.w3.org/1999/xlink', 'href', '#a');
    El.SetAttributeNS('http://www.w3.org/XML/1998/namespace', 'lang', 'en');
    El.SetAttributeNS('http://www.w3.org/2000/xmlns/', 'foo', 'urn:x');
    El.SetAttributeNS('http://example.com/ns', 'bar', 'v');
    Check(El.OuterHTML =
      '<rect xlink:href="#a" xml:lang="en" xmlns:foo="urn:x" bar="v"></rect>',
      'NS tag/attr serialized names');
    El.Free;
    El := Doc.CreateElementNS('http://example.com/ns', 'foo:bar');
    Check(El.OuterHTML = '<foo:bar></foo:bar>', 'other-namespace tag uses qualified name');
    El.Free;
  finally Doc.Free; end;

  Doc := TGpDocument.Parse('<body><svg xmlns="http://www.w3.org/2000/svg" ' +
    'xmlns:xlink="http://www.w3.org/1999/xlink" viewBox="0 0 1 1">' +
    '<a xlink:href="#x"><rect></rect></a></svg></body>');
  try
    Check(Doc.QuerySelector('svg').OuterHTML =
      '<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" ' +
      'viewBox="0 0 1 1"><a xlink:href="#x"><rect></rect></a></svg>',
      'parsed svg serialization');
  finally Doc.Free; end;

  // ---- <noscript>: raw text only when scripting is enabled ----
  Doc := TGpDocument.Parse('<body><noscript></noscript></body>');
  try
    Check(not Doc.ScriptingEnabled, 'scripting disabled by default');
    El := Doc.QuerySelector('noscript');
    El.TextContent := 'a & <b>';
    Check(El.OuterHTML = '<noscript>a &amp; &lt;b&gt;</noscript>',
      'noscript scripting-off text escaped');
  finally Doc.Free; end;
  Doc := TGpDocument.Parse('<body><noscript></noscript></body>', True);
  try
    Check(Doc.ScriptingEnabled, 'scripting enabled flag recorded');
    El := Doc.QuerySelector('noscript');
    El.TextContent := 'a & <b>';
    Check(El.OuterHTML = '<noscript>a & <b></noscript>',
      'noscript scripting-on text raw');
    El.InnerHTML := '<b>x</b> &amp;';
    Check(El.TextContent = '<b>x</b> &amp;', 'noscript scripting-on innerHTML is RAWTEXT');
    Check(El.InnerHTML = '<b>x</b> &amp;', 'noscript scripting-on innerHTML roundtrip');
  finally Doc.Free; end;

  // ---- insertAdjacentHTML: context element per position ----
  Doc := TGpDocument.Parse('<body><table><tr id=t></tr></table></body>');
  try
    Doc.GetElementById('t').InsertAdjacentHTML('beforeend', '<td>x</td>');
    Check(Doc.GetElementById('t').InnerHTML = '<td>x</td>', 'tr.beforeend td');
  finally Doc.Free; end;

  Doc := TGpDocument.Parse('<body><table id=tb></table></body>');
  try
    Doc.GetElementById('tb').InsertAdjacentHTML('beforeend', '<tr><td>x</td></tr>');
    Check(Doc.GetElementById('tb').InnerHTML = '<tbody><tr><td>x</td></tr></tbody>',
      'table.beforeend tr');
  finally Doc.Free; end;

  Doc := TGpDocument.Parse('<body><select id=s></select></body>');
  try
    Doc.GetElementById('s').InsertAdjacentHTML('beforeend', '<option>1<option>2');
    Check(Doc.GetElementById('s').ChildCount = 2, 'select.beforeend options');
    Check(Doc.GetElementById('s').InnerHTML = '<option>1</option><option>2</option>',
      'select.beforeend implied option close');
  finally Doc.Free; end;

  Doc := TGpDocument.Parse('<html><head><title id=ti></title></head><body></body></html>');
  try
    El := Doc.GetElementById('ti');
    El.InsertAdjacentHTML('beforeend', '<b>x</b>');
    Check(El.TextContent = '<b>x</b>', 'title.beforeend is text');
    Check(El.InnerHTML = '&lt;b&gt;x&lt;/b&gt;', 'title.beforeend innerHTML escaped');
  finally Doc.Free; end;

  Doc := TGpDocument.Parse('<body><script id=sc></script><textarea id=ta></textarea><style id=st></style></body>');
  try
    El := Doc.GetElementById('sc');
    El.InsertAdjacentHTML('beforeend', 'if (a<b) {}');
    Check(El.TextContent = 'if (a<b) {}', 'script.beforeend text');
    El := Doc.GetElementById('ta');
    El.InsertAdjacentHTML('BEFOREEND', '&amp;<b>');
    Check(El.TextContent = '&<b>', 'textarea.beforeend RCDATA (case-insensitive position)');
    El := Doc.GetElementById('st');
    El.InsertAdjacentHTML('beforeend', 'a<b &amp;');
    Check(El.TextContent = 'a<b &amp;', 'style.beforeend RAWTEXT');
  finally Doc.Free; end;

  // beforebegin uses the parent as context: a <td> before a span in a <tr>
  Doc := TGpDocument.Create;
  try
    var Tr := Doc.CreateElement('tr');
    var Span := Doc.CreateElement('span');
    Span.TextContent := 's';
    Tr.AppendChild(Span);
    Span.InsertAdjacentHTML('beforebegin', '<td>cell</td>');
    Check(Tr.InnerHTML = '<td>cell</td><span>s</span>', 'beforebegin in tr context');
    Tr.Free;
  finally Doc.Free; end;

  // invalid positions (incl. merely padded ones) are no-ops
  Doc := TGpDocument.Parse('<body><div id=d><span id=sp>s</span></div></body>');
  try
    El := Doc.GetElementById('sp');
    El.InsertAdjacentHTML(' beforebegin ', '<i>x</i>');
    Check(Doc.QuerySelector('body').InnerHTML = '<div id="d"><span id="sp">s</span></div>',
      'padded position no-op');
    El.InsertAdjacentHTML('middle', '<i>x</i>');
    Check(Doc.QuerySelector('body').InnerHTML = '<div id="d"><span id="sp">s</span></div>',
      'unknown position no-op');
    El.InsertAdjacentHTML('', '<i>x</i>');
    Check(Doc.QuerySelector('body').InnerHTML = '<div id="d"><span id="sp">s</span></div>',
      'empty position no-op');
  finally Doc.Free; end;

  // insertAdjacentHTML on a template element inserts into its (non-Content)
  // children, parsed with a template context; serialization still uses Content
  Doc := TGpDocument.Parse('<body><template id=tp></template></body>');
  try
    El := Doc.GetElementById('tp');
    El.InsertAdjacentHTML('beforeend', '<tr><td>x</td></tr>');
    Check(El.ChildCount = 1, 'template.beforeend one child');
    Check(El.Child[0].Name = 'tr', 'template.beforeend tr child');
    Check(TGpTemplateElement(El).Content.ChildCount = 0, 'template.beforeend Content untouched');
    Check(El.OuterHTML = '<template id="tp"></template>',
      'template serialization uses Content only');
  finally Doc.Free; end;

  // html element: context becomes a synthetic body for parsing
  Doc := TGpDocument.Parse('<body>x</body>');
  try
    Doc.DocumentElement.InsertAdjacentHTML('beforeend', '<p>after</p>');
    Check(Doc.DocumentElement.InnerHTML = '<head></head><body>x</body><p>after</p>',
      'html.beforeend');
  finally Doc.Free; end;

  // SVG context
  Doc := TGpDocument.Parse('<body><svg id=sv></svg></body>');
  try
    El := Doc.GetElementById('sv');
    El.InsertAdjacentHTML('beforeend', '<rect></rect><circle></circle>');
    Check(El.InnerHTML = '<rect></rect><circle></circle>', 'svg.beforeend');
    Check(El.Child[0].NamespaceURI = 'http://www.w3.org/2000/svg', 'svg.beforeend ns');
  finally Doc.Free; end;

  // ---- innerHTML setter: template Contents / shadow root use their host
  // element as the parser context; text nodes ignore the setter ----
  Doc := TGpDocument.Parse('<body><template id=tp2></template></body>');
  try
    El := Doc.GetElementById('tp2');
    TGpTemplateElement(El).Content.InnerHTML := '<tr><td>x</td></tr>';
    Check(El.InnerHTML = '<tr><td>x</td></tr>', 'template Content.innerHTML context');
  finally Doc.Free; end;

  Doc := TGpDocument.Parse('<body></body>');
  try
    var SR := Doc.Body.AttachShadow;
    SR.InnerHTML := '<table><tr><td>x</td></tr></table>';
    Check(SR.InnerHTML = '<table><tbody><tr><td>x</td></tr></tbody></table>',
      'shadowRoot(body host).innerHTML uses body insertion modes');
  finally Doc.Free; end;

  var Fragment := TGpDocumentFragment.Create;
  try
    Fragment.InnerHTML := '<table><tr><td>x</td></tr></table>';
    Check(Fragment.InnerHTML = '<table><tbody><tr><td>x</td></tr></tbody></table>',
      'hostless fragment uses a synthetic body context');
  finally
    Fragment.Free;
  end;

  Doc := TGpDocument.Create;
  try
    N := Doc.CreateTextNode('t');
    N.InnerHTML := '<b>x</b>';
    Check(N.TextContent = 't', 'text innerHTML setter no-op (text)');
    Check(N.ChildCount = 0, 'text innerHTML setter no-op (children)');
    N.Free;
  finally Doc.Free; end;

  // ---- outerHTML setter ----
  Doc := TGpDocument.Parse('<body><div id=d><span id=s>old</span></div></body>');
  try
    El := Doc.GetElementById('s');
    El.OuterHTML := '<b>new</b> text';
    Check(Doc.QuerySelector('body').InnerHTML = '<div id="d"><b>new</b> text</div>',
      'outerHTML setter replaces node');
    Check(El.Parent = nil, 'outerHTML setter old node detached');
    El.Free;
  finally Doc.Free; end;

  Doc := TGpDocument.Create;
  try
    var Tr2 := Doc.CreateElement('tr');
    var Span2 := Doc.CreateElement('span');
    Tr2.AppendChild(Span2);
    Doc.AppendChild(Tr2);
    Span2.OuterHTML := '<td>cell</td>';
    Check(Tr2.InnerHTML = '<td>cell</td>', 'outerHTML setter parses in parent (tr) context');
    Check(Span2.Parent = nil, 'outerHTML setter in tr old detached');
    Span2.Free;
    // Tr2 owned by Doc now: freed with it
  finally Doc.Free; end;

  Doc := TGpDocument.Parse('<body><template id=tp3><b id=x>old</b></template></body>');
  try
    El := TGpTemplateElement(Doc.GetElementById('tp3')).Content.Child[0] as TGpElement;
    El.OuterHTML := '<i>y</i>';
    Check(Doc.GetElementById('tp3').InnerHTML = '<i>y</i>',
      'outerHTML setter inside template Content');
    El.Free;
  finally Doc.Free; end;

  // empty replacement removes the node
  Doc := TGpDocument.Parse('<body><p id=a>1</p><p id=b>2</p></body>');
  try
    El := Doc.GetElementById('a');
    El.OuterHTML := '';
    Check(Doc.QuerySelector('body').InnerHTML = '<p id="b">2</p>',
      'outerHTML setter empty removes');
    El.Free;
  finally Doc.Free; end;

  // detached element and document root: staged no-ops
  Doc := TGpDocument.Create;
  try
    El := Doc.CreateElement('div');
    El.TextContent := 'keep';
    El.OuterHTML := '<p>new</p>';
    Check(El.TextContent = 'keep', 'outerHTML setter detached no-op');
    Check(El.Parent = nil, 'outerHTML setter detached stays detached');
    El.Free;
  finally Doc.Free; end;

  Doc := TGpDocument.Parse('<body>x</body>');
  try
    El := Doc.DocumentElement;
    var BeforeHtml := El.OuterHTML;
    El.OuterHTML := '<p>new</p>';
    Check(El.OuterHTML = BeforeHtml, 'outerHTML setter on root no-op');
  finally Doc.Free; end;

  // ---- Range.createContextualFragment: start node is the context ----
  Doc := TGpDocument.Parse('<body><table><tr id=rt><td>x</td></tr></table></body>');
  try
    var R := Doc.CreateRange;
    R.SetStart(Doc.GetElementById('rt'), 0);
    var Frag := R.CreateContextualFragment('<td>cell</td>');
    try
      Check(Frag.InnerHTML = '<td>cell</td>', 'createContextualFragment tr context');
    finally
      Frag.Free;
      R.Free;
    end;
  finally Doc.Free; end;

  Doc := TGpDocument.Parse('<html><head><title id=tt>x</title></head><body></body></html>');
  try
    var R2 := Doc.CreateRange;
    R2.SetStart(Doc.GetElementById('tt').FirstChild, 0);
    var Frag2 := R2.CreateContextualFragment('<b>y</b>');
    try
      Check(Frag2.TextContent = '<b>y</b>',
        'createContextualFragment text-in-title context');
    finally
      Frag2.Free;
      R2.Free;
    end;
  finally Doc.Free; end;

  Writeln('GpDomInnerOuterHTMLTests PASS');
end.
