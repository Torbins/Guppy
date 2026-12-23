{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpSpanTests;

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

uses
  System.SysUtils,
  Gp.Base in '..\..\src\Gp.Base\Gp.Base.pas',
  Gp.Collections in '..\..\src\Gp.Base\Gp.Collections.pas';

procedure Check(Condition: Boolean; const Name: string);
begin
  if not Condition then
  begin
    Writeln('FAIL ', Name);
    Halt(1);
  end;
end;

procedure CheckRange(const AProc: TProc; const Name: string);
var
  Raised: Boolean;
begin
  Raised := False;
  try
    AProc();
  except
    on EArgumentOutOfRangeException do
      Raised := True;
  end;
  Check(Raised, Name);
end;

procedure TestReadOnlySpan;
var
  A: TArray<Integer>;
  Span: TGpReadOnlySpan<Integer>;
  Sum: Integer;
begin
  A := TArray<Integer>.Create(1, 2, 3, 4, 5);
  Span := TGpReadOnlySpan<Integer>.Create(A, 1, 3);
  Check(Span.Length = 3, 'readonly length');
  Check(not Span.IsEmpty, 'readonly not empty');
  Check((Span.Item[0] = 2) and (Span.Item[2] = 4), 'readonly items');
  Check(Span.ToArray[0] = 2, 'readonly ToArray');

  Sum := 0;
  for var N in Span do
    Inc(Sum, N);
  Check(Sum = 9, 'readonly enumeration');

  Span := TGpReadOnlySpan<Integer>.Create(A);
  Check(Span.Length = 5, 'readonly whole');
  Check(Span.Slice(1, 3).ToArray[0] = 2, 'readonly Slice');
  Check(Span.Slice(1, 3).Slice(1, 1).Item[0] = 3, 'readonly nested Slice');
  Check(Span.Slice(5, 0).IsEmpty, 'readonly empty at end');
  Check(Span.Slice(0, 0).IsEmpty, 'readonly empty at start');

  A[1] := 20;
  Check(Span.Item[1] = 20, 'non-owning reads underlying');

  CheckRange(procedure begin TGpReadOnlySpan<Integer>.Create(A, -1, 1); end, 'readonly create negative start');
  CheckRange(procedure begin TGpReadOnlySpan<Integer>.Create(A, 0, -1); end, 'readonly create negative length');
  CheckRange(procedure begin TGpReadOnlySpan<Integer>.Create(A, 0, 6); end, 'readonly create too long');
  CheckRange(procedure begin TGpReadOnlySpan<Integer>.Create(A, 4, 2); end, 'readonly create remaining');
  CheckRange(procedure begin TGpReadOnlySpan<Integer>.Create(A, 6, 0); end, 'readonly create start past end');
  CheckRange(procedure begin TGpReadOnlySpan<Integer>.Create(A, MaxInt, MaxInt); end, 'readonly create overflow-safe');
  CheckRange(procedure begin Span.Slice(-1, 1); end, 'readonly slice negative start');
  CheckRange(procedure begin Span.Slice(0, -1); end, 'readonly slice negative length');
  CheckRange(procedure begin Span.Slice(0, 6); end, 'readonly slice too long');
  CheckRange(procedure begin Span.Slice(4, 2); end, 'readonly slice remaining');
  CheckRange(procedure begin Span.Slice(6, 0); end, 'readonly slice start past end');
  CheckRange(procedure begin Span.Slice(MaxInt, MaxInt); end, 'readonly slice overflow-safe');
  CheckRange(procedure begin Writeln('Unexpected item: ', Span.Item[-1]); end, 'readonly item negative');
  CheckRange(procedure begin Writeln('Unexpected item: ', Span.Item[Span.Length]); end, 'readonly item past end');
end;

procedure TestReadWriteSpan;
var
  A: TArray<Integer>;
  Span: TGpSpan<Integer>;
begin
  A := TArray<Integer>.Create(1, 2, 3, 4, 5);
  Span := TGpSpan<Integer>.Create(A, 1, 3);
  Check(Span.Item[0] = 2, 'readwrite item');
  Span.Item[0] := 20;
  Check(A[1] = 20, 'writes underlying');
  Span.Item[1] := 30;
  Check(A[2] = 30, 'writes underlying end');

  Span := TGpSpan<Integer>.Create(A);
  Span.Slice(1, 2).Item[0] := 99;
  Check(A[1] = 99, 'slice writes underlying');

  CheckRange(procedure begin Span.Item[-1] := 1; end, 'write item negative');
  CheckRange(procedure begin Span.Item[Span.Length] := 1; end, 'write item past end');
  CheckRange(procedure begin Span.Slice(4, 2); end, 'readwrite slice invalid');
end;

procedure TestPointerSpans;
var
  A: TArray<Integer>;
  RO: TGpReadOnlySpan<Integer>;
  RW: TGpSpan<Integer>;
begin
  A := TArray<Integer>.Create(1, 2, 3, 4);
  RO := TGpReadOnlySpan<Integer>.CreatePointer(@A[1], 2);
  Check((RO.Item[0] = 2) and (RO.Item[1] = 3), 'readonly pointer');
  Check(RO.Slice(1, 1).Item[0] = 3, 'readonly pointer slice');

  RW := TGpSpan<Integer>.CreatePointer(@A[1], 2);
  RW.Item[0] := 20;
  Check(A[1] = 20, 'readwrite pointer write');
end;

procedure TestBytes;
var
  B: TBytes;
  Bytes: TGpBytes;
begin
  B := TBytes.Create(1, 2, 3, 4);
  Bytes := TGpBytes.Create(B, 1, 2);
  Check((Bytes.Item[0] = 2) and (Bytes.Item[1] = 3), 'bytes slice');
  Bytes.Item[0] := 9;
  Check(B[1] = 9, 'bytes write underlying');
  Check(Bytes.Slice(1, 1).Item[0] = 3, 'bytes nested slice');
end;

procedure TestUtf8Span;
var
  Source: UTF8String;
  Bytes: TBytes;
  Span: TGpUtf8Span;
begin
  Source := UTF8String('abcd');
  Span := TGpUtf8Span.Create(Source, 1, 3);
  Check(Span.Length = 3, 'utf8 length bytes');
  Check(Span.ToUtf8String = 'bcd', 'utf8 byte slicing');
  Check((Span.Item[0] = Ord('b')) and (Span.Item[2] = Ord('d')), 'utf8 bytes');
  Check(Span.Slice(1, 2).ToUtf8String = 'cd', 'utf8 slice');
  Check(Span.Slice(1, 2).ToBytes[0] = Ord('c'), 'utf8 slice bytes');

  Bytes := TBytes.Create(Ord('a'), $C3, $A9, Ord('b'));
  Span := TGpUtf8Span.Create(Bytes, 1, 2);
  Check(Span.ToUtf8String = UTF8String(UnicodeString(#$00E9)), 'utf8 from bytes');

  CheckRange(procedure begin TGpUtf8Span.Create(Source, -1, 1); end, 'utf8 create negative start');
  CheckRange(procedure begin TGpUtf8Span.Create(Source, 0, -1); end, 'utf8 create negative length');
  CheckRange(procedure begin TGpUtf8Span.Create(Source, 0, Length(Source) + 1); end, 'utf8 create too long');
  CheckRange(procedure begin Span.Slice(0, Span.Length + 1); end, 'utf8 slice too long');
  CheckRange(procedure begin Writeln('Unexpected item: ', Span.Item[Span.Length]); end, 'utf8 item past end');
end;

procedure TestUtf16Span;
var
  Source: UnicodeString;
  Span: TGpUtf16Span;
  StringSpan: TGpStringSpan;
begin
  Source := 'A' + Char($D83D) + Char($DE00) + 'B';
  Span := TGpUtf16Span.Create(Source, 1, 2);
  Check(Span.Length = 2, 'utf16 length');
  Check(Span.ToString = Char($D83D) + Char($DE00), 'utf16 surrogate slice');
  Check(Span.Item[0] = Char($D83D), 'utf16 first unit');
  Check(Span.Item[1] = Char($DE00), 'utf16 second unit');
  Check(Span.Slice(1, 1).ToString = Char($DE00), 'utf16 nested slice');

  StringSpan := TGpStringSpan.Create(Source);
  Check(StringSpan.ToString = Source, 'string span whole');
  Check(StringSpan.Slice(1, 2).ToString = Span.ToString, 'string span slice');

  CheckRange(procedure begin TGpUtf16Span.Create(Source, -1, 1); end, 'utf16 create negative start');
  CheckRange(procedure begin TGpUtf16Span.Create(Source, 0, -1); end, 'utf16 create negative length');
  CheckRange(procedure begin TGpUtf16Span.Create(Source, 0, Length(Source) + 1); end, 'utf16 create too long');
  CheckRange(procedure begin Span.Slice(0, Span.Length + 1); end, 'utf16 slice too long');
  CheckRange(procedure begin Writeln('Unexpected item: ', Span.Item[Span.Length]); end, 'utf16 item past end');
end;

procedure TestUtf16SpanEquals;
var
  Span: TGpUtf16Span;
  CaseSpan: TGpUtf16Span;
begin
  Span := TGpUtf16Span.Create('hello');
  Check(Span.Equals('hello'), 'utf16 equals');
  Check(not Span.Equals('hell'), 'utf16 not equals short');
  Check(not Span.Equals('helloo'), 'utf16 not equals long');
  Check(not Span.Equals('HELLO'), 'utf16 not equals case');

  CaseSpan := TGpUtf16Span.Create('Hello');
  Check(CaseSpan.EqualsText('hello'), 'utf16 equals text case');
  Check(CaseSpan.EqualsText('HELLO'), 'utf16 equals text upper');
  Check(not CaseSpan.EqualsText('hell'), 'utf16 not equals text short');

  Check(TGpUtf16Span.Create('').Equals(''), 'utf16 empty equals empty');
  Check(not TGpUtf16Span.Create('a').Equals(''), 'utf16 not empty equals empty');
end;

procedure TestEmptySpans;
var
  A: TArray<Integer>;
  Span: TGpSpan<Integer>;
  U8: TGpUtf8Span;
  U16: TGpUtf16Span;
begin
  A := nil;
  Span := TGpSpan<Integer>.Create(A);
  Check(Span.IsEmpty, 'empty span');
  Check(Span.ToArray = nil, 'empty ToArray');
  Check(Span.Slice(0, 0).IsEmpty, 'empty slice');
  Check(TGpSpan<Integer>.Create(A, 0, 0).IsEmpty, 'empty create');
  Check(TGpSpan<Integer>.CreatePointer(nil, 0).IsEmpty, 'empty pointer');
  Check(TGpReadOnlySpan<Integer>.Create(A).IsEmpty, 'empty readonly');
  Check(TGpUtf8Span.Create(UTF8String('')).IsEmpty, 'empty utf8');
  Check(TGpUtf8Span.Create(TBytes.Create()).IsEmpty, 'empty bytes');
  Check(TGpUtf16Span.Create(UnicodeString('')).IsEmpty, 'empty utf16');

  U8 := TGpUtf8Span.Create(UTF8String('a'));
  Check(U8.Slice(1, 0).IsEmpty, 'utf8 empty at end');
  U16 := TGpUtf16Span.Create(UnicodeString('a'));
  Check(U16.Slice(1, 0).IsEmpty, 'utf16 empty at end');
end;

begin
  ReportMemoryLeaksOnShutdown := True;
  TestReadOnlySpan;
  TestReadWriteSpan;
  TestPointerSpans;
  TestBytes;
  TestUtf8Span;
  TestUtf16Span;
  TestUtf16SpanEquals;
  TestEmptySpans;
  Writeln('GpSpanTests PASS');
end.
