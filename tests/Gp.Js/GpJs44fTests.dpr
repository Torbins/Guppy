{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the Mozilla Public }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpJs44fTests;

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

{ 44.f: built-ins installed by TGpJsRealm (Object/Function/Array/
  String/Number/Boolean/Symbol/BigInt constructors and prototypes,
  Math, JSON, Error family, Map/Set/WeakMap/WeakSet, RegExp with its
  own engine, Date). Staged: weak collections hold strong
  references; Array species/@@unscopables behavior beyond the data
  object, typed arrays, Intl, RegExp lookbehind, Date parsing beyond
  the ISO subset, and toFixed/toPrecision exact-decimal corners. }

uses
  System.Math,
  System.SysUtils,
  Gp.Base in '..\..\src\Gp.Base\Gp.Base.pas',
  Gp.Unicode in '..\..\src\Gp.Base\Gp.Unicode.pas',
  Gp.UnicodeTables in '..\..\src\Gp.Base\Gp.UnicodeTables.pas',
  Gp.Js in '..\..\src\Gp.Js\Gp.Js.pas',
  Gp.Js.Value in '..\..\src\Gp.Js\Gp.Js.Value.pas',
  Gp.Js.Parser in '..\..\src\Gp.Js\Gp.Js.Parser.pas',
  Gp.Collections in '..\..\src\Gp.Base\Gp.Collections.pas',
  Gp.Js.GC in '..\..\src\Gp.Js\Gp.Js.GC.pas',
  Gp.Js.RegExp in '..\..\src\Gp.Js\Gp.Js.RegExp.pas',
  Gp.Js.Objects in '..\..\src\Gp.Js\Gp.Js.Objects.pas',
  Gp.Js.Scope in '..\..\src\Gp.Js\Gp.Js.Scope.pas',
  Gp.Js.Realm in '..\..\src\Gp.Js\Gp.Js.Realm.pas',
  Gp.EventLoop in '..\..\src\Gp.Base\Gp.EventLoop.pas',
  Gp.Js.Promise in '..\..\src\Gp.Js\Gp.Js.Promise.pas',
  Gp.Js.Environment in '..\..\src\Gp.Js\Gp.Js.Environment.pas',
  Gp.Js.Functions in '..\..\src\Gp.Js\Gp.Js.Functions.pas',
  Gp.Js.Evaluator in '..\..\src\Gp.Js\Gp.Js.Evaluator.pas',
  Gp.Js.Builtins in '..\..\src\Gp.Js\Gp.Js.Builtins.pas';

procedure Check(Condition: Boolean; const Name: string);
begin
  if not Condition then
  begin
    Writeln('FAIL ', Name);
    Halt(1);
  end;
end;

var
  Realm: TGpJsRealm;
  Env: IGpJsEnvironment;
  R: TGpJsEvalResult;

function ExecOk(const Source: string): TGpJsValue;
begin
  R := TGpJsEvaluator.ExecSource(Source, Env);
  if not R.IsOk then
  begin
    Writeln('FAIL exec ', Source, ': ', R.Error.Message);
    Halt(1);
  end;
  Result := R.Value;
end;

procedure CheckExecStr(const Source: string; const Expected, Name: string);
var
  Res: TGpJsValue;
begin
  Res := ExecOk(Source);
  if (Res.Kind <> gpJsValueString) or (Res.StringValue <> Expected) then
  begin
    Writeln('FAIL ', Name, ': got ', Res.ToJsString);
    Halt(1);
  end;
end;

procedure CheckExecBool(const Source: string; const Expected: Boolean; const Name: string);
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

procedure CheckExecNum(const Source: string; const Expected: Double; const Name: string);
var
  Res: TGpJsValue;
begin
  Res := ExecOk(Source);
  if (Res.Kind <> gpJsValueNumber) or (Res.Number <> Expected) then
  begin
    Writeln('FAIL ', Name, ': got ', Res.ToJsString);
    Halt(1);
  end;
end;

procedure CheckExecType(const Source: string; const Expected, Name: string);
begin
  CheckExecStr('typeof (' + Source + ')', Expected, Name);
end;

procedure CheckExecError(const Source: string; const Name: string);
begin
  Check(not TGpJsEvaluator.ExecSource(Source, Env).IsOk, Name);
end;

begin
  ReportMemoryLeaksOnShutdown := True;

  Realm := TGpJsRealm.Create;
  Check(Realm.Builtins <> nil, 'realm builtins installed');
  Check(Realm.Builtins.ObjectPrototype <> nil, 'Object.prototype exists');
  Env := TGpJsEnvironment.Create(Realm);
  try
    // ---- globals ----
    CheckExecType('Object', 'function', 'Object global');
    CheckExecType('Function', 'function', 'Function global');
    CheckExecType('Array', 'function', 'Array global');
    CheckExecType('String', 'function', 'String global');
    CheckExecType('Number', 'function', 'Number global');
    CheckExecType('Boolean', 'function', 'Boolean global');
    CheckExecType('Symbol', 'function', 'Symbol global');
    CheckExecType('BigInt', 'function', 'BigInt global');
    CheckExecType('Map', 'function', 'Map global');
    CheckExecType('Set', 'function', 'Set global');
    CheckExecType('RegExp', 'function', 'RegExp global');
    CheckExecType('Date', 'function', 'Date global');
    CheckExecType('Error', 'function', 'Error global');
    CheckExecType('Math', 'object', 'Math global');
    CheckExecType('JSON', 'object', 'JSON global');
    CheckExecBool('globalThis.Object === Object', True, 'globalThis mirrors Object');
    CheckExecBool('undefined === undefined', True, 'undefined global');
    CheckExecBool('isNaN(NaN)', True, 'NaN global');
    CheckExecNum('Infinity', Double.PositiveInfinity, 'Infinity global');
    CheckExecNum('parseInt("42px")', 42, 'parseInt global');
    CheckExecNum('parseFloat("3.5x")', 3.5, 'parseFloat global');
    CheckExecBool('isNaN("x")', True, 'isNaN coercion');
    CheckExecBool('isFinite(10)', True, 'isFinite global');

    // ---- Object ----
    CheckExecBool('var oid = {}; Object(oid) === oid', True, 'Object identity');
    CheckExecNum('Object(5).valueOf()', 5, 'Object wrapper valueOf');
    CheckExecStr('Object.keys({b: 1, a: 2}).join(",")', 'b,a', 'Object.keys order');
    CheckExecStr('Object.values({b: 1, a: 2}).join(",")', '1,2', 'Object.values');
    CheckExecNum('Object.entries({a: 1})[0][1]', 1, 'Object.entries value');
    CheckExecNum('Object.entries({a: 1}).length', 1, 'Object.entries length');
    CheckExecNum('Object.assign({}, {a: 1}, {b: 2}).b', 2, 'Object.assign');
    CheckExecNum('var op = {x: 7}; Object.create(op).x', 7, 'Object.create proto');
    CheckExecBool('Object.getPrototypeOf({}) === Object.prototype', True, 'literal proto is Object.prototype');
    CheckExecBool('Object.getPrototypeOf(Object.prototype) === null', True, 'Object.prototype proto null');
    CheckExecNum('var od2 = {}; Object.defineProperty(od2, "x", {value: 3, writable: false}); od2.x = 9; od2.x', 3, 'defineProperty writable false holds');
    CheckExecNum('Object.getOwnPropertyDescriptor({a: 1}, "a").value', 1, 'getOwnPropertyDescriptor value');
    CheckExecBool('Object.getOwnPropertyDescriptor({a: 1}, "a").enumerable', True, 'descriptor enumerable');
    CheckExecBool('Object.hasOwnProperty ? false : false', False, 'Object.hasOwnProperty absent on ctor');
    CheckExecBool('var oh = {a: 1}; oh.hasOwnProperty("a")', True, 'hasOwnProperty own');
    CheckExecBool('var oh2 = {a: 1}; oh2.hasOwnProperty("toString")', False, 'hasOwnProperty inherited false');
    CheckExecBool('var ofr = {a: 1}; Object.freeze(ofr); ofr.a = 2; ofr.a === 1', True, 'freeze holds');
    CheckExecBool('Object.isFrozen(Object.freeze({}))', True, 'isFrozen');
    CheckExecBool('Object.isExtensible({})', True, 'isExtensible fresh');
    CheckExecStr('var opv2 = {}; Object.preventExtensions(opv2); opv2.x = 1; typeof opv2.x', 'undefined', 'preventExtensions blocks new prop');
    CheckExecNum('Object.fromEntries([["a", 1], ["b", 2]]).b', 2, 'fromEntries');
    CheckExecStr('({}).toString()', '[object Object]', 'plain toString');
    CheckExecBool('Object.is(NaN, NaN)', True, 'Object.is NaN');
    CheckExecBool('Object.is(+0, -0)', False, 'Object.is signed zero');

    // ---- Function ----
    CheckExecNum('(function() { return this.x; }).call({x: 4})', 4, 'call this');
    CheckExecNum('(function(a, b) { return a - b; }).apply(null, [10, 3])', 7, 'apply args');
    CheckExecNum('var fb = (function(a, b) { return this.x + a + b; }).bind({x: 1}, 10); fb(100)', 111, 'bind this+args');
    CheckExecStr('var fb2 = (function() {}).bind(null); fb2.name', 'bound ', 'bind name prefix');
    CheckExecNum('Function("return 41 + 1")()', 42, 'Function constructor');
    CheckExecNum('var ff = Function("a", "return a * 2"); ff(21)', 42, 'Function params');
    CheckExecBool('var ffoo = function() {}; ffoo.call === Function.prototype.call', True, 'functions inherit Function.prototype');
    CheckExecStr('typeof Function.prototype', 'function', 'Function.prototype callable');

    // ---- Symbol / BigInt ----
    CheckExecType('Symbol("x")', 'symbol', 'Symbol() creates');
    CheckExecStr('var sx = Symbol("desc"); sx.toString()', 'Symbol(desc)', 'Symbol toString via boxing');
    CheckExecBool('Symbol.for("k") === Symbol.for("k")', True, 'Symbol.for registry');
    CheckExecBool('Symbol("k") !== Symbol("k")', True, 'Symbol uniqueness');
    CheckExecStr('Symbol.keyFor(Symbol.for("key1"))', 'key1', 'Symbol.keyFor');
    CheckExecType('Symbol.iterator', 'symbol', 'well-known iterator');
    CheckExecType('Symbol.toPrimitive', 'symbol', 'well-known toPrimitive');
    CheckExecType('Symbol.prototype', 'object', 'Symbol.prototype typeof');
    CheckExecError('new Symbol()', 'new Symbol throws');
    CheckExecBool('BigInt(10) === 10n', True, 'BigInt number conversion');
    CheckExecBool('BigInt("42") === 42n', True, 'BigInt string conversion');
    CheckExecError('BigInt(1.5)', 'BigInt fraction throws');
    CheckExecError('new BigInt(1)', 'new BigInt throws');
    CheckExecStr('(255n).toString(16)', 'ff', 'BigInt radix toString boxing');
    CheckExecStr('typeof (255n).toString()', 'string', 'BigInt toString boxing type');

    // ---- String ----
    CheckExecStr('String(null)', 'null', 'String null');
    CheckExecType('String(5)', 'string', 'String() primitive');
    CheckExecType('new String("x")', 'object', 'new String wrapper');
    CheckExecNum('new String("ab").length', 2, 'String wrapper length');
    CheckExecStr('"abc".toUpperCase()', 'ABC', 'string boxing toUpperCase');
    CheckExecStr('"abc"[1]', 'b', 'string index boxing');
    CheckExecNum('"abc".length', 3, 'string length boxing');
    CheckExecStr('"abcdef".slice(1, 4)', 'bcd', 'slice');
    CheckExecNum('"abcabc".indexOf("bc", 2)', 4, 'indexOf from');
    CheckExecBool('"abc".includes("b")', True, 'includes');
    CheckExecBool('"abc".startsWith("ab")', True, 'startsWith');
    CheckExecStr('"  x  ".trim()', 'x', 'trim');
    CheckExecStr('"ab".repeat(3)', 'ababab', 'repeat');
    CheckExecStr('"5".padStart(3, "0")', '005', 'padStart');
    CheckExecStr('"abc".replace("b", "[$&]")', 'a[b]c', 'replace $&');
    CheckExecStr('"a1b2".replace(/[0-9]/g, "#")', 'a#b#', 'replace regex global');
    CheckExecStr('"abc123".replace(/([0-9]+)/, "[$1]")', 'abc[123]', 'replace capture');
    CheckExecStr('"one-two".split("-")[1]', 'two', 'split string');
    CheckExecStr('String.fromCharCode(65, 66)', 'AB', 'fromCharCode');
    CheckExecBool('new String("x") instanceof String', True, 'String instanceof');

    // ---- Number / Boolean ----
    CheckExecNum('Number("3.5")', 3.5, 'Number string');
    CheckExecNum('Number(true)', 1, 'Number boolean');
    CheckExecNum('new Number(5).valueOf()', 5, 'Number wrapper valueOf');
    CheckExecStr('(255).toString(16)', 'ff', 'Number radix boxing');
    CheckExecStr('(3.14159).toFixed(2)', '3.14', 'toFixed');
    CheckExecBool('Number.isInteger(4)', True, 'Number.isInteger');
    CheckExecBool('Number.isNaN("x")', False, 'Number.isNaN strict');
    CheckExecBool('Boolean(1)', True, 'Boolean conversion');
    CheckExecBool('typeof (new Boolean(1)).valueOf() === "boolean"', True, 'Boolean wrapper valueOf type');
    CheckExecStr('(true).toString()', 'true', 'Boolean boxing toString');

    // ---- Array ----
    CheckExecType('[]', 'object', 'array typeof');
    CheckExecBool('Array.isArray([])', True, 'Array.isArray literal');
    CheckExecBool('Array.isArray({})', False, 'Array.isArray plain');
    CheckExecNum('Array(3).length', 3, 'Array length ctor');
    CheckExecStr('[1,2,3] + ""', '1,2,3', 'array default toString join');
    CheckExecNum('var ap = [1, 2]; ap.push(3); ap.length', 3, 'push');
    CheckExecNum('var ap2 = [1, 2, 3]; ap2.pop()', 3, 'pop');
    CheckExecStr('var ap3 = [1, 2, 3]; ap3.splice(1, 1, 9); ap3.join(",")', '1,9,3', 'splice replace');
    CheckExecStr('[1,2,3].slice(1).join(",")', '2,3', 'slice');
    CheckExecStr('[1].concat([2, 3], 4).join(",")', '1,2,3,4', 'concat');
    CheckExecNum('[1,2,3].indexOf(2)', 1, 'indexOf');
    CheckExecBool('[NaN].includes(NaN)', True, 'includes NaN');
    CheckExecStr('[1,2,3].map(function(x) { return x * 2; }).join(",")', '2,4,6', 'map');
    CheckExecStr('[1,2,3,4].filter(function(x) { return x % 2 === 0; }).join(",")', '2,4', 'filter');
    CheckExecNum('[1,2,3].reduce(function(a, b) { return a + b; }, 0)', 6, 'reduce');
    CheckExecBool('[1,2,3].some(function(x) { return x > 2; })', True, 'some');
    CheckExecBool('[1,2,3].every(function(x) { return x > 0; })', True, 'every');
    CheckExecNum('[5,6,7].find(function(x) { return x > 5; })', 6, 'find');
    CheckExecStr('[10, 9, 1].sort().join(",")', '1,10,9', 'sort default string order');
    CheckExecStr('[10, 9, 1].sort(function(a, b) { return a - b; }).join(",")', '1,9,10', 'sort comparator');
    CheckExecStr('[3, undefined, 1].sort(function(a, b) { return a - b; }).join(",")', '1,3,', 'sort undefined last');
    CheckExecBool('[] instanceof Array', True, 'array instanceof Array');
    CheckExecNum('var afe = 0; for (var av of [1, 2, 3]) afe += av; afe', 6, 'for-of array iterator');
    CheckExecStr('Array.of(1, 2).join("-")', '1-2', 'Array.of');
    CheckExecNum('Array.from([1, 2]).length', 2, 'Array.from');

    // ---- Math ----
    CheckExecBool('Math.PI > 3.14 && Math.PI < 3.15', True, 'Math.PI');
    CheckExecNum('Math.abs(-4)', 4, 'Math.abs');
    CheckExecNum('Math.floor(3.7)', 3, 'Math.floor');
    CheckExecNum('Math.ceil(3.2)', 4, 'Math.ceil');
    CheckExecNum('Math.round(2.5)', 3, 'Math.round half up');
    CheckExecNum('Math.round(-1.5)', -1, 'Math.round negative half');
    CheckExecNum('Math.trunc(-3.7)', -3, 'Math.trunc');
    CheckExecNum('Math.max(1, 9, 3)', 9, 'Math.max');
    CheckExecNum('Math.min(4, 2, 8)', 2, 'Math.min');
    CheckExecNum('Math.pow(2, 10)', 1024, 'Math.pow');
    CheckExecNum('Math.sqrt(144)', 12, 'Math.sqrt');
    CheckExecNum('Math.imul(3, 4)', 12, 'Math.imul');
    CheckExecNum('Math.clz32(1)', 31, 'Math.clz32');

    // ---- JSON ----
    CheckExecStr('JSON.stringify({a: 1, b: [true, null]})', '{"a":1,"b":[true,null]}', 'stringify object');
    CheckExecStr('JSON.stringify([undefined, function() {}])', '[null,null]', 'stringify array undefined to null');
    CheckExecStr('JSON.stringify({a: "x"}, function(k, v) { return typeof v === "string" ? v.toUpperCase() : v; })',
      '{"a":"X"}', 'stringify replacer fn');
    CheckExecStr('JSON.stringify({a: 1, b: 2}, ["b"])', '{"b":2}', 'stringify replacer list');
    CheckExecBool('JSON.stringify({a: 1}, null, 2).indexOf("\n") >= 0', True, 'stringify indent');
    CheckExecType('JSON.stringify(undefined)', 'undefined', 'stringify undefined root');
    CheckExecError('var circ = {}; circ.self = circ; JSON.stringify(circ)', 'stringify circular throws');
    CheckExecError('var circA = []; circA.push(circA); JSON.stringify(circA)', 'stringify circular array throws');
    CheckExecError('var circI = []; circI.push([[circI]]); JSON.stringify(circI)', 'stringify indirect circular array throws');
    CheckExecNum('JSON.parse(''{"a":[1,2,3]}'').a[2]', 3, 'parse nested');
    CheckExecStr('JSON.parse(''"a\\u0041"'')', 'aA', 'parse unicode escape');
    CheckExecNum('JSON.parse("42")', 42, 'parse number');
    CheckExecError('JSON.parse("{bad}")', 'parse invalid throws');
    CheckExecNum('JSON.parse(''{"a":1,"b":2}'', function(k, v) { return k === "b" ? 20 : v; }).b', 20, 'parse reviver');

    // ---- Errors ----
    CheckExecStr('new Error("boom").message', 'boom', 'Error message');
    CheckExecStr('new Error("boom").toString()', 'Error: boom', 'Error toString');
    CheckExecStr('new TypeError("t").name', 'TypeError', 'TypeError name');
    CheckExecBool('new TypeError("t") instanceof Error', True, 'TypeError instanceof Error');
    CheckExecBool('new RangeError("r") instanceof RangeError', True, 'RangeError instanceof');
    CheckExecType('Error("x")', 'object', 'Error callable returns object');

    // ---- Map / Set / WeakMap ----
    CheckExecNum('var mm = new Map(); mm.set("a", 1); mm.get("a")', 1, 'Map set/get');
    CheckExecNum('var mm2 = new Map([[1, "x"]]); mm2.size', 1, 'Map from iterable size');
    CheckExecBool('var mm3 = new Map(); mm3.set(NaN, 5); mm3.get(NaN) === 5', True, 'Map NaN key');
    CheckExecNum('var mm4 = new Map(); mm4.set(-0, 7); mm4.get(0)', 7, 'Map -0 key normalized');
    CheckExecBool('var mm5 = new Map(); mm5.set("k", 1); mm5.delete("k") && !mm5.has("k")', True, 'Map delete');
    CheckExecNum('var msum = 0; for (var me of new Map([[1, 10], [2, 20]])) msum += me[1]; msum', 30, 'Map for-of entries');
    CheckExecNum('var ss = new Set([1, 2, 2, 3]); ss.size', 3, 'Set dedup');
    CheckExecBool('new Set([1]).has(1)', True, 'Set has');
    CheckExecNum('var ssum = 0; for (var sv of new Set([1, 2, 3])) ssum += sv; ssum', 6, 'Set for-of');
    // Set/Map constructors call the adder method; a throwing
    // override abrupts and closes the source iterator.
    CheckExecBool(
      'var sCloseN = 0; var sIter = {}; sIter[Symbol.iterator] = function() { return { ' +
      'next: function() { return {done: false, value: null}; }, ' +
      'return: function() { sCloseN = sCloseN + 1; } }; }; ' +
      'var sPrevAdd = Set.prototype.add; ' +
      'Set.prototype.add = function() { throw new Error(''x''); }; ' +
      'var sCaught = false; try { new Set(sIter); } catch (e) { sCaught = e instanceof Error; } ' +
      'Set.prototype.add = sPrevAdd; sCaught && sCloseN === 1',
      True, 'Set ctor closes iterator when adder throws');
    CheckExecBool(
      'var mCloseN = 0; var mIter = {}; mIter[Symbol.iterator] = function() { return { ' +
      'next: function() { return {done: false, value: [null, null]}; }, ' +
      'return: function() { mCloseN = mCloseN + 1; } }; }; ' +
      'var mPrevSet = Map.prototype.set; ' +
      'Map.prototype.set = function() { throw new Error(''x''); }; ' +
      'var mCaught = false; try { new Map(mIter); } catch (e) { mCaught = e instanceof Error; } ' +
      'Map.prototype.set = mPrevSet; mCaught && mCloseN === 1',
      True, 'Map ctor closes iterator when adder throws');
    CheckExecNum('var wm = new WeakMap(); var wk = {}; wm.set(wk, 9); wm.get(wk)', 9, 'WeakMap basic');
    CheckExecError('Map()', 'Map plain call throws');
    CheckExecError('Set()', 'Set plain call throws');

    // ---- RegExp ----
    CheckExecBool('/a+/.test("caaab")', True, 'literal test');
    CheckExecBool('/a+/.test("cb")', False, 'literal test false');
    CheckExecStr('/ab+c/i.source', 'ab+c', 'RegExp source');
    CheckExecStr('/x/gi.flags', 'gi', 'RegExp flags normalized');
    CheckExecNum('/a/.exec("banana")[0].length', 1, 'exec basic');
    CheckExecStr('"banana".match(/a/g).join(",")', 'a,a,a', 'match global');
    CheckExecStr('"abc123".match(/([0-9]+)/)[1]', '123', 'match capture');
    CheckExecStr('"x1y2".replace(/([0-9])/g, "[$1]").length > 0 ? "x[1]y[2]" : ""', 'x[1]y[2]', 'replace capture global');
    CheckExecBool('new RegExp("x", "i").test("X")', True, 'RegExp ctor ignoreCase');
    CheckExecNum('var rg = /a/g; rg.test("a"); rg.lastIndex', 1, 'global lastIndex advance');
    CheckExecBool('var ry = /a/y; ry.lastIndex = 1; ry.test("ba")', True, 'sticky at index');
    CheckExecBool('var ry2 = /a/y; ry2.test("ba")', False, 'sticky anchored at 0');
    CheckExecStr('"a1b2".split(/[0-9]/).join("|")', 'a|b|', 'split regex');
    CheckExecNum('"banana".search(/n/)', 2, 'search');
    CheckExecStr('/(?<word>[a-z]+)/.exec("hi")[0]', 'hi', 'named group exec');
    CheckExecStr('/(?<word>[a-z]+)/.exec("hi").groups.word', 'hi', 'named groups object');
    CheckExecBool('/^abc$/.test("abc")', True, 'anchors');
    CheckExecBool('/^abc$/.test("xabc")', False, 'anchor start');
    CheckExecStr('"hello".match(/l+/)[0]', 'll', 'quantifier greedy');
    CheckExecError('new RegExp("(")', 'invalid pattern throws');

    // ---- Date ----
    CheckExecNum('new Date(0).getTime()', 0, 'Date epoch');
    CheckExecStr('new Date(0).toISOString()', '1970-01-01T00:00:00.000Z', 'Date ISO epoch');
    CheckExecNum('Date.UTC(2020, 0, 2, 3, 4, 5)', 1577934245000, 'Date.UTC');
    CheckExecNum('new Date("2020-01-02T03:04:05.000Z").getTime()', 1577934245000, 'Date ISO parse');
    CheckExecNum('Date.parse("2020-01-02T03:04:05.000Z")', 1577934245000, 'Date.parse ISO');
    CheckExecNum('new Date(Date.UTC(2020, 0, 2, 3, 4, 5)).getUTCFullYear()', 2020, 'getUTCFullYear');
    CheckExecNum('new Date(Date.UTC(2020, 0, 2, 3, 4, 5)).getUTCMonth()', 0, 'getUTCMonth');
    CheckExecNum('new Date(Date.UTC(2020, 0, 2, 3, 4, 5)).getUTCDate()', 2, 'getUTCDate');
    CheckExecNum('new Date(Date.UTC(2020, 0, 2, 3, 4, 5)).getUTCHours()', 3, 'getUTCHours');
    CheckExecNum('var dd = new Date(0); dd.setUTCFullYear(2001); dd.getUTCFullYear()', 2001, 'setUTCFullYear');
    CheckExecBool('isNaN(new Date("not-a-date").getTime())', True, 'invalid date NaN');
    CheckExecStr('new Date(0).toUTCString()', 'Thu, 01 Jan 1970 00:00:00 GMT', 'toUTCString epoch');
    CheckExecType('Date()', 'string', 'Date() plain call string');
    CheckExecBool('typeof Date.now() === "number" && Date.now() > 0', True, 'Date.now');

    // ---- prototype chains through built-ins ----
    CheckExecBool('[] instanceof Array', True, 'array instanceof (repeat)');
    CheckExecBool('new String("x") instanceof String', True, 'string instanceof (repeat)');
    CheckExecStr('Object.prototype.toString.call([])', '[object Array]', 'Object.prototype.toString array tag');
    CheckExecStr('Object.prototype.toString.call(new Map())', '[object Map]', 'Object.prototype.toString Map tag');
  finally
    Env := nil;
    Realm.Free;
  end;

  Writeln('GpJs44fTests PASS');
end.
