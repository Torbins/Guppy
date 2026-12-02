{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpTextEncodingTests;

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

var
  S, Decoded: UnicodeString;
  Enc: TGpTextEncoding;
  Bytes: TBytes;
  Cp: Cardinal;
  Read: NativeInt;
  BomLen: Integer;
  U8: UTF8String;
  Raw: RawByteString;

begin
  ReportMemoryLeaksOnShutdown := True;
  Check(TGpUtf8.IsValid('abc'), 'utf8 ascii');
  Check(TGpUtf8.IsValid(TBytes.Create($C3, $A9)), 'utf8 2-byte');
  Check(TGpUtf8.IsValid(TBytes.Create($E2, $82, $AC)), 'utf8 3-byte');
  Check(TGpUtf8.IsValid(TBytes.Create($F0, $9F, $98, $80)), 'utf8 4-byte');
  Check(TGpUtf8.IsValid(TBytes.Create($EF, $BB, $BF)), 'utf8 bom bytes');

  Check(not TGpUtf8.IsValid(TBytes.Create($C0, $AF)), 'reject overlong 2');
  Check(not TGpUtf8.IsValid(TBytes.Create($C1, $BF)), 'reject C1');
  Check(not TGpUtf8.IsValid(TBytes.Create($E0, $80, $AF)), 'reject overlong 3');
  Check(not TGpUtf8.IsValid(TBytes.Create($ED, $A0, $80)), 'reject surrogate utf8');
  Check(not TGpUtf8.IsValid(TBytes.Create($F4, $90, $80, $80)), 'reject > U+10FFFF');
  Check(not TGpUtf8.IsValid(TBytes.Create($F0, $80, $80, $80)), 'reject overlong 4');
  Check(not TGpUtf8.IsValid(TBytes.Create($C3)), 'reject truncated 2');
  Check(not TGpUtf8.IsValid(TBytes.Create($E2, $82)), 'reject truncated 3');
  Check(not TGpUtf8.IsValid(TBytes.Create($F0, $9F, $98)), 'reject truncated 4');
  Check(not TGpUtf8.IsValid(TBytes.Create($C3, Ord('A'))), 'reject bad continuation');

  Check(TGpUtf8.TryDecode(TBytes.Create($C3, $A9), Decoded), 'TryDecode utf8');
  Check(((Length(Decoded) = 1) and (Word(Decoded[1]) = $00E9)), 'TryDecode utf8 value');
  Check(not TGpUtf8.TryDecode(TBytes.Create($C3), Decoded), 'TryDecode rejects invalid');

  U8 := TGpUtf8.Encode(UnicodeString(#$00E9));
  Check(TGpUtf8.IsValid(U8), 'Encode valid');
  Check(TGpUtf8.TryDecode(U8, Decoded) and (((Length(Decoded) = 1) and (Word(Decoded[1]) = $00E9))), 'Encode roundtrip');
  Raw := RawByteString(U8);
  Check(TGpUtf8.TryDecode(Raw, Decoded) and (((Length(Decoded) = 1) and (Word(Decoded[1]) = $00E9))), 'RawByteString utf8');

  Check(TGpUtf16.IsValid('abc'), 'utf16 valid ascii');
  Check(TGpUtf16.IsValid('a' + #$D83D#$DE00 + 'b'), 'utf16 valid surrogate pair');
  Check(not TGpUtf16.IsValid(#$D83D), 'reject lone high surrogate');
  Check(not TGpUtf16.IsValid(#$DE00), 'reject lone low surrogate');
  Check(not TGpUtf16.IsValid(#$D83D + 'a'), 'reject high + nonlow');
  Check(TGpUtf16.IsHighSurrogate(#$D83D), 'IsHighSurrogate');
  Check(TGpUtf16.IsLowSurrogate(#$DE00), 'IsLowSurrogate');
  Check(TGpUtf16.IsSurrogate(#$D83D), 'IsSurrogate');

  Check(TGpUtf16.FromCodePoint($1F600, S), 'FromCodePoint');
  Check(Length(S) = 2, 'surrogate pair length');
  Check(TGpUtf16.IsValid(S), 'surrogate pair valid');
  Check(TGpUtf16.TryReadCodePoint(S, 1, Cp, Read), 'TryReadCodePoint');
  Check(Cp = $1F600, 'codepoint value');
  Check(Read = 2, 'codepoint read count');
  Check(TGpUtf16.CodePointCount(S) = 1, 'CodePointCount');
  Check(TGpUtf16.FromCodePoint($0041, S) and (S = 'A'), 'BMP codepoint');
  Check(not TGpUtf16.FromCodePoint($D800, S), 'reject surrogate codepoint');
  Check(not TGpUtf16.FromCodePoint($110000, S), 'reject > U+10FFFF');

  Check(TGpTextEncoding.FromName('utf-8', Enc), 'FromName utf-8');
  Check(Enc.Kind = gpEncodingUtf8, 'kind utf8');
  Check(Enc.EncodingName = 'utf-8', 'EncodingName utf8');
  Check(TGpTextEncoding.FromName('Windows-1252', Enc) and (Enc.Kind = gpEncodingWindows1252), 'FromName windows-1252');
  Check(TGpTextEncoding.FromName('latin1', Enc) and (Enc.Kind = gpEncodingIso88591), 'FromName latin1');
  Check(not TGpTextEncoding.FromName('x-unknown', Enc), 'FromName unknown');

  Enc := TGpTextEncoding.Utf8;
  Check(Enc.TryDecode(TBytes.Create($C3, $A9), Decoded) and (((Length(Decoded) = 1) and (Word(Decoded[1]) = $00E9))), 'TGpTextEncoding utf8');
  Check(Enc.TryDecode(TBytes.Create($EF, $BB, $BF, $C3, $A9), Decoded) and (((Length(Decoded) = 1) and (Word(Decoded[1]) = $00E9))), 'strip utf8 bom');

  Enc := TGpTextEncoding.Utf16LE;
  Check(Enc.TryDecode(TBytes.Create($68, $00, $69, $00), Decoded) and (Decoded = 'hi'), 'utf16le');
  Check(Enc.TryDecode(TBytes.Create($FF, $FE, $68, $00, $69, $00), Decoded) and (Decoded = 'hi'), 'utf16le bom');
  Check(not Enc.TryDecode(TBytes.Create($68, $00, $69), Decoded), 'utf16le odd length');

  Enc := TGpTextEncoding.Utf16BE;
  Check(Enc.TryDecode(TBytes.Create($00, $68, $00, $69), Decoded) and (Decoded = 'hi'), 'utf16be');
  Check(Enc.TryDecode(TBytes.Create($FE, $FF, $00, $68, $00, $69), Decoded) and (Decoded = 'hi'), 'utf16be bom');

  Enc := TGpTextEncoding.Ascii;
  Check(Enc.TryDecode(TBytes.Create(Ord('a'), Ord('b')), Decoded) and (Decoded = 'ab'), 'ascii');
  Check(not Enc.TryDecode(TBytes.Create($C3, $A9), Decoded), 'ascii rejects high bytes');

  Enc := TGpTextEncoding.Iso88591;
  Check(Enc.TryDecode(TBytes.Create($E9), Decoded) and (((Length(Decoded) = 1) and (Word(Decoded[1]) = $00E9))), 'iso-8859-1');

  Enc := TGpTextEncoding.Windows1252;
  Check(Enc.TryDecode(TBytes.Create($93, Ord('a'), $94), Decoded), 'windows-1252 decode');
  Check((Length(Decoded) = 3) and (Decoded[1] = #$201C) and (Decoded[3] = #$201D), 'windows-1252 smart quotes');

  Check(TGpTextEncoding.DetectBom(TBytes.Create($EF, $BB, $BF, $C3, $A9), Enc, BomLen), 'detect utf8 bom');
  Check((Enc.Kind = gpEncodingUtf8) and (BomLen = 3), 'utf8 bom len');
  Check(TGpTextEncoding.DetectBom(TBytes.Create($FF, $FE, $68, $00), Enc, BomLen), 'detect utf16le bom');
  Check((Enc.Kind = gpEncodingUtf16LE) and (BomLen = 2), 'utf16le bom len');
  Check(TGpTextEncoding.DetectBom(TBytes.Create($FE, $FF, $00, $68), Enc, BomLen), 'detect utf16be bom');
  Check((Enc.Kind = gpEncodingUtf16BE) and (BomLen = 2), 'utf16be bom len');
  Check(not TGpTextEncoding.DetectBom(TBytes.Create(Ord('a')), Enc, BomLen), 'no bom');

  Enc := TGpTextEncoding.Utf8;
  Bytes := Enc.Encode(UnicodeString(#$00E9));
  Check((Length(Bytes) = 2) and (Bytes[0] = $C3) and (Bytes[1] = $A9), 'Encode utf8 bytes');
  Enc := TGpTextEncoding.Utf16LE;
  Bytes := Enc.Encode('hi');
  Check((Length(Bytes) = 4) and (Bytes[0] = $68) and (Bytes[1] = $00) and (Bytes[2] = $69) and (Bytes[3] = $00), 'Encode utf16le bytes');

  Writeln('GpTextEncodingTests PASS');
end.
