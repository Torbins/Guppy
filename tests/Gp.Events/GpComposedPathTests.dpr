{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpComposedPathTests;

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
  TTarget = class(TGpEventTarget)
  private
    FParent: TGpEventTarget;
  public
    constructor Create(AParent: TGpEventTarget = nil); reintroduce;
    function ParentEventTarget: TGpEventTarget; override;
  end;

constructor TTarget.Create(AParent: TGpEventTarget);
begin inherited Create; FParent := AParent; end;

function TTarget.ParentEventTarget: TGpEventTarget;
begin Result := FParent; end;

var
  Root, Mid, Leaf: TTarget;
  Ev: TGpEvent;
  P: TArray<TObject>;
  SeenLen, FirstIsTarget, LastIsRoot, SeenOrder: Integer;

procedure OnGo(const E: TGpEvent);
var Q: TArray<TObject>;
begin
  Q := E.ComposedPath;
  SeenLen := Length(Q);
  if (Length(Q) >= 1) and (Q[0] = E.Target) then FirstIsTarget := 1;
  if (Length(Q) >= 1) and (Q[High(Q)] = Root) then LastIsRoot := 1;
  if (Length(Q) = 3) and (Q[0] = Leaf) and (Q[1] = Mid) and (Q[2] = Root) then SeenOrder := 1;
end;

begin
  ReportMemoryLeaksOnShutdown := True;
  Root := TTarget.Create(nil);
  Mid := TTarget.Create(Root);
  Leaf := TTarget.Create(Mid);
  try
    SeenLen := -1; FirstIsTarget := 0; LastIsRoot := 0; SeenOrder := 0;
    Leaf.AddEventListener('go', OnGo);
    Ev := TGpEvent.Create('go', True); // bubbles
    try
      Leaf.DispatchEvent(Ev);
      // available inside listener
      Check(SeenLen = 3, 'composedPath length inside listener');
      Check(FirstIsTarget = 1, 'first = target');
      Check(LastIsRoot = 1, 'last = root');
      Check(SeenOrder = 1, 'order target->root');
      // available after dispatch
      P := Ev.ComposedPath;
      Check(Length(P) = 3, 'composedPath after dispatch');
      Check(P[0] = Leaf, 'after first');
      Check(P[1] = Mid, 'after mid');
      Check(P[2] = Root, 'after root');
    finally
      Ev.Free;
    end;

    // single-node event: path length 1
    Root.RemoveAllEventListeners;
    SeenLen := -1;
    Root.AddEventListener('go', OnGo);
    Ev := TGpEvent.Create('go');
    try
      Root.DispatchEvent(Ev);
      Check(SeenLen = 1, 'single node path len 1');
      Check(Length(Ev.ComposedPath) = 1, 'single after');
    finally
      Ev.Free;
    end;
  finally
    Root.Free; Mid.Free; Leaf.Free;
  end;

  Writeln('GpComposedPathTests PASS');
end.
