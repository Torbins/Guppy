{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

unit Gp.Js.Modules;

{$ALIGN 8}
{$MINENUMSIZE 4}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

interface

uses
  System.Generics.Collections,
  Gp.Js.Environment,
  Gp.Js.GC,
  Gp.Js.Objects,
  Gp.Js.Parser,
  Gp.Js.Promise,
  Gp.Js.Scope,
  Gp.Js.Value;

type
  // Attributes are alternating key/value strings. The host supplies a canonical,
  // case-sensitive identity and source. Only the host performs I/O.
  TGpJsResolveModule = reference to function(const AReferrer, ASpecifier: string;
    const AAttributes: TArray<string>; out AIdentity, ASource, AError: string): Boolean;

  TGpJsModuleLoader = class
  private type
    TModule = class;
    TBindingKind = (bkLocal, bkIndirect, bkNamespace);
    TBinding = record
      Module: TModule;
      Name: string;
      Kind: TBindingKind;
    end;
    TResolveResult = (rrMissing, rrFound, rrAmbiguous);
    TModule = class
      Identity: string;
      Parsed, Body: TGpJsNode;
      Env: IGpJsEnvironment;
      Imports, ExportBindings: TDictionary<string, TBinding>;
      Dependencies, Stars: TArray<TModule>;
      Namespace: TGpJsValue;
      Evaluation: TGpJsPromise;
      Linked, OnEvaluationStack, BodyScheduled: Boolean;
      DFSIndex, DFSAncestor: Integer;
      CycleRoot: TModule;
      PendingDependencies: Integer;
      constructor Create(const AIdentity: string; const AParsed: TGpJsNode);
      destructor Destroy; override;
    end;
  private
    FBase: IGpJsEnvironment;
    FHeap: TGpJsGCHeap;
    FResolve: TGpJsResolveModule;
    FModules: TObjectDictionary<string, TModule>;
    function Load(const AIdentity, ASource: string; out AModule: TModule;
      out AError: string): Boolean;
    function Request(const AReferrer, ASpecifier: string; const AAttributes: TArray<string>;
      out AModule: TModule; out AError, AErrorClass: string): Boolean;
    function Discover(const AModule: TModule; const AGraph: TList<TModule>;
      out AError: string): Boolean;
    function ResolveExport(const AModule: TModule; const AName: string;
      const AVisited: TArray<TBinding>; out ABinding: TBinding): TResolveResult;
    function ResolveBinding(const ABinding: TBinding; const AVisited: TArray<TBinding>;
      out AResolved: TBinding): TResolveResult;
    function Link(const AModule: TModule; out AError: string): Boolean;
    function NamespaceOf(const AModule: TModule): TGpJsValue;
    function Evaluate(const AModule: TModule): TGpJsPromise;
    procedure EvaluateDepthFirst(const AModule: TModule; const AStack: TList<TModule>;
      var AIndex: Integer);
    procedure StartBody(const AModule: TModule);
    procedure WaitForDependency(const AModule: TModule; const ADependency: TGpJsPromise);
    function ImportFunction(const AReferrer: string): TGpJsValue;
    function DynamicImport(const AReferrer: string; const AArgs: TArray<TGpJsValue>): TGpJsValue;
    function NewPromise: TGpJsPromise;
  public
    // One loader per realm. Keep it alive through realm teardown,
    // including teardown of any suspended module frames.
    constructor Create(const ABase: IGpJsEnvironment; const AScriptIdentity: string;
      const AResolve: TGpJsResolveModule);
    destructor Destroy; override;
    function LinkSource(const AIdentity, ASource: string; out AError: string): Boolean;
    function EvaluateLinked(const AIdentity: string): TGpJsValue;
  end;

implementation

uses
  System.Generics.Defaults,
  System.SysUtils,
  Gp.Js.Evaluator,
  Gp.Js.Functions;

type
  TNamespaceBinding = record
    Scope: IGpJsScope;
    Name: string;
  end;

  TModuleNamespace = class(TGpJsObject)
  private
    FBindings: TDictionary<string, TNamespaceBinding>;
    FKeys: TArray<TGpJsValue>;
    FErrorScope: IGpJsScope;
  public
    constructor Create(const AErrorScope: IGpJsScope);
    destructor Destroy; override;
    procedure AddExport(const AName: string; const AScope: IGpJsScope; const ALocal: string);
    function HasByKey(const AKey: TGpJsValue): Boolean; override;
    function OwnKeys: TArray<TGpJsValue>; override;
    function TryGetOwnByKey(const AKey: TGpJsValue; out PropertyValue: TGpJsProperty): Boolean; override;
    function TryDefineOwnByKey(const AKey: TGpJsValue;
      const Desc: TGpJsPropertyDescriptor): Boolean; override;
    function SetWithReceiver(const AKey, AValue, AReceiver: TGpJsValue): Boolean; override;
    function DeleteByKey(const AKey: TGpJsValue): Boolean; override;
    function DeleteProperty(const AKey: TGpJsValue): Boolean; override;
    function HasOrdinaryPrototype: Boolean; override;
    procedure TraceGC(const ATracer: IGpJsGCTracer); override;
    procedure ClearGCEdges; override;
  end;

function ErrorValue(const AScope: IGpJsScope; const AName, AMessage: string): TGpJsValue;
begin
  var Ctor: TGpJsValue;
  if AScope.TryGet(AName, Ctor) and TGpJsEvaluator.Construct(Ctor,
    [TGpJsValue.MakeString(AMessage)], Result) then
    Exit;
  GpJsTakePendingThrow(Result);
  Result := TGpJsValue.MakeString(AMessage);
end;

constructor TModuleNamespace.Create(const AErrorScope: IGpJsScope);
begin
  inherited Create;
  FBindings := TDictionary<string, TNamespaceBinding>.Create;
  FErrorScope := AErrorScope;
  DefineOwnByKey(GpJsWellKnownSymbol('toStringTag'), TGpJsValue.MakeString('Module'),
    False, False, False);
  PreventExtensions;
end;

destructor TModuleNamespace.Destroy;
begin
  FBindings.Free;
  inherited Destroy;
end;

procedure TModuleNamespace.AddExport(const AName: string; const AScope: IGpJsScope;
  const ALocal: string);
begin
  var Binding: TNamespaceBinding;
  Binding.Scope := AScope;
  Binding.Name := ALocal;
  FBindings.Add(AName, Binding);
  FKeys := FKeys + [TGpJsValue.MakeString(AName)];
  GpJsGCBarrierObject(Self, AScope);
end;

function TModuleNamespace.HasByKey(const AKey: TGpJsValue): Boolean;
begin
  Result := (AKey.IsString and FBindings.ContainsKey(AKey.StringValue)) or
    inherited HasByKey(AKey);
end;

function TModuleNamespace.OwnKeys: TArray<TGpJsValue>;
begin
  Result := FKeys + inherited OwnKeys;
end;

function TModuleNamespace.TryGetOwnByKey(const AKey: TGpJsValue;
  out PropertyValue: TGpJsProperty): Boolean;
begin
  var Binding: TNamespaceBinding;
  if not AKey.IsString or not FBindings.TryGetValue(AKey.StringValue, Binding) then
    Exit(inherited TryGetOwnByKey(AKey, PropertyValue));
  PropertyValue := Default(TGpJsProperty);
  if Binding.Scope.LocalIsUninitialized(Binding.Name) then
  begin
    GpJsSetPendingThrow(ErrorValue(FErrorScope, 'ReferenceError',
      'Export ' + AKey.StringValue + ' has not been initialized'));
    Exit(False);
  end;
  PropertyValue.Writable := True;
  PropertyValue.Enumerable := True;
  Result := Binding.Scope.TryGetLocal(Binding.Name, PropertyValue.Value);
end;

function TModuleNamespace.TryDefineOwnByKey(const AKey: TGpJsValue;
  const Desc: TGpJsPropertyDescriptor): Boolean;
begin
  if not AKey.IsString or not FBindings.ContainsKey(AKey.StringValue) then
    Exit(inherited TryDefineOwnByKey(AKey, Desc));
  var Current: TGpJsProperty;
  Result := TryGetOwnByKey(AKey, Current) and
    (not Desc.HasConfigurable or not Desc.Configurable) and
    (not Desc.HasEnumerable or Desc.Enumerable) and
    (not Desc.HasWritable or Desc.Writable) and not Desc.HasGet and not Desc.HasSet and
    (not Desc.HasValue or JsSameValue(Current.Value, Desc.Value));
end;

function TModuleNamespace.SetWithReceiver(const AKey, AValue, AReceiver: TGpJsValue): Boolean;
begin
  // Module Namespace [[Set]] always fails, even for a different receiver.
  Result := False;
end;

function TModuleNamespace.DeleteByKey(const AKey: TGpJsValue): Boolean;
begin
  Result := not HasByKey(AKey);
end;

function TModuleNamespace.DeleteProperty(const AKey: TGpJsValue): Boolean;
begin
  Result := DeleteByKey(AKey);
end;

function TModuleNamespace.HasOrdinaryPrototype: Boolean;
begin
  Result := False;
end;

procedure TModuleNamespace.TraceGC(const ATracer: IGpJsGCTracer);
begin
  inherited TraceGC(ATracer);
  if FErrorScope <> nil then
    ATracer.VisitObject(FErrorScope);
  for var Binding in FBindings.Values do
    ATracer.VisitObject(Binding.Scope);
end;

procedure TModuleNamespace.ClearGCEdges;
begin
  inherited ClearGCEdges;
  FBindings.Clear;
  FErrorScope := nil;
end;

constructor TGpJsModuleLoader.TModule.Create(const AIdentity: string; const AParsed: TGpJsNode);
begin
  inherited Create;
  Identity := AIdentity;
  Parsed := AParsed;
  Imports := TDictionary<string, TBinding>.Create;
  ExportBindings := TDictionary<string, TBinding>.Create;
end;

destructor TGpJsModuleLoader.TModule.Destroy;
begin
  ExportBindings.Free;
  Imports.Free;
  inherited Destroy;
end;

constructor TGpJsModuleLoader.Create(const ABase: IGpJsEnvironment;
  const AScriptIdentity: string; const AResolve: TGpJsResolveModule);
begin
  inherited Create;
  FBase := ABase;
  FHeap := ABase.Heap;
  FResolve := AResolve;
  FModules := TObjectDictionary<string, TModule>.Create([doOwnsValues]);
  var Previous := GpJsPushGCHeap(FHeap);
  try
    FHeap.AddRoot(FBase);
    var HostScope := FBase.Scope;
    if FBase.Realm <> nil then
      HostScope := FBase.Realm.GlobalScope;
    HostScope.DefineConst('#dynamicImport', ImportFunction(AScriptIdentity));
  finally
    GpJsPopGCHeap(Previous);
  end;
end;

destructor TGpJsModuleLoader.Destroy;
begin
  FModules.Free;
  inherited Destroy;
end;

function TGpJsModuleLoader.Load(const AIdentity, ASource: string; out AModule: TModule;
  out AError: string): Boolean;
begin
  AError := '';
  if FModules.TryGetValue(AIdentity, AModule) then
    Exit(True);
  var Parsed := TGpJsParser.ParseModule(ASource);
  if not Parsed.IsOk then
  begin
    AError := AIdentity + ': ' + Parsed.Error.Message;
    Exit(False);
  end;
  AModule := TModule.Create(AIdentity, Parsed.Value);
  FModules.Add(AIdentity, AModule);
  Result := True;
end;

function TGpJsModuleLoader.Request(const AReferrer, ASpecifier: string;
  const AAttributes: TArray<string>; out AModule: TModule; out AError, AErrorClass: string): Boolean;
begin
  AModule := nil;
  AError := 'Cannot resolve module: ' + ASpecifier;
  AErrorClass := 'TypeError';
  var Identity, Source: string;
  try
    if not Assigned(FResolve) or not FResolve(AReferrer, ASpecifier, AAttributes, Identity, Source, AError) then
      Exit(False);
  except
    on E: Exception do
    begin
      AError := E.Message;
      Exit(False);
    end;
  end;
  AErrorClass := 'SyntaxError';
  Result := Load(Identity, Source, AModule, AError);
end;

function TGpJsModuleLoader.Discover(const AModule: TModule; const AGraph: TList<TModule>;
  out AError: string): Boolean;
begin
  if AModule.Linked or AGraph.Contains(AModule) then
    Exit(True);
  AGraph.Add(AModule);
  AModule.Imports.Clear;
  AModule.ExportBindings.Clear;
  AModule.Dependencies := nil;
  AModule.Stars := nil;
  AModule.Body := AModule.Parsed;
  AModule.Body.Children := nil;
  var Local: TBinding;
  Local.Module := AModule;
  Local.Kind := bkLocal;
  for var Stmt in AModule.Parsed.Children do
  begin
    var Target: TModule := nil;
    if (Stmt.Kind = gpJsNodeImport) or ((Stmt.Kind = gpJsNodeExport) and
      ((Stmt.Text = 'from') or (Stmt.Text = 'all'))) then
    begin
      var Specifier := Stmt.Text;
      if Stmt.Kind = gpJsNodeExport then
        Specifier := Stmt.Children[High(Stmt.Children)].StringValue;
      var ErrorClass: string;
      if not Request(AModule.Identity, Specifier, Stmt.StringParts, Target, AError, ErrorClass) then
        Exit(False);
      AModule.Dependencies := AModule.Dependencies + [Target];
      if not Discover(Target, AGraph, AError) then
        Exit(False);
    end;
    var Binding: TBinding;
    Binding.Module := Target;
    Binding.Kind := bkIndirect;
    case Stmt.Kind of
      gpJsNodeImport:
        for var Item in Stmt.Children do
        begin
          Binding.Name := Item.StringValue;
          if Item.Operator = 'namespace' then
            Binding.Kind := bkNamespace
          else
            Binding.Kind := bkIndirect;
          AModule.Imports.Add(Item.Text, Binding);
        end;
      gpJsNodeExport:
        if Stmt.Text = 'all' then
        begin
          if Stmt.Operator = 'namespace' then
          begin
            Binding.Kind := bkNamespace;
            AModule.ExportBindings.Add(Stmt.StringValue, Binding);
          end
          else
            AModule.Stars := AModule.Stars + [Target];
        end
        else if (Stmt.Text = 'from') or (Stmt.Text = 'list') then
        begin
          for var Item in Stmt.Children do
            if Item.Kind = gpJsNodeExportBinding then
            begin
              Binding.Name := Item.StringValue;
              if Target = nil then
              begin
                Binding.Kind := bkLocal;
                Binding.Module := AModule;
              end;
              AModule.ExportBindings.Add(Item.Text, Binding);
            end;
        end
        else
        begin
          var Decl := Stmt.Children[0];
          if Stmt.Text = 'decl' then
            for var Name in GpJsBoundNames(Decl) do
            begin
              Local.Name := Name;
              AModule.ExportBindings.Add(Name, Local);
            end
          else
          begin
            if not (Decl.Kind in [gpJsNodeFunctionDecl, gpJsNodeClassDecl]) then
            begin
              var Initializer := Decl;
              Decl.Kind := gpJsNodeVarDecl;
              Decl.Text := 'const';
              var Variable := Initializer;
              Variable.Kind := gpJsNodeVarDeclarator;
              Variable.Text := '#default';
              Variable.Children := [Initializer];
              Decl.Children := [Variable];
              Local.Name := '#default';
            end
            else
              Local.Name := Decl.Text;
            AModule.ExportBindings.Add('default', Local);
          end;
          AModule.Body.Children := AModule.Body.Children + [Decl];
        end;
    else
      AModule.Body.Children := AModule.Body.Children + [Stmt];
    end;
  end;
  Result := True;
end;

function TGpJsModuleLoader.ResolveExport(const AModule: TModule; const AName: string;
  const AVisited: TArray<TBinding>; out ABinding: TBinding): TResolveResult;
begin
  ABinding.Module := AModule;
  ABinding.Name := AName;
  for var Entry in AVisited do
    if (Entry.Module = AModule) and (Entry.Name = AName) then
      Exit(rrMissing);
  var Visited := AVisited + [ABinding];
  var Target: TBinding;
  if AModule.ExportBindings.TryGetValue(AName, Target) then
    Exit(ResolveBinding(Target, Visited, ABinding));
  Result := rrMissing;
  if AName = 'default' then
    Exit;
  for var Star in AModule.Stars do
    case ResolveExport(Star, AName, Visited, Target) of
      rrAmbiguous: Exit(rrAmbiguous);
      rrFound:
        begin
          if (Result = rrFound) and
            ((ABinding.Module <> Target.Module) or (ABinding.Name <> Target.Name) or
            (ABinding.Kind <> Target.Kind)) then
            Exit(rrAmbiguous);
          ABinding := Target;
          Result := rrFound;
        end;
    end;
end;

function TGpJsModuleLoader.ResolveBinding(const ABinding: TBinding; const AVisited: TArray<TBinding>;
  out AResolved: TBinding): TResolveResult;
begin
  case ABinding.Kind of
    bkNamespace:
      begin
        AResolved := ABinding;
        AResolved.Name := '#namespace';
      end;
    bkIndirect:
      Exit(ResolveExport(ABinding.Module, ABinding.Name, AVisited, AResolved));
  else
    var Import: TBinding;
    if ABinding.Module.Imports.TryGetValue(ABinding.Name, Import) then
      Exit(ResolveBinding(Import, AVisited, AResolved));
    AResolved := ABinding;
  end;
  Result := rrFound;
end;

function TGpJsModuleLoader.Link(const AModule: TModule; out AError: string): Boolean;
begin
  AError := '';
  if AModule.Linked then
    Exit(True);
  var Graph := TList<TModule>.Create;
  try
    if not Discover(AModule, Graph, AError) then
      Exit(False);
    var Binding: TBinding;
    for var Item in Graph do
    begin
      for var Import in Item.Imports.Values do
        if ResolveBinding(Import, nil, Binding) <> rrFound then
        begin
          AError := 'Cannot resolve import ' + Import.Name + ' from ' + Import.Module.Identity;
          Exit(False);
        end;
      for var ExportName in Item.ExportBindings.Keys do
        if ResolveExport(Item, ExportName, nil, Binding) <> rrFound then
        begin
          AError := 'Cannot resolve re-export ' + ExportName + ' in ' + Item.Identity;
          Exit(False);
        end;
    end;
    for var Item in Graph do
    begin
      Item.Env := FBase.CreateChild;
      FHeap.AddRoot(Item.Env);
      Item.Env.Scope.MarkVariableScope;
      Item.Env.DefineConst('this', TGpJsValue.MakeUndefined);
      var Meta: IGpJsObject := TGpJsObject.Create;
      Meta.DefineOwnProperty('url', TGpJsValue.MakeString(Item.Identity), True, True, True);
      Item.Env.DefineConst('#import.meta', TGpJsValue.MakeObject(Meta));
      Item.Env.DefineConst('#dynamicImport', ImportFunction(Item.Identity));
      TGpJsEvaluator.InstantiateModule(Item.Body, Item.Env);
    end;
    for var Item in Graph do
    begin
      for var Import in Item.Imports do
      begin
        ResolveBinding(Import.Value, nil, Binding);
        if Binding.Kind = bkNamespace then
          NamespaceOf(Binding.Module);
        Item.Env.Scope.DefineImport(Import.Key, Binding.Module.Env.Scope, Binding.Name);
      end;
      Item.Linked := True;
    end;
    Result := True;
  finally
    Graph.Free;
  end;
end;

function TGpJsModuleLoader.NamespaceOf(const AModule: TModule): TGpJsValue;
var
  Visited: TDictionary<TModule, Boolean>;
  Names: TDictionary<string, Boolean>;

  procedure Collect(const AItem: TModule; const AIncludeDefault: Boolean);
  begin
    if Visited.ContainsKey(AItem) then
      Exit;
    Visited.Add(AItem, True);
    for var Name in AItem.ExportBindings.Keys do
      if AIncludeDefault or (Name <> 'default') then
        Names.AddOrSetValue(Name, True);
    for var Star in AItem.Stars do
      Collect(Star, False);
  end;

begin
  if AModule.Namespace.IsObject then
    Exit(AModule.Namespace);
  var Namespace := TModuleNamespace.Create(FBase.Scope);
  AModule.Namespace := TGpJsValue.MakeObject(Namespace);
  AModule.Env.DefineConst('#namespace', AModule.Namespace);
  Visited := TDictionary<TModule, Boolean>.Create;
  Names := TDictionary<string, Boolean>.Create;
  try
    Collect(AModule, True);
    var Sorted := Names.Keys.ToArray;
    TArray.Sort<string>(Sorted, TStringComparer.Ordinal);
    for var Name in Sorted do
    begin
      var Binding: TBinding;
      if ResolveExport(AModule, Name, nil, Binding) <> rrFound then
        Continue;
      if Binding.Kind = bkNamespace then
        NamespaceOf(Binding.Module);
      Namespace.AddExport(Name, Binding.Module.Env.Scope, Binding.Name);
    end;
  finally
    Names.Free;
    Visited.Free;
  end;
  Result := AModule.Namespace;
end;

function TGpJsModuleLoader.NewPromise: TGpJsPromise;
begin
  var Value: TGpJsValue;
  var Proto: IGpJsObject;
  if FBase.TryGet('#intrinsic:Promise', Value) then
    Supports(Value.ObjectValue, IGpJsObject, Proto);
  Result := TGpJsPromise.CreateWithProto(Proto, FHeap.EventLoop);
end;

procedure TGpJsModuleLoader.StartBody(const AModule: TModule);
begin
  if AModule.Evaluation.State <> gpJsPromisePending then
    Exit;
  var Body := TGpJsEvaluator.ExecuteModule(AModule.Body, AModule.Env);
  var Promise: TGpJsPromise;
  GpJsTryPromise(Body, Promise);
  case Promise.State of
    gpJsPromiseFulfilled: AModule.Evaluation.ResolveValue(Promise.ResultValue);
    gpJsPromiseRejected: AModule.Evaluation.RejectValue(Promise.ResultValue);
  else
    AModule.Evaluation.ResolveValue(Body);
  end;
end;

procedure TGpJsModuleLoader.WaitForDependency(const AModule: TModule;
  const ADependency: TGpJsPromise);
begin
  Inc(AModule.PendingDependencies);
  ADependency.ThenValue(
    TGpJsValue.MakeObject(TGpJsNativeFunction.Create('',
      function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
        out AResult: TGpJsValue): Boolean
      begin
        Dec(AModule.PendingDependencies);
        if AModule.PendingDependencies = 0 then
          StartBody(AModule);
        AResult := TGpJsValue.MakeUndefined;
        Result := True;
      end, 1)),
    TGpJsValue.MakeObject(TGpJsNativeFunction.Create('',
      function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
        out AResult: TGpJsValue): Boolean
      begin
        AModule.Evaluation.RejectValue(AArgs[0]);
        AResult := TGpJsValue.MakeUndefined;
        Result := True;
      end, 1)), nil);
end;

procedure TGpJsModuleLoader.EvaluateDepthFirst(const AModule: TModule;
  const AStack: TList<TModule>; var AIndex: Integer);
begin
  if AModule.Evaluation <> nil then
    Exit;
  AModule.Evaluation := NewPromise;
  FHeap.AddRoot(AModule.Evaluation);
  AModule.DFSIndex := AIndex;
  AModule.DFSAncestor := AIndex;
  Inc(AIndex);
  AModule.OnEvaluationStack := True;
  AStack.Add(AModule);
  for var Dependency in AModule.Dependencies do
  begin
    EvaluateDepthFirst(Dependency, AStack, AIndex);
    var Required := Dependency;
    if Required.OnEvaluationStack then
    begin
      if Required.DFSAncestor < AModule.DFSAncestor then
        AModule.DFSAncestor := Required.DFSAncestor;
      // A back edge to a body that has not been scheduled establishes
      // the cycle, but does not hold up execution of its descendant.
      if not Required.BodyScheduled and (Required.Evaluation.State <> gpJsPromiseRejected) then
        Continue;
    end
    else
      Required := Required.CycleRoot;
    case Required.Evaluation.State of
      gpJsPromiseRejected:
        begin
          AModule.Evaluation.RejectValue(Required.Evaluation.ResultValue);
          Exit;
        end;
      gpJsPromisePending: WaitForDependency(AModule, Required.Evaluation);
    end;
  end;
  AModule.BodyScheduled := True;
  if AModule.PendingDependencies = 0 then
    StartBody(AModule);
  if (AModule.DFSAncestor = AModule.DFSIndex) and
    (AModule.Evaluation.State <> gpJsPromiseRejected) then
  begin
    var Member: TModule;
    repeat
      Member := AStack.Last;
      AStack.Delete(AStack.Count - 1);
      Member.OnEvaluationStack := False;
      Member.CycleRoot := AModule;
    until Member = AModule;
  end;
end;

function TGpJsModuleLoader.Evaluate(const AModule: TModule): TGpJsPromise;
begin
  if AModule.CycleRoot <> nil then
    Exit(AModule.CycleRoot.Evaluation);
  var Stack := TList<TModule>.Create;
  try
    var Index := 0;
    EvaluateDepthFirst(AModule, Stack, Index);
    for var Member in Stack do
    begin
      Member.OnEvaluationStack := False;
      Member.CycleRoot := AModule;
      Member.Evaluation.RejectValue(AModule.Evaluation.ResultValue);
    end;
    Result := AModule.Evaluation;
  finally
    Stack.Free;
  end;
end;

function TGpJsModuleLoader.ImportFunction(const AReferrer: string): TGpJsValue;
begin
  Result := TGpJsValue.MakeObject(TGpJsNativeFunction.Create('#dynamicImport',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    begin
      AResult := DynamicImport(AReferrer, AArgs);
      Result := True;
    end, 2));
end;

function TGpJsModuleLoader.DynamicImport(const AReferrer: string;
  const AArgs: TArray<TGpJsValue>): TGpJsValue;
begin
  var Promise := NewPromise;
  Result := TGpJsValue.MakeObject(Promise);
  var Specifier: string;
  var Reason: TGpJsValue;
  if not JsToString(AArgs[0], Specifier) then
  begin
    if not GpJsTakePendingThrow(Reason) then
      Reason := ErrorValue(FBase.Scope, 'TypeError', 'Invalid module specifier');
    Promise.RejectValue(Reason);
    Exit;
  end;
  var Attributes: TArray<string>;
  if (Length(AArgs) > 1) and not AArgs[1].IsUndefined then
  begin
    var Options, AttributeObject: IGpJsObject;
    var WithValue: TGpJsValue;
    if not Supports(AArgs[1].ObjectValue, IGpJsObject, Options) then
    begin
      Promise.RejectValue(ErrorValue(FBase.Scope, 'TypeError', 'Import options must be an object'));
      Exit;
    end;
    Options.TryGet('with', WithValue);
    if GpJsTakePendingThrow(Reason) then
    begin
      Promise.RejectValue(Reason);
      Exit;
    end;
    if not WithValue.IsUndefined then
    begin
      if not Supports(WithValue.ObjectValue, IGpJsObject, AttributeObject) then
      begin
        Promise.RejectValue(ErrorValue(FBase.Scope, 'TypeError', 'Import attributes must be an object'));
        Exit;
      end;
      var Keys := AttributeObject.OwnKeys;
      if GpJsTakePendingThrow(Reason) then
      begin
        Promise.RejectValue(Reason);
        Exit;
      end;
      for var Key in Keys do
      begin
        if not Key.IsString then
          Continue;
        var PropertyValue: TGpJsProperty;
        if AttributeObject.TryGetOwnByKey(Key, PropertyValue) and PropertyValue.Enumerable then
        begin
          var Attribute: TGpJsValue;
          AttributeObject.TryGetByKey(Key, Attribute);
          if Attribute.IsString then
            Attributes := Attributes + [Key.StringValue, Attribute.StringValue]
          else
          begin
            if not GpJsTakePendingThrow(Reason) then
              Reason := ErrorValue(FBase.Scope, 'TypeError', 'Import attributes must be strings');
            Promise.RejectValue(Reason);
            Exit;
          end;
        end;
        if GpJsTakePendingThrow(Reason) then
        begin
          Promise.RejectValue(Reason);
          Exit;
        end;
      end;
    end;
  end;
  var KeepPromise := Result;
  FHeap.AddRoot(Promise);
  FHeap.EventLoop.QueueMicrotask(
    procedure
    begin
      var Previous := GpJsPushGCHeap(FHeap);
      try
        var Module: TModule;
        var Error, ErrorClass: string;
        var Capability: TGpJsPromise;
        GpJsTryPromise(KeepPromise, Capability);
        if not Request(AReferrer, Specifier, Attributes, Module, Error, ErrorClass) or
          not Link(Module, Error) then
        begin
          Capability.RejectValue(ErrorValue(FBase.Scope, ErrorClass, Error));
          Exit;
        end;
        var Evaluation := Evaluate(Module);
        var Fulfilled := TGpJsValue.MakeObject(TGpJsNativeFunction.Create('',
          function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
            out AResult: TGpJsValue): Boolean
          begin
            AResult := NamespaceOf(Module);
            Result := True;
          end, 0));
        var Mapped := Evaluation.ThenValue(Fulfilled, TGpJsValue.MakeUndefined, nil);
        Capability.ResolveValue(TGpJsValue.MakeObject(Mapped));
      finally
        var Capability: TGpJsPromise;
        if GpJsTryPromise(KeepPromise, Capability) then
          FHeap.RemoveRoot(Capability);
        GpJsPopGCHeap(Previous);
      end;
    end);
end;

function TGpJsModuleLoader.LinkSource(const AIdentity, ASource: string;
  out AError: string): Boolean;
begin
  var Previous := GpJsPushGCHeap(FHeap);
  try
    var Module: TModule;
    Result := Load(AIdentity, ASource, Module, AError) and Link(Module, AError);
  finally
    GpJsPopGCHeap(Previous);
  end;
end;

function TGpJsModuleLoader.EvaluateLinked(const AIdentity: string): TGpJsValue;
begin
  var Module: TModule;
  if not FModules.TryGetValue(AIdentity, Module) or not Module.Linked then
    Exit(TGpJsValue.MakeUndefined);
  var Previous := GpJsPushGCHeap(FHeap);
  try
    Result := TGpJsValue.MakeObject(Evaluate(Module));
  finally
    GpJsPopGCHeap(Previous);
  end;
end;

end.
