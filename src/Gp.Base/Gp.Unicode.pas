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
  System.SysUtils, System.Character, Gp.UnicodeTables;

type
  TGpUnicodeCategory = TUnicodeCategory;

  TGpUnicodeScript = (
    uspUnknown,
    uspCommon,
    uspInherited,
    uspLatin,
    uspGreek,
    uspCyrillic,
    uspArabic,
    uspHebrew,
    uspHan,
    uspHiragana,
    uspKatakana,
    uspThaana,
    uspDevanagari,
    uspBengali,
    uspGurmukhi,
    uspGujarati,
    uspOriya,
    uspTamil,
    uspTelugu,
    uspKannada,
    uspMalayalam,
    uspSinhala,
    uspThai,
    uspLao,
    uspTibetan,
    uspMyanmar,
    uspGeorgian,
    uspHangul,
    uspEthiopic,
    uspCherokee,
    uspCanadianAboriginal,
    uspOgham,
    uspRunic,
    uspKhmer,
    uspMongolian
  );

  TGpUnicodeBidiClass = (
    ubcUnknown,
    ubcLeftToRight,
    ubcRightToLeft,
    ubcArabicLetter,
    ubcEuropeanNumber,
    ubcEuropeanSeparator,
    ubcEuropeanTerminator,
    ubcArabicNumber,
    ubcCommonSeparator,
    ubcNonspacingMark,
    ubcBoundaryNeutral,
    ubcParagraphSeparator,
    ubcSegmentSeparator,
    ubcWhitespace,
    ubcOtherNeutral
  );

  TGpUnicodeJoiningType = (
    ujtUnknown,
    ujtLeftJoining,
    ujtDualJoining,
    ujtRightJoining,
    ujtTransparent,
    ujtNonJoining
  );

  TGpUnicodeHangulSyllableType = (
    uhstNotHangul,
    uhstLeadingJamo,
    uhstVowelJamo,
    uhstTrailingJamo,
    uhstSyllable
  );

  TGpUnicode = record
  public
    class function CodePointCount(const AText: UnicodeString): Integer; static;
    class function CodePoints(const AText: UnicodeString): TArray<Cardinal>; static;
    class function IsHighSurrogate(const C: Char): Boolean; static; inline;
    class function IsLowSurrogate(const C: Char): Boolean; static; inline;
    class function IsSurrogate(const C: Char): Boolean; static; inline;
    class function SurrogatePairToCodePoint(const AHigh, ALow: Char): Cardinal; static; inline;
    class function CodePointToString(const ACodePoint: Cardinal): UnicodeString; static; inline;

    class function Category(const C: Char): TGpUnicodeCategory; static; inline;
    class function CategoryOfCodePoint(const ACodePoint: Cardinal): TGpUnicodeCategory; static;
    class function IsLetter(const C: Char): Boolean; static; inline;
    class function IsDigit(const C: Char): Boolean; static; inline;
    class function IsLetterOrDigit(const C: Char): Boolean; static; inline;
    class function IsCombiningMark(const C: Char): Boolean; static; inline;

    class function IsWhiteSpace(const C: Char): Boolean; static; inline;
    class function IsWhiteSpaceCodePoint(const ACodePoint: Cardinal): Boolean; static;

    class function IsIDStart(const C: Char): Boolean; static;
    class function IsIDContinue(const C: Char): Boolean; static;
    class function IsIDStartCodePoint(const ACodePoint: Cardinal): Boolean; static;
    class function IsIDContinueCodePoint(const ACodePoint: Cardinal): Boolean; static;

    class function ToUpper(const C: Char): Char; static; inline;
    class function ToLower(const C: Char): Char; static; inline;
    class function SimpleCaseFold(const C: Char): Char; static; inline;
    class function ToUpperText(const AText: UnicodeString): UnicodeString; static;
    class function ToLowerText(const AText: UnicodeString): UnicodeString; static;
    class function FoldCase(const AText: UnicodeString): UnicodeString; static;

    class function Script(const C: Char): TGpUnicodeScript; static;
    class function ScriptCodePoint(const ACodePoint: Cardinal): TGpUnicodeScript; static;

    class function BidiClass(const C: Char): TGpUnicodeBidiClass; static;
    class function BidiClassCodePoint(const ACodePoint: Cardinal): TGpUnicodeBidiClass; static;

    class function JoiningType(const C: Char): TGpUnicodeJoiningType; static;
    class function JoiningTypeCodePoint(const ACodePoint: Cardinal): TGpUnicodeJoiningType; static;

    class function CanonicalCombiningClass(const C: Char): Byte; static; inline;
    class function CanonicalCombiningClassCodePoint(const ACodePoint: Cardinal): Byte; static;

    class function IsDefaultIgnorable(const C: Char): Boolean; static;
    class function IsDefaultIgnorableCodePoint(const ACodePoint: Cardinal): Boolean; static;
    class function IsNoncharacterCodePoint(const C: Char): Boolean; static;
    class function HangulSyllableType(const C: Char): TGpUnicodeHangulSyllableType; static;
    class function HangulSyllableTypeCodePoint(const ACodePoint: Cardinal): TGpUnicodeHangulSyllableType; static;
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
  Result := Char.GetUnicodeCategory(CodePointToString(ACodePoint), 0);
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
  Result := C.GetUnicodeCategory in [TUnicodeCategory.ucNonSpacingMark,
    TUnicodeCategory.ucCombiningMark, TUnicodeCategory.ucEnclosingMark];
end;

class function TGpUnicode.IsWhiteSpace(const C: Char): Boolean;
begin
  Result := C.IsWhiteSpace;
end;

class function TGpUnicode.IsWhiteSpaceCodePoint(const ACodePoint: Cardinal): Boolean;
begin
  Result := Char.IsWhiteSpace(CodePointToString(ACodePoint), 0);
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
  Result := (Cat in [TUnicodeCategory.ucNonSpacingMark, TUnicodeCategory.ucCombiningMark,
    TUnicodeCategory.ucEnclosingMark]) or (Cat = TUnicodeCategory.ucConnectPunctuation);
end;

class function TGpUnicode.IsIDStartCodePoint(const ACodePoint: Cardinal): Boolean;
begin
  // Surrogates ($D800-$DFFF) are not valid Unicode scalar values and are never
  // identifier-start characters. Guard them so ill-formed UTF-16 (a lone
  // surrogate) cannot make TCharHelper.IsLetter raise EArgumentOutOfRangeException.
  if (ACodePoint >= $D800) and (ACodePoint <= $DFFF) then
    Exit(False);
  Result := Char.IsLetter(CodePointToString(ACodePoint), 0);
end;

class function TGpUnicode.IsIDContinueCodePoint(const ACodePoint: Cardinal): Boolean;
begin
  // Surrogates are not valid identifier-continue characters either.
  if (ACodePoint >= $D800) and (ACodePoint <= $DFFF) then
    Exit(False);
  var Text := CodePointToString(ACodePoint);
  Result := IsIDContinue(Text[1]) or Char.IsLetterOrDigit(Text, 0);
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
  Result := C.ToLower;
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

class function TGpUnicode.Script(const C: Char): TGpUnicodeScript;
begin
  Result := ScriptCodePoint(Ord(C));
end;

class function TGpUnicode.ScriptCodePoint(const ACodePoint: Cardinal): TGpUnicodeScript;
begin
  Result := uspUnknown;
end;

class function TGpUnicode.BidiClass(const C: Char): TGpUnicodeBidiClass;
begin
  Result := BidiClassCodePoint(Ord(C));
end;

class function TGpUnicode.BidiClassCodePoint(const ACodePoint: Cardinal): TGpUnicodeBidiClass;
begin
  Result := ubcLeftToRight;
end;

class function TGpUnicode.JoiningType(const C: Char): TGpUnicodeJoiningType;
begin
  Result := JoiningTypeCodePoint(Ord(C));
end;

class function TGpUnicode.JoiningTypeCodePoint(const ACodePoint: Cardinal): TGpUnicodeJoiningType;
begin
  Result := ujtNonJoining;
end;

class function TGpUnicode.CanonicalCombiningClass(const C: Char): Byte;
begin
  Result := CanonicalCombiningClassCodePoint(Ord(C));
end;

class function TGpUnicode.CanonicalCombiningClassCodePoint(const ACodePoint: Cardinal): Byte;
begin
  Result := TGpUnicodeCCC(ACodePoint);
end;

class function TGpUnicode.IsDefaultIgnorable(const C: Char): Boolean;
begin
  Result := IsDefaultIgnorableCodePoint(Ord(C));
end;

class function TGpUnicode.IsDefaultIgnorableCodePoint(const ACodePoint: Cardinal): Boolean;
begin
  Result := TGpUnicodeIsDefaultIgnorable(ACodePoint);
end;

class function TGpUnicode.IsNoncharacterCodePoint(const C: Char): Boolean;
var
  CP: Cardinal;
begin
  CP := Ord(C);
  Result := (CP >= $FDD0) and (CP <= $FDEF) or (CP = $FFFE) or (CP = $FFFF) or
    (((CP and $FFFE) = $FFFE) and (CP <= $10FFFF));
end;

class function TGpUnicode.HangulSyllableType(const C: Char): TGpUnicodeHangulSyllableType;
begin
  Result := HangulSyllableTypeCodePoint(Ord(C));
end;

class function TGpUnicode.HangulSyllableTypeCodePoint(const ACodePoint: Cardinal): TGpUnicodeHangulSyllableType;
begin
  if ACodePoint <= $11FF then
  begin
    if (ACodePoint >= $1100) and (ACodePoint <= $115F) then
      Exit(uhstLeadingJamo)
    else if (ACodePoint >= $1160) and (ACodePoint <= $11A7) then
      Exit(uhstVowelJamo)
    else if (ACodePoint >= $11A8) and (ACodePoint <= $11FF) then
      Exit(uhstTrailingJamo);
  end
  else if (ACodePoint >= $AC00) and (ACodePoint <= $D7A3) then
    Exit(uhstSyllable);
  Result := uhstNotHangul;
end;

end.