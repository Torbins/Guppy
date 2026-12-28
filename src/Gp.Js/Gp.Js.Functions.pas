{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

unit Gp.Js.Functions;

{$ALIGN 8}
{$MINENUMSIZE 4}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

interface

uses
  Gp.Js.GC,
  Gp.Js.Objects,
  Gp.Js.Parser,
  Gp.Js.Scope,
  Gp.Js.Value;

const
  GpJsFunctionsUnitVersion = 1;

type
  // Marker for Supports-based type tests (Delphi `is` does not accept
  // interface right operands): identifies TGpJsFunction instances
  // behind a TGpJsValue without naming the class in checks.
  IGpJsThisIsFunction = interface
    ['{C44C0006-0001-4001-9001-000000000001}']
  end;

  TGpJsFunction = class(TGpJsObject, IGpJsThisIsFunction)
  private
    FName: string;
    FParameters: TArray<string>;
    FParamDefaults: TArray<TGpJsAst>; // aligned with FParameters; gpJsNodeInvalid = no default
    FRestIndex: Integer;              // -1 when there is no rest parameter
    FIsArrow: Boolean;
    FIsMethod: Boolean;               // object-literal method: no prototype, not a constructor
    FIsAsync: Boolean;                // 43.f syntax; 45: calls return TGpJsPromise via the evaluator async frame
    FIsClass: Boolean;                // 43.f: class constructor function
    FIsDerived: Boolean;              // extends a non-null superclass
    FSuperConstructor: TGpJsObject;   // superclass constructor object (nil for base/null)
    FFieldKeys: TArray<TGpJsValue>;   // 43.f instance field keys (44.e: string or Symbol, definition order)
    FFieldInits: TArray<TGpJsAst>;    // aligned initializers (gpJsNodeInvalid = no initializer)
    FHomePrototype: TGpJsObject;      // 43.f: home object for super in methods (nil otherwise)
    FIsGenerator: Boolean;            // 43.f.x: generator function (calling returns a generator object)
    FIsNative: Boolean;               // set by TGpJsNativeFunction.Create
    FFunctionLength: Integer;         // JS Function.length (before first default/rest)
    FBody: TGpJsAst;
    // Weak: scope bindings can reference this function (named FE,
    // recursive vars), so a strong ref would cycle scope<->function.
    [weak] FScope: IGpJsScope;
  public
    constructor Create(const AName: string; const AParameters: TArray<string>;
      const ABody: TGpJsAst; AScope: IGpJsScope = nil);
    function IsFunction: Boolean; virtual;
    // 43.b: attach default-expression ASTs (aligned, Invalid = none),
    // rest index (-1 = none), arrow flag, and JS length. Evaluator-built
    // functions call this after construction; Pascal-built ones keep
    // the no-defaults defaults (FunctionLength = Arity until set).
    procedure SetParamInfo(const ADefaults: TArray<TGpJsAst>;
      const ARestIndex: Integer; const AIsArrow: Boolean;
      const AFunctionLength: Integer; const AIsMethod: Boolean = False);
    // 43.f: mark async and/or attach class information.
    procedure SetAsync(const AValue: Boolean);
    procedure SetClassInfo(const ASuperConstructor: TGpJsObject;
      const ADerived: Boolean;
      const AFieldKeys: TArray<TGpJsValue>; const AFieldInits: TArray<TGpJsAst>);
    procedure SetHomePrototype(const AProto: IGpJsObject);
    procedure SetGenerator(const AValue: Boolean);
    property Name: string read FName;
    property Parameters: TArray<string> read FParameters;
    property ParamDefaults: TArray<TGpJsAst> read FParamDefaults;
    property RestIndex: Integer read FRestIndex;
    property IsArrow: Boolean read FIsArrow;
    property IsMethod: Boolean read FIsMethod;
    property IsAsync: Boolean read FIsAsync;
    property IsClass: Boolean read FIsClass;
    property IsDerived: Boolean read FIsDerived;
    property SuperConstructor: TGpJsObject read FSuperConstructor;
    property ClassFieldKeys: TArray<TGpJsValue> read FFieldKeys;
    property ClassFieldInits: TArray<TGpJsAst> read FFieldInits;
    property HomePrototype: TGpJsObject read FHomePrototype;
    property IsGenerator: Boolean read FIsGenerator;
    property FunctionLength: Integer read FFunctionLength;
    property Body: TGpJsAst read FBody;
    property Scope: IGpJsScope read FScope;
    function Arity: Integer; inline;
    // 44.d [[Construct]] eligibility: ordinary functions and classes
    // qualify; arrows, methods, generators and async functions do
    // not. Natives override (constructible only when opted in).
    function IsConstructor: Boolean; virtual;
    function GetFunctionRealm(out AScope: IGpJsScope): Boolean; virtual;
    function BoundTarget: TGpJsValue; virtual;
    function HasCustomConstruct: Boolean; virtual;
    function InvokeConstruct(const ANewTarget: TGpJsValue;
      const AArgs: TArray<TGpJsValue>; out AResult: TGpJsValue): Boolean; virtual;
    // 44.d native dispatch without class checks/casts at call sites.
    function IsNative: Boolean; virtual;
    function InvokeNative(const AThis: TGpJsValue;
      const AArgs: TArray<TGpJsValue>; out AResult: TGpJsValue): Boolean; virtual;
    // 44.c.1: closure/superclass/home edges in addition to properties.
    procedure TraceGC(const ATracer: IGpJsGCTracer); override;
    procedure ClearGCEdges; override;
  end;

  // 43.f.x: Pascal-implemented callable (generator next/throw/return and
  // future built-ins dispatch here from TGpJsEvaluator.CallFunction).
  TGpJsNativeFunc = reference to function(const AThis: TGpJsValue;
    const AArgs: TArray<TGpJsValue>; out AResult: TGpJsValue): Boolean;

  TGpJsNativeFunction = class(TGpJsFunction)
  private
    FNativeImpl: TGpJsNativeFunc;
    FConstructible: Boolean;
    FConstructImpl: TGpJsNativeFunc;
  public
    constructor Create(const AName: string; const AImpl: TGpJsNativeFunc;
      const ALength: Integer = 0; const AScope: IGpJsScope = nil);
    property NativeImpl: TGpJsNativeFunc read FNativeImpl;
    // 44.d: natives are non-constructors unless explicitly made so
    // (e.g. future built-in constructors); [[Construct]] then runs
    // the impl with the freshly allocated instance as `this`.
    procedure SetConstructible(const AValue: Boolean);
    procedure SetConstructImpl(const AImpl: TGpJsNativeFunc);
    function HasCustomConstruct: Boolean; override;
    function InvokeConstruct(const ANewTarget: TGpJsValue;
      const AArgs: TArray<TGpJsValue>; out AResult: TGpJsValue): Boolean; override;
    function IsConstructor: Boolean; override;
    function InvokeNative(const AThis: TGpJsValue;
      const AArgs: TArray<TGpJsValue>; out AResult: TGpJsValue): Boolean; override;
  end;

function GpJsTryFunction(const AValue: TGpJsValue; out AFunc: TGpJsFunction): Boolean;

implementation

uses
  System.SysUtils;

function GpJsTryFunction(const AValue: TGpJsValue; out AFunc: TGpJsFunction): Boolean;
var
  Marker: IGpJsThisIsFunction;
begin
  AFunc := nil;
  if not (AValue.IsObject and Supports(AValue.ObjectValue, IGpJsThisIsFunction, Marker)) then
    Exit(False);
  AFunc := Marker as TGpJsFunction;
  Result := AFunc.IsFunction;
  if not Result then
    AFunc := nil;
end;

constructor TGpJsFunction.Create(const AName: string; const AParameters: TArray<string>;
  const ABody: TGpJsAst; AScope: IGpJsScope);
begin
  inherited Create;
  FName := AName;
  FParameters := AParameters;
  FBody := ABody;
  FScope := AScope;
  FRestIndex := -1;
  FIsArrow := False;
  FFunctionLength := Length(FParameters);
end;

procedure TGpJsFunction.SetParamInfo(const ADefaults: TArray<TGpJsAst>;
  const ARestIndex: Integer; const AIsArrow: Boolean;
  const AFunctionLength: Integer; const AIsMethod: Boolean);
begin
  FParamDefaults := ADefaults;
  FRestIndex := ARestIndex;
  FIsArrow := AIsArrow;
  FFunctionLength := AFunctionLength;
  FIsMethod := AIsMethod;
end;

procedure TGpJsFunction.SetAsync(const AValue: Boolean);
begin
  FIsAsync := AValue;
end;

procedure TGpJsFunction.SetClassInfo(const ASuperConstructor: TGpJsObject;
  const ADerived: Boolean;
  const AFieldKeys: TArray<TGpJsValue>; const AFieldInits: TArray<TGpJsAst>);
begin
  FIsClass := True;
  FIsDerived := ADerived;
  FSuperConstructor := ASuperConstructor;
  GpJsGCBarrierObject(Self, ASuperConstructor);
  FFieldKeys := AFieldKeys;
  FFieldInits := AFieldInits;
end;

procedure TGpJsFunction.SetHomePrototype(const AProto: IGpJsObject);
begin
  if AProto <> nil then
    FHomePrototype := AProto as TGpJsObject
  else
    FHomePrototype := nil;
  GpJsGCBarrierObject(Self, FHomePrototype);
end;

procedure TGpJsFunction.SetGenerator(const AValue: Boolean);
begin
  FIsGenerator := AValue;
end;

function TGpJsFunction.IsConstructor: Boolean;
begin
  Result := (not FIsArrow) and (not FIsMethod) and (not FIsGenerator) and
    (not FIsAsync);
end;

constructor TGpJsNativeFunction.Create(const AName: string;
  const AImpl: TGpJsNativeFunc; const ALength: Integer; const AScope: IGpJsScope);
begin
  inherited Create(AName, nil, Default(TGpJsAst), AScope);
  FNativeImpl := AImpl;
  FIsNative := True;
  FConstructible := False;
  FFunctionLength := ALength;
  // 44.d: function own length/name (non-enumerable, non-writable,
  // configurable), as for evaluator-built functions.
  DefineOwnProperty('length', TGpJsValue.MakeNumber(ALength), False, False, True);
  DefineOwnProperty('name', TGpJsValue.MakeString(AName), False, False, True);
end;

procedure TGpJsNativeFunction.SetConstructible(const AValue: Boolean);
begin
  FConstructible := AValue;
end;

function TGpJsNativeFunction.IsConstructor: Boolean;
begin
  Result := FConstructible;
end;

function TGpJsFunction.GetFunctionRealm(out AScope: IGpJsScope): Boolean;
begin
  AScope := FScope;
  while (AScope <> nil) and (AScope.Parent <> nil) do
    AScope := AScope.Parent;
  Result := True;
end;

function TGpJsFunction.BoundTarget: TGpJsValue;
begin
  Result := TGpJsValue.MakeUndefined;
end;

function TGpJsFunction.HasCustomConstruct: Boolean;
begin
  Result := False;
end;

function TGpJsFunction.InvokeConstruct(const ANewTarget: TGpJsValue;
  const AArgs: TArray<TGpJsValue>; out AResult: TGpJsValue): Boolean;
begin
  AResult := TGpJsValue.MakeUndefined;
  Result := False;
end;

procedure TGpJsNativeFunction.SetConstructImpl(const AImpl: TGpJsNativeFunc);
begin
  FConstructImpl := AImpl;
end;

function TGpJsNativeFunction.HasCustomConstruct: Boolean;
begin
  Result := Assigned(FConstructImpl);
end;

function TGpJsNativeFunction.InvokeConstruct(const ANewTarget: TGpJsValue;
  const AArgs: TArray<TGpJsValue>; out AResult: TGpJsValue): Boolean;
begin
  Result := FConstructImpl(ANewTarget, AArgs, AResult);
end;

function TGpJsFunction.IsNative: Boolean;
begin
  Result := FIsNative;
end;

function TGpJsFunction.InvokeNative(const AThis: TGpJsValue;
  const AArgs: TArray<TGpJsValue>; out AResult: TGpJsValue): Boolean;
begin
  AResult := TGpJsValue.MakeUndefined;
  Result := False;
end;

function TGpJsNativeFunction.InvokeNative(const AThis: TGpJsValue;
  const AArgs: TArray<TGpJsValue>; out AResult: TGpJsValue): Boolean;
begin
  if not Assigned(FNativeImpl) then
  begin
    AResult := TGpJsValue.MakeUndefined;
    Exit(False);
  end;
  Result := FNativeImpl(AThis, AArgs, AResult);
end;

function TGpJsFunction.IsFunction: Boolean;
begin
  Result := True;
end;

function TGpJsFunction.Arity: Integer;
begin
  Result := Length(FParameters);
end;

procedure TGpJsFunction.TraceGC(const ATracer: IGpJsGCTracer);
begin
  inherited TraceGC(ATracer);
  if FScope <> nil then
    ATracer.VisitObject(FScope);
  if FSuperConstructor <> nil then
    ATracer.VisitObject(FSuperConstructor);
  if FHomePrototype <> nil then
    ATracer.VisitObject(FHomePrototype);
end;

procedure TGpJsFunction.ClearGCEdges;
begin
  inherited ClearGCEdges;
  FScope := nil;
  FSuperConstructor := nil;
  FHomePrototype := nil;
end;

end.
