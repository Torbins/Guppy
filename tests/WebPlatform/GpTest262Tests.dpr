{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpTest262Tests;

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}
{$MINSTACKSIZE 67108864}
{$MAXSTACKSIZE 67108864}

{ PLAN 48: test262 conformance harness via R8, report only.
  By default runs a bounded subset (whole small directories) of
  the test262 tree vendored in the firefox/ checkout against
  Gp.Js, counts pass/fail/skip, and guards the recorded passes
  in expectations/test262.txt against regressions. --all (alias
  --full) enumerates the whole runtime tree instead (every area
  directory, excluding harness\ and the browser.js/shell.js
  wrappers and module fixtures) and guards the separate expectations/test262-all.txt
  (recorded only by a complete --all --update run); the full set
  is never run by default and takes minutes to far longer. No
  conformance claim. When the test262 tree is absent the suite
  reports a single skip. Options: the TGpConformance flags plus
  --test262=DIR (tree root holding harness\ and area dirs),
  --area=PREFIX (restrict to relative paths with that prefix),
  --max=N (cap enumerated tests after sorting) and
  --timeout-ms=N (per-test cooperative deadline, default 10000;
  0 disables; expiry fails the test instead of hanging the run.
  Parser/native stalls that never re-enter the evaluator are not
  covered), and --wall-timeout-ms=N (hard per-file timeout, 0 disables;
  enabled by default for --all). }

uses
  Winapi.Windows,
  System.SysUtils,
  System.AnsiStrings,
  System.IOUtils,
  System.Math,
  System.Generics.Collections,
  Gp.Base in '..\..\src\Gp.Base\Gp.Base.pas',
  Gp.Unicode in '..\..\src\Gp.Base\Gp.Unicode.pas',
  Gp.UnicodeTables in '..\..\src\Gp.Base\Gp.UnicodeTables.pas',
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
  Gp.Js.Modules in '..\..\src\Gp.Js\Gp.Js.Modules.pas',
  Gp.Js.RegExp in '..\..\src\Gp.Js\Gp.Js.RegExp.pas',
  Gp.Js.Builtins in '..\..\src\Gp.Js\Gp.Js.Builtins.pas',
  Gp.Conformance in 'Gp.Conformance.pas',
  Gp.Conformance.Test262 in 'Gp.Conformance.Test262.pas';

const
  Areas: array[0..56] of string = (
    'language\types', 'language\asi', 'language\comments',
    'language\white-space', 'language\line-terminators',
    'language\punctuators', 'language\keywords', 'language\source-text',
    'language\global-code', 'language\statementList',
    'language\directive-prologue', 'built-ins\Boolean',
    'built-ins\Error', 'built-ins\Iterator', 'built-ins\JSON', 'built-ins\Map',
    'built-ins\MapIteratorPrototype', 'built-ins\NativeErrors',
    'built-ins\Object\is', 'built-ins\Set', 'built-ins\SetIteratorPrototype',
    'built-ins\WeakMap', 'built-ins\WeakSet', 'built-ins\Reflect',
    'built-ins\Proxy', 'language\expressions\new.target',
    'language\literals\numeric\numeric-separators',
    'language\literals\bigint\numeric-separators',
    'language\statements\with', 'built-ins\Object\groupBy', 'built-ins\RegExp\escape',
    'built-ins\RegExp\match-indices', 'built-ins\RegExp\dotall',
    'built-ins\RegExp\prototype\dotAll', 'built-ins\RegExp\prototype\hasIndices',
    'built-ins\RegExp\lookBehind', 'built-ins\RegExp\prototype\flags', 'built-ins\RegExp\regexp-modifiers',
    'built-ins\RegExp\unicodeSets', 'built-ins\RegExp\prototype\unicodeSets',
    'built-ins\RegExp\named-groups',
    'language\expressions\assignment\dstr', 'language\expressions\arrow-function\dstr',
    'language\statements\let\dstr', 'language\statements\const\dstr',
    'language\module-code', 'language\expressions\dynamic-import',
    'language\expressions\import.meta', 'language\statements\for-await-of',
    'language\statements\async-generator', 'language\expressions\async-generator',
    'built-ins\AsyncFunction', 'built-ins\AsyncGeneratorFunction',
    'built-ins\AsyncGeneratorPrototype', 'built-ins\AsyncIteratorPrototype',
    'built-ins\AsyncFromSyncIteratorPrototype', 'built-ins\Promise\withResolvers');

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

procedure AbortStalledTest(Context: Pointer; TimerFired: Boolean); stdcall;
var
  Written: DWORD;
  MessageText: PAnsiChar;
begin
  MessageText := PAnsiChar(Context);
  WriteFile(GetStdHandle(STD_ERROR_HANDLE), MessageText^,
    System.AnsiStrings.StrLen(MessageText), Written, nil);
  // The evaluator may be blocked inside native code. Unwinding it from
  // this callback would be unsafe, so fail the entire run.
  TerminateProcess(GetCurrentProcess, 124);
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
  TimeoutMs: Integer;
  WallTimeoutMs: Integer;
  WallTimer: THandle;
  WallMessage: UTF8String;
  Echo: Boolean;
  FullAll: Boolean;
  ExpectationsName: string;
  AreaFilter: string;
  I: Integer;

begin
  ReportMemoryLeaksOnShutdown := True;
  Opts := TGpConfOptions.FromCommandLine;
  Root := '';
  MaxN := 0;
  TimeoutMs := 10000;
  WallTimeoutMs := -1;
  Echo := False;
  FullAll := False;
  AreaFilter := '';
  for I := 1 to ParamCount do
  begin
    var A := ParamStr(I);
    if A.StartsWith('--test262=') then
      Root := A.Substring(Length('--test262='));
    if A.StartsWith('--max=') then
      MaxN := StrToIntDef(A.Substring(Length('--max=')), 0);
    if A.StartsWith('--timeout-ms=') then
      TimeoutMs := StrToIntDef(A.Substring(Length('--timeout-ms=')), 10000);
    if A.StartsWith('--wall-timeout-ms=') then
      WallTimeoutMs := StrToIntDef(A.Substring(Length('--wall-timeout-ms=')), -1);
    if A = '--echo' then
      Echo := True;
    if A.StartsWith('--area=') then
      AreaFilter := A.Substring(Length('--area='));
    if (A = '--all') or (A = '--full') then
      FullAll := True;
  end;
  AreaFilter := AreaFilter.Replace('/', '\');
  if (WallTimeoutMs < 0) and FullAll then
    WallTimeoutMs := Integer(Min(Int64(High(Integer)),
      Max(Int64(120000), Int64(TimeoutMs) + 30000)));
  Root := FindTest262Root(Root);
  ExpectationsName := 'test262.txt';
  if FullAll then
    ExpectationsName := 'test262-all.txt';
  Opts.Partial := (AreaFilter <> '') or (MaxN > 0);
  if Opts.Update and Opts.Partial then
  begin
    Writeln('note: --update ignored for a partial run (--area=/--max=)');
    Opts.Update := False;
  end;
  Conf := TGpConformance.Create('GpTest262Tests', ExpectationsName, Opts);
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
    Runner.TimeoutMs := TimeoutMs;
    try
      AllFiles := TList<string>.Create;
      try
        if FullAll then
        begin
          Files := TDirectory.GetFiles(Root, '*.js',
            TSearchOption.soAllDirectories);
          TArray.Sort<string>(Files);
          for F in Files do
          begin
            var Rel := ExtractRelativePath(Root + '\', F);
            if Rel.StartsWith('harness\') then
              Continue;
            if (AreaFilter <> '') and not Rel.StartsWith(AreaFilter) then
              Continue;
            BaseName := TPath.GetFileName(F);
            if (BaseName = 'browser.js') or (BaseName = 'shell.js') or
              BaseName.EndsWith('_FIXTURE.js', True) then
              Continue;
            AllFiles.Add(F);
          end;
        end
        else
          for Area in Areas do
          begin
            if (AreaFilter <> '') and not Area.StartsWith(AreaFilter) and
              not AreaFilter.StartsWith(Area + '\') then
              Continue;
            var AreaDir := TPath.Combine(Root, Area);
            if not TDirectory.Exists(AreaDir) then
              Continue;
            Files := TDirectory.GetFiles(AreaDir, '*.js',
              TSearchOption.soAllDirectories);
            TArray.Sort<string>(Files);
            for F in Files do
            begin
              if (AreaFilter <> '') and
                not ExtractRelativePath(Root + '\', F).StartsWith(AreaFilter) then
                Continue;
              BaseName := TPath.GetFileName(F);
              if (BaseName = 'browser.js') or (BaseName = 'shell.js') or
                BaseName.EndsWith('_FIXTURE.js', True) then
                Continue;
              AllFiles.Add(F);
            end;
          end;
        if FullAll then
        begin
          Writeln('GpTest262Tests: enumerated ', AllFiles.Count,
            ' test262 files (--all; before --max cap)');
          Flush(Output);
        end;
        if TimeoutMs > 0 then
          Writeln('GpTest262Tests: per-test timeout ', TimeoutMs, ' ms')
        else
          Writeln('GpTest262Tests: per-test timeout disabled');
        if WallTimeoutMs > 0 then
          Writeln('GpTest262Tests: hard wall timeout ', WallTimeoutMs, ' ms per file');
        Flush(Output);
        if MaxN > 0 then
        begin
          while AllFiles.Count > MaxN do
            AllFiles.Delete(AllFiles.Count - 1);
        end;
        for F in AllFiles do
        begin
          FileName := F;
          RelKey := ExtractRelativePath(Root + '\', FileName);
          if Echo then
          begin
            Writeln('running ', RelKey);
            Flush(Output);
          end;
          var T0 := GetTickCount64;
          if WallTimeoutMs > 0 then
          begin
            WallMessage := UTF8String(Format(
              'GpTest262Tests: hard wall timeout after %d ms in %s',
              [WallTimeoutMs, RelKey]) + sLineBreak);
            if not CreateTimerQueueTimer(WallTimer, 0, AbortStalledTest,
              PAnsiChar(WallMessage), DWORD(WallTimeoutMs), 0,
              WT_EXECUTEONLYONCE) then
              RaiseLastOSError;
            try
              Status := Runner.RunFile(FileName, Description, Detail);
            finally
              if not DeleteTimerQueueTimer(0, WallTimer, INVALID_HANDLE_VALUE) then
                RaiseLastOSError;
            end;
          end
          else
            Status := Runner.RunFile(FileName, Description, Detail);
          if Echo then
          begin
            Writeln(RelKey, #9, GetTickCount64 - T0, 'ms');
            Flush(Output);
          end;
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
