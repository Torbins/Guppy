{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpTest262Tests;

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

{ PLAN 48: test262 conformance harness via R8, report only.
  Runs a bounded subset (whole small directories) of the test262
  tree vendored in the firefox/ checkout against Gp.Js, counts
  pass/fail/skip, and guards the recorded passes in
  expectations/test262.txt against regressions. No conformance
  claim. When the test262 tree is absent the suite reports a
  single skip. Options: the TGpConformance flags plus
  --test262=DIR (tree root holding harness\ and area dirs) and
  --max=N (cap enumerated tests after sorting). }

uses
  Winapi.Windows,
  System.SysUtils,
  System.IOUtils,
  System.Generics.Collections,
  Gp.Base in '..\..\src\Gp.Base\Gp.Base.pas',
  Gp.Unicode in '..\..\src\Gp.Base\Gp.Unicode.pas',
  Gp.Utf8 in '..\..\src\Gp.Base\Gp.Utf8.pas',
  Gp.Utf16 in '..\..\src\Gp.Base\Gp.Utf16.pas',
  Gp.TextEncoding in '..\..\src\Gp.Base\Gp.TextEncoding.pas',
  Gp.Collections in '..\..\src\Gp.Base\Gp.Collections.pas',
  Gp.EventLoop in '..\..\src\Gp.Base\Gp.EventLoop.pas',
  Gp.Js in '..\..\src\Gp.Js\Gp.Js.pas',
  Gp.Js.Value in '..\..\src\Gp.Js\Gp.Js.Value.pas',
  Gp.Js.Parser in '..\..\src\Gp.Js\Gp.Js.Parser.pas',
  Gp.Js.GC in '..\..\src\Gp.Js\Gp.Js.GC.pas',
  Gp.Js.Objects in '..\..\src\Gp.Js\Gp.Js.Objects.pas',
  Gp.Js.Scope in '..\..\src\Gp.Js\Gp.Js.Scope.pas',
  Gp.Js.Realm in '..\..\src\Gp.Js\Gp.Js.Realm.pas',
  Gp.Js.Environment in '..\..\src\Gp.Js\Gp.Js.Environment.pas',
  Gp.Js.Functions in '..\..\src\Gp.Js\Gp.Js.Functions.pas',
  Gp.Js.Promise in '..\..\src\Gp.Js\Gp.Js.Promise.pas',
  Gp.Js.Evaluator in '..\..\src\Gp.Js\Gp.Js.Evaluator.pas',
  Gp.Js.RegExp in '..\..\src\Gp.Js\Gp.Js.RegExp.pas',
  Gp.Js.Builtins in '..\..\src\Gp.Js\Gp.Js.Builtins.pas',
  Gp.Conformance in 'Gp.Conformance.pas',
  Gp.Conformance.Test262 in 'Gp.Conformance.Test262.pas';

const
  Areas: array[0..14] of string = (
    'language\types', 'language\asi', 'language\comments',
    'language\white-space', 'language\line-terminators',
    'language\punctuators', 'language\keywords', 'language\source-text',
    'language\global-code', 'language\statementList',
    'language\directive-prologue', 'built-ins\Boolean',
    'built-ins\Error', 'built-ins\JSON', 'built-ins\Map');

function FindTest262Root(const AOverride: string): string;

  function IsRoot(const D: string): Boolean;
  begin
    Result := (D <> '') and
      TDirectory.Exists(TPath.Combine(D, 'harness')) and
      TDirectory.Exists(TPath.Combine(D, 'language'));
  end;

  function SearchUp(const AStart: string): string;
  var
    D, Candidate: string;
  begin
    Result := '';
    D := ExcludeTrailingPathDelimiter(AStart);
    while D <> '' do
    begin
      Candidate := TPath.Combine(TPath.Combine(TPath.Combine(D,
        'firefox'), 'js\src\tests'), 'test262');
      if IsRoot(Candidate) then
        Exit(Candidate);
      Candidate := TPath.Combine(TPath.Combine(D, 'data'), 'test262');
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
end;

var
  Opts: TGpConfOptions;
  Conf: TGpConformance;
  Runner: TGpTest262Runner;
  Root, FileName, Area, BaseName, RelKey, Description, Detail: string;
  Files: TArray<string>;
  AllFiles: TList<string>;
  F: string;
  Status: TGpConfStatus;
  MaxN: Integer;
  Echo: Boolean;
  AreaFilter: string;
  I: Integer;

begin
  ReportMemoryLeaksOnShutdown := True;
  Opts := TGpConfOptions.FromCommandLine;
  Root := '';
  MaxN := 0;
  Echo := False;
  AreaFilter := '';
  for I := 1 to ParamCount do
  begin
    var A := ParamStr(I);
    if A.StartsWith('--test262=') then
      Root := A.Substring(Length('--test262='));
    if A.StartsWith('--max=') then
      MaxN := StrToIntDef(A.Substring(Length('--max=')), 0);
    if A = '--echo' then
      Echo := True;
    if A.StartsWith('--area=') then
      AreaFilter := A.Substring(Length('--area='));
  end;
  Root := FindTest262Root(Root);
  Conf := TGpConformance.Create('GpTest262Tests', 'test262.txt', Opts);
  try
    if Root = '' then
    begin
      Conf.AddResult('test262#absent',
        'test262 tree not found (firefox/js/src/tests/test262)',
        gpConfSkip, 'pass --test262=DIR to point at a test262 checkout');
      ExitCode := Conf.Finish;
      Exit;
    end;
    Runner := TGpTest262Runner.Create(Root);
    try
      AllFiles := TList<string>.Create;
      try
        for Area in Areas do
        begin
          if (AreaFilter <> '') and not Area.StartsWith(AreaFilter) then
            Continue;
          var AreaDir := TPath.Combine(Root, Area);
          if not TDirectory.Exists(AreaDir) then
            Continue;
          Files := TDirectory.GetFiles(AreaDir, '*.js',
            TSearchOption.soAllDirectories);
          TArray.Sort<string>(Files);
          for F in Files do
          begin
            BaseName := TPath.GetFileName(F);
            if (BaseName = 'browser.js') or (BaseName = 'shell.js') then
              Continue;
            AllFiles.Add(F);
          end;
        end;
        if MaxN > 0 then
        begin
          while AllFiles.Count > MaxN do
            AllFiles.Delete(AllFiles.Count - 1);
        end;
        for F in AllFiles do
        begin
          FileName := F;
          RelKey := ExtractRelativePath(Root + '\', FileName);
          var T0 := GetTickCount64;
          Status := Runner.RunFile(FileName, Description, Detail);
          if Echo then
            Writeln(RelKey, #9, GetTickCount64 - T0, 'ms');
          Conf.AddResult(RelKey, Description, Status, Detail);
        end;
      finally
        AllFiles.Free;
      end;
    finally
      Runner.Free;
    end;
    ExitCode := Conf.Finish;
  finally
    Conf.Free;
  end;
end.
