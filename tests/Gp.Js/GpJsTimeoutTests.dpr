{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpJsTimeoutTests;

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

{ Cooperative execution deadline (TGpJsGCHeap.SetExecutionDeadline):
  evaluator checks at EvalNode/ExecStmt entries abort infinite
  loops as an infrastructure failure (sticky, uncatchable), across
  generator/async body threads of the same heap. Staged: parser and
  native (incl. RegExp) spins never re-enter the evaluator. }

uses
  Winapi.Windows,
  System.SysUtils,
  Gp.Base in '..\..\src\Gp.Base\Gp.Base.pas',
  Gp.Unicode in '..\..\src\Gp.Base\Gp.Unicode.pas',
  Gp.UnicodeTables in '..\..\src\Gp.Base\Gp.UnicodeTables.pas',
  Gp.Js in '..\..\src\Gp.Js\Gp.Js.pas',
  Gp.Js.Value in '..\..\src\Gp.Js\Gp.Js.Value.pas',
  Gp.Js.Parser in '..\..\src\Gp.Js\Gp.Js.Parser.pas',
  Gp.Collections in '..\..\src\Gp.Base\Gp.Collections.pas',
  Gp.Js.GC in '..\..\src\Gp.Js\Gp.Js.GC.pas',
  Gp.Js.RegExp in '..\..\src\Gp.Js\Gp.Js.RegExp.pas',
  Gp.Js.Objects in '..\..\src\Gp.Js\Gp.Js.Objects.pas',
  Gp.Js.Scope in '..\..\src\Gp.Js\Gp.Js.Scope.pas',
  Gp.Js.Realm in '..\..\src\Gp.Js\Gp.Js.Realm.pas',
  Gp.EventLoop in '..\..\src\Gp.Base\Gp.EventLoop.pas',
  Gp.Js.Promise in '..\..\src\Gp.Js\Gp.Js.Promise.pas',
  Gp.Js.Environment in '..\..\src\Gp.Js\Gp.Js.Environment.pas',
  Gp.Js.Functions in '..\..\src\Gp.Js\Gp.Js.Functions.pas',
  Gp.Js.Evaluator in '..\..\src\Gp.Js\Gp.Js.Evaluator.pas',
  Gp.Js.Builtins in '..\..\src\Gp.Js\Gp.Js.Builtins.pas';

procedure Check(Condition: Boolean; const Name: string);
begin
  if not Condition then
  begin
    Writeln('FAIL ', Name);
    Halt(1);
  end;
end;

var
  Realm: TGpJsRealm;
  Env: IGpJsEnvironment;
  Heap: TGpJsGCHeap;
  R: TGpJsEvalResult;

procedure Arm(const AMs: Integer);
begin
  Heap.SetExecutionDeadline(Int64(GetTickCount64) + AMs);
end;

procedure Disarm;
begin
  Heap.ClearExecutionDeadline;
end;

function ExecOk(const Source: string): TGpJsValue;
begin
  R := TGpJsEvaluator.ExecSource(Source, Env);
  if not R.IsOk then
  begin
    Writeln('FAIL exec ', Source, ': ', R.Error.Message);
    Halt(1);
  end;
  Result := R.Value;
end;

procedure CheckExecNum(const Source: string; const Expected: Double;
  const Name: string);
var
  Res: TGpJsValue;
begin
  Res := ExecOk(Source);
  if (Res.Kind <> gpJsValueNumber) or (Res.Number <> Expected) then
  begin
    Writeln('FAIL ', Name, ': got ', Res.ToJsString);
    Halt(1);
  end;
end;

// Runs Source expecting deadline expiry: infrastructure failure,
// sticky timed-out flag, and wall time far below a hung run.
procedure CheckTimeout(const Source, Name: string; const AMs: Integer = 250);
var
  T0: UInt64;
  Elapsed: UInt64;
begin
  Arm(AMs);
  T0 := GetTickCount64;
  R := TGpJsEvaluator.ExecSource(Source, Env);
  Elapsed := GetTickCount64 - T0;
  Check(not R.IsOk, Name + ' (no Ok result)');
  Check(Heap.ExecutionTimedOut, Name + ' (timed-out flag): ' + R.Error.Message);
  Check(Elapsed < 4000, Name + ' (returned promptly, ms=' +
    IntToStr(Int64(Elapsed)) + ')');
  Disarm;
  Check(not Heap.ExecutionTimedOut, Name + ' (clear resets flag)');
end;

begin
  ReportMemoryLeaksOnShutdown := True;

  Realm := TGpJsRealm.Create;
  Env := TGpJsEnvironment.Create(Realm);
  try
    Heap := Env.Heap;
    Check(Heap <> nil, 'heap available');
    Check(not Heap.ExecutionExpired, 'no deadline by default');

    // Finite work under a generous deadline completes normally.
    Arm(5000);
    CheckExecNum('var sT = 0; for (var iT = 0; iT < 100000; iT++) sT += iT; sT',
      4999950000, 'finite loop under deadline');
    Check(not Heap.ExecutionTimedOut, 'finite loop not timed out');
    Disarm;

    // Infinite loops of each shape abort at the deadline.
    CheckTimeout('while (true) {}', 'while(true)');
    CheckTimeout('for (;;) {}', 'for(;;)');
    CheckTimeout('do {} while (true);', 'do-while(true)');
    CheckTimeout('function spinT() { while (true) {} } spinT();',
      'infinite loop in called function');

    // The env stays usable after a timeout once disarmed.
    CheckExecNum('40 + 2', 42, 'env usable after timeout');

    // Expiry is not catchable: the catch handler must not run.
    CheckExecNum('var caughtT = false; caughtT ? 1 : 0', 0, 'catch marker init');
    Arm(250);
    R := TGpJsEvaluator.ExecSource(
      'try { while (true) {} } catch (e) { caughtT = true; }', Env);
    Check(not R.IsOk, 'try/catch timeout (no Ok result)');
    Check(Heap.ExecutionTimedOut, 'try/catch timeout (flag)');
    Disarm;
    var CaughtRes := ExecOk('caughtT');
    Check((CaughtRes.Kind = gpJsValueBoolean) and not CaughtRes.BooleanValue,
      'try/catch timeout (handler did not run)');

    // An already-past deadline expires on the first check.
    Heap.SetExecutionDeadline(1);
    R := TGpJsEvaluator.ExecSource('1 + 1', Env);
    Check(not R.IsOk, 'past deadline (no Ok result)');
    Check(Heap.ExecutionTimedOut, 'past deadline (flag)');
    Disarm;

    // Generator body thread observes the same heap deadline.
    CheckTimeout('function* gT() { while (true) yield 1; } ' +
      'for (var xT of gT()) {}', 'infinite generator for-of', 500);

    // Async first segment runs on its own thread; the segment
    // aborts at the deadline and rejects instead of spinning.
    Arm(500);
    var T0A := GetTickCount64;
    R := TGpJsEvaluator.ExecSource(
      'async function aT() { while (true) {} } aT();', Env);
    Check(GetTickCount64 - T0A < 4000, 'async timeout (returned promptly)');
    Check(Heap.ExecutionTimedOut, 'async timeout (flag)');
    Disarm;

    // Self-queueing microtasks stop re-enqueueing after expiry,
    // so the boundary drain terminates.
    Arm(500);
    var T0M := GetTickCount64;
    R := TGpJsEvaluator.ExecSource(
      'function hT() { Promise.resolve().then(hT); } ' +
      'Promise.resolve().then(hT);', Env);
    Check(GetTickCount64 - T0M < 4000, 'microtask timeout (returned promptly)');
    Check(Heap.ExecutionTimedOut, 'microtask timeout (flag)');
    Disarm;

    // No deadline: finite work unaffected.
    CheckExecNum('1 + 1', 2, 'no deadline finite');
  finally
    Disarm;
    Env := nil;
    Realm.Free;
  end;

  Writeln('GpJsTimeoutTests PASS');
end.
