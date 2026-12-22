{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

unit Gp.Js.Promise;

{$ALIGN 8}
{$MINENUMSIZE 4}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

interface

uses
  System.Classes,
  System.SyncObjs,
  Gp.EventLoop,
  Gp.Js.Functions,
  Gp.Js.GC,
  Gp.Js.Objects,
  Gp.Js.Value;

const
  GpJsPromiseUnitVersion = 1;

type
  // 45: ECMAScript promise (pending/fulfilled/rejected) with the
  // resolving machinery of ES2024 27.2 staged to this engine's
  // model: reactions run as microtask jobs on the heap's 13.c
  // event loop, handlers are called through TGpJsEvaluator, and
  // thenables are adopted by queuing a job that calls their
  // `then`. Species/subclass construction is staged (derived
  // promises keep the receiver's prototype).
  TGpJsPromiseState = (gpJsPromisePending, gpJsPromiseFulfilled,
    gpJsPromiseRejected);

  TGpJsPromise = class(TGpJsObject)
  strict private type
    // Kind 0 = then-reaction (capability settled from handler
    // result / pass-through), 1 = await-reaction (the async
    // frame of AwaitedPromise resumes). Raw pointers: the owning
    // heap pool (or the jobs' interface captures) keeps targets
    // alive, as with generator edges.
    TReaction = record
      Kind: Integer;
      OnFulfilled: TGpJsValue;
      OnRejected: TGpJsValue;
      Capability: TGpJsPromise;
      AwaitedPromise: TGpJsPromise;
    end;
  strict private
    FState: TGpJsPromiseState;
    FResult: TGpJsValue;
    FReactions: TArray<TReaction>;
    FResolveCalled: Boolean;
    FLoop: TGpEventLoop;
    FRooted: Boolean;
    // 45 async frame (set by AsyncInit; bodies run on a dedicated
    // thread started by the evaluator — the same resumable-
    // evaluator mechanism generators use, with the caller
    // returning after the first segment instead of blocking).
    FAsyncFunc: TGpJsFunction;
    FAsyncThis: TGpJsValue;
    FAsyncArgs: TArray<TGpJsValue>;
    FAsyncThread: TThread;
    FResumeEvent: TEvent;
    FSegmentEvent: TEvent;
    FAsyncDone: Boolean;
    FResumeMode: Integer; // 0 value, 1 throw (rejected await), 2 abort
    FResumeValue: TGpJsValue;
    [weak] FAsyncCallEnv: IGpJsGCObject;
    procedure AddReaction(const AReaction: TReaction);
    procedure QueueReaction(const AReaction: TReaction);
    procedure Settle(const AState: TGpJsPromiseState; const AValue: TGpJsValue);
    procedure FulfillDirect(const AValue: TGpJsValue);
    procedure RejectDirect(const AValue: TGpJsValue);
    procedure ResolveInternal(const AValue: TGpJsValue);
    procedure RootIfNeeded;
    procedure Unroot;
    procedure AsyncSignalDoneQuiet;
  public
    constructor CreateWithProto(const AProto: IGpJsObject = nil;
      const ALoop: TGpEventLoop = nil);
    destructor Destroy; override;
    // Guards of the constructor resolving functions: only the
    // first call of either has an effect.
    procedure ResolveValue(const AValue: TGpJsValue);
    procedure RejectValue(const AValue: TGpJsValue);
    // Promise.prototype.then core: returns the derived promise
    // (prototype AProto, normally this promise's own prototype).
    function ThenValue(const AOnFulfilled, AOnRejected: TGpJsValue;
      const AProto: IGpJsObject): TGpJsPromise;
    // await core: resume AAsyncPromise's frame when this settles.
    procedure AwaitValue(const AAsyncPromise: TGpJsPromise);
    // Async frame lifecycle (evaluator calls these; the body
    // thread additionally uses evaluator-private helpers).
    procedure AsyncInit(const AFunc: TGpJsFunction; const AThis: TGpJsValue;
      const AArgs: TArray<TGpJsValue>);
    procedure AsyncSetThread(const AThread: TThread);
    procedure AsyncSetCallEnv(const AEnv: IGpJsGCObject);
    // Called on the body thread at each await: signals the waiter
    // (first caller, or the resuming job) and parks until resumed.
    procedure AsyncSuspend(out AMode: Integer; out AValue: TGpJsValue);
    // Called on the job thread: resumes the frame and waits until
    // its next suspension or completion.
    procedure ResumeAsync(const ARejected: Boolean; const AValue: TGpJsValue);
    // First-segment wait for the initial caller.
    procedure AsyncWaitSegment;
    // Body thread completion: marks done, drops the frame root,
    // signals the current segment waiter.
    procedure AsyncSignalDone;
    function AsyncIsDone: Boolean;
    property AsyncFunc: TGpJsFunction read FAsyncFunc;
    property AsyncThis: TGpJsValue read FAsyncThis;
    property AsyncArgs: TArray<TGpJsValue> read FAsyncArgs;
    property State: TGpJsPromiseState read FState;
    property ResultValue: TGpJsValue read FResult;
    property Loop: TGpEventLoop read FLoop;
    procedure TraceGC(const ATracer: IGpJsGCTracer); override;
    procedure ClearGCEdges; override;
  end;

  // True (and APromise set) when AValue is a TGpJsPromise object.
  function GpJsTryPromise(const AValue: TGpJsValue;
    out APromise: TGpJsPromise): Boolean;
  // PromiseResolve for already-created promises: a fresh promise
  // (prototype AProto) resolved with AValue (thenable adoption
  // included). A TGpJsPromise input is adopted, not returned —
  // Promise.resolve's same-constructor shortcut lives in the
  // builtin, which knows the constructor.
  function GpJsPromiseResolveValue(const AValue: TGpJsValue;
    const AProto: IGpJsObject): TGpJsValue;
  // The heap loop for a new promise created in the current
  // execution (heap loop, else the GC unit's default loop).
  function GpJsPromiseLoop: TGpEventLoop;

implementation

uses
  System.SysUtils,
  Gp.Js.Evaluator;

type
  // One-shot guard shared by a thenable job's resolve/reject pair.
  // Held through the interface everywhere: typed as the raw class,
  // assignments would not AddRef and the resolver would leak.
  IGpJsPromiseResolver = interface
    ['{B45C0002-0001-4001-9001-000000000045}']
    function GetCalled: Boolean;
    procedure SetCalled(const AValue: Boolean);
    function GetTarget: TGpJsPromise;
    procedure SetTarget(const AValue: TGpJsPromise);
    property Called: Boolean read GetCalled write SetCalled;
    property Target: TGpJsPromise read GetTarget write SetTarget;
  end;

  TGpJsPromiseResolver = class(TInterfacedObject, IGpJsPromiseResolver)
  strict private
    FCalled: Boolean;
    FTarget: TGpJsPromise;
    function GetCalled: Boolean;
    procedure SetCalled(const AValue: Boolean);
    function GetTarget: TGpJsPromise;
    procedure SetTarget(const AValue: TGpJsPromise);
  public
    property Called: Boolean read GetCalled write SetCalled;
    property Target: TGpJsPromise read GetTarget write SetTarget;
  end;

function TGpJsPromiseResolver.GetCalled: Boolean;
begin
  Result := FCalled;
end;

procedure TGpJsPromiseResolver.SetCalled(const AValue: Boolean);
begin
  FCalled := AValue;
end;

function TGpJsPromiseResolver.GetTarget: TGpJsPromise;
begin
  Result := FTarget;
end;

procedure TGpJsPromiseResolver.SetTarget(const AValue: TGpJsPromise);
begin
  FTarget := AValue;
end;

function GpJsPromiseLoop: TGpEventLoop;
begin
  Result := GpJsCurrentEventLoop;
end;

constructor TGpJsPromise.CreateWithProto(const AProto: IGpJsObject;
  const ALoop: TGpEventLoop);
begin
  inherited Create;
  FState := gpJsPromisePending;
  FResult := TGpJsValue.MakeUndefined;
  if ALoop <> nil then
    FLoop := ALoop
  else if GCHeap <> nil then
    FLoop := GCHeap.EventLoop
  else
    FLoop := GpJsCurrentEventLoop;
  FAsyncThis := TGpJsValue.MakeUndefined;
  FResumeValue := TGpJsValue.MakeUndefined;
  if AProto <> nil then
    TrySetPrototype(AProto);
end;

destructor TGpJsPromise.Destroy;
begin
  // Join a suspended body thread while our events are still alive
  // (ClearGCEdges normally already shut it down).
  AsyncSignalDoneQuiet;
  inherited Destroy;
end;

procedure TGpJsPromise.RootIfNeeded;
var
  H: TGpJsGCHeap;
begin
  if FRooted then
    Exit;
  H := GCHeap;
  if H = nil then
    H := GpJsCurrentGCHeap;
  if H <> nil then
  begin
    H.AddRoot(Self);
    FRooted := True;
  end;
end;

procedure TGpJsPromise.Unroot;
var
  H: TGpJsGCHeap;
begin
  if not FRooted then
    Exit;
  FRooted := False;
  H := GCHeap;
  if H = nil then
    H := GpJsCurrentGCHeap;
  if H <> nil then
    H.RemoveRoot(Self);
end;

function GpJsTryPromise(const AValue: TGpJsValue;
  out APromise: TGpJsPromise): Boolean;
begin
  APromise := nil;
  Result := AValue.IsObject and (AValue.ObjectValue is TGpJsPromise);
  if Result then
    APromise := TGpJsPromise(AValue.ObjectValue);
end;

function GpJsPromiseResolveValue(const AValue: TGpJsValue;
  const AProto: IGpJsObject): TGpJsValue;
var
  P: TGpJsPromise;
begin
  P := TGpJsPromise.CreateWithProto(AProto);
  P.ResolveValue(AValue);
  Result := TGpJsValue.MakeObject(P);
end;

procedure TGpJsPromise.FulfillDirect(const AValue: TGpJsValue);
begin
  Settle(gpJsPromiseFulfilled, AValue);
end;

procedure TGpJsPromise.RejectDirect(const AValue: TGpJsValue);
begin
  Settle(gpJsPromiseRejected, AValue);
end;

procedure TGpJsPromise.Settle(const AState: TGpJsPromiseState;
  const AValue: TGpJsValue);
var
  Snapshot: TArray<TReaction>;
  R: TReaction;
begin
  if FState <> gpJsPromisePending then
    Exit;
  FState := AState;
  FResult := AValue;
  Snapshot := FReactions;
  FReactions := nil;
  Unroot;
  for R in Snapshot do
    QueueReaction(R);
end;

procedure TGpJsPromise.AddReaction(const AReaction: TReaction);
begin
  if FState = gpJsPromisePending then
  begin
    RootIfNeeded;
    SetLength(FReactions, Length(FReactions) + 1);
    FReactions[High(FReactions)] := AReaction;
  end
  else
    QueueReaction(AReaction);
end;

procedure TGpJsPromise.QueueReaction(const AReaction: TReaction);
var
  R: TReaction;
  CapVal, AwaitVal: TGpJsValue;
  St: TGpJsPromiseState;
  Res: TGpJsValue;
  Job: TGpEventLoop.TTask;
begin
  R := AReaction;
  St := FState;
  Res := FResult;
  CapVal := TGpJsValue.MakeUndefined;
  AwaitVal := TGpJsValue.MakeUndefined;
  if R.Capability <> nil then
    CapVal := TGpJsValue.MakeObject(R.Capability);
  if R.AwaitedPromise <> nil then
    AwaitVal := TGpJsValue.MakeObject(R.AwaitedPromise);
  Job := procedure
  var
    Cap: TGpJsPromise;
    Handler, CallRes: TGpJsValue;
    PrevHeap: TGpJsGCHeap;
    CapHeap: TGpJsGCHeap;
  begin
    PrevHeap := nil;
    CapHeap := nil;
    if R.Capability <> nil then
      CapHeap := R.Capability.GCHeap;
    if CapHeap = nil then
      CapHeap := GpJsCurrentGCHeap;
    PrevHeap := GpJsPushGCHeap(CapHeap);
    try
      if R.Kind = 1 then
      begin
        // await reaction: resume the async frame (the captured
        // value keeps the frame's promise alive until it runs).
        if R.AwaitedPromise <> nil then
          R.AwaitedPromise.ResumeAsync(St = gpJsPromiseRejected, Res);
      end
      else
      begin
        Cap := R.Capability;
        if Cap <> nil then
        begin
          if St = gpJsPromiseFulfilled then
            Handler := R.OnFulfilled
          else
            Handler := R.OnRejected;
          if TGpJsEvaluator.CallValue(Handler, TGpJsValue.MakeUndefined,
            TArray<TGpJsValue>.Create(Res), CallRes) then
            Cap.ResolveInternal(CallRes)
          else if Handler.IsObject and
            (Handler.ObjectValue is TGpJsFunction) then
          begin
            var Reason: TGpJsValue;
            if GpJsTakePendingThrow(Reason) then
              Cap.RejectDirect(Reason)
            else
            begin
              var TE: TGpJsValue;
              if GpJsMakeTypeErrorValue('Promise handler threw', TE) then
                Cap.RejectDirect(TE)
              else
                Cap.RejectDirect(Res);
            end;
          end
          else if St = gpJsPromiseFulfilled then
            Cap.FulfillDirect(Res) // non-callable handler: pass through
          else
            Cap.RejectDirect(Res);
        end;
      end;
    finally
      GpJsPopGCHeap(PrevHeap);
      // The captured values above keep Cap/Awaited alive for the
      // job's duration; silence unused-capture warnings by using
      // them in the closure's own scope.
      if CapVal.IsUndefined and AwaitVal.IsUndefined then
      begin
      end;
    end;
  end;
  FLoop.QueueMicrotask(Job);
end;

procedure TGpJsPromise.ResolveValue(const AValue: TGpJsValue);
begin
  if FResolveCalled then
    Exit;
  FResolveCalled := True;
  ResolveInternal(AValue);
end;

procedure TGpJsPromise.RejectValue(const AValue: TGpJsValue);
begin
  if FResolveCalled then
    Exit;
  FResolveCalled := True;
  RejectDirect(AValue);
end;

procedure TGpJsPromise.ResolveInternal(const AValue: TGpJsValue);
var
  Other: TGpJsPromise;
  Obj: IGpJsObject;
  ThenVal: TGpJsValue;
  ThenFunc: TGpJsFunction;
  SelfVal: TGpJsValue;
begin
  if FState <> gpJsPromisePending then
    Exit;
  if GpJsTryPromise(AValue, Other) then
  begin
    if Other = Self then
    begin
      var TE: TGpJsValue;
      if GpJsMakeTypeErrorValue('A promise cannot resolve to itself', TE) then
        RejectDirect(TE)
      else
        RejectDirect(TGpJsValue.MakeString('A promise cannot resolve to itself'));
      Exit;
    end;
    // Adoption: an identity then-reaction on the other promise
    // settles this one in a job, fulfilled or already settled.
    var R: TReaction;
      R := Default(TReaction);
    R.Kind := 0;
    R.OnFulfilled := TGpJsValue.MakeUndefined;
    R.OnRejected := TGpJsValue.MakeUndefined;
    R.Capability := Self;
    R.AwaitedPromise := nil;
    Other.AddReaction(R);
    Exit;
  end;
  if AValue.IsObject and Supports(AValue.ObjectValue, IGpJsObject, Obj) then
  begin
    if not Obj.TryGet('then', ThenVal) then
    begin
      var Rejected: TGpJsValue;
      if GpJsTakePendingThrow(Rejected) then
        RejectDirect(Rejected)
      else
        FulfillDirect(AValue);
      Exit;
    end;
    if not (ThenVal.IsObject and
      Supports(ThenVal.ObjectValue, IGpJsThisIsFunction)) then
    begin
      FulfillDirect(AValue);
      Exit;
    end;
    ThenFunc := TGpJsFunction(ThenVal.ObjectValue);
    SelfVal := TGpJsValue.MakeObject(Self);
    var Tok: IGpJsPromiseResolver := TGpJsPromiseResolver.Create;
    Tok.Target := Self;
    var ThisVal: TGpJsValue := AValue;
    var Job: TGpEventLoop.TTask := procedure
    var
      ResolveFn, RejectFn: TGpJsNativeFunction;
      Dummy: TGpJsValue;
      PrevHeap: TGpJsGCHeap;
    begin
      PrevHeap := GpJsPushGCHeap(Self.GCHeap);
      try
        ResolveFn := TGpJsNativeFunction.Create('resolve',
          function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
            out AResult: TGpJsValue): Boolean
          begin
            AResult := TGpJsValue.MakeUndefined;
            Result := True;
            if Tok.Called then
              Exit;
            Tok.Called := True;
            var V: TGpJsValue := TGpJsValue.MakeUndefined;
            if Length(AArgs) > 0 then
              V := AArgs[0];
            Tok.Target.ResolveInternal(V);
          end, 1);
        RejectFn := TGpJsNativeFunction.Create('reject',
          function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
            out AResult: TGpJsValue): Boolean
          begin
            AResult := TGpJsValue.MakeUndefined;
            Result := True;
            if Tok.Called then
              Exit;
            Tok.Called := True;
            var V: TGpJsValue := TGpJsValue.MakeUndefined;
            if Length(AArgs) > 0 then
              V := AArgs[0];
            Tok.Target.RejectDirect(V);
          end, 1);
        if not TGpJsEvaluator.CallFunction(ThenFunc, ThisVal,
          TArray<TGpJsValue>.Create(TGpJsValue.MakeObject(ResolveFn),
            TGpJsValue.MakeObject(RejectFn)), Dummy) then
        begin
          var Reason: TGpJsValue;
          if not Tok.Called then
          begin
            Tok.Called := True;
            if GpJsTakePendingThrow(Reason) then
              Tok.Target.RejectDirect(Reason)
            else
            begin
              var TE2: TGpJsValue;
              if GpJsMakeTypeErrorValue('Thenable threw', TE2) then
                Tok.Target.RejectDirect(TE2);
            end;
          end;
        end;
      finally
        GpJsPopGCHeap(PrevHeap);
      end;
    end;
    FLoop.QueueMicrotask(Job);
    Exit;
  end;
  FulfillDirect(AValue);
end;

function TGpJsPromise.ThenValue(const AOnFulfilled, AOnRejected: TGpJsValue;
  const AProto: IGpJsObject): TGpJsPromise;
var
  Cap: TGpJsPromise;
  R: TReaction;
begin
  R := Default(TReaction);
  Cap := TGpJsPromise.CreateWithProto(AProto, FLoop);
  R.Kind := 0;
  R.OnFulfilled := AOnFulfilled;
  R.OnRejected := AOnRejected;
  R.Capability := Cap;
  R.AwaitedPromise := nil;
  AddReaction(R);
  Result := Cap;
end;

procedure TGpJsPromise.AwaitValue(const AAsyncPromise: TGpJsPromise);
var
  R: TReaction;
begin
  R := Default(TReaction);
  R.Kind := 1;
  R.OnFulfilled := TGpJsValue.MakeUndefined;
  R.OnRejected := TGpJsValue.MakeUndefined;
  R.Capability := nil;
  R.AwaitedPromise := AAsyncPromise;
  AddReaction(R);
end;

// ---- async frame ----

procedure TGpJsPromise.AsyncInit(const AFunc: TGpJsFunction;
  const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>);
begin
  FAsyncFunc := AFunc;
  FAsyncThis := AThis;
  FAsyncArgs := AArgs;
  FAsyncDone := False;
  FResumeMode := 0;
  FResumeValue := TGpJsValue.MakeUndefined;
  FResumeEvent := TEvent.Create(nil, False, False, '');
  FSegmentEvent := TEvent.Create(nil, False, False, '');
  RootIfNeeded;
end;

procedure TGpJsPromise.AsyncSetThread(const AThread: TThread);
begin
  FAsyncThread := AThread;
end;

procedure TGpJsPromise.AsyncSetCallEnv(const AEnv: IGpJsGCObject);
begin
  FAsyncCallEnv := AEnv;
end;

function TGpJsPromise.AsyncIsDone: Boolean;
begin
  Result := FAsyncDone;
end;

procedure TGpJsPromise.AsyncSuspend(out AMode: Integer;
  out AValue: TGpJsValue);
begin
  FSegmentEvent.SetEvent;
  FResumeEvent.WaitFor(INFINITE);
  AMode := FResumeMode;
  AValue := FResumeValue;
end;

procedure TGpJsPromise.ResumeAsync(const ARejected: Boolean;
  const AValue: TGpJsValue);
begin
  if FAsyncDone or (FResumeEvent = nil) then
    Exit;
  if ARejected then
    FResumeMode := 1
  else
    FResumeMode := 0;
  FResumeValue := AValue;
  FResumeEvent.SetEvent;
  FSegmentEvent.WaitFor(INFINITE);
end;

procedure TGpJsPromise.AsyncWaitSegment;
begin
  FSegmentEvent.WaitFor(INFINITE);
end;

procedure TGpJsPromise.AsyncSignalDone;
begin
  if FAsyncDone then
    Exit;
  FAsyncDone := True;
  Unroot;
  if FSegmentEvent <> nil then
    FSegmentEvent.SetEvent;
end;

procedure TGpJsPromise.AsyncSignalDoneQuiet;
begin
  // Destructor path: join the body thread (aborting at its current
  // await) before the events below are freed by ClearGCEdges-less
  // teardown. AsyncSignalDone is safe to call repeatedly.
  if FAsyncThread <> nil then
  begin
    while not FAsyncDone do
    begin
      FResumeMode := 2;
      FResumeValue := TGpJsValue.MakeUndefined;
      if FResumeEvent <> nil then
        FResumeEvent.SetEvent;
      if FSegmentEvent <> nil then
        FSegmentEvent.WaitFor(INFINITE)
      else
        Break;
    end;
    FAsyncThread.WaitFor;
    FAsyncThread.Free;
    FAsyncThread := nil;
  end;
end;

procedure TGpJsPromise.TraceGC(const ATracer: IGpJsGCTracer);
var
  R: TReaction;
  Arg: TGpJsValue;
begin
  inherited TraceGC(ATracer);
  ATracer.VisitValue(FResult);
  for R in FReactions do
  begin
    ATracer.VisitValue(R.OnFulfilled);
    ATracer.VisitValue(R.OnRejected);
    if R.Capability <> nil then
      ATracer.VisitObject(R.Capability);
    if R.AwaitedPromise <> nil then
      ATracer.VisitObject(R.AwaitedPromise);
  end;
  if FAsyncFunc <> nil then
    ATracer.VisitObject(FAsyncFunc);
  ATracer.VisitValue(FAsyncThis);
  for Arg in FAsyncArgs do
    ATracer.VisitValue(Arg);
  ATracer.VisitValue(FResumeValue);
  if FAsyncCallEnv <> nil then
    ATracer.VisitObject(FAsyncCallEnv);
end;

procedure TGpJsPromise.ClearGCEdges;
begin
  inherited ClearGCEdges;
  AsyncSignalDoneQuiet;
  Unroot;
  FReactions := nil;
  FResult := TGpJsValue.MakeUndefined;
  FState := gpJsPromisePending;
  FAsyncFunc := nil;
  FAsyncThis := TGpJsValue.MakeUndefined;
  FAsyncArgs := nil;
  FResumeValue := TGpJsValue.MakeUndefined;
  FAsyncCallEnv := nil;
  FResumeEvent.Free;
  FResumeEvent := nil;
  FSegmentEvent.Free;
  FSegmentEvent := nil;
end;

end.
