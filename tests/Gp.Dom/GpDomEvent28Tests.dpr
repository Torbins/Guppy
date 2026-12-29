{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpDomEvent28Tests;

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

uses
  System.SysUtils,
  Gp.Events in '..\..\src\Gp.Events\Gp.Events.pas',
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
  Order: TArray<string>;
  SeenTarget: TObject;
  SeenPathLen: Integer;
  SeenPathHasSR, SeenPathHasBtn: Integer;
  SubmitCount: Integer;
  SeenSubmitter: TObject;
  SeenTrusted: Boolean;

procedure Log(const S: string);
begin SetLength(Order, Length(Order) + 1); Order[High(Order)] := S; end;

begin
  ReportMemoryLeaksOnShutdown := True;

  // ================= shadow: composed + retargeting + window =================
  var Doc := TGpDocument.Parse('<body><div id="host"></div><div id="host2"></div></body>');
  try
    var Host := Doc.GetElementById('host');
    var SR := Host.AttachShadow(gpShadowOpen);
    var Inner := Doc.CreateElement('div');
    SR.AppendChild(Inner);
    var Btn := Doc.CreateElement('button');
    Inner.AppendChild(Btn);
    var BodyEl := Doc.QuerySelector('body');
    var Win := Doc.WindowTarget;
    Check(Win <> nil, 'window target created');
    Check(Doc.WindowTarget = Win, 'window target stable');

    // ---- non-composed: stops at the shadow root ----
    Order := nil;
    Btn.AddEventListener('nc', procedure(const E: TGpEvent) begin Log('btn'); end);
    Inner.AddEventListener('nc', procedure(const E: TGpEvent) begin Log('inner'); end);
    SR.AddEventListener('nc', procedure(const E: TGpEvent)
      begin
        Log('sr');
        SeenTarget := E.Target;
        var P := E.ComposedPath;
        SeenPathLen := Length(P);
        if (Length(P) > 0) and (P[High(P)] = SR) then SeenPathHasSR := 1;
      end);
    Host.AddEventListener('nc', procedure(const E: TGpEvent) begin Log('host'); end);
    Host.AddEventListener('nc', procedure(const E: TGpEvent) begin Log('host-cap'); end, True);
    BodyEl.AddEventListener('nc', procedure(const E: TGpEvent) begin Log('body'); end);
    Win.AddEventListener('nc', procedure(const E: TGpEvent) begin Log('win'); end);
    SeenTarget := nil; SeenPathLen := -1; SeenPathHasSR := 0;
    var EvNC := TGpEvent.Create('nc', True, False, False);
    try Btn.DispatchEvent(EvNC); finally EvNC.Free; end;
    Check(Length(Order) = 3, 'non-composed stops at shadow root');
    Check(Order[0] = 'btn', 'non-composed btn first');
    Check(Order[1] = 'inner', 'non-composed inner');
    Check(Order[2] = 'sr', 'non-composed shadow root last');
    Check(SeenTarget = Btn, 'target inside shadow is actual');
    Check(SeenPathHasSR = 1, 'non-composed path ends at shadow root');

    // ---- composed: crosses to host/document/window, target retargeted ----
    Order := nil;
    SeenTarget := nil;
    var DocSeenTarget: TObject := nil;
    var SRSeenTarget: TObject := nil;
    Win.AddEventListener('cc', procedure(const E: TGpEvent) begin Log('win-cap'); end, True);
    Doc.AddEventListener('cc', procedure(const E: TGpEvent) begin DocSeenTarget := E.Target; Log('doc-cap'); end, True);
    Host.AddEventListener('cc', procedure(const E: TGpEvent) begin Log('host-cap'); end, True);
    SR.AddEventListener('cc', procedure(const E: TGpEvent) begin SRSeenTarget := E.Target; Log('sr-cap'); end, True);
    Btn.AddEventListener('cc', procedure(const E: TGpEvent) begin Log('btn'); end);
    SR.AddEventListener('cc', procedure(const E: TGpEvent) begin Log('sr-bub'); end);
    Host.AddEventListener('cc', procedure(const E: TGpEvent) begin Log('host-bub'); end);
    Doc.AddEventListener('cc', procedure(const E: TGpEvent)
      begin
        Log('doc-bub');
        var P := E.ComposedPath;
        SeenPathLen := Length(P);
        SeenPathHasBtn := 0;
        for var I := 0 to High(P) do
          if P[I] = Btn then SeenPathHasBtn := 1;
        if (Length(P) > 0) and (P[High(P)] = Win) then SeenPathHasSR := 1;
      end);
    Win.AddEventListener('cc', procedure(const E: TGpEvent) begin Log('win-bub'); end);
    var EvC := TGpEvent.Create('cc', True, False, True);
    try
      Btn.DispatchEvent(EvC);
      Check(Length(EvC.ComposedPath) = 0, 'composed path cleared after dispatch');
    finally
      EvC.Free;
    end;
    Check(Order[0] = 'win-cap', 'composed capture starts at window');
    Check(Order[1] = 'doc-cap', 'composed capture document');
    Check(Order[2] = 'host-cap', 'composed capture host');
    Check(Order[3] = 'sr-cap', 'composed capture shadow root');
    Check(Order[High(Order)] = 'win-bub', 'composed bubble ends at window');
    Check(DocSeenTarget = Host, 'document listener target retargeted to host');
    Check(SRSeenTarget = Btn, 'shadow listener target is actual');
    Check(SeenPathHasBtn = 1, 'composedPath reveals inner target');
    Check(SeenPathHasSR = 1, 'composedPath ends at window');

    // ---- relatedTarget retargeting ----
    var RelSeenDoc: TObject := nil;
    var RelSeenSR: TObject := nil;
    Doc.AddEventListener('rm', procedure(const E: TGpEvent) begin RelSeenDoc := TGpMouseEvent(E).RelatedTarget; end);
    SR.AddEventListener('rm', procedure(const E: TGpEvent) begin RelSeenSR := TGpMouseEvent(E).RelatedTarget; end);
    var MInit := TGpMouseEventInit.Default;
    MInit.Bubbles := True;
    MInit.Composed := True;
    MInit.RelatedTarget := Btn;
    var MEv := TGpMouseEvent.Create('rm', MInit);
    try BodyEl.DispatchEvent(MEv); finally MEv.Free; end;
    Check(RelSeenDoc = Host, 'relatedTarget retargeted outside shadow');
    var MEv2 := TGpMouseEvent.Create('rm', MInit);
    try Btn.DispatchEvent(MEv2); finally MEv2.Free; end;
    Check(RelSeenSR = Btn, 'relatedTarget actual inside shadow');

    // ---- closed shadow root still retargets to its host ----
    var Host2 := Doc.GetElementById('host2');
    var SR2 := Host2.AttachShadow(gpShadowClosed);
    var Btn2 := Doc.CreateElement('button');
    SR2.AppendChild(Btn2);
    var ClosedSeen: TObject := nil;
    Doc.AddEventListener('cl', procedure(const E: TGpEvent) begin ClosedSeen := E.Target; end);
    var EvCl := TGpEvent.Create('cl', True, False, True);
    try Btn2.DispatchEvent(EvCl); finally EvCl.Free; end;
    Check(ClosedSeen = Host2, 'closed shadow retargets to host');

    // Non-composed light events go through their assigned slot, then continue
    // outward. Closed-root entries are visible only to listeners inside.
    var Light := Doc.CreateElement('span');
    Host2.AppendChild(Light);
    SR2.InnerHTML := '<slot></slot>';
    var Slot := SR2.FirstElementChild;
    var LightPathInside, LightPathOutside: TArray<TObject>;
    Slot.AddEventListener('light', procedure(const E: TGpEvent)
      begin
        SeenTarget := E.Target;
        LightPathInside := E.ComposedPath;
      end);
    Host2.AddEventListener('light', procedure(const E: TGpEvent)
      begin
        LightPathOutside := E.ComposedPath;
      end);
    var LightEvent := TGpEvent.Create('light', True);
    try
      Light.DispatchEvent(LightEvent);
      Check(SeenTarget = Light, 'slotted event keeps light target inside shadow');
      Check((Length(LightPathInside) >= 4) and (LightPathInside[0] = Light) and
        (LightPathInside[1] = Slot) and (LightPathInside[2] = SR2) and
        (LightPathInside[3] = Host2), 'non-composed light event takes slot limb');
      Check((Length(LightPathOutside) = Length(LightPathInside) - 2) and
        (LightPathOutside[0] = Light) and (LightPathOutside[1] = Host2),
        'outside listener cannot see closed slot limb');
      Check(Length(LightEvent.ComposedPath) = 0, 'non-composed path cleared');
    finally
      LightEvent.Free;
    end;

    // ---- window tops a plain in-document path (28.d) ----
    Order := nil;
    Win.AddEventListener('wd', procedure(const E: TGpEvent) begin Log('win-cap'); end, True);
    BodyEl.AddEventListener('wd', procedure(const E: TGpEvent) begin Log('body'); end);
    Doc.AddEventListener('wd', procedure(const E: TGpEvent) begin Log('doc'); end);
    Win.AddEventListener('wd', procedure(const E: TGpEvent) begin Log('win-bub'); end);
    var EvW := TGpEvent.Create('wd', True, False, True);
    try BodyEl.DispatchEvent(EvW); finally EvW.Free; end;
    Check(Order[0] = 'win-cap', 'window capture first in document path');
    Check(Order[High(Order)] = 'win-bub', 'window bubble last in document path');
  finally
    Doc.Free;
  end;

  // ================= default actions (28.e) =================
  var Doc2 := TGpDocument.Parse(
    '<body><form id="f" action="https://example.test/submit">' +
    '<input id="cb" type="checkbox">' +
    '<input id="cb2" type="checkbox">' +
    '<input id="r1" type="radio" name="g" checked>' +
    '<input id="r2" type="radio" name="g">' +
    '<input id="si" type="submit">' +
    '<button id="sb" type="submit">Go</button>' +
    '<button id="bb" type="button">B</button>' +
    '</form><a id="lnk" href="https://example.test/page">x</a></body>');
  try
    var CB := TGpHTMLInputElement(Doc2.GetElementById('cb'));
    var CB2 := TGpHTMLInputElement(Doc2.GetElementById('cb2'));
    var R1 := TGpHTMLInputElement(Doc2.GetElementById('r1'));
    var R2 := TGpHTMLInputElement(Doc2.GetElementById('r2'));
    var Lnk := TGpHTMLAnchorElement(Doc2.GetElementById('lnk'));
    var Form := TGpHTMLFormElement(Doc2.GetElementById('f'));
    var SB := TGpHTMLButtonElement(Doc2.GetElementById('sb'));
    var BB := TGpHTMLButtonElement(Doc2.GetElementById('bb'));
    var SI := TGpHTMLInputElement(Doc2.GetElementById('si'));

    // checkbox toggle via dispatched click; preventDefault cancels it
    Check(not CB.Checked, 'checkbox initially unchecked');
    var Click1 := TGpEvent.Create('click', True, True, True);
    try CB.DispatchEvent(Click1); finally Click1.Free; end;
    Check(CB.Checked, 'checkbox toggled by click dispatch');
    var Click2 := TGpEvent.Create('click', True, True, True);
    try CB.DispatchEvent(Click2); finally Click2.Free; end;
    Check(not CB.Checked, 'checkbox toggled back');
    CB2.AddEventListener('click', procedure(const E: TGpEvent) begin E.PreventDefault; end);
    var Click3 := TGpEvent.Create('click', True, True, True);
    try CB2.DispatchEvent(Click3); finally Click3.Free; end;
    Check(not CB2.Checked, 'preventDefault cancels checkbox toggle');

    // Click() is trusted and triggers activation behavior
    SeenTrusted := False;
    CB.AddEventListener('click', procedure(const E: TGpEvent) begin SeenTrusted := E.IsTrusted; end);
    CB.Click();
    Check(SeenTrusted, 'Click() event is trusted');
    Check(CB.Checked, 'Click() toggles checkbox');

    // radio group: clicking r2 unchecks r1
    Check(R1.Checked, 'radio r1 initially checked');
    R2.Click();
    Check(R2.Checked, 'radio r2 checked after click');
    Check(not R1.Checked, 'radio r1 unchecked by group');

    // anchor: click records navigation; prevented click does not
    Check(Doc2.PendingNavigationUrl = '', 'no navigation initially');
    Lnk.Click();
    Check(Doc2.PendingNavigationUrl = 'https://example.test/page', 'anchor click navigates (staged sink)');
    Doc2.PendingNavigationUrl := '';
    Lnk.AddEventListener('click', procedure(const E: TGpEvent) begin E.PreventDefault; end);
    var ClickA := TGpEvent.Create('click', True, True, True);
    try Lnk.DispatchEvent(ClickA); finally ClickA.Free; end;
    Check(Doc2.PendingNavigationUrl = '', 'prevented anchor click does not navigate');

    // submit button: fires submit on the form, then navigates unless prevented
    SubmitCount := 0;
    SeenSubmitter := nil;
    Form.AddEventListener('submit', procedure(const E: TGpEvent)
      begin
        Inc(SubmitCount);
        if E is TGpSubmitEvent then SeenSubmitter := TGpSubmitEvent(E).Submitter;
      end);
    Doc2.PendingNavigationUrl := '';
    SB.Click();
    Check(SubmitCount = 1, 'submit button fires submit');
    Check(SeenSubmitter = SB, 'submitter is the button');
    Check(Doc2.PendingNavigationUrl = 'https://example.test/submit?g=on', 'unprevented submit navigates with form data (51)');
    var PreventL: TGpEventListener := procedure(const E: TGpEvent) begin E.PreventDefault; end;
    Form.AddEventListener('submit', PreventL, True);
    Doc2.PendingNavigationUrl := '';
    SB.Click();
    Check(SubmitCount = 2, 'prevented submit still fires');
    Check(Doc2.PendingNavigationUrl = '', 'prevented submit does not navigate');
    Form.RemoveEventListener('submit', PreventL, True);

    // type=button does nothing; input type=submit submits with itself as submitter
    BB.Click();
    Check(SubmitCount = 2, 'type=button does not submit');
    SI.Click();
    Check(SubmitCount = 3, 'input type=submit fires submit');
    Check(SeenSubmitter = SI, 'input submitter is the input');

    // form.submit() navigates without firing submit
    Doc2.PendingNavigationUrl := '';
    Form.Submit();
    Check(SubmitCount = 3, 'form.submit() fires no submit event');
    Check(Doc2.PendingNavigationUrl = 'https://example.test/submit?g=on', 'form.submit() navigates');
  finally
    Doc2.Free;
  end;

  Writeln('GpDomEvent28Tests PASS');
end.
