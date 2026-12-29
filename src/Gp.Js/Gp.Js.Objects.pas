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
    function HasPendingThrow: Boolean;
    function ToNumber(const AValue: TGpJsValue; out ANumber: Double): Boolean;
    procedure RaiseRangeError(const AMessage: string);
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
    SymbolKey: TGpJsValue; // stored identity and description for own-key enumeration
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

  // 65.m: one [[PrivateFieldDescriptors]] entry (spec PrivateFieldAdd):
  // a private field slot, a private method function, or a private
  // accessor pair (Getter/Setter independently may be undefined).
  TGpJsPrivateElementKind = (
    gpJsPrivateFieldElement,
    gpJsPrivateMethodElement,
    gpJsPrivateAccessorElement);

  TGpJsPrivateElement = record
    Kind: TGpJsPrivateElementKind;
    Value: TGpJsValue;   // field value / method function
    Getter: TGpJsValue;  // accessor pair only
    Setter: TGpJsValue;  // accessor pair only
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
    function HasOrdinaryPrototype: Boolean;
    // 44.e: key-typed property operations (string or Symbol key;
    // other kinds fall back to their ToJsString form, Pascal-side
    // convenience only — the evaluator passes ToPropertyKey results).
    function TryGetByKey(const AKey: TGpJsValue; out Value: TGpJsValue): Boolean;
    function HasByKey(const AKey: TGpJsValue): Boolean;
    function TryGetOwnByKey(const AKey: TGpJsValue; out PropertyValue: TGpJsProperty): Boolean;
    function TryDefineOwnByKey(const AKey: TGpJsValue;
      const Desc: TGpJsPropertyDescriptor): Boolean;
    function DefineOwnByKey(const AKey: TGpJsValue; const Value: TGpJsValue;
      const Writable, Enumerable, Configurable: Boolean): Boolean;
    function DefineAccessorByKey(const AKey: TGpJsValue;
      const AGetter, ASetter: TGpJsValue;
      const Enumerable, Configurable: Boolean): Boolean;
    function SetByKey(const AKey: TGpJsValue; const Value: TGpJsValue): Boolean;
    function DeleteByKey(const AKey: TGpJsValue): Boolean;
    // Own Symbol keys in insertion order (PropertyNames stays
    // string-only, as for-in/Object.keys require).
    function OwnSymbolKeys: TArray<TGpJsValue>;
    function OwnKeys: TArray<TGpJsValue>;
    function GetWithReceiver(const AKey, AReceiver: TGpJsValue;
      out AValue: TGpJsValue): Boolean;
    function SetWithReceiver(const AKey, AValue, AReceiver: TGpJsValue): Boolean;
    function PreventExtensions: Boolean;
    function DeleteProperty(const AKey: TGpJsValue): Boolean;
    property Prototype: IGpJsObject read GetPrototype;
    // 44.f internal slots: a JS-value slot ([[PrimitiveValue]] for
    // wrappers) and an owned Pascal slot
    // holding no JS references of its own (compiled RegExp patterns and dates;
    // Map/Set entry lists clear their JS references on GC sweep via
    // IGpJsInternalData). Neither is visible as a JS property.
    procedure SetInternalValue(const AValue: TGpJsValue);
    function TryGetInternalValue(out AValue: TGpJsValue): Boolean;
    function HasInternalValue: Boolean;
    procedure SetInternalData(const AData: TObject);
    function GetInternalData: TObject;
    // 44.f: true-Array brand (evaluator array literals and the Array
    // constructor set it; Array.isArray reads it).
    function IsArrayBrand: Boolean;
    procedure SetArrayBrand(const AValue: Boolean);
    // 44.f: [[Extensible]] (Object.preventExtensions et al.).
    function IsExtensible: Boolean;
    procedure SetExtensible(const AValue: Boolean);
    // 44.f completion: typed-array/ArrayBuffer storage. Kind -1 =
    // ordinary object, -2 = ArrayBuffer (owns FBytes), >= 0 = typed
    // array view (buffer object held in the internal value slot).
    // Element access converts little-endian per kind.
    function GetTypedArrayKind: Integer;
    procedure SetTypedArrayKind(const AKind: Integer;
      const AOffset, ALength: Int64);
    function GetTypedArrayOffset: Int64;
    function GetTypedArrayLength: Int64;
    function GetByteData: TArray<Byte>;
    procedure SetByteData(const ABytes: TArray<Byte>);
    // 65.k: [[ArrayBufferData]] detachment ($262.detachArrayBuffer).
    function IsDetached: Boolean;
    procedure DetachBuffer;
    function TypedArrayGetNumber(const AIndex: Int64;
      out ANumber: Double): Boolean;
    function TypedArraySetNumber(const AIndex: Int64;
      const ANumber: Double): Boolean;
    // 65.m: [[PrivateFieldDescriptors]] storage, keyed by the
    // runtime PrivateName id the evaluator allocates per class
    // definition evaluation (GpJsNewPrivateId). Private elements
    // are never ordinary properties: they do not appear in key
    // enumerations and are not forwarded by proxies.
    function HasPrivateElement(const AId: Int64): Boolean;
    function TryGetPrivateElement(const AId: Int64;
      out AElement: TGpJsPrivateElement): Boolean;
    function AddPrivateElement(const AId: Int64;
      const AElement: TGpJsPrivateElement): Boolean;
    function SetPrivateFieldValue(const AId: Int64;
      const AValue: TGpJsValue): Boolean;
  end;

  // 44.f: owned internal data that references JS values (Map/Set
  // entry lists) drops those references when the GC sweeps its
  // owner, so the entries stay collectable. Plain TObject
  // ownership (the owning TGpJsObject frees it in Destroy): an
  // interfaced data object would be destroyed early by the
  // transient refcount dip when ClearGCEdges touches it.
  TGpJsInternalData = class(TObject)
  public
    procedure ClearGCRefs; virtual;
  end;

  TGpJsTracedInternalData = class(TGpJsInternalData)
  private
    [weak] FOwner: IGpJsGCObject;
  protected
    procedure NotifyStore(const AValue: TGpJsValue);
  public
    procedure TraceGC(const ATracer: IGpJsGCTracer); virtual; abstract;
  end;

  TGpJsObject = class(TInterfacedObject, IGpJsObject, IGpJsValueObject, IGpJsGCObject)
  private
    // 44.b: insertion-ordered storage (10.a). Updating an existing
    // key keeps its position; removing drops it; re-adding appends.
    FProperties: TGpOrderedMap<string, TGpJsProperty>;
    // 44.e: Symbol-keyed storage, keyed by symbol identity (Int64 id);
    // distinct from every string key by construction.
    FSymbolProperties: TGpOrderedMap<Int64, TGpJsProperty>;
    // 65.m: private elements by PrivateName id (see the interface).
    FPrivateElements: TGpOrderedMap<Int64, TGpJsPrivateElement>;
    FPrototype: TGpJsObject; // non-owning [[Prototype]] reference; must outlive this object
    FGCHeap: TGpJsGCHeap;
    // 44.f internal slots (see IGpJsObject) and extensibility.
    FInternalValue: TGpJsValue;
    FHasInternalValue: Boolean;
    FInternalData: TObject;
    FIsArrayBrand: Boolean;
    FExtensible: Boolean;
    // 44.f completion: typed-array view state + ArrayBuffer bytes.
    FTaKind: Integer;
    FTaOffset: Int64;
    FTaLength: Int64;
    FBytes: TArray<Byte>;
    FDetached: Boolean;
    function OrdinaryStringKeys: TArray<string>;
    function OrdinarySymbolKeys: TArray<TGpJsValue>;
    function DefineStringProperty(const Name: string;
      const Desc: TGpJsPropertyDescriptor): Boolean;
    function DefineArrayProperty(const Name: string;
      const Desc: TGpJsPropertyDescriptor): Boolean;
    function TypedArrayIndex(const AKey: TGpJsValue; out AIndex: Int64): Boolean;
    function DeleteStringProperty(const Name: string): Boolean;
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
    function TrySetPrototype(const APrototype: IGpJsObject): Boolean; virtual;
    function TryGet(const Name: string; out Value: TGpJsValue): Boolean;
    function Has(const Name: string): Boolean;
    function GetPrototype: IGpJsObject; virtual;
    // 44.e: key-typed operations (see IGpJsObject).
    function TryGetByKey(const AKey: TGpJsValue; out Value: TGpJsValue): Boolean;
    function HasByKey(const AKey: TGpJsValue): Boolean; virtual;
    function TryGetOwnByKey(const AKey: TGpJsValue; out PropertyValue: TGpJsProperty): Boolean; virtual;
    function TryDefineOwnByKey(const AKey: TGpJsValue;
      const Desc: TGpJsPropertyDescriptor): Boolean; virtual;
    function DefineOwnByKey(const AKey: TGpJsValue; const Value: TGpJsValue;
      const Writable, Enumerable, Configurable: Boolean): Boolean;
    function DefineAccessorByKey(const AKey: TGpJsValue;
      const AGetter, ASetter: TGpJsValue;
      const Enumerable, Configurable: Boolean): Boolean;
    function SetByKey(const AKey: TGpJsValue; const Value: TGpJsValue): Boolean;
    function DeleteByKey(const AKey: TGpJsValue): Boolean; virtual;
    function OwnSymbolKeys: TArray<TGpJsValue>;
    function OwnKeys: TArray<TGpJsValue>; virtual;
    function GetWithReceiver(const AKey, AReceiver: TGpJsValue;
      out AValue: TGpJsValue): Boolean; virtual;
    function SetWithReceiver(const AKey, AValue, AReceiver: TGpJsValue): Boolean; virtual;
    function PreventExtensions: Boolean; virtual;
    function DeleteProperty(const AKey: TGpJsValue): Boolean; virtual;
    function HasOrdinaryPrototype: Boolean; virtual;
    // 44.f internal slots (see IGpJsObject).
    procedure SetInternalValue(const AValue: TGpJsValue);
    function TryGetInternalValue(out AValue: TGpJsValue): Boolean;
    function HasInternalValue: Boolean;
    procedure SetInternalData(const AData: TObject);
    function GetInternalData: TObject;
    function IsArrayBrand: Boolean; virtual;
    procedure SetArrayBrand(const AValue: Boolean);
    function IsExtensible: Boolean; virtual;
    procedure SetExtensible(const AValue: Boolean);
    // 44.f completion: typed-array storage (see IGpJsObject).
    function GetTypedArrayKind: Integer;
    procedure SetTypedArrayKind(const AKind: Integer;
      const AOffset, ALength: Int64);
    function GetTypedArrayOffset: Int64;
    function GetTypedArrayLength: Int64;
    function GetByteData: TArray<Byte>;
    procedure SetByteData(const ABytes: TArray<Byte>);
    // 65.k: [[ArrayBufferData]] detachment ($262.detachArrayBuffer).
    function IsDetached: Boolean;
    procedure DetachBuffer;
    function TypedArrayGetNumber(const AIndex: Int64;
      out ANumber: Double): Boolean;
    function TypedArraySetNumber(const AIndex: Int64;
      const ANumber: Double): Boolean;
    // 65.m: [[PrivateFieldDescriptors]] (see IGpJsObject).
    function HasPrivateElement(const AId: Int64): Boolean;
    function TryGetPrivateElement(const AId: Int64;
      out AElement: TGpJsPrivateElement): Boolean;
    function AddPrivateElement(const AId: Int64;
      const AElement: TGpJsPrivateElement): Boolean;
    function SetPrivateFieldValue(const AId: Int64;
      const AValue: TGpJsValue): Boolean;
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
  procedure GpJsInitPrimitiveWrapper(const AObject: IGpJsObject; const AValue: TGpJsValue);
  function GpJsWrapPrimitive(const APrototype: IGpJsObject; const AValue: TGpJsValue): TGpJsValue;
  procedure GpJsMarkRegExpPrototype(const APrototype: IGpJsObject);
  function GpJsRegExpRealm(const APrototype: IGpJsObject): Int64;
  function JsSameValue(const A, B: TGpJsValue): Boolean;
  function JsValidateDefine(const Cur: TGpJsProperty; const Has: Boolean;
    const Desc: TGpJsPropertyDescriptor; const DescIsData, DescIsAccessor,
    AExtensible: Boolean; out NewP: TGpJsProperty): Boolean;

  // 44.f completion: bytes per element for typed-array kinds
  // 0 Int8, 1 Uint8, 2 Uint8Clamped, 3 Int16, 4 Uint16, 5 Int32,
  // 6 Uint32, 7 Float32, 8 Float64.
  function GpJsTypedArrayBPE(const AKind: Integer): Integer;

  // 65.m: allocate a fresh runtime PrivateName identity. Ids are
  // unique across realms and evaluations, so branded instances of
  // two evaluations of the same class AST never share an element.
  function GpJsNewPrivateId: Int64;

var
  // Set by Gp.Js.Evaluator at initialization (see class comment above).
  GpJsAccessorInvoker: IGpJsAccessorInvoker;

implementation

uses
  System.Math,
  System.SyncObjs,
  System.SysUtils;

type
  TRegExpRealm = class
    Id: Int64;
  end;

var
  NextRegExpRealm: Int64;

procedure GpJsMarkRegExpPrototype(const APrototype: IGpJsObject);
begin
  var Realm := TRegExpRealm.Create;
  Realm.Id := TInterlocked.Increment(NextRegExpRealm);
  APrototype.SetInternalData(Realm);
end;

function GpJsRegExpRealm(const APrototype: IGpJsObject): Int64;
begin
  Result := 0;
  if APrototype = nil then
    Exit;
  var Data := APrototype.GetInternalData;
  if Data is TRegExpRealm then
    Result := TRegExpRealm(Data).Id;
end;

procedure GpJsInitPrimitiveWrapper(const AObject: IGpJsObject; const AValue: TGpJsValue);
begin
  AObject.SetInternalValue(AValue);
  if AValue.IsString then
  begin
    var Text := AValue.StringValue;
    AObject.DefineOwnProperty('length', TGpJsValue.MakeNumber(Length(Text)), False, False, False);
    for var I := 1 to Length(Text) do
      AObject.DefineOwnProperty(IntToStr(I - 1), TGpJsValue.MakeString(Text[I]), False, True, False);
  end;
end;

function GpJsWrapPrimitive(const APrototype: IGpJsObject; const AValue: TGpJsValue): TGpJsValue;
begin
  var Obj: IGpJsObject := TGpJsObject.Create;
  if APrototype <> nil then
    Obj.TrySetPrototype(APrototype);
  GpJsInitPrimitiveWrapper(Obj, AValue);
  Result := TGpJsValue.MakeObject(Obj);
end;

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

var
  GNextPrivateId: Int64;

function GpJsNewPrivateId: Int64;
begin
  Result := TInterlocked.Increment(GNextPrivateId);
end;

constructor TGpJsObject.Create;
begin
  inherited Create;
  FProperties := TGpOrderedMap<string, TGpJsProperty>.Create;
  FSymbolProperties := TGpOrderedMap<Int64, TGpJsProperty>.Create;
  FInternalValue := TGpJsValue.MakeUndefined;
  FExtensible := True;
  FTaKind := -1;
  GpJsTryRegisterCurrent(Self);
end;

function TGpJsObject.GCSelf: TObject;
begin
  Result := Self;
end;

procedure TracePropertyValues(const ATracer: IGpJsGCTracer; const P: TGpJsProperty);
begin
  if P.IsAccessor then
  begin
    ATracer.VisitValue(P.Getter);
    ATracer.VisitValue(P.Setter);
  end
  else
    ATracer.VisitValue(P.Value);
end;

procedure TGpJsObject.TraceGC(const ATracer: IGpJsGCTracer);
var
  Name: string;
  Id: Int64;
  P: TGpJsProperty;
  E: TGpJsPrivateElement;
begin
  for Name in FProperties.Keys do
    if FProperties.TryGetValue(Name, P) then
      TracePropertyValues(ATracer, P);
  for Id in FSymbolProperties.Keys do
    if FSymbolProperties.TryGetValue(Id, P) then
      TracePropertyValues(ATracer, P);
  if FPrivateElements <> nil then
    for Id in FPrivateElements.Keys do
      if FPrivateElements.TryGetValue(Id, E) then
      begin
        ATracer.VisitValue(E.Value);
        ATracer.VisitValue(E.Getter);
        ATracer.VisitValue(E.Setter);
      end;
  if FHasInternalValue then
    ATracer.VisitValue(FInternalValue);
  if FPrototype <> nil then
    ATracer.VisitObject(FPrototype);
  if FInternalData is TGpJsTracedInternalData then
    TGpJsTracedInternalData(FInternalData).TraceGC(ATracer);
end;

procedure TGpJsTracedInternalData.NotifyStore(const AValue: TGpJsValue);
begin
  GpJsGCBarrierValue(FOwner, AValue);
end;

procedure TGpJsInternalData.ClearGCRefs;
begin
  // Base fallback for holders with no JS-value references (DOM nodes,
  // headers, decoders, byte offsets). Every subclass holding TGpJsValue
  // or JS-object references overrides this (TJsMapData, TJsIterData,
  // TEventHolder, ...); called by TGpJsObject.ClearGCEdges on heap teardown.
end;

procedure TGpJsObject.ClearGCEdges;
begin
  FProperties.Clear;
  FSymbolProperties.Clear;
  if FPrivateElements <> nil then
    FPrivateElements.Clear;
  FPrototype := nil;
  FInternalValue := TGpJsValue.MakeUndefined;
  FHasInternalValue := False;
  // The heap is being torn down; drop the back-reference so that any
  // object escaping the heap (e.g. an eval result returned to the
  // caller) does not dereference a freed heap in GC barrier calls.
  FGCHeap := nil;
  if FInternalData is TGpJsInternalData then
    TGpJsInternalData(FInternalData).ClearGCRefs;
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
  FSymbolProperties.Free;
  FPrivateElements.Free;
  FInternalData.Free;
  inherited Destroy;
end;

function TGpJsObject.HasPrivateElement(const AId: Int64): Boolean;
begin
  Result := (FPrivateElements <> nil) and FPrivateElements.ContainsKey(AId);
end;

function TGpJsObject.TryGetPrivateElement(const AId: Int64;
  out AElement: TGpJsPrivateElement): Boolean;
begin
  Result := (FPrivateElements <> nil) and FPrivateElements.TryGetValue(AId, AElement);
  if not Result then
    AElement := Default(TGpJsPrivateElement);
end;

function TGpJsObject.AddPrivateElement(const AId: Int64;
  const AElement: TGpJsPrivateElement): Boolean;
begin
  Result := False;
  if FPrivateElements = nil then
    FPrivateElements := TGpOrderedMap<Int64, TGpJsPrivateElement>.Create
  else if FPrivateElements.ContainsKey(AId) then
    Exit;
  FPrivateElements.AddOrSetValue(AId, AElement);
  GpJsGCBarrierValue(Self, AElement.Value);
  GpJsGCBarrierValue(Self, AElement.Getter);
  GpJsGCBarrierValue(Self, AElement.Setter);
  Result := True;
end;

function TGpJsObject.SetPrivateFieldValue(const AId: Int64;
  const AValue: TGpJsValue): Boolean;
var
  E: TGpJsPrivateElement;
begin
  Result := False;
  if not TryGetPrivateElement(AId, E) then
    Exit;
  if E.Kind <> gpJsPrivateFieldElement then
    Exit;
  E.Value := AValue;
  FPrivateElements.AddOrSetValue(AId, E);
  GpJsGCBarrierValue(Self, AValue);
  Result := True;
end;

function TGpJsObject.HasOwn(const Name: string): Boolean;
var
  P: TGpJsProperty;
begin
  Result := TryGetOwn(Name, P);
end;

function TGpJsObject.TryGetOwn(const Name: string; out PropertyValue: TGpJsProperty): Boolean;
begin
  Result := TryGetOwnByKey(TGpJsValue.MakeString(Name), PropertyValue);
end;

function TGpJsObject.TryGetOwnValue(const Name: string; out Value: TGpJsValue): Boolean;
var
  P: TGpJsProperty;
begin
  Result := TryGetOwn(Name, P);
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

// 44.b/44.e shared [[DefineOwnProperty]] core: validation of Desc
// against the current property (when present), then application.
// Returns False when the redefinition is rejected (no result).
function JsValidateDefine(const Cur: TGpJsProperty; const Has: Boolean;
  const Desc: TGpJsPropertyDescriptor; const DescIsData, DescIsAccessor: Boolean;
  const AExtensible: Boolean;
  out NewP: TGpJsProperty): Boolean;
begin
  Result := False;
  if DescIsData and DescIsAccessor then
    Exit; // malformed descriptor (both kinds present)
  if (not Has) and (not AExtensible) then
    Exit; // 44.f: non-extensible objects reject new properties
  if Has and (not Cur.Configurable) then
  begin
    // ValidateAndApplyOwnProperty restrictions for a
    // non-configurable current property.
    if Desc.HasConfigurable and Desc.Configurable then
      Exit;
    if Desc.HasEnumerable and (Desc.Enumerable <> Cur.Enumerable) then
      Exit;
    if DescIsData and Cur.IsAccessor then
      Exit;
    if DescIsAccessor and (not Cur.IsAccessor) then
      Exit;
    if not Cur.IsAccessor then
    begin
      if Desc.HasWritable and (not Cur.Writable) and Desc.Writable then
        Exit;
      if Desc.HasValue and (not Cur.Writable) and
        (not JsSameValue(Cur.Value, Desc.Value)) then
        Exit;
    end
    else
    begin
      if Desc.HasGet and (not JsSameValue(Cur.Getter, Desc.Getter)) then
        Exit;
      if Desc.HasSet and (not JsSameValue(Cur.Setter, Desc.Setter)) then
        Exit;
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
  Result := True;
end;

procedure JsBarrierProperty(const ASelf: TGpJsObject; const P: TGpJsProperty);
begin
  // 44.c.2 barrier: an old source storing a young value is remembered.
  if P.IsAccessor then
  begin
    GpJsGCBarrierValue(ASelf, P.Getter);
    GpJsGCBarrierValue(ASelf, P.Setter);
  end
  else
    GpJsGCBarrierValue(ASelf, P.Value);
end;

function TGpJsObject.TryDefineOwnProperty(const Name: string;
  const Desc: TGpJsPropertyDescriptor): Boolean;
begin
  Result := TryDefineOwnByKey(TGpJsValue.MakeString(Name), Desc);
end;

function TGpJsObject.DefineStringProperty(const Name: string;
  const Desc: TGpJsPropertyDescriptor): Boolean;
var
  Cur, NewP: TGpJsProperty;
  Has: Boolean;
begin
  Has := FProperties.TryGetValue(Name, Cur);
  if not JsValidateDefine(Cur, Has, Desc, Desc.HasValue or Desc.HasWritable,
    Desc.HasGet or Desc.HasSet, FExtensible, NewP) then
    Exit(False);
  FProperties.AddOrSetValue(Name, NewP);
  JsBarrierProperty(Self, NewP);
  Result := True;
end;

function TGpJsObject.DefineArrayProperty(const Name: string;
  const Desc: TGpJsPropertyDescriptor): Boolean;
const
  Two32 = 4294967296.0;
var
  LengthProperty: TGpJsProperty;
  NewDesc, Update: TGpJsPropertyDescriptor;
  Number, NewLength: Double;
  Index: Cardinal;
  Keys: TArray<string>;
  I: Integer;
  MakeReadOnly: Boolean;
begin
  if Name <> 'length' then
  begin
    if not GpJsIsArrayIndex(Name, Index) then
      Exit(DefineStringProperty(Name, Desc));
    FProperties.TryGetValue('length', LengthProperty);
    if (Index >= LengthProperty.Value.Number) and not LengthProperty.Writable then
      Exit(False);
    if not DefineStringProperty(Name, Desc) then
      Exit(False);
    if Index >= LengthProperty.Value.Number then
    begin
      LengthProperty.Value := TGpJsValue.MakeNumber(Double(Index) + 1);
      FProperties.AddOrSetValue('length', LengthProperty);
    end;
    Exit(True);
  end;

  if not Desc.HasValue then
    Exit(DefineStringProperty(Name, Desc));
  if GpJsAccessorInvoker = nil then
  begin
    NewLength := Desc.Value.ToNumber;
    Number := NewLength;
  end
  else if not GpJsAccessorInvoker.ToNumber(Desc.Value, NewLength) or
    not GpJsAccessorInvoker.ToNumber(Desc.Value, Number) then
    Exit(False);
  if IsNan(NewLength) or IsInfinite(NewLength) then
    NewLength := 0
  else
  begin
    NewLength := Int(NewLength);
    NewLength := NewLength - Two32 * Int(NewLength / Two32);
    if NewLength < 0 then
      NewLength := NewLength + Two32;
  end;
  if IsNan(Number) or (Number <> NewLength) then
  begin
    if GpJsAccessorInvoker <> nil then
      GpJsAccessorInvoker.RaiseRangeError('Invalid array length');
    Exit(False);
  end;
  FProperties.TryGetValue('length', LengthProperty);
  NewDesc := Desc;
  NewDesc.Value := TGpJsValue.MakeNumber(NewLength);
  if NewLength >= LengthProperty.Value.Number then
    Exit(DefineStringProperty(Name, NewDesc));
  if not LengthProperty.Writable then
    Exit(False);
  MakeReadOnly := Desc.HasWritable and not Desc.Writable;
  if MakeReadOnly then
    NewDesc.Writable := True;
  if not DefineStringProperty(Name, NewDesc) then
    Exit(False);
  // Only visit existing indices, in descending order, even for sparse arrays.
  Keys := OrdinaryStringKeys;
  Result := True;
  for I := High(Keys) downto 0 do
    if GpJsIsArrayIndex(Keys[I], Index) then
    begin
      if Index < NewLength then
        Break;
      if not DeleteStringProperty(Keys[I]) then
      begin
        NewLength := Double(Index) + 1;
        Result := False;
        Break;
      end;
    end;
  if not Result or MakeReadOnly then
  begin
    Update := Default(TGpJsPropertyDescriptor);
    Update.HasValue := True;
    Update.Value := TGpJsValue.MakeNumber(NewLength);
    Update.HasWritable := MakeReadOnly;
    DefineStringProperty('length', Update);
  end;
end;

function TGpJsObject.TypedArrayIndex(const AKey: TGpJsValue; out AIndex: Int64): Boolean;
var
  Name: string;
  Num: Double;
begin
  if (FTaKind < 0) or not AKey.IsString then
    Exit(False);
  AIndex := -1;
  Name := AKey.StringValue;
  if Name = '-0' then
    Exit(True);
  Num := AKey.ToNumber;
  if TGpJsValue.MakeNumber(Num).ToJsString <> Name then
    Exit(False);
  if not IsNan(Num) and not IsInfinite(Num) and (Num >= 0) and
    (Num < FTaLength) and (Int(Num) = Num) then
    AIndex := Trunc(Num);
  Result := True;
end;

function TGpJsObject.TryDefineOwnByKey(const AKey: TGpJsValue;
  const Desc: TGpJsPropertyDescriptor): Boolean;
var
  Cur, NewP: TGpJsProperty;
  Has: Boolean;
  Index: Int64;
  Num: Double;
begin
  if TypedArrayIndex(AKey, Index) then
  begin
    if not TypedArrayGetNumber(Index, Num) or Desc.HasGet or Desc.HasSet or
      (Desc.HasConfigurable and not Desc.Configurable) or
      (Desc.HasEnumerable and not Desc.Enumerable) or
      (Desc.HasWritable and not Desc.Writable) then
      Exit(False);
    if not Desc.HasValue then
      Exit(True);
    if GpJsAccessorInvoker = nil then
      Num := Desc.Value.ToNumber
    else if not GpJsAccessorInvoker.ToNumber(Desc.Value, Num) then
      Exit(False);
    TypedArraySetNumber(Index, Num);
    Exit(True);
  end;
  if AKey.IsSymbol then
  begin
    Has := FSymbolProperties.TryGetValue(AKey.SymbolId, Cur);
    if not JsValidateDefine(Cur, Has, Desc, Desc.HasValue or Desc.HasWritable,
      Desc.HasGet or Desc.HasSet, FExtensible, NewP) then
      Exit(False);
    if not Has then
      NewP.SymbolKey := AKey;
    FSymbolProperties.AddOrSetValue(AKey.SymbolId, NewP);
    JsBarrierProperty(Self, NewP);
    Result := True;
  end
  else
  begin
    var Name := AKey.ToJsString;
    if FIsArrayBrand then
      Result := DefineArrayProperty(Name, Desc)
    else
      Result := DefineStringProperty(Name, Desc);
  end;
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
begin
  Result := SetByKey(TGpJsValue.MakeString(Name), Value);
end;

function TGpJsObject.Delete(const Name: string): Boolean;
begin
  Result := DeleteByKey(TGpJsValue.MakeString(Name));
end;

function TGpJsObject.DeleteStringProperty(const Name: string): Boolean;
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
  FSymbolProperties.Clear;
end;

function TGpJsObject.OrdinaryStringKeys: TArray<string>;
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

function TGpJsObject.OwnKeys: TArray<TGpJsValue>;
var
  Names: TArray<string>;
  Symbols: TArray<TGpJsValue>;
  I, IndexCount: NativeInt;
  Num: Double;
begin
  Names := OrdinaryStringKeys;
  Symbols := OrdinarySymbolKeys;
  IndexCount := 0;
  if (FTaKind >= 0) and TypedArrayGetNumber(0, Num) then
    IndexCount := FTaLength;
  SetLength(Result, IndexCount + Length(Names) + Length(Symbols));
  for I := 0 to IndexCount - 1 do
    Result[I] := TGpJsValue.MakeString(IntToStr(I));
  for I := 0 to High(Names) do
    Result[IndexCount + I] := TGpJsValue.MakeString(Names[I]);
  for I := 0 to High(Symbols) do
    Result[IndexCount + Length(Names) + I] := Symbols[I];
end;

function TGpJsObject.PropertyNames: TArray<string>;
var
  Keys: TArray<TGpJsValue>;
  Key: TGpJsValue;
  Count: Integer;
begin
  Keys := OwnKeys;
  SetLength(Result, Length(Keys));
  Count := 0;
  for Key in Keys do
    if Key.IsString then
    begin
      Result[Count] := Key.StringValue;
      Inc(Count);
    end;
  SetLength(Result, Count);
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
  begin
    if TryGetOwn(K, P) and P.Enumerable then
    begin
      Result[N] := K;
      Inc(N);
    end;
    if (GpJsAccessorInvoker <> nil) and GpJsAccessorInvoker.HasPendingThrow then
      Exit(nil);
  end;
  SetLength(Result, N);
end;

function TGpJsObject.OwnPropertyCount: Integer;
begin
  Result := Length(OwnKeys);
end;

function TGpJsObject.GetPrototype: IGpJsObject;
begin
  Result := FPrototype;
end;

function TGpJsObject.HasOrdinaryPrototype: Boolean;
begin
  Result := True;
end;

function TGpJsObject.PreventExtensions: Boolean;
begin
  FExtensible := False;
  Result := True;
end;

function TGpJsObject.TrySetPrototype(const APrototype: IGpJsObject): Boolean;
var
  Node, StartNode: TGpJsObject;
begin
  Result := False;
  // [[SetPrototypeOf]] fails on a non-extensible object unless the
  // new prototype is the current one (65.h: __proto__/setPrototypeOf
  // guard). Internal constructions set prototypes on fresh objects.
  if not FExtensible then
    Exit((APrototype = nil) and (FPrototype = nil) or
      ((APrototype <> nil) and (APrototype as TGpJsObject = FPrototype)));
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
    if not Node.HasOrdinaryPrototype then
      Break;
    Node := Node.FPrototype;
  end;
  FPrototype := StartNode;
  GpJsGCBarrierObject(Self, StartNode);
  Result := True;
end;

function TGpJsObject.TryGet(const Name: string; out Value: TGpJsValue): Boolean;
begin
  Result := TryGetByKey(TGpJsValue.MakeString(Name), Value);
end;

function TGpJsObject.Has(const Name: string): Boolean;
begin
  Result := HasByKey(TGpJsValue.MakeString(Name));
end;

// ---- 44.e: key-typed operations ----

function TGpJsObject.TryGetOwnByKey(const AKey: TGpJsValue;
  out PropertyValue: TGpJsProperty): Boolean;
var
  Index: Int64;
  Num: Double;
begin
  if TypedArrayIndex(AKey, Index) then
  begin
    PropertyValue := Default(TGpJsProperty);
    if not TypedArrayGetNumber(Index, Num) then
      Exit(False);
    PropertyValue.Value := TGpJsValue.MakeNumber(Num);
    PropertyValue.Writable := True;
    PropertyValue.Enumerable := True;
    PropertyValue.Configurable := True;
    Exit(True);
  end;
  if AKey.IsSymbol then
    Result := FSymbolProperties.TryGetValue(AKey.SymbolId, PropertyValue)
  else if AKey.IsString then
    Result := FProperties.TryGetValue(AKey.StringValue, PropertyValue)
  else
    Result := FProperties.TryGetValue(AKey.ToJsString, PropertyValue);
end;

function TGpJsObject.DefineOwnByKey(const AKey: TGpJsValue; const Value: TGpJsValue;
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
  Result := TryDefineOwnByKey(AKey, Desc);
end;

function TGpJsObject.DefineAccessorByKey(const AKey: TGpJsValue;
  const AGetter, ASetter: TGpJsValue;
  const Enumerable, Configurable: Boolean): Boolean;
var
  Desc: TGpJsPropertyDescriptor;
begin
  Desc := Default(TGpJsPropertyDescriptor);
  // Same merging convention as DefineAccessorProperty (string keys).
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
  Result := TryDefineOwnByKey(AKey, Desc);
end;

function TGpJsObject.TryGetByKey(const AKey: TGpJsValue; out Value: TGpJsValue): Boolean;
  function GetFromSelf: Boolean;
  begin
    Result := GetWithReceiver(AKey, TGpJsValue.MakeObject(Self), Value);
  end;
begin
  if RefCount <> 0 then
    Exit(GetFromSelf);
  // Pascal callers may hold an owner-freed object without an interface reference.
  TInterlocked.Increment(FRefCount);
  try
    Result := GetFromSelf;
  finally
    TInterlocked.Decrement(FRefCount);
  end;
end;

function TGpJsObject.GetWithReceiver(const AKey, AReceiver: TGpJsValue;
  out AValue: TGpJsValue): Boolean;
var
  P: TGpJsProperty;
  Index: Int64;
begin
  if TryGetOwnByKey(AKey, P) then
  begin
    if not P.IsAccessor then
      AValue := P.Value
    else if (GpJsAccessorInvoker <> nil) and (not P.Getter.IsUndefined) then
      Exit(GpJsAccessorInvoker.InvokeGetter(P.Getter, AReceiver, AValue))
    else
      AValue := TGpJsValue.MakeUndefined;
    Exit(True);
  end;
  if TypedArrayIndex(AKey, Index) then
  begin
    AValue := TGpJsValue.MakeUndefined;
    Exit(True);
  end;
  if FPrototype <> nil then
    Exit(FPrototype.GetWithReceiver(AKey, AReceiver, AValue));
  AValue := TGpJsValue.MakeUndefined;
  Result := False;
end;

function TGpJsObject.HasByKey(const AKey: TGpJsValue): Boolean;
var
  P: TGpJsProperty;
  Index: Int64;
begin
  Result := TryGetOwnByKey(AKey, P) or
    ((FPrototype <> nil) and not TypedArrayIndex(AKey, Index) and FPrototype.HasByKey(AKey));
end;

function TGpJsObject.SetByKey(const AKey: TGpJsValue; const Value: TGpJsValue): Boolean;
  function SetOnSelf: Boolean;
  begin
    Result := SetWithReceiver(AKey, Value, TGpJsValue.MakeObject(Self));
  end;
begin
  if RefCount <> 0 then
    Exit(SetOnSelf);
  TInterlocked.Increment(FRefCount);
  try
    Result := SetOnSelf;
  finally
    TInterlocked.Decrement(FRefCount);
  end;
end;

function TGpJsObject.SetWithReceiver(const AKey, AValue, AReceiver: TGpJsValue): Boolean;
var
  P: TGpJsProperty;
  Receiver: IGpJsObject;
  Desc: TGpJsPropertyDescriptor;
  Index: Int64;
  Num: Double;
begin
  if TypedArrayIndex(AKey, Index) then
  begin
    if AReceiver.IsObject and (AReceiver.ObjectValue = (Self as IGpJsValueObject)) then
    begin
      if GpJsAccessorInvoker = nil then
        Num := AValue.ToNumber
      else if not GpJsAccessorInvoker.ToNumber(AValue, Num) then
        Exit(False);
      TypedArraySetNumber(Index, Num);
      Exit(True);
    end;
    if not TypedArrayGetNumber(Index, Num) then
      Exit(True);
  end;
  if TryGetOwnByKey(AKey, P) then
  begin
    if P.IsAccessor then
      Exit((GpJsAccessorInvoker <> nil) and (not P.Setter.IsUndefined) and
        GpJsAccessorInvoker.InvokeSetter(P.Setter, AReceiver, AValue));
    if not P.Writable then
      Exit(False);
  end
  else if FPrototype <> nil then
    Exit(FPrototype.SetWithReceiver(AKey, AValue, AReceiver));
  if not (AReceiver.IsObject and Supports(AReceiver.ObjectValue, IGpJsObject, Receiver)) then
    Exit(False);
  if Receiver.TryGetOwnByKey(AKey, P) then
  begin
    if P.IsAccessor or not P.Writable then
      Exit(False);
    Desc := Default(TGpJsPropertyDescriptor);
    Desc.HasValue := True;
    Desc.Value := AValue;
    Exit(Receiver.TryDefineOwnByKey(AKey, Desc));
  end;
  if (GpJsAccessorInvoker <> nil) and GpJsAccessorInvoker.HasPendingThrow then
    Exit(False);
  Result := Receiver.DefineOwnByKey(AKey, AValue, True, True, True);
end;

function TGpJsObject.DeleteProperty(const AKey: TGpJsValue): Boolean;
var
  P: TGpJsProperty;
  Index: Int64;
  Num: Double;
begin
  if TypedArrayIndex(AKey, Index) then
    Exit(not TypedArrayGetNumber(Index, Num));
  Result := not TryGetOwnByKey(AKey, P) or DeleteByKey(AKey);
end;

function TGpJsObject.DeleteByKey(const AKey: TGpJsValue): Boolean;
var
  P: TGpJsProperty;
begin
  if not AKey.IsSymbol then
  begin
    if AKey.IsString then
      Exit(DeleteStringProperty(AKey.StringValue));
    Exit(DeleteStringProperty(AKey.ToJsString));
  end;
  Result := False;
  if not FSymbolProperties.TryGetValue(AKey.SymbolId, P) then
    Exit;
  if not P.Configurable then
    Exit;
  FSymbolProperties.Remove(AKey.SymbolId);
  Result := True;
end;

function TGpJsObject.OwnSymbolKeys: TArray<TGpJsValue>;
var
  Keys: TArray<TGpJsValue>;
  Key: TGpJsValue;
  Count: Integer;
begin
  Keys := OwnKeys;
  SetLength(Result, Length(Keys));
  Count := 0;
  for Key in Keys do
    if Key.IsSymbol then
    begin
      Result[Count] := Key;
      Inc(Count);
    end;
  SetLength(Result, Count);
end;

function TGpJsObject.OrdinarySymbolKeys: TArray<TGpJsValue>;
var
  Ids: TArray<Int64>;
  I: Integer;
  P: TGpJsProperty;
begin
  Ids := FSymbolProperties.Keys;
  SetLength(Result, Length(Ids));
  for I := 0 to High(Ids) do
  begin
    FSymbolProperties.TryGetValue(Ids[I], P);
    Result[I] := P.SymbolKey;
  end;
end;

// ---- 44.f: internal slots, Array brand, extensibility ----

procedure TGpJsObject.SetInternalValue(const AValue: TGpJsValue);
begin
  FInternalValue := AValue;
  FHasInternalValue := True;
  GpJsGCBarrierValue(Self, AValue);
end;

function TGpJsObject.TryGetInternalValue(out AValue: TGpJsValue): Boolean;
begin
  Result := FHasInternalValue;
  if Result then
    AValue := FInternalValue
  else
    AValue := TGpJsValue.MakeUndefined;
end;

function TGpJsObject.HasInternalValue: Boolean;
begin
  Result := FHasInternalValue;
end;

procedure TGpJsObject.SetInternalData(const AData: TObject);
begin
  if FInternalData = AData then
    Exit;
  FInternalData.Free;
  FInternalData := AData;
  if FInternalData is TGpJsTracedInternalData then
    TGpJsTracedInternalData(FInternalData).FOwner := Self;
end;

function TGpJsObject.GetInternalData: TObject;
begin
  Result := FInternalData;
end;

function TGpJsObject.IsArrayBrand: Boolean;
begin
  Result := FIsArrayBrand;
end;

procedure TGpJsObject.SetArrayBrand(const AValue: Boolean);
var
  Desc: TGpJsPropertyDescriptor;
begin
  FIsArrayBrand := AValue;
  if AValue and not FProperties.ContainsKey('length') then
  begin
    Desc := Default(TGpJsPropertyDescriptor);
    Desc.HasValue := True;
    Desc.Value := TGpJsValue.MakeNumber(0);
    Desc.HasWritable := True;
    Desc.Writable := True;
    DefineStringProperty('length', Desc);
  end;
end;

function TGpJsObject.IsExtensible: Boolean;
begin
  Result := FExtensible;
end;

procedure TGpJsObject.SetExtensible(const AValue: Boolean);
begin
  FExtensible := AValue;
end;

// ---- 44.f completion: typed arrays ----

const
  GpJsTaBPE: TArray<Integer> = [1, 1, 1, 2, 2, 4, 4, 4, 8];

function GpJsTypedArrayBPE(const AKind: Integer): Integer;
begin
  if (AKind >= 0) and (AKind <= High(GpJsTaBPE)) then
    Result := GpJsTaBPE[AKind]
  else
    Result := 0;
end;

function TGpJsObject.GetTypedArrayKind: Integer;
begin
  Result := FTaKind;
end;

procedure TGpJsObject.SetTypedArrayKind(const AKind: Integer;
  const AOffset, ALength: Int64);
begin
  FTaKind := AKind;
  FTaOffset := AOffset;
  FTaLength := ALength;
end;

function TGpJsObject.GetTypedArrayOffset: Int64;
begin
  Result := FTaOffset;
end;

function TGpJsObject.GetTypedArrayLength: Int64;
begin
  Result := FTaLength;
end;

function TGpJsObject.GetByteData: TArray<Byte>;
begin
  if FDetached then
    Result := nil
  else
    Result := FBytes;
end;

procedure TGpJsObject.SetByteData(const ABytes: TArray<Byte>);
begin
  FBytes := ABytes;
end;

function TGpJsObject.IsDetached: Boolean;
begin
  Result := FDetached and (FTaKind = -2);
end;

procedure TGpJsObject.DetachBuffer;
begin
  if FTaKind = -2 then
  begin
    FDetached := True;
    FBytes := nil;
  end;
end;

function TGpJsObject.TypedArrayGetNumber(const AIndex: Int64;
  out ANumber: Double): Boolean;
var
  BufObj: TGpJsObject;
  BufVal: TGpJsValue;
  Pos: Int64;
  BPE: Integer;
  U: UInt64;
  I: Integer;
  F32: Single;
begin
  ANumber := Double.NaN;
  Result := False;
  if FTaKind < 0 then
    Exit;
  if (AIndex < 0) or (AIndex >= FTaLength) then
    Exit;
  if not TryGetInternalValue(BufVal) then
    Exit;
  BufObj := BufVal.ObjectValue as TGpJsObject;
  if BufObj.FDetached then
    Exit;
  BPE := GpJsTypedArrayBPE(FTaKind);
  Pos := FTaOffset + AIndex * BPE;
  if (Pos < 0) or (Pos + BPE > Length(BufObj.FBytes)) then
    Exit;
  U := 0;
  for I := BPE - 1 downto 0 do
    U := (U shl 8) or UInt64(BufObj.FBytes[Pos + I]);
  case FTaKind of
    0: ANumber := Integer(Int8(U));
    1, 2: ANumber := U;
    3: ANumber := Integer(Int16(U));
    4: ANumber := U;
    5: ANumber := Integer(Int32(U));
    6: ANumber := U;
    7:
      begin
        var Bits: Cardinal := Cardinal(U);
        Move(Bits, F32, SizeOf(F32));
        ANumber := F32;
      end;
    8: Move(U, ANumber, SizeOf(ANumber));
  end;
  Result := True;
end;

function TGpJsObject.TypedArraySetNumber(const AIndex: Int64;
  const ANumber: Double): Boolean;
var
  BufObj: TGpJsObject;
  BufVal: TGpJsValue;
  Pos: Int64;
  BPE: Integer;
  U: UInt64;
  I: Integer;
  Mask: UInt64;
  D: Double;
  F32: Single;
begin
  Result := False;
  if FTaKind < 0 then
    Exit;
  if (AIndex < 0) or (AIndex >= FTaLength) then
    Exit(True); // out-of-range typed writes are ignored (spec)
  if not TryGetInternalValue(BufVal) then
    Exit;
  BufObj := BufVal.ObjectValue as TGpJsObject;
  if BufObj.FDetached then
    Exit(True); // writes through a detached buffer are ignored
  BPE := GpJsTypedArrayBPE(FTaKind);
  Pos := FTaOffset + AIndex * BPE;
  if (Pos < 0) or (Pos + BPE > Length(BufObj.FBytes)) then
    Exit;
  D := ANumber;
  if IsNan(D) then
  begin
    case FTaKind of
      7: F32 := Single.NaN;
      8: begin U := 0; Move(D, U, SizeOf(U)); end;
    else
      U := 0;
    end;
    if FTaKind = 7 then
    begin
      var Bits: Cardinal;
      Move(F32, Bits, SizeOf(Bits));
      U := Bits;
    end;
  end
  else if FTaKind = 8 then
    Move(D, U, SizeOf(U))
  else if FTaKind = 7 then
  begin
    F32 := Single(D);
    var Bits2: Cardinal;
    Move(F32, Bits2, SizeOf(Bits2));
    U := Bits2;
  end
  else if FTaKind = 2 then
  begin
    // Uint8Clamped: clamp + round ties-to-even (Delphi Round).
    if D <= 0 then
      U := 0
    else if D >= 255 then
      U := 255
    else
      U := UInt64(Round(D));
  end
  else
  begin
    var Truncated: Double := Trunc(D);
    var ModVal: Double := Frac(Truncated / 4294967296) * 4294967296;
    if ModVal < 0 then
      ModVal := ModVal + 4294967296;
    Mask := UInt64($FFFFFFFFFFFFFFFF);
    if BPE < 8 then
      Mask := (UInt64(1) shl (BPE * 8)) - 1;
    U := UInt64(Trunc(ModVal)) and Mask;
  end;
  for I := 0 to BPE - 1 do
  begin
    BufObj.FBytes[Pos + I] := Byte(U and $FF);
    U := U shr 8;
  end;
  Result := True;
end;

end.
