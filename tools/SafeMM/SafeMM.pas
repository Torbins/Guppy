(*

SafeMM Debug Memory Manager 0.6

  (C) Ben Taylor

  based on code from:
  (C) 2000 Per B. Larsen & TurboPower Software Co.
  All rights reserved.
  Used with permission.

Description:
 A "proof of concept" unit for using OS functionality to raise an
 AV when an improper attempt is made to read or write memory.

Usage:
 To use SafeMM as a replacement memory manager in a standalone application
 add the SafeMMInstall as the first unit in the project uses clause.
 Then run the application under the debugger.  If an invalid
 memory access is detected an Access Violation will be generated.

 For applications using ShareMem, compile the borlndmm.dpr project
 and copy the resulting borlndmm.dll into the application bin directory.

 To use SafeMM with the IDE (BDS.exe), backup and replace the borlndmm.dll
 file in the directory where BDS.exe is installed.

Notes:
 - A problem is that many functions require/assume 4/8-byte
   alignment. enabling alignment in the mm means that its guarding
   ability is reduced.

 - A typical app might experience 4x the normal memory usage.
   Depending on how many small-block pools are preallocated, there may
   also be a minimum memory usage of about 60Mb.

 - When used with the IDE (version 8 or later), disable the exceptiondiag
   IDE package to prevent an infinite loop if an unhandled exception is raised.
   To do this, rename the exceptiondiagXXX.bpl file in the diretory with
   bds.exe at the same time borlndmm.dll is replaced.
   When the IDE is started, reply "yes" to the missing package prompt.
   When restoring the original borlndmm.dll file, re-enable the exceptdiag
   package by removing the registry entry under:

    HKEY_CURRENT_USER\Software\CodeGear\BDS\X.0\Disabled IDE Packages

- Because of the increased memory requirements, when running the IDE,
  it may be necessary to disable unused IDE personalities and features
  to avoid out of memory errors.  Out of memory errors may also occur
  after running the application for a period of time.

Examples:
 //with alignment=8
 var
  p:pchar;
 begin
  p:=AllocMem(2);
  p[0]:='a';
  p:=ReallocMem(p,3);
  Assert(p[0]='a');
  p[1]:='b';
  //ideally should fail, but wont due to alignment
  p[3]:='b';
  //should give a write-av
  p[10]:='c';
  //should give a read-av
  if p[10]='c' then ...

Small Block Layout:
 64k is divided into 16 x 4k blocks:

 info/g/mem1/g/mem2/g/mem3/g/mem4/g/mem5/g/mem6/g/mem7/g

 info  : contains info about allocation of the small blocks
 g     : guard blocks. these are always marked as NoAccess
 memX  : returned by the memory routines.
         marked as NoAccess when not in use.
         marked as ReadWrite when allocated

 There are 7 info records in the info block.
 This gives about 500bytes/record.

 Good reason to not release pool back to os when empty is that you can
 store info about data that was previously there.

Change log:
 Version 0.1
  - Initial release

 Version 0.2
  - Improved memory usage.  Small blocks are now reused less frequently,
    leading to a higher chance that improper memory usage is caught.

 Version 0.3 (March 29, 2007)
  - Added support for delaying reuse of large-blocks.

 Version 0.4 (October 16, 2009)
  - Mark Edington (Embarcadero): Fixed compilation with older RTL that does
    not have TMemoryManagerEx defined.
    Moved SafeMM_readme.txt contents into this file and added addition notes.

 Version 0.5 (January 8, 2012)
  - Jan Goyvaerts (Just Great Software): Ported to Delphi XE2.
     Supports Win32 and Win64 targets.

  Version 0.6 (July 12, 2012)
  - Jan Goyvaerts (Just Great Software): FreeLargeBlock is now thread-safe.
    It was not thread-safe in versions 0.3, 0.4, and 0.5, causing an
    assertion failure or a crash if two threads tried to free a large
     block at the same time.

  GeckoPas test copy: allocation failures activate a precommitted emergency
  arena before raising the Delphi out-of-memory error.

Todo (from Ben):
 - Implement SafeMMMode again
 - store stack traces for the memory alloc/free calls
 - Add guard bytes to allow detection of modification in the area
   not used due to alignment
 - Implement data structures to allow better management of the
   allocated memory. this would allow:
   - walking a list of allocated large and small blocks
     ideally these structures should be marked as NoAccess
     unless being changed by the memory routines.
 - Rewrite by someone who knows this better than i do :)
 - Nice to have a callback like GetPointerInfo(p:pointer;info:pchar);
   this would allow the rtl to ask the memory-manager for additional info
   about the given pointer (eg stack trace), which can then be displayed
   in an error message to the user.

*)

unit SafeMM;

{$ASSERTIONS ON}

interface

{$IF RTLVersion < 23.0}
  {$MESSAGE ERROR 'SafeMMXE2 is for Delphi XE2 and later'}
{$IFEND}

type
  TSafeProtect = (spReadWrite,spReadOnly,spNoAccess);

function SafeGetMem(Size: NativeInt): Pointer;
function SafeFreeMem(P: Pointer): Integer;
function SafeReallocMem(P: Pointer; Size: NativeInt): Pointer;
function SafeAllocMem(ASize: NativeInt): Pointer;

{
caller can specifically set protection on a block of memory.
this is useful eg if you have a block of memory that you know
shouldn't be written to.
}
procedure SafeMMProtect(const p:Pointer;const aProtect:TSafeProtect);

{
this preallocates a number of small-block pools.
this is done so that the same small-block isn't immediately
reused by the next memory request.
}
procedure SafeMMPrepare;
function ExpectedMemoryLeakStub(P: Pointer): Boolean;

const
  SafeMemoryManager: TMemoryManagerEx = (
   GetMem: SafeGetMem;
   FreeMem: SafeFreeMem;
   ReallocMem: SafeReallocMem;
   AllocMem: SafeAllocMem;
   RegisterExpectedMemoryLeak: ExpectedMemoryLeakStub;
   UnregisterExpectedMemoryLeak: ExpectedMemoryLeakStub;
  );

type

  {
  selects how the returned block of memory is aligned inside its
  guard pages.

  eg header:
  Guard|returned block|trailing space|guard
  will protect against eg p[-1]:=nil;

  footer:
  Guard|leading space|returned block|guard
  will protect against eg p[size+100]:=nil;
  }
  TSafeGuardMode  = (
   gmHeader, //mostly protect against access before block
   gmFooter  //mostly protect against access after block
   );

var
  //0=no alignment
  SafeMMAlign:Integer;
  SafeMMMode:TSafeGuardMode;

implementation

uses
  Windows;

const
  //how many 4k blocks in a 64k pool
  cSubCount=7;

type

  PPoolInfo = ^TPoolInfo;
  TPoolInfo = record
    Pool:pointer;
    //is each subblock available?
    //could be better to use 7 bits and bitwise ops?
    //eg 01111111. then full=127,empty=0, inuse>0
    avail:array[0..cSubCount-1] of boolean;
    //helper routines
  end;

  PBlockInfo = ^TBlockInfo;
  TBlockInfo = record
    //indicate valid info
    Magic:Cardinal;
    //pool. nil=it was alloc seperately
    Pool:PPoolInfo;
    PoolIndex:integer;
    //
    Issued:Boolean;
    //requested size
    RequestSize: NativeInt;
    //pointer to returned memory
    Start:Pointer;
    //use a fixed size list of pointers for a stack
    //Stack:Pointer;
  end;

const
  //should read page size from system?
  cPage=4*1024;
  //used to indicate if we're located at a valid location
  cMagic=123123;
  // Maximum number of available small-block pools.
{$IFDEF WIN64}
  cMaxAvail = 10000000;
{$ELSE}
  cMaxAvail = 100000;
{$ENDIF}

type
  PAvailQueue = ^TAvailQueue;
  TAvailQueue = array[0..cMaxAvail - 1] of PPoolInfo;

var
  FHeap: THandle;
  FAvailCount:cardinal;
  FAvailList: PAvailQueue;
  FAvailCommitted: NativeUInt;
  //used to decrease reuse of large blocks
  //the larger the array, the better, but also increases ram usage
  FLargeList:array[0..100] of PBlockInfo;
  FLargeIndex:Integer;
  FHoldStart:Cardinal;
  FHoldEnd:Cardinal;
  //no reason to keep full list unless mem leak checking
  //FTotalList:array[1..32000] of PPoolInfo;
  FCritical:TRTLCriticalSection;

const
  cDiagnosticBytes = 1024;
  cDiagnosticExitCode = 125;
  cEmergencyBytes = 100 * 1024;
  cEmergencyAlign = 16;

type
  PEmergencyBlock = ^TEmergencyBlock;
  TEmergencyBlock = record
    Capacity: UInt64;
    Requested: UInt64; // Zero denotes a free block.
  end;

var
  FEmergencyArena: PEmergencyBlock;
  FEmergencyActive: Longint;
  FReporting: Longint;

procedure ReportAllocatorError(const APrefix, AReason: PAnsiChar;
  const ABytes: NativeUInt; const AWinError: DWORD);
var
  Buffer: array[0..cDiagnosticBytes - 1] of AnsiChar;
  Used, Written: DWORD;
  ErrorOutput: THandle;

  procedure Append(AText: PAnsiChar);
  begin
    while (AText^ <> #0) and (Used < High(Buffer)) do
    begin
      Buffer[Used] := AText^;
      Inc(AText);
      Inc(Used);
    end;
  end;

  procedure AppendNumber(AValue: UInt64);
  var
    Digits: array[0..20] of AnsiChar;
    First: Integer;
  begin
    First := High(Digits);
    Digits[First] := #0;
    repeat
      Dec(First);
      Digits[First] := AnsiChar(Ord('0') + AValue mod 10);
      AValue := AValue div 10;
    until AValue = 0;
    Append(@Digits[First]);
  end;

begin
  // Win32 output and fixed buffers avoid re-entering the failing allocator.
  Used := 0;
  Append(APrefix);
  Append(AReason);
  Append('; available pools=');
  AppendNumber(FAvailCount);
  Append('/');
  AppendNumber(cMaxAvail);
  if ABytes <> 0 then
  begin
    Append('; bytes=');
    AppendNumber(ABytes);
  end;
  if AWinError <> 0 then
  begin
    Append('; Win32 error=');
    AppendNumber(AWinError);
  end;
  Append(#13#10);
  Buffer[Used] := #0;

  ErrorOutput := GetStdHandle(STD_ERROR_HANDLE);
  if (ErrorOutput = 0) or (ErrorOutput = INVALID_HANDLE_VALUE) or
    not WriteFile(ErrorOutput, Buffer[0], Used, Written, nil) then
    OutputDebugStringA(@Buffer[0]);
end;

procedure FailAllocator(const AReason: PAnsiChar; const ABytes: NativeUInt = 0;
  const AWinError: DWORD = 0);
begin
  if InterlockedCompareExchange(FReporting, 1, 0) <> 0 then
    Sleep(INFINITE);
  ReportAllocatorError('SafeMM fatal: ', AReason, ABytes, AWinError);
  TerminateProcess(GetCurrentProcess, cDiagnosticExitCode);
end;

procedure OutOfMemory(const AReason: PAnsiChar; const ABytes: NativeUInt = 0;
  const AWinError: DWORD = 0);
begin
  if InterlockedExchange(FEmergencyActive, 1) = 0 then
    ReportAllocatorError('SafeMM out of memory: ', AReason, ABytes, AWinError);
  System.Error(reOutOfMemory);
end;

function EmergencyActive: Boolean; inline;
begin
  Result := InterlockedCompareExchange(FEmergencyActive, 0, 0) <> 0;
end;

procedure Check(const ACondition: Boolean; const AReason: PAnsiChar); inline;
begin
  if not ACondition then
    FailAllocator(AReason);
end;

function offset(const p:pointer;const b: NativeUInt):Pointer;
begin
  Check(p <> nil, 'nil base pointer');
 {$WARNINGS OFF}
 result:=pointer(NativeUInt(p)+b);
 {$WARNINGS ON}
end;

function IsEmergencyPointer(const P: Pointer): Boolean; inline;
begin
  Result := (NativeUInt(P) >= NativeUInt(FEmergencyArena)) and
    (NativeUInt(P) < NativeUInt(FEmergencyArena) + cEmergencyBytes);
end;

function NextEmergencyBlock(const ABlock: PEmergencyBlock): PEmergencyBlock; inline;
begin
  Result := offset(ABlock, SizeOf(TEmergencyBlock) + NativeUInt(ABlock.Capacity));
  if not IsEmergencyPointer(Result) then
    Result := nil;
end;

function GetEmergencyMem(const ASize: NativeInt): Pointer;
begin
  Result := nil;
  if ASize > cEmergencyBytes - SizeOf(TEmergencyBlock) then
    Exit;
  var AlignedSize := (NativeUInt(ASize) + cEmergencyAlign - 1) and
    not NativeUInt(cEmergencyAlign - 1);
  EnterCriticalSection(FCritical);
  try
    var Block := FEmergencyArena;
    while Block <> nil do
    begin
      if (Block.Requested = 0) and (Block.Capacity >= AlignedSize) then
      begin
        var Remaining := Block.Capacity - AlignedSize;
        if Remaining >= SizeOf(TEmergencyBlock) + cEmergencyAlign then
        begin
          var Remainder: PEmergencyBlock :=
            offset(Block, SizeOf(TEmergencyBlock) + AlignedSize);
          Remainder.Capacity := Remaining - SizeOf(TEmergencyBlock);
          Remainder.Requested := 0;
          Block.Capacity := AlignedSize;
        end;
        Block.Requested := ASize;
        Result := offset(Block, SizeOf(TEmergencyBlock));
        FillChar(Result^, ASize, 0);
        Exit;
      end;
      Block := NextEmergencyBlock(Block);
    end;
  finally
    LeaveCriticalSection(FCritical);
  end;
end;

function FindEmergencyBlock(const P: Pointer; out APrevious: PEmergencyBlock): PEmergencyBlock;
begin
  APrevious := nil;
  Result := FEmergencyArena;
  while (Result <> nil) and (offset(Result, SizeOf(TEmergencyBlock)) <> P) do
  begin
    APrevious := Result;
    Result := NextEmergencyBlock(Result);
  end;
  Check(Result <> nil, 'invalid emergency allocation pointer');
  Check(Result.Requested <> 0, 'emergency block is not allocated');
end;

function EmergencyAllocationSize(const P: Pointer): NativeInt;
begin
  EnterCriticalSection(FCritical);
  try
    var Previous: PEmergencyBlock;
    Result := NativeInt(FindEmergencyBlock(P, Previous).Requested);
  finally
    LeaveCriticalSection(FCritical);
  end;
end;

procedure FreeEmergencyMem(const P: Pointer);
begin
  EnterCriticalSection(FCritical);
  try
    var Previous: PEmergencyBlock;
    var Block := FindEmergencyBlock(P, Previous);
    Block.Requested := 0;
    var Next := NextEmergencyBlock(Block);
    if (Next <> nil) and (Next.Requested = 0) then
      Inc(Block.Capacity, SizeOf(TEmergencyBlock) + Next.Capacity);
    if (Previous <> nil) and (Previous.Requested = 0) then
      Inc(Previous.Capacity, SizeOf(TEmergencyBlock) + Block.Capacity);
  finally
    LeaveCriticalSection(FCritical);
  end;
end;

procedure PushAvail(const aPool:PPoolInfo);
begin
  Check(aPool <> nil, 'cannot enqueue a nil small-block pool');
  if FAvailCount = cMaxAvail then
    OutOfMemory('small-block pool queue is full');
  // The first pass around the ring commits its pages in order.
  if NativeUInt(FHoldEnd) * SizeOf(PPoolInfo) >= FAvailCommitted then
  begin
    if VirtualAlloc(offset(FAvailList, FAvailCommitted), cPage, MEM_COMMIT, PAGE_READWRITE) = nil then
      OutOfMemory('cannot commit a small-block pool queue page', cPage, GetLastError);
    Inc(FAvailCommitted, cPage);
  end;
  Check(FAvailList^[FHoldEnd] = nil, 'small-block pool queue slot is occupied');
  FAvailList^[FHoldEnd] := aPool;
  Inc(FAvailCount);
  Inc(FHoldEnd);
  if FHoldEnd = cMaxAvail then
    FHoldEnd := 0;
end;

function PopAvail:PPoolInfo;
begin
  Check(FAvailCount <> 0, 'small-block pool queue is empty');

  Dec(FAvailCount);
  Result := FAvailList^[FHoldStart];
  FAvailList^[FHoldStart] := nil;
  Check(Result <> nil, 'small-block pool queue slot is empty');
  Inc(FHoldStart);
  if FHoldStart = cMaxAvail then
    FHoldStart := 0;
end;

function IsEmpty(const aPool:PPoolInfo): boolean;
var
 i:integer;
begin
 result:=True;
 for i:=low(aPool.avail) to high(aPool.avail) do
  if not aPool.avail[i] then
   begin
   result:=False;
   exit;
   end;
end;

function IsFull(const aPool:PPoolInfo): boolean;
var
 i:integer;
begin
 result:=True;
 for i:=low(aPool.avail) to high(aPool.avail) do
  if aPool.avail[i] then
   begin
   result:=False;
   exit;
   end;
end;

procedure CheckValid(const aBlock:PBlockInfo);
begin
  Check(aBlock <> nil, 'nil block record');
  Check(aBlock.Magic = cMagic, 'invalid block record');
end;

procedure Init(const aBlock:PBlockInfo);
begin
 aBlock.Magic:=cMagic;
 aBlock.Issued:=False;
end;

procedure lock(const aBlock:PBlockInfo);
var
 old:cardinal;
begin
 //could also use PAGE_readonly here as a lower protection
  if not VirtualProtect(aBlock.Start, aBlock.RequestSize, PAGE_NOACCESS, old) then
    FailAllocator('cannot protect a freed block', aBlock.RequestSize, GetLastError);
end;

procedure unlock(const aBlock:PBlockInfo);
//unlock 1 4k page
var
 old:cardinal;
 begin
  if not VirtualProtect(aBlock.Start, 1, PAGE_READWRITE, old) then
    FailAllocator('cannot unprotect a small block', aBlock.RequestSize, GetLastError);
end;

function PointerToBlock(const p:Pointer):PBlockInfo;
// info|guard|mem0|guard|mem1|guard...
var
 aBase:Pointer;
 aIndex:NativeUInt;
begin
  Check(p <> nil, 'nil allocation pointer');
  aBase:=Pointer((NativeUInt(p) div (64*1024))*(64*1024));
 //which 4kblock are we in?
 aIndex:=(NativeUInt(p)-NativeUInt(aBase)) div (4*1024);
 //convert that to info index: 2=0,4=1,6=2
 aIndex:=(aindex div 2)-1;

 //then add that*infosize to the base
 Result:=offset(aBase,aIndex*SizeOf(TBlockInfo));

  CheckValid(Result);
end;

procedure InitPool(const aPool:PPoolInfo);
var
 aSub:pointer;
 old:cardinal;
 i:integer;
 aBlock:PBlockInfo;
begin
  Check(aPool <> nil, 'nil small-block pool record');
 //msdn: Memory allocated by VirtualAlloc is automatically
 //initialized to zero, unless MEM_RESET is specified.
 aPool.Pool:=VirtualAlloc(nil,64*1024,MEM_COMMIT, PAGE_NOACCESS);
  if aPool.Pool = nil then
    OutOfMemory('cannot allocate a small-block pool', 64 * 1024, GetLastError);

 //ensure 64k aligned. safemm routines depend on this.
  Check(NativeUInt(aPool.Pool) mod (64 * 1024) = 0, 'misaligned small-block pool');

 for i:=Low(aPool.avail) to high(aPool.avail) do aPool.avail[i]:=True;

 aSub:=aPool.Pool;
  if not VirtualProtect(aSub, cPage, PAGE_READWRITE, old) then
    FailAllocator('cannot unprotect small-block pool metadata', cPage, GetLastError);

 //first block is info. init the 7
 for i:=0 to cSubCount-1 do
  begin
  aBlock:=offset(aSub,i*SizeOf(TBlockInfo));
  Init(aBlock);
  aBlock.Pool:=aPool;
  aBlock.PoolIndex:=i;
  //0=2 1=4
  aBlock.Start:=offset(aPool.Pool,(2+(i*2))*4096);
  end;

end;

function GetLargeBlock(const aRequest: NativeInt):PBlockInfo;
var
 aActual: NativeInt;
 p:pointer;
 Old:cardinal;
begin
  if aRequest > High(NativeInt) - 4 * cPage then
    OutOfMemory('large-block allocation size overflows', aRequest);
  aActual:=aRequest div 4096;
 if aRequest mod 4096>0 then inc(aActual);
 aActual:=aActual*4096;

  result:=VirtualAlloc(nil,aActual+(3*4096),MEM_COMMIT, PAGE_READWRITE);
  if Result = nil then
    OutOfMemory('cannot allocate a large block', aRequest, GetLastError);

 //setup info
 Init(Result);
 Result.RequestSize:=aRequest;
 Result.Start:=offset(result,8*1024);

 p:=offset(Result,4096);
  if not VirtualProtect(p, 1, PAGE_NOACCESS, old) then
    FailAllocator('cannot protect large-block header guard', aRequest, GetLastError);
 p:=offset(p,4096+aActual);
  if not VirtualProtect(p, 1, PAGE_NOACCESS, old) then
    FailAllocator('cannot protect large-block footer guard', aRequest, GetLastError);
end;

function FreeLargeBlock(const aBlock:PBlockInfo):integer;
//retain the block so it isn't immediately reallocated
var
 p:PBlockInfo;
begin
  Check(aBlock <> nil, 'nil large-block record');


 Result:=0;

 lock(aBlock);


 if ablock.RequestSize > 40*1024*1024 then begin
   // Free really large blocks ( > 40 MB) immediately
   p := aBlock
 end
 else begin
   // Keep a pool of large blocks ( > 4 kB)
   EnterCriticalSection(fcritical);
   try
      Check(FLargeList[FLargeIndex] = nil, 'large-block queue slot is occupied');
     FLargeList[FLargeIndex]:=ablock;

     if FLargeIndex=high(FLargeList) then FLargeIndex:=Low(FLargeList)
     else Inc(FLargeIndex);

     p:=FLargeList[FLargeIndex];
     FLargeList[FLargeIndex]:=nil;
   finally
     LeaveCriticalSection(fcritical);
   end;
 end;
 if p<>nil then begin
   if VirtualFree(p, 0, MEM_RELEASE) then Result:=0
   else Result:=-1;
 end;

end;

function CreateInfo:PPoolInfo;
begin
  Result:=HeapAlloc(FHeap,HEAP_ZERO_MEMORY,sizeof(tpoolinfo));
  if Result = nil then
    OutOfMemory('cannot allocate a small-block pool record', SizeOf(TPoolInfo));
   try
     InitPool(Result);
   except
     HeapFree(FHeap, 0, Result);
     raise;
   end;
end;

function GetSmallBlock(const aSize: NativeInt):PBlockInfo;
var
 aPool:PPoolInfo;
 i:integer;
begin
  EnterCriticalSection(fcritical);
 try

 //is there an avail pool?
 if FAvailCount>0 then
  begin
  aPool:=PopAvail;
  end
 else
  begin
  aPool:=createinfo;
  end;

  Check(aPool.Pool <> nil, 'small-block pool has no storage');

 //return a block
 result:=nil;
 for i:=Low(aPool.avail) to high(aPool.avail) do
  begin
  if aPool.avail[i] then
   begin
   result:=offset(aPool.Pool,i*sizeof(TBlockInfo));
   aPool.avail[i]:=false;
   break;
   end;
  end;
  Check(Result <> nil, 'queued small-block pool has no free block');

 //if the pool is still avail then push
 if not IsFull(aPool) then
  begin
  PushAvail(aPool);
  end;

 finally
 LeaveCriticalSection(fcritical);
 end;

 //we've acquired small block, can now prepare it outside of lock
  CheckValid(Result);
 Result.RequestSize:=aSize;
 unlock(result);
 FillChar(Result.Start^,4096,0);
end;

function FreeSmallBlock(const aBlock:PBlockInfo):Integer;
var
 aPool:PPoolInfo;
begin
  result:=0;
 CheckValid(aBlock);

 //prevent further access. should clear here too?
 //leave content means you could find out what was previously there when av happens?
 lock(aBlock);

 EnterCriticalSection(fcritical);
 try
 aPool:=aBlock.Pool;

  var WasFull := IsFull(aPool);
  aPool.avail[ablock.PoolIndex]:=true;
  // Once in emergency mode, the normal pool queue is no longer used.
  if WasFull and not EmergencyActive then
    PushAvail(aPool);

 //
 if IsEmpty(aPool) then
  begin
  //either keep in avail list or delete based on count
  //VirtualFree(aPool.Pool,0,MEM_RELEASE);
  //also heapfree the pool info
  end;

 finally
 LeaveCriticalSection(fcritical);
 end;
end;

function BlockToPointer(const aBlock:PBlockInfo):pointer;
var
 aPartial,aoffset: NativeInt;
begin
  CheckValid(aBlock);

 //header align
 //result:=aBlock.Start;

 //footer aligned
 aPartial:=(ablock.RequestSize mod cPage);
 if aPartial=0 then aOffset:=0
 else aOffset:=cPage-aPartial;
 if SafeMMAlign>0 then aOffset:=(aOffset div SafeMMAlign)*SafeMMAlign;
 Result:=offset(aBlock.Start,aoffset);

end;

function SafeGetMem(Size: NativeInt): Pointer;
var
 aBlock:PBlockInfo;
begin
  Check(Size > 0, 'invalid allocation size');
  if EmergencyActive then
    Exit(GetEmergencyMem(Size));

  Result:=nil;

 if size<=4*1024 then aBlock:=GetSmallBlock(size)
 else aBlock:=GetLargeBlock(size);
 if aBlock=nil then exit;

 //setup
 CheckValid(aBlock);
  Check(not aBlock.Issued, 'block is already allocated');
 aBlock.Issued:=True;

 //and quit
 result:=BlockToPointer(aBlock);

end;

function SafeAllocMem(ASize: NativeInt): Pointer;
begin
   Result := SafeGetMem(ASize);
end;

function Min(const i1, i2: NativeInt): NativeInt;
begin
  Result := i1;
  if i2 < Result then Result := i2;
end;

function SafeReallocMem(P: Pointer; Size: NativeInt): Pointer;
//force-move realloc will help find invalid pointer usage
var
  aActual:NativeInt;
begin
   Check(p <> nil, 'nil reallocation pointer');
   Check(Size > 0, 'invalid reallocation size');

  //find size of original block
   if IsEmergencyPointer(P) then
     aActual := EmergencyAllocationSize(P)
   else
     aActual := PointerToBlock(P).RequestSize;

  //after checks have passed, get new block and copy
  Result := SafeAllocMem(Size);
  if result=nil then exit;

   aActual:=min(aActual,Size);
  Move(p^,Result^,aactual);

  SafeFreeMem(p);
end;

function SafeFreeMem(P: Pointer): Integer;
var
  aBlock:PBlockInfo;
begin
   if IsEmergencyPointer(P) then
   begin
     FreeEmergencyMem(P);
     Exit(0);
   end;
   //on free also check if it held a class. store classname as text in
  //the info block, makes easier?

  aBlock:=PointerToBlock(p);
  CheckValid(aBlock);

   Check(aBlock.Issued, 'cannot free an unallocated block');
  aBlock.Issued:=False;

  if aBlock.Pool=nil then
   begin
   Result:=FreeLargeBlock(aBlock);
   end
  else
   begin
   Result:=FreeSmallBlock(aBlock);
   end;

end;

procedure SafeMMProtect(const p:Pointer;const aProtect:TSafeProtect);
var
 old:Cardinal;
 aBlock:PBlockInfo;
const
 cProtect:array[TSafeProtect] of cardinal
 = (PAGE_READWRITE,PAGE_READONLY,PAGE_NOACCESS);
begin
  // Emergency blocks share pages and cannot be protected individually.
  Check(not IsEmergencyPointer(P), 'cannot protect an emergency block');
  aBlock:=PointerToBlock(p);
  Check(aBlock.Issued, 'cannot change protection on an unallocated block');
  if not VirtualProtect(aBlock.Start, aBlock.RequestSize, cProtect[aProtect], old) then
    FailAllocator('cannot change block protection', aBlock.RequestSize, GetLastError);
end;

procedure SafeMMPrepare;
var
 aPool:PPoolInfo;
 i:Integer;
begin
 for i:=1 to 1000 do
  begin
  aPool:=createinfo;
  PushAvail(aPool);
  end;
end;

function ExpectedMemoryLeakStub(P: Pointer): Boolean;
begin
  Result := False;
end;

initialization

  FEmergencyArena := VirtualAlloc(nil, cEmergencyBytes, MEM_RESERVE or MEM_COMMIT, PAGE_READWRITE);
  if FEmergencyArena = nil then
    FailAllocator('cannot reserve emergency memory', cEmergencyBytes, GetLastError);
  FEmergencyArena.Capacity := cEmergencyBytes - SizeOf(TEmergencyBlock);
  FAvailList := VirtualAlloc(nil, SizeOf(TAvailQueue), MEM_RESERVE, PAGE_NOACCESS);
  if FAvailList = nil then
    FailAllocator('cannot reserve the small-block pool queue', SizeOf(TAvailQueue), GetLastError);

  {$WARNINGS OFF}
  //check that enough info can fit into 1 page
  Assert(SizeOf(TBlockInfo)*(cSubCount+1)<=(4*1024));
  {$WARNINGS ON}

  FHoldStart:=0;
  FHoldEnd:=0;
  FLargeIndex:=0;
  FAvailCount:=0;
  SafeMMAlign:=8;
  {$IFDEF HEADERMODE}
  SafeMMMode:=gmHeader;
  {$ELSE}
  SafeMMMode:=gmFooter;
  {$ENDIF}
  InitializeCriticalSection(fcritical);
  FHeap:=GetProcessHeap;

finalization

  DeleteCriticalSection(fcritical);
  VirtualFree(FAvailList, 0, MEM_RELEASE);
  VirtualFree(FEmergencyArena, 0, MEM_RELEASE);

end.
