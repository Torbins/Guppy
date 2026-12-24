{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpAbortControllerTests;

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

uses
  System.SysUtils,
  Gp.Collections in '..\..\src\Gp.Base\Gp.Collections.pas',
  Gp.Events in '..\..\src\Gp.Events\Gp.Events.pas',
  Gp.EventLoop in '..\..\src\Gp.Base\Gp.EventLoop.pas';

procedure Check(Condition: Boolean; const Name: string);
begin
  if not Condition then begin Writeln('FAIL ', Name); Halt(1); end;
end;

type
  TTarget = class(TGpEventTarget);

var
  GCalls: Integer;
  GAborts: Integer;

procedure IncCalls(const E: TGpEvent);
begin Inc(GCalls); end;

procedure IncAborts(const E: TGpEvent);
begin Inc(GAborts); end;

var
  Ctl: TGpAbortController;
  T: TTarget;
  Ev: TGpEvent;

begin
  ReportMemoryLeaksOnShutdown := True;
  // ---- listener removed on abort ----
  Ctl := TGpAbortController.Create;
  T := TTarget.Create;
  try
    GCalls := 0; GAborts := 0;
    T.AddEventListener('go', IncCalls, False, False, False, Ctl.Signal);

    Ev := TGpEvent.Create('go'); T.DispatchEvent(Ev); Ev.Free;
    Check(GCalls = 1, 'listener fires before abort');
    Check(not Ctl.Signal.Aborted, 'not aborted initially');

    Ctl.Abort('done');
    Check(Ctl.Signal.Aborted, 'aborted after Abort');
    Check(Ctl.Signal.Reason = 'done', 'reason stored');

    Ev := TGpEvent.Create('go'); T.DispatchEvent(Ev); Ev.Free;
    Check(GCalls = 1, 'listener removed after abort');
  finally
    T.Free; Ctl.Free;
  end;

  // ---- already-aborted signal: listener never added ----
  Ctl := TGpAbortController.Create;
  T := TTarget.Create;
  try
    Ctl.Abort;
    GCalls := 0;
    T.AddEventListener('go', IncCalls, False, False, False, Ctl.Signal);
    Ev := TGpEvent.Create('go'); T.DispatchEvent(Ev); Ev.Free;
    Check(GCalls = 0, 'no listener added for already-aborted signal');
  finally
    T.Free; Ctl.Free;
  end;

  // ---- 'abort' event fires on signal ----
  Ctl := TGpAbortController.Create;
  try
    GAborts := 0;
    Ctl.Signal.AddEventListener('abort', IncAborts);
    Ctl.Abort;
    Check(GAborts = 1, 'abort event fires once on signal');
    Ctl.Abort; // idempotent
    Check(GAborts = 1, 'second abort no-op');
  finally
    Ctl.Free;
  end;

  // ---- signal-less listener unaffected by other signals' abort ----
  Ctl := TGpAbortController.Create;
  T := TTarget.Create;
  try
    GCalls := 0;
    T.AddEventListener('go', IncCalls); // no signal
    Ctl.Abort;
    Ev := TGpEvent.Create('go'); T.DispatchEvent(Ev); Ev.Free;
    Check(GCalls = 1, 'listener without signal survives abort');
  finally
    T.Free; Ctl.Free;
  end;

  // ---- capture listeners tracked separately ----
  Ctl := TGpAbortController.Create;
  T := TTarget.Create;
  try
    GCalls := 0;
    T.AddEventListener('go', IncCalls, True, False, False, Ctl.Signal); // capture
    Ctl.Abort;
    // after abort, both capture listener removed; dispatch at-target would... nothing
    Ev := TGpEvent.Create('go'); T.DispatchEvent(Ev); Ev.Free;
    Check(GCalls = 0, 'capture listener removed on abort');
  finally
    T.Free; Ctl.Free;
  end;

  // ---- target freed before abort: safe ----
  Ctl := TGpAbortController.Create;
  T := TTarget.Create;
  GCalls := 0;
  T.AddEventListener('go', IncCalls, False, False, False, Ctl.Signal);
  T.Free;            // destroys target; unregisters
  Ctl.Abort;         // must not touch freed target
  Ctl.Free;
  Check(GCalls = 0, 'freed target safe');

  // ---- controller freed aborts + cleans up ----
  Ctl := TGpAbortController.Create;
  T := TTarget.Create;
  try
    GCalls := 0;
    T.AddEventListener('go', IncCalls, False, False, False, Ctl.Signal);
    Ctl.Free; // aborts + frees signal
    Ev := TGpEvent.Create('go'); T.DispatchEvent(Ev); Ev.Free;
    Check(GCalls = 0, 'controller free removes listeners');
  finally
    T.Free;
  end;

  Writeln('GpAbortControllerTests PASS');
end.
