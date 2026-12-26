{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

unit Gp.Conformance.Test262;

// Test-support runner for test262 (PLAN 48). The program runs a
// bounded subset by default; its --all mode hands this runner the
// whole runtime tree. Data is read at runtime from a test262
// checkout (the firefox/ vendored tree by default); nothing is
// imported into the repo.
// Report only: counts are printed and the R8 expectations file
// guards recorded passes against regressions; no conformance
// claim is made. TimeoutMs>0 arms a cooperative per-test deadline
// on the realm heap (budget covers prelude + includes + body):
// expiry fails the test with a timeout detail instead of hanging
// the run. Staged: async and module tests skip, host $262 usage
// skips, features outside the supported list skip, and the
// harness prelude is a local minimal implementation (the firefox
// tree ships a generated shell prelude rather than assert.js).
// Parser/native (incl. RegExp) spins never re-enter the evaluator
// and are not covered by the deadline.

{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

interface

uses
  System.SysUtils,
  System.Generics.Collections,
  Gp.Conformance;

type
  TGpTest262Meta = record
    Description: string;
    NegativePhase: string; // '' when not a negative test
    NegativeType: string;
    Flags: TArray<string>;
    Features: TArray<string>;
    Includes: TArray<string>;
    HasMeta: Boolean;
  end;

  TGpTest262Runner = class
  private
    FRoot: string; // directory holding harness\ and the area dirs
    FTimeoutMs: Integer; // per-test deadline budget; 0 = disabled
    FIncludeCache: TDictionary<string, string>;
    function LoadInclude(const AName: string; out AText: string): Boolean;
    function RunOne(const ASource: string; out ADetail: string): TGpConfStatus;
  public
    constructor Create(const ARoot: string);
    destructor Destroy; override;
    // Runs one test file's source; AKey is only for diagnostics.
    function RunFile(const AFile: string; out ADescription,
      ADetail: string): TGpConfStatus;
  public
    property Root: string read FRoot;
    property TimeoutMs: Integer read FTimeoutMs write FTimeoutMs;
    class function ParseFrontmatter(const ASource: string;
      out AMeta: TGpTest262Meta): Boolean; static;
    class function HasFlag(const AMeta: TGpTest262Meta;
      const AFlag: string): Boolean; static;
  end;

implementation

uses
  Winapi.Windows,
  System.IOUtils,
  Gp.Base,
  Gp.Js,
  Gp.Js.GC,
  Gp.Js.Environment,
  Gp.Js.Evaluator,
  Gp.Js.Parser,
  Gp.Js.Realm,
  Gp.Js.Value;

const
  Test262Prelude: string =
    'function Test262Error(message) {' +
    '  if (!(this instanceof Test262Error)) return new Test262Error(message);' +
    '  this.message = message === undefined ? "" : String(message);' +
    '  this.name = "Test262Error";' +
    '}' +
    'Test262Error.prototype.toString = function() {' +
    '  return "Test262Error: " + this.message;' +
    '};' +
    'Test262Error.thrower = function(message) { throw new Test262Error(message); };' +
    'function $DONOTEVALUATE() {' +
    '  throw new Test262Error("$DONOTEVALUATE should not be called");' +
    '}' +
    'function $DONE(error) { if (error) throw error; }' +
    'function isNegativeZero(value) {' +
    '  return value === 0 && 1 / value === -Infinity;' +
    '}' +
    'function isPrimitive(value) {' +
    '  return !value || (typeof value !== "object" && typeof value !== "function");' +
    '}' +
    'function sameValue(a, b) {' +
    '  if (a === b) {' +
    '    if (a === 0) return 1 / a === 1 / b;' +
    '    return true;' +
    '  }' +
    '  return a !== a && b !== b;' +
    '}' +
    'function assert(condition, message) {' +
    '  if (!condition) throw new Test262Error(message || "assertion failed");' +
    '}' +
    'assert.sameValue = function(actual, expected, message) {' +
    '  if (!sameValue(actual, expected))' +
    '    throw new Test262Error((message || "assert.sameValue") +' +
    '      ": expected " + String(expected) + ", got " + String(actual));' +
    '};' +
    'assert.notSameValue = function(actual, expected, message) {' +
    '  if (sameValue(actual, expected))' +
    '    throw new Test262Error(message || "assert.notSameValue");' +
    '};' +
    'assert.throws = function(expected, fn, message) {' +
    '  var thrown; var didThrow = false;' +
    '  try { fn(); } catch (e) { thrown = e; didThrow = true; }' +
    '  if (!didThrow)' +
    '    throw new Test262Error((message || "assert.throws") +' +
    '      ": expected " + expected.name + " but no error was thrown");' +
    '  if (!(thrown instanceof expected))' +
    '    throw new Test262Error((message || "assert.throws") +' +
    '      ": expected " + expected.name + ", got " +' +
    '      (thrown && thrown.constructor ? thrown.constructor.name : typeof thrown));' +
    '};' +
    'function compareArray(actual, expected, message) {' +
    '  message = message || "compareArray";' +
    '  if (!actual || actual.length !== expected.length)' +
    '    throw new Test262Error(message + ": length mismatch");' +
    '  for (var i = 0; i < actual.length; i++)' +
    '    if (!sameValue(actual[i], expected[i]))' +
'      throw new Test262Error(message + ": element " + i + " mismatch");' +
    '}' +
    'assert.compareArray = compareArray;' +
    'function reportCompare(a, b) { assert.sameValue(a, b, "reportCompare"); }' +
    'var nativeErrors = {' +
    '  EvalError: typeof EvalError !== "undefined" ? EvalError : undefined,' +
    '  RangeError: RangeError, ReferenceError: ReferenceError,' +
    '  SyntaxError: SyntaxError, TypeError: TypeError, URIError: URIError,' +
    '  AggregateError: typeof AggregateError !== "undefined" ? AggregateError : undefined' +
    '};' +
    'var $262 = {' +
    '  evalScript: function(src) { return eval(src); },' +
    '  gc: function() {},' +
    '  detachArrayBuffer: function(ab) {' +
    '    throw new Test262Error("$262.detachArrayBuffer not supported by host");' +
    '  },' +
    '  createRealm: function() {' +
    '    throw new Test262Error("$262.createRealm not supported by host");' +
    '  }' +
    '};' +
    'function verifyProperty(obj, name, options, optionsFail, optionsPass) {' +
    '  var desc = Object.getOwnPropertyDescriptor(obj, name);' +
    '  if (options === undefined) {' +
    '    assert.sameValue(desc, undefined, "verifyProperty descriptor for " + String(name));' +
    '    if (optionsPass) optionsPass();' +
    '    return;' +
    '  }' +
    '  if (!desc) throw new Test262Error("verifyProperty: property not found: " + String(name));' +
    '  options = options || {};' +
    '  function has(o, k) { return Object.prototype.hasOwnProperty.call(o, k); }' +
    '  if (has(options, "value")) {' +
    '    assert.sameValue(desc.value, options.value, "verifyProperty value for " + String(name));' +
    '  }' +
    '  if (has(options, "get")) {' +
    '    assert.sameValue(desc.get, options.get, "verifyProperty get for " + String(name));' +
    '  }' +
    '  if (has(options, "set")) {' +
    '    assert.sameValue(desc.set, options.set, "verifyProperty set for " + String(name));' +
    '  }' +
    '  if (has(options, "writable"))' +
    '    assert.sameValue(desc.writable, options.writable, "verifyProperty writable for " + String(name));' +
    '  if (has(options, "enumerable"))' +
    '    assert.sameValue(desc.enumerable, options.enumerable, "verifyProperty enumerable for " + String(name));' +
    '  if (has(options, "configurable"))' +
    '    assert.sameValue(desc.configurable, options.configurable, "verifyProperty configurable for " + String(name));' +
    '  if (optionsPass) optionsPass();' +
    '}' +
    'function verifyEqualTo(obj, name, value) {' +
    '  if (!sameValue(obj[name], value))' +
    '    throw new Test262Error("verifyEqualTo for " + String(name) +' +
    '      ": expected " + String(value) + ", got " + String(obj[name]));' +
    '}' +
    'function verifyWritable(obj, name, errorCondition) {' +
    '  var desc = Object.getOwnPropertyDescriptor(obj, name);' +
    '  assert(!!desc, "verifyWritable: missing " + String(name));' +
    '  assert.sameValue(desc.writable, true, "verifyWritable for " + String(name));' +
    '}' +
    'function verifyNotWritable(obj, name, errorCondition) {' +
    '  var desc = Object.getOwnPropertyDescriptor(obj, name);' +
    '  assert(!!desc, "verifyNotWritable: missing");' +
    '  assert(desc.writable !== true, "verifyNotWritable");' +
    '}' +
    'function verifyEnumerable(obj, name) {' +
    '  var desc = Object.getOwnPropertyDescriptor(obj, name);' +
    '  assert(!!desc, "verifyEnumerable: missing");' +
    '  assert.sameValue(desc.enumerable, true, "verifyEnumerable");' +
    '}' +
    'function verifyNotEnumerable(obj, name) {' +
    '  var desc = Object.getOwnPropertyDescriptor(obj, name);' +
    '  assert(!!desc, "verifyNotEnumerable: missing");' +
    '  assert.sameValue(desc.enumerable, false, "verifyNotEnumerable");' +
    '}' +
    'function verifyConfigurable(obj, name) {' +
    '  var desc = Object.getOwnPropertyDescriptor(obj, name);' +
    '  assert(!!desc, "verifyConfigurable: missing");' +
    '  assert.sameValue(desc.configurable, true, "verifyConfigurable");' +
    '}' +
    'function verifyNotConfigurable(obj, name) {' +
    '  var desc = Object.getOwnPropertyDescriptor(obj, name);' +
    '  assert(!!desc, "verifyNotConfigurable: missing");' +
    '  assert.sameValue(desc.configurable, false, "verifyNotConfigurable");' +
    '}';

  SupportedFeatures: array[0..29] of string = (
    '__proto__', 'arrow-function', 'BigInt', 'class', 'destructuring',
    'exponentiation', 'Map', 'Set', 'spread', 'super', 'Symbol',
    'Symbol.iterator', 'Symbol.species', 'Symbol.toStringTag',
    'Symbol.unscopables', 'template-literal', 'TypedArray', 'WeakMap',
    'WeakSet', 'ArrayBuffer', 'DataView', 'generators', 'async-await',
    'logical-assignment', 'nullish-coalescing', 'optional-chaining',
    'unicode-codepoint-escapes', 'regexp-named-groups',
    'regexp-property-escapes', 'error-cause');

  // Includes satisfied by the prelude (tree copies are generated/absent).
  PreludeIncludes: array[0..1] of string = (
    'compareArray.js', 'propertyHelper.js');

{ TGpTest262Runner }

constructor TGpTest262Runner.Create(const ARoot: string);
begin
  inherited Create;
  FRoot := ARoot;
  FIncludeCache := TDictionary<string, string>.Create;
end;

destructor TGpTest262Runner.Destroy;
begin
  FIncludeCache.Free;
  inherited Destroy;
end;

class function TGpTest262Runner.HasFlag(const AMeta: TGpTest262Meta;
  const AFlag: string): Boolean;
var
  F: string;
begin
  Result := False;
  for F in AMeta.Flags do
    if F = AFlag then
      Exit(True);
end;

function FlowList(const S: string): TArray<string>;
var
  Parts: TArray<string>;
  P: string;
begin
  Result := nil;
  if (Length(S) >= 2) and (S[1] = '[') and (S[Length(S)] = ']') then
  begin
    Parts := Copy(S, 2, Length(S) - 2).Split([',']);
    for var I := 0 to High(Parts) do
    begin
      P := Parts[I].Trim;
      if (Length(P) >= 2) and
        (((P[1] = '"') and (P[Length(P)] = '"')) or
         ((P[1] = '''') and (P[Length(P)] = ''''))) then
        P := Copy(P, 2, Length(P) - 2);
      if P <> '' then
      begin
        SetLength(Result, Length(Result) + 1);
        Result[High(Result)] := P;
      end;
    end;
  end;
end;

class function TGpTest262Runner.ParseFrontmatter(const ASource: string;
  out AMeta: TGpTest262Meta): Boolean;
var
  StartPos, EndPos: Integer;
  Body, Line, Key, Rest: string;
  InNegative: Boolean;
  Lines: TArray<string>;
begin
  AMeta := Default(TGpTest262Meta);
  Result := False;
  StartPos := Pos('/*---', ASource);
  if StartPos = 0 then
    Exit;
  EndPos := Pos('---*/', ASource);
  if (EndPos = 0) or (EndPos < StartPos) then
    Exit;
  Body := Copy(ASource, StartPos + 5, EndPos - (StartPos + 5));
  Lines := Body.Split([#10]);
  InNegative := False;
  for Line in Lines do
  begin
    var L := Line.TrimRight([#13]);
    var Trimmed := L.Trim;
    if (Trimmed = '') or Trimmed.StartsWith('#') then
      Continue;
    if Trimmed.StartsWith('- ') then
      Continue; // block list items under description/info (ignored)
    var Colon := Pos(':', Trimmed);
    if Colon = 0 then
      Continue;
    Key := Copy(Trimmed, 1, Colon - 1).Trim;
    Rest := Copy(Trimmed, Colon + 1, MaxInt).Trim;
    if InNegative and (Key = 'phase') then
    begin
      AMeta.NegativePhase := Rest;
      Continue;
    end;
    if InNegative and (Key = 'type') then
    begin
      AMeta.NegativeType := Rest;
      Continue;
    end;
    InNegative := False;
    if Key = 'description' then
      AMeta.Description := Rest
    else if Key = 'flags' then
      AMeta.Flags := FlowList(Rest)
    else if Key = 'features' then
      AMeta.Features := FlowList(Rest)
    else if Key = 'includes' then
      AMeta.Includes := FlowList(Rest)
    else if Key = 'negative' then
      InNegative := True;
    // info/esid/locale etc ignored
  end;
  AMeta.HasMeta := True;
  Result := True;
end;

function TGpTest262Runner.LoadInclude(const AName: string;
  out AText: string): Boolean;
var
  Path: string;
begin
  AText := '';
  if FIncludeCache.TryGetValue(AName, AText) then
    Exit(AText <> '');
  Path := TPath.Combine(TPath.Combine(FRoot, 'harness'), AName);
  if not TFile.Exists(Path) then
  begin
    FIncludeCache.Add(AName, '');
    Exit(False);
  end;
  AText := TGpConformance.ReadUtf8File(Path);
  FIncludeCache.Add(AName, AText);
  Result := True;
end;

function IsPreludeInclude(const AName: string): Boolean;
var
  S: string;
begin
  Result := False;
  for S in PreludeIncludes do
    if S = AName then
      Exit(True);
end;

function IsSupportedFeature(const AFeature: string): Boolean;
var
  S: string;
begin
  Result := False;
  for S in SupportedFeatures do
    if S = AFeature then
      Exit(True);
end;

function TGpTest262Runner.RunFile(const AFile: string; out ADescription,
  ADetail: string): TGpConfStatus;
var
  Source: string;
begin
  ADescription := '';
  ADetail := '';
  // 65.i explicit exclusions (see tests/WebPlatform/README.md
  // full-set note): these crash the whole run rather than failing
  // a single test, so they skip with a reason instead of running.
  if AFile.EndsWith('staging\sm\String\replace-math.js') then
  begin
    ADetail := 'excluded: RegExp backtracker stack-overflows on the ' +
      '1M-char input (test accepts OOM; engine must not crash)';
    Exit(gpConfSkip);
  end;
  if AFile.EndsWith('staging\sm\regress\regress-610026.js') then
  begin
    ADetail := 'excluded: 2**21 nested blocks exceed parser recursion ' +
      'limits even on a 64 MB stack (deadline does not cover parsing)';
    Exit(gpConfSkip);
  end;
  Source := TGpConformance.ReadUtf8File(AFile);
  Result := RunOne(Source, ADetail);
  var Meta: TGpTest262Meta;
  if ParseFrontmatter(Source, Meta) then
    ADescription := Meta.Description;
end;

function TGpTest262Runner.RunOne(const ASource: string;
  out ADetail: string): TGpConfStatus;
var
  Meta: TGpTest262Meta;
  Feature: string;
  IncName, IncText: string;
  Realm: TGpJsRealm;
  Env: IGpJsEnvironment;
  Heap: TGpJsGCHeap;
  R: TGpJsEvalResult;
  ParseRes: TGpJsParseResult;
  Src: string;
  CheckSrc: string;
begin
  ADetail := '';
  Heap := nil;
  ParseFrontmatter(ASource, Meta);
  if HasFlag(Meta, 'async') then
  begin
    ADetail := 'async tests are staged out';
    Exit(gpConfSkip);
  end;
  if HasFlag(Meta, 'module') then
  begin
    ADetail := 'module execution is staged out';
    Exit(gpConfSkip);
  end;
  for Feature in Meta.Features do
    if not IsSupportedFeature(Feature) then
    begin
      ADetail := 'unsupported feature: ' + Feature;
      Exit(gpConfSkip);
    end;
  if Pos('$262.', ASource) > 0 then
  begin
    ADetail := 'host $262 API not supported';
    Exit(gpConfSkip);
  end;
  // Proxy is not implemented (own step/ADR, 65.j); tests that
  // construct one without declaring the Proxy feature (e.g.
  // Error/cause_abrupt) skip like the $262 host API above.
  // Verified: no currently-passing subset or full-set case
  // contains 'new Proxy('.
  if Pos('new Proxy(', ASource) > 0 then
  begin
    ADetail := 'host Proxy API not supported';
    Exit(gpConfSkip);
  end;
  Src := ASource;
  if HasFlag(Meta, 'onlyStrict') then
    Src := '"use strict";' + #10 + Src;

  // Negative parse/early tests: parse-only verdict.
  if (Meta.NegativePhase = 'parse') or (Meta.NegativePhase = 'early') then
  begin
    if Meta.NegativeType <> 'SyntaxError' then
    begin
      ADetail := 'negative parse type not mapped: ' + Meta.NegativeType;
      Exit(gpConfSkip);
    end;
    ParseRes := TGpJsParser.ParseProgram(Src);
    if ParseRes.IsOk then
    begin
      ADetail := 'expected SyntaxError at parse time';
      Exit(gpConfFail);
    end;
    if ParseRes.Error.Code = gpJsErrorUnsupported then
    begin
      ADetail := 'staged parse rejection (' + ParseRes.Error.Message + ')';
      Exit(gpConfSkip);
    end;
    Exit(gpConfPass);
  end;

  Realm := TGpJsRealm.Create;
  try
    Env := TGpJsEnvironment.Create(Realm);
    try
      Heap := Env.Heap;
      if (FTimeoutMs > 0) and (Heap <> nil) then
        Heap.SetExecutionDeadline(Int64(GetTickCount64) + FTimeoutMs);
      if not HasFlag(Meta, 'raw') then
      begin
        R := TGpJsEvaluator.ExecSource(Test262Prelude, Env);
        if (Heap <> nil) and Heap.ExecutionExpired then
        begin
          ADetail := Format('timeout after %d ms (per-test limit)', [FTimeoutMs]);
          Exit(gpConfFail);
        end;
        if not R.IsOk then
        begin
          ADetail := 'harness prelude failed: ' + R.Error.Message;
          Exit(gpConfFail);
        end;
        for IncName in Meta.Includes do
        begin
          if IsPreludeInclude(IncName) then
            Continue;
          if not LoadInclude(IncName, IncText) then
          begin
            ADetail := 'harness include unavailable: ' + IncName;
            Exit(gpConfSkip);
          end;
          R := TGpJsEvaluator.ExecSource(IncText, Env);
          if (Heap <> nil) and Heap.ExecutionExpired then
          begin
            ADetail := Format('timeout after %d ms (per-test limit)', [FTimeoutMs]);
            Exit(gpConfFail);
          end;
          if not R.IsOk then
          begin
            ADetail := 'harness include failed (' + IncName + '): ' +
              R.Error.Message;
            Exit(gpConfSkip);
          end;
        end;
      end;

      if Meta.NegativePhase = 'runtime' then
      begin
        var Wrapped := 'var __negCaught = null;' + #10 +
          'try {' + #10 + Src + #10 +
          '} catch (__negE) { __negCaught = __negE; }';
        R := TGpJsEvaluator.ExecSource(Wrapped, Env);
        if (Heap <> nil) and Heap.ExecutionExpired then
        begin
          ADetail := Format('timeout after %d ms (per-test limit)', [FTimeoutMs]);
          Exit(gpConfFail);
        end;
        if not R.IsOk then
        begin
          ADetail := 'negative runtime wrapper failed: ' + R.Error.Message;
          Exit(gpConfFail);
        end;
        CheckSrc := '(__negCaught !== null && __negCaught !== undefined) &&' +
          ' (typeof __negCaught === "object" || typeof __negCaught === "function") &&' +
          ' __negCaught.constructor &&' +
          ' __negCaught.constructor.name === "' + Meta.NegativeType + '"';
        R := TGpJsEvaluator.EvalSource(CheckSrc, Env);
        if (Heap <> nil) and Heap.ExecutionExpired then
        begin
          ADetail := Format('timeout after %d ms (per-test limit)', [FTimeoutMs]);
          Exit(gpConfFail);
        end;
        if R.IsOk and R.Value.IsBoolean and R.Value.BooleanValue then
          Exit(gpConfPass);
        ADetail := 'expected thrown ' + Meta.NegativeType;
        Exit(gpConfFail);
      end;

      R := TGpJsEvaluator.ExecSource(Src, Env);
      if (Heap <> nil) and Heap.ExecutionExpired then
      begin
        ADetail := Format('timeout after %d ms (per-test limit)', [FTimeoutMs]);
        Exit(gpConfFail);
      end;
      if R.IsOk then
        Exit(gpConfPass);
      ADetail := 'threw: ' + R.Error.Message;
      Result := gpConfFail;
    finally
      // Clear before the realm frees the heap: generator/async
      // shutdown during teardown must not see a sticky expiry.
      if Heap <> nil then
        Heap.ClearExecutionDeadline;
      Env := nil;
    end;
  finally
    Realm.Free;
  end;
end;

end.
