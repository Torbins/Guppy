{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpJs42aTests;

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

{ Step 42.a audit regressions for the pure-Pascal Gp.Js foundation:
  string relational comparison, unary ** grammar, conditional comma
  branch, legacy octal string escapes, shortest round-trip number
  formatting (incl. exact digits), StringNumericLiteral validation,
  signed-zero division, member delete, SetProperty attribute
  preservation, nil-realm environments, evaluator exception guard.
  Staged areas unchanged: no ToPrimitive/accessors, no unicode
  identifiers, no template/regex, numeric separators rejected. }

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

procedure CheckNumber(const V: TGpJsValue; const Expected: Double; const Name: string);
begin
  if (V.Kind <> gpJsValueNumber) or (not SameValue(V.Number, Expected, 1.0e-9)) then
  begin
    Writeln('FAIL ', Name, ': got ', V.ToJsString);
    Halt(1);
  end;
end;

procedure CheckString(const V: TGpJsValue; const Expected, Name: string);
begin
  if (V.Kind <> gpJsValueString) or (V.StringValue <> Expected) then
  begin
    Writeln('FAIL ', Name, ': got ', V.ToJsString);
    Halt(1);
  end;
end;

procedure CheckBoolean(const V: TGpJsValue; const Expected: Boolean; const Name: string);
begin
  if (V.Kind <> gpJsValueBoolean) or (V.BooleanValue <> Expected) then
  begin
    Writeln('FAIL ', Name, ': got ', V.ToJsString);
    Halt(1);
  end;
end;

var
  Realm: TGpJsRealm;
  Env: IGpJsEnvironment;
  Obj, Proto: IGpJsObject;
  P: TGpJsProperty;
  V: TGpJsValue;
  R: TGpJsEvalResult;
  A, B, Sum: Double;
  BadNode: TGpJsNode;
  NilEnv: IGpJsEnvironment;
  HeapBefore: Integer;

  function EvalOrHalt(const Source: string): TGpJsValue;
  var
    E: TGpJsEvalResult;
  begin
    E := TGpJsEvaluator.EvalSource(Source, Env);
    if not E.IsOk then
    begin
      Writeln('FAIL eval ', Source, ': ', E.Error.Message);
      Halt(1);
    end;
    Result := E.Value;
  end;

begin
  ReportMemoryLeaksOnShutdown := True;
  Realm := TGpJsRealm.Create;
  Env := TGpJsEnvironment.Create(Realm);
  try
    // ---- string relational comparison (lexicographic, not numeric) ----
    CheckBoolean(EvalOrHalt('''a'' < ''b'''), True, 'string a < b');
    CheckBoolean(EvalOrHalt('''10'' < ''9'''), True, 'string 10 < 9 lexicographic');
    CheckBoolean(EvalOrHalt('''10'' > ''9'''), False, 'string 10 > 9 lexicographic');
    CheckBoolean(EvalOrHalt('''abc'' <= ''abc'''), True, 'string <= equal');
    CheckBoolean(EvalOrHalt(''''' < ''a'''), True, 'empty string < a');
    CheckBoolean(EvalOrHalt('''b'' >= ''a'''), True, 'string b >= a');
    // numeric comparisons unchanged
    CheckBoolean(EvalOrHalt('10 < 9'), False, 'number 10 < 9');
    CheckBoolean(EvalOrHalt('''10'' < 9'), False, 'mixed string-number numeric');

    // ---- exponentiation: unary left operand is a syntax error ----
    Check(not TGpJsParser.ParseExpression('-2 ** 2').IsOk, 'unary minus left of ** rejected');
    Check(not TGpJsParser.ParseExpression('!true ** 2').IsOk, 'not left of ** rejected');
    Check(not TGpJsParser.ParseExpression('typeof 1 ** 2').IsOk, 'typeof left of ** rejected');
    Check(TGpJsParser.ParseExpression('(-2) ** 2').IsOk, 'parenthesized unary left of ** ok');
    CheckNumber(EvalOrHalt('(-2) ** 2'), 4, '(-2) ** 2 = 4');
    CheckNumber(EvalOrHalt('2 ** -2'), 0.25, '2 ** -2 = 0.25');

    // ---- conditional: comma sequence needs parentheses in the branch ----
    Check(not TGpJsParser.ParseExpression('true ? 1, 2 : 3').IsOk, 'comma in consequent rejected');
    CheckNumber(EvalOrHalt('true ? 1 : 3'), 1, 'conditional then');
    CheckNumber(EvalOrHalt('false ? 1 : true ? 2 : 3'), 2, 'nested conditional else');

    // ---- legacy octal string escapes ----
    CheckString(EvalOrHalt('''\101'''), 'A', 'octal escape 101 = A');
    CheckString(EvalOrHalt('''\07'''), #7, 'octal escape 07 = BEL');
    CheckString(EvalOrHalt('''\377'''), Char(255), 'octal escape 377');
    CheckString(EvalOrHalt('''\400'''), ' 0', 'octal escape 400 = space + 0');
    CheckString(EvalOrHalt('''\8'''), '8', 'non-octal digit escape 8');
    V := EvalOrHalt('''\0''');
    Check((V.Kind = gpJsValueString) and (Length(V.StringValue) = 1) and
      (V.StringValue[1] = #0), 'escape 0 is NUL');

    // ---- signed zero division ----
    V := EvalOrHalt('1 / -0');
    Check(IsInfinite(V.Number) and (V.Number < 0), '1 / -0 = -Infinity');
    V := EvalOrHalt('-1 / -0');
    Check(IsInfinite(V.Number) and (V.Number > 0), '-1 / -0 = +Infinity');
    V := EvalOrHalt('1 / (0 / -1)');
    Check(IsInfinite(V.Number) and (V.Number < 0), '1 / -0 via 0 / -1');

    // ---- number formatting: JS layout + shortest round-trip ----
    Check(TGpJsValue.MakeNumber(1e20).ToJsString = '100000000000000000000', 'format 1e20 positional');
    Check(TGpJsValue.MakeNumber(1e21).ToJsString = '1e+21', 'format 1e21 exponential');
    Check(TGpJsValue.MakeNumber(123456789012345680000.0).ToJsString = '123456789012345680000', 'format big integer');
    Check(TGpJsValue.MakeNumber(1e-6).ToJsString = '0.000001', 'format 1e-6 positional');
    Check(TGpJsValue.MakeNumber(1e-7).ToJsString = '1e-7', 'format 1e-7 exponential');
    Check(TGpJsValue.MakeNumber(5e-324).ToJsString = '5e-324', 'format min subnormal');
    Check(TGpJsValue.MakeNumber(1.7976931348623157e308).ToJsString = '1.7976931348623157e+308', 'format DBL_MAX');
    Check(TGpJsValue.MakeNumber(123.456).ToJsString = '123.456', 'format decimal');
    Check(TGpJsValue.MakeNumber(1e15).ToJsString = '1000000000000000', 'format 1e15');
    A := 0.1;
    B := 0.2;
    Sum := A + B;
    Check(TGpJsValue.MakeNumber(Sum).ToJsString = '0.30000000000000004', 'format 0.1 + 0.2 runtime');
    Check(TGpJsEvaluator.EvalSource('0.1 + 0.2', Env).Value.ToJsString = '0.30000000000000004', 'format 0.1 + 0.2 evaluated');
    // round-trip: formatted string parses back to the identical Double
    Check(TGpJsValue.MakeString(TGpJsValue.MakeNumber(1.0 / 3.0).ToJsString).ToNumber = 1.0 / 3.0, 'roundtrip 1/3');
    Check(TGpJsValue.MakeString(TGpJsValue.MakeNumber(Sum).ToJsString).ToNumber = Sum, 'roundtrip sum');

    // ---- string to number grammar ----
    Check(IsNan(TGpJsValue.MakeString('inf').ToNumber), 'inf string is NaN (not Infinity)');
    Check(IsNan(TGpJsValue.MakeString('infinity').ToNumber), 'lowercase infinity NaN');
    Check(IsInfinite(TGpJsValue.MakeString('Infinity').ToNumber), 'Infinity string');
    Check(IsNan(TGpJsValue.MakeString('1,000').ToNumber), 'grouped digits NaN');
    Check(IsNan(TGpJsValue.MakeString('0x').ToNumber), 'bare 0x NaN');
    Check(IsNan(TGpJsValue.MakeString('-0x10').ToNumber), 'signed hex NaN');
    Check(TGpJsValue.MakeString('.5').ToNumber = 0.5, 'leading dot number');
    Check(TGpJsValue.MakeString('5.').ToNumber = 5, 'trailing dot number');
    Check(TGpJsValue.MakeString(#$00A0 + '42' + #$00A0).ToNumber = 42, 'NBSP trimmed');
    Check(TGpJsValue.MakeString(#$FEFF + '7').ToNumber = 7, 'BOM trimmed');

    // ---- member delete ----
    Proto := TGpJsObject.Create;
    try
      Proto.SetProperty('inherited', TGpJsValue.MakeNumber(1));
      Obj := TGpJsObject.Create;
      try
        Obj.TrySetPrototype(Proto);
        Obj.SetProperty('x', TGpJsValue.MakeNumber(9)); // configurable
        Obj.DefineOwnProperty('locked', TGpJsValue.MakeNumber(1), True, True, False);
        Env.Define('o', TGpJsValue.MakeObject(Obj));
        CheckBoolean(EvalOrHalt('delete o.x'), True, 'delete configurable own');
        Check(not Obj.HasOwn('x'), 'deleted own gone');
        CheckBoolean(EvalOrHalt('delete o.locked'), False, 'delete non-configurable false');
        Check(Obj.HasOwn('locked'), 'non-configurable kept');
        CheckBoolean(EvalOrHalt('delete o.inherited'), True, 'delete inherited true, untouched');
        Check(Proto.HasOwn('inherited'), 'prototype property kept');
        CheckBoolean(EvalOrHalt('delete o.missing'), True, 'delete missing true');
        R := TGpJsEvaluator.EvalSource('delete missingBase.x', Env);
        Check(not R.IsOk, 'delete on undefined base is error');
      finally
        // Obj is owned by the Env binding interface ref; deleting the
        // binding destroys it (never raw-Free a wrapped object).
        Env.Delete('o');
      end;
    finally
      Proto := nil;
    end;

    // ---- SetProperty preserves attributes / respects writable ----
    Obj := TGpJsObject.Create;
    try
      Obj.DefineOwnProperty('h', TGpJsValue.MakeNumber(1), True, False, True);
      Obj.SetProperty('h', TGpJsValue.MakeNumber(2));
      Check(Obj.TryGetOwn('h', P) and (P.Value.Number = 2) and P.Writable and
        (not P.Enumerable) and P.Configurable, 'set preserves attributes');
      Obj.DefineOwnProperty('ro', TGpJsValue.MakeNumber(1), False, True, True);
      Obj.SetProperty('ro', TGpJsValue.MakeNumber(2));
      Check(Obj.TryGetOwnValue('ro', V) and (V.Number = 1), 'set on non-writable own is no-op');
      Proto := TGpJsObject.Create;
      try
        Obj.TrySetPrototype(Proto);
        Proto.DefineOwnProperty('pw', TGpJsValue.MakeNumber(1), True, True, True);
        Proto.DefineOwnProperty('pnw', TGpJsValue.MakeNumber(1), False, True, True);
        Obj.SetProperty('pw', TGpJsValue.MakeNumber(3));
        Check(Obj.TryGetOwnValue('pw', V) and (V.Number = 3), 'set creates own over writable proto');
        Check(Proto.TryGetOwnValue('pw', V) and (V.Number = 1), 'proto value unchanged');
        Obj.SetProperty('pnw', TGpJsValue.MakeNumber(3));
        Check(not Obj.HasOwn('pnw'), 'non-writable proto blocks create');
      finally
        Proto := nil;
      end;
    finally
      Obj := nil;
    end;

    // ---- evaluator boundary: malformed AST is Err, not an exception ----
    BadNode := Default(TGpJsNode);
    BadNode.Kind := gpJsNodeUnary; // no children: EvalNode would raise
    R := TGpJsEvaluator.Eval(BadNode, Env);
    Check(not R.IsOk, 'malformed unary AST returns Err');

    // ---- nil-realm environment has its own root scope ----
    NilEnv := TGpJsEnvironment.Create(nil);
    try
      NilEnv.Define('n', TGpJsValue.MakeNumber(5));
      Check(NilEnv.TryGet('n', V) and (V.Number = 5), 'nil-realm env works');
      // Realm-less envs own a GC heap: executions register into it
      // and collect through it (no heap-less execution path remains).
      R := TGpJsEvaluator.ExecSource('var o = {}; o.self = o; o = undefined;', NilEnv);
      Check(R.IsOk, 'nil-realm exec ok');
      Check(NilEnv.Heap.RegisteredCount >= 3, 'nil-realm heap registered');
      HeapBefore := NilEnv.Heap.RegisteredCount;
      NilEnv.Heap.CollectAll;
      Check(NilEnv.Heap.RegisteredCount < HeapBefore, 'nil-realm cycle reclaimed');
      Check(NilEnv.TryGet('n', V) and (V.Number = 5), 'nil-realm binding survives collect');
    finally
      NilEnv.Shutdown; // own-heap cycle must break first (ARC)
      NilEnv := nil; // registered interfaced env: release, never Free
    end;
  finally
    Env := nil;
    Realm.Free;
  end;

  Writeln('GpJs42aTests PASS');
end.
