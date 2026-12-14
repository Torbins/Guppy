{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpEventLoopTests;

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

uses
  System.SysUtils,
  Gp.Base in '..\..\src\Gp.Base\Gp.Base.pas',
  Gp.EventLoop in '..\..\src\Gp.Base\Gp.EventLoop.pas';

procedure Check(Condition: Boolean; const Name: string);
begin
  if not Condition then
  begin
    Writeln('FAIL ', Name);
    Halt(1);
  end;
end;

type
  TLog = class
    Items: TArray<string>;
    procedure Add(const S: string);
    function Joined: string;
  end;

procedure TLog.Add(const S: string);
begin
  SetLength(Items, Length(Items) + 1);
  Items[High(Items)] := S;
end;

function TLog.Joined: string;
var
  S: string;
begin
  Result := '';
  for S in Items do
    Result := Result + S + ',';
end;

var
  Loop: TGpEventLoop;
  Log: TLog;

begin
  ReportMemoryLeaksOnShutdown := True;
  Loop := TGpEventLoop.Create;
  Log := TLog.Create;
  try
    Check(Loop.PendingTaskCount = 0, 'empty tasks');
    Check(Loop.PendingMicrotaskCount = 0, 'empty microtasks');
    Check(Loop.PendingTimerCount = 0, 'empty timers');
    Check(Loop.NowMs = 0, 'now 0');

    // macrotask FIFO + microtask drains after current, before next macrotask
    Loop.PostTask(
      procedure
      begin
        Log.Add('macro1');
        Loop.QueueMicrotask(procedure begin Log.Add('micro1'); end);
        Loop.QueueMicrotask(procedure begin Log.Add('micro2'); end);
      end);
    Loop.PostTask(procedure begin Log.Add('macro2'); end);
    Check(Loop.PendingTaskCount = 2, 'two macrotasks');
    Loop.RunUntilIdle;
    Check(Log.Joined = 'macro1,micro1,micro2,macro2,', 'microtask before next macrotask');
    Check((Loop.PendingTaskCount = 0) and (Loop.PendingMicrotaskCount = 0), 'idle');

    // microtask queued by a microtask runs before next macrotask
    Log.Items := nil;
    Loop.PostTask(procedure begin Log.Add('macroA'); end);
    Loop.PostTask(
      procedure
      begin
        Log.Add('macroB');
      end);
    Loop.QueueMicrotask(
      procedure
      begin
        Log.Add('microA');
        Loop.QueueMicrotask(procedure begin Log.Add('microB'); end);
      end);
    Loop.RunUntilIdle;
    // ordering: microtasks first (drained), then macrotasks; nested micro before macro
    Check(Pos('microA,microB,', Log.Joined) > 0, 'nested microtask drained');

    // timers: virtual clock; due ordering; insertion order for equal due
    Log.Items := nil;
    Loop.SetTimeout(procedure begin Log.Add('t10'); end, 10);
    Loop.SetTimeout(procedure begin Log.Add('t5'); end, 5);
    Loop.SetTimeout(procedure begin Log.Add('t5b'); end, 5);
    Loop.SetTimeout(procedure begin Log.Add('t0'); end, 0);
    Check(Loop.PendingTimerCount = 4, 'four timers');
    Loop.RunUntilIdle;   // no clock advance; only t0 (due now)
    Check(Log.Joined = 't0,', 'only due-now timer ran');
    Loop.AdvanceTimeMs(4);
    Check(Log.Joined = 't0,', 'not due yet');
    Loop.AdvanceTimeMs(1);   // now=5; t5 + t5b due
    Check(Log.Joined = 't0,t5,t5b,', 'due order + insertion');
    Loop.AdvanceTimeMs(5);   // now=10; t10 due
    Check(Log.Joined = 't0,t5,t5b,t10,', 'later due');
    Check(Loop.NowMs = 10, 'now advanced');
    Check(Loop.PendingTimerCount = 0, 'timers drained');

    // ClearTimeout
    Log.Items := nil;
    var id: Integer;
    id := Loop.SetTimeout(procedure begin Log.Add('cancelled'); end, 5);
    Loop.SetTimeout(procedure begin Log.Add('kept'); end, 5);
    Loop.ClearTimeout(id);
    Check(Loop.PendingTimerCount = 1, 'cancelled removed from count');
    Loop.AdvanceTimeMs(5);
    Check(Log.Joined = 'kept,', 'cleared timeout not called');

    // microtask queued by timer callback drains after that timer
    Log.Items := nil;
    Loop.SetTimeout(
      procedure
      begin
        Log.Add('timer');
        Loop.QueueMicrotask(procedure begin Log.Add('micro-from-timer'); end);
      end, 0);
    Loop.RunUntilIdle;
    Check(Log.Joined = 'timer,micro-from-timer,', 'timer then microtask');

    // RunDueTimers runs due timers only, not pending FIFO macrotasks.
    Log.Items := nil;
    Loop.PostTask(procedure begin Log.Add('macro-pending'); end);
    Loop.SetTimeout(procedure begin Log.Add('timer-due'); end, 0);
    Loop.RunDueTimers;
    Check(Log.Joined = 'timer-due,', 'RunDueTimers excludes pending macrotasks');
    Check(Loop.PendingTaskCount = 1, 'RunDueTimers leaves pending macrotask');
    Check(Loop.PendingTimerCount = 0, 'RunDueTimers drains due timer');
    Loop.RunUntilIdle;
    Check(Pos('macro-pending,', Log.Joined) > 0, 'pending macrotask runs later');

    // no exception crosses callback boundary; later callbacks still run
    Log.Items := nil;
    Loop.PostTask(procedure begin raise Exception.Create('boom'); end);
    Loop.PostTask(procedure begin Log.Add('after'); end);
    Loop.RunUntilIdle;   // must not raise
    Check(Log.Joined = 'after,', 'exception swallowed, loop continues');

    // 45: SetInterval reschedules from the previous due time, so a
    // clock jump fires every missed occurrence; ClearTimeout stops it.
    Log.Items := nil;
    var intervalId: Integer;
    intervalId := Loop.SetInterval(procedure begin Log.Add('tick'); end, 10);
    Loop.AdvanceTimeMs(35);
    Check(Log.Joined = 'tick,tick,tick,', 'interval fires at 10/20/30 in a jump');
    Loop.ClearTimeout(intervalId);
    Loop.AdvanceTimeMs(50);
    Check(Log.Joined = 'tick,tick,tick,', 'cleared interval stays cleared');
    Check(Loop.PendingTimerCount = 0, 'no pending interval after clear');

    // interval callback that clears itself runs exactly until cleared
    Log.Items := nil;
    var selfId: Integer;
    var selfCount: Integer;
    selfCount := 0;
    selfId := Loop.SetInterval(
      procedure
      begin
        Inc(selfCount);
        if selfCount >= 2 then
          Loop.ClearTimeout(selfId);
      end, 5);
    Loop.AdvanceTimeMs(100);
    Check(selfCount = 2, 'self-clearing interval stops at 2');

    // RunMicrotasks drains only microtasks (no timers/macrotasks)
    Log.Items := nil;
    Loop.QueueMicrotask(procedure begin Log.Add('m'); end);
    Loop.PostTask(procedure begin Log.Add('macro'); end);
    Loop.SetTimeout(procedure begin Log.Add('timer'); end, 0);
    Loop.RunMicrotasks;
    Check(Log.Joined = 'm,', 'RunMicrotasks runs microtasks only');
    Check((Loop.PendingTaskCount = 1) and (Loop.PendingTimerCount = 1),
      'macrotask and timer still pending after RunMicrotasks');
    Loop.RunUntilIdle;
    Check(Pos('macro', Log.Joined) > 0, 'remaining work runs on RunUntilIdle');

    Writeln('PASS');
  finally
    Log.Free;
    Loop.Free;
  end;
end.
