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
  TGpJsProperty = record
    Value: TGpJsValue;
    Writable: Boolean;
    Enumerable: Boolean;
    Configurable: Boolean;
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
  FProperties.AddOrSetValue(Name, P);
end;

procedure TGpJsObject.SetProperty(const Name: string; const Value: TGpJsValue);
var
  P: TGpJsProperty;
  Node: TGpJsObject;
begin
  // Ordinary [[Set]] for data properties (staged: no accessors): an
  // existing own property keeps its attributes and only writable ones
  // change; a non-writable prototype property blocks creation; a new
  // own property is created with all attributes true.
  if FProperties.TryGetValue(Name, P) then
  begin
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
