{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpJsScopeTests;

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

uses
  System.SysUtils,
  Gp.Js.Value in '..\..\src\Gp.Js\Gp.Js.Value.pas',
  Gp.Js.GC in '..\..\src\Gp.Js\Gp.Js.GC.pas',
  Gp.EventLoop in '..\..\src\Gp.Base\Gp.EventLoop.pas',
  Gp.Collections in '..\..\src\Gp.Base\Gp.Collections.pas',
  Gp.Js.Objects in '..\..\src\Gp.Js\Gp.Js.Objects.pas',
  Gp.Js.Scope in '..\..\src\Gp.Js\Gp.Js.Scope.pas';

{ Standalone scope API (unregistered scopes, owner-Freed) below is a
  deliberate layer: it pins the Pascal-direct contract. The heap-backed
  section at the end pins constructor registration into a current heap
  (the execution path is covered by GpJs44c*Tests). }

procedure Check(Condition: Boolean; const Name: string);
begin
  if not Condition then
  begin
    Writeln('FAIL ', Name);
    Halt(1);
  end;
end;

var
  Parent, Child: IGpJsScope;
  V: TGpJsValue;
  Heap: TGpJsGCHeap;
  PrevHeap: TGpJsGCHeap;
  HParent, HChild: IGpJsScope;
  HObj: TGpJsObject;
  HeapBefore: Integer;
begin
  ReportMemoryLeaksOnShutdown := True;
  Parent := TGpJsScope.Create;
  try
    Child := Parent.CreateChild;
    try
      Check(Parent.Parent = nil, 'root parent');
      Check(Child.Parent = Parent, 'child parent');
      Check(Parent.BindingCount = 0, 'empty parent');
      Check(Child.BindingCount = 0, 'empty child');

      Parent.Define('x', TGpJsValue.MakeNumber(1));
      Check(Parent.Has('x'), 'parent has local');
      Check(Child.Has('x'), 'child sees parent');
      Check(Parent.BindingCount = 1, 'parent count');
      Check(Child.BindingCount = 0, 'child count');

      Check(Child.TryGet('x', V), 'child try get parent');
      Check(V.Number = 1, 'child parent value');
      Check(not Child.TryGetLocal('x', V), 'child try get local missing');
      Check(V.IsUndefined, 'child local missing undefined');
      Check(Parent.TryGetLocal('x', V), 'parent try get local');
      Check(V.Number = 1, 'parent local value');

      Child.Define('x', TGpJsValue.MakeNumber(2));
      Check(Child.TryGet('x', V), 'child shadow');
      Check(V.Number = 2, 'child shadow value');
      Check(Child.TryGetLocal('x', V), 'child local shadow');
      Check(V.Number = 2, 'child local shadow value');
      Check(Parent.TryGet('x', V), 'parent unchanged shadow');
      Check(V.Number = 1, 'parent shadow value');

      Check(Child.Assign('x', TGpJsValue.MakeNumber(3)), 'assign child local');
      Check(Child.TryGet('x', V), 'assigned child');
      Check(V.Number = 3, 'assigned child value');
      Check(Parent.TryGet('x', V), 'parent unchanged assign child');
      Check(V.Number = 1, 'parent unchanged assign child value');

      Check(not Child.Assign('x2', TGpJsValue.MakeString('no')), 'assign missing returns false');
      Check(not Child.Has('x2'), 'assign missing no define');
      Check(not Parent.Has('x2'), 'assign missing parent no define');

      Child.Define('y', TGpJsValue.MakeBoolean(True));
      Check(Child.Assign('y', TGpJsValue.MakeBoolean(False)), 'assign local');
      Check(Child.TryGet('y', V), 'assigned local');
      Check(not V.BooleanValue, 'assigned local value');

      Parent.Define('z', TGpJsValue.MakeNumber(9));
      Check(Child.Assign('z', TGpJsValue.MakeNumber(10)), 'assign parent from child');
      Check(Parent.TryGet('z', V), 'assigned parent');
      Check(V.Number = 10, 'assigned parent value');
      Check(Child.TryGet('z', V), 'child sees assigned parent');
      Check(V.Number = 10, 'child sees assigned parent value');

      Check(not Child.Delete('z'), 'delete child does not delete parent');
      Check(Child.Has('z'), 'child sees parent after child delete');
      Check(Parent.Delete('z'), 'delete parent local');
      Check(not Parent.Has('z'), 'deleted parent missing');
      Check(not Child.Has('z'), 'child missing after parent delete');

      Child.Define('temp', TGpJsValue.MakeUndefined);
      Check(Child.Delete('temp'), 'delete child local');
      Check(not Child.Has('temp'), 'deleted child local missing');
      Check(not Child.Delete('temp'), 'delete missing');

      Child.Clear;
      Check(Child.BindingCount = 0, 'child clear');
      Check(Parent.BindingCount = 1, 'child clear does not clear parent');
    finally
      Child := nil;
    end;
  finally
    Parent := nil;
  end;

  // ---- heap-backed: constructor registration + reclaim ----
  Heap := TGpJsGCHeap.Create;
  PrevHeap := GpJsPushGCHeap(Heap);
  try
    HParent := TGpJsScope.Create(nil);
    HChild := HParent.CreateChild;
    Check(HParent.GCOwned and HChild.GCOwned, 'scopes heap-owned under current heap');
    Check(Heap.IsRegistered(HParent.GCSelf) and Heap.IsRegistered(HChild.GCSelf),
      'scopes registered at construction');
    HObj := TGpJsObject.Create;
    HChild.Define('o', TGpJsValue.MakeObject(HObj));
    Heap.AddRoot(HParent);
    HeapBefore := Heap.RegisteredCount;
    Check(HeapBefore = 3, 'parent+child+object registered');
    Heap.CollectAll; // child is not traced from parent: swept with its binding
    Check(Heap.RegisteredCount = 1, 'unrooted child scope and its object reclaimed');
    Check(Heap.IsRegistered(HParent.GCSelf), 'rooted parent survives');
    HChild := nil;
    HObj := nil; // reclaimed: never touch again
    Heap.RemoveRoot(HParent);
    Heap.CollectAll;
    Check(Heap.RegisteredCount = 0, 'parent reclaimed after unroot');
    HParent := nil;
  finally
    GpJsPopGCHeap(PrevHeap);
    Heap.Free;
  end;

  Writeln('GpJsScopeTests PASS');
end.
