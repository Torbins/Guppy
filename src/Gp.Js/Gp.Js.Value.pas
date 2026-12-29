{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

unit Gp.Js.Value;

{$ALIGN 8}
{$MINENUMSIZE 4}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

interface

const
  GpJsValueUnitVersion = 1;

type
  IGpJsValueObject = interface
    ['{4F8A6D25-8F1A-4C6B-9B7F-6B5F3A9C4E10}']
  end;

  TGpJsValueKind = (
    gpJsValueUndefined,
    gpJsValueNull,
    gpJsValueBoolean,
    gpJsValueNumber,
    gpJsValueString,
    gpJsValueObject,
    // 44.a: appended kinds; existing ordinals stay stable.
    gpJsValueBigInt,
    gpJsValueSymbol
  );

  TGpJsValue = record
    Kind: TGpJsValueKind;
    BooleanValue: Boolean;
    Number: Double;
    StringValue: string;
    ObjectValue: IGpJsValueObject;
    // 44.a BigInt: sign + magnitude (little-endian base 2^32 limbs,
    // no trailing zero limbs; zero is an empty magnitude, sign false).
    BigIntLimbs: TArray<Cardinal>;
    BigIntNegative: Boolean;
    // 44.a Symbol: unique nonempty identity (0 unused) + description.
    SymbolId: Int64;
    SymbolRegistered: Boolean;
    SymbolDescription: string;
    class function MakeUndefined: TGpJsValue; static; inline;
    class function MakeNull: TGpJsValue; static; inline;
    class function MakeBoolean(const AValue: Boolean): TGpJsValue; static; inline;
    class function MakeNumber(const AValue: Double): TGpJsValue; static; inline;
    class function MakeString(const AValue: string): TGpJsValue; static; inline;
    class function MakeObject(const AValue: IGpJsValueObject): TGpJsValue; static; inline;
    class function MakeBigInt64(const AValue: Int64): TGpJsValue; static;
    // StringBigInt grammar: JS-trimmed, optional sign, then 0x/0b/0o or
    // decimal digits (empty string parses to 0n per spec; underscores,
    // fractions and exponents are rejected).
    class function TryMakeBigInt(const AText: string; out AValue: TGpJsValue): Boolean; static;
    class function MakeSymbol(const ADescription: string): TGpJsValue; static;
    function IsUndefined: Boolean; inline;
    function IsNull: Boolean; inline;
    function IsNullish: Boolean; inline;
    function IsBoolean: Boolean; inline;
    function IsNumber: Boolean; inline;
    function IsString: Boolean; inline;
    function IsObject: Boolean; inline;
    function IsBigInt: Boolean; inline;
    function IsSymbol: Boolean; inline;
    function IsBigIntZero: Boolean; inline;
    function BigIntToString: string;
    function BigIntToNumber: Double;
    function ToBoolean: Boolean;
    function ToNumber: Double;
    function ToJsString: string;
  end;

  // 44.a BigInt arithmetic over TGpJsValue operands. All functions
  // return False without a result when an operand is not a BigInt or
  // the operation is undefined (division by zero, negative exponent
  // or shift count, shift count above the staged 1000000 cap, or a
  // pow result estimated above ~10^6 bits).
  function GpJsBigIntCompare(const A, B: TGpJsValue): Integer;
  function GpJsBigIntAdd(const A, B: TGpJsValue; out AResult: TGpJsValue): Boolean;
  function GpJsBigIntSub(const A, B: TGpJsValue; out AResult: TGpJsValue): Boolean;
  function GpJsBigIntMul(const A, B: TGpJsValue; out AResult: TGpJsValue): Boolean;
  function GpJsBigIntDivMod(const A, B: TGpJsValue; out AQuotient, ARemainder: TGpJsValue): Boolean;
  function GpJsBigIntPow(const A, B: TGpJsValue; out AResult: TGpJsValue): Boolean;
  function GpJsBigIntBitAnd(const A, B: TGpJsValue; out AResult: TGpJsValue): Boolean;
  function GpJsBigIntBitOr(const A, B: TGpJsValue; out AResult: TGpJsValue): Boolean;
  function GpJsBigIntBitXor(const A, B: TGpJsValue; out AResult: TGpJsValue): Boolean;
  function GpJsBigIntBitNot(const A: TGpJsValue; out AResult: TGpJsValue): Boolean;
  function GpJsBigIntNegate(const A: TGpJsValue; out AResult: TGpJsValue): Boolean;
  function GpJsBigIntShiftLeft(const A, B: TGpJsValue; out AResult: TGpJsValue): Boolean;
  function GpJsBigIntShiftRight(const A, B: TGpJsValue; out AResult: TGpJsValue): Boolean;
  function GpJsBigIntTryToInt64(const A: TGpJsValue; out AValue: Int64): Boolean;
  // Exact conversion of a finite Double truncated toward zero.
  function GpJsBigIntFromNumberTrunc(const AValue: Double; out AResult: TGpJsValue): Boolean;
  // 44.e: the well-known @@toPrimitive symbol (Symbol.toPrimitive;
  // the Symbol builtin that exposes it to JS is 44.f).
  function GpJsSymbolToPrimitive: TGpJsValue;
  // 44.f: well-known symbols by name ('iterator', 'toPrimitive',
  // 'toStringTag', ...), created lazily with description
  // 'Symbol.<name>'; identity is stable per name.
  function GpJsWellKnownSymbol(const AName: string): TGpJsValue;
  // 44.f: BigInt toString in radix 2..36 (canonical digits, sign).
  function GpJsBigIntToStringRadix(const AValue: TGpJsValue;
    const ARadix: Integer; out AResult: string): Boolean;
  // 44.f completion: exact-decimal Number formatting (the exact
  // binary64 value rounded half-up at the requested precision,
  // matching Number.prototype.toFixed/toPrecision/toExponential).
  function GpJsNumberToFixedString(const AValue: Double;
    const ADigits: Integer; out AResult: string): Boolean;
  function GpJsNumberToPrecisionString(const AValue: Double;
    const APrec: Integer; out AResult: string): Boolean;
  function GpJsNumberToExponentialString(const AValue: Double;
    const ADigits: Integer; const AHasDigits: Boolean;
    out AResult: string): Boolean;
  // Correctly rounded decimal -> binary64 conversion (ECMA-262
  // StringToNumber / numeric literals). The RTL TryStrToFloat rounds
  // long digit strings incorrectly (999999999999999900000 becomes
  // 1e21), so decimal text goes through exact big-integer arithmetic
  // with round-half-to-even instead. Accepts [sign] digits [. digits]
  // [e[sign] digits] with at least one digit; False otherwise.
  function GpJsParseDecimal(const AText: string; out AValue: Double): Boolean;
  function IsJsWhitespaceChar(const C: Char): Boolean; inline;

implementation

uses
  System.Math,
  System.SysUtils;

function MakeValue(const Kind: TGpJsValueKind): TGpJsValue; inline;
begin
  Result := Default(TGpJsValue);
  Result.Kind := Kind;
end;

class function TGpJsValue.MakeUndefined: TGpJsValue;
begin
  Result := MakeValue(gpJsValueUndefined);
end;

class function TGpJsValue.MakeNull: TGpJsValue;
begin
  Result := MakeValue(gpJsValueNull);
end;

class function TGpJsValue.MakeBoolean(const AValue: Boolean): TGpJsValue;
begin
  Result := MakeValue(gpJsValueBoolean);
  Result.BooleanValue := AValue;
end;

class function TGpJsValue.MakeNumber(const AValue: Double): TGpJsValue;
begin
  Result := MakeValue(gpJsValueNumber);
  Result.Number := AValue;
end;

class function TGpJsValue.MakeString(const AValue: string): TGpJsValue;
begin
  Result := MakeValue(gpJsValueString);
  Result.StringValue := AValue;
end;

class function TGpJsValue.MakeObject(const AValue: IGpJsValueObject): TGpJsValue;
begin
  Result := MakeValue(gpJsValueObject);
  Result.ObjectValue := AValue;
end;

function TGpJsValue.IsUndefined: Boolean;
begin
  Result := Kind = gpJsValueUndefined;
end;

function TGpJsValue.IsNull: Boolean;
begin
  Result := Kind = gpJsValueNull;
end;

function TGpJsValue.IsNullish: Boolean;
begin
  Result := (Kind = gpJsValueUndefined) or (Kind = gpJsValueNull);
end;

function TGpJsValue.IsBoolean: Boolean;
begin
  Result := Kind = gpJsValueBoolean;
end;

function TGpJsValue.IsNumber: Boolean;
begin
  Result := Kind = gpJsValueNumber;
end;

function TGpJsValue.IsString: Boolean;
begin
  Result := Kind = gpJsValueString;
end;

function TGpJsValue.IsObject: Boolean;
begin
  Result := Kind = gpJsValueObject;
end;

function TGpJsValue.IsBigInt: Boolean;
begin
  Result := Kind = gpJsValueBigInt;
end;

function TGpJsValue.IsSymbol: Boolean;
begin
  Result := Kind = gpJsValueSymbol;
end;

function TGpJsValue.IsBigIntZero: Boolean;
begin
  Result := IsBigInt and (Length(BigIntLimbs) = 0);
end;

function TGpJsValue.ToBoolean: Boolean;
begin
  case Kind of
    gpJsValueUndefined, gpJsValueNull:
      Result := False;
    gpJsValueBoolean:
      Result := BooleanValue;
    gpJsValueNumber:
      Result := (not IsNan(Number)) and (Number <> 0);
    gpJsValueString:
      Result := StringValue <> '';
    gpJsValueBigInt:
      Result := not IsBigIntZero;
    gpJsValueSymbol:
      Result := True;
    gpJsValueObject:
      Result := True;
  else
    Result := False;
  end;
end;

function ParseBasePrefixedInteger(const S: string; const Base: Integer; var Value: Double): Boolean;
var
  I, Digit, N: Integer;
  C: Char;
begin
  Value := 0;
  N := Length(S);
  if N = 0 then
    Exit(False);
  for I := 1 to N do
  begin
    C := S[I];
    if Base = 16 then
    begin
      if (C >= '0') and (C <= '9') then
        Digit := Ord(C) - Ord('0')
      else if (C >= 'a') and (C <= 'f') then
        Digit := Ord(C) - Ord('a') + 10
      else if (C >= 'A') and (C <= 'F') then
        Digit := Ord(C) - Ord('A') + 10
      else
        Exit(False);
    end
    else if Base = 8 then
    begin
      if not ((C >= '0') and (C <= '7')) then
        Exit(False);
      Digit := Ord(C) - Ord('0');
    end
    else
    begin
      if not ((C = '0') or (C = '1')) then
        Exit(False);
      Digit := Ord(C) - Ord('0');
    end;
    Value := Value * Base + Digit;
  end;
  Result := True;
end;

function IsJsWhitespaceChar(const C: Char): Boolean;
begin
  // ECMAScript WhiteSpace + LineTerminator code points (Trim in the RTL
  // only removes chars <= ' ', which misses NBSP/BOM/Unicode spaces).
  Result := (C = ' ') or (C = #9) or (C = #10) or (C = #11) or (C = #12) or
    (C = #13) or (C = #$00A0) or (C = #$1680) or (C = #$2028) or (C = #$2029) or
    (C = #$202F) or (C = #$205F) or (C = #$3000) or (C = #$FEFF) or
    ((C >= #$2000) and (C <= #$200A));
end;

function JsTrim(const S: string): string;
var
  First, Last: Integer;
begin
  First := 1;
  Last := Length(S);
  while (First <= Last) and IsJsWhitespaceChar(S[First]) do
    Inc(First);
  while (Last >= First) and IsJsWhitespaceChar(S[Last]) do
    Dec(Last);
  if First > Last then
    Exit('');
  Result := Copy(S, First, Last - First + 1);
end;

function IsDigitChar(const C: Char): Boolean; inline;
begin
  Result := (C >= '0') and (C <= '9');
end;

// StrDecimalLiteral (ECMA-262): [+-] (Digits [. Digits?] | . Digits) [Exp]
// Delphi TryStrToFloat is more permissive than JS (it accepts 'inf'),
// so the grammar is validated here and only then handed to the RTL.
function IsJsDecimalLiteral(const S: string): Boolean;
var
  I, N, Before, After, ExpDigits: Integer;
begin
  Result := False;
  N := Length(S);
  if N = 0 then
    Exit;
  I := 1;
  if (S[I] = '+') or (S[I] = '-') then
    Inc(I);
  Before := 0;
  while (I <= N) and IsDigitChar(S[I]) do
  begin
    Inc(Before);
    Inc(I);
  end;
  After := 0;
  if (I <= N) and (S[I] = '.') then
  begin
    Inc(I);
    while (I <= N) and IsDigitChar(S[I]) do
    begin
      Inc(After);
      Inc(I);
    end;
  end;
  if (Before = 0) and (After = 0) then
    Exit;
  if (I <= N) and ((S[I] = 'e') or (S[I] = 'E')) then
  begin
    Inc(I);
    if (I <= N) and ((S[I] = '+') or (S[I] = '-')) then
      Inc(I);
    ExpDigits := 0;
    while (I <= N) and IsDigitChar(S[I]) do
    begin
      Inc(ExpDigits);
      Inc(I);
    end;
    if ExpDigits = 0 then
      Exit;
  end;
  Result := I > N;
end;

function JsStringToNumber(const Source: string): Double;
var
  S, Prefix: string;
  N: Integer;
begin
  S := JsTrim(Source);
  if S = '' then
    Exit(0);
  if (S = 'Infinity') or (S = '+Infinity') then
    Exit(Double.PositiveInfinity);
  if S = '-Infinity' then
    Exit(Double.NegativeInfinity);

  N := Length(S);
  if N >= 3 then
  begin
    Prefix := Copy(S, 1, 2);
    if (Prefix = '0x') or (Prefix = '0X') then
    begin
      if ParseBasePrefixedInteger(Copy(S, 3, N - 2), 16, Result) then
        Exit;
      Exit(Double.NaN);
    end;
    if (Prefix = '0b') or (Prefix = '0B') then
    begin
      if ParseBasePrefixedInteger(Copy(S, 3, N - 2), 2, Result) then
        Exit;
      Exit(Double.NaN);
    end;
    if (Prefix = '0o') or (Prefix = '0O') then
    begin
      if ParseBasePrefixedInteger(Copy(S, 3, N - 2), 8, Result) then
        Exit;
      Exit(Double.NaN);
    end;
  end;

  if not IsJsDecimalLiteral(S) then
    Exit(Double.NaN);
  if not GpJsParseDecimal(S, Result) then
    Result := Double.NaN;
end;

// ---- 44.a BigInt magnitude arithmetic (sign + base-2^32 limbs) ----

type
  TJsBigMag = TArray<Cardinal>;

var
  // Symbol identity source. JS execution is effectively
  // single-threaded in this engine (generator threads hand off), so a
  // plain counter is sufficient; ids start at 1 (0 means "no symbol").
  GNextSymbolId: Int64 = 0;

procedure BigMagNormalize(var M: TJsBigMag);
begin
  while (Length(M) > 0) and (M[High(M)] = 0) do
    SetLength(M, Length(M) - 1);
end;

function BigMagBitLength(const M: TJsBigMag): Integer;
var
  Top: Cardinal;
begin
  if Length(M) = 0 then
    Exit(0);
  Top := M[High(M)];
  Result := (Length(M) - 1) * 32;
  while Top <> 0 do
  begin
    Inc(Result);
    Top := Top shr 1;
  end;
end;

function BigMagGetBit(const M: TJsBigMag; const ABit: Integer): Boolean;
var
  Limb: Integer;
begin
  Limb := ABit div 32;
  if (Limb < 0) or (Limb >= Length(M)) then
    Exit(False);
  Result := ((M[Limb] shr (ABit mod 32)) and 1) <> 0;
end;

procedure BigMagSetBit(var M: TJsBigMag; const ABit: Integer);
var
  Limb: Integer;
begin
  Limb := ABit div 32;
  if Limb >= Length(M) then
    SetLength(M, Limb + 1);
  M[Limb] := M[Limb] or (Cardinal(1) shl (ABit mod 32));
end;

function BigMagCmp(const A, B: TJsBigMag): Integer;
var
  I: Integer;
begin
  if Length(A) <> Length(B) then
  begin
    if Length(A) < Length(B) then
      Exit(-1);
    Exit(1);
  end;
  for I := High(A) downto 0 do
    if A[I] <> B[I] then
    begin
      if A[I] < B[I] then
        Exit(-1);
      Exit(1);
    end;
  Result := 0;
end;

function BigMagAdd(const A, B: TJsBigMag): TJsBigMag;
var
  I, N: Integer;
  Carry: UInt64;
  Av, Bv: UInt64;
begin
  N := Length(A);
  if Length(B) > N then
    N := Length(B);
  SetLength(Result, N + 1);
  Carry := 0;
  for I := 0 to N - 1 do
  begin
    Av := 0;
    Bv := 0;
    if I < Length(A) then
      Av := A[I];
    if I < Length(B) then
      Bv := B[I];
    Carry := Av + Bv + Carry;
    Result[I] := Cardinal(Carry);
    Carry := Carry shr 32;
  end;
  Result[N] := Cardinal(Carry);
  BigMagNormalize(Result);
end;

function BigMagSub(const A, B: TJsBigMag): TJsBigMag;
var
  I: Integer;
  Borrow: Int64;
  Av, Bv: Int64;
begin
  // Caller guarantees A >= B.
  SetLength(Result, Length(A));
  Borrow := 0;
  for I := 0 to High(A) do
  begin
    Av := A[I];
    Bv := Borrow;
    if I < Length(B) then
      Bv := Bv + B[I];
    Av := Av - Bv;
    if Av < 0 then
    begin
      Av := Av + Int64(4294967296);
      Borrow := 1;
    end
    else
      Borrow := 0;
    Result[I] := Cardinal(Av);
  end;
  BigMagNormalize(Result);
end;

function BigMagMul(const A, B: TJsBigMag): TJsBigMag;
var
  I, J: Integer;
  Carry, Cur: UInt64;
begin
  if (Length(A) = 0) or (Length(B) = 0) then
    Exit(nil);
  SetLength(Result, Length(A) + Length(B));
  for I := 0 to High(A) do
  begin
    Carry := 0;
    for J := 0 to High(B) do
    begin
      Cur := UInt64(A[I]) * UInt64(B[J]) + UInt64(Result[I + J]) + Carry;
      Result[I + J] := Cardinal(Cur);
      Carry := Cur shr 32;
    end;
    J := I + Length(B);
    while Carry <> 0 do
    begin
      Cur := UInt64(Result[J]) + Carry;
      Result[J] := Cardinal(Cur);
      Carry := Cur shr 32;
      Inc(J);
    end;
  end;
  BigMagNormalize(Result);
end;

function BigMagMulSmall(const A: TJsBigMag; const Mult: Cardinal): TJsBigMag;
var
  I: Integer;
  Carry, Cur: UInt64;
begin
  if Length(A) = 0 then
    Exit(nil);
  SetLength(Result, Length(A) + 1);
  Carry := 0;
  for I := 0 to High(A) do
  begin
    Cur := UInt64(A[I]) * UInt64(Mult) + Carry;
    Result[I] := Cardinal(Cur);
    Carry := Cur shr 32;
  end;
  Result[Length(A)] := Cardinal(Carry);
  BigMagNormalize(Result);
end;

function BigMagAddSmall(const A: TJsBigMag; const D: Cardinal): TJsBigMag;
var
  I: Integer;
  Carry: UInt64;
begin
  SetLength(Result, Length(A) + 1);
  for I := 0 to High(A) do
    Result[I] := A[I];
  Result[Length(A)] := 0;
  Carry := D;
  I := 0;
  while Carry <> 0 do
  begin
    Carry := Carry + UInt64(Result[I]);
    Result[I] := Cardinal(Carry);
    Carry := Carry shr 32;
    Inc(I);
  end;
  BigMagNormalize(Result);
end;

function BigMagDivModSmall(const A: TJsBigMag; const D: Cardinal;
  out ARem: Cardinal): TJsBigMag;
var
  I: Integer;
  Cur: UInt64;
begin
  SetLength(Result, Length(A));
  Cur := 0;
  for I := High(A) downto 0 do
  begin
    Cur := (Cur shl 32) or UInt64(A[I]);
    Result[I] := Cardinal(Cur div UInt64(D));
    Cur := Cur mod UInt64(D);
  end;
  ARem := Cardinal(Cur);
  BigMagNormalize(Result);
end;

procedure BigMagDivMod(const A, B: TJsBigMag; out Q, R: TJsBigMag);
var
  I, J, N, M, LA: Integer;
  U, V: TJsBigMag;
  D, VTop: Cardinal;
  QHat: UInt64;
  RHat, Prod, Sum, Carry: UInt64;
  Borrow, Part, Top: Int64;
begin
  // Caller guarantees B is nonzero. Knuth Algorithm D, base 2^32
  // (the per-bit division this replaced allocated on every bit,
  // which made decimal->binary64 conversion unusably slow under
  // guard-page memory managers).
  Q := nil;
  R := nil;
  if (Length(A) = 0) or (BigMagCmp(A, B) < 0) then
  begin
    if Length(A) > 0 then
    begin
      SetLength(R, Length(A));
      Move(A[0], R[0], Length(A) * SizeOf(Cardinal));
    end;
    Exit;
  end;
  N := Length(B);
  if N = 1 then
  begin
    var Rem: Cardinal;
    Q := BigMagDivModSmall(A, B[0], Rem);
    if Rem <> 0 then
      R := TJsBigMag.Create(Rem);
    Exit;
  end;
  // Normalize so the divisor's top limb is in [2^31, 2^32).
  VTop := B[High(B)];
  D := Cardinal(UInt64($FFFFFFFF) div (UInt64(VTop) + 1));
  if D = 0 then
    D := 1; // top limb is base-1: already >= base/2, no normalization
  if D = 1 then
  begin
    U := A;
    V := B;
  end
  else
  begin
    U := BigMagMulSmall(A, D);
    V := BigMagMulSmall(B, D);
  end;
  // qhat estimation must use the (possibly normalized) divisor top.
  VTop := V[High(V)];
  LA := Length(U);
  SetLength(U, LA + 1);
  U[High(U)] := 0;
  SetLength(Q, LA - N + 1);
  for I := 0 to High(Q) do
    Q[I] := 0;
  M := LA - N;
  for J := M downto 0 do
  begin
    QHat := (UInt64(U[J + N]) * UInt64($100000000) + U[J + N - 1]) div VTop;
    RHat := (UInt64(U[J + N]) * UInt64($100000000) + U[J + N - 1]) mod VTop;
    // Refine qhat (Knuth D3): decrement while QHat >= base or
    // QHat*V[N-2] > RHat*base + U[J+N-2]; if RHat reaches base
    // after a decrement, QHat is already correct. The second
    // test is only evaluated when QHat < base, where the
    // products fit in UInt64.
    while True do
    begin
      if (QHat >= UInt64($100000000)) or
        ((QHat * UInt64(V[N - 2])) >
          (RHat * UInt64($100000000) + U[J + N - 2])) then
      begin
        Dec(QHat);
        Inc(RHat, V[N - 2]);
        if RHat >= UInt64($100000000) then
          Break;
      end
      else
        Break;
    end;
    Borrow := 0;
    for I := 0 to N - 1 do
    begin
      // Part is signed: the partial result may go below zero by
      // more than one limb when qhat is too large (V[N-2] = 0
      // defeats the D3 second test), so restore it exactly and
      // count every borrow.
      Prod := QHat * UInt64(V[I]);
      Part := Int64(U[I + J]) - Int64(Cardinal(Prod)) - Borrow;
      Borrow := Int64(Prod shr 32);
      while Part < 0 do
      begin
        Part := Part + (Int64(1) shl 32);
        Inc(Borrow);
      end;
      U[I + J] := Cardinal(Part);
    end;
    if UInt64(U[J + N]) < UInt64(Borrow) then
    begin
      // qhat was too large: add the divisor back until the top
      // limb is non-negative (once per unit of overestimate).
      Top := Int64(U[J + N]) - Borrow;
      Dec(QHat);
      repeat
        Carry := 0;
        for I := 0 to N - 1 do
        begin
          Sum := UInt64(U[I + J]) + UInt64(V[I]) + Carry;
          U[I + J] := Cardinal(Sum);
          Carry := Sum shr 32;
        end;
        Top := Top + Int64(Carry);
        if Top < 0 then
          Dec(QHat);
      until Top >= 0;
      U[J + N] := Cardinal(Top);
    end
    else
      U[J + N] := Cardinal(UInt64(U[J + N]) - UInt64(Borrow));
    Q[J] := Cardinal(QHat);
  end;
  BigMagNormalize(Q);
  if D = 1 then
  begin
    SetLength(R, N);
    Move(U[0], R[0], N * SizeOf(Cardinal));
  end
  else
  begin
    var RRem: Cardinal;
    SetLength(U, N);
    // Denormalize: U holds remainder*D, so the true remainder is
    // the quotient of U by D (the division remainder must be 0).
    R := BigMagDivModSmall(U, D, RRem);
  end;
  BigMagNormalize(R);
end;

function BigMagShl(const A: TJsBigMag; const Bits: Integer): TJsBigMag;
var
  I, LimbShift, BitShift, N: Integer;
  Cur: UInt64;
begin
  if Length(A) = 0 then
    Exit(nil);
  if Bits = 0 then
  begin
    SetLength(Result, Length(A));
    Move(A[0], Result[0], Length(A) * SizeOf(Cardinal));
    Exit;
  end;
  LimbShift := Bits div 32;
  BitShift := Bits mod 32;
  N := Length(A) + LimbShift + 1;
  SetLength(Result, N);
  for I := 0 to High(A) do
  begin
    Cur := UInt64(A[I]) shl UInt64(BitShift);
    Result[I + LimbShift] := Result[I + LimbShift] or Cardinal(Cur);
    Result[I + LimbShift + 1] := Result[I + LimbShift + 1] or Cardinal(Cur shr 32);
  end;
  BigMagNormalize(Result);
end;

function BigMagShr(const A: TJsBigMag; const Bits: Integer; out ALost: Boolean): TJsBigMag;
var
  I, LimbShift, BitShift, N: Integer;
begin
  // ALost reports whether any discarded bit below Bits was set.
  ALost := False;
  for I := 0 to Bits - 1 do
    if BigMagGetBit(A, I) then
    begin
      ALost := True;
      Break;
    end;
  if Length(A) = 0 then
    Exit(nil);
  LimbShift := Bits div 32;
  BitShift := Bits mod 32;
  if LimbShift >= Length(A) then
    Exit(nil);
  N := Length(A) - LimbShift;
  SetLength(Result, N);
  for I := 0 to N - 1 do
  begin
    Result[I] := A[I + LimbShift] shr Cardinal(BitShift);
    if BitShift > 0 then
      if I + LimbShift + 1 < Length(A) then
        Result[I] := Result[I] or (A[I + LimbShift + 1] shl Cardinal(32 - BitShift));
  end;
  BigMagNormalize(Result);
end;

function BigMagFromUInt64(const V: UInt64): TJsBigMag;
begin
  if V = 0 then
    Exit(nil);
  if V <= UInt64($FFFFFFFF) then
  begin
    SetLength(Result, 1);
    Result[0] := Cardinal(V);
    Exit;
  end;
  SetLength(Result, 2);
  Result[0] := Cardinal(V);
  Result[1] := Cardinal(V shr 32);
end;

function BigMagFromDecimalDigits(const Digits: string): TJsBigMag;
const
  Pow10: array[0..9] of Cardinal = (1, 10, 100, 1000, 10000, 100000,
    1000000, 10000000, 100000000, 1000000000);
var
  I, Take, Chunk, Group: Integer;
begin
  Result := nil;
  I := 1;
  while I <= Length(Digits) do
  begin
    Take := Min(9, Length(Digits) - I + 1);
    Group := Take;
    Chunk := 0;
    while Take > 0 do
    begin
      Chunk := Chunk * 10 + (Ord(Digits[I]) - Ord('0'));
      Inc(I);
      Dec(Take);
    end;
    // The final group is short: scale by 10^Group, not 10^9.
    Result := BigMagAddSmall(BigMagMulSmall(Result, Pow10[Group]),
      Cardinal(Chunk));
  end;
end;

function BigMagMulPow10(const M: TJsBigMag; const Count: Integer): TJsBigMag;
var
  I: Integer;
begin
  Result := M;
  I := 0;
  while I + 9 <= Count do
  begin
    Result := BigMagMulSmall(Result, 1000000000);
    Inc(I, 9);
  end;
  while I < Count do
  begin
    Result := BigMagMulSmall(Result, 10);
    Inc(I);
  end;
end;

function BigMagToUInt64(const M: TJsBigMag): UInt64;
begin
  Result := 0;
  if Length(M) >= 2 then
    Result := UInt64(M[1]) shl 32;
  if Length(M) >= 1 then
    Result := Result or UInt64(M[0]);
end;

function GpJsParseDecimal(const AText: string; out AValue: Double): Boolean;
var
  I, N, IntLen, FracLen, ExpVal, E10, FirstSig, LastSig, P10: Integer;
  Negative, AnyDigit, Ge: Boolean;
  Digits: string;
  Num, Den, Q, R, ScaledNum, ScaledDen: TJsBigMag;
  ExpField, E, S, Cmp: Integer;
  Bits: UInt64;
  Lost: Boolean;
begin
  AValue := 0;
  Result := False;
  N := Length(AText);
  I := 1;
  Negative := False;
  if (I <= N) and ((AText[I] = '+') or (AText[I] = '-')) then
  begin
    Negative := AText[I] = '-';
    Inc(I);
  end;
  IntLen := 0;
  FracLen := 0;
  SetLength(Digits, N);
  while (I <= N) and (AText[I] >= '0') and (AText[I] <= '9') do
  begin
    Digits[1 + IntLen] := AText[I];
    Inc(I);
    Inc(IntLen);
  end;
  if (I <= N) and (AText[I] = '.') then
  begin
    Inc(I);
    while (I <= N) and (AText[I] >= '0') and (AText[I] <= '9') do
    begin
      Digits[1 + IntLen + FracLen] := AText[I];
      Inc(I);
      Inc(FracLen);
    end;
  end;
  SetLength(Digits, IntLen + FracLen);
  AnyDigit := (IntLen > 0) or (FracLen > 0);
  ExpVal := 0;
  if (I <= N) and ((AText[I] = 'e') or (AText[I] = 'E')) then
  begin
    Inc(I);
    var ExpSign := 1;
    if (I <= N) and ((AText[I] = '+') or (AText[I] = '-')) then
    begin
      if AText[I] = '-' then
        ExpSign := -1;
      Inc(I);
    end;
    var ExpDigits := 0;
    while (I <= N) and (AText[I] >= '0') and (AText[I] <= '9') do
    begin
      // Saturate: anything past +-10000 is decided by the range
      // guards below without needing the exact exponent.
      if ExpVal < 10000 then
        ExpVal := ExpVal * 10 + (Ord(AText[I]) - Ord('0'));
      Inc(I);
      Inc(ExpDigits);
    end;
    if ExpDigits = 0 then
      Exit(False);
    ExpVal := ExpVal * ExpSign;
  end;
  if (not AnyDigit) or (I <= N) then
    Exit(False);
  E10 := ExpVal - FracLen;
  FirstSig := 1;
  while (FirstSig <= Length(Digits)) and (Digits[FirstSig] = '0') do
    Inc(FirstSig);
  if FirstSig > Length(Digits) then
  begin
    if Negative then
      AValue := - (0.0)
    else
      AValue := 0;
    Result := True;
    Exit;
  end;
  LastSig := Length(Digits);
  while Digits[LastSig] = '0' do
  begin
    Dec(LastSig);
    Inc(E10);
  end;
  Digits := Copy(Digits, FirstSig, LastSig - FirstSig + 1);
  // Value lies in [10^(Len-1+E10), 10^(Len+E10)).
  if Length(Digits) + E10 > 309 then
  begin
    AValue := Double.PositiveInfinity;
    if Negative then
      AValue := Double.NegativeInfinity;
    Result := True;
    Exit;
  end;
  if Length(Digits) + E10 < -324 then
  begin
    if Negative then
      AValue := - (0.0)
    else
      AValue := 0;
    Result := True;
    Exit;
  end;
  if E10 >= 0 then
  begin
    Num := BigMagMulPow10(BigMagFromDecimalDigits(Digits), E10);
    Den := TJsBigMag.Create(1);
  end
  else
  begin
    Num := BigMagFromDecimalDigits(Digits);
    Den := BigMagMulPow10(TJsBigMag.Create(1), -E10);
  end;
  // E = floor(log2(Num/Den)) + 1, from the bit-length difference
  // (the ratio is within a factor of two of 2^K either way).
  P10 := BigMagBitLength(Num) - BigMagBitLength(Den);
  if P10 >= 0 then
    Ge := BigMagCmp(Num, BigMagShl(Den, P10)) >= 0
  else
    Ge := BigMagCmp(BigMagShl(Num, -P10), Den) >= 0;
  if Ge then
    E := P10 + 1
  else
    E := P10;
  if E - 1 > 1023 then
  begin
    AValue := Double.PositiveInfinity;
    if Negative then
      AValue := Double.NegativeInfinity;
    Result := True;
    Exit;
  end;
  if E - 1 >= -1022 then
  begin
    // Normal: m = round((Num/Den) * 2^(53-E)), in [2^52, 2^53).
    S := 53 - E;
    if S >= 0 then
    begin
      ScaledNum := BigMagShl(Num, S);
      ScaledDen := Den;
    end
    else
    begin
      ScaledNum := Num;
      ScaledDen := BigMagShl(Den, -S);
    end;
    BigMagDivMod(ScaledNum, ScaledDen, Q, R);
    Cmp := BigMagCmp(BigMagShl(R, 1), ScaledDen);
    if (Cmp > 0) or ((Cmp = 0) and (Length(Q) >= 1) and
      ((Q[0] and 1) = 1)) then
      Q := BigMagAddSmall(Q, 1);
    if BigMagBitLength(Q) > 53 then
    begin
      Q := BigMagShr(Q, 1, Lost);
      Inc(E);
      if E - 1 > 1023 then
      begin
        AValue := Double.PositiveInfinity;
        if Negative then
          AValue := Double.NegativeInfinity;
        Result := True;
        Exit;
      end;
    end;
    ExpField := E - 1 + 1023;
    Bits := (UInt64(ExpField) shl 52) or
      (BigMagToUInt64(Q) - UInt64(4503599627370496));
    if Negative then
      Bits := Bits or (UInt64(1) shl 63);
    Move(Bits, AValue, SizeOf(AValue));
  end
  else
  begin
    // Subnormal: m = round((Num/Den) * 2^1074), in [0, 2^52].
    BigMagDivMod(BigMagShl(Num, 1074), Den, Q, R);
    Cmp := BigMagCmp(BigMagShl(R, 1), Den);
    if (Cmp > 0) or ((Cmp = 0) and (Length(Q) >= 1) and
      ((Q[0] and 1) = 1)) then
      Q := BigMagAddSmall(Q, 1);
    if BigMagToUInt64(Q) = UInt64(4503599627370496) then
      Bits := UInt64(1) shl 52 // smallest normal
    else
      Bits := BigMagToUInt64(Q);
    if Negative then
      Bits := Bits or (UInt64(1) shl 63);
    Move(Bits, AValue, SizeOf(AValue));
  end;
  Result := True;
end;

function BigFromLimbs(const ANegative: Boolean; const AMag: TJsBigMag): TGpJsValue;
var
  Mag: TJsBigMag;
begin
  Result := MakeValue(gpJsValueBigInt);
  Mag := AMag;
  BigMagNormalize(Mag);
  Result.BigIntLimbs := Mag;
  Result.BigIntNegative := ANegative and (Length(Mag) > 0);
end;

function BigSignedCmp(const A, B: TGpJsValue): Integer;
begin
  if A.BigIntNegative <> B.BigIntNegative then
  begin
    if A.BigIntNegative then
      Exit(-1);
    Exit(1);
  end;
  Result := BigMagCmp(A.BigIntLimbs, B.BigIntLimbs);
  if A.BigIntNegative then
    Result := -Result;
end;

function BigSignedAdd(const ANegative: Boolean; const AMag: TJsBigMag;
  const BNegative: Boolean; const BMag: TJsBigMag): TGpJsValue;
var
  Cmp: Integer;
begin
  if ANegative = BNegative then
    Exit(BigFromLimbs(ANegative, BigMagAdd(AMag, BMag)));
  Cmp := BigMagCmp(AMag, BMag);
  if Cmp = 0 then
    Exit(BigFromLimbs(False, nil));
  if Cmp > 0 then
    Exit(BigFromLimbs(ANegative, BigMagSub(AMag, BMag)));
  Result := BigFromLimbs(BNegative, BigMagSub(BMag, AMag));
end;

procedure BigToTwos(const A: TGpJsValue; const NLimbs: Integer; out ALimbs: TJsBigMag);
var
  I, N, CopyCount: Integer;
  Carry: UInt64;
begin
  N := NLimbs;
  SetLength(ALimbs, N);
  CopyCount := Length(A.BigIntLimbs);
  if CopyCount > N then
    CopyCount := N;
  if not A.BigIntNegative then
  begin
    if CopyCount > 0 then
      Move(A.BigIntLimbs[0], ALimbs[0], CopyCount * SizeOf(Cardinal));
    Exit;
  end;
  for I := 0 to N - 1 do
  begin
    if I < Length(A.BigIntLimbs) then
      ALimbs[I] := not A.BigIntLimbs[I]
    else
      ALimbs[I] := Cardinal($FFFFFFFF);
  end;
  Carry := 1;
  I := 0;
  while (Carry <> 0) and (I < N) do
  begin
    Carry := Carry + UInt64(ALimbs[I]);
    ALimbs[I] := Cardinal(Carry);
    Carry := Carry shr 32;
    Inc(I);
  end;
end;

function BigFromTwos(const ALimbs: TJsBigMag): TGpJsValue;
var
  I, N: Integer;
  Mag: TJsBigMag;
  Carry: UInt64;
begin
  N := Length(ALimbs);
  if N = 0 then
    Exit(BigFromLimbs(False, nil));
  SetLength(Mag, N);
  if (ALimbs[High(ALimbs)] and Cardinal($80000000)) = 0 then
  begin
    Move(ALimbs[0], Mag[0], N * SizeOf(Cardinal));
    Exit(BigFromLimbs(False, Mag));
  end;
  for I := 0 to N - 1 do
    Mag[I] := not ALimbs[I];
  Carry := 1;
  I := 0;
  while (Carry <> 0) and (I < N) do
  begin
    Carry := Carry + UInt64(Mag[I]);
    Mag[I] := Cardinal(Carry);
    Carry := Carry shr 32;
    Inc(I);
  end;
  Result := BigFromLimbs(True, Mag);
end;

class function TGpJsValue.MakeBigInt64(const AValue: Int64): TGpJsValue;
var
  Mag: UInt64;
begin
  if AValue >= 0 then
    Mag := UInt64(AValue)
  else
    Mag := UInt64(-(AValue + 1)) + 1;
  Result := BigFromLimbs(AValue < 0, BigMagFromUInt64(Mag));
end;

function BigDigitValue(const C: Char): Integer;
begin
  if (C >= '0') and (C <= '9') then
    Result := Ord(C) - Ord('0')
  else if (C >= 'a') and (C <= 'f') then
    Result := Ord(C) - Ord('a') + 10
  else if (C >= 'A') and (C <= 'F') then
    Result := Ord(C) - Ord('A') + 10
  else
    Result := -1;
end;

class function TGpJsValue.TryMakeBigInt(const AText: string; out AValue: TGpJsValue): Boolean;
var
  S, Digits: string;
  I, Base, Digit: Integer;
  Negative: Boolean;
  Mag: TJsBigMag;
begin
  AValue := MakeValue(gpJsValueBigInt);
  S := JsTrim(AText);
  if S = '' then
  begin
    // StringToBigInt('') is 0n per spec.
    Exit(True);
  end;
  Negative := False;
  I := 1;
  if S[I] = '+' then
    Inc(I)
  else if S[I] = '-' then
  begin
    Negative := True;
    Inc(I);
  end;
  Base := 10;
  Digits := Copy(S, I, MaxInt);
  if (Length(Digits) >= 2) and (Digits[1] = '0') then
  begin
    case Digits[2] of
      'x', 'X': Base := 16;
      'b', 'B': Base := 2;
      'o', 'O': Base := 8;
    end;
    if Base <> 10 then
      Digits := Copy(Digits, 3, MaxInt);
  end;
  if Digits = '' then
    Exit(False);
  Mag := nil;
  for I := 1 to Length(Digits) do
  begin
    Digit := BigDigitValue(Digits[I]);
    if (Digit < 0) or (Digit >= Base) then
      Exit(False);
    Mag := BigMagAddSmall(BigMagMulSmall(Mag, Cardinal(Base)), Cardinal(Digit));
  end;
  AValue := BigFromLimbs(Negative, Mag);
  Result := True;
end;

class function TGpJsValue.MakeSymbol(const ADescription: string): TGpJsValue;
begin
  Result := MakeValue(gpJsValueSymbol);
  Inc(GNextSymbolId);
  Result.SymbolId := GNextSymbolId;
  Result.SymbolDescription := ADescription;
end;

function TGpJsValue.BigIntToNumber: Double;
begin
  var Exponent := BigMagBitLength(BigIntLimbs) - 1;
  if Exponent <= 52 then
    Result := BigMagToUInt64(BigIntLimbs)
  else
  begin
    var Sticky: Boolean;
    var Top := BigMagToUInt64(BigMagShr(BigIntLimbs, Exponent - 53, Sticky));
    var Significand := Top shr 1;
    if ((Top and 1) <> 0) and (Sticky or ((Significand and 1) <> 0)) then
      Inc(Significand);
    if Significand = (UInt64(1) shl 53) then
    begin
      Significand := Significand shr 1;
      Inc(Exponent);
    end;
    if Exponent >= 1024 then
      Result := Double.PositiveInfinity
    else
    begin
      var Bits := (UInt64(Exponent + 1023) shl 52) or
        (Significand and ((UInt64(1) shl 52) - 1));
      Move(Bits, Result, SizeOf(Result));
    end;
  end;
  if BigIntNegative then
    Result := -Result;
end;

function TGpJsValue.BigIntToString: string;
var
  Mag: TJsBigMag;
  Chunks: TArray<Cardinal>;
  Rem: Cardinal;
  I: Integer;
begin
  if not IsBigInt then
    Exit('');
  if IsBigIntZero then
    Exit('0');
  Mag := BigIntLimbs;
  Chunks := nil;
  while Length(Mag) > 0 do
  begin
    Mag := BigMagDivModSmall(Mag, 1000000000, Rem);
    SetLength(Chunks, Length(Chunks) + 1);
    Chunks[High(Chunks)] := Rem;
  end;
  Result := IntToStr(Int64(Chunks[High(Chunks)]));
  for I := High(Chunks) - 1 downto 0 do
    Result := Result + Format('%.9d', [Int64(Chunks[I])]);
  if BigIntNegative then
    Result := '-' + Result;
end;

function GpJsBigIntCompare(const A, B: TGpJsValue): Integer;
begin
  if (not A.IsBigInt) or (not B.IsBigInt) then
    Exit(0);
  Result := BigSignedCmp(A, B);
end;

function GpJsBigIntAdd(const A, B: TGpJsValue; out AResult: TGpJsValue): Boolean;
begin
  AResult := MakeValue(gpJsValueUndefined);
  Result := A.IsBigInt and B.IsBigInt;
  if not Result then
    Exit;
  AResult := BigSignedAdd(A.BigIntNegative, A.BigIntLimbs, B.BigIntNegative, B.BigIntLimbs);
end;

function GpJsBigIntSub(const A, B: TGpJsValue; out AResult: TGpJsValue): Boolean;
begin
  AResult := MakeValue(gpJsValueUndefined);
  Result := A.IsBigInt and B.IsBigInt;
  if not Result then
    Exit;
  AResult := BigSignedAdd(A.BigIntNegative, A.BigIntLimbs, not B.BigIntNegative, B.BigIntLimbs);
end;

function GpJsBigIntMul(const A, B: TGpJsValue; out AResult: TGpJsValue): Boolean;
begin
  AResult := MakeValue(gpJsValueUndefined);
  Result := A.IsBigInt and B.IsBigInt;
  if not Result then
    Exit;
  AResult := BigFromLimbs(A.BigIntNegative xor B.BigIntNegative,
    BigMagMul(A.BigIntLimbs, B.BigIntLimbs));
end;

function GpJsBigIntDivMod(const A, B: TGpJsValue; out AQuotient, ARemainder: TGpJsValue): Boolean;
var
  Q, R: TJsBigMag;
begin
  AQuotient := MakeValue(gpJsValueUndefined);
  ARemainder := MakeValue(gpJsValueUndefined);
  Result := A.IsBigInt and B.IsBigInt and (not B.IsBigIntZero);
  if not Result then
    Exit;
  BigMagDivMod(A.BigIntLimbs, B.BigIntLimbs, Q, R);
  // Truncation toward zero; remainder takes the dividend's sign.
  AQuotient := BigFromLimbs(A.BigIntNegative xor B.BigIntNegative, Q);
  ARemainder := BigFromLimbs(A.BigIntNegative, R);
end;

function GpJsBigIntPow(const A, B: TGpJsValue; out AResult: TGpJsValue): Boolean;
var
  Exp: Int64;
  Base, Acc: TGpJsValue;
  Tmp: TGpJsValue;
  BaseBits: Integer;
begin
  AResult := MakeValue(gpJsValueUndefined);
  Result := A.IsBigInt and B.IsBigInt and GpJsBigIntTryToInt64(B, Exp) and (Exp >= 0);
  if not Result then
    Exit;
  if Exp = 0 then
  begin
    AResult := TGpJsValue.MakeBigInt64(1);
    Exit;
  end;
  if A.IsBigIntZero then
  begin
    AResult := TGpJsValue.MakeBigInt64(0);
    Exit;
  end;
  if GpJsBigIntCompare(A, TGpJsValue.MakeBigInt64(1)) = 0 then
  begin
    AResult := TGpJsValue.MakeBigInt64(1);
    Exit;
  end;
  if GpJsBigIntCompare(A, TGpJsValue.MakeBigInt64(-1)) = 0 then
  begin
    if (Exp and 1) = 0 then
      AResult := TGpJsValue.MakeBigInt64(1)
    else
      AResult := TGpJsValue.MakeBigInt64(-1);
    Exit;
  end;
  // Staged resource guard: refuse results estimated above ~10^6 bits
  // (the same cap as BigInt shifts) instead of allocating them.
  BaseBits := BigMagBitLength(A.BigIntLimbs);
  if (BaseBits > 0) and (Exp > 1000000 div BaseBits) then
    Exit(False);
  Acc := TGpJsValue.MakeBigInt64(1);
  Base := A;
  while Exp > 0 do
  begin
    if (Exp and 1) <> 0 then
    begin
      if not GpJsBigIntMul(Acc, Base, Tmp) then
        Exit(False);
      Acc := Tmp;
    end;
    Exp := Exp shr 1;
    if Exp > 0 then
    begin
      if not GpJsBigIntMul(Base, Base, Tmp) then
        Exit(False);
      Base := Tmp;
    end;
  end;
  AResult := Acc;
end;

function BigBitwiseOp(const A, B: TGpJsValue; const AOp: Integer; out AResult: TGpJsValue): Boolean;
var
  LA, LB: TJsBigMag;
  I, N: Integer;
begin
  AResult := MakeValue(gpJsValueUndefined);
  Result := A.IsBigInt and B.IsBigInt;
  if not Result then
    Exit;
  N := Length(A.BigIntLimbs);
  if Length(B.BigIntLimbs) > N then
    N := Length(B.BigIntLimbs);
  Inc(N); // one extra limb carries the sign in two's complement
  BigToTwos(A, N, LA);
  BigToTwos(B, N, LB);
  for I := 0 to N - 1 do
    case AOp of
      0: LA[I] := LA[I] and LB[I];
      1: LA[I] := LA[I] or LB[I];
    else
      LA[I] := LA[I] xor LB[I];
    end;
  AResult := BigFromTwos(LA);
end;

function GpJsBigIntBitAnd(const A, B: TGpJsValue; out AResult: TGpJsValue): Boolean;
begin
  Result := BigBitwiseOp(A, B, 0, AResult);
end;

function GpJsBigIntBitOr(const A, B: TGpJsValue; out AResult: TGpJsValue): Boolean;
begin
  Result := BigBitwiseOp(A, B, 1, AResult);
end;

function GpJsBigIntBitXor(const A, B: TGpJsValue; out AResult: TGpJsValue): Boolean;
begin
  Result := BigBitwiseOp(A, B, 2, AResult);
end;

function GpJsBigIntBitNot(const A: TGpJsValue; out AResult: TGpJsValue): Boolean;
var
  LA: TJsBigMag;
  I, N: Integer;
begin
  AResult := MakeValue(gpJsValueUndefined);
  Result := A.IsBigInt;
  if not Result then
    Exit;
  N := Length(A.BigIntLimbs) + 1;
  BigToTwos(A, N, LA);
  for I := 0 to N - 1 do
    LA[I] := not LA[I];
  AResult := BigFromTwos(LA);
end;

function GpJsBigIntNegate(const A: TGpJsValue; out AResult: TGpJsValue): Boolean;
begin
  AResult := MakeValue(gpJsValueUndefined);
  Result := A.IsBigInt;
  if not Result then
    Exit;
  AResult := BigFromLimbs(not A.BigIntNegative, A.BigIntLimbs);
end;

const
  GpJsBigIntMaxShift = 1000000;

function GpJsBigIntTryToInt64(const A: TGpJsValue; out AValue: Int64): Boolean;
var
  U: UInt64;
begin
  AValue := 0;
  Result := A.IsBigInt and (Length(A.BigIntLimbs) <= 2);
  if not Result then
    Exit;
  U := 0;
  if Length(A.BigIntLimbs) = 2 then
    U := UInt64(A.BigIntLimbs[1]) shl 32;
  if Length(A.BigIntLimbs) >= 1 then
    U := U or UInt64(A.BigIntLimbs[0]);
  if A.BigIntNegative then
  begin
    if U > UInt64($7FFFFFFFFFFFFFFF) + 1 then
      Exit(False);
    if U = UInt64($7FFFFFFFFFFFFFFF) + 1 then
      AValue := Low(Int64)
    else
      AValue := -Int64(U);
  end
  else
  begin
    if U > UInt64($7FFFFFFFFFFFFFFF) then
      Exit(False);
    AValue := Int64(U);
  end;
  Result := True;
end;

function GpJsBigIntShiftLeft(const A, B: TGpJsValue; out AResult: TGpJsValue): Boolean;
var
  Count: Int64;
begin
  AResult := MakeValue(gpJsValueUndefined);
  Result := A.IsBigInt and B.IsBigInt and GpJsBigIntTryToInt64(B, Count) and
    (Count >= 0) and (Count <= GpJsBigIntMaxShift);
  if not Result then
    Exit;
  AResult := BigFromLimbs(A.BigIntNegative, BigMagShl(A.BigIntLimbs, Integer(Count)));
end;

function GpJsBigIntShiftRight(const A, B: TGpJsValue; out AResult: TGpJsValue): Boolean;
var
  Count: Int64;
  Mag: TJsBigMag;
  Lost: Boolean;
begin
  AResult := MakeValue(gpJsValueUndefined);
  Result := A.IsBigInt and B.IsBigInt and GpJsBigIntTryToInt64(B, Count) and
    (Count >= 0) and (Count <= GpJsBigIntMaxShift);
  if not Result then
    Exit;
  Mag := BigMagShr(A.BigIntLimbs, Integer(Count), Lost);
  if A.BigIntNegative and Lost then
    // Arithmetic shift floors: magnitude rounds up when bits drop.
    Mag := BigMagAddSmall(Mag, 1);
  AResult := BigFromLimbs(A.BigIntNegative, Mag);
end;

function GpJsBigIntFromNumberTrunc(const AValue: Double; out AResult: TGpJsValue): Boolean;
var
  Bits: UInt64;
  Mantissa: UInt64;
  Biased, Exp2: Integer;
  Mag: TJsBigMag;
  Lost: Boolean;
begin
  AResult := MakeValue(gpJsValueUndefined);
  Result := (not IsNan(AValue)) and (not IsInfinite(AValue));
  if not Result then
    Exit;
  if AValue = 0 then
  begin
    AResult := BigFromLimbs(False, nil);
    Exit;
  end;
  Move(AValue, Bits, SizeOf(Bits));
  Biased := Integer((Bits shr 52) and $7FF);
  if Biased = 0 then
  begin
    Mantissa := Bits and ((UInt64(1) shl 52) - 1);
    Exp2 := -1074;
  end
  else
  begin
    Mantissa := (Bits and ((UInt64(1) shl 52) - 1)) or (UInt64(1) shl 52);
    Exp2 := Biased - 1075;
  end;
  Mag := BigMagFromUInt64(Mantissa);
  if Exp2 >= 0 then
    Mag := BigMagShl(Mag, Exp2)
  else
    Mag := BigMagShr(Mag, -Exp2, Lost);
  AResult := BigFromLimbs(AValue < 0, Mag);
end;

function TGpJsValue.ToNumber: Double;
begin
  case Kind of
    gpJsValueUndefined:
      Result := Double.NaN;
    gpJsValueNull:
      Result := 0;
    gpJsValueBoolean:
      if BooleanValue then
        Result := 1
      else
        Result := 0;
    gpJsValueNumber:
      Result := Number;
    gpJsValueString:
      Result := JsStringToNumber(StringValue);
    gpJsValueBigInt, gpJsValueSymbol:
      // Spec ToNumber throws TypeError for both; this Double-only
      // helper has no error channel, so it yields NaN and callers
      // that can raise (evaluator arithmetic/equality) guard first.
      Result := Double.NaN;
    gpJsValueObject:
      Result := Double.NaN;
  else
    Result := Double.NaN;
  end;
end;

function MulDecStr(const S: string; const Mult: Cardinal): string;
var
  Res: string;
  Carry, I, Pos: Integer;
  Digit: UInt64;
begin
  // Carry stays below Mult * 10, so a UInt64 intermediate suffices
  // for any 32-bit multiplier; result is written into a buffer
  // sized for the worst case (digits + digits(Mult)).
  SetLength(Res, Length(S) + 10);
  Pos := Length(Res);
  Carry := 0;
  for I := Length(S) downto 1 do
  begin
    Digit := (UInt64(Ord(S[I]) - Ord('0')) * UInt64(Mult)) + UInt64(Carry);
    Res[Pos] := Char(Ord('0') + Integer(Digit mod 10));
    Carry := Integer(Digit div 10);
    Dec(Pos);
  end;
  while Carry > 0 do
  begin
    Res[Pos] := Char(Ord('0') + (Carry mod 10));
    Carry := Carry div 10;
    Dec(Pos);
  end;
  Delete(Res, 1, Pos);
  Result := Res;
end;

// Exact decimal expansion of a positive finite Double as a digit string
// D such that Value = D * 10^E10 (D has no leading zero). The RTL
// formatter is not correctly rounded at 17 significant digits
// (0.1+0.2 would print ...006 instead of JS ...004), so digits are
// generated exactly from the binary64 decomposition instead.
procedure ExactDecimalDigits(const V: Double; out Digits: string; out E10: Integer);
var
  Bits: UInt64;
  Mantissa: UInt64;
  Exp2, Biased, I: Integer;
begin
  Move(V, Bits, SizeOf(Bits));
  Biased := Integer((Bits shr 52) and $7FF);
  if Biased = 0 then
  begin
    Mantissa := Bits and ((UInt64(1) shl 52) - 1);
    Exp2 := -1074;
  end
  else
  begin
    Mantissa := (Bits and ((UInt64(1) shl 52) - 1)) or (UInt64(1) shl 52);
    Exp2 := Biased - 1075;
  end;
  Digits := IntToStr(Int64(Mantissa));
  if Exp2 >= 0 then
  begin
    // Chunk by 2^9; the remainder power is one final multiply.
    I := Exp2;
    while I >= 9 do
    begin
      Digits := MulDecStr(Digits, 512);
      Dec(I, 9);
    end;
    if I > 0 then
      Digits := MulDecStr(Digits, 1 shl I);
    E10 := 0;
  end
  else
  begin
    I := -Exp2;
    while I >= 9 do
    begin
      Digits := MulDecStr(Digits, 1953125);
      Dec(I, 9);
    end;
    while I > 0 do
    begin
      Digits := MulDecStr(Digits, 5);
      Dec(I);
    end;
    E10 := Exp2;
  end;
end;

// First Prec digits of D, rounded (half to even on the exact remainder);
// CarryOut when 999.. rounds up to 1000...
function RoundedDigits(const D: string; const Prec: Integer; var CarryOut: Boolean): string;
var
  Kept, Dropped: string;
  I, Digit: Integer;
  RoundUp, AnyNonZeroAfter: Boolean;
begin
  CarryOut := False;
  if Length(D) <= Prec then
  begin
    Result := D + StringOfChar('0', Prec - Length(D));
    Exit;
  end;
  Kept := Copy(D, 1, Prec);
  Dropped := Copy(D, Prec + 1, MaxInt);
  RoundUp := False;
  if Dropped[1] > '5' then
    RoundUp := True
  else if Dropped[1] = '5' then
  begin
    AnyNonZeroAfter := False;
    for I := 2 to Length(Dropped) do
      if Dropped[I] <> '0' then
        AnyNonZeroAfter := True;
    RoundUp := AnyNonZeroAfter or (((Ord(Kept[Prec]) - Ord('0')) mod 2) = 1);
  end;
  if RoundUp then
  begin
    I := Prec;
    while (I >= 1) and (Kept[I] = '9') do
    begin
      Kept[I] := '0';
      Dec(I);
    end;
    if I < 1 then
    begin
      Kept := '1' + StringOfChar('0', Prec - 1);
      CarryOut := True;
    end
    else
    begin
      Digit := Ord(Kept[I]) - Ord('0') + 1;
      Kept[I] := Char(Ord('0') + Digit);
    end;
  end;
  Result := Kept;
end;

function NumberToJsString(const Value: Double): string;
var
  Exact, Digits, Sci: string;
  V, Parsed: Double;
  Neg, CarryOut: Boolean;
  Prec, E10, K, N: Integer;
begin
  if IsNan(Value) then
    Exit('NaN');
  if IsInfinite(Value) then
  begin
    if Value < 0 then
      Exit('-Infinity');
    Exit('Infinity');
  end;
  if Value = 0 then
    Exit('0'); // covers -0: String(-0) is '0'
  Neg := Value < 0;
  V := Abs(Value);
  // Fast path (65.i): integers below 2^53 are exactly representable
  // and print as their plain decimal expansion. Without it every
  // array index conversion ran ExactDecimalDigits + a round-trip
  // parse probe per precision (~30 us per number).
  if (V = Trunc(V)) and (V < 9007199254740992) then
    if Neg then
      Exit('-' + IntToStr(Int64(Round(V))))
    else
      Exit(IntToStr(Int64(Round(V))));
  // Shortest round-trip digits: smallest precision whose correctly
  // rounded decimal parses back to the identical Double.
  ExactDecimalDigits(V, Exact, E10);
  Digits := '';
  N := Length(Exact) + E10;
  for Prec := 1 to 17 do
  begin
    Digits := RoundedDigits(Exact, Prec, CarryOut);
    if CarryOut then
    begin
      Sci := Digits[1] + 'E' + IntToStr(N);
      if GpJsParseDecimal(Sci, Parsed) and (Parsed = V) then
      begin
        Inc(N);
        Break;
      end;
    end
    else
    begin
      if Prec = 1 then
        Sci := Digits[1] + 'E' + IntToStr(N - 1)
      else
        Sci := Digits[1] + '.' + Copy(Digits, 2, MaxInt) + 'E' + IntToStr(N - 1);
      if GpJsParseDecimal(Sci, Parsed) and (Parsed = V) then
        Break;
    end;
    Digits := '';
  end;
  if Digits = '' then
    Digits := RoundedDigits(Exact, 17, CarryOut);
  while (Length(Digits) > 1) and (Digits[Length(Digits)] = '0') do
    Digits := Copy(Digits, 1, Length(Digits) - 1);
  K := Length(Digits);
  // N is the decimal point position: value = Digits * 10^(N-K)
  // ECMAScript Number::toString layout (radix 10).
  if (K <= N) and (N <= 21) then
    Result := Digits + StringOfChar('0', N - K)
  else if (0 < N) and (N <= 21) then
    Result := Copy(Digits, 1, N) + '.' + Copy(Digits, N + 1, MaxInt)
  else if (-6 < N) and (N <= 0) then
    Result := '0.' + StringOfChar('0', -N) + Digits
  else if K = 1 then
  begin
    if N - 1 >= 0 then
      Result := Digits + 'e+' + IntToStr(N - 1)
    else
      Result := Digits + 'e' + IntToStr(N - 1);
  end
  else
  begin
    if N - 1 >= 0 then
      Result := Digits[1] + '.' + Copy(Digits, 2, MaxInt) + 'e+' + IntToStr(N - 1)
    else
      Result := Digits[1] + '.' + Copy(Digits, 2, MaxInt) + 'e' + IntToStr(N - 1);
  end;
  if Neg then
    Result := '-' + Result;
end;

function IncDigitString(const S: string): string;
var
  Digits: string;
  I: Integer;
begin
  Digits := S;
  I := Length(Digits);
  while I >= 1 do
  begin
    if Digits[I] = '9' then
    begin
      Digits[I] := '0';
      Dec(I);
    end
    else
    begin
      Digits[I] := Char(Ord(Digits[I]) + 1);
      Exit(Digits);
    end;
  end;
  Result := '1' + Digits;
end;

// First Prec digits of D rounded half-up (spec tie -> larger n);
// CarryOut when 999.. rounds to 1000.. (result is 1 followed by
// Prec-1 zeros). Result always has exactly Prec digits.
function RoundHalfUpDigits(const D: string; const Prec: Integer;
  var CarryOut: Boolean): string;
var
  Kept, Dropped: string;
begin
  CarryOut := False;
  if Length(D) <= Prec then
  begin
    Result := D + StringOfChar('0', Prec - Length(D));
    Exit;
  end;
  Kept := Copy(D, 1, Prec);
  Dropped := Copy(D, Prec + 1, MaxInt);
  if Dropped[1] >= '5' then
  begin
    Kept := IncDigitString(Kept);
    if Length(Kept) > Prec then
    begin
      Kept := '1' + StringOfChar('0', Prec - 1);
      CarryOut := True;
    end;
  end;
  Result := Kept;
end;

function GpJsNumberToFixedString(const AValue: Double;
  const ADigits: Integer; out AResult: string): Boolean;
var
  Neg: Boolean;
  Exact: string;
  E10, Shift, Keep: Integer;
  NStr, FracDigits: string;
begin
  AResult := '';
  Result := (ADigits >= 0) and (ADigits <= 100);
  if not Result then
    Exit;
  if IsNan(AValue) then
  begin
    AResult := 'NaN';
    Exit;
  end;
  if IsInfinite(AValue) then
  begin
    if AValue < 0 then
      AResult := '-Infinity'
    else
      AResult := 'Infinity';
    Exit;
  end;
  Neg := AValue < 0;
  if AValue = 0 then
  begin
    AResult := '0';
    if ADigits > 0 then
      AResult := AResult + '.' + StringOfChar('0', ADigits);
    Exit;
  end;
  ExactDecimalDigits(Abs(AValue), Exact, E10);
  Shift := E10 + ADigits;
  if Shift >= 0 then
    NStr := Exact + StringOfChar('0', Shift)
  else
  begin
    Keep := Length(Exact) + Shift;
    if Keep > 0 then
    begin
      NStr := Copy(Exact, 1, Keep);
      FracDigits := Copy(Exact, Keep + 1, MaxInt);
    end
    else
    begin
      NStr := '';
      FracDigits := StringOfChar('0', -Keep) + Exact;
    end;
    if (Length(FracDigits) > 0) and (FracDigits[1] >= '5') then
      NStr := IncDigitString(NStr);
  end;
  while Length(NStr) <= ADigits do
    NStr := '0' + NStr;
  if ADigits > 0 then
    AResult := Copy(NStr, 1, Length(NStr) - ADigits) + '.' +
      Copy(NStr, Length(NStr) - ADigits + 1, ADigits)
  else
    AResult := NStr;
  if Neg then
    AResult := '-' + AResult;
end;

function GpJsNumberToPrecisionString(const AValue: Double;
  const APrec: Integer; out AResult: string): Boolean;
var
  Neg, CarryOut: Boolean;
  Exact, S, Body: string;
  E10, N, E: Integer;
begin
  AResult := '';
  Result := (APrec >= 1) and (APrec <= 100);
  if not Result then
    Exit;
  if IsNan(AValue) then
  begin
    AResult := 'NaN';
    Exit;
  end;
  if IsInfinite(AValue) then
  begin
    if AValue < 0 then
      AResult := '-Infinity'
    else
      AResult := 'Infinity';
    Exit;
  end;
  Neg := AValue < 0;
  if AValue = 0 then
  begin
    Exact := '0';
    E10 := 0;
  end
  else
    ExactDecimalDigits(Abs(AValue), Exact, E10);
  N := Length(Exact) + E10;
  S := RoundHalfUpDigits(Exact, APrec, CarryOut);
  if CarryOut then
    Inc(N);
  E := N - 1;
  if (E >= -6) and (E < APrec) then
  begin
    if E >= 0 then
    begin
      Body := Copy(S, 1, E + 1);
      if E + 1 < APrec then
        Body := Body + '.' + Copy(S, E + 2, MaxInt);
    end
    else
      Body := '0.' + StringOfChar('0', -E - 1) + S;
  end
  else
  begin
    Body := S[1];
    if APrec > 1 then
      Body := Body + '.' + Copy(S, 2, MaxInt);
    if E >= 0 then
      Body := Body + 'e+' + IntToStr(E)
    else
      Body := Body + 'e' + IntToStr(E);
  end;
  if Neg then
    Body := '-' + Body;
  AResult := Body;
end;

function GpJsNumberToExponentialString(const AValue: Double;
  const ADigits: Integer; const AHasDigits: Boolean;
  out AResult: string): Boolean;
var
  Neg, CarryOut: Boolean;
  Exact, S, Sci, Body: string;
  E10, N, E, Prec: Integer;
  Parsed: Double;
  V: Double;
begin
  AResult := '';
  Result := (not AHasDigits) or ((ADigits >= 0) and (ADigits <= 100));
  if not Result then
    Exit;
  if IsNan(AValue) then
  begin
    AResult := 'NaN';
    Exit;
  end;
  if IsInfinite(AValue) then
  begin
    if AValue < 0 then
      AResult := '-Infinity'
    else
      AResult := 'Infinity';
    Exit;
  end;
  Neg := AValue < 0;
  V := Abs(AValue);
  if AValue = 0 then
  begin
    Exact := '0';
    E10 := 0;
  end
  else
    ExactDecimalDigits(V, Exact, E10);
  N := Length(Exact) + E10;
  if AHasDigits then
  begin
    S := RoundHalfUpDigits(Exact, ADigits + 1, CarryOut);
    E := N - 1;
    if CarryOut then
      Inc(E);
    Body := S[1];
    if ADigits > 0 then
      Body := Body + '.' + Copy(S, 2, MaxInt);
  end
  else
  begin
    // Shortest round-trip digits (mirrors NumberToJsString).
    S := '';
    E := N - 1;
    for Prec := 1 to 17 do
    begin
      var Cand := RoundedDigits(Exact, Prec, CarryOut);
      var CandN := N;
      if CarryOut then
        Inc(CandN);
      if Prec = 1 then
        Sci := Cand[1] + 'E' + IntToStr(CandN - 1)
      else
        Sci := Cand[1] + '.' + Copy(Cand, 2, MaxInt) + 'E' +
          IntToStr(CandN - 1);
      if GpJsParseDecimal(Sci, Parsed) and (Parsed = V) then
      begin
        S := Cand;
        E := CandN - 1;
        Break;
      end;
    end;
    if S = '' then
      S := RoundedDigits(Exact, 17, CarryOut);
    while (Length(S) > 1) and (S[Length(S)] = '0') do
      S := Copy(S, 1, Length(S) - 1);
    Body := S[1];
    if Length(S) > 1 then
      Body := Body + '.' + Copy(S, 2, MaxInt);
  end;
  if E >= 0 then
    Body := Body + 'e+' + IntToStr(E)
  else
    Body := Body + 'e' + IntToStr(E);
  if Neg then
    Body := '-' + Body;
  AResult := Body;
end;

function TGpJsValue.ToJsString: string;
begin
  case Kind of
    gpJsValueUndefined:
      Result := 'undefined';
    gpJsValueNull:
      Result := 'null';
    gpJsValueBoolean:
      if BooleanValue then
        Result := 'true'
      else
        Result := 'false';
    gpJsValueNumber:
      Result := NumberToJsString(Number);
    gpJsValueString:
      Result := StringValue;
    gpJsValueBigInt:
      Result := BigIntToString;
    gpJsValueSymbol:
      Result := 'Symbol(' + SymbolDescription + ')';
    gpJsValueObject:
      Result := '[object Object]';
  else
    Result := 'undefined';
  end;
end;

const
  GpJsWellKnownNames: TArray<string> = [
    'iterator', 'asyncIterator', 'toPrimitive', 'hasInstance',
    'isConcatSpreadable', 'match', 'matchAll', 'replace', 'search',
    'species', 'split', 'toStringTag', 'unscopables'];

var
  GWellKnownSymbols: TArray<TGpJsValue>;

function GpJsWellKnownSymbol(const AName: string): TGpJsValue;
var
  I: Integer;
begin
  Result := TGpJsValue.MakeUndefined;
  if GWellKnownSymbols = nil then
    SetLength(GWellKnownSymbols, Length(GpJsWellKnownNames));
  for I := 0 to High(GpJsWellKnownNames) do
    if GpJsWellKnownNames[I] = AName then
    begin
      if GWellKnownSymbols[I].SymbolId = 0 then
        GWellKnownSymbols[I] := TGpJsValue.MakeSymbol('Symbol.' + AName);
      Exit(GWellKnownSymbols[I]);
    end;
end;

function GpJsSymbolToPrimitive: TGpJsValue;
begin
  Result := GpJsWellKnownSymbol('toPrimitive');
end;

function GpJsBigIntToStringRadix(const AValue: TGpJsValue;
  const ARadix: Integer; out AResult: string): Boolean;
const
  Digits: string = '0123456789abcdefghijklmnopqrstuvwxyz';
var
  Mag: TJsBigMag;
  Rem: Cardinal;
  Rev: string;
begin
  AResult := '';
  Result := AValue.IsBigInt and (ARadix >= 2) and (ARadix <= 36);
  if not Result then
    Exit;
  if AValue.IsBigIntZero then
  begin
    AResult := '0';
    Exit;
  end;
  Mag := AValue.BigIntLimbs;
  Rev := '';
  while Length(Mag) > 0 do
  begin
    Mag := BigMagDivModSmall(Mag, Cardinal(ARadix), Rem);
    Rev := Rev + Digits[Integer(Rem) + 1];
  end;
  AResult := '';
  if AValue.BigIntNegative then
    AResult := '-';
  var I: Integer;
  for I := Length(Rev) downto 1 do
    AResult := AResult + Rev[I];
end;

end.
