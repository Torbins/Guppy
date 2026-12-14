{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpJsFunctionTests;

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

uses
  System.SysUtils,
  Gp.Base in '..\..\src\Gp.Base\Gp.Base.pas',
  Gp.Unicode in '..\..\src\Gp.Base\Gp.Unicode.pas',
  Gp.Js in '..\..\src\Gp.Js\Gp.Js.pas',
  Gp.Js.Value in '..\..\src\Gp.Js\Gp.Js.Value.pas',
  Gp.Js.Parser in '..\..\src\Gp.Js\Gp.Js.Parser.pas',
  Gp.Js.GC in '..\..\src\Gp.Js\Gp.Js.GC.pas',
  Gp.Js.Scope in '..\..\src\Gp.Js\Gp.Js.Scope.pas',
  Gp.Collections in '..\..\src\Gp.Base\Gp.Collections.pas',
  Gp.Js.Objects in '..\..\src\Gp.Js\Gp.Js.Objects.pas',
  Gp.Js.Functions in '..\..\src\Gp.Js\Gp.Js.Functions.pas';

procedure Check(Condition: Boolean; const Name: string);
begin
  if not Condition then
  begin
    Writeln('FAIL ', Name);
    Halt(1);
  end;
end;

function ParseOrHalt(const Source: string): TGpJsAst;
var
  R: TGpJsParseResult;
begin
  R := TGpJsParser.ParseExpression(Source);
  if not R.IsOk then
  begin
    Writeln('FAIL parse: ', R.Error.Message);
    Halt(1);
  end;
  Result := R.Value;
end;

var
  Scope: TGpJsScope;
  Fn: TGpJsFunction;
  Params: TArray<string>;
  Body: TGpJsAst;
  V: TGpJsValue;
begin
  ReportMemoryLeaksOnShutdown := True;
  Scope := TGpJsScope.Create;
  Fn := nil;
  try
    Scope.Define('x', TGpJsValue.MakeNumber(42));
    SetLength(Params, 2);
    Params[0] := 'a';
    Params[1] := 'b';
    Body := ParseOrHalt('a + b + x');
    Fn := TGpJsFunction.Create('addX', Params, Body, Scope);
    try
      Check(Fn.IsFunction, 'IsFunction');
      Check(Fn.Name = 'addX', 'function name');
      Check(Fn.Arity = 2, 'function arity');
      Check(Length(Fn.Parameters) = 2, 'parameters length');
      Check(Fn.Parameters[0] = 'a', 'first parameter');
      Check(Fn.Parameters[1] = 'b', 'second parameter');
      Check(Fn.Body.Kind = gpJsNodeBinary, 'body kind');
      Check(Fn.Body.Operator = '+', 'body operator');
      Check(Fn.Body.Children[0].Operator = '+', 'body nested operator');
      Check(Fn.Scope = Scope, 'closure scope');
      Check(Fn.Scope.TryGet('x', V), 'closure binding');
      Check(V.Number = 42, 'closure binding value');
      Check(Fn.OwnPropertyCount = 0, 'function own properties empty');
      Check(Fn.HasOwn('name') = False, 'no name own property yet');

      Fn.SetProperty('custom', TGpJsValue.MakeString('ok'));
      Check(Fn.HasOwn('custom'), 'function own property');
      Check(Fn.TryGetOwnValue('custom', V), 'function own property value');
      Check(V.StringValue = 'ok', 'function own property string');
    finally
      Fn.Free;
    end;
  finally
    Scope.Free;
  end;

  Fn := TGpJsFunction.Create('', nil, TGpJsNode.MakeLiteralNull(0, 0, 0, 0), nil);
  try
    Check(Fn.Arity = 0, 'empty arity');
    Check(Length(Fn.Parameters) = 0, 'empty parameters');
    Check(Fn.Name = '', 'empty name');
    Check(Fn.Scope = nil, 'nil scope');
  finally
    Fn.Free;
  end;

  Writeln('GpJsFunctionTests PASS');
end.
