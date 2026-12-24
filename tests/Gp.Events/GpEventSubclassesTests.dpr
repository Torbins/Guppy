{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpEventSubclassesTests;

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

uses
  System.SysUtils,
  Gp.Collections in '..\..\src\Gp.Base\Gp.Collections.pas',
  Gp.EventLoop in '..\..\src\Gp.Base\Gp.EventLoop.pas',
  Gp.Events in '..\..\src\Gp.Events\Gp.Events.pas';

procedure Check(Condition: Boolean; const Name: string);
begin
  if not Condition then begin Writeln('FAIL ', Name); Halt(1); end;
end;

var
  T: TGpEventTarget;
  ViewObj, RelObj: TObject;
  SeenMouse: Boolean;

begin
  ReportMemoryLeaksOnShutdown := True;
  ViewObj := TObject.Create;
  RelObj := TObject.Create;
  T := TGpEventTarget.Create;
  try
    // ---- TGpEventInit + positional constructor coexistence (28.b) ----
    var Init := TGpEventInit.Default;
    Check(not Init.Bubbles and not Init.Cancelable and not Init.Composed, 'event init defaults false');
    Init.Bubbles := True;
    Init.Cancelable := True;
    var Ev := TGpEvent.Create('x', Init);
    try
      Check(Ev.Bubbles and Ev.Cancelable and not Ev.Composed, 'event init fields');
      Check(not Ev.IsTrusted, 'script-created event untrusted');
      Check(Ev.ReturnValue, 'returnValue initially true');
      Check(Ev.TimeStamp > 0, 'timeStamp set');
      Ev.MarkTrusted;
      Check(Ev.IsTrusted, 'MarkTrusted sets isTrusted');
    finally Ev.Free; end;

    // ---- returnValue semantics ----
    var EvNC := TGpEvent.Create('nc', False, False);
    try
      EvNC.ReturnValue := False;
      Check(not EvNC.DefaultPrevented and EvNC.ReturnValue, 'returnValue=false no-op when not cancelable');
    finally EvNC.Free; end;
    T.AddEventListener('rv', procedure(const E: TGpEvent) begin E.ReturnValue := False; end);
    var EvRV := TGpEvent.Create('rv', False, True);
    try
      Check(not T.DispatchEvent(EvRV), 'returnValue=false prevents dispatch result');
      Check(EvRV.DefaultPrevented and not EvRV.ReturnValue, 'returnValue reflects prevented');
      EvRV.ReturnValue := True;
      Check(EvRV.DefaultPrevented, 'returnValue=true does not unprevent');
    finally EvRV.Free; end;
    T.RemoveAllEventListeners;

    // ---- UIEvent ----
    var UIInit := TGpUIEventInit.Default;
    UIInit.View := ViewObj;
    UIInit.Detail := 7;
    UIInit.Bubbles := True;
    var UEv := TGpUIEvent.Create('ui', UIInit);
    try
      Check(UEv.View = ViewObj, 'UIEvent view');
      Check(UEv.Detail = 7, 'UIEvent detail');
      Check(UEv.Bubbles, 'UIEvent bubbles from init');
    finally UEv.Free; end;

    // ---- MouseEvent ----
    var MInit := TGpMouseEventInit.Default;
    MInit.ClientX := 10.5;
    MInit.ClientY := 20.25;
    MInit.ScreenX := 100;
    MInit.ScreenY := 200;
    MInit.Button := 2;
    MInit.Buttons := 4;
    MInit.CtrlKey := True;
    MInit.ShiftKey := True;
    MInit.RelatedTarget := RelObj;
    var MEv := TGpMouseEvent.Create('mousedown', MInit);
    try
      Check(MEv.ClientX = 10.5, 'mouse clientX');
      Check(MEv.ClientY = 20.25, 'mouse clientY');
      Check(MEv.ScreenX = 100, 'mouse screenX');
      Check(MEv.Button = 2, 'mouse button');
      Check(MEv.Buttons = 4, 'mouse buttons');
      Check(MEv.CtrlKey and MEv.ShiftKey and not MEv.AltKey and not MEv.MetaKey, 'mouse modifiers');
      Check(MEv.RelatedTarget = RelObj, 'mouse relatedTarget identity outside shadow');
    finally MEv.Free; end;

    // dispatch carries subclass fields to listeners
    SeenMouse := False;
    T.AddEventListener('mousedown', procedure(const E: TGpEvent)
      begin
        SeenMouse := (E is TGpMouseEvent) and (TGpMouseEvent(E).ClientX = 10.5) and (TGpMouseEvent(E).Button = 2);
      end);
    var MEv2 := TGpMouseEvent.Create('mousedown', MInit);
    try T.DispatchEvent(MEv2); finally MEv2.Free; end;
    Check(SeenMouse, 'mouse fields visible in listener');
    T.RemoveAllEventListeners;

    // ---- PointerEvent (extends MouseEvent fields) ----
    var PInit := TGpPointerEventInit.Default;
    PInit.PointerId := 42;
    PInit.PointerType := 'pen';
    PInit.IsPrimary := True;
    PInit.Pressure := 0.5;
    PInit.Width := 3;
    PInit.Height := 4;
    PInit.ClientX := 8;
    var PEv := TGpPointerEvent.Create('pointerdown', PInit);
    try
      Check(PEv is TGpMouseEvent, 'pointer is a mouse event');
      Check(PEv.PointerId = 42, 'pointerId');
      Check(PEv.PointerType = 'pen', 'pointerType');
      Check(PEv.IsPrimary, 'pointer isPrimary');
      Check(PEv.Pressure = 0.5, 'pointer pressure');
      Check(PEv.ClientX = 8, 'pointer inherits clientX');
    finally PEv.Free; end;

    // ---- WheelEvent ----
    var WInit := TGpWheelEventInit.Default;
    WInit.DeltaX := 1;
    WInit.DeltaY := -120;
    WInit.DeltaZ := 2;
    WInit.DeltaMode := 1;
    var WEv := TGpWheelEvent.Create('wheel', WInit);
    try
      Check(WEv is TGpMouseEvent, 'wheel is a mouse event');
      Check(WEv.DeltaX = 1, 'wheel deltaX');
      Check(WEv.DeltaY = -120, 'wheel deltaY');
      Check(WEv.DeltaZ = 2, 'wheel deltaZ');
      Check(WEv.DeltaMode = 1, 'wheel deltaMode');
    finally WEv.Free; end;

    // ---- KeyboardEvent ----
    var KInit := TGpKeyboardEventInit.Default;
    KInit.Key := 'Enter';
    KInit.Code := 'Enter';
    KInit.Location := 0;
    KInit.&Repeat := True;
    KInit.AltKey := True;
    var KEv := TGpKeyboardEvent.Create('keydown', KInit);
    try
      Check(KEv is TGpUIEvent, 'keyboard is a UI event');
      Check(KEv.Key = 'Enter', 'keyboard key');
      Check(KEv.Code = 'Enter', 'keyboard code');
      Check(KEv.&Repeat, 'keyboard repeat');
      Check(KEv.AltKey and not KEv.CtrlKey, 'keyboard modifiers');
    finally KEv.Free; end;

    // ---- InputEvent ----
    var IInit := TGpInputEventInit.Default;
    IInit.Data := 'a';
    IInit.InputType := 'insertText';
    IInit.IsComposing := True;
    var IEv := TGpInputEvent.Create('beforeinput', IInit);
    try
      Check(IEv.Data = 'a', 'input data');
      Check(IEv.InputType = 'insertText', 'input inputType');
      Check(IEv.IsComposing, 'input isComposing');
    finally IEv.Free; end;

    // ---- FocusEvent ----
    var FInit := TGpFocusEventInit.Default;
    FInit.Bubbles := True;
    FInit.RelatedTarget := RelObj;
    var FEv := TGpFocusEvent.Create('focusin', FInit);
    try
      Check(FEv.Bubbles, 'focus bubbles');
      Check(FEv.RelatedTarget = RelObj, 'focus relatedTarget');
    finally FEv.Free; end;

    // ---- ProgressEvent ----
    var PrInit := TGpProgressEventInit.Default;
    PrInit.LengthComputable := True;
    PrInit.Loaded := 50;
    PrInit.Total := 100;
    var PrEv := TGpProgressEvent.Create('progress', PrInit);
    try
      Check(PrEv.LengthComputable, 'progress lengthComputable');
      Check(PrEv.Loaded = 50, 'progress loaded');
      Check(PrEv.Total = 100, 'progress total');
    finally PrEv.Free; end;

    // ---- SubmitEvent ----
    var SInit := TGpSubmitEventInit.Default;
    SInit.Bubbles := True;
    SInit.Cancelable := True;
    SInit.Submitter := RelObj;
    var SEv := TGpSubmitEvent.Create('submit', SInit);
    try
      Check(SEv.Submitter = RelObj, 'submit submitter');
      Check(SEv.Cancelable, 'submit cancelable');
    finally SEv.Free; end;

    // ---- PageTransitionEvent ----
    var PTInit := TGpPageTransitionEventInit.Default;
    PTInit.Persisted := True;
    var PTEv := TGpPageTransitionEvent.Create('pagehide', PTInit);
    try
      Check(PTEv.Persisted, 'pageTransition persisted');
    finally PTEv.Free; end;
  finally
    T.Free;
    ViewObj.Free;
    RelObj.Free;
  end;

  Writeln('GpEventSubclassesTests PASS');
end.
