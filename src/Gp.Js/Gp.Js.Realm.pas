{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

unit Gp.Js.Realm;

{$ALIGN 8}
{$MINENUMSIZE 4}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

interface

uses
  Gp.EventLoop,
  Gp.Js.Builtins,
  Gp.Js.GC,
  Gp.Js.Objects,
  Gp.Js.Scope,
  Gp.Js.Value;

const
  GpJsRealmUnitVersion = 1;

type
  TGpJsRealm = class
  private
    FGlobalObject: TGpJsObject;
    FGlobalScope: IGpJsScope;
    FHeap: TGpJsGCHeap;
    FBuiltins: TGpJsBuiltins;
    function GetEventLoop: TGpEventLoop;
  public
    constructor Create;
    destructor Destroy; override;
    property GlobalObject: TGpJsObject read FGlobalObject;
    property GlobalScope: IGpJsScope read FGlobalScope;
    // 44.c.1: this realm's GC heap (globals registered and rooted).
    property Heap: TGpJsGCHeap read FHeap;
    // 44.f: installed built-in constructors/prototypes.
    property Builtins: TGpJsBuiltins read FBuiltins;
    // 45: this realm's job/timer loop (the heap's loop, created
    // lazily; promises, microtasks and timers pump through it).
    property EventLoop: TGpEventLoop read GetEventLoop;
  end;

implementation

constructor TGpJsRealm.Create;
var
  PrevHeap: TGpJsGCHeap;
begin
  inherited Create;
  FHeap := TGpJsGCHeap.Create;
  // Creation inside a running evaluation must not register the
  // globals into that evaluation's heap; register explicitly below.
  PrevHeap := GpJsPushGCHeap(nil);
  try
    FGlobalObject := TGpJsObject.Create;
    FGlobalScope := TGpJsScope.Create;
  finally
    GpJsPopGCHeap(PrevHeap);
  end;
  FHeap.Register(FGlobalObject);
  FHeap.Register(FGlobalScope);
  FHeap.AddRoot(FGlobalObject);
  FHeap.AddRoot(FGlobalScope);
  FGlobalScope.Define('globalThis', TGpJsValue.MakeObject(FGlobalObject));
  // 44.d: top-level `this` is the global object (script semantics);
  // `this` keyword resolution walks the scope chain to here.
  FGlobalScope.Define('this', TGpJsValue.MakeObject(FGlobalObject));
  // 44.f: built-ins (constructors, prototypes, Math/JSON, globals),
  // created under this realm's heap and rooted through the globals.
  TGpJsBuiltins.Install(FHeap, FGlobalScope, FGlobalObject, FBuiltins);
end;

function TGpJsRealm.GetEventLoop: TGpEventLoop;
begin
  Result := FHeap.EventLoop;
end;

destructor TGpJsRealm.Destroy;
begin
  // Releasing the heap drops the pool references; the globals are
  // heap-owned and die with them (never raw-Freed here).
  FHeap.Free;
  FBuiltins.Free;
  FBuiltins := nil;
  FGlobalObject := nil;
  FGlobalScope := nil;
  inherited Destroy;
end;

end.
