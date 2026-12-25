{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpJsLineTerminatorTests;

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

{ PLAN 65.a: U+2028 LINE SEPARATOR and U+2029 PARAGRAPH SEPARATOR are
  line terminators, alongside LF, CR and CRLF. The lexer already
  counted them in whitespace/comments and rejected them in strings
  and regexes; the failures this closes were in the layers above it:
  direct eval ran in the global scope, so assignments to program-level
  bindings written through eval landed in the global-object mirror
  and were shadowed by the caller's stale scope binding (the A7
  `eval("\u2028var\u2028x...")` checks), and user-function prototypes
  had no `constructor` backlink, so the harness's negative-runtime
  check `__negCaught.constructor.name` saw undefined (the comment-*
  tests). Covered here: lexer line counting, single/multi-line
  comments, string/template/regex restrictions, restricted
  productions, direct vs indirect eval, and the prototype backlink. }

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

const
  LS = #$2028; // LINE SEPARATOR
  PS = #$2029; // PARAGRAPH SEPARATOR

procedure Check(Condition: Boolean; const Name: string);
begin
  if not Condition then
  begin
    Writeln('FAIL ', Name);
    Halt(1);
  end;
end;

procedure CheckLexOk(const Source, Name: string);
begin
  Check(TGpJsLexer.Tokenize(Source).IsOk, 'lex ok: ' + Name);
end;

procedure CheckLexErr(const Source, Name: string);
begin
  Check(not TGpJsLexer.Tokenize(Source).IsOk, 'lex err: ' + Name);
end;

var
  Realm: TGpJsRealm;
  Env: IGpJsEnvironment;
  L: TGpJsLexResult;
  R: TGpJsEvalResult;
  T: string;

function EvalStr(const Source: string): string;
begin
  R := TGpJsEvaluator.EvalSource(Source, Env);
  if not R.IsOk then
  begin
    Writeln('FAIL eval ', Source, ': ', R.Error.Message);
    Halt(1);
  end;
  Result := R.Value.ToJsString;
end;

function EvalBool(const Source: string): Boolean;
begin
  R := TGpJsEvaluator.EvalSource(Source, Env);
  if (not R.IsOk) or (R.Value.Kind <> gpJsValueBoolean) then
  begin
    Writeln('FAIL eval bool ', Source, ': ',
      R.Value.ToJsString);
    Halt(1);
  end;
  Result := R.Value.BooleanValue;
end;

procedure CheckEvalNum(const Source: string; const Expected: Double;
  const Name: string);
begin
  R := TGpJsEvaluator.EvalSource(Source, Env);
  Check(R.IsOk and (R.Value.Kind = gpJsValueNumber) and
    (R.Value.Number = Expected), Name);
end;

procedure CheckEvalErr(const Source, Name: string);
begin
  Check(not TGpJsEvaluator.EvalSource(Source, Env).IsOk, Name);
end;

begin
  ReportMemoryLeaksOnShutdown := True;
  Realm := TGpJsRealm.Create;
  Env := TGpJsEnvironment.Create(Realm);

  // ---- lexer: every terminator separates tokens and advances Line ----
  for T in ['' + #10, '' + #13, '' + #13 + #10, LS, PS] do
  begin
    L := TGpJsLexer.Tokenize('var' + T + 'x' + T + '=1;');
    Check(L.IsOk and (Length(L.Value) = 6), 'terminator tokenizes');
    Check(L.Value[1].Text = 'x', 'terminator: identifier after');
    Check(L.Value[1].Line = 2, 'terminator advances line by one');
    Check(L.Value[4].Text = ';', 'terminator: semicolon present');
  end;
  // CRLF is a single terminator.
  L := TGpJsLexer.Tokenize('a' + #13 + #10 + 'b');
  Check(L.IsOk and (L.Value[1].Line = 2), 'CRLF counts as one line');
  // LS/PS are whitespace, not identifier parts: the lexer splits
  // the tokens rather than gluing them into one identifier.
  L := TGpJsLexer.Tokenize('var x' + LS + 'y;');
  Check(L.IsOk and (Length(L.Value) = 5) and (L.Value[1].Text = 'x') and
    (L.Value[2].Text = 'y'), 'LS splits identifiers');

  // ---- comments ----
  for T in ['' + #10, '' + #13, '' + #13 + #10, LS, PS] do
  begin
    CheckLexOk('// comment' + T + 'var x = 1;', 'single-line comment ends');
    CheckLexOk('/* comment' + T + 'x = 1;' + T + '*/ var y = 2;',
      'multi-line comment contains terminator');
  end;
  CheckLexOk('// comment at eof', 'single-line comment at EOF');
  CheckLexErr('/* unterminated' + LS, 'unterminated block comment');
  // Code after a single-line comment terminator runs; code inside a
  // block comment does not.
  R := TGpJsEvaluator.ExecSource('var c1 = 0; // c' + LS + 'c1 = 7;', Env);
  Check(R.IsOk, 'single-line LS comment exec');
  Check(EvalStr('c1') = '7', 'code after single-line LS comment runs');
  R := TGpJsEvaluator.ExecSource('var c2 = 0; /*' + PS + 'c2 = 7;' + PS + '*/', Env);
  Check(R.IsOk, 'multi-line PS comment exec');
  Check(EvalStr('c2') = '0', 'code inside multi-line PS comment skipped');

  // ---- strings and regexes ----
  for T in ['' + #10, '' + #13, LS, PS] do
  begin
    CheckLexErr('''a' + T + 'b''', 'raw terminator in string literal');
    CheckLexErr('/a' + T + '/', 'raw terminator in regex literal');
    CheckLexOk('''a\' + T + 'b''', 'backslash line continuation');
  end;
  Check(EvalStr('''a\' + LS + 'b''') = 'ab', 'LS line continuation value');
  Check(EvalStr('''a\' + PS + 'b''') = 'ab', 'PS line continuation value');
  Check(EvalStr('''a\' + #13 + #10 + 'b''') = 'ab', 'CRLF line continuation value');

  // ---- templates: raw terminators cook to LF ----
  Check(EvalStr('`a' + LS + 'b`') = 'a' + #10 + 'b', 'template LS cooks to LF');
  Check(EvalStr('`a' + PS + 'b`') = 'a' + #10 + 'b', 'template PS cooks to LF');
  Check(EvalStr('`a' + #13 + #10 + 'b`') = 'a' + #10 + 'b', 'template CRLF cooks to LF');
  Check(EvalStr('`a\' + LS + 'b`') = 'ab', 'template LS continuation');

  // ---- restricted productions see LS/PS as line breaks ----
  R := TGpJsEvaluator.ExecSource('function f() { return' + LS + '1; } f();', Env);
  Check(R.IsOk and (R.Value.Kind = gpJsValueUndefined),
    'return + LS is a bare return');
  R := TGpJsEvaluator.ExecSource('function g() { return' + PS + '1; } g();', Env);
  Check(R.IsOk and (R.Value.Kind = gpJsValueUndefined),
    'return + PS is a bare return');
  R := TGpJsEvaluator.ExecSource('function h() { return 1; } h();', Env);
  Check(R.IsOk and (R.Value.Kind = gpJsValueNumber) and (R.Value.Number = 1),
    'return without terminator');

  // ---- eval with LS/PS separators (test262 S7.3_A7_T1-T8) ----
      R := TGpJsEvaluator.ExecSource(
        'var y = 2; var z = 3; var result;' + #10 +
        'eval("\u2028var\u2028x\u2028=\u2028y\u2028+\u2028z\u2028; result = x;");', Env);
      Check(R.IsOk, 'eval LS separators exec');
      Check(EvalStr('result') = '5', 'eval LS assignment visible');
      R := TGpJsEvaluator.ExecSource(
        'eval("\u2029var\u2029x\u2029=\u2029y\u2029+\u2029z\u2029; result = x;");', Env);
      Check(R.IsOk, 'eval PS separators exec');
      Check(EvalStr('result') = '5', 'eval PS assignment visible');
      // Plain direct-eval assignments to predeclared bindings.
      R := TGpJsEvaluator.ExecSource('var plain = 0; eval("plain = 42;");', Env);
      Check(R.IsOk and (EvalStr('plain') = '42'), 'direct eval plain assignment');
      // Direct eval inside a function sees and mutates locals.
      R := TGpJsEvaluator.ExecSource(
        'function bump() { var local = 3; eval("local = local + 1;"); return local; } bump();', Env);
      Check(R.IsOk and (R.Value.Kind = gpJsValueNumber) and (R.Value.Number = 4),
        'direct eval mutates function local');
      // Indirect eval falls back to the global scope.
      R := TGpJsEvaluator.ExecSource('var indirect = eval; indirect("var indirectX = 11;");', Env);
      Check(R.IsOk and (EvalStr('indirectX') = '11'), 'indirect eval declares globally');
      CheckEvalErr('eval("1 +");', 'eval syntax error propagates');

      // ---- function prototype constructor backlink ----
      R := TGpJsEvaluator.ExecSource('function F() {} new F().constructor === F;', Env);
      Check(R.IsOk and (R.Value.Kind = gpJsValueBoolean) and R.Value.BooleanValue,
        'function instance constructor');
      R := TGpJsEvaluator.ExecSource('function F2() {} F2.prototype.constructor === F2;', Env);
      Check(R.IsOk and (R.Value.Kind = gpJsValueBoolean) and R.Value.BooleanValue,
        'function prototype constructor');
      Check(EvalBool('Object.getOwnPropertyDescriptor(function F3() {}.prototype, ''constructor'').writable'),
        'prototype constructor writable');
      Check(not EvalBool('Object.getOwnPropertyDescriptor(function F4() {}.prototype, ''constructor'').enumerable'),
        'prototype constructor non-enumerable');
      Check(EvalBool('Object.getOwnPropertyDescriptor(function F5() {}.prototype, ''constructor'').configurable'),
        'prototype constructor configurable');
      R := TGpJsEvaluator.ExecSource('var arrowFn = () => 1;', Env);
      Check(R.IsOk and not EvalBool('''prototype'' in arrowFn'),
        'arrow function has no prototype');
      R := TGpJsEvaluator.ExecSource('class K {} new K().constructor === K;', Env);
      Check(R.IsOk and (R.Value.Kind = gpJsValueBoolean) and R.Value.BooleanValue,
        'class instance constructor');
      // The harness negative-runtime shape: a thrown user error's
      // constructor.name must resolve.
      R := TGpJsEvaluator.ExecSource(
        'function Test262Error(message) { this.message = message; }' + #10 +
        'var caught = null;' + #10 +
        'try { throw new Test262Error(); } catch (e) { caught = e; }', Env);
      Check(R.IsOk, 'user error throw/catch exec');
      Check(EvalStr('caught.constructor.name') = 'Test262Error',
        'thrown user error constructor.name');

  Env := nil;
  Realm.Free;

  Writeln('GpJsLineTerminatorTests PASS');
end.
