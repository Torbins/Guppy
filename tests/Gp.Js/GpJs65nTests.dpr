{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpJs65nTests;

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}

uses
  System.SysUtils,
  Gp.Base in '..\..\src\Gp.Base\Gp.Base.pas',
  Gp.Unicode in '..\..\src\Gp.Base\Gp.Unicode.pas',
  Gp.UnicodeTables in '..\..\src\Gp.Base\Gp.UnicodeTables.pas',
  Gp.Collections in '..\..\src\Gp.Base\Gp.Collections.pas',
  Gp.EventLoop in '..\..\src\Gp.Base\Gp.EventLoop.pas',
  Gp.Js in '..\..\src\Gp.Js\Gp.Js.pas',
  Gp.Js.Value in '..\..\src\Gp.Js\Gp.Js.Value.pas',
  Gp.Js.Parser in '..\..\src\Gp.Js\Gp.Js.Parser.pas',
  Gp.Js.GC in '..\..\src\Gp.Js\Gp.Js.GC.pas',
  Gp.Js.Objects in '..\..\src\Gp.Js\Gp.Js.Objects.pas',
  Gp.Js.Scope in '..\..\src\Gp.Js\Gp.Js.Scope.pas',
  Gp.Js.Realm in '..\..\src\Gp.Js\Gp.Js.Realm.pas',
  Gp.Js.Promise in '..\..\src\Gp.Js\Gp.Js.Promise.pas',
  Gp.Js.Environment in '..\..\src\Gp.Js\Gp.Js.Environment.pas',
  Gp.Js.Functions in '..\..\src\Gp.Js\Gp.Js.Functions.pas',
  Gp.Js.RegExp in '..\..\src\Gp.Js\Gp.Js.RegExp.pas',
  Gp.Js.Evaluator in '..\..\src\Gp.Js\Gp.Js.Evaluator.pas',
  Gp.Js.Builtins in '..\..\src\Gp.Js\Gp.Js.Builtins.pas';

procedure Check(const Name, Source: string; const Env: IGpJsEnvironment);
begin
  var R := TGpJsEvaluator.ExecSource(Source, Env);
  if not R.IsOk then
    raise Exception.Create(Name + ': ' + R.Error.Message);
  if not R.Value.IsBoolean or not R.Value.BooleanValue then
    raise Exception.Create(Name + ': got ' + R.Value.ToJsString);
end;

procedure CheckSyntaxError(const Source: string);
begin
  if TGpJsParser.ParseProgram(Source).IsOk then
    raise Exception.Create('Expected a syntax error: ' + Source);
end;

procedure Run;
begin
  var Realm := TGpJsRealm.Create;
  try
    var Env: IGpJsEnvironment := TGpJsEnvironment.Create(Realm);
    Check('Numeric literals and string conversion',
      '1_500.1_25e-0_2 === 15.00125 && .1_2 === 0.12 && ' +
      '0b10_01 + 0o7_1 + 0xF_f === 321 && 0xFF_FFn === 65_535n && ' +
      '({1_000: true})[1000] && Number.isNaN(Number("1_000"));', Env);
    Check('Large radix literals round once',
      '0x20_0000_0000_0001 === 9007199254740992 && ' +
      '0x20_0000_0000_0003 === 9007199254740996 && ' +
      '0x200_0000_0000_0009 === Number(144115188075855881n);', Env);
    for var Bad in TArray<string>.Create('0_1', '01_2', '1__2', '1_', '0x_FF',
      '0b1_2', '0o1_n', '1e+_2', '1._2', '0_0n') do
      CheckSyntaxError(Bad);
    CheckSyntaxError('"use strict"; with ({}) {}');
    CheckSyntaxError('with ({}) function f() {}');
    Check('Object environment references and receiver',
      'var bindings = {value: 2, read() { return this.value; }};' +
      'var freeValue = 99, seen, fn;' +
      'with (bindings) {' +
      '  fn = () => value;' +
      '  seen = read();' +
      '  value += (bindings[Symbol.unscopables] = {value: true}, 3);' +
      '  delete bindings[Symbol.unscopables];' +
      '}' +
      'seen === 2 && fn() === 5 && freeValue === 99;', Env);
    Check('With closures and eval declarations after a GC boundary',
      'with (bindings) { eval("var saved = value"); }' +
      'with ((bindings)) /x/.test("x") && saved === 5 && fn() === 5;', Env);
    Check('Division following a method named with',
      '({with() { return 12; }}).with() / 3 === 4;', Env);
    Check('With declaration writes to the resolved object',
      'var target = {x: 0, y: 0};' +
      'with (target) {' +
      '  var x = (target[Symbol.unscopables] = {x: true}, 4);' +
      '  for (var y of [5]) {}' +
      '}' +
      'target.x === 4 && target.y === 5 && x === undefined && y === undefined;', Env);
    Check('With throws and completion values',
      'var caught = false;' +
      'try { with (null) {} } catch (e) { caught = e instanceof TypeError; }' +
      'caught && eval("do { with ({}) { 3; break; } } while (false);") === 3;', Env);
    Check('Set-like protocols and early iterator close',
      'let closed = false;' +
      'let other = {size: 1, has() {return false;}, keys() {' +
      '  return {next() {return {value: 3};}, return() {closed = true; return {};}};' +
      '}};' +
      '!new Set([1, 2]).isSupersetOf(other) && closed && ' +
      '[...new Set([1, 2]).symmetricDifference(new Map([[2, 0], [3, 0]]))].join() === "1,3";', Env);
    Check('Upsert re-entry and weak symbols',
      'let map = new Map(), weak = new WeakMap(), key = Symbol();' +
      'let computed = map.getOrInsertComputed(-0, k => {map.set(k, 7); return 9;});' +
      'computed === 9 && map.size === 1 && map.get(0) === 9 && Object.is([...map.keys()][0], 0) && ' +
      'weak.getOrInsert(key, 10) === 10 && weak.has(key) && !weak.has(Symbol.for("weak"));', Env);
    Check('Grouping and parameter defaults',
      'let groups = Object.groupBy(["a", "b"], (s, i = 9) => i ? "__proto__" : s);' +
      'Object.getPrototypeOf(groups) === null && groups.__proto__[0] === "b" && ' +
      'Map.groupBy([1, 2], () => -0).get(0).length === 2 && ' +
      '(function ({x = 3} = {}) {return x;})(undefined) === 3;', Env);
    Check('Later parameters are not initialized during default evaluation',
      'let early = false; var later = 1;' +
      'try { (function(a = later, {later = 3} = {}) {})(); }' +
      'catch (e) { early = e instanceof ReferenceError; } early;', Env);
    Check('Function declarations share the var binding and initialize once',
      '(function () { var f; var first = f(); f = 9;' +
      '  function f() { return 7; } return first === 7 && f === 9;' +
      '})();', Env);
    Check('Parameter closures retain bindings separate from body vars',
      '(function (value = 7, read = () => value) {' +
      '  var value; var initial = value; value = 9;' +
      '  return initial === 7 && value === 9 && read() === 7;' +
      '})();', Env);
    Check('JSON source and raw output',
      'let exact = JSON.parse(''{"n":1.00e2,"n":2.00e2}'', (key, value, {source}) => ' +
      '  key ? JSON.rawJSON(source) : value);' +
      'JSON.isRawJSON(exact.n) && !JSON.isRawJSON({rawJSON: "2.00e2"}) && ' +
      'JSON.stringify(exact) === ''{"n":2.00e2}'';', Env);
    Check('Error brand and captured stack',
      'function failing() { return new TypeError("test"); }' +
      'let err = failing(); let stack = err.stack; err.stack = "overridden";' +
      'Error.isError(err) && !Error.isError(Object.create(err)) && ' +
      'stack.includes("failing") && err.stack === "overridden" && delete err.stack && err.stack === stack;', Env);
    Check('RegExp escaping and UTF-16 match indices',
      'let match = /(?<pair>.)x(?<optional>y)?/du.exec("\u{1f600}x");' +
      'RegExp.escape("a-b\uD800") === "\\x61\\x2db\\ud800" && ' +
      'match.indices[0][1] === 3 && match.indices.groups.pair === match.indices[1] && ' +
      'match.indices[1][1] === 2 && match.indices.groups.optional === undefined;', Env);
    Check('RegExp lookbehind preserves direction and alternation order',
      'let behind = /(?<=([ab]+)([bc]+))$/.exec("abc");' +
      'behind[1] === "a" && behind[2] === "bc" && ' +
      '/(?<=(a|ba))c/.exec("bac")[1] === "a" && ' +
      '/(?<=\1([ab]))c/.exec("bbc")[1] === "b";', Env);
    Check('RegExp Unicode sets and code point matching',
      'let sets = /[[ab]&&[bc]]/v;' +
      'sets.unicodeSets && !sets.unicode && sets.flags === "v" && sets.test("b") && !sets.test("a") && ' +
      '/^.$/v.test("\u{1f600}");', Env);
    CheckSyntaxError('/./uv;');
    Check('RegExp modifiers apply only inside their group',
      'let modified = /^(?i:a(?-i:b))c$/;' +
      'modified.test("Abc") && !modified.test("ABc") && !modified.test("AbC") && ' +
      '!modified.ignoreCase && /(?s-m:.)/.test("\n") && /(?i:\p{Lu})/u.test("a");', Env);
    CheckSyntaxError('/(?i-i:x)/;');
    Check('RegExp Unicode sets match strings in length order and backtrack',
      '/[\q{a|ab}]/v.exec("ab")[0] === "ab" && /^[\q{a|ab}]b$/v.test("ab") && ' +
      '/[[\q{a|ab}]--[a]]/v.exec("ab")[0] === "ab" && /(?<=[\q{ab}])c/v.test("abc") && ' +
      '/^[\q{|ab}]$/v.test("");', Env);
    Check('RegExp duplicate names retain the participating capture and its indices',
      'let named = /(?:(?<x>a)|(?<x>b))+/d.exec("ab");' +
      'named.groups.x === "b" && named.indices.groups.x === named.indices[2] && ' +
      'named[1] === undefined && /^(?:(?:(?<x>a)|(?<x>b))\k<x>){2}$/.test("aabb") && ' +
      '/^\1(a)$/u.test("a");', Env);
    CheckSyntaxError('/(?<x>a)(?:(?<x>b)|c)/;');
    CheckSyntaxError('/[a&&b--c]/v;');
    CheckSyntaxError('/[^^^]/v;');
    CheckSyntaxError('/\p{general_category=Lu}/u;');
    Check('RegExp property names, script extensions and Unicode case closure',
      '/\p{General_Category=Uppercase_Letter}/u.test("\u{10400}") && ' +
      '/\p{Script=Hiragana}/u.test("\u3042") && !/\p{sc=Hira}/u.test("\u30FC") && ' +
      '/\p{scx=Hira}/u.test("\u30FC") && /\P{Lowercase_Letter}/iu.test("a") && ' +
      '!/\P{Lowercase_Letter}/iv.test("a") && /\p{RGI_Emoji}/v.test("\u{1F1FA}\u{1F1F8}");', Env);
    Check('RegExp single-code-point repeats handle long subjects and backtracking',
      'let longLetters = "a".repeat(100000);' +
      '/^\p{Alphabetic}+a$/u.test(longLetters) && ' +
      '/^[a]+?a$/.test(longLetters) && /^a{100000}(?<=a{100000})b$/.test(longLetters + "b") && ' +
      '/^a+(a|b)c$/.exec("aaac")[1] === "a";', Env);
    CheckSyntaxError('class Bad extends (function() { with ({}) {} }()) {}');
    Check('Iterator helpers are lazy and close on completion',
      'let iteratorLog = []; function* items() { try { yield 1; yield 2; yield 3; }' +
      ' finally { iteratorLog.push("closed"); } }' +
      'let transformed = Iterator.from(items()).map((v, i) => { iteratorLog.push(i); return v * 2; })' +
      ' .filter(v => v > 2).take(1);' +
      'iteratorLog.length === 0 && transformed.toArray().join() === "4" && ' +
      'iteratorLog.join() === "0,1,closed" && transformed.next().done;', Env);
    Check('Iterator helpers read next once and short-circuit',
      'let lookup = 0, closed = false;' +
      'let iterator = Iterator.from({ get next() { ++lookup; return () => ({value: 7}); },' +
      ' return() { closed = true; return {}; } });' +
      'iterator.find(v => v === 7) === 7 && lookup === 1 && closed && ' +
      'Iterator.from([1, 2]).flatMap(v => [v, v]).drop(1).reduce((a, b) => a + b) === 5;', Env);
    Check('Iterator sequencing, chunking and keyed zip compose',
      'let groups = Iterator.concat([1, 2], [3, 4, 5]).chunks(2).map(a => a.join()).join("|");' +
      'let rows = Iterator.zipKeyed({a: [1, 2], b: [3]}, {mode: "longest", padding: {b: 9}}).toArray();' +
      'groups === "1,2|3,4|5" && rows.length === 2 && rows[1].a === 2 && rows[1].b === 9 && ' +
      'Object.getPrototypeOf(rows[1]) === null;', Env);
    Check('Destructuring resolves assignment targets before stepping and closes early',
      'let patternEvents = [], patternTarget = {};' +
      'let sequence = {[Symbol.iterator]() { return {' +
      ' get next() { patternEvents.push("lookup"); return () => {' +
      ' patternEvents.push("step"); return {value: 3}; }; },' +
      ' return() { patternEvents.push("close"); return {}; } }; }};' +
      '[patternTarget[(patternEvents.push("key"), "item")]] = sequence;' +
      'patternTarget.item === 3 && patternEvents.join() === "lookup,key,step,close";', Env);
    Check('Destructuring rest creates ordinary writable properties and arrays',
      'let {0: first, ...letters} = "abc"; let [...[nestedItem]] = [12];' +
      'letters[1] = "x";' +
      'first === "a" && letters[1] === "x" && Object.keys(letters).join() === "1,2" && ' +
      'nestedItem === 12 && ((...args) => Array.isArray(args))(0);', Env);
    Check('Prepare collection roots',
      'var retainedGroup = Map.groupBy([{value: 12}], () => 0);' +
      'var retainedIter = new Set().union(new Set([{value: 13}])).values();' +
      'var retainedHelper = Iterator.from([14]).flatMap(v => [{value: v}, {value: v + 1}]);' +
      'var retainedWindow = Iterator.from([{value: 16}, {value: 17}, {value: 18}]).windows(2);' +
      'retainedHelper.next().value.value === 14 && retainedWindow.next().value[1].value === 17;', Env);
    Realm.Heap.AddRoot(Env);
    try
      Realm.Heap.CollectAll;
      Check('Collection data survives an engine GC boundary',
        'retainedGroup.get(0)[0].value === 12 && retainedIter.next().value.value === 13 && ' +
        'retainedHelper.next().value.value === 15 && retainedWindow.next().value[0].value === 17;', Env);
    finally
      Realm.Heap.RemoveRoot(Env);
    end;
    Env := nil;
  finally
    Realm.Free;
  end;
end;

begin
  ReportMemoryLeaksOnShutdown := True;
  try
    Run;
    Writeln('GpJs65nTests PASS');
  except
    on E: Exception do
    begin
      Writeln('FAIL ', E.Message);
      ExitCode := 1;
    end;
  end;
end.
