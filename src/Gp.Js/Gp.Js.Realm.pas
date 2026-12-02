{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

unit Gp.Js.Realm;

{$ALIGN 8}
{$MINENUMSIZE 4}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

interface

uses
  Gp.Js.Objects,
  Gp.Js.Scope,
  Gp.Js.Value;

const
  GpJsRealmUnitVersion = 1;

type
  TGpJsRealm = class
  private
    FGlobalObject: TGpJsObject;
    FGlobalScope: TGpJsScope;
  public
    constructor Create;
    destructor Destroy; override;
    property GlobalObject: TGpJsObject read FGlobalObject;
    property GlobalScope: TGpJsScope read FGlobalScope;
  end;

implementation

constructor TGpJsRealm.Create;
begin
  inherited Create;
  FGlobalObject := TGpJsObject.Create;
  FGlobalScope := TGpJsScope.Create;
  FGlobalScope.Define('globalThis', TGpJsValue.MakeObject(FGlobalObject));
end;

destructor TGpJsRealm.Destroy;
begin
  FGlobalScope.Free;
  inherited Destroy;
end;

end.
