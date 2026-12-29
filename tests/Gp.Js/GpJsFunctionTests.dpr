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
  Gp.UnicodeTables in '..\..\src\Gp.Base\Gp.UnicodeTables.pas',
  Gp.Js in '..\..\src\Gp.Js\Gp.Js.pas',
  Gp.Js.Value in '..\..\src\Gp.Js\Gp.Js.Value.pas',
  Gp.Js.Parser in '..\..\src\Gp.Js\Gp.Js.Parser.pas',
  Gp.Js.RegExp in '..\..\src\Gp.Js\Gp.Js.RegExp.pas',
  Gp.Js.GC in '..\..\src\Gp.Js\Gp.Js.GC.pas',
  Gp.EventLoop in '..\..\src\Gp.Base\Gp.EventLoop.pas',
  Gp.Js.Scope in '..\..\src\Gp.Js\Gp.Js.Scope.pas',
  Gp.Collections in '..\..\src\Gp.Base\Gp.Collections.pas',
  Gp.Js.Objects in '..\..\src\Gp.Js\Gp.Js.Objects.pas',
  Gp.Js.Functions in '..\..\src\Gp.Js\Gp.Js.Functions.pas';

{ Standalone function-object API (unregistered, owner-Freed) below is
  a deliberate layer pinning the Pascal-direct contract. The heap-backed
  section at the end pins constructor registration + cycle reclaim
  (the execution path is covered by GpJs44c*Tests). }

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
  Scope: IGpJsScope;
  Fn: TGpJsFunction;
  Params: TArray<string>;
  Body: TGpJsAst;
  V: TGpJsValue;
  Heap: TGpJsGCHeap;
  PrevHeap: TGpJsGCHeap;
  HScope, HRootScope: IGpJsScope;
  HFn, HRootFn: TGpJsFunction;
  HeapBefore: Integer;
begin
  ReportMemoryLeaksOnShutdown := True;
  Scope := TGpJsScope.Create;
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
    Scope := nil;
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

  // ---- heap-backed: registration + closure/scope cycle reclaim ----
  Heap := TGpJsGCHeap.Create;
  PrevHeap := GpJsPushGCHeap(Heap);
  try
    HScope := TGpJsScope.Create(nil);
    HFn := TGpJsFunction.Create('cf', nil, TGpJsNode.MakeLiteralNull(0, 0, 0, 0), HScope);
    HScope.Define('cf', TGpJsValue.MakeObject(HFn)); // closure cycle
    HRootScope := TGpJsScope.Create(nil);
    HRootFn := TGpJsFunction.Create('rf', nil, TGpJsNode.MakeLiteralNull(0, 0, 0, 0), HRootScope);
    HRootScope.Define('rf', TGpJsValue.MakeObject(HRootFn));
    Check(Heap.IsRegistered(HFn.GCSelf) and Heap.IsRegistered(HScope.GCSelf),
      'function+scope registered at construction');
    Heap.AddRoot(HRootScope);
    HeapBefore := Heap.RegisteredCount;
    Check(HeapBefore = 4, 'two scope+function pairs registered');
    Heap.CollectAll;
    Check(Heap.RegisteredCount = 2, 'unrooted closure cycle reclaimed');
    Check(Heap.IsRegistered(HRootFn.GCSelf), 'rooted closure survives');
    HScope := nil;
    Heap.RemoveRoot(HRootScope);
    Heap.CollectAll;
    Check(Heap.RegisteredCount = 0, 'rooted pair reclaimed after unroot');
    HRootScope := nil;
  finally
    GpJsPopGCHeap(PrevHeap);
    Heap.Free;
  end;

  Writeln('GpJsFunctionTests PASS');
end.
