{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpHtml23fTests;

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

uses
  System.SysUtils,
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
  Gp.Css in '..\..\src\Gp.Css\Gp.Css.pas',
  Gp.Cssom in '..\..\src\Gp.Css\Gp.Cssom.pas',
  Gp.CssTypedOM in '..\..\src\Gp.Css\Gp.CssTypedOM.pas',
  Gp.Task in '..\..\src\Gp.Base\Gp.Task.pas',
  Gp.Color in '..\..\src\Gp.Base\Gp.Color.pas',
  Gp.Types in '..\..\src\Gp.Base\Gp.Types.pas',
  Gp.Events in '..\..\src\Gp.Events\Gp.Events.pas',
  Gp.Html.TreeBuilder in '..\..\src\Gp.Html\Gp.Html.TreeBuilder.pas',
  Gp.Html.Tokenizer in '..\..\src\Gp.Html\Gp.Html.Tokenizer.pas',
  Gp.Collections in '..\..\src\Gp.Base\Gp.Collections.pas',
  Gp.Html.Entities in '..\..\src\Gp.Html\Gp.Html.Entities.pas',
  Gp.Utf16 in '..\..\src\Gp.Base\Gp.Utf16.pas';

procedure Check(Condition: Boolean; const Name: string);
begin
  if not Condition then begin Writeln('FAIL ', Name); Halt(1); end;
end;

function FindFirst(const Root: TGpNode; const ANamespaceURI, AName: string): TGpElement;
begin
  Result := nil;
  if Root = nil then Exit;
  if (Root.Kind = gpNodeElement) and
     (TGpElement(Root).NamespaceURI = ANamespaceURI) and
     (TGpElement(Root).Name = AName) then
    Exit(TGpElement(Root));
  for var C in Root do
  begin
    Result := FindFirst(C, ANamespaceURI, AName);
    if Result <> nil then Exit;
  end;
end;

const
  XhtmlNS = 'http://www.w3.org/1999/xhtml';
  SvgNS = 'http://www.w3.org/2000/svg';
  MathMLNS = 'http://www.w3.org/1998/Math/MathML';
  XLinkNS = 'http://www.w3.org/1999/xlink';
  XmlNS = 'http://www.w3.org/XML/1998/namespace';
  XmlnsNS = 'http://www.w3.org/2000/xmlns/';

var
  Doc: TGpDocument;
  Svg, Math, E, Inside, Breakout, Cloned: TGpElement;
  Attr: TGpAttr;

begin
  ReportMemoryLeaksOnShutdown := True;

  Doc := TGpDocument.Parse(
    '<body><svg viewbox="0 0 10 10" preserveaspectratio="xMidYMid meet" ' +
    'attributename="x" attributeType="CSS" stroke-width="1" ' +
    'xlink:href="#x" xml:lang="en" xmlns:xlink="' + XLinkNS + '" xmlns="' + SvgNS + '">' +
    '<foreignobject><div id="html-inside">x</div></foreignobject>' +
    '<foreignobject>dummy</foreignobject>' + // mismatched close below keeps a simple separate case out
    '</svg></body>');
  try
    Svg := FindFirst(Doc, SvgNS, 'svg');
    Check(Svg <> nil, 'SVG root namespace');
    Check(Svg.NamespaceURI = SvgNS, 'SVG namespaceURI');
    Check(Svg.HasAttributeNS('', 'viewBox'), 'SVG viewBox adjusted');
    Check(Svg.GetAttributeNS('', 'viewBox') = '0 0 10 10', 'SVG viewBox value');
    Check(not Svg.HasAttributeNS('', 'viewbox'), 'SVG viewBox no lowercase remnant');
    Check(Svg.HasAttributeNS('', 'preserveAspectRatio'), 'SVG preserveAspectRatio adjusted');
    Check(Svg.HasAttributeNS('', 'attributeName'), 'SVG attributeName adjusted');
    Check(Svg.HasAttributeNS('', 'attributeType'), 'SVG attributeType adjusted');
    Check(Svg.HasAttributeNS('', 'stroke-width'), 'SVG ordinary attr unchanged');
    Check(Svg.GetAttributeNS(XLinkNS, 'href') = '#x', 'XLink href namespace');
    Check(Svg.GetAttributeNS(XmlNS, 'lang') = 'en', 'XML lang namespace');
    Check(Svg.GetAttributeNS(XmlnsNS, 'xlink') = XLinkNS, 'XMLNS xlink namespace');
    Check(Svg.GetAttributeNS(XmlnsNS, 'xmlns') = SvgNS, 'XMLNS namespace attr');
    Check(Svg.GetAttributeNS(XLinkNS, 'HREF') = '', 'namespaced attr localName case');
  finally
    Doc.Free;
  end;

  Doc := TGpDocument.Parse(
    '<svg>' +
    '<altGlyph></altGlyph><animateColor></animateColor><animateMotion></animateMotion>' +
    '<animateTransform></animateTransform><clipPath></clipPath><feBlend></feBlend>' +
    '<feColorMatrix></feColorMatrix><feComponentTransfer></feComponentTransfer>' +
    '<feComposite></feComposite><feConvolveMatrix></feConvolveMatrix>' +
    '<feDiffuseLighting></feDiffuseLighting><feDisplacementMap></feDisplacementMap>' +
    '<feDistantLight></feDistantLight><feDropShadow></feDropShadow><feFlood></feFlood>' +
    '<feFuncA></feFuncA><feFuncB></feFuncB><feFuncG></feFuncG><feFuncR></feFuncR>' +
    '<feGaussianBlur></feGaussianBlur><feImage></feImage><feMerge></feMerge>' +
    '<feMergeNode></feMergeNode><feMorphology></feMorphology><feOffset></feOffset>' +
    '<fePointLight></fePointLight><feSpecularLighting></feSpecularLighting>' +
    '<feSpotLight></feSpotLight><feTile></feTile><feTurbulence></feTurbulence>' +
    '<foreignObject><div id="inside">x</div></foreignObject><glyphRef></glyphRef>' +
    '<linearGradient></linearGradient><radialGradient></radialGradient><textPath></textPath>' +
    '</svg>');
  try
    Check(FindFirst(Doc, SvgNS, 'altGlyph') <> nil, 'SVG tag altGlyph');
    Check(FindFirst(Doc, SvgNS, 'animateColor') <> nil, 'SVG tag animateColor');
    Check(FindFirst(Doc, SvgNS, 'animateMotion') <> nil, 'SVG tag animateMotion');
    Check(FindFirst(Doc, SvgNS, 'animateTransform') <> nil, 'SVG tag animateTransform');
    Check(FindFirst(Doc, SvgNS, 'clipPath') <> nil, 'SVG tag clipPath');
    Check(FindFirst(Doc, SvgNS, 'feBlend') <> nil, 'SVG tag feBlend');
    Check(FindFirst(Doc, SvgNS, 'feColorMatrix') <> nil, 'SVG tag feColorMatrix');
    Check(FindFirst(Doc, SvgNS, 'feComponentTransfer') <> nil, 'SVG tag feComponentTransfer');
    Check(FindFirst(Doc, SvgNS, 'feComposite') <> nil, 'SVG tag feComposite');
    Check(FindFirst(Doc, SvgNS, 'feConvolveMatrix') <> nil, 'SVG tag feConvolveMatrix');
    Check(FindFirst(Doc, SvgNS, 'feDiffuseLighting') <> nil, 'SVG tag feDiffuseLighting');
    Check(FindFirst(Doc, SvgNS, 'feDisplacementMap') <> nil, 'SVG tag feDisplacementMap');
    Check(FindFirst(Doc, SvgNS, 'feDistantLight') <> nil, 'SVG tag feDistantLight');
    Check(FindFirst(Doc, SvgNS, 'feDropShadow') <> nil, 'SVG tag feDropShadow');
    Check(FindFirst(Doc, SvgNS, 'feFlood') <> nil, 'SVG tag feFlood');
    Check(FindFirst(Doc, SvgNS, 'feFuncA') <> nil, 'SVG tag feFuncA');
    Check(FindFirst(Doc, SvgNS, 'feFuncB') <> nil, 'SVG tag feFuncB');
    Check(FindFirst(Doc, SvgNS, 'feFuncG') <> nil, 'SVG tag feFuncG');
    Check(FindFirst(Doc, SvgNS, 'feFuncR') <> nil, 'SVG tag feFuncR');
    Check(FindFirst(Doc, SvgNS, 'feGaussianBlur') <> nil, 'SVG tag feGaussianBlur');
    Check(FindFirst(Doc, SvgNS, 'feImage') <> nil, 'SVG tag feImage');
    Check(FindFirst(Doc, SvgNS, 'feMerge') <> nil, 'SVG tag feMerge');
    Check(FindFirst(Doc, SvgNS, 'feMergeNode') <> nil, 'SVG tag feMergeNode');
    Check(FindFirst(Doc, SvgNS, 'feMorphology') <> nil, 'SVG tag feMorphology');
    Check(FindFirst(Doc, SvgNS, 'feOffset') <> nil, 'SVG tag feOffset');
    Check(FindFirst(Doc, SvgNS, 'fePointLight') <> nil, 'SVG tag fePointLight');
    Check(FindFirst(Doc, SvgNS, 'feSpecularLighting') <> nil, 'SVG tag feSpecularLighting');
    Check(FindFirst(Doc, SvgNS, 'feSpotLight') <> nil, 'SVG tag feSpotLight');
    Check(FindFirst(Doc, SvgNS, 'feTile') <> nil, 'SVG tag feTile');
    Check(FindFirst(Doc, SvgNS, 'feTurbulence') <> nil, 'SVG tag feTurbulence');
    Check(FindFirst(Doc, SvgNS, 'foreignObject') <> nil, 'SVG tag foreignObject');
    Check(FindFirst(Doc, SvgNS, 'glyphRef') <> nil, 'SVG tag glyphRef');
    Check(FindFirst(Doc, SvgNS, 'linearGradient') <> nil, 'SVG tag linearGradient');
    Check(FindFirst(Doc, SvgNS, 'radialGradient') <> nil, 'SVG tag radialGradient');
    Check(FindFirst(Doc, SvgNS, 'textPath') <> nil, 'SVG tag textPath');
    Inside := FindFirst(Doc, XhtmlNS, 'div');
    Check(Inside <> nil, 'foreignObject HTML child');
    Check(Inside.Id = 'inside', 'foreignObject HTML child id');
  finally
    Doc.Free;
  end;

  Doc := TGpDocument.Parse(
    '<svg><circle id="c"></circle><p id="breakout">x</p><circle id="outside"></circle>' +
    '<svg><rect id="nested"></rect></svg><rect id="after-nested"></rect>' +
    '<![CDATA[x<y]]></svg>');
  try
    Check(FindFirst(Doc, SvgNS, 'circle') <> nil, 'SVG circle');
    Breakout := FindFirst(Doc, XhtmlNS, 'p');
    Check(Breakout <> nil, 'foreign breakout HTML p');
    Check(Breakout.Id = 'breakout', 'foreign breakout p id');
    Check(FindFirst(Doc, SvgNS, 'rect') <> nil, 'nested SVG rect'); // finds nested
  finally
    Doc.Free;
  end;

  Doc := TGpDocument.Parse(
    '<svg><title><b id="title-html"></b></title><desc><div id="desc-html"></div></desc></svg>');
  try
    Check(FindFirst(Doc, SvgNS, 'title') <> nil, 'SVG title');
    Check(FindFirst(Doc, SvgNS, 'desc') <> nil, 'SVG desc');
    Check(FindFirst(Doc, XhtmlNS, 'b') <> nil, 'SVG title HTML integration');
    Check(FindFirst(Doc, XhtmlNS, 'div') <> nil, 'SVG desc HTML integration');
  finally
    Doc.Free;
  end;

  // Breakout checks separately verify which SVG nodes remain inside/outside.
  Doc := TGpDocument.Parse('<svg><circle></circle><p></p><circle id="outside"></circle></svg>');
  try
    E := FindFirst(Doc, XhtmlNS, 'p');
    Check(E <> nil, 'breakout p exists');
    Check(E.Parent <> nil, 'breakout p parent');
    Check(TGpElement(E.Parent).NamespaceURI <> SvgNS, 'breakout p not inside SVG');
    E := FindFirst(Doc, SvgNS, 'circle');
    Check(E <> nil, 'circle before breakout');
  finally
    Doc.Free;
  end;

  Doc := TGpDocument.Parse(
    '<math definitionurl="x"><mi><b id="mi-html">x</b></mi><mo>+</mo><mn>1</mn>' +
    '<ms>s</ms><mtext><i id="mtext-html">y</i></mtext>' +
    '<annotation-xml encoding="text/html"><div id="annotation-html">z</div></annotation-xml>' +
    '<annotation-xml encoding="application/xhtml+xml"><span id="annotation-xhtml">z</span></annotation-xml>' +
    '</math>');
  try
    Math := FindFirst(Doc, MathMLNS, 'math');
    Check(Math <> nil, 'MathML root');
    Check(Math.NamespaceURI = MathMLNS, 'MathML namespaceURI');
    Check(Math.GetAttributeNS('', 'definitionURL') = 'x', 'MathML definitionURL adjusted');
    Check(not Math.HasAttributeNS('', 'definitionurl'), 'MathML definitionurl no lowercase remnant');
    Check(FindFirst(Doc, MathMLNS, 'mi') <> nil, 'MathML mi');
    Check(FindFirst(Doc, MathMLNS, 'mo') <> nil, 'MathML mo');
    Check(FindFirst(Doc, MathMLNS, 'mn') <> nil, 'MathML mn');
    Check(FindFirst(Doc, MathMLNS, 'ms') <> nil, 'MathML ms');
    Check(FindFirst(Doc, MathMLNS, 'mtext') <> nil, 'MathML mtext');
    Check(FindFirst(Doc, XhtmlNS, 'b') <> nil, 'MathML mi HTML integration');
    Check(FindFirst(Doc, XhtmlNS, 'i') <> nil, 'MathML mtext HTML integration');
    Check(FindFirst(Doc, XhtmlNS, 'div') <> nil, 'annotation-xml text/html');
    Check(FindFirst(Doc, XhtmlNS, 'span') <> nil, 'annotation-xml XHTML');
    Check(FindFirst(Doc, MathMLNS, 'annotation-xml') <> nil, 'annotation-xml element');
  finally
    Doc.Free;
  end;

  // Foreign attr adjustment names + namespaced attr fields on SVG.
  Doc := TGpDocument.Parse('<svg xlink:href="a" xml:space="preserve" xmlns="x" xmlns:xlink="y" viewbox="z"></svg>');
  try
    Svg := FindFirst(Doc, SvgNS, 'svg');
    Check(Svg <> nil, 'attr adjustment root');
    for Attr in Svg.Attributes do
    begin
      if Attr.Name = 'xlink:href' then
      begin
        Check(Attr.NamespaceURI = XLinkNS, 'xlink:href attr namespace');
        Check(Attr.Prefix = 'xlink', 'xlink:href attr prefix');
        Check(Attr.LocalName = 'href', 'xlink:href attr localName');
      end
      else if Attr.Name = 'xml:space' then
      begin
        Check(Attr.NamespaceURI = XmlNS, 'xml:space attr namespace');
        Check(Attr.Prefix = 'xml', 'xml:space attr prefix');
        Check(Attr.LocalName = 'space', 'xml:space attr localName');
      end
      else if Attr.Name = 'xmlns' then
      begin
        Check(Attr.NamespaceURI = XmlnsNS, 'xmlns attr namespace');
        Check(Attr.LocalName = 'xmlns', 'xmlns attr localName');
      end
      else if Attr.Name = 'xmlns:xlink' then
      begin
        Check(Attr.NamespaceURI = XmlnsNS, 'xmlns:xlink attr namespace');
        Check(Attr.Prefix = 'xmlns', 'xmlns:xlink attr prefix');
        Check(Attr.LocalName = 'xlink', 'xmlns:xlink attr localName');
      end;
    end;
  finally
    Doc.Free;
  end;

  // Clone + serialization retain namespaces, adjusted case, and raw-text namespace checks.
  Doc := TGpDocument.Parse('<svg viewbox="0 0 1 1" xlink:href="#x"><foreignObject><div>x</div></foreignObject></svg>');
  try
    Svg := FindFirst(Doc, SvgNS, 'svg');
    Check(Svg <> nil, 'clone root');
    Check(Svg.OuterHTML.Contains('viewBox'), 'serialize viewBox got ' + Svg.OuterHTML);
    Check(Svg.OuterHTML.Contains('xlink:href'), 'serialize namespaced attr');
    Check(Svg.OuterHTML.Contains('<foreignObject>'), 'serialize foreignObject');
    Cloned := TGpElement(Svg.Clone(True));
    try
      Check(Cloned.NamespaceURI = SvgNS, 'cloned namespaceURI');
      Check(Cloned.GetAttributeNS('', 'viewBox') = '0 0 1 1', 'cloned viewBox');
      Check(Cloned.GetAttributeNS(XLinkNS, 'href') = '#x', 'cloned namespaced attr');
      Check(FindFirst(Cloned, XhtmlNS, 'div') <> nil, 'cloned foreignObject HTML');
    finally
      Cloned.Free;
    end;
  finally
    Doc.Free;
  end;

  // Namespaced SVG link/script are not treated as HTML void/raw-text elements.
  Doc := TGpDocument.Parse('<svg><link></link><script>a&amp;b</script><style>a&amp;b</style></svg>');
  try
    Svg := FindFirst(Doc, SvgNS, 'svg');
    Check(Svg <> nil, 'raw namespace root');
    Check(FindFirst(Doc, SvgNS, 'link') <> nil, 'SVG link');
    Check(Svg.InnerHTML.Contains('<link></link>'), 'SVG link end tag serialization');
  finally
    Doc.Free;
  end;

  // Fragment parsing uses the context element's namespace + local name.
  Doc := TGpDocument.Create;
  try
    Svg := Doc.CreateElementNS(SvgNS, 'svg');
    try
      Svg.InnerHTML := '<rect viewbox="0 0 1 1" xlink:href="#x"></rect>' +
        '<foreignObject><div id="fragment-html">x</div></foreignObject>';
      E := FindFirst(Svg, SvgNS, 'rect');
      Check(E <> nil, 'SVG fragment rect');
      Check(E.GetAttributeNS('', 'viewBox') = '0 0 1 1', 'SVG fragment viewBox adjustment');
      Check(E.GetAttributeNS(XLinkNS, 'href') = '#x', 'SVG fragment namespaced attr');
      Check(FindFirst(Svg, XhtmlNS, 'div') <> nil, 'SVG fragment foreignObject');
    finally
      Svg.Free;
    end;

    Svg := Doc.CreateElementNS(SvgNS, 'title');
    try
      Svg.InnerHTML := '<b id="fragment-title">x</b>';
      Check(FindFirst(Svg, XhtmlNS, 'b') <> nil, 'SVG title fragment HTML integration');
    finally
      Svg.Free;
    end;

    Math := Doc.CreateElementNS(MathMLNS, 'mtext');
    try
      Math.InnerHTML := '<i id="fragment-mtext">x</i>';
      Check(FindFirst(Math, XhtmlNS, 'i') <> nil, 'MathML mtext fragment HTML integration');
    finally
      Math.Free;
    end;

    Math := Doc.CreateElementNS(MathMLNS, 'annotation-xml');
    try
      Math.SetAttribute('encoding', 'text/html');
      Math.InnerHTML := '<div id="fragment-annotation">x</div>';
      Check(FindFirst(Math, XhtmlNS, 'div') <> nil, 'annotation-xml fragment HTML integration');
    finally
      Math.Free;
    end;
  finally
    Doc.Free;
  end;

  Doc := TGpDocument.Parse('<a><svg><tr><input></a>');
  try
    Check(FindFirst(Doc, SvgNS, 'svg') <> nil, 'adoption01#13 SVG namespace');
    Check(FindFirst(Doc, SvgNS, 'tr') <> nil, 'adoption01#13 SVG tr');
    Check(FindFirst(Doc, SvgNS, 'input') <> nil, 'adoption01#13 SVG input got ' + Doc.OuterHTML);
  finally
    Doc.Free;
  end;

  Writeln('GpHtml23fTests PASS');
end.
