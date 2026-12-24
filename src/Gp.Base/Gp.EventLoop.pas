{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

unit Gp.EventLoop;

{$ALIGN 8}
{$MINENUMSIZE 4}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

interface

uses
  System.SysUtils, System.SyncObjs, System.Generics.Collections;

type
  { Single-threaded event loop: macrotask queue + microtask queue + timers.
    Deterministic: virtual clock (no wall clock); no exception crosses callbacks. }
  TGpEventLoop = class
  public type
    TTask = reference to procedure;
  strict private type
    TTimer = record
      Id: Integer;
      DueMs: UInt64;
      Seq: UInt64;
      IntervalMs: UInt64; // 0 = one-shot (45: JS setInterval)
      Callback: TTask;
      Cancelled: Boolean;
    end;
  strict private
    FTasks: TList<TTask>;
    FMicrotasks: TList<TTask>;
    FTimers: TList<TTimer>;
    FLock: TCriticalSection;
    FDrainingMicro: Boolean;
    FNowMs: UInt64;
    FNextTimerId: Integer;
    FNextSeq: UInt64;
    procedure DrainMicrotasks;
    function RunNextTask: Boolean;
    function RunNextTimer: Boolean;
    procedure Invoke(const ATask: TTask);
    function AddTimer(const ACallback: TTask; const ADelayMs,
      AIntervalMs: UInt64): Integer;
  public
    constructor Create;
    destructor Destroy; override;
    { Macrotask queue. }
    procedure PostTask(const ATask: TTask);
    { Microtask queue; runs after the current task, before next macrotask. }
    procedure QueueMicrotask(const ATask: TTask);
    { Drains only the microtask queue (45: JS job checkpoint). }
    procedure RunMicrotasks;
    { Timer: runs ACallback once when virtual time reaches DueMs. Returns id. }
    function SetTimeout(const ACallback: TTask; const ADelayMs: UInt64): Integer;
    { Repeating timer: rescheduled from its previous due time, so a
      clock jump fires every missed occurrence. Interval clamped >= 1. }
    function SetInterval(const ACallback: TTask; const ADelayMs: UInt64): Integer;
    procedure ClearTimeout(const AId: Integer);
    { Runs due timers (DueMs <= Now) in (due, insertion) order. }
    procedure RunDueTimers;
    { Advances virtual clock, then runs due timers + drains queues. }
    procedure AdvanceTimeMs(const AMs: UInt64);
    { Drains microtasks + macrotasks + due timers until idle; no clock advance. }
    procedure RunUntilIdle;
    function PendingTaskCount: Integer;
    function PendingMicrotaskCount: Integer;
    function PendingTimerCount: Integer;
    property NowMs: UInt64 read FNowMs;
  end;

  // Shared default event loop for callers without their own (observers,
  // AbortSignal.timeout, window timers); created lazily, freed at unit
  // finalization. Pump it to deliver records / fire timers. Gp.Dom's
  // GpDefaultEventLoop delegates here so lower layers (Gp.Events) can use
  // the same instance without depending on Gp.Dom.
  function GpDefaultEventLoop: TGpEventLoop;

implementation

var
  GDefaultEventLoop: TGpEventLoop = nil;

constructor TGpEventLoop.Create;
begin
  inherited Create;
  FTasks := TList<TTask>.Create;
  FMicrotasks := TList<TTask>.Create;
  FTimers := TList<TTimer>.Create;
  FLock := TCriticalSection.Create;
end;

destructor TGpEventLoop.Destroy;
begin
  FTasks.Clear;
  FMicrotasks.Clear;
  FTimers.Clear;
  FTasks.Free;
  FMicrotasks.Free;
  FTimers.Free;
  FLock.Free;
  inherited Destroy;
end;

procedure TGpEventLoop.Invoke(const ATask: TTask);
begin
  try
    ATask();
  except
  end;   // no exception crosses async boundary
end;

procedure TGpEventLoop.PostTask(const ATask: TTask);
begin
  FLock.Enter;
  try
    FTasks.Add(ATask);
  finally
    FLock.Leave;
  end;
end;

procedure TGpEventLoop.QueueMicrotask(const ATask: TTask);
begin
  FLock.Enter;
  try
    FMicrotasks.Add(ATask);
  finally
    FLock.Leave;
  end;
end;

procedure TGpEventLoop.RunMicrotasks;
begin
  DrainMicrotasks;
end;

function TGpEventLoop.AddTimer(const ACallback: TTask; const ADelayMs,
  AIntervalMs: UInt64): Integer;
var
  T: TTimer;
begin
  T := Default(TTimer);
  FLock.Enter;
  try
    Inc(FNextTimerId);
    T.Id := FNextTimerId;
    T.DueMs := FNowMs + ADelayMs;
    T.Seq := FNextSeq;
    Inc(FNextSeq);
    T.IntervalMs := AIntervalMs;
    T.Callback := ACallback;
    T.Cancelled := False;
    FTimers.Add(T);
    Result := T.Id;
  finally
    FLock.Leave;
  end;
end;

function TGpEventLoop.SetTimeout(const ACallback: TTask; const ADelayMs: UInt64): Integer;
begin
  Result := AddTimer(ACallback, ADelayMs, 0);
end;

function TGpEventLoop.SetInterval(const ACallback: TTask; const ADelayMs: UInt64): Integer;
var
  Iv: UInt64;
begin
  Iv := ADelayMs;
  if Iv = 0 then
    Iv := 1;
  Result := AddTimer(ACallback, Iv, Iv);
end;

procedure TGpEventLoop.ClearTimeout(const AId: Integer);
var
  I: Integer;
  T: TTimer;
begin
  FLock.Enter;
  try
    for I := 0 to FTimers.Count - 1 do
      if FTimers[I].Id = AId then
      begin
        T := FTimers[I];
        T.Cancelled := True;
        FTimers[I] := T;
        Exit;
      end;
  finally
    FLock.Leave;
  end;
end;

procedure TGpEventLoop.DrainMicrotasks;
var
  Task: TTask;
begin
  // Re-entrant drains return at once: the outer drain keeps going
  // and picks up everything queued meanwhile (FIFO order kept).
  FLock.Enter;
  try
    if FDrainingMicro then
      Exit;
    FDrainingMicro := True;
  finally
    FLock.Leave;
  end;
  try
    while True do
    begin
      FLock.Enter;
      try
        if FMicrotasks.Count = 0 then
          Break;
        Task := FMicrotasks[0];
        FMicrotasks.Delete(0);
      finally
        FLock.Leave;
      end;
      Invoke(Task);
    end;
  finally
    FLock.Enter;
    try
      FDrainingMicro := False;
    finally
      FLock.Leave;
    end;
  end;
end;

function TGpEventLoop.RunNextTask: Boolean;
var
  Task: TTask;
begin
  FLock.Enter;
  try
    if FTasks.Count > 0 then
    begin
      Task := FTasks[0];
      FTasks.Delete(0);
    end
    else
      Task := nil;
  finally
    FLock.Leave;
  end;
  if Assigned(Task) then
  begin
    Invoke(Task);
    Exit(True);
  end;

  Result := RunNextTimer;
end;

function TGpEventLoop.RunNextTimer: Boolean;
var
  I, BestIdx: Integer;
  BestDue: UInt64;
  BestSeq: UInt64;
  T: TTimer;
  Cb: TTask;
begin
  BestIdx := -1;
  BestDue := 0;
  BestSeq := 0;
  Cb := nil;
  FLock.Enter;
  try
    for I := 0 to FTimers.Count - 1 do
    begin
      if FTimers[I].Cancelled then
        Continue;
      if FTimers[I].DueMs > FNowMs then
        Continue;
      if (BestIdx < 0) or
         (FTimers[I].DueMs < BestDue) or
         ((FTimers[I].DueMs = BestDue) and (FTimers[I].Seq < BestSeq)) then
      begin
        BestIdx := I;
        BestDue := FTimers[I].DueMs;
        BestSeq := FTimers[I].Seq;
      end;
    end;

    if BestIdx >= 0 then
    begin
      T := FTimers[BestIdx];
      Cb := T.Callback;
      if T.IntervalMs > 0 then
      begin
        // Reschedule from the previous due time before invoking, so
        // a callback that clears itself cancels the rescheduled
        // record and a clock jump re-fires missed occurrences.
        T.DueMs := T.DueMs + T.IntervalMs;
        T.Seq := FNextSeq; // reinserted as newest for (due, seq) order
        Inc(FNextSeq);
        FTimers[BestIdx] := T;
      end
      else
        FTimers.Delete(BestIdx);
    end;
  finally
    FLock.Leave;
  end;

  if Assigned(Cb) then
  begin
    Invoke(Cb);
    Exit(True);
  end;

  Result := False;
end;

procedure TGpEventLoop.RunDueTimers;
begin
  while RunNextTimer do
    DrainMicrotasks;
  DrainMicrotasks;
end;

procedure TGpEventLoop.AdvanceTimeMs(const AMs: UInt64);
begin
  FLock.Enter;
  try
    FNowMs := FNowMs + AMs;
  finally
    FLock.Leave;
  end;
  RunDueTimers;
  RunUntilIdle;
end;

procedure TGpEventLoop.RunUntilIdle;
begin
  repeat
    DrainMicrotasks;
  until not RunNextTask;
  DrainMicrotasks;
end;

function TGpEventLoop.PendingTaskCount: Integer;
begin
  FLock.Enter;
  try
    Result := FTasks.Count;
  finally
    FLock.Leave;
  end;
end;

function TGpEventLoop.PendingMicrotaskCount: Integer;
begin
  FLock.Enter;
  try
    Result := FMicrotasks.Count;
  finally
    FLock.Leave;
  end;
end;

function TGpEventLoop.PendingTimerCount: Integer;
var
  I, N: Integer;
begin
  FLock.Enter;
  try
    N := 0;
    for I := 0 to FTimers.Count - 1 do
      if not FTimers[I].Cancelled then
        Inc(N);
    Result := N;
  finally
    FLock.Leave;
  end;
end;

function GpDefaultEventLoop: TGpEventLoop;
begin
  if GDefaultEventLoop = nil then
    GDefaultEventLoop := TGpEventLoop.Create;
  Result := GDefaultEventLoop;
end;

initialization
  // No startup work; the shared loop is created lazily.

finalization
  FreeAndNil(GDefaultEventLoop);

end.
