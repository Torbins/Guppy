{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

unit Gp.Task;

{$ALIGN 8}
{$MINENUMSIZE 4}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

interface

uses
  System.SysUtils, System.Classes, System.SyncObjs, System.Generics.Collections,
  Gp.Base;

type
  IGpPromiseCancellation = interface
    procedure Cancel;
    function IsCancelled: Boolean;
  end;

  TGpPromiseCancellation = class(TInterfacedObject, IGpPromiseCancellation)
  strict private
    FCancelled: Integer;
  public
    constructor Create;
    procedure Cancel;
    function IsCancelled: Boolean;
  end;

  { Asynchronous result resolving to TGpResult<T, TGpError>.
    Continuations run on the UI thread via TThread.Queue; no exception crosses. }
  TGpPromise<T> = class
  public type
    TContinuation = reference to procedure(const AResult: TGpResult<T, TGpError>);
  strict private
    FCriticalSection: TCriticalSection;
    FResolved: Boolean;
    FResult: TGpResult<T, TGpError>;
    FContinuations: TList<TContinuation>;
    FCancellation: IGpPromiseCancellation;
    FDeferContinuations: Boolean;
    procedure QueueContinuation(const AContinuation: TContinuation;
      const AResult: TGpResult<T, TGpError>);
  public
    constructor Create(ADeferContinuations: Boolean = False);
    destructor Destroy; override;
    class function Resolved(const AValue: T): TGpPromise<T>; static;
    class function Rejected(const AError: TGpError): TGpPromise<T>; static;
    { Completes with a result; safe to call once; later calls ignored. }
    procedure Complete(const AResult: TGpResult<T, TGpError>);
    procedure Resolve(const AValue: T);
    procedure Reject(const AError: TGpError);
    function Cancellation: IGpPromiseCancellation;
    { Runs AContinuation on the UI thread once resolved. }
    procedure &Then(const AContinuation: TContinuation);
    function IsResolved: Boolean;
    function IsRejected: Boolean;
    { Returns resolved result; only valid when IsResolved. }
    function Result: TGpResult<T, TGpError>;
    function TryGetResult(out AResult: TGpResult<T, TGpError>): Boolean;
  end;

  { Runs work on a background thread, never letting an exception cross. }
  TGpTask = class
  public
    { Runs AWork on a thread; promise resolves to its TGpResult, or error.
      Lifetime contract: everything AWork captures must stay valid until
      the work finishes — cancelling (e.g. by freeing the promise) does
      not stop already-running work, it only suppresses completion, and
      completion is delivered via the main-thread queue, so the caller
      must pump that queue or resolve before shutdown. Stream
      operations should go through TGpAsyncStream, whose destructor
      enforces this by waiting for in-flight work. }
    class function Run<T>(const AWork: TGpTryFunc<T>): TGpPromise<T>; static;
  end;

implementation

constructor TGpPromiseCancellation.Create;
begin
  inherited Create;
end;

procedure TGpPromiseCancellation.Cancel;
begin
  TInterlocked.Exchange(FCancelled, 1);
end;

function TGpPromiseCancellation.IsCancelled: Boolean;
begin
  Result := TInterlocked.CompareExchange(FCancelled, 0, 0) <> 0;
end;

constructor TGpPromise<T>.Create(ADeferContinuations: Boolean);
begin
  inherited Create;
  FCriticalSection := TCriticalSection.Create;
  FResolved := False;
  FContinuations := TList<TContinuation>.Create;
  FCancellation := TGpPromiseCancellation.Create;
  FDeferContinuations := ADeferContinuations;
end;

destructor TGpPromise<T>.Destroy;
begin
  FCancellation.Cancel;
  FCriticalSection.Enter;
  try
    FContinuations.Clear;
  finally
    FCriticalSection.Leave;
  end;
  FCriticalSection.Free;
  FContinuations.Free;
  FCancellation := nil;
  inherited Destroy;
end;

class function TGpPromise<T>.Resolved(const AValue: T): TGpPromise<T>;
begin
  Result := TGpPromise<T>.Create;
  Result.Complete(TGpResult<T, TGpError>.Ok(AValue));
end;

class function TGpPromise<T>.Rejected(const AError: TGpError): TGpPromise<T>;
begin
  Result := TGpPromise<T>.Create;
  Result.Complete(TGpResult<T, TGpError>.Err(AError));
end;

procedure TGpPromise<T>.QueueContinuation(const AContinuation: TContinuation;
  const AResult: TGpResult<T, TGpError>);
var
  Cancellation: IGpPromiseCancellation;
begin
  Cancellation := FCancellation;
  var Notify: TThreadProcedure :=
    procedure
    begin
      if Cancellation.IsCancelled then
        Exit;
      try
        AContinuation(AResult);   // no exception crosses async/UI boundary
      except
      end;
    end;
  if FDeferContinuations then TThread.ForceQueue(nil, Notify)
  else TThread.Queue(nil, Notify);
end;

procedure TGpPromise<T>.Complete(const AResult: TGpResult<T, TGpError>);
var
  Snapshot: TArray<TContinuation>;
  I: Integer;
begin
  if FCancellation.IsCancelled then
    Exit;
  FCriticalSection.Enter;
  try
    if FResolved then
      Exit;
    FResolved := True;
    FResult := AResult;
    SetLength(Snapshot, FContinuations.Count);
    for I := 0 to FContinuations.Count - 1 do
      Snapshot[I] := FContinuations[I];
    FContinuations.Clear;
  finally
    FCriticalSection.Leave;
  end;
  for I := 0 to High(Snapshot) do
    QueueContinuation(Snapshot[I], FResult);
end;

procedure TGpPromise<T>.Resolve(const AValue: T);
begin
  Complete(TGpResult<T, TGpError>.Ok(AValue));
end;

procedure TGpPromise<T>.Reject(const AError: TGpError);
begin
  Complete(TGpResult<T, TGpError>.Err(AError));
end;

function TGpPromise<T>.Cancellation: IGpPromiseCancellation;
begin
  Result := FCancellation;
end;

procedure TGpPromise<T>.&Then(const AContinuation: TContinuation);
var
  AlreadyResolved: Boolean;
  Res: TGpResult<T, TGpError>;
begin
  FCriticalSection.Enter;
  try
    AlreadyResolved := FResolved;
    if AlreadyResolved then
      Res := FResult
    else
      FContinuations.Add(AContinuation);
  finally
    FCriticalSection.Leave;
  end;
  if AlreadyResolved then
    QueueContinuation(AContinuation, Res);
end;

function TGpPromise<T>.IsResolved: Boolean;
begin
  FCriticalSection.Enter;
  try
    Result := FResolved;
  finally
    FCriticalSection.Leave;
  end;
end;

function TGpPromise<T>.IsRejected: Boolean;
begin
  FCriticalSection.Enter;
  try
    Result := FResolved and FResult.IsError;
  finally
    FCriticalSection.Leave;
  end;
end;

function TGpPromise<T>.Result: TGpResult<T, TGpError>;
begin
  FCriticalSection.Enter;
  try
    Result := FResult;
  finally
    FCriticalSection.Leave;
  end;
end;

function TGpPromise<T>.TryGetResult(out AResult: TGpResult<T, TGpError>): Boolean;
begin
  FCriticalSection.Enter;
  try
    Result := FResolved;
    if Result then
      AResult := FResult
    else
      AResult := Default(TGpResult<T, TGpError>);
  finally
    FCriticalSection.Leave;
  end;
end;

class function TGpTask.Run<T>(const AWork: TGpTryFunc<T>): TGpPromise<T>;
var
  Promise: TGpPromise<T>;
  Cancellation: IGpPromiseCancellation;
begin
  Promise := TGpPromise<T>.Create;
  Cancellation := Promise.Cancellation;
  Result := Promise;
  TThread.CreateAnonymousThread(
    procedure
    var
      R: TGpResult<T, TGpError>;
    begin
      if Cancellation.IsCancelled then
        Exit;
      try
        R := TGpResult<T, TGpError>.Ok(AWork());
      except
        on E: Exception do
          R := TGpResult<T, TGpError>.Err(
            TGpError.Create(GpStatusError, E.ClassName + ': ' + E.Message));
      end;
      try
        TThread.Queue(nil,
          procedure
          begin
            if Cancellation.IsCancelled then
              Exit;
            try
              Promise.Complete(R);   // no exception crosses thread
            except
            end;
          end);
      except
      end;
    end).Start;
end;

end.
