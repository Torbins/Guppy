{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

unit Gp.Js.Environment;

{$ALIGN 8}
{$MINENUMSIZE 4}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

interface

uses
  Gp.Js.GC,
  Gp.Js.Realm,
  Gp.Js.Scope,
  Gp.Js.Value;

const
  GpJsEnvironmentUnitVersion = 1;

type
  // Environment API for interface-typed holders: all interaction goes
  // through this interface (construct via TGpJsEnvironment.Create).
  // Extends the GC-object interface. Releases are by nil assignment,
  // never .Free, once the env is heap-registered/rooted (ARC).
  IGpJsEnvironment = interface(IGpJsGCObject)
    ['{C44C0004-0001-4001-9001-000000000001}']
    function CreateChild: IGpJsEnvironment;
    function TryGet(const Name: string; out Value: TGpJsValue): Boolean;
    function TryGetLocal(const Name: string; out Value: TGpJsValue): Boolean;
    procedure Define(const Name: string; const Value: TGpJsValue);
    procedure DefineConst(const Name: string; const Value: TGpJsValue);
    function Assign(const Name: string; const Value: TGpJsValue): Boolean;
    function Has(const Name: string): Boolean;
    function Delete(const Name: string): Boolean;
    procedure Shutdown;
    function GetRealm: TGpJsRealm;
    function GetScope: IGpJsScope;
    function GetHeap: TGpJsGCHeap;
    property Realm: TGpJsRealm read GetRealm;
    property Scope: IGpJsScope read GetScope;
    property Heap: TGpJsGCHeap read GetHeap;
  end;

  // 44.c.1: interfaced GC object tracing its scope edge. The scope
  // is freed by the environment only when no GC heap owns it.
  TGpJsEnvironment = class(TInterfacedObject, IGpJsEnvironment, IGpJsGCObject)
  private
    FRealm: TGpJsRealm;
    FScope: IGpJsScope; // interface field keeps the scope alive for the env's life
    FGCHeap: TGpJsGCHeap;
    // Realm-less trees own one heap (lazily materialized by Heap,
    // shared with children via FInheritedHeap); realm envs use the
    // realm heap. FOwnHeap is freed by this env's destructor only.
    FOwnHeap: TGpJsGCHeap;
    FInheritedHeap: TGpJsGCHeap;
    FDestroying: Boolean;
    function GetRealm: TGpJsRealm;
    function GetScope: IGpJsScope;
    function GetHeap: TGpJsGCHeap;
  public
    constructor Create(ARealm: TGpJsRealm; AParentScope: IGpJsScope = nil);
    constructor CreateFrame(ARealm: TGpJsRealm; const AParentScope: IGpJsScope);
    // 44.f completion: an environment whose scope IS the given
    // scope (for global eval: declarations land in that scope).
    class function FromScope(const AScope: IGpJsScope): IGpJsEnvironment; static;
    destructor Destroy; override;
    function CreateChild: IGpJsEnvironment;
    function TryGet(const Name: string; out Value: TGpJsValue): Boolean;
    function TryGetLocal(const Name: string; out Value: TGpJsValue): Boolean;
    procedure Define(const Name: string; const Value: TGpJsValue);
    procedure DefineConst(const Name: string; const Value: TGpJsValue);
    function Assign(const Name: string; const Value: TGpJsValue): Boolean;
    function Has(const Name: string): Boolean;
    function Delete(const Name: string): Boolean;
    property Realm: TGpJsRealm read GetRealm;
    property Scope: IGpJsScope read GetScope;
    // Realm heap, or this tree's own heap for realm-less envs
    // (materialized on first access; env+scope registered+rooted).
    property Heap: TGpJsGCHeap read GetHeap;
    // Releases this tree's own heap (realm-less envs only; no-op for
    // realm envs). The own heap references this env (pool+root), and
    // under ARC .Free on an interfaced object with such outstanding
    // references is invalid — call Shutdown before Free, or simply
    // drop the reference after Shutdown.
    procedure Shutdown;
    function GCSelf: TObject;
    procedure TraceGC(const ATracer: IGpJsGCTracer);
    procedure ClearGCEdges;
    function GCHeap: TGpJsGCHeap;
    procedure GCSetHeap(const AHeap: TGpJsGCHeap);
  end;

implementation

class function TGpJsEnvironment.FromScope(const AScope: IGpJsScope): IGpJsEnvironment;
var
  Env: TGpJsEnvironment;
begin
  Env := TGpJsEnvironment.Create(nil, nil);
  Env.FScope := AScope;
  Env.FInheritedHeap := GpJsCurrentGCHeap;
  if (Env.FInheritedHeap = nil) and (AScope <> nil) then
    Env.FInheritedHeap := AScope.GCHeap;
  Result := Env;
end;

constructor TGpJsEnvironment.Create(ARealm: TGpJsRealm; AParentScope: IGpJsScope);
begin
  inherited Create;
  FRealm := ARealm;
  if AParentScope <> nil then
    FScope := TGpJsScope.Create(AParentScope)
  else if ARealm <> nil then
    FScope := TGpJsScope.Create(ARealm.GlobalScope)
  else
    FScope := TGpJsScope.Create(nil); // realm-less environment: own root scope
  GpJsTryRegisterCurrent(Self);
end;

constructor TGpJsEnvironment.CreateFrame(ARealm: TGpJsRealm;
  const AParentScope: IGpJsScope);
begin
  inherited Create;
  FRealm := ARealm;
  FScope := TGpJsScope.Create(AParentScope);
  // The frame owns its wrapper; closures retain the traced scope.
  FGCHeap := FScope.GCHeap;
end;

procedure TGpJsEnvironment.Shutdown;
var
  H: TGpJsGCHeap;
begin
  if FOwnHeap <> nil then
  begin
    H := FOwnHeap;
    FOwnHeap := nil;
    H.Free; // releases pool/root refs to Self and the scope
  end;
end;

destructor TGpJsEnvironment.Destroy;
begin
  if FDestroying then
    Exit; // recursive _Release while our own heap tears down in Shutdown
  FDestroying := True;
  Shutdown;
  // Releasing this reference destroys the scope when it was the last
  // owner (legacy scopes), or drops ours when a GC pool also owns it.
  FScope := nil;
  inherited Destroy;
end;

function TGpJsEnvironment.GetHeap: TGpJsGCHeap;
begin
  if FRealm <> nil then
    Exit(FRealm.Heap);
  if FInheritedHeap <> nil then
    Exit(FInheritedHeap);
  if FGCHeap <> nil then
    Exit(FGCHeap);
  if FOwnHeap = nil then
  begin
    FOwnHeap := TGpJsGCHeap.Create;
    // Register only if not already registered in another heap
    // (e.g. created during an execution into that execution's heap).
    if FScope.GCHeap = nil then
      FOwnHeap.Register(FScope);
    if GCHeap = nil then
      FOwnHeap.Register(Self);
    FOwnHeap.AddRoot(Self);
  end;
  Result := FOwnHeap;
end;

function TGpJsEnvironment.GCSelf: TObject;
begin
  Result := Self;
end;

procedure TGpJsEnvironment.TraceGC(const ATracer: IGpJsGCTracer);
begin
  if FScope <> nil then
    ATracer.VisitObject(FScope);
end;

procedure TGpJsEnvironment.ClearGCEdges;
begin
  FScope := nil;
end;

function TGpJsEnvironment.GCHeap: TGpJsGCHeap;
begin
  Result := FGCHeap;
end;

procedure TGpJsEnvironment.GCSetHeap(const AHeap: TGpJsGCHeap);
begin
  FGCHeap := AHeap;
end;

function TGpJsEnvironment.GetRealm: TGpJsRealm;
begin
  Result := FRealm;
end;

function TGpJsEnvironment.GetScope: IGpJsScope;
begin
  Result := FScope;
end;

function TGpJsEnvironment.CreateChild: IGpJsEnvironment;
var
  Child: TGpJsEnvironment;
begin
  Child := TGpJsEnvironment.CreateFrame(FRealm, FScope);
  Result := Child;
  // Propagate without materializing: the heap this env tree already
  // registered into (realm heap, or a materialized own heap).
  if FGCHeap <> nil then
    Child.FInheritedHeap := FGCHeap
  else
    Child.FInheritedHeap := FOwnHeap;
  // Calls made outside the evaluator may only have an inherited heap.
  if (Child.FInheritedHeap <> nil) and (Child.FScope.GCHeap = nil) then
    Child.FInheritedHeap.Register(Child.FScope);
  if Child.FGCHeap = nil then
    Child.FGCHeap := Child.FInheritedHeap;
end;

function TGpJsEnvironment.TryGet(const Name: string; out Value: TGpJsValue): Boolean;
begin
  Result := FScope.TryGet(Name, Value);
end;

function TGpJsEnvironment.TryGetLocal(const Name: string; out Value: TGpJsValue): Boolean;
begin
  Result := FScope.TryGetLocal(Name, Value);
end;

procedure TGpJsEnvironment.Define(const Name: string; const Value: TGpJsValue);
begin
  FScope.Define(Name, Value);
end;

procedure TGpJsEnvironment.DefineConst(const Name: string; const Value: TGpJsValue);
begin
  FScope.DefineConst(Name, Value);
end;

function TGpJsEnvironment.Assign(const Name: string; const Value: TGpJsValue): Boolean;
begin
  Result := FScope.Assign(Name, Value);
end;

function TGpJsEnvironment.Has(const Name: string): Boolean;
begin
  Result := FScope.Has(Name);
end;

function TGpJsEnvironment.Delete(const Name: string): Boolean;
begin
  Result := FScope.Delete(Name);
end;

end.
