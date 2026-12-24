{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpJs45Tests;

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

{ 45: TGpJsPromise (then/catch/finally, resolve/reject/all/race/
  allSettled/any, thenable adoption), microtask job ordering on
  the 13.c event loop, async/await, timers, queueMicrotask and
  requestAnimationFrame. Staged: species/subclass construction,
  async generators (plain generators), string timers, unhandled
  rejection reporting. }

uses
  System.Math,
  System.SysUtils,
  Gp.Base in '..\..\src\Gp.Base\Gp.Base.pas',
  Gp.Unicode in '..\..\src\Gp.Base\Gp.Unicode.pas',
  Gp.UnicodeTables in '..\..\src\Gp.Base\Gp.UnicodeTables.pas',
  Gp.EventLoop in '..\..\src\Gp.Base\Gp.EventLoop.pas',
  Gp.Js in '..\..\src\Gp.Js\Gp.Js.pas',
  Gp.Js.Value in '..\..\src\Gp.Js\Gp.Js.Value.pas',
  Gp.Js.Parser in '..\..\src\Gp.Js\Gp.Js.Parser.pas',
  Gp.Collections in '..\..\src\Gp.Base\Gp.Collections.pas',
  Gp.Js.GC in '..\..\src\Gp.Js\Gp.Js.GC.pas',
  Gp.Js.Objects in '..\..\src\Gp.Js\Gp.Js.Objects.pas',
  Gp.Js.Scope in '..\..\src\Gp.Js\Gp.Js.Scope.pas',
  Gp.Js.Realm in '..\..\src\Gp.Js\Gp.Js.Realm.pas',
  Gp.Js.Environment in '..\..\src\Gp.Js\Gp.Js.Environment.pas',
  Gp.Js.Functions in '..\..\src\Gp.Js\Gp.Js.Functions.pas',
  Gp.Js.Promise in '..\..\src\Gp.Js\Gp.Js.Promise.pas',
  Gp.Js.Evaluator in '..\..\src\Gp.Js\Gp.Js.Evaluator.pas',
  Gp.Js.RegExp in '..\..\src\Gp.Js\Gp.Js.RegExp.pas',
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

function EvalOk(const Source: string): TGpJsValue;
begin
  R := TGpJsEvaluator.EvalSource(Source, Env);
  if not R.IsOk then
  begin
    Writeln('FAIL eval ', Source, ': ', R.Error.Message);
    Halt(1);
  end;
  Result := R.Value;
end;

procedure CheckStr(const Source, Expected, Name: string);
var
  V: TGpJsValue;
begin
  V := EvalOk(Source);
  if (V.Kind <> gpJsValueString) or (V.StringValue <> Expected) then
  begin
    Writeln('FAIL ', Name, ': got ', V.ToJsString, ' want ', Expected);
    Halt(1);
  end;
end;

procedure CheckNum(const Source: string; const Expected: Double;
  const Name: string);
var
  V: TGpJsValue;
begin
  V := EvalOk(Source);
  if (V.Kind <> gpJsValueNumber) or (V.Number <> Expected) then
  begin
    Writeln('FAIL ', Name, ': got ', V.ToJsString);
    Halt(1);
  end;
end;

procedure CheckBool(const Source: string; const Expected: Boolean;
  const Name: string);
var
  V: TGpJsValue;
begin
  V := EvalOk(Source);
  if (V.Kind <> gpJsValueBoolean) or (V.BooleanValue <> Expected) then
  begin
    Writeln('FAIL ', Name, ': got ', V.ToJsString);
    Halt(1);
  end;
end;

function DefinedFunction(const AName: string): TGpJsFunction;
var
  V: TGpJsValue;
  Marker: IGpJsThisIsFunction;
begin
  Check(Env.TryGet(AName, V), 'defined: ' + AName);
  Check(V.IsObject and Supports(V.ObjectValue, IGpJsThisIsFunction, Marker),
    'is function: ' + AName);
  Result := TGpJsFunction(V.ObjectValue);
end;

begin
  ReportMemoryLeaksOnShutdown := True;
  Realm := TGpJsRealm.Create;
  Env := TGpJsEnvironment.Create(Realm);
  try
    // ---- Promise surface ----
    CheckStr('typeof Promise', 'function', 'Promise is a function');
    CheckNum('Promise.length', 1, 'Promise.length');
    CheckBool('Promise.resolve(1) instanceof Promise', True,
      'resolved promise instanceof');
    CheckBool('(new Promise(function() {})) instanceof Promise', True,
      'constructed promise instanceof');
    CheckBool('Promise.prototype.constructor === Promise', True,
      'prototype constructor backref');
    CheckStr('typeof Promise.prototype.then', 'function', 'then exists');
    CheckStr('typeof Promise.prototype.catch', 'function', 'catch exists');
    CheckStr('typeof Promise.prototype.finally', 'function', 'finally exists');
    CheckStr('typeof Promise.all', 'function', 'all exists');
    CheckStr('Object.prototype.toString.call(Promise.resolve(1))',
      '[object Promise]', 'promise toStringTag');
    CheckBool('(function() { try { Promise(function() {}); return false; }' +
      ' catch (e) { return e instanceof TypeError; } })()', True,
      'Promise without new throws TypeError');
    CheckBool('(function() { try { new Promise(1); return false; }' +
      ' catch (e) { return e instanceof TypeError; } })()', True,
      'non-callable executor throws TypeError');
    CheckBool('(function() { try { Promise.prototype.then.call({});' +
      ' return false; } catch (e) { return e instanceof TypeError; } })()',
      True, 'then on non-promise throws TypeError');

    // executor runs synchronously; handlers are jobs
    ExecOk('var seen = ''no''; var p1 = new Promise(function(res) {' +
      ' res(42); }); p1.then(function(v) { seen = v; });');
    CheckNum('seen', 42, 'executor resolve reaches handler at checkpoint');
    ExecOk('var seen2 = ''no''; Promise.resolve(7).then(function(v) {' +
      ' seen2 = v; }); var mid2 = seen2;');
    CheckStr('mid2', 'no', 'handler did not run synchronously in script');
    CheckNum('seen2', 7, 'handler ran at microtask checkpoint');

    // executor throw rejects; first resolve/reject wins
    ExecOk('var rej1 = ''no''; new Promise(function() { throw ''boom''; })' +
      '.catch(function(e) { rej1 = e; });');
    CheckStr('rej1', 'boom', 'executor throw rejects with identity');
    ExecOk('var first1 = ''no''; new Promise(function(res, rej) {' +
      ' res(1); rej(2); res(3); }).then(function(v) { first1 = v; },' +
      ' function(e) { first1 = ''rej''; });');
    CheckNum('first1', 1, 'first resolution wins');

    // chaining: values, pass-through, thrown handlers
    ExecOk('var chain1 = 0; Promise.resolve(2)' +
      '.then(function(v) { return v + 3; })' +
      '.then().then(function(v) { chain1 = v; });');
    CheckNum('chain1', 5, 'chain values + undefined pass-through');
    ExecOk('var chainr = ''no''; Promise.reject(''bad'')' +
      '.then(function(v) { chainr = ''ful''; })' +
      '.catch(function(e) { chainr = e; });');
    CheckStr('chainr', 'bad', 'rejection passes through missing handler');
    ExecOk('var throwh = ''no''; Promise.resolve(1)' +
      '.then(function() { throw ''oops''; })' +
      '.catch(function(e) { throwh = e; });');
    CheckStr('throwh', 'oops', 'handler throw rejects derived promise');

    // finally: original outcome passes through after the callback
    ExecOk('var fin = ''''; Promise.resolve(9)' +
      '.finally(function() { fin = fin + ''F''; })' +
      '.then(function(v) { fin = fin + v; });');
    CheckStr('fin', 'F9', 'finally on fulfilled keeps value');
    ExecOk('var finr = ''''; Promise.reject(''r1'')' +
      '.finally(function() { finr = finr + ''F''; })' +
      '.catch(function(e) { finr = finr + e; });');
    CheckStr('finr', 'Fr1', 'finally on rejected keeps reason');
    ExecOk('var finThrow = ''no''; Promise.resolve(1)' +
      '.finally(function() { throw ''finbad''; })' +
      '.catch(function(e) { finThrow = e; });');
    CheckStr('finThrow', 'finbad', 'finally throw replaces outcome');
    ExecOk('var finWait = ''''; Promise.resolve(3)' +
      '.finally(function() { return Promise.resolve(0); })' +
      '.then(function(v) { finWait = v; });');
    CheckNum('finWait', 3, 'finally returned promise delays pass-through');

    // thenable adoption + self resolution
    ExecOk('var then1 = 0; Promise.resolve({ then: function(res) {' +
      ' res(7); } }).then(function(v) { then1 = v; });');
    CheckNum('then1', 7, 'thenable adoption');
    ExecOk('var thenRej = ''no''; Promise.resolve({ then: function(res, rej) {' +
      ' rej(''trej''); } }).catch(function(e) { thenRej = e; });');
    CheckStr('thenRej', 'trej', 'thenable rejection adopted');
    ExecOk('var selfRes = ''no''; var selfP = Promise.resolve(1)' +
      '.then(function() { return selfP; });' +
      ' selfP.catch(function(e) { selfRes = (e instanceof TypeError) ?' +
      ' ''te'' : ''other''; });');
    CheckStr('selfRes', 'te', 'self resolution rejects TypeError');
    CheckBool('(function() { var q = Promise.resolve(1);' +
      ' return Promise.resolve(q) === q; })()', True,
      'Promise.resolve returns same promise');
    // combinators
    ExecOk('var all1 = ''no''; var allv = null; Promise.all([Promise.resolve(1), 2,' +
      ' Promise.resolve(3)]).then(function(v) { allv = v; all1 = v.join('',''); });');
    CheckNum('allv.length', 3, 'Promise.all result length');
    CheckNum('allv[0]', 1, 'Promise.all result [0]');
    CheckNum('allv[1]', 2, 'Promise.all result [1]');
    CheckNum('allv[2]', 3, 'Promise.all result [2]');
    CheckStr('all1', '1,2,3', 'Promise.all order + plain values');
    // Spec streaming: Invoke(then) abrupt closes the iterator
    // synchronously and rejects the capability.
    ExecOk('var rcP = 0; var pp = new Promise(function() {});' +
      ' var pitP = {}; pitP[Symbol.iterator] = function() { return {' +
      ' next: function() { return {done: false, value: pp}; },' +
      ' return: function() { rcP = rcP + 1; return {}; } }; };' +
      ' Object.defineProperty(pp, ''then'', {value: function() { throw new Error(''t''); }});' +
      ' var allPRej = ''no''; Promise.all(pitP).catch(function(e) { allPRej = ''yes''; });');
    CheckNum('rcP', 1, 'Promise.all closes iterator when then invoke throws');
    CheckStr('allPRej', 'yes', 'Promise.all rejects on then abrupt');
    // Overridden Promise.resolve abrupt likewise closes (race).
    ExecOk('var rcP2 = 0; var pitP2 = {};' +
      ' pitP2[Symbol.iterator] = function() { return {' +
      ' next: function() { return {done: false, value: null}; },' +
      ' return: function() { rcP2 = rcP2 + 1; } }; };' +
      ' var origResolve = Promise.resolve;' +
      ' Promise.resolve = function() { throw new Error(''r''); };' +
      ' var racePRej = ''no''; Promise.race(pitP2).catch(function(e) { racePRej = ''yes''; });' +
      ' Promise.resolve = origResolve;');
    CheckNum('rcP2', 1, 'Promise.race closes iterator when resolve throws');
    CheckStr('racePRej', 'yes', 'Promise.race rejects on resolve abrupt');
    ExecOk('var allEmpty = ''no''; Promise.all([]).then(function(v) {' +
      ' allEmpty = v.length; });');
    CheckNum('allEmpty', 0, 'Promise.all empty');
    ExecOk('var allRej = ''no''; Promise.all([Promise.resolve(1),' +
      ' Promise.reject(''bad2'')]).catch(function(e) { allRej = e; });');
    CheckStr('allRej', 'bad2', 'Promise.all rejects with first reason');
    ExecOk('var race1 = ''no''; Promise.race([Promise.resolve(''a''),' +
      ' Promise.resolve(''b'')]).then(function(v) { race1 = v; });');
    CheckStr('race1', 'a', 'Promise.race first settled wins');
    ExecOk('var raceRej = ''no''; Promise.race([Promise.reject(''r''),' +
      ' Promise.resolve(''x'')]).catch(function(e) { raceRej = e; });');
    CheckStr('raceRej', 'r', 'Promise.race rejection wins');
    ExecOk('var sett = ''no''; Promise.allSettled([Promise.resolve(1),' +
      ' Promise.reject(''e2'')]).then(function(v) {' +
      ' sett = v[0].status + '':'' + v[0].value + '':'' + v[1].status +' +
      ' '':'' + v[1].reason; });');
    CheckStr('sett', 'fulfilled:1:rejected:e2', 'allSettled result shapes');
    ExecOk('var any1 = ''no''; Promise.any([Promise.reject(''x''),' +
      ' Promise.resolve(9), Promise.resolve(10)])' +
      '.then(function(v) { any1 = v; });');
    CheckNum('any1', 9, 'Promise.any first fulfillment wins');
    ExecOk('var anyRej = ''no''; Promise.any([Promise.reject(''x'')])' +
      '.catch(function(e) { anyRej = (e instanceof AggregateError) ?' +
      ' ''agg:'' + e.errors[0] : ''other''; });');
    CheckStr('anyRej', 'agg:x', 'Promise.any all rejected -> AggregateError');

    // job ordering: sync, then-chains, queueMicrotask interleaving
    ExecOk('var log = []; Promise.resolve().then(function() {' +
      ' log.push(1); }).then(function() { log.push(2); });' +
      ' queueMicrotask(function() { log.push(3); }); log.push(0);');
    CheckStr('log.join('','')', '0,1,3,2', 'microtask FIFO job ordering');
    CheckBool('(function() { try { queueMicrotask(1); return false; }' +
      ' catch (e) { return e instanceof TypeError; } })()', True,
      'queueMicrotask non-callable throws');
    ExecOk('var qm = ''''; queueMicrotask(function() { qm = qm + ''a'';' +
      ' queueMicrotask(function() { qm = qm + ''b''; }); });' +
      ' qm = qm + ''s'';');
    CheckStr('qm', 'sab', 'nested microtasks drain in same checkpoint');

    // async/await: sync first segment, resume as jobs
    ExecOk('var alog = []; async function af1() { alog.push(''a'');' +
      ' var v = await Promise.resolve(41); alog.push(''b''); return v + 1; }' +
      ' var apr = af1(); alog.push(''c'');' +
      ' apr.then(function(v) { alog.push(''d'' + v); });');
    CheckStr('alog.join('','')', 'a,c,b,d42', 'async/await segment ordering');
    CheckBool('apr instanceof Promise', True, 'async call returns Promise');
    ExecOk('var awv = 0; async function aw1() {' +
      ' var v = await 41; return v + 1; } aw1().then(function(v) {' +
      ' awv = v; });');
    CheckNum('awv', 42, 'await on non-promise value');
    ExecOk('var awc = ''no''; async function aw2() {' +
      ' try { await Promise.reject(''nope''); }' +
      ' catch (e) { awc = e; } return 5; } aw2();');
    CheckStr('awc', 'nope', 'await rejection is catchable throw');
    ExecOk('var ath = ''no''; async function aw3() { throw ''athrow''; }' +
      ' aw3().catch(function(e) { ath = e; });');
    CheckStr('ath', 'athrow', 'async throw rejects returned promise');
    ExecOk('async function aw4() { return 1; }' +
      ' var aw4isP = (aw4() instanceof Promise);');
    CheckBool('aw4isP', True, 'async fn without await returns promise');
    ExecOk('var nested = 0; async function inner1() { return 10; }' +
      ' async function outer1() { var v = await inner1(); return v + 1; }' +
      ' outer1().then(function(v) { nested = v; });');
    CheckNum('nested', 11, 'nested async await');
    ExecOk('var adoptRet = ''no''; async function aw5() {' +
      ' return Promise.resolve(9); } aw5().then(function(v) {' +
      ' adoptRet = v; });');
    CheckNum('adoptRet', 9, 'async return adopts returned promise');
    ExecOk('var aarrow = 0; var aaf2 = async function(x) { return x + 1; };' +
      ' aaf2(4).then(function(v) { aarrow = v; });');
    CheckNum('aarrow', 5, 'async function expression');
    // timers on the virtual clock
    ExecOk('var tlog = []; setTimeout(function() { tlog.push(''t10''); }, 10);' +
      ' setTimeout(function() { tlog.push(''t5''); }, 5);' +
      ' setTimeout(function(a) { tlog.push(''t5b'' + a); }, 5, ''!'');' +
      ' tlog.push(''sync'');');
    CheckStr('tlog.join('','')', 'sync',
      'timers do not fire synchronously or at microtask checkpoint');
    Realm.EventLoop.AdvanceTimeMs(4);
    CheckStr('tlog.join('','')', 'sync', 'timer not due yet');
    Realm.EventLoop.AdvanceTimeMs(1);
    CheckStr('tlog.join('','')', 'sync,t5,t5b!',
      'due timers in order with extra args');
    Realm.EventLoop.AdvanceTimeMs(5);
    CheckStr('tlog.join('','')', 'sync,t5,t5b!,t10', 'later timer fires');
    ExecOk('var tclear = ''no''; var cid = setTimeout(function() {' +
      ' tclear = ''fired''; }, 5); clearTimeout(cid);');
    Realm.EventLoop.AdvanceTimeMs(10);
    CheckStr('tclear', 'no', 'clearTimeout cancels');
    ExecOk('var tthrow = ''''; setTimeout(function() { throw ''tb''; }, 1);' +
      ' setTimeout(function() { tthrow = tthrow + ''after''; }, 1);');
    Realm.EventLoop.AdvanceTimeMs(1);
    CheckStr('tthrow', 'after', 'throwing timer callback does not break loop');

    // microtasks drain after each timer callback
    ExecOk('var tmOrder = []; setTimeout(function() { tmOrder.push(''t1'');' +
      ' queueMicrotask(function() { tmOrder.push(''m1''); }); }, 0);' +
      ' setTimeout(function() { tmOrder.push(''t2''); }, 0);');
    Realm.EventLoop.AdvanceTimeMs(0);
    CheckStr('tmOrder.join('','')', 't1,m1,t2',
      'microtasks drain between timer callbacks');

    // setInterval / clearInterval
    ExecOk('var icount = 0; var iid = setInterval(function() {' +
      ' icount = icount + 1; if (icount >= 3) clearInterval(iid); }, 10);');
    Realm.EventLoop.AdvanceTimeMs(35);
    CheckNum('icount', 3, 'interval fired at 10/20/30 within jump');
    Realm.EventLoop.AdvanceTimeMs(50);
    CheckNum('icount', 3, 'cleared interval stays cleared');

    // await a timer promise (needs clock advance, not just jobs)
    ExecOk('var awaitTimer = ''no''; (async function() {' +
      ' var v = await new Promise(function(res) {' +
      ' setTimeout(function() { res(5); }, 10); });' +
      ' awaitTimer = v; })();');
    CheckStr('awaitTimer', 'no', 'await timer pending before clock moves');
    Realm.EventLoop.AdvanceTimeMs(10);
    CheckNum('awaitTimer', 5, 'await timer resolves after advance');

    // requestAnimationFrame on 16ms frame boundaries
    ExecOk('var rafLog = ''''; var rafTs = -1;' +
      ' requestAnimationFrame(function(ts) {' +
      ' rafLog = rafLog + ''a''; rafTs = ts; });' +
      ' requestAnimationFrame(function(ts) { rafLog = rafLog + ''b''; });');
    CheckStr('rafLog', '', 'raf callbacks do not fire synchronously');
    Realm.EventLoop.AdvanceTimeMs(16);
    CheckStr('rafLog', 'ab', 'raf callbacks fire same frame');
    CheckNum('rafTs % 16', 0, 'raf timestamp is a frame boundary');
    CheckBool('rafTs > 0', True, 'raf timestamp positive');
    ExecOk('var rafCancel = ''no''; var rid = requestAnimationFrame(' +
      'function() { rafCancel = ''fired''; }); cancelAnimationFrame(rid);');
    Realm.EventLoop.AdvanceTimeMs(32);
    CheckStr('rafCancel', 'no', 'cancelAnimationFrame cancels');

    // Pascal-driven pumping: async call returns pending promise,
    // RunUntilIdle resumes it to completion
    ExecOk('var plog = ''''; async function pf() { plog = plog + ''a'';' +
      ' await Promise.resolve(0); plog = plog + ''b''; return 3; }');
    var Pv := TGpJsValue.MakeUndefined;
    Check(TGpJsEvaluator.CallFunction(DefinedFunction('pf'),
      TGpJsValue.MakeUndefined, nil, Pv), 'Pascal async call succeeds');
    var PP: TGpJsPromise := nil;
    Check(GpJsTryPromise(Pv, PP), 'Pascal async call returns TGpJsPromise');
    Check(PP.State = gpJsPromisePending, 'async promise pending after await');
    Realm.EventLoop.RunUntilIdle;
    Check(PP.State = gpJsPromiseFulfilled, 'async promise fulfilled after pump');
    Check(PP.ResultValue.Number = 3, 'async promise result value');
    CheckStr('plog', 'ab', 'segments ran across pump');

    // combinator non-iterable rejects instead of throwing
    ExecOk('var allBad = ''no''; Promise.all(1).catch(function(e) {' +
      ' allBad = (e instanceof TypeError) ? ''te'' : ''other''; });');
    CheckStr('allBad', 'te', 'Promise.all(non-iterable) rejects TypeError');
    ExecOk('var finRejP = ''no''; Promise.resolve(1)' +
      '.finally(function() { return Promise.reject(''finrej''); })' +
      '.catch(function(e) { finRejP = e; });');
    CheckStr('finRejP', 'finrej', 'finally returning rejected promise wins');
    ExecOk('var arrowAw = 0; var aaw = async (x) => await x;' +
      ' aaw(33).then(function(v) { arrowAw = v; });');
    CheckNum('arrowAw', 33, 'async arrow with await expression body');

    // suspended async locals survive a full GC (frame is rooted)
    ExecOk('var holdRes = null; var holdP = new Promise(function(res) {' +
      ' holdRes = res; });' +
      ' async function hold() { var mine = { v: 41 }; mine.self = mine;' +
      ' var r = await holdP; return mine.v + r; }' +
      ' var hp = hold(); var holdOut = ''no'';' +
      ' hp.then(function(v) { holdOut = v; });');
    Realm.Heap.CollectAll;
    ExecOk('holdRes(1);');
    CheckNum('holdOut', 42, 'suspended async frame survives CollectAll');
  finally
    Env := nil;
    Realm.Free;
  end;
  Writeln('GpJs45Tests PASS');
end.
