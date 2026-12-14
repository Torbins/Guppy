{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

unit Gp.Js.Environment;

{$ALIGN 8}
{$MINENUMSIZE 4}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

interface

uses
  Gp.Js.Realm,
  Gp.Js.Scope,
  Gp.Js.Value;

const
  GpJsEnvironmentUnitVersion = 1;

type
  TGpJsEnvironment = class
  private
    FRealm: TGpJsRealm;
    FScope: TGpJsScope;
  public
    constructor Create(ARealm: TGpJsRealm; AParentScope: TGpJsScope = nil);
    destructor Destroy; override;
    function CreateChild: TGpJsEnvironment;
    function TryGet(const Name: string; out Value: TGpJsValue): Boolean;
    function TryGetLocal(const Name: string; out Value: TGpJsValue): Boolean;
    procedure Define(const Name: string; const Value: TGpJsValue);
    procedure DefineConst(const Name: string; const Value: TGpJsValue);
    function Assign(const Name: string; const Value: TGpJsValue): Boolean;
    function Has(const Name: string): Boolean;
    function Delete(const Name: string): Boolean;
    property Realm: TGpJsRealm read FRealm;
    property Scope: TGpJsScope read FScope;
  end;

implementation

constructor TGpJsEnvironment.Create(ARealm: TGpJsRealm; AParentScope: TGpJsScope);
begin
  inherited Create;
  FRealm := ARealm;
  if AParentScope <> nil then
    FScope := TGpJsScope.Create(AParentScope)
  else if ARealm <> nil then
    FScope := TGpJsScope.Create(ARealm.GlobalScope)
  else
    FScope := TGpJsScope.Create(nil); // realm-less environment: own root scope
end;

destructor TGpJsEnvironment.Destroy;
begin
  FScope.Free;
  inherited Destroy;
end;

function TGpJsEnvironment.CreateChild: TGpJsEnvironment;
begin
  Result := TGpJsEnvironment.Create(FRealm, FScope);
end;

function TGpJsEnvironment.TryGet(const Name: string; out Value: TGpJsValue): Boolean;
begin
  Result := FScope.TryGet(Name, Value);
end;

function TGpJsEnvironment.TryGetLocal(const Name: string; out Value: TGpJsValue): Boolean;
begin
  Result := FScope.TryGetLocal(Name, Value);
end;

procedure TGpJsEnvironment.Define(const Name: string; const Value: TGpJsValue);
begin
  FScope.Define(Name, Value);
end;

procedure TGpJsEnvironment.DefineConst(const Name: string; const Value: TGpJsValue);
begin
  FScope.DefineConst(Name, Value);
end;

function TGpJsEnvironment.Assign(const Name: string; const Value: TGpJsValue): Boolean;
begin
  Result := FScope.Assign(Name, Value);
end;

function TGpJsEnvironment.Has(const Name: string): Boolean;
begin
  Result := FScope.Has(Name);
end;

function TGpJsEnvironment.Delete(const Name: string): Boolean;
begin
  Result := FScope.Delete(Name);
end;

end.
