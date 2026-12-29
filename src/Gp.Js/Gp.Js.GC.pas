{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

unit Gp.Js.GC;

{$ALIGN 8}
{$MINENUMSIZE 4}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

interface

uses
  System.Generics.Collections,
  System.SyncObjs,
  Gp.EventLoop,
  Gp.Js.Value;

const
  GpJsGCUnitVersion = 1;

type
  TGpJsGCHeap = class;

  IGpJsGCObject = interface;

  // Tracer handed to TraceGC implementations during marking. Visit
  // calls only record reachability; implementations must not mutate
  // the object graph beyond that.
  IGpJsGCTracer = interface
    ['{C44C0001-0001-4001-9001-000000000001}']
    procedure VisitValue(const AValue: TGpJsValue);
    procedure VisitObject(const AObj: IGpJsGCObject);
  end;

  // A GC-managed object. The heap pool holds one interface reference
  // per registered object; ClearGCEdges is called by the sweep on
  // unreachable objects and must release every outgoing GC reference
  // (property values, raw prototype/scope edges) without running JS.
  IGpJsGCObject = interface
    ['{C44C0002-0001-4001-9001-000000000001}']
    function GCSelf: TObject;
    procedure TraceGC(const ATracer: IGpJsGCTracer);
    procedure ClearGCEdges;
    // 44.c.2: the heap that registered this object (nil if none);
    // set by TGpJsGCHeap.Register, used by write barriers.
    function GCHeap: TGpJsGCHeap;
    procedure GCSetHeap(const AHeap: TGpJsGCHeap);
  end;

  // One heap per realm (ADR-0008). 44.c.2 adds generations: records
  // start young, survivors of a minor GC are promoted to the common
  // old pool, and old->young stores recorded through the barrier
  // free functions land in the remembered set that minor GC traces
  // as extra roots. Collection is limited to audited evaluator safe
  // points and manual calls between executions: a live stack value
  // must be pinned before the collector can run.
  TGpJsGCHeap = class
  private
    type
      TGpJsGCRecord = record
        Obj: IGpJsGCObject;
        SelfPtr: TObject;
        Generation: Integer; // 0 young, 1 old
        PoolId: Integer;     // reserved for per-job pools (44.c.4)
      end;
  private
    FRecords: TList<TGpJsGCRecord>;
    FIndex: TDictionary<TObject, Integer>;
    FRoots: TList<IGpJsGCObject>;
    FRootSet: TDictionary<TObject, Boolean>;
    FRootCounts: TDictionary<TObject, Integer>; // 44.c.3: refcounted roots
    FRemembered: TList<IGpJsGCObject>;
    FRememberedSet: TDictionary<TObject, Boolean>;
    FLock: TCriticalSection;
    // 45: this heap's job/timer loop (13.c), created lazily by the
    // EventLoop getter and freed with the heap. One loop per heap
    // is one loop per realm (realms own one heap).
    FEventLoop: TGpEventLoop;
    // Cooperative execution deadline (evaluator timeout): tick
    // count (GetTickCount64) at which evaluator checks start
    // failing; 0 = no deadline. Sticky once expired until the
    // host sets a new deadline or clears it. Written by the host
    // between executions; read by the executing thread(s) of this
    // heap (JS hand-off between main/generator/async threads
    // synchronizes through events).
    FExecutionDeadline: Int64;
    FExecutionTimedOut: Boolean;
    FYoungCount: Integer;
    FOldCount: Integer;
    FYoungThreshold: Integer;
    FOldThreshold: Integer;
    FLastMajorSurvivors: Integer;
    FUntracedFrames: Integer;
    procedure RebuildIndex;
    procedure ClearRemembered;
    function CollectInternal(const AMinor: Boolean): Integer;
    function NeedsMajorCollection: Boolean; inline;
    function GetYoungCount: Integer;
    function GetOldCount: Integer;
    function GetEventLoop: TGpEventLoop;
  public
    constructor Create;
    destructor Destroy; override;
    // Idempotent; returns False when already registered.
    function Register(const AObj: IGpJsGCObject): Boolean;
    // AObj must be alive: lookup hashes through the instance, so
    // querying with a pointer to a reclaimed object is unsafe.
    function IsRegistered(const AObj: TObject): Boolean;
    // 0 young, 1 old, -1 not registered (AObj must be alive, as above).
    function GenerationOf(const AObj: TObject): Integer;
    function IsOld(const AObj: TObject): Boolean;
    procedure AddRoot(const AObj: IGpJsGCObject);
    procedure RemoveRoot(const AObj: IGpJsGCObject);
    // Write-barrier sink: remembers ASource when an old->young store
    // is detected. Called through GpJsGCBarrierValue/BarrierObject.
    procedure NotifyStore(const ASource, ATarget: IGpJsGCObject);
    // Stop-the-world collections; call only between JS executions.
    // CollectYoung reclaims unreachable young records and promotes
    // surviving young records to old. CollectAll additionally does
    // that for the old generation (all survivors become old).
    function CollectYoung: Integer;
    function CollectAll: Integer;
    // Threshold check used at evaluator safe points: minor GC
    // over the young threshold, major GC over the old threshold.
    function CollectIfNeeded: Integer;
    // Defer automatic GC while a worker has untraced stack values.
    procedure EnterUntracedFrame;
    procedure LeaveUntracedFrame;
    // Cooperative execution deadline: SetExecutionDeadline arms it
    // (and clears any sticky timeout), 0 disarms. ExecutionExpired
    // is the evaluator's per-node check: once the tick is reached
    // it latches ExecutionTimedOut and stays true until re-armed
    // or cleared, so expiry unwinds past JS catch handlers.
    procedure SetExecutionDeadline(const ADeadlineTick: Int64);
    procedure ClearExecutionDeadline;
    function ExecutionExpired: Boolean;
    property ExecutionDeadline: Int64 read FExecutionDeadline;
    property ExecutionTimedOut: Boolean read FExecutionTimedOut;
    function GetRegisteredCount: Integer;
    function GetRootCount: Integer;
    property RegisteredCount: Integer read GetRegisteredCount;
    // Live root entries (diagnostic; balanced push/pop returns to
    // the permanent global roots).
    property RootCount: Integer read GetRootCount;
    property YoungCount: Integer read GetYoungCount;
    property OldCount: Integer read GetOldCount;
    property YoungThreshold: Integer read FYoungThreshold write FYoungThreshold;
    property OldThreshold: Integer read FOldThreshold write FOldThreshold;
    // 45: job/timer loop for this heap's realm (lazily created).
    property EventLoop: TGpEventLoop read GetEventLoop;
  end;

  // The heap constructors register into (threadvar, set by evaluator
  // entry points and generator threads; nil = legacy refcount-only).
  function GpJsCurrentGCHeap: TGpJsGCHeap;
  function GpJsPushGCHeap(const AHeap: TGpJsGCHeap): TGpJsGCHeap;
  procedure GpJsPopGCHeap(const APrev: TGpJsGCHeap);
  function GpJsTryRegisterCurrent(const AObj: IGpJsGCObject): Boolean;

  // 44.c.2 write barriers for the choke-point stores (property
  // define/set, scope bind/assign, prototype set, function links):
  // remembers the source when it is old and the stored value is a
  // young registered object. No-ops for unregistered/legacy objects.
  procedure GpJsGCBarrierValue(const ASource: IGpJsGCObject; const AValue: TGpJsValue);
  procedure GpJsGCBarrierObject(const ASource, ATarget: IGpJsGCObject);

  // 45: loop for heap-less executions (no current heap): one shared
  // lazily created loop, freed at unit finalization. Heap-bound
  // work uses Heap.EventLoop instead.
  function GpJsDefaultEventLoop: TGpEventLoop;
  // Current heap's loop, or the default loop when heap-less.
  function GpJsCurrentEventLoop: TGpEventLoop;

implementation

uses
  Winapi.Windows,
  System.SysUtils;

threadvar
  GCurrentGCHeap: TGpJsGCHeap;

var
  GDefaultEventLoop: TGpEventLoop;

function GpJsDefaultEventLoop: TGpEventLoop;
begin
  if GDefaultEventLoop = nil then
    GDefaultEventLoop := TGpEventLoop.Create;
  Result := GDefaultEventLoop;
end;

function GpJsCurrentEventLoop: TGpEventLoop;
begin
  if GCurrentGCHeap <> nil then
    Result := GCurrentGCHeap.EventLoop
  else
    Result := GpJsDefaultEventLoop;
end;

type
  // Manual single-owner lifetime (created and Freed by CollectInternal
  // only): TNoRefCountObject, since _AddRef/_Release are no-ops here.
  TGpJsGCMarker = class(TNoRefCountObject, IGpJsGCTracer)
  private
    FHeap: TGpJsGCHeap;
    FMinor: Boolean;
    FSeen: TDictionary<TObject, Boolean>;
    FForce: TDictionary<TObject, Boolean>;
    FStack: TList<IGpJsGCObject>;
  public
    constructor Create(const AHeap: TGpJsGCHeap; const AMinor: Boolean);
    destructor Destroy; override;
    procedure VisitValue(const AValue: TGpJsValue);
    procedure VisitObject(const AObj: IGpJsGCObject);
    procedure ForceObject(const AObj: IGpJsGCObject);
    procedure Drain;
    function IsSeen(const AObj: TObject): Boolean;
  end;

{ TGpJsGCHeap }

constructor TGpJsGCHeap.Create;
begin
  inherited Create;
  FRecords := TList<TGpJsGCRecord>.Create;
  FIndex := TDictionary<TObject, Integer>.Create;
  FRoots := TList<IGpJsGCObject>.Create;
  FRootSet := TDictionary<TObject, Boolean>.Create;
  FRootCounts := TDictionary<TObject, Integer>.Create;
  FRemembered := TList<IGpJsGCObject>.Create;
  FRememberedSet := TDictionary<TObject, Boolean>.Create;
  FLock := TCriticalSection.Create;
  FYoungThreshold := 16384;
  FOldThreshold := 65536;
end;

destructor TGpJsGCHeap.Destroy;
var
  I: Integer;
begin
  // Clear edges while the heap is still fully alive: generator
  // records join their threads here (their epilogues pop roots and
  // may allocate through this heap), so no record destructor may
  // touch the heap after its lists are freed.
  for I := 0 to FRecords.Count - 1 do
    FRecords[I].Obj.ClearGCEdges;
  // Edge clearing joins suspended async threads (45), which may
  // queue jobs on this loop; free it only after every edge is gone.
  FEventLoop.Free;
  FEventLoop := nil;
  FRecords.Free;
  FIndex.Free;
  FRoots.Free;
  FRootSet.Free;
  FRootCounts.Free;
  FRemembered.Free;
  FRememberedSet.Free;
  FLock.Free;
  inherited Destroy;
end;

procedure TGpJsGCHeap.RebuildIndex;
var
  I: Integer;
begin
  FIndex.Clear;
  for I := 0 to FRecords.Count - 1 do
    FIndex.Add(FRecords[I].SelfPtr, I);
end;

function TGpJsGCHeap.Register(const AObj: IGpJsGCObject): Boolean;
var
  Rec: TGpJsGCRecord;
begin
  Rec := Default(TGpJsGCRecord);
  Result := False;
  if AObj = nil then
    Exit;
  FLock.Enter;
  try
    if FIndex.ContainsKey(AObj.GCSelf) then
      Exit;
    Rec.Obj := AObj;
    Rec.SelfPtr := AObj.GCSelf;
    Rec.Generation := 0;
    Rec.PoolId := 0;
    FIndex.Add(Rec.SelfPtr, FRecords.Count);
    FRecords.Add(Rec);
    Inc(FYoungCount);
    AObj.GCSetHeap(Self);
    Result := True;
  finally
    FLock.Leave;
  end;
end;

function TGpJsGCHeap.IsRegistered(const AObj: TObject): Boolean;
begin
  Result := (AObj <> nil) and FIndex.ContainsKey(AObj);
end;

function TGpJsGCHeap.GenerationOf(const AObj: TObject): Integer;
var
  Idx: Integer;
begin
  Result := -1;
  if (AObj <> nil) and FIndex.TryGetValue(AObj, Idx) then
    Result := FRecords[Idx].Generation;
end;

function TGpJsGCHeap.IsOld(const AObj: TObject): Boolean;
begin
  Result := GenerationOf(AObj) = 1;
end;

// Roots are refcounted (44.c.3 frame push/pop): nested pushes of
// the same object need matching pops before it stops being a root.
procedure TGpJsGCHeap.AddRoot(const AObj: IGpJsGCObject);
var
  Key: TObject;
  Count: Integer;
begin
  if AObj = nil then
    Exit;
  Key := AObj.GCSelf;
  FLock.Enter;
  try
    if FRootCounts.TryGetValue(Key, Count) then
    begin
      FRootCounts[Key] := Count + 1;
      Exit;
    end;
    FRootCounts.Add(Key, 1);
    FRootSet.Add(Key, True);
    FRoots.Add(AObj);
  finally
    FLock.Leave;
  end;
end;

procedure TGpJsGCHeap.RemoveRoot(const AObj: IGpJsGCObject);
var
  I: Integer;
  Key: TObject;
  Count: Integer;
begin
  if AObj = nil then
    Exit;
  Key := AObj.GCSelf;
  FLock.Enter;
  try
    if not FRootCounts.TryGetValue(Key, Count) then
      Exit;
    if Count > 1 then
    begin
      FRootCounts[Key] := Count - 1;
      Exit;
    end;
    FRootCounts.Remove(Key);
    FRootSet.Remove(Key);
    for I := 0 to FRoots.Count - 1 do
      if FRoots[I].GCSelf = Key then
      begin
        FRoots.Delete(I);
        Break;
      end;
  finally
    FLock.Leave;
  end;
end;

procedure TGpJsGCHeap.NotifyStore(const ASource, ATarget: IGpJsGCObject);
var
  SIdx, TIdx: Integer;
  Key: TObject;
begin
  if (ASource = nil) or (ATarget = nil) then
    Exit;
  FLock.Enter;
  try
    if (not FIndex.TryGetValue(ASource.GCSelf, SIdx)) or
      (not FIndex.TryGetValue(ATarget.GCSelf, TIdx)) then
      Exit;
    if (FRecords[SIdx].Generation <> 1) or (FRecords[TIdx].Generation <> 0) then
      Exit;
    Key := ASource.GCSelf;
    if FRememberedSet.ContainsKey(Key) then
      Exit;
    FRememberedSet.Add(Key, True);
    FRemembered.Add(ASource);
  finally
    FLock.Leave;
  end;
end;

procedure TGpJsGCHeap.ClearRemembered;
begin
  FLock.Enter;
  try
    FRemembered.Clear;
    FRememberedSet.Clear;
  finally
    FLock.Leave;
  end;
end;

function TGpJsGCHeap.GetRootCount: Integer;
begin
  Result := FRoots.Count;
end;

function TGpJsGCHeap.GetRegisteredCount: Integer;
begin
  Result := FRecords.Count;
end;

function TGpJsGCHeap.GetEventLoop: TGpEventLoop;
begin
  if FEventLoop = nil then
    FEventLoop := TGpEventLoop.Create;
  Result := FEventLoop;
end;

function TGpJsGCHeap.GetYoungCount: Integer;
begin
  Result := FYoungCount;
end;

function TGpJsGCHeap.GetOldCount: Integer;
begin
  Result := FOldCount;
end;

function TGpJsGCHeap.CollectYoung: Integer;
begin
  Result := CollectInternal(True);
end;

function TGpJsGCHeap.CollectAll: Integer;
begin
  Result := CollectInternal(False);
  FLastMajorSurvivors := FOldCount;
end;

function TGpJsGCHeap.NeedsMajorCollection: Boolean;
begin
  // If the live old generation already exceeds the threshold, require
  // growth before rescanning it at another interpreter safe point.
  Result := (FOldCount > FOldThreshold) and
    (FOldCount - FLastMajorSurvivors > FLastMajorSurvivors div 2);
end;

function TGpJsGCHeap.CollectIfNeeded: Integer;
begin
  Result := 0;
  if ((FYoungCount <= FYoungThreshold) and not NeedsMajorCollection) or
    (TInterlocked.CompareExchange(FUntracedFrames, 0, 0) <> 0) then
    Exit;
  if FYoungCount > FYoungThreshold then
    Result := CollectYoung;
  if NeedsMajorCollection then
    Inc(Result, CollectAll);
end;

procedure TGpJsGCHeap.EnterUntracedFrame;
begin
  TInterlocked.Increment(FUntracedFrames);
end;

procedure TGpJsGCHeap.LeaveUntracedFrame;
begin
  TInterlocked.Decrement(FUntracedFrames);
end;

procedure TGpJsGCHeap.SetExecutionDeadline(const ADeadlineTick: Int64);
begin
  FExecutionDeadline := ADeadlineTick;
  FExecutionTimedOut := False;
end;

procedure TGpJsGCHeap.ClearExecutionDeadline;
begin
  SetExecutionDeadline(0);
end;

function TGpJsGCHeap.ExecutionExpired: Boolean;
begin
  Result := FExecutionTimedOut;
  if Result then
    Exit;
  if FExecutionDeadline = 0 then
    Exit;
  if GetTickCount64 >= UInt64(FExecutionDeadline) then
  begin
    FExecutionTimedOut := True;
    Result := True;
  end;
end;

function TGpJsGCHeap.CollectInternal(const AMinor: Boolean): Integer;
var
  Marker: TGpJsGCMarker;
  Kept, Doomed: TList<TGpJsGCRecord>;
  I: Integer;
  Rec: TGpJsGCRecord;
  Seen: Boolean;
begin
  Marker := TGpJsGCMarker.Create(Self, AMinor);
  try
    for I := 0 to FRoots.Count - 1 do
      Marker.ForceObject(FRoots[I]);
    if AMinor then
      for I := 0 to FRemembered.Count - 1 do
        Marker.ForceObject(FRemembered[I]);
    Marker.Drain;
    Kept := TList<TGpJsGCRecord>.Create;
    Doomed := TList<TGpJsGCRecord>.Create;
    try
      FYoungCount := 0;
      FOldCount := 0;
      for I := 0 to FRecords.Count - 1 do
      begin
        Rec := FRecords[I];
        Seen := Marker.IsSeen(Rec.SelfPtr);
        if AMinor and (Rec.Generation = 1) then
        begin
          Kept.Add(Rec); // minor GC never sweeps the old generation
          Inc(FOldCount);
        end
        else if Seen then
        begin
          Rec.Generation := 1; // promotion (logical move to old pool)
          Kept.Add(Rec);
          Inc(FOldCount);
        end
        else
          Doomed.Add(Rec);
      end;
      FLock.Enter;
      try
        FRecords.Free;
        FRecords := Kept;
        RebuildIndex;
      finally
        FLock.Leave;
      end;
      Kept := nil; // ownership transferred to FRecords
      Result := Doomed.Count;
      ClearRemembered;
      // Detached first, then clear edges (cycles collapse as their
      // internal references drop), then release pool references by
      // freeing the doomed list at scope exit.
      for Rec in Doomed do
        Rec.Obj.ClearGCEdges;
    finally
      Kept.Free;
      Doomed.Free;
    end;
  finally
    Marker.Free;
  end;
end;

{ TGpJsGCMarker }

constructor TGpJsGCMarker.Create(const AHeap: TGpJsGCHeap; const AMinor: Boolean);
begin
  inherited Create;
  FHeap := AHeap;
  FMinor := AMinor;
  FSeen := TDictionary<TObject, Boolean>.Create;
  FForce := TDictionary<TObject, Boolean>.Create;
  FStack := TList<IGpJsGCObject>.Create;
end;

destructor TGpJsGCMarker.Destroy;
begin
  FStack.Free;
  FForce.Free;
  FSeen.Free;
  inherited Destroy;
end;

procedure TGpJsGCMarker.VisitValue(const AValue: TGpJsValue);
var
  GCObj: IGpJsGCObject;
begin
  if AValue.IsObject and Supports(AValue.ObjectValue, IGpJsGCObject, GCObj) then
    VisitObject(GCObj);
end;

procedure TGpJsGCMarker.VisitObject(const AObj: IGpJsGCObject);
var
  Key: TObject;
begin
  if AObj = nil then
    Exit;
  Key := AObj.GCSelf;
  if FSeen.ContainsKey(Key) then
    Exit;
  FSeen.Add(Key, True);
  FStack.Add(AObj);
end;

procedure TGpJsGCMarker.ForceObject(const AObj: IGpJsGCObject);
begin
  if AObj = nil then
    Exit;
  if not FForce.ContainsKey(AObj.GCSelf) then
    FForce.Add(AObj.GCSelf, True);
  VisitObject(AObj);
end;

procedure TGpJsGCMarker.Drain;
var
  Obj: IGpJsGCObject;
  Top: Integer;
begin
  while FStack.Count > 0 do
  begin
    Top := FStack.Count - 1;
    Obj := FStack[Top];
    FStack.Delete(Top);
    // Minor GC: old objects are traversal stops unless forced
    // (roots and remembered sources are always traced through).
    if FMinor and FHeap.IsOld(Obj.GCSelf) and
      (not FForce.ContainsKey(Obj.GCSelf)) then
      Continue;
    Obj.TraceGC(Self);
  end;
end;

function TGpJsGCMarker.IsSeen(const AObj: TObject): Boolean;
begin
  Result := (AObj <> nil) and FSeen.ContainsKey(AObj);
end;

{ Current-heap threadvar }

function GpJsCurrentGCHeap: TGpJsGCHeap;
begin
  Result := GCurrentGCHeap;
end;

function GpJsPushGCHeap(const AHeap: TGpJsGCHeap): TGpJsGCHeap;
begin
  Result := GCurrentGCHeap;
  GCurrentGCHeap := AHeap;
end;

procedure GpJsPopGCHeap(const APrev: TGpJsGCHeap);
begin
  GCurrentGCHeap := APrev;
end;

function GpJsTryRegisterCurrent(const AObj: IGpJsGCObject): Boolean;
begin
  if GCurrentGCHeap <> nil then
    Result := GCurrentGCHeap.Register(AObj)
  else
    Result := False;
end;

{ Write barriers }

procedure GpJsGCBarrierObject(const ASource, ATarget: IGpJsGCObject);
var
  H: TGpJsGCHeap;
begin
  if (ASource = nil) or (ATarget = nil) then
    Exit;
  H := ASource.GCHeap;
  if H <> nil then
    H.NotifyStore(ASource, ATarget);
end;

procedure GpJsGCBarrierValue(const ASource: IGpJsGCObject; const AValue: TGpJsValue);
var
  GCObj: IGpJsGCObject;
begin
  if (ASource = nil) or (ASource.GCHeap = nil) then
    Exit;
  if AValue.IsObject and Supports(AValue.ObjectValue, IGpJsGCObject, GCObj) then
    GpJsGCBarrierObject(ASource, GCObj);
end;

initialization

finalization
  GDefaultEventLoop.Free;
  GDefaultEventLoop := nil;

end.
