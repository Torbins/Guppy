{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpDomW2Tests;

// PLAN W2: Sanitizer (safe default, safe baseline, custom configurations,
// modifiers), setHTML/setHTMLUnsafe/parseHTML(Unsafe), DOMParser,
// XMLSerializer, ARIAMixin reflection, ElementInternals/CustomStateSet,
// LinkStyle, PopoverInvokerElement, and the presence-only stubs.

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

procedure CheckHTML(const AActual, AExpected, AName: string);
begin
  if AActual <> AExpected then
    Writeln('  got:      ', AActual, #10'  expected: ', AExpected);
  Check(AActual = AExpected, AName);
end;

function NewDiv(var ADoc: TGpDocument): TGpElement;
begin
  ADoc := TGpDocument.Parse('<body><div id=t></div></body>');
  Result := ADoc.GetElementById('t');
end;

procedure TestDefaultSanitizer;
var
  Doc, D: TGpDocument;
  T: TGpElement;
begin
  T := NewDiv(Doc);
  try
    T.SetHTML('<p onclick="x()" class="c" title="t" dir="rtl">hi<script>bad()</script>' +
      '<a href="javascript:alert(1)">j</a><a href="https://e.test/">ok</a><!--c-->' +
      '<iframe src="x"></iframe><b data-x="1">b</b><custom-el>t</custom-el></p>');
    CheckHTML(T.GetHTML, '<p title="t" dir="rtl">hi<a>j</a><a href="https://e.test/">ok</a><b>b</b></p>',
      'default: script/iframe/comment/unknown removed; on*/class/data-/javascript: dropped');
    T.SetHTML('<svg viewBox="0 0 1 1"><use href="#x"></use><a href="javascript:x()"><text>t</text></a>' +
      '<set attributeName="href"></set></svg><math><mi>x</mi></math>');
    CheckHTML(T.GetHTML, '<svg viewBox="0 0 1 1"><a><text>t</text></a></svg><math><mi>x</mi></math>',
      'default: svg use + set removed, svg a javascript href dropped, mathml kept');
    T.SetHTML('<template><b>x</b><script></script></template><i>k</i>');
    CheckHTML(T.GetHTML, '<i>k</i>', 'default: template not allowed');
    T.SetHTML('<a href=" JavaScript:alert(1)">s</a>');
    CheckHTML(T.GetHTML, '<a>s</a>', 'javascript: URL detection is case/space tolerant');
    T.SetHTML('<a href="java'#9'script:alert(1)">s</a>');
    CheckHTML(T.GetHTML, '<a>s</a>', 'javascript: URL with embedded tab');
  finally
    Doc.Free;
  end;

  D := TGpDocument.ParseHTML('<!DOCTYPE html><html><head><title>x</title><script>a</script></head>' +
    '<body onload="x()"><p>p</p></body></html>');
  try
    Check((D.Title = 'x') and (D.QuerySelector('script') = nil) and (D.Body <> nil) and
      not D.Body.HasAttribute('onload') and (D.QuerySelector('p') <> nil), 'parseHTML safe default');
  finally
    D.Free;
  end;
end;

procedure TestCustomSanitizer;
var
  Doc, D: TGpDocument;
  T: TGpElement;
  San: TGpSanitizer;
  Cfg: TGpSanitizerConfig;
  Host: TGpElement;
  SR: TGpShadowRoot;
begin
  // invalid configuration
  Cfg := Default(TGpSanitizerConfig);
  Cfg.HasElements := True;
  Cfg.HasRemoveElements := True;
  Check(not TGpSanitizer.TryCreate(Cfg, San) and (San = nil), 'invalid config rejected');

  // allow-list configuration
  Cfg := Default(TGpSanitizerConfig);
  Cfg.HasElements := True;
  Cfg.HasAttributes := True;
  Cfg.Comments := True;
  Check(TGpSanitizer.TryCreate(Cfg, San), 'allow-list config');
  T := NewDiv(Doc);
  try
    Check(San.AllowElement('p') and San.AllowElement('script'), 'allowElement');
    Check(San.AllowAttribute('class'), 'allowAttribute');
    Check(not San.AllowAttribute('class'), 'allowAttribute again: unchanged');
    Check(San.AllowAttribute('onclick'), 'allow event handler in config');
    T.SetHTML('<p class=a onclick=x>t<!--c--><script>s()</script><i>i</i></p>', San);
    CheckHTML(T.GetHTML, '<p class="a">t<!--c--></p>',
      'safe mode keeps baseline even when allowed; unlisted i removed with subtree');
    T.SetHTMLUnsafe('<p class=a onclick=x>t<script>s()</script></p>', San);
    CheckHTML(T.GetHTML, '<p class="a" onclick="x">t<script>s()</script></p>',
      'setHTMLUnsafe with sanitizer: unsafe mode honours config');
    T.SetHTMLUnsafe('<i>raw</i><script></script>');
    CheckHTML(T.GetHTML, '<i>raw</i><script></script>', 'setHTMLUnsafe without sanitizer: no filtering');
    Check(San.ReplaceElementWithChildren('b'), 'replaceElementWithChildren');
    Check(not San.ReplaceElementWithChildren('html'), 'html cannot be replaced');
    T.SetHTML('<p>a<b>b<i>c</i></b>d</p>', San);
    CheckHTML(T.GetHTML, '<p>abd</p>', 'replace with children, then children sanitized');
    Check(San.SetComments(False) and not San.SetComments(False), 'setComments changes once');
    Check(San.RemoveElement('script'), 'removeElement from allow list');
    Check(Length(San.Get.Elements) = 1, 'get reflects config');
    Check(San.AllowElement('script') and San.RemoveUnsafe, 'removeUnsafe reports a change');
    Check(not San.RemoveUnsafe, 'removeUnsafe idempotent');
    // shadow root setHTML with the custom sanitizer
    Host := Doc.CreateElement('section');
    Doc.Body.AppendChild(Host);
    SR := Host.AttachShadow;
    SR.SetHTML('<p class=z>s</p><b>gone</b>', San);
    CheckHTML(SR.GetHTML, '<p class="z">s</p>gone', 'shadow root setHTML with custom sanitizer');
  finally
    Doc.Free;
    San.Free;
  end;

  // remove-list configuration
  Cfg := Default(TGpSanitizerConfig);
  Cfg.HasRemoveElements := True;
  Cfg.HasRemoveAttributes := True;
  Check(TGpSanitizer.TryCreate(Cfg, San), 'remove-list config');
  T := NewDiv(Doc);
  try
    Check(San.RemoveElement('i') and San.RemoveAttribute('title'), 'remove-mode modifiers');
    Check(San.SetDataAttributes(True), 'setDataAttributes');
    T.SetHTML('<p title=t data-k=1 class=c>x<i>y</i><u>z</u></p>', San);
    CheckHTML(T.GetHTML, '<p data-k="1" class="c">x<u>z</u></p>', 'remove-mode sanitize');
    Check(San.AllowElement('i'), 'allowElement in remove mode lifts removal');
    T.SetHTML('<i>y</i>', San);
    CheckHTML(T.GetHTML, '<i>y</i>', 'removal lifted');
    Check(San.SetJavascriptURLs(True), 'setJavascriptURLs');
    T.SetHTMLUnsafe('<a href="javascript:x()">j</a>', San);
    CheckHTML(T.GetHTML, '<a href="javascript:x()">j</a>', 'javascriptURLs honoured in unsafe mode');
    T.SetHTML('<a href="javascript:x()">j</a>', San);
    CheckHTML(T.GetHTML, '<a>j</a>', 'javascript URLs always dropped in safe mode');
  finally
    Doc.Free;
  end;
  D := TGpDocument.ParseHTMLUnsafe('<p title=t>x</p>', San);
  try
    Check(not D.QuerySelector('p').HasAttribute('title'), 'parseHTMLUnsafe with sanitizer');
  finally
    D.Free;
    San.Free;
  end;
end;

procedure TestParserSerializer;
var
  P: TGpDOMParser;
  X: TGpXMLSerializer;
  D: TGpDocument;
begin
  P := TGpDOMParser.Create;
  X := TGpXMLSerializer.Create;
  try
    D := P.ParseFromString('<!DOCTYPE html><p class=a>x &amp; y<br></p><svg><a xlink:href="#a"/></svg>',
      'text/html');
    try
      Check(D.QuerySelector('p') <> nil, 'DOMParser text/html');
      CheckHTML(X.SerializeToString(D.QuerySelector('p')),
        '<p xmlns="http://www.w3.org/1999/xhtml" class="a">x &amp; y<br /></p>', 'XMLSerializer HTML element');
      CheckHTML(X.SerializeToString(D.QuerySelector('svg')),
        '<svg xmlns="http://www.w3.org/2000/svg"><a xmlns:xlink="http://www.w3.org/1999/xlink" xlink:href="#a"/></svg>',
        'XMLSerializer SVG + xlink');
      Check(X.SerializeToString(D).StartsWith('<!DOCTYPE html><html xmlns="http://www.w3.org/1999/xhtml">'),
        'XMLSerializer document');
      var Cm := D.CreateComment('c');
      Check(X.SerializeToString(Cm) = '<!--c-->', 'XMLSerializer comment');
      Cm.Free;
    finally
      D.Free;
    end;
    Check(P.ParseFromString('<a/>', 'application/xml') = nil, 'DOMParser XML staged nil');
  finally
    X.Free;
    P.Free;
  end;
end;

procedure TestAria;
var
  Doc: TGpDocument;
  E, L1, L2: TGpElement;
  Refs: TGpElementList;
begin
  Doc := TGpDocument.Parse('<body><div id=e></div><span id=l1></span><span id=l2></span></body>');
  try
    E := Doc.GetElementById('e');
    L1 := Doc.GetElementById('l1');
    L2 := Doc.GetElementById('l2');
    E.Role := 'button';
    E.AriaLabel := 'Close';
    Check((E.GetAttributeOrDefault('role', '') = 'button') and
      (E.GetAttributeOrDefault('aria-label', '') = 'Close') and (E.AriaHidden = ''), 'aria string reflection');
    E.AriaLabelledByElements := [L1, L2];
    Check(E.GetAttributeOrDefault('aria-labelledby', '') = 'l1 l2', 'aria element list writes ids');
    E.SetAttribute('aria-describedby', 'l2 missing l1');
    Refs := E.AriaDescribedByElements;
    Check((Length(Refs) = 2) and (Refs[0] = L2) and (Refs[1] = L1), 'aria element list resolves ids');
    E.AriaActiveDescendantElement := L1;
    Check(E.AriaActiveDescendantElement = L1, 'aria single element');
    E.AriaActiveDescendantElement := nil;
    Check(not E.HasAttribute('aria-activedescendant'), 'aria single element cleared');
    E.AriaNotify('hello'); // no-op
    Doc.AriaNotify('hello');
    Check(Length(E.GetBoxQuads) = 0, 'getBoxQuads staged empty');
  finally
    Doc.Free;
  end;
end;

procedure TestInternalsAndStubs;
var
  Doc: TGpDocument;
  E, B, Target: TGpElement;
  I: TGpElementInternals;
  Flags: TGpValidityStateFlags;
  Reg: TGpCustomElementRegistry;
  CP: TGpCaretPosition;
  St, Lk: TGpElement;
begin
  Doc := TGpDocument.Parse('<head><style id=s>p{color:red}</style><link id=l rel=stylesheet href=x.css>' +
    '</head><body><div id=e></div><div id=pop popover></div><button id=b popovertarget=pop></button>' +
    '<input id=in popovertarget=pop popovertargetaction=hide></body>');
  try
    E := Doc.GetElementById('e');
    I := TGpElementInternals.Create(E);
    try
      I.States.Add('open');
      I.States.Add('open');
      I.States.Add('busy');
      Check((I.States.Size = 2) and I.States.Has('busy'), 'CustomStateSet add/has');
      Check(I.States.Delete('open') and not I.States.Delete('open') and (I.States.Size = 1), 'CustomStateSet delete');
      I.States.Clear;
      Check(I.States.Size = 0, 'CustomStateSet clear');
      I.AriaLabel := 'internal';
      Check((I.AriaLabel = 'internal') and not E.HasAttribute('aria-label'), 'internals ARIA is internal');
      I.AriaControlsElements := [Doc.GetElementById('pop')];
      Check((Length(I.AriaControlsElements) = 1) and not E.HasAttribute('aria-controls'), 'internals ARIA refs');
      I.SetFormValue('v');
      Check((I.FormValue = 'v') and (I.FormState = 'v'), 'setFormValue');
      Flags := Default(TGpValidityStateFlags);
      Flags.CustomError := True;
      I.SetValidity(Flags, 'bad');
      Check(I.ValidityFlags.CustomError and (I.ValidationMessage = 'bad') and not I.WillValidate,
        'setValidity recorded');
      Check(I.ShadowRoot = nil, 'internals shadowRoot nil without root');
      E.AttachShadow(gpShadowClosed);
      Check(I.ShadowRoot <> nil, 'internals shadowRoot sees closed root');
    finally
      I.Free;
    end;
    Check(E.AttachInternals = nil, 'attachInternals staged nil (custom elements staged)');

    // LinkStyle
    St := Doc.GetElementById('s');
    Lk := Doc.GetElementById('l');
    Check(TGpHTMLStyleElement(St).Sheet <> nil, 'style sheet');
    Check(TGpHTMLLinkElement(Lk).Sheet = nil, 'link sheet staged nil');
    St.Remove;
    try
      Check(TGpHTMLStyleElement(St).Sheet = nil, 'disconnected style has no sheet');
    finally
      St.Free;
    end;

    // PopoverInvokerElement
    B := Doc.GetElementById('b');
    Target := Doc.GetElementById('pop');
    Check(TGpHTMLButtonElement(B).PopoverTargetElement = Target, 'popoverTargetElement');
    Check(TGpHTMLButtonElement(B).PopoverTargetAction = 'toggle', 'popoverTargetAction default');
    Check(TGpHTMLInputElement(Doc.GetElementById('in')).PopoverTargetAction = 'hide', 'popoverTargetAction attr');
    TGpHTMLButtonElement(B).PopoverTargetAction := 'bogus';
    Check(TGpHTMLButtonElement(B).PopoverTargetAction = 'toggle', 'invalid action -> toggle');
    TGpHTMLButtonElement(B).PopoverTargetElement := nil;
    Check(not B.HasAttribute('popovertarget'), 'popoverTargetElement cleared');

    // presence-only stubs
    Reg := TGpCustomElementRegistry.Create;
    try
      Reg.Define('my-el', nil);
      Check((Reg.Get('my-el') = nil) and (Reg.GetName(nil) = ''), 'custom element registry staged');
    finally
      Reg.Free;
    end;
    CP := TGpCaretPosition.Create(E, 3);
    try
      // 64.c: getClientRect returns the offset node's element bounding rect
      // (zero rect without an attached viewport); caller owns the result.
      var CPRect := TGpDOMRect(CP.GetClientRect);
      try
        Check((CP.OffsetNode = E) and (CP.Offset = 3) and (CPRect <> nil) and (CPRect.Width = 0),
          'CaretPosition (zero rect without viewport)');
      finally
        CPRect.Free;
      end;
    finally
      CP.Free;
    end;
  finally
    Doc.Free;
  end;
end;

begin
  ReportMemoryLeaksOnShutdown := True;
  TestDefaultSanitizer;
  TestCustomSanitizer;
  TestParserSerializer;
  TestAria;
  TestInternalsAndStubs;
  Writeln('GpDomW2Tests PASS');
end.
