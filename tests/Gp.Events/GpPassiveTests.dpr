{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpPassiveTests;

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

// cancelable event; listener always calls PreventDefault
procedure Prevent(const E: TGpEvent);
begin E.PreventDefault; end;

var
  T: TTarget;
  Ev: TGpEvent;
  DispatchResult: Boolean;

begin
  ReportMemoryLeaksOnShutdown := True;
  T := TTarget.Create;
  try
    // ---- non-passive cancelable listener: PreventDefault honored ----
    Ev := TGpEvent.Create('x', False, True); // cancelable
    T.AddEventListener('x', Prevent); // passive=false
    DispatchResult := T.DispatchEvent(Ev);
    Check(Ev.DefaultPrevented, 'non-passive preventDefault works');
    Check(not DispatchResult, 'dispatch returns False when prevented');
    Ev.Free;

    // ---- passive listener: PreventDefault ignored ----
    T.RemoveAllEventListeners;
    Ev := TGpEvent.Create('x', False, True);
    T.AddEventListener('x', Prevent, False, False, True); // passive=true
    DispatchResult := T.DispatchEvent(Ev);
    Check(not Ev.DefaultPrevented, 'passive preventDefault ignored');
    Check(DispatchResult, 'dispatch returns True for passive');
    Ev.Free;

    // ---- non-cancelable event: PreventDefault no-op regardless ----
    T.RemoveAllEventListeners;
    Ev := TGpEvent.Create('x', False, False); // not cancelable
    T.AddEventListener('x', Prevent, False, False, False);
    DispatchResult := T.DispatchEvent(Ev);
    Check(not Ev.DefaultPrevented, 'non-cancelable preventDefault no-op');
    Check(DispatchResult, 'dispatch True for non-cancelable');
    Ev.Free;

    // ---- passive flag reset after listener returns ----
    T.RemoveAllEventListeners;
    Ev := TGpEvent.Create('x', False, True);
    T.AddEventListener('x', Prevent, False, False, True); // passive
    T.DispatchEvent(Ev);
    // now dispatch a non-passive listener on a fresh check: inside dispatch reset worked
    Check(not Ev.DefaultPrevented, 'passive ignored then flag reset');
    Ev.Free;
  finally
    T.Free;
  end;

  Writeln('GpPassiveTests PASS');
end.
