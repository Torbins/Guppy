{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpTaskTests;

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

uses
  System.SysUtils, System.Classes, System.Threading, System.SyncObjs,
  Gp.Base in '..\..\src\Gp.Base\Gp.Base.pas',
  Gp.Task in '..\..\src\Gp.Base\Gp.Task.pas';

procedure Check(Condition: Boolean; const Name: string);
begin
  if not Condition then
  begin
    Writeln('FAIL ', Name);
    Halt(1);
  end;
end;

var
  MainThreadId: TThreadID;

procedure PumpUntil(var AFlag: Integer);
begin
  while TInterlocked.CompareExchange(AFlag, 0, 0) = 0 do
    CheckSynchronize(10);
end;

procedure TestRunSuccess;
var
  P: TGpPromise<Integer>;
  Done: Integer;
  GotOnMain, Ok: Boolean;
  GotValue: Integer;
begin
  Done := 0;
  GotOnMain := False;
  Ok := False;
  GotValue := 0;
  P := TGpTask.Run<Integer>(function: Integer
    begin
      Result := 40 + 2;   // runs on background thread
    end);
  try
    P.&Then(
      procedure(const R: TGpResult<Integer, TGpError>)
      begin
        GotOnMain := TThread.CurrentThread.ThreadID = MainThreadId;
        Ok := R.IsOk;
        GotValue := R.ValueOr(-1);
        TInterlocked.Exchange(Done, 1);
      end);
    PumpUntil(Done);
    Check(Ok, 'task ok');
    Check(GotValue = 42, 'task value');
    Check(GotOnMain, 'continuation on UI thread');
    Check(P.IsResolved and (not P.IsRejected), 'promise resolved');
    Check(P.Result.IsOk and (P.Result.ValueOr(-1) = 42), 'promise result');
  finally
    P.Free;
  end;
end;

procedure TestRunRejectsNoExceptionCrosses;
var
  P: TGpPromise<Integer>;
  Done: Integer;
  Rejected: Boolean;
  Escaped: Boolean;
  GotMsg: string;
begin
  Done := 0;
  Rejected := False;
  Escaped := False;
  GotMsg := '';
  P := nil;
  try
    P := TGpTask.Run<Integer>(function: Integer
      begin
        raise Exception.Create('worker boom');
      end);
    P.&Then(
      procedure(const R: TGpResult<Integer, TGpError>)
      begin
        Rejected := R.IsError;
        GotMsg := R.Error.Message;
        TInterlocked.Exchange(Done, 1);
      end);
    PumpUntil(Done);
    Check(Rejected, 'worker exception -> rejected');
    Check(Pos('worker boom', GotMsg) > 0, 'error message');
    Check(P.IsRejected, 'IsRejected');
  except
    Escaped := True;
  end;
  Check(not Escaped, 'no exception crosses thread');
  P.Free;
end;

procedure TestContinuationExceptionSwallowed;
var
  P: TGpPromise<Integer>;
  Done, AfterHits: Integer;
  Escaped: Boolean;
begin
  Done := 0;
  AfterHits := 0;
  Escaped := False;
  P := TGpPromise<Integer>.Resolved(1);
  try
    P.&Then(procedure(const R: TGpResult<Integer, TGpError>)
      begin
        raise Exception.Create('continuation boom');   // must not escape
      end);
    P.&Then(procedure(const R: TGpResult<Integer, TGpError>)
      begin
        TInterlocked.Increment(AfterHits);
        TInterlocked.Exchange(Done, 1);
      end);
    PumpUntil(Done);
  except
    Escaped := True;
  end;
  CheckSynchronize(50);
  Check(not Escaped, 'continuation exception swallowed');
  Check(TInterlocked.CompareExchange(AfterHits, 0, 0) >= 1, 'other continuations still run');
  P.Free;
end;

procedure TestResolvedRejectedAndThenAfter;
var
  P, Q: TGpPromise<Integer>;
  Done: Integer;
  GotValue: Integer;
  Rejected: Boolean;
begin
  Done := 0;
  GotValue := 0;
  Rejected := False;

  P := TGpPromise<Integer>.Resolved(7);
  try
    Check(P.IsResolved and (not P.IsRejected), 'resolved');
    P.&Then(procedure(const R: TGpResult<Integer, TGpError>)
      begin GotValue := R.ValueOr(-1); TInterlocked.Exchange(Done, 1); end);
    PumpUntil(Done);
    Check(GotValue = 7, 'then after already resolved');
  finally
    P.Free;
  end;

  Q := TGpPromise<Integer>.Rejected(TGpError.Create(GpStatusError, 'nope'));
  try
    Check(Q.IsResolved and Q.IsRejected, 'rejected');
    Q.&Then(procedure(const R: TGpResult<Integer, TGpError>) begin Rejected := R.IsError; end);
    CheckSynchronize(50);
    Check(Rejected, 'then rejected');
  finally
    Q.Free;
  end;
end;

procedure TestManualResolve;
var
  P: TGpPromise<string>;
  Done: Integer;
  Got: string;
begin
  Done := 0;
  Got := '';
  P := TGpPromise<string>.Create;
  try
    P.&Then(procedure(const R: TGpResult<string, TGpError>)
      begin Got := R.ValueOr(''); TInterlocked.Exchange(Done, 1); end);
    Check(not P.IsResolved, 'pending');
    P.Resolve('hello');
    Check(P.IsResolved, 'resolved after Resolve');
    P.Resolve('again');   // ignored once resolved
    PumpUntil(Done);
    Check(Got = 'hello', 'first resolve wins');
    Check(P.Result.ValueOr('') = 'hello', 'result stable');
  finally
    P.Free;
  end;
end;

begin
  ReportMemoryLeaksOnShutdown := True;
  MainThreadId := TThread.CurrentThread.ThreadID;
  TestRunSuccess;
  TestRunRejectsNoExceptionCrosses;
  TestContinuationExceptionSwallowed;
  TestResolvedRejectedAndThenAfter;
  TestManualResolve;
  Writeln('PASS');
end.
