{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpJsObjectTests;

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

uses
  System.Math,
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

function HasName(const Names: TArray<string>; const Name: string): Boolean;
var
  N: string;
begin
  for N in Names do
    if N = Name then
      Exit(True);
  Result := False;
end;

var
  Obj: IGpJsObject;
  V: TGpJsValue;
  P: TGpJsProperty;
  Names: TArray<string>;
begin
  ReportMemoryLeaksOnShutdown := True;
  Obj := TGpJsObject.Create;
  try
    Check(Obj.OwnPropertyCount = 0, 'empty object');
    Check(not Obj.HasOwn('x'), 'missing own');
    Check(not Obj.TryGetOwnValue('x', V), 'missing own value');
    Check(V.IsUndefined, 'missing returns undefined');
    Check(not Obj.TryGetOwn('x', P), 'missing own property');

    Obj.SetProperty('x', TGpJsValue.MakeNumber(1));
    Check(Obj.OwnPropertyCount = 1, 'own count after set');
    Check(Obj.HasOwn('x'), 'has own');
    Check(Obj.TryGetOwnValue('x', V), 'own value');
    Check(V.Kind = gpJsValueNumber, 'own number kind');
    Check(V.Number = 1, 'own number');
    Check(Obj.TryGetOwn('x', P), 'own property');
    Check(P.Value.Number = 1, 'property value');
    Check(P.Writable, 'default writable');
    Check(P.Enumerable, 'default enumerable');
    Check(P.Configurable, 'default configurable');

    Obj.SetProperty('x', TGpJsValue.MakeNumber(2));
    Check(Obj.OwnPropertyCount = 1, 'own count after overwrite');
    Check(Obj.TryGetOwnValue('x', V), 'own value after overwrite');
    Check(V.Number = 2, 'overwritten number');

    Obj.DefineOwnProperty('hidden', TGpJsValue.MakeString('secret'), False, False, False);
    Check(Obj.OwnPropertyCount = 2, 'own count after define');
    Check(Obj.TryGetOwn('hidden', P), 'defined own property');
    Check(P.Value.StringValue = 'secret', 'defined value');
    Check(not P.Writable, 'defined non-writable');
    Check(not P.Enumerable, 'defined non-enumerable');
    Check(not P.Configurable, 'defined non-configurable');

    Obj.SetProperty('CaseSensitive', TGpJsValue.MakeBoolean(True));
    Check(Obj.HasOwn('CaseSensitive'), 'case sensitive own');
    Check(not Obj.HasOwn('casesensitive'), 'case sensitive miss');

    Names := Obj.PropertyNames;
    Check(Length(Names) = 3, 'property names count');
    Check(HasName(Names, 'x'), 'property name x');
    Check(HasName(Names, 'hidden'), 'property name hidden');
    Check(HasName(Names, 'CaseSensitive'), 'property name CaseSensitive');

    // 44.b: Delete respects Configurable ('hidden' above is not).
    Check(not Obj.Delete('hidden'), 'delete non-configurable refused');
    Check(Obj.HasOwn('hidden'), 'non-configurable kept');
    Check(not Obj.Delete('missing'), 'delete missing');
    Obj.DefineOwnProperty('gone', TGpJsValue.MakeNumber(1), True, True, True);
    Check(Obj.Delete('gone'), 'delete configurable own');
    Check(not Obj.HasOwn('gone'), 'deleted own missing');
    Check(Obj.OwnPropertyCount = 3, 'own count after delete');

    Obj.Clear; // Pascal-side force reset (not a JS operation)
    Check(Obj.OwnPropertyCount = 0, 'clear');
    Check(not Obj.HasOwn('x'), 'clear removes x');

    V := TGpJsValue.MakeObject(Obj);
    Check(V.Kind = gpJsValueObject, 'object value kind');
    Check(V.IsObject, 'IsObject');
    Check(V.ObjectValue <> nil, 'object value interface');
    Check(V.ToBoolean, 'object true');
    Check(IsNan(V.ToNumber), 'object number NaN');
    Check(V.ToJsString = '[object Object]', 'object string');
  finally
    V := default(TGpJsValue);
    P := default(TGpJsProperty);
  end;

  Writeln('GpJsObjectTests PASS');
end.
