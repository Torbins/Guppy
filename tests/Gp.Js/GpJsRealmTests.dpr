{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpJsRealmTests;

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
  Gp.Js.Parser in '..\..\src\Gp.Js\Gp.Js.Parser.pas',
  Gp.Js.Value in '..\..\src\Gp.Js\Gp.Js.Value.pas',
  Gp.Collections in '..\..\src\Gp.Base\Gp.Collections.pas',
  Gp.Js.GC in '..\..\src\Gp.Js\Gp.Js.GC.pas',
  Gp.Js.Objects in '..\..\src\Gp.Js\Gp.Js.Objects.pas',
  Gp.Js.Scope in '..\..\src\Gp.Js\Gp.Js.Scope.pas',
  Gp.Js.Realm in '..\..\src\Gp.Js\Gp.Js.Realm.pas',
  Gp.EventLoop in '..\..\src\Gp.Base\Gp.EventLoop.pas',
  Gp.Js.Promise in '..\..\src\Gp.Js\Gp.Js.Promise.pas',
  Gp.Js.RegExp in '..\..\src\Gp.Js\Gp.Js.RegExp.pas',
  Gp.Js.Builtins in '..\..\src\Gp.Js\Gp.Js.Builtins.pas',
  Gp.Js.Functions in '..\..\src\Gp.Js\Gp.Js.Functions.pas',
  Gp.Js.Evaluator in '..\..\src\Gp.Js\Gp.Js.Evaluator.pas',
  Gp.Js.Environment in '..\..\src\Gp.Js\Gp.Js.Environment.pas';

procedure Check(Condition: Boolean; const Name: string);
begin
  if not Condition then
  begin
    Writeln('FAIL ', Name);
    Halt(1);
  end;
end;

var
  Realm: TGpJsRealm;
  V: TGpJsValue;
  Child: IGpJsScope;
begin
  ReportMemoryLeaksOnShutdown := True;
  Realm := TGpJsRealm.Create;
  try
    Check(Realm.GlobalObject <> nil, 'global object');
    Check(Realm.GlobalScope <> nil, 'global scope');
    Check(Realm.GlobalScope.Parent = nil, 'global scope root');
    for var Name in TArray<string>.Create('Object', 'Function', 'Promise',
      'Reflect', 'Proxy', 'queueMicrotask', 'setTimeout') do
    begin
      Check(Realm.GlobalScope.TryGet(Name, V) and V.IsObject, Name + ' global binding');
      Check(Realm.GlobalObject.HasOwn(Name), Name + ' global property');
    end;
    Check(Realm.GlobalScope.Has('globalThis'), 'globalThis binding');
    Check(Realm.GlobalScope.TryGet('globalThis', V), 'globalThis value');
    Check(V.Kind = gpJsValueObject, 'globalThis object kind');
    Check(V.ObjectValue <> nil, 'globalThis object interface');
    Check(V.ToBoolean, 'globalThis true');

    Realm.GlobalObject.SetProperty('x', TGpJsValue.MakeNumber(42));
    Check(Realm.GlobalObject.HasOwn('x'), 'global object own property');
    Check(Realm.GlobalObject.TryGetOwnValue('x', V), 'global object property value');
    Check(V.Number = 42, 'global object property number');

    Realm.GlobalScope.Define('y', TGpJsValue.MakeString('hello'));
    Check(Realm.GlobalScope.TryGet('y', V), 'global scope binding');
    Check(V.StringValue = 'hello', 'global scope binding value');
    Check(not Realm.GlobalObject.HasOwn('y'), 'scope binding not global object property');

    Child := Realm.GlobalScope.CreateChild;
    try
      Check(Child.Parent = Realm.GlobalScope, 'child scope parent');
      Check(Child.TryGet('globalThis', V), 'child sees globalThis');
      Check(Child.TryGet('y', V), 'child sees global binding');
      Check(V.StringValue = 'hello', 'child global binding value');
      Child.Define('y', TGpJsValue.MakeString('local'));
      Check(Child.TryGet('y', V), 'child shadow');
      Check(V.StringValue = 'local', 'child shadow value');
      Check(Realm.GlobalScope.TryGet('y', V), 'global unchanged');
      Check(V.StringValue = 'hello', 'global unchanged value');
    finally
      Child := nil;
    end;
  finally
    Realm.Free;
  end;

  Writeln('GpJsRealmTests PASS');
end.
