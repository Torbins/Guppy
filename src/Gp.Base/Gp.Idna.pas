{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

unit Gp.Idna;

{$ALIGN 8}
{$MINENUMSIZE 4}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

interface

uses
  System.SysUtils, Gp.Unicode, Gp.IdnaTables, Gp.Punycode;

type
  TGpIdnaError = (
    gieNone,
    gieInvalidLabel,
    gieInvalidCharacter,
    gieHyphenRestriction,
    gieLeadingCombiningMark,
    gieContextRule,
    gieBidiRule,
    giePunycodeError,
    gieTooLong
  );

  TGpIdna = record
  public
    class function ToAscii(const ALabel: UnicodeString; out AError: TGpIdnaError): UnicodeString; static;
    class function ToUnicode(const ALabel: UnicodeString; out AError: TGpIdnaError): UnicodeString; static;
    class function ValidateLabel(const ALabel: UnicodeString; out AError: TGpIdnaError): Boolean; static;
  end;

implementation

const
  ACE_PREFIX = 'xn--';

  { UTS #46 mathematical alphanumeric symbol mapping (U+1D400..U+1D7FF),
    index = CP - $1D400, 0 = no mapping (kept as-is for IDNA). Generated from
    unicode.org IdnaMappingTable.txt. }
  GpMathMap: array[0..1061] of Byte = (
      97,98,99,100,101,102,103,104,105,106,107,108,109,110,111,112,113,114,115,116,117,118,119,120,121,122,97,98,99,100,101,102,
      103,104,105,106,107,108,109,110,111,112,113,114,115,116,117,118,119,120,121,122,97,98,99,100,101,102,103,104,105,106,107,108,
      109,110,111,112,113,114,115,116,117,118,119,120,121,122,97,98,99,100,101,102,103,0,105,106,107,108,109,110,111,112,113,114,
      115,116,117,118,119,120,121,122,97,98,99,100,101,102,103,104,105,106,107,108,109,110,111,112,113,114,115,116,117,118,119,120,
      121,122,97,98,99,100,101,102,103,104,105,106,107,108,109,110,111,112,113,114,115,116,117,118,119,120,121,122,97,0,99,100,
      0,0,103,0,0,106,107,0,0,110,111,112,113,0,115,116,117,118,119,120,121,122,97,98,99,100,0,102,0,104,105,106,
      107,108,109,110,0,112,113,114,115,116,117,118,119,120,121,122,97,98,99,100,101,102,103,104,105,106,107,108,109,110,111,112,
      113,114,115,116,117,118,119,120,121,122,97,98,99,100,101,102,103,104,105,106,107,108,109,110,111,112,113,114,115,116,117,118,
      119,120,121,122,97,98,0,100,101,102,103,0,0,106,107,108,109,110,111,112,113,0,115,116,117,118,119,120,121,0,97,98,
      99,100,101,102,103,104,105,106,107,108,109,110,111,112,113,114,115,116,117,118,119,120,121,122,97,98,0,100,101,102,103,0,
      105,106,107,108,109,0,111,0,0,0,115,116,117,118,119,120,121,0,97,98,99,100,101,102,103,104,105,106,107,108,109,110,
      111,112,113,114,115,116,117,118,119,120,121,122,97,98,99,100,101,102,103,104,105,106,107,108,109,110,111,112,113,114,115,116,
      117,118,119,120,121,122,97,98,99,100,101,102,103,104,105,106,107,108,109,110,111,112,113,114,115,116,117,118,119,120,121,122,
      97,98,99,100,101,102,103,104,105,106,107,108,109,110,111,112,113,114,115,116,117,118,119,120,121,122,97,98,99,100,101,102,
      103,104,105,106,107,108,109,110,111,112,113,114,115,116,117,118,119,120,121,122,97,98,99,100,101,102,103,104,105,106,107,108,
      109,110,111,112,113,114,115,116,117,118,119,120,121,122,97,98,99,100,101,102,103,104,105,106,107,108,109,110,111,112,113,114,
      115,116,117,118,119,120,121,122,97,98,99,100,101,102,103,104,105,106,107,108,109,110,111,112,113,114,115,116,117,118,119,120,
      121,122,97,98,99,100,101,102,103,104,105,106,107,108,109,110,111,112,113,114,115,116,117,118,119,120,121,122,97,98,99,100,
      101,102,103,104,105,106,107,108,109,110,111,112,113,114,115,116,117,118,119,120,121,122,97,98,99,100,101,102,103,104,105,106,
      107,108,109,110,111,112,113,114,115,116,117,118,119,120,121,122,97,98,99,100,101,102,103,104,105,106,107,108,109,110,111,112,
      113,114,115,116,117,118,119,120,121,122,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
      0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
      0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
      0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
      0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
      0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
      0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
      0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
      0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
      0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
      0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
      0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,48,49,50,51,52,53,54,55,56,57,48,49,50,51,52,53,
      54,55,56,57,48,49,50,51,52,53,54,55,56,57,48,49,50,51,52,53,54,55,56,57,48,49,50,51,52,53,54,55,56,57
    );

function IsCombiningMark(const C: Char): Boolean;
var
  Cat: TGpUnicodeCategory;
begin
  Cat := TGpUnicode.Category(C);
  Result := (Cat = TGpUnicodeCategory.ucNonSpacingMark) or
            (Cat = TGpUnicodeCategory.ucCombiningMark) or
            (Cat = TGpUnicodeCategory.ucEnclosingMark);
end;

{ UTS #46 (Unicode IDNA Compatibility Processing) domain-to-ASCII mapping,
  applied to the whole host before label splitting. Nontransitional: U+00DF
  (sharp s) stays as-is and is PUNYCODE-encoded rather than mapped to "ss".
  Mapping:
    - U+00AD / U+200B / U+2060 / U+FEFF: ignored code points, removed.
    - U+3002: ideographic full stop -> alternate dot '.'.
    - U+FF01..U+FF5E: fullwidth -> halfwidth (incl. U+FF0E fullwidth dot -> '.').
    - everything else: copied, then upper->lower case folded (simple; ß stays ß). }
function MapUtss46(const AText: UnicodeString): UnicodeString;
var
  I: Integer;
  CP: Cardinal;
  Mapped: Byte;
begin
  Result := '';
  I := 1;
  while I <= Length(AText) do
  begin
    CP := Ord(AText[I]);
    if (CP >= $D800) and (CP <= $DBFF) and (I < Length(AText)) then
    begin
      CP := $10000 + ((CP - $D800) shl 10) + (Ord(AText[I + 1]) - $DC00);
      Inc(I);  { consume the low surrogate too }
    end;
    case CP of
      $00AD, $200B, $2060, $FEFF:   { UTS #46 ignored code points (removed) }
        ;
      $3002:                        { ideographic full stop -> alternate dot }
        Result := Result + '.';
      $FF01..$FF5E:                 { fullwidth -> halfwidth (incl. U+FF0E dot) }
        Result := Result + Char(CP - $FEE0);
      $1D400..$1D7FF:               { mathematical alphanumeric -> ASCII }
        begin
          Mapped := GpMathMap[CP - $1D400];
          if Mapped <> 0 then
            Result := Result + Char(Mapped)
          else
            Result := Result + TGpUnicode.CodePointToString(CP);
        end;
      else
        Result := Result + TGpUnicode.CodePointToString(CP);
    end;
    Inc(I);
  end;
  { Case fold: uppercase -> lowercase. Simple folding keeps U+00DF (ß) unchanged. }
  for I := 1 to Length(Result) do
    Result[I] := TGpUnicode.ToLower(Result[I]);
end;

function IsVirama(const C: Char): Boolean;
begin
  Result := TGpUnicode.CanonicalCombiningClass(C) = 9;
end;

function CheckZwnjContext(const ALabel: UnicodeString; const APos: Integer): Boolean;
var
  BeforeCP, AfterCP, AfterPos: Cardinal;
begin
  Result := False;

  if APos > 1 then
  begin
    BeforeCP := Ord(ALabel[APos - 1]);
    if IsVirama(Char(BeforeCP)) then
      Exit(True);
  end;

  if APos > 1 then
  begin
    BeforeCP := Ord(ALabel[APos - 1]);
    if (TGpUnicode.JoiningType(Char(BeforeCP)) = ujtLeftJoining) or
       (TGpUnicode.JoiningType(Char(BeforeCP)) = ujtDualJoining) then
    begin
      AfterPos := APos + 1;
      while AfterPos <= Length(ALabel) do
      begin
        AfterCP := Ord(ALabel[AfterPos]);
        if TGpUnicode.JoiningType(Char(AfterCP)) <> ujtTransparent then
          Break;
        Inc(AfterPos);
      end;
      if AfterPos <= Length(ALabel) then
      begin
        AfterCP := Ord(ALabel[AfterPos]);
        if (TGpUnicode.JoiningType(Char(AfterCP)) = ujtRightJoining) or
           (TGpUnicode.JoiningType(Char(AfterCP)) = ujtDualJoining) then
          Exit(True);
      end;
    end;
  end;

  Result := False;
end;

function CheckZwjContext(const ALabel: UnicodeString; const APos: Integer): Boolean;
var
  BeforeCP: Cardinal;
begin
  Result := False;
  if APos > 1 then
  begin
    BeforeCP := Ord(ALabel[APos - 1]);
    if IsVirama(Char(BeforeCP)) then
      Exit(True);
  end;
  Result := False;
end;

function CheckMiddleDotContext(const ALabel: UnicodeString; const APos: Integer): Boolean;
begin
  Result := (APos > 1) and (APos < Length(ALabel)) and
            (ALabel[APos - 1] = 'l') and (ALabel[APos + 1] = 'l');
end;

function CheckKeraiaContext(const ALabel: UnicodeString; const APos: Integer): Boolean;
var
  AfterCP: Cardinal;
begin
  Result := False;
  if APos < Length(ALabel) then
  begin
    AfterCP := Ord(ALabel[APos + 1]);
    Result := TGpUnicode.Script(Char(AfterCP)) = uspGreek;
  end;
end;

function CheckHebrewPunctuationContext(const ALabel: UnicodeString; const APos: Integer): Boolean;
var
  BeforeCP: Cardinal;
begin
  Result := False;
  if APos > 1 then
  begin
    BeforeCP := Ord(ALabel[APos - 1]);
    Result := TGpUnicode.Script(Char(BeforeCP)) = uspHebrew;
  end;
end;

function CheckKatakanaMiddleDotContext(const ALabel: UnicodeString): Boolean;
var
  I: Integer;
  S: TGpUnicodeScript;
begin
  Result := False;
  for I := 1 to Length(ALabel) do
  begin
    S := TGpUnicode.Script(ALabel[I]);
    if (S = uspHiragana) or (S = uspKatakana) or (S = uspHan) then
      Exit(True);
  end;
end;

function CheckArabicIndicDigitsContext(const ALabel: UnicodeString): Boolean;
var
  I: Integer;
  CP: Cardinal;
  HasExtended: Boolean;
begin
  Result := True;
  HasExtended := False;
  for I := 1 to Length(ALabel) do
  begin
    CP := Ord(ALabel[I]);
    if (CP >= $06F0) and (CP <= $06F9) then
    begin
      HasExtended := True;
      Break;
    end;
  end;
  if HasExtended then
    Result := False;
end;

function CheckExtendedArabicIndicDigitsContext(const ALabel: UnicodeString): Boolean;
var
  I: Integer;
  CP: Cardinal;
  HasArabicIndic: Boolean;
begin
  Result := True;
  HasArabicIndic := False;
  for I := 1 to Length(ALabel) do
  begin
    CP := Ord(ALabel[I]);
    if (CP >= $0660) and (CP <= $0669) then
    begin
      HasArabicIndic := True;
      Break;
    end;
  end;
  if HasArabicIndic then
    Result := False;
end;

function CheckContextualRule(const ALabel: UnicodeString; const APos: Integer;
  const ACategory: TGpIdnaCategory; out AError: TGpIdnaError): Boolean;
var
  CP: Cardinal;
begin
  AError := gieNone;
  CP := Ord(ALabel[APos]);

  case ACategory of
    gicCONTEXTJ:
    begin
      case CP of
        $200C: Result := CheckZwnjContext(ALabel, APos);
        $200D: Result := CheckZwjContext(ALabel, APos);
        else Result := False;
      end;
      if not Result then
        AError := gieContextRule;
    end;
    gicCONTEXTO:
    begin
      case CP of
        $00B7: Result := CheckMiddleDotContext(ALabel, APos);
        $0375: Result := CheckKeraiaContext(ALabel, APos);
        $05F3, $05F4: Result := CheckHebrewPunctuationContext(ALabel, APos);
        $30FB: Result := CheckKatakanaMiddleDotContext(ALabel);
        $0660..$0669: Result := CheckArabicIndicDigitsContext(ALabel);
        $06F0..$06F9: Result := CheckExtendedArabicIndicDigitsContext(ALabel);
        else Result := False;
      end;
      if not Result then
        AError := gieContextRule;
    end;
    else
      Result := True;
  end;
end;

function CheckBidiRule(const ALabel: UnicodeString; out AError: TGpIdnaError): Boolean;
var
  I: Integer;
  CP: Cardinal;
  Bc: TGpUnicodeBidiClass;
  FirstBc: TGpUnicodeBidiClass;
  LastNonNsm: TGpUnicodeBidiClass;
  IsRtlLabel: Boolean;
  HasEn: Boolean;
  HasAn: Boolean;
begin
  AError := gieNone;
  Result := False;

  IsRtlLabel := False;
  for I := 1 to Length(ALabel) do
  begin
    CP := Ord(ALabel[I]);
    Bc := TGpUnicode.BidiClass(Char(CP));
    if (Bc = ubcRightToLeft) or (Bc = ubcArabicLetter) or (Bc = ubcArabicNumber) then
    begin
      IsRtlLabel := True;
      Break;
    end;
  end;

  FirstBc := TGpUnicode.BidiClass(ALabel[1]);
  if not (FirstBc in [ubcLeftToRight, ubcRightToLeft, ubcArabicLetter]) then
  begin
    AError := gieBidiRule;
    Exit;
  end;

  if IsRtlLabel then
  begin
    for I := 1 to Length(ALabel) do
    begin
      Bc := TGpUnicode.BidiClass(ALabel[I]);
      if not (Bc in [ubcRightToLeft, ubcArabicLetter, ubcArabicNumber, ubcEuropeanNumber,
                      ubcEuropeanSeparator, ubcCommonSeparator, ubcEuropeanTerminator,
                      ubcOtherNeutral, ubcBoundaryNeutral, ubcNonspacingMark]) then
      begin
        AError := gieBidiRule;
        Exit;
      end;
    end;

    LastNonNsm := ubcOtherNeutral;
    for I := Length(ALabel) downto 1 do
    begin
      Bc := TGpUnicode.BidiClass(ALabel[I]);
      if Bc <> ubcNonspacingMark then
      begin
        LastNonNsm := Bc;
        Break;
      end;
    end;
    if not (LastNonNsm in [ubcRightToLeft, ubcArabicLetter, ubcEuropeanNumber, ubcArabicNumber]) then
    begin
      AError := gieBidiRule;
      Exit;
    end;

    HasEn := False;
    HasAn := False;
    for I := 1 to Length(ALabel) do
    begin
      Bc := TGpUnicode.BidiClass(ALabel[I]);
      if Bc = ubcEuropeanNumber then
        HasEn := True;
      if Bc = ubcArabicNumber then
        HasAn := True;
    end;
    if HasEn and HasAn then
    begin
      AError := gieBidiRule;
      Exit;
    end;
  end
  else
  begin
    for I := 1 to Length(ALabel) do
    begin
      Bc := TGpUnicode.BidiClass(ALabel[I]);
      if not (Bc in [ubcLeftToRight, ubcEuropeanNumber, ubcEuropeanSeparator,
                      ubcCommonSeparator, ubcEuropeanTerminator, ubcOtherNeutral,
                      ubcBoundaryNeutral, ubcNonspacingMark]) then
      begin
        AError := gieBidiRule;
        Exit;
      end;
    end;

    LastNonNsm := ubcOtherNeutral;
    for I := Length(ALabel) downto 1 do
    begin
      Bc := TGpUnicode.BidiClass(ALabel[I]);
      if Bc <> ubcNonspacingMark then
      begin
        LastNonNsm := Bc;
        Break;
      end;
    end;
    if not (LastNonNsm in [ubcLeftToRight, ubcEuropeanNumber]) then
    begin
      AError := gieBidiRule;
      Exit;
    end;
  end;

  Result := True;
end;

function SplitLabels(const AName: UnicodeString; out ALabels: TArray<UnicodeString>): Boolean;
var
  I: Integer;
  StartIdx: Integer;
begin
  ALabels := nil;
  Result := True;
  StartIdx := 1;
  for I := 1 to Length(AName) do
  begin
    if AName[I] = '.' then
    begin
      if I > StartIdx then
      begin
        SetLength(ALabels, Length(ALabels) + 1);
        ALabels[High(ALabels)] := Copy(AName, StartIdx, I - StartIdx);
      end
      else
      begin
        Result := False;
        Exit;
      end;
      StartIdx := I + 1;
    end;
  end;
  if StartIdx <= Length(AName) then
  begin
    SetLength(ALabels, Length(ALabels) + 1);
    ALabels[High(ALabels)] := Copy(AName, StartIdx, MaxInt);
  end;
end;

class function TGpIdna.ValidateLabel(const ALabel: UnicodeString; out AError: TGpIdnaError): Boolean;
var
  I: Integer;
  CP: Cardinal;
  Cat: TGpIdnaCategory;
  HasNonAscii: Boolean;
  HasRtl: Boolean;
  Bc: TGpUnicodeBidiClass;
begin
  AError := gieNone;
  Result := False;

  if Length(ALabel) = 0 then
  begin
    AError := gieInvalidLabel;
    Exit;
  end;

  if (ALabel[1] = '-') or (ALabel[Length(ALabel)] = '-') then
  begin
    AError := gieHyphenRestriction;
    Exit;
  end;
  if Length(ALabel) >= 4 then
  begin
    if (ALabel[3] = '-') and (ALabel[4] = '-') then
    begin
      AError := gieHyphenRestriction;
      Exit;
    end;
  end;

  if IsCombiningMark(ALabel[1]) then
  begin
    AError := gieLeadingCombiningMark;
    Exit;
  end;

  HasNonAscii := False;
  HasRtl := False;
  for I := 1 to Length(ALabel) do
  begin
    CP := Ord(ALabel[I]);
    if CP > $7F then
      HasNonAscii := True;

    Cat := TGpIdnaLookup(CP);

    if Cat in [gicDISALLOWED, gicUNASSIGNED] then
    begin
      AError := gieInvalidCharacter;
      Exit;
    end;

    if Cat in [gicCONTEXTJ, gicCONTEXTO] then
    begin
      if not CheckContextualRule(ALabel, I, Cat, AError) then
        Exit;
    end;

    Bc := TGpUnicode.BidiClass(Char(CP));
    if (Bc = ubcRightToLeft) or (Bc = ubcArabicLetter) or (Bc = ubcArabicNumber) then
      HasRtl := True;
  end;

  if HasRtl then
  begin
    if not CheckBidiRule(ALabel, AError) then
      Exit;
  end;

  Result := True;
end;

class function TGpIdna.ToAscii(const ALabel: UnicodeString; out AError: TGpIdnaError): UnicodeString;
var
  Labels: TArray<UnicodeString>;
  Mapped: UnicodeString;
  I: Integer;
  ULabel: UnicodeString;
  OutLabel: UnicodeString;
  CodePoints: TArray<Cardinal>;
  PResult: string;
  J: Integer;
  CP: Cardinal;
  PError: TGpPunycodeError;
  IsAscii: Boolean;
begin
  AError := gieNone;
  Result := '';

  { UTS #46 domain-to-ASCII mapping (fullwidth/alternate dots, ignored code
    points, case folding) is applied to the whole host before label splitting,
    so mapped dots (U+3002, U+FF0E) become label separators. }
  Mapped := MapUtss46(ALabel);
  if Length(Mapped) = 0 then
  begin
    { UTS #46 removed everything (e.g. a soft-hyphen-only label) - invalid. }
    AError := gieInvalidLabel;
    Exit;
  end;

  if not SplitLabels(Mapped, Labels) then
  begin
    AError := gieInvalidLabel;
    Exit;
  end;

  Result := '';
  for I := 0 to High(Labels) do
  begin
    ULabel := Labels[I];

    if Length(ULabel) = 0 then
    begin
      AError := gieInvalidLabel;
      Exit;
    end;

    { Check if label is all ASCII (already case-folded by MapUtss46). }
    IsAscii := True;
    for J := 1 to Length(ULabel) do
    begin
      CP := Ord(ULabel[J]);
      if CP > $7F then
      begin
        IsAscii := False;
        Break;
      end;
    end;

    if IsAscii then
    begin
      { ASCII label - LDH validate (already case-folded). }
      for J := 1 to Length(ULabel) do
      begin
        CP := Ord(ULabel[J]);
        if not (((CP >= $0030) and (CP <= $0039)) or
                ((CP >= $0041) and (CP <= $005A)) or
                ((CP >= $0061) and (CP <= $007A)) or
                (CP = $002D)) then
        begin
          AError := gieInvalidCharacter;
          Exit;
        end;
      end;
      OutLabel := ULabel;
    end
    else
    begin
      { Non-ASCII label - full IDNA2008 processing. }
      if not ValidateLabel(ULabel, AError) then
        Exit;

      { Convert to code points }
      CodePoints := TGpUnicode.CodePoints(ULabel);

      { Encode to Punycode }
      PResult := PunycodeEncode(CodePoints, PError);
      if PError <> ppeNone then
      begin
        AError := giePunycodeError;
        Exit;
      end;

      OutLabel := ACE_PREFIX + PResult;
    end;

    if I > 0 then
      Result := Result + '.';
    Result := Result + OutLabel;
  end;
end;

class function TGpIdna.ToUnicode(const ALabel: UnicodeString; out AError: TGpIdnaError): UnicodeString;
var
  Labels: TArray<UnicodeString>;
  I: Integer;
  ULabel: UnicodeString;
  OutLabel: UnicodeString;
  CodePoints: TArray<Cardinal>;
  PError: TGpPunycodeError;
  J: Integer;
  CP: Cardinal;
begin
  AError := gieNone;
  Result := '';

  if not SplitLabels(ALabel, Labels) then
  begin
    AError := gieInvalidLabel;
    Exit;
  end;

  Result := '';
  for I := 0 to High(Labels) do
  begin
    ULabel := Labels[I];

    if (Length(ULabel) >= Length(ACE_PREFIX)) and
       (CompareStr(Copy(ULabel, 1, Length(ACE_PREFIX)), ACE_PREFIX) = 0) then
    begin
      OutLabel := Copy(ULabel, Length(ACE_PREFIX) + 1, Length(ULabel));
      PError := PunycodeDecode(OutLabel, CodePoints);
      if PError <> ppeNone then
      begin
        AError := giePunycodeError;
        Exit;
      end;
      OutLabel := '';
      for J := 0 to High(CodePoints) do
      begin
        CP := CodePoints[J];
        if CP > $FFFF then
          OutLabel := OutLabel + TGpUnicode.CodePointToString(CP)
        else
          OutLabel := OutLabel + Char(CP);
      end;
      if not ValidateLabel(OutLabel, AError) then
        Exit;
    end
    else
    begin
      OutLabel := ULabel;
      if not ValidateLabel(ULabel, AError) then
        Exit;
    end;

    if I > 0 then
      Result := Result + '.';
    Result := Result + OutLabel;
  end;
end;

end.