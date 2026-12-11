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
  System.SysUtils, System.Generics.Collections;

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
      Callback: TTask;
      Cancelled: Boolean;
    end;
  strict private
    FTasks: TList<TTask>;
    FMicrotasks: TList<TTask>;
    FTimers: TList<TTimer>;
    FNowMs: UInt64;
    FNextTimerId: Integer;
    FNextSeq: UInt64;
    procedure DrainMicrotasks;
    function RunNextTask: Boolean;
    function RunNextTimer: Boolean;
    procedure Invoke(const ATask: TTask);
  public
    constructor Create;
    destructor Destroy; override;
    { Macrotask queue. }
    procedure PostTask(const ATask: TTask);
    { Microtask queue; runs after the current task, before next macrotask. }
    procedure QueueMicrotask(const ATask: TTask);
    { Timer: runs ACallback once when virtual time reaches DueMs. Returns id. }
    function SetTimeout(const ACallback: TTask; const ADelayMs: UInt64): Integer;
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

implementation

constructor TGpEventLoop.Create;
begin
  inherited Create;
  FTasks := TList<TTask>.Create;
  FMicrotasks := TList<TTask>.Create;
  FTimers := TList<TTimer>.Create;
  FNowMs := 0;
  FNextTimerId := 0;
  FNextSeq := 0;
end;

destructor TGpEventLoop.Destroy;
begin
  FTasks.Clear;
  FMicrotasks.Clear;
  FTimers.Clear;
  FTasks.Free;
  FMicrotasks.Free;
  FTimers.Free;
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
  FTasks.Add(ATask);
end;

procedure TGpEventLoop.QueueMicrotask(const ATask: TTask);
begin
  FMicrotasks.Add(ATask);
end;

function TGpEventLoop.SetTimeout(const ACallback: TTask; const ADelayMs: UInt64): Integer;
var
  T: TTimer;
begin
  Inc(FNextTimerId);
  T.Id := FNextTimerId;
  T.DueMs := FNowMs + ADelayMs;
  T.Seq := FNextSeq;
  Inc(FNextSeq);
  T.Callback := ACallback;
  T.Cancelled := False;
  FTimers.Add(T);
  Result := T.Id;
end;

procedure TGpEventLoop.ClearTimeout(const AId: Integer);
var
  I: Integer;
  T: TTimer;
begin
  for I := 0 to FTimers.Count - 1 do
    if FTimers[I].Id = AId then
    begin
      T := FTimers[I];
      T.Cancelled := True;
      FTimers[I] := T;
      Exit;
    end;
end;

procedure TGpEventLoop.DrainMicrotasks;
var
  Task: TTask;
begin
  while FMicrotasks.Count > 0 do
  begin
    Task := FMicrotasks[0];
    FMicrotasks.Delete(0);
    Invoke(Task);
  end;
end;

function TGpEventLoop.RunNextTask: Boolean;
var
  Task: TTask;
begin
  if FTasks.Count > 0 then
  begin
    Task := FTasks[0];
    FTasks.Delete(0);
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
    FTimers.Delete(BestIdx);
    Cb := T.Callback;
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
  FNowMs := FNowMs + AMs;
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
  Result := FTasks.Count;
end;

function TGpEventLoop.PendingMicrotaskCount: Integer;
begin
  Result := FMicrotasks.Count;
end;

function TGpEventLoop.PendingTimerCount: Integer;
var
  I, N: Integer;
begin
  N := 0;
  for I := 0 to FTimers.Count - 1 do
    if not FTimers[I].Cancelled then
      Inc(N);
  Result := N;
end;

end.
