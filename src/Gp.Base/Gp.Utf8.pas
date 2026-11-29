{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

unit Gp.Utf8;

{$ALIGN 8}
{$MINENUMSIZE 4}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

interface

uses
  System.SysUtils;

const
  GpUtf8ReplacementChar: Char = #$FFFD;

type
  TGpUtf8 = record
  public
    class function IsValid(const ASource: RawByteString): Boolean; overload; static;
    class function IsValid(const ABytes: TBytes): Boolean; overload; static;
    class function IsValid(const AData: PByte; const ALength: NativeUInt): Boolean; overload; static;
    class function TryDecode(const ASource: RawByteString; out AValue: UnicodeString): Boolean; overload; static;
    class function TryDecode(const ABytes: TBytes; out AValue: UnicodeString): Boolean; overload; static;
    class function TryDecode(const AData: PByte; const ALength: NativeUInt; out AValue: UnicodeString): Boolean; overload; static;
    class function Decode(const ASource: RawByteString): UnicodeString; static; inline;
    class function Encode(const AValue: UnicodeString): UTF8String; static; inline;
  end;

implementation

class function TGpUtf8.IsValid(const ASource: RawByteString): Boolean;
begin
  if ASource = '' then
    Exit(True);
  Result := IsValid(PByte(Pointer(PAnsiChar(ASource))), NativeUInt(Length(ASource)));
end;

class function TGpUtf8.IsValid(const ABytes: TBytes): Boolean;
begin
  if Length(ABytes) = 0 then
    Exit(True);
  Result := IsValid(PByte(@ABytes[0]), NativeUInt(Length(ABytes)));
end;

class function TGpUtf8.IsValid(const AData: PByte; const ALength: NativeUInt): Boolean;
var
  I: NativeUInt;
  B0, B1, B2, B3: Byte;
begin
  Result := False;
  if (AData = nil) and (ALength <> 0) then
    Exit;
  I := 0;
  while I < ALength do
  begin
    B0 := AData[I];
    if B0 < $80 then
      Inc(I)
    else if (B0 and $E0) = $C0 then
    begin
      if B0 < $C2 then
        Exit;
      if I + 1 >= ALength then
        Exit;
      B1 := AData[I + 1];
      if (B1 and $C0) <> $80 then
        Exit;
      Inc(I, 2);
    end
    else if (B0 and $F0) = $E0 then
    begin
      if I + 2 >= ALength then
        Exit;
      B1 := AData[I + 1];
      B2 := AData[I + 2];
      if ((B1 and $C0) <> $80) or ((B2 and $C0) <> $80) then
        Exit;
      if (B0 = $E0) and (B1 < $A0) then
        Exit;
      if (B0 = $ED) and (B1 >= $A0) then
        Exit;
      Inc(I, 3);
    end
    else if (B0 and $F8) = $F0 then
    begin
      if B0 > $F4 then
        Exit;
      if I + 3 >= ALength then
        Exit;
      B1 := AData[I + 1];
      B2 := AData[I + 2];
      B3 := AData[I + 3];
      if ((B1 and $C0) <> $80) or ((B2 and $C0) <> $80) or ((B3 and $C0) <> $80) then
        Exit;
      if (B0 = $F0) and (B1 < $90) then
        Exit;
      if (B0 = $F4) and (B1 >= $90) then
        Exit;
      Inc(I, 4);
    end
    else
      Exit;
  end;
  Result := True;
end;

class function TGpUtf8.TryDecode(const ASource: RawByteString; out AValue: UnicodeString): Boolean;
begin
  AValue := '';
  if not IsValid(ASource) then
    Exit(False);
  if ASource = '' then
    Exit(True);
  AValue := UTF8ToString(ASource);
  Result := True;
end;

class function TGpUtf8.TryDecode(const ABytes: TBytes; out AValue: UnicodeString): Boolean;
begin
  AValue := '';
  if not IsValid(ABytes) then
    Exit(False);
  if Length(ABytes) = 0 then
    Exit(True);
  AValue := TEncoding.UTF8.GetString(ABytes);
  Result := True;
end;

class function TGpUtf8.TryDecode(const AData: PByte; const ALength: NativeUInt; out AValue: UnicodeString): Boolean;
var
  Source: RawByteString;
begin
  AValue := '';
  if not IsValid(AData, ALength) then
    Exit(False);
  if ALength = 0 then
    Exit(True);
  SetLength(Source, Integer(ALength));
  Move(AData^, PAnsiChar(Source)^, ALength);
  Result := TryDecode(Source, AValue);
end;

class function TGpUtf8.Decode(const ASource: RawByteString): UnicodeString;
begin
  Result := UTF8ToString(ASource);
end;

class function TGpUtf8.Encode(const AValue: UnicodeString): UTF8String;
begin
  Result := UTF8Encode(AValue);
end;

end.
