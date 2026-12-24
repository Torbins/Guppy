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

    // idempotent (staged: the spec throws NotSupportedError on re-attach)
    Check(Host.AttachShadow = SR, 'attachShadow idempotent');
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
    Check(Length(Doc.QuerySelectorAll('span')) = 1, 'light count');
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
    Check(Host.Matches(':host'), 'host matches :host');
    Check(Host.Matches(':host(div)'), 'host matches :host(div)');
    Check(not Host.Matches(':host(span)'), 'host does not match :host(span)');

    var NamedChanges := 0;
    var DefChanges := 0;
    Named.AddEventListener('slotchange',
      procedure(const AEvent: TGpEvent) begin Inc(NamedChanges); end);
    Def.AddEventListener('slotchange',
      procedure(const AEvent: TGpEvent) begin Inc(DefChanges); end);
    var Extra := Doc.CreateElement('span');
    Extra.SetAttribute('slot', 'a');
    Host.AppendChild(Extra);
    Check(NamedChanges = 1, 'slotchange on named append');
    Check(DefChanges = 0, 'no slotchange on default for named append');
    Host.AppendChild(Doc.CreateTextNode('more'));
    Check(NamedChanges = 1, 'no named slotchange for text append');
    Check(DefChanges = 1, 'slotchange on default text append');
    Host.RemoveChild(Extra);
    Check(NamedChanges = 2, 'slotchange on named remove');
    Extra.Free;
    Doc.GetElementById('s2').SetAttribute('slot', 'a');
    Check(NamedChanges = 3, 'slotchange on slot attr change');
    Check(Length(SlotB.AssignedNodes()) = 0, 'slot b emptied by attr change');
    Check(Length(Named.AssignedNodes()) = 2, 'named slot gained s2');
  finally
    Doc.Free;
  end;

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
    Check(HostC.Matches(':host'), 'closed host still matches :host');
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
  finally
    Doc.Free;
  end;

  // ---- 25.f: :host-context + selector specificity ----
  Doc := TGpDocument.Parse('<body><div class="outer"><div id=h></div></div></body>');
  try
    var HostH := Doc.GetElementById('h');
    HostH.AttachShadow;
    Check(HostH.Matches(':host-context(.outer)'), ':host-context ancestor');
    Check(HostH.Matches(':host-context(div)'), ':host-context self');
    Check(not HostH.Matches(':host-context(.nope)'), ':host-context no match');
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

  Writeln('GpDomShadowRootTests PASS');
end.
