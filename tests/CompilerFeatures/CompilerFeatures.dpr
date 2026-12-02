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

  AnonymousProbe;
  Check(Captured = 'x7', 'anonymous method + inline var + inline const');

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
