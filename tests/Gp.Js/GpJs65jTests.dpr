{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpJs65jTests;

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

{ PLAN 65.j: hashbang grammar in scripts, eval and Function source;
  generated harness includes and async completion verdicts. }

uses
  System.SysUtils,
  System.IOUtils,
  Gp.Base in '..\..\src\Gp.Base\Gp.Base.pas',
  Gp.Unicode in '..\..\src\Gp.Base\Gp.Unicode.pas',
  Gp.UnicodeTables in '..\..\src\Gp.Base\Gp.UnicodeTables.pas',
  Gp.Js in '..\..\src\Gp.Js\Gp.Js.pas',
  Gp.Js.Value in '..\..\src\Gp.Js\Gp.Js.Value.pas',
  Gp.Js.Parser in '..\..\src\Gp.Js\Gp.Js.Parser.pas',
  Gp.Collections in '..\..\src\Gp.Base\Gp.Collections.pas',
  Gp.Js.GC in '..\..\src\Gp.Js\Gp.Js.GC.pas',
  Gp.Js.Objects in '..\..\src\Gp.Js\Gp.Js.Objects.pas',
  Gp.Js.Scope in '..\..\src\Gp.Js\Gp.Js.Scope.pas',
  Gp.Js.Realm in '..\..\src\Gp.Js\Gp.Js.Realm.pas',
  Gp.EventLoop in '..\..\src\Gp.Base\Gp.EventLoop.pas',
  Gp.Js.Promise in '..\..\src\Gp.Js\Gp.Js.Promise.pas',
  Gp.Js.Environment in '..\..\src\Gp.Js\Gp.Js.Environment.pas',
  Gp.Js.Functions in '..\..\src\Gp.Js\Gp.Js.Functions.pas',
  Gp.Js.RegExp in '..\..\src\Gp.Js\Gp.Js.RegExp.pas',
  Gp.Js.Evaluator in '..\..\src\Gp.Js\Gp.Js.Evaluator.pas',
  Gp.Js.Modules in '..\..\src\Gp.Js\Gp.Js.Modules.pas',
  Gp.Js.Builtins in '..\..\src\Gp.Js\Gp.Js.Builtins.pas',
  Gp.Conformance in '..\WebPlatform\Gp.Conformance.pas',
  Gp.Conformance.Test262 in '..\WebPlatform\Gp.Conformance.Test262.pas';

var
  Realm: TGpJsRealm;
  Env: IGpJsEnvironment;

function ExecOk(const Source: string): TGpJsValue;
var
  R: TGpJsEvalResult;
begin
  R := TGpJsEvaluator.ExecSource(Source, Env);
  if not R.IsOk then
  begin
    Writeln('FAIL exec ', Source, ': ', R.Error.Message);
    Halt(1);
  end;
  Result := R.Value;
end;

procedure CheckExecBool(const Source: string; const Expected: Boolean;
  const Name: string);
var
  Res: TGpJsValue;
begin
  Res := ExecOk(Source);
  if (Res.Kind <> gpJsValueBoolean) or (Res.BooleanValue <> Expected) then
  begin
    Writeln('FAIL ', Name, ': got ', Res.ToJsString);
    Halt(1);
  end;
end;

procedure CheckExecErr(const Source: string; const Name: string);
var
  R: TGpJsEvalResult;
begin
  R := TGpJsEvaluator.ExecSource(Source, Env);
  if R.IsOk then
  begin
    Writeln('FAIL ', Name, ': expected an error, got ', R.Value.ToJsString);
    Halt(1);
  end;
end;

procedure CheckRunner;
const
  AsyncMeta = '/*---' + #10 + 'flags: [async]' + #10 + '---*/' + #10;
var
  Root, CasePath, Detail, Description: string;
  Runner: TGpTest262Runner;

  procedure CheckCase(const Source: string; Expected: TGpConfStatus;
    const ExpectedDetail: string = '');
  begin
    TFile.WriteAllText(CasePath, Source, TEncoding.UTF8);
    var Actual := Runner.RunFile(CasePath, Description, Detail);
    if (Actual <> Expected) or
      ((ExpectedDetail <> '') and not Detail.Contains(ExpectedDetail)) then
      raise Exception.CreateFmt('Runner result %d: %s (%s)',
        [Ord(Actual), Detail, Source]);
  end;

begin
  Root := TPath.Combine(TPath.GetTempPath, TPath.GetRandomFileName);
  TDirectory.CreateDirectory(Root);
  try
    CasePath := TPath.Combine(Root, 'case.js');
    TFile.WriteAllText(TPath.Combine(Root, 'shell.js'),
      '// GENERATED, DO NOT EDIT' + #13#10 +
      '// file: helper.js' + #13#10 + 'function marker() { return 42; }' + #13#10 +
      '// file: non262-helper.js' + #13#10 + 'function smMarker() { return 7; }' + #13#10 +
      '// file: unrelated.js' + #13#10 + 'throw "unrelated helper";',
      TEncoding.UTF8);
    Runner := TGpTest262Runner.Create(Root);
    try
      Runner.TimeoutMs := 1000;
      CheckCase('/*---' + #10 + 'includes: [helper.js]' + #10 + '---*/' + #10 +
        'assert.sameValue(marker(), 42);', gpConfPass);
      CheckCase('/*---' + #10 + 'includes: [sm/non262-helper.js]' + #10 + '---*/' +
        #10 + 'assert.sameValue(smMarker(), 7);', gpConfPass);
      CheckCase('/*---' + #10 + 'includes: [absent.js]' + #10 + '---*/',
        gpConfSkip, 'harness include unavailable: absent.js');
      CheckCase(AsyncMeta + 'Promise.resolve().then(function() { $DONE(); });',
        gpConfPass);
      CheckCase(AsyncMeta + 'setTimeout(function() { $DONE(); }, 20);', gpConfPass);
      CheckCase(AsyncMeta + 'Promise.reject("boom").then(undefined, $DONE);',
        gpConfFail, 'async $DONE reported: boom');
      CheckCase(AsyncMeta + '$DONE(null);', gpConfFail, 'async $DONE reported: null');
      CheckCase(AsyncMeta + 'Promise.resolve();', gpConfFail, 'async $DONE was never called');
      CheckCase('#!note' + #13#10 + '/*---' + #10 + 'flags: [onlyStrict]' + #10 +
        '---*/' + #10 + 'assert.sameValue((function() { return this; })(), undefined);',
        gpConfPass);
    finally
      Runner.Free;
    end;
  finally
    TDirectory.Delete(Root, True);
  end;
end;

begin
  ReportMemoryLeaksOnShutdown := True;
  Realm := TGpJsRealm.Create;
  Env := TGpJsEnvironment.Create(Realm);

  // ---- Hashbang at the start of a script is a comment ----
  CheckExecBool('#!/usr/bin/env node' + #10 + '41 === 41',
    True, 'hashbang line is skipped');
  CheckExecBool('#! comment' + #13 + '42 === 42',
    True, 'hashbang ends at carriage return');
  CheckExecBool('#! comment' + #$2028 + '43 === 43',
    True, 'hashbang ends at line separator');
  if not TGpJsParser.ParseModule('#! module' + #$2029 + 'export {};').IsOk then
  begin
    Writeln('FAIL module hashbang before paragraph separator');
    Halt(1);
  end;
  CheckExecBool('#!' + #10 + 'true',
    True, 'empty hashbang');
  if ExecOk('#!only a comment, no terminator').Kind <> gpJsValueUndefined then
  begin
    Writeln('FAIL hashbang without terminator runs to end of source');
    Halt(1);
  end;

  // ---- Hashbang does not start a directive prologue ----
  // (Undeclared assignment is the strict/sloppy discriminator here;
  // the upstream test uses `with`, which the parser does not yet
  // implement -- see docs/TEST262-SKIPS.md.)
  CheckExecBool('#!"use strict"' + #10 + 'hashbangProbe65j = 1; hashbangProbe65j === 1',
    True, 'hashbang text is not a use-strict directive (sloppy assignment works)');
  CheckExecErr('#!note' + #10 + '"use strict"; hashbangProbe65j2 = 1;',
    'a real directive after the hashbang still enables strict mode');

  // ---- Hashbang anywhere else is a SyntaxError ----
  CheckExecErr(' #!not at start' + #10 + '1',
    'hashbang preceded by whitespace is rejected');
  CheckExecErr(#10 + '#!not at start' + #10 + '1',
    'hashbang preceded by a line terminator is rejected');
  CheckExecErr('// line comment' + #10 + '#!not at start' + #10 + '1',
    'hashbang preceded by a comment is rejected');
  CheckExecErr('#!first' + #10 + '#!second' + #10 + '1',
    'a second hashbang is rejected');
  CheckExecErr('1; #!mid-line' + #10,
    'hashbang after a statement is rejected');

  // ---- Script eval contexts allow it; Function bodies do not ----
  CheckExecBool('eval(''#!'' + String.fromCharCode(10) + ''41'') === 41',
    True, 'direct eval allows a leading hashbang');
  CheckExecBool('(0, eval)(''#!'' + String.fromCharCode(10) + ''42'') === 42',
    True, 'indirect eval allows a leading hashbang');
  CheckExecBool(
    'var threw65j = false;' +
    ' try { Function(''#!\n'', ''return 1''); }' +
    ' catch (e65j) { threw65j = e65j instanceof SyntaxError; }' +
    ' threw65j',
    True, 'Function constructor rejects a hashbang body');

  CheckExecBool(
    'var bytes65j = new Uint8Array([42, 43, 43, 41]);' +
    ' !bytes65j.includes(43, Infinity) && bytes65j.includes(43, -Infinity) &&' +
    ' !bytes65j.includes(43, 1e100) && bytes65j.includes(43, -1e100) &&' +
    ' bytes65j.indexOf(43, Infinity) === -1 && bytes65j.indexOf(43, -Infinity) === 1 &&' +
    ' bytes65j.lastIndexOf(43, Infinity) === 2 && bytes65j.lastIndexOf(43, -Infinity) === -1',
    True, 'typed array search clamps out-of-range starting indices');
  CheckExecBool('![43].includes(43, Infinity) && [43].includes(43, -Infinity)',
    True, 'array includes clamps infinite starting indices');

  Env := nil;
  Realm.Free;

  CheckRunner;
  Writeln('GpJs65jTests PASS');
end.
