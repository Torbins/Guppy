{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program CompilerFeatures;

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}
{$MINENUMSIZE 4}

uses
  System.SysUtils,
  System.Classes,
  System.Generics.Collections,
  System.StrUtils,
  System.Character,
  System.Math,
  System.Variants,
  System.Rtti,
  System.TypInfo,
  System.Hash,
  System.NetEncoding,
  System.IOUtils,
  System.SyncObjs,
  System.Threading,
  Gp.Base in '..\..\src\Gp.Base\Gp.Base.pas';

type
  CP1252String = type AnsiString(1252);
  CP65001String = type AnsiString(65001);

  TGpManagedProbe = record
    Text: string;
    Number: Integer;
    class operator Initialize(out Dest: TGpManagedProbe);
    class operator Finalize(var Dest: TGpManagedProbe);
    class operator Assign(var Dest: TGpManagedProbe; const [ref] Src: TGpManagedProbe);
  end;

  TGpProbeAttribute = class(TCustomAttribute)
  end;

  TGpProbeClass = class(TInterfacedObject, IInterface)
  private
    [weak] FWeak: IInterface;
  public
    class var ClassCounter: Integer;
    class constructor Create;
    class destructor Destroy;
    [TGpProbeAttribute]
    procedure Run; virtual;
    property Weak: IInterface read FWeak write FWeak;
  end;

  IGpCycleProbe = interface
    ['{4D6A1A0D-8E1B-4D47-9B62-4C4C96B4F101}']
    function GetOther: IGpCycleProbe;
    procedure SetOther(const AValue: IGpCycleProbe);
    property Other: IGpCycleProbe read GetOther write SetOther;
  end;

  TGpCycleProbe = class(TInterfacedObject, IGpCycleProbe)
  strict private
    [weak] FOther: IGpCycleProbe;
    function GetOther: IGpCycleProbe;
    procedure SetOther(const AValue: IGpCycleProbe);
  public
    class var InstanceCount: Integer;
    constructor Create;
    destructor Destroy; override;
  end;

  TGpUnsafeProbe = class
  public
    [unsafe] FUnsafe: IGpCycleProbe;
  end;

  TGpObjectCycleProbe = class
  public
    Other: TGpObjectCycleProbe;
  end;

  TGpProbeEnumerator = record
    FIndex: Integer;
    FMax: Integer;
    function MoveNext: Boolean; inline;
    function GetCurrent: Integer; inline;
    property Current: Integer read GetCurrent;
  end;

  TGpProbeCollection = record
    Max: Integer;
    function GetEnumerator: TGpProbeEnumerator; inline;
  end;

  TGpDefaultInner = record
    Text: string;
    Items: TArray<Integer>;
  end;

  { Default(T) must zero-fill every field kind: managed (string, dynamic
    array, interface, anonymous method) and unmanaged (scalar, class
    reference, pointer) alike, nested records included. }
  TGpDefaultProbe = record
    Text: string;
    Number: Integer;
    Flag: Boolean;
    Items: TArray<string>;
    Inner: TGpDefaultInner;
    Obj: TObject;
    Ptr: Pointer;
    Iface: IInterface;
    Method: TProc;
  end;

  { Custom-operator record with a non-zero Initialize default: the compiler
    runs Initialize/Finalize/Assign automatically, so locals never hold
    garbage. Default() on such records is NOT used project-wide: dcc64 37.0
    leaks the Initialize-created string of the Default temporary (scratch
    probe verified; this leak-checked program would catch it). }
  TGpCustomInitProbe = record
    Text: string;
    Number: Integer;
    class operator Initialize(out Dest: TGpCustomInitProbe);
    class operator Finalize(var Dest: TGpCustomInitProbe);
    class operator Assign(var Dest: TGpCustomInitProbe; const [ref] Src: TGpCustomInitProbe);
  end;

  TGpDefaultIntfImpl = class(TInterfacedObject)
  end;

procedure Check(Condition: Boolean; const Name: string);
begin
  if not Condition then
  begin
    Writeln('FAIL ', Name);
    Halt(1);
  end;
  Writeln('OK   ', Name);
end;

class operator TGpManagedProbe.Initialize(out Dest: TGpManagedProbe);
begin
  Dest.Text := '';
  Dest.Number := 0;
end;

class operator TGpManagedProbe.Finalize(var Dest: TGpManagedProbe);
begin
  Dest.Text := '';
end;

class operator TGpManagedProbe.Assign(var Dest: TGpManagedProbe; const [ref] Src: TGpManagedProbe);
begin
  Dest.Text := Src.Text;
  Dest.Number := Src.Number;
end;

class operator TGpCustomInitProbe.Initialize(out Dest: TGpCustomInitProbe);
begin
  Dest.Text := 'CUSTOM-INIT';
  Dest.Number := 7;
end;

class operator TGpCustomInitProbe.Finalize(var Dest: TGpCustomInitProbe);
begin
  Dest.Text := '';
end;

class operator TGpCustomInitProbe.Assign(var Dest: TGpCustomInitProbe; const [ref] Src: TGpCustomInitProbe);
begin
  Dest.Text := Src.Text;
  Dest.Number := Src.Number;
end;

class constructor TGpProbeClass.Create;
begin
  ClassCounter := 41;
end;

class destructor TGpProbeClass.Destroy;
begin
  ClassCounter := -1;
  Writeln('OK   class destructor at unit finalization');
end;

procedure TGpProbeClass.Run;
begin
end;

constructor TGpCycleProbe.Create;
begin
  inherited Create;
  Inc(InstanceCount);
end;

destructor TGpCycleProbe.Destroy;
begin
  Dec(InstanceCount);
  inherited Destroy;
end;

function TGpCycleProbe.GetOther: IGpCycleProbe;
begin
  Result := FOther;
end;

procedure TGpCycleProbe.SetOther(const AValue: IGpCycleProbe);
begin
  FOther := AValue;
end;

function TGpProbeEnumerator.MoveNext: Boolean;
begin
  Inc(FIndex);
  Result := FIndex <= FMax;
end;

function TGpProbeEnumerator.GetCurrent: Integer;
begin
  Result := FIndex;
end;

function TGpProbeCollection.GetEnumerator: TGpProbeEnumerator;
begin
  Result.FIndex := 0;
  Result.FMax := Max;
end;

var
  ManagedCopyCount: Integer = 0;
  ProbeInstance: TGpProbeClass;
  ProbeResult: TGpResult<string, TGpError>;
  ProbeOption: TGpOption<Integer>;
  Context: TRttiContext;
  RttiType: TRttiType;
  RttiAttr: TCustomAttribute;
  Captured: string = '';
  AsyncRan: Boolean = False;
  Sum: Integer = 0;
  ProbeArray: TArray<string>;
  Managed: TGpManagedProbe;
  ManagedCopy: TGpManagedProbe;
  MultilineSingle: string;
  CP1252: CP1252String;
  CP65001: CP65001String;
  Utf8: UTF8String;
  Raw: RawByteString;
  Uni: UnicodeString;
  Wide: WideString;
  Short: ShortString;
  Ucs4: UCS4String;
  Collection: TGpProbeCollection;

procedure TestUnsafeReferenceProbe;
var
  Holder: TGpUnsafeProbe;
  Strong: IGpCycleProbe;
begin
  Holder := TGpUnsafeProbe.Create;
  try
    Strong := TGpCycleProbe.Create;
    Check(TGpCycleProbe.InstanceCount = 1, '[unsafe] probe created');
    Holder.FUnsafe := Strong;
    Check(TGpCycleProbe.InstanceCount = 1, '[unsafe] assignment');
    Strong := nil;
    Check(TGpCycleProbe.InstanceCount = 0, '[unsafe] does not retain');
    Holder.FUnsafe := nil;
  finally
    Holder.Free;
  end;
end;

procedure TestCycleProbes;
var
  A, B: IGpCycleProbe;
  ObjectA, ObjectB: TGpObjectCycleProbe;
begin
  A := TGpCycleProbe.Create;
  B := TGpCycleProbe.Create;
  A.Other := B;
  B.Other := A;
  Check(TGpCycleProbe.InstanceCount = 2, '[weak] interface cycle created + no retain');
  A := nil;
  Check(TGpCycleProbe.InstanceCount = 1, '[weak] interface cycle release A');
  Check(B.Other = nil, '[weak] interface cycle auto-clears');
  B := nil;
  Check(TGpCycleProbe.InstanceCount = 0, '[weak] interface cycle release B');

  ObjectA := TGpObjectCycleProbe.Create;
  ObjectB := TGpObjectCycleProbe.Create;
  try
    ObjectA.Other := ObjectB;
    ObjectB.Other := ObjectA;
    Check(ObjectA.Other.Other = ObjectA, 'object cycle A');
    Check(ObjectB.Other.Other = ObjectB, 'object cycle B');
    ObjectA.Other := nil;
    ObjectB.Other := nil;
  finally
    ObjectA.Free;
    ObjectB.Free;
  end;
end;

procedure TestExceptionBoundaryProbe;
var
  QueueResult, TaskResult: TGpResult<Integer, TGpError>;
  Escaped: Boolean;
begin
  var QueueProc: TThreadProcedure :=
    procedure
    begin
      QueueResult :=
        TGpTry.Capture<Integer>(
          function: Integer
          begin
            raise EInvalidOperation.Create('queue exception probe');
          end);
    end;
  TThread.Queue(TThread.CurrentThread, QueueProc);

  Escaped := False;
  try
    CheckSynchronize(100);
  except
    Escaped := True;
  end;
  Check(not Escaped, 'TThread.Queue exception does not escape');
  Check(QueueResult.IsError, 'TThread.Queue exception -> TGpResult');
  Check(Pos('queue exception probe', QueueResult.Error.Message) > 0,
    'TThread.Queue exception message');

  var TaskProc: TProc :=
    procedure
    begin
      TaskResult :=
        TGpTry.Capture<Integer>(
          function: Integer
          begin
            raise EInvalidOperation.Create('task exception probe');
          end);
    end;
  var ExceptionTask := TTask.Run(TaskProc);

  Escaped := False;
  try
    ExceptionTask.Wait;
  except
    Escaped := True;
  end;
  Check(not Escaped, 'TTask exception does not escape');
  Check(TaskResult.IsError, 'TTask exception -> TGpResult');
  Check(Pos('task exception probe', TaskResult.Error.Message) > 0,
    'TTask exception message');
end;

procedure AnonymousProbe;
const
  InlineConst = 7;
var
  Callback: TProc;
begin
  var Owner := TGpProbeClass.Create;
  try
    var Local := 'x';
    Callback :=
      procedure
      begin
        Captured := Local + InlineConst.ToString;
      end;
    Callback;
  finally
    Owner.Free;
  end;
end;

function MakeDefaultProbe: TGpDefaultProbe;
begin
  Result := Default(TGpDefaultProbe);
  Result.Text := 'from-func';
  Result.Number := 42;
end;

procedure TestDefaultOperator;
var
  D: TGpDefaultProbe;
  F: TGpDefaultProbe;
  C: TGpCustomInitProbe;
  Copy1: TGpCustomInitProbe;
  HeldObj: TObject;
  HeldIntf: IInterface;
  Captured: string;
begin
  // Custom-operator records are initialized automatically at declaration.
  Check(C.Text = 'CUSTOM-INIT', 'Default: custom-operator record auto-initializes');
  Check(C.Number = 7, 'Default: custom-operator Initialize value');

  // Default zero-fills every field kind.
  D := Default(TGpDefaultProbe);
  Check((D.Text = '') and (D.Number = 0) and (not D.Flag) and
    (System.Length(D.Items) = 0) and (D.Inner.Text = '') and
    (System.Length(D.Inner.Items) = 0) and (D.Obj = nil) and (D.Ptr = nil) and
    (D.Iface = nil) and (not Assigned(D.Method)),
    'Default zero-fills managed + unmanaged + nested fields');

  // Fill everything, then re-Default: the old managed values must be
  // finalized exactly once (the shutdown leak report catches misses).
  D.Text := 'probe';
  SetLength(D.Items, 2);
  D.Items[0] := 'a';
  D.Items[1] := 'b';
  D.Inner.Text := 'inner';
  SetLength(D.Inner.Items, 1);
  D.Inner.Items[0] := 9;
  HeldObj := TObject.Create;
  D.Obj := HeldObj;
  D.Ptr := @Captured;
  HeldIntf := TGpDefaultIntfImpl.Create;
  D.Iface := HeldIntf;
  Captured := 'cap';
  D.Method :=
    procedure
    begin
      if Captured = '' then
        Captured := 'unset';
    end;
  D := Default(TGpDefaultProbe);
  Check((D.Text = '') and (System.Length(D.Items) = 0) and (D.Inner.Text = '') and
    (D.Obj = nil) and (D.Iface = nil) and (not Assigned(D.Method)),
    'Default re-zeroes a fully populated record (old values finalized)');
  HeldIntf := nil;
  HeldObj.Free;

  // Function result built from Default.
  F := MakeDefaultProbe;
  Check((F.Text = 'from-func') and (F.Number = 42) and (not F.Flag) and
    (System.Length(F.Items) = 0) and (F.Iface = nil),
    'Default as function-result initialization');

  // Custom-operator record: plain assignment keeps working. Default()
  // itself is deliberately not exercised here (see the type comment).
  C.Text := 'set';
  C.Number := 99;
  Copy1 := C;
  Check((Copy1.Text = 'set') and (Copy1.Number = 99),
    'Default: custom-operator record plain copy');
end;

begin
  ReportMemoryLeaksOnShutdown := True;
  Writeln('CompilerVersion=', CompilerVersion:0:2);
  Writeln('RTLVersion=', RTLVersion:0:2);
  {$IFDEF WIN64} Writeln('Target=Win64'); {$ENDIF}
  {$IFDEF WIN32} Writeln('Target=Win32'); {$ENDIF}
  {$IFDEF CPUX64} Writeln('CPU=X64'); {$ENDIF}
  {$IFDEF MSWINDOWS} Writeln('OS=Windows'); {$ENDIF}

  Check(GpBaseUnitVersion = 1, 'unit link');
  Check(GpOk = GpStatusOk, 'TGpStatus');
  Check(not GpFailed(GpStatusOk), 'GpFailed');

  var InlineVar := 1;
  Check(InlineVar = 1, 'inline var');

  for var I := 0 to 3 do
    Inc(Sum, I);
  Check(Sum = 6, 'for var integer');

  ProbeArray := TArray<string>.Create('a', 'b', 'c');
  Sum := 0;
  for var S in ProbeArray do
    Inc(Sum, Length(S));
  Check(Sum = 3, 'for var string in TArray');

  Sum := 0;
  for var N in ProbeArray do
    Inc(Sum, 1);
  Check(Sum = 3, 'for-in string array');

  Collection.Max := 4;
  Sum := 0;
  for var N in Collection do
    Inc(Sum, N);
  Check(Sum = 10, 'custom GetEnumerator + for var');

  begin
    const InlineConst = 11;
    Check(InlineConst = 11, 'inline const');
  end;

  Check(string('abc').IsEmpty = False, 'TStringHelper');
  Check(string.Join(',', ProbeArray) = 'a,b,c', 'string.Join');
  Check('42'.ToInteger = 42, 'string.ToInteger');
  Check(ProbeArray[0].Equals('a'), 'string.Equals');
  Check(Length(ProbeArray) = 3, 'TArray length');

  MultilineSingle :=
'''
<html>
  <body>Hi</body>
</html>
''';
  Check(MultilineSingle.Contains('<body>Hi</body>'), 'multiline single quote');

  Utf8 := 'ok';
  Uni := UTF8ToString(Utf8);
  CP1252 := 'x';
  CP65001 := 'y';
  Raw := 'raw';
  Wide := 'wide';
  Short := 's';
  SetLength(Ucs4, 1);
  Ucs4[0] := Ord('a');
  Check(TEncoding.UTF8.GetString(TEncoding.UTF8.GetBytes(Uni)) = Uni, 'TEncoding UTF8');
  Check((Length(CP1252) = 1) and (Length(CP65001) = 1), 'AnsiString(CodePage) syntax');

  Managed.Text := 'a';
  Managed.Number := 3;
  ManagedCopy := Managed;
  Check(ManagedCopy.Text = 'a', 'managed record assign');
  Check(ManagedCopy.Number = 3, 'managed record copy');
  SetLength(ProbeArray, 5);
  Check(Length(ProbeArray) = 5, 'managed array growth');

  ProbeInstance := TGpProbeClass.Create;
  try
    Check(TGpProbeClass.ClassCounter = 41, 'class constructor + class var');
    ProbeInstance.Weak := nil;
    Check(ProbeInstance.Weak = nil, '[weak] interface field');
  finally
    ProbeInstance.Free;
  end;

  TestUnsafeReferenceProbe;
  TestCycleProbes;
  TestExceptionBoundaryProbe;

  AnonymousProbe;
  Check(Captured = 'x7', 'anonymous method + inline var + inline const');

  TestDefaultOperator;

  var QueueProc: TThreadProcedure :=
    procedure
    begin
      AsyncRan := True;
    end;
  TThread.Queue(TThread.CurrentThread, QueueProc);
  CheckSynchronize(100);
  Check(AsyncRan, 'TThread.Queue + CheckSynchronize');

  var TaskProc: TProc :=
    procedure
    begin
      TInterlocked.Increment(Sum);
    end;
  var Task := TTask.Run(TaskProc);
  Task.Wait;
  Check(Sum >= 1, 'TTask + TInterlocked');

  var CriticalSection := TCriticalSection.Create;
  try
    CriticalSection.Acquire;
    CriticalSection.Release;
  finally
    CriticalSection.Free;
  end;

  ProbeResult := TGpResult<string, TGpError>.Ok('ok');
  Check(ProbeResult.IsOk and (ProbeResult.Value = 'ok'), 'TGpResult.Ok');
  ProbeResult := TGpResult<string, TGpError>.Err(TGpError.Create(GpStatusError, 'x'));
  Check(ProbeResult.IsError and (ProbeResult.Error.Code = GpStatusError), 'TGpResult.Err');
  ProbeOption := TGpOption<Integer>.Some(9);
  Check(ProbeOption.IsSome and (ProbeOption.Value = 9), 'TGpOption.Some');
  Check(TGpOption<Integer>.None.IsNone, 'TGpOption.None');
  Check(TGpOption<Integer>.None.ValueOr(3) = 3, 'TGpOption.ValueOr');

  Context := TRttiContext.Create;
  RttiType := Context.GetType(TypeInfo(TGpProbeClass));
  Check(RttiType <> nil, 'TRttiContext');
  RttiAttr := nil;
  for var A in RttiType.GetMethod('Run').GetAttributes do
    if A is TGpProbeAttribute then
      RttiAttr := A;
  Check(RttiAttr <> nil, 'TCustomAttribute');
  Check(TValue.From<Integer>(5).AsInteger = 5, 'TValue');
  Check(GetTypeName(TypeInfo(Integer)) <> '', 'TypInfo');

  Writeln('OK   no Gecko / no XPCOM / no SpiderMonkey syntax requirement');
  Writeln('CompilerFeatures PASS');
end.
