{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpShutdownTests;

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

uses
  System.SysUtils,
  System.Classes,
  System.IOUtils,
  System.SyncObjs,
  Gp.Base in '..\..\src\Gp.Base\Gp.Base.pas',
  Gp.Task in '..\..\src\Gp.Base\Gp.Task.pas',
  Gp.EventLoop in '..\..\src\Gp.Base\Gp.EventLoop.pas';

procedure Check(Condition: Boolean; const Name: string);
begin
  if not Condition then
  begin
    Writeln('FAIL ', Name);
    Halt(1);
  end;
end;

procedure TestEventLoopShutdownCancelsPending;
var
  Loop: TGpEventLoop;
  Hits: Integer;
begin
  Hits := 0;
  Loop := TGpEventLoop.Create;
  Loop.PostTask(procedure begin Inc(Hits); end);
  Loop.PostTask(procedure begin Inc(Hits); end);
  Loop.QueueMicrotask(procedure begin Inc(Hits); end);
  Loop.QueueMicrotask(procedure begin Inc(Hits); end);
  Loop.SetTimeout(procedure begin Inc(Hits); end, 0);
  Loop.SetTimeout(procedure begin Inc(Hits); end, 1);

  Check(Loop.PendingTaskCount = 2, 'shutdown has pending macrotasks');
  Check(Loop.PendingMicrotaskCount = 2, 'shutdown has pending microtasks');
  Check(Loop.PendingTimerCount = 2, 'shutdown has pending timers');

  Loop.Free;   // no Synchronize/CheckSynchronize inside destructor; pending work dropped
  CheckSynchronize(50);
  Check(Hits = 0, 'event-loop pending tasks cancelled on shutdown');
end;

procedure TestPromiseShutdownCancelsPending;
var
  P: TGpPromise<Integer>;
  Hits: Integer;
begin
  Hits := 0;

  P := TGpPromise<Integer>.Create;
  P.&Then(procedure(const R: TGpResult<Integer, TGpError>) begin Inc(Hits); end);
  P.&Then(procedure(const R: TGpResult<Integer, TGpError>) begin Inc(Hits); end);
  Check(not P.IsResolved, 'unresolved promise has pending continuations');
  P.Free;
  CheckSynchronize(50);   // called by test after Free, never inside destructor
  Check(Hits = 0, 'unresolved promise pending continuations cancelled on shutdown');
end;

procedure TestTaskShutdownCancelsPendingCompletion;
var
  P: TGpPromise<Integer>;
  ReleaseWork, WorkDone, WorkStarted: TEvent;
  Hits: Integer;
begin
  Hits := 0;
  ReleaseWork := TEvent.Create(nil, True, False, '');
  WorkDone := TEvent.Create(nil, True, False, '');
  WorkStarted := TEvent.Create(nil, True, False, '');
  try
    P := TGpTask.Run<Integer>(function: Integer
      begin
        WorkStarted.SetEvent;
        ReleaseWork.WaitFor(5000);
        Result := 42;
        WorkDone.SetEvent;
      end);
    P.&Then(procedure(const R: TGpResult<Integer, TGpError>) begin Inc(Hits); end);
    Check(WorkStarted.WaitFor(5000) = wrSignaled, 'background work started');
    P.Free;   // shutdown before background work completes
    ReleaseWork.SetEvent;
    Check(WorkDone.WaitFor(5000) = wrSignaled, 'background work finished after shutdown');
    CheckSynchronize(50);
    Check(Hits = 0, 'task completion + continuation cancelled after promise shutdown');
  finally
    ReleaseWork.SetEvent;
    ReleaseWork.Free;
    WorkDone.Free;
    WorkStarted.Free;
  end;
end;

procedure TestNoSynchronizeInAsyncDestructors;
const
  AsyncSources: array[0..2] of string = (
    '..\..\src\Gp.Base\Gp.Base.pas',
    '..\..\src\Gp.Base\Gp.Task.pas',
    '..\..\src\Gp.Base\Gp.EventLoop.pas'
  );
var
  SourceName, Source: string;
begin
  for SourceName in AsyncSources do
  begin
    Source := LowerCase(TFile.ReadAllText(SourceName));
    Check(Pos('synchronize', Source) = 0,
      'no Synchronize calls in async unit ' + SourceName);
  end;
end;

begin
  ReportMemoryLeaksOnShutdown := True;
  TestEventLoopShutdownCancelsPending;
  TestPromiseShutdownCancelsPending;
  TestTaskShutdownCancelsPendingCompletion;
  TestNoSynchronizeInAsyncDestructors;
  Writeln('GpShutdownTests PASS');
end.
