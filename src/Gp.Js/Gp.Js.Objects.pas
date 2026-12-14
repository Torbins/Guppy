{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

unit Gp.Js.Objects;

{$ALIGN 8}
{$MINENUMSIZE 4}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

interface

uses
  Gp.Collections,
  Gp.Js.GC,
  Gp.Js.Value;

const
  GpJsObjectUnitVersion = 1;

type
  // 43.c: accessor invocation hook. The evaluator registers an
  // implementation (via CallFunction) at startup; without one (unit
  // used standalone) accessors read as undefined and writes fail.
  IGpJsAccessorInvoker = interface
    ['{9E2B5A41-7C3D-4E8F-A1B2-5D6C7E8F9012}']
    function InvokeGetter(const AGetter: TGpJsValue; const AThis: TGpJsValue;
      out AResult: TGpJsValue): Boolean;
    function InvokeSetter(const ASetter: TGpJsValue; const AThis: TGpJsValue;
      const AValue: TGpJsValue): Boolean;
  end;

  TGpJsProperty = record
    Value: TGpJsValue;
    Writable: Boolean;
    Enumerable: Boolean;
    Configurable: Boolean;
    // 43.c accessors: when IsAccessor, Getter/Setter hold the accessor
    // functions (or undefined); Value/Writable are unused.
    IsAccessor: Boolean;
    Getter: TGpJsValue;
    Setter: TGpJsValue;
  end;

  // 44.b: partial property descriptor for [[DefineOwnProperty]]. A
  // field with its Has* flag clear keeps the current value (or the
  // default on creation: undefined/false). A descriptor carrying both
  // data fields (Value/Writable) and accessor fields (Get/Set) is
  // malformed and rejected.
  TGpJsPropertyDescriptor = record
    HasValue: Boolean;
    Value: TGpJsValue;
    HasWritable: Boolean;
    Writable: Boolean;
    HasGet: Boolean;
    Getter: TGpJsValue;
    HasSet: Boolean;
    Setter: TGpJsValue;
    HasEnumerable: Boolean;
    Enumerable: Boolean;
    HasConfigurable: Boolean;
    Configurable: Boolean;
  end;

  // Object API for interface-typed holders (extends the value-object
  // identity interface stored in TGpJsValue; the GC-object interface
  // is implemented alongside it). Construct via TGpJsObject.Create;
  // release by nil assignment, never .Free, once heap-registered.
  IGpJsObject = interface(IGpJsValueObject)
    ['{C44C0005-0001-4001-9001-000000000001}']
    function HasOwn(const Name: string): Boolean;
    function TryGetOwn(const Name: string; out PropertyValue: TGpJsProperty): Boolean;
    function TryGetOwnValue(const Name: string; out Value: TGpJsValue): Boolean;
    function DefineOwnProperty(const Name: string; const Value: TGpJsValue;
      const Writable, Enumerable, Configurable: Boolean): Boolean;
    function DefineAccessorProperty(const Name: string;
      const AGetter, ASetter: TGpJsValue;
      const Enumerable, Configurable: Boolean): Boolean;
    function TryDefineOwnProperty(const Name: string;
      const Desc: TGpJsPropertyDescriptor): Boolean;
    function SetProperty(const Name: string; const Value: TGpJsValue): Boolean;
    function Delete(const Name: string): Boolean;
    procedure Clear;
    function PropertyNames: TArray<string>;
    function EnumerablePropertyNames: TArray<string>;
    function OwnPropertyCount: Integer;
    function TrySetPrototype(const APrototype: IGpJsObject): Boolean;
    function TryGet(const Name: string; out Value: TGpJsValue): Boolean;
    function Has(const Name: string): Boolean;
    function GetPrototype: IGpJsObject;
    property Prototype: IGpJsObject read GetPrototype;
  end;

  TGpJsObject = class(TInterfacedObject, IGpJsObject, IGpJsValueObject, IGpJsGCObject)
  private
    // 44.b: insertion-ordered storage (10.a). Updating an existing
    // key keeps its position; removing drops it; re-adding appends.
    FProperties: TGpOrderedMap<string, TGpJsProperty>;
    FPrototype: TGpJsObject; // non-owning [[Prototype]] reference; must outlive this object
    FGCHeap: TGpJsGCHeap;
  public
    constructor Create;
    destructor Destroy; override;
    function HasOwn(const Name: string): Boolean;
    function TryGetOwn(const Name: string; out PropertyValue: TGpJsProperty): Boolean;
    function TryGetOwnValue(const Name: string; out Value: TGpJsValue): Boolean;
    // 44.b: full-descriptor defines with [[DefineOwnProperty]]
    // validation against any existing property. False means the
    // redefinition was rejected and the property is unchanged.
    function DefineOwnProperty(const Name: string; const Value: TGpJsValue;
      const Writable, Enumerable, Configurable: Boolean): Boolean;
    // An undefined getter/setter side means "not provided" (keeps the
    // existing side when merging into an accessor, as object/class
    // literal get+set pairs need); use TryDefineOwnProperty to set a
    // side explicitly to undefined.
    function DefineAccessorProperty(const Name: string;
      const AGetter, ASetter: TGpJsValue;
      const Enumerable, Configurable: Boolean): Boolean;
    function TryDefineOwnProperty(const Name: string;
      const Desc: TGpJsPropertyDescriptor): Boolean;
    // Ordinary [[Set]]; returns whether the write took effect (own
    // data updated/created, or a setter ran). Failing writes leave
    // the object unchanged (strict-mode TypeError is staged out).
    function SetProperty(const Name: string; const Value: TGpJsValue): Boolean;
    // Removes the property only when it exists and is configurable;
    // returns True iff removed. (The evaluator's `delete` operator
    // maps an absent property to true at its own level.)
    function Delete(const Name: string): Boolean;
    // Pascal-side reset (not a JS operation): removes every own
    // property regardless of attributes.
    procedure Clear;
    // Own keys in ECMAScript order: array-index keys ascending, then
    // remaining string keys in insertion order.
    function PropertyNames: TArray<string>;
    function EnumerablePropertyNames: TArray<string>;
    function OwnPropertyCount: Integer;
    function TrySetPrototype(const APrototype: IGpJsObject): Boolean;
    function TryGet(const Name: string; out Value: TGpJsValue): Boolean;
    function Has(const Name: string): Boolean;
    function GetPrototype: IGpJsObject;
    // 44.c.1 GC tracing: property values (incl. accessor functions)
    // plus the prototype edge. Clear drops both without running JS.
    function GCSelf: TObject;
    procedure TraceGC(const ATracer: IGpJsGCTracer); virtual;
    procedure ClearGCEdges; virtual;
    function GCHeap: TGpJsGCHeap;
    procedure GCSetHeap(const AHeap: TGpJsGCHeap);
    property Prototype: IGpJsObject read GetPrototype;
  end;

  // ECMAScript array index: canonical decimal form of a UInt32 other
  // than 2^32-1 ('0' and '4294967294' qualify; '01', '4294967295',
  // signs and spaces do not).
  function GpJsIsArrayIndex(const S: string; out AIndex: Cardinal): Boolean;

var
  // Set by Gp.Js.Evaluator at initialization (see class comment above).
  GpJsAccessorInvoker: IGpJsAccessorInvoker;

implementation

uses
  System.Math,
  System.SysUtils;

function GpJsIsArrayIndex(const S: string; out AIndex: Cardinal): Boolean;
var
  I: Integer;
  V: UInt64;
begin
  AIndex := 0;
  Result := False;
  if (S = '') or (Length(S) > 10) then
    Exit;
  if (Length(S) > 1) and (S[1] = '0') then
    Exit;
  V := 0;
  for I := 1 to Length(S) do
  begin
    if (S[I] < '0') or (S[I] > '9') then
      Exit;
    V := V * 10 + UInt64(Ord(S[I]) - Ord('0'));
  end;
  if V > 4294967294 then
    Exit;
  AIndex := Cardinal(V);
  Result := True;
end;

constructor TGpJsObject.Create;
begin
  inherited Create;
  FProperties := TGpOrderedMap<string, TGpJsProperty>.Create;
  GpJsTryRegisterCurrent(Self);
end;

function TGpJsObject.GCSelf: TObject;
begin
  Result := Self;
end;

procedure TGpJsObject.TraceGC(const ATracer: IGpJsGCTracer);
var
  Name: string;
  P: TGpJsProperty;
begin
  for Name in FProperties.Keys do
    if FProperties.TryGetValue(Name, P) then
    begin
      if P.IsAccessor then
      begin
        ATracer.VisitValue(P.Getter);
        ATracer.VisitValue(P.Setter);
      end
      else
        ATracer.VisitValue(P.Value);
    end;
  if FPrototype <> nil then
    ATracer.VisitObject(FPrototype);
end;

procedure TGpJsObject.ClearGCEdges;
begin
  FProperties.Clear;
  FPrototype := nil;
end;

function TGpJsObject.GCHeap: TGpJsGCHeap;
begin
  Result := FGCHeap;
end;

procedure TGpJsObject.GCSetHeap(const AHeap: TGpJsGCHeap);
begin
  FGCHeap := AHeap;
end;

destructor TGpJsObject.Destroy;
begin
  FProperties.Free;
  inherited Destroy;
end;

function TGpJsObject.HasOwn(const Name: string): Boolean;
begin
  Result := FProperties.ContainsKey(Name);
end;

function TGpJsObject.TryGetOwn(const Name: string; out PropertyValue: TGpJsProperty): Boolean;
begin
  Result := FProperties.TryGetValue(Name, PropertyValue);
end;

function TGpJsObject.TryGetOwnValue(const Name: string; out Value: TGpJsValue): Boolean;
var
  P: TGpJsProperty;
begin
  Result := FProperties.TryGetValue(Name, P);
  if Result then
    Value := P.Value
  else
    Value := TGpJsValue.MakeUndefined;
end;

function IsNegativeZero(const V: Double): Boolean;
var
  Bits: Int64;
begin
  Move(V, Bits, SizeOf(Bits));
  Result := Bits < 0;
end;

// ECMAScript SameValue: NaN equals NaN, +0 differs from -0.
function JsSameValue(const A, B: TGpJsValue): Boolean;
begin
  if A.Kind <> B.Kind then
    Exit(False);
  case A.Kind of
    gpJsValueUndefined, gpJsValueNull:
      Result := True;
    gpJsValueBoolean:
      Result := A.BooleanValue = B.BooleanValue;
    gpJsValueNumber:
      begin
        if IsNan(A.Number) and IsNan(B.Number) then
          Exit(True);
        if A.Number <> B.Number then
          Exit(False);
        if A.Number = 0 then
          Result := IsNegativeZero(A.Number) = IsNegativeZero(B.Number)
        else
          Result := True;
      end;
    gpJsValueString:
      Result := A.StringValue = B.StringValue;
    gpJsValueObject:
      Result := A.ObjectValue = B.ObjectValue;
    gpJsValueBigInt:
      Result := GpJsBigIntCompare(A, B) = 0;
    gpJsValueSymbol:
      Result := A.SymbolId = B.SymbolId;
  else
    Result := False;
  end;
end;

function TGpJsObject.TryDefineOwnProperty(const Name: string;
  const Desc: TGpJsPropertyDescriptor): Boolean;
var
  Cur, NewP: TGpJsProperty;
  Has: Boolean;
  DescIsData, DescIsAccessor: Boolean;
begin
  DescIsData := Desc.HasValue or Desc.HasWritable;
  DescIsAccessor := Desc.HasGet or Desc.HasSet;
  if DescIsData and DescIsAccessor then
    Exit(False); // malformed descriptor (both kinds present)
  Has := FProperties.TryGetValue(Name, Cur);
  if Has and (not Cur.Configurable) then
  begin
    // ValidateAndApplyOwnProperty restrictions for a
    // non-configurable current property.
    if Desc.HasConfigurable and Desc.Configurable then
      Exit(False);
    if Desc.HasEnumerable and (Desc.Enumerable <> Cur.Enumerable) then
      Exit(False);
    if DescIsData and Cur.IsAccessor then
      Exit(False);
    if DescIsAccessor and (not Cur.IsAccessor) then
      Exit(False);
    if not Cur.IsAccessor then
    begin
      if Desc.HasWritable and (not Cur.Writable) and Desc.Writable then
        Exit(False);
      if Desc.HasValue and (not Cur.Writable) and
        (not JsSameValue(Cur.Value, Desc.Value)) then
        Exit(False);
    end
    else
    begin
      if Desc.HasGet and (not JsSameValue(Cur.Getter, Desc.Getter)) then
        Exit(False);
      if Desc.HasSet and (not JsSameValue(Cur.Setter, Desc.Setter)) then
        Exit(False);
    end;
  end;
  if Has then
    NewP := Cur
  else
  begin
    NewP.Value := TGpJsValue.MakeUndefined;
    NewP.Writable := False;
    NewP.Enumerable := False;
    NewP.Configurable := False;
    NewP.IsAccessor := DescIsAccessor;
    NewP.Getter := TGpJsValue.MakeUndefined;
    NewP.Setter := TGpJsValue.MakeUndefined;
  end;
  // Kind conversion (configurable current property): fields the
  // descriptor does not mention fall back to the new kind's defaults.
  if Has and DescIsAccessor and (not Cur.IsAccessor) then
  begin
    NewP.IsAccessor := True;
    NewP.Value := TGpJsValue.MakeUndefined;
    NewP.Writable := False;
    NewP.Getter := TGpJsValue.MakeUndefined;
    NewP.Setter := TGpJsValue.MakeUndefined;
  end
  else if Has and DescIsData and Cur.IsAccessor then
  begin
    NewP.IsAccessor := False;
    NewP.Value := TGpJsValue.MakeUndefined;
    NewP.Writable := False;
    NewP.Getter := TGpJsValue.MakeUndefined;
    NewP.Setter := TGpJsValue.MakeUndefined;
  end;
  if Desc.HasValue then
    NewP.Value := Desc.Value;
  if Desc.HasWritable then
    NewP.Writable := Desc.Writable;
  if Desc.HasGet then
    NewP.Getter := Desc.Getter;
  if Desc.HasSet then
    NewP.Setter := Desc.Setter;
  if Desc.HasEnumerable then
    NewP.Enumerable := Desc.Enumerable;
  if Desc.HasConfigurable then
    NewP.Configurable := Desc.Configurable;
  FProperties.AddOrSetValue(Name, NewP);
  // 44.c.2 barrier: an old source storing a young value is remembered.
  if NewP.IsAccessor then
  begin
    GpJsGCBarrierValue(Self, NewP.Getter);
    GpJsGCBarrierValue(Self, NewP.Setter);
  end
  else
    GpJsGCBarrierValue(Self, NewP.Value);
  Result := True;
end;

function TGpJsObject.DefineOwnProperty(const Name: string; const Value: TGpJsValue;
  const Writable, Enumerable, Configurable: Boolean): Boolean;
var
  Desc: TGpJsPropertyDescriptor;
begin
  Desc := Default(TGpJsPropertyDescriptor);
  Desc.HasValue := True;
  Desc.Value := Value;
  Desc.HasWritable := True;
  Desc.Writable := Writable;
  Desc.HasEnumerable := True;
  Desc.Enumerable := Enumerable;
  Desc.HasConfigurable := True;
  Desc.Configurable := Configurable;
  Result := TryDefineOwnProperty(Name, Desc);
end;

function TGpJsObject.DefineAccessorProperty(const Name: string;
  const AGetter, ASetter: TGpJsValue;
  const Enumerable, Configurable: Boolean): Boolean;
var
  Desc: TGpJsPropertyDescriptor;
begin
  Desc := Default(TGpJsPropertyDescriptor);
  // Merging later literal get/set entries: an undefined side means
  // "not provided" and keeps the existing side (see interface note).
  Desc.HasGet := not AGetter.IsUndefined;
  Desc.Getter := AGetter;
  Desc.HasSet := not ASetter.IsUndefined;
  Desc.Setter := ASetter;
  if (not Desc.HasGet) and (not Desc.HasSet) then
  begin
    Desc.HasGet := True;
    Desc.Getter := TGpJsValue.MakeUndefined;
  end;
  Desc.HasEnumerable := True;
  Desc.Enumerable := Enumerable;
  Desc.HasConfigurable := True;
  Desc.Configurable := Configurable;
  Result := TryDefineOwnProperty(Name, Desc);
end;

function TGpJsObject.SetProperty(const Name: string; const Value: TGpJsValue): Boolean;
var
  P: TGpJsProperty;
  Node: TGpJsObject;
begin
  // Ordinary [[Set]]: own data properties keep attributes and only
  // writable ones change; accessors (own or inherited) go through
  // their setter with this = receiver; a non-writable prototype data
  // property blocks creation; a new own property gets all attributes.
  if FProperties.TryGetValue(Name, P) then
  begin
    if P.IsAccessor then
    begin
      if P.Setter.IsUndefined then
        Exit(False);
      if GpJsAccessorInvoker = nil then
        Exit(False); // standalone unit: no invoker linked (staged)
      Exit(GpJsAccessorInvoker.InvokeSetter(P.Setter,
        TGpJsValue.MakeObject(Self), Value));
    end;
    if not P.Writable then
      Exit(False);
    P.Value := Value;
    FProperties.AddOrSetValue(Name, P);
    GpJsGCBarrierValue(Self, Value);
    Exit(True);
  end;
  Node := FPrototype;
  while Node <> nil do
  begin
    if Node.FProperties.TryGetValue(Name, P) then
    begin
      if P.IsAccessor then
      begin
        if P.Setter.IsUndefined then
          Exit(False);
        if GpJsAccessorInvoker = nil then
          Exit(False); // standalone unit: no invoker linked (staged)
        Exit(GpJsAccessorInvoker.InvokeSetter(P.Setter,
          TGpJsValue.MakeObject(Self), Value));
      end;
      if not P.Writable then
        Exit(False);
      Break;
    end;
    Node := Node.FPrototype;
  end;
  Result := DefineOwnProperty(Name, Value, True, True, True);
end;

function TGpJsObject.Delete(const Name: string): Boolean;
var
  P: TGpJsProperty;
begin
  Result := False;
  if not FProperties.TryGetValue(Name, P) then
    Exit;
  if not P.Configurable then
    Exit;
  FProperties.Remove(Name);
  Result := True;
end;

procedure TGpJsObject.Clear;
begin
  FProperties.Clear;
end;

function TGpJsObject.PropertyNames: TArray<string>;
var
  Keys, IdxNames: TArray<string>;
  IdxVals: TArray<Cardinal>;
  K: string;
  Idx: Cardinal;
  I, J, N, IdxCount: Integer;
  TmpName: string;
  TmpVal: Cardinal;
begin
  Keys := FProperties.Keys;
  SetLength(IdxNames, Length(Keys));
  SetLength(IdxVals, Length(Keys));
  IdxCount := 0;
  for K in Keys do
    if GpJsIsArrayIndex(K, Idx) then
    begin
      IdxNames[IdxCount] := K;
      IdxVals[IdxCount] := Idx;
      Inc(IdxCount);
    end;
  // Insertion sort of the index keys ascending (count is typically
  // small; names are unique because index spelling is canonical).
  for I := 1 to IdxCount - 1 do
  begin
    TmpName := IdxNames[I];
    TmpVal := IdxVals[I];
    J := I - 1;
    while (J >= 0) and (IdxVals[J] > TmpVal) do
    begin
      IdxNames[J + 1] := IdxNames[J];
      IdxVals[J + 1] := IdxVals[J];
      Dec(J);
    end;
    IdxNames[J + 1] := TmpName;
    IdxVals[J + 1] := TmpVal;
  end;
  SetLength(Result, Length(Keys));
  N := 0;
  for I := 0 to IdxCount - 1 do
  begin
    Result[N] := IdxNames[I];
    Inc(N);
  end;
  for K in Keys do
    if not GpJsIsArrayIndex(K, Idx) then
    begin
      Result[N] := K;
      Inc(N);
    end;
end;

function TGpJsObject.EnumerablePropertyNames: TArray<string>;
var
  Names: TArray<string>;
  P: TGpJsProperty;
  K: string;
  N: Integer;
begin
  Names := PropertyNames;
  SetLength(Result, Length(Names));
  N := 0;
  for K in Names do
    if FProperties.TryGetValue(K, P) and P.Enumerable then
    begin
      Result[N] := K;
      Inc(N);
    end;
  SetLength(Result, N);
end;

function TGpJsObject.OwnPropertyCount: Integer;
begin
  Result := FProperties.Count;
end;

function TGpJsObject.GetPrototype: IGpJsObject;
begin
  Result := FPrototype;
end;

function TGpJsObject.TrySetPrototype(const APrototype: IGpJsObject): Boolean;
var
  Node, StartNode: TGpJsObject;
begin
  Result := False;
  if APrototype = nil then
  begin
    FPrototype := nil;
    Result := True;
    Exit;
  end;
  StartNode := APrototype as TGpJsObject;
  Node := StartNode;
  while Node <> nil do
  begin
    if Node = Self then
      Exit;
    Node := Node.FPrototype;
  end;
  FPrototype := StartNode;
  GpJsGCBarrierObject(Self, StartNode);
  Result := True;
end;

function TGpJsObject.TryGet(const Name: string; out Value: TGpJsValue): Boolean;
var
  Node: TGpJsObject;
  P: TGpJsProperty;
begin
  Node := Self;
  while Node <> nil do
  begin
    if Node.FProperties.TryGetValue(Name, P) then
    begin
      if P.IsAccessor then
      begin
        if P.Getter.IsUndefined then
        begin
          Value := TGpJsValue.MakeUndefined;
          Exit(True);
        end;
        if GpJsAccessorInvoker <> nil then
        begin
          if GpJsAccessorInvoker.InvokeGetter(P.Getter, TGpJsValue.MakeObject(Self), Value) then
            Exit(True);
          Value := TGpJsValue.MakeUndefined;
          Exit(False); // getter threw / not callable (staged)
        end;
        Value := TGpJsValue.MakeUndefined;
        Exit(True); // no invoker linked: staged read
      end;
      Value := P.Value;
      Exit(True);
    end;
    Node := Node.FPrototype;
  end;
  Value := TGpJsValue.MakeUndefined;
  Result := False;
end;

function TGpJsObject.Has(const Name: string): Boolean;
var
  Node: TGpJsObject;
  Dummy: TGpJsProperty;
begin
  Node := Self;
  while Node <> nil do
  begin
    if Node.FProperties.TryGetValue(Name, Dummy) then
      Exit(True);
    Node := Node.FPrototype;
  end;
  Result := False;
end;

end.
