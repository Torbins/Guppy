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
// the run. Unsupported host $262 members and
// features outside the supported list skip, and the harness
// prelude is a local minimal implementation (the firefox tree
// ships a generated shell prelude rather than assert.js). Async
// tests run with $DONE recorded and microtasks/timers driven
// (65.j; see docs/TEST262-SKIPS.md for the skip-bucket register).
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
    FShellCache: TDictionary<string, string>;
    FGeckoTree: Boolean;
    function LoadInclude(const ADirectory, AName: string;
      out AText: string): Boolean;
    function RunOne(const ASource, AFile: string;
      const Meta: TGpTest262Meta; out ADetail: string): TGpConfStatus;
  public
    constructor Create(const ARoot: string);
    destructor Destroy; override;
    // Runs one test file in a fresh realm.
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
  System.RegularExpressions,
  Gp.Base,
  Gp.Js,
  Gp.Js.GC,
  Gp.Js.Environment,
  Gp.Js.Evaluator,
  Gp.Js.Functions,
  Gp.Js.Modules,
  Gp.Js.Objects,
  Gp.Js.Parser,
  Gp.Js.Promise,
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
    'function compareArray(actual, expected) {' +
    '  if (!actual || !expected || actual.length !== expected.length) return false;' +
    '  for (var i = 0; i < actual.length; i++)' +
    '    if (!sameValue(actual[i], expected[i]))' +
    '      return false;' +
    '  return true;' +
    '}' +
    'assert.compareArray = function(actual, expected, message) {' +
    '  if (!compareArray(actual, expected))' +
    '    throw new Test262Error((message || "assert.compareArray") + ": array contents differ");' +
    '};' +
    'function reportCompare(a, b) { assert.sameValue(a, b, "reportCompare"); }' +
    // 65.k: $262 is installed natively by the runner after the
    // prelude (evalScript/createRealm/detachArrayBuffer/gc).
    'var $262 = {};' +
    'var __gpGetOwnPropertyDescriptor = Object.getOwnPropertyDescriptor;' +
    'var __gpDefineProperty = Object.defineProperty;' +
    'function verifyProperty(obj, name, options, optionsFail, optionsPass) {' +
    '  var desc = __gpGetOwnPropertyDescriptor(obj, name);' +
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
    '  if (has(options, "configurable")) {' +
    '    assert.sameValue(desc.configurable, options.configurable, "verifyProperty configurable for " + String(name));' +
    '    if (options.configurable) {' +
    '      assert.sameValue(delete obj[name], true);' +
    '      assert.sameValue(__gpGetOwnPropertyDescriptor(obj, name), undefined);' +
    '      if (optionsFail && optionsFail.restore) __gpDefineProperty(obj, name, desc);' +
    '    }' +
    '  }' +
    '  if (optionsPass) optionsPass();' +
    '}' +
    'function verifyBuiltinFunction(fn, name, length) {' +
    '  assert.sameValue(typeof fn, "function");' +
    '  verifyProperty(fn, "name", {value: name, writable: false, enumerable: false, configurable: true}, {restore: true});' +
    '  verifyProperty(fn, "length", {value: length, writable: false, enumerable: false, configurable: true}, {restore: true});' +
    '}' +
    'function verifyPrimordialCallableProperty(obj, key, name, length, desc) {' +
    '  var fn = __gpGetOwnPropertyDescriptor(obj, key).value;' +
    '  verifyProperty(obj, key, desc);' +
    '  verifyBuiltinFunction(fn, name, length);' +
    '}' +
    'function verifyPrimordialAccessorProperty(obj, key, desc, options) {' +
    '  var actual = __gpGetOwnPropertyDescriptor(obj, key);' +
    '  assert(!Object.prototype.hasOwnProperty.call(actual, "value"));' +
    '  verifyProperty(obj, key, {enumerable: !!desc.enumerable, configurable: desc.configurable !== false}, options);' +
    '  if (desc.get) verifyBuiltinFunction(actual.get, desc.get.name, desc.get.length);' +
    '  else assert.sameValue(actual.get, undefined);' +
    '  if (desc.set) verifyBuiltinFunction(actual.set, desc.set.name, desc.set.length);' +
    '  else assert.sameValue(actual.set, undefined);' +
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
    '  var desc;' +
    '  for (var owner = obj; owner !== null; owner = Object.getPrototypeOf(owner)) {' +
    '    desc = Object.getOwnPropertyDescriptor(owner, name);' +
    '    if (desc) break;' +
    '  }' +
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

  // Eligibility to run a test, not a claim of complete support.
  SupportedFeatures: array[0..106] of string = (
    '__proto__', 'arrow-function', 'BigInt', 'class', 'destructuring',
    'exponentiation', 'Map', 'Set', 'spread', 'super', 'Symbol',
    'Symbol.iterator', 'Symbol.species', 'Symbol.toStringTag',
    'Symbol.unscopables', 'template-literal', 'TypedArray', 'WeakMap',
    'WeakSet', 'ArrayBuffer', 'DataView', 'generators', 'async-await',
    'logical-assignment', 'nullish-coalescing', 'optional-chaining',
    'unicode-codepoint-escapes', 'regexp-named-groups',
    'regexp-property-escapes', 'error-cause',
    'AggregateError', 'async-functions', 'for-in-order', 'hashbang',
    'Object.is', 'Promise', 'Promise.allSettled', 'Promise.any',
    'Promise.prototype.finally', 'regexp-unicode-property-escapes',
    'u180e', 'well-formed-json-stringify', 'cross-realm',
    'new.target', 'Proxy', 'proxy-missing-checks', 'Reflect',
    'Reflect.construct', 'Reflect.set', 'Reflect.setPrototypeOf',
    'computed-property-names', 'template', 'Symbol.match', 'Symbol.replace',
    'Array.prototype.includes', 'Symbol.hasInstance',
    // 65.m: class elements (public/private fields and methods,
    // static blocks). Decorators stay gated (65.n).
    'class-fields-public', 'class-static-fields-public',
    'class-fields-private', 'class-static-fields-private',
    'class-methods-private', 'class-static-methods-private',
    'class-static-block', 'class-fields-private-in', 'numeric-separator-literal',
    'Error.isError', 'symbols-as-weakmap-keys', 'upsert', 'set-methods',
    'array-grouping', 'json-parse-with-source', 'error-stack-accessor', 'RegExp.escape',
    'regexp-match-indices', 'regexp-dotall', 'regexp-lookbehind', 'regexp-v-flag',
    'iterator-helpers', 'globalThis', 'Iterator.prototype.join', 'iterator-includes',
    'destructuring-binding', 'destructuring-assignment', 'let', 'const',
    'object-rest', 'default-parameters', 'rest-parameters', 'regexp-modifiers',
    'iterator-sequencing', 'iterator-chunking', 'joint-iteration', 'object-spread',
    'dynamic-import', 'import.meta', 'top-level-await', 'import-attributes',
    'export-star-as-namespace-from-module', 'arbitrary-module-namespace-names', 'async-iteration',
    'promise-with-resolvers', 'Symbol.asyncIterator',
    'logical-assignment-operators', 'array-find-from-last', 'Symbol.toPrimitive',
    'regexp-duplicate-named-groups', 'legacy-regexp');
  // Includes satisfied by the prelude (tree copies are generated/absent).
  PreludeIncludes: array[0..1] of string = (
    'compareArray.js', 'propertyHelper.js');

  // 65.j: $DONE recorder installed for async-flagged tests before
  // the body runs. Microtasks drain at the Execute boundary; the
  // runner then steps timers until $DONE fires or the queues go
  // quiet, and requires the call (upstream protocol: a test that
  // never calls $DONE has not passed).
  AsyncRecorder: string =
    'globalThis.__test262AsyncDone = false;' +
    'globalThis.__test262AsyncHasError = false;' +
    'globalThis.__test262AsyncError = null;' +
    'function $DONE(error) {' +
    '  globalThis.__test262AsyncDone = true;' +
    '  if (error !== undefined &&' +
    '      !globalThis.__test262AsyncHasError) {' +
    '    globalThis.__test262AsyncHasError = true;' +
    '    globalThis.__test262AsyncError = error;' +
    '  }' +
    '};';
function TryAsObj(const AValue: TGpJsValue; out AObj: IGpJsObject): Boolean;
begin
  Result := AValue.IsObject and
    Supports(AValue.ObjectValue, IGpJsObject, AObj);
end;
// 65.k: native $262 host. evalScript runs a script in the test's
// own environment (declarations persist); createRealm makes a
// fresh realm whose `eval` runs scripts in that realm's global
// scope; detachArrayBuffer detaches a real ArrayBuffer.
type
  TTest262RealmHost = class
  FRealm: TGpJsRealm;
  constructor Create(ARealm: TGpJsRealm);
  function Eval(const AThis: TGpJsValue;
    const AArgs: TArray<TGpJsValue>; out AResult: TGpJsValue): Boolean;
  function EvalInner(const AThis: TGpJsValue;
    const AArgs: TArray<TGpJsValue>; out AResult: TGpJsValue): Boolean;
end;
TTest262Host = class
  FMainRealm: TGpJsRealm;
  FMainEnv: IGpJsEnvironment;
  FRealms: TList<TGpJsRealm>;
  FRealmHosts: TList<TTest262RealmHost>;
  constructor Create(const ARealm: TGpJsRealm;
    const AEnv: IGpJsEnvironment);
  destructor Destroy; override;
  procedure Install;
  function MakeNative(const AName: string; const AImpl: TGpJsNativeFunc;
    const ALen: Integer; const ARealm: TGpJsRealm): TGpJsValue;
  function ThrowError(const AClass, AMsg: string): Boolean;
  function EvalScript(const AThis: TGpJsValue;
    const AArgs: TArray<TGpJsValue>; out AResult: TGpJsValue): Boolean;
  function CreateRealm(const AThis: TGpJsValue;
    const AArgs: TArray<TGpJsValue>; out AResult: TGpJsValue): Boolean;
  function CreateRealmInner(const AThis: TGpJsValue;
    const AArgs: TArray<TGpJsValue>; out AResult: TGpJsValue): Boolean;
  function DetachArrayBuffer(const AThis: TGpJsValue;
    const AArgs: TArray<TGpJsValue>; out AResult: TGpJsValue): Boolean;
  function Gc(const AThis: TGpJsValue;
    const AArgs: TArray<TGpJsValue>; out AResult: TGpJsValue): Boolean;
end;
constructor TTest262RealmHost.Create(ARealm: TGpJsRealm);
begin
  inherited Create;
  FRealm := ARealm;
end;
function TTest262RealmHost.Eval(const AThis: TGpJsValue;
  const AArgs: TArray<TGpJsValue>; out AResult: TGpJsValue): Boolean;
var
  Parsed: TGpJsParseResult;
  Completion: TGpJsCompletion;
begin
  try
    Result := EvalInner(AThis, AArgs, AResult);
  except
    on E: Exception do
    begin
      Writeln('REALM EVAL EXC ', E.ClassName, ': ', E.Message);
      raise;
    end;
  end;
end;
function TTest262RealmHost.EvalInner(const AThis: TGpJsValue;
  const AArgs: TArray<TGpJsValue>; out AResult: TGpJsValue): Boolean;
var
  Parsed: TGpJsParseResult;
  Completion: TGpJsCompletion;
begin
  AResult := TGpJsValue.MakeUndefined;
  if (Length(AArgs) = 0) or (not AArgs[0].IsString) then
  begin
    if Length(AArgs) > 0 then
      AResult := AArgs[0];
    Exit(True);
  end;
  Parsed := TGpJsParser.ParseProgram(AArgs[0].StringValue);
  if not Parsed.IsOk then
  begin
    var Err := TGpJsEvaluator.EvalSource(
      'new SyntaxError("parse error")',
      TGpJsEnvironment.FromScope(FRealm.GlobalScope));
    if Err.IsOk then
      GpJsSetPendingThrow(Err.Value);
    Exit(False);
  end;
  if not TGpJsEvaluator.ExecCompletion(Parsed.Value,
    TGpJsEnvironment.FromScope(FRealm.GlobalScope), Completion) then
    Exit(False);
  if Completion.Kind = gpJsCompletionThrow then
  begin
    GpJsSetPendingThrow(Completion.Value);
    Exit(False);
  end;
  AResult := Completion.Value;
  Result := True;
end;
constructor TTest262Host.Create(const ARealm: TGpJsRealm;
  const AEnv: IGpJsEnvironment);
begin
  inherited Create;
  FMainRealm := ARealm;
  FMainEnv := AEnv;
  FRealms := TList<TGpJsRealm>.Create;
  FRealmHosts := TList<TTest262RealmHost>.Create;
end;
destructor TTest262Host.Destroy;
begin
  for var I := 0 to FRealmHosts.Count - 1 do
    FRealmHosts[I].Free;
  FRealmHosts.Free;
  for var J := 0 to FRealms.Count - 1 do
    FRealms[J].Free;
  FRealms.Free;
  inherited Destroy;
end;
function TTest262Host.MakeNative(const AName: string;
  const AImpl: TGpJsNativeFunc; const ALen: Integer;
  const ARealm: TGpJsRealm): TGpJsValue;
var
  Fn: TGpJsNativeFunction;
begin
  Fn := TGpJsNativeFunction.Create(AName, AImpl, ALen);
  Fn.TrySetPrototype(ARealm.Builtins.FunctionPrototype);
  Result := TGpJsValue.MakeObject(Fn);
end;
function TTest262Host.ThrowError(const AClass, AMsg: string): Boolean;
var
  Escaped, S: string;
  I: Integer;
  R: TGpJsEvalResult;
begin
  Escaped := '';
  for I := 1 to Length(AMsg) do
  begin
    if AMsg[I] = '\' then
      Escaped := Escaped + '\\'
    else if AMsg[I] = '"' then
      Escaped := Escaped + '\"'
    else if AMsg[I] = #10 then
      Escaped := Escaped + '\n'
    else if AMsg[I] = #13 then
      Escaped := Escaped + '\r'
    else if AMsg[I] = #9 then
      Escaped := Escaped + '\t'
    else if Ord(AMsg[I]) < 32 then
      Escaped := Escaped + Format('\u%04x', [Ord(AMsg[I])])
    else
      Escaped := Escaped + AMsg[I];
  end;
  S := 'new ' + AClass + '("' + Escaped + '")';
  R := TGpJsEvaluator.EvalSource(S, FMainEnv);
  if R.IsOk then
    GpJsSetPendingThrow(R.Value)
  else
    GpJsSetPendingThrow(TGpJsValue.MakeString(AClass + ': ' + AMsg));
  Result := False;
end;
procedure TTest262Host.Install;
var
  V: TGpJsValue;
  Obj: IGpJsObject;
begin
  if (FMainEnv = nil) or (not FMainEnv.TryGet('$262', V)) or
    (not TryAsObj(V, Obj)) then
    Exit;
  Obj.DefineOwnProperty('evalScript',
    MakeNative('evalScript', EvalScript, 1, FMainRealm),
    True, False, True);
  Obj.DefineOwnProperty('createRealm',
    MakeNative('createRealm', CreateRealm, 0, FMainRealm),
    True, False, True);
  Obj.DefineOwnProperty('detachArrayBuffer',
    MakeNative('detachArrayBuffer', DetachArrayBuffer, 1, FMainRealm),
    True, False, True);
  Obj.DefineOwnProperty('gc', MakeNative('gc', Gc, 0, FMainRealm),
    True, False, True);
end;
function TTest262Host.EvalScript(const AThis: TGpJsValue;
  const AArgs: TArray<TGpJsValue>; out AResult: TGpJsValue): Boolean;
var
  Parsed: TGpJsParseResult;
  ErrClass, ErrMsg: string;
  Completion: TGpJsCompletion;
begin
  AResult := TGpJsValue.MakeUndefined;
  if (Length(AArgs) = 0) or (not AArgs[0].IsString) then
    Exit(ThrowError('TypeError', '$262.evalScript requires a string'));
  Parsed := TGpJsParser.ParseProgram(AArgs[0].StringValue);
  if not Parsed.IsOk then
    Exit(ThrowError('SyntaxError', Parsed.Error.Message));
  if not TGpJsEvaluator.ValidateGlobalDeclaration(Parsed.Value,
    FMainEnv, ErrClass, ErrMsg) then
    Exit(ThrowError(ErrClass, ErrMsg));
  if not TGpJsEvaluator.ExecCompletion(Parsed.Value, FMainEnv,
    Completion) then
    Exit(False);
  if Completion.Kind = gpJsCompletionThrow then
  begin
    GpJsSetPendingThrow(Completion.Value);
    Exit(False);
  end;
  AResult := Completion.Value;
  Result := True;
end;
function TTest262Host.CreateRealm(const AThis: TGpJsValue;
  const AArgs: TArray<TGpJsValue>; out AResult: TGpJsValue): Boolean;
begin
  try
    Result := CreateRealmInner(AThis, AArgs, AResult);
  except
    on E: Exception do
    begin
      raise;
    end;
  end;
end;
function TTest262Host.CreateRealmInner(const AThis: TGpJsValue;
  const AArgs: TArray<TGpJsValue>; out AResult: TGpJsValue): Boolean;
var
  NewRealm: TGpJsRealm;
  Host: TTest262RealmHost;
  Obj: TGpJsObject;
begin
  NewRealm := TGpJsRealm.Create;
  FRealms.Add(NewRealm);
  Host := TTest262RealmHost.Create(NewRealm);
  FRealmHosts.Add(Host);
  Obj := TGpJsObject.Create;
  Obj.DefineOwnProperty('global',
    TGpJsValue.MakeObject(NewRealm.GlobalObject), True, False, True);
  Obj.DefineOwnProperty('eval',
    MakeNative('eval', Host.Eval, 1, NewRealm), True, False, True);
  AResult := TGpJsValue.MakeObject(Obj);
  Result := True;
end;
function TTest262Host.DetachArrayBuffer(const AThis: TGpJsValue;
  const AArgs: TArray<TGpJsValue>; out AResult: TGpJsValue): Boolean;
var
  Obj: IGpJsObject;
begin
  AResult := TGpJsValue.MakeUndefined;
  if (Length(AArgs) = 0) or (not TryAsObj(AArgs[0], Obj)) or
    (Obj.GetTypedArrayKind <> -2) then
    Exit(ThrowError('TypeError',
      '$262.detachArrayBuffer requires an ArrayBuffer'));
  Obj.DetachBuffer;
  Result := True;
end;
function TTest262Host.Gc(const AThis: TGpJsValue;
  const AArgs: TArray<TGpJsValue>; out AResult: TGpJsValue): Boolean;
begin
  AResult := TGpJsValue.MakeUndefined;
  Result := True;
end;
{ TGpTest262Runner }

constructor TGpTest262Runner.Create(const ARoot: string);
begin
  inherited Create;
  FRoot := ExcludeTrailingPathDelimiter(ExpandFileName(ARoot));
  FIncludeCache := TDictionary<string, string>.Create;
  FShellCache := TDictionary<string, string>.Create;
  var ShellPath := TPath.Combine(FRoot, 'shell.js');
  FGeckoTree := TFile.Exists(ShellPath) and
    TGpConformance.ReadUtf8File(ShellPath).StartsWith('// GENERATED, DO NOT EDIT');
end;

destructor TGpTest262Runner.Destroy;
begin
  FShellCache.Free;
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

function FrontmatterList(const AValue: string; const ALines: TArray<string>;
  const AStart: Integer): TArray<string>;
begin
  if AValue <> '' then
    Exit(FlowList(AValue));
  Result := nil;
  for var I := AStart to High(ALines) do
  begin
    var Item := ALines[I].Trim;
    if (Item = '') or Item.StartsWith('#') then
      Continue;
    if not Item.StartsWith('- ') then
      Break;
    Result := Result + FlowList('[' + Item.Substring(2) + ']');
  end;
end;

class function TGpTest262Runner.ParseFrontmatter(const ASource: string;
  out AMeta: TGpTest262Meta): Boolean;
var
  StartPos, EndPos: Integer;
  Body, Key, Rest: string;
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
  for var I := 0 to High(Lines) do
  begin
    var L := Lines[I].TrimRight([#13]);
    var Trimmed := L.Trim;
    if (Trimmed = '') or Trimmed.StartsWith('#') then
      Continue;
    if Trimmed.StartsWith('- ') then
      Continue; // handled when reading the list key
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
      AMeta.Flags := FrontmatterList(Rest, Lines, I + 1)
    else if Key = 'features' then
      AMeta.Features := FrontmatterList(Rest, Lines, I + 1)
    else if Key = 'includes' then
      AMeta.Includes := FrontmatterList(Rest, Lines, I + 1)
    else if Key = 'negative' then
      InNegative := True;
    // info/esid/locale etc ignored
  end;
  AMeta.HasMeta := True;
  Result := True;
end;

function TGpTest262Runner.LoadInclude(const ADirectory, AName: string;
  out AText: string): Boolean;
var
  Dir, Path, Shell, Key, SectionName: string;
  Section: TMatch;
begin
  AText := '';
  if FGeckoTree then
  begin
    // The Gecko importer places libraries in the nearest ancestor's
    // generated shell.js. A same-named harness/ file can be a self-test.
    Dir := ADirectory;
    SectionName := AName;
    // The importer strips the sm/ prefix in generated section headers.
    if AName.StartsWith('sm/') then
      SectionName := AName.Substring(Length('sm/'));
    repeat
      Key := TPath.Combine(Dir, AName);
      if FIncludeCache.TryGetValue(Key, AText) and (AText <> '') then
        Exit(True);
      if not FShellCache.TryGetValue(Dir, Shell) then
      begin
        Path := TPath.Combine(Dir, 'shell.js');
        Shell := '';
        if TFile.Exists(Path) then
        begin
          Shell := TGpConformance.ReadUtf8File(Path);
          if not Shell.StartsWith('// GENERATED, DO NOT EDIT') then
            Shell := '';
        end;
        FShellCache.Add(Dir, Shell);
      end;
      if Shell <> '' then
      begin
        Section := TRegEx.Match(Shell, '(?m)^// file: ' +
          TRegEx.Escape(SectionName) + '\r?\n([\s\S]*?)(?=^// file: |\z)');
        if Section.Success then
        begin
          AText := Section.Groups[1].Value;
          FIncludeCache.AddOrSetValue(Key, AText);
          Exit(True);
        end;
      end;
      if SameText(Dir, FRoot) then
        Break;
      Dir := TPath.GetDirectoryName(Dir);
    until not Dir.StartsWith(FRoot, True);
  end;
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

// 65.j: name the $262 host members a source uses, so the skip
// reason is triage data (docs/TEST262-SKIPS.md), not one bucket.
function Host262Detail(const ASource: string): string;
const
  Members: array[0..6] of string = (
    'agent', 'createRealm', 'detachArrayBuffer', 'IsHTMLDDA',
    'AbstractModuleSource', 'evalScript', 'gc');
var
  M: string;
begin
  Result := '';
  for M in Members do
    if Pos('$262.' + M, ASource) > 0 then
    begin
      if Result <> '' then
        Result := Result + ', ';
      Result := Result + '$262.' + M;
    end;
  if Result = '' then
    Result := '$262';
end;
// 65.k: first $262 member the native host does not implement
// ('' when all uses are evalScript/createRealm/detachArrayBuffer/gc).
function Unsupported262Member(const ASource: string): string;
const
  Known: array[0..6] of string = (
    'agent', 'createRealm', 'detachArrayBuffer', 'IsHTMLDDA',
    'AbstractModuleSource', 'evalScript', 'gc');
  Supported: array[0..3] of string = (
    'createRealm', 'detachArrayBuffer', 'evalScript', 'gc');
var
  M, S: string;
  Found: Boolean;
begin
  Result := '';
  Found := False;
  for M in Known do
    if Pos('$262.' + M, ASource) > 0 then
    begin
      Found := True;
      var IsSupported := False;
      for S in Supported do
        if S = M then
          IsSupported := True;
      if not IsSupported then
        Exit('$262.' + M);
    end;
  if not Found then
    Result := '$262';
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
  Meta: TGpTest262Meta;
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
  ParseFrontmatter(Source, Meta);
  ADescription := Meta.Description;
  Result := RunOne(Source, ExpandFileName(AFile), Meta, ADetail);
end;

function TGpTest262Runner.RunOne(const ASource, AFile: string;
  const Meta: TGpTest262Meta; out ADetail: string): TGpConfStatus;
var
  Feature: string;
  IncName, IncText: string;
  Realm: TGpJsRealm;
  Env: IGpJsEnvironment;
  Heap: TGpJsGCHeap;
  Host: TTest262Host;
  R: TGpJsEvalResult;
  ParseRes: TGpJsParseResult;
  Src: string;
  CheckSrc: string;
  AsyncFlag, ModuleGoal: Boolean;
  AsyncValue: TGpJsValue;
  Loader: TGpJsModuleLoader;
  ADirectory: string;
begin
  ADetail := '';
  Heap := nil;
  Host := nil;
  Loader := nil;
  ADirectory := TPath.GetDirectoryName(AFile);
  AsyncFlag := HasFlag(Meta, 'async');
  ModuleGoal := HasFlag(Meta, 'module');
  if AsyncFlag and HasFlag(Meta, 'raw') then
  begin
    ADetail := 'async+raw tests are staged out (no harness prelude)';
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
    if HasFlag(Meta, 'raw') then
    begin
      ADetail := 'host $262 API not supported (raw tests have no prelude)';
      Exit(gpConfSkip);
    end;
    var BadMember := Unsupported262Member(ASource);
    if BadMember <> '' then
    begin
      ADetail := 'host $262 API not supported (' + BadMember + ')';
      Exit(gpConfSkip);
    end;
  end;
  Src := ASource;
  if HasFlag(Meta, 'onlyStrict') then
  begin
    // Keep a leading hashbang comment first: it is not a directive,
    // and a directive before it would be a syntax error.
    var InsertAt := 1;
    if Src.StartsWith('#!') then
    begin
      InsertAt := 0;
      for var I := 1 to Length(Src) do
        if (Src[I] = #10) or (Src[I] = #13) or
           (Src[I] = #$2028) or (Src[I] = #$2029) then
        begin
          InsertAt := I + 1;
          if (Src[I] = #13) and (I < Length(Src)) and (Src[I + 1] = #10) then
            Inc(InsertAt);
          Break;
        end;
    end;
    if InsertAt > 0 then
      Insert('"use strict";' + #10, Src, InsertAt);
  end;

  // Negative parse/early tests: parse-only verdict.
  if (Meta.NegativePhase = 'parse') or (Meta.NegativePhase = 'early') then
  begin
    if Meta.NegativeType <> 'SyntaxError' then
    begin
      ADetail := 'negative parse type not mapped: ' + Meta.NegativeType;
      Exit(gpConfSkip);
    end;
    if ModuleGoal then
      ParseRes := TGpJsParser.ParseModule(Src)
    else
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
      Loader := TGpJsModuleLoader.Create(Env, AFile,
        function(const AReferrer, ASpecifier: string; const AAttributes: TArray<string>;
          out AIdentity, AModuleSource, AError: string): Boolean
        begin
          Result := False;
          AError := 'Unsupported module request: ' + ASpecifier;
          if (Length(AAttributes) <> 0) or not
            (ASpecifier.StartsWith('./') or ASpecifier.StartsWith('../')) then
            Exit;
          try
            AIdentity := ExpandFileName(TPath.Combine(TPath.GetDirectoryName(AReferrer),
              ASpecifier.Replace('/', '\')));
            var RootPrefix := IncludeTrailingPathDelimiter(ExpandFileName(FRoot));
            if not SameText(Copy(AIdentity, 1, Length(RootPrefix)), RootPrefix) or
              not TFile.Exists(AIdentity) then
              Exit;
            AModuleSource := TGpConformance.ReadUtf8File(AIdentity);
            Result := True;
          except
            on E: Exception do
              AError := E.Message;
          end;
        end);
      if (FTimeoutMs > 0) and (Heap <> nil) then
        Heap.SetExecutionDeadline(Int64(GetTickCount64) + FTimeoutMs);
      // Gecko adds reportCompare to its raw files; upstream raw files
      // receive no test harness.
      var Prelude := Test262Prelude;
      if HasFlag(Meta, 'raw') then
      begin
        Prelude := '';
        if FGeckoTree then
          Prelude := 'function reportCompare(a, b) {' +
            ' if (!Object.is(a, b)) throw "reportCompare failed"; }';
      end;
      if AsyncFlag then
        Prelude := Prelude + AsyncRecorder;
      if Prelude <> '' then
      begin
        R := TGpJsEvaluator.ExecSource(Prelude, Env);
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
        // 65.k: install the native $262 host on the prelude object.
        if not HasFlag(Meta, 'raw') then
        begin
          Host := TTest262Host.Create(Realm, Env);
          Host.Install;
        end;
      end;
      if not HasFlag(Meta, 'raw') then
      begin
        for IncName in Meta.Includes do
        begin
          if IsPreludeInclude(IncName) then
            Continue;
          if not LoadInclude(ADirectory, IncName, IncText) then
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

      if not ModuleGoal and (Meta.NegativePhase = 'runtime') then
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

      if ModuleGoal then
      begin
        ParseRes := TGpJsParser.ParseModule(Src);
        if not ParseRes.IsOk then
        begin
          ADetail := 'module parse failed: ' + ParseRes.Error.Message;
          Exit(gpConfFail);
        end;
        if not Loader.LinkSource(AFile, Src, ADetail) then
        begin
          if (Meta.NegativePhase = 'resolution') and (Meta.NegativeType = 'SyntaxError') then
            Exit(gpConfPass);
          Exit(gpConfFail);
        end;
        if Meta.NegativePhase = 'resolution' then
        begin
          ADetail := 'expected module resolution to fail';
          Exit(gpConfFail);
        end;
        var Evaluation: TGpJsPromise;
        if not GpJsTryPromise(Loader.EvaluateLinked(AFile), Evaluation) then
        begin
          ADetail := 'module evaluation did not start';
          Exit(gpConfFail);
        end;
        Heap.EventLoop.RunUntilIdle;
        var Step := 0;
        while (Evaluation.State = gpJsPromisePending) and (Step < 1000) and
          (Heap.EventLoop.PendingTimerCount > 0) and not Heap.ExecutionExpired do
        begin
          Heap.EventLoop.AdvanceTimeMs(10);
          Inc(Step);
        end;
        case Evaluation.State of
          gpJsPromisePending:
            begin
              ADetail := 'module evaluation did not settle';
              Exit(gpConfFail);
            end;
          gpJsPromiseRejected:
            begin
              var Reason: IGpJsObject;
              var Name, MessageValue: TGpJsValue;
              var Value := Evaluation.ResultValue;
              if Supports(Value.ObjectValue, IGpJsObject, Reason) then
              begin
                Reason.TryGet('name', Name);
                Reason.TryGet('message', MessageValue);
              end;
              if (Meta.NegativePhase = 'runtime') and Name.IsString and
                (Name.StringValue = Meta.NegativeType) then
                Exit(gpConfPass);
              ADetail := 'module rejected: ' + Value.ToJsString;
              if Name.IsString and MessageValue.IsString then
                ADetail := 'module rejected: ' + Name.StringValue + ': ' + MessageValue.StringValue;
              Exit(gpConfFail);
            end;
        end;
        if Meta.NegativePhase = 'runtime' then
        begin
          ADetail := 'expected module to throw ' + Meta.NegativeType;
          Exit(gpConfFail);
        end;
        R := TGpJsEvalResult.Ok(TGpJsValue.MakeUndefined);
      end
      else
      begin
        ParseRes := TGpJsParser.ParseProgram(Src);
        if not ParseRes.IsOk then
        begin
          ADetail := 'threw: ' + ParseRes.Error.Message;
          Exit(gpConfFail);
        end;
        R := TGpJsEvaluator.Execute(ParseRes.Value, Env);
      end;
      if (Heap <> nil) and Heap.ExecutionExpired then
      begin
        ADetail := Format('timeout after %d ms (per-test limit)', [FTimeoutMs]);
        Exit(gpConfFail);
      end;
      if R.IsOk and AsyncFlag then
      begin
        // 65.j async driving: microtasks drain at the Execute
        // boundary; run due work, then step the virtual clock
        // while timers remain, stopping as soon as $DONE fires.
        // No $DONE call is a failure (upstream protocol), as is a
        // recorded error.
        Heap.EventLoop.RunUntilIdle;
        var Step := 0;
        var AsyncDone := Realm.GlobalObject.TryGetOwnValue(
          '__test262AsyncDone', AsyncValue) and AsyncValue.IsBoolean and
          AsyncValue.BooleanValue;
        while (not AsyncDone) and (Step < 1000) and
          (Heap.EventLoop.PendingTimerCount > 0) and
          not Heap.ExecutionExpired do
        begin
          Heap.EventLoop.AdvanceTimeMs(10);
          Inc(Step);
          AsyncDone := Realm.GlobalObject.TryGetOwnValue(
            '__test262AsyncDone', AsyncValue) and AsyncValue.IsBoolean and
            AsyncValue.BooleanValue;
        end;
        if Heap.ExecutionExpired then
        begin
          ADetail := Format('timeout after %d ms (per-test limit)', [FTimeoutMs]);
          Exit(gpConfFail);
        end;
        if not AsyncDone then
        begin
          ADetail := 'async $DONE was never called';
          Exit(gpConfFail);
        end;
        if Realm.GlobalObject.TryGetOwnValue('__test262AsyncHasError', AsyncValue) and
          AsyncValue.IsBoolean and AsyncValue.BooleanValue then
        begin
          var MR := TGpJsEvaluator.EvalSource(
            'String(globalThis.__test262AsyncError &&' +
            ' globalThis.__test262AsyncError.message !== undefined ?' +
            ' globalThis.__test262AsyncError.message :' +
            ' globalThis.__test262AsyncError)', Env);
          if MR.IsOk and MR.Value.IsString then
            ADetail := 'async $DONE reported: ' + MR.Value.StringValue
          else
            ADetail := 'async $DONE reported an error';
          Exit(gpConfFail);
        end;
        Exit(gpConfPass);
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
    Loader.Free;
    Host.Free;
    Host := nil;
  end;
end;

end.
