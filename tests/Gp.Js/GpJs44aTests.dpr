{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpJs44aTests;

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

{ 44.a: Symbol + BigInt value kinds. BigInt is arbitrary precision
  (sign + base-2^32 limbs). Staged: Symbol()/BigInt() constructors and
  well-known symbols are 44.f (proper string/Symbol property keys
  landed with the 44.e abstract operations); BigInt shift
  counts/exponents that do not fit Int64
  (or shifts above 1000000) fail instead of computing; member access
  on BigInt/Symbol primitives has no wrapper prototypes yet (44.f). }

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
  R: TGpJsEvalResult;
  V, W, Q, Rem: TGpJsValue;
  I64: Int64;
  S1, S2: TGpJsValue;
  LexR: TGpJsLexResult;
  ParseR: TGpJsParseResult;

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

procedure CheckExecBigInt(const Source: string; const Expected, Name: string);
var
  Res: TGpJsValue;
begin
  Res := ExecOk(Source);
  if (not Res.IsBigInt) or (Res.BigIntToString <> Expected) then
  begin
    Writeln('FAIL ', Name, ': got ', Res.ToJsString);
    Halt(1);
  end;
end;

procedure CheckExecError(const Source: string; const Name: string);
begin
  Check(not TGpJsEvaluator.ExecSource(Source, Env).IsOk, Name);
end;

function ParseBig(const S: string): TGpJsValue;
begin
  Check(TGpJsValue.TryMakeBigInt(S, Result), 'parse bigint ' + S);
end;

procedure CheckBig(const AValue: TGpJsValue; const Expected, Name: string);
begin
  if (not AValue.IsBigInt) or (AValue.BigIntToString <> Expected) then
  begin
    Writeln('FAIL ', Name, ': got ', AValue.ToJsString);
    Halt(1);
  end;
end;

begin
  ReportMemoryLeaksOnShutdown := True;

  // ---- value level: BigInt construction ----
  V := TGpJsValue.MakeBigInt64(0);
  Check(V.IsBigInt and V.IsBigIntZero, '0n zero');
  Check(not V.ToBoolean, '0n falsy');
  Check(V.ToJsString = '0', '0n string');
  V := TGpJsValue.MakeBigInt64(-42);
  Check(V.ToJsString = '-42', '-42n string');
  Check(V.ToBoolean, '-42n truthy');
  Check(not V.IsBigIntZero, '-42n nonzero');
  Check(TGpJsValue.MakeBigInt64(Low(Int64)).BigIntToString =
    '-9223372036854775808', 'Int64 min bigint');
  Check(TGpJsValue.MakeUndefined.BigIntToString = '', 'non-bigint decimal empty');

  CheckBig(ParseBig('123456789012345678901234567890'),
    '123456789012345678901234567890', 'huge decimal roundtrip');
  CheckBig(ParseBig('  -0xFF '), '-255', 'hex string bigint');
  CheckBig(ParseBig('0b101'), '5', 'binary string bigint');
  CheckBig(ParseBig('0o17'), '15', 'octal string bigint');
  CheckBig(ParseBig('+42'), '42', 'plus string bigint');
  CheckBig(ParseBig(''), '0', 'empty string bigint is 0n');
  CheckBig(ParseBig('  '), '0', 'blank string bigint is 0n');
  CheckBig(ParseBig('000123'), '123', 'string bigint leading zeros');
  CheckBig(ParseBig('-0'), '0', 'negative zero bigint normalizes');
  Check(not TGpJsValue.TryMakeBigInt('1.5', V), 'fraction string not bigint');
  Check(not TGpJsValue.TryMakeBigInt('1e3', V), 'exponent string not bigint');
  Check(not TGpJsValue.TryMakeBigInt('12a', V), 'trailing junk not bigint');
  Check(not TGpJsValue.TryMakeBigInt('0x', V), 'bare prefix not bigint');
  Check(not TGpJsValue.TryMakeBigInt('1_000', V), 'underscore string not bigint');
  Check(not TGpJsValue.TryMakeBigInt('-', V), 'bare sign not bigint');
  Check(not TGpJsValue.TryMakeBigInt('1n', V), 'suffix string not bigint');

  // ---- value level: BigInt arithmetic ----
  Check(GpJsBigIntAdd(ParseBig('9223372036854775807'), TGpJsValue.MakeBigInt64(1), W),
    'add beyond Int64 ok');
  CheckBig(W, '9223372036854775808', 'add beyond Int64');
  Check(GpJsBigIntSub(TGpJsValue.MakeBigInt64(5), TGpJsValue.MakeBigInt64(9), W), 'sub ok');
  CheckBig(W, '-4', 'sub to negative');
  Check(GpJsBigIntMul(ParseBig('999999999999'), ParseBig('999999999999'), W), 'mul ok');
  CheckBig(W, '999999999998000000000001', 'mul squares');
  Check(GpJsBigIntDivMod(ParseBig('-7'), TGpJsValue.MakeBigInt64(2), Q, Rem), 'divmod ok');
  CheckBig(Q, '-3', 'div truncates toward zero');
  CheckBig(Rem, '-1', 'remainder takes dividend sign');
  Check(GpJsBigIntDivMod(TGpJsValue.MakeBigInt64(7), TGpJsValue.MakeBigInt64(-2), Q, Rem),
    'divmod neg divisor ok');
  CheckBig(Q, '-3', 'div neg divisor truncates');
  CheckBig(Rem, '1', 'remainder sign with neg divisor');
  Check(not GpJsBigIntDivMod(TGpJsValue.MakeBigInt64(1), TGpJsValue.MakeBigInt64(0), Q, Rem),
    'div by zero fails');
  Check(GpJsBigIntPow(TGpJsValue.MakeBigInt64(2), TGpJsValue.MakeBigInt64(64), W), 'pow ok');
  CheckBig(W, '18446744073709551616', 'pow 2^64');
  Check(GpJsBigIntPow(TGpJsValue.MakeBigInt64(0), TGpJsValue.MakeBigInt64(0), W), 'pow 0^0 ok');
  CheckBig(W, '1', 'pow 0^0 is 1');
  Check(not GpJsBigIntPow(TGpJsValue.MakeBigInt64(2), TGpJsValue.MakeBigInt64(-1), W),
    'negative exponent fails');
  Check(GpJsBigIntPow(TGpJsValue.MakeBigInt64(1), ParseBig('9223372036854775807'), W),
    'pow 1^huge ok');
  CheckBig(W, '1', 'pow 1^huge is 1');
  Check(GpJsBigIntPow(TGpJsValue.MakeBigInt64(-1), ParseBig('9223372036854775807'), W),
    'pow (-1)^huge odd ok');
  CheckBig(W, '-1', 'pow (-1)^odd is -1');
  Check(not GpJsBigIntPow(TGpJsValue.MakeBigInt64(2), ParseBig('2000000'), W),
    'pow result-bits guard');
  Check(GpJsBigIntBitAnd(TGpJsValue.MakeBigInt64(5), TGpJsValue.MakeBigInt64(3), W), 'band ok');
  CheckBig(W, '1', '5n & 3n');
  Check(GpJsBigIntBitOr(TGpJsValue.MakeBigInt64(5), TGpJsValue.MakeBigInt64(3), W), 'bor ok');
  CheckBig(W, '7', '5n | 3n');
  Check(GpJsBigIntBitXor(TGpJsValue.MakeBigInt64(5), TGpJsValue.MakeBigInt64(3), W), 'bxor ok');
  CheckBig(W, '6', '5n ^ 3n');
  Check(GpJsBigIntBitAnd(TGpJsValue.MakeBigInt64(-1), TGpJsValue.MakeBigInt64(255), W),
    'band neg ok');
  CheckBig(W, '255', '-1n & 255n');
  Check(GpJsBigIntBitNot(TGpJsValue.MakeBigInt64(5), W), 'bnot ok');
  CheckBig(W, '-6', '~5n');
  Check(GpJsBigIntBitNot(TGpJsValue.MakeBigInt64(0), W), 'bnot zero ok');
  CheckBig(W, '-1', '~0n');
  Check(GpJsBigIntNegate(TGpJsValue.MakeBigInt64(7), W), 'negate ok');
  CheckBig(W, '-7', 'negate 7n');
  Check(GpJsBigIntShiftLeft(TGpJsValue.MakeBigInt64(1), TGpJsValue.MakeBigInt64(64), W),
    'shl ok');
  CheckBig(W, '18446744073709551616', '1n << 64n');
  Check(GpJsBigIntShiftRight(TGpJsValue.MakeBigInt64(-8), TGpJsValue.MakeBigInt64(2), W),
    'shr ok');
  CheckBig(W, '-2', '-8n >> 2n arithmetic');
  Check(GpJsBigIntShiftRight(TGpJsValue.MakeBigInt64(-1), TGpJsValue.MakeBigInt64(100), W),
    'shr neg all-ones ok');
  CheckBig(W, '-1', '-1n >> 100n stays -1');
  Check(not GpJsBigIntShiftLeft(TGpJsValue.MakeBigInt64(1), TGpJsValue.MakeBigInt64(-1), W),
    'negative shift count fails');
  Check(GpJsBigIntCompare(TGpJsValue.MakeBigInt64(-5), TGpJsValue.MakeBigInt64(3)) < 0,
    'bigint compare less');
  Check(GpJsBigIntCompare(ParseBig('-9223372036854775808'),
    ParseBig('-9223372036854775809')) > 0, 'bigint compare beyond Int64');
  Check(GpJsBigIntTryToInt64(TGpJsValue.MakeBigInt64(-5), I64) and (I64 = -5),
    'bigint to Int64');
  Check(not GpJsBigIntTryToInt64(ParseBig('9223372036854775808'), I64),
    'bigint overflow Int64 fails');
  Check(GpJsBigIntFromNumberTrunc(1e21, W), 'number to bigint ok');
  CheckBig(W, '1000000000000000000000', '1e21 exact bigint');
  Check(GpJsBigIntFromNumberTrunc(-1.9, W), 'fraction truncates');
  CheckBig(W, '-1', 'trunc -1.9 toward zero');
  Check(not GpJsBigIntFromNumberTrunc(Double.NaN, W), 'NaN not bigint');
  Check(not GpJsBigIntFromNumberTrunc(Double.PositiveInfinity, W), 'Infinity not bigint');

  // ---- value level: Symbol identity ----
  S1 := TGpJsValue.MakeSymbol('a');
  S2 := TGpJsValue.MakeSymbol('a');
  Check(S1.IsSymbol and (S1.Kind = gpJsValueSymbol), 'symbol kind');
  Check(S1.SymbolId <> 0, 'symbol id assigned');
  Check(S1.SymbolId <> S2.SymbolId, 'same-description symbols differ');
  V := S1;
  Check(V.SymbolId = S1.SymbolId, 'symbol copy keeps identity');
  Check(S1.SymbolDescription = 'a', 'symbol description');
  Check(S1.ToJsString = 'Symbol(a)', 'symbol string form');
  Check(TGpJsValue.MakeSymbol('').ToJsString = 'Symbol()', 'empty symbol string form');
  Check(S1.ToBoolean, 'symbol truthy');
  Check(not S1.IsBigInt and not S1.IsNullish, 'symbol predicates');

  // ---- lexer / parser ----
  LexR := TGpJsLexer.Tokenize('123n 0xFFn 0b101n');
  Check(LexR.IsOk, 'bigint lex ok');
  Check((Length(LexR.Value) >= 3) and (LexR.Value[0].Kind = gpJsTokenBigInt) and
    (LexR.Value[0].Text = '123'), 'decimal bigint token');
  Check((LexR.Value[1].Kind = gpJsTokenBigInt) and (LexR.Value[1].Text = '0xFF'),
    'hex bigint token');
  Check((LexR.Value[2].Kind = gpJsTokenBigInt) and (LexR.Value[2].Text = '0b101'),
    'binary bigint token');
  ParseR := TGpJsParser.ParseExpression('42n');
  Check(ParseR.IsOk and (ParseR.Value.Kind = gpJsNodeLiteralBigInt) and
    (ParseR.Value.StringValue = '42'), 'bigint literal node');

  Realm := TGpJsRealm.Create;
  Env := TGpJsEnvironment.Create(Realm);
  try
    // ---- execution: literals and typeof ----
    CheckExecBigInt('0n', '0', 'literal 0n');
    CheckExecBigInt('123n', '123', 'literal decimal');
    CheckExecBigInt('0xFFn', '255', 'literal hex');
    CheckExecBigInt('0XFFn', '255', 'literal hex upper prefix');
    CheckExecBigInt('0b101n', '5', 'literal binary');
    CheckExecBigInt('0o17n', '15', 'literal octal');
    CheckExecBigInt('123456789012345678901234567890n',
      '123456789012345678901234567890', 'literal huge');
    CheckExecStr('typeof 1n', 'bigint', 'typeof bigint');
    CheckExecStr('typeof (1n + 2n)', 'bigint', 'typeof bigint sum');

    // ---- execution: arithmetic (BigInt with BigInt only) ----
    CheckExecBigInt('1n + 2n', '3', 'bigint add');
    CheckExecBigInt('123456789012345678901234567890n + 10n',
      '123456789012345678901234567900', 'huge add');
    CheckExecBigInt('10n - 1n', '9', 'bigint sub');
    CheckExecBigInt('6n * 7n', '42', 'bigint mul');
    CheckExecBigInt('10n / 3n', '3', 'bigint div truncates');
    CheckExecBigInt('-7n / 2n', '-3', 'bigint div negative');
    CheckExecBigInt('10n % 3n', '1', 'bigint mod');
    CheckExecBigInt('-7n % 2n', '-1', 'bigint mod negative');
    CheckExecBigInt('2n ** 64n', '18446744073709551616', 'bigint pow');
    CheckExecBigInt('5n & 3n', '1', 'bigint band');
    CheckExecBigInt('5n | 3n', '7', 'bigint bor');
    CheckExecBigInt('5n ^ 3n', '6', 'bigint bxor');
    CheckExecBigInt('~5n', '-6', 'bigint bnot');
    CheckExecBigInt('1n << 64n', '18446744073709551616', 'bigint shl');
    CheckExecBigInt('-8n >> 2n', '-2', 'bigint shr arithmetic');
    CheckExecBigInt('-5n', '-5', 'bigint unary minus');
    CheckExecStr('"" + 12n', '12', 'bigint string concat left');
    CheckExecStr('"a" + "b"', 'ab', 'leading string expression statement');
    CheckExecStr('function g() { "a" + "b"; return "ok"; } g()', 'ok',
      'leading string expression in function body');
    CheckExecStr('1n + "x"', '1x', 'bigint string concat right');
    CheckExecStr('`a${1n}b`', 'a1b', 'bigint in template');

    // ---- execution: equality / relational / truthiness ----
    CheckExecBool('1n === 1n', True, 'strict bigint equal');
    CheckExecBool('1n === 1', False, 'strict bigint vs number');
    CheckExecBool('1n !== 1', True, 'strict bigint vs number neq');
    CheckExecBool('1n == 1', True, 'loose bigint vs integral number');
    CheckExecBool('1n == 1.5', False, 'loose bigint vs fraction');
    CheckExecBool('9007199254740993n == 9007199254740992', False,
      'loose bigint vs rounded number exact');
    CheckExecBool('1n == "1"', True, 'loose bigint vs string');
    CheckExecBool('1n == "1.5"', False, 'loose bigint vs fraction string');
    CheckExecBool('0n == ""', True, 'loose 0n vs empty string');
    CheckExecBool('1n == true', True, 'loose bigint vs boolean');
    CheckExecBool('1n < 2', True, 'bigint less number');
    CheckExecBool('2n > 1.5', True, 'bigint greater fraction');
    CheckExecBool('2n <= 2', True, 'bigint less-equal integral');
    CheckExecBool('2n >= 2.5', False, 'bigint greater-equal fraction');
    CheckExecBool('-2n < -1.5', True, 'negative bigint less fraction');
    CheckExecBool('1n < "2"', True, 'bigint less string');
    CheckExecBool('1n < "x"', False, 'bigint less unparseable string');
    CheckExecBool('1n >= "x"', False, 'bigint geq unparseable string');
    CheckExecBool('!0n', True, '0n falsy');
    CheckExecBool('!5n', False, 'nonzero bigint truthy');
    CheckExecBool('0n ? true : false', False, '0n conditional');
    CheckExecStr('(1n === 1) ? "y" : "n"', 'n', 'ternary on strict mismatch');

    // ---- execution: compound assignment and update ----
    CheckExecBigInt('var x = 1n; x += 2n; x', '3', 'bigint +=');
    CheckExecBigInt('var m = 10n; m %= 3n; m', '1', 'bigint %=');
    CheckExecBigInt('var y = 5n; y++; y', '6', 'bigint postfix stores');
    CheckExecBigInt('var y2 = 5n; y2++', '5', 'bigint postfix old value');
    CheckExecBigInt('var y3 = 5n; ++y3', '6', 'bigint prefix new value');
    CheckExecBigInt('var y4 = 5n; y4--; y4', '4', 'bigint postfix -- stores');
    CheckExecBigInt('var o = {n: 1n}; o.n += 2n; o.n', '3', 'bigint += member');
    CheckExecStr('var o2 = {1n: "key"}; o2[1]', 'key', 'bigint property key');

    // ---- execution: errors ----
    CheckExecError('1n + 1', 'mix bigint + number');
    CheckExecError('1n - "1"', 'mix bigint - string number');
    CheckExecError('1n + true', 'mix bigint + boolean');
    CheckExecError('+1n', 'unary plus bigint');
    CheckExecError('1n / 0n', 'bigint div by zero');
    CheckExecError('1n % 0n', 'bigint mod by zero');
    CheckExecError('2n ** -1n', 'bigint negative exponent');
    CheckExecError('1n >>> 1n', 'bigint unsigned shift');
    CheckExecError('1n << 1', 'bigint shift by number');
    CheckExecError('1 << 1n', 'number shift by bigint');
    CheckExecError('1.5n', 'fraction bigint literal');
    CheckExecError('1e3n', 'exponent bigint literal');
    CheckExecError('0123n', 'leading-zero bigint literal');
    CheckExecError('0xFFn5', 'trailing junk after bigint literal');
    CheckExecError('.5n', 'leading-dot bigint literal');

    // ---- execution: Symbols created through the Pascal API ----
    Env.Define('s1', S1);
    Env.Define('s2', S2);
    Env.Define('s1again', S1);
    V := ExecOk('s1');
    Check(V.IsSymbol and (V.SymbolId = S1.SymbolId), 'symbol roundtrip identity');
    Check(V.ToJsString = 'Symbol(a)', 'symbol exec string form');
    CheckExecStr('typeof s1', 'symbol', 'typeof symbol');
    CheckExecBool('s1 === s1', True, 'symbol strict self');
    CheckExecBool('s1 === s1again', True, 'symbol strict copy');
    CheckExecBool('s1 === s2', False, 'symbol strict distinct');
    CheckExecBool('s1 == s2', False, 'symbol loose distinct');
    CheckExecBool('s1 == s1', True, 'symbol loose self');
    CheckExecBool('s1 === "Symbol(a)"', False, 'symbol vs its string form');
    CheckExecBool('!s1', False, 'symbol truthy');
    CheckExecBool('s1 ? true : false', True, 'symbol conditional');
    CheckExecError('s1 + ""', 'symbol string concat');
    CheckExecError('"" + s1', 'symbol string concat right');
    CheckExecError('+s1', 'unary plus symbol');
    CheckExecError('-s1', 'unary minus symbol');
    CheckExecError('~s1', 'bitnot symbol');
    CheckExecError('s1 < s2', 'symbol relational');
    CheckExecError('`x${s1}`', 'symbol in template');
  finally
    Env := nil;
    Realm.Free;
  end;

  Writeln('GpJs44aTests PASS');
end.
