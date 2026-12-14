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
  System.Generics.Collections,
  Gp.Js.Value;

const
  GpJsObjectUnitVersion = 1;

type
  // 43.c: accessor invocation hook. The evaluator registers an
  // implementation (via CallFunction) at startup; without one (unit
  // used standalone) accessors read as undefined and writes are no-ops.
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

  TGpJsObject = class(TInterfacedObject, IGpJsValueObject)
  private
    FProperties: TDictionary<string, TGpJsProperty>;
    FPrototype: TGpJsObject; // non-owning [[Prototype]] reference; must outlive this object
  public
    constructor Create;
    destructor Destroy; override;
    function HasOwn(const Name: string): Boolean;
    function TryGetOwn(const Name: string; out PropertyValue: TGpJsProperty): Boolean;
    function TryGetOwnValue(const Name: string; out Value: TGpJsValue): Boolean;
    procedure DefineOwnProperty(const Name: string; const Value: TGpJsValue;
      const Writable, Enumerable, Configurable: Boolean);
    procedure DefineAccessorProperty(const Name: string;
      const AGetter, ASetter: TGpJsValue;
      const Enumerable, Configurable: Boolean);
    procedure SetProperty(const Name: string; const Value: TGpJsValue);
    function Delete(const Name: string): Boolean;
    procedure Clear;
    function PropertyNames: TArray<string>;
    function OwnPropertyCount: Integer;
    function TrySetPrototype(const APrototype: TGpJsObject): Boolean;
    function TryGet(const Name: string; out Value: TGpJsValue): Boolean;
    function Has(const Name: string): Boolean;
    property Prototype: TGpJsObject read FPrototype;
  end;

var
  // Set by Gp.Js.Evaluator at initialization (see class comment above).
  GpJsAccessorInvoker: IGpJsAccessorInvoker;

implementation

uses
  System.SysUtils;

constructor TGpJsObject.Create;
begin
  inherited Create;
  FProperties := TDictionary<string, TGpJsProperty>.Create;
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

procedure TGpJsObject.DefineOwnProperty(const Name: string; const Value: TGpJsValue;
  const Writable, Enumerable, Configurable: Boolean);
var
  P: TGpJsProperty;
begin
  P.Value := Value;
  P.Writable := Writable;
  P.Enumerable := Enumerable;
  P.Configurable := Configurable;
  P.IsAccessor := False;
  P.Getter := TGpJsValue.MakeUndefined;
  P.Setter := TGpJsValue.MakeUndefined;
  FProperties.AddOrSetValue(Name, P);
end;

procedure TGpJsObject.DefineAccessorProperty(const Name: string;
  const AGetter, ASetter: TGpJsValue;
  const Enumerable, Configurable: Boolean);
var
  P: TGpJsProperty;
begin
  // Defining one side of an existing own accessor merges (so a literal
  // {get x(){}, set x(v){}} keeps both); defining over a data property
  // replaces it. An undefined side means "not provided here".
  if FProperties.TryGetValue(Name, P) and P.IsAccessor then
  begin
    if not AGetter.IsUndefined then
      P.Getter := AGetter;
    if not ASetter.IsUndefined then
      P.Setter := ASetter;
    P.Enumerable := Enumerable;
    P.Configurable := Configurable;
    FProperties[Name] := P;
    Exit;
  end;
  P.Value := TGpJsValue.MakeUndefined;
  P.Writable := False;
  P.Enumerable := Enumerable;
  P.Configurable := Configurable;
  P.IsAccessor := True;
  P.Getter := AGetter;
  P.Setter := ASetter;
  FProperties.AddOrSetValue(Name, P);
end;

procedure TGpJsObject.SetProperty(const Name: string; const Value: TGpJsValue);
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
      if (not P.Setter.IsUndefined) and (GpJsAccessorInvoker <> nil) then
        GpJsAccessorInvoker.InvokeSetter(P.Setter, TGpJsValue.MakeObject(Self), Value);
      Exit;
    end;
    if P.Writable then
    begin
      P.Value := Value;
      FProperties[Name] := P;
    end;
    Exit;
  end;
  Node := FPrototype;
  while Node <> nil do
  begin
    if Node.FProperties.TryGetValue(Name, P) then
    begin
      if P.IsAccessor then
      begin
        if (not P.Setter.IsUndefined) and (GpJsAccessorInvoker <> nil) then
          GpJsAccessorInvoker.InvokeSetter(P.Setter, TGpJsValue.MakeObject(Self), Value);
        Exit;
      end;
      if not P.Writable then
        Exit;
      Break;
    end;
    Node := Node.FPrototype;
  end;
  DefineOwnProperty(Name, Value, True, True, True);
end;

function TGpJsObject.Delete(const Name: string): Boolean;
begin
  Result := FProperties.ContainsKey(Name);
  if Result then
    FProperties.Remove(Name);
end;

procedure TGpJsObject.Clear;
begin
  FProperties.Clear;
end;

function TGpJsObject.PropertyNames: TArray<string>;
var
  Names: TArray<string>;
  I, N: Integer;
  K: string;
begin
  N := FProperties.Count;
  SetLength(Names, N);
  I := 0;
  for K in FProperties.Keys do
  begin
    Names[I] := K;
    Inc(I);
  end;
  Result := Names;
end;

function TGpJsObject.OwnPropertyCount: Integer;
begin
  Result := FProperties.Count;
end;

function TGpJsObject.TrySetPrototype(const APrototype: TGpJsObject): Boolean;
var
  Node: TGpJsObject;
begin
  Result := False;
  if APrototype = Self then
    Exit;
  Node := APrototype;
  while Node <> nil do
  begin
    if Node = Self then
      Exit;
    Node := Node.FPrototype;
  end;
  FPrototype := APrototype;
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
begin
  Node := Self;
  while Node <> nil do
  begin
    if Node.FProperties.ContainsKey(Name) then
      Exit(True);
    Node := Node.FPrototype;
  end;
  Result := False;
end;

end.
