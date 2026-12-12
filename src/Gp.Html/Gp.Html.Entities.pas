{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

unit Gp.Html.Entities;

{$ALIGN 8}
{$MINENUMSIZE 4}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

interface

uses
  System.SysUtils, Gp.Utf16;

const
  GpHtmlReplacementChar = Char($FFFD);

type
  TGpHtmlEntityContext = (gpHtmlEntityText, gpHtmlEntityAttribute);
  { Character-reference error callback for DecodeWithErrors: AOffset is
    1-based into the source string being decoded. }
  TGpHtmlEntityErrorProc = reference to procedure(const ACode: string; const AOffset: Integer);

  TGpHtmlEntity = record
    Name: string;
    CodePoint: Cardinal;
    CodePoint2: Cardinal;   // 0 if none (some entities map to two code points)
  end;

  TGpHtmlEntities = record
  public
    class function TryDecode(const AEntity: string; out AValue: string): Boolean; static;
    class function Decode(const AEntity: string): string; overload; static; inline;
    class function DecodeText(const ASource: string): string; static;
    class function DecodeAttribute(const ASource: string): string; static;
    class function Decode(const ASource: string; const AContext: TGpHtmlEntityContext): string; overload; static;
    { Decode and report WHATWG character-reference errors (missing
      semicolon, unknown name, numeric range/control/noncharacter/
      surrogate/null, absence of digits) through AOnError, if assigned. }
    class function DecodeWithErrors(const ASource: string; const AContext: TGpHtmlEntityContext;
      const AOnError: TGpHtmlEntityErrorProc): string; static;
    class function TryDecodeNamed(const AName: string; out AValue: string): Boolean; static;
    { Allocation-free table probe: is S[AStart .. AStart+ALen) (+ ';' when
      ASemi) a named entity? Equivalent to TryDecodeNamed on that slice. }
    class function TryDecodeNamedSpan(const S: string; const AStart, ALen: Integer;
      const ASemi: Boolean): Boolean; static;
    class function TryDecodeNumeric(const AEntity: string; out AValue: string): Boolean; static;
  end;

implementation

function IsNameChar(C: Char): Boolean; inline;
begin
  Result := ((C >= 'A') and (C <= 'Z')) or ((C >= 'a') and (C <= 'z')) or ((C >= '0') and (C <= '9')) or (C = '#');
end;

function IsAlphaNum(C: Char): Boolean; inline;
begin
  Result := ((C >= 'A') and (C <= 'Z')) or ((C >= 'a') and (C <= 'z')) or ((C >= '0') and (C <= '9'));
end;

function HexValue(C: Char): Integer; inline;
begin
  if (C >= '0') and (C <= '9') then
    Result := Ord(C) - Ord('0')
  else if (C >= 'A') and (C <= 'F') then
    Result := Ord(C) - Ord('A') + 10
  else if (C >= 'a') and (C <= 'f') then
    Result := Ord(C) - Ord('a') + 10
  else
    Result := -1;
end;

function CodePointString(Cp: Cardinal): string;
var
  S: UnicodeString;
begin
  S := '';
  if not TGpUtf16.TryAppendCodePoint(S, Cp) then
    S := GpHtmlReplacementChar;
  Result := S;
end;

{$I GpHtmlNamedEntities.inc}

function NumericCpRemap(Cp: Cardinal): Cardinal;
begin
  if Cp = 0 then
    Exit($FFFD);
  if Cp > $10FFFF then
    Exit($FFFD);
  if (Cp >= $D800) and (Cp <= $DFFF) then
    Exit($FFFD);
  case Cp of
    $80:
      Result := $20AC;
    $82:
      Result := $201A;
    $83:
      Result := $0192;
    $84:
      Result := $201E;
    $85:
      Result := $2026;
    $86:
      Result := $2020;
    $87:
      Result := $2021;
    $88:
      Result := $02C6;
    $89:
      Result := $2030;
    $8A:
      Result := $0160;
    $8B:
      Result := $2039;
    $8C:
      Result := $0152;
    $8E:
      Result := $017D;
    $91:
      Result := $2018;
    $92:
      Result := $2019;
    $93:
      Result := $201C;
    $94:
      Result := $201D;
    $95:
      Result := $2022;
    $96:
      Result := $2013;
    $97:
      Result := $2014;
    $98:
      Result := $02DC;
    $99:
      Result := $2122;
    $9A:
      Result := $0161;
    $9B:
      Result := $203A;
    $9C:
      Result := $0153;
    $9E:
      Result := $017E;
    $9F:
      Result := $0178;
  else
    Result := Cp;
  end;
end;

class function TGpHtmlEntities.TryDecodeNamed(const AName: string; out AValue: string): Boolean;
var
  P: ^TGpHtmlEntity;
begin
  { Index/pointer walk: no per-entry managed record copies. }
  for var I := 0 to High(GpHtmlNamedEntities) do
  begin
    P := @GpHtmlNamedEntities[I];
    if P^.Name = AName then
    begin
      AValue := CodePointString(P^.CodePoint);
      if P^.CodePoint2 <> 0 then
        AValue := AValue + CodePointString(P^.CodePoint2);
      Exit(True);
    end;
  end;
  AValue := '';
  Result := False;
end;

class function TGpHtmlEntities.TryDecodeNamedSpan(const S: string; const AStart, ALen: Integer;
  const ASemi: Boolean): Boolean;
var
  WantLen, I: Integer;
  P: ^TGpHtmlEntity;
begin
  Result := False;
  if (AStart < 1) or (ALen < 1) or (AStart > Length(S)) or
     (ALen > Length(S) - AStart + 1) then
    Exit;
  WantLen := ALen + Ord(ASemi);
  for var N := 0 to High(GpHtmlNamedEntities) do
  begin
    P := @GpHtmlNamedEntities[N];
    if Length(P^.Name) <> WantLen then
      Continue;
    if ASemi and (P^.Name[WantLen] <> ';') then
      Continue;
    var Match := True;
    for I := 1 to ALen do
      if P^.Name[I] <> S[AStart + I - 1] then
      begin
        Match := False;
        Break;
      end;
    if Match then
      Exit(True);
  end;
end;

class function TGpHtmlEntities.TryDecodeNumeric(const AEntity: string; out AValue: string): Boolean;
var
  S: string;
  I, L: Integer;
  Cp: Cardinal;
  IsHex: Boolean;
  H: Integer;
begin
  AValue := '';
  S := AEntity;
  if S.EndsWith(';') then
    S := Copy(S, 1, Length(S) - 1);
  if (Length(S) < 2) or (S[1] <> '#') then
    Exit(False);
  IsHex := False;
  I := 2;
  if (Length(S) >= 3) and ((S[2] = 'x') or (S[2] = 'X')) then
  begin
    IsHex := True;
    I := 3;
  end;
  if I > Length(S) then
    Exit(False);
  Cp := 0;
  L := Length(S);
  while I <= L do
  begin
    H := HexValue(S[I]);
    if IsHex then
    begin
      if H < 0 then
        Exit(False);
      if Cp > (Cardinal($10FFFF + 1) div 16) then
      begin
        Cp := $110000;
      end
      else
        Cp := Cp * 16 + Cardinal(H);
    end
    else
    begin
      if (S[I] < '0') or (S[I] > '9') then
        Exit(False);
      if Cp > (Cardinal($10FFFF + 1) div 10) then
        Cp := $110000
      else
        Cp := Cp * 10 + Cardinal(Ord(S[I]) - Ord('0'));
    end;
    Inc(I);
  end;
  AValue := CodePointString(NumericCpRemap(Cp));
  Result := True;
end;

class function TGpHtmlEntities.TryDecode(const AEntity: string; out AValue: string): Boolean;
var
  S: string;
begin
  S := AEntity;
  if S.StartsWith('&') then
    S := Copy(S, 2, MaxInt);
  if (Length(S) >= 1) and (S[1] = '#') then
    Result := TryDecodeNumeric(S, AValue)
  else
    Result := TryDecodeNamed(S, AValue);
end;

class function TGpHtmlEntities.Decode(const AEntity: string): string;
begin
  if not TryDecode(AEntity, Result) then
    if AEntity.StartsWith('&') then
      Result := AEntity
    else
      Result := '&' + AEntity;
end;

class function TGpHtmlEntities.DecodeText(const ASource: string): string;
begin
  Result := Decode(ASource, gpHtmlEntityText);
end;

class function TGpHtmlEntities.DecodeAttribute(const ASource: string): string;
begin
  Result := Decode(ASource, gpHtmlEntityAttribute);
end;

class function TGpHtmlEntities.Decode(const ASource: string; const AContext: TGpHtmlEntityContext): string;
begin
  Result := DecodeWithErrors(ASource, AContext, nil);
end;

function IsNoncharacterCp(Cp: Cardinal): Boolean; inline;
begin
  Result := ((Cp >= $FDD0) and (Cp <= $FDEF)) or ((Cp and $FFFE) = $FFFE);
end;

function IsCharRefControlCp(Cp: Cardinal): Boolean; inline;
begin
  Result := (Cp = $0D) or
    (((Cp <= $1F) or ((Cp >= $7F) and (Cp <= $9F))) and
    (Cp <> $09) and (Cp <> $0A) and (Cp <> $0C));
end;

class function TGpHtmlEntities.DecodeWithErrors(const ASource: string; const AContext: TGpHtmlEntityContext;
  const AOnError: TGpHtmlEntityErrorProc): string;
var
  S: string;
  L, I, Start, NameEnd: Integer;
  Name, Value: string;
  HasSemi, AllowNoSemi: Boolean;
  C: Char;
  Cp: Cardinal;
  SB: TStringBuilder;
begin
  S := ASource;
  L := Length(S);
  SB := TStringBuilder.Create;
  try
  I := 1;
  while I <= L do
  begin
    if S[I] <> '&' then
    begin
      SB.Append(S[I]);
      Inc(I);
      Continue;
    end;
    if I + 1 > L then
    begin
      SB.Append('&');
      Break;
    end;
    if S[I + 1] = '#' then
    begin
      var DigitStart := I + 2;
      if (DigitStart <= L) and ((S[DigitStart] = 'x') or (S[DigitStart] = 'X')) then
        Inc(DigitStart);
      var IsHexDigit := DigitStart > I + 2;
      NameEnd := DigitStart;
      while NameEnd <= L do
      begin
        C := S[NameEnd];
        if C = ';' then
          Break;
        if IsHexDigit then
        begin
          if HexValue(C) < 0 then
            Break;
        end
        else if (C < '0') or (C > '9') then
          Break;
        Inc(NameEnd);
      end;
      HasSemi := (NameEnd <= L) and (S[NameEnd] = ';');
      Name := Copy(S, I + 1, NameEnd - (I + 1));
      if HasSemi then
        Name := Name + ';';
      if Assigned(AOnError) then
      begin
        if NameEnd = DigitStart then
          AOnError('absence-of-digits-in-numeric-character-reference', DigitStart)
        else
        begin
          var ErrOff := NameEnd + Ord(HasSemi);
          if not HasSemi then
            AOnError('missing-semicolon-after-character-reference', ErrOff);
          Cp := 0;
          for var D := DigitStart to NameEnd - 1 do
          begin
            if IsHexDigit then
            begin
              if Cp > (Cardinal($10FFFF + 1) div 16) then
                Cp := $110000
              else
                Cp := Cp * 16 + Cardinal(HexValue(S[D]));
            end
            else
            begin
              if Cp > (Cardinal($10FFFF + 1) div 10) then
                Cp := $110000
              else
                Cp := Cp * 10 + Cardinal(Ord(S[D]) - Ord('0'));
            end;
          end;
          if Cp = 0 then
            AOnError('null-character-reference', ErrOff)
          else if Cp > $10FFFF then
            AOnError('character-reference-outside-unicode-range', ErrOff)
          else if (Cp >= $D800) and (Cp <= $DFFF) then
            AOnError('surrogate-character-reference', ErrOff)
          else if IsNoncharacterCp(Cp) then
            AOnError('noncharacter-character-reference', ErrOff)
          else if IsCharRefControlCp(Cp) then
            AOnError('control-character-reference', ErrOff);
        end;
      end;
      if TryDecodeNumeric(Name, Value) then
      begin
        SB.Append(Value);
        I := NameEnd + Ord(HasSemi);
      end
      else
      begin
        SB.Append('&');
        Inc(I);
      end;
      Continue;
    end;

    Start := I + 1;
    NameEnd := Start;
    while (NameEnd <= L) and IsAlphaNum(S[NameEnd]) do
      Inc(NameEnd);
    if NameEnd = Start then
    begin
      SB.Append('&');
      Inc(I);
      Continue;
    end;
    // WHATWG named character reference state: consume the LONGEST match in the
    // named-entity table (case-sensitive); `;`-terminated keys win over the
    // legacy no-semicolon keys at the same length; in attribute context a
    // no-semicolon match is rejected when the next input char is `=`/alnum.
    HasSemi := (NameEnd <= L) and (S[NameEnd] = ';');
    var NameLen := NameEnd - Start;
    var MatchLen := 0;
    var MatchSemi := False;
    var SawMatch := False;
    for var K := NameLen downto 1 do
    begin
      if HasSemi and (K = NameLen) and TryDecodeNamedSpan(S, Start, K, True) then
      begin
        MatchLen := K;
        MatchSemi := True;
        Break;
      end;
      if TryDecodeNamedSpan(S, Start, K, False) then
      begin
        SawMatch := True;
        // attribute historical rule: last matched char not `;`, next input `=`/alnum
        AllowNoSemi := not ((AContext = gpHtmlEntityAttribute) and
          ((K < NameLen) or ((NameEnd <= L) and IsAlphaNum(S[NameEnd])) or
           ((NameEnd <= L) and (S[NameEnd] = '='))));
        if AllowNoSemi then
        begin
          MatchLen := K;
          MatchSemi := False;
          Break;
        end;
      end;
    end;
    if Assigned(AOnError) then
    begin
      if MatchLen > 0 then
      begin
        if not MatchSemi then
          AOnError('missing-semicolon-after-character-reference', Start + MatchLen);
      end
      else if HasSemi and not SawMatch then
        AOnError('unknown-named-character-reference', NameEnd);
    end;
    if MatchLen = 0 then
    begin
      SB.Append('&');
      Inc(I);
      Continue;
    end;
    // re-decode the matched key for its value (shorter scans may have run)
    if MatchSemi then
      TryDecodeNamed(Copy(S, Start, MatchLen) + ';', Value)
    else
      TryDecodeNamed(Copy(S, Start, MatchLen), Value);
    SB.Append(Value);
    I := Start + MatchLen + Ord(MatchSemi);
  end;
  Result := SB.ToString;
  finally
    SB.Free;
  end;
end;

end.

