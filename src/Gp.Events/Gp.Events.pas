{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

unit Gp.Events;

// Gp.Events вЂ” DOM event model (capture/bubble), Pascal-native.
// Reference (semantics only, no linkage): firefox/dom/events.
// `TGpEventTarget`, `TGpEvent`, `TGpCustomEvent`, `TGpEventListener`.
// Listeners are `reference to procedure`. No exception crosses dispatch.
// `once`, `capture`, `passive`; `preventDefault`, `stopPropagation`,
// `stopImmediatePropagation`. Dispatch order: capture root->target,
// at-target, bubble target->root (if event.Bubbles). Memory: listeners
// are non-owning callbacks; `once` listeners removed after invocation;
// `RemoveEventListener` matches type+capture (anonymous-method identity not relied upon). No `[unsafe]`.
// `signal`/`AbortController`: `TGpAbortController`, `TGpAbortSignal`;
// `AddEventListener(..., ASignal)`. Abort removes listeners + fires `abort`.
// One listener per (type,capture); re-add ignored. `passive` enforced
// (passive listener `preventDefault` is ignored). Step 28: event
// subclasses (UI/Mouse/Pointer/Wheel/Keyboard/Input/Focus/Progress/
// Submit/PageTransition) with init records, `isTrusted`, `returnValue`,
// shadow retargeting + `composed` path truncation (via the
// ParentEventTargetForEvent / AdjustEventTarget virtuals, implemented by
// Gp.Dom), a window event target at the top of the path
// (WindowEventTarget virtual; TGpDocument supplies it), and the
// ActivationBehavior default-action hook on TGpEventTarget. Staged:
// composedPath is retained after dispatch (browsers clear it), slottable
// event paths follow the light tree (no slot limb), no getModifierState.

{$ALIGN 8}
{$MINENUMSIZE 4}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

interface

uses
  System.SysUtils, System.Classes, Gp.Collections;

type
  TGpEventPhase = (gpPhaseNone, gpPhaseCapture, gpPhaseAtTarget, gpPhaseBubble);

  TGpEventTarget = class;

  // Event constructor init dictionary (28.b).
  TGpEventInit = record
    Bubbles: Boolean;
    Cancelable: Boolean;
    Composed: Boolean;
    class function Default: TGpEventInit; static;
  end;

  TGpEvent = class
  private
    FType: string;
    FTarget: TObject;
    FCurrentTarget: TObject;
    FEventPhase: TGpEventPhase;
    FBubbles: Boolean;
    FCancelable: Boolean;
    FComposed: Boolean;
    FDefaultPrevented: Boolean;
    FPropagationStopped: Boolean;
    FImmediatePropagationStopped: Boolean;
    FInPassive: Boolean;
    FIsTrusted: Boolean;
    FPath: TArray<TObject>;
    FTimeStamp: UInt64;
    procedure InitFields(const AType: string; ABubbles, ACancelable, AComposed: Boolean);
    function GetTarget: TObject;
    function GetReturnValue: Boolean;
    procedure SetReturnValue(AValue: Boolean);
  protected
    // Retargets AObject against the current invocation target tree
    // (shadow adjustment; identity outside shadow trees).
    function AdjustForCurrentTarget(AObject: TObject): TObject;
  public
    constructor Create(const AType: string; const ABubbles: Boolean = False; const ACancelable: Boolean = False; const AComposed: Boolean = False); overload;
    constructor Create(const AType: string; const AInit: TGpEventInit); overload;
    procedure PreventDefault;
    procedure StopPropagation;
    procedure StopImmediatePropagation;
    // UA-only: marks the event trusted (script-created events start
    // untrusted and dispatchEvent does not change that).
    procedure MarkTrusted;
    // reset for redispatch
    procedure Reset(const ANewTarget: TObject);
    function ComposedPath: TArray<TObject>; // raw invocation path, target -> root/window
    property &Type: string read FType;
    // Adjusted target for the current invocation target's tree (28.c);
    // the raw dispatched target outside dispatch.
    property Target: TObject read GetTarget;
    property CurrentTarget: TObject read FCurrentTarget;
    property EventPhase: TGpEventPhase read FEventPhase;
    property Bubbles: Boolean read FBubbles;
    property Cancelable: Boolean read FCancelable;
    property Composed: Boolean read FComposed;
    property DefaultPrevented: Boolean read FDefaultPrevented;
    property IsTrusted: Boolean read FIsTrusted;
    // Legacy: reads not-defaultPrevented; setting False prevents default.
    property ReturnValue: Boolean read GetReturnValue write SetReturnValue;
    property TimeStamp: UInt64 read FTimeStamp;
  end;

  TGpCustomEvent = class(TGpEvent)
  private
    FDetail: TObject; // non-owning
  public
    constructor Create(const AType: string; const ADetail: TObject = nil; const ABubbles: Boolean = False; const ACancelable: Boolean = False);
    property Detail: TObject read FDetail;
  end;

  // ---------- event subclasses (28.a) ----------

  TGpUIEventInit = record
    Bubbles: Boolean;
    Cancelable: Boolean;
    Composed: Boolean;
    View: TObject; // non-owning window/view
    Detail: Integer;
    class function Default: TGpUIEventInit; static;
  end;

  TGpUIEvent = class(TGpEvent)
  private
    FView: TObject; // non-owning
    FDetail: Integer;
  public
    constructor Create(const AType: string; const AInit: TGpUIEventInit); overload;
    property View: TObject read FView;
    property Detail: Integer read FDetail;
  end;

  TGpMouseEventInit = record
    Bubbles: Boolean;
    Cancelable: Boolean;
    Composed: Boolean;
    View: TObject;
    Detail: Integer;
    ScreenX: Double;
    ScreenY: Double;
    ClientX: Double;
    ClientY: Double;
    CtrlKey: Boolean;
    AltKey: Boolean;
    ShiftKey: Boolean;
    MetaKey: Boolean;
    Button: Integer;
    Buttons: Integer;
    RelatedTarget: TObject; // non-owning; retargeted on read during dispatch
    class function Default: TGpMouseEventInit; static;
  end;

  TGpMouseEvent = class(TGpUIEvent)
  private
    FScreenX, FScreenY, FClientX, FClientY: Double;
    FCtrlKey, FAltKey, FShiftKey, FMetaKey: Boolean;
    FButton, FButtons: Integer;
    FRelatedTarget: TObject; // non-owning raw value
    function GetRelatedTarget: TObject;
  public
    constructor Create(const AType: string; const AInit: TGpMouseEventInit); overload;
    property ScreenX: Double read FScreenX;
    property ScreenY: Double read FScreenY;
    property ClientX: Double read FClientX;
    property ClientY: Double read FClientY;
    property CtrlKey: Boolean read FCtrlKey;
    property AltKey: Boolean read FAltKey;
    property ShiftKey: Boolean read FShiftKey;
    property MetaKey: Boolean read FMetaKey;
    property Button: Integer read FButton;
    property Buttons: Integer read FButtons;
    property RelatedTarget: TObject read GetRelatedTarget;
  end;

  TGpPointerEventInit = record
    Bubbles: Boolean;
    Cancelable: Boolean;
    Composed: Boolean;
    View: TObject;
    Detail: Integer;
    ScreenX: Double;
    ScreenY: Double;
    ClientX: Double;
    ClientY: Double;
    CtrlKey: Boolean;
    AltKey: Boolean;
    ShiftKey: Boolean;
    MetaKey: Boolean;
    Button: Integer;
    Buttons: Integer;
    RelatedTarget: TObject;
    PointerId: Integer;
    Width: Double;
    Height: Double;
    Pressure: Double;
    PointerType: string;
    IsPrimary: Boolean;
    class function Default: TGpPointerEventInit; static;
  end;

  TGpPointerEvent = class(TGpMouseEvent)
  private
    FPointerId: Integer;
    FWidth, FHeight, FPressure: Double;
    FPointerType: string;
    FIsPrimary: Boolean;
  public
    constructor Create(const AType: string; const AInit: TGpPointerEventInit); overload;
    property PointerId: Integer read FPointerId;
    property Width: Double read FWidth;
    property Height: Double read FHeight;
    property Pressure: Double read FPressure;
    property PointerType: string read FPointerType;
    property IsPrimary: Boolean read FIsPrimary;
  end;

  TGpWheelEventInit = record
    Bubbles: Boolean;
    Cancelable: Boolean;
    Composed: Boolean;
    View: TObject;
    Detail: Integer;
    ScreenX: Double;
    ScreenY: Double;
    ClientX: Double;
    ClientY: Double;
    CtrlKey: Boolean;
    AltKey: Boolean;
    ShiftKey: Boolean;
    MetaKey: Boolean;
    Button: Integer;
    Buttons: Integer;
    RelatedTarget: TObject;
    DeltaX: Double;
    DeltaY: Double;
    DeltaZ: Double;
    DeltaMode: Integer;
    class function Default: TGpWheelEventInit; static;
  end;

  TGpWheelEvent = class(TGpMouseEvent)
  private
    FDeltaX, FDeltaY, FDeltaZ: Double;
    FDeltaMode: Integer;
  public
    constructor Create(const AType: string; const AInit: TGpWheelEventInit); overload;
    property DeltaX: Double read FDeltaX;
    property DeltaY: Double read FDeltaY;
    property DeltaZ: Double read FDeltaZ;
    property DeltaMode: Integer read FDeltaMode;
  end;

  TGpKeyboardEventInit = record
    Bubbles: Boolean;
    Cancelable: Boolean;
    Composed: Boolean;
    View: TObject;
    Detail: Integer;
    Key: string;
    Code: string;
    Location: Integer;
    &Repeat: Boolean;
    CtrlKey: Boolean;
    AltKey: Boolean;
    ShiftKey: Boolean;
    MetaKey: Boolean;
    class function Default: TGpKeyboardEventInit; static;
  end;

  TGpKeyboardEvent = class(TGpUIEvent)
  private
    FKey, FCode: string;
    FLocation: Integer;
    FRepeat, FCtrlKey, FAltKey, FShiftKey, FMetaKey: Boolean;
  public
    constructor Create(const AType: string; const AInit: TGpKeyboardEventInit); overload;
    property Key: string read FKey;
    property Code: string read FCode;
    property Location: Integer read FLocation;
    property &Repeat: Boolean read FRepeat;
    property CtrlKey: Boolean read FCtrlKey;
    property AltKey: Boolean read FAltKey;
    property ShiftKey: Boolean read FShiftKey;
    property MetaKey: Boolean read FMetaKey;
  end;

  TGpInputEventInit = record
    Bubbles: Boolean;
    Cancelable: Boolean;
    Composed: Boolean;
    View: TObject;
    Detail: Integer;
    Data: string;
    InputType: string;
    IsComposing: Boolean;
    class function Default: TGpInputEventInit; static;
  end;

  TGpInputEvent = class(TGpUIEvent)
  private
    FData, FInputType: string;
    FIsComposing: Boolean;
  public
    constructor Create(const AType: string; const AInit: TGpInputEventInit); overload;
    property Data: string read FData;
    property InputType: string read FInputType;
    property IsComposing: Boolean read FIsComposing;
  end;

  TGpFocusEventInit = record
    Bubbles: Boolean;
    Cancelable: Boolean;
    Composed: Boolean;
    View: TObject;
    Detail: Integer;
    RelatedTarget: TObject; // non-owning; retargeted on read during dispatch
    class function Default: TGpFocusEventInit; static;
  end;

  TGpFocusEvent = class(TGpUIEvent)
  private
    FRelatedTarget: TObject; // non-owning raw value
    function GetRelatedTarget: TObject;
  public
    constructor Create(const AType: string; const AInit: TGpFocusEventInit); overload;
    property RelatedTarget: TObject read GetRelatedTarget;
  end;

  TGpProgressEventInit = record
    Bubbles: Boolean;
    Cancelable: Boolean;
    Composed: Boolean;
    LengthComputable: Boolean;
    Loaded: UInt64;
    Total: UInt64;
    class function Default: TGpProgressEventInit; static;
  end;

  TGpProgressEvent = class(TGpEvent)
  private
    FLengthComputable: Boolean;
    FLoaded, FTotal: UInt64;
  public
    constructor Create(const AType: string; const AInit: TGpProgressEventInit); overload;
    property LengthComputable: Boolean read FLengthComputable;
    property Loaded: UInt64 read FLoaded;
    property Total: UInt64 read FTotal;
  end;

  TGpSubmitEventInit = record
    Bubbles: Boolean;
    Cancelable: Boolean;
    Composed: Boolean;
    Submitter: TObject; // non-owning
    class function Default: TGpSubmitEventInit; static;
  end;

  TGpSubmitEvent = class(TGpEvent)
  private
    FSubmitter: TObject; // non-owning
  public
    constructor Create(const AType: string; const AInit: TGpSubmitEventInit); overload;
    property Submitter: TObject read FSubmitter;
  end;

  TGpPageTransitionEventInit = record
    Bubbles: Boolean;
    Cancelable: Boolean;
    Composed: Boolean;
    Persisted: Boolean;
    class function Default: TGpPageTransitionEventInit; static;
  end;

  TGpPageTransitionEvent = class(TGpEvent)
  private
    FPersisted: Boolean;
  public
    constructor Create(const AType: string; const AInit: TGpPageTransitionEventInit); overload;
    property Persisted: Boolean read FPersisted;
  end;

  TGpEventListener = reference to procedure(const AEvent: TGpEvent);

  TGpAbortSignal = class;

  TGpEventListenerEntry = record
    EType: string;
    Listener: TGpEventListener;
    Capture, Once, Passive: Boolean;
    Signal: TGpAbortSignal;
  end;

  TGpEventTarget = class(TGpTree)
  private
    FListeners: TArray<TGpEventListenerEntry>;
    function GetParentTarget: TGpEventTarget;
  public
    destructor Destroy; override;
    procedure AddEventListener(const AType: string; const AListener: TGpEventListener; const ACapture: Boolean = False; const AOnce: Boolean = False; const APassive: Boolean = False; const ASignal: TGpAbortSignal = nil);
    procedure RemoveEventListener(const AType: string; const AListener: TGpEventListener; const ACapture: Boolean = False);
    procedure RemoveAllEventListeners;
    function DispatchEvent(const AEvent: TGpEvent): Boolean; // False if cancelable+defaultPrevented
    function ParentEventTarget: TGpEventTarget; virtual;
    // Event-aware parent in the dispatch path: shadow roots cross to
    // their host only for composed events (28.c). Default: ParentEventTarget.
    function ParentEventTargetForEvent(AEvent: TGpEvent): TGpEventTarget; virtual;
    // Window target appended at the top of the path (28.d); only
    // document-rooted trees (Gp.Dom) supply one. Default nil.
    function WindowEventTarget: TGpEventTarget; virtual;
    // Adjusts ATarget into this node's tree for event.target /
    // relatedTarget reads (28.c shadow retargeting). Default identity.
    function AdjustEventTarget(ATarget: TObject): TObject; virtual;
    // Default-action hook (28.e): run by DispatchEvent on the dispatch
    // target after propagation when the event was not prevented.
    // Element subclasses override (checkbox toggle, anchor navigation,
    // form submission). Default no-op.
    procedure ActivationBehavior(AEvent: TGpEvent); virtual;
    property ParentTarget: TGpEventTarget read GetParentTarget;
  end;

  // Window as an event target (28.d, staged): appended above the
  // document in every dispatch path. The full window object is step 46.
  TGpWindowEventTarget = class(TGpEventTarget);

  TGpAbortRegistration = record
    Target: TGpEventTarget;
    EventType: string;
    Capture: Boolean;
  end;

  TGpAbortSignal = class(TGpEventTarget)
  private
    FAborted: Boolean;
    FReason: string;
    FRegistrations: TArray<TGpAbortRegistration>;
    procedure Register(ATarget: TGpEventTarget; const AType: string; ACapture: Boolean);
    procedure Unregister(ATarget: TGpEventTarget; const AType: string; ACapture: Boolean);
    procedure Abort; // called by TGpAbortController
  public
    property Aborted: Boolean read FAborted;
    property Reason: string read FReason;
  end;

  TGpAbortController = class
  private
    FSignal: TGpAbortSignal;
  public
    constructor Create;
    destructor Destroy; override;
    procedure Abort(const AReason: string = '');
    property Signal: TGpAbortSignal read FSignal;
  end;

implementation

class function TGpEventInit.Default: TGpEventInit;
begin
  Result.Bubbles := False;
  Result.Cancelable := False;
  Result.Composed := False;
end;

procedure TGpEvent.InitFields(const AType: string; ABubbles, ACancelable, AComposed: Boolean);
begin
  FType := AType;
  FBubbles := ABubbles;
  FCancelable := ACancelable;
  FComposed := AComposed;
  FEventPhase := gpPhaseNone;
  FDefaultPrevented := False;
  FPropagationStopped := False;
  FImmediatePropagationStopped := False;
  FInPassive := False;
  FIsTrusted := False;
  FTimeStamp := UInt64(TThread.GetTickCount64);
end;

constructor TGpEvent.Create(const AType: string; const ABubbles, ACancelable, AComposed: Boolean);
begin
  inherited Create;
  InitFields(AType, ABubbles, ACancelable, AComposed);
end;

constructor TGpEvent.Create(const AType: string; const AInit: TGpEventInit);
begin
  inherited Create;
  InitFields(AType, AInit.Bubbles, AInit.Cancelable, AInit.Composed);
end;

procedure TGpEvent.MarkTrusted;
begin
  FIsTrusted := True;
end;

function TGpEvent.AdjustForCurrentTarget(AObject: TObject): TObject;
begin
  Result := AObject;
  if (AObject <> nil) and (FCurrentTarget is TGpEventTarget) then
    Result := TGpEventTarget(FCurrentTarget).AdjustEventTarget(AObject);
end;

function TGpEvent.GetTarget: TObject;
begin
  Result := AdjustForCurrentTarget(FTarget);
end;

function TGpEvent.GetReturnValue: Boolean;
begin
  Result := not FDefaultPrevented;
end;

procedure TGpEvent.SetReturnValue(AValue: Boolean);
begin
  if not AValue then
    PreventDefault;
end;

procedure TGpEvent.PreventDefault;
begin
  if FCancelable and not FInPassive then
    FDefaultPrevented := True;
end;

procedure TGpEvent.StopPropagation;
begin
  FPropagationStopped := True;
end;

procedure TGpEvent.StopImmediatePropagation;
begin
  FImmediatePropagationStopped := True;
  FPropagationStopped := True;
end;

function TGpEvent.ComposedPath: TArray<TObject>;
begin
  Result := FPath;
end;

procedure TGpEvent.Reset(const ANewTarget: TObject);
begin
  FTarget := ANewTarget;
  FCurrentTarget := nil;
  FEventPhase := gpPhaseNone;
  FInPassive := False;
  FDefaultPrevented := False;
  FPropagationStopped := False;
  FImmediatePropagationStopped := False;
end;

constructor TGpCustomEvent.Create(const AType: string; const ADetail: TObject; const ABubbles, ACancelable: Boolean);
begin
  inherited Create(AType, ABubbles, ACancelable, False);
  FDetail := ADetail;
end;

class function TGpUIEventInit.Default: TGpUIEventInit;
begin
  Result.Bubbles := False;
  Result.Cancelable := False;
  Result.Composed := False;
  Result.View := nil;
  Result.Detail := 0;
end;

constructor TGpUIEvent.Create(const AType: string; const AInit: TGpUIEventInit);
begin
  inherited Create(AType, AInit.Bubbles, AInit.Cancelable, AInit.Composed);
  FView := AInit.View;
  FDetail := AInit.Detail;
end;

class function TGpMouseEventInit.Default: TGpMouseEventInit;
begin
  Result.Bubbles := False;
  Result.Cancelable := False;
  Result.Composed := False;
  Result.View := nil;
  Result.Detail := 0;
  Result.ScreenX := 0;
  Result.ScreenY := 0;
  Result.ClientX := 0;
  Result.ClientY := 0;
  Result.CtrlKey := False;
  Result.AltKey := False;
  Result.ShiftKey := False;
  Result.MetaKey := False;
  Result.Button := 0;
  Result.Buttons := 0;
  Result.RelatedTarget := nil;
end;

constructor TGpMouseEvent.Create(const AType: string; const AInit: TGpMouseEventInit);
var
  UIInit: TGpUIEventInit;
begin
  UIInit := TGpUIEventInit.Default;
  UIInit.Bubbles := AInit.Bubbles;
  UIInit.Cancelable := AInit.Cancelable;
  UIInit.Composed := AInit.Composed;
  UIInit.View := AInit.View;
  UIInit.Detail := AInit.Detail;
  inherited Create(AType, UIInit);
  FScreenX := AInit.ScreenX;
  FScreenY := AInit.ScreenY;
  FClientX := AInit.ClientX;
  FClientY := AInit.ClientY;
  FCtrlKey := AInit.CtrlKey;
  FAltKey := AInit.AltKey;
  FShiftKey := AInit.ShiftKey;
  FMetaKey := AInit.MetaKey;
  FButton := AInit.Button;
  FButtons := AInit.Buttons;
  FRelatedTarget := AInit.RelatedTarget;
end;

function TGpMouseEvent.GetRelatedTarget: TObject;
begin
  Result := AdjustForCurrentTarget(FRelatedTarget);
end;

class function TGpPointerEventInit.Default: TGpPointerEventInit;
begin
  Result.Bubbles := False;
  Result.Cancelable := False;
  Result.Composed := False;
  Result.View := nil;
  Result.Detail := 0;
  Result.ScreenX := 0;
  Result.ScreenY := 0;
  Result.ClientX := 0;
  Result.ClientY := 0;
  Result.CtrlKey := False;
  Result.AltKey := False;
  Result.ShiftKey := False;
  Result.MetaKey := False;
  Result.Button := 0;
  Result.Buttons := 0;
  Result.RelatedTarget := nil;
  Result.PointerId := 0;
  Result.Width := 0;
  Result.Height := 0;
  Result.Pressure := 0;
  Result.PointerType := '';
  Result.IsPrimary := False;
end;

constructor TGpPointerEvent.Create(const AType: string; const AInit: TGpPointerEventInit);
var
  MouseInit: TGpMouseEventInit;
begin
  MouseInit := TGpMouseEventInit.Default;
  MouseInit.Bubbles := AInit.Bubbles;
  MouseInit.Cancelable := AInit.Cancelable;
  MouseInit.Composed := AInit.Composed;
  MouseInit.View := AInit.View;
  MouseInit.Detail := AInit.Detail;
  MouseInit.ScreenX := AInit.ScreenX;
  MouseInit.ScreenY := AInit.ScreenY;
  MouseInit.ClientX := AInit.ClientX;
  MouseInit.ClientY := AInit.ClientY;
  MouseInit.CtrlKey := AInit.CtrlKey;
  MouseInit.AltKey := AInit.AltKey;
  MouseInit.ShiftKey := AInit.ShiftKey;
  MouseInit.MetaKey := AInit.MetaKey;
  MouseInit.Button := AInit.Button;
  MouseInit.Buttons := AInit.Buttons;
  MouseInit.RelatedTarget := AInit.RelatedTarget;
  inherited Create(AType, MouseInit);
  FPointerId := AInit.PointerId;
  FWidth := AInit.Width;
  FHeight := AInit.Height;
  FPressure := AInit.Pressure;
  FPointerType := AInit.PointerType;
  FIsPrimary := AInit.IsPrimary;
end;

class function TGpWheelEventInit.Default: TGpWheelEventInit;
begin
  Result.Bubbles := False;
  Result.Cancelable := False;
  Result.Composed := False;
  Result.View := nil;
  Result.Detail := 0;
  Result.ScreenX := 0;
  Result.ScreenY := 0;
  Result.ClientX := 0;
  Result.ClientY := 0;
  Result.CtrlKey := False;
  Result.AltKey := False;
  Result.ShiftKey := False;
  Result.MetaKey := False;
  Result.Button := 0;
  Result.Buttons := 0;
  Result.RelatedTarget := nil;
  Result.DeltaX := 0;
  Result.DeltaY := 0;
  Result.DeltaZ := 0;
  Result.DeltaMode := 0;
end;

constructor TGpWheelEvent.Create(const AType: string; const AInit: TGpWheelEventInit);
var
  MouseInit: TGpMouseEventInit;
begin
  MouseInit := TGpMouseEventInit.Default;
  MouseInit.Bubbles := AInit.Bubbles;
  MouseInit.Cancelable := AInit.Cancelable;
  MouseInit.Composed := AInit.Composed;
  MouseInit.View := AInit.View;
  MouseInit.Detail := AInit.Detail;
  MouseInit.ScreenX := AInit.ScreenX;
  MouseInit.ScreenY := AInit.ScreenY;
  MouseInit.ClientX := AInit.ClientX;
  MouseInit.ClientY := AInit.ClientY;
  MouseInit.CtrlKey := AInit.CtrlKey;
  MouseInit.AltKey := AInit.AltKey;
  MouseInit.ShiftKey := AInit.ShiftKey;
  MouseInit.MetaKey := AInit.MetaKey;
  MouseInit.Button := AInit.Button;
  MouseInit.Buttons := AInit.Buttons;
  MouseInit.RelatedTarget := AInit.RelatedTarget;
  inherited Create(AType, MouseInit);
  FDeltaX := AInit.DeltaX;
  FDeltaY := AInit.DeltaY;
  FDeltaZ := AInit.DeltaZ;
  FDeltaMode := AInit.DeltaMode;
end;

class function TGpKeyboardEventInit.Default: TGpKeyboardEventInit;
begin
  Result.Bubbles := False;
  Result.Cancelable := False;
  Result.Composed := False;
  Result.View := nil;
  Result.Detail := 0;
  Result.Key := '';
  Result.Code := '';
  Result.Location := 0;
  Result.&Repeat := False;
  Result.CtrlKey := False;
  Result.AltKey := False;
  Result.ShiftKey := False;
  Result.MetaKey := False;
end;

constructor TGpKeyboardEvent.Create(const AType: string; const AInit: TGpKeyboardEventInit);
var
  UIInit: TGpUIEventInit;
begin
  UIInit := TGpUIEventInit.Default;
  UIInit.Bubbles := AInit.Bubbles;
  UIInit.Cancelable := AInit.Cancelable;
  UIInit.Composed := AInit.Composed;
  UIInit.View := AInit.View;
  UIInit.Detail := AInit.Detail;
  inherited Create(AType, UIInit);
  FKey := AInit.Key;
  FCode := AInit.Code;
  FLocation := AInit.Location;
  FRepeat := AInit.&Repeat;
  FCtrlKey := AInit.CtrlKey;
  FAltKey := AInit.AltKey;
  FShiftKey := AInit.ShiftKey;
  FMetaKey := AInit.MetaKey;
end;

class function TGpInputEventInit.Default: TGpInputEventInit;
begin
  Result.Bubbles := False;
  Result.Cancelable := False;
  Result.Composed := False;
  Result.View := nil;
  Result.Detail := 0;
  Result.Data := '';
  Result.InputType := '';
  Result.IsComposing := False;
end;

constructor TGpInputEvent.Create(const AType: string; const AInit: TGpInputEventInit);
var
  UIInit: TGpUIEventInit;
begin
  UIInit := TGpUIEventInit.Default;
  UIInit.Bubbles := AInit.Bubbles;
  UIInit.Cancelable := AInit.Cancelable;
  UIInit.Composed := AInit.Composed;
  UIInit.View := AInit.View;
  UIInit.Detail := AInit.Detail;
  inherited Create(AType, UIInit);
  FData := AInit.Data;
  FInputType := AInit.InputType;
  FIsComposing := AInit.IsComposing;
end;

class function TGpFocusEventInit.Default: TGpFocusEventInit;
begin
  Result.Bubbles := False;
  Result.Cancelable := False;
  Result.Composed := False;
  Result.View := nil;
  Result.Detail := 0;
  Result.RelatedTarget := nil;
end;

constructor TGpFocusEvent.Create(const AType: string; const AInit: TGpFocusEventInit);
var
  UIInit: TGpUIEventInit;
begin
  UIInit := TGpUIEventInit.Default;
  UIInit.Bubbles := AInit.Bubbles;
  UIInit.Cancelable := AInit.Cancelable;
  UIInit.Composed := AInit.Composed;
  UIInit.View := AInit.View;
  UIInit.Detail := AInit.Detail;
  inherited Create(AType, UIInit);
  FRelatedTarget := AInit.RelatedTarget;
end;

function TGpFocusEvent.GetRelatedTarget: TObject;
begin
  Result := AdjustForCurrentTarget(FRelatedTarget);
end;

class function TGpProgressEventInit.Default: TGpProgressEventInit;
begin
  Result.Bubbles := False;
  Result.Cancelable := False;
  Result.Composed := False;
  Result.LengthComputable := False;
  Result.Loaded := 0;
  Result.Total := 0;
end;

constructor TGpProgressEvent.Create(const AType: string; const AInit: TGpProgressEventInit);
begin
  inherited Create(AType, AInit.Bubbles, AInit.Cancelable, AInit.Composed);
  FLengthComputable := AInit.LengthComputable;
  FLoaded := AInit.Loaded;
  FTotal := AInit.Total;
end;

class function TGpSubmitEventInit.Default: TGpSubmitEventInit;
begin
  Result.Bubbles := False;
  Result.Cancelable := False;
  Result.Composed := False;
  Result.Submitter := nil;
end;

constructor TGpSubmitEvent.Create(const AType: string; const AInit: TGpSubmitEventInit);
begin
  inherited Create(AType, AInit.Bubbles, AInit.Cancelable, AInit.Composed);
  FSubmitter := AInit.Submitter;
end;

class function TGpPageTransitionEventInit.Default: TGpPageTransitionEventInit;
begin
  Result.Bubbles := False;
  Result.Cancelable := False;
  Result.Composed := False;
  Result.Persisted := False;
end;

constructor TGpPageTransitionEvent.Create(const AType: string; const AInit: TGpPageTransitionEventInit);
begin
  inherited Create(AType, AInit.Bubbles, AInit.Cancelable, AInit.Composed);
  FPersisted := AInit.Persisted;
end;

// ---------- TGpEventTarget ----------

destructor TGpEventTarget.Destroy;
begin
  RemoveAllEventListeners;
  inherited Destroy;
end;

procedure TGpEventTarget.AddEventListener(const AType: string; const AListener: TGpEventListener; const ACapture, AOnce, APassive: Boolean; const ASignal: TGpAbortSignal);
var
  N: Integer;
  E: TGpEventListenerEntry;
begin
  if not Assigned(AListener) then
    Exit;
  // already-aborted signal: never add (DOM semantic)
  if (ASignal <> nil) and ASignal.FAborted then
    Exit;
  // duplicate (type+capture) ignored
  for var I := 0 to High(FListeners) do
    if (FListeners[I].EType = AType) and (FListeners[I].Capture = ACapture) then
      Exit;
  E.EType := AType;
  E.Listener := AListener;
  E.Capture := ACapture;
  E.Once := AOnce;
  E.Passive := APassive;
  E.Signal := ASignal;
  N := Length(FListeners);
  SetLength(FListeners, N + 1);
  FListeners[N] := E;
  if ASignal <> nil then
    ASignal.Register(Self, AType, ACapture);
end;

procedure TGpEventTarget.RemoveEventListener(const AType: string; const AListener: TGpEventListener; const ACapture: Boolean);
var
  I, K, N: Integer;
  Sig: TGpAbortSignal;
begin
  for I := 0 to High(FListeners) do
    if (FListeners[I].EType = AType) and (FListeners[I].Capture = ACapture) then
    begin
      Sig := FListeners[I].Signal;
      N := Length(FListeners);
      for K := I to N - 2 do
        FListeners[K] := FListeners[K + 1];
      SetLength(FListeners, N - 1);
      if Sig <> nil then
        Sig.Unregister(Self, AType, ACapture);
      Exit;
    end;
end;

procedure TGpEventTarget.RemoveAllEventListeners;
var
  E: TGpEventListenerEntry;
begin
  for E in FListeners do
    if E.Signal <> nil then
      E.Signal.Unregister(Self, E.EType, E.Capture);
  FListeners := nil;
end;

// ---------- TGpAbortSignal / TGpAbortController ----------

procedure TGpAbortSignal.Register(ATarget: TGpEventTarget; const AType: string; ACapture: Boolean);
var
  N: Integer;
  R: TGpAbortRegistration;
begin
  R.Target := ATarget;
  R.EventType := AType;
  R.Capture := ACapture;
  N := Length(FRegistrations);
  SetLength(FRegistrations, N + 1);
  FRegistrations[N] := R;
end;

procedure TGpAbortSignal.Unregister(ATarget: TGpEventTarget; const AType: string; ACapture: Boolean);
var
  I, K, N: Integer;
begin
  for I := High(FRegistrations) downto 0 do
    if (FRegistrations[I].Target = ATarget) and (FRegistrations[I].EventType = AType) and (FRegistrations[I].Capture = ACapture) then
    begin
      N := Length(FRegistrations);
      for K := I to N - 2 do
        FRegistrations[K] := FRegistrations[K + 1];
      SetLength(FRegistrations, N - 1);
    end;
end;

procedure TGpAbortSignal.Abort;
var
  Snapshot: TArray<TGpAbortRegistration>;
  R: TGpAbortRegistration;
begin
  if FAborted then
    Exit;
  FAborted := True;
  // remove every listener registered with this signal
  Snapshot := Copy(FRegistrations);
  FRegistrations := nil;
  for R in Snapshot do
    if R.Target <> nil then
      R.Target.RemoveEventListener(R.EventType, nil, R.Capture);
  // notify 'abort' listeners on the signal itself
  var Ev := TGpEvent.Create('abort');
  try
    DispatchEvent(Ev);
  finally
    Ev.Free;
  end;
end;

constructor TGpAbortController.Create;
begin
  inherited Create;
  FSignal := TGpAbortSignal.Create;
end;

destructor TGpAbortController.Destroy;
begin
  if FSignal <> nil then
  begin
    FSignal.Abort;
    FSignal.Free;
    FSignal := nil;
  end;
  inherited Destroy;
end;

procedure TGpAbortController.Abort(const AReason: string);
begin
  FSignal.FReason := AReason;
  FSignal.Abort;
end;

function TGpEventTarget.ParentEventTarget: TGpEventTarget;
begin
  Result := nil;
end;

function TGpEventTarget.ParentEventTargetForEvent(AEvent: TGpEvent): TGpEventTarget;
begin
  Result := ParentEventTarget;
end;

function TGpEventTarget.WindowEventTarget: TGpEventTarget;
begin
  Result := nil;
end;

function TGpEventTarget.AdjustEventTarget(ATarget: TObject): TObject;
begin
  Result := ATarget;
end;

procedure TGpEventTarget.ActivationBehavior(AEvent: TGpEvent);
begin
  // default no-op; element classes override (28.e)
end;

function TGpEventTarget.GetParentTarget: TGpEventTarget;
begin
  Result := ParentEventTarget;
end;

procedure InvokeListeners(Target: TGpEventTarget; Ev: TGpEvent; const AType: string; const APhase: TGpEventPhase; const ACaptureOnly, ABubbleOnly: Boolean);
var
  Snapshot: TArray<TGpEventListenerEntry>;
  I: Integer;
  Entry: TGpEventListenerEntry;
begin
  Snapshot := Copy(Target.FListeners, 0, Length(Target.FListeners));
  Ev.FCurrentTarget := Target;
  Ev.FEventPhase := APhase;
  for I := 0 to High(Snapshot) do
  begin
    if Ev.FImmediatePropagationStopped then
      Break;
    Entry := Snapshot[I];
    if Entry.EType <> AType then
      Continue;
    if APhase = gpPhaseAtTarget then
    begin
      // at-target: both capture and bubble listeners
    end
    else if ACaptureOnly then
    begin
      if not Entry.Capture then
        Continue;
    end
    else if ABubbleOnly then
    begin
      if Entry.Capture then
        Continue;
    end;
    // verify listener still registered (not removed during dispatch)
    var StillThere := False;
    for var J := 0 to High(Target.FListeners) do
      if (Target.FListeners[J].EType = Entry.EType) and (Target.FListeners[J].Capture = Entry.Capture) then
      begin
        StillThere := True;
        Break;
      end;
    if not StillThere then
      Continue;
    // invoke; no exception crosses dispatch; passive listeners can't preventDefault
    Ev.FInPassive := Entry.Passive;
    try
      Entry.Listener(Ev);
    except
      // swallow; event dispatch continues (staged). no rethrow across boundary
    end;
    Ev.FInPassive := False;
    if Entry.Once then
      Target.RemoveEventListener(Entry.EType, nil, Entry.Capture);
  end;
end;

function TGpEventTarget.DispatchEvent(const AEvent: TGpEvent): Boolean;
var
  Path: TArray<TGpEventTarget>;
  P: TGpEventTarget;
  N, I: Integer;
begin
  if AEvent = nil then
    Exit(True);
  AEvent.FTarget := Self;
  AEvent.FDefaultPrevented := False;
  AEvent.FPropagationStopped := False;
  AEvent.FImmediatePropagationStopped := False;
  // build ancestor path (excluding self) via the event-aware parent:
  // shadow roots cross to their host only for composed events (28.c),
  // and the window target tops the path (28.d)
  Path := nil;
  P := Self;
  while P <> nil do
  begin
    var Next := P.ParentEventTargetForEvent(AEvent);
    if Next = nil then
      Next := P.WindowEventTarget;
    if Next = nil then
      Break;
    SetLength(Path, Length(Path) + 1);
    Path[High(Path)] := Next;
    P := Next;
  end;
  N := Length(Path);
  // composedPath snapshot: target -> root
  SetLength(AEvent.FPath, N + 1);
  AEvent.FPath[0] := Self;
  for I := 0 to N - 1 do
    AEvent.FPath[I + 1] := Path[I];
  // capture: root -> parent (not target)
  for I := N - 1 downto 0 do
  begin
    if AEvent.FPropagationStopped then
      Break;
    InvokeListeners(Path[I], AEvent, AEvent.FType, gpPhaseCapture, True, False);
  end;
  // at-target
  if not AEvent.FPropagationStopped then
    InvokeListeners(Self, AEvent, AEvent.FType, gpPhaseAtTarget, False, False);
  // bubble: parent -> root
  if AEvent.FBubbles and not AEvent.FPropagationStopped then
    for I := 0 to N - 1 do
    begin
      if AEvent.FPropagationStopped then
        Break;
      InvokeListeners(Path[I], AEvent, AEvent.FType, gpPhaseBubble, False, True);
    end;
  // default action (28.e): runs unless prevented (propagation stopping
  // does not cancel it); exceptions never cross the dispatch boundary
  if not AEvent.FDefaultPrevented then
  begin
    try
      ActivationBehavior(AEvent);
    except
    end;
  end;
  AEvent.FEventPhase := gpPhaseNone;
  AEvent.FCurrentTarget := nil;
  Result := not (AEvent.FCancelable and AEvent.FDefaultPrevented);
end;

end.

