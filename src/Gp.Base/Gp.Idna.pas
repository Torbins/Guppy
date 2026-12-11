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
begin
  AError := gieNone;
  Result := Length(ALabel) > 0;
end;

class function TGpIdna.ToAscii(const ALabel: UnicodeString; out AError: TGpIdnaError): UnicodeString;
var
  Labels: TArray<UnicodeString>;
  I: Integer;
  OutLabel: UnicodeString;
  CP: Cardinal;
  Cat: TGpIdnaCategory;
  HasNonAscii: Boolean;
  CodePoints: TArray<Cardinal>;
  PError: TGpPunycodeError;
  PResult: string;
  J: Integer;
begin
  AError := gieNone;
  Result := '';
  if not SplitLabels(ALabel, Labels) then
  begin
    AError := gieInvalidLabel;
    Exit;
  end;
  I := 0;
  J := 0;
  CP := 0;
  Cat := gicPVALID;
  HasNonAscii := False;
  PError := ppeNone;
  PResult := '';
  OutLabel := '';
  Result := ALabel;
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