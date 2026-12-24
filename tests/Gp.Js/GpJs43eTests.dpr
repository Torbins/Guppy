{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpJs43eTests;

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

{ 43.e: template literals (incl. tagged), regex literals (lexer goal
  heuristic by previous token; matching engine is 44.f, staged object
  carries source/flags/lastIndex), ASI (insertion before close-brace/EOF and
  across line terminators, restricted productions for return/throw/
  break-label/postfix/arrow), strict mode ('use strict' directive
  prologues in programs and function bodies with staged early errors:
  octal literals/escapes, duplicate params, eval/arguments bindings
  and assignments, delete of unqualified identifier), and line
  terminator handling in comments/strings/templates. }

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

var
  Realm: TGpJsRealm;
  Env: IGpJsEnvironment;
  V: TGpJsValue;
  R: TGpJsEvalResult;
  Lexed: TGpJsLexResult;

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

procedure CheckExecNum(const Source: string; const Expected: Double; const Name: string);
var
  Res: TGpJsValue;
begin
  Res := ExecOk(Source);
  if (Res.Kind <> gpJsValueNumber) or (not SameValue(Res.Number, Expected, 1.0e-9)) then
  begin
    Writeln('FAIL ', Name, ': got ', Res.ToJsString);
    Halt(1);
  end;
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

procedure CheckExecError(const Source: string; const Name: string);
begin
  Check(not TGpJsEvaluator.ExecSource(Source, Env).IsOk, Name);
end;

function TryAsFunction(const AValue: TGpJsValue; out AFunc: TGpJsFunction): Boolean;
var
  Marker: IGpJsThisIsFunction;
begin
  AFunc := nil;
  Result := AValue.IsObject and Supports(AValue.ObjectValue, IGpJsThisIsFunction, Marker);
  if Result then
    AFunc := AValue.ObjectValue as TGpJsFunction;
end;

function DefinedFunction(const AName: string): TGpJsFunction;
begin
  Check(Env.TryGet(AName, V), 'defined: ' + AName);
  Check(TryAsFunction(V, Result), 'is function: ' + AName);
end;

begin
  ReportMemoryLeaksOnShutdown := True;
  Realm := TGpJsRealm.Create;
  Env := TGpJsEnvironment.Create(Realm);
  try
    // ---- template literals ----
    CheckExecStr('var s = `hello`; s', 'hello', 'plain template');
    CheckExecStr('var s2 = `a\nb`; s2', 'a' + #10 + 'b', 'template newline escape');
    CheckExecStr('var who = ''world''; `hi ${who}!`', 'hi world!', 'substitution');
    CheckExecStr('`outer ${`in${1 + 1}ner`} done`', 'outer in2ner done', 'nested template');
    CheckExecStr('`${ {a: 5}.a }`', '5', 'object literal braces in substitution');
    CheckExecStr('var t = `x\`y \${z}`; t', 'x`y ${z}', 'escaped backtick and dollar');
    CheckExecStr('var cr = `a' + #13 + #10 + 'b`; cr', 'a' + #10 + 'b', 'template CRLF normalizes to LF');

    // tagged templates
    CheckExecStr(
      'function tag(parts, v) { return parts[0] + ''<'' + v + ''>'' + parts[1]; } tag`a${1}b`',
      'a<1>b', 'tagged template basic');
    CheckExecStr(
      'function rawTag(p) { return p.raw[0]; } rawTag`a\nb`',
      'a\nb', 'tagged template raw part');
    CheckExecNum(
      'var ot = {mark: 33, t() { return this.mark; }}; ot.t`ignored`',
      33, 'member tag this binding');

    // ---- regex literals (staged object; engine is 44.f) ----
    CheckExecStr('typeof /x/', 'object', 'typeof regex');
    CheckExecNum('10 / 2 / 5', 1, 'division still lexes as division');
    CheckExecNum('var rx2 = 10 / 2; rx2', 5, 'division after value');
    CheckExecStr('var r1 = /a\/b/gi; r1.source', 'a\/b', 'regex source escapes slash');
    CheckExecStr('var r2 = /x/ig; r2.flags', 'gi', 'regex flags normalized order');
    CheckExecNum('var r3 = /x/; r3.lastIndex', 0, 'regex lastIndex starts 0');
    CheckExecStr('var r4 = /[/]/; typeof r4', 'object', 'regex class containing slash');
    Check(not TGpJsParser.ParseExpression('/x/q').IsOk, 'invalid regex flag rejected');
    Check(not TGpJsParser.ParseExpression('/x/gg').IsOk, 'duplicate regex flag rejected');
    Check(not TGpJsParser.ParseExpression('/unterminated').IsOk, 'unterminated regex rejected');

    // ---- ASI ----
    CheckExecNum('var x = 1' + #10 + 'var y = 2' + #10 + 'x + y', 3, 'ASI across lines');
    CheckExecNum('var q = 1; { q = 2 } q', 2, 'semicolon optional before closing brace');
    CheckExecNum('var i5 = 5; i5' + #10 + '++i5; i5', 6, 'postfix restricted across lines');
    Check(not TGpJsParser.ParseProgram('throw' + #10 + '1;').IsOk, 'throw newline rejected');
    Check(not TGpJsParser.ParseExpression('x' + #10 + '=> x').IsOk, 'arrow newline before => rejected');
    ExecOk('function fret() { return' + #10 + '5; }');
    Check(TGpJsEvaluator.CallFunction(DefinedFunction('fret'),
      TGpJsValue.MakeUndefined, nil, V) and V.IsUndefined, 'return newline restricted');
    ExecOk('function fret2() { return 5; }');
    Check(TGpJsEvaluator.CallFunction(DefinedFunction('fret2'),
      TGpJsValue.MakeUndefined, nil, V) and (V.Number = 5), 'same-line return works');
    CheckExecNum(
      'var bi = 0; lbl: while (true) { bi = bi + 1; break' + #10 + 'lbl; } bi',
      1, 'break label restricted across lines');

    // ---- strict mode ----
    CheckExecError('''use strict''; var x = 077;', 'strict octal literal rejected');
    Check(TGpJsEvaluator.ExecSource('var xo = 077; xo', Env).IsOk, 'sloppy octal literal ok');
    CheckExecError('''use strict''; var s = ''\101'';', 'strict octal escape rejected');
    CheckExecError('''use strict''; function f(a, a) { return a; }', 'strict duplicate params rejected');
    Check(TGpJsEvaluator.ExecSource('function g(a, a) { return a; }', Env).IsOk,
      'sloppy duplicate params ok');
    CheckExecError('function f2() { ''use strict''; return 077; }', 'function-level directive applies');
    CheckExecError('''use strict''; var xd = 1; delete xd;', 'strict delete identifier rejected');
    Check(TGpJsEvaluator.ExecSource('var yd = 1; delete yd;', Env).IsOk,
      'sloppy delete identifier ok');
    CheckExecError('''use strict''; var eval = 1;', 'strict eval binding rejected');
    CheckExecError('''use strict''; eval = 1;', 'strict eval assignment rejected');
    CheckExecNum('var eval2 = 1; eval2', 1, 'placeholder replaced below');
    Check(TGpJsEvaluator.ExecSource('''hello''; ''use strict''; var xz = 077;', Env).IsOk = False,
      'later directive in prologue still applies');
    Check(TGpJsEvaluator.ExecSource('var xa = 1; ''use strict''; var xb = 077;', Env).IsOk,
      'string after first statement is not a directive');

    // ---- identifier resolution (unresolvable names, strict this) ----
    CheckExecError('nosuchname48', 'read unresolvable is an error');
    CheckExecStr('typeof nosuchname48', 'undefined', 'typeof unresolvable');
    CheckExecError('''use strict''; nosuchname48 = 1;', 'strict assign undeclared rejected');
    CheckExecNum('sloppyGlobal48 = 7; sloppyGlobal48', 7, 'sloppy assign creates global');
    CheckExecNum('globalThis.sloppyGlobal48', 7, 'sloppy global lands on globalThis');
    CheckExecError('function fs48() { ''use strict''; nosuchname48 = 1; } fs48();',
      'strict function assign undeclared rejected');
    CheckExecNum('function fs49() { sloppyGlobal49 = 9; } fs49(); sloppyGlobal49', 9,
      'sloppy function assign creates global');
    CheckExecError('''use strict''; eval(''evalStrict48 = 1'');',
      'direct eval inherits strict');
    CheckExecNum('Object.getPrototypeOf(globalThis) === Object.prototype ? 1 : 0', 1,
      'global object prototype is Object.prototype');
    CheckExecStr('var ts48 = (function () { ''use strict''; return typeof this; }).call(undefined); ts48',
      'undefined', 'strict this stays undefined');
    CheckExecNum('var ts49 = (function () { return this; }).call(undefined) === globalThis ? 1 : 0; ts49',
      1, 'sloppy this becomes globalThis');
    CheckExecNum('var ts50 = (function () { ''use strict''; return this; }).call(null); ts50 === null ? 1 : 0',
      1, 'strict this stays null');
    CheckExecStr('var gv51 = 3; this.hasOwnProperty(''gv51'') ? ''own'' : ''no''', 'own',
      'program var lands on globalThis');
    CheckExecStr('let lv51 = 3; this.hasOwnProperty(''lv51'') ? ''own'' : ''no''', 'no',
      'program let stays off globalThis');
    CheckExecNum('hoisted51; var hoisted51 = 5; hoisted51', 5,
      'var read before declaration is undefined not error');
    // 48 follow-up: the global-object mirror of a program-level var
    // binding must not go stale when the binding is assigned.
    CheckExecNum('var gv52 = 1; gv52 = 2; globalThis.gv52', 2,
      'assignment to program var updates globalThis mirror');
    CheckExecNum('function gfv52() { return 1; } gfv52 = 5; globalThis.gfv52', 5,
      'assignment to program function decl updates globalThis mirror');
    CheckExecNum('var gv53 = 1; function gset53() { gv53 = 7; } gset53(); globalThis.gv53', 7,
      'assignment inside a function updates globalThis mirror');
    CheckExecNum('var gv54 = 1; function gshadow54() { var gv54 = 99; gv54 = 3; } ' +
      'gshadow54(); globalThis.gv54', 1,
      'assignment to a shadowing function-local var leaves globalThis alone');

    // ---- line terminators in tokens ----
    CheckExecNum('// comment' + #13 + #10 + 'var lc = 3; lc', 3, 'CRLF line comment');
    Lexed := TGpJsLexer.Tokenize('/* a' + #10 + 'b */ x');
    Check(Lexed.IsOk and (Lexed.Value[0].Line = 2), 'block comment advances line');
    CheckExecStr('var sc = ' + #39 + 'a\' + #10 + 'b' + #39 + '; sc', 'ab',
      'string line continuation');
    CheckExecStr('var sc2 = ''a\' + #13 + #10 + 'b''; sc2', 'ab',
      'string CRLF continuation');
  finally
    Env := nil;
    Realm.Free;
  end;

  Writeln('GpJs43eTests PASS');
end.
