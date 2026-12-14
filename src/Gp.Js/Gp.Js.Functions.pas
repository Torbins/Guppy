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
    FParamDefaults: TArray<TGpJsAst>; // aligned with FParameters; gpJsNodeInvalid = no default
    FRestIndex: Integer;              // -1 when there is no rest parameter
    FIsArrow: Boolean;
    FIsMethod: Boolean;               // object-literal method: no prototype, not a constructor
    FFunctionLength: Integer;         // JS Function.length (before first default/rest)
    FBody: TGpJsAst;
    FScope: TGpJsScope;
  public
    constructor Create(const AName: string; const AParameters: TArray<string>;
      const ABody: TGpJsAst; AScope: TGpJsScope = nil);
    function IsFunction: Boolean; inline;
    // 43.b: attach default-expression ASTs (aligned, Invalid = none),
    // rest index (-1 = none), arrow flag, and JS length. Evaluator-built
    // functions call this after construction; Pascal-built ones keep
    // the no-defaults defaults (FunctionLength = Arity until set).
    procedure SetParamInfo(const ADefaults: TArray<TGpJsAst>;
      const ARestIndex: Integer; const AIsArrow: Boolean;
      const AFunctionLength: Integer; const AIsMethod: Boolean = False);
    property Name: string read FName;
    property Parameters: TArray<string> read FParameters;
    property ParamDefaults: TArray<TGpJsAst> read FParamDefaults;
    property RestIndex: Integer read FRestIndex;
    property IsArrow: Boolean read FIsArrow;
    property IsMethod: Boolean read FIsMethod;
    property FunctionLength: Integer read FFunctionLength;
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
  FRestIndex := -1;
  FIsArrow := False;
  FFunctionLength := Length(FParameters);
end;

procedure TGpJsFunction.SetParamInfo(const ADefaults: TArray<TGpJsAst>;
  const ARestIndex: Integer; const AIsArrow: Boolean;
  const AFunctionLength: Integer; const AIsMethod: Boolean);
begin
  FParamDefaults := ADefaults;
  FRestIndex := ARestIndex;
  FIsArrow := AIsArrow;
  FFunctionLength := AFunctionLength;
  FIsMethod := AIsMethod;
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
