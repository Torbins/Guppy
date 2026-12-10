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
// One listener per (type,capture); re-add ignored. Staged: no `composedPath`,
// no shadow DOM, no `relatedTarget`, no `eventPhase` for non-DOM targets,
// `passive` enforced (passive listener `preventDefault` is ignored).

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
    FPath: TArray<TObject>;
    FTimeStamp: UInt64;
  public
    constructor Create(const AType: string; const ABubbles: Boolean = False; const ACancelable: Boolean = False; const AComposed: Boolean = False);
    procedure PreventDefault;
    procedure StopPropagation;
    procedure StopImmediatePropagation;
    // reset for redispatch
    procedure Reset(const ANewTarget: TObject);
    function ComposedPath: TArray<TObject>; // target -> ancestors (staged; no shadow composed retargeting)
    property &Type: string read FType;
    property Target: TObject read FTarget;
    property CurrentTarget: TObject read FCurrentTarget;
    property EventPhase: TGpEventPhase read FEventPhase;
    property Bubbles: Boolean read FBubbles;
    property Cancelable: Boolean read FCancelable;
    property Composed: Boolean read FComposed;
    property DefaultPrevented: Boolean read FDefaultPrevented;
    property TimeStamp: UInt64 read FTimeStamp;
  end;

  TGpCustomEvent = class(TGpEvent)
  private
    FDetail: TObject; // non-owning
  public
    constructor Create(const AType: string; const ADetail: TObject = nil; const ABubbles: Boolean = False; const ACancelable: Boolean = False);
    property Detail: TObject read FDetail;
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
    property ParentTarget: TGpEventTarget read GetParentTarget;
    { TGpTree: event targets are leaf nodes (no children). }
    function GetParent: TGpTree; override;
    procedure SetParent(const AParent: TGpTree); override;
    function GetChildCount: Integer; override;
    function GetChild(Index: Integer): TGpTree; override;
  end;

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

constructor TGpEvent.Create(const AType: string; const ABubbles, ACancelable, AComposed: Boolean);
begin
  inherited Create;
  FType := AType;
  FBubbles := ABubbles;
  FCancelable := ACancelable;
  FComposed := AComposed;
  FEventPhase := gpPhaseNone;
  FDefaultPrevented := False;
  FPropagationStopped := False;
  FImmediatePropagationStopped := False;
  FInPassive := False;
  FTimeStamp := UInt64(TThread.GetTickCount64);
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

// ---------- TGpEventTarget ----------

destructor TGpEventTarget.Destroy;
begin
  RemoveAllEventListeners;
  inherited Destroy;
end;

{ TGpTree: event targets are leaf nodes (no children). }
function TGpEventTarget.GetParent: TGpTree;
begin
  Result := nil;
end;

procedure TGpEventTarget.SetParent(const AParent: TGpTree);
begin
  { no-op: event targets are not parented }
end;

function TGpEventTarget.GetChildCount: Integer;
begin
  Result := 0;
end;

function TGpEventTarget.GetChild(Index: Integer): TGpTree;
begin
  Result := nil;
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
    if (FListeners[I].EType = AType) and FListeners[I].Capture = ACapture then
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
  // build ancestor path (excluding self)
  Path := nil;
  P := ParentEventTarget;
  while P <> nil do
  begin
    SetLength(Path, Length(Path) + 1);
    Path[High(Path)] := P;
    P := P.ParentEventTarget;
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
  AEvent.FEventPhase := gpPhaseNone;
  AEvent.FCurrentTarget := nil;
  Result := not (AEvent.FCancelable and AEvent.FDefaultPrevented);
end;

end.

