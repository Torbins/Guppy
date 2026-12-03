{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

unit Gp.Unicode;

{$ALIGN 8}
{$MINENUMSIZE 4}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

interface

uses
  System.SysUtils, System.Character;

type
  TGpUnicodeCategory = TUnicodeCategory;   // Unicode general category

  { Unicode helpers: UTF-16 code-point iteration + general category +
    whitespace + ID_Start/ID_Continue + case folding (RTL TCharHelper based). }
  TGpUnicode = record
  public
    // --- code point iteration (UTF-16, surrogate-pair aware) ---
    class function CodePointCount(const AText: UnicodeString): Integer; static;
    class function CodePoints(const AText: UnicodeString): TArray<Cardinal>; static;   // UCS-4
    class function IsHighSurrogate(const C: Char): Boolean; static; inline;
    class function IsLowSurrogate(const C: Char): Boolean; static; inline;
    class function IsSurrogate(const C: Char): Boolean; static; inline;
    class function SurrogatePairToCodePoint(const AHigh, ALow: Char): Cardinal; static; inline;
    class function CodePointToString(const ACodePoint: Cardinal): UnicodeString; static; inline;

    // --- general category ---
    class function Category(const C: Char): TGpUnicodeCategory; static; inline;
    class function CategoryOfCodePoint(const ACodePoint: Cardinal): TGpUnicodeCategory; static;
    class function IsLetter(const C: Char): Boolean; static; inline;
    class function IsDigit(const C: Char): Boolean; static; inline;
    class function IsLetterOrDigit(const C: Char): Boolean; static; inline;
    class function IsCombiningMark(const C: Char): Boolean; static; inline;

    // --- whitespace ---
    class function IsWhiteSpace(const C: Char): Boolean; static; inline;
    class function IsWhiteSpaceCodePoint(const ACodePoint: Cardinal): Boolean; static;

    // --- ID_Start / ID_Continue (Unicode; staged, no Pattern_Syntax filter) ---
    class function IsIDStart(const C: Char): Boolean; static;
    class function IsIDContinue(const C: Char): Boolean; static;
    class function IsIDStartCodePoint(const ACodePoint: Cardinal): Boolean; static;
    class function IsIDContinueCodePoint(const ACodePoint: Cardinal): Boolean; static;

    // --- case folding (simple, single-char + string) ---
    class function ToUpper(const C: Char): Char; static; inline;
    class function ToLower(const C: Char): Char; static; inline;
    class function SimpleCaseFold(const C: Char): Char; static; inline;
    class function ToUpperText(const AText: UnicodeString): UnicodeString; static;
    class function ToLowerText(const AText: UnicodeString): UnicodeString; static;
    class function FoldCase(const AText: UnicodeString): UnicodeString; static;
  end;

implementation

class function TGpUnicode.CodePointCount(const AText: UnicodeString): Integer;
var
  I, N: Integer;
begin
  N := Length(AText);
  Result := 0;
  I := 1;
  while I <= N do
  begin
    if (I < N) and AText[I].IsHighSurrogate and AText[I + 1].IsLowSurrogate then
      Inc(I, 2)
    else
      Inc(I);
    Inc(Result);
  end;
end;

class function TGpUnicode.CodePoints(const AText: UnicodeString): TArray<Cardinal>;
var
  I, N, J: Integer;
  W1, W2: Char;
begin
  N := Length(AText);
  SetLength(Result, N);
  J := 0;
  I := 1;
  while I <= N do
  begin
    W1 := AText[I];
    if W1.IsHighSurrogate and (I < N) then
    begin
      W2 := AText[I + 1];
      if W2.IsLowSurrogate then
      begin
        Result[J] := SurrogatePairToCodePoint(W1, W2);
        Inc(J);
        Inc(I, 2);
        Continue;
      end;
    end;
    Result[J] := Ord(W1);
    Inc(J);
    Inc(I);
  end;
  SetLength(Result, J);
end;

class function TGpUnicode.IsHighSurrogate(const C: Char): Boolean;
begin
  Result := C.IsHighSurrogate;
end;

class function TGpUnicode.IsLowSurrogate(const C: Char): Boolean;
begin
  Result := C.IsLowSurrogate;
end;

class function TGpUnicode.IsSurrogate(const C: Char): Boolean;
begin
  Result := C.IsSurrogate;
end;

class function TGpUnicode.SurrogatePairToCodePoint(const AHigh, ALow: Char): Cardinal;
begin
  Result := $10000 + ((Cardinal(Ord(AHigh)) - $D800) shl 10) + (Cardinal(Ord(ALow)) - $DC00);
end;

class function TGpUnicode.CodePointToString(const ACodePoint: Cardinal): UnicodeString;
begin
  if ACodePoint > $FFFF then
    Result := Chr($D800 + ((ACodePoint - $10000) shr 10)) + Chr($DC00 + ((ACodePoint - $10000) and $3FF))
  else
    Result := Chr(ACodePoint);
end;

class function TGpUnicode.Category(const C: Char): TGpUnicodeCategory;
begin
  Result := C.GetUnicodeCategory;
end;

class function TGpUnicode.CategoryOfCodePoint(const ACodePoint: Cardinal): TGpUnicodeCategory;
begin
  Result := TCharacter.GetUnicodeCategory(CodePointToString(ACodePoint), 1);
end;

class function TGpUnicode.IsLetter(const C: Char): Boolean;
begin
  Result := C.IsLetter;
end;

class function TGpUnicode.IsDigit(const C: Char): Boolean;
begin
  Result := C.IsDigit;
end;

class function TGpUnicode.IsLetterOrDigit(const C: Char): Boolean;
begin
  Result := C.IsLetterOrDigit;
end;

class function TGpUnicode.IsCombiningMark(const C: Char): Boolean;
begin
  Result := C.GetUnicodeCategory in [TUnicodeCategory.ucNonSpacingMark, TUnicodeCategory.ucCombiningMark, TUnicodeCategory.ucEnclosingMark];
end;

class function TGpUnicode.IsWhiteSpace(const C: Char): Boolean;
begin
  Result := C.IsWhiteSpace;
end;

class function TGpUnicode.IsWhiteSpaceCodePoint(const ACodePoint: Cardinal): Boolean;
begin
  Result := TCharacter.IsWhiteSpace(CodePointToString(ACodePoint), 1);
end;

class function TGpUnicode.IsIDStart(const C: Char): Boolean;
begin
  Result := C.IsLetter or (C.GetUnicodeCategory = TUnicodeCategory.ucLetterNumber);
end;

class function TGpUnicode.IsIDContinue(const C: Char): Boolean;
var
  Cat: TUnicodeCategory;
begin
  if IsIDStart(C) then
    Exit(True);
  if C.IsDigit then
    Exit(True);
  Cat := C.GetUnicodeCategory;
  Result := (Cat in [TUnicodeCategory.ucNonSpacingMark, TUnicodeCategory.ucCombiningMark, TUnicodeCategory.ucEnclosingMark]) or (Cat = TUnicodeCategory.ucConnectPunctuation);
end;

class function TGpUnicode.IsIDStartCodePoint(const ACodePoint: Cardinal): Boolean;
begin
  Result := TCharacter.IsLetter(CodePointToString(ACodePoint), 1);
end;

class function TGpUnicode.IsIDContinueCodePoint(const ACodePoint: Cardinal): Boolean;
begin
  Result := IsIDContinue(CodePointToString(ACodePoint)[1]) or
    TCharacter.IsLetterOrDigit(CodePointToString(ACodePoint), 1);
end;

class function TGpUnicode.ToUpper(const C: Char): Char;
begin
  Result := C.ToUpper;
end;

class function TGpUnicode.ToLower(const C: Char): Char;
begin
  Result := C.ToLower;
end;

class function TGpUnicode.SimpleCaseFold(const C: Char): Char;
begin
  Result := C.ToLower;   // simple case folding ~= lowercase (staged)
end;

class function TGpUnicode.ToUpperText(const AText: UnicodeString): UnicodeString;
var
  I: Integer;
begin
  Result := AText;
  for I := 1 to Length(Result) do
    Result[I] := Result[I].ToUpper;
end;

class function TGpUnicode.ToLowerText(const AText: UnicodeString): UnicodeString;
var
  I: Integer;
begin
  Result := AText;
  for I := 1 to Length(Result) do
    Result[I] := Result[I].ToLower;
end;

class function TGpUnicode.FoldCase(const AText: UnicodeString): UnicodeString;
var
  I: Integer;
begin
  Result := AText;
  for I := 1 to Length(Result) do
    Result[I] := SimpleCaseFold(Result[I]);
end;

end.
