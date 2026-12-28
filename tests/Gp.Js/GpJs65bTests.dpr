{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpJs65bTests;

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

{ PLAN 65.b: script-goal early errors. ParseProgram (script goal)
  rejects import/export, top-level return, super outside methods and
  yield outside generators; ParseModule accepts import/export and is
  strict. Non-strict, non-generator `yield` is an identifier.
  Strict code rejects reserved words (the *gs directive-prologue
  cases). A top-level lexical declaration colliding with a
  non-configurable global-object property is a SyntaxError. }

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

procedure CheckParseOk(const Source, Name: string);
begin
  Check(TGpJsParser.ParseProgram(Source).IsOk, 'parse ok: ' + Name);
end;

procedure CheckParseErr(const Source, Name: string);
begin
  Check(not TGpJsParser.ParseProgram(Source).IsOk, 'parse err: ' + Name);
end;

procedure CheckModuleOk(const Source, Name: string);
begin
  Check(TGpJsParser.ParseModule(Source).IsOk, 'module ok: ' + Name);
end;

procedure CheckModuleErr(const Source, Name: string);
begin
  Check(not TGpJsParser.ParseModule(Source).IsOk, 'module err: ' + Name);
end;

var
  Realm: TGpJsRealm;
  Env: IGpJsEnvironment;
  R: TGpJsEvalResult;

begin
  ReportMemoryLeaksOnShutdown := True;
  Realm := TGpJsRealm.Create;
  Env := TGpJsEnvironment.Create(Realm);

  // ---- import/export: script goal rejects, module goal accepts ----
  CheckParseErr('import v from ''./m.js'';', 'import in script');
  CheckParseErr('import ''./m.js'';', 'side-effect import in script');
  CheckParseErr('export default null;', 'export in script');
  CheckParseErr('export {a};', 'export list in script');
  CheckParseErr('function f() { export default 1; }', 'export nested in function');
  CheckParseOk('import(''./m.js'');', 'dynamic import() in script');
  CheckModuleOk('import v from ''./m.js'';', 'import in module');
  CheckModuleOk('export default null;', 'export in module');
  CheckModuleOk('export var exv = 3;', 'export var in module');
  CheckModuleErr('function f() { export default 1; }', 'export nested in module function');

  // ---- top-level return ----
  CheckParseErr('return;', 'top-level return');
  CheckParseErr('return 1;', 'top-level return with value');
  CheckParseErr('{ return; }', 'return in top-level block');
  CheckParseOk('function f() { return 1; }', 'return in function');
  CheckParseOk('var g = () => { return 2; };', 'return in arrow body');
  CheckParseOk('var h = () => 3;', 'arrow concise body');

  // ---- super outside methods ----
  CheckParseErr('super();', 'super call in script');
  CheckParseErr('super.property;', 'super property in script');
  CheckParseErr('() => { super(); };', 'super call in top-level arrow');
  CheckParseErr('() => { super.property; };', 'super property in top-level arrow');
  CheckParseErr('function f() { super(); }', 'super in plain function');
  CheckParseOk('class A { m() { return super.x; } }', 'super in class method');
  CheckParseErr('class A { constructor() { super(); } }', 'super call in base constructor');
  CheckParseOk('class A extends Object { constructor() { super(); } }',
    'super call in derived constructor');
  CheckParseOk('var o = { m() { return super.x; } };', 'super in object method');
  CheckParseOk('class A { get x() { return super.y; } }', 'super in class getter');
  CheckParseOk('class A { m() { return () => super.x; } }', 'super in arrow inside method');
  CheckParseErr('class A { m() { function f() { return super.x; } } }',
    'super in plain function inside method');

  // ---- yield: identifier in non-strict non-generator code ----
  CheckParseOk('yield = 0;', 'yield as identifier in sloppy script');
  CheckParseOk('var yield = 1;', 'yield as binding in sloppy script');
  CheckParseOk('function f() { yield = 2; }', 'yield as identifier in sloppy function');
  CheckParseErr('''use strict''; yield = 0;', 'yield reserved in strict script');
  CheckParseErr('function f() { yield 1; }', 'yield outside generator (sloppy)');
  CheckParseErr('''use strict''; function f() { yield 1; }', 'yield outside generator (strict)');
  CheckParseOk('function* g() { yield 1; }', 'yield in generator');
  CheckParseErr('function* g() { function h() { yield 1; } }', 'yield in nested plain function');
  CheckParseOk('''use strict''; function* g() { yield 1; }', 'yield in strict generator');
  CheckParseOk('var x = yield;', 'yield as operand in sloppy script');
  R := TGpJsEvaluator.ExecSource('try { yield = 0; } catch (_) {}', Env);
  Check(R.IsOk, 'yield assignment executes in sloppy script');

  // ---- strict reserved words ----
  CheckParseErr('''use strict''; var public = 1;', 'strict var public');
  CheckParseErr('''use strict''; let implements;', 'strict let implements');
  CheckParseErr('''use strict''; public;', 'strict public reference');
  CheckParseErr('function f() { ''use strict''; var static = 1; }', 'strict function var static');
  CheckParseOk('var public = 1;', 'public in sloppy script');
  CheckParseOk('var o = { public: 1 };', 'public as property name');
  CheckParseOk('var o = {}; o.public = 2;', 'public as member name');

  // ---- restricted-global lexical collision (runtime SyntaxError) ----
  R := TGpJsEvaluator.ExecSource('let undefined;', Env);
  Check(not R.IsOk, 'let undefined throws');
  R := TGpJsEvaluator.ExecSource(
    'var caught = null; try { let undefined; } catch (e) { caught = e; }', Env);
  Check(R.IsOk, 'let undefined try/catch exec');
  R := TGpJsEvaluator.ExecSource(
    'caught !== null && caught.constructor.name === ''SyntaxError'';', Env);
  Check(R.IsOk and (R.Value.Kind = gpJsValueBoolean) and R.Value.BooleanValue,
    'let undefined throws SyntaxError');
  R := TGpJsEvaluator.ExecSource('var okDecl = 1;', Env);
  Check(R.IsOk, 'ordinary var still executes after restricted-global check');
  // Block-scoped lexical declarations may shadow a global var.
  R := TGpJsEvaluator.ExecSource('var shadowed = 1; { let shadowed = 2; } shadowed;', Env);
  Check(R.IsOk and (R.Value.Kind = gpJsValueNumber) and (R.Value.Number = 1),
    'block let shadows a global var');

  Env := nil;
  Realm.Free;

  Writeln('GpJs65bTests PASS');
end.
