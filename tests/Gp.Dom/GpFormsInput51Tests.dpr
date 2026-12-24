{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

// Step 51: forms + input - constraint validation (ValidityState flags,
// custom validity, willValidate/validationMessage, form check/report
// with invalid events, interactive RequestSubmit), form data set
// construction + GET/POST submission, reset, label activation,
// input/change events, focus management (events, sequential navigation,
// focus-visible), trusted key/mouse/composition dispatch with editable
// defaults, clipboard (copy/cut/paste via execCommand), drag and drop.

program GpFormsInput51Tests;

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

var
  InputCount, ChangeCount, InvalidCount, SubmitCount: Integer;
  FocusLog: TArray<string>;
  PreventNextKey: Boolean;
  LastNavMethod, LastNavBody, LastNavUrl: string;
  CompData: string;

procedure Check(Condition: Boolean; const Name: string);
begin
  if not Condition then
  begin
    Writeln('FAIL ', Name);
    Halt(1);
  end;
end;

procedure LogFocus(const S: string);
begin
  SetLength(FocusLog, Length(FocusLog) + 1);
  FocusLog[High(FocusLog)] := S;
end;

function ValidOf(AControl: TGpElement): TGpValidityState;
begin
  Result := TGpValidityState(AControl.ValidityStateObject);
end;

procedure WatchInputChange(AElement: TGpElement);
begin
  AElement.AddEventListener('input',
    procedure(const E: TGpEvent) begin Inc(InputCount); end);
  AElement.AddEventListener('change',
    procedure(const E: TGpEvent) begin Inc(ChangeCount); end);
end;

var
  Doc: TGpDocument;
  Req, Em, Num, Pat, Ml, Dis, Hid: TGpHTMLInputElement;
  TaReq, Ta: TGpHTMLTextAreaElement;
  SelReq: TGpHTMLSelectElement;
  BtnSub: TGpHTMLButtonElement;

begin
  ReportMemoryLeaksOnShutdown := True;

  // ================= constraint validation (flags) =================
  Doc := TGpDocument.Parse(
    '<body>' +
    '<input id="req" type="text" required>' +
    '<input id="em" type="email" value="not-an-email">' +
    '<input id="num" type="number" value="5" min="10">' +
    '<input id="pat" type="text" pattern="[0-9]+" value="abc">' +
    '<input id="ml" type="text" maxlength="2" value="abcd">' +
    '<input id="dis" type="text" required disabled>' +
    '<input id="hid" type="hidden" required>' +
    '<textarea id="treq" required></textarea>' +
    '<select id="sreq" required><option value="">choose</option><option value="1">one</option></select>' +
    '</body>');
  try
    Req := TGpHTMLInputElement(Doc.GetElementById('req'));
    Em := TGpHTMLInputElement(Doc.GetElementById('em'));
    Num := TGpHTMLInputElement(Doc.GetElementById('num'));
    Pat := TGpHTMLInputElement(Doc.GetElementById('pat'));
    Ml := TGpHTMLInputElement(Doc.GetElementById('ml'));
    Dis := TGpHTMLInputElement(Doc.GetElementById('dis'));
    Hid := TGpHTMLInputElement(Doc.GetElementById('hid'));
    TaReq := TGpHTMLTextAreaElement(Doc.GetElementById('treq'));
    SelReq := TGpHTMLSelectElement(Doc.GetElementById('sreq'));

    Check(ValidOf(Req).ValueMissing and not ValidOf(Req).Valid, 'required empty valueMissing');
    Check(not Req.CheckValidity, 'required checkValidity false');
    Check(Req.ValidationMessage = 'Please fill out this field.', 'valueMissing message');
    Check(Req.WillValidate, 'required willValidate');
    Req.Value := 'x';
    Check(ValidOf(Req).Valid and Req.CheckValidity, 'filled required valid');
    Check(Req.ValidationMessage = '', 'valid message empty');

    Check(ValidOf(Em).TypeMismatch, 'email typeMismatch');
    Em.Value := 'a@b.test';
    Check(ValidOf(Em).Valid, 'email valid after fix');

    Check(ValidOf(Num).RangeUnderflow, 'number rangeUnderflow');
    Num.Value := '15';
    Check(ValidOf(Num).Valid, 'number in range (step 1 base min)');

    // stepMismatch: base=min=0, step=3
    Num.SetAttribute('min', '0');
    Num.SetAttribute('step', '3');
    Num.Value := '4';
    Check(ValidOf(Num).StepMismatch and not ValidOf(Num).Valid, 'stepMismatch 4 step 3');
    Num.Value := '6';
    Check(ValidOf(Num).Valid, 'step ok 6 step 3');
    Num.RemoveAttribute('step');
    Num.RemoveAttribute('min');

    Check(ValidOf(Pat).PatternMismatch, 'patternMismatch');
    Pat.Value := '123';
    Check(ValidOf(Pat).Valid, 'pattern ok');

    Check(ValidOf(Ml).TooLong, 'tooLong over maxlength');
    Ml.Value := 'ab';
    Check(ValidOf(Ml).Valid, 'maxlength ok');

    Check(not Dis.WillValidate and Dis.CheckValidity, 'disabled barred valid');
    Check(not Hid.WillValidate and Hid.CheckValidity, 'hidden barred valid');

    Check(ValidOf(TaReq).ValueMissing, 'textarea required valueMissing');
    Check(ValidOf(SelReq).ValueMissing, 'select required valueMissing');
    SelReq.SelectedIndex := 1;
    Check(ValidOf(SelReq).Valid, 'select valid after choice');

    // custom validity
    Req.SetCustomValidity('Nope, custom!');
    Check(ValidOf(Req).CustomError and not ValidOf(Req).Valid, 'customError flag');
    Check(Req.ValidationMessage = 'Nope, custom!', 'custom validation message');
    Check(not Req.CheckValidity, 'custom error fails checkValidity');
    Req.SetCustomValidity('');
    Check(ValidOf(Req).Valid, 'custom error cleared');

    // tooShort on textarea
    Ta := TGpHTMLTextAreaElement(Doc.CreateElement('textarea'));
    Doc.Body.AppendChild(Ta);
    Ta.SetAttribute('minlength', '3');
    Ta.Value := 'ab';
    Check(ValidOf(Ta).TooShort, 'textarea tooShort');
    // Ta is tree-owned; freed with Doc below.
  finally
    Doc.Free;
  end;

  // ================= form validation + submission =================
  Doc := TGpDocument.Parse(
    '<body><form id="f" action="/go" method="get">' +
    '<input id="q" name="q" type="text" value="a b">' +
    '<input id="cb" name="c" type="checkbox" checked>' +
    '<input id="uc" name="u" type="checkbox">' +
    '<input id="r" name="r" type="radio" value="2" checked>' +
    '<input id="dx" name="d" type="text" value="no" disabled>' +
    '<select id="sel" name="s"><option value="">choose</option><option value="v1" selected>one</option></select>' +
    '<textarea id="ta" name="t">line1' + #10 + 'line2</textarea>' +
    '<input id="reqf" name="req" type="text" required>' +
    '<button id="bsub" name="btn" value="go" type="submit">Go</button>' +
    '</form></body>');
  Doc.URL := 'https://example.test/base';
  try
    var Form := TGpHTMLFormElement(Doc.GetElementById('f'));
    var ReqF := TGpHTMLInputElement(Doc.GetElementById('reqf'));
    InvalidCount := 0;
    ReqF.AddEventListener('invalid',
      procedure(const E: TGpEvent) begin Inc(InvalidCount); end);
    Check(not Form.CheckValidity, 'form checkValidity false when required empty');
    Check(InvalidCount = 1, 'invalid event fired by checkValidity');
    Check(not Form.ReportValidity, 'form reportValidity false');
    Check(Doc.ActiveElement = ReqF, 'reportValidity focuses first invalid');
    ReqF.Blur;

    SubmitCount := 0;
    Form.AddEventListener('submit',
      procedure(const E: TGpEvent) begin Inc(SubmitCount); end);
    Doc.PendingNavigationUrl := '';
    Form.RequestSubmit;
    Check(SubmitCount = 0, 'invalid form blocks submit event');
    Check(Doc.PendingNavigationUrl = '', 'invalid form does not navigate');
    Check(Doc.ActiveElement = ReqF, 'blocked submit focuses invalid control');

    ReqF.Value := 'ok';
    Doc.PendingNavigationUrl := '';
    Form.RequestSubmit;
    Check(SubmitCount = 1, 'valid form fires submit');
    Check(Doc.PendingNavigationUrl =
      'https://example.test/go?q=a+b&c=on&r=2&s=v1&t=line1%0D%0Aline2&req=ok',
      'GET submission carries constructed form data');

    // Submitter contributes its name/value.
    BtnSub := TGpHTMLButtonElement(Doc.GetElementById('bsub'));
    Doc.PendingNavigationUrl := '';
    BtnSub.Click;
    Check(Pos('btn=go', Doc.PendingNavigationUrl) > 0, 'submitter entry in data set');

    // novalidate: reportValidity passes without events, submit proceeds.
    Form.SetAttribute('novalidate', '');
    ReqF.Value := '';
    InvalidCount := 0;
    Check(Form.ReportValidity, 'novalidate reportValidity true');
    Check(InvalidCount = 0, 'novalidate fires no invalid events');
    Doc.PendingNavigationUrl := '';
    Form.RequestSubmit;
    Check(Doc.PendingNavigationUrl <> '', 'novalidate submit navigates despite empty required');
    Form.RemoveAttribute('novalidate');

    // POST body via hook capture.
    LastNavMethod := ''; LastNavBody := ''; LastNavUrl := '';
    GpSetDocumentNavigationHook(Doc,
      procedure(const ARequest: TGpNavigationRequest)
      begin
        LastNavMethod := ARequest.Method;
        LastNavBody := ARequest.Body;
        LastNavUrl := ARequest.Url;
      end);
    Form.SetAttribute('method', 'post');
    ReqF.Value := 'zz';
    Form.Submit;
    Check(LastNavMethod = 'POST', 'POST method on navigation request');
    Check(LastNavUrl = 'https://example.test/go', 'POST url is bare action');
    Check(Pos('q=a+b', LastNavBody) > 0, 'POST body carries data');
    GpSetDocumentNavigationHook(Doc, nil);
  finally
    Doc.Free;
  end;

  // ================= reset =================
  Doc := TGpDocument.Parse(
    '<body><form id="f">' +
    '<input id="t" type="text" name="t" value="def">' +
    '<input id="c" type="checkbox" name="c" checked>' +
    '<select id="s" name="s"><option value="1" selected>one</option><option value="2">two</option></select>' +
    '<textarea id="ta" name="ta">dflt</textarea>' +
    '</form></body>');
  try
    var Form := TGpHTMLFormElement(Doc.GetElementById('f'));
    var T := TGpHTMLInputElement(Doc.GetElementById('t'));
    var C := TGpHTMLInputElement(Doc.GetElementById('c'));
    var S := TGpHTMLSelectElement(Doc.GetElementById('s'));
    var TaR := TGpHTMLTextAreaElement(Doc.GetElementById('ta'));
    T.Value := 'changed';
    C.Checked := False;
    S.SelectedIndex := 1;
    TaR.Value := 'edited';
    Form.Reset;
    Check(T.Value = 'def', 'reset restores value');
    Check(C.Checked, 'reset restores checked');
    Check(S.Value = '1', 'reset restores selection');
    Check(TaR.Value = 'dflt', 'reset restores textarea');

    T.Value := 'again';
    var PreventReset: TGpEventListener :=
      procedure(const E: TGpEvent) begin E.PreventDefault; end;
    Form.AddEventListener('reset', PreventReset);
    Form.Reset;
    Check(T.Value = 'again', 'prevented reset keeps value');
    Form.RemoveEventListener('reset', PreventReset);
    Form.Reset;
    Check(T.Value = 'def', 'unprevented reset restores again');
  finally
    Doc.Free;
  end;

  // ================= label activation =================
  Doc := TGpDocument.Parse(
    '<body><form id="f">' +
    '<label id="lab" for="cb">Check me</label>' +
    '<input id="cb" type="checkbox">' +
    '<label id="wrap">wrapped <input id="ti" type="text"></label>' +
    '<label id="dislab" for="dcb">disabled</label>' +
    '<input id="dcb" type="checkbox" disabled>' +
    '</form></body>');
  try
    var Lab := TGpHTMLLabelElement(Doc.GetElementById('lab'));
    var WrapLab := TGpHTMLLabelElement(Doc.GetElementById('wrap'));
    var Cb := TGpHTMLInputElement(Doc.GetElementById('cb'));
    var Ti := TGpHTMLInputElement(Doc.GetElementById('ti'));
    var DCb := TGpHTMLInputElement(Doc.GetElementById('dcb'));
    Check(Lab.Control = Cb, 'label for= control');
    Check(WrapLab.Control = Ti, 'label wrapping control');
    Check(Lab.Form = Doc.GetElementById('f'), 'label form owner');
    Lab.Click;
    Check(Cb.Checked, 'label click toggles control');
    TGpElement(Doc.GetElementById('dislab')).Click;
    Check(not DCb.Checked, 'label click on disabled control no-op');
  finally
    Doc.Free;
  end;

  // ================= input/change events =================
  Doc := TGpDocument.Parse(
    '<body>' +
    '<input id="t" type="text" value="hi">' +
    '<input id="cb" type="checkbox">' +
    '<select id="s"><option value="1">one</option><option value="2">two</option></select>' +
    '</body>');
  try
    var T := TGpHTMLInputElement(Doc.GetElementById('t'));
    var Cb := TGpHTMLInputElement(Doc.GetElementById('cb'));
    var S := TGpHTMLSelectElement(Doc.GetElementById('s'));
    InputCount := 0; ChangeCount := 0;
    WatchInputChange(T);
    WatchInputChange(Cb);
    WatchInputChange(S);

    T.Value := 'programmatic';
    Check((InputCount = 0) and (ChangeCount = 0), 'programmatic value set fires nothing');

    T.Focus;
    GpUserEditControl(T, 'typed');
    Check(T.Value = 'typed', 'user edit sets value');
    Check((InputCount = 1) and (ChangeCount = 0), 'user edit fires input only');
    T.Blur;
    Check(ChangeCount = 1, 'change fires on blur after user edit');
    T.Focus;
    T.Blur;
    Check(ChangeCount = 1, 'no change on blur without edit');

    Cb.Click;
    Check(Cb.Checked and (InputCount = 2) and (ChangeCount = 2),
      'checkbox click fires input+change');
    Cb.Click;
    Check((InputCount = 3) and (ChangeCount = 3), 'checkbox uncheck fires input+change');

    Check(GpUserSelectOption(S, 1), 'user select option');
    Check(S.Value = '2', 'select value after user change');
    Check((InputCount = 4) and (ChangeCount = 4), 'select user change fires input+change');
    Check(not GpUserSelectOption(S, 9), 'select out of range rejected');
  finally
    Doc.Free;
  end;

  // ================= focus management =================
  Doc := TGpDocument.Parse(
    '<body>' +
    '<button id="b1">one</button>' +
    '<input id="t1" type="text">' +
    '<div id="d1">plain</div>' +
    '<div id="d2" tabindex="-1">programmatic</div>' +
    '<input id="dis" type="text" disabled>' +
    '<input id="t2" type="text" tabindex="2">' +
    '<input id="t0" type="text" tabindex="1">' +
    '</body>');
  try
    var B1 := Doc.GetElementById('b1');
    var T1 := Doc.GetElementById('t1');
    var D1 := Doc.GetElementById('d1');
    var D2 := Doc.GetElementById('d2');
    var DisB := Doc.GetElementById('dis');
    var T2 := Doc.GetElementById('t2');
    var T0 := Doc.GetElementById('t0');
    FocusLog := nil;
    for var El in [B1, T1] do
    begin
      var E := El;
      E.AddEventListener('focus',
        procedure(const Ev: TGpEvent)
        begin
          LogFocus('focus:' + TGpElement(Ev.CurrentTarget).GetAttributeOrDefault('id', '?'));
        end);
      E.AddEventListener('focusin',
        procedure(const Ev: TGpEvent)
        begin
          LogFocus('focusin:' + TGpElement(Ev.CurrentTarget).GetAttributeOrDefault('id', '?'));
        end);
      E.AddEventListener('focusout',
        procedure(const Ev: TGpEvent)
        begin
          var Rel := '';
          if Ev is TGpFocusEvent then
          begin
            var RT := TGpFocusEvent(Ev).RelatedTarget;
            if RT is TGpElement then
              Rel := TGpElement(RT).GetAttributeOrDefault('id', '?');
          end;
          LogFocus('focusout:' + TGpElement(Ev.CurrentTarget).GetAttributeOrDefault('id', '?') + '->' + Rel);
        end);
      E.AddEventListener('blur',
        procedure(const Ev: TGpEvent)
        begin
          LogFocus('blur:' + TGpElement(Ev.CurrentTarget).GetAttributeOrDefault('id', '?'));
        end);
    end;

    B1.Focus;
    Check(Doc.ActiveElement = B1, 'button focused');
    Check((Length(FocusLog) = 2) and (FocusLog[0] = 'focus:b1') and (FocusLog[1] = 'focusin:b1'),
      'focus then focusin');
    T1.Focus;
    Check((Length(FocusLog) = 6) and (FocusLog[2] = 'focusout:b1->t1') and
          (FocusLog[3] = 'blur:b1') and (FocusLog[4] = 'focus:t1') and (FocusLog[5] = 'focusin:t1'),
      'focusout/blur old before focus new with relatedTarget');
    T1.Blur;
    Check(Doc.ActiveElement = Doc.Body, 'blur falls back to body');

    D1.Focus;
    Check(Doc.ActiveElement = Doc.Body, 'plain div not focusable');
    D2.Focus;
    Check(Doc.ActiveElement = D2, 'tabindex=-1 focusable programmatically');
    D2.Blur;
    DisB.Focus;
    Check(Doc.ActiveElement = Doc.Body, 'disabled not focusable');

    // Sequential navigation: positive tabindex first (t0=1, t2=2), then
    // document order (b1, t1); d2 (tabindex=-1) and dis skipped.
    Check(GpFocusNextElement(Doc, True) and (Doc.ActiveElement = T0), 'tab 1 -> tabindex=1');
    Check(T0.FocusVisible, 'sequential focus is focus-visible');
    Check(GpFocusNextElement(Doc, True) and (Doc.ActiveElement = T2), 'tab 2 -> tabindex=2');
    Check(GpFocusNextElement(Doc, True) and (Doc.ActiveElement = B1), 'tab 3 -> button');
    Check(GpFocusNextElement(Doc, True) and (Doc.ActiveElement = T1), 'tab 4 -> text input');
    Check(GpFocusNextElement(Doc, True) and (Doc.ActiveElement = T0), 'tab wraps to first');
    Check(GpFocusNextElement(Doc, False) and (Doc.ActiveElement = T1), 'shift-tab to last');
  finally
    Doc.Free;
  end;

  // ================= keyboard / mouse / composition =================
  Doc := TGpDocument.Parse(
    '<body><form id="f" action="/kb">' +
    '<input id="t" name="t" type="text" value="">' +
    '<button id="b">B</button>' +
    '</form></body>');
  Doc.URL := 'https://example.test/kbpage';
  try
    var T := TGpHTMLInputElement(Doc.GetElementById('t'));
    var B := TGpHTMLButtonElement(Doc.GetElementById('b'));
    InputCount := 0; ChangeCount := 0;
    WatchInputChange(T);
    T.Focus;
    T.SetSelectionRange(0, 0);
    CompData := '';
    T.AddEventListener('compositionupdate',
      procedure(const E: TGpEvent)
      begin
        if E is TGpCompositionEvent then
          CompData := TGpCompositionEvent(E).Data;
      end);
    T.AddEventListener('keydown',
      procedure(const E: TGpEvent)
      begin
        if PreventNextKey and (E is TGpKeyboardEvent) and
           (TGpKeyboardEvent(E).Key = 'x') then
          E.PreventDefault;
      end);

    var KI: TGpKeyInput;
    KI.Key := 'a'; KI.Code := 'KeyA';
    Check(GpDispatchKeyEvent(Doc, KI, True), 'keydown a not prevented');
    Check(T.Value = 'a', 'keydown inserts char');
    KI.Key := 'b';
    GpDispatchKeyEvent(Doc, KI, True);
    Check(T.Value = 'ab', 'second char appends at caret');
    Check(InputCount = 2, 'insertion fires input events');
    KI.Key := 'Backspace'; KI.Code := 'Backspace';
    GpDispatchKeyEvent(Doc, KI, True);
    Check(T.Value = 'a', 'Backspace deletes');
    PreventNextKey := True;
    KI.Key := 'x'; KI.Code := 'KeyX';
    GpDispatchKeyEvent(Doc, KI, True);
    Check(T.Value = 'a', 'prevented keydown does not insert');
    PreventNextKey := False;
    GpDispatchMouseEvent(B, 'mousedown', 0, 5, 5);
    Check(Doc.ActiveElement = B, 'mousedown focuses button');
    T.Focus;
    Check(GpDispatchCompositionEvent(Doc, 'compositionupdate', 'kana'), 'composition dispatched');
    Check(CompData = 'kana', 'composition data reaches listener');

    // Enter in a text input implicitly submits the form.
    Doc.PendingNavigationUrl := '';
    T.Value := 'final';
    KI.Key := 'Enter'; KI.Code := 'Enter';
    GpDispatchKeyEvent(Doc, KI, True);
    Check(Pos('https://example.test/kb?', Doc.PendingNavigationUrl) = 1,
      'Enter implicitly submits form');
  finally
    Doc.Free;
  end;

  // ================= clipboard =================
  Doc := TGpDocument.Parse('<body><input id="t" type="text" value="hello"></body>');
  try
    var T := TGpHTMLInputElement(Doc.GetElementById('t'));
    InputCount := 0;
    WatchInputChange(T);
    T.Focus;
    Check(not Doc.QueryCommandEnabled('copy') = False, 'copy enabled when editable focused');
    T.SetSelectionRange(0, 5);
    Check(Doc.ExecCommand('copy', False, ''), 'execCommand copy');
    Check(GpDocumentClipboard(Doc).GetText = 'hello', 'copy writes sink');
    T.SetSelectionRange(1, 3);
    Check(Doc.ExecCommand('cut', False, ''), 'execCommand cut');
    Check((T.Value = 'hlo') and (GpDocumentClipboard(Doc).GetText = 'el'), 'cut removes selection');
    Check(InputCount = 1, 'cut fires input');
    Check(Doc.ExecCommand('paste', False, ''), 'execCommand paste');
    Check(T.Value = 'hello', 'paste inserts at caret');
    Check(InputCount = 2, 'paste fires input');

    var BlockCopy: TGpEventListener :=
      procedure(const E: TGpEvent) begin E.PreventDefault; end;
    T.AddEventListener('copy', BlockCopy);
    T.SetSelectionRange(0, 5);
    GpSetDocumentClipboard(Doc, TGpMemoryClipboard.Create);
    Doc.ExecCommand('copy', False, '');
    Check(GpDocumentClipboard(Doc).GetText = '', 'prevented copy does not write sink');
    T.RemoveEventListener('copy', BlockCopy);
  finally
    Doc.Free;
  end;

  // ================= drag and drop =================
  Doc := TGpDocument.Parse(
    '<body><button id="src">drag me</button><textarea id="dst"></textarea><div id="plain">x</div></body>');
  try
    var Src := TGpHTMLButtonElement(Doc.GetElementById('src'));
    var Dst := TGpHTMLTextAreaElement(Doc.GetElementById('dst'));
    var Plain := TGpElement(Doc.GetElementById('plain'));
    var Transfer := TGpDataTransfer.Create;
    try
      Transfer.SetData('text', 'dragged text');
      Check(Transfer.GetData('text/plain') = 'dragged text', 'text format alias');
      Check(Transfer.GetData('text') = 'dragged text', 'text/plain alias');
      Check(Length(Transfer.Types) = 1, 'one transfer type');
      var DragStarted := False;
      Src.AddEventListener('dragstart',
        procedure(const E: TGpEvent) begin DragStarted := True; end);
      Check(GpBeginDrag(Src, Transfer), 'dragstart not prevented');
      Check(DragStarted, 'dragstart reached source');
      Dst.AddEventListener('dragover',
        procedure(const E: TGpEvent) begin E.PreventDefault; end);
      Check(GpDispatchDragOver(Dst, Transfer), 'dragover canceled allows drop');
      Check(GpDropOnElement(Dst, Transfer), 'drop on textarea inserts');
      Check(Dst.Value = 'dragged text', 'dropped text lands in textarea');
      Check(not GpDropOnElement(Plain, Transfer), 'drop on plain div has no default');
      GpEndDrag(Src, Transfer);
    finally
      Transfer.Free;
    end;
  finally
    Doc.Free;
  end;

  Writeln('GpFormsInput51Tests PASS');
end.
