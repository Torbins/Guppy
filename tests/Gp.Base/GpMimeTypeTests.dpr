{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

program GpMimeTypeTests;

{$APPTYPE CONSOLE}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

uses
  System.SysUtils,
  Gp.Base in '..\..\src\Gp.Base\Gp.Base.pas',
  Gp.MimeType in '..\..\src\Gp.Base\Gp.MimeType.pas';

procedure Check(Condition: Boolean; const Name: string);
begin
  if not Condition then
  begin
    Writeln('FAIL ', Name);
    Halt(1);
  end;
end;

procedure CheckStr(const Got, Want: string; const Name: string);
begin
  if Got <> Want then
  begin
    Writeln('FAIL ', Name, ' got "', Got, '" want "', Want, '"');
    Halt(1);
  end;
end;

var
  M: TGpMimeType;
  CT: TGpContentType;
  Opts: TGpMimeSniffOptions;
  B: TBytes;
  I: Integer;

  function BytesOf(const S: string): TBytes;
  begin
    Result := TEncoding.UTF8.GetBytes(S);
  end;

  function Mp4Bytes(const AMajor: string; ABoxSize: Integer;
    const ACompat: string): TBytes;
  var
    J: Integer;
  begin
    Result := TBytes.Create(0, 0, 0, 0, $66, $74, $79, $70, 0, 0, 0, 0,
      0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0);
    Result[3] := Byte(ABoxSize);
    for J := 1 to Length(AMajor) do
      Result[7 + J] := Byte(AMajor[J]);
    for J := 1 to Length(ACompat) do
      Result[15 + J] := Byte(ACompat[J]);
  end;

begin
  ReportMemoryLeaksOnShutdown := True;

  { ---------- TGpMimeType.TryParse / essence ---------- }
  Check(TGpMimeType.TryParse('text/html', M), 'parse text/html');
  Check(M.IsValid, 'text/html valid');
  CheckStr(M.Essence, 'text/html', 'text/html essence');
  CheckStr(M.AType, 'text', 'text/html type');
  CheckStr(M.SubType, 'html', 'text/html subtype');
  Check(Length(M.Params) = 0, 'text/html no params');

  Check(TGpMimeType.TryParse('TEXT/HTML', M), 'parse TEXT/HTML (lowercase)');
  CheckStr(M.Essence, 'text/html', 'TEXT/HTML essence lowercased');

  Check(TGpMimeType.TryParse('  application/json; charset=utf-8 ', M),
    'parse application/json; charset=utf-8');
  CheckStr(M.Essence, 'application/json', 'app/json essence');
  CheckStr(M.Charset, 'utf-8', 'app/json charset');
  Check(Length(M.Params) = 1, 'app/json one param');
  CheckStr(M.Params[0].Name, 'charset', 'app/json param name');
  CheckStr(M.Params[0].Value, 'utf-8', 'app/json param value');

  Check(TGpMimeType.TryParse('text/html; charset="shift_jis"; foo=bar', M),
    'parse text/html; charset="shift_jis"; foo=bar');
  CheckStr(M.Charset, 'shift_jis', 'quoted charset');
  Check(Length(M.Params) = 2, 'two params');
  CheckStr(M.Params[1].Name, 'foo', 'second param name');
  CheckStr(M.Params[1].Value, 'bar', 'second param value');

  Check(TGpMimeType.TryParse('image/png', M), 'parse image/png');
  Check(M.IsValid, 'image/png valid');

  { ---------- Parse failures ---------- }
  Check(not TGpMimeType.TryParse('', M), 'empty fails');
  Check(not TGpMimeType.TryParse('text', M), 'no slash fails');
  Check(not TGpMimeType.TryParse('/html', M), 'empty type fails');
  Check(not TGpMimeType.TryParse('text/', M), 'empty subtype fails');
  Check(not TGpMimeType.TryParse('text/ht ml', M), 'whitespace in subtype fails');

  { ---------- Parse raises ---------- }
  try
    TGpMimeType.Parse('not a mime type');
    Check(False, 'Parse raises on invalid');
  except
    on E: EGpMimeTypeError do
      { expected }
  end;

  { ---------- Serialize ---------- }
  Check(TGpMimeType.TryParse('text/html', M) and (M.Serialize = 'text/html'),
    'serialize text/html');
  Check(TGpMimeType.TryParse('text/html; charset=utf-8', M) and
    (M.Serialize = 'text/html;charset=utf-8'), 'serialize with charset');
  Check(TGpMimeType.TryParse('TEXT/HTML; Charset=UTF-8', M) and
    (M.Serialize = 'text/html;charset=UTF-8'), 'serialize round-trips case');

  { ---------- Param ---------- }
  Check(TGpMimeType.TryParse('a/b; c=d; e=f', M), 'two params parse');
  CheckStr(M.Param('c'), 'd', 'param c');
  CheckStr(M.Param('e'), 'f', 'param e');
  CheckStr(M.Param('missing'), '', 'missing param');
  CheckStr(M.Param('C'), 'd', 'param case-insensitive name');

  { ---------- TGpContentType ---------- }
  Check(TGpContentType.TryParse('text/html; charset=utf-8', CT), 'content type parse');
  Check(CT.IsValid, 'content type valid');
  CheckStr(CT.Charset, 'utf-8', 'content type charset');
  CheckStr(CT.Serialize, 'text/html;charset=utf-8', 'content type serialize');
  Check(not TGpContentType.TryParse('', CT), 'empty content type fails');

  { ---------- MIME type group predicates ---------- }
  Check(TGpMimeType.TryParse('text/html', M), 'text/html parse');
  Check(IsHtmlMime(M), 'text/html is html');
  Check(TGpMimeType.TryParse('application/xhtml+xml', M), 'xhtml+xml parse');
  Check(not IsHtmlMime(M), 'xhtml+xml not html');
  Check(IsXmlMimeType(M), 'xhtml+xml is xml');
  Check(TGpMimeType.TryParse('text/xml', M), 'text/xml parse');
  Check(IsXmlMimeType(M), 'text/xml is xml');
  Check(TGpMimeType.TryParse('application/xml', M), 'application/xml parse');
  Check(IsXmlMimeType(M), 'application/xml is xml');
  Check(not IsXmlMimeType(TGpMimeType.Parse('text/plain')), 'text/plain not xml');

  Check(TGpMimeType.TryParse('image/png', M), 'image/png parse');
  Check(IsImageMimeType(M), 'image/png is image');
  Check(not IsImageMimeType(TGpMimeType.Parse('text/plain')), 'text/plain not image');

  Check(TGpMimeType.TryParse('application/javascript', M), 'application/javascript parse');
  Check(IsJavaScriptMimeType(M), 'application/javascript is js');
  Check(TGpMimeType.TryParse('text/javascript1.5', M), 'text/javascript1.5 parse');
  Check(IsJavaScriptMimeType(M), 'text/javascript1.5 is js');
  Check(not IsJavaScriptMimeType(TGpMimeType.Parse('text/plain')), 'text/plain not js');

  Check(TGpMimeType.TryParse('application/json', M), 'application/json parse');
  Check(IsJsonMimeType(M), 'application/json is json');
  Check(TGpMimeType.TryParse('application/vnd.api+json', M), 'vendor+json parse');
  Check(IsJsonMimeType(M), 'vendor+json is json');
  Check(not IsJsonMimeType(TGpMimeType.Parse('text/plain')), 'text/plain not json');

  Check(TGpMimeType.TryParse('application/font-woff', M), 'font-woff parse');
  Check(IsFontMimeType(M), 'font-woff is font');
  Check(TGpMimeType.TryParse('font/woff2', M), 'font/woff2 parse');
  Check(IsFontMimeType(M), 'font/woff2 is font');
  Check(not IsFontMimeType(TGpMimeType.Parse('text/plain')), 'text/plain not font');

  { ---------- SniffImage ---------- }
  CheckStr(SniffImage(TBytes.Create(137, 80, 78, 71, 13, 10, 26, 10)), 'image/png',
    'sniff PNG');
  CheckStr(SniffImage(TBytes.Create(71, 73, 70, 56, 57, 97)), 'image/gif', 'sniff GIF89a');
  CheckStr(SniffImage(TBytes.Create(71, 73, 70, 56, 55, 97)), 'image/gif', 'sniff GIF87a');
  CheckStr(SniffImage(TBytes.Create(255, 216, 255)), 'image/jpeg', 'sniff JPEG');
  CheckStr(SniffImage(TBytes.Create(66, 77)), 'image/bmp', 'sniff BMP');
  CheckStr(SniffImage(TBytes.Create(0, 0, 1, 0)), 'image/x-icon', 'sniff ICO');
  CheckStr(SniffImage(TBytes.Create(82, 73, 70, 70, 0, 0, 0, 0, 87, 69, 66, 80, 86, 80)),
    'image/webp', 'sniff WEBP');
  CheckStr(SniffImage(TBytes.Create(1, 2, 3)), '', 'sniff unknown -> empty');
  CheckStr(SniffImage(TBytes.Create()), '', 'sniff empty -> empty');

  { ---------- SniffHtml (17.a: full §7.1 scriptable HTML patterns) ---------- }
  Check(SniffHtml(TBytes.Create(60, 33, 68, 79, 67, 84, 89, 80, 69, 32, 104, 116, 109, 108, 62)),
    'sniff HTML <!DOCTYPE html>');
  Check(SniffHtml(TBytes.Create(60, 33, 100, 111, 99, 116, 121, 112, 101, 32, 72, 84, 77, 76, 62)),
    'sniff HTML mixed case');
  Check(not SniffHtml(TBytes.Create(60, 104, 116, 109, 108)), 'sniff <html at EOF (no tag-terminating byte)');
  Check(SniffHtml(TEncoding.UTF8.GetBytes('<html>')), 'sniff <html>');
  Check(SniffHtml(TEncoding.UTF8.GetBytes('<HTML ')), 'sniff <HTML + space');
  Check(not SniffHtml(TEncoding.UTF8.GetBytes('<htmlx')), 'sniff <htmlx not HTML');
  Check(not SniffHtml(TBytes.Create(1, 2, 3)), 'sniff bytes not HTML');
  Check(SniffHtml(TEncoding.UTF8.GetBytes('<div>')), 'sniff <div>');
  Check(SniffHtml(TEncoding.UTF8.GetBytes('<p>')), 'sniff <p>');
  Check(SniffHtml(TEncoding.UTF8.GetBytes('<h1>')), 'sniff <h1>');
  Check(SniffHtml(TEncoding.UTF8.GetBytes('<script>')), 'sniff <script>');
  Check(SniffHtml(TEncoding.UTF8.GetBytes('<a href=x>')), 'sniff <a + space');
  Check(not SniffHtml(TEncoding.UTF8.GetBytes('<ax')), 'sniff <ax not HTML');
  Check(SniffHtml(TEncoding.UTF8.GetBytes('<!-->')), 'sniff <!-->');
  Check(not SniffHtml(TEncoding.UTF8.GetBytes('<!--x')), 'sniff <!--x not HTML');
  Check(SniffHtml(TEncoding.UTF8.GetBytes('  <title>')), 'sniff HTML after leading whitespace');
  Check(not SniffHtml(TEncoding.UTF8.GetBytes('<!doctype htmlx')), 'sniff <!doctype htmlx not HTML');
  { §7.1 patterns ignore only whitespace bytes, not a BOM (Gp.Loader strips
    a UTF-8 BOM before sniffing; see GpLoaderTests). }
  Check(not SniffHtml(TBytes.Create($EF, $BB, $BF, 60, 33, 68, 79, 67, 84, 89, 80, 69, 32, 104, 116, 109, 108, 62)),
    'sniff BOM + DOCTYPE not HTML');
  Check(not SniffHtml(TBytes.Create($EF, $BB, $BF, 60, 104, 116, 109, 108)), 'sniff BOM <html> not HTML');

  { ---------- SniffResponse ---------- }
  CheckStr(SniffResponse('text/html', TBytes.Create(60, 33, 68)), 'text/html',
    'response uses supplied text/html');
  CheckStr(SniffResponse('', TBytes.Create(137, 80, 78, 71, 13, 10, 26, 10)), 'image/png',
    'response sniffs PNG when no supplied type');
  CheckStr(SniffResponse('text/plain', TBytes.Create(137, 80, 78, 71)), 'text/plain',
    'response uses supplied text/plain over sniff');
  CheckStr(SniffResponse('not-a-mime', TBytes.Create(137, 80, 78, 71, 13, 10, 26, 10)), 'image/png',
    'response sniffs when supplied unparseable');
  CheckStr(SniffResponse('', TBytes.Create(60, 33, 68, 79, 67, 84, 89, 80, 69, 32, 104, 116, 109, 108, 62)),
    'text/html', 'response sniffs HTML');
  CheckStr(SniffResponse('', TBytes.Create(1, 2, 3)), 'application/octet-stream',
    'response unknown binary -> octet-stream');

  { ---------- 17.a: §4.6 group predicates ---------- }
  Check(TGpMimeType.TryParse('audio/mpeg', M) and IsAudioVideoMimeType(M), 'audio/mpeg is a/v');
  Check(TGpMimeType.TryParse('video/mp4', M) and IsAudioVideoMimeType(M), 'video/mp4 is a/v');
  Check(TGpMimeType.TryParse('application/ogg', M) and IsAudioVideoMimeType(M), 'application/ogg is a/v');
  Check(not IsAudioVideoMimeType(TGpMimeType.Parse('text/plain')), 'text/plain not a/v');
  Check(TGpMimeType.TryParse('application/zip', M) and IsArchiveMimeType(M), 'zip is archive');
  Check(TGpMimeType.TryParse('application/x-gzip', M) and IsArchiveMimeType(M), 'x-gzip is archive');
  Check(TGpMimeType.TryParse('application/x-rar-compressed', M) and IsArchiveMimeType(M), 'rar is archive');
  Check(not IsArchiveMimeType(TGpMimeType.Parse('application/octet-stream')), 'octet-stream not archive');
  Check(TGpMimeType.TryParse('application/zip', M) and IsZipBasedMimeType(M), 'zip is zip-based');
  Check(TGpMimeType.TryParse('application/epub+zip', M) and IsZipBasedMimeType(M), 'epub+zip is zip-based');
  Check(not IsZipBasedMimeType(TGpMimeType.Parse('text/plain')), 'text/plain not zip-based');
  Check(TGpMimeType.TryParse('text/html', M) and IsScriptableMimeType(M), 'html is scriptable');
  Check(TGpMimeType.TryParse('application/pdf', M) and IsScriptableMimeType(M), 'pdf is scriptable');
  Check(TGpMimeType.TryParse('application/atom+xml', M) and IsScriptableMimeType(M), 'atom+xml is scriptable');
  Check(not IsScriptableMimeType(TGpMimeType.Parse('text/plain')), 'text/plain not scriptable');

  { ---------- 17.a: §5.1 Apache-bug supplied types ---------- }
  Check(IsApacheBugSuppliedType('text/plain'), 'apache text/plain');
  Check(IsApacheBugSuppliedType('text/plain; charset=ISO-8859-1'), 'apache ISO-8859-1 upper');
  Check(IsApacheBugSuppliedType('text/plain; charset=iso-8859-1'), 'apache iso-8859-1 lower');
  Check(IsApacheBugSuppliedType('text/plain; charset=UTF-8'), 'apache UTF-8');
  Check(not IsApacheBugSuppliedType('Text/Plain'), 'apache is exact (case)');
  Check(not IsApacheBugSuppliedType('text/plain;charset=UTF-8'), 'apache is exact (spacing)');
  Check(not IsApacheBugSuppliedType('text/html'), 'apache html no');

  { ---------- 17.a: §6.2 audio/video signatures ---------- }
  CheckStr(SniffAudioVideo(BytesOf('FORM') + TBytes.Create(1, 2, 3, 4) + BytesOf('AIFF')),
    'audio/aiff', 'sniff AIFF');
  CheckStr(SniffAudioVideo(BytesOf('ID3....')), 'audio/mpeg', 'sniff ID3');
  CheckStr(SniffAudioVideo(TBytes.Create($4F, $67, $67, $53, 0)), 'application/ogg', 'sniff OggS');
  CheckStr(SniffAudioVideo(BytesOf('MThd') + TBytes.Create(0, 0, 0, 6)), 'audio/midi', 'sniff MIDI');
  CheckStr(SniffAudioVideo(BytesOf('MThd') + TBytes.Create(0, 0, 0, 7)), '', 'sniff MIDI wrong size');
  CheckStr(SniffAudioVideo(BytesOf('RIFF') + TBytes.Create(1, 2, 3, 4) + BytesOf('AVI ')),
    'video/avi', 'sniff AVI');
  CheckStr(SniffAudioVideo(BytesOf('RIFF') + TBytes.Create(1, 2, 3, 4) + BytesOf('WAVE')),
    'audio/wave', 'sniff WAVE');
  CheckStr(SniffAudioVideo(Mp4Bytes('mp41', 24, '')), 'video/mp4', 'sniff MP4 major brand');
  CheckStr(SniffAudioVideo(Mp4Bytes('isom', 24, 'mp42')), 'video/mp4', 'sniff MP4 compatible brand');
  CheckStr(SniffAudioVideo(Mp4Bytes('zzzz', 24, 'yyyy')), '', 'sniff MP4 no mp4 brand');
  CheckStr(SniffAudioVideo(Mp4Bytes('mp41', 13, '')), '', 'sniff MP4 box size not multiple of 4');
  CheckStr(SniffAudioVideo(TBytes.Create($1A, $45, $DF, $A3, $42, $82, $84) + BytesOf('webm') + TBytes.Create(0)),
    'video/webm', 'sniff WebM');
  CheckStr(SniffAudioVideo(TBytes.Create($1A, $45, $DF, $A3, $42, $82, $88) + BytesOf('matroska') + TBytes.Create(0)),
    '', 'sniff Matroska not WebM');
  { MPEG-1 Layer III, 128 kbit/s, 44100 Hz: frame size 417 bytes. }
  SetLength(B, 417 + 12);
  for I := 0 to High(B) do
    B[I] := 0;
  B[0] := $FF; B[1] := $FB; B[2] := $90; B[3] := 0;
  B[417] := $FF; B[418] := $FB; B[419] := $90; B[420] := 0;
  CheckStr(SniffAudioVideo(B), 'audio/mpeg', 'sniff MP3 frames without ID3');
  SetLength(B, 417 + 8);
  for I := 0 to High(B) do
    B[I] := 0;
  B[0] := $FF; B[1] := $FB; B[2] := $90; B[3] := 0;
  CheckStr(SniffAudioVideo(B), '', 'sniff single MP3 frame only');
  CheckStr(SniffAudioVideo('garbage text'), '', 'sniff a/v unknown');

  { ---------- 17.a: §6.3 font signatures ---------- }
  SetLength(B, 36);
  for I := 0 to High(B) do
    B[I] := 0;
  B[34] := $4C; B[35] := $50;
  CheckStr(SniffFont(B), 'application/vnd.ms-fontobject', 'sniff EOT');
  SetLength(B, 35);
  for I := 0 to High(B) do
    B[I] := 0;
  B[33] := $4C; B[34] := $50;
  CheckStr(SniffFont(B), '', 'sniff short EOT no');
  CheckStr(SniffFont(TBytes.Create(0, 1, 0, 0)), 'font/ttf', 'sniff TTF');
  CheckStr(SniffFont(BytesOf('OTTO')), 'font/otf', 'sniff OTTO');
  CheckStr(SniffFont(BytesOf('ttcf')), 'font/collection', 'sniff ttcf');
  CheckStr(SniffFont(BytesOf('wOFF')), 'font/woff', 'sniff wOFF');
  CheckStr(SniffFont(BytesOf('wOF2')), 'font/woff2', 'sniff wOF2');
  CheckStr(SniffFont(BytesOf('nope')), '', 'sniff font unknown');

  { ---------- 17.a: §6.4 archive signatures ---------- }
  CheckStr(SniffArchive(TBytes.Create($1F, $8B, $08)), 'application/x-gzip', 'sniff gzip');
  CheckStr(SniffArchive(TBytes.Create($50, $4B, $03, $04)), 'application/zip', 'sniff zip');
  CheckStr(SniffArchive(BytesOf('Rar!') + TBytes.Create($1A, $07, 0)),
    'application/x-rar-compressed', 'sniff rar');
  CheckStr(SniffArchive(BytesOf('PK')), '', 'sniff PK short no');

  { ---------- 17.a: §7.2 text or binary ---------- }
  CheckStr(SniffTextOrBinary(TBytes.Create($FF, $FE, 0, 0)), 'text/plain', 'text/binary UTF-16LE BOM');
  CheckStr(SniffTextOrBinary(TBytes.Create($FE, $FF, 0, 65)), 'text/plain', 'text/binary UTF-16BE BOM');
  CheckStr(SniffTextOrBinary(TBytes.Create($EF, $BB, $BF, 1)), 'text/plain', 'text/binary UTF-8 BOM');
  CheckStr(SniffTextOrBinary(BytesOf('plain text')), 'text/plain', 'text/binary plain');
  CheckStr(SniffTextOrBinary(TBytes.Create(27, 97)), 'text/plain', 'text/binary ESC is not binary data');
  CheckStr(SniffTextOrBinary(TBytes.Create(97, 1)), 'application/octet-stream', 'text/binary control byte');
  CheckStr(SniffTextOrBinary(TBytes.Create()), 'text/plain', 'text/binary empty');

  { ---------- 17.a: §7.1 identifying an unknown type ---------- }
  CheckStr(SniffUnknown(BytesOf('<html>'), True), 'text/html', 'unknown scriptable html');
  CheckStr(SniffUnknown(BytesOf('<html>'), False), 'text/plain', 'unknown no-sniff-scriptable html');
  CheckStr(SniffUnknown(BytesOf('<?xml version="1.0"?>'), True), 'text/xml', 'unknown scriptable xml');
  CheckStr(SniffUnknown(BytesOf('<?xml version="1.0"?>'), False), 'text/plain', 'unknown no-sniff xml');
  CheckStr(SniffUnknown(BytesOf('%PDF-1.7'), True), 'application/pdf', 'unknown scriptable pdf');
  CheckStr(SniffUnknown(BytesOf('%PDF-1.7'), False), 'text/plain', 'unknown no-sniff pdf');
  CheckStr(SniffUnknown(BytesOf('%!PS-Adobe-3.0'), False), 'application/postscript', 'unknown postscript');
  CheckStr(SniffUnknown(TBytes.Create($FE, $FF, 0, 65), False), 'text/plain', 'unknown UTF-16BE BOM');
  CheckStr(SniffUnknown(TBytes.Create($EF, $BB, $BF, 120), False), 'text/plain', 'unknown UTF-8 BOM');
  CheckStr(SniffUnknown(TBytes.Create($EF, $BB, $BF) + BytesOf('<!DOCTYPE html>'), True),
    'text/plain', 'unknown BOM disables scriptable HTML patterns');
  CheckStr(SniffUnknown(TBytes.Create(137, 80, 78, 71, 13, 10, 26, 10), False), 'image/png', 'unknown png');
  CheckStr(SniffUnknown(TBytes.Create($1F, $8B, 8), False), 'application/x-gzip', 'unknown gzip');
  CheckStr(SniffUnknown(BytesOf('hello'), False), 'text/plain', 'unknown plain text');
  CheckStr(SniffUnknown(TBytes.Create(1, 2, 3), False), 'application/octet-stream', 'unknown binary');
  CheckStr(SniffUnknown(TBytes.Create(), False), 'text/plain', 'unknown empty');

  { ---------- 17.a: §7 response sniffing ---------- }
  CheckStr(SniffResponse('', BytesOf('hello')), 'text/plain', 'response plain text');
  CheckStr(SniffResponse('*/*', TBytes.Create(137, 80, 78, 71, 13, 10, 26, 10)),
    'image/png', 'response */* is unknown');
  CheckStr(SniffResponse('unknown/unknown', BytesOf('<div>')), 'text/html', 'response unknown/unknown html');
  CheckStr(SniffResponse('application/unknown', TBytes.Create(1, 2, 3)),
    'application/octet-stream', 'response application/unknown binary');
  CheckStr(SniffResponse('text/html', TBytes.Create(137, 80, 78, 71, 13, 10, 26, 10)),
    'text/html', 'response supplied HTML wins over PNG');
  CheckStr(SniffResponse('application/atom+xml', TBytes.Create(137, 80, 78, 71, 13, 10, 26, 10)),
    'application/atom+xml', 'response supplied XML wins over PNG');
  CheckStr(SniffResponse('image/gif', TBytes.Create(137, 80, 78, 71, 13, 10, 26, 10)),
    'image/png', 'response supplied image relabeled by signature');
  CheckStr(SniffResponse('image/png', BytesOf('not a png')), 'image/png',
    'response supplied image kept without signature');
  CheckStr(SniffResponse('video/webm', Mp4Bytes('mp41', 24, '')), 'video/mp4',
    'response supplied a/v relabeled by signature');
  CheckStr(SniffResponse('audio/x-wav', BytesOf('hello')), 'audio/x-wav',
    'response supplied a/v kept without signature');
  CheckStr(SniffResponse('text/plain', TBytes.Create(137, 80, 78, 71, 13, 10, 26, 10)),
    'application/octet-stream', 'response Apache-bug text/plain with binary PNG');
  CheckStr(SniffResponse('text/plain; charset=UTF-8', TBytes.Create(1, 2)),
    'application/octet-stream', 'response Apache-bug charset=UTF-8 with binary');
  CheckStr(SniffResponse('text/plain', BytesOf('hello')), 'text/plain',
    'response Apache-bug text/plain with text');
  CheckStr(SniffResponse('Text/Plain', TBytes.Create(137, 80, 78, 71, 13, 10, 26, 10)),
    'text/plain', 'response non-exact supplied avoids Apache-bug rules');
  CheckStr(SniffResponse('not-a-mime', BytesOf('<div>')), 'text/html',
    'response unparseable supplied sniffs scriptable');

  { ---------- 17.a: §7 options (no-sniff, Apache flag) ---------- }
  Opts := Default(TGpMimeSniffOptions);
  Opts.NoSniff := True;
  CheckStr(SniffResponse('image/gif', TBytes.Create(137, 80, 78, 71, 13, 10, 26, 10), Opts),
    'image/gif', 'no-sniff keeps supplied image');
  CheckStr(SniffResponse('', BytesOf('<html>'), Opts), 'text/plain',
    'no-sniff suppresses scriptable sniffing for unknown');
  CheckStr(SniffResponse('*/*', TBytes.Create(137, 80, 78, 71, 13, 10, 26, 10), Opts),
    'image/png', 'no-sniff still identifies unknown essence');
  Opts := Default(TGpMimeSniffOptions);
  CheckStr(SniffResponse('text/plain', TBytes.Create(137, 80, 78, 71, 13, 10, 26, 10), Opts),
    'text/plain', 'Apache flag off keeps supplied text/plain');

  { ---------- 17.a: §8 context-specific sniffing ---------- }
  Opts := Default(TGpMimeSniffOptions);
  Opts.Context := gpSniffImage;
  CheckStr(SniffResponse('image/svg+xml', TBytes.Create(137, 80, 78, 71, 13, 10, 26, 10), Opts),
    'image/svg+xml', 'image context XML wins');
  CheckStr(SniffResponse('text/plain', TBytes.Create(137, 80, 78, 71, 13, 10, 26, 10), Opts),
    'image/png', 'image context signature wins');
  CheckStr(SniffResponse('image/gif', BytesOf('x'), Opts), 'image/gif', 'image context supplied kept');
  CheckStr(SniffResponse('', BytesOf('x'), Opts), '', 'image context no supplied no match empty');
  Opts.Context := gpSniffAudioVideo;
  CheckStr(SniffResponse('application/atom+xml', BytesOf('ID3....'), Opts),
    'application/atom+xml', 'a/v context XML wins');
  CheckStr(SniffResponse('audio/x-wav', BytesOf('RIFF') + TBytes.Create(1, 2, 3, 4) + BytesOf('WAVE'), Opts),
    'audio/wave', 'a/v context signature wins');
  Opts.Context := gpSniffFont;
  CheckStr(SniffResponse('font/ttf', BytesOf('wOFF'), Opts), 'font/woff', 'font context signature wins');
  CheckStr(SniffResponse('application/atom+xml', BytesOf('OTTO'), Opts),
    'application/atom+xml', 'font context XML wins');
  Opts.Context := gpSniffPlugin;
  CheckStr(SniffResponse('', BytesOf('x'), Opts), 'application/octet-stream', 'plugin context undefined supplied');
  CheckStr(SniffResponse('application/pdf', TBytes.Create(137, 80, 78, 71, 13, 10, 26, 10), Opts),
    'application/pdf', 'plugin context supplied wins');
  Opts.Context := gpSniffStyle;
  CheckStr(SniffResponse('', BytesOf('x'), Opts), '', 'style context undefined supplied empty');
  CheckStr(SniffResponse('text/css', BytesOf('x'), Opts), 'text/css', 'style context supplied');
  Opts.Context := gpSniffScript;
  CheckStr(SniffResponse('', BytesOf('x'), Opts), '', 'script context undefined supplied empty');
  CheckStr(SniffResponse('text/javascript', BytesOf('x'), Opts), 'text/javascript', 'script context supplied');
  Opts.Context := gpSniffTextTrack;
  CheckStr(SniffResponse('', TBytes.Create(137, 80, 78, 71), Opts), 'text/vtt', 'text track context');
  Opts.Context := gpSniffCacheManifest;
  CheckStr(SniffResponse('', BytesOf('x'), Opts), 'text/cache-manifest', 'cache manifest context');

  { ---------- 17.a: §5.2 resource-header limit (1445 bytes) ---------- }
  SetLength(B, 1446);
  for I := 0 to High(B) do
    B[I] := 97;
  B[1445] := 1;
  CheckStr(SniffUnknown(B, False), 'text/plain', 'binary byte past header ignored');
  B[1444] := 1;
  CheckStr(SniffUnknown(B, False), 'application/octet-stream', 'binary byte in header counted');

  Writeln('GpMimeTypeTests: all checks passed');
end.
