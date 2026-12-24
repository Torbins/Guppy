{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpDomW3Tests;

// PLAN W3: listener identity (DOM "add/remove an event listener"), IDL event
// handlers (activation order, replacement, deactivation, body -> window
// forwarding), AbortSignal statics, legacy Event/UIEvent/MouseEvent/
// KeyboardEvent members, the new event interfaces and createEvent names.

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
  Log: string;

function Fire(ATarget: TGpEventTarget; const AType: string; ABubbles: Boolean = False): Boolean;
var
  E: TGpEvent;
begin
  E := TGpEvent.Create(AType, ABubbles, True);
  try
    Result := ATarget.DispatchEvent(E);
  finally
    E.Free;
  end;
end;

procedure TestListenerIdentity;
var
  Doc: TGpDocument;
  E: TGpElement;
  A, B: TGpEventListener;
  AC: TGpAbortController;
begin
  Doc := TGpDocument.Parse('<body><div id=d></div></body>');
  try
    E := Doc.GetElementById('d');
    A := procedure(const Ev: TGpEvent) begin Log := Log + 'A'; end;
    B := procedure(const Ev: TGpEvent) begin Log := Log + 'B'; end;
    E.AddEventListener('x', A);
    E.AddEventListener('x', B);
    E.AddEventListener('x', A); // duplicate (type, callback, capture): ignored
    E.AddEventListener('x', A, True); // capture variant is distinct
    Log := '';
    Fire(E, 'x');
    Check(Log = 'AAB', 'two callbacks per type, capture variant, duplicate ignored: ' + Log);
    E.RemoveEventListener('x', A);
    Log := '';
    Fire(E, 'x');
    Check(Log = 'AB', 'remove removes only that callback (capture A remains): ' + Log);
    E.RemoveEventListener('x', A, True);
    E.RemoveEventListener('x', B);
    E.AddEventListener('y', A, False, True); // once
    E.AddEventListener('y', B);
    Log := '';
    Fire(E, 'y');
    Fire(E, 'y');
    Check(Log = 'ABB', 'once removes only its own listener: ' + Log);
    AC := TGpAbortController.Create;
    try
      E.AddEventListener('z', A, False, False, False, AC.Signal);
      E.AddEventListener('z', B);
      AC.Abort;
      Log := '';
      Fire(E, 'z');
      Check(Log = 'B', 'abort signal removes only its listener: ' + Log);
    finally
      AC.Free;
    end;
  finally
    Doc.Free;
  end;
end;

procedure TestEventHandlers;
var
  Doc: TGpDocument;
  E: TGpElement;
  Body: TGpHTMLBodyElement;
  B: TGpEventListener;
  H1, H2: TGpEventHandler;
begin
  Doc := TGpDocument.Parse('<body><div id=d></div></body>');
  try
    E := Doc.GetElementById('d');
    Body := TGpHTMLBodyElement(Doc.Body);
    H1 := procedure(const Ev: TGpEvent) begin Log := Log + '1'; end;
    H2 := procedure(const Ev: TGpEvent) begin Log := Log + '2'; end;
    B := procedure(const Ev: TGpEvent) begin Log := Log + 'B'; end;
    E.OnClick := H1;
    E.AddEventListener('click', B);
    Log := '';
    Fire(E, 'click');
    Check(Log = '1B', 'handler activated before later listener: ' + Log);
    E.OnClick := H2;
    Log := '';
    Fire(E, 'click');
    Check(Log = '2B', 'replacement keeps the handler position: ' + Log);
    Check(Assigned(E.OnClick) and Assigned(E.GetEventHandler('click')), 'handler readable');
    E.OnClick := nil;
    Log := '';
    Fire(E, 'click');
    Check((Log = 'B') and not Assigned(E.OnClick), 'nil deactivates: ' + Log);
    E.OnClick := H1;
    Log := '';
    Fire(E, 'click');
    Check(Log = 'B1', 're-activated handler goes after existing listeners: ' + Log);
    E.OnClick := nil;
    E.RemoveEventListener('click', B);
    // handler preventing default
    E.OnSubmit := procedure(const Ev: TGpEvent) begin Ev.PreventDefault; end;
    Check(not Fire(E, 'submit'), 'handler can cancel via PreventDefault');
    // body: Window-reflecting and WindowEventHandlers forward to the window
    Body.OnLoad := H1;
    Check(Assigned(Doc.WindowTarget.GetEventHandler('load')) and not Assigned(Body.GetEventHandler('load')),
      'body.onload is the window handler');
    Body.OnHashchange := H2;
    Log := '';
    Fire(Doc.WindowTarget, 'hashchange');
    Check(Log = '2', 'body.onhashchange fires on window: ' + Log);
    Check(Assigned(Body.OnHashchange), 'body window handler readable');
    Body.OnClick := H2;
    Check(Assigned(Body.GetEventHandler('click')), 'body.onclick stays on body');
    Body.OnLoad := nil;
    Check(not Assigned(Doc.WindowTarget.GetEventHandler('load')), 'body.onload cleared on window');
    // document and shadow root handlers
    Doc.OnReadystatechange := H1;
    Log := '';
    Fire(Doc, 'readystatechange');
    Check(Log = '1', 'document handler: ' + Log);
    var SR := E.AttachShadow;
    SR.OnSlotChange := H2;
    Check(Assigned(SR.GetEventHandler('slotchange')), 'shadow root onslotchange');
  finally
    Doc.Free;
  end;
end;

procedure TestAbortSignal;
var
  AC: TGpAbortController;
  S, A2, AnyS: TGpAbortSignal;
  Fired: Integer;
begin
  S := TGpAbortSignal.Abort('why');
  try
    Check(S.Aborted and (S.Reason = 'why') and S.ThrowIfAborted, 'AbortSignal.abort');
  finally
    S.Free;
  end;
  var TSig := TGpAbortSignal.Timeout(10);
  try
    Fired := 0;
    TSig.OnAbort := procedure(const Ev: TGpEvent) begin Inc(Fired); end;
    Check(not TSig.Aborted, 'AbortSignal.timeout pending');
    GpDefaultEventLoop.AdvanceTimeMs(9);
    Check(not TSig.Aborted, 'timeout not due at 9 ms');
    GpDefaultEventLoop.AdvanceTimeMs(1);
    Check(TSig.Aborted and (TSig.Reason = 'TimeoutError') and (Fired = 1),
      'timeout aborts with TimeoutError + onabort');
  finally
    TSig.Free;
  end;
  // Freeing before the deadline cancels the timer: no fire on a freed signal.
  var Early := TGpAbortSignal.Timeout(10);
  Early.Free;
  GpDefaultEventLoop.AdvanceTimeMs(20);
  AC := TGpAbortController.Create;
  try
    A2 := TGpAbortSignal.Abort('done');
    AnyS := TGpAbortSignal.Any([AC.Signal, A2]);
    try
      Check(AnyS.Aborted and (AnyS.Reason = 'done'), 'any: already-aborted source');
    finally
      AnyS.Free;
      A2.Free;
    end;
    AnyS := TGpAbortSignal.Any([AC.Signal]);
    try
      Fired := 0;
      AnyS.OnAbort := procedure(const Ev: TGpEvent) begin Inc(Fired); end;
      Check(not AnyS.Aborted and not AnyS.ThrowIfAborted, 'any: pending');
      AC.Abort('stop');
      Check(AnyS.Aborted and (AnyS.Reason = 'stop') and (Fired = 1), 'any follows source + onabort');
    finally
      AnyS.Free;
    end;
  finally
    AC.Free;
  end;
  // dependent freed before its source: no dangling reference
  AC := TGpAbortController.Create;
  try
    AnyS := TGpAbortSignal.Any([AC.Signal]);
    AnyS.Free;
    AC.Abort; // must not touch the freed dependent
    Check(AC.Signal.Aborted, 'source aborts after dependent freed');
  finally
    AC.Free;
  end;
end;

procedure TestLegacyMembers;
var
  Doc: TGpDocument;
  Outer, Inner: TGpElement;
  E: TGpEvent;
  MI: TGpMouseEventInit;
  M: TGpMouseEvent;
  KI: TGpKeyboardEventInit;
  K: TGpKeyboardEvent;
  WI: TGpWheelEventInit;
  W: TGpWheelEvent;
  CE: TGpCustomEvent;
begin
  Doc := TGpDocument.Parse('<body><div id=o><span id=i></span></div></body>');
  try
    Outer := Doc.GetElementById('o');
    Inner := Doc.GetElementById('i');
    Inner.AddEventListener('b', procedure(const Ev: TGpEvent) begin Ev.CancelBubble := True; end);
    Outer.AddEventListener('b', procedure(const Ev: TGpEvent) begin Log := Log + 'outer'; end);
    Log := '';
    Fire(Inner, 'b', True);
    Check(Log = '', 'cancelBubble stops propagation');
    E := TGpEvent.Create('a');
    try
      E.InitEvent('renamed', True, True);
      Check((E.&Type = 'renamed') and E.Bubbles and E.Cancelable, 'initEvent');
      Inner.AddEventListener('renamed', procedure(const Ev: TGpEvent)
        begin
          Ev.InitEvent('ignored');
          Check(Ev.&Type = 'renamed', 'initEvent ignored while dispatching');
          Check(Ev.OriginalTarget = Ev.Target, 'originalTarget');
        end);
      Inner.DispatchEvent(E);
    finally
      E.Free;
    end;
  finally
    Doc.Free;
  end;

  MI := TGpMouseEventInit.Default;
  MI.ClientX := 10;
  MI.ClientY := 20;
  MI.Button := 2;
  MI.CtrlKey := True;
  M := TGpMouseEvent.Create('click', MI);
  try
    Check((M.PageX = 10) and (M.X = 10) and (M.PageY = 20) and (M.Which = 3), 'mouse page/x/which');
    Check(M.GetModifierState('Control') and not M.GetModifierState('Shift'), 'mouse getModifierState');
    M.InitMouseEvent('dblclick', True, False, nil, 2, 1, 2, 3, 4, False, True, False, False, 0, nil);
    Check((M.&Type = 'dblclick') and (M.ClientX = 3) and M.AltKey and (M.Detail = 2), 'initMouseEvent');
  finally
    M.Free;
  end;

  KI := TGpKeyboardEventInit.Default;
  KI.Key := 'a';
  K := TGpKeyboardEvent.Create('keydown', KI);
  try
    Check((K.KeyCode = 65) and (K.CharCode = 0) and (K.Which = 65), 'keydown keyCode');
  finally
    K.Free;
  end;
  K := TGpKeyboardEvent.Create('keypress', KI);
  try
    Check((K.CharCode = 97) and (K.KeyCode = 97), 'keypress charCode');
  finally
    K.Free;
  end;
  KI.Key := 'Enter';
  KI.ShiftKey := True;
  KI.IsComposing := True;
  K := TGpKeyboardEvent.Create('keyup', KI);
  try
    Check((K.KeyCode = 13) and K.GetModifierState('Shift') and K.IsComposing, 'named keyCode, isComposing');
    K.InitKeyboardEvent('keydown', True, True, nil, 'Escape');
    Check((K.Key = 'Escape') and (K.KeyCode = 27), 'initKeyboardEvent');
  finally
    K.Free;
  end;

  WI := TGpWheelEventInit.Default;
  WI.DeltaY := 3;
  WI.DeltaMode := 1;
  W := TGpWheelEvent.Create('wheel', WI);
  try
    Check((W.WheelDeltaY = -120) and (W.WheelDelta = -120) and (W.WheelDeltaX = 0), 'legacy wheelDelta (lines)');
  finally
    W.Free;
  end;

  CE := TGpCustomEvent.Create('c');
  try
    CE.InitCustomEvent('d', True, False, CE);
    Check((CE.&Type = 'd') and (CE.Detail = CE), 'initCustomEvent');
  finally
    CE.Free;
  end;
end;

procedure TestNewEvents;
var
  CI: TGpCloseEventInit;
  Cl: TGpCloseEvent;
  EI: TGpErrorEventInit;
  Er: TGpErrorEvent;
  MI: TGpMessageEventInit;
  Ms: TGpMessageEvent;
  SI: TGpStorageEventInit;
  St: TGpStorageEvent;
  TI: TGpTouchInit;
  T1, T2: TGpTouch;
  TEI: TGpTouchEventInit;
  TE: TGpTouchEvent;
  HI: TGpHashChangeEventInit;
  Hc: TGpHashChangeEvent;
  TgI: TGpToggleEventInit;
  Tg: TGpToggleEvent;
  CmI: TGpCompositionEventInit;
  Cm: TGpCompositionEvent;
  DI: TGpDragEventInit;
  Dr: TGpDragEvent;
  Tx: TGpTextEvent;
  BU: TGpBeforeUnloadEvent;
  AnI: TGpAnimationEventInit;
  An: TGpAnimationEvent;
begin
  CI := Default(TGpCloseEventInit);
  CI.WasClean := True;
  CI.Code := 1000;
  CI.Reason := 'bye';
  Cl := TGpCloseEvent.Create('close', CI);
  try
    Check(Cl.WasClean and (Cl.Code = 1000) and (Cl.Reason = 'bye'), 'CloseEvent');
  finally
    Cl.Free;
  end;
  EI := Default(TGpErrorEventInit);
  EI.Message := 'boom';
  EI.Lineno := 7;
  Er := TGpErrorEvent.Create('error', EI);
  try
    Check((Er.Message = 'boom') and (Er.Lineno = 7) and (Er.Error = nil), 'ErrorEvent');
  finally
    Er.Free;
  end;
  MI := Default(TGpMessageEventInit);
  MI.Origin := 'https://a.test';
  MI.Ports := [nil, nil];
  Ms := TGpMessageEvent.Create('message', MI);
  try
    Check((Ms.Origin = 'https://a.test') and (Length(Ms.Ports) = 2), 'MessageEvent');
    Ms.InitMessageEvent('message', False, False, nil, 'https://b.test', '7');
    Check((Ms.Origin = 'https://b.test') and (Ms.LastEventId = '7'), 'initMessageEvent');
  finally
    Ms.Free;
  end;
  SI := Default(TGpStorageEventInit);
  SI.Key := 'k';
  SI.NewValue := 'v';
  St := TGpStorageEvent.Create('storage', SI);
  try
    Check((St.Key = 'k') and (St.NewValue = 'v') and (St.OldValue = ''), 'StorageEvent');
    St.InitStorageEvent('storage', False, False, 'k2', 'o', 'n', 'u');
    Check((St.Key = 'k2') and (St.Url = 'u'), 'initStorageEvent');
  finally
    St.Free;
  end;
  HI := Default(TGpHashChangeEventInit);
  HI.OldURL := 'a#1';
  HI.NewURL := 'a#2';
  Hc := TGpHashChangeEvent.Create('hashchange', HI);
  try
    Check((Hc.OldURL = 'a#1') and (Hc.NewURL = 'a#2'), 'HashChangeEvent');
  finally
    Hc.Free;
  end;
  TgI := Default(TGpToggleEventInit);
  TgI.OldState := 'closed';
  TgI.NewState := 'open';
  Tg := TGpToggleEvent.Create('toggle', TgI);
  try
    Check((Tg.OldState = 'closed') and (Tg.NewState = 'open'), 'ToggleEvent');
  finally
    Tg.Free;
  end;
  CmI := Default(TGpCompositionEventInit);
  CmI.Data := 'x';
  Cm := TGpCompositionEvent.Create('compositionend', CmI);
  try
    Check((Cm.Data = 'x') and (Length(Cm.Ranges) = 0), 'CompositionEvent');
    Cm.InitCompositionEvent('compositionupdate', True, False, nil, 'y');
    Check((Cm.Data = 'y') and Cm.Bubbles, 'initCompositionEvent');
  finally
    Cm.Free;
  end;
  DI := Default(TGpDragEventInit);
  DI.Mouse := TGpMouseEventInit.Default;
  DI.Mouse.ClientX := 5;
  Dr := TGpDragEvent.Create('drop', DI);
  try
    Check((Dr.ClientX = 5) and (Dr.DataTransfer = nil), 'DragEvent');
  finally
    Dr.Free;
  end;
  Tx := TGpTextEvent.Create('textInput', TGpUIEventInit.Default);
  try
    Tx.InitTextEvent('textInput', True, True, nil, 'ab');
    Check(Tx.Data = 'ab', 'TextEvent');
  finally
    Tx.Free;
  end;
  BU := TGpBeforeUnloadEvent.Create('beforeunload');
  try
    BU.ReturnValue := 'leave?';
    Check(BU.ReturnValue = 'leave?', 'BeforeUnloadEvent.returnValue');
  finally
    BU.Free;
  end;
  AnI := Default(TGpAnimationEventInit);
  AnI.AnimationName := 'spin';
  AnI.ElapsedTime := 1.5;
  An := TGpAnimationEvent.Create('animationend', AnI);
  try
    Check((An.AnimationName = 'spin') and (An.ElapsedTime = 1.5), 'AnimationEvent');
  finally
    An.Free;
  end;

  TI := Default(TGpTouchInit);
  TI.Identifier := 1;
  TI.ClientX := 3;
  TI.RadiusX := 2.6;
  T1 := TGpTouch.Create(TI);
  TI.Identifier := 2;
  T2 := TGpTouch.Create(TI);
  try
    Check((T1.Identifier = 1) and (T1.ClientX = 3) and (T1.RadiusX = 3), 'Touch');
    TEI := Default(TGpTouchEventInit);
    TEI.Touches := [T1, T2];
    TEI.ChangedTouches := [T2];
    TEI.ShiftKey := True;
    TE := TGpTouchEvent.Create('touchstart', TEI);
    try
      Check((TE.Touches.Length = 2) and (TE.Touches.Item(1) = T2) and (TE.Touches.Item(5) = nil) and
        (TE.ChangedTouches.Length = 1) and (TE.TargetTouches.Length = 0) and TE.ShiftKey, 'TouchEvent/TouchList');
    finally
      TE.Free;
    end;
  finally
    T1.Free;
    T2.Free;
  end;
end;

// 64.f: PointerEvent pen members + coalesced/predicted events from the
// init dictionary; InputEvent data / dataTransfer / targetRanges storage.
procedure TestPointerInputMembers;
var
  PInit: TGpPointerEventInit;
  PE, Pred, Coa: TGpPointerEvent;
  IInit: TGpInputEventInit;
  IE: TGpInputEvent;
  DT: TGpDataTransfer;
  R1, R2: TObject;
begin
  PInit := TGpPointerEventInit.Default;
  PInit.PointerType := 'mouse';
  PE := TGpPointerEvent.Create('pointermove', PInit);
  try
    Check((PE.TangentialPressure = 0) and (PE.TiltX = 0) and (PE.TiltY = 0) and
      (PE.Twist = 0) and (PE.PersistentDeviceId = 0), 'pointer pen defaults 0');
    Check((Abs(PE.AltitudeAngle - 1.5707963267948966) < 0.000001) and (PE.AzimuthAngle = 0),
      'pointer no-tilt altitude pi/2, azimuth 0');
    Check((Length(PE.GetPredictedEvents) = 0) and (Length(PE.GetCoalescedEvents) = 0),
      'pointer predicted/coalesced empty by default');
  finally
    PE.Free;
  end;
  Pred := TGpPointerEvent.Create('pointermove', PInit);
  Coa := TGpPointerEvent.Create('pointermove', PInit);
  try
    PInit.PointerType := 'pen';
    PInit.TangentialPressure := 0.25;
    PInit.TiltX := 10;
    PInit.TiltY := -5;
    PInit.Twist := 90;
    PInit.AltitudeAngle := 0.5;
    PInit.AzimuthAngle := 1.25;
    PInit.PersistentDeviceId := 7;
    PInit.PredictedEvents := [Pred];
    PInit.CoalescedEvents := [Coa];
    PE := TGpPointerEvent.Create('pointerdown', PInit);
    try
      Check((PE.TangentialPressure = 0.25) and (PE.TiltX = 10) and (PE.TiltY = -5) and
        (PE.Twist = 90) and (PE.PersistentDeviceId = 7), 'pointer pen values from init');
      Check((Abs(PE.AltitudeAngle - 0.5) < 0.000001) and (Abs(PE.AzimuthAngle - 1.25) < 0.000001),
        'pointer angles from init');
      Check((Length(PE.GetPredictedEvents) = 1) and (PE.GetPredictedEvents[0] = Pred),
        'predicted events stored');
      Check((Length(PE.GetCoalescedEvents) = 1) and (PE.GetCoalescedEvents[0] = Coa),
        'coalesced events stored');
      var Arr := PE.GetPredictedEvents;
      SetLength(Arr, 0);
      Check(Length(PE.GetPredictedEvents) = 1, 'predicted events returned as a copy');
    finally
      PE.Free;
    end;
  finally
    Pred.Free;
    Coa.Free;
  end;

  DT := TGpDataTransfer.Create;
  R1 := TObject.Create;
  R2 := TObject.Create;
  try
    IInit := TGpInputEventInit.Default;
    IInit.Data := 'x';
    IInit.InputType := 'insertFromPaste';
    IInit.DataTransfer := DT;
    IInit.TargetRanges := [R1, R2];
    IE := TGpInputEvent.Create('input', IInit);
    try
      Check((IE.Data = 'x') and (IE.InputType = 'insertFromPaste'), 'input data/inputType');
      Check(IE.DataTransfer = DT, 'input dataTransfer from init');
      Check((Length(IE.GetTargetRanges) = 2) and (IE.GetTargetRanges[0] = R1) and
        (IE.GetTargetRanges[1] = R2), 'input targetRanges from init');
      var Ranges := IE.GetTargetRanges;
      SetLength(Ranges, 0);
      Check(Length(IE.GetTargetRanges) = 2, 'targetRanges returned as a copy');
    finally
      IE.Free;
    end;
    IE := TGpInputEvent.Create('beforeinput', TGpInputEventInit.Default);
    try
      Check((IE.DataTransfer = nil) and (Length(IE.GetTargetRanges) = 0),
        'input defaults: no dataTransfer, no ranges');
    finally
      IE.Free;
    end;
  finally
    DT.Free;
    R1.Free;
    R2.Free;
  end;
end;

procedure TestCreateEvent;
var
  Doc: TGpDocument;
  Names: array[0..7] of string;
  Classes: array[0..7] of TClass;
begin
  Names[0] := 'BeforeUnloadEvent'; Classes[0] := TGpBeforeUnloadEvent;
  Names[1] := 'CompositionEvent'; Classes[1] := TGpCompositionEvent;
  Names[2] := 'DragEvent'; Classes[2] := TGpDragEvent;
  Names[3] := 'HashChangeEvent'; Classes[3] := TGpHashChangeEvent;
  Names[4] := 'MessageEvent'; Classes[4] := TGpMessageEvent;
  Names[5] := 'StorageEvent'; Classes[5] := TGpStorageEvent;
  Names[6] := 'TextEvent'; Classes[6] := TGpTextEvent;
  Names[7] := 'TouchEvent'; Classes[7] := TGpTouchEvent;
  Doc := TGpDocument.Create;
  try
    for var I := 0 to 7 do
    begin
      var Ev := Doc.CreateEvent(Names[I]);
      try
        Check((Ev <> nil) and (Ev.ClassType = Classes[I]), 'createEvent ' + Names[I]);
      finally
        Ev.Free;
      end;
    end;
  finally
    Doc.Free;
  end;
end;

begin
  ReportMemoryLeaksOnShutdown := True;
  TestListenerIdentity;
  TestEventHandlers;
  TestAbortSignal;
  TestLegacyMembers;
  TestPointerInputMembers;
  TestNewEvents;
  TestCreateEvent;
  Writeln('GpDomW3Tests PASS');
end.
