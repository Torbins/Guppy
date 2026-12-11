{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpTypesHelpersTests;

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

uses
  System.SysUtils,
  System.Math,
  System.Generics.Collections,
  Gp.Base in '..\..\src\Gp.Base\Gp.Base.pas',
  Gp.Types in '..\..\src\Gp.Base\Gp.Types.pas';

procedure Check(Condition: Boolean; const Name: string);
begin
  if not Condition then
  begin
    Writeln('FAIL ', Name);
    Halt(1);
  end;
end;

var
  I: Integer;
  D: Double;
  Bool: Boolean;
  P: Pointer;
  G: TGUID;
  Bytes: TBytes;
  S: string;
  Parts: TArray<string>;
  A, B, C, Copied: TArray<Integer>;
  FoundIndex: NativeInt;

begin
  ReportMemoryLeaksOnShutdown := True;

  {$IF Declared(TArrayHelper)}
  Check(False, 'TArrayHelper unexpectedly declared');
  {$ENDIF}

  I := 7;
  Check(I.Clamp(0, 5) = 5, 'Integer.Clamp high');
  Check(I.Clamp(10, 20) = 10, 'Integer.Clamp lower bound');
  I := -3;
  Check(I.Clamp(0, 5) = 0, 'Integer.Clamp low');
  I := 3;
  Check(I.Clamp(0, 5) = 3, 'Integer.Clamp middle');
  I := 1;
  Check(I.IsOdd, 'Integer.IsOdd true');
  Check(not I.IsEven, 'Integer.IsEven false');
  I := 2;
  Check(I.IsEven, 'Integer.IsEven true');
  Check(not I.IsOdd, 'Integer.IsOdd false');

  D := 2.5;
  Check(D.Clamp(0, 2) = 2, 'Double.Clamp high');
  D := -2.5;
  Check(D.Clamp(0, 2) = 0, 'Double.Clamp low');
  D := 1.25;
  Check(D.Clamp(0, 2) = 1.25, 'Double.Clamp middle');
  Check(D.IsFinite, 'Double.IsFinite true');
  Check(not D.IsNaN, 'Double.IsNaN false');
  Check(not D.IsInfinite, 'Double.IsInfinite false');
  D := NaN;
  Check(D.IsNaN, 'Double.IsNaN true');
  Check(not D.IsFinite, 'Double.IsFinite NaN false');
  Check(not D.IsInfinite, 'Double.IsInfinite NaN false');
  D := Infinity;
  Check(D.IsInfinite, 'Double.IsInfinite true');
  Check(not D.IsFinite, 'Double.IsFinite infinite false');
  Check(not D.IsNaN, 'Double.IsNaN infinite false');

  Bool := True;
  Check(Bool.ToInteger = 1, 'Boolean.ToInteger true');
  Check(Bool.ToStringInvariant = 'true', 'Boolean.ToStringInvariant true');
  Bool := False;
  Check(Bool.ToInteger = 0, 'Boolean.ToInteger false');
  Check(Bool.ToStringInvariant = 'false', 'Boolean.ToStringInvariant false');

  P := nil;
  Check(P.IsNil, 'Pointer.IsNil true');
  Check(not P.IsAssigned, 'Pointer.IsAssigned false');
  P := @P;
  Check(not P.IsNil, 'Pointer.IsNil false');
  Check(P.IsAssigned, 'Pointer.IsAssigned true');

  G := TGUID.Empty;
  Check(G.IsEmptyGuid, 'Guid.IsEmptyGuid true');
  Check(G.ToStringNoBraces = '00000000-0000-0000-0000-000000000000', 'Guid.ToStringNoBraces empty');
  G := StringToGUID('{01234567-89AB-CDEF-0123-456789ABCDEF}');
  Check(not G.IsEmptyGuid, 'Guid.IsEmptyGuid false');
  Check(G.ToStringNoBraces = '01234567-89AB-CDEF-0123-456789ABCDEF', 'Guid.ToStringNoBraces value');

  Bytes := nil;
  Check(Bytes.IsEmpty, 'TBytes.IsEmpty empty');
  Check(Bytes.Length = 0, 'TBytes.Length empty');
  Check(Bytes.ToHex = '', 'TBytes.ToHex empty');
  Bytes := TBytes.Create(0, 255, 16);
  Check(not Bytes.IsEmpty, 'TBytes.IsEmpty value');
  Check(Bytes.Length = 3, 'TBytes.Length value');
  Check(Bytes.ToHex = '00ff10', 'TBytes.ToHex value');

  Check(GpStringIsEmptyOrWhitespace(''), 'GpStringIsEmptyOrWhitespace empty');
  Check(GpStringIsEmptyOrWhitespace('   '), 'GpStringIsEmptyOrWhitespace spaces');
  Check(GpStringIsEmptyOrWhitespace(#9#13#10'  '#9#13#10), 'GpStringIsEmptyOrWhitespace whitespace');
  Check(not GpStringIsEmptyOrWhitespace(' x '), 'GpStringIsEmptyOrWhitespace value');
  Check(GpStringOrDefault('', 'fallback') = 'fallback', 'GpStringOrDefault empty');
  Check(GpStringOrDefault('value', 'fallback') = 'value', 'GpStringOrDefault value');
  Check(GpStringOrDefault(' ', 'fallback') = ' ', 'GpStringOrDefault whitespace');

  S := 'a,b,c';
  Check(S.ToUpper = 'A,B,C', 'TStringHelper.ToUpper');
  Check(S.ToLower = 'a,b,c', 'TStringHelper.ToLower');
  Parts := S.Split([',']);
  Check(Length(Parts) = 3, 'TStringHelper.Split length');
  Check((Parts[0] = 'a') and (Parts[1] = 'b') and (Parts[2] = 'c'), 'TStringHelper.Split values');
  Check(S.Contains('b'), 'TStringHelper.Contains');
  Check(S.StartsWith('a'), 'TStringHelper.StartsWith');
  Check(S.EndsWith('c'), 'TStringHelper.EndsWith');
  Check(S.Replace(',', ';') = 'a;b;c', 'TStringHelper.Replace');
  Check(S.Trim = S, 'TStringHelper.Trim');
  Check(S.IndexOf('b') = 2, 'TStringHelper.IndexOf');
  Check(S.Substring(1, 3) = ',b,', 'TStringHelper.Substring');
  Check(string.Join(';', Parts) = 'a;b;c', 'string.Join');
  Check(S.IsEmpty = False, 'SysUtils TStringHelper remains active');

  A := TArray<Integer>.Create(3, 1, 2);
  B := TArray<Integer>.Create(4, 5);
  Check(TArray.Contains<Integer>(A, 1), 'TArray.Contains');
  Check(not TArray.Contains<Integer>(A, 9), 'TArray.Contains missing');
  Check(TArray.IndexOf<Integer>(A, 2) = 2, 'TArray.IndexOf');
  Check(TArray.IndexOf<Integer>(A, 9) = -1, 'TArray.IndexOf missing');
  Check(TArray.LastIndexOf<Integer>(TArray<Integer>.Create(1, 2, 1), 1) = 2, 'TArray.LastIndexOf');
  C := TArray.Concat<Integer>([A, B]);
  Check(Length(C) = 5, 'TArray.Concat length');
  Check((C[0] = 3) and (C[2] = 2) and (C[3] = 4) and (C[4] = 5), 'TArray.Concat values');
  SetLength(Copied, Length(A));
  TArray.Copy<Integer>(A, Copied, Length(A));
  Check((Copied[0] = 3) and (Copied[1] = 1) and (Copied[2] = 2), 'TArray.Copy');
  TArray.Sort<Integer>(A);
  Check((A[0] = 1) and (A[1] = 2) and (A[2] = 3), 'TArray.Sort');
  Check(TArray.BinarySearch<Integer>(A, 2, FoundIndex), 'TArray.BinarySearch found');
  Check(FoundIndex = 1, 'TArray.BinarySearch index');

  Writeln('GpTypesHelpersTests PASS');
end.
