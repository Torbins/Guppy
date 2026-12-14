{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpJsPrototypeTests;

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

uses
  System.SysUtils,
  Gp.Js.Value in '..\..\src\Gp.Js\Gp.Js.Value.pas',
  Gp.Collections in '..\..\src\Gp.Base\Gp.Collections.pas',
  Gp.Js.GC in '..\..\src\Gp.Js\Gp.Js.GC.pas',
  Gp.EventLoop in '..\..\src\Gp.Base\Gp.EventLoop.pas',
  Gp.Js.Objects in '..\..\src\Gp.Js\Gp.Js.Objects.pas';

procedure Check(Condition: Boolean; const Name: string);
begin
  if not Condition then
  begin
    Writeln('FAIL ', Name);
    Halt(1);
  end;
end;

var
  Proto, Mid, Obj, Other: IGpJsObject;
  V: TGpJsValue;
begin
  ReportMemoryLeaksOnShutdown := True;
  Proto := TGpJsObject.Create;
  Mid := TGpJsObject.Create;
  Obj := TGpJsObject.Create;
  Other := TGpJsObject.Create;
  try
    Check(Obj.Prototype = nil, 'default prototype nil');
    Check(not Obj.TryGet('x', V), 'missing without prototype');
    Check(V.IsUndefined, 'missing returns undefined');
    Check(not Obj.Has('x'), 'has missing');

    Proto.SetProperty('a', TGpJsValue.MakeNumber(1));
    Proto.SetProperty('shared', TGpJsValue.MakeString('proto'));

    Check(Obj.TrySetPrototype(Proto), 'set prototype');
    Check(Obj.Prototype = Proto, 'prototype read');
    Check(Obj.TryGet('a', V), 'inherited found');
    Check(V.Kind = gpJsValueNumber, 'inherited kind');
    Check(V.Number = 1, 'inherited value');
    Check(Obj.Has('a'), 'has inherited');
    Check(not Obj.HasOwn('a'), 'inherited not own');
    Check(not Obj.TryGetOwnValue('a', V), 'own value not inherited');

    Obj.SetProperty('shared', TGpJsValue.MakeString('own'));
    Check(Obj.TryGet('shared', V), 'shadowed found');
    Check(V.StringValue = 'own', 'own shadows prototype');
    Check(Obj.TryGetOwnValue('shared', V), 'own shadow value');
    Check(V.StringValue = 'own', 'own shadow own read');
    Proto.TryGet('shared', V);
    Check(V.StringValue = 'proto', 'prototype unshadowed');

    Check(Mid.TrySetPrototype(Proto), 'mid prototype');
    Check(Obj.TrySetPrototype(Mid), 'obj mid prototype');
    Check(Obj.Prototype = Mid, 'obj prototype mid');
    Check(Obj.TryGet('a', V), 'multi-level inherited');
    Check(V.Number = 1, 'multi-level value');
    Check(Obj.Has('a'), 'has multi-level');

    Obj.SetProperty('a', TGpJsValue.MakeNumber(99));
    Check(Obj.TryGet('a', V), 'own over chain found');
    Check(V.Number = 99, 'own over chain value');
    Check(Obj.Delete('a'), 'delete own');
    Check(Obj.TryGet('a', V), 'falls back to prototype');
    Check(V.Number = 1, 'fallback value');

    Check(not Obj.TryGet('zzz', V), 'missing in chain');
    Check(not Obj.Has('zzz'), 'has missing in chain');

    Check(not Obj.TrySetPrototype(Obj), 'reject self prototype');
    Check(Obj.Prototype = Mid, 'self rejected unchanged');

    Check(not Proto.TrySetPrototype(Obj), 'reject cycle');
    Check(Proto.Prototype = nil, 'cycle rejected unchanged');

    Check(not Other.TrySetPrototype(Other), 'reject self on other');

    Check(Obj.TrySetPrototype(nil), 'clear prototype');
    Check(Obj.Prototype = nil, 'prototype cleared');
    Check(not Obj.TryGet('a', V), 'no inheritance after clear');

    Other.SetProperty('b', TGpJsValue.MakeBoolean(True));
    Check(Obj.TrySetPrototype(Other), 'reset prototype');
    Check(Obj.TryGet('b', V), 'inherit after reset');
    Check(V.Kind = gpJsValueBoolean, 'reset inherited kind');
    Check(V.BooleanValue, 'reset inherited value');
  finally
    Obj := nil;
    Mid := nil;
    Proto := nil;
    Other := nil;
  end;

  Writeln('GpJsPrototypeTests PASS');
end.
