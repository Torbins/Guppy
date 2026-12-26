{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpJs65eTests;

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

{ PLAN 65.e: Map/Set - @@species accessor, constructor lengths,
  @@toStringTag/@@iterator property shapes, live [[MapData]]/
  [[SetData]] lists (delete/clear preserve the list, iterators and
  forEach walk it live), and iterator-close on adder failure. }

uses
  System.SysUtils,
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

procedure CheckDesc(const AObjExpr, AKeyExpr, AValueExpr, AName: string);
begin
  CheckExecBool(
    'var d65e = Object.getOwnPropertyDescriptor(' + AObjExpr + ', ' +
    AKeyExpr + '); d65e && d65e.value === ' + AValueExpr +
    ' && d65e.writable === false && d65e.enumerable === false &&' +
    ' d65e.configurable === true',
    True, AName);
end;

begin
  ReportMemoryLeaksOnShutdown := True;
  Realm := TGpJsRealm.Create;
  Env := TGpJsEnvironment.Create(Realm);

  // ---- constructor lengths are 0 ----
  CheckExecBool(
    'var ld = Object.getOwnPropertyDescriptor(Map, ''length'');' +
    ' ld.value === 0 && ld.writable === false && ld.enumerable === false &&' +
    ' ld.configurable === true && Map.length === 0',
    True, 'Map.length 0 descriptor');
  CheckExecBool('Set.length === 0 && WeakMap.length === 0 &&' +
    ' WeakSet.length === 0', True, 'Set/WeakMap/WeakSet.length 0');

  // ---- @@species accessor (Map and Set only) ----
  CheckExecBool(
    'var ms = Object.getOwnPropertyDescriptor(Map, Symbol.species);' +
    ' ms && typeof ms.get === ''function'' && ms.set === undefined &&' +
    ' ms.get.name === ''get [Symbol.species]'' && ms.get.length === 0 &&' +
    ' ms.enumerable === false && ms.configurable === true',
    True, 'Map @@species descriptor');
  CheckExecBool(
    'var ss65 = Object.getOwnPropertyDescriptor(Set, Symbol.species);' +
    ' ss65 && typeof ss65.get === ''function'' && ss65.set === undefined &&' +
    ' ss65.get.name === ''get [Symbol.species]'' && ss65.get.length === 0 &&' +
    ' ss65.enumerable === false && ss65.configurable === true',
    True, 'Set @@species descriptor');
  CheckExecBool(
    'var thisVal65 = {}; var mGet = Object.getOwnPropertyDescriptor(Map, Symbol.species).get;' +
    ' mGet.call(thisVal65) === thisVal65',
    True, 'Map @@species returns this');
  CheckExecBool(
    'var sGet65 = Object.getOwnPropertyDescriptor(Set, Symbol.species).get;' +
    ' sGet65.call(thisVal65) === thisVal65 && Map[Symbol.species] === Map &&' +
    ' Set[Symbol.species] === Set',
    True, 'Set @@species returns this');
  CheckExecBool(
    'var wsd = Object.getOwnPropertyDescriptor(WeakMap, Symbol.species);' +
    ' !wsd && !Object.getOwnPropertyDescriptor(WeakSet, Symbol.species)',
    True, 'WeakMap/WeakSet have no @@species');

  // ---- @@toStringTag / @@iterator property shapes ----
  CheckDesc('Map.prototype', 'Symbol.toStringTag', '''Map''',
    'Map.prototype @@toStringTag descriptor');
  CheckDesc('Set.prototype', 'Symbol.toStringTag', '''Set''',
    'Set.prototype @@toStringTag descriptor');
  CheckDesc('WeakMap.prototype', 'Symbol.toStringTag', '''WeakMap''',
    'WeakMap.prototype @@toStringTag descriptor');
  CheckDesc('WeakSet.prototype', 'Symbol.toStringTag', '''WeakSet''',
    'WeakSet.prototype @@toStringTag descriptor');
  CheckExecBool(
    'Map.prototype[Symbol.iterator] === Map.prototype.entries &&' +
    ' Set.prototype[Symbol.iterator] === Set.prototype.values',
    True, '@@iterator identity');
  CheckExecBool(
    'var id = Object.getOwnPropertyDescriptor(Map.prototype, Symbol.iterator);' +
    ' id.writable === true && id.enumerable === false && id.configurable === true',
    True, 'Map.prototype @@iterator descriptor');
  CheckExecBool(
    'Object.prototype.toString.call(new Map()) === ''[object Map]'' &&' +
    ' Object.prototype.toString.call(new Set()) === ''[object Set]''',
    True, 'Object.prototype.toString tags');

  // ---- size counts present records (delete/clear/re-add) ----
  CheckExecBool(
    'var msz = new Map([[1, 1], [2, 2], [3, 3]]); msz.delete(2);' +
    ' var sz1 = msz.size; msz.delete(2); var sz2 = msz.size;' +
    ' msz.set(2, 22); var sz3 = msz.size; msz.clear();' +
    ' sz1 === 2 && sz2 === 2 && sz3 === 3 && msz.size === 0 && !msz.has(1)',
    True, 'Map size after delete/clear/re-add');
  CheckExecBool(
    'var ssz = new Set([1, 2, 3]); ssz.delete(2); ssz.add(2); ssz.add(2);' +
    ' var ss1 = ssz.size; ssz.clear();' +
    ' ss1 === 3 && ssz.size === 0 && !ssz.has(2)',
    True, 'Set size after delete/clear/re-add');

  // ---- delete and clear preserve the data list ----
  CheckExecBool(
    'var md = new Map([[''a'', 1], [''b'', 2], [''c'', 3]]);' +
    ' var ed = md.entries(); ed.next(); md.delete(''b''); var nd = ed.next();' +
    ' var nd2 = ed.next();' +
    ' nd.value[0] === ''c'' && nd.value[1] === 3 && nd.done === false &&' +
    ' nd2.value === undefined && nd2.done === true',
    True, 'Map delete does not break iterators');
  CheckExecBool(
    'var mc = new Map([[1, 1], [2, 2], [3, 3]]); var ec = mc.entries();' +
    ' ec.next(); mc.clear(); var nc = ec.next();' +
    ' nc.value === undefined && nc.done === true',
    True, 'Map clear preserves list for live iterator');
  CheckExecBool(
    'var sc = new Set([1, 2, 3]); var esc = sc.values(); esc.next();' +
    ' sc.clear(); var nsc = esc.next();' +
    ' nsc.value === undefined && nsc.done === true',
    True, 'Set clear preserves list for live iterator');

  // ---- live iterators: added before done, not after done ----
  CheckExecBool(
    'var ml = new Map(); ml.set(1, 11); ml.set(2, 22);' +
    ' var il = ml[Symbol.iterator](); var r1 = il.next(); ml.set(3, 33);' +
    ' var r2 = il.next(); var r3 = il.next(); var r4 = il.next();' +
    ' ml.set(4, 44); var r5 = il.next();' +
    ' r1.value[0] === 1 && r2.value[0] === 2 && r3.value[0] === 3 &&' +
    ' r3.value[1] === 33 && r4.done === true && r5.done === true &&' +
    ' r5.value === undefined',
    True, 'Map iterator live additions stop at done');
  CheckExecBool(
    'var sl = new Set(); sl.add(1); sl.add(2); var isl = sl.values();' +
    ' var s1 = isl.next(); sl.add(3); var s2 = isl.next();' +
    ' var s3 = isl.next(); var s4 = isl.next(); sl.add(4);' +
    ' var s5 = isl.next();' +
    ' s1.value === 1 && s2.value === 2 && s3.value === 3 &&' +
    ' s4.done === true && s5.done === true && s4.value === undefined',
    True, 'Set iterator live additions stop at done');
  CheckExecBool(
    'var mk = new Map([[''a'', 1], [''b'', 2]]); var ik = mk.keys();' +
    ' var k1 = ik.next(); mk.delete(''b''); mk.set(''b'', 22);' +
    ' var k2 = ik.next(); var k3 = ik.next();' +
    ' k1.value === ''a'' && k2.value === ''b'' && k3.done === true',
    True, 'Map keys iterator skips tombstone, visits re-added');
  CheckExecBool(
    'var se = new Set([1, 2]); var ie = se.entries(); var e1 = ie.next();' +
    ' e1.value[0] === 1 && e1.value[1] === 1 && e1.value.length === 2 &&' +
    ' Object.prototype.toString.call(ie) === ''[object Set Iterator]''',
    True, 'Set entries iterator pairs and tag');

  // ---- forEach live semantics ----
  CheckExecBool(
    'var mf = new Map(); mf.set(''foo'', 0); mf.set(''bar'', 1);' +
    ' var cntF = 0; var resF = [];' +
    ' mf.forEach(function(v, k) { if (cntF === 0) mf.delete(''bar'');' +
    ' resF.push(k); cntF++; });' +
    ' cntF === 1 && resF[0] === ''foo''',
    True, 'Map forEach skips entries deleted during call');
  CheckExecBool(
    'var ma = new Map(); ma.set(''foo'', 0); ma.set(''bar'', 1);' +
    ' var cntA = 0; var resA = [];' +
    ' ma.forEach(function(v, k) { if (cntA === 0) ma.set(''baz'', 2);' +
    ' resA.push(k); cntA++; });' +
    ' cntA === 3 && ma.size === 3 && resA[0] === ''foo'' &&' +
    ' resA[1] === ''bar'' && resA[2] === ''baz''',
    True, 'Map forEach visits entries added during call');
  CheckExecBool(
    'var mr = new Map(); mr.set(''foo'', 0); mr.set(''bar'', 1);' +
    ' var cntR = 0; var resR = [];' +
    ' mr.forEach(function(v, k) { if (cntR === 0) {' +
    '   mr.delete(''foo''); mr.set(''foo'', ''baz''); }' +
    ' resR.push(k + '':'' + v); cntR++; });' +
    ' cntR === 3 && mr.size === 2 && resR[0] === ''foo:0'' &&' +
    ' resR[1] === ''bar:1'' && resR[2] === ''foo:baz''',
    True, 'Map forEach deleted-then-readded revisited at end');
  CheckExecBool(
    'var mu = new Map([[1, ''old''], [2, ''two'']]); var resU = [];' +
    ' mu.forEach(function(v, k) { if (k === 1) mu.set(2, ''new'');' +
    ' resU.push(v); });' +
    ' resU[0] === ''old'' && resU[1] === ''new''',
    True, 'Map forEach reads updated value of pending entry');
  CheckExecBool(
    'var sf = new Set([1]); var exF = [1, 2, 3]; var okF = true;' +
    ' sf.forEach(function(v, e, s) { if (v === 1) s.add(2);' +
    ' if (v === 2) s.add(3);' +
    ' if (v !== exF.shift() || e !== v || s !== sf) okF = false; });' +
    ' okF && exF.length === 0',
    True, 'Set forEach visits entries added during call');
  CheckExecBool(
    'var sr = new Set([1, 2, 3]); var exR = [1, 2, 3, 1]; var okR = true;' +
    ' sr.forEach(function(v) { if (v === 2) sr.delete(1);' +
    ' if (v === 3) sr.add(1); if (v !== exR.shift()) okR = false; });' +
    ' okR && exR.length === 0',
    True, 'Set forEach revisits deleted-then-readded');
  CheckExecBool(
    'var sd = new Set([1, 2, 3]); var exD = [1, 3, 2]; var okD = true;' +
    ' sd.forEach(function(v) { if (v === 1) sd.delete(2);' +
    ' if (v === 3) sd.add(2); if (v !== exD.shift()) okD = false; });' +
    ' okD && exD.length === 0',
    True, 'Set forEach not-yet-visited delete-then-readd');

  // ---- iterator close on adder failure (Map and Set) ----
  CheckExecBool(
    'var sentinel65 = {tag: ''boom''}; var close65 = 0; var caught65 = null;' +
    ' var iter65 = {}; iter65[Symbol.iterator] = function() {' +
    ' return { next: function() { return {value: [], done: false}; },' +
    ' return: function() { close65 += 1; } }; };' +
    ' var savedSet65 = Map.prototype.set;' +
    ' Map.prototype.set = function() { throw sentinel65; };' +
    ' try { new Map(iter65); } catch (e) { caught65 = e; }' +
    ' Map.prototype.set = savedSet65;' +
    ' caught65 === sentinel65 && close65 === 1',
    True, 'Map iterator closed on set failure, original thrown');
  CheckExecBool(
    'var sentinel66 = {tag: ''boom2''}; var caught66 = null;' +
    ' var iter66 = {}; iter66[Symbol.iterator] = function() {' +
    ' return { next: function() { return {value: [], done: false}; },' +
    ' return: function() { throw new TypeError(''ignore''); } }; };' +
    ' var savedSet66 = Map.prototype.set;' +
    ' Map.prototype.set = function() { throw sentinel66; };' +
    ' try { new Map(iter66); } catch (e) { caught66 = e; }' +
    ' Map.prototype.set = savedSet66;' +
    ' caught66 === sentinel66',
    True, 'Map close failure does not replace set failure');
  CheckExecBool(
    'var sentinel67 = {tag: ''boom3''}; var close67 = 0; var caught67 = null;' +
    ' var iter67 = {}; iter67[Symbol.iterator] = function() {' +
    ' return { next: function() { return {value: null, done: false}; },' +
    ' return: function() { close67 += 1; } }; };' +
    ' var savedAdd67 = Set.prototype.add;' +
    ' Set.prototype.add = function() { throw sentinel67; };' +
    ' try { new Set(iter67); } catch (e) { caught67 = e; }' +
    ' Set.prototype.add = savedAdd67;' +
    ' caught67 === sentinel67 && close67 === 1',
    True, 'Set iterator closed on add failure, original thrown');
  CheckExecBool(
    'var iterMiss = {}; var missDone = false;' +
    ' iterMiss[Symbol.iterator] = function() { return {' +
    ' next: function() { if (missDone) return {value: undefined, done: true};' +
    ' missDone = true; return {value: [], done: false}; } }; };' +
    ' var mm65 = new Map(iterMiss);' +
    ' mm65.size === 1 && mm65.has(undefined) && mm65.get(undefined) === undefined',
    True, 'Map ctor missing 0/1 entry reads undefined');

  // ---- iterator prototypes and Set.keys identity ----
  CheckExecBool(
    'Set.prototype.keys === Set.prototype.values &&' +
    ' Set.prototype.keys.name === ''values''',
    True, 'Set.prototype.keys is values');
  CheckExecBool(
    'var mip = Object.getPrototypeOf(new Map().entries());' +
    ' var mid = Object.getOwnPropertyDescriptor(mip, Symbol.toStringTag);' +
    ' mid && mid.value === ''Map Iterator'' && mid.writable === false &&' +
    ' mid.enumerable === false && mid.configurable === true &&' +
    ' mip.next.name === ''next'' && mip.next.length === 0',
    True, 'MapIteratorPrototype tag and next shape');
  CheckExecBool(
    'var sip = Object.getPrototypeOf(new Set().values());' +
    ' var sid = Object.getOwnPropertyDescriptor(sip, Symbol.toStringTag);' +
    ' sid && sid.value === ''Set Iterator'' && sid.writable === false &&' +
    ' sid.enumerable === false && sid.configurable === true &&' +
    ' sip.next.name === ''next'' && sip.next.length === 0',
    True, 'SetIteratorPrototype tag and next shape');
  CheckExecBool(
    'var it65 = new Map([[1, 2]]).entries();' +
    ' !Object.prototype.hasOwnProperty.call(it65, ''next'') &&' +
    ' it65[Symbol.iterator]() === it65 &&' +
    ' Object.prototype.toString.call(it65) === ''[object Map Iterator]''',
    True, 'Map iterator instance inherits next/@@iterator');
  CheckExecBool(
    'var it66 = new Set([1]).values();' +
    ' Object.prototype.toString.call(it66) === ''[object Set Iterator]'' &&' +
    ' it66.next().value === 1',
    True, 'Set iterator instance tag and next');

  // ---- WeakMap/WeakSet basics unaffected ----
  CheckExecBool(
    'var wk65 = {}; var wm65 = new WeakMap(); wm65.set(wk65, 42);' +
    ' var ws65 = new WeakSet(); ws65.add(wk65);' +
    ' wm65.get(wk65) === 42 && wm65.has(wk65) && ws65.has(wk65)',
    True, 'WeakMap/WeakSet basic operations');

  Env := nil;
  Realm.Free;

  Writeln('GpJs65eTests PASS');
end.
