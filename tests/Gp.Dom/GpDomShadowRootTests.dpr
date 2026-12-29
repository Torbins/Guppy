{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpDomShadowRootTests;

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

procedure CheckAttachRejected(Host: TGpElement; Mode: TGpShadowRootMode; const Name: string);
begin
  try
    Host.AttachShadow(Mode);
  except
    on EGpShadowNotSupported do
      Exit;
  end;
  Check(False, Name);
end;

var
  Doc: TGpDocument;
  Host, Inner: TGpElement;
  SR: TGpShadowRoot;

begin
  ReportMemoryLeaksOnShutdown := True;
  Doc := TGpDocument.Parse('<body><div id="host"><span>light</span></div></body>');
  try
    Host := Doc.GetElementById('host');

    // no shadow root initially
    Check(Host.ShadowRoot = nil, 'nil before attach');

    // attach creates TGpShadowRoot (DocumentFragment)
    SR := Host.AttachShadow;
    Check(SR <> nil, 'attachShadow returns root');
    Check(SR is TGpShadowRoot, 'TGpShadowRoot type');
    Check(SR.Kind = gpNodeDocumentFragment, 'shadow root is fragment');
    Check(Host.ShadowRoot = SR, 'shadowRoot accessible');

    CheckAttachRejected(Host, gpShadowOpen, 'second imperative attach throws');
    Check(SR.Host = Host, 'shadow host');
    Check(SR.Mode = gpShadowOpen, 'shadow mode open by default');
    Check(SR.SlotAssignment = gpSlotAssignmentAutomatic, 'slot assignment automatic by default');
    Check(Host.HasShadowRoot, 'has shadow root');
    Check(SR.GetElementById('nope') = nil, 'shadow getElementById absent');

    // shadow tree separate from light DOM
    Check(Host.QuerySelector('span') <> nil, 'light DOM intact');
    Check(SR.ChildCount = 0, 'shadow empty');
    Inner := Doc.CreateElement('span');
    Inner.TextContent := 'shadow';
    SR.AppendChild(Inner);
    Check(SR.ChildCount = 1, 'shadow child');
    Check(SR.TextContent = 'shadow', 'shadow text');
    // shadow content not searched by document queries (fragment not in light tree)
    Check(Length(Doc.QuerySelectorAll('span')) = 1, 'document sees only light span');
    // shadow root queryable directly
    Check(TGpDom.QuerySelector(SR, 'span') <> nil, 'shadow query');
  finally
    Doc.Free; // frees shadow root
  end;

  // ---- 25.f: slots, assigned nodes/slot, slotchange ----
  Doc := TGpDocument.Parse('<body><div id="h"><span id=s1 slot="a">1</span>text<b id=s2 slot="b">2</b><!--c--></div></body>');
  try
    Host := Doc.GetElementById('h');
    SR := Host.AttachShadow;
    SR.InnerHTML := '<slot name="a"></slot><slot></slot><slot name="b"><i>fb</i></slot><slot name="missing"><u>fb2</u></slot>';
    var Named := SR.Child[0] as TGpElement;
    var Def := SR.Child[1] as TGpElement;
    var SlotB := SR.Child[2] as TGpElement;
    var Missing := SR.Child[3] as TGpElement;
    Check(Length(Named.AssignedNodes()) = 1, 'named slot assigned');
    Check(Named.AssignedNodes()[0] = Doc.GetElementById('s1'), 'named slot node');
    Check(Length(Def.AssignedNodes()) = 1, 'default slot assigned text');
    Check(Def.AssignedNodes()[0].Kind = gpNodeText, 'default slot is the text node');
    Check(Length(SlotB.AssignedNodes()) = 1, 'slot b assigned');
    Check(Length(Missing.AssignedNodes()) = 0, 'missing slot unassigned');
    Check(Length(Missing.AssignedNodes(True)) = 1, 'missing slot fallback flattened');
    Check(Missing.AssignedNodes(True)[0].Name = 'u', 'missing slot fallback node');
    Check(Length(Named.AssignedElements()) = 1, 'named assignedElements');
    Check(Doc.GetElementById('s1').AssignedSlot = Named, 's1 assignedSlot');
    Check(Doc.GetElementById('s2').AssignedSlot = SlotB, 's2 assignedSlot');
    Check(Host.Child[3].AssignedSlot = nil, 'comment has no assigned slot');
    Check(Doc.GetElementById('s1').Matches('::slotted(span)'), '::slotted(span) matches');
    Check(not Doc.GetElementById('s1').Matches('::slotted(b)'), '::slotted(b) no match');
    Check(not Host.Matches(':host'), 'matches uses document scope');
    Check(Doc.QuerySelector(':host > span') = nil, 'document query cannot match :host');
    Check(Length(Doc.QuerySelectorAll(':is(:host, #s1)')) = 1, 'document query scopes nested :host');
    Check(SR.QuerySelector(':host(div) > slot') = Named, 'shadow query matches host ancestor');
    Check(SR.QuerySelector(':host(span) > slot') = nil, 'shadow query filters host');
    Check(SR.QuerySelector('div > slot') = nil, 'shadow host is featureless');
    Check(SR.QuerySelector(':host') = nil, 'shadow query cannot return the host');

    GpDefaultEventLoop.RunMicrotasks;
    var NamedChanges := 0;
    var DefChanges := 0;
    Named.AddEventListener('slotchange',
      procedure(const AEvent: TGpEvent) begin Inc(NamedChanges); end);
    Def.AddEventListener('slotchange',
      procedure(const AEvent: TGpEvent) begin Inc(DefChanges); end);
    var Extra := Doc.CreateElement('span');
    Extra.SetAttribute('slot', 'a');
    Host.AppendChild(Extra);
    Host.AppendChild(Doc.CreateTextNode('more'));
    Host.RemoveChild(Extra);
    Extra.Free;
    Doc.GetElementById('s2').SetAttribute('slot', 'a');
    Check((NamedChanges = 0) and (DefChanges = 0), 'no synchronous slotchange');
    Check(Length(SlotB.AssignedNodes()) = 0, 'slot b emptied by attr change');
    Check(Length(Named.AssignedNodes()) = 2, 'named slot gained s2');
    GpDefaultEventLoop.RunMicrotasks;
    Check((NamedChanges = 1) and (DefChanges = 1), 'one event per signaled slot');
    var FallbackChanges := 0;
    Missing.AddEventListener('slotchange',
      procedure(const AEvent: TGpEvent) begin Inc(FallbackChanges); end);
    Missing.AppendChild(Doc.CreateTextNode('fallback'));
    Check(FallbackChanges = 0, 'fallback signals asynchronously');
    GpDefaultEventLoop.RunMicrotasks;
    Check(FallbackChanges = 1, 'fallback signals when unassigned');
    Host.AppendChild(Doc.CreateTextNode('pending on destruction'));
  finally
    Doc.Free;
  end;
  GpDefaultEventLoop.RunMicrotasks;

  // ---- 25.f: flattened assignment through a nested slot ----
  Doc := TGpDocument.Parse('<body><div id=h1><span id=leaf slot="a">leaf</span></div></body>');
  try
    var H1 := Doc.GetElementById('h1');
    var H1SR := H1.AttachShadow;
    H1SR.InnerHTML := '<div id=h2><slot name="a" slot="b"></slot></div>';
    var H2 := TGpDom.QuerySelector(H1SR, '#h2');
    var H2SR := H2.AttachShadow;
    H2SR.InnerHTML := '<slot name="b"></slot>';
    var SlotB2 := H2SR.Child[0] as TGpElement;
    var SlotA2 := TGpDom.QuerySelector(H1SR, 'slot');
    Check(SlotB2.AssignedNodes()[0] = SlotA2, 'nested slot assigned the outer slot');
    var Flat := SlotB2.AssignedNodes(True);
    Check(Length(Flat) = 1, 'nested flattened count');
    Check(Flat[0] = Doc.GetElementById('leaf'), 'nested flattened is the leaf');
  finally
    Doc.Free;
  end;

  // ---- 25.f: closed mode ----
  Doc := TGpDocument.Parse('<body><div id=h><span id=x>1</span></div></body>');
  try
    var HostC := Doc.GetElementById('h');
    var SRC := HostC.AttachShadow(gpShadowClosed);
    SRC.InnerHTML := '<slot></slot>';
    Check(HostC.ShadowRoot = nil, 'closed shadowRoot is nil');
    Check(HostC.HasShadowRoot, 'closed hasShadowRoot');
    Check(SRC.Mode = gpShadowClosed, 'closed mode recorded');
    Check(SRC.Host = HostC, 'closed host');
    Check(Doc.GetElementById('x').AssignedSlot = nil, 'closed assignedSlot gated');
    Check(Doc.GetElementById('x').HasAssignedSlot, 'closed hasAssignedSlot');
    Check(Length((SRC.Child[0] as TGpElement).AssignedNodes()) = 1, 'closed slot assignedNodes');
    Check(SRC.QuerySelector(':host > slot') <> nil, 'closed root uses its host as scope');
  finally
    Doc.Free;
  end;

  // ---- 25.f: manual slot assignment ----
  Doc := TGpDocument.Parse('<body><div id=h><span id=x>1</span><span id=y>2</span></div></body>');
  try
    var HostM := Doc.GetElementById('h');
    var SRM := HostM.AttachShadow;
    SRM.InnerHTML := '<slot></slot>';
    var SlotM := SRM.Child[0] as TGpElement;
    Check(Length(SlotM.AssignedNodes()) = 2, 'automatic assigned before manual');
    SRM.SlotAssignment := gpSlotAssignmentManual;
    Check(Length(SlotM.AssignedNodes()) = 0, 'manual switch clears assignment');
    SlotM.AssignSlotNodes([Doc.GetElementById('y')]);
    Check(Length(SlotM.AssignedNodes()) = 1, 'manual assign count');
    Check(SlotM.AssignedNodes()[0] = Doc.GetElementById('y'), 'manual assign node');
    Check(Doc.GetElementById('x').AssignedSlot = nil, 'manual unassigned x');
    Check(Doc.GetElementById('y').AssignedSlot = SlotM, 'manual assigned y');
    SlotM.AssignSlotNodes([]);
    Check(Length(SlotM.AssignedNodes()) = 0, 'manual assign empty clears');
    var Manual := Doc.GetElementById('y');
    SlotM.AssignSlotNodes([Manual]);
    HostM.RemoveChild(Manual).Free;
    Check(Length(SlotM.AssignedNodes()) = 0, 'freed manual assignee forgotten');
  finally
    Doc.Free;
  end;

  // ---- 25.f: :host-context + selector specificity ----
  Doc := TGpDocument.Parse('<body><div class="outer"><div id=h></div></div></body>');
  try
    var HostH := Doc.GetElementById('h');
    var ContextRoot := HostH.AttachShadow;
    ContextRoot.InnerHTML := '<i></i>';
    Check(ContextRoot.QuerySelector(':host-context(.outer) i') <> nil, ':host-context ancestor');
    Check(ContextRoot.QuerySelector(':host-context(div) i') <> nil, ':host-context self');
    Check(ContextRoot.QuerySelector(':host-context(.nope) i') = nil, ':host-context no match');
    var Spec: TGpCssSpecificity;
    Spec := TGpCss.SpecificityOf(TGpCss.ParseSelectorList(':host')[0]);
    Check((Spec.A = 0) and (Spec.B = 1) and (Spec.C = 0), ':host specificity');
    Spec := TGpCss.SpecificityOf(TGpCss.ParseSelectorList(':host(.a)')[0]);
    Check((Spec.A = 0) and (Spec.B = 2) and (Spec.C = 0), ':host(.a) specificity');
    Spec := TGpCss.SpecificityOf(TGpCss.ParseSelectorList('::slotted(span)')[0]);
    Check((Spec.A = 0) and (Spec.B = 0) and (Spec.C = 2), '::slotted(span) specificity');
    Spec := TGpCss.SpecificityOf(TGpCss.ParseSelectorList('::slotted(.a)')[0]);
    Check((Spec.A = 0) and (Spec.B = 1) and (Spec.C = 1), '::slotted(.a) specificity');
  finally
    Doc.Free;
  end;

  Doc := TGpDocument.Parse('<x-card id=h><template shadowrootmode=OPEN shadowrootserializable ' +
    'shadowrootclonable shadowrootdelegatesfocus shadowrootslotassignment=manual>' +
    '<div id=nested><template shadowrootmode=closed shadowrootserializable><b>nested</b></template></div>' +
    '</template><template shadowrootmode=open>duplicate</template><span>light</span></x-card>' +
    '<button id=invalid><template shadowrootmode=open>inert</template></button>' +
    '<x-invalid id=mode><template shadowrootmode=invalid>inert</template></x-invalid>' +
    '<svg id=foreign></svg><font-face id=reserved></font-face>');
  try
    Host := Doc.GetElementById('h');
    SR := Host.ShadowRoot;
    Check((SR <> nil) and SR.Serializable and SR.Clonable and SR.DelegatesFocus, 'declarative flags');
    Check(SR.SlotAssignment = gpSlotAssignmentManual, 'declarative slot mode');
    Check((Host.ChildCount = 2) and (Host.FirstChild is TGpTemplateElement), 'first template consumed');
    Inner := SR.GetElementById('nested');
    Check((Inner <> nil) and Inner.HasShadowRoot and (Inner.ShadowRoot = nil), 'nested closed root');
    Check(Inner.OwnerDocument = Doc, 'declarative owner document');
    Check(Pos('shadowrootmode="closed"', Host.GetHTML(True)) > 0, 'getHTML includes nested closed root');
    Check(Host.GetHTML(False, [SR]).StartsWith('<template shadowrootmode="open"'),
      'getHTML includes an explicitly selected root');
    Check(Pos('nested', Host.GetHTML()) = 0, 'getHTML defaults to light markup');
    Check(Pos('nested', Host.OuterHTML) = 0, 'outerHTML excludes shadow trees');
    var Clone := Host.Clone(True) as TGpElement;
    try
      Check(Clone.ShadowRoot.GetElementById('nested') <> nil, 'clonable root copied');
    finally
      Clone.Free;
    end;
    CheckAttachRejected(Host, gpShadowClosed, 'declarative mode mismatch throws');
    Check((Host.AttachShadow = SR) and (SR.ChildCount = 0), 'same-mode attach reuses and empties root');
    CheckAttachRejected(Host, gpShadowOpen, 'reclaimed root rejects another attach');
    CheckAttachRejected(Doc.GetElementById('invalid'), gpShadowOpen, 'disallowed HTML tag');
    CheckAttachRejected(Doc.GetElementById('foreign'), gpShadowOpen, 'foreign namespace');
    var NullNS := Doc.CreateElementNS('', 'div');
    try
      CheckAttachRejected(NullNS, gpShadowOpen, 'explicit null namespace is not HTML');
    finally
      NullNS.Free;
    end;
    CheckAttachRejected(Doc.GetElementById('reserved'), gpShadowOpen, 'reserved custom element name');
    Check(Doc.GetElementById('invalid').FirstChild is TGpTemplateElement, 'invalid host keeps template');
    Check(not Doc.GetElementById('mode').HasShadowRoot, 'invalid mode keeps template');

    const Markup = '<div id=fragment-host>left<template shadowrootmode=open><b>inside</b></template>right</div>';
    Host.InnerHTML := Markup;
    Check(not Host.FirstElementChild.HasShadowRoot, 'innerHTML disables declarative roots');
    Host.SetHTMLUnsafe(Markup);
    Check(Host.FirstElementChild.ShadowRoot.InnerHTML = '<b>inside</b>', 'setHTMLUnsafe enables roots');
    Check(Host.FirstElementChild.ChildCount = 1, 'fragment light text coalesced across template');
    Check(Host.FirstElementChild.ShadowRoot.FirstChild.OwnerDocument = Doc, 'fragment shadow adoption');
    Host.SetHTMLUnsafe('<template shadowrootmode=open>top-level</template>');
    Check(Host.FirstChild is TGpTemplateElement, 'top-level fragment template stays inert');
  finally
    Doc.Free;
  end;
  GpDefaultEventLoop.RunMicrotasks;

  Doc := TGpDocument.Parse('<div id=h>left<template shadowrootmode=closed shadowrootserializable>' +
    '<script>unsafe()</script><b>safe</b></template>right</div>');
  try
    Host := Doc.GetElementById('h');
    Check(Host.ChildCount = 1, 'document parser leaves no text boundary at the template');
    GpDefaultSanitizer.Sanitize(Doc, True);
    Check(Pos('<script', Host.GetHTML(True)) = 0, 'sanitizer visits an existing closed root');
    Check(Pos('<b>safe</b>', Host.GetHTML(True)) > 0, 'sanitizer preserves safe closed content');
    var Sanitizer: TGpSanitizer;
    Check(TGpSanitizer.TryCreate(Default(TGpSanitizerConfig), Sanitizer), 'valid sanitizer config');
    try
      Host.SetHTML('<div><template shadowrootmode=open><script>unsafe()</script><b>safe</b></template></div>',
        Sanitizer);
      Check(Host.FirstElementChild.ShadowRoot.InnerHTML = '<b>safe</b>',
        'safe fragment sanitizes contents before attaching the root');
    finally
      Sanitizer.Free;
    end;
  finally
    Doc.Free;
  end;

  Writeln('GpDomShadowRootTests PASS');
end.
