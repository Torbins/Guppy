{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpJs65cTests;

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

{ PLAN 65.c: strict-mode runtime differentiation. Member [[Set]]
  failure (non-writable, accessor without setter, non-extensible)
  is a TypeError in strict code and silent in sloppy code; deleting
  a non-configurable property is a TypeError in strict code; a
  direct eval inherits the caller's strictness at parse time (so
  strict early errors fire), while indirect eval does not. }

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

function EvalOk(const Source: string; const Env: IGpJsEnvironment): Boolean;
begin
  Result := TGpJsEvaluator.ExecSource(Source, Env).IsOk;
end;

function EvalBool(const Source: string; const Env: IGpJsEnvironment): Boolean;
var
  R: TGpJsEvalResult;
begin
  R := TGpJsEvaluator.ExecSource(Source, Env);
  Result := R.IsOk and (R.Value.Kind = gpJsValueBoolean) and R.Value.BooleanValue;
end;

{ Run JS that assigns a fresh `caughtName` to the error name thrown
  by the snippet (or 'none'), then read it back. }
function ThrownName(const Snippet: string; const Env: IGpJsEnvironment): string;
var
  Prefix, Rest: string;
begin
  // A leading 'use strict' directive must sit at program top level
  // to take effect, so hoist it ahead of the try/catch harness.
  Prefix := '';
  Rest := Snippet;
  if Snippet.StartsWith('''use strict'';') then
  begin
    Prefix := '''use strict''; ';
    Rest := Copy(Snippet, Length('''use strict'';') + 1);
  end
  else if Snippet.StartsWith('"use strict";') then
  begin
    Prefix := '"use strict"; ';
    Rest := Copy(Snippet, Length('"use strict";') + 1);
  end;
  Check(EvalOk(
    Prefix + 'var caughtName = ''none''; try { ' + Rest +
    ' } catch (e) { caughtName = (e && e.constructor) ? e.constructor.name : ''?''; }',
    Env), 'thrown-name harness exec: ' + Snippet);
  Result := TGpJsEvaluator.ExecSource('caughtName', Env).Value.StringValue;
end;

var
  Realm: TGpJsRealm;
  Env: IGpJsEnvironment;

begin
  ReportMemoryLeaksOnShutdown := True;
  Realm := TGpJsRealm.Create;
  Env := TGpJsEnvironment.Create(Realm);

  // ---- strict member assignment failures (TypeError) ----
  Check(ThrownName('''use strict''; var o = {}; Object.defineProperty(o, ''b'', {writable: false, value: 1}); o.b = 11;',
    Env) = 'TypeError', 'strict assign to non-writable');
  Check(ThrownName('var o = {}; Object.defineProperty(o, ''b'', {writable: false, value: 1}); o.b = 11; if (o.b !== 1) throw new Error(''changed'');',
    Env) = 'none', 'sloppy assign to non-writable is silent and unchanged');
  Check(ThrownName('''use strict''; var o = {}; Object.defineProperty(o, ''b'', {get: function() { return 1; }}); o.b = 11;',
    Env) = 'TypeError', 'strict assign to accessor without setter');
  Check(ThrownName('''use strict''; var o = {}; Object.preventExtensions(o); o.b = 11;',
    Env) = 'TypeError', 'strict assign new property on non-extensible object');
  Check(ThrownName('var o = {}; Object.preventExtensions(o); o.b = 11;',
    Env) = 'none', 'sloppy assign new property on non-extensible object is silent');
  Check(ThrownName('''use strict''; var o = {}; Object.defineProperty(o, ''b'', {writable: false, value: 1}); o.b += 1;',
    Env) = 'TypeError', 'strict compound assign to non-writable');
  Check(ThrownName('''use strict''; var o = {}; Object.defineProperty(o, ''b'', {writable: false, value: 1}); o.b++;',
    Env) = 'TypeError', 'strict ++ on non-writable');
  Check(ThrownName('''use strict''; (1).b = 11;', Env) = 'TypeError',
    'strict assign on primitive base');
  Check(ThrownName('(1).b = 11;', Env) = 'none', 'sloppy assign on primitive base is silent');
  Check(ThrownName('''use strict''; var o = {}; Object.defineProperty(o, ''b'', {writable: true, value: 1}); o.b = 11; if (o.b !== 11) throw new Error(''not written'');',
    Env) = 'none', 'strict assign to writable property is fine');

  // ---- strict delete of a non-configurable property ----
  Check(ThrownName('''use strict''; var o = {}; Object.defineProperty(o, ''b'', {value: 1, configurable: false}); delete o.b;',
    Env) = 'TypeError', 'strict delete non-configurable');
  Check(EvalOk('var o2 = {}; Object.defineProperty(o2, ''b'', {value: 1, configurable: false}); var delSloppy = delete o2.b;',
    Env) and EvalBool('delSloppy === false', Env), 'sloppy delete non-configurable returns false');
  Check(EvalOk('var o3 = {}; o3.b = 1; var delCfg = delete o3.b;', Env) and
    EvalBool('delCfg === true && !(''b'' in o3)', Env), 'delete configurable property');

  // ---- direct eval inherits caller strictness at parse time ----
  Check(ThrownName('function f() { ''use strict''; eval(''var public = 1;''); } f();',
    Env) = 'SyntaxError', 'direct eval in strict function: var public');
  Check(ThrownName('function f() { ''use strict''; eval(''undeclared65c = 1;''); } f();',
    Env) = 'ReferenceError', 'direct eval in strict function: undeclared assignment');
  Check(EvalOk('function g() { eval(''var public = 1;''); } g();', Env),
    'direct eval in sloppy function: var public is fine');
  Check(EvalOk('function h() { ''use strict''; var e = eval; e(''var public = 1;''); } h();', Env),
    'indirect eval in strict function does not inherit strictness');

  // ---- Function constructor: strict body eval inherits strictness ----
  Check(ThrownName('var funObj = new Function(''a'', "''use strict''; eval(''public = 1;'');"); funObj();',
    Env) = 'SyntaxError', 'Function constructor strict body: eval public');

  // Parse-level: inherited-strict parse rejects reserved words.
  Check(not TGpJsParser.ParseProgramStrict('var public = 1;').IsOk,
    'ParseProgramStrict rejects var public');
  Check(TGpJsParser.ParseProgramStrict('''use strict''; var x = 1;').IsOk,
    'ParseProgramStrict accepts ordinary strict code');
  Check(TGpJsParser.ParseProgram('var public = 1;').IsOk,
    'plain ParseProgram still accepts var public');

  Env := nil;
  Realm.Free;

  Writeln('GpJs65cTests PASS');
end.
