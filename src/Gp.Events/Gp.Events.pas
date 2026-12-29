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
  System.SysUtils, System.Classes, Gp.Collections, Gp.EventLoop;

type
  TGpEventPhase = (gpPhaseNone, gpPhaseCapture, gpPhaseAtTarget, gpPhaseBubble);

  TGpEventTarget = class;

  TGpEventPathEntry = record
    Target: TGpEventTarget;
    ClosedRoots: TArray<TObject>;
  end;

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
    FPath: TArray<TGpEventPathEntry>;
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
    function ComposedPath: TArray<TObject>;
    // ---- W3 ----
    function GetCancelBubble: Boolean;
    procedure SetCancelBubble(const AValue: Boolean);
    property CancelBubble: Boolean read GetCancelBubble write SetCancelBubble; // legacy stopPropagation
    // Gecko legacy: the pre-retargeting target is not tracked; both report Target.
    property OriginalTarget: TObject read GetTarget;
    property ExplicitOriginalTarget: TObject read GetTarget;
    // Legacy initializer; ignored while the event is being dispatched.
    procedure InitEvent(const AType: string; ABubbles: Boolean = False; ACancelable: Boolean = False);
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
    procedure InitCustomEvent(const AType: string; ABubbles: Boolean = False; ACancelable: Boolean = False;
      ADetail: TObject = nil);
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
    // W3: layer coordinates and Gecko range members are staged (0/nil, layout
    // 37/52); Which is the legacy key/button code.
    function GetZero: Integer;
    function GetNil: TObject;
    function GetWhich: Integer; virtual;
    property LayerX: Integer read GetZero;
    property LayerY: Integer read GetZero;
    property Which: Integer read GetWhich;
    property RangeParent: TObject read GetNil;
    property RangeOffset: Integer read GetZero;
    procedure InitUIEvent(const AType: string; ABubbles: Boolean = False; ACancelable: Boolean = False;
      AView: TObject = nil; ADetail: Integer = 0);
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
    // W3: page/x/y equal client coordinates (no scrolling yet, 52);
    // offset and movement are staged 0 (layout / pointer tracking).
    function GetWhich: Integer; override; // button + 1
    function GetZeroD: Double;
    property PageX: Double read FClientX;
    property PageY: Double read FClientY;
    property X: Double read FClientX;
    property Y: Double read FClientY;
    property OffsetX: Double read GetZeroD;
    property OffsetY: Double read GetZeroD;
    property MovementX: Double read GetZeroD;
    property MovementY: Double read GetZeroD;
    function GetModifierState(const AKey: string): Boolean;
    procedure InitMouseEvent(const AType: string; ABubbles, ACancelable: Boolean; AView: TObject;
      ADetail: Integer; AScreenX, AScreenY, AClientX, AClientY: Double;
      ACtrlKey, AAltKey, AShiftKey, AMetaKey: Boolean; AButton: Integer; ARelatedTarget: TObject);
    procedure InitNSMouseEvent(const AType: string; ABubbles, ACancelable: Boolean; AView: TObject;
      ADetail: Integer; AScreenX, AScreenY, AClientX, AClientY: Double;
      ACtrlKey, AAltKey, AShiftKey, AMetaKey: Boolean; AButton: Integer; ARelatedTarget: TObject);
    property RelatedTarget: TObject read GetRelatedTarget;
  end;

  TGpPointerEvent = class;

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
    TangentialPressure: Double;
    TiltX: Integer;
    TiltY: Integer;
    Twist: Integer;
    AltitudeAngle: Double;
    AzimuthAngle: Double;
    PointerType: string;
    IsPrimary: Boolean;
    PersistentDeviceId: Integer;
    CoalescedEvents: TArray<TGpPointerEvent>; // non-owning; empty by default
    PredictedEvents: TArray<TGpPointerEvent>; // non-owning; empty unless UA-predicted
    class function Default: TGpPointerEventInit; static;
  end;

  TGpPointerEvent = class(TGpMouseEvent)
  private
    FPointerId: Integer;
    FWidth, FHeight, FPressure, FTangentialPressure: Double;
    FTiltX, FTiltY, FTwist: Integer;
    FAltitudeAngle, FAzimuthAngle: Double;
    FPointerType: string;
    FIsPrimary: Boolean;
    FPersistentDeviceId: Integer;
    FCoalescedEvents, FPredictedEvents: TArray<TGpPointerEvent>; // non-owning copies
  public
    constructor Create(const AType: string; const AInit: TGpPointerEventInit); overload;
    property PointerId: Integer read FPointerId;
    property Width: Double read FWidth;
    property Height: Double read FHeight;
    property Pressure: Double read FPressure;
    property TangentialPressure: Double read FTangentialPressure;
    property TiltX: Integer read FTiltX;
    property TiltY: Integer read FTiltY;
    property Twist: Integer read FTwist;
    // No tilt information (e.g. non-pen pointers): altitude pi/2, azimuth 0.
    property AltitudeAngle: Double read FAltitudeAngle;
    property AzimuthAngle: Double read FAzimuthAngle;
    property PointerType: string read FPointerType;
    property IsPrimary: Boolean read FIsPrimary;
    property PersistentDeviceId: Integer read FPersistentDeviceId;
    // Return copies so callers cannot mutate the stored arrays.
    function GetCoalescedEvents: TArray<TGpPointerEvent>;
    function GetPredictedEvents: TArray<TGpPointerEvent>;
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
    // W3 legacy wheelDelta*: -delta (pixels; lines x 40); approximation.
    function GetWheelDeltaX: Integer;
    function GetWheelDeltaY: Integer;
    property WheelDeltaX: Integer read GetWheelDeltaX;
    property WheelDeltaY: Integer read GetWheelDeltaY;
    property WheelDelta: Integer read GetWheelDeltaY;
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
    IsComposing: Boolean;
    class function Default: TGpKeyboardEventInit; static;
  end;

  TGpKeyboardEvent = class(TGpUIEvent)
  private
    FKey, FCode: string;
    FLocation: Integer;
    FRepeat, FCtrlKey, FAltKey, FShiftKey, FMetaKey, FIsComposing: Boolean;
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
    // W3 legacy codes: charCode = code point of a one-character key for
    // keypress (else 0); keyCode = upper-case code point of a one-character
    // key, else a small named-key table (Enter 13, Escape 27, ...).
    function GetCharCode: Integer;
    function GetKeyCode: Integer;
    function GetWhich: Integer; override;
    property CharCode: Integer read GetCharCode;
    property KeyCode: Integer read GetKeyCode;
    property IsComposing: Boolean read FIsComposing;
    function GetModifierState(const AKey: string): Boolean;
    procedure InitKeyboardEvent(const AType: string; ABubbles: Boolean = False; ACancelable: Boolean = False;
      AView: TObject = nil; const AKey: string = ''; ALocation: Integer = 0;
      ACtrlKey: Boolean = False; AAltKey: Boolean = False; AShiftKey: Boolean = False; AMetaKey: Boolean = False);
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
    DataTransfer: TObject; // non-owning; nil unless the UA attached one
    TargetRanges: TArray<TObject>; // non-owning StaticRange objects; empty by default
    class function Default: TGpInputEventInit; static;
  end;

  TGpInputEvent = class(TGpUIEvent)
  private
    FData, FInputType: string;
    FIsComposing: Boolean;
    FDataTransfer: TObject; // non-owning
    FTargetRanges: TArray<TObject>; // non-owning copy
  public
    constructor Create(const AType: string; const AInit: TGpInputEventInit); overload;
    property Data: string read FData;
    property InputType: string read FInputType;
    property IsComposing: Boolean read FIsComposing;
    property DataTransfer: TObject read FDataTransfer;
    // Copy so callers cannot mutate the stored ranges.
    function GetTargetRanges: TArray<TObject>;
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

  // ---------- W3 event interfaces ----------
  // Init records carry Bubbles/Cancelable/Composed plus the dictionary
  // members. Object-valued members (WebIDL `any`, CSSAnimation, FormData,
  // DataTransfer, ViewTransition, MessagePort, Storage, tracks, ...) are
  // TObject, non-owning, until their types exist (W5..W16, JS values 46).

  TGpAnimationEventInit = record
    Bubbles, Cancelable, Composed: Boolean;
    AnimationName: string;
    ElapsedTime: Single;
    PseudoElement: string;
    Animation: TObject;
  end;

  TGpAnimationEvent = class(TGpEvent)
  private
    FAnimationName, FPseudoElement: string;
    FElapsedTime: Single;
    FAnimation: TObject;
  public
    constructor Create(const AType: string; const AInit: TGpAnimationEventInit); overload;
    property AnimationName: string read FAnimationName;
    property ElapsedTime: Single read FElapsedTime;
    property PseudoElement: string read FPseudoElement;
    property Animation: TObject read FAnimation;
  end;

  TGpTransitionEventInit = record
    Bubbles, Cancelable, Composed: Boolean;
    PropertyName: string;
    ElapsedTime: Single;
    PseudoElement: string;
    Animation: TObject;
  end;

  TGpTransitionEvent = class(TGpEvent)
  private
    FPropertyName, FPseudoElement: string;
    FElapsedTime: Single;
    FAnimation: TObject;
  public
    constructor Create(const AType: string; const AInit: TGpTransitionEventInit); overload;
    property PropertyName: string read FPropertyName;
    property ElapsedTime: Single read FElapsedTime;
    property PseudoElement: string read FPseudoElement;
    property Animation: TObject read FAnimation;
  end;

  // BeforeUnloadEvent: no constructor in the spec (UA-created).
  TGpBeforeUnloadEvent = class(TGpEvent)
  private
    FReturnValueText: string;
  public
    property ReturnValue: string read FReturnValueText write FReturnValueText; // legacy prompt text
  end;

  TGpCloseEventInit = record
    Bubbles, Cancelable, Composed: Boolean;
    WasClean: Boolean;
    Code: Word;
    Reason: string;
  end;

  TGpCloseEvent = class(TGpEvent)
  private
    FWasClean: Boolean;
    FCode: Word;
    FReason: string;
  public
    constructor Create(const AType: string; const AInit: TGpCloseEventInit); overload;
    property WasClean: Boolean read FWasClean;
    property Code: Word read FCode;
    property Reason: string read FReason;
  end;

  TGpCommandEventInit = record
    Bubbles, Cancelable, Composed: Boolean;
    Source: TObject;
    Command: string;
  end;

  TGpCommandEvent = class(TGpEvent)
  private
    FCommand: string;
    FSource: TObject;
  public
    constructor Create(const AType: string; const AInit: TGpCommandEventInit); overload;
    property Command: string read FCommand;
    property Source: TObject read FSource;
  end;

  TGpCompositionEventInit = record
    Bubbles, Cancelable, Composed: Boolean;
    View: TObject;
    Detail: Integer;
    Data: string;
  end;

  TGpCompositionEvent = class(TGpUIEvent)
  private
    FData: string;
    FRanges: TArray<TObject>;
  public
    constructor Create(const AType: string; const AInit: TGpCompositionEventInit); overload;
    property Data: string read FData;
    property Ranges: TArray<TObject> read FRanges; // TextClause: Gecko-internal, empty
    procedure InitCompositionEvent(const AType: string; ABubbles: Boolean = False; ACancelable: Boolean = False;
      AView: TObject = nil; const AData: string = ''; const ALocale: string = '');
  end;

  TGpContentVisibilityAutoStateChangeEventInit = record
    Bubbles, Cancelable, Composed: Boolean;
    Skipped: Boolean;
  end;

  TGpContentVisibilityAutoStateChangeEvent = class(TGpEvent)
  private
    FSkipped: Boolean;
  public
    constructor Create(const AType: string; const AInit: TGpContentVisibilityAutoStateChangeEventInit); overload;
    property Skipped: Boolean read FSkipped;
  end;

  TGpDragEventInit = record
    Mouse: TGpMouseEventInit;
    DataTransfer: TObject;
  end;

  TGpDragEvent = class(TGpMouseEvent)
  private
    FDataTransfer: TObject;
  public
    constructor Create(const AType: string; const AInit: TGpDragEventInit); overload;
    property DataTransfer: TObject read FDataTransfer;
    procedure InitDragEvent(const AType: string; ABubbles, ACancelable: Boolean; AView: TObject;
      ADetail: Integer; AScreenX, AScreenY, AClientX, AClientY: Double;
      ACtrlKey, AAltKey, AShiftKey, AMetaKey: Boolean; AButton: Integer; ARelatedTarget: TObject;
      ADataTransfer: TObject);
  end;

  // DataTransfer (51): the drag/clipboard data store. Formats are
  // normalized ('text' -> 'text/plain', 'url' -> 'text/uri-list',
  // lowercased otherwise). Files are staged (always empty).
  TGpDataTransfer = class
  private
    type
      TItem = record
        Format: string;
        Data: string;
      end;
    var
      FItems: TArray<TItem>;
      FEffectAllowed: string;
      FDropEffect: string;
    function FindItem(const AFormat: string): Integer;
  public
    constructor Create;
    procedure SetData(const AFormat, AData: string);
    function GetData(const AFormat: string): string;
    procedure ClearData(const AFormat: string = '');
    function Types: TArray<string>;
    function Files: TArray<TObject>;
    property EffectAllowed: string read FEffectAllowed write FEffectAllowed;
    property DropEffect: string read FDropEffect write FDropEffect;
  end;

  TGpClipboardEventInit = record
    Bubbles: Boolean;
    Cancelable: Boolean;
    Composed: Boolean;
    View: TObject;
    Detail: Integer;
    DataTransfer: TGpDataTransfer;
  end;

  TGpClipboardEvent = class(TGpUIEvent)
  private
    FDataTransfer: TGpDataTransfer; // non-owning
  public
    constructor Create(const AType: string; const AInit: TGpClipboardEventInit); overload;
    property DataTransfer: TGpDataTransfer read FDataTransfer;
  end;

  TGpErrorEventInit = record
    Bubbles, Cancelable, Composed: Boolean;
    Message: string;
    Filename: string;
    Lineno: Cardinal;
    Colno: Cardinal;
    Error: TObject;
  end;

  TGpErrorEvent = class(TGpEvent)
  private
    FMessage, FFilename: string;
    FLineno, FColno: Cardinal;
    FError: TObject;
  public
    constructor Create(const AType: string; const AInit: TGpErrorEventInit); overload;
    property Message: string read FMessage;
    property Filename: string read FFilename;
    property Lineno: Cardinal read FLineno;
    property Colno: Cardinal read FColno;
    property Error: TObject read FError;
  end;

  TGpFormDataEventInit = record
    Bubbles, Cancelable, Composed: Boolean;
    FormData: TObject;
  end;

  TGpFormDataEvent = class(TGpEvent)
  private
    FFormData: TObject;
  public
    constructor Create(const AType: string; const AInit: TGpFormDataEventInit); overload;
    property FormData: TObject read FFormData;
  end;

  TGpHashChangeEventInit = record
    Bubbles, Cancelable, Composed: Boolean;
    OldURL, NewURL: string;
  end;

  TGpHashChangeEvent = class(TGpEvent)
  private
    FOldURL, FNewURL: string;
  public
    constructor Create(const AType: string; const AInit: TGpHashChangeEventInit); overload;
    property OldURL: string read FOldURL;
    property NewURL: string read FNewURL;
  end;

  // KeyEvent (Gecko legacy interface): DOM_VK_* constants only.
  TGpKeyEvent = class(TGpKeyboardEvent)
  end;

  TGpMessageEventInit = record
    Bubbles, Cancelable, Composed: Boolean;
    Data: TObject;
    Origin: string;
    LastEventId: string;
    Source: TObject;
    Ports: TArray<TObject>;
  end;

  TGpMessageEvent = class(TGpEvent)
  private
    FData, FSource: TObject;
    FOrigin, FLastEventId: string;
    FPorts: TArray<TObject>;
  public
    constructor Create(const AType: string; const AInit: TGpMessageEventInit); overload;
    property Data: TObject read FData;
    property Origin: string read FOrigin;
    property LastEventId: string read FLastEventId;
    property Source: TObject read FSource;
    property Ports: TArray<TObject> read FPorts;
    procedure InitMessageEvent(const AType: string; ABubbles: Boolean = False; ACancelable: Boolean = False;
      AData: TObject = nil; const AOrigin: string = ''; const ALastEventId: string = '';
      ASource: TObject = nil);
  end;

  TGpPageRevealEventInit = record
    Bubbles, Cancelable, Composed: Boolean;
    ViewTransition: TObject;
  end;

  TGpPageRevealEvent = class(TGpEvent)
  private
    FViewTransition: TObject;
  public
    constructor Create(const AType: string; const AInit: TGpPageRevealEventInit); overload;
    property ViewTransition: TObject read FViewTransition;
  end;

  TGpPageSwapEventInit = record
    Bubbles, Cancelable, Composed: Boolean;
    Activation: TObject;
    ViewTransition: TObject;
  end;

  TGpPageSwapEvent = class(TGpEvent)
  private
    FActivation, FViewTransition: TObject;
  public
    constructor Create(const AType: string; const AInit: TGpPageSwapEventInit); overload;
    property Activation: TObject read FActivation;
    property ViewTransition: TObject read FViewTransition;
  end;

  TGpPopStateEventInit = record
    Bubbles, Cancelable, Composed: Boolean;
    State: TObject;
    HasUAVisualTransition: Boolean;
  end;

  TGpPopStateEvent = class(TGpEvent)
  private
    FState: TObject;
    FHasUAVisualTransition: Boolean;
  public
    constructor Create(const AType: string; const AInit: TGpPopStateEventInit); overload;
    property State: TObject read FState;
    property HasUAVisualTransition: Boolean read FHasUAVisualTransition;
  end;

  TGpPromiseRejectionEventInit = record
    Bubbles, Cancelable, Composed: Boolean;
    Promise: TObject;
    Reason: TObject;
  end;

  TGpPromiseRejectionEvent = class(TGpEvent)
  private
    FPromise, FReason: TObject;
  public
    constructor Create(const AType: string; const AInit: TGpPromiseRejectionEventInit); overload;
    property Promise: TObject read FPromise;
    property Reason: TObject read FReason;
  end;

  // StorageEvent: '' stands for null key/oldValue/newValue.
  TGpStorageEventInit = record
    Bubbles, Cancelable, Composed: Boolean;
    Key, OldValue, NewValue, Url: string;
    StorageArea: TObject;
  end;

  TGpStorageEvent = class(TGpEvent)
  private
    FKey, FOldValue, FNewValue, FUrl: string;
    FStorageArea: TObject;
  public
    constructor Create(const AType: string; const AInit: TGpStorageEventInit); overload;
    property Key: string read FKey;
    property OldValue: string read FOldValue;
    property NewValue: string read FNewValue;
    property Url: string read FUrl;
    property StorageArea: TObject read FStorageArea;
    procedure InitStorageEvent(const AType: string; ABubbles: Boolean = False; ACancelable: Boolean = False;
      const AKey: string = ''; const AOldValue: string = ''; const ANewValue: string = '';
      const AUrl: string = ''; AStorageArea: TObject = nil);
  end;

  // TextEvent: legacy, no constructor in the spec.
  TGpTextEvent = class(TGpUIEvent)
  private
    FData: string;
  public
    property Data: string read FData;
    procedure InitTextEvent(const AType: string; ABubbles: Boolean = False; ACancelable: Boolean = False;
      AView: TObject = nil; const AData: string = '');
  end;

  TGpToggleEventInit = record
    Bubbles, Cancelable, Composed: Boolean;
    Source: TObject;
    OldState, NewState: string;
  end;

  TGpToggleEvent = class(TGpEvent)
  private
    FOldState, FNewState: string;
    FSource: TObject;
  public
    constructor Create(const AType: string; const AInit: TGpToggleEventInit); overload;
    property OldState: string read FOldState;
    property NewState: string read FNewState;
    property Source: TObject read FSource;
  end;

  TGpTrackEventInit = record
    Bubbles, Cancelable, Composed: Boolean;
    Track: TObject;
  end;

  TGpTrackEvent = class(TGpEvent)
  private
    FTrack: TObject;
  public
    constructor Create(const AType: string; const AInit: TGpTrackEventInit); overload;
    property Track: TObject read FTrack;
  end;

  TGpTouchInit = record
    Identifier: Integer;
    Target: TObject;
    ClientX, ClientY, ScreenX, ScreenY, PageX, PageY: Integer;
    RadiusX, RadiusY, RotationAngle, Force: Single;
  end;

  // Touch: a value object (caller-owned).
  TGpTouch = class
  private
    FInit: TGpTouchInit;
    function GetRadiusX: Integer;
    function GetRadiusY: Integer;
  public
    constructor Create(const AInit: TGpTouchInit);
    property Identifier: Integer read FInit.Identifier;
    property Target: TObject read FInit.Target;
    property ScreenX: Integer read FInit.ScreenX;
    property ScreenY: Integer read FInit.ScreenY;
    property ClientX: Integer read FInit.ClientX;
    property ClientY: Integer read FInit.ClientY;
    property PageX: Integer read FInit.PageX;
    property PageY: Integer read FInit.PageY;
    property RadiusX: Integer read GetRadiusX;
    property RadiusY: Integer read GetRadiusY;
    property RotationAngle: Single read FInit.RotationAngle;
    property Force: Single read FInit.Force;
  end;

  // TouchList: non-owning list of touches.
  TGpTouchList = class
  private
    FItems: TArray<TGpTouch>;
    function GetLength: Cardinal;
  public
    constructor Create(const AItems: TArray<TGpTouch>);
    function Item(AIndex: Cardinal): TGpTouch; // nil out of range
    property Length: Cardinal read GetLength;
  end;

  TGpTouchEventInit = record
    Bubbles, Cancelable, Composed: Boolean;
    View: TObject;
    Detail: Integer;
    CtrlKey, AltKey, ShiftKey, MetaKey: Boolean;
    Touches, TargetTouches, ChangedTouches: TArray<TGpTouch>;
  end;

  // TouchEvent: owns its three TouchLists (not the touches).
  TGpTouchEvent = class(TGpUIEvent)
  private
    FTouches, FTargetTouches, FChangedTouches: TGpTouchList;
    FCtrlKey, FAltKey, FShiftKey, FMetaKey: Boolean;
  public
    constructor Create(const AType: string; const AInit: TGpTouchEventInit); overload;
    destructor Destroy; override;
    property Touches: TGpTouchList read FTouches;
    property TargetTouches: TGpTouchList read FTargetTouches;
    property ChangedTouches: TGpTouchList read FChangedTouches;
    property AltKey: Boolean read FAltKey;
    property MetaKey: Boolean read FMetaKey;
    property CtrlKey: Boolean read FCtrlKey;
    property ShiftKey: Boolean read FShiftKey;
    procedure InitTouchEvent(const AType: string; ABubbles: Boolean = False; ACancelable: Boolean = False;
      AView: TObject = nil; ADetail: Integer = 0; ACtrlKey: Boolean = False; AAltKey: Boolean = False;
      AShiftKey: Boolean = False; AMetaKey: Boolean = False);
  end;

  TGpEventListener = reference to procedure(const AEvent: TGpEvent);

  // IDL event handler value (W3): a native callback. Return-value
  // cancellation of JS handlers is expressed by calling PreventDefault.
  TGpEventHandler = reference to procedure(const AEvent: TGpEvent);

  TGpEventHandlerSlot = record
    EventType: string;
    Handler: TGpEventHandler;
    Listener: TGpEventListener; // the activated listener that calls Handler
  end;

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
    FHandlerSlots: TArray<TGpEventHandlerSlot>;
    function GetParentTarget: TGpEventTarget;
  public
    destructor Destroy; override;
    procedure AddEventListener(const AType: string; const AListener: TGpEventListener; const ACapture: Boolean = False; const AOnce: Boolean = False; const APassive: Boolean = False; const ASignal: TGpAbortSignal = nil);
    procedure RemoveEventListener(const AType: string; const AListener: TGpEventListener; const ACapture: Boolean = False);
    procedure RemoveAllEventListeners;
    // HTML "event handler" processing (W3): one handler per event type.
    // Setting a non-nil handler activates it - a bubble-phase listener is
    // added at that point in listener order and later replacements keep
    // that position; setting nil deactivates it (listener removed).
    procedure SetEventHandler(const AType: string; const AHandler: TGpEventHandler);
    function GetEventHandler(const AType: string): TGpEventHandler;
    // Target-only dispatch skips both ancestor phases. False if default is canceled.
    function DispatchEvent(const AEvent: TGpEvent; ATargetOnly: Boolean = False): Boolean;
    function ParentEventTarget: TGpEventTarget; virtual;
    // Event-aware parent during path construction (before invoking listeners).
    function ParentEventTargetForEvent(AEvent: TGpEvent): TGpEventTarget; virtual;
    function ClosedEventRoots: TArray<TObject>; virtual;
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
    Listener: TGpEventListener;
    Capture: Boolean;
  end;

  TGpAbortSignal = class(TGpEventTarget)
  private
    FAborted: Boolean;
    FReason: string;
    FTimerId: Integer; // shared-loop timer armed by Timeout; 0 = none
    FRegistrations: TArray<TGpAbortRegistration>;
    FSources: TArray<TGpAbortSignal>;    // AbortSignal.any: signals this one follows (non-owning)
    FDependents: TArray<TGpAbortSignal>; // signals following this one (non-owning)
    procedure Register(ATarget: TGpEventTarget; const AType: string; const AListener: TGpEventListener; ACapture: Boolean);
    procedure Unregister(ATarget: TGpEventTarget; const AType: string; const AListener: TGpEventListener; ACapture: Boolean);
    procedure DoAbort; // called by TGpAbortController and source signals
    function GetOnAbort: TGpEventHandler;
    procedure SetOnAbort(const AValue: TGpEventHandler);
  public
    destructor Destroy; override;
    // W3 static constructors; results are caller-owned.
    class function Abort(const AReason: string = ''): TGpAbortSignal; static; // already aborted
    // Aborts with Reason 'TimeoutError' when the shared event loop's
    // virtual clock reaches AMilliseconds; caller-owned.
    class function Timeout(AMilliseconds: UInt64): TGpAbortSignal; static;
    // Aborted when any source is (now or later). Sources and the result
    // unlink themselves on destruction.
    class function Any(const ASignals: TArray<TGpAbortSignal>): TGpAbortSignal; static;
    // No exceptions cross the API: returns True when aborted (the spec throws).
    function ThrowIfAborted: Boolean;
    property Aborted: Boolean read FAborted;
    property Reason: string read FReason;
    property OnAbort: TGpEventHandler read GetOnAbort write SetOnAbort;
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

// Listener identity: anonymous-method references are interfaces, so two
// references denote the same callback iff the interface pointers match.
function SameListener(const A, B: TGpEventListener): Boolean; inline;
begin
  Result := PPointer(@A)^ = PPointer(@B)^;
end;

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
  begin
    var Observer := TGpEventTarget(FCurrentTarget);
    if (Observer is TGpWindowEventTarget) and (Length(FPath) > 1) and
      (FPath[High(FPath)].Target = Observer) then
      Observer := FPath[High(FPath) - 1].Target;
    Result := Observer.AdjustEventTarget(AObject);
  end;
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
  Result := nil;
  if FCurrentTarget = nil then
    Exit;
  var CurrentRoots: TArray<TObject> := nil;
  for var Entry in FPath do
    if Entry.Target = FCurrentTarget then
    begin
      CurrentRoots := Entry.ClosedRoots;
      Break;
    end;
  SetLength(Result, Length(FPath));
  var Count := 0;
  for var Entry in FPath do
  begin
    var Visible := True;
    for var ClosedRoot in Entry.ClosedRoots do
    begin
      var Inside := False;
      for var CurrentRoot in CurrentRoots do
        if CurrentRoot = ClosedRoot then
        begin
          Inside := True;
          Break;
        end;
      if not Inside then
      begin
        Visible := False;
        Break;
      end;
    end;
    if Visible then
    begin
      Result[Count] := Entry.Target;
      Inc(Count);
    end;
  end;
  SetLength(Result, Count);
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
  Result.TangentialPressure := 0;
  Result.TiltX := 0;
  Result.TiltY := 0;
  Result.Twist := 0;
  Result.AltitudeAngle := Pi / 2;
  Result.AzimuthAngle := 0;
  Result.PointerType := '';
  Result.IsPrimary := False;
  Result.PersistentDeviceId := 0;
  Result.CoalescedEvents := nil;
  Result.PredictedEvents := nil;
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
  FTangentialPressure := AInit.TangentialPressure;
  FTiltX := AInit.TiltX;
  FTiltY := AInit.TiltY;
  FTwist := AInit.Twist;
  FAltitudeAngle := AInit.AltitudeAngle;
  FAzimuthAngle := AInit.AzimuthAngle;
  FPointerType := AInit.PointerType;
  FIsPrimary := AInit.IsPrimary;
  FPersistentDeviceId := AInit.PersistentDeviceId;
  FCoalescedEvents := Copy(AInit.CoalescedEvents);
  FPredictedEvents := Copy(AInit.PredictedEvents);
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
  FIsComposing := AInit.IsComposing;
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
  Result.DataTransfer := nil;
  Result.TargetRanges := nil;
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
  FDataTransfer := AInit.DataTransfer;
  FTargetRanges := Copy(AInit.TargetRanges);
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
  E := Default(TGpEventListenerEntry);
  if not Assigned(AListener) then
    Exit;
  // already-aborted signal: never add (DOM semantic)
  if (ASignal <> nil) and ASignal.FAborted then
    Exit;
  // duplicate (type, callback, capture) ignored (DOM "add an event listener")
  for var I := 0 to High(FListeners) do
    if (FListeners[I].EType = AType) and (FListeners[I].Capture = ACapture) and
       SameListener(FListeners[I].Listener, AListener) then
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
    ASignal.Register(Self, AType, AListener, ACapture);
end;

procedure TGpEventTarget.RemoveEventListener(const AType: string; const AListener: TGpEventListener; const ACapture: Boolean);
var
  I, K, N: Integer;
  Sig: TGpAbortSignal;
begin
  for I := 0 to High(FListeners) do
    if (FListeners[I].EType = AType) and (FListeners[I].Capture = ACapture) and
       SameListener(FListeners[I].Listener, AListener) then
    begin
      Sig := FListeners[I].Signal;
      N := Length(FListeners);
      for K := I to N - 2 do
        FListeners[K] := FListeners[K + 1];
      SetLength(FListeners, N - 1);
      if Sig <> nil then
        Sig.Unregister(Self, AType, AListener, ACapture);
      Exit;
    end;
end;

function TGpEventTarget.GetEventHandler(const AType: string): TGpEventHandler;
begin
  for var S in FHandlerSlots do
    if S.EventType = AType then
      Exit(S.Handler);
  Result := nil;
end;

procedure TGpEventTarget.SetEventHandler(const AType: string; const AHandler: TGpEventHandler);
var
  I: Integer;
  Slot: TGpEventHandlerSlot;
  Owner: TGpEventTarget;
  EType: string;
begin
  Slot := Default(TGpEventHandlerSlot);
  for I := 0 to High(FHandlerSlots) do
    if FHandlerSlots[I].EventType = AType then
    begin
      if Assigned(AHandler) then
        FHandlerSlots[I].Handler := AHandler
      else
      begin
        RemoveEventListener(AType, FHandlerSlots[I].Listener);
        Delete(FHandlerSlots, I, 1);
      end;
      Exit;
    end;
  if not Assigned(AHandler) then
    Exit;
  Owner := Self;
  EType := AType;
  Slot.EventType := AType;
  Slot.Handler := AHandler;
  Slot.Listener :=
    procedure(const AEvent: TGpEvent)
    var
      H: TGpEventHandler;
    begin
      H := Owner.GetEventHandler(EType);
      if Assigned(H) then
        H(AEvent);
    end;
  FHandlerSlots := FHandlerSlots + [Slot];
  AddEventListener(AType, Slot.Listener);
end;

procedure TGpEventTarget.RemoveAllEventListeners;
var
  E: TGpEventListenerEntry;
begin
  for E in FListeners do
    if E.Signal <> nil then
      E.Signal.Unregister(Self, E.EType, E.Listener, E.Capture);
  FListeners := nil;
  FHandlerSlots := nil;
end;

// ---------- TGpAbortSignal / TGpAbortController ----------

procedure TGpAbortSignal.Register(ATarget: TGpEventTarget; const AType: string; const AListener: TGpEventListener; ACapture: Boolean);
var
  N: Integer;
  R: TGpAbortRegistration;
begin
  R := Default(TGpAbortRegistration);
  R.Target := ATarget;
  R.EventType := AType;
  R.Listener := AListener;
  R.Capture := ACapture;
  N := Length(FRegistrations);
  SetLength(FRegistrations, N + 1);
  FRegistrations[N] := R;
end;

procedure TGpAbortSignal.Unregister(ATarget: TGpEventTarget; const AType: string; const AListener: TGpEventListener; ACapture: Boolean);
var
  I, K, N: Integer;
begin
  for I := High(FRegistrations) downto 0 do
    if (FRegistrations[I].Target = ATarget) and (FRegistrations[I].EventType = AType) and
       (FRegistrations[I].Capture = ACapture) and SameListener(FRegistrations[I].Listener, AListener) then
    begin
      N := Length(FRegistrations);
      for K := I to N - 2 do
        FRegistrations[K] := FRegistrations[K + 1];
      SetLength(FRegistrations, N - 1);
    end;
end;

procedure TGpAbortSignal.DoAbort;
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
      R.Target.RemoveEventListener(R.EventType, R.Listener, R.Capture);
  // notify 'abort' listeners on the signal itself
  var Ev := TGpEvent.Create('abort');
  try
    DispatchEvent(Ev);
  finally
    Ev.Free;
  end;
  // AbortSignal.any dependents follow with the same reason.
  for var D in Copy(FDependents) do
    if not D.FAborted then
    begin
      D.FReason := FReason;
      D.DoAbort;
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
    FSignal.DoAbort;
    FSignal.Free;
    FSignal := nil;
  end;
  inherited Destroy;
end;

procedure TGpAbortController.Abort(const AReason: string);
begin
  FSignal.FReason := AReason;
  FSignal.DoAbort;
end;

function TGpEventTarget.ParentEventTarget: TGpEventTarget;
begin
  Result := nil;
end;

function TGpEventTarget.ParentEventTargetForEvent(AEvent: TGpEvent): TGpEventTarget;
begin
  Result := ParentEventTarget;
end;

function TGpEventTarget.ClosedEventRoots: TArray<TObject>;
begin
  Result := nil;
  var Parent := ParentEventTarget;
  if Parent <> nil then
    Result := Parent.ClosedEventRoots;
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
    if ACaptureOnly then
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
      if (Target.FListeners[J].EType = Entry.EType) and (Target.FListeners[J].Capture = Entry.Capture) and
         SameListener(Target.FListeners[J].Listener, Entry.Listener) then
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
      Target.RemoveEventListener(Entry.EType, Entry.Listener, Entry.Capture);
  end;
end;

function TGpEventTarget.DispatchEvent(const AEvent: TGpEvent; ATargetOnly: Boolean): Boolean;
begin
  if AEvent = nil then
    Exit(True);
  if AEvent.FPath <> nil then
    Exit(False);
  AEvent.FTarget := Self;
  AEvent.FDefaultPrevented := False;
  AEvent.FPropagationStopped := False;
  AEvent.FImmediatePropagationStopped := False;
  try
    var P: TGpEventTarget := Self;
    while P <> nil do
    begin
      SetLength(AEvent.FPath, Length(AEvent.FPath) + 1);
      AEvent.FPath[High(AEvent.FPath)].Target := P;
      AEvent.FPath[High(AEvent.FPath)].ClosedRoots := P.ClosedEventRoots;
      if ATargetOnly then
        Break;
      var Next := P.ParentEventTargetForEvent(AEvent);
      if Next = nil then
        Next := P.WindowEventTarget;
      P := Next;
    end;
    for var I := High(AEvent.FPath) downto 1 do
    begin
      if AEvent.FPropagationStopped then
        Break;
      InvokeListeners(AEvent.FPath[I].Target, AEvent, AEvent.FType, gpPhaseCapture, True, False);
    end;
    // At target, invoke capture listeners before non-capture listeners.
    if not AEvent.FPropagationStopped then
      InvokeListeners(Self, AEvent, AEvent.FType, gpPhaseAtTarget, True, False);
    if not AEvent.FPropagationStopped then
      InvokeListeners(Self, AEvent, AEvent.FType, gpPhaseAtTarget, False, True);
    if AEvent.FBubbles then
      for var I := 1 to High(AEvent.FPath) do
      begin
        if AEvent.FPropagationStopped then
          Break;
        InvokeListeners(AEvent.FPath[I].Target, AEvent, AEvent.FType, gpPhaseBubble, False, True);
      end;
  finally
    AEvent.FPath := nil;
    AEvent.FEventPhase := gpPhaseNone;
    AEvent.FCurrentTarget := nil;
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
  Result := not (AEvent.FCancelable and AEvent.FDefaultPrevented);
end;

// ---------- W3: legacy members of existing event classes ----------

function TGpEvent.GetCancelBubble: Boolean;
begin
  Result := FPropagationStopped;
end;

procedure TGpEvent.SetCancelBubble(const AValue: Boolean);
begin
  if AValue then
    FPropagationStopped := True; // setting false has no effect (DOM)
end;

procedure TGpEvent.InitEvent(const AType: string; ABubbles, ACancelable: Boolean);
begin
  if FEventPhase <> gpPhaseNone then
    Exit; // dispatch flag set
  InitFields(AType, ABubbles, ACancelable, FComposed);
  FTarget := nil;
end;

procedure TGpCustomEvent.InitCustomEvent(const AType: string; ABubbles, ACancelable: Boolean; ADetail: TObject);
begin
  if EventPhase <> gpPhaseNone then
    Exit;
  InitEvent(AType, ABubbles, ACancelable);
  FDetail := ADetail;
end;

function TGpUIEvent.GetZero: Integer;
begin
  Result := 0;
end;

function TGpUIEvent.GetNil: TObject;
begin
  Result := nil;
end;

function TGpUIEvent.GetWhich: Integer;
begin
  Result := 0;
end;

procedure TGpUIEvent.InitUIEvent(const AType: string; ABubbles, ACancelable: Boolean; AView: TObject;
  ADetail: Integer);
begin
  if EventPhase <> gpPhaseNone then
    Exit;
  InitEvent(AType, ABubbles, ACancelable);
  FView := AView;
  FDetail := ADetail;
end;

function TGpMouseEvent.GetWhich: Integer;
begin
  Result := FButton + 1;
end;

function TGpMouseEvent.GetZeroD: Double;
begin
  Result := 0;
end;

function ModifierState(const AKey: string; ACtrl, AAlt, AShift, AMeta: Boolean): Boolean;
begin
  if AKey = 'Control' then Result := ACtrl
  else if AKey = 'Alt' then Result := AAlt
  else if AKey = 'Shift' then Result := AShift
  else if AKey = 'Meta' then Result := AMeta
  else Result := False; // lock/AltGraph state not tracked
end;

function TGpMouseEvent.GetModifierState(const AKey: string): Boolean;
begin
  Result := ModifierState(AKey, FCtrlKey, FAltKey, FShiftKey, FMetaKey);
end;

procedure TGpMouseEvent.InitMouseEvent(const AType: string; ABubbles, ACancelable: Boolean; AView: TObject;
  ADetail: Integer; AScreenX, AScreenY, AClientX, AClientY: Double;
  ACtrlKey, AAltKey, AShiftKey, AMetaKey: Boolean; AButton: Integer; ARelatedTarget: TObject);
begin
  if EventPhase <> gpPhaseNone then
    Exit;
  InitUIEvent(AType, ABubbles, ACancelable, AView, ADetail);
  FScreenX := AScreenX;
  FScreenY := AScreenY;
  FClientX := AClientX;
  FClientY := AClientY;
  FCtrlKey := ACtrlKey;
  FAltKey := AAltKey;
  FShiftKey := AShiftKey;
  FMetaKey := AMetaKey;
  FButton := AButton;
  FRelatedTarget := ARelatedTarget;
end;

procedure TGpMouseEvent.InitNSMouseEvent(const AType: string; ABubbles, ACancelable: Boolean; AView: TObject;
  ADetail: Integer; AScreenX, AScreenY, AClientX, AClientY: Double;
  ACtrlKey, AAltKey, AShiftKey, AMetaKey: Boolean; AButton: Integer; ARelatedTarget: TObject);
begin
  // Gecko legacy (pressure/inputSource ignored).
  InitMouseEvent(AType, ABubbles, ACancelable, AView, ADetail, AScreenX, AScreenY, AClientX, AClientY,
    ACtrlKey, AAltKey, AShiftKey, AMetaKey, AButton, ARelatedTarget);
end;

function TGpPointerEvent.GetCoalescedEvents: TArray<TGpPointerEvent>;
begin
  Result := Copy(FCoalescedEvents);
end;

function TGpPointerEvent.GetPredictedEvents: TArray<TGpPointerEvent>;
begin
  Result := Copy(FPredictedEvents);
end;

function LegacyWheelDelta(ADelta: Double; AMode: Integer): Integer;
begin
  if AMode = 1 then
    Result := -Round(ADelta * 40)
  else
    Result := -Round(ADelta);
end;

function TGpWheelEvent.GetWheelDeltaX: Integer;
begin
  Result := LegacyWheelDelta(FDeltaX, FDeltaMode);
end;

function TGpWheelEvent.GetWheelDeltaY: Integer;
begin
  Result := LegacyWheelDelta(FDeltaY, FDeltaMode);
end;

function TGpKeyboardEvent.GetCharCode: Integer;
begin
  if (FType = 'keypress') and (Length(FKey) = 1) then
    Result := Ord(FKey[1])
  else if (FType = 'keypress') and (FKey = 'Enter') then
    Result := 13
  else
    Result := 0;
end;

function TGpKeyboardEvent.GetKeyCode: Integer;
const
  Named: array[0..17] of record K: string; C: Integer; end = (
    (K: 'Backspace'; C: 8), (K: 'Tab'; C: 9), (K: 'Enter'; C: 13), (K: 'Shift'; C: 16),
    (K: 'Control'; C: 17), (K: 'Alt'; C: 18), (K: 'Escape'; C: 27), (K: ' '; C: 32),
    (K: 'PageUp'; C: 33), (K: 'PageDown'; C: 34), (K: 'End'; C: 35), (K: 'Home'; C: 36),
    (K: 'ArrowLeft'; C: 37), (K: 'ArrowUp'; C: 38), (K: 'ArrowRight'; C: 39),
    (K: 'ArrowDown'; C: 40), (K: 'Delete'; C: 46), (K: 'Meta'; C: 91));
begin
  if FType = 'keypress' then
    Exit(GetCharCode);
  for var N in Named do
    if N.K = FKey then
      Exit(N.C);
  if Length(FKey) = 1 then
    Result := Ord(AnsiUpperCase(FKey)[1])
  else
    Result := 0;
end;

function TGpKeyboardEvent.GetWhich: Integer;
begin
  Result := GetKeyCode;
end;

function TGpKeyboardEvent.GetModifierState(const AKey: string): Boolean;
begin
  Result := ModifierState(AKey, FCtrlKey, FAltKey, FShiftKey, FMetaKey);
end;

procedure TGpKeyboardEvent.InitKeyboardEvent(const AType: string; ABubbles, ACancelable: Boolean; AView: TObject;
  const AKey: string; ALocation: Integer; ACtrlKey, AAltKey, AShiftKey, AMetaKey: Boolean);
begin
  if EventPhase <> gpPhaseNone then
    Exit;
  InitUIEvent(AType, ABubbles, ACancelable, AView, 0);
  FKey := AKey;
  FLocation := ALocation;
  FCtrlKey := ACtrlKey;
  FAltKey := AAltKey;
  FShiftKey := AShiftKey;
  FMetaKey := AMetaKey;
end;

function TGpInputEvent.GetTargetRanges: TArray<TObject>;
begin
  Result := Copy(FTargetRanges);
end;

// ---------- W3: AbortSignal statics / dependents ----------

procedure RemoveSignal(var AList: TArray<TGpAbortSignal>; ASignal: TGpAbortSignal);
begin
  for var I := High(AList) downto 0 do
    if AList[I] = ASignal then
      Delete(AList, I, 1);
end;

destructor TGpAbortSignal.Destroy;
begin
  if FTimerId <> 0 then
  begin
    GpDefaultEventLoop.ClearTimeout(FTimerId);
    FTimerId := 0;
  end;
  for var Src in FSources do
    RemoveSignal(Src.FDependents, Self);
  for var Dep in FDependents do
    RemoveSignal(Dep.FSources, Self);
  FSources := nil;
  FDependents := nil;
  inherited Destroy;
end;

class function TGpAbortSignal.Abort(const AReason: string): TGpAbortSignal;
begin
  Result := TGpAbortSignal.Create;
  Result.FAborted := True;
  Result.FReason := AReason;
end;

class function TGpAbortSignal.Timeout(AMilliseconds: UInt64): TGpAbortSignal;
begin
  Result := TGpAbortSignal.Create;
  // Capture the signal in the timer callback; Destroy cancels the timer
  // first, so the callback can never fire on a freed signal.
  var Sig := Result;
  Sig.FTimerId := GpDefaultEventLoop.SetTimeout(
    procedure
    begin
      Sig.FReason := 'TimeoutError';
      Sig.DoAbort;
    end, AMilliseconds);
end;

class function TGpAbortSignal.Any(const ASignals: TArray<TGpAbortSignal>): TGpAbortSignal;
begin
  Result := TGpAbortSignal.Create;
  for var S in ASignals do
    if (S <> nil) and S.FAborted then
    begin
      Result.FAborted := True;
      Result.FReason := S.FReason;
      Exit;
    end;
  for var S in ASignals do
    if S <> nil then
    begin
      S.FDependents := S.FDependents + [Result];
      Result.FSources := Result.FSources + [S];
    end;
end;

function TGpAbortSignal.ThrowIfAborted: Boolean;
begin
  Result := FAborted;
end;

function TGpAbortSignal.GetOnAbort: TGpEventHandler;
begin
  Result := GetEventHandler('abort');
end;

procedure TGpAbortSignal.SetOnAbort(const AValue: TGpEventHandler);
begin
  SetEventHandler('abort', AValue);
end;

// ---------- W3: new event interfaces ----------

constructor TGpAnimationEvent.Create(const AType: string; const AInit: TGpAnimationEventInit);
begin
  inherited Create(AType, AInit.Bubbles, AInit.Cancelable, AInit.Composed);
  FAnimationName := AInit.AnimationName;
  FElapsedTime := AInit.ElapsedTime;
  FPseudoElement := AInit.PseudoElement;
  FAnimation := AInit.Animation;
end;

constructor TGpTransitionEvent.Create(const AType: string; const AInit: TGpTransitionEventInit);
begin
  inherited Create(AType, AInit.Bubbles, AInit.Cancelable, AInit.Composed);
  FPropertyName := AInit.PropertyName;
  FElapsedTime := AInit.ElapsedTime;
  FPseudoElement := AInit.PseudoElement;
  FAnimation := AInit.Animation;
end;

constructor TGpCloseEvent.Create(const AType: string; const AInit: TGpCloseEventInit);
begin
  inherited Create(AType, AInit.Bubbles, AInit.Cancelable, AInit.Composed);
  FWasClean := AInit.WasClean;
  FCode := AInit.Code;
  FReason := AInit.Reason;
end;

constructor TGpCommandEvent.Create(const AType: string; const AInit: TGpCommandEventInit);
begin
  inherited Create(AType, AInit.Bubbles, AInit.Cancelable, AInit.Composed);
  FCommand := AInit.Command;
  FSource := AInit.Source;
end;

constructor TGpCompositionEvent.Create(const AType: string; const AInit: TGpCompositionEventInit);
var
  U: TGpUIEventInit;
begin
  U := TGpUIEventInit.Default;
  U.Bubbles := AInit.Bubbles;
  U.Cancelable := AInit.Cancelable;
  U.Composed := AInit.Composed;
  U.View := AInit.View;
  U.Detail := AInit.Detail;
  inherited Create(AType, U);
  FData := AInit.Data;
end;

procedure TGpCompositionEvent.InitCompositionEvent(const AType: string; ABubbles, ACancelable: Boolean;
  AView: TObject; const AData, ALocale: string);
begin
  if EventPhase <> gpPhaseNone then
    Exit;
  InitUIEvent(AType, ABubbles, ACancelable, AView, 0);
  FData := AData;
end;

constructor TGpContentVisibilityAutoStateChangeEvent.Create(const AType: string;
  const AInit: TGpContentVisibilityAutoStateChangeEventInit);
begin
  inherited Create(AType, AInit.Bubbles, AInit.Cancelable, AInit.Composed);
  FSkipped := AInit.Skipped;
end;

constructor TGpDragEvent.Create(const AType: string; const AInit: TGpDragEventInit);
begin
  inherited Create(AType, AInit.Mouse);
  FDataTransfer := AInit.DataTransfer;
end;

procedure TGpDragEvent.InitDragEvent(const AType: string; ABubbles, ACancelable: Boolean; AView: TObject;
  ADetail: Integer; AScreenX, AScreenY, AClientX, AClientY: Double;
  ACtrlKey, AAltKey, AShiftKey, AMetaKey: Boolean; AButton: Integer; ARelatedTarget: TObject;
  ADataTransfer: TObject);
begin
  if EventPhase <> gpPhaseNone then
    Exit;
  InitMouseEvent(AType, ABubbles, ACancelable, AView, ADetail, AScreenX, AScreenY, AClientX, AClientY,
    ACtrlKey, AAltKey, AShiftKey, AMetaKey, AButton, ARelatedTarget);
  FDataTransfer := ADataTransfer;
end;

function NormalizeDataFormat(const AFormat: string): string;
begin
  Result := LowerCase(Trim(AFormat));
  if Result = 'text' then
    Result := 'text/plain'
  else if Result = 'url' then
    Result := 'text/uri-list';
end;

constructor TGpDataTransfer.Create;
begin
  inherited Create;
  FEffectAllowed := 'uninitialized';
  FDropEffect := 'none';
end;

function TGpDataTransfer.FindItem(const AFormat: string): Integer;
var
  I: Integer;
  F: string;
begin
  F := NormalizeDataFormat(AFormat);
  Result := -1;
  for I := 0 to High(FItems) do
    if FItems[I].Format = F then
      Exit(I);
end;

procedure TGpDataTransfer.SetData(const AFormat, AData: string);
var
  I: Integer;
begin
  I := FindItem(AFormat);
  if I >= 0 then
    FItems[I].Data := AData
  else
  begin
    SetLength(FItems, Length(FItems) + 1);
    FItems[High(FItems)].Format := NormalizeDataFormat(AFormat);
    FItems[High(FItems)].Data := AData;
  end;
end;

function TGpDataTransfer.GetData(const AFormat: string): string;
var
  I: Integer;
begin
  I := FindItem(AFormat);
  if I >= 0 then
    Result := FItems[I].Data
  else
    Result := '';
end;

procedure TGpDataTransfer.ClearData(const AFormat: string = '');
var
  I, J: Integer;
begin
  if AFormat = '' then
  begin
    FItems := nil;
    Exit;
  end;
  I := FindItem(AFormat);
  if I < 0 then
    Exit;
  for J := I to High(FItems) - 1 do
    FItems[J] := FItems[J + 1];
  SetLength(FItems, Length(FItems) - 1);
end;

function TGpDataTransfer.Types: TArray<string>;
var
  I: Integer;
begin
  SetLength(Result, Length(FItems));
  for I := 0 to High(FItems) do
    Result[I] := FItems[I].Format;
end;

function TGpDataTransfer.Files: TArray<TObject>;
begin
  Result := nil; // file drags staged
end;

constructor TGpClipboardEvent.Create(const AType: string; const AInit: TGpClipboardEventInit);
var
  UI: TGpUIEventInit;
begin
  UI := Default(TGpUIEventInit);
  UI.Bubbles := AInit.Bubbles;
  UI.Cancelable := AInit.Cancelable;
  UI.Composed := AInit.Composed;
  UI.View := AInit.View;
  UI.Detail := AInit.Detail;
  inherited Create(AType, UI);
  FDataTransfer := AInit.DataTransfer;
end;

constructor TGpErrorEvent.Create(const AType: string; const AInit: TGpErrorEventInit);
begin
  inherited Create(AType, AInit.Bubbles, AInit.Cancelable, AInit.Composed);
  FMessage := AInit.Message;
  FFilename := AInit.Filename;
  FLineno := AInit.Lineno;
  FColno := AInit.Colno;
  FError := AInit.Error;
end;

constructor TGpFormDataEvent.Create(const AType: string; const AInit: TGpFormDataEventInit);
begin
  inherited Create(AType, AInit.Bubbles, AInit.Cancelable, AInit.Composed);
  FFormData := AInit.FormData;
end;

constructor TGpHashChangeEvent.Create(const AType: string; const AInit: TGpHashChangeEventInit);
begin
  inherited Create(AType, AInit.Bubbles, AInit.Cancelable, AInit.Composed);
  FOldURL := AInit.OldURL;
  FNewURL := AInit.NewURL;
end;

constructor TGpMessageEvent.Create(const AType: string; const AInit: TGpMessageEventInit);
begin
  inherited Create(AType, AInit.Bubbles, AInit.Cancelable, AInit.Composed);
  FData := AInit.Data;
  FOrigin := AInit.Origin;
  FLastEventId := AInit.LastEventId;
  FSource := AInit.Source;
  FPorts := Copy(AInit.Ports);
end;

procedure TGpMessageEvent.InitMessageEvent(const AType: string; ABubbles, ACancelable: Boolean;
  AData: TObject; const AOrigin, ALastEventId: string; ASource: TObject);
begin
  if EventPhase <> gpPhaseNone then
    Exit;
  InitEvent(AType, ABubbles, ACancelable);
  FData := AData;
  FOrigin := AOrigin;
  FLastEventId := ALastEventId;
  FSource := ASource;
end;

constructor TGpPageRevealEvent.Create(const AType: string; const AInit: TGpPageRevealEventInit);
begin
  inherited Create(AType, AInit.Bubbles, AInit.Cancelable, AInit.Composed);
  FViewTransition := AInit.ViewTransition;
end;

constructor TGpPageSwapEvent.Create(const AType: string; const AInit: TGpPageSwapEventInit);
begin
  inherited Create(AType, AInit.Bubbles, AInit.Cancelable, AInit.Composed);
  FActivation := AInit.Activation;
  FViewTransition := AInit.ViewTransition;
end;

constructor TGpPopStateEvent.Create(const AType: string; const AInit: TGpPopStateEventInit);
begin
  inherited Create(AType, AInit.Bubbles, AInit.Cancelable, AInit.Composed);
  FState := AInit.State;
  FHasUAVisualTransition := AInit.HasUAVisualTransition;
end;

constructor TGpPromiseRejectionEvent.Create(const AType: string; const AInit: TGpPromiseRejectionEventInit);
begin
  inherited Create(AType, AInit.Bubbles, AInit.Cancelable, AInit.Composed);
  FPromise := AInit.Promise;
  FReason := AInit.Reason;
end;

constructor TGpStorageEvent.Create(const AType: string; const AInit: TGpStorageEventInit);
begin
  inherited Create(AType, AInit.Bubbles, AInit.Cancelable, AInit.Composed);
  FKey := AInit.Key;
  FOldValue := AInit.OldValue;
  FNewValue := AInit.NewValue;
  FUrl := AInit.Url;
  FStorageArea := AInit.StorageArea;
end;

procedure TGpStorageEvent.InitStorageEvent(const AType: string; ABubbles, ACancelable: Boolean;
  const AKey, AOldValue, ANewValue, AUrl: string; AStorageArea: TObject);
begin
  if EventPhase <> gpPhaseNone then
    Exit;
  InitEvent(AType, ABubbles, ACancelable);
  FKey := AKey;
  FOldValue := AOldValue;
  FNewValue := ANewValue;
  FUrl := AUrl;
  FStorageArea := AStorageArea;
end;

procedure TGpTextEvent.InitTextEvent(const AType: string; ABubbles, ACancelable: Boolean; AView: TObject;
  const AData: string);
begin
  if EventPhase <> gpPhaseNone then
    Exit;
  InitUIEvent(AType, ABubbles, ACancelable, AView, 0);
  FData := AData;
end;

constructor TGpToggleEvent.Create(const AType: string; const AInit: TGpToggleEventInit);
begin
  inherited Create(AType, AInit.Bubbles, AInit.Cancelable, AInit.Composed);
  FOldState := AInit.OldState;
  FNewState := AInit.NewState;
  FSource := AInit.Source;
end;

constructor TGpTrackEvent.Create(const AType: string; const AInit: TGpTrackEventInit);
begin
  inherited Create(AType, AInit.Bubbles, AInit.Cancelable, AInit.Composed);
  FTrack := AInit.Track;
end;

constructor TGpTouch.Create(const AInit: TGpTouchInit);
begin
  inherited Create;
  FInit := AInit;
end;

function TGpTouch.GetRadiusX: Integer;
begin
  Result := Round(FInit.RadiusX);
end;

function TGpTouch.GetRadiusY: Integer;
begin
  Result := Round(FInit.RadiusY);
end;

constructor TGpTouchList.Create(const AItems: TArray<TGpTouch>);
begin
  inherited Create;
  FItems := Copy(AItems);
end;

function TGpTouchList.GetLength: Cardinal;
begin
  Result := System.Length(FItems);
end;

function TGpTouchList.Item(AIndex: Cardinal): TGpTouch;
begin
  if AIndex >= Cardinal(System.Length(FItems)) then
    Exit(nil);
  Result := FItems[AIndex];
end;

constructor TGpTouchEvent.Create(const AType: string; const AInit: TGpTouchEventInit);
var
  U: TGpUIEventInit;
begin
  U := TGpUIEventInit.Default;
  U.Bubbles := AInit.Bubbles;
  U.Cancelable := AInit.Cancelable;
  U.Composed := AInit.Composed;
  U.View := AInit.View;
  U.Detail := AInit.Detail;
  inherited Create(AType, U);
  FTouches := TGpTouchList.Create(AInit.Touches);
  FTargetTouches := TGpTouchList.Create(AInit.TargetTouches);
  FChangedTouches := TGpTouchList.Create(AInit.ChangedTouches);
  FCtrlKey := AInit.CtrlKey;
  FAltKey := AInit.AltKey;
  FShiftKey := AInit.ShiftKey;
  FMetaKey := AInit.MetaKey;
end;

destructor TGpTouchEvent.Destroy;
begin
  FTouches.Free;
  FTargetTouches.Free;
  FChangedTouches.Free;
  inherited Destroy;
end;

procedure TGpTouchEvent.InitTouchEvent(const AType: string; ABubbles, ACancelable: Boolean; AView: TObject;
  ADetail: Integer; ACtrlKey, AAltKey, AShiftKey, AMetaKey: Boolean);
begin
  if EventPhase <> gpPhaseNone then
    Exit;
  InitUIEvent(AType, ABubbles, ACancelable, AView, ADetail);
  FCtrlKey := ACtrlKey;
  FAltKey := AAltKey;
  FShiftKey := AShiftKey;
  FMetaKey := AMetaKey;
end;

end.

