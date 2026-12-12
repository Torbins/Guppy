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
  CheckStr(SniffImage(TBytes.Create(71, 73, 70, 56, 57, 98)), 'image/gif', 'sniff GIF87a');
  CheckStr(SniffImage(TBytes.Create(255, 216, 255)), 'image/jpeg', 'sniff JPEG');
  CheckStr(SniffImage(TBytes.Create(66, 77)), 'image/bmp', 'sniff BMP');
  CheckStr(SniffImage(TBytes.Create(0, 0, 1, 0)), 'image/x-icon', 'sniff ICO');
  CheckStr(SniffImage(TBytes.Create(82, 73, 70, 70, 0, 0, 0, 0, 87, 69, 66, 80, 86, 80)),
    'image/webp', 'sniff WEBP');
  CheckStr(SniffImage(TBytes.Create(1, 2, 3)), '', 'sniff unknown -> empty');
  CheckStr(SniffImage(TBytes.Create()), '', 'sniff empty -> empty');

  { ---------- SniffHtml ---------- }
  Check(SniffHtml(TBytes.Create(60, 33, 68, 79, 67, 84, 89, 80, 69, 32, 104, 116, 109, 108)),
    'sniff HTML <!DOCTYPE html>');
  Check(SniffHtml(TBytes.Create(60, 33, 100, 111, 99, 116, 121, 112, 101, 32, 72, 84, 77, 76)),
    'sniff HTML mixed case');
  Check(not SniffHtml(TBytes.Create(60, 104, 116, 109, 108)), 'sniff <html> not HTML');
  Check(not SniffHtml(TBytes.Create(1, 2, 3)), 'sniff bytes not HTML');
  Check(SniffHtml(TBytes.Create($EF, $BB, $BF, 60, 33, 68, 79, 67, 84, 89, 80, 69, 32, 104, 116, 109, 108)),
    'sniff HTML after UTF-8 BOM');
  Check(SniffHtml(TBytes.Create(32, 9, 10, 60, 33, 68, 79, 67, 84, 89, 80, 69, 32, 104, 116, 109, 108)),
    'sniff HTML after leading whitespace');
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
  CheckStr(SniffResponse('', TBytes.Create(60, 33, 68, 79, 67, 84, 89, 80, 69, 32, 104, 116, 109, 108)),
    'text/html', 'response sniffs HTML');
  CheckStr(SniffResponse('', TBytes.Create(1, 2, 3)), '',
    'response unknown -> empty');

  Writeln('GpMimeTypeTests: all checks passed');
end.
