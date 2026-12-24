{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpDomW1Tests;

// PLAN W1: behavior of the DOM core members implemented for real (not the
// staged stubs, which GpWebIdlConformanceTests only checks for presence):
// Node, ParentNode/ChildNode, CharacterData/Text, Element, Document,
// DOMImplementation, DOMException, StaticRange, ShadowRoot/fragments,
// HyperlinkElementUtils, options/form-controls collections, RadioNodeList,
// HTMLCollection.namedItem, MutationRecord.attributeNamespace.
// PLAN 64.c: Document cookies/domain, hasFocus, createTouch/createTouchList,
// NodeIterator.Detach (the geometry families are covered in GpViewport52Tests).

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
  Gp.Events in '..\..\src\Gp.Events\Gp.Events.pas',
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
  Gp.Types in '..\..\src\Gp.Base\Gp.Types.pas';

procedure Check(Condition: Boolean; const Name: string);
begin
  if not Condition then begin Writeln('FAIL ', Name); Halt(1); end;
end;

procedure NoopCb(const ARecord: TGpMutationRecord; AObserver: TGpMutationObserver);
begin
end;

procedure TestNode;
var
  Doc: TGpDocument;
  Body, Svg, P: TGpElement;
  T: TGpText;
  C: TGpNode;
  Host: TGpElement;
  SR: TGpShadowRoot;
  Inner: TGpElement;
begin
  Doc := TGpDocument.Parse('<!DOCTYPE html><body><p id=p>a<!--c--></p>' +
    '<svg xmlns:xlink="http://www.w3.org/1999/xlink"><g/></svg></body>');
  try
    Body := Doc.Body;
    P := Doc.GetElementById('p');
    T := TGpText(P.FirstChild);
    Check((Doc.NodeType = GP_DOCUMENT_NODE) and (Doc.NodeName = '#document'), 'document nodeType/nodeName');
    Check((P.NodeType = GP_ELEMENT_NODE) and (P.NodeName = 'P'), 'HTML element nodeName uppercase');
    Check((T.NodeType = GP_TEXT_NODE) and (T.NodeName = '#text') and (T.NodeValue = 'a'), 'text node');
    Check((P.LastChild.NodeType = GP_COMMENT_NODE) and (P.LastChild.NodeName = '#comment'), 'comment node');
    Check((Doc.Doctype <> nil) and (Doc.Doctype.NodeType = GP_DOCUMENT_TYPE_NODE) and
      (Doc.Doctype.NodeName = 'html'), 'doctype node');
    Check(P.NodeValue = '', 'element nodeValue null');
    T.NodeValue := 'b';
    Check(P.TextContent = 'b', 'nodeValue setter');
    P.NodeValue := 'ignored';
    Check(P.TextContent = 'b', 'element nodeValue setter no-op');
    Check(P.ParentNode = Body, 'parentNode');
    Check(P.IsConnected, 'isConnected');
    var Loose := Doc.CreateElement('x');
    Check(not Loose.IsConnected, 'detached not connected');
    Loose.Free;
    Check(P.HasChildNodes and not TGpNode(T).HasChildNodes, 'hasChildNodes');
    Check(P.GetRootNode = Doc, 'getRootNode');
    Check(P.BaseURI = 'about:blank', 'baseURI');

    Svg := Body.QuerySelector('svg');
    Check(Svg.NodeName = 'svg', 'SVG nodeName keeps case');
    Check(Svg.LookupNamespaceURI('xlink') = 'http://www.w3.org/1999/xlink', 'lookupNamespaceURI xmlns:prefix');
    Check(Svg.LookupPrefix('http://www.w3.org/1999/xlink') = 'xlink', 'lookupPrefix');
    Check(Svg.FirstChild.LookupNamespaceURI('xml') = 'http://www.w3.org/XML/1998/namespace', 'lookup xml prefix');
    Check(Svg.LookupNamespaceURI('nope') = '', 'lookupNamespaceURI unknown');
    Check(not P.IsDefaultNamespace('http://www.w3.org/2000/svg'), 'isDefaultNamespace false');

    C := P.CloneNode;
    try
      Check((C.ChildCount = 0) and (TGpElement(C).Id = 'p'), 'cloneNode shallow');
    finally
      C.Free;
    end;
    C := P.CloneNode(True);
    try
      Check(C.ChildCount = 2, 'cloneNode deep');
    finally
      C.Free;
    end;

    // getRootNode composed / isConnected through a shadow root
    Host := Doc.CreateElement('div');
    Body.AppendChild(Host);
    SR := Host.AttachShadow;
    Inner := Doc.CreateElement('span');
    SR.AppendChild(Inner);
    Check(Inner.GetRootNode = SR, 'getRootNode stops at shadow root');
    Check(Inner.GetRootNode(True) = Doc, 'getRootNode composed');
    Check(Inner.IsConnected, 'shadow-tree node connected');
  finally
    Doc.Free;
  end;
end;

procedure TestParentChildNode;
var
  Doc: TGpDocument;
  Ul, A, B, Cc, D: TGpElement;
  T: TGpText;
begin
  Doc := TGpDocument.Parse('<body><ul id=u>x<li id=a></li> <li id=b></li>y</ul></body>');
  try
    Ul := Doc.GetElementById('u');
    A := Doc.GetElementById('a');
    B := Doc.GetElementById('b');
    Check((Ul.FirstElementChild = A) and (Ul.LastElementChild = B) and (Ul.ChildElementCount = 2),
      'first/lastElementChild, childElementCount');
    Check((A.NextElementSibling = B) and (B.PreviousElementSibling = A) and
      (A.PreviousElementSibling = nil), 'element siblings');
    Cc := Doc.CreateElement('li');
    Cc.Id := 'c';
    A.Before([Cc]);
    Check(A.PreviousElementSibling = Cc, 'before');
    D := Doc.CreateElement('li');
    D.Id := 'd';
    B.After([D]);
    Check(B.NextElementSibling = D, 'after');
    // after() with a following sibling that is itself among the inserted nodes
    A.After([B]);
    Check(A.NextElementSibling = B, 'after with node already following');
    Ul.MoveBefore(D, Cc);
    Check(Ul.FirstElementChild = D, 'moveBefore');
    // replaceChildren keeps a node that is among the replacements
    T := Doc.CreateTextNode('t');
    Ul.ReplaceChildren([B, T]);
    Check((Ul.ChildCount = 2) and (Ul.FirstChild = B) and (Ul.LastChild = T), 'replaceChildren');
    Check(Doc.GetElementById('a') = nil, 'replaceChildren removed old children');
  finally
    Doc.Free;
  end;
end;

procedure TestCharacterData;
var
  Doc: TGpDocument;
  P: TGpElement;
  T, Tail, Free_: TGpText;
  Obs: TGpMutationObserver;
  Init: TGpMutationObserverInit;
begin
  Doc := TGpDocument.Parse('<body><p>hello</p></body>');
  try
    P := Doc.QuerySelector('p');
    T := TGpText(P.FirstChild);
    Check(T.Length = 5, 'length');
    Check(T.SubstringData(1, 3) = 'ell', 'substringData');
    Check(T.SubstringData(3, 100) = 'lo', 'substringData clamps count');
    Check(T.SubstringData(9, 1) = '', 'substringData past end');
    Obs := TGpMutationObserver.Create(NoopCb);
    try
      Init := TGpMutationObserverInit.Default;
      Init.CharacterData := True;
      Init.CharacterDataOldValue := True;
      Init.Subtree := True;
      Obs.Observe(P, Init);
      T.AppendData('!');
      T.InsertData(0, '>');
      T.DeleteData(1, 1);
      T.ReplaceData(0, 1, '<<');
      Check(T.Data = '<<ello!', 'append/insert/delete/replace');
      T.ReplaceData(99, 0, 'x');
      Check(T.Data = '<<ello!', 'replaceData past end no-op');
      Check(System.Length(Obs.TakeRecords) = 4, 'one characterData record per change');
      Obs.Disconnect;
    finally
      Obs.Free;
    end;

    // splitText + wholeText
    T.Data := 'abcdef';
    Tail := T.SplitText(2);
    Check((T.Data = 'ab') and (Tail.Data = 'cdef') and (T.NextSibling = Tail), 'splitText');
    Check(T.WholeText = 'abcdef', 'wholeText joins adjacent text');
    Check(T.SplitText(99) = nil, 'splitText past end nil');
    Free_ := Doc.CreateTextNode('xyz');
    Tail := Free_.SplitText(1);
    Check((Free_.Data = 'x') and (Tail.Data = 'yz') and (Tail.Parent = nil), 'splitText detached');
    Tail.Free;
    Free_.Free;
  finally
    Doc.Free;
  end;
end;

procedure TestElement;
var
  Doc: TGpDocument;
  Root, E, X: TGpElement;
  Coll: TGpHTMLCollection;
begin
  Doc := TGpDocument.Parse('<body><div id=r><span id=s part="a b" slot=z></span></div>' +
    '<svg><g/><g/></svg><a id=lnk href=x>l</a><p hidden><b id=hb></b></p></body>');
  try
    Root := Doc.GetElementById('r');
    E := Doc.GetElementById('s');
    Check(E.WebkitMatchesSelector('#r > span'), 'webkitMatchesSelector');
    Check((E.Part.Length = 2) and E.Part.Contains('b'), 'part token list');
    E.Part.Add(['c']);
    Check(E.GetAttributeOrDefault('part', '') = 'a b c', 'part writes attribute');
    Check(not E.ClassList.Supports('x'), 'DOMTokenList.supports staged false');
    Check(E.Slot = 'z', 'slot reflection');
    Coll := Doc.Body.GetElementsByTagNameNS('http://www.w3.org/2000/svg', 'g');
    try
      Check(Coll.Length = 2, 'getElementsByTagNameNS');
    finally
      Coll.Free;
    end;
    Coll := Doc.Body.GetElementsByTagNameNS('*', 'span');
    try
      Check(Coll.Length = 1, 'getElementsByTagNameNS wildcard');
    finally
      Coll.Free;
    end;

    X := Doc.CreateElement('i');
    Check(E.InsertAdjacentElement('beforebegin', X) = X, 'insertAdjacentElement beforebegin');
    Check(E.PreviousSibling = X, 'beforebegin position');
    X := Doc.CreateElement('i');
    E.InsertAdjacentElement('afterend', X);
    Check(E.NextSibling = X, 'afterend position');
    X := Doc.CreateElement('i');
    E.InsertAdjacentElement('afterbegin', X);
    Check(E.FirstChild = X, 'afterbegin position');
    X := Doc.CreateElement('i');
    E.InsertAdjacentElement('beforeend', X);
    Check(E.LastChild = X, 'beforeend position');
    X := Doc.CreateElement('i');
    Check(E.InsertAdjacentElement('bogus', X) = nil, 'insertAdjacentElement invalid');
    X.Free;
    E.InsertAdjacentText('beforeend', 'txt');
    Check(E.LastChild.TextContent = 'txt', 'insertAdjacentText');
    E.InsertAdjacentText('bogus', 'never'); // freed internally (leak check)

    Check(Root.CheckVisibility, 'checkVisibility visible');
    Check(not Doc.GetElementById('hb').CheckVisibility, 'checkVisibility hidden ancestor');
    X := Doc.CreateElement('q');
    Check(not X.CheckVisibility, 'checkVisibility disconnected');
    X.Free;

    Check(Doc.GetElementById('lnk').TabIndex = 0, 'tabIndex a[href] default 0');
    Check(Root.TabIndex = -1, 'tabIndex div default -1');
    Root.TabIndex := 3;
    Check((Root.TabIndex = 3) and (Root.GetAttributeOrDefault('tabindex', '') = '3'), 'tabIndex reflect');
    Root.Autofocus := True;
    Check(Root.HasAttribute('autofocus') and Root.Autofocus, 'autofocus reflect');

    Root.SetHTMLUnsafe('<b>x</b>');
    Check(Root.GetHTML = '<b>x</b>', 'setHTMLUnsafe/getHTML');
    Root.SetHTML('<i onclick="x">y</i>');
    Check(Root.GetHTML = '<i>y</i>', 'setHTML sanitizes (W2)');
  finally
    Doc.Free;
  end;
end;

procedure TestCollections;
var
  Doc: TGpDocument;
  Coll: TGpHTMLCollection;
begin
  Doc := TGpDocument.Parse('<body><img id=i1><a name=n1 href=h>a</a><a id=a2>b</a>' +
    '<area href=x><form name=f></form><script></script><embed><input name=q></body>');
  try
    Check(Doc.Images.Length = 1, 'images');
    Check(Doc.Links.Length = 2, 'links (a/area with href)');
    Check(Doc.Anchors.Length = 1, 'anchors (a with name)');
    Check(Doc.Forms.Length = 1, 'forms');
    Check(Doc.Scripts.Length = 1, 'scripts');
    Check((Doc.Embeds.Length = 1) and (Doc.Plugins.Length = 1), 'embeds/plugins');
    Check(Doc.Applets.Length = 0, 'applets empty');
    Check(Doc.All.Length = 11, 'all elements (html, head, body + 8): ' + IntToStr(Doc.All.Length));
    Check(Doc.Images = Doc.Images, 'collections are document-owned singletons');
    Doc.Body.AppendChild(Doc.CreateElement('img'));
    Check(Doc.Images.Length = 2, 'collections live');
    Check(Doc.All.NamedItem('a2').Id = 'a2', 'namedItem by id');
    Check(Doc.All.NamedItem('f').LocalName = 'form', 'namedItem by name');
    Check(Doc.All.NamedItem('nope') = nil, 'namedItem absent');
    Coll := Doc.Body.Children;
    Check(Coll.NamedItem('q').LocalName = 'input', 'children namedItem');
    Check(System.Length(Doc.GetElementsByName('q')) = 1, 'getElementsByName');
  finally
    Doc.Free;
  end;
end;

procedure TestDocument;
var
  Doc, D2, H: TGpDocument;
  E, N: TGpElement;
  Ev: TGpEvent;
  Imported: TGpNode;
  X: TGpXMLDocument;
  DT: TGpDocumentType;
begin
  Doc := TGpDocument.Parse('<html dir=rtl><body text=red><p id=p>x</p></body></html>');
  try
    Check(Doc.CompatMode = 'BackCompat', 'compatMode quirks (no doctype)');
    Check((Doc.CharacterSet = 'UTF-8') and (Doc.Charset = 'UTF-8') and (Doc.InputEncoding = 'UTF-8'),
      'characterSet');
    Check(Doc.ContentType = 'text/html', 'contentType');
    Check(Doc.Doctype = nil, 'no doctype');
    Check(Doc.DocumentURI = 'about:blank', 'documentURI');
    Check(Doc.Domain = '', 'domain of about:blank');
    Check(Doc.Dir = 'rtl', 'dir reflects html element');
    Doc.Dir := 'ltr';
    Check(Doc.DocumentElement.Dir = 'ltr', 'dir setter');
    Check(Doc.FgColor = 'red', 'fgColor reflects body text');
    Doc.BgColor := 'blue';
    Check(Doc.Body.GetAttributeOrDefault('bgcolor', '') = 'blue', 'bgColor setter');
    Check(Doc.ScrollingElement = Doc.Body, 'scrollingElement quirks = body');
    Check(Doc.ActiveElement = Doc.Body, 'activeElement body');
    Check(Doc.RootElement = nil, 'rootElement non-SVG nil');
    Check(Doc.Hidden and (Doc.VisibilityState = 'hidden'), 'no browsing context: hidden');
    Check((System.Length(Doc.LastModified) = 19) and (Doc.LastModified[3] = '/'), 'lastModified format');
    Check(Doc.Cookie = '', 'cookie empty initially');
    Doc.Cookie := 'a=1';
    Check(Doc.Cookie = 'a=1', 'cookie set/get');
    Doc.Cookie := 'b=2; Path=/';
    Check(Doc.Cookie = 'a=1; b=2', 'cookie appends, attributes ignored');
    Doc.Cookie := 'a=3';
    Check(Doc.Cookie = 'a=3; b=2', 'cookie same name replaces');
    Doc.Domain := 'example.com';
    Check(Doc.Domain = 'example.com', 'domain set/get (relaxation is 57)');
    Check(Doc.StyleSheetSets.Length = 0, 'styleSheetSets empty');

    // createEvent
    Ev := Doc.CreateEvent('HTMLEvents');
    Check((Ev <> nil) and (Ev.ClassType = TGpEvent), 'createEvent HTMLEvents');
    Ev.Free;
    Ev := Doc.CreateEvent('MouseEvent');
    Check(Ev is TGpMouseEvent, 'createEvent MouseEvent');
    Ev.Free;
    Ev := Doc.CreateEvent('customevent');
    Check(Ev is TGpCustomEvent, 'createEvent case-insensitive');
    Ev.Free;
    Check(Doc.CreateEvent('NoSuchEvent') = nil, 'createEvent unsupported nil');

    // importNode / adoptNode
    D2 := TGpDocument.Parse('<body><div id=d><b>z</b></div></body>');
    try
      E := D2.GetElementById('d');
      Imported := Doc.ImportNode(E, True);
      Check((Imported <> nil) and (Imported.OwnerDocument = Doc) and (Imported.ChildCount = 1) and
        (E.Parent <> nil), 'importNode copies, source untouched');
      Doc.Body.AppendChild(Imported);
      Check(Doc.AdoptNode(E) = E, 'adoptNode returns node');
      Check((E.Parent = nil) and (E.OwnerDocument = Doc), 'adoptNode detaches and re-homes');
      Doc.Body.AppendChild(E);
      Check(Doc.ImportNode(D2) = nil, 'importNode document refused');
    finally
      D2.Free;
    end;

    // parseHTMLUnsafe / parseHTML
    H := TGpDocument.ParseHTMLUnsafe('<p>q</p>');
    try
      Check(H.QuerySelector('p').TextContent = 'q', 'parseHTMLUnsafe');
    finally
      H.Free;
    end;
    H := TGpDocument.ParseHTML('<p>q</p><script>x</script>');
    try
      Check((H.QuerySelector('p') <> nil) and (H.QuerySelector('script') = nil), 'parseHTML sanitizes (W2)');
    finally
      H.Free;
    end;
  finally
    Doc.Free;
  end;

  // document.open/write/close
  Doc := TGpDocument.Parse('<body><p>old</p></body>');
  try
    Doc.Open;
    Check(Doc.FirstChild = nil, 'open clears');
    Doc.Write('<!DOCTYPE html><title>T</title>');
    Doc.Writeln('<p id=n>new</p>');
    Doc.Close;
    Check((Doc.GetElementById('n') <> nil) and (Doc.Title = 'T'), 'write/close parses into document');
    Check((Doc.CompatMode = 'CSS1Compat') and (Doc.ReadyState = gpReadyComplete), 'write/close mode + readyState');
    Check(Doc.ScrollingElement = Doc.DocumentElement, 'scrollingElement standards = html');
    Doc.Write('<p>again</p>'); // write without open re-opens
    Doc.Close;
    Check(Doc.QuerySelector('p').TextContent = 'again', 'write without open opens');
  finally
    Doc.Free;
  end;

  // DOMImplementation
  Doc := TGpDocument.Create;
  try
    Check(Doc.&Implementation = Doc.&Implementation, 'implementation document-owned');
    Check(Doc.&Implementation.HasFeature, 'hasFeature');
    H := Doc.&Implementation.CreateHTMLDocument('Hi');
    try
      Check((H.Title = 'Hi') and (H.Body <> nil) and (H.Doctype <> nil) and (H.CompatMode = 'CSS1Compat'),
        'createHTMLDocument');
    finally
      H.Free;
    end;
    DT := Doc.&Implementation.CreateDocumentType('svg', '-//W3C//DTD SVG 1.1//EN', 'x.dtd');
    Check((DT.Name = 'svg') and (DT.PublicId = '-//W3C//DTD SVG 1.1//EN') and (DT.OwnerDocument = Doc),
      'createDocumentType');
    X := Doc.&Implementation.CreateDocument('http://www.w3.org/2000/svg', 'svg', DT);
    try
      Check((X.ContentType = 'image/svg+xml') and (X.Doctype = DT) and (X.DocumentElement <> nil) and
        (X.DocumentElement.NamespaceURI = 'http://www.w3.org/2000/svg'), 'createDocument');
      Check(X.RootElement = X.DocumentElement, 'rootElement SVG');
    finally
      X.Free;
    end;
    X := TGpXMLDocument.Create;
    Check(X.ContentType = 'application/xml', 'XMLDocument contentType');
    X.Free;
    N := Doc.CreateElement('n');
    N.Free;
  finally
    Doc.Free;
  end;
end;

procedure TestValueClasses;
var
  Ex: TGpDOMException;
  Q: TGpQuotaExceededError;
  L: TGpDOMStringList;
  Doc: TGpDocument;
  SR: TGpStaticRange;
  R: TGpRange;
begin
  Ex := TGpDOMException.Create('bad', 'NotFoundError');
  try
    Check((Ex.Name = 'NotFoundError') and (Ex.Message = 'bad') and (Ex.Code = 8), 'DOMException code');
    Check(Ex.ToString = 'NotFoundError: bad', 'DOMException toString');
    Check((Ex.Result = 0) and (Ex.Filename = '') and (Ex.Data = nil), 'ExceptionMembers defaults');
  finally
    Ex.Free;
  end;
  Ex := TGpDOMException.Create;
  try
    Check((Ex.Name = 'Error') and (Ex.Code = 0), 'DOMException defaults');
  finally
    Ex.Free;
  end;
  Q := TGpQuotaExceededError.Create('full', 10, 20);
  try
    Check((Q.Code = 22) and Q.HasQuota and (Q.Quota = 10) and (Q.Requested = 20), 'QuotaExceededError');
  finally
    Q.Free;
  end;
  L := TGpDOMStringList.Create(['a', 'b']);
  try
    Check((L.Length = 2) and (L.Item(1) = 'b') and (L.Item(5) = '') and L.Contains('a') and
      not L.Contains('c'), 'DOMStringList');
  finally
    L.Free;
  end;
  Doc := TGpDocument.Parse('<body><p>abc</p></body>');
  try
    SR := TGpStaticRange.Create(Doc.Body, 0, Doc.Body, 0);
    try
      Check(SR.Collapsed and (SR.StartContainer = Doc.Body), 'StaticRange');
    finally
      SR.Free;
    end;
    R := Doc.CreateRange;
    try
      R.SelectNodeContents(Doc.QuerySelector('p'));
      Check(not R.Collapsed and (R.EndOffset = 1), 'Range via AbstractRange');
      R.Collapse(True);
      Check(R.Collapsed, 'Range collapse');
    finally
      R.Free;
    end;
  finally
    Doc.Free;
  end;
end;

procedure TestFragmentsAndShadow;
var
  Doc: TGpDocument;
  F: TGpDocumentFragment;
  Host: TGpElement;
  SR: TGpShadowRoot;
begin
  Doc := TGpDocument.Create;
  try
    F := Doc.CreateDocumentFragment;
    try
      F.AppendChild(Doc.CreateElement('div'));
      TGpElement(F.FirstChild).Id := 'x';
      TGpElement(F.FirstChild).AppendChild(Doc.CreateElement('span'));
      Check(F.GetElementById('x') = F.FirstChild, 'fragment getElementById');
      Check(F.QuerySelector('span') <> nil, 'fragment querySelector');
      Check(System.Length(F.QuerySelectorAll('div, span')) = 2, 'fragment querySelectorAll');
      Check(F.FirstElementChild = F.FirstChild, 'fragment firstElementChild');
    finally
      F.Free;
    end;
    Host := Doc.CreateElement('div');
    Doc.AppendChild(Host);
    SR := Host.AttachShadow;
    SR.SetHTMLUnsafe('<i id=k>k</i>');
    Check((SR.GetHTML = '<i id="k">k</i>') and (SR.GetElementById('k') <> nil), 'shadow setHTMLUnsafe/getHTML');
    SR.SetHTML('<b id=x>no</b>');
    Check(SR.GetHTML = '<b>no</b>', 'shadow setHTML sanitizes (W2)');
    SR.Clonable := True;
    SR.DelegatesFocus := True;
    Check(SR.Clonable and SR.DelegatesFocus and not SR.Serializable, 'shadow init flags');
  finally
    Doc.Free;
  end;
end;

procedure TestHyperlink;
var
  Doc: TGpDocument;
  A: TGpHTMLAnchorElement;
  Ar: TGpHTMLAreaElement;
begin
  Doc := TGpDocument.Parse('<body><a id=a href="https://user:pw@example.com:8080/p/q?x=1#frag">l</a>' +
    '<area id=ar href="http://h.test/z"><a id=bad href="http://[">b</a><a id=none>c</a></body>');
  try
    A := TGpHTMLAnchorElement(Doc.GetElementById('a'));
    Check(A.Protocol = 'https:', 'protocol');
    Check((A.Username = 'user') and (A.Password = 'pw'), 'username/password');
    Check((A.Host = 'example.com:8080') and (A.Hostname = 'example.com') and (A.Port = '8080'), 'host parts');
    Check((A.Pathname = '/p/q') and (A.Search = '?x=1') and (A.Hash = '#frag'), 'path/search/hash');
    Check(A.Origin = 'https://example.com:8080', 'origin');
    A.Hash := 'top';
    Check(A.Hash = '#top', 'hash setter');
    A.Search := '?y=2';
    Check(A.Search = '?y=2', 'search setter');
    A.Pathname := 'r';
    Check(A.Pathname = '/r', 'pathname setter adds slash');
    A.Port := '9090';
    Check(A.Port = '9090', 'port setter');
    A.Hostname := 'other.test';
    Check(A.Hostname = 'other.test', 'hostname setter');
    A.Protocol := 'http:';
    Check((A.Protocol = 'http:') and (A.Href = 'http://user:pw@other.test:9090/r?y=2#top'), 'protocol setter');
    A.Hreflang := 'en';
    A.&Type := 'text/html';
    Check((A.Hreflang = 'en') and (A.GetAttributeOrDefault('type', '') = 'text/html'), 'hreflang/type');

    Ar := TGpHTMLAreaElement(Doc.GetElementById('ar'));
    Check((Ar.Host = 'h.test') and (Ar.Port = '') and (Ar.Pathname = '/z'), 'area URL parts');

    A := TGpHTMLAnchorElement(Doc.GetElementById('bad'));
    Check((A.Protocol = ':') and (A.Host = ''), 'unparsable href');
    A.Hash := 'x';
    Check(A.GetAttributeOrDefault('href', '') = 'http://[', 'setter on unparsable href no-op');
    A := TGpHTMLAnchorElement(Doc.GetElementById('none'));
    Check((A.Protocol = ':') and (A.Pathname = ''), 'no href');
  finally
    Doc.Free;
  end;
end;

procedure TestFormCollections;
var
  Doc: TGpDocument;
  Sel: TGpHTMLSelectElement;
  Opts: TGpHTMLOptionsCollection;
  O: TGpElement;
  Form: TGpHTMLFormElement;
  R: TGpRadioNodeList;
begin
  Doc := TGpDocument.Parse('<body><form id=f><select id=s><option>a</option><option>b</option></select>' +
    '<input type=radio name=c value=1><input type=radio name=c value=2 checked>' +
    '<input type=image name=img><textarea></textarea><fieldset></fieldset></form></body>');
  try
    Sel := TGpHTMLSelectElement(Doc.GetElementById('s'));
    Opts := Sel.Options;
    try
      Check(Opts.Length = 2, 'options length');
      O := Doc.CreateElement('option');
      O.TextContent := 'c';
      Opts.Add(O, Opts.Item(0));
      Check((Opts.Length = 3) and (Opts.Item(0) = O), 'options add before');
      Opts.Add(Doc.CreateElement('option'));
      Check(Opts.Length = 4, 'options add append');
      Opts.SelectedIndex := 2;
      Check(Sel.SelectedIndex = 2, 'options selectedIndex');
      Opts.Remove(0);
      Check((Opts.Length = 3) and (Opts.Item(0).TextContent = 'a'), 'options remove');
      Opts.Remove(42); // out of range: no-op
      Opts.Length := 1;
      Check(Sel.Length = 1, 'options length setter truncates');
    finally
      Opts.Free;
    end;

    Form := TGpHTMLFormElement(Doc.GetElementById('f'));
    Check(Form.Elements = Form.Elements, 'form.elements form-owned');
    Check(Form.Elements.Length = 5, 'form controls exclude image input: ' + IntToStr(Form.Elements.Length));
    Check(Form.Elements.NamedItem('c') <> nil, 'form controls namedItem');
    R := Form.Elements.NamedItems('c');
    try
      Check((R.Length = 2) and (R.Value = '2'), 'RadioNodeList value');
      R.Value := '1';
      Check((R.Value = '1') and TGpHTMLInputElement(R.Item(0)).Checked, 'RadioNodeList value setter');
      Check(R.Item(9) = nil, 'RadioNodeList item out of range');
    finally
      R.Free;
    end;
  finally
    Doc.Free;
  end;
end;

procedure TestAttributeNamespaceRecord;
var
  Doc: TGpDocument;
  E: TGpElement;
  Obs: TGpMutationObserver;
  Init: TGpMutationObserverInit;
  Recs: TGpMutationRecords;
begin
  Doc := TGpDocument.Create;
  try
    E := Doc.CreateElement('div');
    Doc.AppendChild(E);
    Obs := TGpMutationObserver.Create(NoopCb);
    try
      Init := TGpMutationObserverInit.Default;
      Init.Attributes := True;
      Obs.Observe(E, Init);
      E.SetAttributeNS('http://www.w3.org/1999/xlink', 'xlink:href', '#a');
      E.SetAttribute('plain', '1');
      Recs := Obs.TakeRecords;
      Check((System.Length(Recs) = 2) and
        (Recs[0].AttributeNamespace = 'http://www.w3.org/1999/xlink') and
        (Recs[1].AttributeNamespace = ''), 'MutationRecord.attributeNamespace');
      Obs.Disconnect;
    finally
      Obs.Free;
    end;
  finally
    Doc.Free;
  end;
end;

procedure TestHasFocus;
var
  Doc: TGpDocument;
  B: TGpElement;
begin
  Doc := TGpDocument.Parse('<body><button id=b>x</button></body>');
  try
    Check(not Doc.HasFocus, 'hasFocus false with nothing focused');
    B := Doc.GetElementById('b');
    B.Focus;
    Check(Doc.HasFocus, 'hasFocus true with a focused element');
    B.Blur;
    Check(not Doc.HasFocus, 'hasFocus false after blur');
  finally
    Doc.Free;
  end;
end;

procedure TestTouch;
var
  Doc: TGpDocument;
  Tch, Tch2: TGpTouch;
  Arr: TArray<TGpTouch>;
  TL: TGpTouchList;
begin
  Doc := TGpDocument.Parse('<body></body>');
  try
    Tch := TGpTouch(Doc.CreateTouch);
    try
      Check((Tch <> nil) and (Tch.Identifier = 0), 'createTouch default');
      Tch2 := TGpTouch(Doc.CreateTouch);
      try
        Arr := [Tch, Tch2];
        TL := TGpTouchList(Doc.CreateTouchList(Arr));
        try
          Check((TL.Length = 2) and (TL.Item(0) = Tch) and (TL.Item(1) = Tch2) and
            (TL.Item(5) = nil), 'createTouchList');
        finally
          TL.Free;
        end;
      finally
        Tch2.Free;
      end;
    finally
      Tch.Free;
    end;
  finally
    Doc.Free;
  end;
end;

procedure TestNodeIteratorDetach;
var
  Doc: TGpDocument;
  Root: TGpNode;
  It: TGpNodeIterator;
begin
  Doc := TGpDocument.Parse('<body><p id=p>a</p></body>');
  try
    Root := Doc.Body;
    It := TGpNodeIterator.Create(Root, GP_SHOW_ALL);
    try
      Check(It.NextNode = Root, 'NodeIterator first node before detach');
      It.Detach;
      Check((It.NextNode = nil) and (It.PreviousNode = nil), 'NodeIterator detached: traversal nil');
    finally
      It.Free;
    end;
  finally
    Doc.Free;
  end;
end;

begin
  ReportMemoryLeaksOnShutdown := True;
  TestNode;
  TestParentChildNode;
  TestCharacterData;
  TestElement;
  TestCollections;
  TestDocument;
  TestValueClasses;
  TestFragmentsAndShadow;
  TestHyperlink;
  TestFormCollections;
  TestAttributeNamespaceRecord;
  TestHasFocus;
  TestTouch;
  TestNodeIteratorDetach;
  Writeln('GpDomW1Tests PASS');
end.
