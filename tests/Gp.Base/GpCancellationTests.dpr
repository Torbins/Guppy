{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpCancellationTests;

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

uses
  System.SysUtils,
  System.Classes,
  System.SyncObjs,
  Gp.Base in '..\..\src\Gp.Base\Gp.Base.pas';

procedure Check(Condition: Boolean; const Name: string);
begin
  if not Condition then
  begin
    Writeln('FAIL ', Name);
    Halt(1);
  end;
end;

procedure TestCancelFromBackground;
var
  Cancellation: TGpCancellation;
  Done: TEvent;
begin
  Cancellation := TGpCancellation.Create;
  Done := TEvent.Create(nil, True, False, '');
  try
    Check(not Cancellation.IsCancelled, 'background cancellation initially false');
    TThread.CreateAnonymousThread(
      procedure
      begin
        Cancellation.Cancel;
        Done.SetEvent;
      end).Start;
    Check(Done.WaitFor(5000) = wrSignaled, 'background cancellation signaled');
    Check(Cancellation.IsCancelled, 'background cancellation observed');
  finally
    Done.Free;
    Cancellation.Free;
  end;
end;

var
  C: TGpCancellation;
  C2: TGpCancellation;

begin
  ReportMemoryLeaksOnShutdown := True;

  C := TGpCancellation.Create;
  try
    Check(not C.IsCancelled, 'not cancelled initially');
    C.Cancel;
    Check(C.IsCancelled, 'cancelled after Cancel');
    C.Cancel;   // idempotent, one-way
    Check(C.IsCancelled, 'still cancelled');
  finally
    C.Free;
  end;

  // shared token: two references observe the same source
  C := TGpCancellation.Create;
  try
    C2 := C;
    Check(not C2.IsCancelled, 'shared not cancelled');
    C.Cancel;   // source on one reference
    Check(C2.IsCancelled, 'shared token sees cancellation');
  finally
    C.Free;
  end;

  TestCancelFromBackground;

  Writeln('PASS');
end.
