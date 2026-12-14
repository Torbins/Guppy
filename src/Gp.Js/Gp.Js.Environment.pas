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
  // 44.c.1: interfaced GC object tracing its scope edge. The scope
  // is freed by the environment only when no GC heap owns it.
  TGpJsEnvironment = class(TInterfacedObject, IGpJsGCObject)
  private
    FRealm: TGpJsRealm;
    FScope: TGpJsScope;
    // Keeps the (raw) scope pointer valid for the env's whole life;
    // the pool may be the other owner, never the only one.
    FScopeRef: IGpJsGCObject;
    FGCHeap: TGpJsGCHeap;
  public
    constructor Create(ARealm: TGpJsRealm; AParentScope: TGpJsScope = nil);
    destructor Destroy; override;
    function CreateChild: TGpJsEnvironment;
    function TryGet(const Name: string; out Value: TGpJsValue): Boolean;
    function TryGetLocal(const Name: string; out Value: TGpJsValue): Boolean;
    procedure Define(const Name: string; const Value: TGpJsValue);
    procedure DefineConst(const Name: string; const Value: TGpJsValue);
    function Assign(const Name: string; const Value: TGpJsValue): Boolean;
    function Has(const Name: string): Boolean;
    function Delete(const Name: string): Boolean;
    property Realm: TGpJsRealm read FRealm;
    property Scope: TGpJsScope read FScope;
    function GCSelf: TObject;
    procedure TraceGC(const ATracer: IGpJsGCTracer);
    procedure ClearGCEdges;
    function GCHeap: TGpJsGCHeap;
    procedure GCSetHeap(const AHeap: TGpJsGCHeap);
  end;

implementation

constructor TGpJsEnvironment.Create(ARealm: TGpJsRealm; AParentScope: TGpJsScope);
begin
  inherited Create;
  FRealm := ARealm;
  if AParentScope <> nil then
    FScope := TGpJsScope.Create(AParentScope)
  else if ARealm <> nil then
    FScope := TGpJsScope.Create(ARealm.GlobalScope)
  else
    FScope := TGpJsScope.Create(nil); // realm-less environment: own root scope
  FScopeRef := FScope;
  GpJsTryRegisterCurrent(Self);
end;

destructor TGpJsEnvironment.Destroy;
begin
  // Releasing this reference destroys the scope when it was the last
  // owner (legacy scopes), or drops ours when a GC pool also owns it.
  FScopeRef := nil;
  FScope := nil;
  inherited Destroy;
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
  FScopeRef := nil;
end;

function TGpJsEnvironment.GCHeap: TGpJsGCHeap;
begin
  Result := FGCHeap;
end;

procedure TGpJsEnvironment.GCSetHeap(const AHeap: TGpJsGCHeap);
begin
  FGCHeap := AHeap;
end;

function TGpJsEnvironment.CreateChild: TGpJsEnvironment;
begin
  Result := TGpJsEnvironment.Create(FRealm, FScope);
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
