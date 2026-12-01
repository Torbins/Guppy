{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

unit Gp.TextEncoding;

{$ALIGN 8}
{$MINENUMSIZE 4}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

interface

uses
  System.SysUtils, System.Types, Gp.Utf8, Gp.Utf16;

type
  TGpEncodingKind = (gpEncodingUtf8, gpEncodingUtf16LE, gpEncodingUtf16BE, gpEncodingAscii, gpEncodingWindows1252, gpEncodingIso88591);

  TGpTextEncoding = record
  private
    FKind: TGpEncodingKind;
  public
    class function Utf8: TGpTextEncoding; static; inline;
    class function Utf16LE: TGpTextEncoding; static; inline;
    class function Utf16BE: TGpTextEncoding; static; inline;
    class function Ascii: TGpTextEncoding; static; inline;
    class function Windows1252: TGpTextEncoding; static; inline;
    class function Iso88591: TGpTextEncoding; static; inline;
    class function FromName(const AName: string; out AEncoding: TGpTextEncoding): Boolean; static;
    class function DetectBom(const ABytes: TBytes; out AEncoding: TGpTextEncoding; out ABomLength: Integer): Boolean; static;
    function Kind: TGpEncodingKind; inline;
    function EncodingName: string; inline;
    function TryDecode(const ABytes: TBytes; out AValue: UnicodeString): Boolean;
    function Encode(const AValue: UnicodeString): TBytes;
  end;

implementation

function AsciiOnly(const ABytes: TBytes): Boolean;
var
  B: Byte;
begin
  Result := True;
  for B in ABytes do
    if B >= $80 then
      Exit(False);
end;

function RemoveLeadingBom(const S: UnicodeString): UnicodeString;
begin
  if (Length(S) > 0) and (S[1] = #$FEFF) then
    Result := Copy(S, 2, MaxInt)
  else
    Result := S;
end;

class function TGpTextEncoding.Utf8: TGpTextEncoding;
begin
  Result.FKind := gpEncodingUtf8;
end;

class function TGpTextEncoding.Utf16LE: TGpTextEncoding;
begin
  Result.FKind := gpEncodingUtf16LE;
end;

class function TGpTextEncoding.Utf16BE: TGpTextEncoding;
begin
  Result.FKind := gpEncodingUtf16BE;
end;

class function TGpTextEncoding.Ascii: TGpTextEncoding;
begin
  Result.FKind := gpEncodingAscii;
end;

class function TGpTextEncoding.Windows1252: TGpTextEncoding;
begin
  Result.FKind := gpEncodingWindows1252;
end;

class function TGpTextEncoding.Iso88591: TGpTextEncoding;
begin
  Result.FKind := gpEncodingIso88591;
end;

class function TGpTextEncoding.FromName(const AName: string; out AEncoding: TGpTextEncoding): Boolean;
var
  N: string;
begin
  Result := True;
  N := Trim(LowerCase(AName));
  if (N = 'utf-8') or (N = 'utf8') or (N = 'unicode-1-1-utf-8') or (N = 'x-utf-8') then
    AEncoding := Utf8
  else if (N = 'utf-16') or (N = 'utf-16le') or (N = 'utf16') or (N = 'unicode') then
    AEncoding := Utf16LE
  else if N = 'utf-16be' then
    AEncoding := Utf16BE
  else if (N = 'us-ascii') or (N = 'ascii') or (N = 'iso-ir-6') or (N = 'ansi_x3.4-1968') then
    AEncoding := Ascii
  else if (N = 'windows-1252') or (N = 'cp1252') or (N = 'x-cp1252') then
    AEncoding := Windows1252
  else if (N = 'iso-8859-1') or (N = 'latin1') or (N = 'iso8859-1') or (N = 'l1') then
    AEncoding := Iso88591
  else
  begin
    AEncoding := Utf8;
    Result := False;
  end;
end;

class function TGpTextEncoding.DetectBom(const ABytes: TBytes; out AEncoding: TGpTextEncoding; out ABomLength: Integer): Boolean;
begin
  Result := True;
  ABomLength := 0;
  AEncoding := Utf8;
  if (Length(ABytes) >= 3) and (ABytes[0] = $EF) and (ABytes[1] = $BB) and (ABytes[2] = $BF) then
  begin
    AEncoding := Utf8;
    ABomLength := 3;
  end
  else if (Length(ABytes) >= 2) and (ABytes[0] = $FF) and (ABytes[1] = $FE) then
  begin
    AEncoding := Utf16LE;
    ABomLength := 2;
  end
  else if (Length(ABytes) >= 2) and (ABytes[0] = $FE) and (ABytes[1] = $FF) then
  begin
    AEncoding := Utf16BE;
    ABomLength := 2;
  end
  else
    Result := False;
end;

function TGpTextEncoding.Kind: TGpEncodingKind;
begin
  Result := FKind;
end;

function TGpTextEncoding.EncodingName: string;
begin
  case FKind of
    gpEncodingUtf8:
      Result := 'utf-8';
    gpEncodingUtf16LE:
      Result := 'utf-16le';
    gpEncodingUtf16BE:
      Result := 'utf-16be';
    gpEncodingAscii:
      Result := 'us-ascii';
    gpEncodingWindows1252:
      Result := 'windows-1252';
    gpEncodingIso88591:
      Result := 'iso-8859-1';
  else
    Result := 'unknown';
  end;
end;

function TGpTextEncoding.TryDecode(const ABytes: TBytes; out AValue: UnicodeString): Boolean;
var
  E: TEncoding;
  Trimmed: TBytes;
  Bom: TGpTextEncoding;
  BomLen: Integer;
begin
  AValue := '';
  Result := False;
  Trimmed := ABytes;
  if DetectBom(ABytes, Bom, BomLen) then
  begin
    SetLength(Trimmed, Length(ABytes) - BomLen);
    if Length(Trimmed) > 0 then
      Move(ABytes[BomLen], Trimmed[0], Length(Trimmed));
    if Bom.Kind <> FKind then
    begin
      AValue := '';
      Result := Bom.TryDecode(Trimmed, AValue);
      Exit;
    end;
  end;
  case FKind of
    gpEncodingUtf8:
      begin
        Result := TGpUtf8.TryDecode(Trimmed, AValue);
        if Result then
          AValue := RemoveLeadingBom(AValue);
      end;
    gpEncodingUtf16LE:
      begin
        if (Length(Trimmed) mod 2) <> 0 then
          Exit;
        E := TEncoding.Unicode;
        AValue := E.GetString(Trimmed);
        AValue := RemoveLeadingBom(AValue);
        Result := TGpUtf16.IsValid(AValue);
        if not Result then
          AValue := '';
      end;
    gpEncodingUtf16BE:
      begin
        if (Length(Trimmed) mod 2) <> 0 then
          Exit;
        E := TEncoding.BigEndianUnicode;
        AValue := E.GetString(Trimmed);
        AValue := RemoveLeadingBom(AValue);
        Result := TGpUtf16.IsValid(AValue);
        if not Result then
          AValue := '';
      end;
    gpEncodingAscii:
      begin
        Result := AsciiOnly(Trimmed);
        if Result then
          AValue := TEncoding.ASCII.GetString(Trimmed);
      end;
    gpEncodingWindows1252:
      begin
        E := TEncoding.GetEncoding(1252);
        try
          AValue := E.GetString(Trimmed);
          Result := True;
        finally
          E.Free;
        end;
      end;
    gpEncodingIso88591:
      begin
        E := TEncoding.GetEncoding(28591);
        try
          AValue := E.GetString(Trimmed);
          Result := True;
        finally
          E.Free;
        end;
      end;
  end;
end;

function TGpTextEncoding.Encode(const AValue: UnicodeString): TBytes;
var
  E: TEncoding;
begin
  case FKind of
    gpEncodingUtf8:
      Result := TEncoding.UTF8.GetBytes(AValue);
    gpEncodingUtf16LE:
      Result := TEncoding.Unicode.GetBytes(AValue);
    gpEncodingUtf16BE:
      Result := TEncoding.BigEndianUnicode.GetBytes(AValue);
    gpEncodingAscii:
      Result := TEncoding.ASCII.GetBytes(AValue);
    gpEncodingWindows1252:
      begin
        E := TEncoding.GetEncoding(1252);
        try
          Result := E.GetBytes(AValue);
        finally
          E.Free;
        end;
      end;
    gpEncodingIso88591:
      begin
        E := TEncoding.GetEncoding(28591);
        try
          Result := E.GetBytes(AValue);
        finally
          E.Free;
        end;
      end;
  else
    Result := TEncoding.UTF8.GetBytes(AValue);
  end;
end;

end.

