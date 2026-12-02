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
  Gp.Js.Objects,
  Gp.Js.Parser,
  Gp.Js.Scope;

const
  GpJsFunctionsUnitVersion = 1;

type
  TGpJsFunction = class(TGpJsObject)
  private
    FName: string;
    FParameters: TArray<string>;
    FBody: TGpJsAst;
    FScope: TGpJsScope;
  public
    constructor Create(const AName: string; const AParameters: TArray<string>;
      const ABody: TGpJsAst; AScope: TGpJsScope = nil);
    function IsFunction: Boolean; inline;
    property Name: string read FName;
    property Parameters: TArray<string> read FParameters;
    property Body: TGpJsAst read FBody;
    property Scope: TGpJsScope read FScope;
    function Arity: Integer; inline;
  end;

implementation

constructor TGpJsFunction.Create(const AName: string; const AParameters: TArray<string>;
  const ABody: TGpJsAst; AScope: TGpJsScope);
begin
  inherited Create;
  FName := AName;
  FParameters := AParameters;
  FBody := ABody;
  FScope := AScope;
end;

function TGpJsFunction.IsFunction: Boolean;
begin
  Result := True;
end;

function TGpJsFunction.Arity: Integer;
begin
  Result := Length(FParameters);
end;

end.
