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
  TGpEncodingKind = (
    gpEncodingUtf8,
    gpEncodingUtf16LE,
    gpEncodingUtf16BE,
    gpEncodingAscii,
    gpEncodingWindows1252,
    gpEncodingIso88591,
    gpEncodingIbm866,
    gpEncodingIso88592,
    gpEncodingIso88593,
    gpEncodingIso88594,
    gpEncodingIso88595,
    gpEncodingIso88596,
    gpEncodingIso88597,
    gpEncodingIso88598,
    gpEncodingIso88598I,
    gpEncodingIso885910,
    gpEncodingIso885913,
    gpEncodingIso885914,
    gpEncodingIso885915,
    gpEncodingIso885916,
    gpEncodingKoi8R,
    gpEncodingKoi8U,
    gpEncodingMacintosh,
    gpEncodingWindows874,
    gpEncodingWindows1250,
    gpEncodingWindows1251,
    gpEncodingWindows1253,
    gpEncodingWindows1254,
    gpEncodingWindows1255,
    gpEncodingWindows1256,
    gpEncodingWindows1257,
    gpEncodingWindows1258,
    gpEncodingXMacCyrillic,
    gpEncodingGbk,
    gpEncodingGb18030,
    gpEncodingBig5,
    gpEncodingEucJp,
    gpEncodingIso2022Jp,
    gpEncodingShiftJis,
    gpEncodingEucKr,
    gpEncodingReplacement,
    gpEncodingXUserDefined
  );

  TGpTextDecodeMode = (gpDecodeStrict, gpDecodeReplacement);

  TGpWhatwgEncodingLabel = record
    LabelName: string;
    EncodingName: string;
    Kind: TGpEncodingKind;
  end;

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
    class function FromNameWhatwg(const AName: string; out AEncoding: TGpTextEncoding): Boolean; static;
    class function DetectBom(const ABytes: TBytes; out AEncoding: TGpTextEncoding; out ABomLength: Integer): Boolean; static;
    function Kind: TGpEncodingKind; inline;
    function EncodingName: string; inline;
    function IsSingleByte: Boolean;
    function TryDecode(const ABytes: TBytes; out AValue: UnicodeString): Boolean; overload;
    function TryDecode(const ABytes: TBytes; out AValue: UnicodeString; const AMode: TGpTextDecodeMode): Boolean; overload;
    function Encode(const AValue: UnicodeString): TBytes;
  end;

  TGpTextDecoder = class
  strict private
    FEncoding: TGpTextEncoding;
    FMode: TGpTextDecodeMode;
    FPending: TBytes;
    FHasError: Boolean;
    FAtStart: Boolean;
    FUtf8Needed: Integer;
    FUtf8Seen: Integer;
    FUtf8Lower: Byte;
    FUtf8Upper: Byte;
    FUtf16HighPending: Boolean;
    FUtf16High: Word;
    procedure ResetState;
    function FeedUtf8(const AChunk: TBytes): UnicodeString;
    function FeedUtf16(const AChunk: TBytes; const ABigEndian: Boolean): UnicodeString;
    function FeedSingleByte(const AChunk: TBytes): UnicodeString;
    function FinishUtf8: UnicodeString;
    function FinishUtf16: UnicodeString;
    procedure EmitReplacement(var AOut: UnicodeString); inline;
    procedure EmitText(var AOut: UnicodeString; const AText: UnicodeString); inline;
    procedure EmitUtf16Unit(var AOut: UnicodeString; const AUnit: Word);
    procedure Fail; inline;
  public
    constructor Create(const AEncoding: TGpTextEncoding; const AMode: TGpTextDecodeMode = gpDecodeStrict);
    function Feed(const AChunk: TBytes): UnicodeString;
    function Finish: UnicodeString;
    procedure Reset;
    property Encoding: TGpTextEncoding read FEncoding;
    property Mode: TGpTextDecodeMode read FMode;
    property HasError: Boolean read FHasError;
  end;

implementation

function RemoveLeadingBom(const S: UnicodeString): UnicodeString;
begin
  if (Length(S) > 0) and (S[1] = #$FEFF) then
    Result := Copy(S, 2, MaxInt)
  else
    Result := S;
end;

const
{$I Gp.TextEncoding.SingleByte.inc}

{$I Gp.TextEncoding.WhatwgLabels.inc}

function SingleByteCodePage(const AKind: TGpEncodingKind; out ACodePage: Integer): Boolean;
begin
  Result := True;
  case AKind of
    gpEncodingAscii:
      ACodePage := 20127;
    gpEncodingWindows1252:
      ACodePage := 1252;
    gpEncodingIso88591:
      ACodePage := 28591;
    gpEncodingIbm866:
      ACodePage := 866;
    gpEncodingIso88592:
      ACodePage := 28592;
    gpEncodingIso88593:
      ACodePage := 28593;
    gpEncodingIso88594:
      ACodePage := 28594;
    gpEncodingIso88595:
      ACodePage := 28595;
    gpEncodingIso88596:
      ACodePage := 28596;
    gpEncodingIso88597:
      ACodePage := 28597;
    gpEncodingIso88598,
    gpEncodingIso88598I:
      ACodePage := 28598;
    gpEncodingIso885913:
      ACodePage := 28603;
    gpEncodingIso885915:
      ACodePage := 28605;
    gpEncodingKoi8R:
      ACodePage := 20866;
    gpEncodingKoi8U:
      ACodePage := 21866;
    gpEncodingMacintosh:
      ACodePage := 10000;
    gpEncodingWindows874:
      ACodePage := 874;
    gpEncodingWindows1250:
      ACodePage := 1250;
    gpEncodingWindows1251:
      ACodePage := 1251;
    gpEncodingWindows1253:
      ACodePage := 1253;
    gpEncodingWindows1254:
      ACodePage := 1254;
    gpEncodingWindows1255:
      ACodePage := 1255;
    gpEncodingWindows1256:
      ACodePage := 1256;
    gpEncodingWindows1257:
      ACodePage := 1257;
    gpEncodingWindows1258:
      ACodePage := 1258;
    gpEncodingXMacCyrillic:
      ACodePage := 10007;
  else
    ACodePage := 0;
    Result := False;
  end;
end;

function IsCustomSingleByte(const AKind: TGpEncodingKind): Boolean;
begin
  Result :=
    (AKind = gpEncodingIso885910) or
    (AKind = gpEncodingIso885914) or
    (AKind = gpEncodingIso885916) or
    (AKind = gpEncodingXUserDefined);
end;

function IsSingleByteKind(const AKind: TGpEncodingKind): Boolean;
var
  CodePage: Integer;
begin
  Result := SingleByteCodePage(AKind, CodePage) or IsCustomSingleByte(AKind);
end;

function SingleByteExplicitlyInvalid(const AKind: TGpEncodingKind; const AByte: Byte): Boolean;
begin
  Result :=
    (AKind = gpEncodingWindows1252) and
    ((AByte = $81) or (AByte = $8D) or (AByte = $8F) or (AByte = $90) or (AByte = $9D));
end;

function SingleByteByteToChar(const AKind: TGpEncodingKind; const AByte: Byte; out AChar: Char): Boolean;
var
  CodePage: Integer;
  E: TEncoding;
  One: TBytes;
begin
  AChar := #0;
  if AByte < $80 then
  begin
    AChar := Char(AByte);
    Exit(True);
  end;

  if SingleByteExplicitlyInvalid(AKind, AByte) then
    Exit(False);

  if AKind = gpEncodingXUserDefined then
  begin
    AChar := Char(Word($F780 + AByte - $80));
    Exit(True);
  end;

  if AKind = gpEncodingIso885910 then
  begin
    AChar := Char(CGpIso8859_10High[AByte - $80]);
    Exit(True);
  end;
  if AKind = gpEncodingIso885914 then
  begin
    AChar := Char(CGpIso8859_14High[AByte - $80]);
    Exit(True);
  end;
  if AKind = gpEncodingIso885916 then
  begin
    AChar := Char(CGpIso8859_16High[AByte - $80]);
    Exit(True);
  end;

  if AKind = gpEncodingAscii then
    Exit(False);
  if not SingleByteCodePage(AKind, CodePage) then
    Exit(False);

  Result := False;
  One := TBytes.Create(AByte);
  try
    E := TEncoding.GetEncoding(CodePage);
    try
      if E.IsBufferValid(One) then
      begin
        AChar := E.GetString(One)[1];
        Result := True;
      end;
    finally
      E.Free;
    end;
  except
    on EEncodingError do
    begin
      AChar := #0;
      Result := False;
    end;
  end;
end;

function DecodeSingleByte(const AKind: TGpEncodingKind; const ABytes: TBytes; const AReplacement: Boolean; out AValue: UnicodeString): Boolean;
var
  B: Byte;
  C: Char;
begin
  AValue := '';
  Result := True;

  for B in ABytes do
  begin
    if SingleByteByteToChar(AKind, B, C) then
      AValue := AValue + C
    else if AReplacement then
      AValue := AValue + #$FFFD
    else
    begin
      AValue := '';
      Exit(False);
    end;
  end;
end;

function EncodeSingleByte(const AKind: TGpEncodingKind; const AValue: UnicodeString): TBytes;
var
  B: Byte;
  C: Char;
  CP: Integer;
  CodePage: Integer;
  E: TEncoding;
  Found: Boolean;
  ProbeC: Char;
  W: Word;
begin
  Result := nil;

  if AKind = gpEncodingXUserDefined then
  begin
    for C in AValue do
    begin
      W := Word(C);
      if W < $80 then
      begin
        SetLength(Result, Length(Result) + 1);
        Result[High(Result)] := Byte(W);
      end
      else if (W >= $F780) and (W <= $F7FF) then
      begin
        SetLength(Result, Length(Result) + 1);
        Result[High(Result)] := Byte(W - $F780 + $80);
      end
      else
      begin
        SetLength(Result, Length(Result) + 1);
        Result[High(Result)] := Ord('?');
      end;
    end;
    Exit;
  end;

  if (AKind = gpEncodingIso885910) or (AKind = gpEncodingIso885914) or (AKind = gpEncodingIso885916) then
  begin
    for C in AValue do
    begin
      W := Word(C);
      if W < $80 then
      begin
        SetLength(Result, Length(Result) + 1);
        Result[High(Result)] := Byte(W);
      end
      else
      begin
        Found := False;
        for CP := $80 to $FF do
        begin
          B := CP;
          if SingleByteByteToChar(AKind, B, ProbeC) then
          begin
            if Word(ProbeC) = W then
            begin
              SetLength(Result, Length(Result) + 1);
              Result[High(Result)] := B;
              Found := True;
              Break;
            end;
          end;
        end;
        if not Found then
        begin
          SetLength(Result, Length(Result) + 1);
          Result[High(Result)] := Ord('?');
        end;
      end;
    end;
    Exit;
  end;

  if not SingleByteCodePage(AKind, CodePage) then
    Exit;

  E := TEncoding.GetEncoding(CodePage);
  try
    Result := E.GetBytes(AValue);
  finally
    E.Free;
  end;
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
  else if FromNameWhatwg(AName, AEncoding) then
    Result := True
  else
  begin
    AEncoding := Utf8;
    Result := False;
  end;
end;

class function TGpTextEncoding.FromNameWhatwg(const AName: string; out AEncoding: TGpTextEncoding): Boolean;
var
  L: TGpWhatwgEncodingLabel;
  N: string;
begin
  Result := False;
  AEncoding := Utf8;
  N := Trim(LowerCase(AName));
  for L in CGpWhatwgEncodingLabels do
    if L.LabelName = N then
    begin
      AEncoding.FKind := L.Kind;
      Exit(True);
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

function TGpTextEncoding.IsSingleByte: Boolean;
begin
  Result := IsSingleByteKind(FKind);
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
    gpEncodingIbm866:
      Result := 'IBM866';
    gpEncodingIso88592:
      Result := 'ISO-8859-2';
    gpEncodingIso88593:
      Result := 'ISO-8859-3';
    gpEncodingIso88594:
      Result := 'ISO-8859-4';
    gpEncodingIso88595:
      Result := 'ISO-8859-5';
    gpEncodingIso88596:
      Result := 'ISO-8859-6';
    gpEncodingIso88597:
      Result := 'ISO-8859-7';
    gpEncodingIso88598:
      Result := 'ISO-8859-8';
    gpEncodingIso88598I:
      Result := 'ISO-8859-8-I';
    gpEncodingIso885910:
      Result := 'ISO-8859-10';
    gpEncodingIso885913:
      Result := 'ISO-8859-13';
    gpEncodingIso885914:
      Result := 'ISO-8859-14';
    gpEncodingIso885915:
      Result := 'ISO-8859-15';
    gpEncodingIso885916:
      Result := 'ISO-8859-16';
    gpEncodingKoi8R:
      Result := 'KOI8-R';
    gpEncodingKoi8U:
      Result := 'KOI8-U';
    gpEncodingMacintosh:
      Result := 'macintosh';
    gpEncodingWindows874:
      Result := 'windows-874';
    gpEncodingWindows1250:
      Result := 'windows-1250';
    gpEncodingWindows1251:
      Result := 'windows-1251';
    gpEncodingWindows1253:
      Result := 'windows-1253';
    gpEncodingWindows1254:
      Result := 'windows-1254';
    gpEncodingWindows1255:
      Result := 'windows-1255';
    gpEncodingWindows1256:
      Result := 'windows-1256';
    gpEncodingWindows1257:
      Result := 'windows-1257';
    gpEncodingWindows1258:
      Result := 'windows-1258';
    gpEncodingXMacCyrillic:
      Result := 'x-mac-cyrillic';
    gpEncodingGbk:
      Result := 'GBK';
    gpEncodingGb18030:
      Result := 'gb18030';
    gpEncodingBig5:
      Result := 'Big5';
    gpEncodingEucJp:
      Result := 'EUC-JP';
    gpEncodingIso2022Jp:
      Result := 'ISO-2022-JP';
    gpEncodingShiftJis:
      Result := 'Shift_JIS';
    gpEncodingEucKr:
      Result := 'EUC-KR';
    gpEncodingReplacement:
      Result := 'replacement';
    gpEncodingXUserDefined:
      Result := 'x-user-defined';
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
    gpEncodingAscii,
    gpEncodingWindows1252,
    gpEncodingIso88591:
      Result := DecodeSingleByte(FKind, Trimmed, False, AValue);
  else
    if IsSingleByteKind(FKind) then
      Result := DecodeSingleByte(FKind, Trimmed, False, AValue);
  end;
end;

function TGpTextEncoding.TryDecode(const ABytes: TBytes; out AValue: UnicodeString; const AMode: TGpTextDecodeMode): Boolean;
var
  Bom: TGpTextEncoding;
  BomLen: Integer;
  Decoder: TGpTextDecoder;
  InputBytes: TBytes;
begin
  if AMode = gpDecodeStrict then
    Exit(TryDecode(ABytes, AValue));

  AValue := '';
  InputBytes := ABytes;
  if DetectBom(ABytes, Bom, BomLen) then
  begin
    if Bom.Kind <> FKind then
      Exit(Bom.TryDecode(Copy(ABytes, BomLen, MaxInt), AValue, AMode));
    InputBytes := Copy(ABytes, BomLen, MaxInt);
  end;

  if not IsSingleByteKind(FKind) and
     (FKind <> gpEncodingUtf8) and
     (FKind <> gpEncodingUtf16LE) and
     (FKind <> gpEncodingUtf16BE) then
    Exit(False);

  Decoder := TGpTextDecoder.Create(Self, AMode);
  try
    AValue := Decoder.Feed(InputBytes) + Decoder.Finish;
    Result := True;
  finally
    Decoder.Free;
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
    if IsSingleByteKind(FKind) then
      Result := EncodeSingleByte(FKind, AValue)
    else
      Result := nil;
  end;
end;

constructor TGpTextDecoder.Create(const AEncoding: TGpTextEncoding; const AMode: TGpTextDecodeMode);
begin
  inherited Create;
  FEncoding := AEncoding;
  FMode := AMode;
  ResetState;
end;

procedure TGpTextDecoder.ResetState;
begin
  FPending := nil;
  FAtStart := True;
  FUtf8Needed := 0;
  FUtf8Seen := 0;
  FUtf8Lower := $80;
  FUtf8Upper := $BF;
  FUtf16HighPending := False;
  FUtf16High := 0;
end;

procedure TGpTextDecoder.Reset;
begin
  ResetState;
  FHasError := False;
end;

procedure TGpTextDecoder.Fail;
begin
  FHasError := True;
end;

procedure TGpTextDecoder.EmitText(var AOut: UnicodeString; const AText: UnicodeString);
begin
  AOut := AOut + AText;
end;

procedure TGpTextDecoder.EmitReplacement(var AOut: UnicodeString);
begin
  if FMode = gpDecodeReplacement then
    EmitText(AOut, #$FFFD)
  else
    Fail;
end;

procedure TGpTextDecoder.EmitUtf16Unit(var AOut: UnicodeString; const AUnit: Word);
begin
  if FUtf16HighPending then
  begin
    if (AUnit >= $DC00) and (AUnit <= $DFFF) then
    begin
      EmitText(AOut, Char(FUtf16High) + Char(AUnit));
      FUtf16HighPending := False;
    end
    else
    begin
      EmitReplacement(AOut);
      FUtf16HighPending := False;
      EmitUtf16Unit(AOut, AUnit);
    end;
  end
  else if (AUnit >= $D800) and (AUnit <= $DBFF) then
  begin
    FUtf16HighPending := True;
    FUtf16High := AUnit;
  end
  else if (AUnit >= $DC00) and (AUnit <= $DFFF) then
    EmitReplacement(AOut)
  else
    EmitText(AOut, Char(AUnit));
end;

function TGpTextDecoder.FeedUtf8(const AChunk: TBytes): UnicodeString;
var
  B: Byte;
  SeqText: UnicodeString;
begin
  Result := '';
  for B in AChunk do
  begin
    if FUtf8Needed = 0 then
    begin
      if B < $80 then
        EmitText(Result, Char(B))
      else
      begin
        SetLength(FPending, 1);
        FPending[0] := B;
        FUtf8Seen := 0;
        FUtf8Lower := $80;
        FUtf8Upper := $BF;
        if (B >= $C2) and (B <= $DF) then
          FUtf8Needed := 1
        else if B = $E0 then
        begin
          FUtf8Needed := 2;
          FUtf8Lower := $A0;
        end
        else if (B >= $E1) and (B <= $EC) then
          FUtf8Needed := 2
        else if B = $ED then
        begin
          FUtf8Needed := 2;
          FUtf8Upper := $9F;
        end
        else if (B >= $EE) and (B <= $EF) then
          FUtf8Needed := 2
        else if B = $F0 then
        begin
          FUtf8Needed := 3;
          FUtf8Lower := $90;
        end
        else if (B >= $F1) and (B <= $F3) then
          FUtf8Needed := 3
        else if B = $F4 then
        begin
          FUtf8Needed := 3;
          FUtf8Upper := $8F;
        end
        else
        begin
          FPending := nil;
          EmitReplacement(Result);
        end;
      end;
    end
    else if (B < FUtf8Lower) or (B > FUtf8Upper) then
    begin
      FUtf8Needed := 0;
      FUtf8Seen := 0;
      FPending := nil;
      EmitReplacement(Result);
      Result := Result + FeedUtf8(TBytes.Create(B));
    end
    else
    begin
      SetLength(FPending, Length(FPending) + 1);
      FPending[High(FPending)] := B;
      Inc(FUtf8Seen);
      FUtf8Lower := $80;
      FUtf8Upper := $BF;
      if FUtf8Seen = FUtf8Needed then
      begin
        if TGpUtf8.TryDecode(FPending, SeqText) then
          EmitText(Result, SeqText)
        else
          EmitReplacement(Result);
        FUtf8Needed := 0;
        FUtf8Seen := 0;
        FPending := nil;
      end;
    end;
  end;
end;

function TGpTextDecoder.FeedUtf16(const AChunk: TBytes; const ABigEndian: Boolean): UnicodeString;
var
  B: Byte;
  U: Word;
begin
  Result := '';

  for B in AChunk do
  begin
    SetLength(FPending, Length(FPending) + 1);
    FPending[High(FPending)] := B;
  end;

  while Length(FPending) >= 2 do
  begin
    if ABigEndian then
      U := Word((Word(FPending[0]) shl 8) or Word(FPending[1]))
    else
      U := Word(Word(FPending[0]) or (Word(FPending[1]) shl 8));
    FPending := Copy(FPending, 2, MaxInt);
    EmitUtf16Unit(Result, U);
  end;
end;

function TGpTextDecoder.FeedSingleByte(const AChunk: TBytes): UnicodeString;
begin
  Result := '';
  if not DecodeSingleByte(FEncoding.Kind, AChunk, FMode = gpDecodeReplacement, Result) then
    Fail;
end;

function TGpTextDecoder.Feed(const AChunk: TBytes): UnicodeString;
begin
  if Length(AChunk) = 0 then
    Exit('');

  case FEncoding.Kind of
    gpEncodingUtf8:
      Result := FeedUtf8(AChunk);
    gpEncodingUtf16LE:
      Result := FeedUtf16(AChunk, False);
    gpEncodingUtf16BE:
      Result := FeedUtf16(AChunk, True);
  else
    if IsSingleByteKind(FEncoding.Kind) then
      Result := FeedSingleByte(AChunk)
    else
    begin
      Result := '';
      Fail;
    end;
  end;

  if FAtStart and (Result <> '') then
  begin
    if Result[1] = #$FEFF then
      Result := Copy(Result, 2, MaxInt);
    FAtStart := False;
  end;
end;

function TGpTextDecoder.FinishUtf8: UnicodeString;
begin
  Result := '';
  if FUtf8Needed <> 0 then
  begin
    FUtf8Needed := 0;
    FUtf8Seen := 0;
    FPending := nil;
    EmitReplacement(Result);
  end;
end;

function TGpTextDecoder.FinishUtf16: UnicodeString;
begin
  Result := '';
  if Length(FPending) > 0 then
  begin
    FPending := nil;
    EmitReplacement(Result);
  end;
  if FUtf16HighPending then
  begin
    FUtf16HighPending := False;
    EmitReplacement(Result);
  end;
end;

function TGpTextDecoder.Finish: UnicodeString;
begin
  case FEncoding.Kind of
    gpEncodingUtf8:
      Result := FinishUtf8;
    gpEncodingUtf16LE,
    gpEncodingUtf16BE:
      Result := FinishUtf16;
  else
    Result := '';
  end;

  if FAtStart and (Result <> '') then
  begin
    if Result[1] = #$FEFF then
      Result := Copy(Result, 2, MaxInt);
    FAtStart := False;
  end;
end;

end.

