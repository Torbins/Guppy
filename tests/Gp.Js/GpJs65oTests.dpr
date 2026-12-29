{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpJs65oTests;

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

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
  Gp.Js.Environment in '..\..\src\Gp.Js\Gp.Js.Environment.pas',
  Gp.Js.Functions in '..\..\src\Gp.Js\Gp.Js.Functions.pas',
  Gp.Js.Promise in '..\..\src\Gp.Js\Gp.Js.Promise.pas',
  Gp.Js.Evaluator in '..\..\src\Gp.Js\Gp.Js.Evaluator.pas',
  Gp.Js.Modules in '..\..\src\Gp.Js\Gp.Js.Modules.pas',
  Gp.Js.Builtins in '..\..\src\Gp.Js\Gp.Js.Builtins.pas',
  Gp.Js.RegExp in '..\..\src\Gp.Js\Gp.Js.RegExp.pas';

var
  Realm: TGpJsRealm;
  Env: IGpJsEnvironment;
  Loader: TGpJsModuleLoader;
  LinkError: string;
  SawAttribute: Boolean;
  Failures: Integer;

procedure Check(const ACondition: Boolean; const AMessage: string);
begin
  if not ACondition then
  begin
    Writeln('FAIL ', AMessage);
    Inc(Failures);
  end;
end;

function Resolve(const AReferrer, ASpecifier: string; const AAttributes: TArray<string>;
  out AIdentity, ASource, AError: string): Boolean;
begin
  AIdentity := ASpecifier;
  if ASpecifier = 'leaf' then
  begin
    if Length(AAttributes) = 2 then
      SawAttribute := (AReferrer = 'main') and (AAttributes[0] = 'type') and
        (AAttributes[1] = 'test');
    ASource := 'import "main"; export let n = 1; export function inc() { n++; }' +
      'globalThis.log.push("leaf"); await gate; n++;';
  end
  else if ASpecifier = 'main' then
    ASource := '' // the entry source is already cached
  else if ASpecifier = 'left' then
    ASource := 'export const collision = 1;'
  else if ASpecifier = 'right' then
    ASource := 'export const collision = 2;'
  else if ASpecifier = 'barrel' then
    ASource := 'export * from "left"; export * from "right";'
  else if ASpecifier = 'bad-a' then
    ASource := 'import "bad-b"; await 0; throw globalThis.failure;'
  else if ASpecifier = 'bad-b' then
    ASource := 'import "bad-a"; export const good = 3;'
  else if ASpecifier = 'host-error' then
    raise Exception.Create('Resolver failed')
  else
  begin
    AError := 'Unknown module ' + ASpecifier;
    Exit(False);
  end;
  Result := True;
end;

procedure Exec(const ASource: string);
begin
  var Run := TGpJsEvaluator.ExecSource(ASource, Env);
  if not Run.IsOk then
    Check(False, Run.Error.Message + ': ' + ASource);
end;

procedure Expect(const AExpression, AMsg: string);
begin
  var Run := TGpJsEvaluator.EvalSource(AExpression, Env);
  Check(Run.IsOk and Run.Value.IsBoolean and Run.Value.BooleanValue, AMsg);
end;

procedure CheckModules;
begin
  Exec('var log = []; var failure = new Error("module failed");' +
    'var release; var gate = new Promise(r => release = r);');
  Check(Loader.LinkSource('main',
    'import * as leaf from "leaf" with { type: "test" };' +
    'import { n, inc } from "leaf"; export { n };' +
    'globalThis.result = [this === undefined, import.meta.url, n];' +
    'inc(); result.push(leaf.n); result.push(Reflect.set(leaf, "n", 9));' +
    'globalThis.ns = leaf; log.push("main");', LinkError), 'link cycle: ' + LinkError);
  Check(SawAttribute, 'static attributes reach the resolver');
  var Evaluation: TGpJsPromise;
  Check(GpJsTryPromise(Loader.EvaluateLinked('main'), Evaluation), 'evaluation has a promise');
  if Evaluation = nil then
    Exit;
  Check(Evaluation.State = gpJsPromisePending, 'dependency suspends the entry');
  Expect('log.join(",") === "leaf"', 'entry does not run before its async dependency');
  Exec('release();');
  Realm.EventLoop.RunUntilIdle;
  Check(Evaluation.State = gpJsPromiseFulfilled, 'cycle completes after the gate');
  Expect('result.join(",") === "true,main,2,3,false"', 'module scope, import.meta, and live imports');
  Expect('Object.getPrototypeOf(ns) === null && Object.isSealed(ns) && ' +
    'Object.getOwnPropertyDescriptor(ns, "n").writable', 'namespace internal methods');

  Check(not Loader.LinkSource('bad-link',
    'import { collision } from "barrel"; globalThis.ran = true;', LinkError), 'ambiguous import fails at link');
  Expect('typeof ran === "undefined"', 'link failure does not execute module code');
  Exec('var dynamicOK = false; var rejectedOK = false;' +
    'import("leaf").then(m => { dynamicOK = m === ns && m.n === 3; });' +
    'import("bad-a").catch(e => import("bad-b").catch(other => { rejectedOK = e === failure && e === other; }));');
  Realm.EventLoop.RunUntilIdle;
  Expect('dynamicOK && rejectedOK', 'dynamic import shares namespace and cycle rejection identity');
  Exec('var originalPromise = Promise; var hostError;' +
    'Promise = null; var loading = import("host-error"); Promise = originalPromise;' +
    'loading.catch(e => { hostError = e; });');
  Realm.EventLoop.RunUntilIdle;
  Expect('loading instanceof Promise && hostError instanceof TypeError && ' +
    'hostError.message === "Resolver failed"', 'dynamic import uses the intrinsic promise and rejects host errors');
end;

procedure CheckAsyncIteration;
begin
  Exec('var trace = []; var closed = false; var done = false;' +
    'async function* sequence() {' +
    '  try { yield Promise.resolve(1); yield* [Promise.resolve(2)]; }' +
    '  finally { await 0; trace.push("finally"); }' +
    '}' +
    'async function consume() {' +
    '  var g = sequence();' +
    '  var a = g.next(), b = g.next(), c = g.return(3);' +
    '  trace.push((await a).value, (await b).value, (await c).value);' +
    '  var iter = { [Symbol.iterator]() { return this; },' +
    '    next() { return {value: Promise.reject(failure), done: false}; },' +
    '    return() { closed = true; return {}; } };' +
    '  try { for await (const x of iter) trace.push(x); }' +
    '  catch (e) { done = e === failure; }' +
    '}' +
    'consume();');
  Realm.EventLoop.RunUntilIdle;
  Expect('done && closed && trace.join(",") === "finally,1,2,3"',
    'async generator request order, delegated yield, and Async-from-Sync close');
  Exec('var headTDZ = false;' +
    'async function checkHead() {' +
    '  let x = [42];' +
    '  try { for await (let x of x) {} }' +
    '  catch (e) { headTDZ = e instanceof ReferenceError; }' +
    '}' +
    'checkHead();');
  Realm.EventLoop.RunUntilIdle;
  Expect('headTDZ', 'for-await lexical head shadows outer bindings during iterable evaluation');
end;

begin
  ReportMemoryLeaksOnShutdown := True;
  Realm := TGpJsRealm.Create;
  try
    Env := TGpJsEnvironment.Create(Realm);
    Loader := TGpJsModuleLoader.Create(Env, 'script', Resolve);
    CheckModules;
    CheckAsyncIteration;
  finally
    Env := nil;
    Realm.Free;
    Loader.Free;
  end;
  if Failures = 0 then
    Writeln('GpJs65oTests PASS');
  ExitCode := Ord(Failures <> 0);
end.
