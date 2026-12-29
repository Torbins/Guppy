{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the Mozilla Public }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

unit Gp.Js.Builtins;

{$ALIGN 8}
{$MINENUMSIZE 4}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

interface

uses
  System.Generics.Collections,
  Gp.EventLoop,
  Gp.Js.GC,
  Gp.Js.Objects,
  Gp.Js.Promise,
  Gp.Js.Scope,
  Gp.Js.Value;

type
  TGpJsSnapshotKind = (skArray, skString, skRegExpString);

  // 44.f: per-realm built-in constructors/prototypes, installed by
  // TGpJsRealm into the global scope (and mirrored on the global
  // object). Native closures capture this instance; the realm
  // frees it after dropping the heap pool (see Gp.Js.Realm).
  TGpJsBuiltins = class
  private
    FObjectCtor: IGpJsObject;
    FObjectProto: IGpJsObject;
    FFunctionCtor: IGpJsObject;
    FFunctionProto: IGpJsObject;
    FArrayCtor: IGpJsObject;
    FArrayProto: IGpJsObject;
    FStringCtor: IGpJsObject;
    FStringProto: IGpJsObject;
    FNumberCtor: IGpJsObject;
    FNumberProto: IGpJsObject;
    FBooleanCtor: IGpJsObject;
    FBooleanProto: IGpJsObject;
    FSymbolCtor: IGpJsObject;
    FSymbolProto: IGpJsObject;
    FBigIntCtor: IGpJsObject;
    FBigIntProto: IGpJsObject;
    FErrorCtor: IGpJsObject;
    FErrorProto: IGpJsObject;
    FRegExpCtor: IGpJsObject;
    FRegExpProto: IGpJsObject;
    FRegExpExecNative: TGpJsValue; // native RegExp.prototype.exec, for override detection
    FMapCtor: IGpJsObject;
    FMapProto: IGpJsObject;
    FSetCtor: IGpJsObject;
    FSetProto: IGpJsObject;
    FIteratorProto, FIteratorCtor, FWrapIteratorProto, FIteratorHelperProto: IGpJsObject;
    FSnapshotProtos: array[TGpJsSnapshotKind] of IGpJsObject;
    FMapIteratorProto: IGpJsObject;
    FSetIteratorProto: IGpJsObject;
    FDateProto: IGpJsObject;
    FArrayBufferCtor: IGpJsObject;
    FArrayBufferProto: IGpJsObject;
    FTypedArrayProto: IGpJsObject;
    FTaProtos: TArray<IGpJsObject>;
    FTaCtors: TArray<IGpJsObject>;
    FDataViewCtor: IGpJsObject;
    FDataViewProto: IGpJsObject;
    FIntlVal: TGpJsValue;
    FSymbolKeys: TDictionary<string, TGpJsValue>;
    FGlobalScope: IGpJsScope;
    FParseIntVal: TGpJsValue;
    FParseFloatVal: TGpJsValue;
    FMathVal: TGpJsValue;
    FJsonVal: TGpJsValue;
    FDateCtor: IGpJsObject;
    FWeakMapCtorVal: TGpJsValue;
    FWeakSetCtorVal: TGpJsValue;
    FErrorSubclassVals: TArray<TGpJsValue>;
    // 45: Promise constructor/prototype + the heap's event loop
    // (timers, queueMicrotask, requestAnimationFrame).
    FPromiseCtor: IGpJsObject;
    FPromiseProto: IGpJsObject;
    FEventLoop: TGpEventLoop;
    FRafTimers: TDictionary<Integer, Integer>;
    FNextRafId: Integer;
    procedure Build;
    procedure InstallObject;
    procedure InstallFunction;
    procedure InstallSymbolBigInt;
    procedure InstallStringNumberBoolean;
    procedure InstallArray;
    procedure InstallMathJson;
    procedure InstallErrors;
    procedure InstallIterator;
    procedure InstallMapSet;
    procedure InstallRegExp;
    procedure InstallDate;
    procedure InstallTypedArrays;
    procedure InstallPromise;
    // 45: AggregateError(errors, message) for Promise.any.
    function MakeAggregateError(const AErrors: TArray<TGpJsValue>): TGpJsValue;
    // 45: shared Promise.all/race/allSettled/any body.
    function PromiseCombinator(const AKind: Integer; const ACtor: TGpJsValue;
      const AArgs: TArray<TGpJsValue>; out AResult: TGpJsValue): Boolean;
    procedure InstallIntl;
    procedure BuildReflection(out AReflect, AProxy: TGpJsValue);
    function MakeProxy(const AArgs: TArray<TGpJsValue>; out AResult: TGpJsValue): Boolean;
    // 44.f completion: ArraySpeciesCreate for typed arrays —
    // honors a custom @@species when it returns a typed array of
    // the same kind (resized to ALength); default fresh view.
    function SpeciesTypedResult(const AThisObj: IGpJsObject;
      const AKind: Integer; const ALength: Int64;
      out AResult: TGpJsValue): Boolean;
    // 44.g completion: create an error of the named class and set
    // it as the pending throw (returns False for Exit(...) use).
    function FailWithError(const AClassName, AMsg: string): Boolean;
    procedure InstallGlobals(const AScope: IGpJsScope;
      const AGlobalObject: IGpJsObject);
  public
    destructor Destroy; override;
    property ObjectPrototype: IGpJsObject read FObjectProto;
    property ArrayConstructor: IGpJsObject read FArrayCtor;
    property FunctionPrototype: IGpJsObject read FFunctionProto;
    property ArrayPrototype: IGpJsObject read FArrayProto;
    property StringPrototype: IGpJsObject read FStringProto;
    property NumberPrototype: IGpJsObject read FNumberProto;
    property BooleanPrototype: IGpJsObject read FBooleanProto;
    property SymbolPrototype: IGpJsObject read FSymbolProto;
    property BigIntPrototype: IGpJsObject read FBigIntProto;
    property RegExpPrototype: IGpJsObject read FRegExpProto;
    property MapPrototype: IGpJsObject read FMapProto;
    property SetPrototype: IGpJsObject read FSetProto;
    property DatePrototype: IGpJsObject read FDateProto;
    property ErrorPrototype: IGpJsObject read FErrorProto;
    property PromisePrototype: IGpJsObject read FPromiseProto;
    property PromiseConstructor: IGpJsObject read FPromiseCtor;
    // 45: the heap's job/timer loop (pump from Pascal).
    property EventLoop: TGpEventLoop read FEventLoop;
    // 46: array/buffer constructors shared with the DOM bindings.
    function MakeArrayValue(const AItems: TArray<TGpJsValue>): TGpJsValue;
    function MakeUint8ArrayValue(const ABytes: TArray<Byte>): TGpJsValue;
    function MakeArrayBufferValue(const ABytes: TArray<Byte>): TGpJsValue;
    property ArrayBufferPrototype: IGpJsObject read FArrayBufferProto;
    property TypedArrayPrototype: IGpJsObject read FTypedArrayProto;
    property DataViewPrototype: IGpJsObject read FDataViewProto;
    // Creates and installs all built-ins; ABuiltins is owned by
    // the caller (the realm frees it after the heap pool).
    class procedure Install(const AHeap: TGpJsGCHeap;
      const AScope: IGpJsScope; const AGlobalObject: IGpJsObject;
      out ABuiltins: TGpJsBuiltins); static;
  end;

implementation

uses
  System.DateUtils,
  System.TimeSpan,
  System.Math,
  System.SysUtils,
  Gp.Base,
  Gp.Js.Environment,
  Gp.Js.Evaluator,
  Gp.Js.Functions,
  Gp.Js.Parser,
  Gp.Js.RegExp;

// ---- shared helpers ----

procedure DefData(const AObj: IGpJsObject; const AName: string;
  const AValue: TGpJsValue; const AWritable, AEnumerable, AConfigurable: Boolean);
begin
  AObj.DefineOwnProperty(AName, AValue, AWritable, AEnumerable, AConfigurable);
end;

function ArgAt(const AArgs: TArray<TGpJsValue>; const AI: Integer): TGpJsValue;
begin
  if AI <= High(AArgs) then
    Result := AArgs[AI]
  else
    Result := TGpJsValue.MakeUndefined;
end;

function TryAsObj(const AValue: TGpJsValue; out AObj: IGpJsObject): Boolean;
begin
  Result := AValue.IsObject and Supports(AValue.ObjectValue, IGpJsObject, AObj);
end;

function TryAsFunc(const AValue: TGpJsValue; out AFunc: TGpJsFunction): Boolean;
begin
  Result := GpJsTryFunction(AValue, AFunc);
end;

function CallValue(const AFuncVal, AThis: TGpJsValue;
  const AArgs: TArray<TGpJsValue>; out AResult: TGpJsValue): Boolean;
var
  F: TGpJsFunction;
begin
  Result := TryAsFunc(AFuncVal, F) and
    TGpJsEvaluator.CallFunction(F, AThis, AArgs, AResult);
end;

// Set during realm installation (after Function.prototype is
// created) so every subsequently created native inherits
// call/apply/bind/toString from it, per spec.
threadvar
  GFunctionProto: IGpJsObject;
  GInstallingScope: IGpJsScope;

function NativeVal(const AName: string; const AImpl: TGpJsNativeFunc;
  const ALen: Integer = 0; const AConstructible: Boolean = False;
  const AProto: IGpJsObject = nil): TGpJsValue;
var
  Fn: TGpJsNativeFunction;
  Proto: IGpJsObject;
begin
  Fn := TGpJsNativeFunction.Create(AName, AImpl, ALen, GInstallingScope);
  if AConstructible then
    Fn.SetConstructible(True);
  Proto := AProto;
  if Proto = nil then
    Proto := GFunctionProto;
  if Proto = nil then
    Proto := GpJsCurrentIntrinsicPrototype('Function');
  Fn.TrySetPrototype(Proto);
  Result := TGpJsValue.MakeObject(Fn);
end;

function NativeObj(const AName: string; const AImpl: TGpJsNativeFunc;
  const ALen: Integer = 0; const AConstructible: Boolean = False;
  const AProto: IGpJsObject = nil): IGpJsObject;
var
  V: TGpJsValue;
begin
  V := NativeVal(AName, AImpl, ALen, AConstructible, AProto);
  TryAsObj(V, Result);
end;

procedure DefMethod(const AObj: IGpJsObject; const AName: string;
  const AImpl: TGpJsNativeFunc; const ALen: Integer = 0);
begin
  DefData(AObj, AName, NativeVal(AName, AImpl, ALen), True, False, True);
end;

procedure DefMethodByKey(const AObj: IGpJsObject; const AKey: TGpJsValue;
  const AName: string; const AImpl: TGpJsNativeFunc; const ALen: Integer = 0);
begin
  AObj.DefineOwnByKey(AKey, NativeVal(AName, AImpl, ALen), True, False, True);
end;

procedure FinishCtor(const ACtor: IGpJsObject; const AProto: IGpJsObject;
  const AProtoParent: IGpJsObject);
begin
  // All built-in constructor `.prototype` properties are non-writable per spec.
  DefData(ACtor, 'prototype', TGpJsValue.MakeObject(AProto), False, False, False);
  if AProtoParent <> nil then
    AProto.TrySetPrototype(AProtoParent);
  DefData(AProto, 'constructor', TGpJsValue.MakeObject(ACtor), True, False, True);
end;

function NewPlainObject(const AProto: IGpJsObject): IGpJsObject;
begin
  Result := TGpJsObject.Create;
  if AProto <> nil then
    Result.TrySetPrototype(AProto);
end;

// Unwraps a wrapper receiver to its primitive; primitive receivers
// pass through when they have the expected kind (or ANeedKind=none).
function ReceiverPrim(const AThis: TGpJsValue; const AKind: TGpJsValueKind;
  out APrim: TGpJsValue): Boolean;
var
  Obj: IGpJsObject;
  Prim: TGpJsValue;
  S: string;
  N: Double;
begin
  APrim := AThis;
  Result := True;
  if AThis.IsObject then
  begin
    if not TryAsObj(AThis, Obj) then
      Exit(False);
    // Obtain the receiver's primitive value (the internal value for wrapper
    // objects, otherwise the object itself) and coerce it to the requested
    // kind (ToString/ToNumber). Symbol/BigInt/Boolean receivers are not
    // coerced: spec throws TypeError for them, which is preserved by the
    // pending throw set by JsToString/JsToNumber and re-emitted by the caller.
    if Obj.TryGetInternalValue(Prim) then
      APrim := Prim;
    if (AKind <> gpJsValueUndefined) and (APrim.Kind <> AKind) then
    begin
      case AKind of
        gpJsValueString:
          if JsToString(APrim, S) then
            APrim := TGpJsValue.MakeString(S)
          else
            Exit(False);
        gpJsValueNumber:
          if JsToNumber(APrim, N) then
            APrim := TGpJsValue.MakeNumber(N)
          else
            Exit(False);
        else
          Exit(False);
      end;
    end;
  end
  else if (AKind <> gpJsValueUndefined) and (AThis.Kind <> AKind) then
  begin
    case AKind of
      gpJsValueString:
        if JsToString(AThis, S) then
          APrim := TGpJsValue.MakeString(S)
          else
            Exit(False);
      gpJsValueNumber:
        if JsToNumber(AThis, N) then
          APrim := TGpJsValue.MakeNumber(N)
          else
            Exit(False);
      else
        Exit(False);
    end;
  end;
end;

// ToObject on a value using this realm's wrapper prototypes.
function ToObjectVal(const B: TGpJsBuiltins; const AValue: TGpJsValue;
  out AResult: TGpJsValue): Boolean;
begin
  AResult := AValue;
  Result := True;
  if AValue.IsObject then
    Exit;
  if AValue.IsNullish then
    Exit(False);
  case AValue.Kind of
    gpJsValueString: AResult := GpJsWrapPrimitive(B.StringPrototype, AValue);
    gpJsValueNumber: AResult := GpJsWrapPrimitive(B.NumberPrototype, AValue);
    gpJsValueBoolean: AResult := GpJsWrapPrimitive(B.BooleanPrototype, AValue);
    gpJsValueBigInt: AResult := GpJsWrapPrimitive(B.BigIntPrototype, AValue);
    gpJsValueSymbol: AResult := GpJsWrapPrimitive(B.SymbolPrototype, AValue);
  else
    Result := False;
  end;
end;

function ReceiverObject(const B: TGpJsBuiltins; const AThis: TGpJsValue;
  out AObj: IGpJsObject; out AObjVal: TGpJsValue): Boolean;
begin
  Result := ToObjectVal(B, AThis, AObjVal) and TryAsObj(AObjVal, AObj);
end;

function ToIntegerOrInf(const AValue: TGpJsValue; out AResult: Double): Boolean;
var
  N: Double;
begin
  Result := JsToNumber(AValue, N);
  AResult := N;
  // Finite binary64 numbers at or above 2^52 are already integral.
  if Result and (not IsNan(N)) and (Abs(N) < 4503599627370496.0) then
    AResult := Trunc(N);
end;

// Clamp a ToIntegerOrInf result to [ALo, AHi] before converting to
// Int64 (65.i: Trunc(±Infinity) as Int64 is undefined behaviour and
// produced garbage loop bounds in indexOf/lastIndexOf/splice).
function ClampInt64(const D: Double; const ALo, AHi: Int64): Int64;
begin
  if D <= Double(ALo) then
    Exit(ALo);
  if D >= Double(AHi) then
    Exit(AHi);
  Result := Trunc(D);
end;

function ToLength(const AObj: IGpJsObject; out AResult: Int64): Boolean;
var
  V: TGpJsValue;
  N: Double;
begin
  AResult := 0;
  Result := True;
  if not AObj.TryGet('length', V) then
    Exit(not GpJsHasPendingThrow);
  if not JsToNumber(V, N) then
    Exit(False);
  if IsNan(N) or (N <= 0) then
    Exit;
  if N > 9007199254740991 then
    AResult := 9007199254740991
  else
    AResult := Trunc(N);
end;

function ReadArrayLike(const AValue: TGpJsValue; out AItems: TArray<TGpJsValue>;
  const AKeysOnly: Boolean = False): Boolean;
var
  Obj: IGpJsObject;
  Count: Int64;
  I: Integer;
begin
  AItems := nil;
  if not TryAsObj(AValue, Obj) then
    Exit(GpJsTypeError('Expected an array-like object'));
  if not ToLength(Obj, Count) then
    Exit(False);
  if Count > MaxInt then
    Exit(GpJsTypeError('Array-like length exceeds the engine limit'));
  SetLength(AItems, Count);
  for I := 0 to High(AItems) do
  begin
    if not Obj.TryGet(IntToStr(I), AItems[I]) and GpJsHasPendingThrow then
      Exit(False);
    if AKeysOnly and not (AItems[I].IsString or AItems[I].IsSymbol) then
      Exit(GpJsTypeError('Proxy ownKeys entries must be strings or symbols'));
  end;
  Result := True;
end;

function GetProp(const AObj: IGpJsObject; const AName: string;
  out AValue: TGpJsValue): Boolean;
begin
  AValue := TGpJsValue.MakeUndefined;
  Result := AObj.TryGet(AName, AValue);
end;

function GetPropKey(const AObj: IGpJsObject; const AKey: TGpJsValue;
  out AValue: TGpJsValue): Boolean;
begin
  AValue := TGpJsValue.MakeUndefined;
  Result := AObj.TryGetByKey(AKey, AValue);
end;

function SetProp(const AObj: IGpJsObject; const AName: string;
  const AValue: TGpJsValue): Boolean;
begin
  Result := AObj.SetProperty(AName, AValue);
end;

function SetPropKey(const AObj: IGpJsObject; const AKey: TGpJsValue;
  const AValue: TGpJsValue): Boolean;
begin
  Result := AObj.SetByKey(AKey, AValue);
end;

function ToPropertyKeyV(const AValue: TGpJsValue; out AKey: TGpJsValue): Boolean;
begin
  Result := JsToPropertyKey(AValue, AKey);
end;

function OwnEnumerableKeys(const AObj: IGpJsObject): TArray<TGpJsValue>;
var
  Keys: TArray<TGpJsValue>;
  Key: TGpJsValue;
  P: TGpJsProperty;
  Count: Integer;
begin
  Keys := AObj.OwnKeys;
  Count := 0;
  SetLength(Result, Length(Keys));
  for Key in Keys do
  begin
    if AObj.TryGetOwnByKey(Key, P) and P.Enumerable then
    begin
      Result[Count] := Key;
      Inc(Count);
    end;
    if GpJsHasPendingThrow then
      Exit(nil);
  end;
  SetLength(Result, Count);
end;

function IsNegativeZero(const V: Double): Boolean;
var
  Bits: Int64;
begin
  Move(V, Bits, SizeOf(Bits));
  Result := Bits < 0;
end;

function SameValueZero(const A, B: TGpJsValue): Boolean;
begin
  if A.IsNumber and B.IsNumber and IsNan(A.Number) and IsNan(B.Number) then
    Exit(True);
  Result := StrictEqual(A, B);
end;

// ToPropertyDescriptor: reads the descriptor fields (getters run)
// and validates the data/accessor combination.
function ToDescriptor(const ADescVal: TGpJsValue;
  out ADesc: TGpJsPropertyDescriptor): Boolean;
const
  Fields: array[0..5] of string = ('enumerable', 'configurable', 'value',
    'writable', 'get', 'set');
var
  Obj: IGpJsObject;
  V: TGpJsValue;
  F: TGpJsFunction;
  I: Integer;
begin
  ADesc := Default(TGpJsPropertyDescriptor);
  Result := False;
  if not TryAsObj(ADescVal, Obj) then
    Exit;
  for I := Low(Fields) to High(Fields) do
  begin
    var Present := Obj.Has(Fields[I]);
    if GpJsHasPendingThrow then
      Exit;
    if not Present then
      Continue;
    if not Obj.TryGet(Fields[I], V) and GpJsHasPendingThrow then
      Exit;
    case I of
      0:
        begin
          ADesc.HasEnumerable := True;
          ADesc.Enumerable := V.ToBoolean;
        end;
      1:
        begin
          ADesc.HasConfigurable := True;
          ADesc.Configurable := V.ToBoolean;
        end;
      2:
        begin
          ADesc.HasValue := True;
          ADesc.Value := V;
        end;
      3:
        begin
          ADesc.HasWritable := True;
          ADesc.Writable := V.ToBoolean;
        end;
      4:
        begin
          if not V.IsUndefined and not TryAsFunc(V, F) then
            Exit;
          ADesc.HasGet := True;
          ADesc.Getter := V;
        end;
      5:
        begin
          if not V.IsUndefined and not TryAsFunc(V, F) then
            Exit;
          ADesc.HasSet := True;
          ADesc.Setter := V;
        end;
    end;
  end;
  Result := not ((ADesc.HasGet or ADesc.HasSet) and
    (ADesc.HasValue or ADesc.HasWritable));
end;

function CompleteDescriptor(const ADesc: TGpJsPropertyDescriptor): TGpJsPropertyDescriptor;
begin
  Result := ADesc;
  Result.HasEnumerable := True;
  Result.HasConfigurable := True;
  if ADesc.HasGet or ADesc.HasSet then
  begin
    Result.HasGet := True;
    Result.HasSet := True;
  end
  else
  begin
    Result.HasValue := True;
    Result.HasWritable := True;
  end;
end;

function MakePartialDescriptorObject(const AProto: IGpJsObject;
  const ADesc: TGpJsPropertyDescriptor): TGpJsValue;
var
  Obj: IGpJsObject;
begin
  Obj := NewPlainObject(AProto);
  if ADesc.HasValue then
    DefData(Obj, 'value', ADesc.Value, True, True, True);
  if ADesc.HasWritable then
    DefData(Obj, 'writable', TGpJsValue.MakeBoolean(ADesc.Writable), True, True, True);
  if ADesc.HasGet then
    DefData(Obj, 'get', ADesc.Getter, True, True, True);
  if ADesc.HasSet then
    DefData(Obj, 'set', ADesc.Setter, True, True, True);
  if ADesc.HasEnumerable then
    DefData(Obj, 'enumerable', TGpJsValue.MakeBoolean(ADesc.Enumerable), True, True, True);
  if ADesc.HasConfigurable then
    DefData(Obj, 'configurable', TGpJsValue.MakeBoolean(ADesc.Configurable), True, True, True);
  Result := TGpJsValue.MakeObject(Obj);
end;

function MakeDescriptorObject(const AProto: IGpJsObject;
  const AProp: TGpJsProperty): TGpJsValue;
var
  Obj: IGpJsObject;
begin
  Obj := NewPlainObject(AProto);
  if AProp.IsAccessor then
  begin
    DefData(Obj, 'get', AProp.Getter, True, True, True);
    DefData(Obj, 'set', AProp.Setter, True, True, True);
  end
  else
  begin
    DefData(Obj, 'value', AProp.Value, True, True, True);
    DefData(Obj, 'writable', TGpJsValue.MakeBoolean(AProp.Writable), True, True, True);
  end;
  DefData(Obj, 'enumerable', TGpJsValue.MakeBoolean(AProp.Enumerable), True, True, True);
  DefData(Obj, 'configurable', TGpJsValue.MakeBoolean(AProp.Configurable), True, True, True);
  Result := TGpJsValue.MakeObject(Obj);
end;

type
  TJsProxyDispatch = record
  private
    FEntered: Boolean;
  public
    class operator Initialize(out Dest: TJsProxyDispatch);
    class operator Finalize(var Dest: TJsProxyDispatch);
    function Enter: Boolean;
  end;

  TJsProxy = class(TGpJsFunction)
  private
    FTarget, FHandler: IGpJsObject;
    FBuiltins: TGpJsBuiltins;
    FCallable, FConstructor: Boolean;
    function Snapshot(out ATarget: IGpJsObject): Boolean;
    function GetTrap(const AName: string; var ADispatch: TJsProxyDispatch;
      out ATarget, AHandler: IGpJsObject; out ATrap: TGpJsValue): Boolean;
  public
    constructor Create(const ABuiltins: TGpJsBuiltins; const ATarget, AHandler: IGpJsObject);
    procedure Revoke;
    function IsFunction: Boolean; override;
    function IsConstructor: Boolean; override;
    function GetFunctionRealm(out AScope: IGpJsScope): Boolean; override;
    function IsNative: Boolean; override;
    function HasCustomConstruct: Boolean; override;
    function InvokeNative(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean; override;
    function InvokeConstruct(const ANewTarget: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean; override;
    function GetWithReceiver(const AKey, AReceiver: TGpJsValue;
      out AValue: TGpJsValue): Boolean; override;
    function SetWithReceiver(const AKey, AValue, AReceiver: TGpJsValue): Boolean; override;
    function HasByKey(const AKey: TGpJsValue): Boolean; override;
    function DeleteProperty(const AKey: TGpJsValue): Boolean; override;
    function DeleteByKey(const AKey: TGpJsValue): Boolean; override;
    function TryGetOwnByKey(const AKey: TGpJsValue; out PropertyValue: TGpJsProperty): Boolean; override;
    function TryDefineOwnByKey(const AKey: TGpJsValue;
      const Desc: TGpJsPropertyDescriptor): Boolean; override;
    function OwnKeys: TArray<TGpJsValue>; override;
    function GetPrototype: IGpJsObject; override;
    function TrySetPrototype(const APrototype: IGpJsObject): Boolean; override;
    function HasOrdinaryPrototype: Boolean; override;
    function IsExtensible: Boolean; override;
    function PreventExtensions: Boolean; override;
    function IsArrayBrand: Boolean; override;
    procedure TraceGC(const ATracer: IGpJsGCTracer); override;
    procedure ClearGCEdges; override;
  end;

threadvar
  GProxyDispatchDepth: Integer;

class operator TJsProxyDispatch.Initialize(out Dest: TJsProxyDispatch);
begin
  Dest.FEntered := False;
end;

class operator TJsProxyDispatch.Finalize(var Dest: TJsProxyDispatch);
begin
  if Dest.FEntered then
    Dec(GProxyDispatchDepth);
end;

function TJsProxyDispatch.Enter: Boolean;
begin
  // A proxy can participate in a prototype cycle without running JS code
  // (for example, an empty handler forwarding to a target that inherits it).
  if GProxyDispatchDepth >= 256 then
  begin
    GpJsAccessorInvoker.RaiseRangeError('Proxy operation recursion limit exceeded');
    Exit(False);
  end;
  Inc(GProxyDispatchDepth);
  FEntered := True;
  Result := True;
end;

type
  TJsProxyRevoker = class(TGpJsNativeFunction)
  public
    function InvokeNative(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean; override;
  end;

  TJsBoundFunction = class(TGpJsNativeFunction)
  private
    FTarget, FThis: TGpJsValue;
    FArgs: TArray<TGpJsValue>;
  public
    constructor Create(const ATarget, AThis: TGpJsValue;
      const AArgs: TArray<TGpJsValue>; const AName: string; const ALength: Double);
    function BoundTarget: TGpJsValue; override;
    function GetFunctionRealm(out AScope: IGpJsScope): Boolean; override;
    function HasCustomConstruct: Boolean; override;
    function InvokeNative(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean; override;
    function InvokeConstruct(const ANewTarget: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean; override;
    procedure TraceGC(const ATracer: IGpJsGCTracer); override;
    procedure ClearGCEdges; override;
  end;

constructor TJsBoundFunction.Create(const ATarget, AThis: TGpJsValue;
  const AArgs: TArray<TGpJsValue>; const AName: string; const ALength: Double);
var
  Target: TGpJsFunction;
begin
  inherited Create(AName, nil);
  FTarget := ATarget;
  FThis := AThis;
  FArgs := AArgs;
  TryAsFunc(ATarget, Target);
  SetConstructible(Target.IsConstructor);
  DefineOwnProperty('length', TGpJsValue.MakeNumber(ALength), False, False, True);
end;

function TJsBoundFunction.BoundTarget: TGpJsValue;
begin
  Result := FTarget;
end;

function TJsBoundFunction.GetFunctionRealm(out AScope: IGpJsScope): Boolean;
var
  Target: TGpJsFunction;
begin
  Result := TryAsFunc(FTarget, Target) and Target.GetFunctionRealm(AScope);
end;

function TJsBoundFunction.HasCustomConstruct: Boolean;
begin
  Result := True;
end;

function TJsBoundFunction.InvokeNative(const AThis: TGpJsValue;
  const AArgs: TArray<TGpJsValue>; out AResult: TGpJsValue): Boolean;
begin
  Result := CallValue(FTarget, FThis, FArgs + AArgs, AResult);
end;

function TJsBoundFunction.InvokeConstruct(const ANewTarget: TGpJsValue;
  const AArgs: TArray<TGpJsValue>; out AResult: TGpJsValue): Boolean;
var
  NewTarget: TGpJsValue;
begin
  NewTarget := ANewTarget;
  if JsSameValue(ANewTarget, TGpJsValue.MakeObject(Self)) then
    NewTarget := FTarget;
  Result := TGpJsEvaluator.ConstructWithNewTarget(FTarget, NewTarget, FArgs + AArgs, AResult);
end;

procedure TJsBoundFunction.TraceGC(const ATracer: IGpJsGCTracer);
begin
  inherited;
  ATracer.VisitValue(FTarget);
  ATracer.VisitValue(FThis);
  for var Arg in FArgs do
    ATracer.VisitValue(Arg);
end;

procedure TJsBoundFunction.ClearGCEdges;
begin
  inherited;
  FTarget := TGpJsValue.MakeUndefined;
  FThis := TGpJsValue.MakeUndefined;
  FArgs := nil;
end;

function TJsProxyRevoker.InvokeNative(const AThis: TGpJsValue;
  const AArgs: TArray<TGpJsValue>; out AResult: TGpJsValue): Boolean;
var
  ProxyValue: TGpJsValue;
begin
  if TryGetInternalValue(ProxyValue) and ProxyValue.IsObject then
  begin
    SetInternalValue(TGpJsValue.MakeUndefined);
    (ProxyValue.ObjectValue as TJsProxy).Revoke;
  end;
  AResult := TGpJsValue.MakeUndefined;
  Result := True;
end;

constructor TJsProxy.Create(const ABuiltins: TGpJsBuiltins; const ATarget, AHandler: IGpJsObject);
var
  Func: TGpJsFunction;
begin
  inherited Create('', nil, Default(TGpJsAst));
  FBuiltins := ABuiltins;
  FTarget := ATarget;
  FHandler := AHandler;
  FCallable := TryAsFunc(TGpJsValue.MakeObject(ATarget), Func);
  FConstructor := FCallable and Func.IsConstructor;
  GpJsGCBarrierObject(Self, ATarget as TGpJsObject);
  GpJsGCBarrierObject(Self, AHandler as TGpJsObject);
end;

procedure TJsProxy.Revoke;
begin
  FHandler := nil;
  FTarget := nil;
end;

procedure TJsProxy.TraceGC(const ATracer: IGpJsGCTracer);
begin
  inherited;
  if FTarget <> nil then
    ATracer.VisitObject(FTarget as TGpJsObject);
  if FHandler <> nil then
    ATracer.VisitObject(FHandler as TGpJsObject);
end;

procedure TJsProxy.ClearGCEdges;
begin
  Revoke;
  inherited;
end;

function TJsProxy.IsFunction: Boolean;
begin
  Result := FCallable;
end;

function TJsProxy.IsConstructor: Boolean;
begin
  Result := FConstructor;
end;

function TJsProxy.GetFunctionRealm(out AScope: IGpJsScope): Boolean;
var
  Target: IGpJsObject;
  Func: TGpJsFunction;
begin
  Result := Snapshot(Target) and TryAsFunc(TGpJsValue.MakeObject(Target), Func) and
    Func.GetFunctionRealm(AScope);
end;

function TJsProxy.IsNative: Boolean;
begin
  Result := True;
end;

function TJsProxy.HasCustomConstruct: Boolean;
begin
  Result := True;
end;

function TJsProxy.HasOrdinaryPrototype: Boolean;
begin
  Result := False;
end;

function TJsProxy.Snapshot(out ATarget: IGpJsObject): Boolean;
begin
  ATarget := FTarget;
  Result := (ATarget <> nil) or GpJsTypeError('Proxy has been revoked');
end;

function TJsProxy.GetTrap(const AName: string; var ADispatch: TJsProxyDispatch;
  out ATarget, AHandler: IGpJsObject; out ATrap: TGpJsValue): Boolean;
var
  Func: TGpJsFunction;
begin
  if not ADispatch.Enter or not Snapshot(ATarget) then
    Exit(False);
  AHandler := FHandler;
  if not AHandler.TryGet(AName, ATrap) and GpJsHasPendingThrow then
    Exit(False);
  Result := ATrap.IsNullish or TryAsFunc(ATrap, Func) or
    GpJsTypeError('Proxy trap ' + AName + ' is not callable');
end;

function MakeArrayFromList(const AProto: IGpJsObject;
  const AItems: TArray<TGpJsValue>): TGpJsValue; forward;

function ProxyTrapArray(const ABuiltins: TGpJsBuiltins;
  const AItems: TArray<TGpJsValue>): TGpJsValue;
var
  Proto: IGpJsObject;
begin
  Proto := GpJsCurrentIntrinsicPrototype('Array');
  if Proto = nil then
    Proto := ABuiltins.ArrayPrototype;
  Result := MakeArrayFromList(Proto, AItems);
end;

function TJsProxy.InvokeNative(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
  out AResult: TGpJsValue): Boolean;
var
  Target, Handler: IGpJsObject;
  Trap: TGpJsValue;
  Dispatch: TJsProxyDispatch;
begin
  if not GetTrap('apply', Dispatch, Target, Handler, Trap) then
    Exit(False);
  if Trap.IsNullish then
    Exit(CallValue(TGpJsValue.MakeObject(Target), AThis, AArgs, AResult));
  Result := CallValue(Trap, TGpJsValue.MakeObject(Handler),
    [TGpJsValue.MakeObject(Target), AThis, ProxyTrapArray(FBuiltins, AArgs)], AResult);
end;

function TJsProxy.InvokeConstruct(const ANewTarget: TGpJsValue; const AArgs: TArray<TGpJsValue>;
  out AResult: TGpJsValue): Boolean;
var
  Target, Handler: IGpJsObject;
  Trap: TGpJsValue;
  Dispatch: TJsProxyDispatch;
begin
  if not GetTrap('construct', Dispatch, Target, Handler, Trap) then
    Exit(False);
  if Trap.IsNullish then
    Exit(TGpJsEvaluator.ConstructWithNewTarget(TGpJsValue.MakeObject(Target),
      ANewTarget, AArgs, AResult));
  if not CallValue(Trap, TGpJsValue.MakeObject(Handler),
    [TGpJsValue.MakeObject(Target), ProxyTrapArray(FBuiltins, AArgs), ANewTarget], AResult) then
    Exit(False);
  Result := AResult.IsObject or GpJsTypeError('Proxy construct trap must return an object');
end;

function TJsProxy.GetWithReceiver(const AKey, AReceiver: TGpJsValue;
  out AValue: TGpJsValue): Boolean;
var
  Target, Handler: IGpJsObject;
  Trap: TGpJsValue;
  Dispatch: TJsProxyDispatch;
  P: TGpJsProperty;
begin
  AValue := TGpJsValue.MakeUndefined;
  if not GetTrap('get', Dispatch, Target, Handler, Trap) then
    Exit(False);
  if Trap.IsNullish then
    Exit(Target.GetWithReceiver(AKey, AReceiver, AValue));
  if not CallValue(Trap, TGpJsValue.MakeObject(Handler),
    [TGpJsValue.MakeObject(Target), AKey, AReceiver], AValue) then
    Exit(False);
  if Target.TryGetOwnByKey(AKey, P) and not P.Configurable then
  begin
    if (not P.IsAccessor) and (not P.Writable) and (not JsSameValue(P.Value, AValue)) then
      Exit(GpJsTypeError('Proxy get changed the value of a fixed property'));
    if P.IsAccessor and P.Getter.IsUndefined and not AValue.IsUndefined then
      Exit(GpJsTypeError('Proxy get returned a value for a getterless fixed property'));
  end;
  Result := not GpJsHasPendingThrow;
end;

function TJsProxy.SetWithReceiver(const AKey, AValue, AReceiver: TGpJsValue): Boolean;
var
  Target, Handler: IGpJsObject;
  Trap: TGpJsValue;
  Dispatch: TJsProxyDispatch;
  Ret: TGpJsValue;
  P: TGpJsProperty;
begin
  if not GetTrap('set', Dispatch, Target, Handler, Trap) then
    Exit(False);
  if Trap.IsNullish then
    Exit(Target.SetWithReceiver(AKey, AValue, AReceiver));
  if not CallValue(Trap, TGpJsValue.MakeObject(Handler),
    [TGpJsValue.MakeObject(Target), AKey, AValue, AReceiver], Ret) or not Ret.ToBoolean then
    Exit(False);
  if Target.TryGetOwnByKey(AKey, P) and not P.Configurable then
  begin
    if (not P.IsAccessor) and (not P.Writable) and (not JsSameValue(P.Value, AValue)) then
      Exit(GpJsTypeError('Proxy set cannot change a fixed property'));
    if P.IsAccessor and P.Setter.IsUndefined then
      Exit(GpJsTypeError('Proxy set cannot write to a setterless fixed property'));
  end;
  Result := not GpJsHasPendingThrow;
end;

function TJsProxy.HasByKey(const AKey: TGpJsValue): Boolean;
var
  Target, Handler: IGpJsObject;
  Trap: TGpJsValue;
  Dispatch: TJsProxyDispatch;
  Ret: TGpJsValue;
  P: TGpJsProperty;
begin
  if not GetTrap('has', Dispatch, Target, Handler, Trap) then
    Exit(False);
  if Trap.IsNullish then
    Exit(Target.HasByKey(AKey));
  if not CallValue(Trap, TGpJsValue.MakeObject(Handler),
    [TGpJsValue.MakeObject(Target), AKey], Ret) then
    Exit(False);
  if Ret.ToBoolean then
    Exit(True);
  if Target.TryGetOwnByKey(AKey, P) and
    (not P.Configurable or not Target.IsExtensible) then
    Exit(GpJsTypeError('Proxy has cannot hide the target property'));
  Result := False;
end;

function TJsProxy.DeleteProperty(const AKey: TGpJsValue): Boolean;
var
  Target, Handler: IGpJsObject;
  Trap: TGpJsValue;
  Dispatch: TJsProxyDispatch;
  Ret: TGpJsValue;
  P: TGpJsProperty;
begin
  if not GetTrap('deleteProperty', Dispatch, Target, Handler, Trap) then
    Exit(False);
  if Trap.IsNullish then
    Exit(Target.DeleteProperty(AKey));
  if not CallValue(Trap, TGpJsValue.MakeObject(Handler),
    [TGpJsValue.MakeObject(Target), AKey], Ret) or not Ret.ToBoolean then
    Exit(False);
  if Target.TryGetOwnByKey(AKey, P) and
    (not P.Configurable or not Target.IsExtensible) then
    Exit(GpJsTypeError('Proxy deleteProperty cannot hide the target property'));
  Result := not GpJsHasPendingThrow;
end;

function TJsProxy.DeleteByKey(const AKey: TGpJsValue): Boolean;
begin
  Result := DeleteProperty(AKey);
end;

function TJsProxy.TryGetOwnByKey(const AKey: TGpJsValue;
  out PropertyValue: TGpJsProperty): Boolean;
var
  Target, Handler: IGpJsObject;
  Trap: TGpJsValue;
  Dispatch: TJsProxyDispatch;
  Ret: TGpJsValue;
  Current: TGpJsProperty;
  Desc: TGpJsPropertyDescriptor;
  Present, Extensible: Boolean;
begin
  if not GetTrap('getOwnPropertyDescriptor', Dispatch, Target, Handler, Trap) then
    Exit(False);
  if Trap.IsNullish then
    Exit(Target.TryGetOwnByKey(AKey, PropertyValue));
  if not CallValue(Trap, TGpJsValue.MakeObject(Handler),
    [TGpJsValue.MakeObject(Target), AKey], Ret) then
    Exit(False);
  if not (Ret.IsUndefined or Ret.IsObject) then
    Exit(GpJsTypeError('Proxy descriptor trap must return an object or undefined'));
  Present := Target.TryGetOwnByKey(AKey, Current);
  if GpJsHasPendingThrow then
    Exit(False);
  if Ret.IsUndefined then
  begin
    if Present and (not Current.Configurable or not Target.IsExtensible) then
      GpJsTypeError('Proxy descriptor trap cannot hide the target property');
    Exit(False);
  end;
  Extensible := Target.IsExtensible;
  if GpJsHasPendingThrow then
    Exit(False);
  if not ToDescriptor(Ret, Desc) then
    Exit(GpJsTypeError('Invalid Proxy property descriptor'));
  Desc := CompleteDescriptor(Desc);
  if not JsValidateDefine(Current, Present, Desc, Desc.HasValue, Desc.HasGet,
    Extensible, PropertyValue) then
    Exit(GpJsTypeError('Proxy returned an incompatible property descriptor'));
  if not Desc.Configurable and
    (not Present or Current.Configurable or
     (Desc.HasValue and not Desc.Writable and not Current.IsAccessor and Current.Writable)) then
    Exit(GpJsTypeError('Proxy reported a fixed property that does not match the target'));
  Result := True;
end;

function TJsProxy.TryDefineOwnByKey(const AKey: TGpJsValue;
  const Desc: TGpJsPropertyDescriptor): Boolean;
var
  Target, Handler: IGpJsObject;
  Trap: TGpJsValue;
  Dispatch: TJsProxyDispatch;
  Ret: TGpJsValue;
  Current, Ignored: TGpJsProperty;
  Present, Extensible: Boolean;
  Proto: IGpJsObject;
begin
  if not GetTrap('defineProperty', Dispatch, Target, Handler, Trap) then
    Exit(False);
  if Trap.IsNullish then
    Exit(Target.TryDefineOwnByKey(AKey, Desc));
  Proto := GpJsCurrentIntrinsicPrototype('Object');
  if Proto = nil then
    Proto := FBuiltins.ObjectPrototype;
  if not CallValue(Trap, TGpJsValue.MakeObject(Handler),
    [TGpJsValue.MakeObject(Target), AKey,
     MakePartialDescriptorObject(Proto, Desc)], Ret) or not Ret.ToBoolean then
    Exit(False);
  Present := Target.TryGetOwnByKey(AKey, Current);
  if GpJsHasPendingThrow then
    Exit(False);
  Extensible := Target.IsExtensible;
  if GpJsHasPendingThrow then
    Exit(False);
  if not JsValidateDefine(Current, Present, Desc, Desc.HasValue or Desc.HasWritable,
    Desc.HasGet or Desc.HasSet, Extensible, Ignored) then
    Exit(GpJsTypeError('Proxy accepted an incompatible property descriptor'));
  if Desc.HasConfigurable and not Desc.Configurable and (not Present or Current.Configurable) then
    Exit(GpJsTypeError('Proxy cannot report a new non-configurable property'));
  if Present and not Current.Configurable and not Current.IsAccessor and Current.Writable and
    Desc.HasWritable and not Desc.Writable then
    Exit(GpJsTypeError('Proxy cannot report a writable target property as read-only'));
  Result := True;
end;

function TJsProxy.OwnKeys: TArray<TGpJsValue>;
var
  Target, Handler: IGpJsObject;
  Trap: TGpJsValue;
  Dispatch: TJsProxyDispatch;
  Ret, Key: TGpJsValue;
  Keys, TargetKeys: TArray<TGpJsValue>;
  Seen: TDictionary<string, Byte>;
  Extensible, MissingRequired: Boolean;
  P: TGpJsProperty;
  function KeyId(const AKey: TGpJsValue): string;
  begin
    if AKey.IsSymbol then
      Result := '#' + IntToStr(AKey.SymbolId)
    else
      Result := ':' + AKey.StringValue;
  end;
begin
  Result := nil;
  if not GetTrap('ownKeys', Dispatch, Target, Handler, Trap) then
    Exit;
  if Trap.IsNullish then
    Exit(Target.OwnKeys);
  if not CallValue(Trap, TGpJsValue.MakeObject(Handler),
    [TGpJsValue.MakeObject(Target)], Ret) or not ReadArrayLike(Ret, Keys, True) then
    Exit;
  Seen := TDictionary<string, Byte>.Create;
  try
    for Key in Keys do
      if not Seen.TryAdd(KeyId(Key), 0) then
      begin
        GpJsTypeError('Proxy ownKeys returned a duplicate key');
        Exit;
      end;
    Extensible := Target.IsExtensible;
    if GpJsHasPendingThrow then
      Exit;
    TargetKeys := Target.OwnKeys;
    if GpJsHasPendingThrow then
      Exit;
    MissingRequired := False;
    for Key in TargetKeys do
    begin
      var Fixed := Target.TryGetOwnByKey(Key, P) and not P.Configurable;
      if GpJsHasPendingThrow then
        Exit;
      if (Fixed or not Extensible) and not Seen.ContainsKey(KeyId(Key)) then
        MissingRequired := True;
    end;
    if MissingRequired then
    begin
      GpJsTypeError('Proxy ownKeys omitted a required target key');
      Exit;
    end;
    if not Extensible and (Length(Keys) <> Length(TargetKeys)) then
    begin
      GpJsTypeError('Proxy ownKeys added a key to a non-extensible target');
      Exit;
    end;
    Result := Keys;
  finally
    Seen.Free;
  end;
end;

function TJsProxy.GetPrototype: IGpJsObject;
var
  Target, Handler: IGpJsObject;
  Trap: TGpJsValue;
  Dispatch: TJsProxyDispatch;
  Ret: TGpJsValue;
begin
  Result := nil;
  if not GetTrap('getPrototypeOf', Dispatch, Target, Handler, Trap) then
    Exit;
  if Trap.IsNullish then
    Exit(Target.Prototype);
  if not CallValue(Trap, TGpJsValue.MakeObject(Handler),
    [TGpJsValue.MakeObject(Target)], Ret) then
    Exit;
  if not Ret.IsNull and not TryAsObj(Ret, Result) then
    GpJsTypeError('Proxy getPrototypeOf must return an object or null')
  else if not Target.IsExtensible and not GpJsHasPendingThrow and
    (Target.Prototype <> Result) then
    GpJsTypeError('Proxy getPrototypeOf cannot change the prototype of a non-extensible target');
end;

function TJsProxy.TrySetPrototype(const APrototype: IGpJsObject): Boolean;
var
  Target, Handler: IGpJsObject;
  Trap: TGpJsValue;
  Dispatch: TJsProxyDispatch;
  Proto, Ret: TGpJsValue;
begin
  if not GetTrap('setPrototypeOf', Dispatch, Target, Handler, Trap) then
    Exit(False);
  if Trap.IsNullish then
    Exit(Target.TrySetPrototype(APrototype));
  if APrototype = nil then
    Proto := TGpJsValue.MakeNull
  else
    Proto := TGpJsValue.MakeObject(APrototype);
  if not CallValue(Trap, TGpJsValue.MakeObject(Handler),
    [TGpJsValue.MakeObject(Target), Proto], Ret) or not Ret.ToBoolean then
    Exit(False);
  if not Target.IsExtensible and not GpJsHasPendingThrow and
    (Target.Prototype <> APrototype) then
    Exit(GpJsTypeError('Proxy setPrototypeOf cannot change the prototype of a non-extensible target'));
  Result := not GpJsHasPendingThrow;
end;

function TJsProxy.IsExtensible: Boolean;
var
  Target, Handler: IGpJsObject;
  Trap: TGpJsValue;
  Dispatch: TJsProxyDispatch;
  Ret: TGpJsValue;
begin
  if not GetTrap('isExtensible', Dispatch, Target, Handler, Trap) then
    Exit(False);
  if Trap.IsNullish then
    Exit(Target.IsExtensible);
  if not CallValue(Trap, TGpJsValue.MakeObject(Handler),
    [TGpJsValue.MakeObject(Target)], Ret) then
    Exit(False);
  Result := Target.IsExtensible;
  if Result <> Ret.ToBoolean then
    Exit(GpJsTypeError('Proxy isExtensible must report the extensibility of its target'));
end;

function TJsProxy.PreventExtensions: Boolean;
var
  Target, Handler: IGpJsObject;
  Trap: TGpJsValue;
  Dispatch: TJsProxyDispatch;
  Ret: TGpJsValue;
begin
  if not GetTrap('preventExtensions', Dispatch, Target, Handler, Trap) then
    Exit(False);
  if Trap.IsNullish then
    Exit(Target.PreventExtensions);
  if not CallValue(Trap, TGpJsValue.MakeObject(Handler),
    [TGpJsValue.MakeObject(Target)], Ret) or not Ret.ToBoolean then
    Exit(False);
  if Target.IsExtensible then
    Exit(GpJsTypeError('Proxy preventExtensions cannot leave its target extensible'));
  Result := not GpJsHasPendingThrow;
end;

function TJsProxy.IsArrayBrand: Boolean;
var
  Target: IGpJsObject;
begin
  Result := Snapshot(Target) and Target.IsArrayBrand;
end;

function TGpJsBuiltins.MakeProxy(const AArgs: TArray<TGpJsValue>; out AResult: TGpJsValue): Boolean;
var
  Target, Handler: IGpJsObject;
begin
  AResult := TGpJsValue.MakeUndefined;
  if not TryAsObj(ArgAt(AArgs, 0), Target) or not TryAsObj(ArgAt(AArgs, 1), Handler) then
    Exit(GpJsTypeError('Proxy target and handler must be objects'));
  AResult := TGpJsValue.MakeObject(TJsProxy.Create(Self, Target, Handler));
  Result := True;
end;

procedure TGpJsBuiltins.BuildReflection(out AReflect, AProxy: TGpJsValue);
type
  TOperation = (roApply, roConstruct, roDefine, roDelete, roGet, roDescriptor,
    roGetProto, roHas, roExtensible, roKeys, roPrevent, roSet, roSetProto);
const
  Names: array[TOperation] of string = ('apply', 'construct', 'defineProperty',
    'deleteProperty', 'get', 'getOwnPropertyDescriptor', 'getPrototypeOf',
    'has', 'isExtensible', 'ownKeys', 'preventExtensions', 'set', 'setPrototypeOf');
  Lengths: array[TOperation] of Integer = (3, 2, 3, 2, 2, 2, 1, 2, 1, 1, 1, 3, 2);
var
  ReflectObj: IGpJsObject;
  Operation: TOperation;
  ProxyCtor: TGpJsNativeFunction;

  procedure InstallMethod(const AOperation: TOperation);
  begin
    DefMethod(ReflectObj, Names[AOperation],
      function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
        out AResult: TGpJsValue): Boolean
      var
        Value, Key, Receiver, NewTarget: TGpJsValue;
        Target, Proto: IGpJsObject;
        Func, NtFunc: TGpJsFunction;
        Items: TArray<TGpJsValue>;
        Desc: TGpJsPropertyDescriptor;
        P: TGpJsProperty;
        Accepted: Boolean;
      begin
        AResult := TGpJsValue.MakeUndefined;
        Value := ArgAt(AArgs, 0);
        if AOperation in [roApply, roConstruct] then
        begin
          if not TryAsFunc(Value, Func) then
            Exit(GpJsTypeError('Reflect target is not callable'));
          if AOperation = roApply then
          begin
            if not ReadArrayLike(ArgAt(AArgs, 2), Items) then
              Exit(False);
            Exit(TGpJsEvaluator.CallFunction(Func, ArgAt(AArgs, 1), Items, AResult));
          end;
          NewTarget := Value;
          if Length(AArgs) >= 3 then
            NewTarget := AArgs[2];
          if not Func.IsConstructor or not TryAsFunc(NewTarget, NtFunc) or
            not NtFunc.IsConstructor then
            Exit(GpJsTypeError('Reflect.construct requires constructors'));
          if not ReadArrayLike(ArgAt(AArgs, 1), Items) then
            Exit(False);
          Exit(TGpJsEvaluator.ConstructWithNewTarget(Value, NewTarget, Items, AResult));
        end;

        if not TryAsObj(Value, Target) then
          Exit(GpJsTypeError('Reflect target must be an object'));
        if AOperation in [roDefine, roDelete, roGet, roDescriptor, roHas, roSet] then
          if not JsToPropertyKey(ArgAt(AArgs, 1), Key) then
            Exit(False);
        Accepted := False;
        case AOperation of
          roDefine:
            begin
              if not ToDescriptor(ArgAt(AArgs, 2), Desc) then
                Exit(GpJsTypeError('Invalid property descriptor'));
              Accepted := Target.TryDefineOwnByKey(Key, Desc);
            end;
          roDelete: Accepted := Target.DeleteProperty(Key);
          roGet:
            begin
              Receiver := Value;
              if Length(AArgs) >= 3 then
                Receiver := AArgs[2];
              Target.GetWithReceiver(Key, Receiver, AResult);
              Exit(not GpJsHasPendingThrow);
            end;
          roDescriptor:
            begin
              if Target.TryGetOwnByKey(Key, P) then
                AResult := MakeDescriptorObject(Self.FObjectProto, P);
              Exit(not GpJsHasPendingThrow);
            end;
          roGetProto:
            begin
              Proto := Target.Prototype;
              if Proto = nil then
                AResult := TGpJsValue.MakeNull
              else
                AResult := TGpJsValue.MakeObject(Proto);
              Exit(not GpJsHasPendingThrow);
            end;
          roHas: Accepted := Target.HasByKey(Key);
          roExtensible: Accepted := Target.IsExtensible;
          roKeys:
            begin
              Items := Target.OwnKeys;
              if GpJsHasPendingThrow then
                Exit(False);
              AResult := Self.MakeArrayValue(Items);
              Exit(True);
            end;
          roPrevent: Accepted := Target.PreventExtensions;
          roSet:
            begin
              Receiver := Value;
              if Length(AArgs) >= 4 then
                Receiver := AArgs[3];
              Accepted := Target.SetWithReceiver(Key, ArgAt(AArgs, 2), Receiver);
            end;
          roSetProto:
            begin
              Value := ArgAt(AArgs, 1);
              if not Value.IsNull and not TryAsObj(Value, Proto) then
                Exit(GpJsTypeError('Prototype must be an object or null'));
              Accepted := Target.TrySetPrototype(Proto);
            end;
        end;
        AResult := TGpJsValue.MakeBoolean(Accepted);
        Result := not GpJsHasPendingThrow;
      end, Lengths[AOperation]);
  end;

begin
  ReflectObj := NewPlainObject(FObjectProto);
  ReflectObj.DefineOwnByKey(GpJsWellKnownSymbol('toStringTag'), TGpJsValue.MakeString('Reflect'),
    False, False, True);
  for Operation := Low(TOperation) to High(TOperation) do
    InstallMethod(Operation);
  AReflect := TGpJsValue.MakeObject(ReflectObj);

  AProxy := NativeVal('Proxy',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    begin
      AResult := TGpJsValue.MakeUndefined;
      Result := GpJsTypeError('Proxy constructor requires new');
    end, 2, True, FFunctionProto);
  ProxyCtor := AProxy.ObjectValue as TGpJsNativeFunction;
  ProxyCtor.SetConstructImpl(
    function(const ANewTarget: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    begin
      Result := Self.MakeProxy(AArgs, AResult);
    end);
  DefMethod(ProxyCtor, 'revocable',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      ProxyValue: TGpJsValue;
      Pair: IGpJsObject;
      Revoker: IGpJsObject;
    begin
      if not Self.MakeProxy(AArgs, ProxyValue) then
        Exit(False);
      Revoker := TJsProxyRevoker.Create('', nil);
      Revoker.TrySetPrototype(Self.FFunctionProto);
      Revoker.SetInternalValue(ProxyValue);
      Pair := NewPlainObject(Self.FObjectProto);
      DefData(Pair, 'proxy', ProxyValue, True, True, True);
      DefData(Pair, 'revoke', TGpJsValue.MakeObject(Revoker), True, True, True);
      AResult := TGpJsValue.MakeObject(Pair);
      Result := True;
    end, 2);
end;

function FreezeSealObject(const AObj: IGpJsObject;
  const AFreeze: Boolean): Boolean;
var
  Keys: TArray<TGpJsValue>;
  P: TGpJsProperty;
  Desc: TGpJsPropertyDescriptor;
  Key: TGpJsValue;
begin
  if not AObj.PreventExtensions then
    Exit(False);
  Keys := AObj.OwnKeys;
  if GpJsHasPendingThrow then
    Exit(False);
  for Key in Keys do
  begin
    Desc := Default(TGpJsPropertyDescriptor);
    Desc.HasConfigurable := True;
    if AFreeze then
    begin
      if not AObj.TryGetOwnByKey(Key, P) then
      begin
        if GpJsHasPendingThrow then
          Exit(False);
        Continue;
      end;
      Desc.HasWritable := not P.IsAccessor;
    end;
    if not AObj.TryDefineOwnByKey(Key, Desc) then
      Exit(False);
  end;
  Result := True;
end;

function IsFrozenSealed(const AObj: IGpJsObject;
  const AFreeze: Boolean): Boolean;
var
  Keys: TArray<TGpJsValue>;
  P: TGpJsProperty;
  Key: TGpJsValue;
begin
  if AObj.IsExtensible or GpJsHasPendingThrow then
    Exit(False);
  Keys := AObj.OwnKeys;
  if GpJsHasPendingThrow then
    Exit(False);
  for Key in Keys do
  begin
    if AObj.TryGetOwnByKey(Key, P) and
      (P.Configurable or (AFreeze and not P.IsAccessor and P.Writable)) then
      Exit(False);
    if GpJsHasPendingThrow then
      Exit(False);
  end;
  Result := True;
end;

procedure SetLengthProp(const AObj: IGpJsObject; const ALen: Int64);
begin
  SetProp(AObj, 'length', TGpJsValue.MakeNumber(ALen));
end;

function CreateSpeciesArray(const B: TGpJsBuiltins;
  const AThisObj: IGpJsObject; const ALength: Int64; out AObj: IGpJsObject): Boolean;
var
  CtorVal, SpeciesVal, ResVal: TGpJsValue;
  CtorObj: IGpJsObject;
  IsArray: Boolean;
begin
  IsArray := (AThisObj <> nil) and AThisObj.IsArrayBrand;
  if GpJsHasPendingThrow then
    Exit(False);
  if IsArray then
  begin
    if not AThisObj.TryGet('constructor', CtorVal) and GpJsHasPendingThrow then
      Exit(False);
    if TryAsObj(CtorVal, CtorObj) then
    begin
      if not CtorObj.TryGetByKey(GpJsWellKnownSymbol('species'), SpeciesVal) and
        GpJsHasPendingThrow then
        Exit(False);
      CtorVal := SpeciesVal;
      if CtorVal.IsNull then
        CtorVal := TGpJsValue.MakeUndefined;
    end;
    if not CtorVal.IsUndefined then
      Exit(TGpJsEvaluator.Construct(CtorVal, [TGpJsValue.MakeNumber(ALength)], ResVal)
        and TryAsObj(ResVal, AObj));
  end;
  if ALength > 4294967295 then
    Exit(B.FailWithError('RangeError', 'Invalid array length'));
  AObj := NewPlainObject(B.ArrayPrototype);
  AObj.SetArrayBrand(True);
  Result := AObj.DefineOwnProperty('length', TGpJsValue.MakeNumber(ALength),
    True, False, False);
end;

function SpeciesArrayResult(const B: TGpJsBuiltins;
  const AThisObj: IGpJsObject; const AItems: TArray<TGpJsValue>;
  out AResult: TGpJsValue): Boolean;
var
  Obj: IGpJsObject;
  I: Integer;
begin
  AResult := TGpJsValue.MakeUndefined;
  if not CreateSpeciesArray(B, AThisObj, Length(AItems), Obj) then
    Exit(False);
  for I := 0 to High(AItems) do
    if not Obj.DefineOwnProperty(IntToStr(I), AItems[I], True, True, True) then
      Exit(False);
  AResult := TGpJsValue.MakeObject(Obj);
  Result := True;
end;

function MakeArrayFromList(const AProto: IGpJsObject;
  const AItems: TArray<TGpJsValue>): TGpJsValue;
var
  Obj: IGpJsObject;
  I: Integer;
begin
  Obj := NewPlainObject(AProto);
  Obj.SetArrayBrand(True);
  for I := 0 to High(AItems) do
    Obj.DefineOwnProperty(IntToStr(I), AItems[I], True, True, True);
  Obj.DefineOwnProperty('length', TGpJsValue.MakeNumber(Length(AItems)),
    True, False, False);
  Result := TGpJsValue.MakeObject(Obj);
end;

function MakeArrayVal(const B: TGpJsBuiltins;
  const AItems: TArray<TGpJsValue>): TGpJsValue;
begin
  Result := MakeArrayFromList(B.ArrayPrototype, AItems);
end;

type
  TGpJsIteratorCallback = reference to function(
    const AValue: TGpJsValue): Boolean;

// IteratorClose: call the iterator's `return` method if present,
// discarding its errors; an in-flight pending throw (the abrupt
// completion being propagated) is preserved across the close.
procedure CloseIteratorValue(const AIterObj: IGpJsObject);
var
  Orig, RetVal, Dummy, Discard, TE: TGpJsValue;
  HasOrig, CallOk: Boolean;
  RetFn: TGpJsFunction;
  Got: Boolean;
begin
  HasOrig := GpJsTakePendingThrow(Orig);
  CallOk := False;
  Dummy := TGpJsValue.MakeUndefined;
  try
    Got := AIterObj.TryGet('return', RetVal);
  except
    Got := False;
  end;
  if Got and TryAsFunc(RetVal, RetFn) then
    CallOk := TGpJsEvaluator.CallFunction(RetFn,
      TGpJsValue.MakeObject(AIterObj), nil, Dummy);
  GpJsTakePendingThrow(Discard);
  if HasOrig then
    GpJsSetPendingThrow(Orig)
  else if CallOk and not Dummy.IsObject then
  begin
    if GpJsMakeTypeErrorValue('Iterator return result is not an object', TE) then
      GpJsSetPendingThrow(TE);
  end;
end;

// Streaming iterator consumption: ACallback returning False means
// abrupt completion during processing (pending throw already set)
// and the iterator is closed before propagating. abrupt `next`
// results are not closed (spec IteratorStep); abrupt `done`/`value`
// reads and callback abrupts are closed.
function ForEachViaIterator(const ASrc: TGpJsValue;
  const ACallback: TGpJsIteratorCallback): Boolean;
var
  SrcObj, IterObj, StepObj: IGpJsObject;
  IterFnVal, IterVal, NextVal, StepVal, DoneVal, Val: TGpJsValue;
  IterFn, NextFn: TGpJsFunction;
  Count: Integer;
  TE: TGpJsValue;
begin
  Result := False;
  if not TryAsObj(ASrc, SrcObj) then
    case ASrc.Kind of
      gpJsValueString: SrcObj := GpJsCurrentIntrinsicPrototype('String');
      gpJsValueNumber: SrcObj := GpJsCurrentIntrinsicPrototype('Number');
      gpJsValueBoolean: SrcObj := GpJsCurrentIntrinsicPrototype('Boolean');
      gpJsValueBigInt: SrcObj := GpJsCurrentIntrinsicPrototype('BigInt');
      gpJsValueSymbol: SrcObj := GpJsCurrentIntrinsicPrototype('Symbol');
    end;
  if (SrcObj = nil) or
    not SrcObj.GetWithReceiver(GpJsWellKnownSymbol('iterator'), ASrc, IterFnVal) then
    Exit;
  if IterFnVal.IsNullish then
    Exit;
  if not TryAsFunc(IterFnVal, IterFn) then
    Exit(GpJsTypeError('Iterator method is not callable'));
  if not TGpJsEvaluator.CallFunction(IterFn, ASrc, nil, IterVal) then
    Exit;
  if not TryAsObj(IterVal, IterObj) then
    Exit(GpJsTypeError('Iterator method did not return an object'));
  GetPropKey(IterObj, TGpJsValue.MakeString('next'), NextVal);
  if GpJsHasPendingThrow then
    Exit;
  if not TryAsFunc(NextVal, NextFn) then
    Exit(GpJsTypeError('Iterator next method is not callable'));
  Count := 0;
  while Count < 1000000 do
  begin
    if not TGpJsEvaluator.CallFunction(NextFn, IterVal, nil, StepVal) then
      Exit(False);
    if not TryAsObj(StepVal, StepObj) then
      Exit(GpJsTypeError('Iterator next method did not return an object'));
    // A missing done/value reads as undefined; only a throwing
    // getter (pending throw) is abrupt here (IteratorStep/Value).
    if not StepObj.TryGet('done', DoneVal) then
    begin
      if GpJsHasPendingThrow then
      begin
        CloseIteratorValue(IterObj);
        Exit(False);
      end;
      DoneVal := TGpJsValue.MakeUndefined;
    end;
    if DoneVal.ToBoolean then
      Exit(True);
    if not StepObj.TryGet('value', Val) then
    begin
      if GpJsHasPendingThrow then
      begin
        CloseIteratorValue(IterObj);
        Exit(False);
      end;
      Val := TGpJsValue.MakeUndefined;
    end;
    if not ACallback(Val) then
    begin
      CloseIteratorValue(IterObj);
      Exit(False);
    end;
    Inc(Count);
  end;
  CloseIteratorValue(IterObj);
  if GpJsMakeTypeErrorValue('Iterator has too many entries (staged cap)', TE) then
    GpJsSetPendingThrow(TE);
  Result := False;
end;

// Small iterator collector duplicated from the evaluator's
// CollectIterableValues (iterator protocol only).
function CollectViaIterator(const ASrc: TGpJsValue;
  out AList: TArray<TGpJsValue>): Boolean;
var
  List: TArray<TGpJsValue>;
begin
  List := nil;
  Result := ForEachViaIterator(ASrc,
    function(const AValue: TGpJsValue): Boolean
    begin
      SetLength(List, Length(List) + 1);
      List[High(List)] := AValue;
      Result := True;
    end);
  AList := List;
end;

// Snapshot iterator internal data (44.f): immutable item list
// plus a cursor; GC sweep drops the items.
type
  TJsArrayIterKind = (aikKeys, aikValues, aikEntries);

  TJsIterData = class(TGpJsTracedInternalData)
  public
    Items: TArray<TGpJsValue>;
    ArrayObject: IGpJsObject;
    ArrayKind: TJsArrayIterKind;
    Index: Int64;
    Kind: TGpJsSnapshotKind;
    procedure TraceGC(const ATracer: IGpJsGCTracer); override;
    procedure ClearGCRefs; override;
  end;

procedure TJsIterData.ClearGCRefs;
begin
  Items := nil;
  ArrayObject := nil;
end;

procedure TJsIterData.TraceGC(const ATracer: IGpJsGCTracer);
begin
  if ArrayObject <> nil then
    ATracer.VisitValue(TGpJsValue.MakeObject(ArrayObject));
  for var I := Index to High(Items) do
    ATracer.VisitValue(Items[I]);
end;

function MakeSnapshotPrototype(const B: TGpJsBuiltins;
  const AKind: TGpJsSnapshotKind; const ATag: string): IGpJsObject;
begin
  Result := NewPlainObject(B.FIteratorProto);
  DefMethod(Result, 'next',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      O: IGpJsObject;
      D: TJsIterData;
      Res: IGpJsObject;
    begin
      AResult := TGpJsValue.MakeUndefined;
      Result := False;
      if not TryAsObj(AThis, O) then
        Exit;
      if not (O.GetInternalData is TJsIterData) then
        Exit;
      D := TJsIterData(O.GetInternalData);
      if D.Kind <> AKind then
        Exit;
      var Item := TGpJsValue.MakeUndefined;
      var Done := True;
      if D.ArrayObject <> nil then
      begin
        var ArrayObject := D.ArrayObject;
        var Index := D.Index;
        var Len: Int64;
        if not ToLength(ArrayObject, Len) then
          Exit;
        if Index >= Len then
          D.ArrayObject := nil
        else
        begin
          D.Index := Index + 1;
          var Key := TGpJsValue.MakeNumber(Index);
          if D.ArrayKind = aikKeys then
            Item := Key
          else
          begin
            if not ArrayObject.TryGet(IntToStr(Index), Item) then
            begin
              if GpJsHasPendingThrow then
                Exit;
              Item := TGpJsValue.MakeUndefined;
            end;
            if D.ArrayKind = aikEntries then
              Item := MakeArrayVal(B, [Key, Item]);
          end;
          Done := False;
        end;
      end
      else if D.Index < Length(D.Items) then
      begin
        Item := D.Items[D.Index];
        D.Items[D.Index] := TGpJsValue.MakeUndefined;
        Done := False;
        Inc(D.Index);
      end;
      Res := NewPlainObject(B.ObjectPrototype);
      Res.DefineOwnProperty('value', Item, True, True, True);
      Res.DefineOwnProperty('done', TGpJsValue.MakeBoolean(Done), True, True, True);
      AResult := TGpJsValue.MakeObject(Res);
      Result := True;
    end, 0);
  Result.DefineOwnByKey(GpJsWellKnownSymbol('toStringTag'),
    TGpJsValue.MakeString(ATag), False, False, True);
end;

function MakeSnapshotIterator(const B: TGpJsBuiltins;
  const AItems: TArray<TGpJsValue>; const AKind: TGpJsSnapshotKind): TGpJsValue;
begin
  var Obj := NewPlainObject(B.FSnapshotProtos[AKind]);
  var Data := TJsIterData.Create;
  Data.Items := AItems;
  Data.Kind := AKind;
  Obj.SetInternalData(Data);
  Result := TGpJsValue.MakeObject(Obj);
end;

function CodePointAt(const S: string; const AIndex: Integer): Integer;
var
  Cp, Lo: Integer;
begin
  // AIndex is a 0-based UTF-16 offset.
  Result := -1;
  if (AIndex < 0) or (AIndex >= Length(S)) then
    Exit;
  Cp := Ord(S[AIndex + 1]);
  Result := Cp;
  if (Cp >= $D800) and (Cp <= $DBFF) and (AIndex + 1 < Length(S)) then
  begin
    Lo := Ord(S[AIndex + 2]);
    if (Lo >= $DC00) and (Lo <= $DFFF) then
      Result := $10000 + ((Cp - $D800) shl 10) + (Lo - $DC00);
  end;
end;

function ClampIndex(const AN: Double; const ALen: Integer;
  const ADefault: Integer): Integer;
begin
  if IsNan(AN) then
    Result := ADefault
  else if AN <= 0 then
    Result := 0
  else if AN >= ALen then
    Result := ALen
  else
    Result := Trunc(AN);
end;

function GetSubstitution(const ASubject, AReplacement: string;
  const APos, AMatchLen: Integer;
  const ACaptures: TArray<string>;
  const ACaptureHas: TArray<Boolean>;
  const AGroupNames: TArray<string>;
  const ANamedCaptures: IGpJsObject): string;
var
  I, CapNum, Digit2, J: Integer;
  CapText: string;
  GName: string;
  GVal: TGpJsValue;
begin
  Result := '';
  I := 1;
  while I <= Length(AReplacement) do
  begin
    if AReplacement[I] <> '$' then
    begin
      Result := Result + AReplacement[I];
      Inc(I);
      Continue;
    end;
    if I = Length(AReplacement) then
    begin
      Result := Result + '$';
      Break;
    end;
    var C := AReplacement[I + 1];
    if C = '$' then
    begin
      Result := Result + '$';
      Inc(I, 2);
    end
    else if C = '&' then
    begin
      Result := Result + Copy(ASubject, APos + 1, AMatchLen);
      Inc(I, 2);
    end
    else if C = '`' then
    begin
      Result := Result + Copy(ASubject, 1, APos);
      Inc(I, 2);
    end
    else if C = '''' then
    begin
      Result := Result + Copy(ASubject, APos + AMatchLen + 1, MaxInt);
      Inc(I, 2);
    end
    else if C = '<' then
    // $<name> named-group substitution (RegExp named captures).
    // If namedCaptures is undefined, "$<" is a literal string (spec:
    // GetSubstitution table: "the replacement text is the literal string $<").
    // Otherwise $<name> is a named reference: lookup the name; missing/empty
    // name yields the empty string.
    begin
      if ANamedCaptures = nil then
      begin
        Result := Result + '$';
        Inc(I);
        Continue;
      end;
      J := I + 2;
      GName := '';
      while (J <= Length(AReplacement)) and (AReplacement[J] <> '>') do
      begin
        GName := GName + AReplacement[J];
        Inc(J);
      end;
      if J <= Length(AReplacement) then
      begin
        // Closing '>' found: named reference. Look up the name; an absent or
        // empty name yields the empty string.
        CapText := '';
        if ANamedCaptures.TryGetByKey(TGpJsValue.MakeString(GName), GVal) and
          (not GVal.IsUndefined) then
          if not JsToString(GVal, CapText) then
            Exit('');
        Result := Result + CapText;
        Inc(I, J - I + 1); // consume through '>'
        Continue;
      end;
      // No closing '>': literal '$'.
      Result := Result + '$';
      Inc(I);
    end
    else if (C >= '1') and (C <= '9') then
    begin
      CapNum := Ord(C) - Ord('0');
      var Consumed := 2;
      if (I + 2 <= Length(AReplacement)) and
        (AReplacement[I + 2] >= '0') and (AReplacement[I + 2] <= '9') then
      begin
        Digit2 := CapNum * 10 + (Ord(AReplacement[I + 2]) - Ord('0'));
        if Digit2 <= Length(ACaptures) then
        begin
          CapNum := Digit2;
          Consumed := 3;
        end;
      end;
      if CapNum <= Length(ACaptures) then
      begin
        if ACaptureHas[CapNum - 1] then
          CapText := ACaptures[CapNum - 1]
        else
          CapText := '';
        Result := Result + CapText;
        Inc(I, Consumed);
      end
      else
      begin
        Result := Result + '$';
        Inc(I);
      end;
    end
    else
    begin
      Result := Result + '$';
      Inc(I);
    end;
  end;
end;

function JsIsWsCp(const Cp: Integer): Boolean;
begin
  Result := (Cp = 9) or (Cp = 10) or (Cp = 11) or (Cp = 12) or (Cp = 13) or
    (Cp = $20) or (Cp = $A0) or (Cp = $1680) or
    ((Cp >= $2000) and (Cp <= $200A)) or
    (Cp = $2028) or (Cp = $2029) or (Cp = $202F) or (Cp = $205F) or
    (Cp = $3000) or (Cp = $FEFF);
end;

function RepeatString(const S: string; const ACount: Integer): string;
var
  I: Integer;
begin
  Result := '';
  for I := 1 to ACount do
    Result := Result + S;
end;

// ---- TGpJsBuiltins lifecycle ----

destructor TGpJsBuiltins.Destroy;
begin
  FRafTimers.Free;
  FSymbolKeys.Free;
  inherited Destroy;
end;

class procedure TGpJsBuiltins.Install(const AHeap: TGpJsGCHeap;
  const AScope: IGpJsScope; const AGlobalObject: IGpJsObject;
  out ABuiltins: TGpJsBuiltins);
var
  PrevHeap: TGpJsGCHeap;
  PrevProto: IGpJsObject;
  PrevScope: IGpJsScope;
begin
  ABuiltins := TGpJsBuiltins.Create;
  ABuiltins.FSymbolKeys := TDictionary<string, TGpJsValue>.Create;
  ABuiltins.FRafTimers := TDictionary<Integer, Integer>.Create;
  ABuiltins.FEventLoop := AHeap.EventLoop;
  ABuiltins.FGlobalScope := AScope;
  PrevHeap := GpJsPushGCHeap(AHeap);
  PrevProto := GFunctionProto;
  PrevScope := GInstallingScope;
  GInstallingScope := AScope;
  try
    ABuiltins.Build;
    ABuiltins.InstallGlobals(AScope, AGlobalObject);
  finally
    GInstallingScope := PrevScope;
    GFunctionProto := PrevProto;
    GpJsPopGCHeap(PrevHeap);
  end;
end;

procedure TGpJsBuiltins.Build;
var
  FnCtorObj: TGpJsNativeFunction;
  FnProtoObj: TGpJsNativeFunction;
  ObjCtorObj: TGpJsNativeFunction;
begin
  // Function.prototype (the empty native function) first so every
  // other native can inherit call/apply/bind from it.
  FnProtoObj := TGpJsNativeFunction.Create('',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    begin
      AResult := TGpJsValue.MakeUndefined;
      Result := True;
    end, 0, FGlobalScope);
  FFunctionProto := FnProtoObj;
  GFunctionProto := FnProtoObj;
  FnCtorObj := TGpJsNativeFunction.Create('Function',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      Params, Body, S: string;
      I: Integer;
      Fn: TGpJsFunction;
    begin
      AResult := TGpJsValue.MakeUndefined;
      Result := True;
      Params := '';
      Body := '';
      for I := 0 to High(AArgs) - 1 do
      begin
        if not JsToString(AArgs[I], S) then
          Exit(False);
        if Params <> '' then
          Params := Params + ',';
        Params := Params + S;
      end;
      if Length(AArgs) > 0 then
      begin
        if not JsToString(AArgs[High(AArgs)], Body) then
          Exit(False);
      end;
      Fn := TGpJsEvaluator.MakeFunctionFromSource(Params, Body, Self.FGlobalScope);
      if Fn = nil then
      begin
        // 65.j: a Function body/parameter parse failure is a
        // SyntaxError, not a bare native failure (previously the
        // False exit surfaced as a generic TypeError).
        Result := Self.FailWithError('SyntaxError',
          'Failed to parse function parameters or body');
        Exit;
      end;
      if GpJsNativeNewTarget.IsObject then
      begin
        var Receiver: IGpJsObject;
        if TryAsObj(AThis, Receiver) then
          Fn.TrySetPrototype(Receiver.Prototype);
      end;
      AResult := TGpJsValue.MakeObject(Fn);
    end, 1, FGlobalScope);
  FnCtorObj.SetConstructible(True);
  FFunctionCtor := FnCtorObj;
  FnCtorObj.TrySetPrototype(FFunctionProto);

  FObjectProto := TGpJsObject.Create;
  FinishCtor(FFunctionCtor, FFunctionProto, FObjectProto);

  ObjCtorObj := TGpJsNativeFunction.Create('Object',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      V: TGpJsValue;
    begin
      AResult := TGpJsValue.MakeUndefined;
      Result := True;
      if GpJsNativeNewTarget.IsObject and
        not JsSameValue(GpJsNativeNewTarget, TGpJsValue.MakeObject(Self.FObjectCtor)) then
      begin
        AResult := AThis;
        Exit;
      end;
      V := ArgAt(AArgs, 0);
      if V.IsObject then
      begin
        AResult := V;
        Exit;
      end;
      if V.IsNullish then
      begin
        if GpJsNativeNewTarget.IsObject then
          AResult := AThis
        else
          AResult := TGpJsValue.MakeObject(NewPlainObject(Self.FObjectProto));
        Exit;
      end;
      Result := ToObjectVal(Self, V, AResult);
    end, 1, FGlobalScope);
  ObjCtorObj.SetConstructible(True);
  FObjectCtor := ObjCtorObj;
  ObjCtorObj.TrySetPrototype(FFunctionProto);
  FinishCtor(FObjectCtor, FObjectProto, nil);

  InstallObject;
  InstallFunction;
  InstallSymbolBigInt;
  InstallStringNumberBoolean;
  InstallArray;
  InstallMathJson;
  InstallErrors;
  InstallIterator;
  InstallMapSet;
  InstallRegExp;
  InstallDate;
  InstallTypedArrays;
  InstallPromise;
  InstallIntl;
end;

function ProtoChainHas(const AObj: IGpJsObject;
  const AProto: IGpJsObject): Boolean;
var
  Node: IGpJsObject;
  Depth: Integer;
begin
  Result := False;
  Node := AObj.Prototype;
  Depth := 0;
  while Node <> nil do
  begin
    if Node = AProto then
      Exit(True);
    Node := Node.Prototype;
    Inc(Depth);
    if Depth > 4096 then
      Exit(GpJsTypeError('Prototype chain exceeds the engine limit'));
  end;
end;

// 65.k: like ProtoChainHas, but also accepts another realm's
// prototype for the same constructor (recognized by its
// `constructor` name) — cross-realm wrapper objects.
function ProtoChainHasCtor(const AObj: IGpJsObject;
  const AProto: IGpJsObject; const ACtorName: string): Boolean;
var
  Node: IGpJsObject;
  CtorVal: TGpJsValue;
  CtorFunc: TGpJsFunction;
begin
  Result := False;
  Node := AObj.Prototype;
  while Node <> nil do
  begin
    if Node = AProto then
      Exit(True);
    if Node.TryGetOwnValue('constructor', CtorVal) and
      TryAsFunc(CtorVal, CtorFunc) and (CtorFunc.Name = ACtorName) then
      Exit(True);
    Node := Node.Prototype;
  end;
end;

// [[ErrorData]] marker (65.f): set only on objects created by the
// Error constructors, never on Error.prototype itself, so
// Object.prototype.toString brands prototypes "Object".
type
  TJsErrorData = class(TGpJsInternalData)
    Stack: string;
    constructor Create;
  end;

constructor TJsErrorData.Create;
begin
  inherited Create;
  Stack := GpJsCaptureStack;
end;

function LookupAccessor(const ABuiltins: TGpJsBuiltins;
  const AThis, AProperty: TGpJsValue; const AGetter: Boolean;
  out AResult: TGpJsValue): Boolean;
var
  Receiver, Key: TGpJsValue;
  Obj: IGpJsObject;
  Prop: TGpJsProperty;
  Depth: Integer;
begin
  AResult := TGpJsValue.MakeUndefined;
  if AThis.IsNullish then
    Exit(GpJsTypeError('Cannot look up an accessor on null or undefined'));
  if not ToObjectVal(ABuiltins, AThis, Receiver) or
    not TryAsObj(Receiver, Obj) or not JsToPropertyKey(AProperty, Key) then
    Exit(False);

  Depth := 0;
  while Obj <> nil do
  begin
    if Obj.TryGetOwnByKey(Key, Prop) then
    begin
      if Prop.IsAccessor then
        if AGetter then
          AResult := Prop.Getter
        else
          AResult := Prop.Setter;
      Exit(True);
    end;
    if GpJsHasPendingThrow then
      Exit(False);
    Obj := Obj.Prototype;
    if GpJsHasPendingThrow then
      Exit(False);
    Inc(Depth);
    if Depth > 4096 then
      Exit(GpJsTypeError('Prototype chain exceeds the engine limit'));
  end;
  Result := True;
end;

procedure TGpJsBuiltins.InstallObject;
var
  ProtoObj: IGpJsObject;
begin
  ProtoObj := FObjectProto;
  // Object.prototype.toString — brand/tag based (spec order staged
  // around internal-slot checks).
  DefMethod(ProtoObj, 'toString',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      Ov: TGpJsValue;
      O: IGpJsObject;
      Tag: TGpJsValue;
      Prim: TGpJsValue;
      Brand: string;
      F: TGpJsFunction;
    begin
      AResult := TGpJsValue.MakeUndefined;
      Result := True;
      if AThis.IsUndefined then
      begin
        AResult := TGpJsValue.MakeString('[object Undefined]');
        Exit;
      end;
      if AThis.IsNull then
      begin
        AResult := TGpJsValue.MakeString('[object Null]');
        Exit;
      end;
      if not ToObjectVal(Self, AThis, Ov) then
        Exit(False);
      TryAsObj(Ov, O);
      Brand := '';
      if O <> nil then
      begin
        var IsArray := O.IsArrayBrand;
        if GpJsHasPendingThrow then
          Exit(False);
        if O.TryGetByKey(GpJsWellKnownSymbol('toStringTag'), Tag) and Tag.IsString then
          Brand := Tag.StringValue
        else
        begin
          if GpJsHasPendingThrow then
            Exit(False);
          if IsArray then
            Brand := 'Array'
          else if TryAsFunc(Ov, F) then
            Brand := 'Function'
          else if O is TJsProxy then
            Brand := 'Object'
          else if O.GetInternalData is TJsErrorData then
            Brand := 'Error'
          else if ProtoChainHas(O, Self.FDateProto) then
            Brand := 'Date'
          else if ProtoChainHas(O, Self.FRegExpProto) then
            Brand := 'RegExp'
          else if ProtoChainHas(O, Self.FMapProto) then
            Brand := 'Map'
          else if ProtoChainHas(O, Self.FSetProto) then
            Brand := 'Set'
          else if O.TryGetInternalValue(Prim) then
            case Prim.Kind of
              gpJsValueString: Brand := 'String';
              gpJsValueNumber: Brand := 'Number';
              gpJsValueBoolean: Brand := 'Boolean';
              gpJsValueBigInt: Brand := 'BigInt';
              gpJsValueSymbol: Brand := 'Symbol';
            else
              Brand := 'Object';
            end
          else
            Brand := 'Object';
        end;
      end;
      AResult := TGpJsValue.MakeString('[object ' + Brand + ']');
    end, 0);
  DefMethod(ProtoObj, 'valueOf',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      Prim: TGpJsValue;
      O: IGpJsObject;
    begin
      AResult := AThis;
      Result := True;
      if AThis.IsNullish then
        Exit(False);
      if AThis.IsObject and TryAsObj(AThis, O) and
        O.TryGetInternalValue(Prim) then
        AResult := Prim;
    end, 0);
  DefMethod(ProtoObj, 'hasOwnProperty',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      Ov: TGpJsValue;
      O: IGpJsObject;
      Key: TGpJsValue;
    begin
      AResult := TGpJsValue.MakeUndefined;
      if AThis.IsNullish then
        Exit(False);
      if not ToObjectVal(Self, AThis, Ov) then
        Exit(False);
      if not JsToPropertyKey(ArgAt(AArgs, 0), Key) then
        Exit(False);
      TryAsObj(Ov, O);
      // Unwrapped primitives (strings) own length/indices only
      // through boxing; a fresh wrapper has none, which matches
      // HasOwnProperty on the boxed temporary for named keys.
      var OwnProp: TGpJsProperty;
      AResult := TGpJsValue.MakeBoolean(O.TryGetOwnByKey(Key, OwnProp));
      Result := not GpJsHasPendingThrow;
    end, 1);
  DefMethod(ProtoObj, 'isPrototypeOf',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      V: TGpJsValue;
      O, Node: IGpJsObject;
    begin
      AResult := TGpJsValue.MakeBoolean(False);
      Result := True;
      if not TryAsObj(AThis, O) then
        Exit;
      V := ArgAt(AArgs, 0);
      if not TryAsObj(V, Node) then
        Exit;
      AResult := TGpJsValue.MakeBoolean(ProtoChainHas(Node, O));
      Result := not GpJsHasPendingThrow;
    end, 1);
  DefMethod(ProtoObj, 'propertyIsEnumerable',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      Ov: TGpJsValue;
      O: IGpJsObject;
      Key: TGpJsValue;
      P: TGpJsProperty;
    begin
      AResult := TGpJsValue.MakeBoolean(False);
      Result := True;
      if AThis.IsNullish then
        Exit(False);
      if not ToObjectVal(Self, AThis, Ov) then
        Exit(False);
      if not JsToPropertyKey(ArgAt(AArgs, 0), Key) then
        Exit(False);
      if TryAsObj(Ov, O) and O.TryGetOwnByKey(Key, P) then
        AResult := TGpJsValue.MakeBoolean(P.Enumerable);
      Result := not GpJsHasPendingThrow;
    end, 1);
  DefMethod(ProtoObj, '__lookupGetter__',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    begin
      Result := LookupAccessor(Self, AThis, ArgAt(AArgs, 0), True, AResult);
    end, 1);
  DefMethod(ProtoObj, '__lookupSetter__',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    begin
      Result := LookupAccessor(Self, AThis, ArgAt(AArgs, 0), False, AResult);
    end, 1);
  // Object.prototype.__proto__ accessor.
  ProtoObj.DefineAccessorProperty('__proto__',
    NativeVal('get __proto__',
      function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
        out AResult: TGpJsValue): Boolean
      var
        O, Proto: IGpJsObject;
      begin
        AResult := TGpJsValue.MakeNull;
        if not TryAsObj(AThis, O) then
          Exit(False);
        Proto := O.Prototype;
        if Proto <> nil then
          AResult := TGpJsValue.MakeObject(Proto);
        Result := not GpJsHasPendingThrow;
      end, 0),
    NativeVal('set __proto__',
      function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
        out AResult: TGpJsValue): Boolean
      var
        O, NewProto: IGpJsObject;
        V: TGpJsValue;
      begin
        AResult := TGpJsValue.MakeUndefined;
        Result := True;
        if not TryAsObj(AThis, O) then
          Exit(False);
        V := ArgAt(AArgs, 0);
        if V.IsNull then
          O.TrySetPrototype(nil)
        else if TryAsObj(V, NewProto) then
          O.TrySetPrototype(NewProto);
      end, 1),
    False, True);

  // ---- Object.* statics ----
  var OCtor := FObjectCtor;
  DefMethod(OCtor, 'create',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      PArg, DArg: TGpJsValue;
      Proto: IGpJsObject;
      Obj: IGpJsObject;
      DObj: IGpJsObject;
      Key: TGpJsValue;
      DescVal: TGpJsValue;
      Desc: TGpJsPropertyDescriptor;
      Keys: TArray<TGpJsValue>;
    begin
      AResult := TGpJsValue.MakeUndefined;
      PArg := ArgAt(AArgs, 0);
      if PArg.IsNull then
        Proto := nil
      else if TryAsObj(PArg, Proto) then
        ;
      if not PArg.IsNull and not TryAsObj(PArg, Proto) then
        Exit(False);
      Obj := NewPlainObject(Proto);
      DArg := ArgAt(AArgs, 1);
      if not DArg.IsUndefined then
      begin
        if not TryAsObj(DArg, DObj) then
          Exit(False);
        Keys := OwnEnumerableKeys(DObj);
        for Key in Keys do
        begin
          if not DObj.TryGetByKey(Key, DescVal) then
            Exit(False);
          if not ToDescriptor(DescVal, Desc) then
            Exit(False);
          if not Obj.TryDefineOwnByKey(Key, Desc) then
            Exit(False);
        end;
      end;
      AResult := TGpJsValue.MakeObject(Obj);
      Result := True;
    end, 2);
  DefMethod(OCtor, 'defineProperty',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      O: IGpJsObject;
      Key: TGpJsValue;
      Desc: TGpJsPropertyDescriptor;
    begin
      AResult := TGpJsValue.MakeUndefined;
      if not TryAsObj(ArgAt(AArgs, 0), O) then
        Exit(False);
      if not JsToPropertyKey(ArgAt(AArgs, 1), Key) then
        Exit(False);
      if not ToDescriptor(ArgAt(AArgs, 2), Desc) then
        Exit(False);
      if not O.TryDefineOwnByKey(Key, Desc) then
        Exit(False);
      AResult := ArgAt(AArgs, 0);
      Result := True;
    end, 3);
  DefMethod(OCtor, 'defineProperties',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      O, DObj: IGpJsObject;
      Keys: TArray<TGpJsValue>;
      Key, DescVal: TGpJsValue;
      Desc: TGpJsPropertyDescriptor;
    begin
      AResult := TGpJsValue.MakeUndefined;
      if not TryAsObj(ArgAt(AArgs, 0), O) then
        Exit(False);
      if not TryAsObj(ArgAt(AArgs, 1), DObj) then
        Exit(False);
      Keys := OwnEnumerableKeys(DObj);
      for Key in Keys do
      begin
        if not DObj.TryGetByKey(Key, DescVal) then
          Exit(False);
        if not ToDescriptor(DescVal, Desc) then
          Exit(False);
        if not O.TryDefineOwnByKey(Key, Desc) then
          Exit(False);
      end;
      AResult := ArgAt(AArgs, 0);
      Result := True;
    end, 2);
  DefMethod(OCtor, 'getOwnPropertyDescriptor',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      O: IGpJsObject;
      Key: TGpJsValue;
      P: TGpJsProperty;
    begin
      AResult := TGpJsValue.MakeUndefined;
      Result := True;
      if not TryAsObj(ArgAt(AArgs, 0), O) then
        Exit(False);
      if not JsToPropertyKey(ArgAt(AArgs, 1), Key) then
        Exit(False);
      if O.TryGetOwnByKey(Key, P) then
        AResult := MakeDescriptorObject(Self.FObjectProto, P);
      Result := not GpJsHasPendingThrow;
    end, 2);
  DefMethod(OCtor, 'getOwnPropertyDescriptors',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      O, OutObj: IGpJsObject;
      Keys: TArray<TGpJsValue>;
      P: TGpJsProperty;
      Key: TGpJsValue;
    begin
      AResult := TGpJsValue.MakeUndefined;
      if not TryAsObj(ArgAt(AArgs, 0), O) then
        Exit(False);
      OutObj := NewPlainObject(Self.FObjectProto);
      Keys := O.OwnKeys;
      if GpJsHasPendingThrow then
        Exit(False);
      for Key in Keys do
      begin
        if O.TryGetOwnByKey(Key, P) then
          OutObj.DefineOwnByKey(Key,
            MakeDescriptorObject(Self.FObjectProto, P), True, True, True);
        if GpJsHasPendingThrow then
          Exit(False);
      end;
      AResult := TGpJsValue.MakeObject(OutObj);
      Result := True;
    end, 1);
  DefMethod(OCtor, 'getOwnPropertyNames',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      O: IGpJsObject;
      Names: TArray<string>;
      Items: TArray<TGpJsValue>;
      I: Integer;
    begin
      AResult := TGpJsValue.MakeUndefined;
      if not TryAsObj(ArgAt(AArgs, 0), O) then
        Exit(False);
      Names := O.PropertyNames;
      if GpJsHasPendingThrow then
        Exit(False);
      SetLength(Items, Length(Names));
      for I := 0 to High(Names) do
        Items[I] := TGpJsValue.MakeString(Names[I]);
      AResult := MakeArrayVal(Self, Items);
      Result := True;
    end, 1);
  DefMethod(OCtor, 'getOwnPropertySymbols',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      O: IGpJsObject;
    begin
      AResult := TGpJsValue.MakeUndefined;
      if not TryAsObj(ArgAt(AArgs, 0), O) then
        Exit(False);
      var Keys := O.OwnSymbolKeys;
      if GpJsHasPendingThrow then
        Exit(False);
      AResult := MakeArrayVal(Self, Keys);
      Result := True;
    end, 1);
  DefMethod(OCtor, 'ownKeys',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      O: IGpJsObject;
      Items: TArray<TGpJsValue>;
    begin
      AResult := TGpJsValue.MakeUndefined;
      if not TryAsObj(ArgAt(AArgs, 0), O) then
        Exit(False);
      Items := O.OwnKeys;
      if GpJsHasPendingThrow then
        Exit(False);
      AResult := MakeArrayVal(Self, Items);
      Result := True;
    end, 1);
  DefMethod(OCtor, 'keys',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      O: IGpJsObject;
      Names: TArray<string>;
      Items: TArray<TGpJsValue>;
      I: Integer;
    begin
      AResult := TGpJsValue.MakeUndefined;
      if not TryAsObj(ArgAt(AArgs, 0), O) then
        Exit(False);
      Names := O.EnumerablePropertyNames;
      if GpJsHasPendingThrow then
        Exit(False);
      SetLength(Items, Length(Names));
      for I := 0 to High(Names) do
        Items[I] := TGpJsValue.MakeString(Names[I]);
      AResult := MakeArrayVal(Self, Items);
      Result := True;
    end, 1);
  DefMethod(OCtor, 'values',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      O: IGpJsObject;
      Names: TArray<string>;
      Items: TArray<TGpJsValue>;
      I: Integer;
      V: TGpJsValue;
    begin
      AResult := TGpJsValue.MakeUndefined;
      if not TryAsObj(ArgAt(AArgs, 0), O) then
        Exit(False);
      Names := O.EnumerablePropertyNames;
      if GpJsHasPendingThrow then
        Exit(False);
      SetLength(Items, Length(Names));
      for I := 0 to High(Names) do
      begin
        if not O.TryGet(Names[I], V) then
          Exit(False);
        Items[I] := V;
      end;
      AResult := MakeArrayVal(Self, Items);
      Result := True;
    end, 1);
  DefMethod(OCtor, 'entries',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      O: IGpJsObject;
      Names: TArray<string>;
      Items: TArray<TGpJsValue>;
      Pair: TArray<TGpJsValue>;
      I: Integer;
      V: TGpJsValue;
    begin
      AResult := TGpJsValue.MakeUndefined;
      if not TryAsObj(ArgAt(AArgs, 0), O) then
        Exit(False);
      Names := O.EnumerablePropertyNames;
      if GpJsHasPendingThrow then
        Exit(False);
      SetLength(Items, Length(Names));
      for I := 0 to High(Names) do
      begin
        if not O.TryGet(Names[I], V) then
          Exit(False);
        Pair := TArray<TGpJsValue>.Create(TGpJsValue.MakeString(Names[I]), V);
        Items[I] := MakeArrayVal(Self, Pair);
      end;
      AResult := MakeArrayVal(Self, Items);
      Result := True;
    end, 1);
  DefMethod(OCtor, 'fromEntries',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      Obj: IGpJsObject;
      Items: TArray<TGpJsValue>;
      EntryObj: IGpJsObject;
      Key, V: TGpJsValue;
      PV: TGpJsValue;
    begin
      AResult := TGpJsValue.MakeUndefined;
      if not CollectViaIterator(ArgAt(AArgs, 0), Items) then
      begin
        // Array-like fallback for [[k,v],...] arrays without an
        // iterator installed (realm-less Array.prototype).
        var Src: IGpJsObject;
        var Len: Int64;
        var I: Integer;
        Items := nil;
        if TryAsObj(ArgAt(AArgs, 0), Src) and ToLength(Src, Len) then
        begin
          SetLength(Items, Len);
          for I := 0 to Len - 1 do
            if not Src.TryGet(IntToStr(I), Items[I]) then
              Items[I] := TGpJsValue.MakeUndefined;
        end
        else
          Exit(False);
      end;
      Obj := NewPlainObject(Self.FObjectProto);
      for V in Items do
      begin
        if not TryAsObj(V, EntryObj) then
          Exit(False);
        if not EntryObj.TryGet('0', Key) then
          Key := TGpJsValue.MakeUndefined;
        var EntryKey: TGpJsValue;
        if not JsToPropertyKey(Key, EntryKey) then
          Exit(False);
        if EntryObj.TryGet('1', PV) then
          Obj.SetByKey(EntryKey, PV)
        else
          Obj.SetByKey(EntryKey, TGpJsValue.MakeUndefined);
      end;
      AResult := TGpJsValue.MakeObject(Obj);
      Result := True;
    end, 1);
  DefMethod(OCtor, 'assign',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      Target: IGpJsObject;
      TargetVal: TGpJsValue;
      I: Integer;
      Src: IGpJsObject;
      Keys: TArray<TGpJsValue>;
      Key, V: TGpJsValue;
    begin
      AResult := TGpJsValue.MakeUndefined;
      if not ToObjectVal(Self, ArgAt(AArgs, 0), TargetVal) then
        Exit(False);
      TryAsObj(TargetVal, Target);
      for I := 1 to High(AArgs) do
      begin
        if AArgs[I].IsNullish then
          Continue;
        if not TryAsObj(AArgs[I], Src) then
        begin
          // Primitive sources box for reading (string indices).
          var BoxedVal: TGpJsValue;
          if not ToObjectVal(Self, AArgs[I], BoxedVal) then
            Exit(False);
          TryAsObj(BoxedVal, Src);
        end;
        Keys := OwnEnumerableKeys(Src);
        for Key in Keys do
        begin
          if not Src.TryGetByKey(Key, V) then
            Exit(False);
          // String-boxed sources: indices are own enumerable on
          // the temporary wrapper only for real strings staged
          // out (wrapper has internal value, no own indices);
          // named keys from objects flow through normally.
          if not Target.SetByKey(Key, V) then
            Exit(False);
        end;
      end;
      AResult := TargetVal;
      Result := True;
    end, 2);
  DefMethod(OCtor, 'getPrototypeOf',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      O, Proto: IGpJsObject;
    begin
      AResult := TGpJsValue.MakeNull;
      if not TryAsObj(ArgAt(AArgs, 0), O) then
        Exit(False);
      Proto := O.Prototype;
      if Proto <> nil then
        AResult := TGpJsValue.MakeObject(Proto);
      Result := not GpJsHasPendingThrow;
    end, 1);
  DefMethod(OCtor, 'setPrototypeOf',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      O, NP: IGpJsObject;
      PV: TGpJsValue;
    begin
      AResult := TGpJsValue.MakeUndefined;
      if not TryAsObj(ArgAt(AArgs, 0), O) then
        Exit(False);
      PV := ArgAt(AArgs, 1);
      if PV.IsNull then
      begin
        if not O.TrySetPrototype(nil) then
          Exit(False);
      end
      else if TryAsObj(PV, NP) then
      begin
        if not O.TrySetPrototype(NP) then
          Exit(False);
      end
      else
        Exit(False);
      AResult := ArgAt(AArgs, 0);
      Result := True;
    end, 2);
  DefMethod(OCtor, 'is',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      A, B: TGpJsValue;
    begin
      A := ArgAt(AArgs, 0);
      B := ArgAt(AArgs, 1);
      if A.IsNumber and B.IsNumber then
      begin
        if IsNan(A.Number) and IsNan(B.Number) then
          AResult := TGpJsValue.MakeBoolean(True)
        else if (A.Number = 0) and (B.Number = 0) then
          AResult := TGpJsValue.MakeBoolean(
            IsNegativeZero(A.Number) = IsNegativeZero(B.Number))
        else
          AResult := TGpJsValue.MakeBoolean(StrictEqual(A, B));
      end
      else
        AResult := TGpJsValue.MakeBoolean(StrictEqual(A, B));
      Result := True;
    end, 2);
  DefMethod(OCtor, 'preventExtensions',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      O: IGpJsObject;
    begin
      AResult := TGpJsValue.MakeUndefined;
      if not TryAsObj(ArgAt(AArgs, 0), O) then
        Exit(False);
      if not O.PreventExtensions then
        Exit(False);
      AResult := ArgAt(AArgs, 0);
      Result := True;
    end, 1);
  DefMethod(OCtor, 'isExtensible',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      O: IGpJsObject;
    begin
      AResult := TGpJsValue.MakeBoolean(False);
      Result := True;
      if TryAsObj(ArgAt(AArgs, 0), O) then
        AResult := TGpJsValue.MakeBoolean(O.IsExtensible);
      Result := not GpJsHasPendingThrow;
    end, 1);
  DefMethod(OCtor, 'freeze',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      O: IGpJsObject;
    begin
      AResult := TGpJsValue.MakeUndefined;
      if not TryAsObj(ArgAt(AArgs, 0), O) then
      begin
        AResult := ArgAt(AArgs, 0);
        Result := True;
        Exit;
      end;
      if not FreezeSealObject(O, True) then
        Exit(False);
      AResult := ArgAt(AArgs, 0);
      Result := True;
    end, 1);
  DefMethod(OCtor, 'seal',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      O: IGpJsObject;
    begin
      AResult := TGpJsValue.MakeUndefined;
      if not TryAsObj(ArgAt(AArgs, 0), O) then
      begin
        AResult := ArgAt(AArgs, 0);
        Result := True;
        Exit;
      end;
      if not FreezeSealObject(O, False) then
        Exit(False);
      AResult := ArgAt(AArgs, 0);
      Result := True;
    end, 1);
  DefMethod(OCtor, 'isFrozen',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      O: IGpJsObject;
    begin
      AResult := TGpJsValue.MakeBoolean(True);
      Result := True;
      if TryAsObj(ArgAt(AArgs, 0), O) then
        AResult := TGpJsValue.MakeBoolean(IsFrozenSealed(O, True));
      Result := not GpJsHasPendingThrow;
    end, 1);
  DefMethod(OCtor, 'isSealed',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      O: IGpJsObject;
    begin
      AResult := TGpJsValue.MakeBoolean(True);
      Result := True;
      if TryAsObj(ArgAt(AArgs, 0), O) then
        AResult := TGpJsValue.MakeBoolean(IsFrozenSealed(O, False));
      Result := not GpJsHasPendingThrow;
    end, 1);
  DefMethod(OCtor, 'hasOwn',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      O: IGpJsObject;
      Key: TGpJsValue;
    begin
      AResult := TGpJsValue.MakeBoolean(False);
      Result := True;
      if not TryAsObj(ArgAt(AArgs, 0), O) then
        Exit(False);
      if not JsToPropertyKey(ArgAt(AArgs, 1), Key) then
        Exit(False);
      var OwnProp2: TGpJsProperty;
      AResult := TGpJsValue.MakeBoolean(
        O.TryGetOwnByKey(Key, OwnProp2));
    end, 1);
end;

procedure TGpJsBuiltins.InstallFunction;
var
  ProtoObj: IGpJsObject;
begin
  ProtoObj := FFunctionProto;
  DefMethod(ProtoObj, 'call',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      F: TGpJsFunction;
      Rest: TArray<TGpJsValue>;
      I: Integer;
    begin
      AResult := TGpJsValue.MakeUndefined;
      if not TryAsFunc(AThis, F) then
        Exit(False);
      SetLength(Rest, 0);
      if Length(AArgs) > 1 then
      begin
        SetLength(Rest, Length(AArgs) - 1);
        for I := 1 to High(AArgs) do
          Rest[I - 1] := AArgs[I];
      end;
      Result := TGpJsEvaluator.CallFunction(F, ArgAt(AArgs, 0), Rest, AResult);
    end, 1);
  DefMethod(ProtoObj, 'apply',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      F: TGpJsFunction;
      List: TArray<TGpJsValue>;
      ArrObj: IGpJsObject;
      Len: Int64;
      I: Integer;
      V: TGpJsValue;
    begin
      AResult := TGpJsValue.MakeUndefined;
      if not TryAsFunc(AThis, F) then
        Exit(False);
      List := nil;
      if (Length(AArgs) > 1) and (not ArgAt(AArgs, 1).IsNullish) then
      begin
        var ListVal := ArgAt(AArgs, 1);
        if ListVal.IsString then
        begin
          SetLength(List, Length(ListVal.StringValue));
          for I := 1 to Length(ListVal.StringValue) do
            List[I - 1] := TGpJsValue.MakeString(ListVal.StringValue[I]);
        end
        else if TryAsObj(ListVal, ArrObj) then
        begin
          if not ToLength(ArrObj, Len) then
            Exit(False);
          SetLength(List, Len);
          for I := 0 to Len - 1 do
          begin
            if not ArrObj.TryGet(IntToStr(I), V) then
              V := TGpJsValue.MakeUndefined;
            List[I] := V;
          end;
        end
        else
          Exit(False);
      end;
      Result := TGpJsEvaluator.CallFunction(F, ArgAt(AArgs, 0), List, AResult);
    end, 2);
  DefMethod(ProtoObj, 'bind',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      BoundArgs: TArray<TGpJsValue>;
      BoundName: string;
      BoundLen: Double;
      Target: TGpJsFunction;
      Proto: IGpJsObject;
      Prop: TGpJsProperty;
      V: TGpJsValue;
      Bound: IGpJsObject;
    begin
      AResult := TGpJsValue.MakeUndefined;
      if not TryAsFunc(AThis, Target) then
        Exit(False);
      Proto := Target.Prototype;
      if GpJsHasPendingThrow then
        Exit(False);
      BoundArgs := Copy(AArgs, 1, MaxInt);
      BoundLen := 0;
      if Target.TryGetOwn('length', Prop) then
      begin
        if Target.TryGet('length', V) and V.IsNumber and (V.Number > 0) then
          if IsInfinite(V.Number) then
            BoundLen := V.Number
          else
            BoundLen := Max(0.0, Int(V.Number) - Length(BoundArgs));
      end;
      if GpJsHasPendingThrow then
        Exit(False);
      BoundName := 'bound ';
      if Target.TryGet('name', V) and V.IsString then
        BoundName := BoundName + V.StringValue;
      if GpJsHasPendingThrow then
        Exit(False);
      Bound := TJsBoundFunction.Create(AThis, ArgAt(AArgs, 0), BoundArgs, BoundName, BoundLen);
      Bound.TrySetPrototype(Proto);
      AResult := TGpJsValue.MakeObject(Bound);
      Result := True;
    end, 1);
  DefMethod(ProtoObj, 'toString',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      O: IGpJsObject;
      NV: TGpJsValue;
      Nm: string;
      FChk: TGpJsFunction;
    begin
      AResult := TGpJsValue.MakeUndefined;
      if not TryAsFunc(AThis, FChk) then
        Exit(False);
      if (FChk is TJsProxy) or (FChk is TJsBoundFunction) then
      begin
        AResult := TGpJsValue.MakeString('function () { [native code] }');
        Exit(True);
      end;
      Nm := '';
      if TryAsObj(AThis, O) and O.TryGet('name', NV) and NV.IsString then
        Nm := NV.StringValue;
      AResult := TGpJsValue.MakeString('function ' + Nm + '() { [native code] }');
      Result := True;
    end, 0);
  ProtoObj.DefineOwnByKey(GpJsWellKnownSymbol('hasInstance'),
    NativeVal('[Symbol.hasInstance]',
      function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
        out AResult: TGpJsValue): Boolean
      begin
        Result := GpJsOrdinaryHasInstance(AThis, ArgAt(AArgs, 0), AResult);
      end, 1), False, False, False);
  ProtoObj.DefineOwnByKey(GpJsWellKnownSymbol('toStringTag'),
    TGpJsValue.MakeString('Function'), True, False, True);
end;

procedure TGpJsBuiltins.InstallSymbolBigInt;
var
  WellKnown: TArray<string>;
  N: string;
begin
  FSymbolProto := TGpJsObject.Create;
  FSymbolCtor := NativeObj('Symbol',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      Desc: string;
    begin
      AResult := TGpJsValue.MakeUndefined;
      if ArgAt(AArgs, 0).IsUndefined then
        Desc := ''
      else if not JsToString(ArgAt(AArgs, 0), Desc) then
        Exit(False);
       AResult := TGpJsValue.MakeSymbol(Desc);
       Result := True;
    end, 1, True, FFunctionProto);
  (FSymbolCtor as TGpJsNativeFunction).SetConstructImpl(
    function(const ANewTarget: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    begin
      AResult := TGpJsValue.MakeUndefined;
      Result := Self.FailWithError('TypeError', 'Symbol cannot be constructed');
    end);
  FinishCtor(FSymbolCtor, FSymbolProto, FObjectProto);
  WellKnown := TArray<string>.Create('iterator', 'asyncIterator',
    'toPrimitive', 'hasInstance', 'isConcatSpreadable', 'match',
    'matchAll', 'replace', 'search', 'species', 'split', 'toStringTag',
    'unscopables');
  for N in WellKnown do
    DefData(FSymbolCtor, N, GpJsWellKnownSymbol(N), False, False, False);
  DefMethod(FSymbolCtor, 'for',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      Key: string;
      Existing: TGpJsValue;
    begin
      AResult := TGpJsValue.MakeUndefined;
      if not JsToString(ArgAt(AArgs, 0), Key) then
        Exit(False);
      if Self.FSymbolKeys.TryGetValue(Key, Existing) then
        AResult := Existing
      else
      begin
        AResult := TGpJsValue.MakeSymbol(Key);
        AResult.SymbolRegistered := True;
        Self.FSymbolKeys.AddOrSetValue(Key, AResult);
      end;
      Result := True;
    end, 1);
  DefMethod(FSymbolCtor, 'keyFor',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      Pair: TPair<string, TGpJsValue>;
    begin
      AResult := TGpJsValue.MakeUndefined;
      Result := True;
      if not ArgAt(AArgs, 0).IsSymbol then
        Exit;
      for Pair in Self.FSymbolKeys do
        if Pair.Value.SymbolId = ArgAt(AArgs, 0).SymbolId then
        begin
          AResult := TGpJsValue.MakeString(Pair.Key);
          Break;
        end;
    end, 1);
  // Symbol.prototype
  DefMethod(FSymbolProto, 'toString',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      Prim: TGpJsValue;
    begin
      AResult := TGpJsValue.MakeUndefined;
      if not ReceiverPrim(AThis, gpJsValueSymbol, Prim) then
        Exit(False);
      AResult := TGpJsValue.MakeString('Symbol(' + Prim.SymbolDescription + ')');
      Result := True;
    end, 0);
  DefMethod(FSymbolProto, 'valueOf',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      Prim: TGpJsValue;
    begin
      AResult := TGpJsValue.MakeUndefined;
      if not ReceiverPrim(AThis, gpJsValueSymbol, Prim) then
        Exit(False);
      AResult := Prim;
      Result := True;
    end, 0);
  FSymbolProto.DefineAccessorProperty('description',
    NativeVal('get description',
      function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
        out AResult: TGpJsValue): Boolean
      var
        Prim: TGpJsValue;
      begin
        AResult := TGpJsValue.MakeUndefined;
        if not ReceiverPrim(AThis, gpJsValueSymbol, Prim) then
          Exit(False);
        AResult := TGpJsValue.MakeString(Prim.SymbolDescription);
        Result := True;
      end, 0),
    TGpJsValue.MakeUndefined, False, True);
  FSymbolProto.DefineOwnByKey(GpJsWellKnownSymbol('toStringTag'),
    TGpJsValue.MakeString('Symbol'), True, False, True);

  // BigInt
  FBigIntProto := TGpJsObject.Create;
  FBigIntProto.SetInternalValue(TGpJsValue.MakeBigInt64(0));
  FBigIntCtor := NativeObj('BigInt',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      V, Prim, Big: TGpJsValue;
      N: Double;
    begin
      AResult := TGpJsValue.MakeUndefined;
      Result := True;
      V := ArgAt(AArgs, 0);
      if V.IsBigInt then
      begin
        AResult := V;
        Exit;
      end;
      if not JsToPrimitive(V, gpJsHintNumber, Prim) then
        Exit(False);
      if Prim.IsBigInt then
      begin
        AResult := Prim;
        Exit;
      end;
      if Prim.IsSymbol then
        Exit(False);
      if Prim.IsString then
      begin
        if not TGpJsValue.TryMakeBigInt(Prim.StringValue, Big) then
          Exit(False);
        AResult := Big;
        Exit;
      end;
      if Prim.IsBoolean then
      begin
        AResult := TGpJsValue.MakeBigInt64(Ord(Prim.BooleanValue));
        Exit;
      end;
      if Prim.IsNumber then
      begin
        N := Prim.Number;
        if IsNan(N) or IsInfinite(N) or (N <> Trunc(N)) then
          Exit(False);
        if not GpJsBigIntFromNumberTrunc(N, Big) then
          Exit(False);
        AResult := Big;
        Exit;
      end;
      Exit(False);
    end, 1, False, FFunctionProto);
  FinishCtor(FBigIntCtor, FBigIntProto, FObjectProto);
  DefMethod(FBigIntProto, 'toString',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      Prim: TGpJsValue;
      RadixVal: TGpJsValue;
      Radix: Double;
      RadixInt: Integer;
      S: string;
    begin
      AResult := TGpJsValue.MakeUndefined;
      if not ReceiverPrim(AThis, gpJsValueBigInt, Prim) then
        Exit(False);
      RadixVal := ArgAt(AArgs, 0);
      if RadixVal.IsUndefined then
        RadixInt := 10
      else
      begin
        if not JsToNumber(RadixVal, Radix) then
          Exit(False);
        if IsNan(Radix) then
          RadixInt := 10
        else
          RadixInt := Trunc(Radix);
        if (RadixInt < 2) or (RadixInt > 36) then
          Exit(False);
      end;
      if not GpJsBigIntToStringRadix(Prim, RadixInt, S) then
        Exit(False);
      AResult := TGpJsValue.MakeString(S);
      Result := True;
    end, 0);
  DefMethod(FBigIntProto, 'valueOf',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      Prim: TGpJsValue;
    begin
      AResult := TGpJsValue.MakeUndefined;
      if not ReceiverPrim(AThis, gpJsValueBigInt, Prim) then
        Exit(False);
      AResult := Prim;
      Result := True;
    end, 0);
  FBigIntProto.DefineOwnByKey(GpJsWellKnownSymbol('toStringTag'),
    TGpJsValue.MakeString('BigInt'), True, False, True);
end;

function StrReceiver(const AThis: TGpJsValue; out AStr: string): Boolean;
var
  Prim: TGpJsValue;
begin
  Result := ReceiverPrim(AThis, gpJsValueString, Prim) and Prim.IsString;
  if Result then
    AStr := Prim.StringValue
  else
    AStr := '';
end;

// Number.prototype methods require [[NumberData]] on object
// receivers (RequireInternalSlot): coercing a foreign object via
// its toString recursed forever when that toString was itself
// Number.prototype.toString (65.i: S15.7.4.2_A4_T04 stack overflow).
// Primitives still pass through ToNumber.
function NumReceiver(const AThis: TGpJsValue; out APrim: TGpJsValue): Boolean;
var
  Obj: IGpJsObject;
begin
  if AThis.IsObject then
  begin
    if not TryAsObj(AThis, Obj) then
      Exit(False);
    Result := Obj.TryGetInternalValue(APrim) and APrim.IsNumber;
  end
  else
    Result := ReceiverPrim(AThis, gpJsValueNumber, APrim);
end;

function MakeStringWrapper(const B: TGpJsBuiltins;
  const AStr: string): TGpJsValue;
var
  Obj: IGpJsObject;
  I: Integer;
begin
  Obj := NewPlainObject(B.StringPrototype);
  Obj.SetInternalValue(TGpJsValue.MakeString(AStr));
  Obj.DefineOwnProperty('length', TGpJsValue.MakeNumber(Length(AStr)),
    False, False, False);
  for I := 1 to Length(AStr) do
    Obj.DefineOwnProperty(IntToStr(I - 1),
      TGpJsValue.MakeString(AStr[I]), False, True, False);
  Result := TGpJsValue.MakeObject(Obj);
end;

function NumberToRadixString(const AValue: Double;
  const ARadix: Integer): string;
var
  Negative: Boolean;
  V, IntPart, Frac: Double;
  U: UInt64;
  Digits: string;
  Idx: Integer;
begin
  if IsNan(AValue) then
    Exit('NaN');
  if IsInfinite(AValue) then
  begin
    if AValue < 0 then
      Exit('-Infinity');
    Exit('Infinity');
  end;
  if ARadix = 10 then
    Exit(TGpJsValue.MakeNumber(AValue).ToJsString);
  Negative := AValue < 0;
  V := Abs(AValue);
  IntPart := Trunc(V);
  Frac := V - IntPart;
  Digits := '';
  if IntPart = 0 then
    Digits := '0'
  else if IntPart <= 9007199254740991 then
  begin
    U := UInt64(Trunc(IntPart));
    while U > 0 do
    begin
      Digits := '0123456789abcdefghijklmnopqrstuvwxyz'[Integer(U mod UInt64(ARadix)) + 1] + Digits;
      U := U div UInt64(ARadix);
    end;
  end
  else
    Digits := TGpJsValue.MakeNumber(IntPart).ToJsString; // staged: huge integers in non-decimal radix
  Result := Digits;
  if Frac > 0 then
  begin
    Result := Result + '.';
    Idx := 0;
    while (Frac > 0) and (Idx < 64) do
    begin
      Frac := Frac * ARadix;
      var D := Trunc(Frac);
      Result := Result + '0123456789abcdefghijklmnopqrstuvwxyz'[D + 1];
      Frac := Frac - D;
      Inc(Idx);
    end;
  end;
  if Negative then
    Result := '-' + Result;
end;

procedure TGpJsBuiltins.InstallStringNumberBoolean;
var
  FS: TFormatSettings;
begin
  FS := TFormatSettings.Invariant;

  // ---- String ----
  FStringProto := TGpJsObject.Create;
  // String.prototype is a String exotic object with [[StringData]] ''.
  FStringProto.SetInternalValue(TGpJsValue.MakeString(''));
  FStringProto.DefineOwnProperty('length', TGpJsValue.MakeNumber(0),
    False, False, False);
  FStringCtor := NativeObj('String',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      S: string;
    begin
      AResult := TGpJsValue.MakeUndefined;
      if (Length(AArgs) = 0) or ArgAt(AArgs, 0).IsUndefined then
        S := ''
      else if ArgAt(AArgs, 0).IsSymbol then
        // Explicit String(Symbol) is allowed; only implicit
        // ToString (JsToString) throws for Symbol values.
        S := ArgAt(AArgs, 0).ToJsString
      else if not JsToString(ArgAt(AArgs, 0), S) then
        Exit(False);
      if GpJsNativeNewTarget.IsObject then
      begin
        var O: IGpJsObject;
        TryAsObj(AThis, O);
        GpJsInitPrimitiveWrapper(O, TGpJsValue.MakeString(S));
        AResult := AThis;
      end
      else
        AResult := TGpJsValue.MakeString(S);
      Result := True;
    end, 1, True, FFunctionProto);
  FinishCtor(FStringCtor, FStringProto, FObjectProto);
  DefData(FStringCtor, 'fromCharCode',
    NativeVal('fromCharCode',
      function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
        out AResult: TGpJsValue): Boolean
      var
        S: string;
        D: Double;
        I: Integer;
      begin
        S := '';
        for I := 0 to High(AArgs) do
        begin
          if not JsToNumber(AArgs[I], D) then
            Exit(False);
          var CP := 0;
          if (not IsNan(D)) and (not IsInfinite(D)) then
            CP := Trunc(D) mod 65536;
          if CP < 0 then
            CP := CP + 65536;
          S := S + Char(CP);
        end;
        AResult := TGpJsValue.MakeString(S);
        Result := True;
      end, 1), True, False, True);
  DefData(FStringCtor, 'fromCodePoint',
    NativeVal('fromCodePoint',
      function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
        out AResult: TGpJsValue): Boolean
      var
        S: string;
        D: Double;
        I: Integer;
        CP, Hi, Lo: Integer;
      begin
        S := '';
        for I := 0 to High(AArgs) do
        begin
          if not JsToNumber(AArgs[I], D) then
            Exit(False);
          if IsNan(D) or IsInfinite(D) or (D <> Trunc(D)) or (D < 0) or
            (D > 1114111) then
            Exit(False);
          CP := Trunc(D);
          if CP > 65535 then
          begin
            Hi := $D800 + ((CP - $10000) div 1024);
            Lo := $DC00 + ((CP - $10000) mod 1024);
            S := S + Char(Hi) + Char(Lo);
          end
          else
            S := S + Char(CP);
        end;
        AResult := TGpJsValue.MakeString(S);
        Result := True;
      end, 1), True, False, True);
  DefData(FStringCtor, 'raw',
    NativeVal('raw',
      function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
        out AResult: TGpJsValue): Boolean
      var
        ArrObj, RawObj: IGpJsObject;
        RawVal, V: TGpJsValue;
        Len: Int64;
        S, Sub: string;
        I: Integer;
      begin
        AResult := TGpJsValue.MakeUndefined;
        Result := True;
        if not TryAsObj(ArgAt(AArgs, 0), ArrObj) then
          Exit(False);
        S := '';
        if ArrObj.TryGet('raw', RawVal) and TryAsObj(RawVal, RawObj) then
        begin
          if not ToLength(RawObj, Len) then
            Exit(False);
          for I := 0 to Len - 1 do
          begin
            if I > 0 then
            begin
              if (I - 1) <= High(AArgs) then
                if not JsToString(AArgs[I], Sub) then
                  Exit(False)
                else
                  S := S + Sub;
            end;
            if not RawObj.TryGet(IntToStr(I), V) then
              V := TGpJsValue.MakeUndefined;
            if not JsToString(V, Sub) then
              Exit(False);
            S := S + Sub;
          end;
        end
        else
        begin
          // Non-template call: treat first arg as the strings list.
          if not ToLength(ArrObj, Len) then
            Exit(False);
          for I := 0 to Len - 1 do
          begin
            if I > 0 then
            begin
              if not JsToString(ArgAt(AArgs, I), Sub) then
                Exit(False);
              S := S + Sub;
            end;
            if not ArrObj.TryGet(IntToStr(I), V) then
              V := TGpJsValue.MakeUndefined;
            if not JsToString(V, Sub) then
              Exit(False);
            S := S + Sub;
          end;
        end;
        AResult := TGpJsValue.MakeString(S);
      end, 1), True, False, True);

  var SP := FStringProto;
  DefMethod(SP, 'toString',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      S: string;
    begin
      AResult := TGpJsValue.MakeUndefined;
      if not StrReceiver(AThis, S) then
        Exit(False);
      AResult := TGpJsValue.MakeString(S);
      Result := True;
    end, 0);
  DefMethod(SP, 'valueOf',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      S: string;
    begin
      AResult := TGpJsValue.MakeUndefined;
      if not StrReceiver(AThis, S) then
        Exit(False);
      AResult := TGpJsValue.MakeString(S);
      Result := True;
    end, 0);
  DefMethod(SP, 'charAt',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      S: string;
      D: Double;
      Idx: Integer;
    begin
      AResult := TGpJsValue.MakeUndefined;
      if not StrReceiver(AThis, S) then
        Exit(False);
      if not ToIntegerOrInf(ArgAt(AArgs, 0), D) then
        Exit(False);
      Idx := 0;
      if not IsNan(D) then
      begin
        if D >= 0 then
          Idx := Trunc(D)
        else
          Idx := -1;
      end;
      if (Idx < 0) or (Idx >= Length(S)) then
        AResult := TGpJsValue.MakeString('')
      else
        AResult := TGpJsValue.MakeString(S[Idx + 1]);
      Result := True;
    end, 1);
  DefMethod(SP, 'charCodeAt',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      S: string;
      D: Double;
      Idx: Integer;
    begin
      AResult := TGpJsValue.MakeUndefined;
      if not StrReceiver(AThis, S) then
        Exit(False);
      if not ToIntegerOrInf(ArgAt(AArgs, 0), D) then
        Exit(False);
      Idx := 0;
      if not IsNan(D) then
      begin
        if D >= 0 then
          Idx := Trunc(D)
        else
          Idx := -1;
      end;
      if (Idx < 0) or (Idx >= Length(S)) then
        AResult := TGpJsValue.MakeNumber(Double.NaN)
      else
        AResult := TGpJsValue.MakeNumber(Ord(S[Idx + 1]));
      Result := True;
    end, 1);
  DefMethod(SP, 'codePointAt',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      S: string;
      D: Double;
      Idx, CP: Integer;
    begin
      AResult := TGpJsValue.MakeUndefined;
      if not StrReceiver(AThis, S) then
        Exit(False);
      if not ToIntegerOrInf(ArgAt(AArgs, 0), D) then
        Exit(False);
      Idx := 0;
      if not IsNan(D) then
      begin
        if D >= 0 then
          Idx := Trunc(D)
        else
          Idx := -1;
      end;
      CP := CodePointAt(S, Idx);
      if CP < 0 then
        AResult := TGpJsValue.MakeNumber(Double.NaN)
      else
        AResult := TGpJsValue.MakeNumber(CP);
      Result := True;
    end, 1);
  DefMethod(SP, 'at',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      S: string;
      D: Double;
      Idx: Integer;
    begin
      AResult := TGpJsValue.MakeUndefined;
      if not StrReceiver(AThis, S) then
        Exit(False);
      if not ToIntegerOrInf(ArgAt(AArgs, 0), D) then
        Exit(False);
      if IsNan(D) then
        Idx := 0
      else if D >= 0 then
        Idx := Trunc(D)
      else
        Idx := Length(S) + Trunc(D);
      if (Idx < 0) or (Idx >= Length(S)) then
        AResult := TGpJsValue.MakeUndefined
      else
        AResult := TGpJsValue.MakeString(S[Idx + 1]);
      Result := True;
    end, 1);
  DefMethod(SP, 'indexOf',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      S, Search: string;
      D: Double;
      FromI, At: Integer;
    begin
      AResult := TGpJsValue.MakeUndefined;
      if not StrReceiver(AThis, S) then
        Exit(False);
      if not JsToString(ArgAt(AArgs, 0), Search) then
        Exit(False);
      FromI := 0;
      if Length(AArgs) > 1 then
      begin
        if not ToIntegerOrInf(AArgs[1], D) then
          Exit(False);
        FromI := ClampIndex(D, Length(S), 0);
      end;
      At := Pos(Search, Copy(S, FromI + 1, MaxInt));
      if At = 0 then
        AResult := TGpJsValue.MakeNumber(-1)
      else
        AResult := TGpJsValue.MakeNumber(FromI + At - 1);
      Result := True;
    end, 1);
  DefMethod(SP, 'lastIndexOf',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      S, Search: string;
      D: Double;
      FromI, I: Integer;
    begin
      AResult := TGpJsValue.MakeUndefined;
      if not StrReceiver(AThis, S) then
        Exit(False);
      if not JsToString(ArgAt(AArgs, 0), Search) then
        Exit(False);
      if Length(AArgs) > 1 then
      begin
        if not ToIntegerOrInf(AArgs[1], D) then
          Exit(False);
        FromI := ClampIndex(D, Length(S), Length(S));
      end
      else
        FromI := Length(S);
      I := FromI + 1;
      while I >= 1 + 1 - 1 do
      begin
        if (I >= 1) and (Copy(S, I, Length(Search)) = Search) then
        begin
          AResult := TGpJsValue.MakeNumber(I - 1);
          Exit(True);
        end;
        Dec(I);
        if I < 1 then
          Break;
      end;
      AResult := TGpJsValue.MakeNumber(-1);
      Result := True;
    end, 1);
  DefMethod(SP, 'includes',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      S, Search: string;
      D: Double;
      FromI: Integer;
    begin
      AResult := TGpJsValue.MakeUndefined;
      if not StrReceiver(AThis, S) then
        Exit(False);
      if not JsToString(ArgAt(AArgs, 0), Search) then
        Exit(False);
      FromI := 0;
      if Length(AArgs) > 1 then
      begin
        if not ToIntegerOrInf(AArgs[1], D) then
          Exit(False);
        FromI := ClampIndex(D, Length(S), 0);
      end;
      AResult := TGpJsValue.MakeBoolean(
        Pos(Search, Copy(S, FromI + 1, MaxInt)) > 0);
      Result := True;
    end, 1);
  DefMethod(SP, 'startsWith',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      S, Search: string;
      D: Double;
      FromI: Integer;
    begin
      AResult := TGpJsValue.MakeUndefined;
      if not StrReceiver(AThis, S) then
        Exit(False);
      if not JsToString(ArgAt(AArgs, 0), Search) then
        Exit(False);
      FromI := 0;
      if Length(AArgs) > 1 then
      begin
        if not ToIntegerOrInf(AArgs[1], D) then
          Exit(False);
        FromI := ClampIndex(D, Length(S), 0);
      end;
      AResult := TGpJsValue.MakeBoolean(
        Copy(S, FromI + 1, Length(Search)) = Search);
      Result := True;
    end, 1);
  DefMethod(SP, 'endsWith',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      S, Search: string;
      D: Double;
      EndPos: Integer;
    begin
      AResult := TGpJsValue.MakeUndefined;
      if not StrReceiver(AThis, S) then
        Exit(False);
      if not JsToString(ArgAt(AArgs, 0), Search) then
        Exit(False);
      EndPos := Length(S);
      if Length(AArgs) > 1 then
      begin
        if not ToIntegerOrInf(AArgs[1], D) then
          Exit(False);
        EndPos := ClampIndex(D, Length(S), Length(S));
      end;
      AResult := TGpJsValue.MakeBoolean(
        (EndPos >= Length(Search)) and
        (Copy(S, EndPos - Length(Search) + 1, Length(Search)) = Search));
      Result := True;
    end, 1);
  DefMethod(SP, 'slice',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      S: string;
      D1, D2: Double;
      Start, Finish: Integer;
    begin
      AResult := TGpJsValue.MakeUndefined;
      if not StrReceiver(AThis, S) then
        Exit(False);
      Start := 0;
      if Length(AArgs) > 0 then
      begin
        if not ToIntegerOrInf(AArgs[0], D1) then
          Exit(False);
        if not IsNan(D1) then
        begin
          if D1 < 0 then
            Start := Max(0, Length(S) + Trunc(D1))
          else
            Start := Min(Length(S), Trunc(D1));
        end;
      end;
      Finish := Length(S);
      if Length(AArgs) > 1 then
      begin
        if not ToIntegerOrInf(AArgs[1], D2) then
          Exit(False);
        if not IsNan(D2) then
        begin
          if D2 < 0 then
            Finish := Max(0, Length(S) + Trunc(D2))
          else
            Finish := Min(Length(S), Trunc(D2));
        end;
      end;
      if Finish <= Start then
        AResult := TGpJsValue.MakeString('')
      else
        AResult := TGpJsValue.MakeString(Copy(S, Start + 1, Finish - Start));
      Result := True;
    end, 2);
  DefMethod(SP, 'substring',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      S: string;
      D1, D2: Double;
      A, B, Tmp: Integer;
    begin
      AResult := TGpJsValue.MakeUndefined;
      if not StrReceiver(AThis, S) then
        Exit(False);
      A := 0;
      B := Length(S);
      if Length(AArgs) > 0 then
      begin
        if not ToIntegerOrInf(AArgs[0], D1) then
          Exit(False);
        A := ClampIndex(D1, Length(S), 0);
      end;
      if Length(AArgs) > 1 then
      begin
        if not ToIntegerOrInf(AArgs[1], D2) then
          Exit(False);
        B := ClampIndex(D2, Length(S), Length(S));
      end;
      if A > B then
      begin
        Tmp := A; A := B; B := Tmp;
      end;
      AResult := TGpJsValue.MakeString(Copy(S, A + 1, B - A));
      Result := True;
    end, 2);
  DefMethod(SP, 'toUpperCase',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      S: string;
    begin
      AResult := TGpJsValue.MakeUndefined;
      if not StrReceiver(AThis, S) then
        Exit(False);
      AResult := TGpJsValue.MakeString(AnsiUpperCase(S));
      Result := True;
    end, 0);
  DefMethod(SP, 'toLowerCase',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      S: string;
    begin
      AResult := TGpJsValue.MakeUndefined;
      if not StrReceiver(AThis, S) then
        Exit(False);
      AResult := TGpJsValue.MakeString(AnsiLowerCase(S));
      Result := True;
    end, 0);
  DefMethod(SP, 'trim',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      S: string;
    begin
      AResult := TGpJsValue.MakeUndefined;
      if not StrReceiver(AThis, S) then
        Exit(False);
      AResult := TGpJsValue.MakeString(S.Trim);
      Result := True;
    end, 0);
  DefMethod(SP, 'trimStart',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      S: string;
      I: Integer;
    begin
      AResult := TGpJsValue.MakeUndefined;
      if not StrReceiver(AThis, S) then
        Exit(False);
      I := 1;
      while (I <= Length(S)) and JsIsWsCp(Ord(S[I])) do
        Inc(I);
      AResult := TGpJsValue.MakeString(Copy(S, I, MaxInt));
      Result := True;
    end, 0);
  DefMethod(SP, 'trimEnd',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      S: string;
      I: Integer;
    begin
      AResult := TGpJsValue.MakeUndefined;
      if not StrReceiver(AThis, S) then
        Exit(False);
      I := Length(S);
      while (I >= 1) and JsIsWsCp(Ord(S[I])) do
        Dec(I);
      AResult := TGpJsValue.MakeString(Copy(S, 1, I));
      Result := True;
    end, 0);
  DefMethod(SP, 'repeat',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      S: string;
      D: Double;
      Count: Int64;
    begin
      AResult := TGpJsValue.MakeUndefined;
      if not StrReceiver(AThis, S) then
        Exit(False);
      if not ToIntegerOrInf(ArgAt(AArgs, 0), D) then
        Exit(False);
      if IsNan(D) then
        Count := 0
      else
        Count := Trunc(D);
      if Count < 0 then
        Exit(False);
      if (Count > 0) and (Int64(Length(S)) * Count > 10000000) then
        Exit(False); // staged resource guard
      AResult := TGpJsValue.MakeString(RepeatString(S, Integer(Count)));
      Result := True;
    end, 1);
  DefMethod(SP, 'padStart',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      S, Pad: string;
      D: Double;
      Target: Integer;
    begin
      AResult := TGpJsValue.MakeUndefined;
      if not StrReceiver(AThis, S) then
        Exit(False);
      if not ToIntegerOrInf(ArgAt(AArgs, 0), D) then
        Exit(False);
      if IsNan(D) then
        Target := Length(S)
      else
        Target := Trunc(D);
      if Target <= Length(S) then
      begin
        AResult := TGpJsValue.MakeString(S);
        Exit(True);
      end;
      Pad := ' ';
      if (Length(AArgs) > 1) and (not ArgAt(AArgs, 1).IsUndefined) then
        if not JsToString(AArgs[1], Pad) then
          Exit(False);
      if Pad = '' then
      begin
        AResult := TGpJsValue.MakeString(S);
        Exit(True);
      end;
      var Need := Target - Length(S);
      var Fill := Copy(RepeatString(Pad, (Need div Max(1, Length(Pad))) + 1), 1, Need);
      AResult := TGpJsValue.MakeString(Fill + S);
      Result := True;
    end, 1);
  DefMethod(SP, 'padEnd',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      S, Pad: string;
      D: Double;
      Target: Integer;
    begin
      AResult := TGpJsValue.MakeUndefined;
      if not StrReceiver(AThis, S) then
        Exit(False);
      if not ToIntegerOrInf(ArgAt(AArgs, 0), D) then
        Exit(False);
      if IsNan(D) then
        Target := Length(S)
      else
        Target := Trunc(D);
      if Target <= Length(S) then
      begin
        AResult := TGpJsValue.MakeString(S);
        Exit(True);
      end;
      Pad := ' ';
      if (Length(AArgs) > 1) and (not ArgAt(AArgs, 1).IsUndefined) then
        if not JsToString(AArgs[1], Pad) then
          Exit(False);
      if Pad = '' then
      begin
        AResult := TGpJsValue.MakeString(S);
        Exit(True);
      end;
      var Need := Target - Length(S);
      var Fill := Copy(RepeatString(Pad, (Need div Max(1, Length(Pad))) + 1), 1, Need);
      AResult := TGpJsValue.MakeString(S + Fill);
      Result := True;
    end, 1);
  DefMethod(SP, 'concat',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      S, Part: string;
      I: Integer;
    begin
      AResult := TGpJsValue.MakeUndefined;
      if not StrReceiver(AThis, S) then
        Exit(False);
      for I := 0 to High(AArgs) do
      begin
        if not JsToString(AArgs[I], Part) then
          Exit(False);
        S := S + Part;
      end;
      AResult := TGpJsValue.MakeString(S);
      Result := True;
    end, 1);
  DefMethod(SP, 'replace',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      S: string;
      SearchObj: IGpJsObject;
      RV: TGpJsValue;
      Search, ReplStr, Matched, FuncRes: string;
      AtPos: Integer;
      ReplArgs: TArray<TGpJsValue>;
    begin
      AResult := TGpJsValue.MakeUndefined;
      if not StrReceiver(AThis, S) then
        Exit(False);
      // @@replace delegation when the search value provides it.
      if TryAsObj(ArgAt(AArgs, 0), SearchObj) then
      begin
        var SymVal: TGpJsValue;
        if SearchObj.TryGetByKey(GpJsWellKnownSymbol('replace'), SymVal) and
          (not SymVal.IsUndefined) and (not SymVal.IsNull) then
        begin
          if not CallValue(SymVal, ArgAt(AArgs, 0),
            TArray<TGpJsValue>.Create(TGpJsValue.MakeString(S), ArgAt(AArgs, 1)), RV) then
            Exit(False);
          AResult := RV;
          Exit(True);
        end;
      end;
      if not JsToString(ArgAt(AArgs, 0), Search) then
        Exit(False);
      AtPos := Pos(Search, S);
      if AtPos = 0 then
      begin
        AResult := TGpJsValue.MakeString(S);
        Exit(True);
      end;
      var ReplFn: TGpJsFunction;
      if TryAsFunc(ArgAt(AArgs, 1), ReplFn) then
      begin
        ReplArgs := TArray<TGpJsValue>.Create(
          TGpJsValue.MakeString(Copy(S, AtPos, Length(Search))),
          TGpJsValue.MakeNumber(AtPos - 1),
          TGpJsValue.MakeString(S));
        if not TGpJsEvaluator.CallFunction(ReplFn, TGpJsValue.MakeUndefined,
          ReplArgs, RV) then
          Exit(False);
        if not JsToString(RV, FuncRes) then
          Exit(False);
        Matched := FuncRes;
      end
      else
      begin
        if not JsToString(ArgAt(AArgs, 1), ReplStr) then
          Exit(False);
        Matched := GetSubstitution(S, ReplStr, AtPos - 1, Length(Search), nil, nil, nil, nil);
      end;
      AResult := TGpJsValue.MakeString(
        Copy(S, 1, AtPos - 1) + Matched +
        Copy(S, AtPos + Length(Search), MaxInt));
      Result := True;
    end, 2);
  DefMethod(SP, 'replaceAll',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      S, Search, ReplStr, FuncRes: string;
      Out: string;
      AtPos, FromPos: Integer;
      ReplFn: TGpJsFunction;
      RV: TGpJsValue;
    begin
      AResult := TGpJsValue.MakeUndefined;
      if not StrReceiver(AThis, S) then
        Exit(False);
      var SearchObj: IGpJsObject;
      if TryAsObj(ArgAt(AArgs, 0), SearchObj) then
      begin
        // Non-string search with replaceAll requires @@replace on
        // a global RegExp; the RegExp @@replace native handles it.
        var SymVal: TGpJsValue;
        if SearchObj.TryGetByKey(GpJsWellKnownSymbol('replace'), SymVal) and
          (not SymVal.IsUndefined) and (not SymVal.IsNull) then
        begin
          if not CallValue(SymVal, ArgAt(AArgs, 0),
            TArray<TGpJsValue>.Create(TGpJsValue.MakeString(S), ArgAt(AArgs, 1)), RV) then
            Exit(False);
          AResult := RV;
          Exit(True);
        end;
        Exit(False);
      end;
      if not JsToString(ArgAt(AArgs, 0), Search) then
        Exit(False);
      Out := '';
      FromPos := 1;
      var IsFn := TryAsFunc(ArgAt(AArgs, 1), ReplFn);
      if not IsFn then
        if not JsToString(ArgAt(AArgs, 1), ReplStr) then
          Exit(False);
      if Search = '' then
      begin
        var I: Integer;
        for I := 1 to Length(S) + 1 do
        begin
          if IsFn then
          begin
            if not TGpJsEvaluator.CallFunction(ReplFn, TGpJsValue.MakeUndefined,
              TArray<TGpJsValue>.Create(TGpJsValue.MakeString(''),
                TGpJsValue.MakeNumber(I - 1), TGpJsValue.MakeString(S)), RV) then
              Exit(False);
            if not JsToString(RV, FuncRes) then
              Exit(False);
            Out := Out + FuncRes;
          end
          else
            Out := Out + GetSubstitution(S, ReplStr, I - 1, 0, nil, nil, nil, nil);
          if I <= Length(S) then
            Out := Out + S[I];
        end;
        AResult := TGpJsValue.MakeString(Out);
        Exit(True);
      end;
      while True do
      begin
        AtPos := Pos(Search, Copy(S, FromPos, MaxInt));
        if AtPos = 0 then
        begin
          Out := Out + Copy(S, FromPos, MaxInt);
          Break;
        end;
        AtPos := AtPos + FromPos - 1;
        Out := Out + Copy(S, FromPos, AtPos - FromPos);
        if IsFn then
        begin
          if not TGpJsEvaluator.CallFunction(ReplFn, TGpJsValue.MakeUndefined,
            TArray<TGpJsValue>.Create(TGpJsValue.MakeString(Search),
              TGpJsValue.MakeNumber(AtPos - 1), TGpJsValue.MakeString(S)), RV) then
            Exit(False);
          if not JsToString(RV, FuncRes) then
            Exit(False);
          Out := Out + FuncRes;
        end
        else
          Out := Out + GetSubstitution(S, ReplStr, AtPos - 1, Length(Search), nil, nil, nil, nil);
        FromPos := AtPos + Length(Search);
      end;
      AResult := TGpJsValue.MakeString(Out);
      Result := True;
    end, 2);
  DefMethod(SP, 'split',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      S, Sep, Part: string;
      Limit: Int64;
      Items: TArray<TGpJsValue>;
      SepObj: IGpJsObject;
      SymVal, RV: TGpJsValue;
      D: Double;
      AtPos, FromPos: Integer;
    begin
      AResult := TGpJsValue.MakeUndefined;
      if not StrReceiver(AThis, S) then
        Exit(False);
      if TryAsObj(ArgAt(AArgs, 0), SepObj) then
      begin
        if SepObj.TryGetByKey(GpJsWellKnownSymbol('split'), SymVal) and
          (not SymVal.IsUndefined) and (not SymVal.IsNull) then
        begin
          if not CallValue(SymVal, ArgAt(AArgs, 0),
            TArray<TGpJsValue>.Create(TGpJsValue.MakeString(S), ArgAt(AArgs, 1)), RV) then
            Exit(False);
          AResult := RV;
          Exit(True);
        end;
      end;
      Limit := 4294967295;
      if (Length(AArgs) > 1) and (not ArgAt(AArgs, 1).IsUndefined) then
      begin
        if not JsToNumber(ArgAt(AArgs, 1), D) then
          Exit(False);
        if IsNan(D) or IsInfinite(D) then
          Limit := 0
        else
          Limit := Trunc(D) mod 4294967296;
        if Limit < 0 then
          Limit := Limit + 4294967296;
      end;
      if Limit = 0 then
      begin
        AResult := MakeArrayVal(Self, nil);
        Exit(True);
      end;
      if not JsToString(ArgAt(AArgs, 0), Sep) then
        Exit(False);
      Items := nil;
      if Sep = '' then
      begin
        var I: Integer;
        for I := 1 to Length(S) do
        begin
          if Length(Items) >= Limit then
            Break;
          SetLength(Items, Length(Items) + 1);
          Items[High(Items)] := TGpJsValue.MakeString(S[I]);
        end;
        AResult := MakeArrayVal(Self, Items);
        Exit(True);
      end;
      FromPos := 1;
      while Length(Items) < Limit do
      begin
        AtPos := Pos(Sep, Copy(S, FromPos, MaxInt));
        if AtPos = 0 then
          Break;
        AtPos := AtPos + FromPos - 1;
        Part := Copy(S, FromPos, AtPos - FromPos);
        SetLength(Items, Length(Items) + 1);
        Items[High(Items)] := TGpJsValue.MakeString(Part);
        FromPos := AtPos + Length(Sep);
      end;
      if Length(Items) < Limit then
      begin
        SetLength(Items, Length(Items) + 1);
        Items[High(Items)] := TGpJsValue.MakeString(Copy(S, FromPos, MaxInt));
      end;
      AResult := MakeArrayVal(Self, Items);
      Result := True;
    end, 2);
  DefMethod(SP, 'match',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      S: string;
      ArgObj: IGpJsObject;
      SymVal, RV: TGpJsValue;
      Compiled: TGpJsRegExp;
      M: TGpJsRegExpMatch;
      Pat: string;
      Items: TArray<TGpJsValue>;
      I: Integer;
    begin
      AResult := TGpJsValue.MakeNull;
      if not StrReceiver(AThis, S) then
        Exit(False);
      if TryAsObj(ArgAt(AArgs, 0), ArgObj) then
      begin
        if ArgObj.TryGetByKey(GpJsWellKnownSymbol('match'), SymVal) and
          (not SymVal.IsUndefined) and (not SymVal.IsNull) then
        begin
          if not CallValue(SymVal, ArgAt(AArgs, 0),
            TArray<TGpJsValue>.Create(TGpJsValue.MakeString(S)), RV) then
            Exit(False);
          AResult := RV;
          Exit(True);
        end;
      end;
      if not JsToString(ArgAt(AArgs, 0), Pat) then
        Exit(False);
      if not TGpJsRegExp.TryCreate(Pat, '', Compiled) then
        Exit(False);
      try
        if Compiled.Exec(S, 0, False, M) then
        begin
          SetLength(Items, 1 + Length(M.Groups));
          Items[0] := TGpJsValue.MakeString(M.Text);
          for I := 0 to High(M.Groups) do
            if M.GroupHas[I] then
              Items[I + 1] := TGpJsValue.MakeString(M.Groups[I])
            else
              Items[I + 1] := TGpJsValue.MakeUndefined;
          AResult := MakeArrayVal(Self, Items);
          var ArrObj: IGpJsObject;
          TryAsObj(AResult, ArrObj);
          ArrObj.DefineOwnProperty('index',
            TGpJsValue.MakeNumber(M.Index), True, False, True);
          ArrObj.DefineOwnProperty('input',
            TGpJsValue.MakeString(S), True, False, True);
          ArrObj.DefineOwnProperty('groups',
            TGpJsValue.MakeUndefined, True, False, True);
        end
        else
          AResult := TGpJsValue.MakeNull;
        Result := True;
      finally
        Compiled.Free;
      end;
    end, 1);
  DefMethod(SP, 'search',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      S, Pat: string;
      ArgObj: IGpJsObject;
      SymVal, RV: TGpJsValue;
      Compiled: TGpJsRegExp;
      M: TGpJsRegExpMatch;
    begin
      AResult := TGpJsValue.MakeNumber(-1);
      if not StrReceiver(AThis, S) then
        Exit(False);
      if TryAsObj(ArgAt(AArgs, 0), ArgObj) then
      begin
        if ArgObj.TryGetByKey(GpJsWellKnownSymbol('search'), SymVal) and
          (not SymVal.IsUndefined) and (not SymVal.IsNull) then
        begin
          if not CallValue(SymVal, ArgAt(AArgs, 0),
            TArray<TGpJsValue>.Create(TGpJsValue.MakeString(S)), RV) then
            Exit(False);
          AResult := RV;
          Exit(True);
        end;
        // Branded RegExp without a @@search in reach (should not
        // happen once RegExp.prototype is installed): use its
        // compiled pattern directly.
        var DataObj := ArgObj.GetInternalData;
        if DataObj is TGpJsRegExp then
        begin
          if TGpJsRegExp(DataObj).Exec(S, 0, False, M) then
            AResult := TGpJsValue.MakeNumber(M.Index);
          Result := True;
          Exit;
        end;
      end;
      if not JsToString(ArgAt(AArgs, 0), Pat) then
        Exit(False);
      if not TGpJsRegExp.TryCreate(Pat, '', Compiled) then
        Exit(False);
      try
        if Compiled.Exec(S, 0, False, M) then
          AResult := TGpJsValue.MakeNumber(M.Index);
        Result := True;
      finally
        Compiled.Free;
      end;
    end, 1);
  DefMethod(SP, 'matchAll',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      S: string;
      ArgObj: IGpJsObject;
      SymVal, RV: TGpJsValue;
      Compiled: TGpJsRegExp;
      Owns: Boolean;
      M: TGpJsRegExpMatch;
      Items: TArray<TGpJsValue>;
      MatchItems: TArray<TGpJsValue>;
      I, Pos0: Integer;
    begin
      AResult := TGpJsValue.MakeUndefined;
      if not StrReceiver(AThis, S) then
        Exit(False);
      if TryAsObj(ArgAt(AArgs, 0), ArgObj) then
      begin
        if ArgObj.TryGetByKey(GpJsWellKnownSymbol('matchAll'), SymVal) and
          (not SymVal.IsUndefined) and (not SymVal.IsNull) then
        begin
          if not CallValue(SymVal, ArgAt(AArgs, 0),
            TArray<TGpJsValue>.Create(TGpJsValue.MakeString(S)), RV) then
            Exit(False);
          AResult := RV;
          Exit(True);
        end;
      end;
      // Compile from the argument pattern (flags from a branded
      // RegExp argument when present).
      Owns := True;
      Compiled := nil;
      if TryAsObj(ArgAt(AArgs, 0), ArgObj) and
        (ArgObj.GetInternalData is TGpJsRegExp) then
      begin
        Compiled := TGpJsRegExp(ArgObj.GetInternalData);
        Owns := False;
        if not Compiled.HasFlag('g') then
          Exit(False);
      end
      else
      begin
        var Pat: string;
        if not JsToString(ArgAt(AArgs, 0), Pat) then
          Exit(False);
        if not TGpJsRegExp.TryCreate(Pat, 'g', Compiled) then
          Exit(False);
      end;
      try
        Items := nil;
        Pos0 := 0;
        while Compiled.Exec(S, Pos0, False, M) do
        begin
          SetLength(MatchItems, 1 + Length(M.Groups));
          MatchItems[0] := TGpJsValue.MakeString(M.Text);
          for I := 0 to High(M.Groups) do
            if M.GroupHas[I] then
              MatchItems[I + 1] := TGpJsValue.MakeString(M.Groups[I])
            else
              MatchItems[I + 1] := TGpJsValue.MakeUndefined;
          SetLength(Items, Length(Items) + 1);
          Items[High(Items)] := MakeArrayVal(Self, MatchItems);
          if Length(M.Text) = 0 then
            Pos0 := M.Index + 1
          else
            Pos0 := M.Index + Length(M.Text);
          if Pos0 > Length(S) then
            Break;
        end;
         AResult := MakeSnapshotIterator(Self, Items, skRegExpString);
        Result := True;
      finally
        if Owns then
          Compiled.Free;
      end;
    end, 1);
  DefMethod(SP, 'normalize',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      S: string;
    begin
      // Staged: no Unicode normalization tables yet; identity.
      AResult := TGpJsValue.MakeUndefined;
      if not StrReceiver(AThis, S) then
        Exit(False);
      AResult := TGpJsValue.MakeString(S);
      Result := True;
    end, 0);
  DefMethod(SP, 'localeCompare',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      S, Other: string;
    begin
      // Staged: code-unit order, no locale collation.
      AResult := TGpJsValue.MakeUndefined;
      if not StrReceiver(AThis, S) then
        Exit(False);
      if not JsToString(ArgAt(AArgs, 0), Other) then
        Exit(False);
      if S < Other then
        AResult := TGpJsValue.MakeNumber(-1)
      else if S > Other then
        AResult := TGpJsValue.MakeNumber(1)
      else
        AResult := TGpJsValue.MakeNumber(0);
      Result := True;
    end, 1);
  DefMethodByKey(SP, GpJsWellKnownSymbol('iterator'), '[Symbol.iterator]',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      S: string;
      Items: TArray<TGpJsValue>;
      I, CP: Integer;
    begin
      AResult := TGpJsValue.MakeUndefined;
      if not StrReceiver(AThis, S) then
        Exit(False);
      Items := nil;
      I := 0;
      while I < Length(S) do
      begin
        CP := CodePointAt(S, I);
        SetLength(Items, Length(Items) + 1);
        if CP > 65535 then
          Items[High(Items)] := TGpJsValue.MakeString(Copy(S, I + 1, 2))
        else
          Items[High(Items)] := TGpJsValue.MakeString(S[I + 1]);
        if CP > 65535 then
          Inc(I, 2)
        else
          Inc(I);
      end;
       AResult := MakeSnapshotIterator(Self, Items, skString);
      Result := True;
    end, 0);
  SP.DefineOwnByKey(GpJsWellKnownSymbol('toStringTag'),
    TGpJsValue.MakeString('String'), True, False, True);

  // ---- Number ----
  FNumberProto := TGpJsObject.Create;
  FNumberProto.SetInternalValue(TGpJsValue.MakeNumber(0));
  FNumberCtor := NativeObj('Number',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      V: TGpJsValue;
      N: Double;
    begin
      AResult := TGpJsValue.MakeUndefined;
      if Length(AArgs) = 0 then
      begin
        if GpJsNativeNewTarget.IsObject then
        begin
          var O: IGpJsObject;
          TryAsObj(AThis, O);
          O.SetInternalValue(TGpJsValue.MakeNumber(0));
          AResult := AThis;
        end
        else
          AResult := TGpJsValue.MakeNumber(0);
        Result := True;
        Exit;
      end;
      if not JsToPrimitive(ArgAt(AArgs, 0), gpJsHintNumber, V) then
        Exit(False);
      if V.IsBigInt then
        N := V.BigIntToNumber
      else if not JsToNumber(V, N) then
        Exit(False);
      if GpJsNativeNewTarget.IsObject then
      begin
        var O2: IGpJsObject;
        TryAsObj(AThis, O2);
        O2.SetInternalValue(TGpJsValue.MakeNumber(N));
        AResult := AThis;
      end
      else
        AResult := TGpJsValue.MakeNumber(N);
      Result := True;
    end, 1, True, FFunctionProto);
  FinishCtor(FNumberCtor, FNumberProto, FObjectProto);
  DefData(FNumberCtor, 'EPSILON', TGpJsValue.MakeNumber(2.220446049250313e-16), False, False, False);
  DefData(FNumberCtor, 'MAX_VALUE', TGpJsValue.MakeNumber(1.7976931348623157e308), False, False, False);
  DefData(FNumberCtor, 'MIN_VALUE', TGpJsValue.MakeNumber(5e-324), False, False, False);
  DefData(FNumberCtor, 'MAX_SAFE_INTEGER', TGpJsValue.MakeNumber(9007199254740991), False, False, False);
  DefData(FNumberCtor, 'MIN_SAFE_INTEGER', TGpJsValue.MakeNumber(-9007199254740991), False, False, False);
  DefData(FNumberCtor, 'POSITIVE_INFINITY', TGpJsValue.MakeNumber(Double.PositiveInfinity), False, False, False);
  DefData(FNumberCtor, 'NEGATIVE_INFINITY', TGpJsValue.MakeNumber(Double.NegativeInfinity), False, False, False);
  DefData(FNumberCtor, 'NaN', TGpJsValue.MakeNumber(Double.NaN), False, False, False);
  DefMethod(FNumberCtor, 'isNaN',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    begin
      var V := ArgAt(AArgs, 0);
      AResult := TGpJsValue.MakeBoolean(V.IsNumber and IsNan(V.Number));
      Result := True;
    end, 1);
  DefMethod(FNumberCtor, 'isFinite',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    begin
      var V := ArgAt(AArgs, 0);
      AResult := TGpJsValue.MakeBoolean(V.IsNumber and
        (not IsNan(V.Number)) and (not IsInfinite(V.Number)));
      Result := True;
    end, 1);
  DefMethod(FNumberCtor, 'isInteger',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    begin
      var V := ArgAt(AArgs, 0);
      AResult := TGpJsValue.MakeBoolean(V.IsNumber and
        (not IsNan(V.Number)) and (not IsInfinite(V.Number)) and
        (V.Number = Trunc(V.Number)));
      Result := True;
    end, 1);
  DefMethod(FNumberCtor, 'isSafeInteger',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    begin
      var V := ArgAt(AArgs, 0);
      AResult := TGpJsValue.MakeBoolean(V.IsNumber and
        (not IsNan(V.Number)) and (not IsInfinite(V.Number)) and
        (V.Number = Trunc(V.Number)) and (Abs(V.Number) <= 9007199254740991));
      Result := True;
    end, 1);
  DefMethod(FNumberCtor, 'parseInt',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    begin
      Result := CallValue(Self.FParseIntVal, TGpJsValue.MakeUndefined, AArgs, AResult);
    end, 2);
  DefMethod(FNumberCtor, 'parseFloat',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    begin
      Result := CallValue(Self.FParseFloatVal, TGpJsValue.MakeUndefined, AArgs, AResult);
    end, 1);

  var NP := FNumberProto;
  DefMethod(NP, 'toString',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      Prim: TGpJsValue;
      D: Double;
      Radix: Integer;
    begin
      AResult := TGpJsValue.MakeUndefined;
      if not NumReceiver(AThis, Prim) then
        Exit(False);
      D := Prim.Number;
      Radix := 10;
      if (Length(AArgs) > 0) and (not ArgAt(AArgs, 0).IsUndefined) then
      begin
        var RD: Double;
        if not ToIntegerOrInf(ArgAt(AArgs, 0), RD) then
          Exit(False);
        if IsNan(RD) then
          Radix := 10
        else
          Radix := Trunc(RD);
        if (Radix < 2) or (Radix > 36) then
          Exit(False);
      end;
      AResult := TGpJsValue.MakeString(NumberToRadixString(D, Radix));
      Result := True;
    end, 0);
  DefMethod(NP, 'toFixed',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      Prim: TGpJsValue;
      D, FD: Double;
      Digits: Integer;
    begin
      AResult := TGpJsValue.MakeUndefined;
      if not NumReceiver(AThis, Prim) then
        Exit(False);
      D := Prim.Number;
      Digits := 0;
      if (Length(AArgs) > 0) and (not ArgAt(AArgs, 0).IsUndefined) then
      begin
        if not ToIntegerOrInf(ArgAt(AArgs, 0), FD) then
          Exit(False);
        if IsNan(FD) then
          Digits := 0
        else
          Digits := Trunc(FD);
        if (Digits < 0) or (Digits > 100) then
          Exit(False);
      end;
      var FixedStr: string;
      if not GpJsNumberToFixedString(D, Digits, FixedStr) then
        Exit(False);
      AResult := TGpJsValue.MakeString(FixedStr);
      Result := True;
    end, 1);
  DefMethod(NP, 'toExponential',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      Prim: TGpJsValue;
      D, FD: Double;
      Digits: Integer;
      HasDigits: Boolean;
    begin
      AResult := TGpJsValue.MakeUndefined;
      if not NumReceiver(AThis, Prim) then
        Exit(False);
      D := Prim.Number;
      HasDigits := (Length(AArgs) > 0) and (not ArgAt(AArgs, 0).IsUndefined);
      Digits := 0;
      if HasDigits then
      begin
        if not ToIntegerOrInf(ArgAt(AArgs, 0), FD) then
          Exit(False);
        if IsNan(FD) then
          Digits := 0
        else
          Digits := Trunc(FD);
        if (Digits < 0) or (Digits > 100) then
          Exit(False);
      end;
      var ExpStr: string;
      if not GpJsNumberToExponentialString(D, Digits, HasDigits, ExpStr) then
        Exit(False);
      AResult := TGpJsValue.MakeString(ExpStr);
      Result := True;
    end, 1);
  DefMethod(NP, 'toPrecision',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      Prim: TGpJsValue;
      D, FD: Double;
      Prec: Integer;
    begin
      AResult := TGpJsValue.MakeUndefined;
      if not NumReceiver(AThis, Prim) then
        Exit(False);
      D := Prim.Number;
      if (Length(AArgs) = 0) or ArgAt(AArgs, 0).IsUndefined then
      begin
        AResult := TGpJsValue.MakeString(TGpJsValue.MakeNumber(D).ToJsString);
        Exit(True);
      end;
      if not ToIntegerOrInf(ArgAt(AArgs, 0), FD) then
        Exit(False);
      if IsNan(FD) then
        Prec := 0
      else
        Prec := Trunc(FD);
      if (Prec < 1) or (Prec > 100) then
        Exit(False);
      var PrecStr: string;
      if not GpJsNumberToPrecisionString(D, Prec, PrecStr) then
        Exit(False);
      AResult := TGpJsValue.MakeString(PrecStr);
      Result := True;
    end, 1);
  DefMethod(NP, 'valueOf',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      Prim: TGpJsValue;
    begin
      AResult := TGpJsValue.MakeUndefined;
      if not NumReceiver(AThis, Prim) then
        Exit(False);
      AResult := Prim;
      Result := True;
    end, 0);
  NP.DefineOwnByKey(GpJsWellKnownSymbol('toStringTag'),
    TGpJsValue.MakeString('Number'), True, False, True);

  // ---- Boolean ----
  FBooleanProto := TGpJsObject.Create;
  FBooleanProto.SetInternalValue(TGpJsValue.MakeBoolean(False));
  FBooleanCtor := NativeObj('Boolean',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      B: Boolean;
    begin
      AResult := TGpJsValue.MakeUndefined;
      if Length(AArgs) = 0 then
        B := False
      else
        B := ArgAt(AArgs, 0).ToBoolean;
      if GpJsNativeNewTarget.IsObject then
      begin
        var O: IGpJsObject;
        TryAsObj(AThis, O);
        O.SetInternalValue(TGpJsValue.MakeBoolean(B));
        AResult := AThis;
      end
      else
        AResult := TGpJsValue.MakeBoolean(B);
      Result := True;
    end, 1, True, FFunctionProto);
  FinishCtor(FBooleanCtor, FBooleanProto, FObjectProto);
  var BP := FBooleanProto;
  DefMethod(BP, 'toString',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      Prim: TGpJsValue;
    begin
      AResult := TGpJsValue.MakeUndefined;
      if not ReceiverPrim(AThis, gpJsValueBoolean, Prim) then
        Exit(False);
      if Prim.BooleanValue then
        AResult := TGpJsValue.MakeString('true')
      else
        AResult := TGpJsValue.MakeString('false');
      Result := True;
    end, 0);
  DefMethod(BP, 'valueOf',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      Prim: TGpJsValue;
    begin
      AResult := TGpJsValue.MakeUndefined;
      if not ReceiverPrim(AThis, gpJsValueBoolean, Prim) then
        Exit(False);
      AResult := Prim;
      Result := True;
    end, 0);
  BP.DefineOwnByKey(GpJsWellKnownSymbol('toStringTag'),
    TGpJsValue.MakeString('Boolean'), True, False, True);
end;

function ArrayReceiver(const B: TGpJsBuiltins; const AThis: TGpJsValue;
  out AObj: IGpJsObject): Boolean;
var
  Ov: TGpJsValue;
begin
  Result := ToObjectVal(B, AThis, Ov) and TryAsObj(Ov, AObj);
end;

function GetElem(const AObj: IGpJsObject; const AI: Int64;
  out AValue: TGpJsValue): Boolean;
begin
  AValue := TGpJsValue.MakeUndefined;
  Result := AObj.TryGet(IntToStr(AI), AValue);
end;

function CallCb(const AFuncVal, AThisArg: TGpJsValue;
  const AArgs: TArray<TGpJsValue>; out AResult: TGpJsValue): Boolean;
var
  F: TGpJsFunction;
begin
  Result := TryAsFunc(AFuncVal, F) and
    TGpJsEvaluator.CallFunction(F, AThisArg, AArgs, AResult);
end;

function ArrayReduce(const B: TGpJsBuiltins; const AThis: TGpJsValue;
  const AArgs: TArray<TGpJsValue>; const AFromRight: Boolean; out AResult: TGpJsValue): Boolean;
var
  O: IGpJsObject;
  ObjVal, Acc, Elem, NextAcc: TGpJsValue;
  Len, Index: Int64;
  Direction: Integer;
  Fn: TGpJsFunction;
begin
  AResult := TGpJsValue.MakeUndefined;
  if not ReceiverObject(B, AThis, O, ObjVal) then
    Exit(GpJsTypeError('Expected an Array.reduce receiver'));
  if not ToLength(O, Len) then
    Exit(False);
  if not TryAsFunc(ArgAt(AArgs, 0), Fn) then
    Exit(GpJsTypeError('Array.reduce callback is not callable'));
  var HasAccumulator := Length(AArgs) > 1;
  Acc := ArgAt(AArgs, 1);
  Direction := 1;
  Index := 0;
  if AFromRight then
  begin
    Direction := -1;
    Index := Len - 1;
  end;
  var Heap := GpJsCurrentGCHeap;
  while (Index >= 0) and (Index < Len) do
  begin
    if (Heap <> nil) and Heap.ExecutionExpired then
      Exit(False);
    var Key := IntToStr(Index);
    var Present := O.Has(Key);
    if GpJsHasPendingThrow then
      Exit(False);
    if Present then
    begin
      O.TryGet(Key, Elem);
      if GpJsHasPendingThrow then
        Exit(False);
      if HasAccumulator then
      begin
        if not TGpJsEvaluator.CallFunction(Fn, TGpJsValue.MakeUndefined,
          [Acc, Elem, TGpJsValue.MakeNumber(Index), ObjVal], NextAcc) then
          Exit(False);
        Acc := NextAcc;
      end
      else
      begin
        Acc := Elem;
        HasAccumulator := True;
      end;
    end;
    Inc(Index, Direction);
  end;
  if not HasAccumulator then
    Exit(GpJsTypeError('Reduce of empty array with no initial value'));
  AResult := Acc;
  Result := True;
end;

const
  UNSCOP_NAMES: TArray<string> = ['copyWithin', 'entries', 'fill',
    'find', 'findIndex', 'flat', 'flatMap', 'includes', 'keys', 'reverse',
    'values'];

procedure TGpJsBuiltins.InstallArray;
var
  AP: IGpJsObject;
  I: Integer;

  procedure DefineArrayIterator(const AName: string; const AKind: TJsArrayIterKind);
  begin
    DefMethod(AP, AName,
      function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
        out AResult: TGpJsValue): Boolean
      begin
        AResult := TGpJsValue.MakeUndefined;
        var ArrayObject: IGpJsObject;
        if not ArrayReceiver(Self, AThis, ArrayObject) then
          Exit(False);
        var Iter := NewPlainObject(Self.FSnapshotProtos[skArray]);
        var Data := TJsIterData.Create;
        Data.Kind := skArray;
        Data.ArrayObject := ArrayObject;
        Data.ArrayKind := AKind;
        Iter.SetInternalData(Data);
        AResult := TGpJsValue.MakeObject(Iter);
        Result := True;
      end, 0);
  end;

begin
  FArrayProto := TGpJsObject.Create;
  FArrayCtor := NativeObj('Array',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      Obj: IGpJsObject;
      I: Integer;
      Len: Int64;
    begin
      AResult := TGpJsValue.MakeUndefined;
      Result := True;
      // 65.k: a fresh constructor receiver (incl. cross-realm
      // prototype) is the array to initialize.
      if GpJsNativeNewTarget.IsObject then
        TryAsObj(AThis, Obj)
      else
        Obj := NewPlainObject(Self.FArrayProto);
      Obj.SetArrayBrand(True);
      if (Length(AArgs) = 1) and ArgAt(AArgs, 0).IsNumber then
      begin
        var D := ArgAt(AArgs, 0).Number;
        if IsNan(D) or IsInfinite(D) or (D <> Trunc(D)) or (D < 0) or
          (D > 4294967295) then
          Exit(False);
        Len := Trunc(D);
        Obj.DefineOwnProperty('length', TGpJsValue.MakeNumber(Len),
          True, False, False);
        AResult := TGpJsValue.MakeObject(Obj);
        Exit;
      end;
      for I := 0 to High(AArgs) do
        Obj.SetProperty(IntToStr(I), AArgs[I]);
      Obj.DefineOwnProperty('length',
        TGpJsValue.MakeNumber(Length(AArgs)), True, False, False);
      AResult := TGpJsValue.MakeObject(Obj);
    end, 1, True, FFunctionProto);
  FinishCtor(FArrayCtor, FArrayProto, FObjectProto);
  FArrayProto.SetArrayBrand(True);
  FArrayProto.DefineOwnProperty('length', TGpJsValue.MakeNumber(0),
    True, False, False);
  DefMethod(FArrayCtor, 'isArray',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      O: IGpJsObject;
    begin
      AResult := TGpJsValue.MakeBoolean(
        TryAsObj(ArgAt(AArgs, 0), O) and O.IsArrayBrand);
      Result := not GpJsHasPendingThrow;
    end, 1);
  DefMethod(FArrayCtor, 'of',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    begin
      AResult := MakeArrayVal(Self, AArgs);
      Result := True;
    end, 0);
  DefMethod(FArrayCtor, 'from',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      SrcVal: TGpJsValue;
      Items: TArray<TGpJsValue>;
      Obj: IGpJsObject;
      Len, I: Int64;
      MapFn: TGpJsFunction;
      HasMap: Boolean;
      ThisArg, Mapped, V: TGpJsValue;
    begin
      AResult := TGpJsValue.MakeUndefined;
      SrcVal := ArgAt(AArgs, 0);
      HasMap := (Length(AArgs) > 1) and (not ArgAt(AArgs, 1).IsUndefined);
      Items := nil;
      if SrcVal.IsString then
      begin
        var S := SrcVal.StringValue;
        var P := 1;
        while P <= Length(S) do
        begin
          SetLength(Items, Length(Items) + 1);
          if (P < Length(S)) and (S[P] >= #$D800) and (S[P + 1] <= #$DFFF) and
            (Ord(S[P + 1]) >= $DC00) then
          begin
            Items[High(Items)] := TGpJsValue.MakeString(Copy(S, P, 2));
            Inc(P, 2);
          end
          else
          begin
            Items[High(Items)] := TGpJsValue.MakeString(S[P]);
            Inc(P);
          end;
        end;
      end
      else if not CollectViaIterator(SrcVal, Items) then
      begin
        if GpJsHasPendingThrow then
          Exit(False);
        if ReceiverObject(Self, SrcVal, Obj, V) and ToLength(Obj, Len) then
        begin
          if Len > MaxInt then
            Exit(Self.FailWithError('RangeError', 'Array.from length exceeds the engine limit'));
          SetLength(Items, Len);
          for I := 0 to Len - 1 do
            if not Obj.TryGet(IntToStr(I), Items[I]) and GpJsHasPendingThrow then
              Exit(False);
        end
        else
          Exit(False);
      end;
      if HasMap then
      begin
        if not TryAsFunc(ArgAt(AArgs, 1), MapFn) then
          Exit(False);
        ThisArg := ArgAt(AArgs, 2);
        for I := 0 to High(Items) do
        begin
          if not TGpJsEvaluator.CallFunction(MapFn, ThisArg,
            TArray<TGpJsValue>.Create(Items[I], TGpJsValue.MakeNumber(I)), Mapped) then
            Exit(False);
          Items[I] := Mapped;
        end;
      end;
      AResult := MakeArrayVal(Self, Items);
      Result := True;
    end, 1);

  AP := FArrayProto;
  DefMethod(AP, 'push',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      O: IGpJsObject;
      Len, I: Int64;
    begin
      AResult := TGpJsValue.MakeUndefined;
      if not ArrayReceiver(Self, AThis, O) then
        Exit(False);
      if not ToLength(O, Len) then
        Exit(False);
      for I := 0 to High(AArgs) do
      begin
        O.SetProperty(IntToStr(Len), AArgs[I]);
        Inc(Len);
      end;
      SetLengthProp(O, Len);
      AResult := TGpJsValue.MakeNumber(Len);
      Result := True;
    end, 1);
  DefMethod(AP, 'pop',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      O: IGpJsObject;
      Len: Int64;
      V: TGpJsValue;
    begin
      AResult := TGpJsValue.MakeUndefined;
      if not ArrayReceiver(Self, AThis, O) then
        Exit(False);
      if not ToLength(O, Len) then
        Exit(False);
      if Len = 0 then
      begin
        SetLengthProp(O, 0);
        Exit(True);
      end;
      Dec(Len);
      GetElem(O, Len, V);
      O.Delete(IntToStr(Len));
      SetLengthProp(O, Len);
      AResult := V;
      Result := True;
    end, 0);
  DefMethod(AP, 'reverse',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      O: IGpJsObject;
      Ov: TGpJsValue;
      Len, Lower, Upper: Int64;
      LowerVal, UpperVal: TGpJsValue;
    begin
      AResult := AThis;
      if not ToObjectVal(Self, AThis, Ov) or not TryAsObj(Ov, O) then
        Exit(False);
      if not ToLength(O, Len) then
        Exit(False);
      Lower := 0;
      Upper := Len - 1;
      while Lower < Upper do
      begin
        if not GetElem(O, Lower, LowerVal) or
          not GetElem(O, Upper, UpperVal) then
          Exit(False);
        if O.Has(IntToStr(Upper)) then
          O.SetProperty(IntToStr(Upper), LowerVal)
        else
          O.Delete(IntToStr(Upper));
        if O.Has(IntToStr(Lower)) then
          O.SetProperty(IntToStr(Lower), UpperVal)
        else
          O.Delete(IntToStr(Lower));
        Inc(Lower);
        Dec(Upper);
      end;
      AResult := Ov;
      Result := True;
    end, 0);
  DefMethod(AP, 'shift',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      O: IGpJsObject;
      Len, I: Int64;
      V, First: TGpJsValue;
    begin
      AResult := TGpJsValue.MakeUndefined;
      if not ArrayReceiver(Self, AThis, O) then
        Exit(False);
      if not ToLength(O, Len) then
        Exit(False);
      if Len = 0 then
      begin
        SetLengthProp(O, 0);
        Exit(True);
      end;
      GetElem(O, 0, First);
      for I := 0 to Len - 2 do
      begin
        GetElem(O, I + 1, V);
        // Spec copies presence; staged: always set (holes become
        // undefined rather than staying holes).
        O.SetProperty(IntToStr(I), V);
      end;
      O.Delete(IntToStr(Len - 1));
      SetLengthProp(O, Len - 1);
      AResult := First;
      Result := True;
    end, 0);
  DefMethod(AP, 'unshift',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      O: IGpJsObject;
      Len, I: Int64;
      V: TGpJsValue;
    begin
      AResult := TGpJsValue.MakeUndefined;
      if not ArrayReceiver(Self, AThis, O) then
        Exit(False);
      if not ToLength(O, Len) then
        Exit(False);
      if Length(AArgs) > 0 then
      begin
        if (Len + Length(AArgs) > 9007199254740991) then
          Exit(Self.FailWithError('TypeError',
            'Array.prototype.unshift: new length exceeds 2**53 - 1'));
        for I := Len downto 1 do
        begin
          if O.Has(IntToStr(I - 1)) then
          begin
            if not GetElem(O, I - 1, V) then
              Exit(False); // getter threw: propagate the pending throw
            O.SetProperty(IntToStr(I + Length(AArgs) - 1), V);
          end
          else
            O.Delete(IntToStr(I + Length(AArgs) - 1));
        end;
        for I := 0 to High(AArgs) do
          O.SetProperty(IntToStr(I), AArgs[I]);
      end;
      SetLengthProp(O, Len + Length(AArgs));
      AResult := TGpJsValue.MakeNumber(Len + Length(AArgs));
      Result := True;
    end, 1);
  DefMethod(AP, 'join',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      O: IGpJsObject;
      Len, I: Int64;
      Sep, S, ElemStr: string;
      V: TGpJsValue;
    begin
      AResult := TGpJsValue.MakeUndefined;
      if not ArrayReceiver(Self, AThis, O) then
        Exit(False);
      if not ToLength(O, Len) then
        Exit(False);
      Sep := ',';
      if (Length(AArgs) > 0) and (not ArgAt(AArgs, 0).IsUndefined) then
        if not JsToString(ArgAt(AArgs, 0), Sep) then
          Exit(False);
      S := '';
      for I := 0 to Len - 1 do
      begin
        if I > 0 then
          S := S + Sep;
        GetElem(O, I, V);
        if V.IsNullish then
          Continue;
        if not JsToString(V, ElemStr) then
          Exit(False);
        S := S + ElemStr;
      end;
      AResult := TGpJsValue.MakeString(S);
      Result := True;
    end, 1);
  DefMethod(AP, 'toString',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      JoinVal: TGpJsValue;
      O: IGpJsObject;
    begin
      AResult := TGpJsValue.MakeUndefined;
      if not ArrayReceiver(Self, AThis, O) then
        Exit(False);
      if not O.TryGet('join', JoinVal) then
        Exit(False);
      var F: TGpJsFunction;
      if not TryAsFunc(JoinVal, F) then
        Exit(False);
      Result := TGpJsEvaluator.CallFunction(F, AThis, nil, AResult);
      if Result and not AResult.IsString then
      begin
        var S: string;
        Result := JsToString(AResult, S);
        if Result then
          AResult := TGpJsValue.MakeString(S);
      end;
    end, 0);
  DefMethod(AP, 'slice',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      O: IGpJsObject;
      Len, I, Start, Finish: Int64;
      D: Double;
      Items: TArray<TGpJsValue>;
      V: TGpJsValue;
    begin
      AResult := TGpJsValue.MakeUndefined;
      if not ArrayReceiver(Self, AThis, O) then
        Exit(False);
      if not ToLength(O, Len) then
        Exit(False);
      Start := 0;
      Finish := Len;
      if (Length(AArgs) > 0) and (not ArgAt(AArgs, 0).IsUndefined) then
      begin
        if not ToIntegerOrInf(AArgs[0], D) then
          Exit(False);
        if not IsNan(D) then
        begin
          if D < 0 then
            Start := ClampInt64(Len + D, 0, Len)
          else
            Start := ClampInt64(D, 0, Len);
        end;
      end;
      if (Length(AArgs) > 1) and (not ArgAt(AArgs, 1).IsUndefined) then
      begin
        if not ToIntegerOrInf(AArgs[1], D) then
          Exit(False);
        if not IsNan(D) then
        begin
          if D < 0 then
            Finish := ClampInt64(Len + D, 0, Len)
          else
            Finish := ClampInt64(D, 0, Len);
        end;
      end;
      Items := nil;
      if Finish > Start then
      begin
        SetLength(Items, Finish - Start);
        for I := Start to Finish - 1 do
        begin
          GetElem(O, I, V);
          Items[I - Start] := V;
        end;
      end;
      if not SpeciesArrayResult(Self, O, Items, AResult) then
      Exit(False);
      Result := True;
    end, 2);
  DefMethod(AP, 'concat',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      O: IGpJsObject;
      Items: TArray<TGpJsValue>;
      ArgVal, V: TGpJsValue;
      Len, I, Count: Int64;
      SrcObj: IGpJsObject;
    begin
      AResult := TGpJsValue.MakeUndefined;
      if not ArrayReceiver(Self, AThis, O) then
        Exit(False);
      Items := nil;
      Count := 0;
      // this first, then each argument (spread when array-like
      // with the ArrayConcatSpreadable rules staged to brand).
      var All: TArray<TGpJsValue>;
      SetLength(All, Length(AArgs) + 1);
      All[0] := AThis;
      for I := 0 to High(AArgs) do
        All[I + 1] := AArgs[I];
      var AllIdx := 0;
      for ArgVal in All do
      begin
        var IsThisArg := AllIdx = 0;
        Inc(AllIdx);
        var Spread := False;
        if TryAsObj(ArgVal, SrcObj) then
        begin
          var FlagVal: TGpJsValue;
          if SrcObj.TryGetByKey(GpJsWellKnownSymbol('isConcatSpreadable'), FlagVal) and
            (not FlagVal.IsUndefined) then
            Spread := FlagVal.ToBoolean
          else
            Spread := SrcObj.IsArrayBrand;
        end;
        if Spread then
        begin
          if not ToLength(SrcObj, Len) then
            Exit(False);
          for I := 0 to Len - 1 do
          begin
            GetElem(SrcObj, I, V);
            SetLength(Items, Count + 1);
            Items[Count] := V;
            Inc(Count);
          end;
        end
        else
        begin
          SetLength(Items, Count + 1);
          // `this` when primitive appends its boxed wrapper form.
          if IsThisArg then
          begin
            var Ov: TGpJsValue;
            ToObjectVal(Self, ArgVal, Ov);
            // A primitive this is not spreadable: append boxed.
            if Ov.IsObject and TryAsObj(Ov, SrcObj) and
              (not ArgVal.IsObject) then
              Items[Count] := Ov
            else
              Items[Count] := ArgVal;
          end
          else
            Items[Count] := ArgVal;
          Inc(Count);
        end;
      end;
      if not SpeciesArrayResult(Self, O, Items, AResult) then
      Exit(False);
      Result := True;
    end, 1);
  DefMethod(AP, 'indexOf',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      O: IGpJsObject;
      Len, I, FromI: Int64;
      D: Double;
      V: TGpJsValue;
      Search: TGpJsValue;
    begin
      AResult := TGpJsValue.MakeNumber(-1);
      if not ArrayReceiver(Self, AThis, O) then
        Exit(False);
      if not ToLength(O, Len) then
        Exit(False);
      Search := ArgAt(AArgs, 0);
      FromI := 0;
      if (Length(AArgs) > 1) and (not ArgAt(AArgs, 1).IsUndefined) then
      begin
        if not ToIntegerOrInf(AArgs[1], D) then
          Exit(False);
        if IsNan(D) then
          FromI := 0
        else if D >= 0 then
          FromI := ClampInt64(D, 0, Len)
        else
          FromI := ClampInt64(Len + D, 0, Len);
      end;
      for I := FromI to Len - 1 do
      begin
        GetElem(O, I, V);
        if StrictEqual(V, Search) then
        begin
          AResult := TGpJsValue.MakeNumber(I);
          Break;
        end;
      end;
      Result := True;
    end, 1);
  DefMethod(AP, 'lastIndexOf',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      O: IGpJsObject;
      Len, I, FromI: Int64;
      D: Double;
      V: TGpJsValue;
      Search: TGpJsValue;
    begin
      AResult := TGpJsValue.MakeNumber(-1);
      if not ArrayReceiver(Self, AThis, O) then
        Exit(False);
      if not ToLength(O, Len) then
        Exit(False);
      Search := ArgAt(AArgs, 0);
      FromI := Len - 1;
      if (Length(AArgs) > 1) and (not ArgAt(AArgs, 1).IsUndefined) then
      begin
        if not ToIntegerOrInf(AArgs[1], D) then
          Exit(False);
        if IsNan(D) then
          FromI := Len - 1
        else if D >= 0 then
          FromI := ClampInt64(D, 0, Len - 1)
        else
          FromI := ClampInt64(Len + D, -1, Len - 1);
      end;
      for I := FromI downto 0 do
      begin
        if I < 0 then
          Break;
        GetElem(O, I, V);
        if StrictEqual(V, Search) then
        begin
          AResult := TGpJsValue.MakeNumber(I);
          Break;
        end;
      end;
      Result := True;
    end, 1);
  DefMethod(AP, 'includes',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      O: IGpJsObject;
      Len, I, FromI: Int64;
      D: Double;
      V: TGpJsValue;
      Search: TGpJsValue;
    begin
      AResult := TGpJsValue.MakeBoolean(False);
      if not ArrayReceiver(Self, AThis, O) then
        Exit(False);
      if not ToLength(O, Len) then
        Exit(False);
      Search := ArgAt(AArgs, 0);
      FromI := 0;
      if (Length(AArgs) > 1) and (not ArgAt(AArgs, 1).IsUndefined) then
      begin
        if not ToIntegerOrInf(AArgs[1], D) then
          Exit(False);
        if IsNan(D) then
          FromI := 0
        else if D >= 0 then
          FromI := ClampInt64(D, 0, Len)
        else
          FromI := ClampInt64(Len + D, 0, Len);
      end;
      for I := FromI to Len - 1 do
      begin
        GetElem(O, I, V);
        if SameValueZero(V, Search) then
        begin
          AResult := TGpJsValue.MakeBoolean(True);
          Break;
        end;
      end;
      Result := True;
    end, 1);
  DefMethod(AP, 'forEach',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      O: IGpJsObject;
      Len, I: Int64;
      Fn: TGpJsFunction;
      V, R: TGpJsValue;
      ThisArg: TGpJsValue;
    begin
      AResult := TGpJsValue.MakeUndefined;
      if not ArrayReceiver(Self, AThis, O) then
        Exit(False);
      if not TryAsFunc(ArgAt(AArgs, 0), Fn) then
        Exit(False);
      if not ToLength(O, Len) then
        Exit(False);
      ThisArg := ArgAt(AArgs, 1);
      for I := 0 to Len - 1 do
      begin
        GetElem(O, I, V);
        if not TGpJsEvaluator.CallFunction(Fn, ThisArg,
          TArray<TGpJsValue>.Create(V, TGpJsValue.MakeNumber(I), AThis), R) then
          Exit(False);
      end;
      Result := True;
    end, 1);
  DefMethod(AP, 'map',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      O, Mapped: IGpJsObject;
      Len, I: Int64;
      Fn: TGpJsFunction;
      V, R: TGpJsValue;
      ThisArg: TGpJsValue;
      Key: string;
    begin
      AResult := TGpJsValue.MakeUndefined;
      if not ArrayReceiver(Self, AThis, O) then
        Exit(False);
      if not TryAsFunc(ArgAt(AArgs, 0), Fn) then
        Exit(False);
      if not ToLength(O, Len) then
        Exit(False);
      if not CreateSpeciesArray(Self, O, Len, Mapped) then
        Exit(False);
      ThisArg := ArgAt(AArgs, 1);
      var Heap := GpJsCurrentGCHeap;
      for I := 0 to Len - 1 do
      begin
        if (Heap <> nil) and Heap.ExecutionExpired then
          Exit(False);
        Key := IntToStr(I);
        var Present := O.Has(Key);
        if GpJsHasPendingThrow then
          Exit(False);
        if not Present then
          Continue;
        if not GetElem(O, I, V) then
          Exit(False);
        if not TGpJsEvaluator.CallFunction(Fn, ThisArg,
          TArray<TGpJsValue>.Create(V, TGpJsValue.MakeNumber(I), AThis), R) then
          Exit(False);
        if not Mapped.DefineOwnProperty(Key, R, True, True, True) then
          Exit(False);
      end;
      AResult := TGpJsValue.MakeObject(Mapped);
      Result := True;
    end, 1);
  DefMethod(AP, 'filter',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      O: IGpJsObject;
      Len, I: Int64;
      Fn: TGpJsFunction;
      V, R: TGpJsValue;
      ThisArg: TGpJsValue;
      Items: TArray<TGpJsValue>;
    begin
      AResult := TGpJsValue.MakeUndefined;
      if not ArrayReceiver(Self, AThis, O) then
        Exit(False);
      if not TryAsFunc(ArgAt(AArgs, 0), Fn) then
        Exit(False);
      if not ToLength(O, Len) then
        Exit(False);
      ThisArg := ArgAt(AArgs, 1);
      Items := nil;
      for I := 0 to Len - 1 do
      begin
        GetElem(O, I, V);
        if not TGpJsEvaluator.CallFunction(Fn, ThisArg,
          TArray<TGpJsValue>.Create(V, TGpJsValue.MakeNumber(I), AThis), R) then
          Exit(False);
        if R.ToBoolean then
        begin
          SetLength(Items, Length(Items) + 1);
          Items[High(Items)] := V;
        end;
      end;
      if not SpeciesArrayResult(Self, O, Items, AResult) then
      Exit(False);
      Result := True;
    end, 1);
  DefMethod(AP, 'some',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      O: IGpJsObject;
      Len, I: Int64;
      Fn: TGpJsFunction;
      V, R: TGpJsValue;
      ThisArg: TGpJsValue;
    begin
      AResult := TGpJsValue.MakeBoolean(False);
      if not ArrayReceiver(Self, AThis, O) then
        Exit(False);
      if not TryAsFunc(ArgAt(AArgs, 0), Fn) then
        Exit(False);
      if not ToLength(O, Len) then
        Exit(False);
      ThisArg := ArgAt(AArgs, 1);
      for I := 0 to Len - 1 do
      begin
        GetElem(O, I, V);
        if not TGpJsEvaluator.CallFunction(Fn, ThisArg,
          TArray<TGpJsValue>.Create(V, TGpJsValue.MakeNumber(I), AThis), R) then
          Exit(False);
        if R.ToBoolean then
        begin
          AResult := TGpJsValue.MakeBoolean(True);
          Break;
        end;
      end;
      Result := True;
    end, 1);
  DefMethod(AP, 'every',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      O: IGpJsObject;
      Len, I: Int64;
      Fn: TGpJsFunction;
      V, R: TGpJsValue;
      ThisArg: TGpJsValue;
    begin
      AResult := TGpJsValue.MakeBoolean(True);
      if not ArrayReceiver(Self, AThis, O) then
        Exit(False);
      if not TryAsFunc(ArgAt(AArgs, 0), Fn) then
        Exit(False);
      if not ToLength(O, Len) then
        Exit(False);
      ThisArg := ArgAt(AArgs, 1);
      for I := 0 to Len - 1 do
      begin
        GetElem(O, I, V);
        if not TGpJsEvaluator.CallFunction(Fn, ThisArg,
          TArray<TGpJsValue>.Create(V, TGpJsValue.MakeNumber(I), AThis), R) then
          Exit(False);
        if not R.ToBoolean then
        begin
          AResult := TGpJsValue.MakeBoolean(False);
          Break;
        end;
      end;
      Result := True;
    end, 1);
  DefMethod(AP, 'find',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      O: IGpJsObject;
      Len, I: Int64;
      Fn: TGpJsFunction;
      V, R: TGpJsValue;
      ThisArg: TGpJsValue;
    begin
      AResult := TGpJsValue.MakeUndefined;
      if not ArrayReceiver(Self, AThis, O) then
        Exit(False);
      if not TryAsFunc(ArgAt(AArgs, 0), Fn) then
        Exit(False);
      if not ToLength(O, Len) then
        Exit(False);
      ThisArg := ArgAt(AArgs, 1);
      for I := 0 to Len - 1 do
      begin
        GetElem(O, I, V);
        if not TGpJsEvaluator.CallFunction(Fn, ThisArg,
          TArray<TGpJsValue>.Create(V, TGpJsValue.MakeNumber(I), AThis), R) then
          Exit(False);
        if R.ToBoolean then
        begin
          AResult := V;
          Break;
        end;
      end;
      Result := True;
    end, 1);
  DefMethod(AP, 'findIndex',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      O: IGpJsObject;
      Len, I: Int64;
      Fn: TGpJsFunction;
      V, R: TGpJsValue;
      ThisArg: TGpJsValue;
    begin
      AResult := TGpJsValue.MakeNumber(-1);
      if not ArrayReceiver(Self, AThis, O) then
        Exit(False);
      if not TryAsFunc(ArgAt(AArgs, 0), Fn) then
        Exit(False);
      if not ToLength(O, Len) then
        Exit(False);
      ThisArg := ArgAt(AArgs, 1);
      for I := 0 to Len - 1 do
      begin
        GetElem(O, I, V);
        if not TGpJsEvaluator.CallFunction(Fn, ThisArg,
          TArray<TGpJsValue>.Create(V, TGpJsValue.MakeNumber(I), AThis), R) then
          Exit(False);
        if R.ToBoolean then
        begin
          AResult := TGpJsValue.MakeNumber(I);
          Break;
        end;
      end;
      Result := True;
    end, 1);
  DefMethod(AP, 'findLast',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      O: IGpJsObject;
      Len, I: Int64;
      Fn: TGpJsFunction;
      V, R: TGpJsValue;
      ThisArg: TGpJsValue;
    begin
      AResult := TGpJsValue.MakeUndefined;
      if not ArrayReceiver(Self, AThis, O) then
        Exit(False);
      if not ToLength(O, Len) then
        Exit(False);
      if not TryAsFunc(ArgAt(AArgs, 0), Fn) then
        Exit(GpJsTypeError('Array.findLast predicate is not callable'));
      ThisArg := ArgAt(AArgs, 1);
      for I := Len - 1 downto 0 do
      begin
        if not GetElem(O, I, V) and GpJsHasPendingThrow then
          Exit(False);
        if not TGpJsEvaluator.CallFunction(Fn, ThisArg,
          TArray<TGpJsValue>.Create(V, TGpJsValue.MakeNumber(I), AThis), R) then
          Exit(False);
        if R.ToBoolean then
        begin
          AResult := V;
          Break;
        end;
      end;
      Result := True;
    end, 1);
  DefMethod(AP, 'findLastIndex',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      O: IGpJsObject;
      Len, I: Int64;
      Fn: TGpJsFunction;
      V, R: TGpJsValue;
      ThisArg: TGpJsValue;
    begin
      AResult := TGpJsValue.MakeNumber(-1);
      if not ArrayReceiver(Self, AThis, O) then
        Exit(False);
      if not ToLength(O, Len) then
        Exit(False);
      if not TryAsFunc(ArgAt(AArgs, 0), Fn) then
        Exit(GpJsTypeError('Array.findLastIndex predicate is not callable'));
      ThisArg := ArgAt(AArgs, 1);
      for I := Len - 1 downto 0 do
      begin
        if not GetElem(O, I, V) and GpJsHasPendingThrow then
          Exit(False);
        if not TGpJsEvaluator.CallFunction(Fn, ThisArg,
          TArray<TGpJsValue>.Create(V, TGpJsValue.MakeNumber(I), AThis), R) then
          Exit(False);
        if R.ToBoolean then
        begin
          AResult := TGpJsValue.MakeNumber(I);
          Break;
        end;
      end;
      Result := True;
    end, 1);
  DefMethod(AP, 'reduce',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    begin
      Result := ArrayReduce(Self, AThis, AArgs, False, AResult);
    end, 1);
  DefMethod(AP, 'reduceRight',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    begin
      Result := ArrayReduce(Self, AThis, AArgs, True, AResult);
    end, 1);
  DefMethod(AP, 'fill',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      O: IGpJsObject;
      Len, I, Start, Finish: Int64;
      D: Double;
      FillVal: TGpJsValue;
    begin
      AResult := TGpJsValue.MakeUndefined;
      if not ArrayReceiver(Self, AThis, O) then
        Exit(False);
      if not ToLength(O, Len) then
        Exit(False);
      FillVal := ArgAt(AArgs, 0);
      Start := 0;
      Finish := Len;
      if (Length(AArgs) > 1) and (not ArgAt(AArgs, 1).IsUndefined) then
      begin
        if not ToIntegerOrInf(AArgs[1], D) then
          Exit(False);
        if not IsNan(D) then
        begin
          if D < 0 then
            Start := Max(0, Len + Trunc(D))
          else
            Start := Min(Len, Trunc(D));
        end;
      end;
      if (Length(AArgs) > 2) and (not ArgAt(AArgs, 2).IsUndefined) then
      begin
        if not ToIntegerOrInf(AArgs[2], D) then
          Exit(False);
        if not IsNan(D) then
        begin
          if D < 0 then
            Finish := Max(0, Len + Trunc(D))
          else
            Finish := Min(Len, Trunc(D));
        end;
      end;
      var Heap := GpJsCurrentGCHeap;
      for I := Start to Finish - 1 do
      begin
        if (Heap <> nil) and Heap.ExecutionExpired then
          Exit(False);
        if not O.SetProperty(IntToStr(I), FillVal) then
          Exit(False);
      end;
      AResult := AThis;
      Result := True;
    end, 1);
  DefMethod(AP, 'splice',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      O: IGpJsObject;
      Len, I, Start, DeleteCount, InsertCount: Int64;
      D: Double;
      Deleted: TArray<TGpJsValue>;
      V: TGpJsValue;
    begin
      AResult := TGpJsValue.MakeUndefined;
      if not ArrayReceiver(Self, AThis, O) then
        Exit(False);
      if not ToLength(O, Len) then
        Exit(False);
      Start := 0;
      InsertCount := 0;
      if Length(AArgs) > 0 then
      begin
        if not ToIntegerOrInf(AArgs[0], D) then
          Exit(False);
        if IsNan(D) then
          Start := 0
        else if D < 0 then
          Start := ClampInt64(Len + D, 0, Len)
        else
          Start := ClampInt64(D, 0, Len);
      end;
      if Length(AArgs) = 0 then
        DeleteCount := 0
      else if Length(AArgs) = 1 then
        DeleteCount := Len - Start
      else
      begin
        if not ToIntegerOrInf(ArgAt(AArgs, 1), D) then
          Exit(False);
        if IsNan(D) then
          DeleteCount := 0
        else
          DeleteCount := ClampInt64(D, 0, Len - Start);
        InsertCount := Length(AArgs) - 2;
      end;
      if Len - DeleteCount + InsertCount > 9007199254740991 then
        Exit(Self.FailWithError('TypeError',
          'Array.prototype.splice: new length exceeds 2**53 - 1'));
      Deleted := nil;
      if DeleteCount > 0 then
      begin
        SetLength(Deleted, DeleteCount);
        for I := 0 to DeleteCount - 1 do
        begin
          GetElem(O, Start + I, V);
          Deleted[I] := V;
        end;
      end;
      // Shift tail left/right.
      var TailStart := Start + DeleteCount;
      var TailLen := Len - TailStart;
      var K: Int64;
      if InsertCount < DeleteCount then
      begin
        for K := 0 to TailLen - 1 do
        begin
          GetElem(O, TailStart + K, V);
          O.SetProperty(IntToStr(Start + InsertCount + K), V);
        end;
        for K := Len - 1 downto Len - (DeleteCount - InsertCount) do
          O.Delete(IntToStr(K));
      end
      else if InsertCount > DeleteCount then
      begin
        for K := TailLen - 1 downto 0 do
        begin
          GetElem(O, TailStart + K, V);
          O.SetProperty(IntToStr(Start + InsertCount + K), V);
        end;
      end;
      for K := 0 to InsertCount - 1 do
        O.SetProperty(IntToStr(Start + K), AArgs[2 + K]);
      SetLengthProp(O, Len - DeleteCount + InsertCount);
      if not SpeciesArrayResult(Self, O, Deleted, AResult) then
      Exit(False);
      Result := True;
    end, 2);
  DefMethod(AP, 'copyWithin',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      O: IGpJsObject;
      Len, From, ToPos, Finish, Count, Step: Int64;
      D: Double;
      V: TGpJsValue;
      FromKey, ToKey: string;
    begin
      AResult := TGpJsValue.MakeUndefined;
      if not ArrayReceiver(Self, AThis, O) then
        Exit(False);
      if not ToLength(O, Len) then
        Exit(False);
      ToPos := 0;
      From := 0;
      Finish := Len;
      if (Length(AArgs) > 0) and (not ArgAt(AArgs, 0).IsUndefined) then
      begin
        if not ToIntegerOrInf(AArgs[0], D) then
          Exit(False);
        if not IsNan(D) then
        begin
          if D < 0 then
            ToPos := Len + ClampInt64(D, -Len, 0)
          else
            ToPos := ClampInt64(D, 0, Len);
        end;
      end;
      if (Length(AArgs) > 1) and (not ArgAt(AArgs, 1).IsUndefined) then
      begin
        if not ToIntegerOrInf(AArgs[1], D) then
          Exit(False);
        if not IsNan(D) then
        begin
          if D < 0 then
            From := Len + ClampInt64(D, -Len, 0)
          else
            From := ClampInt64(D, 0, Len);
        end;
      end;
      if (Length(AArgs) > 2) and (not ArgAt(AArgs, 2).IsUndefined) then
      begin
        if not ToIntegerOrInf(AArgs[2], D) then
          Exit(False);
        if not IsNan(D) then
        begin
          if D < 0 then
            Finish := Len + ClampInt64(D, -Len, 0)
          else
            Finish := ClampInt64(D, 0, Len);
        end;
      end;
      Count := Min(Len - ToPos, Finish - From);
      Step := 1;
      if (From < ToPos) and (ToPos < From + Count) then
      begin
        Step := -1;
        From := From + Count - 1;
        ToPos := ToPos + Count - 1;
      end;
      var Heap := GpJsCurrentGCHeap;
      while Count > 0 do
      begin
        if (Heap <> nil) and Heap.ExecutionExpired then
          Exit(False);
        FromKey := IntToStr(From);
        ToKey := IntToStr(ToPos);
        var Present := O.Has(FromKey);
        if GpJsHasPendingThrow then
          Exit(False);
        if Present then
        begin
          if not GetElem(O, From, V) or not O.SetProperty(ToKey, V) then
            Exit(False);
        end
        else if not O.DeleteProperty(TGpJsValue.MakeString(ToKey)) then
          Exit(False);
        Inc(From, Step);
        Inc(ToPos, Step);
        Dec(Count);
      end;
      AResult := AThis;
      Result := True;
    end, 2);
  DefMethod(AP, 'at',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      O: IGpJsObject;
      Len, Idx: Int64;
      D: Double;
      V: TGpJsValue;
    begin
      AResult := TGpJsValue.MakeUndefined;
      if not ArrayReceiver(Self, AThis, O) then
        Exit(False);
      if not ToLength(O, Len) then
        Exit(False);
      if not ToIntegerOrInf(ArgAt(AArgs, 0), D) then
        Exit(False);
      if IsNan(D) then
        Idx := 0
      else if D >= 0 then
        Idx := Trunc(D)
      else
        Idx := Len + Trunc(D);
      if (Idx >= 0) and (Idx < Len) then
      begin
        GetElem(O, Idx, V);
        AResult := V;
      end;
      Result := True;
    end, 1);
  DefineArrayIterator('keys', aikKeys);
  DefineArrayIterator('values', aikValues);
  DefineArrayIterator('entries', aikEntries);
  var ValuesMethod: TGpJsValue;
  AP.TryGet('values', ValuesMethod);
  AP.DefineOwnByKey(GpJsWellKnownSymbol('iterator'), ValuesMethod, True, False, True);
  DefMethod(AP, 'flat',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      O: IGpJsObject;
      Len, I, Depth, DUsed: Int64;
      D: Double;
      Items: TArray<TGpJsValue>;
      V: TGpJsValue;
      InnerObj: IGpJsObject;
      InnerLen, J: Int64;
    begin
      AResult := TGpJsValue.MakeUndefined;
      if not ArrayReceiver(Self, AThis, O) then
        Exit(False);
      if not ToLength(O, Len) then
        Exit(False);
      Depth := 1;
      if (Length(AArgs) > 0) and (not ArgAt(AArgs, 0).IsUndefined) then
      begin
        if not ToIntegerOrInf(AArgs[0], D) then
          Exit(False);
        if IsNan(D) then
          Depth := 0
        else
          Depth := Trunc(D);
      end;
      Items := nil;
      DUsed := Depth;
      // One flattening pass repeated Depth times via recursion
      // would be cleaner; staged: repeated passes.
      var Current: IGpJsObject;
      Current := O;
      var Pass: Int64;
      var CurLen: Int64;
      for Pass := 0 to DUsed - 1 do
      begin
        if not ToLength(Current, CurLen) then
          Exit(False);
        var NextItems: TArray<TGpJsValue>;
        NextItems := nil;
        for I := 0 to CurLen - 1 do
        begin
          GetElem(Current, I, V);
          if TryAsObj(V, InnerObj) and InnerObj.IsArrayBrand then
          begin
            if not ToLength(InnerObj, InnerLen) then
              Exit(False);
            for J := 0 to InnerLen - 1 do
            begin
              SetLength(NextItems, Length(NextItems) + 1);
              GetElem(InnerObj, J, NextItems[High(NextItems)]);
            end;
          end
          else
          begin
            SetLength(NextItems, Length(NextItems) + 1);
            NextItems[High(NextItems)] := V;
          end;
        end;
        if Pass < DUsed - 1 then
        begin
          Current := NewPlainObject(Self.FArrayProto);
          Current.SetArrayBrand(True);
          for I := 0 to High(NextItems) do
            Current.SetProperty(IntToStr(I), NextItems[I]);
          Current.DefineOwnProperty('length',
            TGpJsValue.MakeNumber(Length(NextItems)), True, False, False);
          Items := NextItems;
        end
        else
          Items := NextItems;
        if Pass = DUsed - 1 then
          Break;
      end;
      if Depth <= 0 then
      begin
        Items := nil;
        for I := 0 to Len - 1 do
        begin
          GetElem(O, I, V);
          SetLength(Items, Length(Items) + 1);
          Items[High(Items)] := V;
        end;
      end;
      if not SpeciesArrayResult(Self, O, Items, AResult) then
      Exit(False);
      Result := True;
    end, 0);
  DefMethod(AP, 'sort',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      O: IGpJsObject;
      Len, I, J, PresentCount, UndefCount: Int64;
      Fn: TGpJsFunction;
      HasFn: Boolean;
      Items: TArray<TGpJsValue>;
      V, Ra, Rb, CmpRes: TGpJsValue;
      Sa, Sb: string;
      CmpNum: Double;
      SwapTmp: TGpJsValue;
      Less: Boolean;
    begin
      AResult := TGpJsValue.MakeUndefined;
      if not ArrayReceiver(Self, AThis, O) then
        Exit(False);
      if not ToLength(O, Len) then
        Exit(False);
      if Len > 10000 then
        Exit(False); // staged resource guard (insertion sort)
      HasFn := (Length(AArgs) > 0) and (not ArgAt(AArgs, 0).IsUndefined);
      Fn := nil;
      if HasFn and (not TryAsFunc(ArgAt(AArgs, 0), Fn)) then
        Exit(False);
      Items := nil;
      PresentCount := 0;
      UndefCount := 0;
      for I := 0 to Len - 1 do
      begin
        if O.Has(IntToStr(I)) then
        begin
          GetElem(O, I, V);
          SetLength(Items, PresentCount + 1);
          Items[PresentCount] := V;
          Inc(PresentCount);
          if V.IsUndefined then
            Inc(UndefCount);
        end;
      end;
      // Stable insertion sort over the defined prefix (undefined
      // values are moved to the end of the present run first).
      var DefinedCount := PresentCount - UndefCount;
      var Sorted: TArray<TGpJsValue>;
      SetLength(Sorted, DefinedCount);
      var Di := 0;
      for I := 0 to PresentCount - 1 do
        if not Items[I].IsUndefined then
        begin
          Sorted[Di] := Items[I];
          Inc(Di);
        end;
      for I := 1 to DefinedCount - 1 do
      begin
        SwapTmp := Sorted[I];
        J := I - 1;
        while J >= 0 do
        begin
          Ra := Sorted[J];
          Rb := SwapTmp;
          if HasFn then
          begin
            if not TGpJsEvaluator.CallFunction(Fn, TGpJsValue.MakeUndefined,
              TArray<TGpJsValue>.Create(Ra, Rb), CmpRes) then
              Exit(False);
            if not JsToNumber(CmpRes, CmpNum) then
              Exit(False);
            if IsNan(CmpNum) then
              CmpNum := 0;
            Less := CmpNum > 0;
          end
          else
          begin
            if not JsToString(Ra, Sa) then
              Exit(False);
            if not JsToString(Rb, Sb) then
              Exit(False);
            Less := Sa > Sb;
          end;
          if not Less then
            Break;
          Sorted[J + 1] := Sorted[J];
          Dec(J);
        end;
        Sorted[J + 1] := SwapTmp;
      end;
      for I := 0 to DefinedCount - 1 do
        O.SetProperty(IntToStr(I), Sorted[I]);
      for I := 0 to UndefCount - 1 do
        O.SetProperty(IntToStr(DefinedCount + I),
          TGpJsValue.MakeUndefined);
      for I := DefinedCount + UndefCount to Len - 1 do
        O.Delete(IntToStr(I));
      AResult := AThis;
      Result := True;
    end, 1);
  // Array.prototype[Symbol.unscopables] data object.
  var Unscop: IGpJsObject;
  Unscop := NewPlainObject(FObjectProto);
  for I := 0 to High(UNSCOP_NAMES) do
    Unscop.DefineOwnProperty(UNSCOP_NAMES[I], TGpJsValue.MakeBoolean(True),
      True, False, True);
  AP.DefineOwnByKey(GpJsWellKnownSymbol('unscopables'),
    TGpJsValue.MakeObject(Unscop), True, False, True);
  AP.DefineOwnByKey(GpJsWellKnownSymbol('toStringTag'),
    TGpJsValue.MakeString('Array'), True, False, True);
end;

// ---- JSON (44.f) ----

function JsonHexVal(const Cp: Integer): Integer;
begin
  if (Cp >= Ord('0')) and (Cp <= Ord('9')) then
    Exit(Cp - Ord('0'));
  if (Cp >= Ord('a')) and (Cp <= Ord('f')) then
    Exit(Cp - Ord('a') + 10);
  if (Cp >= Ord('A')) and (Cp <= Ord('F')) then
    Exit(Cp - Ord('A') + 10);
  Result := -1;
end;

type
  TJsJsonParseNode = class
    Original: TGpJsValue;
    Source: string;
    Children: TDictionary<string, TJsJsonParseNode>;
    destructor Destroy; override;
    procedure AddChild(const AKey: string; const AChild: TJsJsonParseNode);
  end;

  TJsRawJsonData = class(TGpJsInternalData)
    Text: string;
  end;

  TJsJsonParser = class
  private
    B: TGpJsBuiltins;
    S: string;
    P: Integer;
    Failed: Boolean;
    Nodes: TObjectList<TJsJsonParseNode>;
    procedure SkipWs;
    function ParseValue(out ANode: TJsJsonParseNode): TGpJsValue;
    function ReadValue(const ANode: TJsJsonParseNode): TGpJsValue;
    function ParseString: string;
    function ParseNumber: Double;
    function ParseLiteral(const ALit: string): Boolean;
  public
    Root: TJsJsonParseNode;
    constructor Create(const ABuiltins: TGpJsBuiltins;
      const AText: string; const ATrackSource: Boolean = False);
    destructor Destroy; override;
    function Parse(out AValue: TGpJsValue): Boolean;
  end;

destructor TJsJsonParseNode.Destroy;
begin
  Children.Free;
  inherited;
end;

procedure TJsJsonParseNode.AddChild(const AKey: string; const AChild: TJsJsonParseNode);
begin
  if Children = nil then
    Children := TDictionary<string, TJsJsonParseNode>.Create;
  Children.AddOrSetValue(AKey, AChild);
end;

constructor TJsJsonParser.Create(const ABuiltins: TGpJsBuiltins;
  const AText: string; const ATrackSource: Boolean);
begin
  inherited Create;
  B := ABuiltins;
  S := AText;
  P := 1;
  Failed := False;
  if ATrackSource then
    Nodes := TObjectList<TJsJsonParseNode>.Create;
end;

destructor TJsJsonParser.Destroy;
begin
  Nodes.Free;
  inherited;
end;

procedure TJsJsonParser.SkipWs;
begin
  while (P <= Length(S)) and CharInSet(S[P], [' ', #9, #10, #13]) do
    Inc(P);
end;

function TJsJsonParser.ParseLiteral(const ALit: string): Boolean;
begin
  Result := Copy(S, P, Length(ALit)) = ALit;
  if Result then
    Inc(P, Length(ALit))
  else
    Failed := True;
end;

function TJsJsonParser.ParseString: string;
var
  C: Char;
  Code: Integer;
  HexD: Integer;
begin
  Result := '';
  if (P > Length(S)) or (S[P] <> '"') then
  begin
    Failed := True;
    Exit;
  end;
  Inc(P);
  while P <= Length(S) do
  begin
    C := S[P];
    Inc(P);
    if C = '"' then
      Exit;
    if Ord(C) < $20 then
    begin
      Failed := True;
      Exit;
    end;
    if C = '\' then
    begin
      if P > Length(S) then
      begin
        Failed := True;
        Exit;
      end;
      C := S[P];
      Inc(P);
      case C of
        '"': Result := Result + '"';
        '\': Result := Result + '\';
        '/': Result := Result + '/';
        'b': Result := Result + #8;
        'f': Result := Result + #12;
        'n': Result := Result + #10;
        'r': Result := Result + #13;
        't': Result := Result + #9;
        'u':
          begin
            Code := 0;
            var I: Integer;
            for I := 1 to 4 do
            begin
              if P > Length(S) then
              begin
                Failed := True;
                Exit;
              end;
              HexD := JsonHexVal(Ord(S[P]));
              Inc(P);
              if HexD < 0 then
              begin
                Failed := True;
                Exit;
              end;
              Code := Code * 16 + HexD;
            end;
            Result := Result + Char(Code);
          end;
      else
        Failed := True;
        Exit;
      end;
    end
    else
      Result := Result + C;
  end;
  Failed := True;
end;

function TJsJsonParser.ParseNumber: Double;
var
  Start: Integer;
  Tok: string;
begin
  Result := Double.NaN;
  Start := P;
  if (P <= Length(S)) and (S[P] = '-') then
    Inc(P);
  if (P > Length(S)) or not ((S[P] >= '0') and (S[P] <= '9')) then
  begin
    Failed := True;
    Exit;
  end;
  if S[P] = '0' then
    Inc(P)
  else
    while (P <= Length(S)) and (S[P] >= '0') and (S[P] <= '9') do
      Inc(P);
  if (P <= Length(S)) and (S[P] = '.') then
  begin
    Inc(P);
    if (P > Length(S)) or not ((S[P] >= '0') and (S[P] <= '9')) then
    begin
      Failed := True;
      Exit;
    end;
    while (P <= Length(S)) and (S[P] >= '0') and (S[P] <= '9') do
      Inc(P);
  end;
  if (P <= Length(S)) and ((S[P] = 'e') or (S[P] = 'E')) then
  begin
    Inc(P);
    if (P <= Length(S)) and ((S[P] = '+') or (S[P] = '-')) then
      Inc(P);
    if (P > Length(S)) or not ((S[P] >= '0') and (S[P] <= '9')) then
    begin
      Failed := True;
      Exit;
    end;
    while (P <= Length(S)) and (S[P] >= '0') and (S[P] <= '9') do
      Inc(P);
  end;
  Tok := Copy(S, Start, P - Start);
  Result := TGpJsValue.MakeString(Tok).ToNumber;
end;

function TJsJsonParser.ParseValue(out ANode: TJsJsonParseNode): TGpJsValue;
begin
  ANode := nil;
  SkipWs;
  if Nodes <> nil then
  begin
    ANode := TJsJsonParseNode.Create;
    Nodes.Add(ANode);
  end;
  var Start := P;
  Result := ReadValue(ANode);
  if (ANode <> nil) and not Failed then
  begin
    ANode.Original := Result;
    if not Result.IsObject then
      ANode.Source := Copy(S, Start, P - Start);
  end;
end;

function TJsJsonParser.ReadValue(const ANode: TJsJsonParseNode): TGpJsValue;
var
  C: Char;
  Obj: IGpJsObject;
  Key: string;
  Items: TArray<TGpJsValue>;
  V: TGpJsValue;
  ChildNode: TJsJsonParseNode;
begin
  Result := TGpJsValue.MakeUndefined;
  if Failed or (P > Length(S)) then
  begin
    Failed := True;
    Exit;
  end;
  C := S[P];
  case C of
    '{':
      begin
        Inc(P);
        Obj := NewPlainObject(B.ObjectPrototype);
        SkipWs;
        if (P <= Length(S)) and (S[P] = '}') then
        begin
          Inc(P);
          Exit(TGpJsValue.MakeObject(Obj));
        end;
        while True do
        begin
          SkipWs;
          Key := ParseString;
          if Failed then
            Exit;
          SkipWs;
          if (P > Length(S)) or (S[P] <> ':') then
          begin
            Failed := True;
            Exit;
          end;
          Inc(P);
          V := ParseValue(ChildNode);
          if Failed then
            Exit;
          if ANode <> nil then
            ANode.AddChild(Key, ChildNode);
          Obj.DefineOwnProperty(Key, V, True, True, True);
          SkipWs;
          if (P <= Length(S)) and (S[P] = ',') then
          begin
            Inc(P);
            Continue;
          end;
          if (P <= Length(S)) and (S[P] = '}') then
          begin
            Inc(P);
            Break;
          end;
          Failed := True;
          Exit;
        end;
        Result := TGpJsValue.MakeObject(Obj);
      end;
    '[':
      begin
        Inc(P);
        Items := nil;
        SkipWs;
        if (P <= Length(S)) and (S[P] = ']') then
        begin
          Inc(P);
          Exit(MakeArrayVal(B, Items));
        end;
        while True do
        begin
          V := ParseValue(ChildNode);
          if Failed then
            Exit;
          if ANode <> nil then
            ANode.AddChild(IntToStr(Length(Items)), ChildNode);
          SetLength(Items, Length(Items) + 1);
          Items[High(Items)] := V;
          SkipWs;
          if (P <= Length(S)) and (S[P] = ',') then
          begin
            Inc(P);
            Continue;
          end;
          if (P <= Length(S)) and (S[P] = ']') then
          begin
            Inc(P);
            Break;
          end;
          Failed := True;
          Exit;
        end;
        Result := MakeArrayVal(B, Items);
      end;
    '"':
      Result := TGpJsValue.MakeString(ParseString);
    't':
      if ParseLiteral('true') then
        Result := TGpJsValue.MakeBoolean(True);
    'f':
      if ParseLiteral('false') then
        Result := TGpJsValue.MakeBoolean(False);
    'n':
      if ParseLiteral('null') then
        Result := TGpJsValue.MakeNull;
    '-', '0'..'9':
      Result := TGpJsValue.MakeNumber(ParseNumber);
  else
    Failed := True;
  end;
end;

function TJsJsonParser.Parse(out AValue: TGpJsValue): Boolean;
begin
  AValue := ParseValue(Root);
  if not Failed then
  begin
    SkipWs;
    if P <= Length(S) then
      Failed := True;
  end;
  Result := not Failed;
end;

function JsonHexEscape(const Code: Integer): string;
const
  HexDigits: string = '0123456789abcdef';
begin
  Result := '\u' + HexDigits[((Code shr 12) and 15) + 1] +
    HexDigits[((Code shr 8) and 15) + 1] + HexDigits[((Code shr 4) and 15) + 1] +
    HexDigits[(Code and 15) + 1];
end;

function JsonQuote(const S: string): string;
var
  I: Integer;
  C: Char;
  Code: Integer;
begin
  Result := '"';
  I := 1;
  while I <= Length(S) do
  begin
    C := S[I];
    Code := Ord(C);
    if C = '"' then
      Result := Result + '\"'
    else if C = '\' then
      Result := Result + '\\'
    else if Code = 8 then
      Result := Result + '\b'
    else if Code = 12 then
      Result := Result + '\f'
    else if Code = 10 then
      Result := Result + '\n'
    else if Code = 13 then
      Result := Result + '\r'
    else if Code = 9 then
      Result := Result + '\t'
    else if Code < $20 then
      Result := Result + JsonHexEscape(Code)
    else if (Code >= $D800) and (Code <= $DBFF) then
    begin
      // Well-formed stringify: lone surrogates are escaped.
      var Paired := False;
      if I < Length(S) then
      begin
        var Lo := Ord(S[I + 1]);
        Paired := (Lo >= $DC00) and (Lo <= $DFFF);
      end;
      if Paired then
      begin
        Result := Result + C + S[I + 1];
        Inc(I, 2);
        Continue;
      end;
      Result := Result + JsonHexEscape(Code);
    end
    else if (Code >= $DC00) and (Code <= $DFFF) then
      Result := Result + JsonHexEscape(Code)
    else
      Result := Result + C;
    Inc(I);
  end;
  Result := Result + '"';
end;

// Wrapper-slot classification for JSON (the engine has no distinct
// exotic-object brand; wrappers are recognised by prototype chain +
// internal primitive value, as Object.prototype.toString does).
// AKKind: 0 = NumberData, 1 = StringData, 2 = BooleanData, 3 = BigIntData.
function JsonWrapperKind(const B: TGpJsBuiltins; const V: TGpJsValue;
  out AKKind: Integer): Boolean;
var
  Obj: IGpJsObject;
  Prim: TGpJsValue;
begin
  AKKind := -1;
  Result := TryAsObj(V, Obj) and Obj.TryGetInternalValue(Prim);
  if Result then
  begin
    if Prim.IsNumber and ProtoChainHasCtor(Obj, B.NumberPrototype, 'Number') then
      AKKind := 0
    else if Prim.IsString and ProtoChainHasCtor(Obj, B.StringPrototype, 'String') then
      AKKind := 1
    else if Prim.IsBoolean and ProtoChainHasCtor(Obj, B.BooleanPrototype, 'Boolean') then
      AKKind := 2
    else if Prim.IsBigInt and ProtoChainHasCtor(Obj, B.BigIntPrototype, 'BigInt') then
      AKKind := 3
    else
      Result := False;
  end;
end;

function JsonGapFromNumber(const N: Double): string;
var
  Count: Integer;
  I: Integer;
begin
  if IsNan(N) or (N <= 0) then
    Count := 0
  else if N >= 10 then
    Count := 10
  else
    Count := Trunc(N);
  Result := '';
  for I := 1 to Count do
    Result := Result + ' ';
end;

type
  TJsJsonStringifier = class
  private
    B: TGpJsBuiltins;
    ReplacerFn: TGpJsValue;
    HasReplacerFn: Boolean;
    ReplacerList: TArray<string>;
    HasList: Boolean;
    Gap: string;
    Stack: TArray<TGpJsValue>;
    function Serialize(const AKey, AHolder: TGpJsValue;
      const AIndent: string; out AOut: string;
      out AUndefined: Boolean): Boolean;
  public
    constructor Create(const ABuiltins: TGpJsBuiltins;
      const AReplacer: TGpJsValue; const AHasReplacerFn: Boolean;
      const AList: TArray<string>; const AHasList: Boolean;
      const AIndent: string);
    function Stringify(const AValue: TGpJsValue;
      out AResult: TGpJsValue): Boolean;
  end;

constructor TJsJsonStringifier.Create(const ABuiltins: TGpJsBuiltins;
  const AReplacer: TGpJsValue; const AHasReplacerFn: Boolean;
  const AList: TArray<string>; const AHasList: Boolean;
  const AIndent: string);
begin
  inherited Create;
  B := ABuiltins;
  ReplacerFn := AReplacer;
  HasReplacerFn := AHasReplacerFn;
  ReplacerList := AList;
  HasList := AHasList;
  Gap := AIndent;
  Stack := nil;
end;

function TJsJsonStringifier.Serialize(const AKey, AHolder: TGpJsValue;
  const AIndent: string; out AOut: string;
  out AUndefined: Boolean): Boolean;
var
  V, ToJsonVal, R: TGpJsValue;
  Obj, HObj: IGpJsObject;
  P: TGpJsProperty;
  S: string;
  N: Double;
  Kind: Integer;
  I: Integer;
begin
  AOut := '';
  AUndefined := False;
  Result := True;
  // SerializeJSONProperty step 1: Get(holder, key) fresh on every
  // call, so getters run once per key and deletions made by an
  // earlier getter/replacer are observed (undefined, then the
  // replacer still runs).
  V := TGpJsValue.MakeUndefined;
  if TryAsObj(AHolder, HObj) then
  begin
    if not HObj.TryGetByKey(AKey, V) and GpJsHasPendingThrow then
      Exit(False);
  end;
  // Step 2: toJSON (objects and BigInt primitives, whose lookup
  // walks the BigInt prototype with the primitive as receiver).
  if V.IsObject or V.IsBigInt then
  begin
    if TryAsObj(V, Obj) then
    begin
      if not Obj.TryGet('toJSON', ToJsonVal) and GpJsHasPendingThrow then
        Exit(False);
    end
    else
    begin
      ToJsonVal := TGpJsValue.MakeUndefined;
      Obj := B.BigIntPrototype;
      while Obj <> nil do
      begin
        if Obj.TryGetOwn('toJSON', P) then
        begin
          if P.IsAccessor then
          begin
            if not P.Getter.IsUndefined then
            begin
              var GF: TGpJsFunction;
              if not TryAsFunc(P.Getter, GF) or
                not TGpJsEvaluator.CallFunction(GF, V, nil, ToJsonVal) then
                Exit(False);
            end;
          end
          else
            ToJsonVal := P.Value;
          Break;
        end;
        Obj := Obj.Prototype;
      end;
    end;
    var TF: TGpJsFunction;
    if TryAsFunc(ToJsonVal, TF) then
    begin
      if not TGpJsEvaluator.CallFunction(TF, V,
        TArray<TGpJsValue>.Create(AKey), R) then
        Exit(False);
      V := R;
    end;
  end;
  // Step 3: replacer on the post-toJSON value (not a holder re-read).
  if HasReplacerFn then
  begin
    var RF: TGpJsFunction;
    if not TryAsFunc(ReplacerFn, RF) then
      Exit(False);
    if not TGpJsEvaluator.CallFunction(RF, AHolder,
      TArray<TGpJsValue>.Create(AKey, V), R) then
      Exit(False);
    V := R;
  end;
  // Step 4: wrapper slots. Number/String convert through
  // ToNumber/ToString (custom valueOf/toString run); Boolean and
  // BigInt take the slot value directly.
  if JsonWrapperKind(B, V, Kind) then
  begin
    case Kind of
      0:
        if not JsToNumber(V, N) then
          Exit(False)
        else
          V := TGpJsValue.MakeNumber(N);
      1:
        if not JsToString(V, S) then
          Exit(False)
        else
          V := TGpJsValue.MakeString(S);
      2:
        begin
          var Prim: TGpJsValue;
          TryAsObj(V, Obj);
          Obj.TryGetInternalValue(Prim);
          V := Prim;
        end;
      3:
        begin
          var PrimB: TGpJsValue;
          TryAsObj(V, Obj);
          Obj.TryGetInternalValue(PrimB);
          V := PrimB;
        end;
    end;
  end;
  case V.Kind of
    gpJsValueNull:
      AOut := 'null';
    gpJsValueBoolean:
      if V.BooleanValue then
        AOut := 'true'
      else
        AOut := 'false';
    gpJsValueNumber:
      if IsNan(V.Number) or IsInfinite(V.Number) then
        AOut := 'null'
      else
        AOut := V.ToJsString;
    gpJsValueString:
      AOut := JsonQuote(V.StringValue);
    gpJsValueBigInt:
      Exit(B.FailWithError('TypeError',
        'Do not know how to serialize a BigInt'));
    gpJsValueUndefined, gpJsValueSymbol:
      AUndefined := True;
    gpJsValueObject:
      begin
        if not TryAsObj(V, Obj) then
          Exit(False);
        var CallableChk: TGpJsFunction;
        if Obj.GetInternalData is TJsRawJsonData then
        begin
          AOut := TJsRawJsonData(Obj.GetInternalData).Text;
          Exit(True);
        end;
        if TryAsFunc(V, CallableChk) then
        begin
          AUndefined := True;
          Exit(True);
        end;
        if Obj.IsArrayBrand then
        begin
          for var SVA in Stack do
            if StrictEqual(SVA, V) then
              Exit(B.FailWithError('TypeError',
                'Converting circular structure to JSON'));
          SetLength(Stack, Length(Stack) + 1);
          Stack[High(Stack)] := V;
          try
          var Len: Int64;
          if not ToLength(Obj, Len) then
            Exit(False);
          AOut := '[';
          var Sep := '';
          for I := 0 to Len - 1 do
          begin
            var ItemStr: string;
            var ItemUndef: Boolean;
            if not Serialize(TGpJsValue.MakeString(IntToStr(I)), V,
              AIndent + Gap, ItemStr, ItemUndef) then
              Exit(False);
            if ItemUndef then
              ItemStr := 'null';
            if Gap <> '' then
              AOut := AOut + Sep + #10 + AIndent + Gap + ItemStr
            else
              AOut := AOut + Sep + ItemStr;
            Sep := ',';
          end;
          if (Gap <> '') and (Len > 0) then
            AOut := AOut + #10 + AIndent + ']'
          else
            AOut := AOut + ']';
          finally
            SetLength(Stack, Length(Stack) - 1);
          end;
        end
        else
        begin
          for var SV in Stack do
            if StrictEqual(SV, V) then
              Exit(B.FailWithError('TypeError',
                'Converting circular structure to JSON'));
          SetLength(Stack, Length(Stack) + 1);
          Stack[High(Stack)] := V;
          try
            // The key list is a snapshot (EnumerableOwnPropertyNames
            // or the deduped PropertyList); SerializeJSONProperty
            // re-Gets each key, so a deleted key reaches the
            // replacer as undefined instead of being skipped.
            var Keys: TArray<string>;
            if HasList then
              Keys := ReplacerList
            else
              Keys := Obj.EnumerablePropertyNames;
            AOut := '{';
            var Sep := '';
            var Any := False;
            var OutIndent: string;
            for var K in Keys do
            begin
              var ItemStr: string;
              var ItemUndef: Boolean;
              if not Serialize(TGpJsValue.MakeString(K), V,
                AIndent + Gap, ItemStr, ItemUndef) then
                Exit(False);
              if ItemUndef then
                Continue;
              if Gap <> '' then
              begin
                OutIndent := AIndent + Gap;
                AOut := AOut + Sep + #10 + OutIndent + JsonQuote(K) + ': ' + ItemStr;
              end
              else
                AOut := AOut + Sep + JsonQuote(K) + ':' + ItemStr;
              Sep := ',';
              Any := True;
            end;
            if (Gap <> '') and Any then
              AOut := AOut + #10 + AIndent + '}'
            else
              AOut := AOut + '}';
          finally
            SetLength(Stack, Length(Stack) - 1);
          end;
        end;
      end;
  else
    begin
      if V.IsObject then
        Exit(False);
      if not JsToString(V, S) then
        Exit(False);
      AOut := JsonQuote(S);
    end;
  end;
end;

function TJsJsonStringifier.Stringify(const AValue: TGpJsValue;
  out AResult: TGpJsValue): Boolean;
var
  Wrapper: IGpJsObject;
  S: string;
  Undef: Boolean;
begin
  AResult := TGpJsValue.MakeUndefined;
  Result := True;
  Wrapper := NewPlainObject(B.ObjectPrototype);
  Wrapper.DefineOwnProperty('', AValue, True, True, True);
  if not Serialize(TGpJsValue.MakeString(''),
    TGpJsValue.MakeObject(Wrapper), '', S, Undef) then
    Exit(False);
  if Undef then
    Exit;
  AResult := TGpJsValue.MakeString(S);
end;

// JSON.parse reviver walk (InternalizeJSONProperty): children
// first, then the reviver call with the holder as this; an
// undefined result deletes the property (staged: delete on the
// fresh parse tree only).
function InternalizeJson(const B: TGpJsBuiltins;
  const AReviver: TGpJsFunction; const AKey, AHolder: TGpJsValue;
  const AParseNode: TJsJsonParseNode; out AResult: TGpJsValue): Boolean;
var
  HolderObj, ChildObj: IGpJsObject;
  Val, ChildHolderVal, R: TGpJsValue;
  Names: TArray<string>;
  N: string;
  Len, I: Int64;
  ParseNode: TJsJsonParseNode;

  function ParseChild(const AName: string): TJsJsonParseNode;
  begin
    Result := nil;
    if (ParseNode <> nil) and (ParseNode.Children <> nil) then
      ParseNode.Children.TryGetValue(AName, Result);
  end;

begin
  AResult := TGpJsValue.MakeUndefined;
  Result := True;
  HolderObj := nil;
  Val := TGpJsValue.MakeUndefined;
  if TryAsObj(AHolder, HolderObj) then
  begin
    if not HolderObj.TryGetByKey(AKey, Val) and GpJsHasPendingThrow then
      Exit(False);
  end;
  ParseNode := AParseNode;
  if (ParseNode <> nil) and not JsSameValue(Val, ParseNode.Original) then
    ParseNode := nil;
  if TryAsObj(Val, ChildObj) then
  begin
    var IsArray := ChildObj.IsArrayBrand;
    if GpJsHasPendingThrow then
      Exit(False);
    if IsArray then
    begin
      if not ToLength(ChildObj, Len) then
        Exit(False);
      for I := 0 to Len - 1 do
      begin
        if not InternalizeJson(B, AReviver,
          TGpJsValue.MakeString(IntToStr(I)), Val, ParseChild(IntToStr(I)), ChildHolderVal) then
          Exit(False);
        if ChildHolderVal.IsUndefined then
          ChildObj.Delete(IntToStr(I))
        else
          // CreateDataProperty: full descriptor, result ignored -
          // a non-configurable existing property keeps its value.
          ChildObj.DefineOwnProperty(IntToStr(I), ChildHolderVal,
            True, True, True);
        if GpJsHasPendingThrow then
          Exit(False);
      end;
    end
    else
    begin
      Names := ChildObj.EnumerablePropertyNames;
      if GpJsHasPendingThrow then
        Exit(False);
      for N in Names do
      begin
        if not InternalizeJson(B, AReviver,
          TGpJsValue.MakeString(N), Val, ParseChild(N), ChildHolderVal) then
          Exit(False);
        if ChildHolderVal.IsUndefined then
          ChildObj.Delete(N)
        else
          ChildObj.DefineOwnProperty(N, ChildHolderVal,
            True, True, True);
        if GpJsHasPendingThrow then
          Exit(False);
      end;
    end;
  end;
  var Context := NewPlainObject(B.ObjectPrototype);
  if (ParseNode <> nil) and not Val.IsObject then
    Context.DefineOwnProperty('source', TGpJsValue.MakeString(ParseNode.Source), True, True, True);
  if not TGpJsEvaluator.CallFunction(AReviver, AHolder,
    [AKey, Val, TGpJsValue.MakeObject(Context)], R) then
    Exit(False);
  AResult := R;
end;

procedure TGpJsBuiltins.InstallMathJson;
var
  MathObj: IGpJsObject;
  JsonObj: IGpJsObject;

  procedure AddMath(const AName: string; const AKind: Integer;
    const ALen: Integer);
  begin
    DefMethod(MathObj, AName,
      function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
        out AResult: TGpJsValue): Boolean
      var
        Nums: TArray<Double>;
        I: Integer;
        R: Double;
        U: UInt64;
        P: Integer;
      begin
        AResult := TGpJsValue.MakeUndefined;
        Result := True;
        SetLength(Nums, Length(AArgs));
        for I := 0 to High(AArgs) do
          if not JsToNumber(AArgs[I], Nums[I]) then
            Exit(False);
        R := Double.NaN;
        case AKind of
          0: if Length(Nums) > 0 then R := Abs(Nums[0]);
          1: if Length(Nums) > 0 then R := Ceil(Nums[0]);
          2: if Length(Nums) > 0 then R := Floor(Nums[0]);
          3: if Length(Nums) > 0 then
            begin
              if IsNan(Nums[0]) or IsInfinite(Nums[0]) or (Nums[0] = 0) then
                R := Nums[0]
              else
              begin
                R := Floor(Nums[0] + 0.5);
                if (R = 0) and (Nums[0] < 0) then
                  R := - (0.0);
              end;
            end;
          4: if Length(Nums) > 0 then
            begin
              R := Trunc(Nums[0]);
              if (R = 0) and (Nums[0] < 0) and (not IsNan(Nums[0])) then
                R := - (0.0);
            end;
          5: if Length(Nums) > 0 then
            begin
              if IsNan(Nums[0]) then
                R := Double.NaN
              else if Nums[0] = 0 then
                R := Nums[0]
              else if Nums[0] > 0 then
                R := 1
              else
                R := -1;
            end;
          6: if Length(Nums) > 0 then
          begin
            try R := Sqrt(Nums[0]); except R := Double.NaN; end;
          end;
          7: if Length(Nums) > 0 then
          begin
            try R := Exp(Nums[0]); except R := Double.PositiveInfinity; end;
          end;
          8: if Length(Nums) > 0 then
          begin
            try R := Ln(Nums[0]); except R := Double.NaN; end;
            if (Length(Nums) > 0) and (Nums[0] = 0) then
              R := Double.NegativeInfinity;
          end;
          9: if Length(Nums) > 0 then
          begin
            if Nums[0] = 0 then
              R := Double.NegativeInfinity
            else if Nums[0] < 0 then
              R := Double.NaN
            else
              R := Ln(Nums[0]) / Ln(2);
          end;
          10: if Length(Nums) > 0 then
          begin
            if Nums[0] = 0 then
              R := Double.NegativeInfinity
            else if Nums[0] < 0 then
              R := Double.NaN
            else
              R := Ln(Nums[0]) / Ln(10);
          end;
          11: if Length(Nums) > 0 then R := Sin(Nums[0]);
          12: if Length(Nums) > 0 then R := Cos(Nums[0]);
          13: if Length(Nums) > 0 then R := Tan(Nums[0]);
          14: if Length(Nums) > 0 then
          begin
            try R := ArcSin(Nums[0]); except R := Double.NaN; end;
          end;
          15: if Length(Nums) > 0 then
          begin
            try R := ArcCos(Nums[0]); except R := Double.NaN; end;
          end;
          16: if Length(Nums) > 0 then R := ArcTan(Nums[0]);
          17: if Length(Nums) > 0 then
          begin
            try R := Sinh(Nums[0]); except R := Double.PositiveInfinity; end;
          end;
          18: if Length(Nums) > 0 then
          begin
            try R := Cosh(Nums[0]); except R := Double.PositiveInfinity; end;
          end;
          19: if Length(Nums) > 0 then R := Tanh(Nums[0]);
          20:
            begin
              R := 0;
              for I := 0 to High(Nums) do
                R := R + Nums[I] * Nums[I];
              R := Sqrt(R);
            end;
          22:
            begin
              var Y := 0.0;
              var X := 0.0;
              if Length(Nums) > 0 then Y := Nums[0];
              if Length(Nums) > 1 then X := Nums[1];
              R := ArcTan2(Y, X);
            end;
          23:
            begin
              R := Double.NegativeInfinity;
              for I := 0 to High(Nums) do
              begin
                if IsNan(Nums[I]) then
                begin
                  R := Double.NaN;
                  Break;
                end;
                if Nums[I] > R then
                  R := Nums[I];
              end;
            end;
          24:
            begin
              R := Double.PositiveInfinity;
              for I := 0 to High(Nums) do
              begin
                if IsNan(Nums[I]) then
                begin
                  R := Double.NaN;
                  Break;
                end;
                if Nums[I] < R then
                  R := Nums[I];
              end;
            end;
          25:
            begin
              var UA: Cardinal := 0;
              var UB: Cardinal := 0;
              if Length(Nums) > 0 then
                UA := Cardinal(Trunc(Nums[0] - 4294967296 * Floor(Nums[0] / 4294967296)));
              if Length(Nums) > 1 then
                UB := Cardinal(Trunc(Nums[1] - 4294967296 * Floor(Nums[1] / 4294967296)));
              R := Integer(UA * UB);
            end;
          26:
            begin
              var X: Cardinal := 0;
              if Length(Nums) > 0 then
                X := Cardinal(Trunc(Nums[0] - 4294967296 * Floor(Nums[0] / 4294967296)));
              P := 0;
              U := X;
              if U = 0 then
                P := 32
              else
              begin
                while (U and UInt64($80000000)) = 0 do
                begin
                  U := U shl 1;
                  Inc(P);
                end;
              end;
              R := P;
            end;
          27: if Length(Nums) > 0 then
            R := Double(Single(Nums[0]));
          28:
            R := Random;
        end;
        AResult := TGpJsValue.MakeNumber(R);
      end, ALen);
  end;

begin
  MathObj := NewPlainObject(FObjectProto);
  DefData(MathObj, 'PI', TGpJsValue.MakeNumber(Pi), False, False, False);
  DefData(MathObj, 'E', TGpJsValue.MakeNumber(Exp(1)), False, False, False);
  DefData(MathObj, 'LN2', TGpJsValue.MakeNumber(Ln(2)), False, False, False);
  DefData(MathObj, 'LN10', TGpJsValue.MakeNumber(Ln(10)), False, False, False);
  DefData(MathObj, 'LOG2E', TGpJsValue.MakeNumber(1 / Ln(2)), False, False, False);
  DefData(MathObj, 'LOG10E', TGpJsValue.MakeNumber(1 / Ln(10)), False, False, False);
  DefData(MathObj, 'SQRT1_2', TGpJsValue.MakeNumber(Sqrt(0.5)), False, False, False);
  DefData(MathObj, 'SQRT2', TGpJsValue.MakeNumber(Sqrt(2)), False, False, False);
  MathObj.DefineOwnByKey(GpJsWellKnownSymbol('toStringTag'),
    TGpJsValue.MakeString('Math'), False, False, True);
  AddMath('abs', 0, 1);
  AddMath('ceil', 1, 1);
  AddMath('floor', 2, 1);
  AddMath('round', 3, 1);
  AddMath('trunc', 4, 1);
  AddMath('sign', 5, 1);
  AddMath('sqrt', 6, 1);
  AddMath('exp', 7, 1);
  AddMath('log', 8, 1);
  AddMath('log2', 9, 1);
  AddMath('log10', 10, 1);
  AddMath('sin', 11, 1);
  AddMath('cos', 12, 1);
  AddMath('tan', 13, 1);
  AddMath('asin', 14, 1);
  AddMath('acos', 15, 1);
  AddMath('atan', 16, 1);
  AddMath('sinh', 17, 1);
  AddMath('cosh', 18, 1);
  AddMath('tanh', 19, 1);
  AddMath('hypot', 20, 2);
  DefMethod(MathObj, 'pow',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      Base, Exponent: Double;
    begin
      Result := JsToNumber(ArgAt(AArgs, 0), Base) and JsToNumber(ArgAt(AArgs, 1), Exponent);
      if Result then
        AResult := TGpJsValue.MakeNumber(JsNumberPow(Base, Exponent));
    end, 2);
  AddMath('atan2', 22, 2);
  AddMath('max', 23, 2);
  AddMath('min', 24, 2);
  AddMath('imul', 25, 2);
  AddMath('clz32', 26, 1);
  AddMath('fround', 27, 1);
  AddMath('random', 28, 0);
  FMathVal := TGpJsValue.MakeObject(MathObj);

  JsonObj := NewPlainObject(FObjectProto);
  DefMethod(JsonObj, 'parse',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      S: string;
      Parser: TJsJsonParser;
    begin
      AResult := TGpJsValue.MakeUndefined;
      if not JsToString(ArgAt(AArgs, 0), S) then
        Exit(False);
      var ReviverFn: TGpJsFunction;
      var HasReviver := TryAsFunc(ArgAt(AArgs, 1), ReviverFn);
      Parser := TJsJsonParser.Create(Self, S, HasReviver);
      try
        if not Parser.Parse(AResult) then
          // JSON.parse must throw a SyntaxError (not a TypeError) for
          // invalid JSON input.
          Exit(Self.FailWithError('SyntaxError', 'Invalid JSON'));
        if HasReviver then
        begin
          var Holder := NewPlainObject(Self.FObjectProto);
          Holder.DefineOwnProperty('', AResult, True, True, True);
          var RootVal: TGpJsValue;
          if not InternalizeJson(Self, ReviverFn,
            TGpJsValue.MakeString(''), TGpJsValue.MakeObject(Holder), Parser.Root, RootVal) then
            Exit(False);
          AResult := RootVal;
        end;
      finally
        Parser.Free;
      end;
      Result := True;
    end, 2);
  DefMethod(JsonObj, 'rawJSON',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    begin
      AResult := TGpJsValue.MakeUndefined;
      var Text: string;
      if not JsToString(ArgAt(AArgs, 0), Text) then
        Exit(False);
      if (Text = '') or CharInSet(Text[1], [' ', #9, #10, #13, '{', '[']) or
        CharInSet(Text[Length(Text)], [' ', #9, #10, #13]) then
        Exit(Self.FailWithError('SyntaxError', 'Invalid raw JSON'));
      var Parser := TJsJsonParser.Create(Self, Text);
      try
        var Parsed: TGpJsValue;
        if not Parser.Parse(Parsed) then
          Exit(Self.FailWithError('SyntaxError', 'Invalid raw JSON'));
      finally
        Parser.Free;
      end;
      var Obj := NewPlainObject(nil);
      var Data := TJsRawJsonData.Create;
      Data.Text := Text;
      Obj.SetInternalData(Data);
      Obj.DefineOwnProperty('rawJSON', TGpJsValue.MakeString(Text), False, True, False);
      Obj.PreventExtensions;
      AResult := TGpJsValue.MakeObject(Obj);
      Result := True;
    end, 1);
  DefMethod(JsonObj, 'isRawJSON',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    begin
      var Obj: IGpJsObject;
      AResult := TGpJsValue.MakeBoolean(TryAsObj(ArgAt(AArgs, 0), Obj) and
        (Obj.GetInternalData is TJsRawJsonData));
      Result := True;
    end, 1);
  DefMethod(JsonObj, 'stringify',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      Indent: string;
      ReplacerVal: TGpJsValue;
      List: TArray<string>;
      I: Integer;
      Stringifier: TJsJsonStringifier;
      SpaceVal: TGpJsValue;
    begin
      AResult := TGpJsValue.MakeUndefined;
      ReplacerVal := TGpJsValue.MakeUndefined;
      List := nil;
      var HasReplacerFnFlag := False;
      var HasListFlag := False;
      var ReplacerArg := ArgAt(AArgs, 1);
      var RF: TGpJsFunction;
      if TryAsFunc(ReplacerArg, RF) then
      begin
        ReplacerVal := ReplacerArg;
        HasReplacerFnFlag := True;
      end
      else
      begin
      var RObj: IGpJsObject;
        var IsArray := TryAsObj(ReplacerArg, RObj) and RObj.IsArrayBrand;
        if GpJsHasPendingThrow then
          Exit(False);
        if IsArray then
        begin
          HasListFlag := True;
          var Len: Int64;
          if not ToLength(RObj, Len) then
            Exit(False);
          for I := 0 to Len - 1 do
          begin
            var El: TGpJsValue;
            var ESStr: string;
            var HasItem := False;
            var WKind: Integer;
            if not RObj.TryGet(IntToStr(I), El) and GpJsHasPendingThrow then
              Exit(False);
            if El.IsString then
            begin
              ESStr := El.StringValue;
              HasItem := True;
            end
            else if El.IsNumber then
            begin
              if not JsToString(El, ESStr) then
                Exit(False);
              HasItem := True;
            end
            else if JsonWrapperKind(Self, El, WKind) and
              ((WKind = 0) or (WKind = 1)) then
            begin
              if not JsToString(El, ESStr) then
                Exit(False);
              HasItem := True;
            end;
            // PropertyList is deduped, first occurrence wins, so a
            // repeated key is read (and serialized) only once.
            if HasItem then
            begin
              var Dup := False;
              for var Existing in List do
                if Existing = ESStr then
                  Dup := True;
              if not Dup then
              begin
                SetLength(List, Length(List) + 1);
                List[High(List)] := ESStr;
              end;
            end;
          end;
        end;
      end;
      Indent := '';
      SpaceVal := ArgAt(AArgs, 2);
      if SpaceVal.IsNumber then
        Indent := JsonGapFromNumber(SpaceVal.Number)
      else if SpaceVal.IsString then
        Indent := Copy(SpaceVal.StringValue, 1, 10)
      else if SpaceVal.IsObject then
      begin
        // Only [[NumberData]] (ToNumber) and [[StringData]]
        // (ToString) slots convert; Boolean wrappers, plain
        // objects, Symbols etc. are silently ignored.
        var WKind: Integer;
        var N2: Double;
        var S2: string;
        if JsonWrapperKind(Self, SpaceVal, WKind) then
        begin
          if WKind = 0 then
          begin
            if not JsToNumber(SpaceVal, N2) then
              Exit(False);
            Indent := JsonGapFromNumber(N2);
          end
          else if WKind = 1 then
          begin
            if not JsToString(SpaceVal, S2) then
              Exit(False);
            Indent := Copy(S2, 1, 10);
          end;
        end;
      end;
      Stringifier := TJsJsonStringifier.Create(Self, ReplacerVal,
        HasReplacerFnFlag, List, HasListFlag, Indent);
      try
        Result := Stringifier.Stringify(ArgAt(AArgs, 0), AResult);
      finally
        Stringifier.Free;
      end;
    end, 3);
  JsonObj.DefineOwnByKey(GpJsWellKnownSymbol('toStringTag'),
    TGpJsValue.MakeString('JSON'), False, False, True);
  FJsonVal := TGpJsValue.MakeObject(JsonObj);
end;

const
  ERROR_NAMES: TArray<string> = ['EvalError', 'RangeError',
    'ReferenceError', 'SyntaxError', 'TypeError', 'URIError',
    'AggregateError'];

// InstallErrorCause (O, options): if options is an Object with a
// "cause" property (HasProperty, then Get), define an own
// non-enumerable data property "cause" on O. Abrupt Has/Get
// completions propagate. Unit-level (not nested) so the native
// constructor closures below may call it (E2555 otherwise).
function InstallErrorCause(const Obj: IGpJsObject;
  const Options: TGpJsValue): Boolean;
var
  OptObj: IGpJsObject;
  Cause: TGpJsValue;
begin
  Result := True;
  if not TryAsObj(Options, OptObj) then
    Exit;
  var HasCause := OptObj.Has('cause');
  if GpJsHasPendingThrow then
    Exit(False);
  if not HasCause then
    Exit;
  Cause := TGpJsValue.MakeUndefined;
  if not OptObj.TryGet('cause', Cause) then
  begin
    if GpJsHasPendingThrow then
      Exit(False);
    Cause := TGpJsValue.MakeUndefined;
  end;
  Obj.DefineOwnProperty('cause', Cause, True, False, True);
end;

procedure TGpJsBuiltins.InstallErrors;

  procedure AddErrorSubclass(const AName: string;
    const AIsAggregate: Boolean);
  var
    SubProto: IGpJsObject;
    SubCtor: TGpJsNativeFunction;
  begin
    SubProto := TGpJsObject.Create;
    SubCtor := TGpJsNativeFunction.Create(AName,
      function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
        out AResult: TGpJsValue): Boolean
      var
        Obj: IGpJsObject;
        Msg: string;
        hasMsg: Boolean;
      begin
        AResult := TGpJsValue.MakeUndefined;
        Result := True;
        if GpJsNativeNewTarget.IsObject then
          TryAsObj(AThis, Obj)
        else
          Obj := NewPlainObject(SubProto);
        Obj.SetInternalData(TJsErrorData.Create);
        if AIsAggregate then
        begin
          // AggregateError(errors, message)
          var ErrItems: TArray<TGpJsValue>;
          if ArgAt(AArgs, 0).IsNullish then
            ErrItems := nil
          else if not CollectViaIterator(ArgAt(AArgs, 0), ErrItems) then
          begin
            var SrcObj: IGpJsObject;
            var Len: Int64;
            var I: Integer;
            ErrItems := nil;
            if TryAsObj(ArgAt(AArgs, 0), SrcObj) and ToLength(SrcObj, Len) then
            begin
              SetLength(ErrItems, Len);
              for I := 0 to Len - 1 do
                if not SrcObj.TryGet(IntToStr(I), ErrItems[I]) then
                  ErrItems[I] := TGpJsValue.MakeUndefined;
            end
            else
              Exit(False);
          end;
          Obj.DefineOwnProperty('errors', MakeArrayVal(Self, ErrItems),
            True, False, True);
          hasMsg := (Length(AArgs) > 1) and (not ArgAt(AArgs, 1).IsUndefined);
          if hasMsg then
          begin
            if not JsToString(ArgAt(AArgs, 1), Msg) then
              Exit(False);
            Obj.DefineOwnProperty('message', TGpJsValue.MakeString(Msg),
              True, False, True);
          end;
          if not InstallErrorCause(Obj, ArgAt(AArgs, 2)) then
            Exit(False);
        end
        else
        begin
          hasMsg := (Length(AArgs) > 0) and (not ArgAt(AArgs, 0).IsUndefined);
          if hasMsg then
          begin
            if not JsToString(ArgAt(AArgs, 0), Msg) then
              Exit(False);
            Obj.DefineOwnProperty('message', TGpJsValue.MakeString(Msg),
              True, False, True);
          end;
          if not InstallErrorCause(Obj, ArgAt(AArgs, 1)) then
            Exit(False);
        end;
        AResult := TGpJsValue.MakeObject(Obj);
      end, Ord(AIsAggregate) + 1, FGlobalScope);
    SubCtor.SetConstructible(True);
    FinishCtor(SubCtor, SubProto, FErrorProto);
    SubCtor.TrySetPrototype(FErrorCtor);
    DefData(SubProto, 'name', TGpJsValue.MakeString(AName), True, False, True);
    DefData(SubProto, 'message', TGpJsValue.MakeString(''), True, False, True);
    SetLength(FErrorSubclassVals, Length(FErrorSubclassVals) + 1);
    FErrorSubclassVals[High(FErrorSubclassVals)] :=
      TGpJsValue.MakeObject(SubCtor);
  end;

var
  I: Integer;
begin
  FErrorProto := TGpJsObject.Create;
  FErrorCtor := NativeObj('Error',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      Obj: IGpJsObject;
      Msg: string;
    begin
      AResult := TGpJsValue.MakeUndefined;
      Result := True;
      // 65.k: a fresh constructor receiver (incl. a cross-realm
      // prototype from Reflect.construct) is the instance.
      if GpJsNativeNewTarget.IsObject then
        TryAsObj(AThis, Obj)
      else
        Obj := NewPlainObject(Self.FErrorProto);
      Obj.SetInternalData(TJsErrorData.Create);
      if (Length(AArgs) > 0) and (not ArgAt(AArgs, 0).IsUndefined) then
      begin
        if not JsToString(ArgAt(AArgs, 0), Msg) then
          Exit(False);
        Obj.DefineOwnProperty('message', TGpJsValue.MakeString(Msg),
          True, False, True);
      end;
      if not InstallErrorCause(Obj, ArgAt(AArgs, 1)) then
        Exit(False);
      AResult := TGpJsValue.MakeObject(Obj);
    end, 1, True, FFunctionProto);
  FinishCtor(FErrorCtor, FErrorProto, FObjectProto);
  DefMethod(FErrorCtor, 'isError',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    begin
      var Obj: IGpJsObject;
      AResult := TGpJsValue.MakeBoolean(TryAsObj(ArgAt(AArgs, 0), Obj) and
        (Obj.GetInternalData is TJsErrorData));
      Result := True;
    end, 1);
  DefData(FErrorProto, 'name', TGpJsValue.MakeString('Error'),
    True, False, True);
  DefData(FErrorProto, 'message', TGpJsValue.MakeString(''),
    True, False, True);
  FErrorProto.DefineAccessorProperty('stack',
    NativeVal('get stack',
      function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
        out AResult: TGpJsValue): Boolean
      begin
        AResult := TGpJsValue.MakeUndefined;
        var Obj: IGpJsObject;
        if not TryAsObj(AThis, Obj) then
          Exit(False);
        if Obj.GetInternalData is TJsErrorData then
          AResult := TGpJsValue.MakeString(TJsErrorData(Obj.GetInternalData).Stack);
        Result := True;
      end, 0),
    NativeVal('set stack',
      function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
        out AResult: TGpJsValue): Boolean
      begin
        AResult := TGpJsValue.MakeUndefined;
        var Obj: IGpJsObject;
        var Value := ArgAt(AArgs, 0);
        if not TryAsObj(AThis, Obj) or (Obj = Self.FErrorProto) or not Value.IsString then
          Exit(False);
        var Prop: TGpJsProperty;
        if Obj.TryGetOwn('stack', Prop) then
          Exit(Obj.SetByKey(TGpJsValue.MakeString('stack'), Value));
        Result := not GpJsHasPendingThrow and
          Obj.DefineOwnProperty('stack', Value, True, True, True);
      end, 1),
    False, True);
  DefMethod(FErrorProto, 'toString',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      O: IGpJsObject;
      NameVal, MsgVal: TGpJsValue;
      NameStr, MsgStr: string;
    begin
      AResult := TGpJsValue.MakeUndefined;
      if not TryAsObj(AThis, O) then
        Exit(False);
      // Get(name)/Get(message) abrupt completions propagate; a
      // missing property (TryGet False, no pending throw) reads
      // as undefined.
      NameStr := 'Error';
      if O.TryGet('name', NameVal) then
      begin
        if not NameVal.IsUndefined then
          if not JsToString(NameVal, NameStr) then
            Exit(False);
      end
      else if GpJsHasPendingThrow then
        Exit(False);
      MsgStr := '';
      if O.TryGet('message', MsgVal) then
      begin
        if not MsgVal.IsUndefined then
          if not JsToString(MsgVal, MsgStr) then
            Exit(False);
      end
      else if GpJsHasPendingThrow then
        Exit(False);
      if NameStr = '' then
        AResult := TGpJsValue.MakeString(MsgStr)
      else if MsgStr = '' then
        AResult := TGpJsValue.MakeString(NameStr)
      else
        AResult := TGpJsValue.MakeString(NameStr + ': ' + MsgStr);
      Result := True;
    end, 0);
  FErrorSubclassVals := nil;
  for I := 0 to High(ERROR_NAMES) do
    AddErrorSubclass(ERROR_NAMES[I], ERROR_NAMES[I] = 'AggregateError');
end;

function TGpJsBuiltins.FailWithError(const AClassName, AMsg: string): Boolean;
var
  CtorVal: TGpJsValue;
  F: TGpJsFunction;
  Res: TGpJsValue;
  I: Integer;
begin
  Result := False;
  CtorVal := TGpJsValue.MakeObject(FErrorCtor);
  if AClassName <> 'Error' then
    for I := 0 to High(FErrorSubclassVals) do
      if ERROR_NAMES[I] = AClassName then
        CtorVal := FErrorSubclassVals[I];
  if TryAsFunc(CtorVal, F) and
    TGpJsEvaluator.CallFunction(F, TGpJsValue.MakeUndefined,
      TArray<TGpJsValue>.Create(TGpJsValue.MakeString(AMsg)), Res) and
    Res.IsObject then
    GpJsSetPendingThrow(Res)
  else
    GpJsSetPendingThrow(TGpJsValue.MakeString(AMsg));
end;

// [[MapData]]/[[SetData]] are Lists of records (65.e): delete
// tombstones a record in place (key/value emptied) and clear
// tombstones every record, so the List itself is preserved for
// live iterators and forEach walks suspended over it; new entries
// always append. Present counts the non-empty records (size).
type
  TJsMapEntry = record
    HasKey: Boolean;
    Key: TGpJsValue;
    Value: TGpJsValue;
  end;

  TJsMapData = class(TGpJsTracedInternalData)
  public
    Entries: TArray<TJsMapEntry>;
    Present: Integer;
    function Find(const AKey: TGpJsValue): Integer;
    procedure Put(const AKey, AValue: TGpJsValue; const AIndex: Integer);
    procedure TraceGC(const ATracer: IGpJsGCTracer); override;
    procedure ClearGCRefs; override;
  end;

function TJsMapData.Find(const AKey: TGpJsValue): Integer;
var
  I: Integer;
begin
  for I := 0 to High(Entries) do
    if Entries[I].HasKey and SameValueZero(Entries[I].Key, AKey) then
      Exit(I);
  Result := -1;
end;

function CanonicalCollectionKey(const AKey: TGpJsValue): TGpJsValue;
begin
  if AKey.IsNumber and (AKey.Number = 0) then
    Exit(TGpJsValue.MakeNumber(0));
  Result := AKey;
end;

procedure TJsMapData.Put(const AKey, AValue: TGpJsValue; const AIndex: Integer);
begin
  var Index := AIndex;
  if Index < 0 then
  begin
    Index := Length(Entries);
    SetLength(Entries, Index + 1);
    Entries[Index].HasKey := True;
    Entries[Index].Key := CanonicalCollectionKey(AKey);
    NotifyStore(AKey);
    Inc(Present);
  end;
  Entries[Index].Value := AValue;
  NotifyStore(AValue);
end;

procedure TJsMapData.TraceGC(const ATracer: IGpJsGCTracer);
begin
  for var Entry in Entries do
    if Entry.HasKey then
    begin
      ATracer.VisitValue(Entry.Key);
      ATracer.VisitValue(Entry.Value);
    end;
end;

procedure TJsMapData.ClearGCRefs;
begin
  Entries := nil;
  Present := 0;
end;

type
  TJsSetEntry = record
    HasValue: Boolean;
    Value: TGpJsValue;
  end;

  TJsSetData = class(TGpJsTracedInternalData)
  public
    Items: TArray<TJsSetEntry>;
    Present: Integer;
    function Find(const AValue: TGpJsValue): Integer;
    procedure Add(const AValue: TGpJsValue);
    procedure RemoveAt(const AIndex: Integer);
    procedure TraceGC(const ATracer: IGpJsGCTracer); override;
    procedure ClearGCRefs; override;
  end;

function TJsSetData.Find(const AValue: TGpJsValue): Integer;
var
  I: Integer;
begin
  for I := 0 to High(Items) do
    if Items[I].HasValue and SameValueZero(Items[I].Value, AValue) then
      Exit(I);
  Result := -1;
end;

procedure TJsSetData.Add(const AValue: TGpJsValue);
begin
  if Find(AValue) >= 0 then
    Exit;
  var Index := Length(Items);
  SetLength(Items, Index + 1);
  Items[Index].HasValue := True;
  Items[Index].Value := CanonicalCollectionKey(AValue);
  NotifyStore(AValue);
  Inc(Present);
end;

procedure TJsSetData.RemoveAt(const AIndex: Integer);
begin
  if AIndex < 0 then
    Exit;
  Items[AIndex].HasValue := False;
  Items[AIndex].Value := TGpJsValue.MakeUndefined;
  Dec(Present);
end;

procedure TJsSetData.ClearGCRefs;
begin
  Items := nil;
  Present := 0;
end;

procedure TJsSetData.TraceGC(const ATracer: IGpJsGCTracer);
begin
  for var Entry in Items do
    if Entry.HasValue then
      ATracer.VisitValue(Entry.Value);
end;

function ReceiverMapData(const AThis: TGpJsValue;
  out AData: TJsMapData): Boolean;
var
  O: IGpJsObject;
begin
  Result := TryAsObj(AThis, O) and (O.GetInternalData is TJsMapData);
  if Result then
    AData := TJsMapData(O.GetInternalData)
  else
    AData := nil;
end;

function ReceiverSetData(const AThis: TGpJsValue;
  out AData: TJsSetData): Boolean;
var
  O: IGpJsObject;
begin
  Result := TryAsObj(AThis, O) and (O.GetInternalData is TJsSetData);
  if Result then
    AData := TJsSetData(O.GetInternalData)
  else
    AData := nil;
end;

// Live Map/Set iterators (65.e): the iterator holds the source
// object (spec [[Map]]/[[Set]] slot, strong so the data list
// outlives the walk) plus a next index into its preserved list.
// Entries added before the iterator reports done are visited;
// once done is reported the source slot is dropped and later
// additions are not visited. Kind: Map 0=key+value, 1=key,
// 2=value; Set 0=value, 1=entry.
type
  TJsCollectionIterData = class(TGpJsTracedInternalData)
  public
    Source: IGpJsObject;
    Index: Integer;
    Kind: Integer;
    procedure TraceGC(const ATracer: IGpJsGCTracer); override;
    procedure ClearGCRefs; override;
  end;

  TJsMapIterData = class(TJsCollectionIterData)
  end;
  TJsSetIterData = class(TJsCollectionIterData)
  end;

procedure TJsCollectionIterData.TraceGC(const ATracer: IGpJsGCTracer);
begin
  if Source <> nil then
    ATracer.VisitValue(TGpJsValue.MakeObject(Source));
end;

procedure TJsCollectionIterData.ClearGCRefs;
begin
  Source := nil;
end;

function MakeMapIterator(const AProto: IGpJsObject;
  const AMap: IGpJsObject; const AKind: Integer): TGpJsValue;
var
  Obj: IGpJsObject;
  Data: TJsMapIterData;
begin
  Obj := NewPlainObject(AProto);
  Data := TJsMapIterData.Create;
  Data.Source := AMap;
  Data.Kind := AKind;
  Obj.SetInternalData(Data);
  Result := TGpJsValue.MakeObject(Obj);
end;

function MakeSetIterator(const AProto: IGpJsObject;
  const ASet: IGpJsObject; const AKind: Integer): TGpJsValue;
var
  Obj: IGpJsObject;
  Data: TJsSetIterData;
begin
  Obj := NewPlainObject(AProto);
  Data := TJsSetIterData.Create;
  Data.Source := ASet;
  Data.Kind := AKind;
  Obj.SetInternalData(Data);
  Result := TGpJsValue.MakeObject(Obj);
end;

type
  TJsBuiltinIterator = record
    Obj: IGpJsObject;
    Value: TGpJsValue;
    NextMethod: TGpJsValue;
    function Open(const AReceiver: TGpJsValue; const AMethod: TGpJsFunction): Boolean;
    function Step(out AValue: TGpJsValue; out ADone: Boolean;
      const ASkipValue: Boolean = False): Boolean;
    function Close: Boolean;
  end;

function TJsBuiltinIterator.Open(const AReceiver: TGpJsValue;
  const AMethod: TGpJsFunction): Boolean;
begin
  if not TGpJsEvaluator.CallFunction(AMethod, AReceiver, nil, Value) or
    not TryAsObj(Value, Obj) then
    Exit(False);
  GetPropKey(Obj, TGpJsValue.MakeString('next'), NextMethod);
  Result := not GpJsHasPendingThrow;
end;

function TJsBuiltinIterator.Step(out AValue: TGpJsValue; out ADone: Boolean;
  const ASkipValue: Boolean): Boolean;
begin
  var StepValue, Done: TGpJsValue;
  var StepObj: IGpJsObject;
  var Next: TGpJsFunction;
  if not TryAsFunc(NextMethod, Next) or
    not TGpJsEvaluator.CallFunction(Next, Value, nil, StepValue) or
    not TryAsObj(StepValue, StepObj) then
    Exit(False);
  GetPropKey(StepObj, TGpJsValue.MakeString('done'), Done);
  if GpJsHasPendingThrow then
    Exit(False);
  ADone := Done.ToBoolean;
  if not ADone and not ASkipValue then
    GetPropKey(StepObj, TGpJsValue.MakeString('value'), AValue);
  Result := not GpJsHasPendingThrow;
end;

function TJsBuiltinIterator.Close: Boolean;
begin
  var Method, Returned: TGpJsValue;
  var ReturnFn: TGpJsFunction;
  GetPropKey(Obj, TGpJsValue.MakeString('return'), Method);
  if GpJsHasPendingThrow then
    Exit(False);
  Result := Method.IsNullish or (TryAsFunc(Method, ReturnFn) and
    TGpJsEvaluator.CallFunction(ReturnFn, Value, nil, Returned) and Returned.IsObject);
end;

type
  TJsSetOperation = (setUnion, setIntersection, setDifference, setSymmetricDifference,
    setDisjoint, setSubset, setSuperset);

  TJsSetRecord = record
    Receiver: TGpJsValue;
    Size: Double;
    HasMethod, KeysMethod: TGpJsFunction;
    function Read(const B: TGpJsBuiltins; const AValue: TGpJsValue): Boolean;
    function Has(const AKey: TGpJsValue; out APresent: Boolean): Boolean;
  end;

function TJsSetRecord.Read(const B: TGpJsBuiltins; const AValue: TGpJsValue): Boolean;
begin
  Receiver := AValue;
  var Obj: IGpJsObject;
  if not TryAsObj(AValue, Obj) then
    Exit(False);
  var Prop: TGpJsValue;
  Obj.TryGet('size', Prop);
  if GpJsHasPendingThrow or not JsToNumber(Prop, Size) then
    Exit(False);
  if IsNan(Size) then
    Exit(False);
  if not IsInfinite(Size) and (Abs(Size) < 9007199254740992.0) then
    Size := Trunc(Size);
  if Size < 0 then
    Exit(B.FailWithError('RangeError', 'Set-like size must not be negative'));
  Result := Obj.TryGet('has', Prop) and TryAsFunc(Prop, HasMethod) and
    Obj.TryGet('keys', Prop) and TryAsFunc(Prop, KeysMethod);
end;

function TJsSetRecord.Has(const AKey: TGpJsValue; out APresent: Boolean): Boolean;
begin
  var Value: TGpJsValue;
  Result := TGpJsEvaluator.CallFunction(HasMethod, Receiver, [AKey], Value);
  APresent := Value.ToBoolean;
end;

function SetOperation(const B: TGpJsBuiltins; const AProto: IGpJsObject;
  const AOperation: TJsSetOperation; const AThis, AOther: TGpJsValue;
  out AResult: TGpJsValue): Boolean;
begin
  AResult := TGpJsValue.MakeUndefined;
  var Source: TJsSetData;
  var Other: TJsSetRecord;
  if not ReceiverSetData(AThis, Source) or not Other.Read(B, AOther) then
    Exit(False);
  var ThisIsSmaller := Source.Present <= Other.Size;
  AResult := TGpJsValue.MakeBoolean(False);
  if ((AOperation = setSubset) and not ThisIsSmaller) or
    ((AOperation = setSuperset) and (Source.Present < Other.Size)) then
    Exit(True);

  var VisitThis := (AOperation = setSubset) or (ThisIsSmaller and
    (AOperation in [setIntersection, setDifference, setDisjoint]));
  var Iter: TJsBuiltinIterator;
  // Union and symmetricDifference obtain the iterator before copying this.
  if (AOperation in [setUnion, setSymmetricDifference]) and
    not Iter.Open(Other.Receiver, Other.KeysMethod) then
    Exit(False);
  var Output: TJsSetData := nil;
  if AOperation in [setUnion, setIntersection, setDifference, setSymmetricDifference] then
  begin
    var Obj := NewPlainObject(AProto);
    Output := TJsSetData.Create;
    Obj.SetInternalData(Output);
    AResult := TGpJsValue.MakeObject(Obj);
    if AOperation <> setIntersection then
    begin
      Output.Items := Copy(Source.Items);
      Output.Present := Source.Present;
    end;
  end;

  if VisitThis then
  begin
    // Difference walks the copy; the other operations observe live mutations.
    var Data := Source;
    if AOperation = setDifference then
      Data := Output;
    var Index := 0;
    while Index < Length(Data.Items) do
    begin
      if Data.Items[Index].HasValue then
      begin
        var Key := Data.Items[Index].Value;
        var Present: Boolean;
        if not Other.Has(Key, Present) then
          Exit(False);
        case AOperation of
          setDifference:
            if Present then
              Output.RemoveAt(Index);
          setIntersection:
            if Present then
              Output.Add(Key);
          setSubset:
            if not Present then
              Exit(True);
          setDisjoint:
            if Present then
              Exit(True);
        end;
      end;
      Inc(Index);
    end;
  end
  else
  begin
    if not (AOperation in [setUnion, setSymmetricDifference]) and
      not Iter.Open(Other.Receiver, Other.KeysMethod) then
      Exit(False);
    while True do
    begin
      var Key: TGpJsValue;
      var Done: Boolean;
      if (GpJsCurrentGCHeap <> nil) and GpJsCurrentGCHeap.ExecutionExpired then
        Exit(False);
      if not Iter.Step(Key, Done) then
        Exit(False);
      if Done then
        Break;
      case AOperation of
        setUnion: Output.Add(Key);
        setDifference: Output.RemoveAt(Output.Find(Key));
        setIntersection:
          if Source.Find(Key) >= 0 then
            Output.Add(Key);
        setSymmetricDifference:
          if Source.Find(Key) >= 0 then
            Output.RemoveAt(Output.Find(Key))
          else
            Output.Add(Key);
        setSuperset:
          if Source.Find(Key) < 0 then
            Exit(Iter.Close);
        setDisjoint:
          if Source.Find(Key) >= 0 then
            Exit(Iter.Close);
      end;
    end;
  end;
  if Output = nil then
    AResult := TGpJsValue.MakeBoolean(True);
  Result := True;
end;

type
  TJsGroup = record
    Key: TGpJsValue;
    Items: TArray<TGpJsValue>;
  end;

function GroupBy(const B: TGpJsBuiltins; const AItems, ACallback: TGpJsValue;
  const AMapResult: Boolean; out AResult: TGpJsValue): Boolean;
begin
  AResult := TGpJsValue.MakeUndefined;
  var Method, Boxed: TGpJsValue;
  var Iterable: IGpJsObject;
  var Callback, IteratorMethod: TGpJsFunction;
  if AItems.IsNullish or not TryAsFunc(ACallback, Callback) or
    not ToObjectVal(B, AItems, Boxed) or not TryAsObj(Boxed, Iterable) or
    not Iterable.TryGetByKey(GpJsWellKnownSymbol('iterator'), Method) or
    not TryAsFunc(Method, IteratorMethod) then
    Exit(False);
  var Iter: TJsBuiltinIterator;
  if not Iter.Open(AItems, IteratorMethod) then
    Exit(False);
  var Groups: TArray<TJsGroup>;
  var Index: Int64 := 0;
  while True do
  begin
    var Item, Key: TGpJsValue;
    var Done: Boolean;
    if (GpJsCurrentGCHeap <> nil) and GpJsCurrentGCHeap.ExecutionExpired then
      Exit(False);
    if Index >= 9007199254740991 then
    begin
      B.FailWithError('TypeError', 'Too many items to group');
      CloseIteratorValue(Iter.Obj);
      Exit(False);
    end;
    if not Iter.Step(Item, Done) then
      Exit(False);
    if Done then
      Break;
    if not TGpJsEvaluator.CallFunction(Callback, TGpJsValue.MakeUndefined,
      [Item, TGpJsValue.MakeNumber(Index)], Key) or
      (not AMapResult and not JsToPropertyKey(Key, Key)) then
    begin
      CloseIteratorValue(Iter.Obj);
      Exit(False);
    end;
    var GroupIndex := 0;
    while (GroupIndex < Length(Groups)) and not SameValueZero(Groups[GroupIndex].Key, Key) do
      Inc(GroupIndex);
    if GroupIndex = Length(Groups) then
    begin
      SetLength(Groups, GroupIndex + 1);
      Groups[GroupIndex].Key := CanonicalCollectionKey(Key);
    end;
    var Count := Length(Groups[GroupIndex].Items);
    SetLength(Groups[GroupIndex].Items, Count + 1);
    Groups[GroupIndex].Items[Count] := Item;
    Inc(Index);
  end;

  var Obj: IGpJsObject;
  if AMapResult then
  begin
    Obj := NewPlainObject(B.MapPrototype);
    var Data := TJsMapData.Create;
    Obj.SetInternalData(Data);
    for var Group in Groups do
      Data.Put(Group.Key, MakeArrayVal(B, Group.Items), -1);
  end
  else
  begin
    Obj := NewPlainObject(nil);
    for var Group in Groups do
      Obj.DefineOwnByKey(Group.Key, MakeArrayVal(B, Group.Items), True, True, True);
  end;
  AResult := TGpJsValue.MakeObject(Obj);
  Result := True;
end;

// Weak entries are holder objects, not records in an array:
// copying a managed TGpWeak record (array compaction) copies its
// interface field strongly, defeating the weak hold (verified by
// probe: first-entry keys survived collection). A class field
// addressed in place keeps true [weak] semantics.
type
  TJsWeakMapEntry = class
  public
    Key: TGpWeak<IGpJsObject>;
    SymbolId: Int64;
    Value: TGpJsValue;
  end;

  TJsWeakMapData = class(TGpJsTracedInternalData)
  public
    Entries: TArray<TJsWeakMapEntry>;
    destructor Destroy; override;
    procedure Prune;
    function Find(const AKey: TGpJsValue): Integer;
    procedure Put(const AKey, AValue: TGpJsValue; const AIndex: Integer);
    procedure TraceGC(const ATracer: IGpJsGCTracer); override;
    procedure ClearGCRefs; override;
  end;

destructor TJsWeakMapData.Destroy;
var
  E: TJsWeakMapEntry;
begin
  for E in Entries do
    E.Free;
  inherited Destroy;
end;

procedure TJsWeakMapData.Prune;
var
  I, W: Integer;
  LiveObj: IGpJsObject;
begin
  W := 0;
  for I := 0 to High(Entries) do
    if (Entries[I].SymbolId <> 0) or Entries[I].Key.TryGet(LiveObj) then
    begin
      Entries[W] := Entries[I];
      Inc(W);
    end
    else
      Entries[I].Free;
  SetLength(Entries, W);
end;

function CanBeHeldWeakly(const AKey: TGpJsValue): Boolean;
begin
  Result := AKey.IsObject or (AKey.IsSymbol and not AKey.SymbolRegistered);
end;

function TJsWeakMapData.Find(const AKey: TGpJsValue): Integer;
var
  I: Integer;
  KeyObj, LiveObj: IGpJsObject;
begin
  if not CanBeHeldWeakly(AKey) then
    Exit(-1);
  Prune;
  TryAsObj(AKey, KeyObj);
  for I := 0 to High(Entries) do
    if (AKey.IsSymbol and (Entries[I].SymbolId = AKey.SymbolId)) or
      ((KeyObj <> nil) and Entries[I].Key.TryGet(LiveObj) and (LiveObj = KeyObj)) then
      Exit(I);
  Result := -1;
end;

procedure TJsWeakMapData.Put(const AKey, AValue: TGpJsValue; const AIndex: Integer);
begin
  var Index := AIndex;
  if Index < 0 then
  begin
    Index := Length(Entries);
    SetLength(Entries, Index + 1);
    Entries[Index] := TJsWeakMapEntry.Create;
    var KeyObj: IGpJsObject;
    if TryAsObj(AKey, KeyObj) then
      Entries[Index].Key.Reset(KeyObj)
    else
      Entries[Index].SymbolId := AKey.SymbolId;
  end;
  Entries[Index].Value := AValue;
  if AKey.IsSymbol then
    NotifyStore(AValue);
end;

procedure TJsWeakMapData.TraceGC(const ATracer: IGpJsGCTracer);
begin
  // Symbols currently have identity IDs but no collectible heap cell.
  for var Entry in Entries do
    if Entry.SymbolId <> 0 then
      ATracer.VisitValue(Entry.Value);
end;

procedure TJsWeakMapData.ClearGCRefs;
var
  E: TJsWeakMapEntry;
begin
  for E in Entries do
    E.Free;
  Entries := nil;
end;

type
  TJsWeakSetEntry = class
  public
    Key: TGpWeak<IGpJsObject>;
    SymbolId: Int64;
  end;

  TJsWeakSetData = class(TGpJsInternalData)
  public
    Keys: TArray<TJsWeakSetEntry>;
    destructor Destroy; override;
    procedure Prune;
    function Find(const AKey: TGpJsValue): Integer;
    procedure ClearGCRefs; override;
  end;

destructor TJsWeakSetData.Destroy;
var
  E: TJsWeakSetEntry;
begin
  for E in Keys do
    E.Free;
  inherited Destroy;
end;

procedure TJsWeakSetData.Prune;
var
  I, W: Integer;
  LiveObj: IGpJsObject;
begin
  W := 0;
  for I := 0 to High(Keys) do
    if (Keys[I].SymbolId <> 0) or Keys[I].Key.TryGet(LiveObj) then
    begin
      Keys[W] := Keys[I];
      Inc(W);
    end
    else
      Keys[I].Free;
  SetLength(Keys, W);
end;

function TJsWeakSetData.Find(const AKey: TGpJsValue): Integer;
var
  I: Integer;
  KeyObj, LiveObj: IGpJsObject;
begin
  if not CanBeHeldWeakly(AKey) then
    Exit(-1);
  Prune;
  TryAsObj(AKey, KeyObj);
  for I := 0 to High(Keys) do
    if (AKey.IsSymbol and (Keys[I].SymbolId = AKey.SymbolId)) or
      ((KeyObj <> nil) and Keys[I].Key.TryGet(LiveObj) and (LiveObj = KeyObj)) then
      Exit(I);
  Result := -1;
end;

procedure TJsWeakSetData.ClearGCRefs;
var
  E: TJsWeakSetEntry;
begin
  for E in Keys do
    E.Free;
  Keys := nil;
end;

function ReceiverWeakMapData(const AThis: TGpJsValue;
  out AData: TJsWeakMapData): Boolean;
var
  O: IGpJsObject;
begin
  Result := TryAsObj(AThis, O) and (O.GetInternalData is TJsWeakMapData);
  if Result then
    AData := TJsWeakMapData(O.GetInternalData)
  else
    AData := nil;
end;

function ReceiverWeakSetData(const AThis: TGpJsValue;
  out AData: TJsWeakSetData): Boolean;
var
  O: IGpJsObject;
begin
  Result := TryAsObj(AThis, O) and (O.GetInternalData is TJsWeakSetData);
  if Result then
    AData := TJsWeakSetData(O.GetInternalData)
  else
    AData := nil;
end;

type
  TJsIteratorConsumer = (icToArray, icForEach, icEvery, icSome, icFind, icReduce,
    icJoin, icIncludes);
  TJsIteratorTransform = (itMap, itFilter, itTake, itDrop, itFlatMap, itConcat,
    itChunks, itWindows, itZip, itZipKeyed);
  TJsZipMode = (zmShortest, zmLongest, zmStrict);

  TJsIteratorInput = record
    Iterable, OpenMethod: TGpJsValue;
  end;

  TJsZipEntry = record
    Iterator: TJsBuiltinIterator;
    Key, Padding: TGpJsValue;
  end;

  TJsWrappedIteratorData = class(TGpJsTracedInternalData)
  public
    Iterator, NextMethod: TGpJsValue;
    procedure TraceGC(const ATracer: IGpJsGCTracer); override;
    procedure ClearGCRefs; override;
  end;

  TJsIteratorHelperData = class(TGpJsTracedInternalData)
  public
    Source, Inner: TJsBuiltinIterator;
    Callback: TGpJsValue;
    Operation: TJsIteratorTransform;
    Remaining: Double;
    Index: Int64;
    Inputs: TArray<TJsIteratorInput>;
    ZipEntries: TArray<TJsZipEntry>;
    ZipMode: TJsZipMode;
    Buffer: TList<TGpJsValue>;
    AllowPartial: Boolean;
    Started, Running, Completed: Boolean;
    destructor Destroy; override;
    procedure TraceGC(const ATracer: IGpJsGCTracer); override;
    procedure ClearGCRefs; override;
    function Advance(const B: TGpJsBuiltins; out AValue: TGpJsValue;
      out ADone: Boolean): Boolean;
    function AdvanceConcat(out AValue: TGpJsValue; out ADone: Boolean): Boolean;
    function AdvanceChunk(const B: TGpJsBuiltins; out AValue: TGpJsValue;
      out ADone: Boolean): Boolean;
    function AdvanceZip(const B: TGpJsBuiltins; out AValue: TGpJsValue;
      out ADone: Boolean): Boolean;
    function CloseZip: Boolean;
    function Close: Boolean;
  end;

function MakeIteratorResult(const B: TGpJsBuiltins; const AValue: TGpJsValue;
  const ADone: Boolean): TGpJsValue;
begin
  var Obj := NewPlainObject(B.FObjectProto);
  DefData(Obj, 'value', AValue, True, True, True);
  DefData(Obj, 'done', TGpJsValue.MakeBoolean(ADone), True, True, True);
  Result := TGpJsValue.MakeObject(Obj);
end;

function OpenFlattenableIterator(const B: TGpJsBuiltins; const AValue: TGpJsValue;
  const AAllowString: Boolean; out AIter: TJsBuiltinIterator): Boolean;
begin
  AIter.Value := AValue;
  if AAllowString and AValue.IsString then
    AIter.Obj := B.FStringProto
  else if not TryAsObj(AValue, AIter.Obj) then
    Exit(False);
  var Method: TGpJsValue;
  AIter.Obj.GetWithReceiver(GpJsWellKnownSymbol('iterator'), AValue, Method);
  if GpJsHasPendingThrow then
    Exit(False);
  if not Method.IsNullish then
  begin
    var Fn: TGpJsFunction;
    Exit(TryAsFunc(Method, Fn) and AIter.Open(AValue, Fn));
  end;
  if AValue.IsString then
    Exit(False);
  GetPropKey(AIter.Obj, TGpJsValue.MakeString('next'), AIter.NextMethod);
  Result := not GpJsHasPendingThrow;
end;

procedure TJsIteratorHelperData.TraceGC(const ATracer: IGpJsGCTracer);
begin
  ATracer.VisitValue(Source.Value);
  ATracer.VisitValue(Source.NextMethod);
  ATracer.VisitValue(Inner.Value);
  ATracer.VisitValue(Inner.NextMethod);
  ATracer.VisitValue(Callback);
  for var Input in Inputs do
  begin
    ATracer.VisitValue(Input.Iterable);
    ATracer.VisitValue(Input.OpenMethod);
  end;
  for var Entry in ZipEntries do
  begin
    ATracer.VisitValue(Entry.Iterator.Value);
    ATracer.VisitValue(Entry.Iterator.NextMethod);
    ATracer.VisitValue(Entry.Key);
    ATracer.VisitValue(Entry.Padding);
  end;
  if Buffer <> nil then
    for var Item in Buffer do
      ATracer.VisitValue(Item);
end;

destructor TJsIteratorHelperData.Destroy;
begin
  Buffer.Free;
  inherited;
end;

procedure TJsIteratorHelperData.ClearGCRefs;
begin
  Source := Default(TJsBuiltinIterator);
  Inner := Default(TJsBuiltinIterator);
  Callback := TGpJsValue.MakeUndefined;
  Inputs := nil;
  ZipEntries := nil;
  FreeAndNil(Buffer);
end;

function TJsIteratorHelperData.Close: Boolean;
begin
  if Operation in [itZip, itZipKeyed] then
    Exit(CloseZip);
  if Source.Obj = nil then
    Exit(True);
  if (Inner.Obj <> nil) and not Inner.Close then
  begin
    if not GpJsHasPendingThrow then
      GpJsTypeError('Iterator return failed');
    CloseIteratorValue(Source.Obj);
    Exit(False);
  end;
  Result := Source.Close;
end;

function TJsIteratorHelperData.Advance(const B: TGpJsBuiltins;
  out AValue: TGpJsValue; out ADone: Boolean): Boolean;
begin
  AValue := TGpJsValue.MakeUndefined;
  ADone := True;
  if Operation = itConcat then
    Exit(AdvanceConcat(AValue, ADone));
  if Operation in [itZip, itZipKeyed] then
    Exit(AdvanceZip(B, AValue, ADone));
  if Source.Obj = nil then
    Exit(True);
  if Operation in [itChunks, itWindows] then
    Exit(AdvanceChunk(B, AValue, ADone));
  if (Operation = itTake) and (Remaining = 0) then
    Exit(Source.Close);
  while True do
  begin
    if Inner.Obj <> nil then
    begin
      if not Inner.Step(AValue, ADone) then
      begin
        if not GpJsHasPendingThrow then
          GpJsTypeError('Inner iterator next failed');
        CloseIteratorValue(Source.Obj);
        Exit(False);
      end;
      if not ADone then
        Exit(True);
      Inner := Default(TJsBuiltinIterator);
    end;
    var Skip := (Operation = itDrop) and (Remaining > 0);
    var Item: TGpJsValue;
    if not Source.Step(Item, ADone, Skip) then
      Exit(False);
    if ADone then
      Exit(True);
    if Skip then
    begin
      Remaining := Remaining - 1;
      Continue;
    end;
    if Operation in [itTake, itDrop] then
    begin
      AValue := Item;
      if Operation = itTake then
        Remaining := Remaining - 1;
      Exit(True);
    end;
    var Mapped: TGpJsValue;
    if not CallValue(Callback, TGpJsValue.MakeUndefined,
      [Item, TGpJsValue.MakeNumber(Index)], Mapped) then
    begin
      CloseIteratorValue(Source.Obj);
      Exit(False);
    end;
    Inc(Index);
    case Operation of
      itMap:
        begin
          AValue := Mapped;
          Exit(True);
        end;
      itFilter:
        if Mapped.ToBoolean then
        begin
          AValue := Item;
          Exit(True);
        end;
      itFlatMap:
        if OpenFlattenableIterator(B, Mapped, False, Inner) then
        begin
          NotifyStore(Inner.Value);
          NotifyStore(Inner.NextMethod);
        end
        else
        begin
          if not GpJsHasPendingThrow then
            GpJsTypeError('Mapper result is not iterable');
          CloseIteratorValue(Source.Obj);
          Exit(False);
        end;
    end;
  end;
end;

function TJsIteratorHelperData.AdvanceConcat(out AValue: TGpJsValue;
  out ADone: Boolean): Boolean;
begin
  while True do
  begin
    if Source.Obj = nil then
    begin
      if Index >= Length(Inputs) then
      begin
        AValue := TGpJsValue.MakeUndefined;
        ADone := True;
        Exit(True);
      end;
      var Fn: TGpJsFunction;
      if not TryAsFunc(Inputs[Index].OpenMethod, Fn) or
        not Source.Open(Inputs[Index].Iterable, Fn) then
        Exit(False);
      NotifyStore(Source.Value);
      NotifyStore(Source.NextMethod);
      Inputs[Index] := Default(TJsIteratorInput);
      Inc(Index);
    end;
    if not Source.Step(AValue, ADone) then
      Exit(False);
    if not ADone then
      Exit(True);
    Source := Default(TJsBuiltinIterator);
  end;
end;

function TJsIteratorHelperData.AdvanceChunk(const B: TGpJsBuiltins; out AValue: TGpJsValue;
  out ADone: Boolean): Boolean;
begin
  if Buffer = nil then
    Buffer := TList<TGpJsValue>.Create;
  AValue := TGpJsValue.MakeUndefined;
  repeat
    var Item: TGpJsValue;
    if not Source.Step(Item, ADone) then
      Exit(False);
    if ADone then
    begin
      Source := Default(TJsBuiltinIterator);
      if AllowPartial and (Buffer.Count > 0) and (Buffer.Count < Remaining) then
      begin
        AValue := MakeArrayVal(B, Buffer.ToArray);
        Buffer.Clear;
        ADone := False;
      end;
      Exit(True);
    end;
    if Buffer.Count = Remaining then
      Buffer.Delete(0);
    Buffer.Add(Item);
    NotifyStore(Item);
  until Buffer.Count = Remaining;
  AValue := MakeArrayVal(B, Buffer.ToArray);
  if Operation = itChunks then
    Buffer.Clear;
  Result := True;
end;

function TJsIteratorHelperData.CloseZip: Boolean;
begin
  for var I := High(ZipEntries) downto 0 do
    if ZipEntries[I].Iterator.Obj <> nil then
    begin
      if GpJsHasPendingThrow then
        CloseIteratorValue(ZipEntries[I].Iterator.Obj)
      else if not ZipEntries[I].Iterator.Close and not GpJsHasPendingThrow then
        GpJsTypeError('Iterator return failed');
      ZipEntries[I].Iterator := Default(TJsBuiltinIterator);
    end;
  Result := not GpJsHasPendingThrow;
end;

function TJsIteratorHelperData.AdvanceZip(const B: TGpJsBuiltins; out AValue: TGpJsValue;
  out ADone: Boolean): Boolean;
begin
  AValue := TGpJsValue.MakeUndefined;
  ADone := True;
  var Items: TArray<TGpJsValue>;
  SetLength(Items, Length(ZipEntries));
  var AnyValue := False;
  var CheckingRest := False;
  for var I := 0 to High(ZipEntries) do
  begin
    if ZipEntries[I].Iterator.Obj = nil then
    begin
      Items[I] := ZipEntries[I].Padding;
      Continue;
    end;
    var StepDone: Boolean;
    if not ZipEntries[I].Iterator.Step(Items[I], StepDone, CheckingRest) then
    begin
      ZipEntries[I].Iterator := Default(TJsBuiltinIterator);
      if not GpJsHasPendingThrow then
        GpJsTypeError('Iterator next failed');
      Exit(CloseZip);
    end;
    if StepDone then
    begin
      ZipEntries[I].Iterator := Default(TJsBuiltinIterator);
      if ZipMode = zmShortest then
        Exit(CloseZip);
      Items[I] := ZipEntries[I].Padding;
    end;
    if ZipMode = zmStrict then
    begin
      if I = 0 then
        CheckingRest := StepDone
      else if StepDone <> CheckingRest then
      begin
        GpJsTypeError('Iterators have different lengths');
        Exit(CloseZip);
      end;
    end;
    AnyValue := AnyValue or not StepDone;
  end;
  if not AnyValue then
    Exit(True);
  if Operation = itZipKeyed then
  begin
    var Obj := NewPlainObject(nil);
    for var I := 0 to High(Items) do
      Obj.DefineOwnByKey(ZipEntries[I].Key, Items[I], True, True, True);
    AValue := TGpJsValue.MakeObject(Obj);
  end
  else
    AValue := MakeArrayVal(B, Items);
  ADone := False;
  Result := True;
end;

function OpenZipIterable(const AValue: TGpJsValue; out AIter: TJsBuiltinIterator): Boolean;
begin
  var Obj: IGpJsObject;
  var Method: TGpJsValue;
  var Fn: TGpJsFunction;
  Result := TryAsObj(AValue, Obj) and
    Obj.TryGetByKey(GpJsWellKnownSymbol('iterator'), Method) and
    not GpJsHasPendingThrow and TryAsFunc(Method, Fn) and AIter.Open(AValue, Fn);
end;

function CreateIteratorZip(const B: TGpJsBuiltins; const AArgs: TArray<TGpJsValue>;
  const AOperation: TJsIteratorTransform; out AResult: TGpJsValue): Boolean;
var
  Data: TJsIteratorHelperData;

  function AppendIterator(const AValue, AKey: TGpJsValue): Boolean;
  begin
    var Iter: TJsBuiltinIterator;
    if not OpenFlattenableIterator(B, AValue, False, Iter) then
    begin
      if not GpJsHasPendingThrow then
        GpJsTypeError('Zip input is not an iterator object');
      Exit(False);
    end;
    SetLength(Data.ZipEntries, Length(Data.ZipEntries) + 1);
    Data.ZipEntries[High(Data.ZipEntries)].Iterator := Iter;
    Data.ZipEntries[High(Data.ZipEntries)].Key := AKey;
    Result := True;
  end;

begin
  AResult := TGpJsValue.MakeUndefined;
  var Iterables := ArgAt(AArgs, 0);
  var Obj: IGpJsObject;
  if not TryAsObj(Iterables, Obj) then
    Exit(False);
  var Options := ArgAt(AArgs, 1);
  var Padding := TGpJsValue.MakeUndefined;
  var Mode := zmShortest;
  if not Options.IsUndefined then
  begin
    var OptionsObj: IGpJsObject;
    if not TryAsObj(Options, OptionsObj) then
      Exit(False);
    var ModeValue: TGpJsValue;
    GetPropKey(OptionsObj, TGpJsValue.MakeString('mode'), ModeValue);
    if GpJsHasPendingThrow then
      Exit(False);
    if not ModeValue.IsUndefined then
    begin
      if not ModeValue.IsString then
        Exit(False);
      if ModeValue.StringValue = 'longest' then
        Mode := zmLongest
      else if ModeValue.StringValue = 'strict' then
        Mode := zmStrict
      else if ModeValue.StringValue <> 'shortest' then
        Exit(False);
    end;
    if Mode = zmLongest then
    begin
      GetPropKey(OptionsObj, TGpJsValue.MakeString('padding'), Padding);
      if GpJsHasPendingThrow or (not Padding.IsUndefined and not Padding.IsObject) then
        Exit(False);
    end;
  end;
  Data := TJsIteratorHelperData.Create;
  Data.Operation := AOperation;
  Data.ZipMode := Mode;
  try
    if AOperation = itZipKeyed then
    begin
      var Keys := Obj.OwnKeys;
      if GpJsHasPendingThrow then
        Exit(False);
      for var Key in Keys do
      begin
        var Prop: TGpJsProperty;
        var Present := Obj.TryGetOwnByKey(Key, Prop);
        if GpJsHasPendingThrow then
          Exit(False);
        if not Present or not Prop.Enumerable then
          Continue;
        var Item: TGpJsValue;
        GetPropKey(Obj, Key, Item);
        if GpJsHasPendingThrow or (not Item.IsUndefined and not AppendIterator(Item, Key)) then
          Exit(False);
      end;
    end
    else
    begin
      var Outer: TJsBuiltinIterator;
      if not OpenZipIterable(Iterables, Outer) then
        Exit(False);
      while True do
      begin
        var Item: TGpJsValue;
        var Done: Boolean;
        if not Outer.Step(Item, Done) then
        begin
          if not GpJsHasPendingThrow then
            GpJsTypeError('Input iterator next failed');
          Exit(False);
        end;
        if Done then
          Break;
        if not AppendIterator(Item, TGpJsValue.MakeUndefined) then
        begin
          Data.CloseZip;
          CloseIteratorValue(Outer.Obj);
          Exit(False);
        end;
      end;
    end;
    if Padding.IsObject then
    begin
      if AOperation = itZipKeyed then
      begin
        var PadObj: IGpJsObject;
        if not TryAsObj(Padding, PadObj) then
          Exit(False);
        for var I := 0 to High(Data.ZipEntries) do
        begin
          GetPropKey(PadObj, Data.ZipEntries[I].Key, Data.ZipEntries[I].Padding);
          if GpJsHasPendingThrow then
            Exit(False);
        end;
      end
      else
      begin
        var PadIter: TJsBuiltinIterator;
        if not OpenZipIterable(Padding, PadIter) then
        begin
          if not GpJsHasPendingThrow then
            GpJsTypeError('Zip padding is not iterable');
          Exit(False);
        end;
        var PadDone := False;
        for var I := 0 to High(Data.ZipEntries) do
        begin
          if not PadIter.Step(Data.ZipEntries[I].Padding, PadDone) then
          begin
            if not GpJsHasPendingThrow then
              GpJsTypeError('Padding iterator next failed');
            Exit(False);
          end;
          if PadDone then
            Break;
        end;
        if not PadDone and not PadIter.Close then
        begin
          if not GpJsHasPendingThrow then
            GpJsTypeError('Padding iterator return failed');
          Exit(False);
        end;
      end;
    end;
    var Helper := NewPlainObject(B.FIteratorHelperProto);
    Helper.SetInternalData(Data);
    Data := nil;
    AResult := TGpJsValue.MakeObject(Helper);
    Result := True;
  finally
    if Data <> nil then
    begin
      Data.CloseZip;
      Data.Free;
    end;
  end;
end;

procedure TJsWrappedIteratorData.TraceGC(const ATracer: IGpJsGCTracer);
begin
  ATracer.VisitValue(Iterator);
  ATracer.VisitValue(NextMethod);
end;

procedure TJsWrappedIteratorData.ClearGCRefs;
begin
  Iterator := TGpJsValue.MakeUndefined;
  NextMethod := TGpJsValue.MakeUndefined;
end;

function ConsumeIterator(const B: TGpJsBuiltins; const Operation: TJsIteratorConsumer;
  const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>; out AResult: TGpJsValue): Boolean;
begin
  AResult := TGpJsValue.MakeUndefined;
  var Iter: TJsBuiltinIterator;
  Iter.Value := AThis;
  if not TryAsObj(AThis, Iter.Obj) then
    Exit(False);
  var Separator: string := ',';
  if (Operation = icJoin) and not ArgAt(AArgs, 0).IsUndefined and
    not JsToString(ArgAt(AArgs, 0), Separator) then
  begin
    CloseIteratorValue(Iter.Obj);
    Exit(False);
  end;
  var Skip: Double := 0;
  if (Operation = icIncludes) and not ArgAt(AArgs, 1).IsUndefined then
  begin
    var Count := ArgAt(AArgs, 1);
    if not Count.IsNumber or IsNan(Count.Number) or
      (not IsInfinite(Count.Number) and
        (Abs(Count.Number) < 9007199254740992.0) and
        (Count.Number <> Trunc(Count.Number))) then
    begin
      B.FailWithError('TypeError', 'Iterator skip count must be an integral Number');
      CloseIteratorValue(Iter.Obj);
      Exit(False);
    end;
    Skip := Count.Number;
    if (Skip < 0) or ((Skip > 9007199254740991.0) and not IsInfinite(Skip)) then
    begin
      B.FailWithError('RangeError', 'Iterator skip count is out of range');
      CloseIteratorValue(Iter.Obj);
      Exit(False);
    end;
  end;
  var Callback: TGpJsFunction := nil;
  if not (Operation in [icToArray, icJoin, icIncludes]) and
    not TryAsFunc(ArgAt(AArgs, 0), Callback) then
  begin
    B.FailWithError('TypeError', 'Iterator callback must be callable');
    CloseIteratorValue(Iter.Obj);
    Exit(False);
  end;
  GetPropKey(Iter.Obj, TGpJsValue.MakeString('next'), Iter.NextMethod);
  if GpJsHasPendingThrow then
    Exit(False);

  var Index: Int64 := 0;
  var Accumulator := ArgAt(AArgs, 1);
  var NeedInitial := (Operation = icReduce) and (Length(AArgs) < 2);
  var Items: TList<TGpJsValue> := nil;
  var Text: TStringBuilder := nil;
  try
    case Operation of
      icToArray: Items := TList<TGpJsValue>.Create;
      icJoin: Text := TStringBuilder.Create;
    end;
    while True do
    begin
      var Item, CallResult: TGpJsValue;
      var Done: Boolean;
      if not Iter.Step(Item, Done, Skip > 0) then
        Exit(False);
      if Done then
        Break;
      if Operation = icToArray then
        Items.Add(Item)
      else if Operation = icJoin then
      begin
        if Index > 0 then
          Text.Append(Separator);
        if not Item.IsNullish then
        begin
          var Part: string;
          if not JsToString(Item, Part) then
          begin
            CloseIteratorValue(Iter.Obj);
            Exit(False);
          end;
          Text.Append(Part);
        end;
      end
      else if Operation = icIncludes then
      begin
        if Skip > 0 then
          Skip := Skip - 1
        else if SameValueZero(Item, ArgAt(AArgs, 0)) then
        begin
          AResult := TGpJsValue.MakeBoolean(True);
          Exit(Iter.Close);
        end;
      end
      else if NeedInitial then
      begin
        Accumulator := Item;
        NeedInitial := False;
      end
      else
      begin
        var CallArgs: TArray<TGpJsValue>;
        if Operation = icReduce then
          CallArgs := [Accumulator, Item, TGpJsValue.MakeNumber(Index)]
        else
          CallArgs := [Item, TGpJsValue.MakeNumber(Index)];
        if not TGpJsEvaluator.CallFunction(Callback, TGpJsValue.MakeUndefined,
          CallArgs, CallResult) then
        begin
          CloseIteratorValue(Iter.Obj);
          Exit(False);
        end;
        case Operation of
          icReduce: Accumulator := CallResult;
          icEvery, icSome, icFind:
            begin
              var Truthy := CallResult.ToBoolean;
              if Truthy = (Operation <> icEvery) then
              begin
                if Operation = icFind then
                  AResult := Item
                else
                  AResult := TGpJsValue.MakeBoolean(Truthy);
                Exit(Iter.Close);
              end;
            end;
        end;
      end;
      Inc(Index);
    end;
    case Operation of
      icToArray: AResult := MakeArrayVal(B, Items.ToArray);
      icJoin: AResult := TGpJsValue.MakeString(Text.ToString);
      icEvery: AResult := TGpJsValue.MakeBoolean(True);
      icSome, icIncludes: AResult := TGpJsValue.MakeBoolean(False);
      icReduce:
        begin
          if NeedInitial then
            Exit(False);
          AResult := Accumulator;
        end;
    end;
    Result := True;
  finally
    Items.Free;
    Text.Free;
  end;
end;

procedure TGpJsBuiltins.InstallIterator;

  procedure DefineZip(const AName: string; const AOperation: TJsIteratorTransform);
  begin
    DefMethod(FIteratorCtor, AName,
      function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
        out AResult: TGpJsValue): Boolean
      begin
        Result := CreateIteratorZip(Self, AArgs, AOperation, AResult);
      end, 1);
  end;

  procedure DefineTransform(const AName: string; const AOperation: TJsIteratorTransform);
  begin
    DefMethod(FIteratorProto, AName,
      function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
        out AResult: TGpJsValue): Boolean
      begin
        var Iter: TJsBuiltinIterator;
        if not TryAsObj(AThis, Iter.Obj) then
          Exit(False);
        Iter.Value := AThis;
        var Arg := ArgAt(AArgs, 0);
        var Limit: Double := 0;
        var AllowPartial := AOperation = itChunks;
        if AOperation in [itChunks, itWindows] then
        begin
          Limit := Arg.Number;
          var ErrorClass := '';
          if not Arg.IsNumber or IsNan(Limit) or IsInfinite(Limit) or
            ((Abs(Limit) < 9007199254740992.0) and (Limit <> Trunc(Limit))) then
            ErrorClass := 'TypeError'
          else if (Limit < 1) or (Limit > High(Cardinal)) then
            ErrorClass := 'RangeError'
          else if AOperation = itWindows then
          begin
            var Undersized := ArgAt(AArgs, 1);
            AllowPartial := Undersized.IsString and (Undersized.StringValue = 'allow-partial');
            if not AllowPartial and not Undersized.IsUndefined and
              (not Undersized.IsString or (Undersized.StringValue <> 'only-full')) then
              ErrorClass := 'TypeError';
          end;
          if ErrorClass <> '' then
          begin
            Self.FailWithError(ErrorClass, 'Invalid iterator chunk or window arguments');
            CloseIteratorValue(Iter.Obj);
            Exit(False);
          end;
        end
        else if AOperation in [itTake, itDrop] then
        begin
          if not JsToNumber(Arg, Limit) then
          begin
            CloseIteratorValue(Iter.Obj);
            Exit(False);
          end;
          if not IsNan(Limit) and not IsInfinite(Limit) and
            (Abs(Limit) < 9007199254740992.0) then
            Limit := Trunc(Limit);
          if IsNan(Limit) or (Limit < 0) or
            ((Limit > 9007199254740991.0) and not IsInfinite(Limit)) then
          begin
            Self.FailWithError('RangeError', 'Iterator limit must be non-negative');
            CloseIteratorValue(Iter.Obj);
            Exit(False);
          end;
        end
        else
        begin
          var Fn: TGpJsFunction;
          if not TryAsFunc(Arg, Fn) then
          begin
            Self.FailWithError('TypeError', 'Iterator callback must be callable');
            CloseIteratorValue(Iter.Obj);
            Exit(False);
          end;
        end;
        GetPropKey(Iter.Obj, TGpJsValue.MakeString('next'), Iter.NextMethod);
        if GpJsHasPendingThrow then
          Exit(False);
        var Helper := NewPlainObject(Self.FIteratorHelperProto);
        var Data := TJsIteratorHelperData.Create;
        Data.Source := Iter;
        Data.Operation := AOperation;
        Data.Remaining := Limit;
        Data.AllowPartial := AllowPartial;
        if AOperation in [itMap, itFilter, itFlatMap] then
          Data.Callback := Arg;
        Helper.SetInternalData(Data);
        AResult := TGpJsValue.MakeObject(Helper);
        Result := True;
      end, 1);
  end;

  procedure DefineHelperMethod(const AName: string; const AReturn: Boolean);
  begin
    DefMethod(FIteratorHelperProto, AName,
      function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
        out AResult: TGpJsValue): Boolean
      begin
        var Obj: IGpJsObject;
        if not TryAsObj(AThis, Obj) or not (Obj.GetInternalData is TJsIteratorHelperData) then
          Exit(False);
        var Data := TJsIteratorHelperData(Obj.GetInternalData);
        if Data.Completed then
        begin
          AResult := MakeIteratorResult(Self, TGpJsValue.MakeUndefined, True);
          Exit(True);
        end;
        if Data.Running then
          Exit(False);
        if AReturn and not Data.Started then
          Data.Completed := True;
        Data.Started := True;
        Data.Running := True;
        var Value := TGpJsValue.MakeUndefined;
        var Done := True;
        Result := False;
        try
          if AReturn then
            Result := Data.Close
          else
            Result := Data.Advance(Self, Value, Done);
          if Result then
            AResult := MakeIteratorResult(Self, Value, Done);
        finally
          if Done or not Result then
          begin
            Data.Completed := True;
            Data.ClearGCRefs;
          end;
          Data.Running := False;
        end;
      end, 0);
  end;

  procedure DefineConsumer(const AName: string; const AOperation: TJsIteratorConsumer;
    const ALength: Integer);
  begin
    DefMethod(FIteratorProto, AName,
      function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
        out AResult: TGpJsValue): Boolean
      begin
        Result := ConsumeIterator(Self, AOperation, AThis, AArgs, AResult);
      end, ALength);
  end;

  procedure DefinePrototypeAccessor(const AKey, AValue: TGpJsValue; const AName: string);
  begin
    FIteratorProto.DefineAccessorByKey(AKey,
      NativeVal('get ' + AName,
        function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
          out AResult: TGpJsValue): Boolean
        begin
          AResult := AValue;
          Result := True;
        end, 0),
      NativeVal('set ' + AName,
        function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
          out AResult: TGpJsValue): Boolean
        begin
          AResult := TGpJsValue.MakeUndefined;
          var Obj: IGpJsObject;
          if not TryAsObj(AThis, Obj) or (Obj = Self.FIteratorProto) then
            Exit(False);
          var Own: TGpJsProperty;
          if Obj.TryGetOwnByKey(AKey, Own) then
            Exit(Obj.SetByKey(AKey, ArgAt(AArgs, 0)));
          Result := Obj.DefineOwnByKey(AKey, ArgAt(AArgs, 0), True, True, True);
        end, 1), False, True);
  end;

  procedure DefineWrapperMethod(const AName: string; const AReturn: Boolean);
  begin
    DefMethod(FWrapIteratorProto, AName,
      function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
        out AResult: TGpJsValue): Boolean
      begin
        var Obj: IGpJsObject;
        if not TryAsObj(AThis, Obj) or not (Obj.GetInternalData is TJsWrappedIteratorData) then
          Exit(False);
        var Data := TJsWrappedIteratorData(Obj.GetInternalData);
        var Method := Data.NextMethod;
        if AReturn then
        begin
          if not TryAsObj(Data.Iterator, Obj) then
            Exit(False);
          GetPropKey(Obj, TGpJsValue.MakeString('return'), Method);
          if GpJsHasPendingThrow then
            Exit(False);
          if Method.IsNullish then
          begin
            AResult := MakeIteratorResult(Self, TGpJsValue.MakeUndefined, True);
            Exit(True);
          end;
        end;
        var Fn: TGpJsFunction;
        Result := TryAsFunc(Method, Fn) and
          TGpJsEvaluator.CallFunction(Fn, Data.Iterator, nil, AResult);
      end, 0);
  end;

begin
  FIteratorProto := NewPlainObject(FObjectProto);
  FIteratorCtor := NativeObj('Iterator',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    begin
      var NewTarget := GpJsNativeNewTarget;
      if not NewTarget.IsObject or
        JsSameValue(NewTarget, TGpJsValue.MakeObject(Self.FIteratorCtor)) then
        Exit(False);
      AResult := AThis;
      Result := True;
    end, 0, True, FFunctionProto);
  DefData(FIteratorCtor, 'prototype', TGpJsValue.MakeObject(FIteratorProto), False, False, False);
  DefinePrototypeAccessor(TGpJsValue.MakeString('constructor'),
    TGpJsValue.MakeObject(FIteratorCtor), 'constructor');
  DefinePrototypeAccessor(GpJsWellKnownSymbol('toStringTag'),
    TGpJsValue.MakeString('Iterator'), '[Symbol.toStringTag]');
  DefMethodByKey(FIteratorProto, GpJsWellKnownSymbol('iterator'), '[Symbol.iterator]',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    begin
      AResult := AThis;
      Result := True;
    end, 0);

  FWrapIteratorProto := NewPlainObject(FIteratorProto);
  DefineWrapperMethod('next', False);
  DefineWrapperMethod('return', True);
  DefMethod(FIteratorCtor, 'from',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    begin
      var Iter: TJsBuiltinIterator;
      if not OpenFlattenableIterator(Self, ArgAt(AArgs, 0), True, Iter) then
        Exit(False);
      if ProtoChainHas(Iter.Obj, Self.FIteratorProto) then
      begin
        AResult := Iter.Value;
        Exit(True);
      end;
      if GpJsHasPendingThrow then
        Exit(False);
      var Wrapper := NewPlainObject(Self.FWrapIteratorProto);
      var Data := TJsWrappedIteratorData.Create;
      Data.Iterator := Iter.Value;
      Data.NextMethod := Iter.NextMethod;
      Wrapper.SetInternalData(Data);
      AResult := TGpJsValue.MakeObject(Wrapper);
      Result := True;
    end, 1);
  DefineConsumer('toArray', icToArray, 0);
  DefineConsumer('forEach', icForEach, 1);
  DefineConsumer('every', icEvery, 1);
  DefineConsumer('some', icSome, 1);
  DefineConsumer('find', icFind, 1);
  DefineConsumer('reduce', icReduce, 1);
  DefineConsumer('join', icJoin, 1);
  DefineConsumer('includes', icIncludes, 1);
  FIteratorHelperProto := NewPlainObject(FIteratorProto);
  FIteratorHelperProto.DefineOwnByKey(GpJsWellKnownSymbol('toStringTag'),
    TGpJsValue.MakeString('Iterator Helper'), False, False, True);
  DefineHelperMethod('next', False);
  DefineHelperMethod('return', True);
  DefineTransform('map', itMap);
  DefineTransform('filter', itFilter);
  DefineTransform('take', itTake);
  DefineTransform('drop', itDrop);
  DefineTransform('flatMap', itFlatMap);
  DefineTransform('chunks', itChunks);
  DefineTransform('windows', itWindows);
  DefineZip('zip', itZip);
  DefineZip('zipKeyed', itZipKeyed);
  DefMethod(FIteratorCtor, 'concat',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    begin
      var Inputs: TArray<TJsIteratorInput>;
      SetLength(Inputs, Length(AArgs));
      for var I := 0 to High(AArgs) do
      begin
        var Obj: IGpJsObject;
        if not TryAsObj(AArgs[I], Obj) then
          Exit(False);
        var Method: TGpJsValue;
        var Fn: TGpJsFunction;
        GetPropKey(Obj, GpJsWellKnownSymbol('iterator'), Method);
        if GpJsHasPendingThrow or not TryAsFunc(Method, Fn) then
          Exit(False);
        Inputs[I].Iterable := AArgs[I];
        Inputs[I].OpenMethod := Method;
      end;
      var Helper := NewPlainObject(Self.FIteratorHelperProto);
      var Data := TJsIteratorHelperData.Create;
      Data.Operation := itConcat;
      Data.Inputs := Inputs;
      Helper.SetInternalData(Data);
      AResult := TGpJsValue.MakeObject(Helper);
      Result := True;
    end, 0);
  FSnapshotProtos[skArray] := MakeSnapshotPrototype(Self, skArray, 'Array Iterator');
  FSnapshotProtos[skString] := MakeSnapshotPrototype(Self, skString, 'String Iterator');
  FSnapshotProtos[skRegExpString] := MakeSnapshotPrototype(Self, skRegExpString,
    'RegExp String Iterator');
end;

procedure TGpJsBuiltins.InstallMapSet;
var
  MP, SP: IGpJsObject;

  procedure AddUpsertMethod(const AProto: IGpJsObject; const AName: string;
    const AWeak, AComputed: Boolean);
  begin
    DefMethod(AProto, AName,
      function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
        out AResult: TGpJsValue): Boolean
      begin
        AResult := TGpJsValue.MakeUndefined;
        var Map: TJsMapData := nil;
        var WeakMap: TJsWeakMapData := nil;
        if AWeak then
        begin
          if not ReceiverWeakMapData(AThis, WeakMap) then
            Exit(False);
        end
        else if not ReceiverMapData(AThis, Map) then
          Exit(False);
        var Key := CanonicalCollectionKey(ArgAt(AArgs, 0));
        if AWeak and not CanBeHeldWeakly(Key) then
          Exit(False);
        var Callback: TGpJsFunction := nil;
        var Value := ArgAt(AArgs, 1);
        if AComputed and not TryAsFunc(Value, Callback) then
          Exit(False);
        var Index: Integer;
        if WeakMap <> nil then
          Index := WeakMap.Find(Key)
        else
          Index := Map.Find(Key);
        if Index >= 0 then
        begin
          if WeakMap <> nil then
            AResult := WeakMap.Entries[Index].Value
          else
            AResult := Map.Entries[Index].Value;
          Exit(True);
        end;
        if AComputed and not TGpJsEvaluator.CallFunction(Callback,
          TGpJsValue.MakeUndefined, [Key], Value) then
          Exit(False);
        // The callback can insert this key itself. Replace its value in place.
        if WeakMap <> nil then
          WeakMap.Put(Key, Value, WeakMap.Find(Key))
        else
          Map.Put(Key, Value, Map.Find(Key));
        AResult := Value;
        Result := True;
      end, 2);
  end;

  procedure AddWeakMapMethods(const AProto: IGpJsObject);
  begin
    DefMethod(AProto, 'set',
      function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
        out AResult: TGpJsValue): Boolean
      var
        D: TJsWeakMapData;
      begin
        AResult := TGpJsValue.MakeUndefined;
        if not ReceiverWeakMapData(AThis, D) then
          Exit(False);
        var Key := ArgAt(AArgs, 0);
        if not CanBeHeldWeakly(Key) then
          Exit(False);
        D.Put(Key, ArgAt(AArgs, 1), D.Find(Key));
        AResult := AThis;
        Result := True;
      end, 2);
    DefMethod(AProto, 'get',
      function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
        out AResult: TGpJsValue): Boolean
      var
        D: TJsWeakMapData;
        Idx: Integer;
      begin
        AResult := TGpJsValue.MakeUndefined;
        if not ReceiverWeakMapData(AThis, D) then
          Exit(False);
        Idx := D.Find(ArgAt(AArgs, 0));
        if Idx >= 0 then
          AResult := D.Entries[Idx].Value;
        Result := True;
      end, 1);
    DefMethod(AProto, 'has',
      function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
        out AResult: TGpJsValue): Boolean
      var
        D: TJsWeakMapData;
      begin
        AResult := TGpJsValue.MakeBoolean(False);
        if not ReceiverWeakMapData(AThis, D) then
          Exit(False);
        AResult := TGpJsValue.MakeBoolean(D.Find(ArgAt(AArgs, 0)) >= 0);
        Result := True;
      end, 1);
    DefMethod(AProto, 'delete',
      function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
        out AResult: TGpJsValue): Boolean
      var
        D: TJsWeakMapData;
        Idx, I: Integer;
      begin
        AResult := TGpJsValue.MakeBoolean(False);
        if not ReceiverWeakMapData(AThis, D) then
          Exit(False);
        Idx := D.Find(ArgAt(AArgs, 0));
        if Idx < 0 then
        begin
          Result := True;
          Exit;
        end;
        var RemovedEntry := D.Entries[Idx];
        for I := Idx to High(D.Entries) - 1 do
          D.Entries[I] := D.Entries[I + 1];
        SetLength(D.Entries, Length(D.Entries) - 1);
        RemovedEntry.Free;
        AResult := TGpJsValue.MakeBoolean(True);
        Result := True;
      end, 1);
    AddUpsertMethod(AProto, 'getOrInsert', True, False);
    AddUpsertMethod(AProto, 'getOrInsertComputed', True, True);
  end;

  procedure AddWeakSetMethods(const AProto: IGpJsObject);
  begin
    DefMethod(AProto, 'add',
      function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
        out AResult: TGpJsValue): Boolean
      var
        D: TJsWeakSetData;
        KeyObj: IGpJsObject;
      begin
        AResult := TGpJsValue.MakeUndefined;
        if not ReceiverWeakSetData(AThis, D) then
          Exit(False);
        var Key := ArgAt(AArgs, 0);
        if not CanBeHeldWeakly(Key) then
          Exit(False);
        if D.Find(Key) < 0 then
        begin
          SetLength(D.Keys, Length(D.Keys) + 1);
          D.Keys[High(D.Keys)] := TJsWeakSetEntry.Create;
          if TryAsObj(Key, KeyObj) then
            D.Keys[High(D.Keys)].Key.Reset(KeyObj)
          else
            D.Keys[High(D.Keys)].SymbolId := Key.SymbolId;
        end;
        AResult := AThis;
        Result := True;
      end, 1);
    DefMethod(AProto, 'has',
      function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
        out AResult: TGpJsValue): Boolean
      var
        D: TJsWeakSetData;
      begin
        AResult := TGpJsValue.MakeBoolean(False);
        if not ReceiverWeakSetData(AThis, D) then
          Exit(False);
        AResult := TGpJsValue.MakeBoolean(D.Find(ArgAt(AArgs, 0)) >= 0);
        Result := True;
      end, 1);
    DefMethod(AProto, 'delete',
      function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
        out AResult: TGpJsValue): Boolean
      var
        D: TJsWeakSetData;
        Idx, I: Integer;
      begin
        AResult := TGpJsValue.MakeBoolean(False);
        if not ReceiverWeakSetData(AThis, D) then
          Exit(False);
        Idx := D.Find(ArgAt(AArgs, 0));
        if Idx < 0 then
        begin
          Result := True;
          Exit;
        end;
        var RemovedKey := D.Keys[Idx];
        for I := Idx to High(D.Keys) - 1 do
          D.Keys[I] := D.Keys[I + 1];
        SetLength(D.Keys, Length(D.Keys) - 1);
        RemovedKey.Free;
        AResult := TGpJsValue.MakeBoolean(True);
        Result := True;
      end, 1);
  end;

  procedure AddMapMethods(const AProto: IGpJsObject;
    const AIsWeak: Boolean);
  var
    SelfB: TGpJsBuiltins;
  begin
    SelfB := Self;
    if not AIsWeak then
    begin
      AProto.DefineAccessorProperty('size',
        NativeVal('get size',
          function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
            out AResult: TGpJsValue): Boolean
          var
            D: TJsMapData;
          begin
            AResult := TGpJsValue.MakeUndefined;
            if not ReceiverMapData(AThis, D) then
              Exit(False);
            AResult := TGpJsValue.MakeNumber(D.Present);
            Result := True;
          end, 0),
        TGpJsValue.MakeUndefined, False, True);
    end;
    DefMethod(AProto, 'set',
      function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
        out AResult: TGpJsValue): Boolean
      var
        D: TJsMapData;
        Key: TGpJsValue;
      begin
        AResult := TGpJsValue.MakeUndefined;
        if not ReceiverMapData(AThis, D) then
          Exit(False);
        Key := ArgAt(AArgs, 0);
        D.Put(Key, ArgAt(AArgs, 1), D.Find(Key));
        AResult := AThis;
        Result := True;
      end, 2);
    DefMethod(AProto, 'get',
      function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
        out AResult: TGpJsValue): Boolean
      var
        D: TJsMapData;
        Idx: Integer;
        Key: TGpJsValue;
      begin
        AResult := TGpJsValue.MakeUndefined;
        if not ReceiverMapData(AThis, D) then
          Exit(False);
        Key := ArgAt(AArgs, 0);
        if Key.IsNumber and (Key.Number = 0) then
          Key := TGpJsValue.MakeNumber(0);
        Idx := D.Find(Key);
        if Idx >= 0 then
          AResult := D.Entries[Idx].Value;
        Result := True;
      end, 1);
    DefMethod(AProto, 'has',
      function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
        out AResult: TGpJsValue): Boolean
      var
        D: TJsMapData;
        Key: TGpJsValue;
      begin
        AResult := TGpJsValue.MakeBoolean(False);
        if not ReceiverMapData(AThis, D) then
          Exit(False);
        Key := ArgAt(AArgs, 0);
        if Key.IsNumber and (Key.Number = 0) then
          Key := TGpJsValue.MakeNumber(0);
        AResult := TGpJsValue.MakeBoolean(D.Find(Key) >= 0);
        Result := True;
      end, 1);
    DefMethod(AProto, 'delete',
      function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
        out AResult: TGpJsValue): Boolean
      var
        D: TJsMapData;
        Idx: Integer;
        Key: TGpJsValue;
      begin
        AResult := TGpJsValue.MakeBoolean(False);
        if not ReceiverMapData(AThis, D) then
          Exit(False);
        Key := ArgAt(AArgs, 0);
        if Key.IsNumber and (Key.Number = 0) then
          Key := TGpJsValue.MakeNumber(0);
        Idx := D.Find(Key);
        if Idx < 0 then
        begin
          Result := True;
          Exit;
        end;
        // Tombstone in place: the List is preserved for iterators.
        D.Entries[Idx].HasKey := False;
        D.Entries[Idx].Key := TGpJsValue.MakeUndefined;
        D.Entries[Idx].Value := TGpJsValue.MakeUndefined;
        Dec(D.Present);
        AResult := TGpJsValue.MakeBoolean(True);
        Result := True;
      end, 1);
    if not AIsWeak then
    begin
      AddUpsertMethod(AProto, 'getOrInsert', False, False);
      AddUpsertMethod(AProto, 'getOrInsertComputed', False, True);
      DefMethod(AProto, 'clear',
        function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
          out AResult: TGpJsValue): Boolean
        var
          D: TJsMapData;
          I: Integer;
        begin
          AResult := TGpJsValue.MakeUndefined;
          if not ReceiverMapData(AThis, D) then
            Exit(False);
          // The List is preserved: tombstone every record.
          for I := 0 to High(D.Entries) do
          begin
            D.Entries[I].HasKey := False;
            D.Entries[I].Key := TGpJsValue.MakeUndefined;
            D.Entries[I].Value := TGpJsValue.MakeUndefined;
          end;
          D.Present := 0;
          Result := True;
        end, 0);
      DefMethod(AProto, 'forEach',
        function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
          out AResult: TGpJsValue): Boolean
        var
          D: TJsMapData;
          Fn: TGpJsFunction;
          I: Integer;
          R, K, V: TGpJsValue;
        begin
          AResult := TGpJsValue.MakeUndefined;
          if not ReceiverMapData(AThis, D) then
            Exit(False);
          if not TryAsFunc(ArgAt(AArgs, 0), Fn) then
            Exit(False);
          // Live walk over the preserved List: length and records
          // are re-read each step, so deletions are skipped and
          // entries added during the call are visited.
          I := 0;
          while I < Length(D.Entries) do
          begin
            if D.Entries[I].HasKey then
            begin
              K := D.Entries[I].Key;
              V := D.Entries[I].Value;
              if not TGpJsEvaluator.CallFunction(Fn, ArgAt(AArgs, 1),
                TArray<TGpJsValue>.Create(V, K, AThis), R) then
                Exit(False);
            end;
            Inc(I);
          end;
          Result := True;
        end, 1);
      DefMethod(AProto, 'keys',
        function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
          out AResult: TGpJsValue): Boolean
        var
          D: TJsMapData;
          O: IGpJsObject;
        begin
          AResult := TGpJsValue.MakeUndefined;
          if not ReceiverMapData(AThis, D) then
            Exit(False);
          TryAsObj(AThis, O);
          AResult := MakeMapIterator(SelfB.FMapIteratorProto, O, 1);
          Result := True;
        end, 0);
      DefMethod(AProto, 'values',
        function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
          out AResult: TGpJsValue): Boolean
        var
          D: TJsMapData;
          O: IGpJsObject;
        begin
          AResult := TGpJsValue.MakeUndefined;
          if not ReceiverMapData(AThis, D) then
            Exit(False);
          TryAsObj(AThis, O);
          AResult := MakeMapIterator(SelfB.FMapIteratorProto, O, 2);
          Result := True;
        end, 0);
      DefMethod(AProto, 'entries',
        function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
          out AResult: TGpJsValue): Boolean
        var
          D: TJsMapData;
          O: IGpJsObject;
        begin
          AResult := TGpJsValue.MakeUndefined;
          if not ReceiverMapData(AThis, D) then
            Exit(False);
          TryAsObj(AThis, O);
          AResult := MakeMapIterator(SelfB.FMapIteratorProto, O, 0);
          Result := True;
        end, 0);
    end;
  end;

  procedure AddSetMethods(const AProto: IGpJsObject;
    const AIsWeak: Boolean);
  var
    SelfB: TGpJsBuiltins;
    ValuesFn: TGpJsValue;
  begin
    SelfB := Self;
    if not AIsWeak then
    begin
      AProto.DefineAccessorProperty('size',
        NativeVal('get size',
          function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
            out AResult: TGpJsValue): Boolean
          var
            D: TJsSetData;
          begin
            AResult := TGpJsValue.MakeUndefined;
            if not ReceiverSetData(AThis, D) then
              Exit(False);
            AResult := TGpJsValue.MakeNumber(D.Present);
            Result := True;
          end, 0),
        TGpJsValue.MakeUndefined, False, True);
    end;
    DefMethod(AProto, 'add',
      function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
        out AResult: TGpJsValue): Boolean
      var
        D: TJsSetData;
      begin
        AResult := TGpJsValue.MakeUndefined;
        if not ReceiverSetData(AThis, D) then
          Exit(False);
        D.Add(ArgAt(AArgs, 0));
        AResult := AThis;
        Result := True;
      end, 1);
    DefMethod(AProto, 'has',
      function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
        out AResult: TGpJsValue): Boolean
      var
        D: TJsSetData;
        V: TGpJsValue;
      begin
        AResult := TGpJsValue.MakeBoolean(False);
        if not ReceiverSetData(AThis, D) then
          Exit(False);
        V := ArgAt(AArgs, 0);
        if V.IsNumber and (V.Number = 0) then
          V := TGpJsValue.MakeNumber(0);
        AResult := TGpJsValue.MakeBoolean(D.Find(V) >= 0);
        Result := True;
      end, 1);
    DefMethod(AProto, 'delete',
      function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
        out AResult: TGpJsValue): Boolean
      var
        D: TJsSetData;
        Idx: Integer;
        V: TGpJsValue;
      begin
        AResult := TGpJsValue.MakeBoolean(False);
        if not ReceiverSetData(AThis, D) then
          Exit(False);
        V := ArgAt(AArgs, 0);
        if V.IsNumber and (V.Number = 0) then
          V := TGpJsValue.MakeNumber(0);
        Idx := D.Find(V);
        if Idx < 0 then
        begin
          Result := True;
          Exit;
        end;
        // Tombstone in place: the List is preserved for iterators.
        D.RemoveAt(Idx);
        AResult := TGpJsValue.MakeBoolean(True);
        Result := True;
      end, 1);
    if not AIsWeak then
    begin
      DefMethod(AProto, 'clear',
        function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
          out AResult: TGpJsValue): Boolean
        var
          D: TJsSetData;
          I: Integer;
        begin
          AResult := TGpJsValue.MakeUndefined;
          if not ReceiverSetData(AThis, D) then
            Exit(False);
          // The List is preserved: tombstone every record.
          for I := 0 to High(D.Items) do
          begin
            D.Items[I].HasValue := False;
            D.Items[I].Value := TGpJsValue.MakeUndefined;
          end;
          D.Present := 0;
          Result := True;
        end, 0);
      DefMethod(AProto, 'forEach',
        function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
          out AResult: TGpJsValue): Boolean
        var
          D: TJsSetData;
          Fn: TGpJsFunction;
          I: Integer;
          R, V: TGpJsValue;
        begin
          AResult := TGpJsValue.MakeUndefined;
          if not ReceiverSetData(AThis, D) then
            Exit(False);
          if not TryAsFunc(ArgAt(AArgs, 0), Fn) then
            Exit(False);
          // Live walk over the preserved List: length and records
          // are re-read each step, so deletions are skipped and
          // values added during the call are visited.
          I := 0;
          while I < Length(D.Items) do
          begin
            if D.Items[I].HasValue then
            begin
              V := D.Items[I].Value;
              if not TGpJsEvaluator.CallFunction(Fn, ArgAt(AArgs, 1),
                TArray<TGpJsValue>.Create(V, V, AThis), R) then
                Exit(False);
            end;
            Inc(I);
          end;
          Result := True;
        end, 1);
      DefMethod(AProto, 'values',
        function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
          out AResult: TGpJsValue): Boolean
        var
          D: TJsSetData;
          O: IGpJsObject;
        begin
          AResult := TGpJsValue.MakeUndefined;
          if not ReceiverSetData(AThis, D) then
            Exit(False);
          TryAsObj(AThis, O);
          AResult := MakeSetIterator(SelfB.FSetIteratorProto, O, 0);
          Result := True;
        end, 0);
      // Set.prototype.keys is the same function object as values.
      AProto.TryGet('values', ValuesFn);
      DefData(AProto, 'keys', ValuesFn, True, False, True);
      DefMethod(AProto, 'entries',
        function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
          out AResult: TGpJsValue): Boolean
        var
          D: TJsSetData;
          O: IGpJsObject;
        begin
          AResult := TGpJsValue.MakeUndefined;
          if not ReceiverSetData(AThis, D) then
            Exit(False);
          TryAsObj(AThis, O);
          AResult := MakeSetIterator(SelfB.FSetIteratorProto, O, 1);
          Result := True;
        end, 0);
    end;
  end;

  procedure AddSetOperation(const AName: string; const AOperation: TJsSetOperation);
  begin
    DefMethod(FSetProto, AName,
      function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
        out AResult: TGpJsValue): Boolean
      begin
        Result := SetOperation(Self, Self.FSetProto, AOperation, AThis,
          ArgAt(AArgs, 0), AResult);
      end, 1);
  end;

var
  WeakMapProto, WeakSetProto: IGpJsObject;
  EntriesFnVal: TGpJsValue;
begin
  FMapIteratorProto := TGpJsObject.Create;
  FMapIteratorProto.TrySetPrototype(FIteratorProto);
  FMapIteratorProto.DefineOwnByKey(GpJsWellKnownSymbol('toStringTag'),
    TGpJsValue.MakeString('Map Iterator'), False, False, True);
  DefMethod(FMapIteratorProto, 'next',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      O: IGpJsObject;
      D: TJsMapIterData;
      MD: TJsMapData;
      Res: IGpJsObject;
      Idx: Integer;
    begin
      AResult := TGpJsValue.MakeUndefined;
      Result := False;
      if not TryAsObj(AThis, O) then
        Exit;
      D := O.GetInternalData as TJsMapIterData;
      if D = nil then
        Exit;
      if (D.Source <> nil) and
        ReceiverMapData(TGpJsValue.MakeObject(D.Source), MD) then
      begin
        while D.Index < Length(MD.Entries) do
        begin
          Idx := D.Index;
          Inc(D.Index);
          if MD.Entries[Idx].HasKey then
          begin
            Res := NewPlainObject(Self.ObjectPrototype);
            if D.Kind = 0 then
              Res.SetProperty('value', MakeArrayVal(Self,
                TArray<TGpJsValue>.Create(MD.Entries[Idx].Key,
                  MD.Entries[Idx].Value)))
            else if D.Kind = 1 then
              Res.SetProperty('value', MD.Entries[Idx].Key)
            else
              Res.SetProperty('value', MD.Entries[Idx].Value);
            Res.SetProperty('done', TGpJsValue.MakeBoolean(False));
            AResult := TGpJsValue.MakeObject(Res);
            Result := True;
            Exit;
          end;
        end;
      end;
      D.Source := nil;
      Res := NewPlainObject(Self.ObjectPrototype);
      Res.SetProperty('value', TGpJsValue.MakeUndefined);
      Res.SetProperty('done', TGpJsValue.MakeBoolean(True));
      AResult := TGpJsValue.MakeObject(Res);
      Result := True;
    end, 0);
  FSetIteratorProto := TGpJsObject.Create;
  FSetIteratorProto.TrySetPrototype(FIteratorProto);
  FSetIteratorProto.DefineOwnByKey(GpJsWellKnownSymbol('toStringTag'),
    TGpJsValue.MakeString('Set Iterator'), False, False, True);
  DefMethod(FSetIteratorProto, 'next',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      O: IGpJsObject;
      D: TJsSetIterData;
      SD: TJsSetData;
      Res: IGpJsObject;
      Idx: Integer;
    begin
      AResult := TGpJsValue.MakeUndefined;
      Result := False;
      if not TryAsObj(AThis, O) then
        Exit;
      D := O.GetInternalData as TJsSetIterData;
      if D = nil then
        Exit;
      if (D.Source <> nil) and
        ReceiverSetData(TGpJsValue.MakeObject(D.Source), SD) then
      begin
        while D.Index < Length(SD.Items) do
        begin
          Idx := D.Index;
          Inc(D.Index);
          if SD.Items[Idx].HasValue then
          begin
            Res := NewPlainObject(Self.ObjectPrototype);
            if D.Kind = 1 then
              Res.SetProperty('value', MakeArrayVal(Self,
                TArray<TGpJsValue>.Create(SD.Items[Idx].Value,
                  SD.Items[Idx].Value)))
            else
              Res.SetProperty('value', SD.Items[Idx].Value);
            Res.SetProperty('done', TGpJsValue.MakeBoolean(False));
            AResult := TGpJsValue.MakeObject(Res);
            Result := True;
            Exit;
          end;
        end;
      end;
      D.Source := nil;
      Res := NewPlainObject(Self.ObjectPrototype);
      Res.SetProperty('value', TGpJsValue.MakeUndefined);
      Res.SetProperty('done', TGpJsValue.MakeBoolean(True));
      AResult := TGpJsValue.MakeObject(Res);
      Result := True;
    end, 0);

  // ---- Map ----
  FMapProto := TGpJsObject.Create;
  FMapCtor := NativeObj('Map',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      O: IGpJsObject;
      D: TJsMapData;
    begin
      AResult := TGpJsValue.MakeUndefined;
      if not GpJsNativeNewTarget.IsObject then
        Exit(False);
      TryAsObj(AThis, O);
      D := TJsMapData.Create;
      O.SetInternalData(D);
      AResult := AThis;
      Result := True;
      if ArgAt(AArgs, 0).IsNullish then
        Exit;
      var SelfRef := Self;
      var AdderVal: TGpJsValue;
      var AdderFn: TGpJsFunction;
      if not O.TryGet('set', AdderVal) then
      begin
        if GpJsHasPendingThrow then
          Exit(False);
        Exit(SelfRef.FailWithError('TypeError', 'Map set is not callable'));
      end;
      if not TryAsFunc(AdderVal, AdderFn) then
        Exit(SelfRef.FailWithError('TypeError', 'Map set is not callable'));
      if not ForEachViaIterator(ArgAt(AArgs, 0),
        function(const V: TGpJsValue): Boolean
        var
          EntryObj2: IGpJsObject;
          K2, V2, Dummy: TGpJsValue;
        begin
          Result := True;
          K2 := TGpJsValue.MakeUndefined;
          V2 := TGpJsValue.MakeUndefined;
          if not TryAsObj(V, EntryObj2) then
            Exit(SelfRef.FailWithError('TypeError',
              'Iterator value is not an object'));
          // Missing 0/1 reads as undefined; only a throwing
          // getter (pending throw) is abrupt, and the adder
          // still runs (and its failure closes the iterator).
          if not EntryObj2.TryGet('0', K2) then
          begin
            if GpJsHasPendingThrow then
              Exit(False);
            K2 := TGpJsValue.MakeUndefined;
          end;
          if not EntryObj2.TryGet('1', V2) then
          begin
            if GpJsHasPendingThrow then
              Exit(False);
            V2 := TGpJsValue.MakeUndefined;
          end;
          if not TGpJsEvaluator.CallFunction(AdderFn, AThis,
            TArray<TGpJsValue>.Create(K2, V2), Dummy) then
            Exit(False);
        end) then
        Exit(False);
      Result := True;
    end, 0, True, FFunctionProto);
  FinishCtor(FMapCtor, FMapProto, FObjectProto);
  // get Map [ @@species ]: accessor returning this, length 0.
  FMapCtor.DefineAccessorByKey(GpJsWellKnownSymbol('species'),
    NativeVal('get [Symbol.species]',
      function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
        out AResult: TGpJsValue): Boolean
      begin
        AResult := AThis;
        Result := True;
      end, 0),
    TGpJsValue.MakeUndefined,
    False, True);
  MP := FMapProto;
  DefMethod(FMapCtor, 'groupBy',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    begin
      Result := GroupBy(Self, ArgAt(AArgs, 0), ArgAt(AArgs, 1), True, AResult);
    end, 2);
  DefMethod(FObjectCtor, 'groupBy',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    begin
      Result := GroupBy(Self, ArgAt(AArgs, 0), ArgAt(AArgs, 1), False, AResult);
    end, 2);
  AddMapMethods(MP, False);
  MP.DefineOwnByKey(GpJsWellKnownSymbol('toStringTag'),
    TGpJsValue.MakeString('Map'), False, False, True);
  // Map.prototype[Symbol.iterator] === Map.prototype.entries
  MP.TryGet('entries', EntriesFnVal);
  MP.DefineOwnByKey(GpJsWellKnownSymbol('iterator'), EntriesFnVal,
    True, False, True);

  // ---- Set ----
  FSetProto := TGpJsObject.Create;
  FSetCtor := NativeObj('Set',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      O: IGpJsObject;
      D: TJsSetData;
    begin
      AResult := TGpJsValue.MakeUndefined;
      if not GpJsNativeNewTarget.IsObject then
        Exit(False);
      TryAsObj(AThis, O);
      D := TJsSetData.Create;
      O.SetInternalData(D);
      AResult := AThis;
      Result := True;
      if ArgAt(AArgs, 0).IsNullish then
        Exit;
      var SelfRefS := Self;
      var AdderValS: TGpJsValue;
      var AdderFnS: TGpJsFunction;
      if not O.TryGet('add', AdderValS) then
      begin
        if GpJsHasPendingThrow then
          Exit(False);
        Exit(SelfRefS.FailWithError('TypeError', 'Set add is not callable'));
      end;
      if not TryAsFunc(AdderValS, AdderFnS) then
        Exit(SelfRefS.FailWithError('TypeError', 'Set add is not callable'));
      if not ForEachViaIterator(ArgAt(AArgs, 0),
        function(const V: TGpJsValue): Boolean
        var
          Dummy: TGpJsValue;
        begin
          Result := True;
          if not TGpJsEvaluator.CallFunction(AdderFnS, AThis,
            TArray<TGpJsValue>.Create(V), Dummy) then
            Exit(False);
        end) then
        Exit(False);
      Result := True;
    end, 0, True, FFunctionProto);
  FinishCtor(FSetCtor, FSetProto, FObjectProto);
  // get Set [ @@species ]: accessor returning this, length 0.
  FSetCtor.DefineAccessorByKey(GpJsWellKnownSymbol('species'),
    NativeVal('get [Symbol.species]',
      function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
        out AResult: TGpJsValue): Boolean
      begin
        AResult := AThis;
        Result := True;
      end, 0),
    TGpJsValue.MakeUndefined,
    False, True);
  SP := FSetProto;
  AddSetMethods(SP, False);
  AddSetOperation('union', setUnion);
  AddSetOperation('intersection', setIntersection);
  AddSetOperation('difference', setDifference);
  AddSetOperation('symmetricDifference', setSymmetricDifference);
  AddSetOperation('isDisjointFrom', setDisjoint);
  AddSetOperation('isSubsetOf', setSubset);
  AddSetOperation('isSupersetOf', setSuperset);
  SP.DefineOwnByKey(GpJsWellKnownSymbol('toStringTag'),
    TGpJsValue.MakeString('Set'), False, False, True);
  SP.TryGet('values', EntriesFnVal);
  SP.DefineOwnByKey(GpJsWellKnownSymbol('iterator'), EntriesFnVal,
    True, False, True);

  // ---- WeakMap / WeakSet (44.f completion: keys held weakly via
  // TGpWeak; entries prune on access once a key dies) ----
  WeakMapProto := TGpJsObject.Create;
  FWeakMapCtorVal := NativeVal('WeakMap',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      O: IGpJsObject;
      D: TJsWeakMapData;
    begin
      AResult := TGpJsValue.MakeUndefined;
      if not GpJsNativeNewTarget.IsObject then
        Exit(False);
      TryAsObj(AThis, O);
      D := TJsWeakMapData.Create;
      O.SetInternalData(D);
      AResult := AThis;
      Result := True;
      if ArgAt(AArgs, 0).IsNullish then
        Exit;
      var SelfRef2 := Self;
      var AdderValW: TGpJsValue;
      var AdderFnW: TGpJsFunction;
      if not O.TryGet('set', AdderValW) then
      begin
        if GpJsHasPendingThrow then
          Exit(False);
        Exit(SelfRef2.FailWithError('TypeError', 'WeakMap set is not callable'));
      end;
      if not TryAsFunc(AdderValW, AdderFnW) then
        Exit(SelfRef2.FailWithError('TypeError', 'WeakMap set is not callable'));
      if not ForEachViaIterator(ArgAt(AArgs, 0),
        function(const V2: TGpJsValue): Boolean
        var
          EntryObj2: IGpJsObject;
          K2, Val2, Dummy: TGpJsValue;
        begin
          Result := True;
          K2 := TGpJsValue.MakeUndefined;
          Val2 := TGpJsValue.MakeUndefined;
          if not TryAsObj(V2, EntryObj2) then
            Exit(SelfRef2.FailWithError('TypeError',
              'Iterator value is not an object'));
          if not EntryObj2.TryGet('0', K2) then
          begin
            if GpJsHasPendingThrow then
              Exit(False);
            K2 := TGpJsValue.MakeUndefined;
          end;
          if not EntryObj2.TryGet('1', Val2) then
          begin
            if GpJsHasPendingThrow then
              Exit(False);
            Val2 := TGpJsValue.MakeUndefined;
          end;
          if not TGpJsEvaluator.CallFunction(AdderFnW, AThis,
            TArray<TGpJsValue>.Create(K2, Val2), Dummy) then
            Exit(False);
        end) then
        Exit(False);
      Result := True;
    end, 0, True, FFunctionProto);
  // Fix the constructor's prototype link (FinishCtor needs the
  // ctor object): locate it through the value we just created.
  var WMCtorObj: IGpJsObject;
  TryAsObj(FWeakMapCtorVal, WMCtorObj);
  FinishCtor(WMCtorObj, WeakMapProto, FObjectProto);
  AddWeakMapMethods(WeakMapProto);
  WeakMapProto.DefineOwnByKey(GpJsWellKnownSymbol('toStringTag'),
    TGpJsValue.MakeString('WeakMap'), False, False, True);

  WeakSetProto := TGpJsObject.Create;
  FWeakSetCtorVal := NativeVal('WeakSet',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      O: IGpJsObject;
      D: TJsWeakSetData;
    begin
      AResult := TGpJsValue.MakeUndefined;
      if not GpJsNativeNewTarget.IsObject then
        Exit(False);
      TryAsObj(AThis, O);
      D := TJsWeakSetData.Create;
      O.SetInternalData(D);
      AResult := AThis;
      Result := True;
      if ArgAt(AArgs, 0).IsNullish then
        Exit;
      var SelfRef3 := Self;
      var AdderVal3: TGpJsValue;
      var AdderFn3: TGpJsFunction;
      if not O.TryGet('add', AdderVal3) then
      begin
        if GpJsHasPendingThrow then
          Exit(False);
        Exit(SelfRef3.FailWithError('TypeError', 'WeakSet add is not callable'));
      end;
      if not TryAsFunc(AdderVal3, AdderFn3) then
        Exit(SelfRef3.FailWithError('TypeError', 'WeakSet add is not callable'));
      if not ForEachViaIterator(ArgAt(AArgs, 0),
        function(const V2: TGpJsValue): Boolean
        var
          Dummy: TGpJsValue;
        begin
          Result := True;
          if not TGpJsEvaluator.CallFunction(AdderFn3, AThis,
            TArray<TGpJsValue>.Create(V2), Dummy) then
            Exit(False);
        end) then
        Exit(False);
      Result := True;
    end, 0, True, FFunctionProto);
  var WSCtorObj: IGpJsObject;
  TryAsObj(FWeakSetCtorVal, WSCtorObj);
  FinishCtor(WSCtorObj, WeakSetProto, FObjectProto);
  AddWeakSetMethods(WeakSetProto);
  WeakSetProto.DefineOwnByKey(GpJsWellKnownSymbol('toStringTag'),
    TGpJsValue.MakeString('WeakSet'), False, False, True);
end;

function RegExpCompiledOf(const AThis: TGpJsValue;
  out ACompiled: TGpJsRegExp): Boolean;
var
  O: IGpJsObject;
begin
  ACompiled := nil;
  Result := TryAsObj(AThis, O) and (O.GetInternalData is TGpJsRegExp);
  if Result then
    ACompiled := TGpJsRegExp(O.GetInternalData);
end;

function SourceEscaped(const APattern: string): string;
begin
  Result := '';
  var Escaped := False;
  var InClass := False;
  for var C in APattern do
  begin
    if (C = '/') and not Escaped and not InClass then
      Result := Result + '\';
    if (C = #10) or (C = #13) then
    begin
      if not Escaped then
        Result := Result + '\';
      if C = #10 then
        Result := Result + 'n'
      else
        Result := Result + 'r';
    end
    else if (C = #$2028) or (C = #$2029) then
    begin
      if not Escaped then
        Result := Result + '\';
      if C = #$2028 then
        Result := Result + 'u2028'
      else
        Result := Result + 'u2029';
    end
    else
      Result := Result + C;
    if not Escaped then
      case C of
        '[': InClass := True;
        ']': InClass := False;
      end;
    Escaped := (C = '\') and not Escaped;
  end;
  if Result = '' then
    Result := '(?:)';
end;

function MakeMatchArray(const B: TGpJsBuiltins;
  const AMatch: TGpJsRegExpMatch; const ASubject: string): TGpJsValue;

  function MakeRange(const AStart, ALength: Integer): TGpJsValue;
  begin
    Result := MakeArrayVal(B, [TGpJsValue.MakeNumber(AStart),
      TGpJsValue.MakeNumber(AStart + ALength)]);
  end;

var
  Items: TArray<TGpJsValue>;
  ArrObj: IGpJsObject;
  GroupsObj: IGpJsObject;
  I: Integer;
  HasNamed: Boolean;
begin
  SetLength(Items, 1 + Length(AMatch.Groups));
  Items[0] := TGpJsValue.MakeString(AMatch.Text);
  for I := 0 to High(AMatch.Groups) do
    if AMatch.GroupHas[I] then
      Items[I + 1] := TGpJsValue.MakeString(AMatch.Groups[I])
    else
      Items[I + 1] := TGpJsValue.MakeUndefined;
  Result := MakeArrayVal(B, Items);
  TryAsObj(Result, ArrObj);
  ArrObj.DefineOwnProperty('index',
    TGpJsValue.MakeNumber(AMatch.Index), True, False, True);
  ArrObj.DefineOwnProperty('input',
    TGpJsValue.MakeString(ASubject), True, False, True);
  HasNamed := False;
  for I := 0 to High(AMatch.GroupNames) do
    if AMatch.GroupNames[I] <> '' then
      HasNamed := True;
  if HasNamed then
  begin
    GroupsObj := NewPlainObject(nil); // spec: ObjectCreate(*null*) — null prototype
    for I := 0 to High(AMatch.GroupNames) do
      if AMatch.GroupNames[I] <> '' then
      begin
        if AMatch.GroupHas[I] then
          GroupsObj.DefineOwnProperty(AMatch.GroupNames[I],
            TGpJsValue.MakeString(AMatch.Groups[I]), True, True, True)
        else if not GroupsObj.HasOwn(AMatch.GroupNames[I]) then
          GroupsObj.DefineOwnProperty(AMatch.GroupNames[I],
            TGpJsValue.MakeUndefined, True, True, True);
      end;
    ArrObj.DefineOwnProperty('groups', TGpJsValue.MakeObject(GroupsObj),
      True, True, True);
  end
  else
    ArrObj.DefineOwnProperty('groups', TGpJsValue.MakeUndefined,
      True, True, True);
  if AMatch.HasIndices then
  begin
    Items[0] := MakeRange(AMatch.Index, Length(AMatch.Text));
    for I := 0 to High(AMatch.Groups) do
      if AMatch.GroupHas[I] then
        Items[I + 1] := MakeRange(AMatch.GroupStarts[I], Length(AMatch.Groups[I]))
      else
        Items[I + 1] := TGpJsValue.MakeUndefined;
    var Indices := MakeArrayVal(B, Items);
    var IndexObj: IGpJsObject;
    TryAsObj(Indices, IndexObj);
    var IndexGroups := TGpJsValue.MakeUndefined;
    if HasNamed then
    begin
      GroupsObj := NewPlainObject(nil);
      for I := 0 to High(AMatch.GroupNames) do
        if (AMatch.GroupNames[I] <> '') and
          (AMatch.GroupHas[I] or not GroupsObj.HasOwn(AMatch.GroupNames[I])) then
          GroupsObj.DefineOwnProperty(AMatch.GroupNames[I], Items[I + 1], True, True, True);
      IndexGroups := TGpJsValue.MakeObject(GroupsObj);
    end;
    IndexObj.DefineOwnProperty('groups', IndexGroups, True, True, True);
    ArrObj.DefineOwnProperty('indices', Indices, True, True, True);
  end;
end;

// Shared RegExp exec (spec [[RegExpExec]] staged to branded
// receivers): honors lastIndex for global/sticky.
function DoRegExpExec(const B: TGpJsBuiltins;
  const AThis: TGpJsValue; const ASubject: string;
  out AResult: TGpJsValue; out AMatched: Boolean): Boolean;
var
  Compiled: TGpJsRegExp;
  O: IGpJsObject;
  M: TGpJsRegExpMatch;
  Start: Integer;
  LV: TGpJsValue;
  D: Double;
  Global, Sticky: Boolean;
  ExecOverridden: Boolean;
  ExecVal: TGpJsValue;
  ExecFn: TGpJsFunction;
  CallArgs: TArray<TGpJsValue>;
  ExecRes: TGpJsValue;
  ExecObj: IGpJsObject;
  NativeExecObj: IGpJsObject;
  ExecObjValue: IGpJsObject;
  MatchLen: Integer;
  MatchText: string;
begin
  AResult := TGpJsValue.MakeNull;
  AMatched := False;
  Result := False;
  TryAsObj(AThis, O);
  if not (O <> nil) then
    Exit;
  // 21.2.5.2.2: always ToLength(Get(R, "lastIndex")), regardless of flags.
  Start := 0;
  if O.TryGet('lastIndex', LV) then
  begin
    if not JsToNumber(LV, D) then
      Exit(False);
    if IsNan(D) then
      Start := 0
    else if D > High(Integer) then
      Start := High(Integer)
    else if D < 0 then
      Start := 0
    else
      Start := Trunc(D);
  end;
  // Determine whether exec is overridden *before* requiring a compiled
  // matcher: a subclass (e.g. new FakeRegExp()) may override exec without
  // any compiled pattern, and RegExpBuiltinExec must call the override.
  ExecOverridden := False;
  ExecVal := TGpJsValue.MakeUndefined;
  if O.TryGet('exec', ExecVal) and TryAsFunc(ExecVal, ExecFn) then
  begin
    TryAsObj(ExecVal, ExecObjValue);
    TryAsObj(B.FRegExpExecNative, NativeExecObj);
    ExecOverridden := ExecObjValue <> NativeExecObj;
  end;
  if ExecOverridden then
  begin
    // Overridden exec: call it directly; no compiled matcher required.
    if RegExpCompiledOf(AThis, Compiled) then
    begin
      Global := Compiled.HasFlag('g');
      Sticky := Compiled.HasFlag('y');
    end
    else
    begin
      Compiled := nil;
      Global := False;
      Sticky := False;
    end;
    // 8.a: if lastIndex > length and (global or sticky), reset lastIndex to 0.
    if Start > Length(ASubject) then
    begin
      if Global or Sticky then
        if not O.SetProperty('lastIndex', TGpJsValue.MakeNumber(0)) then
          Exit(B.FailWithError('TypeError', 'lastIndex is non-writable'));
      Result := True;
      Exit;
    end;
    CallArgs := nil;
    SetLength(CallArgs, 1);
    CallArgs[0] := TGpJsValue.MakeString(ASubject);
    if not TGpJsEvaluator.CallFunction(ExecFn, AThis, CallArgs, ExecRes) then
      Exit(False);
    if not ExecRes.IsObject then
      Exit(B.FailWithError('TypeError', 'RegExp exec must return an object'));
    AMatched := True;
    AResult := ExecRes;
    if Global or Sticky then
    begin
      MatchLen := 0;
      if TryAsObj(ExecRes, ExecObj) then
      begin
        if ExecObj.TryGet('index', LV) and JsToNumber(LV, D) then
          Start := Trunc(D);
        if ExecObj.TryGet('0', LV) and JsToString(LV, MatchText) then
          MatchLen := Length(MatchText);
      end;
      if not O.SetProperty('lastIndex',
        TGpJsValue.MakeNumber(Start + MatchLen)) then
        Exit(B.FailWithError('TypeError', 'lastIndex is non-writable'));
    end;
    Result := True;
    Exit;
  end;
  // Native exec path: requires a compiled matcher.
  if not RegExpCompiledOf(AThis, Compiled) then
    Exit;
  Global := Compiled.HasFlag('g');
  Sticky := Compiled.HasFlag('y');
  if not (Global or Sticky) then
    Start := 0;
  // 8.a: if lastIndex > length and (global or sticky), reset lastIndex to 0.
  if Start > Length(ASubject) then
  begin
    if Global or Sticky then
      if not O.SetProperty('lastIndex', TGpJsValue.MakeNumber(0)) then
        Exit(B.FailWithError('TypeError', 'lastIndex is non-writable'));
    Result := True;
    Exit;
  end;
  // Native exec: use the compiled matcher directly.
  if Compiled.Exec(ASubject, Start, Sticky, M) then
  begin
    AMatched := True;
    AResult := MakeMatchArray(B, M, ASubject);
    if Global or Sticky then
      if not O.SetProperty('lastIndex',
        TGpJsValue.MakeNumber(M.Index + Length(M.Text))) then
        Exit(B.FailWithError('TypeError', 'lastIndex is non-writable'));
    Result := True;
  end
  else
  begin
    if Global or Sticky then
      if not O.SetProperty('lastIndex', TGpJsValue.MakeNumber(0)) then
        Exit(B.FailWithError('TypeError', 'lastIndex is non-writable'));
    Result := True;
  end;
end;

procedure TGpJsBuiltins.InstallRegExp;

  const
    FlagNames: array[1..8] of string = ('hasIndices', 'global', 'ignoreCase',
      'multiline', 'dotAll', 'unicode', 'unicodeSets', 'sticky');
    FlagLetters = 'dgimsuvy';

  procedure DefGetter(const AName: string; const AKind: Integer);
  begin
    FRegExpProto.DefineAccessorProperty(AName,
      NativeVal('get ' + AName,
        function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
          out AResult: TGpJsValue): Boolean
        var
          Compiled: TGpJsRegExp;
          O: IGpJsObject;
           Flags: string;
        begin
          AResult := TGpJsValue.MakeUndefined;
          Result := True;
          // 1. Let R be the this value.
          // 2. If Type(R) is not Object, throw a TypeError exception.
           if not AThis.IsObject then
             Exit(Self.FailWithError('TypeError',
               'RegExp prototype getter requires an object this value'));
           if AKind = 1 then
           begin
             if not TryAsObj(AThis, O) then
               Exit(False);
             Flags := '';
             for var I := Low(FlagNames) to High(FlagNames) do
             begin
               var Flag: TGpJsValue;
               GetPropKey(O, TGpJsValue.MakeString(FlagNames[I]), Flag);
               if GpJsHasPendingThrow then
                 Exit(False);
               if Flag.ToBoolean then
                 Flags := Flags + FlagLetters[I];
             end;
             AResult := TGpJsValue.MakeString(Flags);
             Exit;
           end;
          if RegExpCompiledOf(AThis, Compiled) then
          begin
            case AKind of
              0: AResult := TGpJsValue.MakeString(SourceEscaped(Compiled.Pattern));
              2: AResult := TGpJsValue.MakeBoolean(Compiled.HasFlag('g'));
              3: AResult := TGpJsValue.MakeBoolean(Compiled.HasFlag('i'));
              4: AResult := TGpJsValue.MakeBoolean(Compiled.HasFlag('m'));
              5: AResult := TGpJsValue.MakeBoolean(Compiled.HasFlag('s'));
              6: AResult := TGpJsValue.MakeBoolean(Compiled.HasFlag('u'));
              7: AResult := TGpJsValue.MakeBoolean(Compiled.HasFlag('y'));
               8: AResult := TGpJsValue.MakeBoolean(Compiled.HasFlag('d'));
               9: AResult := TGpJsValue.MakeBoolean(Compiled.HasFlag('v'));
            end;
            Exit;
          end;
          // Not a compiled RegExp: RegExp.prototype itself, or a plain object.
          if TryAsObj(AThis, O) and (O = Self.FRegExpProto) then
          begin
            case AKind of
              0: AResult := TGpJsValue.MakeString('(?:)');
               2, 3, 4, 5, 6, 7, 8, 9: AResult := TGpJsValue.MakeUndefined;
            end;
            Exit;
          end;
           Exit(Self.FailWithError('TypeError',
             'RegExp prototype getter called on a non-RegExp object'));
        end, 0),
      TGpJsValue.MakeUndefined, False, True);
  end;

var
  RP: IGpJsObject;
begin
  FRegExpProto := TGpJsObject.Create;
  GpJsMarkRegExpPrototype(FRegExpProto);
  FRegExpCtor := NativeObj('RegExp',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      PatVal, FlagsVal: TGpJsValue;
      PatStr, FlagsStr: string;
      Existing: TGpJsRegExp;
      Compiled: TGpJsRegExp;
      Obj: IGpJsObject;
    begin
      AResult := TGpJsValue.MakeUndefined;
      Result := True;
      PatVal := ArgAt(AArgs, 0);
      FlagsVal := ArgAt(AArgs, 1);
      RegExpCompiledOf(PatVal, Existing);
      if (Existing <> nil) and FlagsVal.IsUndefined and
        not GpJsNativeNewTarget.IsObject then
      begin
        var PCons: TGpJsValue;
        var CtorObj: IGpJsObject;
        if TryAsObj(PatVal, CtorObj) and CtorObj.TryGet('constructor', PCons) and
          SameValueZero(TGpJsValue.MakeObject(Self.FRegExpCtor), PCons) then
        begin
          AResult := PatVal;
          Exit(True);
        end;
         if GpJsHasPendingThrow then
           Exit(False);
        RegExpCompiledOf(PatVal, Existing);
      end;
      FlagsStr := '';
      if Existing <> nil then
      begin
        PatStr := Existing.Pattern;
        FlagsStr := Existing.Flags;
      end
      else if PatVal.IsUndefined then
        PatStr := ''
      else if not JsToString(PatVal, PatStr) then
        Exit(False);
      if not FlagsVal.IsUndefined and not JsToString(FlagsVal, FlagsStr) then
        Exit(False);
      if not TGpJsRegExp.TryCreate(PatStr, FlagsStr, Compiled) then
        Exit(Self.FailWithError('SyntaxError', 'Invalid regular expression'));
       if not GpJsNativeNewTarget.IsObject or not TryAsObj(AThis, Obj) then
         Obj := NewPlainObject(Self.FRegExpProto);
       if not GpJsNativeNewTarget.IsObject or
         SameValueZero(GpJsNativeNewTarget, TGpJsValue.MakeObject(Self.FRegExpCtor)) then
         Compiled.LegacyRealm := GpJsRegExpRealm(Self.FRegExpProto);
      Obj.SetInternalData(Compiled);
      Obj.DefineOwnProperty('lastIndex', TGpJsValue.MakeNumber(0),
        True, False, False);
      AResult := TGpJsValue.MakeObject(Obj);
    end, 2, True, FFunctionProto);
  FinishCtor(FRegExpCtor, FRegExpProto, FObjectProto);
  DefMethod(FRegExpProto, 'compile',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      Obj: IGpJsObject;
      Existing, Compiled: TGpJsRegExp;
      Pattern, Flags: string;
    begin
      AResult := TGpJsValue.MakeUndefined;
      var Realm := GpJsRegExpRealm(Self.FRegExpProto);
      if not TryAsObj(AThis, Obj) or not RegExpCompiledOf(AThis, Existing) or
        (Existing.LegacyRealm <> Realm) then
        Exit(Self.FailWithError('TypeError', 'Invalid receiver for RegExp.compile'));
      var PatternValue := ArgAt(AArgs, 0);
      var FlagsValue := ArgAt(AArgs, 1);
      if RegExpCompiledOf(PatternValue, Existing) then
      begin
        if not FlagsValue.IsUndefined then
          Exit(Self.FailWithError('TypeError', 'Flags must be undefined for a RegExp pattern'));
        Pattern := Existing.Pattern;
        Flags := Existing.Flags;
      end
      else
      begin
        if not PatternValue.IsUndefined and not JsToString(PatternValue, Pattern) then
          Exit(False);
        if not FlagsValue.IsUndefined and not JsToString(FlagsValue, Flags) then
          Exit(False);
      end;
      if not TGpJsRegExp.TryCreate(Pattern, Flags, Compiled) then
        Exit(Self.FailWithError('SyntaxError', 'Invalid regular expression'));
      Compiled.LegacyRealm := Realm;
      Obj.SetInternalData(Compiled);
      if not Obj.SetProperty('lastIndex', TGpJsValue.MakeNumber(0)) then
        Exit(Self.FailWithError('TypeError', 'lastIndex is non-writable'));
      AResult := AThis;
      Result := True;
    end, 2);
  DefMethod(FRegExpCtor, 'escape',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    const
      Controls: array[9..13] of Char = ('t', 'n', 'v', 'f', 'r');
    begin
      var Input := ArgAt(AArgs, 0);
      if not Input.IsString then
        Exit(Self.FailWithError('TypeError', 'RegExp.escape requires a string'));
      var S := Input.StringValue;
      var Escaped := TStringBuilder.Create;
      try
        var I := 1;
        while I <= Length(S) do
        begin
          var C := S[I];
          case C of
            '^', '$', '\', '.', '*', '+', '?', '(', ')', '[', ']', '{', '}', '|', '/':
              Escaped.Append('\').Append(C);
            #9..#13:
              Escaped.Append('\').Append(Controls[Ord(C)]);
            ' ', ',', '-', '=', '<', '>', '#', '&', '!', '%', ':', ';',
            '@', '~', '''', '`', '"', #$A0:
              Escaped.Append('\x').Append(LowerCase(IntToHex(Ord(C), 2)));
            #$1680, #$2000..#$200A, #$2028, #$2029, #$202F, #$205F, #$3000, #$FEFF,
            #$D800..#$DFFF:
              if (C <= #$DBFF) and (C >= #$D800) and (I < Length(S)) and
                (S[I + 1] >= #$DC00) and (S[I + 1] <= #$DFFF) then
              begin
                Escaped.Append(C).Append(S[I + 1]);
                Inc(I);
              end
              else
                Escaped.Append('\u').Append(LowerCase(IntToHex(Ord(C), 4)));
            '0'..'9', 'A'..'Z', 'a'..'z':
              if I = 1 then
                Escaped.Append('\x').Append(LowerCase(IntToHex(Ord(C), 2)))
              else
                Escaped.Append(C);
          else
            Escaped.Append(C);
          end;
          Inc(I);
        end;
        AResult := TGpJsValue.MakeString(Escaped.ToString);
        Result := True;
      finally
        Escaped.Free;
      end;
    end, 1);
  // 22.2.4.1 RegExp[Symbol.species]: accessor returning this (the RegExp ctor).
  FRegExpCtor.DefineAccessorByKey(GpJsWellKnownSymbol('species'),
    NativeVal('get [Symbol.species]',
      function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
        out AResult: TGpJsValue): Boolean
      begin
        AResult := AThis;
        Result := True;
      end, 0),
    TGpJsValue.MakeUndefined,
    False, True);
  RP := FRegExpProto;
  DefGetter('source', 0);
  DefGetter('flags', 1);
  DefGetter('global', 2);
  DefGetter('ignoreCase', 3);
  DefGetter('multiline', 4);
  DefGetter('dotAll', 5);
  DefGetter('unicode', 6);
  DefGetter('sticky', 7);
  DefGetter('hasIndices', 8);
  DefGetter('unicodeSets', 9);
  DefMethod(RP, 'exec',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      S: string;
      Matched: Boolean;
    begin
      AResult := TGpJsValue.MakeUndefined;
      if not JsToString(ArgAt(AArgs, 0), S) then
        Exit(False);
      Result := DoRegExpExec(Self, AThis, S, AResult, Matched);
    end, 1);
  // Keep a reference to the native exec so DoRegExpExec can detect when a
  // subclass overrides RegExp.prototype.exec (and must call the override
  // instead of the compiled matcher).
  FRegExpProto.TryGet('exec', FRegExpExecNative);
  DefMethod(RP, 'test',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      S: string;
      ExecRes: TGpJsValue;
      Matched: Boolean;
    begin
      AResult := TGpJsValue.MakeBoolean(False);
      if not JsToString(ArgAt(AArgs, 0), S) then
        Exit(False);
      if not DoRegExpExec(Self, AThis, S, ExecRes, Matched) then
        Exit(False);
      AResult := TGpJsValue.MakeBoolean(Matched);
      Result := True;
    end, 1);
  DefMethod(RP, 'toString',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      O: IGpJsObject;
      SrcVal, FlagsVal: TGpJsValue;
      Src, Flags: string;
      Compiled: TGpJsRegExp;
    begin
      AResult := TGpJsValue.MakeUndefined;
      Result := True;
      if RegExpCompiledOf(AThis, Compiled) then
      begin
        AResult := TGpJsValue.MakeString('/' +
          SourceEscaped(Compiled.Pattern) + '/' + Compiled.Flags);
        Exit;
      end;
      if not TryAsObj(AThis, O) then
        Exit(False);
      Src := '(?:)';
      if O.TryGet('source', SrcVal) and (not SrcVal.IsUndefined) then
        if not JsToString(SrcVal, Src) then
          Exit(False);
      Flags := '';
      if O.TryGet('flags', FlagsVal) and (not FlagsVal.IsUndefined) then
        if not JsToString(FlagsVal, Flags) then
          Exit(False);
      AResult := TGpJsValue.MakeString('/' + Src + '/' + Flags);
    end, 0);
  DefMethodByKey(RP, GpJsWellKnownSymbol('match'), '[Symbol.match]',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      S: string;
      Compiled: TGpJsRegExp;
      M: TGpJsRegExpMatch;
      Items: TArray<TGpJsValue>;
      Pos0: Integer;
    begin
      AResult := TGpJsValue.MakeNull;
      if not JsToString(ArgAt(AArgs, 0), S) then
        Exit(False);
      if not RegExpCompiledOf(AThis, Compiled) then
        Exit(False);
      Result := True;
      if not Compiled.HasFlag('g') then
      begin
        if Compiled.Exec(S, 0, False, M) then
          AResult := MakeMatchArray(Self, M, S);
        Exit;
      end;
      Items := nil;
      Pos0 := 0;
      while Compiled.Exec(S, Pos0, False, M) do
      begin
        SetLength(Items, Length(Items) + 1);
        Items[High(Items)] := TGpJsValue.MakeString(M.Text);
        if Length(M.Text) = 0 then
          Pos0 := M.Index + 1
        else
          Pos0 := M.Index + Length(M.Text);
        if Pos0 > Length(S) then
          Break;
      end;
      if Length(Items) > 0 then
        AResult := MakeArrayVal(Self, Items);
    end, 1);
  DefMethodByKey(RP, GpJsWellKnownSymbol('search'), '[Symbol.search]',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      S: string;
      Compiled: TGpJsRegExp;
      M: TGpJsRegExpMatch;
    begin
      AResult := TGpJsValue.MakeNumber(-1);
      if not JsToString(ArgAt(AArgs, 0), S) then
        Exit(False);
      if not RegExpCompiledOf(AThis, Compiled) then
        Exit(False);
      if Compiled.Exec(S, 0, False, M) then
        AResult := TGpJsValue.MakeNumber(M.Index);
      Result := True;
    end, 1);
  DefMethodByKey(RP, GpJsWellKnownSymbol('replace'), '[Symbol.replace]',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      S, ReplStr, Out: string;
      Compiled: TGpJsRegExp;
      O: IGpJsObject;
      ReplFn: TGpJsFunction;
      HasFn: Boolean;
      ReplVal: TGpJsValue;
      LastEnd, I, MIndex: Integer;
      CallArgs: TArray<TGpJsValue>;
      RV: TGpJsValue;
      MatchText: string;
      GroupsObj: IGpJsObject;
      MatchResult: TGpJsValue;
      AMatched: Boolean;
      MatchObj: IGpJsObject;
      M0Val, IdxVal, GroupsVal, CapVal: TGpJsValue;
      D: Double;
      GlobalFlag: Boolean;
      MatchLen: Integer;
      ACaptures: TArray<string>;
      ACaptureHas: TArray<Boolean>;
      CapStr: string;
    begin
      AResult := TGpJsValue.MakeUndefined;
      if not JsToString(ArgAt(AArgs, 0), S) then
        Exit(False);
      TryAsObj(AThis, O);
      ReplVal := ArgAt(AArgs, 1);
      HasFn := TryAsFunc(ReplVal, ReplFn);
      if not HasFn then
        if not JsToString(ReplVal, ReplStr) then
          Exit(False);
      Out := '';
      LastEnd := 0;
      // Global flag only matters for compiled RegExps; an overridden exec on
      // a subclass (e.g. new FakeRegExp()) is not global unless it has 'g'.
      if RegExpCompiledOf(AThis, Compiled) then
        GlobalFlag := Compiled.HasFlag('g')
      else
        GlobalFlag := False;
      while True do
      begin
        // RegExpBuiltinExec: honor an overridden exec (e.g. a RegExp subclass
        // whose exec returns a custom match result with its own groups).
        if not DoRegExpExec(Self, AThis, S, MatchResult, AMatched) then Exit(False);
        if not AMatched then Break;
        if not TryAsObj(MatchResult, MatchObj) then
          Exit(Self.FailWithError('TypeError', 'RegExp exec must return an object'));
        // matched text (result[0])
        if not MatchObj.TryGet('0', M0Val) or
          not JsToString(M0Val, MatchText) then
          Exit(Self.FailWithError('TypeError', 'RegExp exec result has no matched text'));
        MatchLen := Length(MatchText);
        // result.index
        MIndex := 0;
        if MatchObj.TryGet('index', IdxVal) and JsToNumber(IdxVal, D) then
          MIndex := Trunc(D);
        // result.groups (object or nil) for $<name> substitution.
        GroupsObj := nil;
        if MatchObj.TryGet('groups', GroupsVal) and GroupsVal.IsObject then
          TryAsObj(GroupsVal, GroupsObj);
        // numbered captures result[1..result.length-1].
        ACaptures := nil;
        ACaptureHas := nil;
        I := 1;
        while True do
        begin
          if not MatchObj.TryGet(IntToStr(I), CapVal) then Break;
          if CapVal.IsUndefined then
          begin
            SetLength(ACaptures, Length(ACaptures) + 1);
            ACaptures[High(ACaptures)] := '';
            SetLength(ACaptureHas, Length(ACaptureHas) + 1);
            ACaptureHas[High(ACaptureHas)] := False;
          end
          else
          begin
            if not JsToString(CapVal, CapStr) then Exit(False);
            SetLength(ACaptures, Length(ACaptures) + 1);
            ACaptures[High(ACaptures)] := CapStr;
            SetLength(ACaptureHas, Length(ACaptureHas) + 1);
            ACaptureHas[High(ACaptureHas)] := True;
          end;
          Inc(I);
        end;
        Out := Out + Copy(S, LastEnd + 1, MIndex - LastEnd);
        if HasFn then
        begin
          SetLength(CallArgs, 1 + Length(ACaptures) + 2 + Ord(GroupsObj <> nil));
          CallArgs[0] := TGpJsValue.MakeString(MatchText);
          for I := 0 to High(ACaptures) do
            if ACaptureHas[I] then
              CallArgs[I + 1] := TGpJsValue.MakeString(ACaptures[I])
            else
              CallArgs[I + 1] := TGpJsValue.MakeUndefined;
          CallArgs[Length(ACaptures) + 1] := TGpJsValue.MakeNumber(MIndex);
          CallArgs[Length(ACaptures) + 2] := TGpJsValue.MakeString(S);
          if GroupsObj <> nil then
            CallArgs[Length(ACaptures) + 3] := TGpJsValue.MakeObject(GroupsObj);
          if not TGpJsEvaluator.CallFunction(ReplFn, TGpJsValue.MakeUndefined,
            CallArgs, RV) then
            Exit(False);
          if not JsToString(RV, MatchText) then
            Exit(False);
          Out := Out + MatchText;
        end
        else
          Out := Out + GetSubstitution(S, ReplStr, MIndex,
            Length(MatchText), ACaptures, ACaptureHas, nil, GroupsObj);
        LastEnd := MIndex + MatchLen;
        if not GlobalFlag then Break;
        if Length(MatchText) = 0 then
        begin
          // Advance past the zero-length match to avoid an infinite loop.
          if not O.SetProperty('lastIndex',
            TGpJsValue.MakeNumber(MIndex + 1)) then
            Exit(Self.FailWithError('TypeError', 'lastIndex is non-writable'));
        end;
        if LastEnd > Length(S) then Break;
      end;
      Out := Out + Copy(S, LastEnd + 1, MaxInt);
      AResult := TGpJsValue.MakeString(Out);
      Result := True;
    end, 2);
  DefMethodByKey(RP, GpJsWellKnownSymbol('split'), '[Symbol.split]',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      S: string;
      Compiled, Sticky: TGpJsRegExp;
      FlagsStr, Pattern: string;
      Limit: Int64;
      D: Double;
      Items: TArray<TGpJsValue>;
      M: TGpJsRegExpMatch;
      Q, P, I: Integer;
    begin
      AResult := TGpJsValue.MakeUndefined;
      if not JsToString(ArgAt(AArgs, 0), S) then
        Exit(False);
      if not RegExpCompiledOf(AThis, Compiled) then
        Exit(False);
      Pattern := Compiled.Pattern;
      FlagsStr := Compiled.Flags;
      Limit := 4294967295;
      if (Length(AArgs) > 1) and (not ArgAt(AArgs, 1).IsUndefined) then
      begin
        if not JsToNumber(ArgAt(AArgs, 1), D) then
          Exit(False);
        if IsNan(D) then
          Limit := 0
        else
          Limit := Trunc(D) mod 4294967296;
        if Limit < 0 then
          Limit := Limit + 4294967296;
      end;
      if Limit = 0 then
      begin
        AResult := MakeArrayVal(Self, nil);
        Exit(True);
      end;
      if Pos('y', FlagsStr) = 0 then
        FlagsStr := FlagsStr + 'y';
      // Drop g for the sticky clone (normalized, no duplicates).
      var CleanFlags := '';
      for I := 1 to Length('dgimsuvy') do
        if (Pos('dgimsuvy'[I], FlagsStr) > 0) and ('dgimsuvy'[I] <> 'g') then
          CleanFlags := CleanFlags + 'dgimsuvy'[I];
      if not TGpJsRegExp.TryCreate(Pattern, CleanFlags, Sticky) then
        Exit(False);
      try
        // Spec @@split scan (verified against V8): sticky matches
        // at the scan position; an empty match emits the pending
        // segment when the scan has moved past it, then advances.
        Items := nil;
        Q := 0;
        P := 0;
        var MatchedAny := False;
        var LastNonEmptyEnd := -1;
        while P <= Length(S) do
        begin
          if Length(Items) >= Limit then
            Break;
          if Sticky.Exec(S, P, True, M) and (M.Index = P) then
          begin
            MatchedAny := True;
            var MatchEnd := M.Index + Length(M.Text);
            if MatchEnd = P then
            begin
              if P > Q then
              begin
                SetLength(Items, Length(Items) + 1);
                Items[High(Items)] := TGpJsValue.MakeString(
                  Copy(S, Q + 1, P - Q));
                Q := P;
                if Length(Items) >= Limit then
                  Break;
              end;
              Inc(P);
              Continue;
            end;
            SetLength(Items, Length(Items) + 1);
            Items[High(Items)] := TGpJsValue.MakeString(
              Copy(S, Q + 1, P - Q));
            if Length(Items) >= Limit then
              Break;
            for I := 0 to High(M.Groups) do
            begin
              if Length(Items) >= Limit then
                Break;
              SetLength(Items, Length(Items) + 1);
              if M.GroupHas[I] then
                Items[High(Items)] := TGpJsValue.MakeString(M.Groups[I])
              else
                Items[High(Items)] := TGpJsValue.MakeUndefined;
            end;
            if Length(Items) >= Limit then
              Break;
            Q := MatchEnd;
            P := Q;
            LastNonEmptyEnd := MatchEnd;
          end
          else
            Inc(P);
        end;
        if Length(Items) < Limit then
        begin
          if (Q < Length(S)) or (not MatchedAny) or
            (LastNonEmptyEnd = Length(S)) then
          begin
            SetLength(Items, Length(Items) + 1);
            Items[High(Items)] := TGpJsValue.MakeString(Copy(S, Q + 1, MaxInt));
          end;
        end;
        AResult := MakeArrayVal(Self, Items);
        Result := True;
      finally
        Sticky.Free;
      end;
    end, 2);
  end;

// ---- Date helpers (44.f) ----

function FloorDiv64(const A, B: Int64): Int64;
begin
  Result := A div B;
  if ((A mod B) <> 0) and ((A < 0) xor (B < 0)) then
    Dec(Result);
end;

function DaysFromCivil(const AY, AM, AD: Int64): Int64;
var
  Y, Era, Yoe, Mp, Doy, Doe: Int64;
begin
  Y := AY - Ord(AM <= 2);
  Era := FloorDiv64(Y, 400);
  Yoe := Y - Era * 400;
  Mp := (AM + 9) mod 12;
  Doy := (153 * Mp + 2) div 5 + AD - 1;
  Doe := Yoe * 365 + Yoe div 4 - Yoe div 100 + Doy;
  Result := Era * 146097 + Doe - 719468;
end;

procedure CivilFromDays(const AZ: Int64; out AY, AM, AD: Int64);
var
  Z, Era, Doe, Yoe, Doy, Mp: Int64;
begin
  Z := AZ + 719468;
  Era := FloorDiv64(Z, 146097);
  Doe := Z - Era * 146097;
  Yoe := (Doe - Doe div 1460 + Doe div 36524 - Doe div 146096) div 365;
  AY := Yoe + Era * 400;
  Doy := Doe - (365 * Yoe + Yoe div 4 - Yoe div 100);
  Mp := (5 * Doy + 2) div 153;
  AD := Doy - (153 * Mp + 2) div 5 + 1;
  if Mp < 10 then
    AM := Mp + 3
  else
    AM := Mp - 9;
  if AM <= 2 then
    Inc(AY);
end;

function MakeMsFromFields(AY, AMo0, AD, AH, AMi, ASec, AMs: Int64): Double;
var
  YTot, MoTot, Days: Int64;
begin
  YTot := AY + FloorDiv64(AMo0, 12);
  MoTot := AMo0 - FloorDiv64(AMo0, 12) * 12;
  Days := DaysFromCivil(YTot, MoTot + 1, 1) + (AD - 1);
  Result := (Days * 86400 + AH * 3600 + AMi * 60 + ASec) * 1000 + AMs;
end;

const
  MaxDateMilliseconds = 8640000000000000;

function ClipMs(const AV: Double): Double;
begin
  if IsNan(AV) then
    Exit(Double.NaN);
  if Abs(AV) > MaxDateMilliseconds then
    Exit(Double.NaN);
  Result := Trunc(AV);
end;

procedure MsToFields(const AMs: Double;
  out AY, AMo0, AD, AWeekday, AH, AMi, ASec, AMsPart: Int64);
var
  Total: Int64;
  Days, Rem: Int64;
begin
  AY := 1970; AMo0 := 0; AD := 1; AWeekday := 4;
  AH := 0; AMi := 0; ASec := 0; AMsPart := 0;
  if IsNan(AMs) or IsInfinite(AMs) then
    Exit;
  Total := Int64(Trunc(AMs));
  Days := FloorDiv64(Total, 86400000);
  Rem := Total - Days * 86400000;
  CivilFromDays(Days, AY, AMo0, AD);
  Dec(AMo0);
  AWeekday := ((Days + 4) mod 7 + 7) mod 7;
  AH := Rem div 3600000;
  Rem := Rem mod 3600000;
  AMi := Rem div 60000;
  Rem := Rem mod 60000;
  ASec := Rem div 1000;
  AMsPart := Rem mod 1000;
end;

function LocalOffsetMs(const AUtcMs: Double): Int64;
var
  DT: TDateTime;
begin
  if IsNan(AUtcMs) or IsInfinite(AUtcMs) then
    Exit(0);
  if Abs(AUtcMs) > MaxDateMilliseconds + 2 * 86400000 then
    Exit(0);
  DT := (AUtcMs / 86400000) + 25569;
  if (DT < EncodeDate(1, 1, 1)) or (DT >= EncodeDate(9999, 12, 31) + 1) then
  begin
    // The RTL accepts years 1–9999. Keep the same Gregorian calendar
    // when looking up local rules for a year outside that range.
    var Days := FloorDiv64(Trunc(AUtcMs), 86400000);
    var Year, Month, Day: Int64;
    CivilFromDays(Days, Year, Month, Day);
    var EquivalentYear := 2000 + ((Year mod 400 + 400) mod 400);
    DT := EncodeDate(Word(EquivalentYear), Word(Month), Word(Day)) +
      (AUtcMs - Days * 86400000) / 86400000;
  end;
  var Off := TTimeZone.Local.GetUtcOffset(DT);
  Result := Trunc(Off.TotalMilliseconds);
end;

const
  MONTH_NAMES: TArray<string> = ['Jan', 'Feb', 'Mar', 'Apr', 'May',
    'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  WEEKDAY_NAMES: TArray<string> = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu',
    'Fri', 'Sat'];

function Pad2(const V: Int64): string;
begin
  if V < 10 then
    Result := '0' + IntToStr(V)
  else
    Result := IntToStr(V);
end;

function FormatYear(const AY: Int64): string;
var
  AbsY: Int64;
  Digits: string;
begin
  if (AY >= 0) and (AY <= 9999) then
  begin
    Digits := IntToStr(AY);
    while Length(Digits) < 4 do
      Digits := '0' + Digits;
    Exit(Digits);
  end;
  if AY < 0 then
    AbsY := -AY
  else
    AbsY := AY;
  Digits := IntToStr(AbsY);
  while Length(Digits) < 6 do
    Digits := '0' + Digits;
  if AY < 0 then
    Result := '-' + Digits
  else
    Result := '+' + Digits;
end;

function FormatDateString(const AMs: Double): string;
var
  Y, Mo, D, Wd, H, Mi, S, Ms: Int64;
  OffMin: Int64;
  Sign: string;
  AbsOff: Int64;
begin
  if IsNan(AMs) then
    Exit('Invalid Date');
  MsToFields(AMs + LocalOffsetMs(AMs), Y, Mo, D, Wd, H, Mi, S, Ms);
  OffMin := LocalOffsetMs(AMs) div 60000;
  if OffMin < 0 then
  begin
    Sign := '-';
    AbsOff := -OffMin;
  end
  else
  begin
    Sign := '+';
    AbsOff := OffMin;
  end;
  Result := WEEKDAY_NAMES[Wd] + ' ' + MONTH_NAMES[Mo] + ' ' + Pad2(D) +
    ' ' + FormatYear(Y) + ' ' + Pad2(H) + ':' + Pad2(Mi) + ':' + Pad2(S) +
    ' GMT' + Sign + Pad2(AbsOff div 60) + Pad2(AbsOff mod 60) + ' (UTC)';
end;

function DaysInMonth(const AY, AM1: Int64): Integer;
const
  Dim: TArray<Integer> = [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31];
begin
  if (AM1 < 1) or (AM1 > 12) then
    Exit(0);
  Result := Dim[AM1 - 1];
  if (AM1 = 2) and (((AY mod 4) = 0) and ((AY mod 100) <> 0) or
    ((AY mod 400) = 0)) then
    Result := 29;
end;

// ISO-8601 subset parser for Date.parse / new Date(string).
function ParseISO8601Date(const S: string; out AMs: Double): Boolean;
var
  P, Y, Mo, D, H, Mi, Sec, Frac: Int64;
  HasTime, HasTZ: Boolean;
  TZMin: Int64;
  Sign: Int64;
  N, Digits: Int64;

  function ReadDigits(const ACount: Integer): Boolean;
  var
    I, V: Integer;
  begin
    V := 0;
    for I := 1 to ACount do
    begin
      if (P > Length(S)) or (S[P] < '0') or (S[P] > '9') then
        Exit(False);
      V := V * 10 + (Ord(S[P]) - Ord('0'));
      Inc(P);
    end;
    Digits := V;
    Result := True;
  end;

begin
  AMs := Double.NaN;
  Result := False;
  P := 1;
  H := 0; Mi := 0; Sec := 0; Frac := 0;
  HasTime := False;
  HasTZ := False;
  TZMin := 0;
  Sign := 1;
  if (P <= Length(S)) and ((S[P] = '-') or (S[P] = '+')) then
  begin
    if S[P] = '-' then
      Sign := -1;
    Inc(P);
    if not ReadDigits(6) then
      Exit;
    Y := Digits * Sign;
  end
  else
  begin
    if not ReadDigits(4) then
      Exit;
    Y := Digits;
  end;
  if P > Length(S) then
  begin
    AMs := ClipMs(MakeMsFromFields(Y, 0, 1, 0, 0, 0, 0));
    Exit(True);
  end;
  if S[P] <> '-' then
    Exit;
  Inc(P);
  if not ReadDigits(2) then
    Exit;
  Mo := Digits;
  if (Mo < 1) or (Mo > 12) then
    Exit;
  if P > Length(S) then
  begin
    AMs := ClipMs(MakeMsFromFields(Y, Mo - 1, 1, 0, 0, 0, 0));
    Exit(True);
  end;
  if S[P] <> '-' then
    Exit;
  Inc(P);
  if not ReadDigits(2) then
    Exit;
  D := Digits;
  if (D < 1) or (D > DaysInMonth(Y, Mo)) then
    Exit;
  if P > Length(S) then
  begin
    AMs := ClipMs(MakeMsFromFields(Y, Mo - 1, D, 0, 0, 0, 0));
    Exit(True);
  end;
  if (S[P] = 'T') or (S[P] = 't') or (S[P] = ' ') then
  begin
    HasTime := True;
    Inc(P);
    if not ReadDigits(2) then
      Exit;
    H := Digits;
    if (H > 24) or ((H = 24)) then
      Exit;
    if (P > Length(S)) or (S[P] <> ':') then
      Exit;
    Inc(P);
    if not ReadDigits(2) then
      Exit;
    Mi := Digits;
    if Mi > 59 then
      Exit;
    if (P <= Length(S)) and (S[P] = ':') then
    begin
      Inc(P);
      if not ReadDigits(2) then
        Exit;
      Sec := Digits;
      if Sec > 59 then
        Exit;
      if (P <= Length(S)) and (S[P] = '.') then
      begin
        Inc(P);
        var F := 0;
        var Scale := 100;
        var AnyFrac := False;
        while (P <= Length(S)) and (S[P] >= '0') and (S[P] <= '9') do
        begin
          if Scale >= 1 then
          begin
            F := F + (Ord(S[P]) - Ord('0')) * Scale;
            Scale := Scale div 10;
          end;
          AnyFrac := True;
          Inc(P);
        end;
        if not AnyFrac then
          Exit;
        Frac := F;
      end;
    end;
  end;
  if P <= Length(S) then
  begin
    if (S[P] = 'Z') or (S[P] = 'z') then
    begin
      HasTZ := True;
      Inc(P);
    end
    else if (S[P] = '+') or (S[P] = '-') then
    begin
      HasTZ := True;
      var TSign: Int64 := 1;
      if S[P] = '-' then
        TSign := -1;
      Inc(P);
      if not ReadDigits(2) then
        Exit;
      var TH := Digits;
      var TM: Int64 := 0;
      if (P <= Length(S)) and (S[P] = ':') then
      begin
        Inc(P);
        if not ReadDigits(2) then
          Exit;
        TM := Digits;
      end
      else if (P + 1 <= Length(S)) and (S[P] >= '0') and (S[P] <= '9') and
        (S[P + 1] >= '0') and (S[P + 1] <= '9') then
      begin
        if not ReadDigits(2) then
          Exit;
        TM := Digits;
      end;
      if TH > 23 then
        Exit;
      TZMin := TSign * (TH * 60 + TM);
    end
    else
      Exit;
  end;
  if P <= Length(S) then
    Exit;
  N := Trunc(MakeMsFromFields(Y, Mo - 1, D, H, Mi, Sec, Frac));
  if HasTZ then
    AMs := ClipMs(N - TZMin * 60000)
  else if HasTime then
    AMs := ClipMs(N - LocalOffsetMs(N))
  else
    AMs := ClipMs(N);
  Result := True;
end;

function LooseMonthNumber(const ATok: string): Integer;
var
  T: string;
  I: Integer;
  Names: TArray<string>;
begin
  T := LowerCase(ATok);
  while (Length(T) > 0) and (T[Length(T)] = '.') do
    T := Copy(T, 1, Length(T) - 1);
  if Length(T) < 3 then
    Exit(0);
  T := Copy(T, 1, 3);
  Names := TArray<string>.Create('jan', 'feb', 'mar', 'apr', 'may',
    'jun', 'jul', 'aug', 'sep', 'oct', 'nov', 'dec');
  for I := 0 to High(Names) do
    if T = Names[I] then
      Exit(I + 1);
  Result := 0;
end;

function LooseIsWeekday(const ATok: string): Boolean;
var
  T: string;
begin
  T := LowerCase(ATok);
  while (Length(T) > 0) and (T[Length(T)] = '.') do
    T := Copy(T, 1, Length(T) - 1);
  if Length(T) < 3 then
    Exit(False);
  T := Copy(T, 1, 3);
  Result := (T = 'sun') or (T = 'mon') or (T = 'tue') or (T = 'wed') or
    (T = 'thu') or (T = 'fri') or (T = 'sat');
end;

function LooseAllDigits(const ATok: string): Boolean;
var
  I: Integer;
begin
  Result := Length(ATok) > 0;
  for I := 1 to Length(ATok) do
    if (ATok[I] < '0') or (ATok[I] > '9') then
      Exit(False);
end;

function LooseDigitsValue(const ATok: string): Int64;
var
  I: Integer;
begin
  Result := 0;
  for I := 1 to Length(ATok) do
    Result := Result * 10 + (Ord(ATok[I]) - Ord('0'));
end;

function LooseAdjustYear(const AY: Int64): Int64;
begin
  if (AY >= 0) and (AY <= 99) then
  begin
    if AY <= 49 then
      Exit(2000 + AY);
    Exit(1900 + AY);
  end;
  Result := AY;
end;

function LooseParseTime(const ATok: string;
  out AH, AMi, ASec: Int64): Boolean;
var
  Parts: TArray<string>;
  Cur: string;
  I: Integer;
begin
  AH := 0; AMi := 0; ASec := 0;
  Result := False;
  Parts := nil;
  Cur := '';
  for I := 1 to Length(ATok) + 1 do
  begin
    if (I > Length(ATok)) or (ATok[I] = ':') then
    begin
      SetLength(Parts, Length(Parts) + 1);
      Parts[High(Parts)] := Cur;
      Cur := '';
    end
    else
      Cur := Cur + ATok[I];
  end;
  if (Length(Parts) < 2) or (Length(Parts) > 3) then
    Exit;
  for I := 0 to High(Parts) do
    if not LooseAllDigits(Parts[I]) then
      Exit;
  AH := LooseDigitsValue(Parts[0]);
  AMi := LooseDigitsValue(Parts[1]);
  if Length(Parts) > 2 then
    ASec := LooseDigitsValue(Parts[2]);
  Result := (AH <= 23) and (AMi <= 59) and (ASec <= 59);
end;

function LooseParseTZ(const ATok: string; out AOffsetMin: Int64;
  out AIsUTC: Boolean): Boolean;
var
  T: string;
  Sign: Int64;
  Digits: string;
begin
  AOffsetMin := 0;
  AIsUTC := False;
  T := AnsiUpperCase(ATok);
  if (T = 'GMT') or (T = 'UT') or (T = 'UTC') or (T = 'Z') then
  begin
    AIsUTC := True;
    Exit(True);
  end;
  if (Length(T) = 5) and ((T[1] = '+') or (T[1] = '-')) then
  begin
    Digits := Copy(T, 2, 4);
    if not LooseAllDigits(Digits) then
      Exit(False);
    Sign := 1;
    if T[1] = '-' then
      Sign := -1;
    AOffsetMin := Sign * (LooseDigitsValue(Copy(Digits, 1, 2)) * 60 +
      LooseDigitsValue(Copy(Digits, 3, 2)));
    AIsUTC := True;
    Exit(True);
  end;
  Result := False;
end;

// Non-ISO formats V8 accepts (implementation-defined fallback in
// the spec): RFC-2822-ish, YYYY/MM/DD, MM/DD/YYYY, and month-name
// forms, with optional HH:mm[:ss] [GMT|±HHMM].
function ParseLooseDate(const S: string; out AMs: Double): Boolean;
var
  Tokens: TArray<string>;
  Cur: string;
  I, Idx: Integer;
  Y, Mo, D, H, Mi, Sec: Int64;
  OffsetMin: Int64;
  IsUTC: Boolean;
  BaseMs: Int64;

  procedure FinishDate;
  begin
    BaseMs := Trunc(MakeMsFromFields(Y, Mo - 1, D, H, Mi, Sec, 0));
    if IsUTC then
      AMs := ClipMs(BaseMs - OffsetMin * 60000)
    else
      AMs := ClipMs(BaseMs - LocalOffsetMs(BaseMs));
  end;

  function ParseOptionalTimeAndTZ: Boolean;
  begin
    H := 0; Mi := 0; Sec := 0;
    IsUTC := False;
    OffsetMin := 0;
    if (Idx < Length(Tokens)) and (Pos(':', Tokens[Idx]) > 0) then
    begin
      if not LooseParseTime(Tokens[Idx], H, Mi, Sec) then
        Exit(False);
      Inc(Idx);
    end;
    if Idx < Length(Tokens) then
    begin
      if LooseParseTZ(Tokens[Idx], OffsetMin, IsUTC) then
        Inc(Idx)
      else
        Exit(False);
    end;
    Result := Idx >= Length(Tokens);
  end;

begin
  AMs := Double.NaN;
  Result := False;
  Tokens := nil;
  Cur := '';
  for I := 1 to Length(S) + 1 do
  begin
    if (I > Length(S)) or (S[I] = ' ') or (S[I] = #9) or (S[I] = ',') then
    begin
      if Cur <> '' then
      begin
        SetLength(Tokens, Length(Tokens) + 1);
        Tokens[High(Tokens)] := Cur;
        Cur := '';
      end;
    end
    else
      Cur := Cur + S[I];
  end;
  if Length(Tokens) = 0 then
    Exit;
  Idx := 0;
  if LooseIsWeekday(Tokens[0]) then
    Inc(Idx);
  if Idx >= Length(Tokens) then
    Exit;
  // Slash form: YYYY/MM/DD or MM/DD/YYYY [time] [tz]
  if Pos('/', Tokens[Idx]) > 0 then
  begin
    var SlashTok := Tokens[Idx];
    var Parts: TArray<string>;
    Parts := nil;
    Cur := '';
    for I := 1 to Length(SlashTok) + 1 do
    begin
      if (I > Length(SlashTok)) or (SlashTok[I] = '/') then
      begin
        SetLength(Parts, Length(Parts) + 1);
        Parts[High(Parts)] := Cur;
        Cur := '';
      end
      else
        Cur := Cur + SlashTok[I];
    end;
    if Length(Parts) <> 3 then
      Exit;
    for I := 0 to 2 do
      if not LooseAllDigits(Parts[I]) then
        Exit;
    if Length(Parts[0]) = 4 then
    begin
      Y := LooseDigitsValue(Parts[0]);
      Mo := LooseDigitsValue(Parts[1]);
      D := LooseDigitsValue(Parts[2]);
    end
    else
    begin
      Mo := LooseDigitsValue(Parts[0]);
      D := LooseDigitsValue(Parts[1]);
      Y := LooseAdjustYear(LooseDigitsValue(Parts[2]));
    end;
    if (Mo < 1) or (Mo > 12) or (D < 1) or (D > DaysInMonth(Y, Mo)) then
      Exit;
    Inc(Idx);
    if not ParseOptionalTimeAndTZ then
      Exit;
    FinishDate;
    Exit(True);
  end;
  // Month-name forms.
  if (Idx + 2 < Length(Tokens)) and LooseAllDigits(Tokens[Idx + 1]) and
    LooseAllDigits(Tokens[Idx + 2]) and (LooseMonthNumber(Tokens[Idx]) > 0) then
  begin
    Mo := LooseMonthNumber(Tokens[Idx]);
    D := LooseDigitsValue(Tokens[Idx + 1]);
    Y := LooseAdjustYear(LooseDigitsValue(Tokens[Idx + 2]));
    Idx := Idx + 3;
  end
  else if (Idx + 2 < Length(Tokens)) and LooseAllDigits(Tokens[Idx]) and
    (LooseMonthNumber(Tokens[Idx + 1]) > 0) and
    LooseAllDigits(Tokens[Idx + 2]) then
  begin
    D := LooseDigitsValue(Tokens[Idx]);
    Mo := LooseMonthNumber(Tokens[Idx + 1]);
    Y := LooseAdjustYear(LooseDigitsValue(Tokens[Idx + 2]));
    Idx := Idx + 3;
  end
  else
    Exit;
  if (Mo < 1) or (Mo > 12) or (D < 1) or (D > DaysInMonth(Y, Mo)) then
    Exit;
  if not ParseOptionalTimeAndTZ then
    Exit;
  FinishDate;
  Result := True;
end;

function ParseISODate(const S: string; out AMs: Double): Boolean;
begin
  if ParseISO8601Date(S, AMs) then
    Exit(True);
  Result := ParseLooseDate(S, AMs);
end;

function NowMs: Double;
begin
  Result := Trunc((Now - 25569) * 86400000);
end;

type
  TJsDateData = class(TGpJsInternalData)
    TimeValue: Double;
  end;

function ReceiverDateData(const AThis: TGpJsValue; out AData: TJsDateData): Boolean;
var
  O: IGpJsObject;
begin
  AData := nil;
  if not TryAsObj(AThis, O) then
    Exit(False);
  var Data := O.GetInternalData;
  Result := Data is TJsDateData;
  if Result then
    AData := TJsDateData(Data);
end;

function ReceiverDateMs(const AThis: TGpJsValue; out AMs: Double): Boolean;
begin
  AMs := Double.NaN;
  var Data: TJsDateData;
  Result := ReceiverDateData(AThis, Data);
  if Result then
    AMs := Data.TimeValue;
end;

procedure TGpJsBuiltins.InstallDate;

  procedure AddDateMethod(const AName: string; const ACode: Integer);
  begin
    DefMethod(FDateProto, AName,
      function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
        out AResult: TGpJsValue): Boolean
      var
        Ms, LocalMs: Double;
        Y, Mo, D, Wd, H, Mi, S, Msp: Int64;
        IsUTC, IsSetter: Boolean;
        FieldIdx: Integer;
        Fields: array[0..6] of Int64;
        ArgIdx, CompIdx: Integer;
        DD: Double;
        NewMs: Double;
        Data: TJsDateData;
      begin
        AResult := TGpJsValue.MakeUndefined;
        Result := True;
        if not ReceiverDateData(AThis, Data) then
          Exit(GpJsTypeError('Expected a Date receiver'));
        Ms := Data.TimeValue;
        IsSetter := ACode >= 100;
        IsUTC := (ACode mod 100) >= 10;
        FieldIdx := ACode mod 10;
        if IsNan(Ms) then
        begin
          AResult := TGpJsValue.MakeNumber(Double.NaN);
          if IsSetter then
          begin
            // Spec: NaN date fields start from the epoch.
            Ms := 0;
          end
          else
            Exit;
        end;
        if IsUTC then
          LocalMs := Ms
        else
          LocalMs := Ms + LocalOffsetMs(Ms);
        MsToFields(LocalMs, Y, Mo, D, Wd, H, Mi, S, Msp);
        Fields[0] := Y; Fields[1] := Mo; Fields[2] := D;
        Fields[3] := H; Fields[4] := Mi; Fields[5] := S;
        Fields[6] := Msp;
        if not IsSetter then
        begin
          case FieldIdx of
            0: AResult := TGpJsValue.MakeNumber(Y);
            1: AResult := TGpJsValue.MakeNumber(Mo);
            2: AResult := TGpJsValue.MakeNumber(D);
            3: AResult := TGpJsValue.MakeNumber(Wd);
            4: AResult := TGpJsValue.MakeNumber(H);
            5: AResult := TGpJsValue.MakeNumber(Mi);
            6: AResult := TGpJsValue.MakeNumber(S);
            7: AResult := TGpJsValue.MakeNumber(Msp);
          end;
          Exit;
        end;
        // Setter: components from FieldIdx onward map onto
        // Fields[FieldMap] where the field order is
        // year,month,date,hours,minutes,seconds,ms (day skipped).
        var CompMap: TArray<Integer>;
        case FieldIdx of
          0: CompMap := TArray<Integer>.Create(0, 1, 2, 3, 4, 5, 6);
          1: CompMap := TArray<Integer>.Create(1, 2, 3, 4, 5, 6);
          2: CompMap := TArray<Integer>.Create(2, 3, 4, 5, 6);
          4: CompMap := TArray<Integer>.Create(3, 4, 5, 6);
          5: CompMap := TArray<Integer>.Create(4, 5, 6);
          6: CompMap := TArray<Integer>.Create(5, 6);
          7: CompMap := TArray<Integer>.Create(6);
        else
          CompMap := nil;
        end;
        for ArgIdx := 0 to High(AArgs) do
        begin
          if ArgIdx > High(CompMap) then
            Break;
          if not JsToNumber(AArgs[ArgIdx], DD) then
            Exit(False);
          CompIdx := CompMap[ArgIdx];
          if IsNan(DD) then
            Fields[CompIdx] := 0
          else
            Fields[CompIdx] := Trunc(DD);
        end;
        NewMs := MakeMsFromFields(Fields[0], Fields[1], Fields[2],
          Fields[3], Fields[4], Fields[5], Fields[6]);
        if not IsUTC then
          NewMs := NewMs - LocalOffsetMs(NewMs);
        NewMs := ClipMs(NewMs);
        Data.TimeValue := NewMs;
        AResult := TGpJsValue.MakeNumber(NewMs);
      end, 0);
  end;

var
  DP: IGpJsObject;
begin
  FDateProto := TGpJsObject.Create;
  FDateCtor := NativeObj('Date',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      O: IGpJsObject;
      Ms: Double;
      V, Prim: TGpJsValue;
      D: Double;
      N: Double;
    begin
      AResult := TGpJsValue.MakeUndefined;
      Result := True;
      if not GpJsNativeNewTarget.IsObject then
      begin
        // Plain call: current date as a string.
        AResult := TGpJsValue.MakeString(FormatDateString(NowMs));
        Exit;
      end;
      TryAsObj(AThis, O);
      Ms := Double.NaN;
      if Length(AArgs) = 0 then
        Ms := NowMs
      else if Length(AArgs) = 1 then
      begin
        V := ArgAt(AArgs, 0);
        if not ReceiverDateMs(V, Ms) then
        begin
          if not JsToPrimitive(V, gpJsHintDefault, Prim) then
            Exit(False);
          if Prim.IsString then
          begin
            if not ParseISODate(Prim.StringValue, Ms) then
              Ms := Double.NaN;
          end
          else if not JsToNumber(Prim, D) then
            Exit(False)
          else
            Ms := D;
        end;
      end
      else
      begin
        var Y, Mo, Da, H, Mi, S, Msp: Int64;
        var ArgsArr: TArray<Int64>;
        SetLength(ArgsArr, 7);
        ArgsArr[0] := 1970; ArgsArr[1] := 0; ArgsArr[2] := 1;
        ArgsArr[3] := 0; ArgsArr[4] := 0; ArgsArr[5] := 0; ArgsArr[6] := 0;
        var I: Integer;
        for I := 0 to Length(AArgs) - 1 do
        begin
          if I > 6 then
            Break;
          if not JsToNumber(AArgs[I], N) then
            Exit(False);
          if IsNan(N) then
            ArgsArr[I] := 0
          else
            ArgsArr[I] := Trunc(N);
        end;
        Y := ArgsArr[0]; Mo := ArgsArr[1];
        Da := ArgsArr[2]; H := ArgsArr[3];
        Mi := ArgsArr[4]; S := ArgsArr[5]; Msp := ArgsArr[6];
        N := MakeMsFromFields(Y, Mo, Da, H, Mi, S, Msp);
        Ms := N - LocalOffsetMs(N);
      end;
      var Data := TJsDateData.Create;
      Data.TimeValue := ClipMs(Ms);
      O.SetInternalData(Data);
      AResult := AThis;
    end, 7, True, FFunctionProto);
  FinishCtor(FDateCtor, FDateProto, FObjectProto);
  DP := FDateProto;
  DefMethod(FDateCtor, 'now',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    begin
      AResult := TGpJsValue.MakeNumber(NowMs);
      Result := True;
    end, 0);
  DefMethod(FDateCtor, 'parse',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      S: string;
      Ms: Double;
    begin
      if not JsToString(ArgAt(AArgs, 0), S) then
        Exit(False);
      if ParseISODate(S, Ms) then
        AResult := TGpJsValue.MakeNumber(Ms)
      else
        AResult := TGpJsValue.MakeNumber(Double.NaN);
      Result := True;
    end, 1);
  DefMethod(FDateCtor, 'UTC',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      ArgsArr: TArray<Int64>;
      I: Integer;
      N: Double;
    begin
      AResult := TGpJsValue.MakeNumber(Double.NaN);
      Result := True;
      SetLength(ArgsArr, 7);
      ArgsArr[0] := 1970; ArgsArr[1] := 0; ArgsArr[2] := 1;
      ArgsArr[3] := 0; ArgsArr[4] := 0; ArgsArr[5] := 0; ArgsArr[6] := 0;
      for I := 0 to Length(AArgs) - 1 do
      begin
        if I > 6 then
          Break;
        if not JsToNumber(AArgs[I], N) then
          Exit(False);
        if IsNan(N) then
          ArgsArr[I] := 0
        else
          ArgsArr[I] := Trunc(N);
      end;
      // Date.UTC with a single year arg still uses defaults for
      // the rest (month 0, day 1) per spec.
      if Length(AArgs) = 0 then
      begin
        AResult := TGpJsValue.MakeNumber(Double.NaN);
        Exit;
      end;
      N := MakeMsFromFields(ArgsArr[0], ArgsArr[1], ArgsArr[2],
        ArgsArr[3], ArgsArr[4], ArgsArr[5], ArgsArr[6]);
      AResult := TGpJsValue.MakeNumber(ClipMs(N));
    end, 7);
  DefMethod(DP, 'getTime',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      Ms: Double;
    begin
      AResult := TGpJsValue.MakeUndefined;
      if not ReceiverDateMs(AThis, Ms) then
        Exit(False);
      AResult := TGpJsValue.MakeNumber(Ms);
      Result := True;
    end, 0);
  DefMethod(DP, 'valueOf',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      Ms: Double;
    begin
      AResult := TGpJsValue.MakeUndefined;
      if not ReceiverDateMs(AThis, Ms) then
        Exit(False);
      AResult := TGpJsValue.MakeNumber(Ms);
      Result := True;
    end, 0);
  DefMethod(DP, 'setTime',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      D: Double;
      Data: TJsDateData;
      Ms: Double;
    begin
      AResult := TGpJsValue.MakeUndefined;
      if not ReceiverDateData(AThis, Data) then
        Exit(GpJsTypeError('Expected a Date receiver'));
      if not JsToNumber(ArgAt(AArgs, 0), D) then
        Exit(False);
      Ms := ClipMs(D);
      Data.TimeValue := Ms;
      AResult := TGpJsValue.MakeNumber(Ms);
      Result := True;
    end, 1);
  DefMethod(DP, 'toISOString',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      Ms: Double;
      Y, Mo, D, Wd, H, Mi, S, Msp: Int64;
    begin
      AResult := TGpJsValue.MakeUndefined;
      if not ReceiverDateMs(AThis, Ms) then
        Exit(False);
      if IsNan(Ms) then
        Exit(False);
      MsToFields(Ms, Y, Mo, D, Wd, H, Mi, S, Msp);
      AResult := TGpJsValue.MakeString(
        FormatYear(Y) + '-' + Pad2(Mo + 1) + '-' + Pad2(D) + 'T' +
        Pad2(H) + ':' + Pad2(Mi) + ':' + Pad2(S) + '.' +
        IntToStr(1000 + Msp) + 'Z');
      // Fix the millisecond field width (IntToStr(1000+x) gives
      // 4 chars; drop the leading 1).
      var RStr := AResult.StringValue;
      var DotPos := Pos('.', RStr);
      if DotPos > 0 then
        AResult := TGpJsValue.MakeString(Copy(RStr, 1, DotPos) +
          Copy(RStr, DotPos + 2, 3) + 'Z');
      Result := True;
    end, 0);
  DefMethod(DP, 'toString',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      Ms: Double;
    begin
      AResult := TGpJsValue.MakeUndefined;
      if not ReceiverDateMs(AThis, Ms) then
        Exit(False);
      AResult := TGpJsValue.MakeString(FormatDateString(Ms));
      Result := True;
    end, 0);
  DefMethod(DP, 'toUTCString',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      Ms: Double;
      Y, Mo, D, Wd, H, Mi, S, Msp: Int64;
    begin
      AResult := TGpJsValue.MakeUndefined;
      if not ReceiverDateMs(AThis, Ms) then
        Exit(False);
      if IsNan(Ms) then
      begin
        AResult := TGpJsValue.MakeString('Invalid Date');
        Exit(True);
      end;
      MsToFields(Ms, Y, Mo, D, Wd, H, Mi, S, Msp);
      AResult := TGpJsValue.MakeString(
        WEEKDAY_NAMES[Wd] + ', ' + Pad2(D) + ' ' + MONTH_NAMES[Mo] + ' ' +
        FormatYear(Y) + ' ' + Pad2(H) + ':' + Pad2(Mi) + ':' + Pad2(S) +
        ' GMT');
      Result := True;
    end, 0);
  DefMethod(DP, 'toDateString',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      Ms: Double;
      Y, Mo, D, Wd, H, Mi, S, Msp: Int64;
    begin
      AResult := TGpJsValue.MakeUndefined;
      if not ReceiverDateMs(AThis, Ms) then
        Exit(False);
      if IsNan(Ms) then
      begin
        AResult := TGpJsValue.MakeString('Invalid Date');
        Exit(True);
      end;
      MsToFields(Ms + LocalOffsetMs(Ms), Y, Mo, D, Wd, H, Mi, S, Msp);
      AResult := TGpJsValue.MakeString(
        WEEKDAY_NAMES[Wd] + ' ' + MONTH_NAMES[Mo] + ' ' + Pad2(D) + ' ' +
        FormatYear(Y));
      Result := True;
    end, 0);
  DP.DefineOwnByKey(GpJsWellKnownSymbol('toPrimitive'),
    NativeVal('[Symbol.toPrimitive]',
      function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
        out AResult: TGpJsValue): Boolean
      begin
        AResult := TGpJsValue.MakeUndefined;
        if not AThis.IsObject then
          Exit(GpJsTypeError('Date Symbol.toPrimitive requires an object'));
        var Hint := ArgAt(AArgs, 0);
        if Hint.IsString then
        begin
          if Hint.StringValue = 'number' then
            Exit(JsOrdinaryToPrimitive(AThis, gpJsHintNumber, AResult));
          if (Hint.StringValue = 'string') or (Hint.StringValue = 'default') then
            Exit(JsOrdinaryToPrimitive(AThis, gpJsHintString, AResult));
        end;
        Result := GpJsTypeError('Invalid Date Symbol.toPrimitive hint');
      end, 1), False, False, True);
  // Getters (local): codes 0..7, UTC getters: +10.
  AddDateMethod('getFullYear', 0);
  AddDateMethod('getMonth', 1);
  AddDateMethod('getDate', 2);
  AddDateMethod('getDay', 3);
  AddDateMethod('getHours', 4);
  AddDateMethod('getMinutes', 5);
  AddDateMethod('getSeconds', 6);
  AddDateMethod('getMilliseconds', 7);
  AddDateMethod('getUTCFullYear', 10);
  AddDateMethod('getUTCMonth', 11);
  AddDateMethod('getUTCDate', 12);
  AddDateMethod('getUTCDay', 13);
  AddDateMethod('getUTCHours', 14);
  AddDateMethod('getUTCMinutes', 15);
  AddDateMethod('getUTCSeconds', 16);
  AddDateMethod('getUTCMilliseconds', 17);
  // Setters (local): 100+field, UTC: +10.
  AddDateMethod('setFullYear', 100);
  AddDateMethod('setMonth', 101);
  AddDateMethod('setDate', 102);
  AddDateMethod('setHours', 104);
  AddDateMethod('setMinutes', 105);
  AddDateMethod('setSeconds', 106);
  AddDateMethod('setMilliseconds', 107);
  AddDateMethod('setUTCFullYear', 110);
  AddDateMethod('setUTCMonth', 111);
  AddDateMethod('setUTCDate', 112);
  AddDateMethod('setUTCHours', 114);
  AddDateMethod('setUTCMinutes', 115);
  AddDateMethod('setUTCSeconds', 116);
  AddDateMethod('setUTCMilliseconds', 117);
  DP.DefineOwnByKey(GpJsWellKnownSymbol('toStringTag'),
    TGpJsValue.MakeString('Date'), True, False, True);
end;

function UriUnescaped(const ACp: Integer; const AComponent: Boolean): Boolean;
begin
  Result := ((ACp >= Ord('A')) and (ACp <= Ord('Z'))) or
    ((ACp >= Ord('a')) and (ACp <= Ord('z'))) or
    ((ACp >= Ord('0')) and (ACp <= Ord('9'))) or
    (ACp = Ord('-')) or (ACp = Ord('_')) or (ACp = Ord('.')) or
    (ACp = Ord('!')) or (ACp = Ord('~')) or (ACp = Ord('*')) or
    (ACp = Ord('''')) or (ACp = Ord('(')) or (ACp = Ord(')'));
  if Result then
    Exit;
  if not AComponent then
    Result := (ACp = Ord(';')) or (ACp = Ord('/')) or (ACp = Ord('?')) or
      (ACp = Ord(':')) or (ACp = Ord('@')) or (ACp = Ord('&')) or
      (ACp = Ord('=')) or (ACp = Ord('+')) or (ACp = Ord('$')) or
      (ACp = Ord(',')) or (ACp = Ord('#'));
end;

procedure Utf8AppendCp(var ABytes: TArray<Byte>; const ACp: Integer);
begin
  SetLength(ABytes, Length(ABytes) + 4);
  var N := Length(ABytes) - 4;
  if ACp < $80 then
  begin
    ABytes[N] := ACp;
    SetLength(ABytes, N + 1);
  end
  else if ACp < $800 then
  begin
    ABytes[N] := $C0 or (ACp shr 6);
    ABytes[N + 1] := $80 or (ACp and $3F);
    SetLength(ABytes, N + 2);
  end
  else if ACp < $10000 then
  begin
    ABytes[N] := $E0 or (ACp shr 12);
    ABytes[N + 1] := $80 or ((ACp shr 6) and $3F);
    ABytes[N + 2] := $80 or (ACp and $3F);
    SetLength(ABytes, N + 3);
  end
  else
  begin
    ABytes[N] := $F0 or (ACp shr 18);
    ABytes[N + 1] := $80 or ((ACp shr 12) and $3F);
    ABytes[N + 2] := $80 or ((ACp shr 6) and $3F);
    ABytes[N + 3] := $80 or (ACp and $3F);
  end;
end;

function UriEncode(const AText: string; const AComponent: Boolean;
  out AOut: string): Boolean;
var
  I, Cp, Lo: Integer;
  HexDigits: string;
  Bytes: TArray<Byte>;
  J: Integer;
begin
  AOut := '';
  HexDigits := '0123456789ABCDEF';
  I := 1;
  while I <= Length(AText) do
  begin
    Cp := Ord(AText[I]);
    if (Cp >= $D800) and (Cp <= $DBFF) then
    begin
      if (I >= Length(AText)) then
        Exit(False);
      Lo := Ord(AText[I + 1]);
      if (Lo < $DC00) or (Lo > $DFFF) then
        Exit(False);
      Cp := $10000 + ((Cp - $D800) shl 10) + (Lo - $DC00);
      Inc(I);
    end
    else if (Cp >= $DC00) and (Cp <= $DFFF) then
      Exit(False);
    if UriUnescaped(Cp, AComponent) then
    begin
      AOut := AOut + Char(Cp);
    end
    else
    begin
      Bytes := nil;
      Utf8AppendCp(Bytes, Cp);
      for J := 0 to High(Bytes) do
        AOut := AOut + '%' + HexDigits[Bytes[J] div 16 + 1] +
          HexDigits[Bytes[J] mod 16 + 1];
    end;
    Inc(I);
  end;
  Result := True;
end;

function UriDecodeBytes(const ABytes: TArray<Byte>; out AOut: string): Boolean;
var
  I, Cp, B0, B1, B2, B3: Integer;
begin
  AOut := '';
  Result := True;
  I := 0;
  while I < Length(ABytes) do
  begin
    B0 := ABytes[I];
    if B0 < $80 then
    begin
      AOut := AOut + Char(B0);
      Inc(I);
    end
    else if (B0 >= $C2) and (B0 <= $DF) then
    begin
      if I + 1 >= Length(ABytes) then
        Exit(False);
      B1 := ABytes[I + 1];
      if (B1 and $C0) <> $80 then
        Exit(False);
      AOut := AOut + Char((B0 and $1F) shl 6 or (B1 and $3F));
      Inc(I, 2);
    end
    else if (B0 >= $E0) and (B0 <= $EF) then
    begin
      if I + 2 >= Length(ABytes) then
        Exit(False);
      B1 := ABytes[I + 1];
      B2 := ABytes[I + 2];
      if ((B1 and $C0) <> $80) or ((B2 and $C0) <> $80) then
        Exit(False);
      Cp := (B0 and $0F) shl 12 or ((B1 and $3F) shl 6) or (B2 and $3F);
      if (Cp < $800) or ((Cp >= $D800) and (Cp <= $DFFF)) then
        Exit(False);
      AOut := AOut + Char(Cp);
      Inc(I, 3);
    end
    else if (B0 >= $F0) and (B0 <= $F4) then
    begin
      if I + 3 >= Length(ABytes) then
        Exit(False);
      B1 := ABytes[I + 1];
      B2 := ABytes[I + 2];
      B3 := ABytes[I + 3];
      if ((B1 and $C0) <> $80) or ((B2 and $C0) <> $80) or
        ((B3 and $C0) <> $80) then
        Exit(False);
      Cp := (B0 and $07) shl 18 or ((B1 and $3F) shl 12) or
        ((B2 and $3F) shl 6) or (B3 and $3F);
      if (Cp < $10000) or (Cp > $10FFFF) then
        Exit(False);
      AOut := AOut + Char($D800 + ((Cp - $10000) div 1024)) +
        Char($DC00 + ((Cp - $10000) mod 1024));
      Inc(I, 4);
    end
    else
      Exit(False);
  end;
end;

function UriDecode(const AText: string; const AComponent: Boolean;
  out AOut: string): Boolean;
var
  I, H1, H2: Integer;
  Bytes: TArray<Byte>;
  Decoded: string;

  function HexV(const C: Char): Integer;
  begin
    if (C >= '0') and (C <= '9') then
      Exit(Ord(C) - Ord('0'));
    if (C >= 'a') and (C <= 'f') then
      Exit(Ord(C) - Ord('a') + 10);
    if (C >= 'A') and (C <= 'F') then
      Exit(Ord(C) - Ord('A') + 10);
    Result := -1;
  end;

begin
  AOut := '';
  Bytes := nil;
  I := 1;
  while I <= Length(AText) do
  begin
    if AText[I] = '%' then
    begin
      if I + 2 > Length(AText) then
        Exit(False);
      H1 := HexV(AText[I + 1]);
      H2 := HexV(AText[I + 2]);
      if (H1 < 0) or (H2 < 0) then
        Exit(False);
      var ByteVal := H1 * 16 + H2;
      if (not AComponent) and (ByteVal < 128) and
        UriUnescaped(ByteVal, False) and (not UriUnescaped(ByteVal, True)) then
      begin
        // decodeURI leaves escapes of reserved characters intact.
        if Length(Bytes) > 0 then
        begin
          if not UriDecodeBytes(Bytes, Decoded) then
            Exit(False);
          AOut := AOut + Decoded;
          Bytes := nil;
        end;
        AOut := AOut + Copy(AText, I, 3);
      end
      else
      begin
        SetLength(Bytes, Length(Bytes) + 1);
        Bytes[High(Bytes)] := ByteVal;
      end;
      Inc(I, 3);
    end
    else
    begin
      if Length(Bytes) > 0 then
      begin
        if not UriDecodeBytes(Bytes, Decoded) then
          Exit(False);
        AOut := AOut + Decoded;
        Bytes := nil;
      end;
      AOut := AOut + AText[I];
      Inc(I);
      // Paired surrogates pass through as-is (next unit loop).
    end;
  end;
  if Length(Bytes) > 0 then
  begin
    if not UriDecodeBytes(Bytes, Decoded) then
      Exit(False);
    AOut := AOut + Decoded;
  end;
  Result := True;
end;

// ---- Typed arrays (44.f completion) ----

const
  TA_NAMES: TArray<string> = ['Int8Array', 'Uint8Array',
    'Uint8ClampedArray', 'Int16Array', 'Uint16Array', 'Int32Array',
    'Uint32Array', 'Float32Array', 'Float64Array'];

type
  TJsDataViewData = class(TGpJsInternalData)
  public
    ByteOffset: Int64;
    ByteLength: Int64;
  end;

function ReceiverTypedArray(const AThis: TGpJsValue;
  out AObj: IGpJsObject): Boolean;
begin
  Result := TryAsObj(AThis, AObj) and (AObj.GetTypedArrayKind >= 0);
end;

function TypedArrayFindLast(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
  const AReturnIndex: Boolean; out AResult: TGpJsValue): Boolean;
begin
  AResult := TGpJsValue.MakeUndefined;
  if AReturnIndex then
    AResult := TGpJsValue.MakeNumber(-1);
  var O, Buffer: IGpJsObject;
  var BufferValue: TGpJsValue;
  if not ReceiverTypedArray(AThis, O) or not O.TryGetInternalValue(BufferValue) or
    not TryAsObj(BufferValue, Buffer) or Buffer.IsDetached then
    Exit(GpJsTypeError('Expected a typed array with an attached buffer'));
  var Predicate: TGpJsFunction;
  if not TryAsFunc(ArgAt(AArgs, 0), Predicate) then
    Exit(GpJsTypeError('TypedArray predicate is not callable'));
  var ThisArg := ArgAt(AArgs, 1);
  for var I := O.GetTypedArrayLength - 1 downto 0 do
  begin
    var Elem := TGpJsValue.MakeUndefined;
    var Number: Double;
    if O.TypedArrayGetNumber(I, Number) then
      Elem := TGpJsValue.MakeNumber(Number);
    var IndexValue := TGpJsValue.MakeNumber(I);
    var Match: TGpJsValue;
    if not TGpJsEvaluator.CallFunction(Predicate, ThisArg, [Elem, IndexValue, AThis], Match) then
      Exit(False);
    if Match.ToBoolean then
    begin
      if AReturnIndex then
        AResult := IndexValue
      else
        AResult := Elem;
      Break;
    end;
  end;
  Result := True;
end;

function IsArrayBufferObj(const AObj: IGpJsObject): Boolean;
begin
  Result := (AObj <> nil) and (AObj.GetTypedArrayKind = -2);
end;

function MakeArrayBufferVal(const B: TGpJsBuiltins;
  const ABytes: TArray<Byte>): TGpJsValue;
var
  Obj: IGpJsObject;
begin
  Obj := NewPlainObject(B.ArrayBufferPrototype);
  Obj.SetTypedArrayKind(-2, 0, 0);
  Obj.SetByteData(ABytes);
  Result := TGpJsValue.MakeObject(Obj);
end;

function MakeTypedViewVal(const B: TGpJsBuiltins; const AKind: Integer;
  const ABufferVal: TGpJsValue; const AOffset, ALength: Int64;
  const AProto: IGpJsObject = nil): TGpJsValue;
var
  Obj: IGpJsObject;
begin
  if AProto <> nil then
    Obj := NewPlainObject(AProto)
  else
    Obj := NewPlainObject(B.FTaProtos[AKind]);
  Obj.SetTypedArrayKind(AKind, AOffset, ALength);
  Obj.SetInternalValue(ABufferVal);
  Result := TGpJsValue.MakeObject(Obj);
end;

function TaGetNum(const AObj: IGpJsObject; const AI: Int64;
  out ANum: Double): Boolean;
begin
  Result := AObj.TypedArrayGetNumber(AI, ANum);
end;

function TaIndexRelative(const AValue: TGpJsValue; const ALen: Int64;
  const ADefaultEnd: Boolean; out AIndex: Int64): Boolean;
var
  D: Double;
begin
  Result := True;
  AIndex := 0;
  if AValue.IsUndefined then
  begin
    if ADefaultEnd then
      AIndex := ALen;
    Exit;
  end;
  if not ToIntegerOrInf(AValue, D) then
    Exit(False);
  if IsNan(D) then
    AIndex := 0
  else if D < 0 then
    AIndex := ClampInt64(ALen + D, 0, ALen)
  else
    AIndex := ClampInt64(D, 0, ALen);
end;

function EncodeElement(const AKind: Integer; const ANumber: Double;
  out AU: UInt64): Boolean;
var
  D: Double;
  Mask: UInt64;
  F32: Single;
  Bits: Cardinal;
begin
  AU := 0;
  Result := True;
  D := ANumber;
  if IsNan(D) then
  begin
    if AKind = 7 then
    begin
      F32 := Single.NaN;
      Move(F32, Bits, SizeOf(Bits));
      AU := Bits;
    end
    else if AKind = 8 then
      Move(D, AU, SizeOf(AU));
    Exit;
  end;
  case AKind of
    8: Move(D, AU, SizeOf(AU));
    7:
      begin
        F32 := Single(D);
        Move(F32, Bits, SizeOf(Bits));
        AU := Bits;
      end;
    2:
      if D <= 0 then
        AU := 0
      else if D >= 255 then
        AU := 255
      else
        AU := UInt64(Round(D));
  else
    begin
      var ModVal: Double := Frac(Trunc(D) / 4294967296) * 4294967296;
      if ModVal < 0 then
        ModVal := ModVal + 4294967296;
      Mask := UInt64($FFFFFFFFFFFFFFFF);
      var BPE := GpJsTypedArrayBPE(AKind);
      if BPE < 8 then
        Mask := (UInt64(1) shl (BPE * 8)) - 1;
      AU := UInt64(Trunc(ModVal)) and Mask;
    end;
  end;
end;

function DecodeElement(const AKind: Integer; const AU: UInt64): Double;
var
  F32: Single;
  Bits: Cardinal;
begin
  case AKind of
    0: Result := Integer(Int8(AU));
    1, 2: Result := AU;
    3: Result := Integer(Int16(AU));
    4: Result := AU;
    5: Result := Integer(Int32(AU));
    6: Result := AU;
    7:
      begin
        Bits := Cardinal(AU);
        Move(Bits, F32, SizeOf(F32));
        Result := F32;
      end;
    8: Move(AU, Result, SizeOf(Result));
  else
    Result := Double.NaN;
  end;
end;

function TGpJsBuiltins.SpeciesTypedResult(const AThisObj: IGpJsObject;
  const AKind: Integer; const ALength: Int64;
  out AResult: TGpJsValue): Boolean;
var
  CtorVal, SpeciesVal, ResVal: TGpJsValue;
  CtorObj: IGpJsObject;
  SF: TGpJsFunction;
  ResObj: IGpJsObject;
  Bytes: TArray<Byte>;
begin
  AResult := TGpJsValue.MakeUndefined;
  Result := True;
  if (AThisObj <> nil) and AThisObj.TryGet('constructor', CtorVal) and
    CtorVal.IsObject and TryAsObj(CtorVal, CtorObj) then
  begin
    if CtorObj.TryGetByKey(GpJsWellKnownSymbol('species'), SpeciesVal) and
      (not SpeciesVal.IsUndefined) and (not SpeciesVal.IsNull) then
    begin
      if not TryAsFunc(SpeciesVal, SF) then
        Exit(False);
      if not TGpJsEvaluator.CallFunction(SF, CtorVal,
        TArray<TGpJsValue>.Create(
          TGpJsValue.MakeObject(FTaCtors[AKind])), ResVal) then
        Exit(False);
      if not TryAsObj(ResVal, ResObj) then
        Exit(False);
      if ResObj.GetTypedArrayKind <> AKind then
      begin
        // Custom species returning a non-typed result: use it
        // as-is (caller fills indices as own properties — staged).
        AResult := ResVal;
        Exit(True);
      end;
      // Resize the species result's buffer to the needed length.
      var BufVal: TGpJsValue;
      if not ResObj.TryGetInternalValue(BufVal) then
        Exit(False);
      var BufO: IGpJsObject;
      TryAsObj(BufVal, BufO);
      SetLength(Bytes, ALength * GpJsTypedArrayBPE(AKind));
      BufO.SetByteData(Bytes);
      ResObj.SetTypedArrayKind(AKind, 0, ALength);
      AResult := ResVal;
      Exit(True);
    end;
  end;
  // Default: fresh view on a fresh zero buffer.
  SetLength(Bytes, ALength * GpJsTypedArrayBPE(AKind));
  var NewBuf := MakeArrayBufferVal(Self, Bytes);
  AResult := MakeTypedViewVal(Self, AKind, NewBuf, 0, ALength,
    AThisObj.Prototype);
end;

function TGpJsBuiltins.MakeArrayValue(
  const AItems: TArray<TGpJsValue>): TGpJsValue;
begin
  Result := MakeArrayVal(Self, AItems);
end;

function TGpJsBuiltins.MakeArrayBufferValue(
  const ABytes: TArray<Byte>): TGpJsValue;
begin
  Result := MakeArrayBufferVal(Self, ABytes);
end;

function TGpJsBuiltins.MakeUint8ArrayValue(
  const ABytes: TArray<Byte>): TGpJsValue;
begin
  Result := MakeTypedViewVal(Self, 1,
    MakeArrayBufferVal(Self, ABytes), 0, Length(ABytes));
end;

procedure TGpJsBuiltins.InstallTypedArrays;
var
  TAP, ABP, DVP, TypedArrayCtor: IGpJsObject;
  I: Integer;

  procedure AddTaCtor(const AKind: Integer);
  var
    KindProto: IGpJsObject;
    CtorObj: TGpJsNativeFunction;
  begin
    KindProto := TGpJsObject.Create;
    FTaProtos[AKind] := KindProto;
    var Kind := AKind;
    var BPE := GpJsTypedArrayBPE(Kind);
    CtorObj := TGpJsNativeFunction.Create(TA_NAMES[Kind],
      function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
        out AResult: TGpJsValue): Boolean
      var
        O: IGpJsObject;
        Arg0: TGpJsValue;
        BufVal: TGpJsValue;
        BufObj: IGpJsObject;
        Offset, LengthElems, BufLen: Int64;
        D: Double;
        Items: TArray<TGpJsValue>;
        SrcObj: IGpJsObject;
        Bytes: TArray<Byte>;
        J: Int64;
        Num: Double;
      begin
        AResult := TGpJsValue.MakeUndefined;
        if not (TryAsObj(AThis, O) and (O.Prototype = KindProto)) then
          Exit(False);
        Arg0 := ArgAt(AArgs, 0);
        BufVal := TGpJsValue.MakeUndefined;
        Offset := 0;
        if TryAsObj(Arg0, SrcObj) and IsArrayBufferObj(SrcObj) then
        begin
          BufVal := Arg0;
          BufLen := Length(SrcObj.GetByteData);
          Offset := 0;
          if (Length(AArgs) > 1) and (not ArgAt(AArgs, 1).IsUndefined) then
          begin
            if not ToIntegerOrInf(AArgs[1], D) then
              Exit(False);
            if IsNan(D) then
              D := 0;
            Offset := Trunc(D);
            if (Offset < 0) or (Offset > BufLen) or
              ((Offset mod BPE) <> 0) then
              Exit(False);
          end;
          if (Length(AArgs) > 2) and (not ArgAt(AArgs, 2).IsUndefined) then
          begin
            if not ToIntegerOrInf(AArgs[2], D) then
              Exit(False);
            if IsNan(D) then
              D := 0;
            LengthElems := Trunc(D);
            if (LengthElems < 0) or
              (Offset + LengthElems * BPE > BufLen) then
              Exit(False);
          end
          else
          begin
            if ((BufLen - Offset) mod BPE) <> 0 then
              Exit(False);
            LengthElems := (BufLen - Offset) div BPE;
          end;
        end
        else if Arg0.IsObject then
        begin
          // Iterable or array-like element source.
          Items := nil;
          if SrcObj.GetTypedArrayKind >= 0 then
          begin
            LengthElems := SrcObj.GetTypedArrayLength;
            SetLength(Bytes, LengthElems * BPE);
            BufVal := MakeArrayBufferVal(Self, Bytes);
            TryAsObj(BufVal, BufObj);
            O.SetTypedArrayKind(Kind, 0, LengthElems);
            O.SetInternalValue(BufVal);
            for J := 0 to LengthElems - 1 do
            begin
              if not SrcObj.TypedArrayGetNumber(J, Num) then
                Num := Double.NaN;
              O.TypedArraySetNumber(J, Num);
            end;
            AResult := AThis;
            Exit(True);
          end;
          if not CollectViaIterator(Arg0, Items) then
          begin
            var Len2: Int64;
            if not ToLength(SrcObj, Len2) then
              Exit(False);
            SetLength(Items, Len2);
            for J := 0 to Len2 - 1 do
              if not SrcObj.TryGet(IntToStr(J), Items[J]) then
                Items[J] := TGpJsValue.MakeUndefined;
          end;
          LengthElems := Length(Items);
          SetLength(Bytes, LengthElems * BPE);
          BufVal := MakeArrayBufferVal(Self, Bytes);
          O.SetTypedArrayKind(Kind, 0, LengthElems);
          O.SetInternalValue(BufVal);
          for J := 0 to LengthElems - 1 do
          begin
            if not JsToNumber(Items[J], Num) then
              Exit(False);
            O.TypedArraySetNumber(J, Num);
          end;
          AResult := AThis;
          Exit(True);
        end
        else
        begin
          // Length form.
          if Arg0.IsUndefined then
            D := 0
          else if not JsToNumber(Arg0, D) then
            Exit(False)
          else if IsNan(D) then
            D := 0;
          LengthElems := Trunc(D);
          if (LengthElems < 0) or (LengthElems > 4294967295) then
            Exit(False);
          if LengthElems * BPE > 67108864 then
            Exit(False); // staged allocation guard
          SetLength(Bytes, LengthElems * BPE);
          BufVal := MakeArrayBufferVal(Self, Bytes);
        end;
        O.SetTypedArrayKind(Kind, Offset, LengthElems);
        O.SetInternalValue(BufVal);
        AResult := AThis;
        Result := True;
      end, 3);
    CtorObj.SetConstructible(True);
    FTaCtors[AKind] := CtorObj;
    FinishCtor(CtorObj, KindProto, FTypedArrayProto);
    CtorObj.TrySetPrototype(TypedArrayCtor);
    DefData(CtorObj, 'BYTES_PER_ELEMENT', TGpJsValue.MakeNumber(BPE),
      False, False, False);
    DefData(KindProto, 'BYTES_PER_ELEMENT', TGpJsValue.MakeNumber(BPE),
      True, False, True);
    KindProto.DefineOwnByKey(GpJsWellKnownSymbol('toStringTag'),
      TGpJsValue.MakeString(TA_NAMES[Kind]), True, False, True);
  end;

  procedure AddDataViewMethod(const AName: string; const AKind: Integer;
    const AIsGet: Boolean);
  var
    Size: Integer;
  begin
    Size := GpJsTypedArrayBPE(AKind);
    DefMethod(DVP, AName,
      function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
        out AResult: TGpJsValue): Boolean
      var
        O, BufObj: IGpJsObject;
        Data: TJsDataViewData;
        BufVal: TGpJsValue;
        Bytes: TArray<Byte>;
        DOff, DVal: Double;
        Pos, I: Int64;
        LittleEndian: Boolean;
        U: UInt64;
        B: Byte;
      begin
        AResult := TGpJsValue.MakeUndefined;
        Result := True;
        if not TryAsObj(AThis, O) or
          (not (O.GetInternalData is TJsDataViewData)) then
          Exit(False);
        Data := TJsDataViewData(O.GetInternalData);
        if not O.TryGetInternalValue(BufVal) then
          Exit(False);
        TryAsObj(BufVal, BufObj);
        Bytes := BufObj.GetByteData;
        if not ToIntegerOrInf(ArgAt(AArgs, 0), DOff) then
          Exit(False);
        if IsNan(DOff) then
          DOff := 0;
        Pos := Data.ByteOffset + Trunc(DOff);
        if (Pos < 0) or (Pos + Size > Data.ByteOffset + Data.ByteLength) then
          Exit(False);
        if AIsGet then
        begin
          LittleEndian := False;
          U := 0;
          for I := 0 to Size - 1 do
          begin
            B := Bytes[Pos + I];
            if LittleEndian then
              U := U or (UInt64(B) shl (I * 8))
            else
              U := (U shl 8) or B;
          end;
          AResult := TGpJsValue.MakeNumber(DecodeElement(AKind, U));
        end
        else
        begin
          if not JsToNumber(ArgAt(AArgs, 1), DVal) then
            Exit(False);
          LittleEndian := False;
          if (Length(AArgs) > 2) and (not ArgAt(AArgs, 2).IsUndefined) then
            LittleEndian := ArgAt(AArgs, 2).ToBoolean;
          var Enc: UInt64;
          EncodeElement(AKind, DVal, Enc);
          for I := 0 to Size - 1 do
          begin
            var ByteVal: Byte;
            if LittleEndian then
            begin
              ByteVal := Byte(Enc and $FF);
              Enc := Enc shr 8;
            end
            else
            begin
              var Shift := (Size - 1 - I) * 8;
              ByteVal := Byte((Enc shr Shift) and $FF);
            end;
            Bytes[Pos + I] := ByteVal;
          end;
          BufObj.SetByteData(Bytes);
        end;
      end, 1);
  end;

  procedure AddDataViewMethods(const ADV: IGpJsObject);
  begin
    // DVP is the enclosing InstallTypedArrays local in scope for
    // AddDataViewMethod; ADV is the same object (kept for clarity
    // at the call site).
    AddDataViewMethod('getInt8', 0, True);
    AddDataViewMethod('getUint8', 1, True);
    AddDataViewMethod('getInt16', 3, True);
    AddDataViewMethod('getUint16', 4, True);
    AddDataViewMethod('getInt32', 5, True);
    AddDataViewMethod('getUint32', 6, True);
    AddDataViewMethod('getFloat32', 7, True);
    AddDataViewMethod('getFloat64', 8, True);
    AddDataViewMethod('setInt8', 0, False);
    AddDataViewMethod('setUint8', 1, False);
    AddDataViewMethod('setInt16', 3, False);
    AddDataViewMethod('setUint16', 4, False);
    AddDataViewMethod('setInt32', 5, False);
    AddDataViewMethod('setUint32', 6, False);
    AddDataViewMethod('setFloat32', 7, False);
    AddDataViewMethod('setFloat64', 8, False);
  end;

  procedure AddTypedArrayMethods(const ATA: IGpJsObject);
  var
    SelfB: TGpJsBuiltins;
  begin
    SelfB := Self;
    DefMethod(ATA, 'set',
      function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
        out AResult: TGpJsValue): Boolean
      var
        O, SrcObj: IGpJsObject;
        Len, SrcLen, Off, I: Int64;
        D: Double;
        Num: Double;
        V: TGpJsValue;
      begin
        AResult := TGpJsValue.MakeUndefined;
        if not ReceiverTypedArray(AThis, O) then
          Exit(False);
        Len := O.GetTypedArrayLength;
        Off := 0;
        if (Length(AArgs) > 1) and (not ArgAt(AArgs, 1).IsUndefined) then
        begin
          if not ToIntegerOrInf(AArgs[1], D) then
            Exit(False);
          if IsNan(D) then
            D := 0;
          Off := Trunc(D);
          if Off < 0 then
            Exit(False);
        end;
        if TryAsObj(ArgAt(AArgs, 0), SrcObj) and
          (SrcObj.GetTypedArrayKind >= 0) then
        begin
          SrcLen := SrcObj.GetTypedArrayLength;
          if Off + SrcLen > Len then
            Exit(False);
          for I := 0 to SrcLen - 1 do
          begin
            if not SrcObj.TypedArrayGetNumber(I, Num) then
              Num := Double.NaN;
            O.TypedArraySetNumber(Off + I, Num);
          end;
          Result := True;
          Exit;
        end;
        if not TryAsObj(ArgAt(AArgs, 0), SrcObj) then
          Exit(False);
        if not ToLength(SrcObj, SrcLen) then
          Exit(False);
        if Off + SrcLen > Len then
          Exit(False);
        for I := 0 to SrcLen - 1 do
        begin
          SrcObj.TryGet(IntToStr(I), V);
          if not JsToNumber(V, Num) then
            Exit(False);
          O.TypedArraySetNumber(Off + I, Num);
        end;
        Result := True;
      end, 1);
    DefMethod(ATA, 'subarray',
      function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
        out AResult: TGpJsValue): Boolean
      var
        O: IGpJsObject;
        Len, BeginIdx, EndIdx: Int64;
        BufVal: TGpJsValue;
      begin
        AResult := TGpJsValue.MakeUndefined;
        if not ReceiverTypedArray(AThis, O) then
          Exit(False);
        Len := O.GetTypedArrayLength;
        if (Length(AArgs) > 0) and (not ArgAt(AArgs, 0).IsUndefined) then
        begin
          if not TaIndexRelative(AArgs[0], Len, False, BeginIdx) then
            Exit(False);
        end
        else
          BeginIdx := 0;
        if (Length(AArgs) > 1) and (not ArgAt(AArgs, 1).IsUndefined) then
        begin
          if not TaIndexRelative(AArgs[1], Len, True, EndIdx) then
            Exit(False);
        end
        else
          EndIdx := Len;
        if EndIdx < BeginIdx then
          EndIdx := BeginIdx;
        if not O.TryGetInternalValue(BufVal) then
          Exit(False);
        var BPE := GpJsTypedArrayBPE(O.GetTypedArrayKind);
        AResult := MakeTypedViewVal(SelfB, O.GetTypedArrayKind, BufVal,
          O.GetTypedArrayOffset + BeginIdx * BPE, EndIdx - BeginIdx,
          O.Prototype);
        Result := True;
      end, 2);
    DefMethod(ATA, 'slice',
      function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
        out AResult: TGpJsValue): Boolean
      var
        O: IGpJsObject;
        Len, BeginIdx, EndIdx, I: Int64;
        BufVal: TGpJsValue;
        BPE: Integer;
        NewBytes: TArray<Byte>;
        SrcBytes: TArray<Byte>;
        BufObj: IGpJsObject;
      begin
        AResult := TGpJsValue.MakeUndefined;
        if not ReceiverTypedArray(AThis, O) then
          Exit(False);
        Len := O.GetTypedArrayLength;
        BeginIdx := 0;
        EndIdx := Len;
        if (Length(AArgs) > 0) and (not ArgAt(AArgs, 0).IsUndefined) then
          if not TaIndexRelative(AArgs[0], Len, False, BeginIdx) then
            Exit(False);
        if (Length(AArgs) > 1) and (not ArgAt(AArgs, 1).IsUndefined) then
          if not TaIndexRelative(AArgs[1], Len, True, EndIdx) then
            Exit(False);
        if EndIdx < BeginIdx then
          EndIdx := BeginIdx;
        if not O.TryGetInternalValue(BufVal) then
          Exit(False);
        TryAsObj(BufVal, BufObj);
        SrcBytes := BufObj.GetByteData;
        BPE := GpJsTypedArrayBPE(O.GetTypedArrayKind);
        var SlicedView: TGpJsValue;
        if not SelfB.SpeciesTypedResult(O, O.GetTypedArrayKind,
          EndIdx - BeginIdx, SlicedView) then
          Exit(False);
        var SlicedObj: IGpJsObject;
        TryAsObj(SlicedView, SlicedObj);
        if SlicedObj.GetTypedArrayKind = O.GetTypedArrayKind then
        begin
          var DestBufVal: TGpJsValue;
          var DestBufObj: IGpJsObject;
          SlicedObj.TryGetInternalValue(DestBufVal);
          TryAsObj(DestBufVal, DestBufObj);
          SetLength(NewBytes, (EndIdx - BeginIdx) * BPE);
          for I := 0 to High(NewBytes) do
            NewBytes[I] := SrcBytes[O.GetTypedArrayOffset + BeginIdx * BPE + I];
          DestBufObj.SetByteData(NewBytes);
        end;
        AResult := SlicedView;
        Result := True;
      end, 2);
    DefMethod(ATA, 'fill',
      function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
        out AResult: TGpJsValue): Boolean
      var
        O: IGpJsObject;
        Len, BeginIdx, EndIdx, I: Int64;
        D: Double;
      begin
        AResult := TGpJsValue.MakeUndefined;
        if not ReceiverTypedArray(AThis, O) then
          Exit(False);
        if not JsToNumber(ArgAt(AArgs, 0), D) then
          Exit(False);
        Len := O.GetTypedArrayLength;
        BeginIdx := 0;
        EndIdx := Len;
        if (Length(AArgs) > 1) and (not ArgAt(AArgs, 1).IsUndefined) then
          if not TaIndexRelative(AArgs[1], Len, False, BeginIdx) then
            Exit(False);
        if (Length(AArgs) > 2) and (not ArgAt(AArgs, 2).IsUndefined) then
          if not TaIndexRelative(AArgs[2], Len, True, EndIdx) then
            Exit(False);
        for I := BeginIdx to EndIdx - 1 do
          O.TypedArraySetNumber(I, D);
        AResult := AThis;
        Result := True;
      end, 1);
    DefMethod(ATA, 'join',
      function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
        out AResult: TGpJsValue): Boolean
      var
        O: IGpJsObject;
        Len, I: Int64;
        Sep, S: string;
        Num: Double;
      begin
        AResult := TGpJsValue.MakeUndefined;
        if not ReceiverTypedArray(AThis, O) then
          Exit(False);
        Len := O.GetTypedArrayLength;
        Sep := ',';
        if (Length(AArgs) > 0) and (not ArgAt(AArgs, 0).IsUndefined) then
          if not JsToString(ArgAt(AArgs, 0), Sep) then
            Exit(False);
        S := '';
        for I := 0 to Len - 1 do
        begin
          if I > 0 then
            S := S + Sep;
          if O.TypedArrayGetNumber(I, Num) then
            S := S + TGpJsValue.MakeNumber(Num).ToJsString;
        end;
        AResult := TGpJsValue.MakeString(S);
        Result := True;
      end, 1);
    DefMethod(ATA, 'toString',
      function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
        out AResult: TGpJsValue): Boolean
      var
        O: IGpJsObject;
        JoinVal, R: TGpJsValue;
      begin
        AResult := TGpJsValue.MakeUndefined;
        if not ReceiverTypedArray(AThis, O) then
          Exit(False);
        if not O.TryGet('join', JoinVal) then
          Exit(False);
        Result := CallValue(JoinVal, AThis, nil, R);
        AResult := R;
      end, 0);
    DefMethod(ATA, 'indexOf',
      function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
        out AResult: TGpJsValue): Boolean
      var
        O: IGpJsObject;
        Len, FromI, I: Int64;
        D, Num: Double;
        Search: TGpJsValue;
      begin
        AResult := TGpJsValue.MakeNumber(-1);
        if not ReceiverTypedArray(AThis, O) then
          Exit(False);
        if not JsToNumber(ArgAt(AArgs, 0), D) then
          Exit(False);
        Len := O.GetTypedArrayLength;
        FromI := 0;
        if (Length(AArgs) > 1) and (not ArgAt(AArgs, 1).IsUndefined) then
        begin
          var Rel: Int64;
          if not TaIndexRelative(AArgs[1], Len, False, Rel) then
            Exit(False);
          FromI := Rel;
        end;
        Search := TGpJsValue.MakeNumber(D);
        for I := FromI to Len - 1 do
        begin
          if O.TypedArrayGetNumber(I, Num) and
            StrictEqual(TGpJsValue.MakeNumber(Num), Search) then
          begin
            AResult := TGpJsValue.MakeNumber(I);
            Break;
          end;
        end;
        Result := True;
      end, 1);
    DefMethod(ATA, 'lastIndexOf',
      function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
        out AResult: TGpJsValue): Boolean
      var
        O: IGpJsObject;
        Len, FromI, I: Int64;
        D, Num: Double;
        Search: TGpJsValue;
      begin
        AResult := TGpJsValue.MakeNumber(-1);
        if not ReceiverTypedArray(AThis, O) then
          Exit(False);
        if not JsToNumber(ArgAt(AArgs, 0), D) then
          Exit(False);
        Len := O.GetTypedArrayLength;
        FromI := Len - 1;
        if (Length(AArgs) > 1) and (not ArgAt(AArgs, 1).IsUndefined) then
        begin
          var DD: Double;
          if not ToIntegerOrInf(AArgs[1], DD) then
            Exit(False);
          if IsNan(DD) then
            FromI := Len - 1
          else if DD < 0 then
            FromI := ClampInt64(Len + DD, -1, Len - 1)
          else
            FromI := ClampInt64(DD, -1, Len - 1);
        end;
        Search := TGpJsValue.MakeNumber(D);
        for I := FromI downto 0 do
        begin
          if I < 0 then
            Break;
          if O.TypedArrayGetNumber(I, Num) and
            StrictEqual(TGpJsValue.MakeNumber(Num), Search) then
          begin
            AResult := TGpJsValue.MakeNumber(I);
            Break;
          end;
        end;
        Result := True;
      end, 1);
    DefMethod(ATA, 'includes',
      function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
        out AResult: TGpJsValue): Boolean
      var
        O: IGpJsObject;
        Len, FromI, I: Int64;
        D, Num: Double;
      begin
        AResult := TGpJsValue.MakeBoolean(False);
        if not ReceiverTypedArray(AThis, O) then
          Exit(False);
        if not JsToNumber(ArgAt(AArgs, 0), D) then
          Exit(False);
        Len := O.GetTypedArrayLength;
        FromI := 0;
        if (Length(AArgs) > 1) and (not ArgAt(AArgs, 1).IsUndefined) then
        begin
          var Rel: Int64;
          if not TaIndexRelative(AArgs[1], Len, False, Rel) then
            Exit(False);
          FromI := Rel;
        end;
        for I := FromI to Len - 1 do
        begin
          if O.TypedArrayGetNumber(I, Num) and
            SameValueZero(TGpJsValue.MakeNumber(Num),
              TGpJsValue.MakeNumber(D)) then
          begin
            AResult := TGpJsValue.MakeBoolean(True);
            Break;
          end;
        end;
        Result := True;
      end, 1);
    DefMethod(ATA, 'forEach',
      function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
        out AResult: TGpJsValue): Boolean
      var
        O: IGpJsObject;
        Len, I: Int64;
        Fn: TGpJsFunction;
        Num: Double;
        R: TGpJsValue;
      begin
        AResult := TGpJsValue.MakeUndefined;
        if not ReceiverTypedArray(AThis, O) then
          Exit(False);
        if not TryAsFunc(ArgAt(AArgs, 0), Fn) then
          Exit(False);
        Len := O.GetTypedArrayLength;
        for I := 0 to Len - 1 do
        begin
          if not O.TypedArrayGetNumber(I, Num) then
            Num := Double.NaN;
          if not TGpJsEvaluator.CallFunction(Fn, ArgAt(AArgs, 1),
            TArray<TGpJsValue>.Create(TGpJsValue.MakeNumber(Num),
              TGpJsValue.MakeNumber(I), AThis), R) then
            Exit(False);
        end;
        Result := True;
      end, 1);
    DefMethod(ATA, 'map',
      function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
        out AResult: TGpJsValue): Boolean
      var
        O: IGpJsObject;
        Len, I: Int64;
        Fn: TGpJsFunction;
        Num, MappedNum: Double;
        R: TGpJsValue;
        NewView: TGpJsValue;
        NewObj: IGpJsObject;
      begin
        AResult := TGpJsValue.MakeUndefined;
        if not ReceiverTypedArray(AThis, O) then
          Exit(False);
        if not TryAsFunc(ArgAt(AArgs, 0), Fn) then
          Exit(False);
        Len := O.GetTypedArrayLength;
        if not SelfB.SpeciesTypedResult(O, O.GetTypedArrayKind, Len, NewView) then
          Exit(False);
        TryAsObj(NewView, NewObj);
        for I := 0 to Len - 1 do
        begin
          if not O.TypedArrayGetNumber(I, Num) then
            Num := Double.NaN;
          if not TGpJsEvaluator.CallFunction(Fn, ArgAt(AArgs, 1),
            TArray<TGpJsValue>.Create(TGpJsValue.MakeNumber(Num),
              TGpJsValue.MakeNumber(I), AThis), R) then
            Exit(False);
          if not JsToNumber(R, MappedNum) then
            Exit(False);
          NewObj.TypedArraySetNumber(I, MappedNum);
        end;
        AResult := NewView;
        Result := True;
      end, 1);
    DefMethod(ATA, 'filter',
      function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
        out AResult: TGpJsValue): Boolean
      var
        O: IGpJsObject;
        Len, I, Count: Int64;
        Fn: TGpJsFunction;
        Num: Double;
        R: TGpJsValue;
        Items: TArray<Double>;
        NewView: TGpJsValue;
        NewObj: IGpJsObject;
      begin
        AResult := TGpJsValue.MakeUndefined;
        if not ReceiverTypedArray(AThis, O) then
          Exit(False);
        if not TryAsFunc(ArgAt(AArgs, 0), Fn) then
          Exit(False);
        Len := O.GetTypedArrayLength;
        Items := nil;
        Count := 0;
        for I := 0 to Len - 1 do
        begin
          if not O.TypedArrayGetNumber(I, Num) then
            Num := Double.NaN;
          if not TGpJsEvaluator.CallFunction(Fn, ArgAt(AArgs, 1),
            TArray<TGpJsValue>.Create(TGpJsValue.MakeNumber(Num),
              TGpJsValue.MakeNumber(I), AThis), R) then
            Exit(False);
          if R.ToBoolean then
          begin
            SetLength(Items, Count + 1);
            Items[Count] := Num;
            Inc(Count);
          end;
        end;
        if not SelfB.SpeciesTypedResult(O, O.GetTypedArrayKind, Count, NewView) then
          Exit(False);
        TryAsObj(NewView, NewObj);
        for I := 0 to Count - 1 do
          NewObj.TypedArraySetNumber(I, Items[I]);
        AResult := NewView;
        Result := True;
      end, 1);
    DefMethod(ATA, 'some',
      function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
        out AResult: TGpJsValue): Boolean
      var
        O: IGpJsObject;
        Len, I: Int64;
        Fn: TGpJsFunction;
        Num: Double;
        R: TGpJsValue;
      begin
        AResult := TGpJsValue.MakeBoolean(False);
        if not ReceiverTypedArray(AThis, O) then
          Exit(False);
        if not TryAsFunc(ArgAt(AArgs, 0), Fn) then
          Exit(False);
        Len := O.GetTypedArrayLength;
        for I := 0 to Len - 1 do
        begin
          if not O.TypedArrayGetNumber(I, Num) then
            Num := Double.NaN;
          if not TGpJsEvaluator.CallFunction(Fn, ArgAt(AArgs, 1),
            TArray<TGpJsValue>.Create(TGpJsValue.MakeNumber(Num),
              TGpJsValue.MakeNumber(I), AThis), R) then
            Exit(False);
          if R.ToBoolean then
          begin
            AResult := TGpJsValue.MakeBoolean(True);
            Break;
          end;
        end;
        Result := True;
      end, 1);
    DefMethod(ATA, 'every',
      function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
        out AResult: TGpJsValue): Boolean
      var
        O: IGpJsObject;
        Len, I: Int64;
        Fn: TGpJsFunction;
        Num: Double;
        R: TGpJsValue;
      begin
        AResult := TGpJsValue.MakeBoolean(True);
        if not ReceiverTypedArray(AThis, O) then
          Exit(False);
        if not TryAsFunc(ArgAt(AArgs, 0), Fn) then
          Exit(False);
        Len := O.GetTypedArrayLength;
        for I := 0 to Len - 1 do
        begin
          if not O.TypedArrayGetNumber(I, Num) then
            Num := Double.NaN;
          if not TGpJsEvaluator.CallFunction(Fn, ArgAt(AArgs, 1),
            TArray<TGpJsValue>.Create(TGpJsValue.MakeNumber(Num),
              TGpJsValue.MakeNumber(I), AThis), R) then
            Exit(False);
          if not R.ToBoolean then
          begin
            AResult := TGpJsValue.MakeBoolean(False);
            Break;
          end;
        end;
        Result := True;
      end, 1);
    DefMethod(ATA, 'find',
      function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
        out AResult: TGpJsValue): Boolean
      var
        O: IGpJsObject;
        Len, I: Int64;
        Fn: TGpJsFunction;
        Num: Double;
        R: TGpJsValue;
      begin
        AResult := TGpJsValue.MakeUndefined;
        if not ReceiverTypedArray(AThis, O) then
          Exit(False);
        if not TryAsFunc(ArgAt(AArgs, 0), Fn) then
          Exit(False);
        Len := O.GetTypedArrayLength;
        for I := 0 to Len - 1 do
        begin
          if not O.TypedArrayGetNumber(I, Num) then
            Num := Double.NaN;
          if not TGpJsEvaluator.CallFunction(Fn, ArgAt(AArgs, 1),
            TArray<TGpJsValue>.Create(TGpJsValue.MakeNumber(Num),
              TGpJsValue.MakeNumber(I), AThis), R) then
            Exit(False);
          if R.ToBoolean then
          begin
            AResult := TGpJsValue.MakeNumber(Num);
            Break;
          end;
        end;
        Result := True;
      end, 1);
    DefMethod(ATA, 'findIndex',
      function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
        out AResult: TGpJsValue): Boolean
      var
        O: IGpJsObject;
        Len, I: Int64;
        Fn: TGpJsFunction;
        Num: Double;
        R: TGpJsValue;
      begin
        AResult := TGpJsValue.MakeNumber(-1);
        if not ReceiverTypedArray(AThis, O) then
          Exit(False);
        if not TryAsFunc(ArgAt(AArgs, 0), Fn) then
          Exit(False);
        Len := O.GetTypedArrayLength;
        for I := 0 to Len - 1 do
        begin
          if not O.TypedArrayGetNumber(I, Num) then
            Num := Double.NaN;
          if not TGpJsEvaluator.CallFunction(Fn, ArgAt(AArgs, 1),
            TArray<TGpJsValue>.Create(TGpJsValue.MakeNumber(Num),
              TGpJsValue.MakeNumber(I), AThis), R) then
            Exit(False);
          if R.ToBoolean then
          begin
            AResult := TGpJsValue.MakeNumber(I);
            Break;
          end;
        end;
        Result := True;
      end, 1);
    DefMethod(ATA, 'findLast',
      function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
        out AResult: TGpJsValue): Boolean
      begin
        Result := TypedArrayFindLast(AThis, AArgs, False, AResult);
      end, 1);
    DefMethod(ATA, 'findLastIndex',
      function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
        out AResult: TGpJsValue): Boolean
      begin
        Result := TypedArrayFindLast(AThis, AArgs, True, AResult);
      end, 1);
    DefMethod(ATA, 'reduce',
      function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
        out AResult: TGpJsValue): Boolean
      var
        O: IGpJsObject;
        Len, I: Int64;
        Fn: TGpJsFunction;
        Num: Double;
        Acc, R: TGpJsValue;
      begin
        AResult := TGpJsValue.MakeUndefined;
        if not ReceiverTypedArray(AThis, O) then
          Exit(False);
        if not TryAsFunc(ArgAt(AArgs, 0), Fn) then
          Exit(False);
        Len := O.GetTypedArrayLength;
        I := 0;
        if Length(AArgs) > 1 then
          Acc := AArgs[1]
        else
        begin
          if Len = 0 then
            Exit(False);
          if not O.TypedArrayGetNumber(0, Num) then
            Num := Double.NaN;
          Acc := TGpJsValue.MakeNumber(Num);
          I := 1;
        end;
        while I < Len do
        begin
          if not O.TypedArrayGetNumber(I, Num) then
            Num := Double.NaN;
          if not TGpJsEvaluator.CallFunction(Fn, TGpJsValue.MakeUndefined,
            TArray<TGpJsValue>.Create(Acc, TGpJsValue.MakeNumber(Num),
              TGpJsValue.MakeNumber(I), AThis), R) then
            Exit(False);
          Acc := R;
          Inc(I);
        end;
        AResult := Acc;
        Result := True;
      end, 1);
    DefMethod(ATA, 'reduceRight',
      function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
        out AResult: TGpJsValue): Boolean
      var
        O: IGpJsObject;
        Len, I: Int64;
        Fn: TGpJsFunction;
        Num: Double;
        Acc, R: TGpJsValue;
      begin
        AResult := TGpJsValue.MakeUndefined;
        if not ReceiverTypedArray(AThis, O) then
          Exit(False);
        if not TryAsFunc(ArgAt(AArgs, 0), Fn) then
          Exit(False);
        Len := O.GetTypedArrayLength;
        I := Len - 1;
        if Length(AArgs) > 1 then
          Acc := AArgs[1]
        else
        begin
          if Len = 0 then
            Exit(False);
          if not O.TypedArrayGetNumber(I, Num) then
            Num := Double.NaN;
          Acc := TGpJsValue.MakeNumber(Num);
          Dec(I);
        end;
        while I >= 0 do
        begin
          if not O.TypedArrayGetNumber(I, Num) then
            Num := Double.NaN;
          if not TGpJsEvaluator.CallFunction(Fn, TGpJsValue.MakeUndefined,
            TArray<TGpJsValue>.Create(Acc, TGpJsValue.MakeNumber(Num),
              TGpJsValue.MakeNumber(I), AThis), R) then
            Exit(False);
          Acc := R;
          Dec(I);
        end;
        AResult := Acc;
        Result := True;
      end, 1);
    DefMethod(ATA, 'at',
      function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
        out AResult: TGpJsValue): Boolean
      var
        O: IGpJsObject;
        Len, Idx: Int64;
        D: Double;
        Num: Double;
      begin
        AResult := TGpJsValue.MakeUndefined;
        if not ReceiverTypedArray(AThis, O) then
          Exit(False);
        if not ToIntegerOrInf(ArgAt(AArgs, 0), D) then
          Exit(False);
        Len := O.GetTypedArrayLength;
        if IsNan(D) then
          Idx := 0
        else if D >= 0 then
          Idx := Trunc(D)
        else
          Idx := Len + Trunc(D);
        if (Idx >= 0) and (Idx < Len) and O.TypedArrayGetNumber(Idx, Num) then
          AResult := TGpJsValue.MakeNumber(Num);
        Result := True;
      end, 1);
    DefMethod(ATA, 'keys',
      function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
        out AResult: TGpJsValue): Boolean
      var
        O: IGpJsObject;
        Len, I: Int64;
        Items: TArray<TGpJsValue>;
      begin
        AResult := TGpJsValue.MakeUndefined;
        if not ReceiverTypedArray(AThis, O) then
          Exit(False);
        Len := O.GetTypedArrayLength;
        SetLength(Items, Len);
        for I := 0 to Len - 1 do
          Items[I] := TGpJsValue.MakeNumber(I);
         AResult := MakeSnapshotIterator(SelfB, Items, skArray);
        Result := True;
      end, 0);
    DefMethod(ATA, 'values',
      function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
        out AResult: TGpJsValue): Boolean
      var
        O: IGpJsObject;
        Len, I: Int64;
        Items: TArray<TGpJsValue>;
        Num: Double;
      begin
        AResult := TGpJsValue.MakeUndefined;
        if not ReceiverTypedArray(AThis, O) then
          Exit(False);
        Len := O.GetTypedArrayLength;
        SetLength(Items, Len);
        for I := 0 to Len - 1 do
        begin
          if not O.TypedArrayGetNumber(I, Num) then
            Num := Double.NaN;
          Items[I] := TGpJsValue.MakeNumber(Num);
        end;
         AResult := MakeSnapshotIterator(SelfB, Items, skArray);
        Result := True;
      end, 0);
    DefMethodByKey(ATA, GpJsWellKnownSymbol('iterator'), '[Symbol.iterator]',
      function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
        out AResult: TGpJsValue): Boolean
      var
        ValuesVal, R: TGpJsValue;
        O: IGpJsObject;
      begin
        AResult := TGpJsValue.MakeUndefined;
        if not ReceiverTypedArray(AThis, O) then
          Exit(False);
        if not O.TryGet('values', ValuesVal) then
          Exit(False);
        Result := CallValue(ValuesVal, AThis, nil, R);
        AResult := R;
      end, 0);
    DefMethod(ATA, 'entries',
      function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
        out AResult: TGpJsValue): Boolean
      var
        O: IGpJsObject;
        Len, I: Int64;
        Items: TArray<TGpJsValue>;
        Num: Double;
      begin
        AResult := TGpJsValue.MakeUndefined;
        if not ReceiverTypedArray(AThis, O) then
          Exit(False);
        Len := O.GetTypedArrayLength;
        SetLength(Items, Len);
        for I := 0 to Len - 1 do
        begin
          if not O.TypedArrayGetNumber(I, Num) then
            Num := Double.NaN;
          Items[I] := MakeArrayVal(SelfB,
            TArray<TGpJsValue>.Create(TGpJsValue.MakeNumber(I),
              TGpJsValue.MakeNumber(Num)));
        end;
         AResult := MakeSnapshotIterator(SelfB, Items, skArray);
        Result := True;
      end, 0);
  end;

begin
  // %TypedArray% intrinsic prototype.
  FTypedArrayProto := TGpJsObject.Create;
  TAP := FTypedArrayProto;
  TypedArrayCtor := NativeObj('TypedArray',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    begin
      AResult := TGpJsValue.MakeUndefined;
      Result := GpJsTypeError('TypedArray is an abstract constructor');
    end, 0, True, FFunctionProto);
  FinishCtor(TypedArrayCtor, TAP, FObjectProto);
  SetLength(FTaProtos, 9);
  SetLength(FTaCtors, 9);

  // ---- ArrayBuffer ----
  FArrayBufferProto := TGpJsObject.Create;
  ABP := FArrayBufferProto;
  FArrayBufferCtor := NativeObj('ArrayBuffer',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      O: IGpJsObject;
      D: Double;
      Len: Int64;
      Bytes: TArray<Byte>;
    begin
      AResult := TGpJsValue.MakeUndefined;
      if not GpJsNativeNewTarget.IsObject then
        Exit(False);
      TryAsObj(AThis, O);
      Len := 0;
      if (Length(AArgs) > 0) and (not ArgAt(AArgs, 0).IsUndefined) then
      begin
        if not ToIntegerOrInf(ArgAt(AArgs, 0), D) then
          Exit(False);
        if IsNan(D) then
          D := 0;
        Len := Trunc(D);
        if (Len < 0) or (Len > 67108864) then
          Exit(False);
      end;
      SetLength(Bytes, Len);
      O.SetTypedArrayKind(-2, 0, 0);
      O.SetByteData(Bytes);
      AResult := AThis;
      Result := True;
    end, 1, True, FFunctionProto);
  FinishCtor(FArrayBufferCtor, ABP, FObjectProto);
  ABP.DefineAccessorProperty('byteLength',
    NativeVal('get byteLength',
      function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
        out AResult: TGpJsValue): Boolean
      var
        O: IGpJsObject;
      begin
        AResult := TGpJsValue.MakeUndefined;
        if not TryAsObj(AThis, O) or not IsArrayBufferObj(O) then
          Exit(False);
        AResult := TGpJsValue.MakeNumber(Length(O.GetByteData));
        Result := True;
      end, 0),
    TGpJsValue.MakeUndefined, False, True);
  DefMethod(ABP, 'slice',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      O: IGpJsObject;
      BufLen, Start, Finish: Int64;
      D: Double;
      NewBytes: TArray<Byte>;
      Src: TArray<Byte>;
      I: Int64;
    begin
      AResult := TGpJsValue.MakeUndefined;
      if not TryAsObj(AThis, O) or not IsArrayBufferObj(O) then
        Exit(False);
      Src := O.GetByteData;
      BufLen := Length(Src);
      Start := 0;
      Finish := BufLen;
      if (Length(AArgs) > 0) and (not ArgAt(AArgs, 0).IsUndefined) then
      begin
        if not ToIntegerOrInf(AArgs[0], D) then
          Exit(False);
        if IsNan(D) then
          Start := 0
        else if D < 0 then
          Start := Max(0, BufLen + Trunc(D))
        else
          Start := Min(BufLen, Trunc(D));
      end;
      if (Length(AArgs) > 1) and (not ArgAt(AArgs, 1).IsUndefined) then
      begin
        if not ToIntegerOrInf(AArgs[1], D) then
          Exit(False);
        if IsNan(D) then
          Finish := BufLen
        else if D < 0 then
          Finish := Max(0, BufLen + Trunc(D))
        else
          Finish := Min(BufLen, Trunc(D));
      end;
      if Finish < Start then
        Finish := Start;
      SetLength(NewBytes, Finish - Start);
      for I := Start to Finish - 1 do
        NewBytes[I - Start] := Src[I];
      AResult := MakeArrayBufferVal(Self, NewBytes);
      Result := True;
    end, 2);
  ABP.DefineOwnByKey(GpJsWellKnownSymbol('toStringTag'),
    TGpJsValue.MakeString('ArrayBuffer'), True, False, True);
  DefMethod(FArrayBufferCtor, 'isView',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      O: IGpJsObject;
    begin
      AResult := TGpJsValue.MakeBoolean(
        TryAsObj(ArgAt(AArgs, 0), O) and
        ((O.GetTypedArrayKind >= 0) or
         (O.GetInternalData is TJsDataViewData)));
      Result := True;
    end, 1);

  // ---- %TypedArray%.prototype accessors ----
  TAP.DefineAccessorProperty('buffer',
    NativeVal('get buffer',
      function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
        out AResult: TGpJsValue): Boolean
      var
        O: IGpJsObject;
      begin
        AResult := TGpJsValue.MakeUndefined;
        if not TryAsObj(AThis, O) or (O.GetTypedArrayKind < 0) then
          Exit(False);
        Result := O.TryGetInternalValue(AResult);
      end, 0),
    TGpJsValue.MakeUndefined, False, True);
  TAP.DefineAccessorProperty('byteLength',
    NativeVal('get byteLength',
      function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
        out AResult: TGpJsValue): Boolean
      var
        O: IGpJsObject;
      begin
        AResult := TGpJsValue.MakeUndefined;
        if not ReceiverTypedArray(AThis, O) then
          Exit(False);
        AResult := TGpJsValue.MakeNumber(
          O.GetTypedArrayLength * GpJsTypedArrayBPE(O.GetTypedArrayKind));
        Result := True;
      end, 0),
    TGpJsValue.MakeUndefined, False, True);
  TAP.DefineAccessorProperty('byteOffset',
    NativeVal('get byteOffset',
      function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
        out AResult: TGpJsValue): Boolean
      var
        O: IGpJsObject;
      begin
        AResult := TGpJsValue.MakeUndefined;
        if not ReceiverTypedArray(AThis, O) then
          Exit(False);
        AResult := TGpJsValue.MakeNumber(O.GetTypedArrayOffset);
        Result := True;
      end, 0),
    TGpJsValue.MakeUndefined, False, True);
  TAP.DefineAccessorProperty('length',
    NativeVal('get length',
      function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
        out AResult: TGpJsValue): Boolean
      var
        O: IGpJsObject;
      begin
        AResult := TGpJsValue.MakeUndefined;
        if not ReceiverTypedArray(AThis, O) then
          Exit(False);
        AResult := TGpJsValue.MakeNumber(O.GetTypedArrayLength);
        Result := True;
      end, 0),
    TGpJsValue.MakeUndefined, False, True);
  TAP.DefineAccessorByKey(GpJsWellKnownSymbol('toStringTag'),
    NativeVal('get [Symbol.toStringTag]',
      function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
        out AResult: TGpJsValue): Boolean
      var
        O: IGpJsObject;
      begin
        AResult := TGpJsValue.MakeUndefined;
        if not ReceiverTypedArray(AThis, O) then
          Exit(False);
        AResult := TGpJsValue.MakeString(TA_NAMES[O.GetTypedArrayKind]);
        Result := True;
      end, 0),
    TGpJsValue.MakeUndefined, False, True);

  for I := 0 to High(TA_NAMES) do
    AddTaCtor(I);

  // ---- DataView ----
  FDataViewProto := TGpJsObject.Create;
  DVP := FDataViewProto;
  FDataViewCtor := NativeObj('DataView',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      O, BufObj: IGpJsObject;
      BufVal: TGpJsValue;
      D: Double;
      Offset, ByteLength, BufLen: Int64;
      Data: TJsDataViewData;
    begin
      AResult := TGpJsValue.MakeUndefined;
      if not GpJsNativeNewTarget.IsObject then
        Exit(False);
      TryAsObj(AThis, O);
      BufVal := ArgAt(AArgs, 0);
      if not TryAsObj(BufVal, BufObj) or not IsArrayBufferObj(BufObj) then
        Exit(False);
      BufLen := Length(BufObj.GetByteData);
      Offset := 0;
      if (Length(AArgs) > 1) and (not ArgAt(AArgs, 1).IsUndefined) then
      begin
        if not ToIntegerOrInf(AArgs[1], D) then
          Exit(False);
        if IsNan(D) then
          D := 0;
        Offset := Trunc(D);
        if (Offset < 0) or (Offset > BufLen) then
          Exit(False);
      end;
      ByteLength := BufLen - Offset;
      if (Length(AArgs) > 2) and (not ArgAt(AArgs, 2).IsUndefined) then
      begin
        if not ToIntegerOrInf(AArgs[2], D) then
          Exit(False);
        if IsNan(D) then
          D := 0;
        ByteLength := Trunc(D);
        if (ByteLength < 0) or (Offset + ByteLength > BufLen) then
          Exit(False);
      end;
      Data := TJsDataViewData.Create;
      Data.ByteOffset := Offset;
      Data.ByteLength := ByteLength;
      O.SetInternalData(Data);
      O.SetInternalValue(BufVal);
      AResult := AThis;
      Result := True;
    end, 3, True, FFunctionProto);
  FinishCtor(FDataViewCtor, DVP, FObjectProto);
  DVP.DefineAccessorProperty('buffer',
    NativeVal('get buffer',
      function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
        out AResult: TGpJsValue): Boolean
      var
        O: IGpJsObject;
      begin
        AResult := TGpJsValue.MakeUndefined;
        if not TryAsObj(AThis, O) or
          (not (O.GetInternalData is TJsDataViewData)) then
          Exit(False);
        Result := O.TryGetInternalValue(AResult);
      end, 0),
    TGpJsValue.MakeUndefined, False, True);
  DVP.DefineAccessorProperty('byteLength',
    NativeVal('get byteLength',
      function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
        out AResult: TGpJsValue): Boolean
      var
        O: IGpJsObject;
      begin
        AResult := TGpJsValue.MakeUndefined;
        if not TryAsObj(AThis, O) or
          (not (O.GetInternalData is TJsDataViewData)) then
          Exit(False);
        AResult := TGpJsValue.MakeNumber(
          TJsDataViewData(O.GetInternalData).ByteLength);
        Result := True;
      end, 0),
    TGpJsValue.MakeUndefined, False, True);
  DVP.DefineAccessorProperty('byteOffset',
    NativeVal('get byteOffset',
      function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
        out AResult: TGpJsValue): Boolean
      var
        O: IGpJsObject;
      begin
        AResult := TGpJsValue.MakeUndefined;
        if not TryAsObj(AThis, O) or
          (not (O.GetInternalData is TJsDataViewData)) then
          Exit(False);
        AResult := TGpJsValue.MakeNumber(
          TJsDataViewData(O.GetInternalData).ByteOffset);
        Result := True;
      end, 0),
    TGpJsValue.MakeUndefined, False, True);
  AddDataViewMethods(DVP);
  DVP.DefineOwnByKey(GpJsWellKnownSymbol('toStringTag'),
    TGpJsValue.MakeString('DataView'), True, False, True);

  // %TypedArray%.prototype methods (shared by all kinds).
  AddTypedArrayMethods(TAP);
end;
type
  TJsNumberFmtData = class(TGpJsInternalData)
  public
    MinFrac: Integer;
    MaxFrac: Integer;
    Grouping: Boolean;
  end;

function GroupIntegerString(const AIntPart: string): string;
var
  I,digits: Integer;
  S: string;
  Neg: Boolean;
begin
  S := AIntPart;
  Neg := False;
  if (Length(S) > 0) and (S[1] = '-') then
  begin
    Neg := True;
    S := Copy(S, 2, MaxInt);
  end;
  Result := '';
  digits := 0;
  for I := Length(S) downto 1 do
  begin
    if (digits > 0) and ((digits mod 3) = 0) then
      Result := ',' + Result;
    Result := S[I] + Result;
    Inc(digits);
  end;
  if Neg then
    Result := '-' + Result;
end;

procedure TGpJsBuiltins.InstallIntl;
var
  IntlObj, NFProto, DTProto, ColProto: IGpJsObject;
begin
  IntlObj := NewPlainObject(FObjectProto);
  IntlObj.DefineOwnByKey(GpJsWellKnownSymbol('toStringTag'),
    TGpJsValue.MakeString('Intl'), True, False, True);

  // ---- Intl.NumberFormat (staged: en-US decimal formatting) ----
  NFProto := TGpJsObject.Create;
  var NFCtor := NativeObj('NumberFormat',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      O, OptObj: IGpJsObject;
      Data: TJsNumberFmtData;
      V: TGpJsValue;
      D: Double;
    begin
      AResult := TGpJsValue.MakeUndefined;
      if not (TryAsObj(AThis, O) and (O.Prototype = NFProto)) then
        Exit(False);
      Data := TJsNumberFmtData.Create;
      Data.MinFrac := 0;
      Data.MaxFrac := 3;
      Data.Grouping := True;
      V := ArgAt(AArgs, 1);
      if TryAsObj(V, OptObj) then
      begin
        var FV: TGpJsValue;
        if OptObj.TryGet('minimumFractionDigits', FV) and
          (not FV.IsUndefined) then
        begin
          if not ToIntegerOrInf(FV, D) then
            Exit(False);
          if IsNan(D) then
            Data.MinFrac := 0
          else
            Data.MinFrac := Max(0, Min(100, Trunc(D)));
        end;
        if OptObj.TryGet('maximumFractionDigits', FV) and
          (not FV.IsUndefined) then
        begin
          if not ToIntegerOrInf(FV, D) then
            Exit(False);
          if IsNan(D) then
            Data.MaxFrac := 0
          else
            Data.MaxFrac := Max(Data.MinFrac, Min(100, Trunc(D)));
        end;
        if OptObj.TryGet('useGrouping', FV) and
          (not FV.IsUndefined) then
          Data.Grouping := FV.ToBoolean;
      end;
      O.SetInternalData(Data);
      AResult := AThis;
      Result := True;
    end, 0, True, FFunctionProto);
  FinishCtor(NFCtor, NFProto, FObjectProto);
  DefMethod(NFProto, 'format',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      O: IGpJsObject;
      Data: TJsNumberFmtData;
      V: TGpJsValue;
      D: Double;
      FixedStr, IntPart, FracPart: string;
      DotPos: Integer;
    begin
      AResult := TGpJsValue.MakeUndefined;
      if not TryAsObj(AThis, O) or
        (not (O.GetInternalData is TJsNumberFmtData)) then
        Exit(False);
      Data := TJsNumberFmtData(O.GetInternalData);
      V := ArgAt(AArgs, 0);
      if V.IsBigInt then
      begin
        var BS: string;
        BS := V.BigIntToString;
        if Data.Grouping then
          BS := GroupIntegerString(BS);
        AResult := TGpJsValue.MakeString(BS);
        Exit(True);
      end;
      if not JsToNumber(V, D) then
        Exit(False);
      if IsNan(D) then
      begin
        AResult := TGpJsValue.MakeString('NaN');
        Exit(True);
      end;
      if IsInfinite(D) then
      begin
        if D < 0 then
          AResult := TGpJsValue.MakeString('-∞')
        else
          AResult := TGpJsValue.MakeString('∞');
        Exit(True);
      end;
      if not GpJsNumberToFixedString(D, Data.MaxFrac, FixedStr) then
        Exit(False);
      DotPos := Pos('.', FixedStr);
      if DotPos > 0 then
      begin
        IntPart := Copy(FixedStr, 1, DotPos - 1);
        FracPart := Copy(FixedStr, DotPos + 1, MaxInt);
        while (Length(FracPart) > Data.MinFrac) and
          (FracPart[Length(FracPart)] = '0') do
          FracPart := Copy(FracPart, 1, Length(FracPart) - 1);
      end
      else
      begin
        IntPart := FixedStr;
        FracPart := '';
        var ZI := 0;
        while ZI < Data.MinFrac do
        begin
          FracPart := FracPart + '0';
          Inc(ZI);
        end;
      end;
      if Data.Grouping then
        IntPart := GroupIntegerString(IntPart);
      if FracPart <> '' then
        FixedStr := IntPart + '.' + FracPart
      else
        FixedStr := IntPart;
      AResult := TGpJsValue.MakeString(FixedStr);
      Result := True;
    end, 1);
  DefMethod(NFProto, 'resolvedOptions',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      O: IGpJsObject;
      Data: TJsNumberFmtData;
      Res: IGpJsObject;
    begin
      AResult := TGpJsValue.MakeUndefined;
      if not TryAsObj(AThis, O) or
        (not (O.GetInternalData is TJsNumberFmtData)) then
        Exit(False);
      Data := TJsNumberFmtData(O.GetInternalData);
      Res := NewPlainObject(Self.FObjectProto);
      Res.DefineOwnProperty('locale', TGpJsValue.MakeString('en-US'),
        True, True, True);
      Res.DefineOwnProperty('numberingSystem', TGpJsValue.MakeString('latn'),
        True, True, True);
      Res.DefineOwnProperty('style', TGpJsValue.MakeString('decimal'),
        True, True, True);
      Res.DefineOwnProperty('minimumFractionDigits',
        TGpJsValue.MakeNumber(Data.MinFrac), True, True, True);
      Res.DefineOwnProperty('maximumFractionDigits',
        TGpJsValue.MakeNumber(Data.MaxFrac), True, True, True);
      Res.DefineOwnProperty('useGrouping',
        TGpJsValue.MakeBoolean(Data.Grouping), True, True, True);
      AResult := TGpJsValue.MakeObject(Res);
      Result := True;
    end, 0);
  NFProto.DefineOwnByKey(GpJsWellKnownSymbol('toStringTag'),
    TGpJsValue.MakeString('Intl.NumberFormat'), True, False, True);

  // ---- Intl.DateTimeFormat (staged: en-US M/D/YYYY) ----
  DTProto := TGpJsObject.Create;
  var DTCtor := NativeObj('DateTimeFormat',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      O: IGpJsObject;
    begin
      AResult := TGpJsValue.MakeUndefined;
      if not (TryAsObj(AThis, O) and (O.Prototype = DTProto)) then
        Exit(False);
      AResult := AThis;
      Result := True;
    end, 0, True, FFunctionProto);
  FinishCtor(DTCtor, DTProto, FObjectProto);
  DefMethod(DTProto, 'format',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      O: IGpJsObject;
      V: TGpJsValue;
      Ms, D: Double;
      Y, Mo, Da, Wd, H, Mi, S, Msp: Int64;
    begin
      AResult := TGpJsValue.MakeUndefined;
      if not TryAsObj(AThis, O) then
        Exit(False);
      V := ArgAt(AArgs, 0);
      Ms := Double.NaN;
      if V.IsUndefined then
        Ms := NowMs
      else if V.IsString then
      begin
        if not ParseISODate(V.StringValue, Ms) then
          Ms := Double.NaN;
      end
      else if V.IsObject then
      begin
        var Prim: TGpJsValue;
        if V.IsObject and TryAsObj(V, O) and
          O.TryGetInternalValue(Prim) and Prim.IsNumber then
          Ms := Prim.Number
        else if not JsToNumber(V, D) then
          Exit(False)
        else
          Ms := D;
      end
      else if not JsToNumber(V, D) then
        Exit(False)
      else
        Ms := D;
      if IsNan(Ms) then
      begin
        AResult := TGpJsValue.MakeString('Invalid Date');
        Exit(True);
      end;
      MsToFields(Ms, Y, Mo, Da, Wd, H, Mi, S, Msp);
      AResult := TGpJsValue.MakeString(
        IntToStr(Mo + 1) + '/' + IntToStr(Da) + '/' + IntToStr(Y));
      Result := True;
    end, 1);
  DefMethod(DTProto, 'resolvedOptions',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      Res: IGpJsObject;
    begin
      AResult := TGpJsValue.MakeUndefined;
      Res := NewPlainObject(Self.FObjectProto);
      Res.DefineOwnProperty('locale', TGpJsValue.MakeString('en-US'),
        True, True, True);
      Res.DefineOwnProperty('calendar', TGpJsValue.MakeString('gregory'),
        True, True, True);
      Res.DefineOwnProperty('numberingSystem', TGpJsValue.MakeString('latn'),
        True, True, True);
      AResult := TGpJsValue.MakeObject(Res);
      Result := True;
    end, 0);
  DTProto.DefineOwnByKey(GpJsWellKnownSymbol('toStringTag'),
    TGpJsValue.MakeString('Intl.DateTimeFormat'), True, False, True);

  // ---- Intl.Collator (staged: code-unit compare) ----
  ColProto := TGpJsObject.Create;
  var ColCtor := NativeObj('Collator',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      O: IGpJsObject;
    begin
      AResult := TGpJsValue.MakeUndefined;
      if not (TryAsObj(AThis, O) and (O.Prototype = ColProto)) then
        Exit(False);
      AResult := AThis;
      Result := True;
    end, 0, True, FFunctionProto);
  FinishCtor(ColCtor, ColProto, FObjectProto);
  DefMethod(ColProto, 'compare',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      Sa, Sb: string;
    begin
      AResult := TGpJsValue.MakeUndefined;
      if not JsToString(ArgAt(AArgs, 0), Sa) then
        Exit(False);
      if not JsToString(ArgAt(AArgs, 1), Sb) then
        Exit(False);
      if Sa < Sb then
        AResult := TGpJsValue.MakeNumber(-1)
      else if Sa > Sb then
        AResult := TGpJsValue.MakeNumber(1)
      else
        AResult := TGpJsValue.MakeNumber(0);
      Result := True;
    end, 2);
  DefMethod(ColProto, 'resolvedOptions',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      Res: IGpJsObject;
    begin
      AResult := TGpJsValue.MakeUndefined;
      Res := NewPlainObject(Self.FObjectProto);
      Res.DefineOwnProperty('locale', TGpJsValue.MakeString('en-US'),
        True, True, True);
      Res.DefineOwnProperty('usage', TGpJsValue.MakeString('sort'),
        True, True, True);
      Res.DefineOwnProperty('sensitivity', TGpJsValue.MakeString('variant'),
        True, True, True);
      AResult := TGpJsValue.MakeObject(Res);
      Result := True;
    end, 0);
  ColProto.DefineOwnByKey(GpJsWellKnownSymbol('toStringTag'),
    TGpJsValue.MakeString('Intl.Collator'), True, False, True);

  DefData(IntlObj, 'NumberFormat', TGpJsValue.MakeObject(NFCtor),
    True, False, True);
  DefData(IntlObj, 'DateTimeFormat', TGpJsValue.MakeObject(DTCtor),
    True, False, True);
  DefData(IntlObj, 'Collator', TGpJsValue.MakeObject(ColCtor),
    True, False, True);
  DefMethod(IntlObj, 'getCanonicalLocales',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      V: TGpJsValue;
      Strs: TArray<string>;
      Items: TArray<TGpJsValue>;
      O: IGpJsObject;
      Len, I: Int64;
      El: TGpJsValue;
      ES: string;
    begin
      AResult := TGpJsValue.MakeUndefined;
      V := ArgAt(AArgs, 0);
      Strs := nil;
      if V.IsString then
      begin
        SetLength(Strs, 1);
        Strs[0] := V.StringValue;
      end
      else if TryAsObj(V, O) then
      begin
        if not ToLength(O, Len) then
          Exit(False);
        for I := 0 to Len - 1 do
        begin
          O.TryGet(IntToStr(I), El);
          if not JsToString(El, ES) then
            Exit(False);
          SetLength(Strs, Length(Strs) + 1);
          Strs[High(Strs)] := ES;
        end;
      end
      else
        Exit(False);
      SetLength(Items, Length(Strs));
      for I := 0 to High(Strs) do
        Items[I] := TGpJsValue.MakeString(Strs[I]);
      AResult := MakeArrayVal(Self, Items);
      Result := True;
    end, 1);
  FIntlVal := TGpJsValue.MakeObject(IntlObj);
end;

// ---- 45: Promise ----

type
  TJsPromiseCapability = record
    Resolve, Reject: TGpJsValue;
  end;

  // Shared state for Promise.all/race/allSettled/any (45).
  // Kind: 0 all, 1 race, 2 allSettled, 3 any. Interfaced so the
  // per-item native handlers keep it alive until they settle.
  // The state is held through this interface everywhere (the
  // combinator local and the handler closures): typed as the raw
  // class, assignments would not AddRef and the state would leak.
  IGpJsPromiseCombState = interface
    ['{B45C0001-0001-4001-9001-000000000046}']
    function GetKind: Integer;
    procedure SetKind(const AValue: Integer);
    function GetRemaining: Integer;
    procedure SetRemaining(const AValue: Integer);
    function GetTotal: Integer;
    procedure SetTotal(const AValue: Integer);
    function GetIteratorDone: Boolean;
    procedure SetIteratorDone(const AValue: Boolean);
    procedure SetCapability(const AValue: TJsPromiseCapability);
    function GetResults: IGpJsObject;
    procedure SetResults(const AValue: IGpJsObject);
    function GetErrors: TArray<TGpJsValue>;
    procedure SetErrors(const AValue: TArray<TGpJsValue>);
    function GetBuiltins: TGpJsBuiltins;
    procedure SetBuiltins(const AValue: TGpJsBuiltins);
    procedure FinishArray;
    // Resolve/reject once the iterator is exhausted and every
    // registered item has settled (streaming combinators may
    // settle items synchronously mid-iteration via thenables).
    function MaybeFinish: Boolean;
    function Settle(const AValue: TGpJsValue; const AReject: Boolean): Boolean;
    function Active: Boolean;
    // Drop every strong edge once the capability has settled, so
    // the state (captured by the per-item handlers) can die with
    // them instead of forming a retention cycle through Results.
    procedure Detach;
    property Kind: Integer read GetKind write SetKind;
    property Remaining: Integer read GetRemaining write SetRemaining;
    property Total: Integer read GetTotal write SetTotal;
    property IteratorDone: Boolean read GetIteratorDone write SetIteratorDone;
    property Results: IGpJsObject read GetResults write SetResults;
    property Errors: TArray<TGpJsValue> read GetErrors write SetErrors;
    property Builtins: TGpJsBuiltins read GetBuiltins write SetBuiltins;
  end;

  TJsPromiseCombState = class(TInterfacedObject, IGpJsPromiseCombState)
  strict private
    FKind: Integer;
    FRemaining: Integer;
    FTotal: Integer;
    FIteratorDone: Boolean;
    FCapability: TJsPromiseCapability;
    FResults: IGpJsObject;
    FErrors: TArray<TGpJsValue>;
    FBuiltins: TGpJsBuiltins;
    function GetKind: Integer;
    procedure SetKind(const AValue: Integer);
    function GetRemaining: Integer;
    procedure SetRemaining(const AValue: Integer);
    function GetTotal: Integer;
    procedure SetTotal(const AValue: Integer);
    function GetIteratorDone: Boolean;
    procedure SetIteratorDone(const AValue: Boolean);
    function GetResults: IGpJsObject;
    procedure SetResults(const AValue: IGpJsObject);
    function GetErrors: TArray<TGpJsValue>;
    procedure SetErrors(const AValue: TArray<TGpJsValue>);
    function GetBuiltins: TGpJsBuiltins;
    procedure SetBuiltins(const AValue: TGpJsBuiltins);
  public
    procedure FinishArray;
    procedure SetCapability(const AValue: TJsPromiseCapability);
    function MaybeFinish: Boolean;
    function Settle(const AValue: TGpJsValue; const AReject: Boolean): Boolean;
    function Active: Boolean;
    procedure Detach;
    property Kind: Integer read GetKind write SetKind;
    property Remaining: Integer read GetRemaining write SetRemaining;
    property Total: Integer read GetTotal write SetTotal;
    property IteratorDone: Boolean read GetIteratorDone write SetIteratorDone;
    property Results: IGpJsObject read GetResults write SetResults;
    property Errors: TArray<TGpJsValue> read GetErrors write SetErrors;
    property Builtins: TGpJsBuiltins read GetBuiltins write SetBuiltins;
  end;

function TJsPromiseCombState.GetKind: Integer;
begin
  Result := FKind;
end;

procedure TJsPromiseCombState.SetKind(const AValue: Integer);
begin
  FKind := AValue;
end;

function TJsPromiseCombState.GetRemaining: Integer;
begin
  Result := FRemaining;
end;

procedure TJsPromiseCombState.SetRemaining(const AValue: Integer);
begin
  FRemaining := AValue;
end;

function TJsPromiseCombState.GetTotal: Integer;
begin
  Result := FTotal;
end;

procedure TJsPromiseCombState.SetTotal(const AValue: Integer);
begin
  FTotal := AValue;
end;

function TJsPromiseCombState.GetIteratorDone: Boolean;
begin
  Result := FIteratorDone;
end;

procedure TJsPromiseCombState.SetIteratorDone(const AValue: Boolean);
begin
  FIteratorDone := AValue;
end;

procedure TJsPromiseCombState.SetCapability(const AValue: TJsPromiseCapability);
begin
  FCapability := AValue;
end;

function TJsPromiseCombState.GetResults: IGpJsObject;
begin
  Result := FResults;
end;

procedure TJsPromiseCombState.SetResults(const AValue: IGpJsObject);
begin
  FResults := AValue;
end;

function TJsPromiseCombState.GetErrors: TArray<TGpJsValue>;
begin
  Result := FErrors;
end;

procedure TJsPromiseCombState.SetErrors(const AValue: TArray<TGpJsValue>);
begin
  FErrors := AValue;
end;

function TJsPromiseCombState.GetBuiltins: TGpJsBuiltins;
begin
  Result := FBuiltins;
end;

procedure TJsPromiseCombState.SetBuiltins(const AValue: TGpJsBuiltins);
begin
  FBuiltins := AValue;
end;

function TJsPromiseCombState.Active: Boolean;
begin
  Result := not FCapability.Resolve.IsUndefined;
end;

function TJsPromiseCombState.Settle(const AValue: TGpJsValue; const AReject: Boolean): Boolean;
begin
  if not Active then
    Exit(True);
  var Handler := FCapability.Resolve;
  if AReject then
    Handler := FCapability.Reject;
  var Ignored: TGpJsValue;
  Result := CallValue(Handler, TGpJsValue.MakeUndefined, [AValue], Ignored);
end;

function TJsPromiseCombState.MaybeFinish: Boolean;
begin
  Result := True;
  if not Active or (not FIteratorDone) or (FRemaining <> 0) then
    Exit;
  case FKind of
    0, 2:
      begin
        FinishArray;
        Result := Settle(TGpJsValue.MakeObject(FResults), False);
      end;
    3:
      Result := Settle(FBuiltins.MakeAggregateError(FErrors), True);
  else
    Exit;
  end;
  Detach;
end;

procedure TJsPromiseCombState.Detach;
begin
  Results := nil;
  Errors := nil;
  FCapability := Default(TJsPromiseCapability);
end;

procedure TJsPromiseCombState.FinishArray;
begin
  // Indexed stores do not grow the staged array-like length.
  Results.DefineOwnProperty('length', TGpJsValue.MakeNumber(Total),
    True, False, False);
end;

// Per-item handler factories: parameters are captured per call,
// unlike a loop variable shared by every closure (45).
function MakeCombFulfilled(const St: IGpJsPromiseCombState;
  const Idx: Integer): TGpJsValue;
begin
  Result := NativeVal('',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult2: TGpJsValue): Boolean
    var
      V: TGpJsValue;
      Entry: IGpJsObject;
    begin
      AResult2 := TGpJsValue.MakeUndefined;
      Result := True;
      if not St.Active then
        Exit;
      V := ArgAt(AArgs, 0);
      case St.Kind of
        0:
          begin
            St.Results.SetProperty(IntToStr(Idx), V);
            St.Remaining := St.Remaining - 1;
            Result := St.MaybeFinish;
          end;
        1, 3:
          begin
            Result := St.Settle(V, False);
          end;
        2:
          begin
            Entry := NewPlainObject(St.Builtins.FObjectProto);
            Entry.DefineOwnProperty('status',
              TGpJsValue.MakeString('fulfilled'), True, True, True);
            Entry.DefineOwnProperty('value', V, True, True, True);
            St.Results.SetProperty(IntToStr(Idx), TGpJsValue.MakeObject(Entry));
            St.Remaining := St.Remaining - 1;
            Result := St.MaybeFinish;
          end;
      end;
    end, 1);
end;

function MakeCombRejected(const St: IGpJsPromiseCombState;
  const Idx: Integer): TGpJsValue;
begin
  Result := NativeVal('',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult2: TGpJsValue): Boolean
    var
      Reason: TGpJsValue;
      Entry: IGpJsObject;
    begin
      AResult2 := TGpJsValue.MakeUndefined;
      Result := True;
      if not St.Active then
        Exit;
      Reason := ArgAt(AArgs, 0);
      case St.Kind of
        0, 1:
          begin
            Result := St.Settle(Reason, True);
          end;
        2:
          begin
            Entry := NewPlainObject(St.Builtins.FObjectProto);
            Entry.DefineOwnProperty('status',
              TGpJsValue.MakeString('rejected'), True, True, True);
            Entry.DefineOwnProperty('reason', Reason, True, True, True);
            St.Results.SetProperty(IntToStr(Idx), TGpJsValue.MakeObject(Entry));
            St.Remaining := St.Remaining - 1;
            Result := St.MaybeFinish;
          end;
        3:
          begin
            St.Errors[Idx] := Reason;
            St.Remaining := St.Remaining - 1;
            Result := St.MaybeFinish;
          end;
      end;
    end, 1);
end;

function TGpJsBuiltins.MakeAggregateError(
  const AErrors: TArray<TGpJsValue>): TGpJsValue;
var
  CtorVal: TGpJsValue;
  I: Integer;
  Res: TGpJsValue;
begin
  CtorVal := TGpJsValue.MakeObject(FErrorCtor);
  for I := 0 to High(ERROR_NAMES) do
    if ERROR_NAMES[I] = 'AggregateError' then
      CtorVal := FErrorSubclassVals[I];
  if CallValue(CtorVal, TGpJsValue.MakeUndefined,
    TArray<TGpJsValue>.Create(MakeArrayVal(Self, AErrors),
      TGpJsValue.MakeString('All promises were rejected')), Res) and
    Res.IsObject then
    Result := Res
  else
    Result := TGpJsValue.MakeString('All promises were rejected');
end;

function NewPromiseCapability(const ACtor: TGpJsValue; out APromise: TGpJsValue;
  out ACapability: TJsPromiseCapability): Boolean;
begin
  var Stored := Default(TJsPromiseCapability);
  var HasStored := False;
  var Executor := NativeVal('',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    begin
      AResult := TGpJsValue.MakeUndefined;
      if HasStored then
        Exit(GpJsTypeError('Promise capability executor was already called'));
      Stored.Resolve := ArgAt(AArgs, 0);
      Stored.Reject := ArgAt(AArgs, 1);
      HasStored := not Stored.Resolve.IsUndefined or not Stored.Reject.IsUndefined;
      Result := True;
    end, 2);
  if not TGpJsEvaluator.Construct(ACtor, [Executor], APromise) then
    Exit(False);
  ACapability := Stored;
  Stored := Default(TJsPromiseCapability);
  var Fn: TGpJsFunction;
  Result := TryAsFunc(ACapability.Resolve, Fn) and TryAsFunc(ACapability.Reject, Fn);
  if not Result then
    GpJsTypeError('Promise capability handlers must be callable');
end;

function TGpJsBuiltins.PromiseCombinator(const AKind: Integer; const ACtor: TGpJsValue;
  const AArgs: TArray<TGpJsValue>;
    out AResult: TGpJsValue): Boolean;
  var
    Cap: TJsPromiseCapability;
    S: IGpJsPromiseCombState;
    CtorObj: IGpJsObject;
    SelfB: TGpJsBuiltins;
    ResolveVal: TGpJsValue;

    function RejectPending: Boolean;
    begin
      var Reason, Ignored: TGpJsValue;
      if not GpJsTakePendingThrow(Reason) and
        not GpJsMakeTypeErrorValue('Promise combinator argument is not iterable', Reason) then
        Reason := TGpJsValue.MakeString('Promise combinator argument is not iterable');
      Result := CallValue(Cap.Reject, TGpJsValue.MakeUndefined, [Reason], Ignored);
    end;

  begin
    AResult := TGpJsValue.MakeUndefined;
    if not NewPromiseCapability(ACtor, AResult, Cap) then
      Exit(False);
    if not TryAsObj(ACtor, CtorObj) then
      Exit(False);
    var ResolveFn: TGpJsFunction;
    if not CtorObj.TryGet('resolve', ResolveVal) or not TryAsFunc(ResolveVal, ResolveFn) then
    begin
      if not GpJsHasPendingThrow then
        GpJsTypeError('Promise.resolve is not callable');
      Exit(RejectPending);
    end;
    S := TJsPromiseCombState.Create;
    S.Kind := AKind;
    S.Total := 0;
    S.Remaining := 0;
    S.IteratorDone := False;
    S.SetCapability(Cap);
    S.Builtins := Self;
    if AKind <> 1 then
    begin
      var ArrVal := MakeArrayVal(Self, nil);
      var ArrObj: IGpJsObject := nil;
      if TryAsObj(ArrVal, ArrObj) then
        S.Results := ArrObj;
    end;
    SelfB := Self;
    if not ForEachViaIterator(ArgAt(AArgs, 0),
      function(const V: TGpJsValue): Boolean
      var
        ResolvedVal, ThenVal, Dummy: TGpJsValue;
        ThenFn: TGpJsFunction;
        ResObj: IGpJsObject;
        Errs: TArray<TGpJsValue>;
        Idx: Integer;
      begin
        Result := True;
        Idx := S.Total;
        S.Total := Idx + 1;
        S.Remaining := S.Remaining + 1;
        if S.Kind = 3 then
        begin
          Errs := S.Errors;
          SetLength(Errs, Idx + 1);
          S.Errors := Errs;
        end;
        if not CallValue(ResolveVal, ACtor, [V], ResolvedVal) then
          Exit(False);
        if not TryAsObj(ResolvedVal, ResObj) then
          Exit(SelfB.FailWithError('TypeError',
            'Promise resolve result is not an object'));
        if not ResObj.TryGet('then', ThenVal) then
          Exit(False);
        if not TryAsFunc(ThenVal, ThenFn) then
          Exit(SelfB.FailWithError('TypeError',
            'Promise then is not callable'));
        if not TGpJsEvaluator.CallFunction(ThenFn, ResolvedVal,
          TArray<TGpJsValue>.Create(MakeCombFulfilled(S, Idx),
            MakeCombRejected(S, Idx)), Dummy) then
          Exit(False);
      end) then
    begin
      S.Detach;
      Exit(RejectPending);
    end;
    S.IteratorDone := True;
    Result := S.MaybeFinish or RejectPending;
  end;

procedure TGpJsBuiltins.InstallPromise;

var
  CtorObj: TGpJsNativeFunction;
  ProtoObj: IGpJsObject;
begin
  CtorObj := TGpJsNativeFunction.Create('Promise',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      ExecVal: TGpJsValue;
      ThisObj: IGpJsObject;
      P: TGpJsPromise;
      ResolveVal, RejectVal: TGpJsValue;
      Dummy: TGpJsValue;
      Reason: TGpJsValue;
    begin
      AResult := TGpJsValue.MakeUndefined;
      Result := True;
      ExecVal := ArgAt(AArgs, 0);
      var ExecFn: TGpJsFunction;
      if not TryAsFunc(ExecVal, ExecFn) then
      begin
        Result := Self.FailWithError('TypeError',
          'Promise executor is not callable');
        Exit;
      end;
       if GpJsNativeNewTarget.IsUndefined or not TryAsObj(AThis, ThisObj) then
      begin
        Result := Self.FailWithError('TypeError',
          'Promise constructor cannot be invoked without new');
        Exit;
      end;
       P := TGpJsPromise.CreateWithProto(ThisObj.Prototype, Self.FEventLoop);
      ResolveVal := NativeVal('',
        function(const AThis2: TGpJsValue; const AArgs2: TArray<TGpJsValue>;
          out AResult2: TGpJsValue): Boolean
        var
          V: TGpJsValue;
        begin
          AResult2 := TGpJsValue.MakeUndefined;
          Result := True;
          V := TGpJsValue.MakeUndefined;
          if Length(AArgs2) > 0 then
            V := AArgs2[0];
          P.ResolveValue(V);
        end, 1);
      RejectVal := NativeVal('',
        function(const AThis2: TGpJsValue; const AArgs2: TArray<TGpJsValue>;
          out AResult2: TGpJsValue): Boolean
        var
          V: TGpJsValue;
        begin
          AResult2 := TGpJsValue.MakeUndefined;
          Result := True;
          V := TGpJsValue.MakeUndefined;
          if Length(AArgs2) > 0 then
            V := AArgs2[0];
          P.RejectValue(V);
        end, 1);
      if not TGpJsEvaluator.CallFunction(ExecFn, TGpJsValue.MakeUndefined,
        TArray<TGpJsValue>.Create(ResolveVal, RejectVal), Dummy) then
      begin
        if GpJsTakePendingThrow(Reason) then
          P.RejectValue(Reason)
        else
          P.RejectValue(TGpJsValue.MakeString('Promise executor threw'));
      end;
      AResult := TGpJsValue.MakeObject(P);
    end, 1);
  CtorObj.SetConstructible(True);
  FPromiseCtor := CtorObj;
  CtorObj.TrySetPrototype(FFunctionProto);
  ProtoObj := TGpJsObject.Create;
  FPromiseProto := ProtoObj;
  FinishCtor(FPromiseCtor, FPromiseProto, FObjectProto);

  DefMethod(ProtoObj, 'then',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      P: TGpJsPromise;
    begin
      AResult := TGpJsValue.MakeUndefined;
      if not GpJsTryPromise(AThis, P) then
        Exit(False);
      AResult := TGpJsValue.MakeObject(
        P.ThenValue(ArgAt(AArgs, 0), ArgAt(AArgs, 1), P.Prototype));
      Result := True;
    end, 2);
  DefMethod(ProtoObj, 'catch',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      P: TGpJsPromise;
    begin
      AResult := TGpJsValue.MakeUndefined;
      if not GpJsTryPromise(AThis, P) then
        Exit(False);
      AResult := TGpJsValue.MakeObject(
        P.ThenValue(TGpJsValue.MakeUndefined, ArgAt(AArgs, 0), P.Prototype));
      Result := True;
    end, 1);
  DefMethod(ProtoObj, 'finally',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      P: TGpJsPromise;
      OnFin: TGpJsValue;
      FinFn: TGpJsFunction;
      B: TGpJsBuiltins;
      WrapF, WrapR: TGpJsValue;
    begin
      AResult := TGpJsValue.MakeUndefined;
      if not GpJsTryPromise(AThis, P) then
        Exit(False);
      OnFin := ArgAt(AArgs, 0);
      if not TryAsFunc(OnFin, FinFn) then
      begin
        AResult := TGpJsValue.MakeObject(
          P.ThenValue(TGpJsValue.MakeUndefined,
            TGpJsValue.MakeUndefined, P.Prototype));
        Result := True;
        Exit;
      end;
      B := Self;
      WrapF := NativeVal('',
        function(const AThis2: TGpJsValue; const AArgs2: TArray<TGpJsValue>;
          out AResult2: TGpJsValue): Boolean
        var
          FinRes, Orig: TGpJsValue;
          FP: TGpJsPromise;
        begin
          AResult2 := TGpJsValue.MakeUndefined;
          Orig := ArgAt(AArgs2, 0);
          if not TGpJsEvaluator.CallFunction(FinFn,
            TGpJsValue.MakeUndefined, nil, FinRes) then
            Exit(False);
          var FinPromiseVal := GpJsPromiseResolveValue(FinRes,
            B.FPromiseProto);
          if not GpJsTryPromise(FinPromiseVal, FP) then
            Exit(False);
          AResult2 := TGpJsValue.MakeObject(FP.ThenValue(
            NativeVal('',
              function(const AThis3: TGpJsValue;
                const AArgs3: TArray<TGpJsValue>;
                out AResult3: TGpJsValue): Boolean
              begin
                AResult3 := Orig;
                Result := True;
              end, 1),
            NativeVal('',
              function(const AThis3: TGpJsValue;
                const AArgs3: TArray<TGpJsValue>;
                out AResult3: TGpJsValue): Boolean
              begin
                AResult3 := TGpJsValue.MakeUndefined;
                GpJsSetPendingThrow(ArgAt(AArgs3, 0));
                Result := False;
              end, 1), B.FPromiseProto));
          Result := True;
        end, 1);
      WrapR := NativeVal('',
        function(const AThis2: TGpJsValue; const AArgs2: TArray<TGpJsValue>;
          out AResult2: TGpJsValue): Boolean
        var
          FinRes, OrigReason: TGpJsValue;
          FP: TGpJsPromise;
        begin
          AResult2 := TGpJsValue.MakeUndefined;
          OrigReason := ArgAt(AArgs2, 0);
          if not TGpJsEvaluator.CallFunction(FinFn,
            TGpJsValue.MakeUndefined, nil, FinRes) then
            Exit(False);
          var FinPromiseVal := GpJsPromiseResolveValue(FinRes,
            B.FPromiseProto);
          if not GpJsTryPromise(FinPromiseVal, FP) then
            Exit(False);
          AResult2 := TGpJsValue.MakeObject(FP.ThenValue(
            NativeVal('',
              function(const AThis3: TGpJsValue;
                const AArgs3: TArray<TGpJsValue>;
                out AResult3: TGpJsValue): Boolean
              begin
                AResult3 := TGpJsValue.MakeUndefined;
                GpJsSetPendingThrow(OrigReason);
                Result := False;
              end, 1),
            NativeVal('',
              function(const AThis3: TGpJsValue;
                const AArgs3: TArray<TGpJsValue>;
                out AResult3: TGpJsValue): Boolean
              begin
                AResult3 := TGpJsValue.MakeUndefined;
                GpJsSetPendingThrow(ArgAt(AArgs3, 0));
                Result := False;
              end, 1), B.FPromiseProto));
          Result := True;
        end, 1);
      AResult := TGpJsValue.MakeObject(
        P.ThenValue(WrapF, WrapR, P.Prototype));
      Result := True;
    end, 1);
  ProtoObj.DefineOwnByKey(GpJsWellKnownSymbol('toStringTag'),
    TGpJsValue.MakeString('Promise'), False, False, True);

  DefData(FPromiseCtor, 'resolve',
    NativeVal('resolve',
      function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
        out AResult: TGpJsValue): Boolean
      var
        X: TGpJsValue;
        CtorFunc: TGpJsFunction;
        StoredResolve, StoredReject, Dummy: TGpJsValue;
        ExecFn: TGpJsNativeFunction;
        ResolveFn: TGpJsFunction;
        PromiseObj: TGpJsValue;
      begin
        AResult := TGpJsValue.MakeUndefined;
        Result := True;
        // 25.4.4.3 Promise.resolve ( x )
        // 1. Let C be the this value.
        // 2. Let promiseCapability be ? NewPromiseCapability(C).
        if not TryAsFunc(AThis, CtorFunc) then
        begin
          Result := Self.FailWithError('TypeError',
            'Promise.resolve: this is not callable');
          Exit;
        end;
        if not CtorFunc.IsConstructor then
        begin
          Result := Self.FailWithError('TypeError',
            'Promise.resolve: this is not constructible');
          Exit;
        end;
        // Executor closure: stores resolve/reject for later use.
        StoredResolve := TGpJsValue.MakeUndefined;
        StoredReject := TGpJsValue.MakeUndefined;
        ExecFn := TGpJsNativeFunction.Create('executor',
          function(const AThis2: TGpJsValue; const AArgs2: TArray<TGpJsValue>;
            out AResult2: TGpJsValue): Boolean
          begin
            AResult2 := TGpJsValue.MakeUndefined;
            Result := True;
            if Length(AArgs2) > 0 then
              StoredResolve := AArgs2[0];
            if Length(AArgs2) > 1 then
              StoredReject := AArgs2[1];
          end, 2);
        if not TGpJsEvaluator.Construct(AThis,
          TArray<TGpJsValue>.Create(TGpJsValue.MakeObject(ExecFn)),
          PromiseObj) then
        begin
          Result := False; // Construct threw — propagate pending throw
          Exit;
        end;
        // 3. Let x be the first argument.
        X := ArgAt(AArgs, 0);
        // 4. ReturnIfAbrupt(x). (x is a value, never abrupt)
        // 5. If SameValue(x, promiseCapability.[[Promise]]) is true, throw TypeError.
        if X.IsObject then
        begin
          if X.ObjectValue = PromiseObj.ObjectValue then
          begin
            Result := Self.FailWithError('TypeError',
              'Promise.resolve: cannot resolve to itself');
            Exit;
          end;
          // Promise.resolve(x) where x is a promise returns x itself.
          var XPromise: TGpJsPromise;
          if GpJsTryPromise(X, XPromise) then
          begin
            AResult := X;
            Exit;
          end;
        end;
        // 6. NewPromiseCapability requires the resolve/reject functions to
        // be callable. They are stored by the executor closure during
        // Construct; check them here so empty iterables also fail fast.
        if not TryAsFunc(StoredResolve, ResolveFn) then
          Exit(Self.FailWithError('TypeError',
            'Promise.resolve: stored resolve is not callable'));
        // 7. PerformPromiseResolve(capability, x) -> call storedResolve(x)
        if not TGpJsEvaluator.CallFunction(ResolveFn,
          TGpJsValue.MakeUndefined,
          TArray<TGpJsValue>.Create(X), Dummy) then
        begin
          Result := False; // resolve threw — propagate pending throw
          Exit;
        end;
        AResult := PromiseObj;
      end, 1), True, False, True);
  DefData(FPromiseCtor, 'reject',
    NativeVal('reject',
      function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
        out AResult: TGpJsValue): Boolean
      var
        R: TGpJsValue;
        CtorFunc: TGpJsFunction;
        StoredResolve, StoredReject, Dummy: TGpJsValue;
        ExecFn: TGpJsNativeFunction;
        RejectFn: TGpJsFunction;
        PromiseObj: TGpJsValue;
      begin
        AResult := TGpJsValue.MakeUndefined;
        Result := True;
        // 25.4.4.4 Promise.reject ( r )
        // 1. Let C be the this value.
        // 2. Let promiseCapability be ? NewPromiseCapability(C).
        if not TryAsFunc(AThis, CtorFunc) then
        begin
          Result := Self.FailWithError('TypeError',
            'Promise.reject: this is not callable');
          Exit;
        end;
        if not CtorFunc.IsConstructor then
        begin
          Result := Self.FailWithError('TypeError',
            'Promise.reject: this is not constructible');
          Exit;
        end;
        StoredResolve := TGpJsValue.MakeUndefined;
        StoredReject := TGpJsValue.MakeUndefined;
        ExecFn := TGpJsNativeFunction.Create('executor',
          function(const AThis2: TGpJsValue; const AArgs2: TArray<TGpJsValue>;
            out AResult2: TGpJsValue): Boolean
          begin
            AResult2 := TGpJsValue.MakeUndefined;
            Result := True;
            if Length(AArgs2) > 0 then
              StoredResolve := AArgs2[0];
            if Length(AArgs2) > 1 then
              StoredReject := AArgs2[1];
          end, 2);
        if not TGpJsEvaluator.Construct(AThis,
          TArray<TGpJsValue>.Create(TGpJsValue.MakeObject(ExecFn)),
          PromiseObj) then
        begin
          Result := False; // Construct threw — propagate pending throw
          Exit;
        end;
        R := ArgAt(AArgs, 0);
        if not TryAsFunc(StoredReject, RejectFn) then
          Exit(Self.FailWithError('TypeError',
            'Promise.reject: stored reject is not callable'));
        if not TGpJsEvaluator.CallFunction(RejectFn,
          TGpJsValue.MakeUndefined,
          TArray<TGpJsValue>.Create(R), Dummy) then
        begin
          Result := False; // reject threw — propagate pending throw
          Exit;
        end;
        AResult := PromiseObj;
      end, 1), True, False, True);
  DefData(FPromiseCtor, 'withResolvers',
    NativeVal('withResolvers',
      function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
        out AResult: TGpJsValue): Boolean
      begin
        var Promise: TGpJsValue;
        var Capability: TJsPromiseCapability;
        if not NewPromiseCapability(AThis, Promise, Capability) then
          Exit(False);
        var Obj: IGpJsObject := TGpJsObject.Create;
        Obj.TrySetPrototype(FObjectProto);
        Obj.DefineOwnProperty('promise', Promise, True, True, True);
        Obj.DefineOwnProperty('resolve', Capability.Resolve, True, True, True);
        Obj.DefineOwnProperty('reject', Capability.Reject, True, True, True);
        AResult := TGpJsValue.MakeObject(Obj);
        Result := True;
      end, 0), True, False, True);
  DefData(FPromiseCtor, 'all',
    NativeVal('all',
      function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
        out AResult: TGpJsValue): Boolean
      begin
         Result := Self.PromiseCombinator(0, AThis, AArgs, AResult);
      end, 1), True, False, True);
  DefData(FPromiseCtor, 'race',
    NativeVal('race',
      function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
        out AResult: TGpJsValue): Boolean
      begin
         Result := Self.PromiseCombinator(1, AThis, AArgs, AResult);
      end, 1), True, False, True);
  DefData(FPromiseCtor, 'allSettled',
    NativeVal('allSettled',
      function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
        out AResult: TGpJsValue): Boolean
      begin
         Result := Self.PromiseCombinator(2, AThis, AArgs, AResult);
      end, 1), True, False, True);
  DefData(FPromiseCtor, 'any',
    NativeVal('any',
      function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
        out AResult: TGpJsValue): Boolean
      begin
         Result := Self.PromiseCombinator(3, AThis, AArgs, AResult);
      end, 1), True, False, True);
end;

procedure TGpJsBuiltins.InstallGlobals(const AScope: IGpJsScope;
  const AGlobalObject: IGpJsObject);

  procedure DefGlobal(const AName: string; const AValue: TGpJsValue;
    const AWritable, AEnumerable, AConfigurable, AConst: Boolean);
  var
    Func: TGpJsFunction;
    Proto: TGpJsValue;
  begin
    if AConst then
      AScope.DefineConst(AName, AValue)
    else
      AScope.Define(AName, AValue);
    AGlobalObject.DefineOwnProperty(AName, AValue,
      AWritable, AEnumerable, AConfigurable);
    if TryAsFunc(AValue, Func) and Func.TryGetOwnValue('prototype', Proto) and
      Proto.IsObject then
      AScope.DefineConst('#intrinsic:' + AName, Proto);
  end;

var
  I: Integer;
begin
  // The global object's [[Prototype]] is %Object.prototype% (so
  // globalThis.hasOwnProperty/toString resolve through it).
  AGlobalObject.TrySetPrototype(FObjectProto);
  FParseIntVal := NativeVal('parseInt',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      S: string;
      P, Sign, Radix, Digit: Integer;
      D: Double;
      Value: Double;
      AnyDigit: Boolean;
      RadixD: Double;
    begin
      AResult := TGpJsValue.MakeNumber(Double.NaN);
      Result := True;
      if not JsToString(ArgAt(AArgs, 0), S) then
        Exit(False);
      P := 1;
      while (P <= Length(S)) and JsIsWsCp(Ord(S[P])) do
        Inc(P);
      Sign := 1;
      if (P <= Length(S)) and ((S[P] = '+') or (S[P] = '-')) then
      begin
        if S[P] = '-' then
          Sign := -1;
        Inc(P);
      end;
      Radix := 0;
      if (Length(AArgs) > 1) and (not ArgAt(AArgs, 1).IsUndefined) then
      begin
        if not ToIntegerOrInf(ArgAt(AArgs, 1), RadixD) then
          Exit(False);
        if IsNan(RadixD) then
          Radix := 0
        else
          Radix := Trunc(RadixD);
      end;
      if (Radix <> 0) and ((Radix < 2) or (Radix > 36)) then
        Exit;
      if (Radix = 0) or (Radix = 16) then
      begin
        if (P + 1 <= Length(S)) and (S[P] = '0') and
          ((S[P + 1] = 'x') or (S[P + 1] = 'X')) then
        begin
          Radix := 16;
          Inc(P, 2);
        end
        else if Radix = 0 then
          Radix := 10;
      end;
      Value := 0;
      AnyDigit := False;
      while P <= Length(S) do
      begin
        var C := Ord(S[P]);
        if (C >= Ord('0')) and (C <= Ord('9')) then
          Digit := C - Ord('0')
        else if (C >= Ord('a')) and (C <= Ord('z')) then
          Digit := C - Ord('a') + 10
        else if (C >= Ord('A')) and (C <= Ord('Z')) then
          Digit := C - Ord('A') + 10
        else
          Break;
        if Digit >= Radix then
          Break;
        Value := Value * Radix + Digit;
        AnyDigit := True;
        Inc(P);
      end;
      if not AnyDigit then
        Exit;
      if Sign < 0 then
        D := -Value
      else
        D := Value;
      AResult := TGpJsValue.MakeNumber(D);
    end, 2);
  FParseFloatVal := NativeVal('parseFloat',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      S, Token: string;
      P: Integer;
      Sign: Integer;
    begin
      AResult := TGpJsValue.MakeNumber(Double.NaN);
      Result := True;
      if not JsToString(ArgAt(AArgs, 0), S) then
        Exit(False);
      P := 1;
      while (P <= Length(S)) and JsIsWsCp(Ord(S[P])) do
        Inc(P);
      var Start := P;
      Sign := 1;
      if (P <= Length(S)) and ((S[P] = '+') or (S[P] = '-')) then
      begin
        if S[P] = '-' then
          Sign := -1;
        Inc(P);
      end;
      if Copy(S, P, 8) = 'Infinity' then
      begin
        if Sign < 0 then
          AResult := TGpJsValue.MakeNumber(Double.NegativeInfinity)
        else
          AResult := TGpJsValue.MakeNumber(Double.PositiveInfinity);
        Exit;
      end;
      var AnyDigit := False;
      var AnyFracDigit := False;
      while (P <= Length(S)) and (S[P] >= '0') and (S[P] <= '9') do
      begin
        AnyDigit := True;
        Inc(P);
      end;
      if (P <= Length(S)) and (S[P] = '.') then
      begin
        Inc(P);
        while (P <= Length(S)) and (S[P] >= '0') and (S[P] <= '9') do
        begin
          AnyFracDigit := True;
          Inc(P);
        end;
      end;
      if not AnyDigit and not AnyFracDigit then
        Exit;
      if (P <= Length(S)) and ((S[P] = 'e') or (S[P] = 'E')) then
      begin
        var SaveP := P;
        Inc(P);
        if (P <= Length(S)) and ((S[P] = '+') or (S[P] = '-')) then
          Inc(P);
        var AnyExp := False;
        while (P <= Length(S)) and (S[P] >= '0') and (S[P] <= '9') do
        begin
          AnyExp := True;
          Inc(P);
        end;
        if not AnyExp then
          P := SaveP;
      end;
      Token := Copy(S, Start, P - Start);
      AResult := TGpJsValue.MakeNumber(TGpJsValue.MakeString(Token).ToNumber);
    end, 1);

  // Direct eval runs in the caller's variable environment
  // (TGpJsEvaluator.CurrentEvalEnv, set by the call-chain evaluator
  // for a syntactic `eval(...)`); indirect eval falls back to the
  // realm global scope. This makes var declarations and assignments
  // in eval code land in the caller's bindings instead of a
  // divergent global-object mirror (PLAN 65.a).
  DefGlobal('eval', NativeVal('eval',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      V: TGpJsValue;
      Parsed: TGpJsParseResult;
      EvalEnv: IGpJsEnvironment;
      OwnEvalEnv: Boolean;
      Completion: TGpJsCompletion;
    begin
      AResult := TGpJsValue.MakeUndefined;
      V := ArgAt(AArgs, 0);
      if not V.IsString then
      begin
        AResult := V;
        Result := True;
        Exit;
      end;
      // 65.c: a direct eval inheriting strictness from its caller
      // is parsed strict, so strict early errors (e.g. `var public`)
      // fire even without a directive in the eval code itself.
      // Indirect eval (no caller env pushed) stays non-strict unless
      // the eval code itself carries the directive.
      var IsDirectEval := TGpJsEvaluator.CurrentEvalEnv <> nil;
      var DirectScope: IGpJsScope := nil;
      var SuperDepth := 0;
      var ClassInitializer := False;
      if IsDirectEval then
      begin
        DirectScope := TGpJsEvaluator.CurrentEvalEnv.Scope;
        var Context: TGpJsValue;
        if DirectScope.TryGet('#eval-super-depth', Context) then
          SuperDepth := Trunc(Context.Number);
        if DirectScope.TryGet('#eval-class-initializer', Context) then
          ClassInitializer := Context.ToBoolean;
      end;
      Parsed := TGpJsParser.ParseEval(V.StringValue,
        IsDirectEval and TGpJsEvaluator.CurrentStrictMode,
        TGpJsEvaluator.EvalAllowsNewTarget,
        function(const AName: string): Boolean
        begin
          Result := (DirectScope <> nil) and DirectScope.Has('#' + AName);
        end, SuperDepth, ClassInitializer);
      if not Parsed.IsOk then
      begin
        Result := Self.FailWithError('SyntaxError', Parsed.Error.Message);
        Exit;
      end;
      EvalEnv := TGpJsEvaluator.CurrentEvalEnv;
      OwnEvalEnv := EvalEnv = nil;
      if OwnEvalEnv then
        EvalEnv := TGpJsEnvironment.FromScope(Self.FGlobalScope);
      // Direct-eval strict inheritance: eval code parsed without
      // its own directive still runs strict when the caller is
      // strict.
      var ProgNode := Parsed.Value;
      if IsDirectEval then
        ProgNode.StrictMode := ProgNode.StrictMode or
          TGpJsEvaluator.CurrentStrictMode;
      var Ok := TGpJsEvaluator.ExecCompletion(ProgNode, EvalEnv, Completion);
      if OwnEvalEnv then
        EvalEnv.Shutdown;
      if not Ok then
      begin
        Result := False;
        Exit;
      end;
      case Completion.Kind of
        gpJsCompletionNormal, gpJsCompletionReturn:
          begin
            AResult := Completion.Value;
            Result := True;
          end;
        gpJsCompletionThrow:
          begin
            GpJsSetPendingThrow(Completion.Value);
            Result := False;
          end;
      else
        Result := False;
      end;
    end, 1), True, False, True, False);
  DefGlobal('encodeURI', NativeVal('encodeURI',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      S, Encoded: string;
    begin
      AResult := TGpJsValue.MakeUndefined;
      if not JsToString(ArgAt(AArgs, 0), S) then
        Exit(False);
      if not UriEncode(S, False, Encoded) then
      begin
        Result := Self.FailWithError('URIError', 'URI malformed');
        Exit;
      end;
      AResult := TGpJsValue.MakeString(Encoded);
      Result := True;
    end, 1), True, False, True, False);
  DefGlobal('encodeURIComponent', NativeVal('encodeURIComponent',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      S, Encoded: string;
    begin
      AResult := TGpJsValue.MakeUndefined;
      if not JsToString(ArgAt(AArgs, 0), S) then
        Exit(False);
      if not UriEncode(S, True, Encoded) then
      begin
        Result := Self.FailWithError('URIError', 'URI malformed');
        Exit;
      end;
      AResult := TGpJsValue.MakeString(Encoded);
      Result := True;
    end, 1), True, False, True, False);
  DefGlobal('decodeURI', NativeVal('decodeURI',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      S, Decoded: string;
    begin
      AResult := TGpJsValue.MakeUndefined;
      if not JsToString(ArgAt(AArgs, 0), S) then
        Exit(False);
      if not UriDecode(S, False, Decoded) then
      begin
        Result := Self.FailWithError('URIError', 'URI malformed');
        Exit;
      end;
      AResult := TGpJsValue.MakeString(Decoded);
      Result := True;
    end, 1), True, False, True, False);
  DefGlobal('decodeURIComponent', NativeVal('decodeURIComponent',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      S, Decoded: string;
    begin
      AResult := TGpJsValue.MakeUndefined;
      if not JsToString(ArgAt(AArgs, 0), S) then
        Exit(False);
      if not UriDecode(S, True, Decoded) then
      begin
        Result := Self.FailWithError('URIError', 'URI malformed');
        Exit;
      end;
      AResult := TGpJsValue.MakeString(Decoded);
      Result := True;
    end, 1), True, False, True, False);

  DefGlobal('Object', TGpJsValue.MakeObject(FObjectCtor), True, False, True, False);
  DefGlobal('Function', TGpJsValue.MakeObject(FFunctionCtor), True, False, True, False);
  GpJsInstallAsyncIntrinsics(AScope);
  DefGlobal('Array', TGpJsValue.MakeObject(FArrayCtor), True, False, True, False);
  DefGlobal('String', TGpJsValue.MakeObject(FStringCtor), True, False, True, False);
  DefGlobal('Number', TGpJsValue.MakeObject(FNumberCtor), True, False, True, False);
  DefGlobal('Boolean', TGpJsValue.MakeObject(FBooleanCtor), True, False, True, False);
  DefGlobal('Symbol', TGpJsValue.MakeObject(FSymbolCtor), True, False, True, False);
  DefGlobal('BigInt', TGpJsValue.MakeObject(FBigIntCtor), True, False, True, False);
  DefGlobal('Error', TGpJsValue.MakeObject(FErrorCtor), True, False, True, False);
  for I := 0 to High(FErrorSubclassVals) do
    DefGlobal(ERROR_NAMES[I], FErrorSubclassVals[I], True, False, True, False);
  DefGlobal('Iterator', TGpJsValue.MakeObject(FIteratorCtor), True, False, True, False);
  AScope.DefineConst('#intrinsic:WrapForValidIterator',
    TGpJsValue.MakeObject(FWrapIteratorProto));
  AScope.DefineConst('#intrinsic:IteratorHelper',
    TGpJsValue.MakeObject(FIteratorHelperProto));
  AScope.DefineConst('#intrinsic:ArrayIterator', TGpJsValue.MakeObject(FSnapshotProtos[skArray]));
  AScope.DefineConst('#intrinsic:StringIterator', TGpJsValue.MakeObject(FSnapshotProtos[skString]));
  AScope.DefineConst('#intrinsic:RegExpStringIterator',
    TGpJsValue.MakeObject(FSnapshotProtos[skRegExpString]));
  AScope.DefineConst('#intrinsic:MapIterator', TGpJsValue.MakeObject(FMapIteratorProto));
  AScope.DefineConst('#intrinsic:SetIterator', TGpJsValue.MakeObject(FSetIteratorProto));
  DefGlobal('Map', TGpJsValue.MakeObject(FMapCtor), True, False, True, False);
  DefGlobal('Set', TGpJsValue.MakeObject(FSetCtor), True, False, True, False);
  DefGlobal('WeakMap', FWeakMapCtorVal, True, False, True, False);
  DefGlobal('WeakSet', FWeakSetCtorVal, True, False, True, False);
  DefGlobal('RegExp', TGpJsValue.MakeObject(FRegExpCtor), True, False, True, False);
  DefGlobal('ArrayBuffer', TGpJsValue.MakeObject(FArrayBufferCtor), True, False, True, False);
  DefGlobal('DataView', TGpJsValue.MakeObject(FDataViewCtor), True, False, True, False);
  for I := 0 to High(TA_NAMES) do
    DefGlobal(TA_NAMES[I], TGpJsValue.MakeObject(FTaCtors[I]), True, False, True, False);
  DefGlobal('Intl', FIntlVal, True, False, True, False);
  DefGlobal('Date', TGpJsValue.MakeObject(FDateCtor), True, False, True, False);
  DefGlobal('Math', FMathVal, True, False, True, False);
  DefGlobal('JSON', FJsonVal, True, False, True, False);
  var ReflectVal, ProxyVal: TGpJsValue;
  BuildReflection(ReflectVal, ProxyVal);
  DefGlobal('Reflect', ReflectVal, True, False, True, False);
  DefGlobal('Proxy', ProxyVal, True, False, True, False);
  DefGlobal('parseInt', FParseIntVal, True, False, True, False);
  DefGlobal('parseFloat', FParseFloatVal, True, False, True, False);
  DefGlobal('isNaN', NativeVal('isNaN',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      N: Double;
    begin
      if not JsToNumber(ArgAt(AArgs, 0), N) then
        Exit(False);
      AResult := TGpJsValue.MakeBoolean(IsNan(N));
      Result := True;
    end, 1), True, False, True, False);
  DefGlobal('isFinite', NativeVal('isFinite',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      N: Double;
    begin
      if not JsToNumber(ArgAt(AArgs, 0), N) then
        Exit(False);
      AResult := TGpJsValue.MakeBoolean(
        (not IsNan(N)) and (not IsInfinite(N)));
      Result := True;
    end, 1), True, False, True, False);
  DefGlobal('Promise', TGpJsValue.MakeObject(FPromiseCtor), True, False, True, False);
  AScope.DefineConst('#intrinsicCtor:Promise', TGpJsValue.MakeObject(FPromiseCtor));
  // 45: timers / microtasks / animation frames on the heap loop.
  // Callbacks run on the loop thread when Pascal pumps it
  // (Realm.EventLoop.RunUntilIdle / AdvanceTimeMs, or the
  // microtask checkpoint at Exec/Eval boundaries).
  DefGlobal('queueMicrotask', NativeVal('queueMicrotask',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      Cb: TGpJsValue;
      Fn: TGpJsFunction;
      Dummy, Discard: TGpJsValue;
    begin
      AResult := TGpJsValue.MakeUndefined;
      Result := True;
      Cb := ArgAt(AArgs, 0);
      if not TryAsFunc(Cb, Fn) then
      begin
        Result := Self.FailWithError('TypeError',
          'queueMicrotask callback is not callable');
        Exit;
      end;
      Self.FEventLoop.QueueMicrotask(
        procedure
        begin
          if not TGpJsEvaluator.CallFunction(Fn,
            TGpJsValue.MakeUndefined, nil, Dummy) then
            if not GpJsTakePendingThrow(Discard) then
            begin
            end;
        end);
    end, 1), True, False, True, False);
  DefGlobal('setTimeout', NativeVal('setTimeout',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      Cb: TGpJsValue;
      Fn: TGpJsFunction;
      D: Double;
      Delay: UInt64;
      Rest: TArray<TGpJsValue>;
      I: Integer;
      Dummy: TGpJsValue;
    begin
      AResult := TGpJsValue.MakeUndefined;
      Result := True;
      Cb := ArgAt(AArgs, 0);
      if not TryAsFunc(Cb, Fn) then
      begin
        Result := Self.FailWithError('TypeError',
          'setTimeout callback is not callable');
        Exit;
      end;
      if Length(AArgs) > 1 then
      begin
        if not JsToNumber(AArgs[1], D) then
          Exit(False);
      end
      else
        D := 0;
      if IsNan(D) or (D <= 0) then
        Delay := 0
      else if D > 2147483647 then
        Delay := 2147483647
      else
        Delay := Trunc(D);
      Rest := nil;
      for I := 2 to High(AArgs) do
      begin
        SetLength(Rest, Length(Rest) + 1);
        Rest[High(Rest)] := AArgs[I];
      end;
      var Id := Self.FEventLoop.SetTimeout(
        procedure
        begin
          if not TGpJsEvaluator.CallFunction(Fn,
            TGpJsValue.MakeUndefined, Rest, Dummy) then
          begin
            if not GpJsTakePendingThrow(Dummy) then
            begin
            end;
          end;
        end, Delay);
      AResult := TGpJsValue.MakeNumber(Id);
    end, 2), True, False, True, False);
  DefGlobal('clearTimeout', NativeVal('clearTimeout',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      D: Double;
    begin
      AResult := TGpJsValue.MakeUndefined;
      Result := True;
      if Length(AArgs) > 0 then
      begin
        if not JsToNumber(AArgs[0], D) then
          Exit(False);
        Self.FEventLoop.ClearTimeout(Trunc(D));
      end;
    end, 1), True, False, True, False);
  DefGlobal('setInterval', NativeVal('setInterval',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      Cb: TGpJsValue;
      Fn: TGpJsFunction;
      D: Double;
      Delay: UInt64;
      Rest: TArray<TGpJsValue>;
      I: Integer;
      Dummy: TGpJsValue;
    begin
      AResult := TGpJsValue.MakeUndefined;
      Result := True;
      Cb := ArgAt(AArgs, 0);
      if not TryAsFunc(Cb, Fn) then
      begin
        Result := Self.FailWithError('TypeError',
          'setInterval callback is not callable');
        Exit;
      end;
      if Length(AArgs) > 1 then
      begin
        if not JsToNumber(AArgs[1], D) then
          Exit(False);
      end
      else
        D := 0;
      if IsNan(D) or (D <= 0) then
        Delay := 0
      else if D > 2147483647 then
        Delay := 2147483647
      else
        Delay := Trunc(D);
      Rest := nil;
      for I := 2 to High(AArgs) do
      begin
        SetLength(Rest, Length(Rest) + 1);
        Rest[High(Rest)] := AArgs[I];
      end;
      var Id := Self.FEventLoop.SetInterval(
        procedure
        begin
          if not TGpJsEvaluator.CallFunction(Fn,
            TGpJsValue.MakeUndefined, Rest, Dummy) then
          begin
            if not GpJsTakePendingThrow(Dummy) then
            begin
            end;
          end;
        end, Delay);
      AResult := TGpJsValue.MakeNumber(Id);
    end, 2), True, False, True, False);
  DefGlobal('clearInterval', NativeVal('clearInterval',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      D: Double;
    begin
      AResult := TGpJsValue.MakeUndefined;
      Result := True;
      if Length(AArgs) > 0 then
      begin
        if not JsToNumber(AArgs[0], D) then
          Exit(False);
        Self.FEventLoop.ClearTimeout(Trunc(D));
      end;
    end, 1), True, False, True, False);
  DefGlobal('requestAnimationFrame', NativeVal('requestAnimationFrame',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      Cb: TGpJsValue;
      Fn: TGpJsFunction;
      Dummy: TGpJsValue;
      Due: UInt64;
    begin
      AResult := TGpJsValue.MakeUndefined;
      Result := True;
      Cb := ArgAt(AArgs, 0);
      if not TryAsFunc(Cb, Fn) then
      begin
        Result := Self.FailWithError('TypeError',
          'requestAnimationFrame callback is not callable');
        Exit;
      end;
      Due := ((Self.FEventLoop.NowMs div 16) + 1) * 16;
      Inc(Self.FNextRafId);
      var RafId := Self.FNextRafId;
      var TimerId := Self.FEventLoop.SetTimeout(
        procedure
        begin
          Self.FRafTimers.Remove(RafId);
          if not TGpJsEvaluator.CallFunction(Fn,
            TGpJsValue.MakeUndefined,
            TArray<TGpJsValue>.Create(TGpJsValue.MakeNumber(Due)), Dummy) then
          begin
            if not GpJsTakePendingThrow(Dummy) then
            begin
            end;
          end;
        end, Due - Self.FEventLoop.NowMs);
      Self.FRafTimers.Add(RafId, TimerId);
      AResult := TGpJsValue.MakeNumber(RafId);
    end, 1), True, False, True, False);
  DefGlobal('cancelAnimationFrame', NativeVal('cancelAnimationFrame',
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      D: Double;
      TimerId: Integer;
    begin
      AResult := TGpJsValue.MakeUndefined;
      Result := True;
      if Length(AArgs) > 0 then
      begin
        if not JsToNumber(AArgs[0], D) then
          Exit(False);
        if Self.FRafTimers.TryGetValue(Trunc(D), TimerId) then
        begin
          Self.FRafTimers.Remove(Trunc(D));
          Self.FEventLoop.ClearTimeout(TimerId);
        end;
      end;
    end, 1), True, False, True, False);
  DefGlobal('undefined', TGpJsValue.MakeUndefined, False, False, False, True);
  DefGlobal('NaN', TGpJsValue.MakeNumber(Double.NaN), False, False, False, True);
  DefGlobal('Infinity', TGpJsValue.MakeNumber(Double.PositiveInfinity),
    False, False, False, True);
  AGlobalObject.DefineOwnProperty('globalThis',
    TGpJsValue.MakeObject(AGlobalObject), True, False, True);
end;

end.
