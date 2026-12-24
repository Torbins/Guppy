{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpJsEnvironmentTests;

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
  Env, Child: IGpJsEnvironment;
  V: TGpJsValue;
begin
  ReportMemoryLeaksOnShutdown := True;
  Realm := TGpJsRealm.Create;
  Env := nil;
  try
    Env := TGpJsEnvironment.Create(Realm);
    try
      Check(Env.Realm = Realm, 'environment realm');
      Check(Env.Scope <> nil, 'environment scope');
      Check(Env.Scope.Parent = Realm.GlobalScope, 'environment parent global scope');
      Check(Env.TryGet('globalThis', V), 'sees globalThis');
      Check(V.Kind = gpJsValueObject, 'globalThis object');

      Realm.GlobalScope.Define('g', TGpJsValue.MakeNumber(1));
      Check(Env.TryGet('g', V), 'sees global binding');
      Check(V.Number = 1, 'global binding value');
      Check(not Env.TryGetLocal('g', V), 'global not local');

      Env.Define('x', TGpJsValue.MakeNumber(2));
      Check(Env.TryGetLocal('x', V), 'local binding');
      Check(V.Number = 2, 'local value');
      Check(Env.TryGet('x', V), 'local try get');
      Check(V.Number = 2, 'local try get value');

      Child := Env.CreateChild;
      try
        Check(Child.Realm = Realm, 'child realm');
        Check(Child.Scope.Parent = Env.Scope, 'child parent');
        Check(Child.TryGet('x', V), 'child sees parent');
        Check(V.Number = 2, 'child parent value');
        Check(Child.TryGet('g', V), 'child sees global');
        Check(V.Number = 1, 'child global value');
        Check(Child.TryGet('globalThis', V), 'child sees globalThis');

        Child.Define('x', TGpJsValue.MakeNumber(3));
        Check(Child.TryGet('x', V), 'child shadow');
        Check(V.Number = 3, 'child shadow value');
        Check(Env.TryGet('x', V), 'parent unchanged');
        Check(V.Number = 2, 'parent unchanged value');

        Check(Child.Assign('x', TGpJsValue.MakeNumber(4)), 'assign child local');
        Check(Child.TryGet('x', V), 'assigned child');
        Check(V.Number = 4, 'assigned child value');

        Check(Child.Assign('g', TGpJsValue.MakeNumber(5)), 'assign global from child');
        Check(Realm.GlobalScope.TryGet('g', V), 'assigned global');
        Check(V.Number = 5, 'assigned global value');

        Check(not Child.Assign('missing', TGpJsValue.MakeUndefined), 'assign missing');
        Check(not Child.Has('missing'), 'assign missing no define');

        Check(not Child.Delete('g'), 'delete child not global');
        Check(Child.Has('g'), 'global remains after child delete');
        Check(Child.Delete('x'), 'delete child local');
        Check(not Child.TryGetLocal('x', V), 'deleted child local');
      finally
        Child := nil;
      end;
    finally
      Env := nil;
    end;
  finally
    Realm.Free;
  end;

  Writeln('GpJsEnvironmentTests PASS');
end.
