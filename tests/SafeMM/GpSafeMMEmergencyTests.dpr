{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpSafeMMEmergencyTests;

{$APPTYPE CONSOLE}

{$IFDEF SAFEMM}
uses
  System.SysUtils,
  Winapi.Windows;

procedure Check(const ACondition: Boolean; const AMessage: string);
begin
  if not ACondition then
  begin
    Writeln('FAIL: ', AMessage);
    Halt(1);
  end;
end;

procedure ExpectOutOfMemory(const ASize: NativeInt);
begin
  try
    var Block := AllocMem(ASize);
    FreeMem(Block);
  except
    on E: EOutOfMemory do
      Exit;
  end;
  Check(False, 'expected EOutOfMemory');
end;

function AllocationBase(const P: Pointer): Pointer;
begin
  var Info: TMemoryBasicInformation;
  Check(VirtualQuery(P, Info, SizeOf(Info)) <> 0, 'VirtualQuery failed');
  Result := Info.AllocationBase;
end;
{$ENDIF}

begin
{$IFDEF SAFEMM}
  var Original := PByte(AllocMem(16));
  Original^ := 42;
  var OriginalBase := AllocationBase(Original);
  ExpectOutOfMemory(High(NativeInt));

  var First := PByte(AllocMem(40 * 1024));
  var Second := AllocMem(40 * 1024);
  var EmergencyBase := AllocationBase(First);
  Check(EmergencyBase <> OriginalBase, 'the emergency arena must be separate');
  Check(AllocationBase(Second) = EmergencyBase, 'subsequent allocations must use the arena');
  Check(First^ = 0, 'AllocMem must zero emergency blocks');
  ExpectOutOfMemory(40 * 1024);
  FreeMem(First);
  FreeMem(Second);

  var Reused := AllocMem(70 * 1024);
  Check(AllocationBase(Reused) = EmergencyBase, 'freed arena space must be reusable');
  FreeMem(Reused);

  ReallocMem(Original, 128);
  Check(AllocationBase(Original) = EmergencyBase, 'reallocation must move into the arena');
  Check(Original^ = 42, 'reallocation must preserve old data');
  ReallocMem(Original, 256);
  Check(AllocationBase(Original) = EmergencyBase, 'emergency reallocation must stay in the arena');
  Check(Original^ = 42, 'emergency reallocation must preserve data');
  FreeMem(Original);
  Writeln('GpSafeMMEmergencyTests PASS');
{$ELSE}
  Writeln('GpSafeMMEmergencyTests: requires SafeMM');
{$ENDIF}
end.
