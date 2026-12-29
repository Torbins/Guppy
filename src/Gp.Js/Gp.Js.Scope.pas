{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

unit Gp.Js.Scope;

{$ALIGN 8}
{$MINENUMSIZE 4}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

interface

uses
  System.Generics.Collections,
  Gp.Js.GC,
  Gp.Js.Value;

const
  GpJsScopeUnitVersion = 1;

type
  // Scope API for interface-typed holders (44.c.3+): all external
  // interaction goes through this interface; the concrete class is
  // only for construction. Extends the GC-object interface.
  IGpJsScope = interface(IGpJsGCObject)
    ['{1DCF6223-4D57-4953-AA9C-2E37264BCE00}']
    function CreateChild: IGpJsScope;
    procedure Define(const Name: string; const Value: TGpJsValue);
    // 43.a: const binding (immutable assignment; Define clears the mark)
    procedure DefineConst(const Name: string; const Value: TGpJsValue);
    function IsConst(const Name: string): Boolean; // local binding only
    // 48: program-level `var`/function bindings mirrored as global-object
    // own properties (evaluator SyncGlobalVar). Marked here so identifier
    // assignment - which updates the scope binding - can re-mirror the
    // property instead of letting the two stores diverge.
    procedure MarkGlobalVar(const Name: string);
    function IsGlobalVarMarked(const Name: string): Boolean; // local only
    // 65.k: lexical (let/const/class) vs non-strict direct-eval
    // introduced global bindings (GlobalDeclarationInstantiation
    // treats the latter as non-restricted, the former as lexical).
    procedure MarkLexical(const Name: string);
    function IsLexical(const Name: string): Boolean; // local only
    procedure MarkEvalGlobalVar(const Name: string);
    function IsEvalGlobalVar(const Name: string): Boolean; // local only
    function Assign(const Name: string; const Value: TGpJsValue): Boolean;
    function TryGet(const Name: string; out Value: TGpJsValue): Boolean;
    function TryGetLocal(const Name: string; out Value: TGpJsValue): Boolean;
    procedure DefineImport(const Name: string; const ATarget: IGpJsScope;
      const ATargetName: string);
    function LocalIsUninitialized(const Name: string): Boolean;
    function Has(const Name: string): Boolean;
    function Delete(const Name: string): Boolean;
    procedure Clear;
    function BindingCount: Integer;
    function GetParent: IGpJsScope;
    function GetBindingObject: TGpJsValue;
    procedure SetBindingObject(const Value: TGpJsValue);
    function HasObjectEnvironment: Boolean;
    function IsVariableScope: Boolean;
    procedure MarkVariableScope;
    // True when a GC heap pool owns this scope (owner must not Free).
    function GetGCOwned: Boolean;
    property Parent: IGpJsScope read GetParent;
    property BindingObject: TGpJsValue read GetBindingObject write SetBindingObject;
    property GCOwned: Boolean read GetGCOwned;
  end;

  // 44.c.1: interfaced so the GC heap pool can own registered scopes;
  // unregistered scopes keep legacy raw lifetime (owner frees).
  TGpJsScope = class(TInterfacedObject, IGpJsScope, IGpJsGCObject)
  private type
    TImportBinding = record
      Scope: IGpJsScope;
      Name: string;
    end;
  private
    // Weak parent edge (pool-traced): a strong ref here would cycle
    // scope -> bindings -> closures -> scope for every closure;
    // weak auto-nils when the parent dies instead of dangling.
    [weak] FParent: IGpJsScope;
    FBindingObject: TGpJsValue;
    FHasObjectEnvironment: Boolean;
    FVariableScope: Boolean;
    FBindings: TDictionary<string, TGpJsValue>;
    FImports: TDictionary<string, TImportBinding>;
    FConstNames: TDictionary<string, Boolean>;
    FGlobalVarNames: TDictionary<string, Boolean>;
    FLexNames: TDictionary<string, Boolean>;
    FEvalVarNames: TDictionary<string, Boolean>;
    FGCOwned: Boolean;
    FGCHeap: TGpJsGCHeap;
    function GetParent: IGpJsScope;
    function GetBindingObject: TGpJsValue;
    procedure SetBindingObject(const Value: TGpJsValue);
    function HasObjectEnvironment: Boolean;
    function IsVariableScope: Boolean;
    procedure MarkVariableScope;
    function GetGCOwned: Boolean;
  public
    constructor Create(AParent: IGpJsScope = nil);
    destructor Destroy; override;
    function CreateChild: IGpJsScope;
    procedure Define(const Name: string; const Value: TGpJsValue);
    procedure DefineConst(const Name: string; const Value: TGpJsValue);
    function IsConst(const Name: string): Boolean; // local binding only
    procedure MarkGlobalVar(const Name: string);
    function IsGlobalVarMarked(const Name: string): Boolean;
    procedure MarkLexical(const Name: string);
    function IsLexical(const Name: string): Boolean;
    procedure MarkEvalGlobalVar(const Name: string);
    function IsEvalGlobalVar(const Name: string): Boolean;
    function Assign(const Name: string; const Value: TGpJsValue): Boolean;
    function TryGet(const Name: string; out Value: TGpJsValue): Boolean;
    function TryGetLocal(const Name: string; out Value: TGpJsValue): Boolean;
    procedure DefineImport(const Name: string; const ATarget: IGpJsScope;
      const ATargetName: string);
    function LocalIsUninitialized(const Name: string): Boolean;
    function Has(const Name: string): Boolean;
    function Delete(const Name: string): Boolean;
    procedure Clear;
    property Parent: IGpJsScope read GetParent;
    function BindingCount: Integer;
    // True when a GC heap pool owns this scope (owner must not Free).
    property GCOwned: Boolean read GetGCOwned;
    function GCSelf: TObject;
    procedure TraceGC(const ATracer: IGpJsGCTracer);
    procedure ClearGCEdges;
    function GCHeap: TGpJsGCHeap;
    procedure GCSetHeap(const AHeap: TGpJsGCHeap);
  end;

implementation

constructor TGpJsScope.Create(AParent: IGpJsScope);
begin
  inherited Create;
  FParent := AParent; // weak: no AddRef, auto-nils on parent death
  FHasObjectEnvironment := (AParent <> nil) and AParent.HasObjectEnvironment;
  FGCOwned := GpJsTryRegisterCurrent(Self);
end;

function TGpJsScope.GCSelf: TObject;
begin
  Result := Self;
end;

procedure TGpJsScope.TraceGC(const ATracer: IGpJsGCTracer);
var
  V: TGpJsValue;
begin
  if FBindings <> nil then
    for V in FBindings.Values do
      ATracer.VisitValue(V);
  if FImports <> nil then
    for var Binding in FImports.Values do
      ATracer.VisitObject(Binding.Scope);
  if FParent <> nil then
    ATracer.VisitObject(FParent);
  ATracer.VisitValue(FBindingObject);
end;

procedure TGpJsScope.ClearGCEdges;
begin
  Clear;
  FBindingObject := TGpJsValue.MakeUndefined;
  FParent := nil;
end;

function TGpJsScope.GCHeap: TGpJsGCHeap;
begin
  Result := FGCHeap;
end;

procedure TGpJsScope.GCSetHeap(const AHeap: TGpJsGCHeap);
begin
  FGCHeap := AHeap;
end;

destructor TGpJsScope.Destroy;
begin
  FBindings.Free;
  FImports.Free;
  FConstNames.Free;
  FGlobalVarNames.Free;
  FLexNames.Free;
  FEvalVarNames.Free;
  inherited Destroy;
end;

function TGpJsScope.GetParent: IGpJsScope;
begin
  Result := FParent;
end;

function TGpJsScope.GetBindingObject: TGpJsValue;
begin
  Result := FBindingObject;
end;

procedure TGpJsScope.SetBindingObject(const Value: TGpJsValue);
begin
  FBindingObject := Value;
  FHasObjectEnvironment := Value.IsObject or ((FParent <> nil) and FParent.HasObjectEnvironment);
  GpJsGCBarrierValue(Self, Value);
end;

function TGpJsScope.HasObjectEnvironment: Boolean;
begin
  Result := FHasObjectEnvironment;
end;

function TGpJsScope.IsVariableScope: Boolean;
begin
  Result := FVariableScope;
end;

procedure TGpJsScope.MarkVariableScope;
begin
  FVariableScope := True;
end;

function TGpJsScope.GetGCOwned: Boolean;
begin
  Result := FGCOwned;
end;

function TGpJsScope.CreateChild: IGpJsScope;
begin
  Result := TGpJsScope.Create(Self);
end;

procedure TGpJsScope.Define(const Name: string; const Value: TGpJsValue);
begin
  if FBindings = nil then
    FBindings := TDictionary<string, TGpJsValue>.Create;
  FBindings.AddOrSetValue(Name, Value);
  if FConstNames <> nil then
    FConstNames.Remove(Name);
  GpJsGCBarrierValue(Self, Value);
end;

procedure TGpJsScope.DefineConst(const Name: string; const Value: TGpJsValue);
begin
  if FBindings = nil then
    FBindings := TDictionary<string, TGpJsValue>.Create;
  if FConstNames = nil then
    FConstNames := TDictionary<string, Boolean>.Create;
  FBindings.AddOrSetValue(Name, Value);
  FConstNames.AddOrSetValue(Name, True);
  GpJsGCBarrierValue(Self, Value);
end;

function TGpJsScope.IsConst(const Name: string): Boolean;
begin
  Result := ((FConstNames <> nil) and FConstNames.ContainsKey(Name)) or
    ((FImports <> nil) and FImports.ContainsKey(Name));
end;

procedure TGpJsScope.DefineImport(const Name: string; const ATarget: IGpJsScope;
  const ATargetName: string);
begin
  if FImports = nil then
    FImports := TDictionary<string, TImportBinding>.Create;
  var Binding: TImportBinding;
  Binding.Scope := ATarget;
  Binding.Name := ATargetName;
  FImports.AddOrSetValue(Name, Binding);
  GpJsGCBarrierObject(Self, ATarget);
end;

function TGpJsScope.LocalIsUninitialized(const Name: string): Boolean;
begin
  var Binding: TImportBinding;
  if (FImports <> nil) and FImports.TryGetValue(Name, Binding) then
    Exit(Binding.Scope.LocalIsUninitialized(Binding.Name));
  Result := (FBindings <> nil) and FBindings.ContainsKey('#tdz:' + Name);
end;

procedure TGpJsScope.MarkGlobalVar(const Name: string);
begin
  if FGlobalVarNames = nil then
    FGlobalVarNames := TDictionary<string, Boolean>.Create;
  FGlobalVarNames.AddOrSetValue(Name, True);
end;

function TGpJsScope.IsGlobalVarMarked(const Name: string): Boolean;
begin
  Result := (FGlobalVarNames <> nil) and FGlobalVarNames.ContainsKey(Name);
end;

procedure TGpJsScope.MarkLexical(const Name: string);
begin
  if FLexNames = nil then
    FLexNames := TDictionary<string, Boolean>.Create;
  FLexNames.AddOrSetValue(Name, True);
end;

function TGpJsScope.IsLexical(const Name: string): Boolean;
begin
  Result := (FLexNames <> nil) and FLexNames.ContainsKey(Name);
end;

procedure TGpJsScope.MarkEvalGlobalVar(const Name: string);
begin
  if FEvalVarNames = nil then
    FEvalVarNames := TDictionary<string, Boolean>.Create;
  FEvalVarNames.AddOrSetValue(Name, True);
end;

function TGpJsScope.IsEvalGlobalVar(const Name: string): Boolean;
begin
  Result := (FEvalVarNames <> nil) and FEvalVarNames.ContainsKey(Name);
end;

function TGpJsScope.Assign(const Name: string; const Value: TGpJsValue): Boolean;
begin
  if (FImports <> nil) and FImports.ContainsKey(Name) then
    Exit(False);
  if (FBindings <> nil) and FBindings.ContainsKey(Name) then
  begin
    if IsConst(Name) then
      Exit(False); // assignment to a const binding
    FBindings[Name] := Value;
    GpJsGCBarrierValue(Self, Value);
    Exit(True);
  end;
  if FParent <> nil then
    Exit(FParent.Assign(Name, Value));
  Result := False;
end;

function TGpJsScope.TryGet(const Name: string; out Value: TGpJsValue): Boolean;
begin
  if TryGetLocal(Name, Value) then
    Exit(True);
  if FParent <> nil then
    Exit(FParent.TryGet(Name, Value));
  Value := TGpJsValue.MakeUndefined;
  Result := False;
end;

function TGpJsScope.TryGetLocal(const Name: string; out Value: TGpJsValue): Boolean;
begin
  var Binding: TImportBinding;
  if (FImports <> nil) and FImports.TryGetValue(Name, Binding) then
  begin
    Binding.Scope.TryGetLocal(Binding.Name, Value);
    Exit(True);
  end;
  Result := (FBindings <> nil) and FBindings.TryGetValue(Name, Value);
  if not Result then
    Value := TGpJsValue.MakeUndefined;
end;

function TGpJsScope.Has(const Name: string): Boolean;
begin
  Result := ((FBindings <> nil) and FBindings.ContainsKey(Name)) or
    ((FImports <> nil) and FImports.ContainsKey(Name));
  if (not Result) and (FParent <> nil) then
    Result := FParent.Has(Name);
end;

function TGpJsScope.Delete(const Name: string): Boolean;
begin
  Result := (FBindings <> nil) and FBindings.ContainsKey(Name);
  if Result then
  begin
    FBindings.Remove(Name);
    if FConstNames <> nil then
      FConstNames.Remove(Name);
  end;
end;

procedure TGpJsScope.Clear;
begin
  if FImports <> nil then
    FImports.Clear;
  if FBindings <> nil then
    FBindings.Clear;
  if FConstNames <> nil then
    FConstNames.Clear;
  if FGlobalVarNames <> nil then
    FGlobalVarNames.Clear;
  if FLexNames <> nil then
    FLexNames.Clear;
  if FEvalVarNames <> nil then
    FEvalVarNames.Clear;
end;

function TGpJsScope.BindingCount: Integer;
begin
  Result := 0;
  if FBindings <> nil then
    Result := FBindings.Count;
  if FImports <> nil then
    Inc(Result, FImports.Count);
end;

end.
