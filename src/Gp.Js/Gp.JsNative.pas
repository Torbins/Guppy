{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the Mozilla Public }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

unit Gp.JsNative;

// Step 47: RTTI bridge between Pascal objects and JS values.
// Mark members with [TGpJsExposed] (optionally renamed by the
// attribute's Name argument) or [TGpJsName('jsName')]; published
// members of a class handed to the bridge are exposed as well.
// Exposed classes need RTTI for the members used ($M+ for public
// attributed members; published members always have RTTI).
// Pascal->JS: WrapObject (identity-cached wrapper, owned only when
// requested or constructed from JS). JS->Pascal: method/property
// access converts TGpJsValue<->TValue by RTTI type (numbers,
// strings, booleans, enums, classes, dynamic arrays, TGpJsValue
// pass-through, TGpResult/TGpOption unwrapping); every Pascal call
// runs under TGpTry.Capture (7.a) and failures surface as JS Error
// objects through the 44.g pending-throw channel — no exception
// ever crosses into JS. A TGpResult Err becomes a thrown Error
// carrying the TGpError message. The bridge is a rooted GC object
// (44.c) and stays alive with the realm; release the interface
// reference instead of freeing it.
// Staged: events (tkMethod properties), var/out parameters (the
// member is not exposed), dynamic-array and record parameters
// (TGpJsValue pass-through works), interfaces beyond nil and
// IGpJsValueObject returns, generic methods, and RTTI parameter
// defaults (TRttiParameter does not surface them on this compiler
// — probe-verified; missing trailing arguments fill type defaults,
// exact-arity overloads preferred). Wrappers are traced only
// while reachable from JS roots: pin globals in the realm global
// scope, per the 44.c Pascal-pin contract.

{$ALIGN 8}
{$MINENUMSIZE 4}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

interface

uses
  System.Rtti,
  System.Generics.Collections,
  Gp.Base,
  Gp.Js.Functions,
  Gp.Js.GC,
  Gp.Js.Objects,
  Gp.Js.Realm,
  Gp.Js.Value;

const
  GpJsNativeUnitVersion = 1;

type
  // [TGpJsExposed] exposes the member; [TGpJsExposed('jsName')]
  // exposes it under that JS name. On a class it also names the
  // JS constructor exposed by ExposeClass.
  TGpJsExposedAttribute = class(TCustomAttribute)
  private
    FName: string;
  public
    constructor Create; overload;
    constructor Create(const AName: string); overload;
    property Name: string read FName;
  end;

  // [TGpJsName('jsName')] exposes/renames the member under jsName.
  TGpJsNameAttribute = class(TCustomAttribute)
  private
    FName: string;
  public
    constructor Create(const AName: string);
    property Name: string read FName;
  end;

  IGpJsNativeBridge = interface(IGpJsGCObject)
    ['{C47A0001-0001-4001-9001-000000000047}']
    function WrapObject(AObj: TObject;
      const AOwned: Boolean = False): TGpJsValue;
    function TryUnwrapObject(const AValue: TGpJsValue;
      out AObj: TObject): Boolean;
    function UnwrapObject(const AValue: TGpJsValue): TObject;
    function ExposeClass(AClass: TClass;
      const AJsName: string = ''): TGpJsValue;
    procedure InstallGlobal(const AName: string;
      const AValue: TGpJsValue);
    function TryJsFromTValue(const AValue: TValue;
      out AResult: TGpJsValue; out AError: string): Boolean;
    function JsFromTValue(const AValue: TValue): TGpJsValue;
    function TryTValueFromJs(const AValue: TGpJsValue;
      AType: TRttiType; out AResult: TValue;
      out AError: string): Boolean;
    function GetRealm: TGpJsRealm;
    property Realm: TGpJsRealm read GetRealm;
  end;

  TGpJsNativeBridge = class(TInterfacedObject, IGpJsNativeBridge,
    IGpJsGCObject)
  strict private
    FRealm: TGpJsRealm;
    FHeap: TGpJsGCHeap;
    FContext: TRttiContext;
    FGCHeap: TGpJsGCHeap;
    FCache: TDictionary<TObject, TGpWeak<IGpJsObject>>;
    FPrototypes: TDictionary<TClass, IGpJsObject>;
    FCtors: TDictionary<TClass, TGpJsValue>;
    function GetRealm: TGpJsRealm;
    function BuiltinsProto: IGpJsObject;
    function NewObj(const AProto: IGpJsObject): IGpJsObject;
    function NativeVal(const AName: string; const AImpl: TGpJsNativeFunc;
      const ALen: Integer = 0; const AConstructible: Boolean = False;
      const AProto: IGpJsObject = nil): TGpJsValue;
    procedure DefData(const AObj: IGpJsObject; const AName: string;
      const AValue: TGpJsValue; const AWritable, AEnumerable,
      AConfigurable: Boolean);
    function ThrowError(const AMsg: string): Boolean;
    function HolderObjOf(const AThis: TGpJsValue;
      out AObj: TObject): Boolean;
    function PrototypeFor(AClass: TClass): IGpJsObject;
    procedure BuildPrototypeMembers(AClass: TClass;
      const AProto: IGpJsObject; AClassExposed: Boolean);
    function MemberJsName(AMember: TRttiMember;
      const ADefault: string): string;
    function IsExposedMember(AMember: TRttiMember;
      AClassExposed: Boolean): Boolean;
    function ClassJsName(AClass: TClass; const AFallback: string): string;
    function DefaultTValue(AType: TRttiType): TValue;
    function WrapInstance(AObj: TObject; const AOwned: Boolean;
      const AProto: IGpJsObject): TGpJsValue;
  public
    constructor Create(const ARealm: TGpJsRealm);
    destructor Destroy; override;
    function WrapObject(AObj: TObject;
      const AOwned: Boolean = False): TGpJsValue;
    function TryUnwrapObject(const AValue: TGpJsValue;
      out AObj: TObject): Boolean;
    function UnwrapObject(const AValue: TGpJsValue): TObject;
    function ExposeClass(AClass: TClass;
      const AJsName: string = ''): TGpJsValue;
    procedure InstallGlobal(const AName: string;
      const AValue: TGpJsValue);
    function TryJsFromTValue(const AValue: TValue;
      out AResult: TGpJsValue; out AError: string): Boolean;
    function JsFromTValue(const AValue: TValue): TGpJsValue;
    function TryTValueFromJs(const AValue: TGpJsValue;
      AType: TRttiType; out AResult: TValue;
      out AError: string): Boolean;
    function GCSelf: TObject;
    procedure TraceGC(const ATracer: IGpJsGCTracer);
    procedure ClearGCEdges;
    function GCHeap: TGpJsGCHeap;
    procedure GCSetHeap(const AHeap: TGpJsGCHeap);
  end;

implementation

uses
  System.Math,
  System.SysUtils,
  System.TypInfo,
  Gp.Js.Builtins,
  Gp.Js.Evaluator,
  Gp.Js.Scope;

type
  TGpJsNativeHolder = class(TGpJsInternalData)
  public
    Obj: TObject;
    Owned: Boolean;
    destructor Destroy; override;
  end;

destructor TGpJsNativeHolder.Destroy;
begin
  if Owned then
    Obj.Free;
  inherited Destroy;
end;

constructor TGpJsExposedAttribute.Create;
begin
  inherited Create;
  FName := '';
end;

constructor TGpJsExposedAttribute.Create(const AName: string);
begin
  inherited Create;
  FName := AName;
end;

constructor TGpJsNameAttribute.Create(const AName: string);
begin
  inherited Create;
  FName := AName;
end;

{ ---- helpers ---- }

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

function DataOf(const AThis: TGpJsValue): TObject;
var
  Obj: IGpJsObject;
begin
  Result := nil;
  if TryAsObj(AThis, Obj) then
    Result := Obj.GetInternalData;
end;

function TValueOrdinal(const V: TValue): Int64;
begin
  // AsInteger/Cast raise EInvalidCast for tkEnumeration on this
  // compiler; ordinals live in TValue's Int64 slot.
  Result := PInt64(V.GetReferenceToRawData)^;
end;

function IsCtorKind(M: TRttiMethod): Boolean;
begin
  Result := M.IsConstructor;
end;

function IsInstanceKind(M: TRttiMethod): Boolean;
begin
  Result := (Ord(M.MethodKind) = 0) or (Ord(M.MethodKind) = 1);
end;

{ ---- bridge lifecycle / GC ---- }

constructor TGpJsNativeBridge.Create(const ARealm: TGpJsRealm);
begin
  inherited Create;
  FRealm := ARealm;
  if ARealm <> nil then
    FHeap := ARealm.Heap;
  FContext := TRttiContext.Create;
  FCache := TDictionary<TObject, TGpWeak<IGpJsObject>>.Create;
  FPrototypes := TDictionary<TClass, IGpJsObject>.Create;
  FCtors := TDictionary<TClass, TGpJsValue>.Create;
  if FHeap <> nil then
  begin
    FHeap.Register(Self);
    FHeap.AddRoot(Self);
  end;
end;

destructor TGpJsNativeBridge.Destroy;
begin
  FCache.Free;
  FPrototypes.Free;
  FCtors.Free;
  FContext.Free;
  inherited Destroy;
end;

function TGpJsNativeBridge.GetRealm: TGpJsRealm;
begin
  Result := FRealm;
end;

function TGpJsNativeBridge.GCSelf: TObject;
begin
  Result := Self;
end;

function TGpJsNativeBridge.GCHeap: TGpJsGCHeap;
begin
  Result := FGCHeap;
end;

procedure TGpJsNativeBridge.GCSetHeap(const AHeap: TGpJsGCHeap);
begin
  FGCHeap := AHeap;
end;

procedure TGpJsNativeBridge.TraceGC(const ATracer: IGpJsGCTracer);
var
  K: TClass;
  O: IGpJsObject;
  V: TGpJsValue;
begin
  for K in FPrototypes.Keys do
    if FPrototypes.TryGetValue(K, O) then
    begin
      var GCObj: IGpJsGCObject;
      if Supports(O, IGpJsGCObject, GCObj) then
        ATracer.VisitObject(GCObj);
    end;
  for K in FCtors.Keys do
    if FCtors.TryGetValue(K, V) then
      ATracer.VisitValue(V);
end;

procedure TGpJsNativeBridge.ClearGCEdges;
begin
  if FPrototypes <> nil then
    FPrototypes.Clear;
  if FCtors <> nil then
    FCtors.Clear;
end;

function TGpJsNativeBridge.BuiltinsProto: IGpJsObject;
begin
  if FRealm <> nil then
    Result := FRealm.Builtins.FunctionPrototype
  else
    Result := nil;
end;

function TGpJsNativeBridge.NewObj(const AProto: IGpJsObject): IGpJsObject;
var
  PrevHeap: TGpJsGCHeap;
begin
  PrevHeap := GpJsPushGCHeap(FHeap);
  try
    Result := TGpJsObject.Create;
  finally
    GpJsPopGCHeap(PrevHeap);
  end;
  if AProto <> nil then
    Result.TrySetPrototype(AProto);
end;

function TGpJsNativeBridge.NativeVal(const AName: string;
  const AImpl: TGpJsNativeFunc; const ALen: Integer;
  const AConstructible: Boolean; const AProto: IGpJsObject): TGpJsValue;
var
  Fn: TGpJsNativeFunction;
  PrevHeap: TGpJsGCHeap;
begin
  PrevHeap := GpJsPushGCHeap(FHeap);
  try
    Fn := TGpJsNativeFunction.Create(AName, AImpl, ALen);
  finally
    GpJsPopGCHeap(PrevHeap);
  end;
  if AConstructible then
    Fn.SetConstructible(True);
  if AProto <> nil then
    Fn.TrySetPrototype(AProto)
  else if BuiltinsProto <> nil then
    Fn.TrySetPrototype(BuiltinsProto);
  Result := TGpJsValue.MakeObject(Fn);
end;

procedure TGpJsNativeBridge.DefData(const AObj: IGpJsObject;
  const AName: string; const AValue: TGpJsValue; const AWritable,
  AEnumerable, AConfigurable: Boolean);
begin
  AObj.DefineOwnProperty(AName, AValue, AWritable, AEnumerable, AConfigurable);
end;

function TGpJsNativeBridge.ThrowError(const AMsg: string): Boolean;
var
  CtorVal, Res: TGpJsValue;
  F: TGpJsFunction;
begin
  Result := False;
  if (FRealm <> nil) and FRealm.GlobalScope.TryGet('Error', CtorVal) then
  begin
    var Marker: IGpJsThisIsFunction;
    if CtorVal.IsObject and Supports(CtorVal.ObjectValue,
      IGpJsThisIsFunction, Marker) then
      F := TGpJsFunction(CtorVal.ObjectValue)
    else
      F := nil;
    if (F <> nil) and TGpJsEvaluator.CallFunction(F,
      TGpJsValue.MakeUndefined,
      TArray<TGpJsValue>.Create(TGpJsValue.MakeString(AMsg)), Res) and
      Res.IsObject then
    begin
      GpJsSetPendingThrow(Res);
      Exit;
    end;
  end;
  GpJsSetPendingThrow(TGpJsValue.MakeString(AMsg));
end;

function TGpJsNativeBridge.HolderObjOf(const AThis: TGpJsValue;
  out AObj: TObject): Boolean;
begin
  AObj := nil;
  Result := False;
  if DataOf(AThis) is TGpJsNativeHolder then
  begin
    AObj := TGpJsNativeHolder(DataOf(AThis)).Obj;
    Result := AObj <> nil;
  end;
  if not Result then
    ThrowError('Illegal invocation');
end;

{ ---- name / exposure rules ---- }

function TGpJsNativeBridge.MemberJsName(AMember: TRttiMember;
  const ADefault: string): string;
var
  Attr: TCustomAttribute;
begin
  Result := ADefault;
  for Attr in AMember.GetAttributes do
  begin
    if Attr is TGpJsNameAttribute then
      Exit(TGpJsNameAttribute(Attr).Name);
    if (Attr is TGpJsExposedAttribute) and
      (TGpJsExposedAttribute(Attr).Name <> '') then
      Exit(TGpJsExposedAttribute(Attr).Name);
  end;
end;

function TGpJsNativeBridge.IsExposedMember(AMember: TRttiMember;
  AClassExposed: Boolean): Boolean;
var
  Attr: TCustomAttribute;
begin
  Result := False;
  for Attr in AMember.GetAttributes do
    if (Attr is TGpJsExposedAttribute) or (Attr is TGpJsNameAttribute) then
      Exit(True);
  // TMemberVisibility: mvPrivate=0, mvProtected=1, mvPublic=2, mvPublished=3.
  Result := AClassExposed and (Ord(AMember.Visibility) = 3);
end;

function TGpJsNativeBridge.ClassJsName(AClass: TClass;
  const AFallback: string): string;
var
  RttiType: TRttiType;
  Attr: TCustomAttribute;
begin
  Result := AFallback;
  if Result <> '' then
    Exit;
  RttiType := FContext.GetType(AClass);
  if RttiType = nil then
    Exit;
  for Attr in RttiType.GetAttributes do
    if (Attr is TGpJsExposedAttribute) and
      (TGpJsExposedAttribute(Attr).Name <> '') then
      Exit(TGpJsExposedAttribute(Attr).Name);
  Result := AClass.ClassName;
  if (Length(Result) > 1) and (Result[1] = 'T') then
    Result := Copy(Result, 2, MaxInt);
end;

{ ---- conversions ---- }

function TGpJsNativeBridge.DefaultTValue(AType: TRttiType): TValue;
var
  Kind: TTypeKind;
begin
  Result := TValue.Empty;
  if AType = nil then
    Exit;
  Kind := AType.TypeKind;
  case Kind of
    tkInteger, tkEnumeration: Result := TValue.From<Integer>(0);
    tkFloat: Result := TValue.From<Double>(0);
    tkString, tkUString, tkWString, tkLString:
      Result := TValue.From<string>('');
    tkChar, tkWChar: Result := TValue.From<string>('');
    tkClass: Result := TValue.From<TObject>(nil).Cast(AType.Handle);
  end;
  if (Kind = tkEnumeration) and (AType.Handle = TypeInfo(Boolean)) then
    Result := TValue.From<Boolean>(False);
end;

function TGpJsNativeBridge.TryJsFromTValue(const AValue: TValue;
  out AResult: TGpJsValue; out AError: string): Boolean;
var
  RttiType: TRttiType;
  RecType: TRttiRecordType;
  KindField, ValueField: TRttiField;
  KindVal: TValue;
  ErrRec, MsgVal: TValue;
  Fld: TRttiField;
  Obj: IGpJsObject;
  Items: TArray<TGpJsValue>;
  I: Integer;
  Success: Boolean;
begin
  AResult := TGpJsValue.MakeUndefined;
  AError := '';
  Result := True;
  if AValue.IsEmpty then
    Exit;
  case AValue.Kind of
    tkInteger:
      AResult := TGpJsValue.MakeNumber(AValue.AsInteger);
    tkFloat:
      AResult := TGpJsValue.MakeNumber(AValue.AsExtended);
    tkString, tkUString, tkWString, tkLString, tkChar, tkWChar:
      AResult := TGpJsValue.MakeString(AValue.AsString);
    tkEnumeration:
    begin
      if AValue.TypeInfo = TypeInfo(Boolean) then
        AResult := TGpJsValue.MakeBoolean(AValue.AsBoolean)
      else
        AResult := TGpJsValue.MakeNumber(TValueOrdinal(AValue));
    end;
    tkSet:
      AResult := TGpJsValue.MakeNumber(TValueOrdinal(AValue));
    tkClass:
    begin
      if AValue.AsObject = nil then
        AResult := TGpJsValue.MakeNull
      else
        AResult := WrapObject(AValue.AsObject, False);
    end;
    tkDynArray:
    begin
      SetLength(Items, AValue.GetArrayLength);
      Success := True;
      for I := 0 to High(Items) do
      begin
        var El: TGpJsValue;
        var ElErr: string;
        if not TryJsFromTValue(AValue.GetArrayElement(I), El, ElErr) then
        begin
          AError := ElErr;
          Success := False;
          Break;
        end;
        Items[I] := El;
      end;
      if not Success then
        Exit(False);
      AResult := FRealm.Builtins.MakeArrayValue(Items);
    end;
    tkInterface:
    begin
      var Intf: IInterface := AValue.AsInterface;
      if Intf = nil then
        AResult := TGpJsValue.MakeNull
      else if Supports(Intf, IGpJsValueObject, Obj) then
        AResult := TGpJsValue.MakeObject(Obj)
      else
      begin
        AError := 'Interface values are not supported across the bridge';
        Exit(False);
      end;
    end;
    tkRecord:
    begin
      RttiType := FContext.GetType(AValue.TypeInfo);
      if (RttiType <> nil) and (RttiType.Name = 'TGpJsValue') then
      begin
        AResult := AValue.AsType<TGpJsValue>;
        Exit;
      end;
      if (RttiType <> nil) and RttiType.Name.StartsWith('TGpResult<') then
      begin
        try
        // NOTE: GetType for an instantiated generic record may not be
        // a TRttiRecordType subclass — use base TRttiType accessors.
        RecType := nil;
        KindField := RttiType.GetField('FKind');
        ValueField := RttiType.GetField('FValue');
        if (KindField = nil) or (ValueField = nil) then
        begin
          AError := 'TGpResult value has no RTTI fields';
          Exit(False);
        end;
        KindVal := KindField.GetValue(AValue.GetReferenceToRawData);
        if TValueOrdinal(KindVal) <> 0 then
        begin
          ErrRec := RttiType.GetField('FError').GetValue(
            AValue.GetReferenceToRawData);
          var ErrType: TRttiType := FContext.GetType(ErrRec.TypeInfo);
          AError := 'Pascal error';
          if ErrType <> nil then
          begin
            var MsgField := ErrType.GetField('Message');
            if MsgField <> nil then
            begin
              MsgVal := MsgField.GetValue(ErrRec.GetReferenceToRawData);
              if MsgVal.Kind in [tkString, tkUString, tkWString, tkLString] then
                AError := MsgVal.AsString;
            end;
          end;
          Exit(False);
        end;
        Exit(TryJsFromTValue(
          ValueField.GetValue(AValue.GetReferenceToRawData), AResult, AError));
        except
          on E: Exception do
          begin
            AError := E.ClassName + ': ' + E.Message;
            Exit(False);
          end;
        end;
      end;
      if (RttiType <> nil) and RttiType.Name.StartsWith('TGpOption<') then
      begin
        RecType := nil;
        KindField := RttiType.GetField('FKind');
        ValueField := RttiType.GetField('FValue');
        if KindField = nil then
        begin
          AError := 'TGpOption value has no RTTI fields';
          Exit(False);
        end;
        KindVal := KindField.GetValue(AValue.GetReferenceToRawData);
        if TValueOrdinal(KindVal) = 0 then
          Exit(True); // None -> undefined
        Exit(TryJsFromTValue(
          ValueField.GetValue(AValue.GetReferenceToRawData), AResult, AError));
      end;
      // Generic record -> plain object with its RTTI fields.
      if RttiType <> nil then
      begin
        Obj := NewObj(FRealm.Builtins.ObjectPrototype);
        for Fld in RttiType.GetFields do
        begin
          var FV, FE: TGpJsValue;
          var FErr: string;
          if not TryJsFromTValue(
            Fld.GetValue(AValue.GetReferenceToRawData), FV, FErr) then
          begin
            AError := FErr;
            Exit(False);
          end;
          DefData(Obj, Fld.Name, FV, True, True, True);
          FE := FV;
        end;
        AResult := TGpJsValue.MakeObject(Obj);
      end
      else
      begin
        AError := 'Record values without RTTI are not supported';
        Exit(False);
      end;
    end;
  else
  begin
    AError := 'Unsupported Pascal type kind ' + IntToStr(Ord(AValue.Kind));
    Exit(False);
  end;
  end;
end;

function TGpJsNativeBridge.JsFromTValue(const AValue: TValue): TGpJsValue;
var
  Err: string;
begin
  if not TryJsFromTValue(AValue, Result, Err) then
    Result := TGpJsValue.MakeUndefined;
end;

function TGpJsNativeBridge.TryTValueFromJs(const AValue: TGpJsValue;
  AType: TRttiType; out AResult: TValue; out AError: string): Boolean;
var
  S: string;
  IntVal: Int64;
  InstType: TRttiInstanceType;
  Obj: TObject;
  D: Double;
begin
  AResult := TValue.Empty;
  AError := '';
  Result := True;
  if AType = nil then
  begin
    AError := 'Missing parameter type';
    Exit(False);
  end;
  case AType.TypeKind of
    tkInteger:
    begin
      if AValue.IsNumber then
        AResult := TValue.From<Integer>(Trunc(AValue.Number))
      else if AValue.IsBigInt and GpJsBigIntTryToInt64(AValue, IntVal) then
        AResult := TValue.From<Integer>(Integer(IntVal))
      else
      begin
        AError := 'Expected a number';
        Exit(False);
      end;
    end;
    tkFloat:
    begin
      if AValue.IsNumber then
        AResult := TValue.From<Double>(AValue.Number)
      else
      begin
        AError := 'Expected a number';
        Exit(False);
      end;
    end;
    tkString, tkUString, tkWString, tkLString:
    begin
      if not JsToString(AValue, S) then
      begin
        if GpJsHasPendingThrow then
          Exit(False);
        AError := 'Expected a string';
        Exit(False);
      end;
      AResult := TValue.From<string>(S);
    end;
    tkChar, tkWChar:
    begin
      if JsToString(AValue, S) and (Length(S) > 0) then
        AResult := TValue.From<string>(S[1])
      else
      begin
        AError := 'Expected a character';
        Exit(False);
      end;
    end;
    tkEnumeration:
    begin
      if AType.Handle = TypeInfo(Boolean) then
      begin
        if AValue.IsBoolean then
          AResult := TValue.From<Boolean>(AValue.BooleanValue)
        else
        begin
          AError := 'Expected a boolean';
          Exit(False);
        end;
      end
      else if AValue.IsNumber then
        AResult := TValue.FromOrdinal(AType.Handle, Trunc(AValue.Number))
      else
      begin
        AError := 'Expected an enum ordinal';
        Exit(False);
      end;
    end;
    tkSet:
    begin
      if AValue.IsNumber then
        AResult := TValue.FromOrdinal(AType.Handle, Trunc(AValue.Number))
      else
      begin
        AError := 'Expected a set ordinal';
        Exit(False);
      end;
    end;
    tkClass:
    begin
      if AValue.IsNullish then
      begin
        AResult := TValue.From<TObject>(nil).Cast(AType.Handle);
        Exit;
      end;
      if not TryUnwrapObject(AValue, Obj) then
      begin
        AError := 'Expected a bridged Pascal object';
        Exit(False);
      end;
      InstType := AType as TRttiInstanceType;
      if (InstType <> nil) and (InstType.MetaclassType <> nil) and
        not Obj.InheritsFrom(InstType.MetaclassType) then
      begin
        AError := 'Pascal object has the wrong class';
        Exit(False);
      end;
      AResult := TValue.From<TObject>(Obj).Cast(AType.Handle);
    end;
    tkRecord:
    begin
      if AType.Name = 'TGpJsValue' then
        AResult := TValue.From<TGpJsValue>(AValue)
      else
      begin
        AError := 'Record parameters (except TGpJsValue) are not supported';
        Exit(False);
      end;
    end;
    tkInterface:
    begin
      if AValue.IsNullish then
      begin
        var NilIntf: IInterface := nil;
        AResult := TValue.From<IInterface>(NilIntf).Cast(AType.Handle);
      end
      else
      begin
        var O: IGpJsObject;
        if TryAsObj(AValue, O) then
          AResult := TValue.From<IInterface>(O).Cast(AType.Handle)
        else
        begin
          AError := 'Expected a JS object for interface parameter';
          Exit(False);
        end;
      end;
    end;
    tkDynArray:
    begin
      AError := 'Dynamic array parameters are not supported (pass an Array and read Pascal-side via a JS-value parameter)';
      Exit(False);
      D := 0;
    end;
  else
  begin
    AError := 'Unsupported parameter type kind ' + IntToStr(Ord(AType.TypeKind));
    Exit(False);
  end;
  end;
  D := 0;
end;

{ ---- wrapping ---- }

function TGpJsNativeBridge.WrapInstance(AObj: TObject;
  const AOwned: Boolean; const AProto: IGpJsObject): TGpJsValue;
var
  WeakRef: TGpWeak<IGpJsObject>;
  Obj: IGpJsObject;
  Holder: TGpJsNativeHolder;
begin
  Obj := NewObj(AProto);
  Holder := TGpJsNativeHolder.Create;
  Holder.Obj := AObj;
  Holder.Owned := AOwned;
  Obj.SetInternalData(Holder);
  WeakRef.Reset(Obj);
  FCache.AddOrSetValue(AObj, WeakRef);
  Result := TGpJsValue.MakeObject(Obj);
end;

function TGpJsNativeBridge.WrapObject(AObj: TObject;
  const AOwned: Boolean): TGpJsValue;
var
  WeakRef: TGpWeak<IGpJsObject>;
  Obj: IGpJsObject;
begin
  if AObj = nil then
    Exit(TGpJsValue.MakeNull);
  if FCache.TryGetValue(AObj, WeakRef) and WeakRef.TryGet(Obj) then
    Exit(TGpJsValue.MakeObject(Obj));
  Result := WrapInstance(AObj, AOwned, PrototypeFor(AObj.ClassType));
end;

function TGpJsNativeBridge.TryUnwrapObject(const AValue: TGpJsValue;
  out AObj: TObject): Boolean;
begin
  AObj := nil;
  Result := False;
  if DataOf(AValue) is TGpJsNativeHolder then
  begin
    AObj := TGpJsNativeHolder(DataOf(AValue)).Obj;
    Result := AObj <> nil;
  end;
end;

function TGpJsNativeBridge.UnwrapObject(const AValue: TGpJsValue): TObject;
begin
  if not TryUnwrapObject(AValue, Result) then
    Result := nil;
end;

function TGpJsNativeBridge.PrototypeFor(AClass: TClass): IGpJsObject;
var
  RttiType: TRttiInstanceType;
  ParentCls: TClass;
  BridgeIface: IGpJsNativeBridge;
  Attr: TCustomAttribute;
  ClassExposed: Boolean;
begin
  if FPrototypes.TryGetValue(AClass, Result) then
    Exit;
  RttiType := FContext.GetType(AClass) as TRttiInstanceType;
  // Nearest already-exposed ancestor becomes the JS prototype parent.
  ParentCls := AClass.ClassParent;
  var ParentProto: IGpJsObject := nil;
  while (ParentCls <> nil) and (ParentCls <> TObject) do
  begin
    if FPrototypes.TryGetValue(ParentCls, ParentProto) then
      Break;
    ParentProto := nil;
    ParentCls := ParentCls.ClassParent;
  end;
  if ParentProto = nil then
    ParentProto := FRealm.Builtins.ObjectPrototype;
  Result := NewObj(ParentProto);
  FPrototypes.Add(AClass, Result);
  ClassExposed := False;
  if RttiType <> nil then
    for Attr in RttiType.GetAttributes do
      if Attr is TGpJsExposedAttribute then
        ClassExposed := True;
  // Classes handed to the bridge are exposed by definition:
  // their published members are JS-visible.
  BuildPrototypeMembers(AClass, Result, True or ClassExposed);
  BridgeIface := Self;
  BridgeIface := nil;
end;

{ ---- prototype member building ---- }

procedure TGpJsNativeBridge.BuildPrototypeMembers(AClass: TClass;
  const AProto: IGpJsObject; AClassExposed: Boolean);
var
  RttiType: TRttiInstanceType;
  Prop: TRttiProperty;
  Meth: TRttiMethod;
  JsName: string;
  Groups: TDictionary<string, TArray<TRttiMethod>>;
  OrderedNames: TArray<string>;
  Name: string;
  Overloads: TArray<TRttiMethod>;
  Params: TArray<TRttiParameter>;
  P: TRttiParameter;
  Skip: Boolean;
  I: Integer;

  function UnsupportedParams(M: TRttiMethod): Boolean;
  var
    Prm: TRttiParameter;
  begin
    Result := False;
    for Prm in M.GetParameters do
    begin
      if (pfVar in Prm.Flags) or (pfOut in Prm.Flags) or
        (pfArray in Prm.Flags) then
        Exit(True);
      if Prm.ParamType = nil then
        Exit(True);
    end;
  end;

  function MakeMethodNative(const AJsName: string;
    const AOverloads: TArray<TRttiMethod>): TGpJsNativeFunc;
  var
    CapturedName: string;
    Captured: TArray<TRttiMethod>;
  begin
    CapturedName := AJsName;
    Captured := AOverloads;
    Result := function(const AThis: TGpJsValue;
      const AArgs: TArray<TGpJsValue>; out AResult: TGpJsValue): Boolean
    var
      Target: TObject;
      Cand: TRttiMethod;
      CParams: TArray<TRttiParameter>;
      Required, J, Pass: Integer;
      Converted: TArray<TValue>;
      ConvErr, LastErr: string;
      ArgVal: TValue;
      Cap: TGpResult<TValue, TGpError>;
      RetJs: TGpJsValue;
      BridgeRef: TGpJsNativeBridge;
    begin
      AResult := TGpJsValue.MakeUndefined;
      BridgeRef := Self;
      if not HolderObjOf(AThis, Target) then
        Exit(False);
      LastErr := 'No matching overload for ' + CapturedName;
      // Exact-arity overloads first; then shorter calls fill trailing
      // parameters with type defaults (RTTI defaults are not surfaced
      // by TRttiParameter on this compiler — staged, see unit header).
      for Pass := 0 to 1 do
      for Cand in Captured do
      begin
        CParams := Cand.GetParameters;
        if Pass = 0 then
        begin
          if Length(AArgs) <> Length(CParams) then
            Continue;
        end
        else if Length(AArgs) > Length(CParams) then
          Continue;
        SetLength(Converted, Length(CParams));
        ConvErr := '';
        for J := 0 to High(CParams) do
        begin
          if J <= High(AArgs) then
          begin
            if not TryTValueFromJs(AArgs[J], CParams[J].ParamType,
              ArgVal, ConvErr) then
            begin
              if GpJsHasPendingThrow then
                Exit(False);
              Break;
            end;
            Converted[J] := ArgVal;
          end
          else
            Converted[J] := DefaultTValue(CParams[J].ParamType);
        end;
        if ConvErr <> '' then
        begin
          LastErr := ConvErr;
          Continue;
        end;
        var CandCopy := Cand;
        var TargetCopy := Target;
        var ArgsCopy := Copy(Converted);
        Cap := TGpTry.Capture<TValue>(
          function: TValue
          begin
            Result := CandCopy.Invoke(TargetCopy, ArgsCopy);
          end);
        if not Cap.IsOk then
        begin
          var Msg := Cap.Error.Message;
          Exit(ThrowError(Msg));
        end;
        if CandCopy.ReturnType = nil then
          Exit(True);
        var RetErr: string;
        if not TryJsFromTValue(Cap.Value, RetJs, RetErr) then
          Exit(ThrowError(RetErr));
        AResult := RetJs;
        Exit(True);
      end;
      Exit(ThrowError(LastErr));
    end;
  end;

  function MakeGetter(const AProp: TRttiProperty): TGpJsNativeFunc;
  var
    Captured: TRttiProperty;
  begin
    Captured := AProp;
    Result := function(const AThis: TGpJsValue;
      const AArgs: TArray<TGpJsValue>; out AResult: TGpJsValue): Boolean
    var
      Target: TObject;
      Cap: TGpResult<TValue, TGpError>;
      PropCopy: TRttiProperty;
      TargetCopy: TObject;
      RetErr: string;
      RetJs: TGpJsValue;
    begin
      AResult := TGpJsValue.MakeUndefined;
      if not HolderObjOf(AThis, Target) then
        Exit(False);
      PropCopy := Captured;
      TargetCopy := Target;
      Cap := TGpTry.Capture<TValue>(
        function: TValue
        begin
          Result := PropCopy.GetValue(TargetCopy);
        end);
      if not Cap.IsOk then
        Exit(ThrowError(Cap.Error.Message));
      if not TryJsFromTValue(Cap.Value, RetJs, RetErr) then
        Exit(ThrowError(RetErr));
      AResult := RetJs;
      Result := True;
    end;
  end;

  function MakeSetter(const AProp: TRttiProperty): TGpJsNativeFunc;
  var
    Captured: TRttiProperty;
  begin
    Captured := AProp;
    Result := function(const AThis: TGpJsValue;
      const AArgs: TArray<TGpJsValue>; out AResult: TGpJsValue): Boolean
    var
      Target: TObject;
      PropCopy: TRttiProperty;
      ArgVal: TValue;
      ConvErr: string;
      Cap: TGpResult<TValue, TGpError>;
    begin
      AResult := TGpJsValue.MakeUndefined;
      if not HolderObjOf(AThis, Target) then
        Exit(False);
      if not TryTValueFromJs(ArgAt(AArgs, 0), Captured.PropertyType,
        ArgVal, ConvErr) then
      begin
        if GpJsHasPendingThrow then
          Exit(False);
        Exit(ThrowError(ConvErr));
      end;
      PropCopy := Captured;
      var TargetCopy := Target;
      var ValCopy := ArgVal;
      Cap := TGpTry.Capture<TValue>(
        function: TValue
        begin
          PropCopy.SetValue(TargetCopy, ValCopy);
          Result := TValue.Empty;
        end);
      if not Cap.IsOk then
        Exit(ThrowError(Cap.Error.Message));
      Result := True;
    end;
  end;

begin
  RttiType := FContext.GetType(AClass) as TRttiInstanceType;
  if RttiType = nil then
    Exit;
  Groups := TDictionary<string, TArray<TRttiMethod>>.Create;
  try
    // Properties
    for Prop in RttiType.GetProperties do
    begin
      if Prop.PropertyType = nil then
        Continue;
      if Prop.PropertyType.TypeKind = tkMethod then
        Continue; // events: assignable callbacks are staged out
      if not IsExposedMember(Prop, AClassExposed) then
        Continue;
      JsName := MemberJsName(Prop, Prop.Name);
      if Prop.IsReadable and Prop.IsWritable then
        AProto.DefineAccessorProperty(JsName,
          NativeVal('get ' + JsName, MakeGetter(Prop)),
          NativeVal('set ' + JsName, MakeSetter(Prop)), False, True)
      else if Prop.IsReadable then
        AProto.DefineAccessorProperty(JsName,
          NativeVal('get ' + JsName, MakeGetter(Prop)),
          TGpJsValue.MakeUndefined, False, True)
      else if Prop.IsWritable then
        AProto.DefineAccessorProperty(JsName,
          TGpJsValue.MakeUndefined,
          NativeVal('set ' + JsName, MakeSetter(Prop)), False, True);
    end;
    // Methods grouped by JS name for overload dispatch
    SetLength(OrderedNames, 0);
    for Meth in RttiType.GetMethods do
    begin
      if not IsInstanceKind(Meth) then
        Continue;
      // TCallConv ccRegister = 0 (enum name is scoped on this compiler).
      if Ord(Meth.CallingConvention) <> 0 then
        Continue;
      if (Meth.Parent <> nil) and (Meth.Parent.Name = 'TObject') then
        Continue;
      if not IsExposedMember(Meth, AClassExposed) then
        Continue;
      if UnsupportedParams(Meth) then
        Continue;
      JsName := MemberJsName(Meth, Meth.Name);
      var List: TArray<TRttiMethod>;
      if not Groups.TryGetValue(JsName, List) then
      begin
        SetLength(List, 0);
        SetLength(OrderedNames, Length(OrderedNames) + 1);
        OrderedNames[High(OrderedNames)] := JsName;
      end;
      SetLength(List, Length(List) + 1);
      List[High(List)] := Meth;
      Groups.AddOrSetValue(JsName, List);
    end;
    for Name in OrderedNames do
    begin
      Groups.TryGetValue(Name, Overloads);
      DefData(AProto, Name,
        NativeVal(Name, MakeMethodNative(Name, Overloads),
          Length(Overloads[0].GetParameters),
          False, BuiltinsProto), True, False, True);
    end;
    Params := nil;
    P := Default(TRttiParameter);
    Skip := False;
    I := 0;
  finally
    Groups.Free;
  end;
end;

{ ---- class exposure ---- }

function TGpJsNativeBridge.ExposeClass(AClass: TClass;
  const AJsName: string): TGpJsValue;
var
  CtorVal: TGpJsValue;
  Name: string;
  Proto: IGpJsObject;
  RttiType: TRttiInstanceType;
  Ctors: TArray<TRttiMethod>;
  M: TRttiMethod;
  BridgeIface: IGpJsNativeBridge;
begin
  if AClass = nil then
    Exit(TGpJsValue.MakeUndefined);
  if FCtors.TryGetValue(AClass, CtorVal) then
    Exit(CtorVal);
  Name := ClassJsName(AClass, AJsName);
  Proto := PrototypeFor(AClass);
  RttiType := FContext.GetType(AClass) as TRttiInstanceType;
  SetLength(Ctors, 0);
  if RttiType <> nil then
    for M in RttiType.GetMethods do
      if IsCtorKind(M) and (M.Parent = RttiType) and
        (Ord(M.CallingConvention) = 0) then
      begin
        SetLength(Ctors, Length(Ctors) + 1);
        Ctors[High(Ctors)] := M;
      end;
  var CapturedName := Name;
  var CapturedCtors := Copy(Ctors);
  var CapturedClass := AClass;
  var CapturedProto := Proto;
  CtorVal := NativeVal(Name,
    function(const AThis: TGpJsValue; const AArgs: TArray<TGpJsValue>;
      out AResult: TGpJsValue): Boolean
    var
      ThisObj: IGpJsObject;
      Cand: TRttiMethod;
      CParams: TArray<TRttiParameter>;
      Required, J, Pass: Integer;
      Converted: TArray<TValue>;
      ConvErr, LastErr, ArgErr: string;
      ArgVal: TValue;
      Raw: TObject;
      Cap: TGpResult<TValue, TGpError>;
      Holder: TGpJsNativeHolder;
      WeakRef: TGpWeak<IGpJsObject>;
      BridgeRef: TGpJsNativeBridge;
    begin
      AResult := TGpJsValue.MakeUndefined;
      BridgeRef := Self;
      Result := True;
      if not TryAsObj(AThis, ThisObj) or (ThisObj.Prototype <> CapturedProto) then
        Exit(ThrowError(CapturedName +
          ' constructor cannot be invoked without new'));
      LastErr := 'No matching constructor overload';
      for Pass := 0 to 1 do
      for Cand in CapturedCtors do
      begin
        CParams := Cand.GetParameters;
        if Pass = 0 then
        begin
          if Length(AArgs) <> Length(CParams) then
            Continue;
        end
        else if Length(AArgs) > Length(CParams) then
          Continue;
        SetLength(Converted, Length(CParams));
        ConvErr := '';
        for J := 0 to High(CParams) do
        begin
          if J <= High(AArgs) then
          begin
            if not TryTValueFromJs(AArgs[J], CParams[J].ParamType,
              ArgVal, ArgErr) then
            begin
              if GpJsHasPendingThrow then
                Exit(False);
              ConvErr := ArgErr;
              Break;
            end;
            Converted[J] := ArgVal;
          end
          else
            Converted[J] := DefaultTValue(CParams[J].ParamType);
        end;
        if ConvErr <> '' then
        begin
          LastErr := ConvErr;
          Continue;
        end;
        Raw := CapturedClass.NewInstance;
        var CandCopy := Cand;
        var RawCopy := Raw;
        var ArgsCopy := Copy(Converted);
        Cap := TGpTry.Capture<TValue>(
          function: TValue
          begin
            Result := CandCopy.Invoke(RawCopy, ArgsCopy);
          end);
        if not Cap.IsOk then
        begin
          Raw.Free;
          Exit(ThrowError(Cap.Error.Message));
        end;
        Holder := TGpJsNativeHolder.Create;
        Holder.Obj := Cap.Value.AsObject;
        Holder.Owned := True;
        ThisObj.SetInternalData(Holder);
        WeakRef.Reset(ThisObj);
        FCache.AddOrSetValue(Holder.Obj, WeakRef);
        AResult := AThis;
        Exit(True);
      end;
      Exit(ThrowError(LastErr));
    end, 0, True, BuiltinsProto);
  var CtorObj: IGpJsObject;
  TryAsObj(CtorVal, CtorObj);
  DefData(CtorObj, 'prototype', TGpJsValue.MakeObject(Proto),
    True, False, False);
  DefData(Proto, 'constructor', CtorVal, True, False, True);
  FCtors.Add(AClass, CtorVal);
  GpJsGCBarrierValue(Self, CtorVal);
  BridgeIface := Self;
  BridgeIface := nil;
  Result := CtorVal;
end;

procedure TGpJsNativeBridge.InstallGlobal(const AName: string;
  const AValue: TGpJsValue);
var
  GO: IGpJsObject;
begin
  if FRealm = nil then
    Exit;
  if FRealm.GlobalScope <> nil then
    FRealm.GlobalScope.Define(AName, AValue);
  if TryAsObj(TGpJsValue.MakeObject(FRealm.GlobalObject), GO) then
    GO.DefineOwnProperty(AName, AValue, True, False, True);
end;

end.
