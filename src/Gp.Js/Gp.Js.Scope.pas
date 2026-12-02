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
  Gp.Js.Value;

const
  GpJsScopeUnitVersion = 1;

type
  TGpJsScope = class
  private
    FParent: TGpJsScope;
    FBindings: TDictionary<string, TGpJsValue>;
  public
    constructor Create(AParent: TGpJsScope = nil);
    destructor Destroy; override;
    function CreateChild: TGpJsScope;
    procedure Define(const Name: string; const Value: TGpJsValue);
    function Assign(const Name: string; const Value: TGpJsValue): Boolean;
    function TryGet(const Name: string; out Value: TGpJsValue): Boolean;
    function TryGetLocal(const Name: string; out Value: TGpJsValue): Boolean;
    function Has(const Name: string): Boolean;
    function Delete(const Name: string): Boolean;
    procedure Clear;
    property Parent: TGpJsScope read FParent;
    function BindingCount: Integer;
  end;

implementation

constructor TGpJsScope.Create(AParent: TGpJsScope);
begin
  inherited Create;
  FParent := AParent;
  FBindings := TDictionary<string, TGpJsValue>.Create;
end;

destructor TGpJsScope.Destroy;
begin
  FBindings.Free;
  inherited Destroy;
end;

function TGpJsScope.CreateChild: TGpJsScope;
begin
  Result := TGpJsScope.Create(Self);
end;

procedure TGpJsScope.Define(const Name: string; const Value: TGpJsValue);
begin
  FBindings.AddOrSetValue(Name, Value);
end;

function TGpJsScope.Assign(const Name: string; const Value: TGpJsValue): Boolean;
begin
  if FBindings.ContainsKey(Name) then
  begin
    FBindings[Name] := Value;
    Exit(True);
  end;
  if FParent <> nil then
    Exit(FParent.Assign(Name, Value));
  Result := False;
end;

function TGpJsScope.TryGet(const Name: string; out Value: TGpJsValue): Boolean;
begin
  if FBindings.TryGetValue(Name, Value) then
    Exit(True);
  if FParent <> nil then
    Exit(FParent.TryGet(Name, Value));
  Value := TGpJsValue.MakeUndefined;
  Result := False;
end;

function TGpJsScope.TryGetLocal(const Name: string; out Value: TGpJsValue): Boolean;
begin
  Result := FBindings.TryGetValue(Name, Value);
  if not Result then
    Value := TGpJsValue.MakeUndefined;
end;

function TGpJsScope.Has(const Name: string): Boolean;
begin
  Result := FBindings.ContainsKey(Name);
  if (not Result) and (FParent <> nil) then
    Result := FParent.Has(Name);
end;

function TGpJsScope.Delete(const Name: string): Boolean;
begin
  Result := FBindings.ContainsKey(Name);
  if Result then
    FBindings.Remove(Name);
end;

procedure TGpJsScope.Clear;
begin
  FBindings.Clear;
end;

function TGpJsScope.BindingCount: Integer;
begin
  Result := FBindings.Count;
end;

end.
