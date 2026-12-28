{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

unit Gp.Conformance;

// Test-support harness for data-driven conformance runs (PLAN R8).
// Not engine code. A suite records one result per data case; the run is
// compared with an expectations file listing the keys that are expected to
// pass. Exit code 1 only on regressions (expected pass -> not pass).
// No conformance claim is made: the report states counts only.
//
// Command line (all optional):
//   --update        rewrite the expectations file from this run's passes
//   --verbose       print every non-passing case
//   --report=FILE   write a JSON report
//   --root=DIR      tests/WebPlatform directory (default: auto-detect)

{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}

interface

uses
  System.SysUtils, System.Classes, System.Generics.Collections;

type
  TGpConfStatus = (gpConfPass, gpConfFail, gpConfSkip);

  TGpConfResult = record
    Key: string;
    Description: string;
    Status: TGpConfStatus;
    Detail: string;
  end;

  TGpConfComparison = record
    Regressions: TArray<string>; // expected pass, now fail/skip/missing
    NewPasses: TArray<string>;   // pass, not in expectations
  end;

  TGpConfOptions = record
    Update: Boolean;
    Partial: Boolean;
    Verbose: Boolean;
    ReportFile: string;
    Root: string;
    class function FromCommandLine: TGpConfOptions; static;
  end;

  TGpConformance = class
  private
    FSuite: string;
    FExpectationsFile: string;
    FOptions: TGpConfOptions;
    FResults: TList<TGpConfResult>;
    FKeys: TDictionary<string, Integer>;
    function Count(AStatus: TGpConfStatus): Integer;
    procedure WriteReport(const AFile: string);
  public
    // AExpectationsName: file name inside <root>\expectations
    constructor Create(const ASuite, AExpectationsName: string; const AOptions: TGpConfOptions);
    destructor Destroy; override;
    // duplicate keys are a harness error: reported as a failed result
    procedure AddResult(const AKey, ADescription: string; AStatus: TGpConfStatus; const ADetail: string = '');
    // prints summary, compares, optionally updates/reports; returns exit code
    function Finish: Integer;
    property Results: TList<TGpConfResult> read FResults;

    // <root> = directory holding data\ and expectations\ (tests\WebPlatform)
    class function FindRoot(const AOverride: string = ''): string; static;
    class function LoadExpectations(const AFile: string): TArray<string>; static;
    class procedure SaveExpectations(const AFile: string; const AResults: TArray<TGpConfResult>); static;
    class function Compare(const AExpected: TArray<string>; const AResults: TArray<TGpConfResult>): TGpConfComparison; static;
    // printable single-line form: \\ \t \n \r and non-ASCII/control as \uXXXX
    class function Escape(const S: string): string; static;
    class function ReadUtf8File(const AFile: string): string; static;
  end;

implementation

uses
  System.IOUtils, System.JSON;

const
  StatusNames: array[TGpConfStatus] of string = ('pass', 'fail', 'skip');

{ TGpConfOptions }

class function TGpConfOptions.FromCommandLine: TGpConfOptions;
var
  I: Integer;
  A: string;
begin
  Result := Default(TGpConfOptions);
  for I := 1 to ParamCount do
  begin
    A := ParamStr(I);
    if A = '--update' then
      Result.Update := True
    else if A = '--verbose' then
      Result.Verbose := True
    else if A.StartsWith('--report=') then
      Result.ReportFile := A.Substring(Length('--report='))
    else if A.StartsWith('--root=') then
      Result.Root := A.Substring(Length('--root='));
  end;
end;

{ TGpConformance }

constructor TGpConformance.Create(const ASuite, AExpectationsName: string; const AOptions: TGpConfOptions);
begin
  inherited Create;
  FSuite := ASuite;
  FOptions := AOptions;
  FResults := TList<TGpConfResult>.Create;
  FKeys := TDictionary<string, Integer>.Create;
  FExpectationsFile := TPath.Combine(TPath.Combine(FindRoot(AOptions.Root), 'expectations'), AExpectationsName);
end;

destructor TGpConformance.Destroy;
begin
  FKeys.Free;
  FResults.Free;
  inherited Destroy;
end;

procedure TGpConformance.AddResult(const AKey, ADescription: string; AStatus: TGpConfStatus; const ADetail: string);
var
  R: TGpConfResult;
begin
  R.Key := AKey;
  R.Description := ADescription;
  R.Status := AStatus;
  R.Detail := ADetail;
  if FKeys.ContainsKey(AKey) then
  begin
    R.Key := AKey + '#dup' + IntToStr(FResults.Count);
    R.Status := gpConfFail;
    R.Detail := 'harness: duplicate key ' + AKey;
  end;
  FKeys.Add(R.Key, FResults.Count);
  FResults.Add(R);
end;

function TGpConformance.Count(AStatus: TGpConfStatus): Integer;
begin
  Result := 0;
  for var R in FResults do
    if R.Status = AStatus then
      Inc(Result);
end;

class function TGpConformance.Escape(const S: string): string;
var
  SB: TStringBuilder;
begin
  SB := TStringBuilder.Create;
  try
    for var C in S do
      case C of
        '\': SB.Append('\\');
        #9: SB.Append('\t');
        #10: SB.Append('\n');
        #13: SB.Append('\r');
        #32..'[', ']'..#126: SB.Append(C);
      else
        SB.Append('\u').Append(IntToHex(Ord(C), 4));
      end;
    Result := SB.ToString;
  finally
    SB.Free;
  end;
end;

class function TGpConformance.ReadUtf8File(const AFile: string): string;
var
  Bytes: TBytes;
  Skip: Integer;
begin
  Bytes := TFile.ReadAllBytes(AFile);
  Skip := 0;
  if (Length(Bytes) >= 3) and (Bytes[0] = $EF) and (Bytes[1] = $BB) and (Bytes[2] = $BF) then
    Skip := 3;
  // invalid sequences become U+FFFD (TEncoding.UTF8 replacement behaviour); CR kept as-is
  Result := TEncoding.UTF8.GetString(Bytes, Skip, Length(Bytes) - Skip);
end;

class function TGpConformance.FindRoot(const AOverride: string): string;

  function IsRoot(const D: string): Boolean;
  begin
    Result := (D <> '') and TDirectory.Exists(TPath.Combine(D, 'data')) and
      TDirectory.Exists(TPath.Combine(D, 'expectations'));
  end;

  function SearchUp(const AStart: string): string;
  var
    D, Candidate: string;
  begin
    Result := '';
    D := ExcludeTrailingPathDelimiter(AStart);
    while D <> '' do
    begin
      if IsRoot(D) then
        Exit(D);
      Candidate := TPath.Combine(TPath.Combine(D, 'tests'), 'WebPlatform');
      if IsRoot(Candidate) then
        Exit(Candidate);
      if TPath.GetDirectoryName(D) = D then
        Break;
      D := TPath.GetDirectoryName(D);
    end;
  end;

begin
  if AOverride <> '' then
    Exit(ExcludeTrailingPathDelimiter(AOverride));
  Result := SearchUp(GetCurrentDir);
  if Result = '' then
    Result := SearchUp(ExtractFilePath(ParamStr(0)));
  if Result = '' then
    Result := GetCurrentDir; // data loading fails later with a clear message
end;

class function TGpConformance.LoadExpectations(const AFile: string): TArray<string>;
var
  L: TList<string>;
begin
  Result := nil;
  if not TFile.Exists(AFile) then
    Exit;
  L := TList<string>.Create;
  try
    for var Line in ReadUtf8File(AFile).Split([#10]) do
    begin
      var S := Line.TrimRight([#13]);
      if (S = '') or S.StartsWith('#') then
        Continue;
      var Tab := S.IndexOf(#9);
      if Tab >= 0 then
        S := S.Substring(0, Tab);
      L.Add(S);
    end;
    Result := L.ToArray;
  finally
    L.Free;
  end;
end;

procedure WriteUtf8NoBom(const AFile, AText: string);
var
  Enc: TEncoding;
begin
  Enc := TUTF8Encoding.Create(False); // TFile.WriteAllText does not take ownership
  try
    TFile.WriteAllText(AFile, AText, Enc);
  finally
    Enc.Free;
  end;
end;

class procedure TGpConformance.SaveExpectations(const AFile: string; const AResults: TArray<TGpConfResult>);
var
  SB: TStringBuilder;
begin
  SB := TStringBuilder.Create;
  try
    SB.Append('# Keys of cases GeckoPas is expected to pass (generated with --update).'#10);
    SB.Append('# Format: <key><TAB><escaped description>. Only the key is compared.'#10);
    for var R in AResults do
      if R.Status = gpConfPass then
        SB.Append(R.Key).Append(#9).Append(Escape(R.Description)).Append(#10);
    ForceDirectories(ExtractFileDir(AFile));
    WriteUtf8NoBom(AFile, SB.ToString);
  finally
    SB.Free;
  end;
end;

class function TGpConformance.Compare(const AExpected: TArray<string>; const AResults: TArray<TGpConfResult>): TGpConfComparison;
var
  Status: TDictionary<string, TGpConfStatus>;
  Expected: TDictionary<string, Boolean>;
  Reg, NewP: TList<string>;
  St: TGpConfStatus;
begin
  Status := TDictionary<string, TGpConfStatus>.Create;
  Expected := TDictionary<string, Boolean>.Create;
  Reg := TList<string>.Create;
  NewP := TList<string>.Create;
  try
    for var R in AResults do
      Status.AddOrSetValue(R.Key, R.Status);
    for var K in AExpected do
    begin
      Expected.AddOrSetValue(K, True);
      if not (Status.TryGetValue(K, St) and (St = gpConfPass)) then
        Reg.Add(K);
    end;
    for var R in AResults do
      if (R.Status = gpConfPass) and not Expected.ContainsKey(R.Key) then
        NewP.Add(R.Key);
    Result.Regressions := Reg.ToArray;
    Result.NewPasses := NewP.ToArray;
  finally
    NewP.Free;
    Reg.Free;
    Expected.Free;
    Status.Free;
  end;
end;

procedure TGpConformance.WriteReport(const AFile: string);
var
  Root, Item: TJSONObject;
  Arr: TJSONArray;
begin
  Root := TJSONObject.Create;
  try
    Root.AddPair('suite', FSuite);
    Root.AddPair('pass', TJSONNumber.Create(Count(gpConfPass)));
    Root.AddPair('fail', TJSONNumber.Create(Count(gpConfFail)));
    Root.AddPair('skip', TJSONNumber.Create(Count(gpConfSkip)));
    Arr := TJSONArray.Create;
    Root.AddPair('results', Arr);
    for var R in FResults do
    begin
      Item := TJSONObject.Create;
      Item.AddPair('key', R.Key);
      Item.AddPair('status', StatusNames[R.Status]);
      if R.Detail <> '' then
        Item.AddPair('detail', R.Detail);
      Arr.AddElement(Item);
    end;
    WriteUtf8NoBom(AFile, Root.ToJSON);
  finally
    Root.Free;
  end;
end;

function TGpConformance.Finish: Integer;
var
  Cmp: TGpConfComparison;
  Expected: TArray<string>;
  Total: Integer;
begin
  Result := 0;
  Expected := LoadExpectations(FExpectationsFile);
  if FOptions.Partial then
  begin
    var Selected := 0;
    for var Key in Expected do
      if FKeys.ContainsKey(Key) then
      begin
        Expected[Selected] := Key;
        Inc(Selected);
      end;
    SetLength(Expected, Selected);
  end;
  Cmp := Compare(Expected, FResults.ToArray);
  Total := FResults.Count;

  if FOptions.Verbose then
    for var R in FResults do
      if R.Status <> gpConfPass then
        // never starts with "FAIL": tools/run-tests.ps1 treats such lines as test failures
        Writeln('  [', StatusNames[R.Status], '] ', R.Key, '  ', Escape(R.Description),
          '  -- ', Escape(R.Detail));

  for var K in Cmp.Regressions do
  begin
    var Detail := '(missing from run)';
    var Idx: Integer;
    if FKeys.TryGetValue(K, Idx) then
      Detail := StatusNames[FResults[Idx].Status] + ': ' + Escape(FResults[Idx].Detail);
    Writeln('REGRESSION ', K, '  ', Detail);
  end;

  Writeln(Format('%s: pass %d / fail %d / skip %d (total %d); expected passes %d; regressions %d; new passes %d',
    [FSuite, Count(gpConfPass), Count(gpConfFail), Count(gpConfSkip), Total, Length(Expected),
     Length(Cmp.Regressions), Length(Cmp.NewPasses)]));
  if (Length(Cmp.NewPasses) > 0) and not FOptions.Update then
    Writeln('  note: ', Length(Cmp.NewPasses), ' new passes not in ', ExtractFileName(FExpectationsFile),
      '; rerun with --update to record them');

  if FOptions.ReportFile <> '' then
    WriteReport(FOptions.ReportFile);

  if FOptions.Update then
  begin
    SaveExpectations(FExpectationsFile, FResults.ToArray);
    Writeln('  expectations updated: ', FExpectationsFile);
  end
  else if Length(Cmp.Regressions) > 0 then
    Result := 1;

  if Result = 0 then
    Writeln(FSuite, ' PASS (no regressions; not a conformance claim)')
  else
    Writeln(FSuite, ' REGRESSED');
end;

end.
