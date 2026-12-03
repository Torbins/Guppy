{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpOrderedMapTests;

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

uses
  System.SysUtils,
  Gp.Base in '..\..\src\Gp.Base\Gp.Base.pas',
  Gp.Collections in '..\..\src\Gp.Base\Gp.Collections.pas';

procedure Check(Condition: Boolean; const Name: string);
begin
  if not Condition then
  begin
    Writeln('FAIL ', Name);
    Halt(1);
  end;
end;

function JoinKeys(const K: TArray<string>): string;
var
  S: string;
begin
  Result := '';
  for S in K do
    Result := Result + S + ',';
end;

var
  M: TGpOrderedMap<string, Integer>;
  MI: TGpOrderedMap<Integer, string>;
  K: string;
  V: Integer;
  Keys: TArray<string>;
  Vals: TArray<Integer>;
  Sum, Idx: Integer;
  Raised: Boolean;

begin
  ReportMemoryLeaksOnShutdown := True;
  M := TGpOrderedMap<string, Integer>.Create;
  try
    Check(M.Count = 0, 'empty');
    Check(not M.ContainsKey('a'), 'empty no key');
    Check(not M.TryGetValue('a', V), 'empty tryget');
    Check(M.GetValueOrDefault('a', 99) = 99, 'empty default');

    M.Add('b', 2);
    M.Add('a', 1);
    M.Add('c', 3);
    Check(M.Count = 3, 'count 3');
    Check(M.ContainsKey('a') and M.ContainsKey('b') and M.ContainsKey('c'), 'keys present');

    Keys := M.Keys;
    Check(Length(Keys) = 3, 'keys len');
    Check((Keys[0] = 'b') and (Keys[1] = 'a') and (Keys[2] = 'c'), 'insertion order');
    Check(M.KeyOrder[0] = 'b', 'KeyOrder 0');
    Check(M.KeyOrder[2] = 'c', 'KeyOrder 2');

    Vals := M.Values;
    Check((Vals[0] = 2) and (Vals[1] = 1) and (Vals[2] = 3), 'values order');
    Check(M.ValueOrder[1] = 1, 'ValueOrder 1');

    Check(M['a'] = 1, 'item read');
    Check(M.TryGetValue('c', V) and (V = 3), 'tryget');
    Check(M.GetValueOrDefault('x', 77) = 77, 'default missing');

    // set existing key: update value, order unchanged
    M.AddOrSetValue('a', 10);
    Check(M.Count = 3, 'set existing no count change');
    Check(M['a'] = 10, 'set existing value');
    Keys := M.Keys;
    Check((Keys[0] = 'b') and (Keys[1] = 'a') and (Keys[2] = 'c'), 'order unchanged on update');

    // AddOrSetValue new key appends
    M.AddOrSetValue('d', 4);
    Check((M.Count = 4) and (M.KeyOrder[3] = 'd'), 'append new key');

    // Items setter (default indexed property)
    M['a'] := 11;
    Check(M['a'] = 11, 'items setter update');
    M['e'] := 5;
    Check((M.Count = 5) and (M.KeyOrder[4] = 'e'), 'items setter append');

    // for-in over keys in insertion order
    Sum := 0;
    Idx := 0;
    for K in M.Keys do
    begin
      Sum := Sum + M[K];
      Inc(Idx);
    end;
    Check(Sum = 2 + 11 + 3 + 4 + 5, 'for-in sum');   // b=2,a=11,c=3,d=4,e=5

    // duplicate Add raises
    Raised := False;
    try
      M.Add('a', 100);
    except
      on EListError do Raised := True;
    end;
    Check(Raised, 'duplicate add raises');
    Check(M.Count = 5, 'duplicate add no change');

    // remove middle: order of rest preserved; re-add appends at end
    Check(M.Remove('a'), 'remove existing');
    Check(not M.Remove('a'), 'remove missing false');
    Check(M.Count = 4, 'count after remove');
    Check(not M.ContainsKey('a'), 'removed gone');
    Keys := M.Keys;
    Check(JoinKeys(Keys) = 'b,c,d,e,', 'order after remove');
    M.AddOrSetValue('a', 99);
    Keys := M.Keys;
    Check(JoinKeys(Keys) = 'b,c,d,e,a,', 're-add appends at end');
    Check(M.ValueOrder[4] = 99, 're-add value');

    // order preserved across a removal rebuild
    Check(M.Remove('c'), 'remove c');
    Keys := M.Keys;
    Check(JoinKeys(Keys) = 'b,d,e,a,', 'order after second remove');
    Check(M['d'] = 4, 'index rebuilt d');
    Check(M['a'] = 99, 'index rebuilt a');

    M.Clear;
    Check(M.Count = 0, 'clear count');
    Check(Length(M.Keys) = 0, 'clear keys');
    Check(not M.ContainsKey('b'), 'clear removed');
  finally
    M.Free;
  end;

  // integer keys
  MI := TGpOrderedMap<Integer, string>.CreateCapacity(8);
  try
    MI.Add(3, 'three');
    MI.Add(1, 'one');
    MI.Add(2, 'two');
    Check((MI.Count = 3) and (MI[1] = 'one'), 'int keys');
    Check((MI.KeyOrder[0] = 3) and (MI.KeyOrder[1] = 1) and (MI.KeyOrder[2] = 2), 'int insertion order');
    Check(MI.Remove(1) and (MI.Count = 2), 'int remove');
  finally
    MI.Free;
  end;

  Writeln('PASS');
end.
