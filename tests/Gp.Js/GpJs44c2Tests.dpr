{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpJs44c2Tests;

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

{ 44.c.2: generations, remembered set, minor GC, boundary triggers
  (ADR-0008). Staged: collection only at execution boundaries or
  manual calls between executions (Pascal locals are not traced);
  evaluator registries are still roots (44.c.3); no incremental or
  compacting collection. }

uses
  System.Math,
  System.SysUtils,
  Gp.Base in '..\..\src\Gp.Base\Gp.Base.pas',
  Gp.Unicode in '..\..\src\Gp.Base\Gp.Unicode.pas',
  Gp.UnicodeTables in '..\..\src\Gp.Base\Gp.UnicodeTables.pas',
  Gp.Js in '..\..\src\Gp.Js\Gp.Js.pas',
  Gp.Js.Value in '..\..\src\Gp.Js\Gp.Js.Value.pas',
  Gp.Js.Parser in '..\..\src\Gp.Js\Gp.Js.Parser.pas',
  Gp.Collections in '..\..\src\Gp.Base\Gp.Collections.pas',
  Gp.Js.GC in '..\..\src\Gp.Js\Gp.Js.GC.pas',
  Gp.Js.Objects in '..\..\src\Gp.Js\Gp.Js.Objects.pas',
  Gp.Js.Scope in '..\..\src\Gp.Js\Gp.Js.Scope.pas',
  Gp.Js.Realm in '..\..\src\Gp.Js\Gp.Js.Realm.pas',
  Gp.EventLoop in '..\..\src\Gp.Base\Gp.EventLoop.pas',
  Gp.Js.Promise in '..\..\src\Gp.Js\Gp.Js.Promise.pas',
  Gp.Js.Environment in '..\..\src\Gp.Js\Gp.Js.Environment.pas',
  Gp.Js.Functions in '..\..\src\Gp.Js\Gp.Js.Functions.pas',
  Gp.Js.Evaluator in '..\..\src\Gp.Js\Gp.Js.Evaluator.pas',
  Gp.Js.RegExp in '..\..\src\Gp.Js\Gp.Js.RegExp.pas',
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
  Heap: TGpJsGCHeap;
  PrevHeap: TGpJsGCHeap;
  Root, Young1, OldSrc, Young3, YoungObj: TGpJsObject;
  RootScope: TGpJsScope;
  V: TGpJsValue;
  I, Reclaimed, Before: Integer;
  Realm: TGpJsRealm;
  Env: IGpJsEnvironment;
  R: TGpJsEvalResult;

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

procedure CheckExecNum(const Source: string; const Expected: Double; const Name: string);
var
  Res: TGpJsValue;
begin
  Res := ExecOk(Source);
  if (Res.Kind <> gpJsValueNumber) or (not SameValue(Res.Number, Expected, 1.0e-9)) then
  begin
    Writeln('FAIL ', Name, ': got ', Res.ToJsString);
    Halt(1);
  end;
end;

begin
  ReportMemoryLeaksOnShutdown := True;

  // ---- promotion through roots; orphan young reclaimed by minor ----
  Heap := TGpJsGCHeap.Create;
  PrevHeap := GpJsPushGCHeap(Heap);
  try
    Root := TGpJsObject.Create;
    Young1 := TGpJsObject.Create;
    Root.SetProperty('y', TGpJsValue.MakeObject(Young1));
    TGpJsObject.Create; // unrooted; owned by the heap
    Check(Heap.GenerationOf(Root) = 0, 'root starts young');
    Check(Heap.GenerationOf(Young1) = 0, 'child starts young');
    Heap.AddRoot(Root);
    Reclaimed := Heap.CollectYoung;
    Check(Reclaimed = 1, 'minor reclaims orphan young');
    Check(Heap.GenerationOf(Root) = 1, 'root promoted');
    Check(Heap.GenerationOf(Young1) = 1, 'rooted young promoted');
    Check(Heap.YoungCount = 0, 'no young left after minor');

    // ---- remembered set: old source (unrooted) keeps young alive ----
    OldSrc := TGpJsObject.Create;
    Heap.AddRoot(OldSrc);
    Check(Heap.CollectYoung = 0, 'promote old source');
    Check(Heap.GenerationOf(OldSrc) = 1, 'source is old');
    Young3 := TGpJsObject.Create;
    OldSrc.SetProperty('y', TGpJsValue.MakeObject(Young3)); // barrier store
    Heap.RemoveRoot(OldSrc);
    Reclaimed := Heap.CollectYoung;
    Check(Reclaimed = 0, 'minor reclaims nothing through remembered set');
    Check(Heap.GenerationOf(Young3) = 1,
      'young stored into old survives via remembered set');
    Check(Heap.IsRegistered(OldSrc), 'old source untouched by minor');
    Heap.CollectAll;
    // (No IsRegistered on the reclaimed pair: TObject-keyed lookup
    // would hash through the freed instance.)
    Check(Heap.RegisteredCount = 2, 'major reclaims old source pair');
    Check(Heap.IsRegistered(Root), 'rooted pair survives major');

    // ---- scope define barrier ----
    RootScope := TGpJsScope.Create(nil);
    Heap.AddRoot(RootScope);
    Check(Heap.CollectYoung = 0, 'promote scope');
    Check(Heap.GenerationOf(RootScope) = 1, 'scope is old');
    YoungObj := TGpJsObject.Create;
    RootScope.Define('y', TGpJsValue.MakeObject(YoungObj)); // barrier store
    Heap.RemoveRoot(RootScope);
    Heap.CollectYoung;
    Check(Heap.GenerationOf(YoungObj) = 1,
      'young bound in old scope survives via remembered set');
    Heap.CollectAll;
    Check(Heap.RegisteredCount = 2, 'major reclaims scope pair');

    Heap.RemoveRoot(Root);
    Reclaimed := Heap.CollectAll;
    Check(Reclaimed = 2, 'rooted pair reclaimed at end');
    Check(Heap.RegisteredCount = 0, 'heap empty');
  finally
    GpJsPopGCHeap(PrevHeap);
    Heap.Free;
  end;

  // ---- threshold trigger (CollectIfNeeded) ----
  Heap := TGpJsGCHeap.Create;
  PrevHeap := GpJsPushGCHeap(Heap);
  try
    Heap.YoungThreshold := 8;
    for I := 1 to 20 do
      TGpJsObject.Create; // owned by the heap
    Check(Heap.YoungCount = 20, 'twenty young accumulated');
    Reclaimed := Heap.CollectIfNeeded;
    Check(Reclaimed = 20, 'threshold minor reclaims garbage');
    Check(Heap.YoungCount = 0, 'young drained');

    Root := TGpJsObject.Create;
    Heap.AddRoot(Root);
    Heap.OldThreshold := 0;
    Heap.CollectAll;
    TGpJsObject.Create;
    Check(Heap.CollectIfNeeded = 0, 'major collection waits for old generation growth');
    Check(Heap.YoungCount = 1, 'safe point does not repeat an unnecessary major collection');
  finally
    GpJsPopGCHeap(PrevHeap);
    Heap.Free;
  end;

  // ---- JS level: old->young escape and interpreter safe points ----
  Realm := TGpJsRealm.Create;
  Env := TGpJsEnvironment.Create(Realm);
  Realm.Heap.Register(Env);
  Realm.Heap.Register(Env.Scope);
  Realm.Heap.AddRoot(Env);
  try
    ExecOk('var keep = {};');
    Realm.Heap.CollectYoung;
    V := ExecOk('keep');
    Check(V.IsObject and (Realm.Heap.GenerationOf(V.ObjectValue as TGpJsObject) = 1),
      'keep promoted by minor');
    ExecOk('keep.child = {}; keep.child.grand = {};');
    Realm.Heap.CollectYoung;
    V := ExecOk('keep.child.grand');
    Check(V.IsObject and (Realm.Heap.GenerationOf(V.ObjectValue as TGpJsObject) = 1),
      'young escape chain promoted through remembered set');
    CheckExecNum('keep.child === keep.child ? 1 : 0', 1, 'identity intact');

    Realm.Heap.YoungThreshold := 16;
    Realm.Heap.CollectAll;
    Before := Realm.Heap.RegisteredCount;
    ExecOk('function work() { for (var i = 0; i < 200; i++) { ({v: i}); } } work();');
    Check(Realm.Heap.RegisteredCount < Before + 100,
      'loop garbage reclaimed within one execution');
    CheckExecNum('[{v: 42}, work()][0].v', 42,
      'collection does not run inside an untraced expression');
    Realm.Heap.YoungThreshold := 0;
    V := ExecOk('({v: 42}); var waste = {}; var waste = {};');
    var CompletionObject: IGpJsObject;
    var PropertyValue: TGpJsValue;
    Check(Supports(V.ObjectValue, IGpJsObject, CompletionObject) and
      CompletionObject.TryGet('v', PropertyValue) and (PropertyValue.Number = 42),
      'statement completion survives collection before the next statement');
    CompletionObject := nil;
    V := TGpJsValue.MakeUndefined;
    Realm.Heap.YoungThreshold := 16;
    CheckExecNum('var total = 0; for (var item of [{v: 21}, {v: 21}]) ' +
      '{ work(); total += item.v; } total;', 42, 'iterator survives nested collections');
    Realm.Heap.CollectAll;
    Before := Realm.Heap.RegisteredCount;
    CheckExecNum('function* combinations() { for (var i = 0; i < 4; i++) yield i; } ' +
      'var count = 0; for (var combination of combinations()) { work(); count++; } count;',
      4, 'statement-position yields survive automatic collection');
    Check(Realm.Heap.RegisteredCount < Before + 300,
      'collection proceeds while audited generator frames are suspended');
    CheckExecNum('function* suspended() { return [{v: 42}, yield 1][0].v; } ' +
      'var g = suspended(); g.next(); work(); g.next().value;', 42,
      'automatic collection defers for an untraced suspended expression');
    CheckExecNum('keep.child.grand === keep.child.grand ? 1 : 0', 1,
      'tenured graph intact after trigger');
  finally
    Realm.Heap.RemoveRoot(Env);
    Env := nil; // heap owns the registered env/scope now; Realm frees them
    Realm.Free;
  end;

  Writeln('GpJs44c2Tests PASS');
end.
