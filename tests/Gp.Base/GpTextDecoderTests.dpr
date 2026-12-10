{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpTextDecoderTests;

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

uses
  System.SysUtils,
  Gp.Base in '..\..\src\Gp.Base\Gp.Base.pas',
  Gp.Utf8 in '..\..\src\Gp.Base\Gp.Utf8.pas',
  Gp.Utf16 in '..\..\src\Gp.Base\Gp.Utf16.pas',
  Gp.TextEncoding in '..\..\src\Gp.Base\Gp.TextEncoding.pas';

procedure Check(Condition: Boolean; const Name: string);
begin
  if not Condition then
  begin
    Writeln('FAIL ', Name);
    Halt(1);
  end;
end;

function FeedOneByteAtATime(const AEncoding: TGpTextEncoding; const ABytes: TBytes; const AMode: TGpTextDecodeMode): UnicodeString;
var
  Decoder: TGpTextDecoder;
  I: Integer;
begin
  Decoder := TGpTextDecoder.Create(AEncoding, AMode);
  try
    Result := '';
    for I := 0 to High(ABytes) do
      Result := Result + Decoder.Feed(TBytes.Create(ABytes[I]));
    Result := Result + Decoder.Finish;
  finally
    Decoder.Free;
  end;
end;

function DecodeReplacement(const AEncoding: TGpTextEncoding; const ABytes: TBytes): UnicodeString;
var
  Value: UnicodeString;
begin
  Check(AEncoding.TryDecode(ABytes, Value, gpDecodeReplacement), 'replacement returns true');
  Result := Value;
end;

function DecodeStrict(const AEncoding: TGpTextEncoding; const ABytes: TBytes): Boolean;
var
  Value: UnicodeString;
begin
  Result := AEncoding.TryDecode(ABytes, Value, gpDecodeStrict);
end;

procedure TestUtf8;
var
  Bytes: TBytes;
  Expected: UnicodeString;
begin
  Bytes := TBytes.Create(
    $EF, $BB, $BF,
    $C3, $A9,
    $E2, $82, $AC,
    $F0, $9F, $98, $80,
    Ord('x')
  );
  Expected := Char($00E9) + Char($20AC) + Char($D83D) + Char($DE00) + 'x';
  Check(FeedOneByteAtATime(TGpTextEncoding.Utf8, Bytes, gpDecodeStrict) = Expected, 'utf8 split multibyte + bom');
  Check(FeedOneByteAtATime(TGpTextEncoding.Utf8, TBytes.Create($C3, Ord('a')), gpDecodeReplacement) = Char($FFFD) + 'a', 'utf8 replacement invalid continuation');
  Check(FeedOneByteAtATime(TGpTextEncoding.Utf8, TBytes.Create($C3), gpDecodeReplacement) = Char($FFFD), 'utf8 replacement truncated');
  Check(FeedOneByteAtATime(TGpTextEncoding.Utf8, TBytes.Create($E2, $82, Ord('a')), gpDecodeReplacement) = Char($FFFD) + 'a', 'utf8 replacement truncated reprocess');
  Check(not DecodeStrict(TGpTextEncoding.Utf8, TBytes.Create($C3)), 'utf8 strict truncated');
  Check(DecodeReplacement(TGpTextEncoding.Utf8, TBytes.Create($C3)) = Char($FFFD), 'utf8 one-shot replacement');
end;

procedure TestUtf16;
var
  BigEndianBytes: TBytes;
  LittleEndianBytes: TBytes;
  Source: UnicodeString;
begin
  Source := 'A' + Char($D83D) + Char($DE00) + 'B';
  LittleEndianBytes := TEncoding.Unicode.GetBytes(Source);
  BigEndianBytes := TEncoding.BigEndianUnicode.GetBytes(Source);
  Check(FeedOneByteAtATime(TGpTextEncoding.Utf16LE, LittleEndianBytes, gpDecodeStrict) = Source, 'utf16le split surrogate + odd chunks');
  Check(FeedOneByteAtATime(TGpTextEncoding.Utf16BE, BigEndianBytes, gpDecodeStrict) = Source, 'utf16be split surrogate + odd chunks');

  Check(FeedOneByteAtATime(TGpTextEncoding.Utf16LE, TBytes.Create($FF, $FE, $61, $00), gpDecodeStrict) = 'a', 'utf16le split bom');
  Check(FeedOneByteAtATime(TGpTextEncoding.Utf16BE, TBytes.Create($FE, $FF, $00, $61), gpDecodeStrict) = 'a', 'utf16be split bom');

  Check(FeedOneByteAtATime(TGpTextEncoding.Utf16LE, TBytes.Create(Ord('a'), 0, Ord('b')), gpDecodeReplacement) = 'a' + Char($FFFD), 'utf16le replacement odd byte');
  Check(FeedOneByteAtATime(TGpTextEncoding.Utf16LE, TBytes.Create($3D, $D8), gpDecodeReplacement) = Char($FFFD), 'utf16le replacement high surrogate');
  Check(FeedOneByteAtATime(TGpTextEncoding.Utf16LE, TBytes.Create($00, $DC), gpDecodeReplacement) = Char($FFFD), 'utf16le replacement low surrogate');
  Check(not DecodeStrict(TGpTextEncoding.Utf16LE, TBytes.Create(Ord('a'))), 'utf16le strict odd byte');
  Check(not DecodeStrict(TGpTextEncoding.Utf16LE, TBytes.Create($3D, $D8)), 'utf16le strict high surrogate');
  Check(not DecodeStrict(TGpTextEncoding.Utf16LE, TBytes.Create($00, $DC)), 'utf16le strict low surrogate');
  Check(not DecodeStrict(TGpTextEncoding.Utf16LE, TBytes.Create($3D, $D8, $61, $00)), 'utf16le strict high + non-low');
end;

procedure TestStrictAndReplacement;
begin
  Check(DecodeReplacement(TGpTextEncoding.Windows1252, TBytes.Create($81)) = Char($FFFD), 'windows-1252 undefined replacement');
  Check(not DecodeStrict(TGpTextEncoding.Windows1252, TBytes.Create($81)), 'windows-1252 undefined strict');
  Check(DecodeReplacement(TGpTextEncoding.Windows1252, TBytes.Create($93)) = Char($201C), 'windows-1252 valid');
  Check(DecodeReplacement(TGpTextEncoding.Iso88591, TBytes.Create($93)) = Char($0093), 'iso-8859-1 control');
  Check(DecodeReplacement(TGpTextEncoding.Ascii, TBytes.Create($80)) = Char($FFFD), 'ascii replacement');
  Check(not DecodeStrict(TGpTextEncoding.Ascii, TBytes.Create($80)), 'ascii strict');
end;

procedure TestSingleByte;
var
  E: TGpTextEncoding;
  Value: UnicodeString;
begin
  Check(TGpTextEncoding.FromNameWhatwg('cp1250', E) and E.IsSingleByte, 'windows-1250 alias');
  Check(E.TryDecode(TBytes.Create($9C), Value) and (Value = Char($015B)), 'windows-1250 decode');

  Check(TGpTextEncoding.FromNameWhatwg('iso-8859-2', E), 'iso-8859-2 alias');
  Check(E.TryDecode(TBytes.Create($B1), Value) and (Value = Char($0105)), 'iso-8859-2 decode');

  Check(TGpTextEncoding.FromNameWhatwg('iso-8859-10', E), 'iso-8859-10');
  Check(E.TryDecode(TBytes.Create($A1), Value) and (Value = Char($0104)), 'iso-8859-10 decode');
  Check(E.Encode(Char($0104))[0] = $A1, 'iso-8859-10 encode');

  Check(TGpTextEncoding.FromNameWhatwg('iso-8859-14', E), 'iso-8859-14');
  Check(E.TryDecode(TBytes.Create($A1), Value) and (Value = Char($1E02)), 'iso-8859-14 decode');
  Check(E.Encode(Char($1E02))[0] = $A1, 'iso-8859-14 encode');

  Check(TGpTextEncoding.FromNameWhatwg('iso-8859-16', E), 'iso-8859-16');
  Check(E.TryDecode(TBytes.Create($A3), Value) and (Value = Char($0141)), 'iso-8859-16 decode');
  Check(E.Encode(Char($0141))[0] = $A3, 'iso-8859-16 encode');

  Check(TGpTextEncoding.FromNameWhatwg('x-user-defined', E), 'x-user-defined');
  Check(E.TryDecode(TBytes.Create($80, $FF), Value) and (Value = Char($F780) + Char($F7FF)), 'x-user-defined decode');
end;

procedure TestWhatwgLabels;
var
  E: TGpTextEncoding;
begin
  Check(TGpTextEncoding.FromNameWhatwg('  UTF8  ', E) and (E.Kind = gpEncodingUtf8), 'label trim + lowercase');
  Check(TGpTextEncoding.FromNameWhatwg('x-unicode20utf8', E) and (E.Kind = gpEncodingUtf8), 'utf8 alias');
  Check(TGpTextEncoding.FromNameWhatwg('latin1', E) and (E.Kind = gpEncodingWindows1252), 'latin1 whatwg');
  Check(TGpTextEncoding.FromNameWhatwg('iso-8859-1', E) and (E.Kind = gpEncodingWindows1252), 'iso-8859-1 whatwg');
  Check(TGpTextEncoding.FromNameWhatwg('ascii', E) and (E.Kind = gpEncodingWindows1252), 'ascii whatwg');
  Check(TGpTextEncoding.FromNameWhatwg('us-ascii', E) and (E.Kind = gpEncodingWindows1252), 'us-ascii whatwg');
  Check(TGpTextEncoding.FromNameWhatwg('x-mac-ukrainian', E) and (E.Kind = gpEncodingXMacCyrillic), 'x-mac-cyrillic alias');
  Check(TGpTextEncoding.FromNameWhatwg('dos-874', E) and (E.Kind = gpEncodingWindows874), 'windows-874 alias');
  Check(TGpTextEncoding.FromNameWhatwg('koi8_r', E) and (E.Kind = gpEncodingKoi8R), 'koi8-r alias');
  Check(TGpTextEncoding.FromNameWhatwg('gbk', E) and (E.Kind = gpEncodingGbk), 'GBK label');
  Check(TGpTextEncoding.FromNameWhatwg('gb18030', E) and (E.Kind = gpEncodingGb18030), 'gb18030 label');
  Check(TGpTextEncoding.FromNameWhatwg('big5-hkscs', E) and (E.Kind = gpEncodingBig5), 'Big5 alias');
  Check(TGpTextEncoding.FromNameWhatwg('iso-2022-jp', E) and (E.Kind = gpEncodingIso2022Jp), 'ISO-2022-JP label');
  Check(TGpTextEncoding.FromNameWhatwg('windows-31j', E) and (E.Kind = gpEncodingShiftJis), 'Shift_JIS alias');
  Check(TGpTextEncoding.FromNameWhatwg('euc-kr', E) and (E.Kind = gpEncodingEucKr), 'EUC-KR label');
  Check(TGpTextEncoding.FromNameWhatwg('iso-2022-kr', E) and (E.Kind = gpEncodingReplacement), 'replacement alias');
  Check(TGpTextEncoding.FromNameWhatwg('utf-16', E) and (E.Kind = gpEncodingUtf16LE), 'UTF-16LE alias');
  Check(TGpTextEncoding.FromNameWhatwg('unicodefffe', E) and (E.Kind = gpEncodingUtf16BE), 'UTF-16BE alias');
  Check(not TGpTextEncoding.FromNameWhatwg('x-unknown', E), 'unknown label');
end;

procedure TestReset;
var
  Decoder: TGpTextDecoder;
begin
  Decoder := TGpTextDecoder.Create(TGpTextEncoding.Utf8, gpDecodeStrict);
  try
    Decoder.Feed(TBytes.Create($C3));
    Decoder.Finish;
    Check(Decoder.HasError, 'has error');
    Decoder.Reset;
    Check(not Decoder.HasError, 'reset error');
    Check(Decoder.Feed(TBytes.Create(Ord('a'))) + Decoder.Finish = 'a', 'reset stream');
  finally
    Decoder.Free;
  end;
end;

begin
  ReportMemoryLeaksOnShutdown := True;
  TestUtf8;
  TestUtf16;
  TestStrictAndReplacement;
  TestSingleByte;
  TestWhatwgLabels;
  TestReset;
  Writeln('GpTextDecoderTests PASS');
end.
