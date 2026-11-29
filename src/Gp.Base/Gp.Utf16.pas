{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

unit Gp.Utf16;

{$ALIGN 8}
{$MINENUMSIZE 4}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

interface

const
  GpUtf16ReplacementChar = Char($FFFD);

type
  TGpUtf16 = record
  public
    class function IsValid(const ASource: UnicodeString): Boolean; static;
    class function IsHighSurrogate(const C: Char): Boolean; static; inline;
    class function IsLowSurrogate(const C: Char): Boolean; static; inline;
    class function IsSurrogate(const C: Char): Boolean; static; inline;
    class function FromCodePoint(const ACodePoint: Cardinal; out AValue: UnicodeString): Boolean; static;
    class function TryAppendCodePoint(var ATarget: UnicodeString; const ACodePoint: Cardinal): Boolean; static;
    class function TryReadCodePoint(const ASource: UnicodeString; const AIndex: NativeInt; out ACodePoint: Cardinal; out ACharsRead: NativeInt): Boolean; static;
    class function CodePointCount(const ASource: UnicodeString): NativeUInt; static;
  end;

implementation

class function TGpUtf16.IsHighSurrogate(const C: Char): Boolean;
begin
  Result := (Word(C) >= $D800) and (Word(C) <= $DBFF);
end;

class function TGpUtf16.IsLowSurrogate(const C: Char): Boolean;
begin
  Result := (Word(C) >= $DC00) and (Word(C) <= $DFFF);
end;

class function TGpUtf16.IsSurrogate(const C: Char): Boolean;
begin
  Result := IsHighSurrogate(C) or IsLowSurrogate(C);
end;

class function TGpUtf16.IsValid(const ASource: UnicodeString): Boolean;
var
  I, L: Integer;
  W, W2: Word;
begin
  Result := False;
  L := Length(ASource);
  I := 1;
  while I <= L do
  begin
    W := Word(ASource[I]);
    if (W >= $D800) and (W <= $DBFF) then
    begin
      if I + 1 > L then
        Exit;
      W2 := Word(ASource[I + 1]);
      if (W2 < $DC00) or (W2 > $DFFF) then
        Exit;
      Inc(I, 2);
    end
    else if (W >= $DC00) and (W <= $DFFF) then
      Exit
    else
      Inc(I);
  end;
  Result := True;
end;

class function TGpUtf16.FromCodePoint(const ACodePoint: Cardinal; out AValue: UnicodeString): Boolean;
begin
  AValue := '';
  Result := TryAppendCodePoint(AValue, ACodePoint);
end;

class function TGpUtf16.TryAppendCodePoint(var ATarget: UnicodeString; const ACodePoint: Cardinal): Boolean;
var
  OldLen, V: Integer;
  Hi, Lo: Word;
begin
  Result := False;
  if ACodePoint > $10FFFF then
    Exit;
  if (ACodePoint >= $D800) and (ACodePoint <= $DFFF) then
    Exit;
  OldLen := Length(ATarget);
  if ACodePoint <= $FFFF then
  begin
    SetLength(ATarget, OldLen + 1);
    ATarget[OldLen + 1] := Char(Word(ACodePoint));
  end
  else
  begin
    V := Integer(ACodePoint - $10000);
    Hi := Word($D800 + (V shr 10));
    Lo := Word($DC00 + (V and $3FF));
    SetLength(ATarget, OldLen + 2);
    ATarget[OldLen + 1] := Char(Hi);
    ATarget[OldLen + 2] := Char(Lo);
  end;
  Result := True;
end;

class function TGpUtf16.TryReadCodePoint(const ASource: UnicodeString; const AIndex: NativeInt; out ACodePoint: Cardinal; out ACharsRead: NativeInt): Boolean;
var
  W, W2: Word;
  L: Integer;
begin
  Result := False;
  ACodePoint := 0;
  ACharsRead := 0;
  L := Length(ASource);
  if (AIndex < 1) or (AIndex > L) then
    Exit;
  W := Word(ASource[AIndex]);
  if (W >= $D800) and (W <= $DBFF) then
  begin
    if AIndex + 1 > L then
      Exit;
    W2 := Word(ASource[AIndex + 1]);
    if (W2 < $DC00) or (W2 > $DFFF) then
      Exit;
    ACodePoint := $10000 + (Cardinal(W - $D800) shl 10) + Cardinal(W2 - $DC00);
    ACharsRead := 2;
  end
  else if (W >= $DC00) and (W <= $DFFF) then
    Exit
  else
  begin
    ACodePoint := W;
    ACharsRead := 1;
  end;
  Result := True;
end;

class function TGpUtf16.CodePointCount(const ASource: UnicodeString): NativeUInt;
var
  I, L, Read: NativeInt;
  Cp: Cardinal;
begin
  Result := 0;
  L := Length(ASource);
  I := 1;
  while I <= L do
  begin
    if TryReadCodePoint(ASource, I, Cp, Read) then
    begin
      Inc(Result);
      Inc(I, Read);
    end
    else
      Inc(I);
  end;
end;

end.
